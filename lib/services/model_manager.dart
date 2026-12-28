import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/asr_models.dart';

class ModelDownloadProgress {
  final String file;
  final double progress;
  final int receivedBytes;
  final int totalBytes;
  final bool extracting;

  const ModelDownloadProgress({
    required this.file,
    required this.progress,
    required this.receivedBytes,
    required this.totalBytes,
    this.extracting = false,
  });
}

class ModelManager {
  static const _baseUrls = [
    'https://raw.githubusercontent.com/dkaraush/tinyasr/main/models/',
    'https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models/',
  ];

  Directory? _modelsDir;
  final Set<String> _installedFiles = {};
  final Map<String, http.Client> _activeClients = {};

  Set<String> get installedFiles => Set.unmodifiable(_installedFiles);

  Future<Directory> getModelsDirectory() async {
    final existing = _modelsDir;
    if (existing != null) return existing;
    final appDoc = await getApplicationDocumentsDirectory();
    final dir = Directory('${appDoc.path}/tinyasr_models');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _modelsDir = dir;
    return dir;
  }

  Future<void> refreshInstalled() async {
    final dir = await getModelsDirectory();
    _installedFiles.clear();
    await for (final entity in dir.list()) {
      if (entity is File) {
        final name = entity.uri.pathSegments.last;
        if (!name.endsWith('.tmp') && !name.endsWith('.gz')) {
          final len = await entity.length();
          if (len > 1024) {
            _installedFiles.add(name);
          }
        }
      }
    }
  }

  bool isInstalled(String fileName) => _installedFiles.contains(fileName);

  Future<String> getModelPath(String fileName) async {
    final dir = await getModelsDirectory();
    return '${dir.path}/$fileName';
  }

  Future<int> getInstalledSizeMb() async {
    final dir = await getModelsDirectory();
    int total = 0;
    await for (final entity in dir.list()) {
      if (entity is File) {
        final name = entity.uri.pathSegments.last;
        if (!name.endsWith('.tmp')) {
          total += await entity.length();
        }
      }
    }
    return (total / (1024 * 1024)).round();
  }

  Future<void> deleteModel(String fileName) async {
    final path = await getModelPath(fileName);
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
    _installedFiles.remove(fileName);
  }

  void cancelDownload(String fileName) {
    final client = _activeClients.remove(fileName);
    client?.close();
  }

  Future<String> downloadModelFile(
    String fileName, {
    required void Function(ModelDownloadProgress progress) onProgress,
  }) async {
    final dir = await getModelsDirectory();
    final targetPath = '${dir.path}/$fileName';
    final targetFile = File(targetPath);
    if (await targetFile.exists() && await targetFile.length() > 1024) {
      _installedFiles.add(fileName);
      return targetPath;
    }

    final gzTmpPath = '${dir.path}/$fileName.gz.tmp';
    final outTmpPath = '${dir.path}/$fileName.tmp';
    Object? lastError;

    for (final base in _baseUrls) {
      final url = Uri.parse('$base$fileName.gz');
      final client = http.Client();
      _activeClients[fileName] = client;
      IOSink? sink;
      try {
        final req = http.Request('GET', url);
        final res = await client.send(req).timeout(const Duration(seconds: 30));
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw HttpException('HTTP ${res.statusCode} for $url');
        }
        final total = res.contentLength ?? 0;
        final gzFile = File(gzTmpPath);
        sink = gzFile.openWrite();
        int received = 0;

        await for (final chunk in res.stream) {
          sink.add(chunk);
          received += chunk.length;
          onProgress(ModelDownloadProgress(
            file: fileName,
            progress: total > 0 ? (received / total).clamp(0.0, 0.92) : 0.5,
            receivedBytes: received,
            totalBytes: total,
          ));
        }
        await sink.flush();
        await sink.close();
        sink = null;

        onProgress(ModelDownloadProgress(
          file: fileName,
          progress: 0.94,
          receivedBytes: received,
          totalBytes: total,
          extracting: true,
        ));

        // Native streaming gzip decompression (keeps RAM tiny).
        final outTmp = File(outTmpPath);
        final inputStream = gzFile.openRead().transform(gzip.decoder);
        final outSink = outTmp.openWrite();
        await inputStream.pipe(outSink);
        if (await gzFile.exists()) {
          await gzFile.delete();
        }
        if (await targetFile.exists()) {
          await targetFile.delete();
        }
        await outTmp.rename(targetPath);

        _installedFiles.add(fileName);
        onProgress(ModelDownloadProgress(
          file: fileName,
          progress: 1.0,
          receivedBytes: received,
          totalBytes: total,
        ));
        return targetPath;
      } catch (e) {
        lastError = e;
        try {
          await sink?.close();
        } catch (_) {}
        try {
          final f = File(gzTmpPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
        try {
          final f = File(outTmpPath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      } finally {
        _activeClients.remove(fileName);
        client.close();
      }
    }

    throw lastError ?? StateError('تعذر تحميل النموذج $fileName');
  }

  Future<void> ensureSupportModels({
    required bool includeParagrapher,
    required void Function(String fileName, ModelDownloadProgress p) onProgress,
  }) async {
    if (!isInstalled(kSileroVadModel.file)) {
      await downloadModelFile(
        kSileroVadModel.file,
        onProgress: (p) => onProgress(kSileroVadModel.file, p),
      );
    }
    if (includeParagrapher && !isInstalled(kTinyParModel.file)) {
      try {
        await downloadModelFile(
          kTinyParModel.file,
          onProgress: (p) => onProgress(kTinyParModel.file, p),
        );
      } catch (_) {
        // Optional helper; do not block ASR if paragrapher download fails.
      }
    }
  }
}
