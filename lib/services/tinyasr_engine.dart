import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../models/asr_models.dart';
import 'tinyasr_bindings.dart';

enum EngineEventType {
  loaded,
  liveCommit,
  livePartial,
  liveReplace,
  liveEou,
  liveFinished,
  fileWords,
  fileFinished,
  error,
}

class EngineEvent {
  final EngineEventType type;
  final List<TranscriptWord> words;
  final List<TranscriptWord> tailWords;
  final double progress;
  final double positionSeconds;
  final double speedFactor;
  final String? message;
  final String? loadedModelFile;
  final List<String> availableLangs;

  const EngineEvent({
    required this.type,
    this.words = const [],
    this.tailWords = const [],
    this.progress = 0,
    this.positionSeconds = 0,
    this.speedFactor = 0,
    this.message,
    this.loadedModelFile,
    this.availableLangs = const [],
  });
}

class TinyAsrEngine {
  Isolate? _isolate;
  SendPort? _workerPort;
  ReceivePort? _receivePort;
  final _eventsController = StreamController<EngineEvent>.broadcast();

  bool _isModelLoaded = false;
  String? _loadedModelFile;
  List<String> _loadedLangs = const [];
  bool _hasPara = false;
  bool _hasLid = false;
  final _cancelToken = _CancelFlag();

  Stream<EngineEvent> get events => _eventsController.stream;
  bool get isModelLoaded => _isModelLoaded;
  String? get loadedModelFile => _loadedModelFile;
  List<String> get loadedLangs => _loadedLangs;
  bool get hasPara => _hasPara;
  bool get hasLid => _hasLid;

  int _nextId = 1;
  final Map<int, Completer<Map<String, dynamic>>> _pending = {};

  Future<void> _ensureIsolate() async {
    if (_workerPort != null) return;
    _receivePort = ReceivePort();
    final ready = Completer<SendPort>();

    _receivePort!.listen((dynamic msg) {
      if (msg is SendPort && !ready.isCompleted) {
        ready.complete(msg);
        return;
      }
      if (msg is Map<String, dynamic>) {
        final kind = msg['kind'] as String?;
        if (kind == 'reply') {
          final id = msg['id'] as int;
          final c = _pending.remove(id);
          c?.complete(msg);
        } else if (kind == 'event') {
          _handleWorkerEvent(msg);
        }
      }
    });

    _isolate = await Isolate.spawn(_workerEntry, _receivePort!.sendPort);
    _workerPort = await ready.future;
  }

  void _handleWorkerEvent(Map<String, dynamic> msg) {
    final typeName = msg['type'] as String? ?? '';
    switch (typeName) {
      case 'liveCommit':
        _eventsController.add(EngineEvent(
          type: EngineEventType.liveCommit,
          words: _decodeWords(msg['words']),
        ));
        break;
      case 'liveReplace':
        _eventsController.add(EngineEvent(
          type: EngineEventType.liveReplace,
          words: _decodeWords(msg['words']),
        ));
        break;
      case 'livePartial':
        _eventsController.add(EngineEvent(
          type: EngineEventType.livePartial,
          words: _decodeWords(msg['open']),
          tailWords: _decodeWords(msg['tail']),
        ));
        break;
      case 'liveEou':
        _eventsController.add(EngineEvent(
          type: EngineEventType.liveEou,
          positionSeconds: ((msg['at'] as num?) ?? 0).toDouble(),
          progress: ((msg['p'] as num?) ?? 0).toDouble(),
        ));
        break;
      case 'fileWords':
        _eventsController.add(EngineEvent(
          type: EngineEventType.fileWords,
          words: _decodeWords(msg['words']),
          progress: ((msg['progress'] as num?) ?? 0).toDouble(),
          positionSeconds: ((msg['position'] as num?) ?? 0).toDouble(),
          speedFactor: ((msg['speed'] as num?) ?? 0).toDouble(),
        ));
        break;
      case 'error':
        _eventsController.add(EngineEvent(
          type: EngineEventType.error,
          message: msg['message'] as String?,
        ));
        break;
    }
  }

  List<TranscriptWord> _decodeWords(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((m) => TranscriptWord.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> payload) async {
    await _ensureIsolate();
    final id = _nextId++;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    _workerPort!.send({...payload, 'id': id});
    return completer.future;
  }

  Future<int> getVersion() async {
    final res = await _call({'cmd': 'version'});
    if (res['ok'] != true) {
      throw StateError((res['error'] as String?) ?? 'تعذر قراءة إصدار tinyasr');
    }
    return (res['version'] as int?) ?? 0;
  }

  Future<void> loadModel({
    required String modelFile,
    required String asrPath,
    required String vadPath,
    String? paraPath,
    String? lidPath,
    int threads = 2,
  }) async {
    final res = await _call({
      'cmd': 'load',
      'modelFile': modelFile,
      'asrPath': asrPath,
      'vadPath': vadPath,
      'paraPath': paraPath,
      'lidPath': lidPath,
      'threads': threads,
    });
    if (res['ok'] != true) {
      _isModelLoaded = false;
      throw StateError((res['error'] as String?) ?? 'فشل تحميل النموذج');
    }
    _isModelLoaded = true;
    _loadedModelFile = modelFile;
    _loadedLangs = List<String>.from((res['langs'] as List?) ?? const []);
    _hasPara = (res['hasPara'] as bool?) ?? false;
    _hasLid = (res['hasLid'] as bool?) ?? false;
    _eventsController.add(EngineEvent(
      type: EngineEventType.loaded,
      loadedModelFile: modelFile,
      availableLangs: _loadedLangs,
    ));
  }

  Future<void> setThreads(int threads) async {
    if (!_isModelLoaded) return;
    await _call({'cmd': 'setThreads', 'threads': threads});
  }

  Future<void> startLiveSession({
    required String langCode,
    int beam = 4,
    bool lowCpu = false,
  }) async {
    final res = await _call({
      'cmd': 'liveStart',
      'lang': langCode,
      'beam': beam,
      'lowCpu': lowCpu,
    });
    if (res['ok'] != true) {
      throw StateError((res['error'] as String?) ?? 'تعذر بدء جلسة التسجيل المباشر');
    }
  }

  Future<void> pushLivePcm(Float32List samples) async {
    if (samples.isEmpty || _workerPort == null) return;
    final id = _nextId++;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    _workerPort!.send({
      'cmd': 'livePush',
      'id': id,
      'pcm': TransferableTypedData.fromList([samples]),
      'count': samples.length,
    });
    await completer.future;
  }

  Future<void> finishLiveSession() async {
    final res = await _call({'cmd': 'liveFinish'});
    if (res['ok'] != true) {
      throw StateError((res['error'] as String?) ?? 'تعذر إنهاء جلسة التسجيل');
    }
    _eventsController.add(const EngineEvent(type: EngineEventType.liveFinished));
  }

  void cancelFileTranscription() {
    _cancelToken.cancelled = true;
    _workerPort?.send({'cmd': 'fileCancel', 'id': 0});
  }

  Future<List<TranscriptWord>> transcribePcmFile({
    required String pcmPath,
    required String langCode,
    int beam = 4,
    String? title,
  }) async {
    _cancelToken.cancelled = false;
    final allWords = <TranscriptWord>[];
    final sub = events.listen((e) {
      if (e.type == EngineEventType.fileWords && e.words.isNotEmpty) {
        allWords.addAll(e.words);
      }
    });
    try {
      final res = await _call({
        'cmd': 'transcribeFile',
        'pcmPath': pcmPath,
        'lang': langCode,
        'beam': beam,
        'title': title,
      });
      if (res['cancelled'] == true) {
        return allWords;
      }
      if (res['ok'] != true) {
        throw StateError((res['error'] as String?) ?? 'فشل تفريغ الملف');
      }
      _eventsController.add(EngineEvent(
        type: EngineEventType.fileFinished,
        words: allWords,
        progress: 1.0,
        positionSeconds: ((res['duration'] as num?) ?? 0).toDouble(),
        speedFactor: ((res['speed'] as num?) ?? 0).toDouble(),
      ));
      return allWords;
    } finally {
      await sub.cancel();
    }
  }

  Future<String?> detectLanguage({
    required Float32List samples,
    required List<String> candidates,
  }) async {
    final res = await _call({
      'cmd': 'detectLang',
      'pcm': TransferableTypedData.fromList([samples]),
      'count': samples.length,
      'candidates': candidates.join(','),
    });
    if (res['ok'] == true) {
      return res['lang'] as String?;
    }
    return null;
  }

  Future<void> dispose() async {
    try {
      if (_workerPort != null) {
        await _call({'cmd': 'shutdown'});
      }
    } catch (_) {}
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _workerPort = null;
    _receivePort?.close();
    _receivePort = null;
    await _eventsController.close();
  }
}

class _CancelFlag {
  bool cancelled = false;
}

// ---------------------------------------------------------------------------
// Background Isolate Worker
// ---------------------------------------------------------------------------

void _workerEntry(SendPort mainPort) {
  final cmdPort = ReceivePort();
  mainPort.send(cmdPort.sendPort);

  TinyAsrBindings? bindings;
  Pointer<TinyAsrModelsHandle> models = nullptr;
  Pointer<TinyAsrSessionHandle> session = nullptr;
  Pointer<TinyLidModelHandle> lid = nullptr;
  bool cancelFile = false;

  void reply(int id, Map<String, dynamic> body) {
    if (id == 0) return;
    mainPort.send({'kind': 'reply', 'id': id, ...body});
  }

  void emitEventsJson(String jsonStr) {
    if (jsonStr.isEmpty || jsonStr == '[]') return;
    try {
      final list = jsonDecode(jsonStr);
      if (list is! List) return;
      for (final item in list) {
        if (item is! Map) continue;
        final type = item['type'] as String?;
        if (type == 'commit') {
          mainPort.send({
            'kind': 'event',
            'type': 'liveCommit',
            'words': item['words'],
          });
        } else if (type == 'replace') {
          mainPort.send({
            'kind': 'event',
            'type': 'liveReplace',
            'words': item['words'],
          });
        } else if (type == 'partial') {
          mainPort.send({
            'kind': 'event',
            'type': 'livePartial',
            'open': item['open'],
            'tail': item['tail'],
          });
        } else if (type == 'eou') {
          mainPort.send({
            'kind': 'event',
            'type': 'liveEou',
            'at': item['at'],
            'p': item['p'],
          });
        }
      }
    } catch (_) {}
  }

  void freeSession() {
    if (session != nullptr && bindings != null) {
      bindings!.sessionFree(session);
      session = nullptr;
    }
  }

  void freeModels() {
    freeSession();
    if (models != nullptr && bindings != null) {
      bindings!.freeModels(models);
      models = nullptr;
    }
  }

  void freeLid() {
    if (lid != nullptr && bindings != null) {
      bindings!.lidFree(lid);
      lid = nullptr;
    }
  }

  String readErr(Pointer<Utf8> errPtr) {
    try {
      return errPtr.toDartString();
    } catch (_) {
      return 'Unknown tinyasr error';
    }
  }

  cmdPort.listen((dynamic raw) async {
    if (raw is! Map<String, dynamic>) return;
    final cmd = raw['cmd'] as String? ?? '';
    final id = (raw['id'] as int?) ?? 0;

    if (cmd == 'fileCancel') {
      cancelFile = true;
      return;
    }

    try {
      bindings ??= TinyAsrBindings.open();
      final b = bindings!;

      switch (cmd) {
        case 'version':
          reply(id, {'ok': true, 'version': b.version()});
          break;

        case 'load':
          freeModels();
          final asrPath = (raw['asrPath'] as String?) ?? '';
          final vadPath = (raw['vadPath'] as String?) ?? '';
          final paraPath = raw['paraPath'] as String?;
          final lidPath = raw['lidPath'] as String?;
          final threads = ((raw['threads'] as int?) ?? 2).clamp(1, 8);

          final asrPtr = asrPath.toNativeUtf8();
          final vadPtr = vadPath.toNativeUtf8();
          final errPtr = calloc<Uint8>(512).cast<Utf8>();
          try {
            models = b.loadFile(asrPtr, vadPtr, errPtr, 512);
            if (models == nullptr) {
              reply(id, {'ok': false, 'error': readErr(errPtr)});
              return;
            }
          } finally {
            calloc.free(asrPtr);
            calloc.free(vadPtr);
            calloc.free(errPtr);
          }

          b.setThreads(models, threads);

          bool hasPara = false;
          if (paraPath != null && paraPath.isNotEmpty && File(paraPath).existsSync()) {
            final pPtr = paraPath.toNativeUtf8();
            final ePtr = calloc<Uint8>(512).cast<Utf8>();
            try {
              hasPara = b.setParaFile(models, pPtr, ePtr, 512) == 1;
            } finally {
              calloc.free(pPtr);
              calloc.free(ePtr);
            }
          }

          bool hasLid = false;
          if (lidPath != null && lidPath.isNotEmpty && File(lidPath).existsSync()) {
            if (lid == nullptr) {
              final lidBytes = File(lidPath).readAsBytesSync();
              final vadBytes = File(vadPath).readAsBytesSync();
              final lidBuf = calloc<Uint8>(lidBytes.length);
              final vadBuf = calloc<Uint8>(vadBytes.length);
              try {
                lidBuf.asTypedList(lidBytes.length).setAll(0, lidBytes);
                vadBuf.asTypedList(vadBytes.length).setAll(0, vadBytes);
                lid = b.lidLoad(lidBuf, lidBytes.length);
                if (lid != nullptr) {
                  b.lidSetVad(lid, vadBuf, vadBytes.length);
                  b.lidSetThreads(lid, threads);
                }
              } finally {
                calloc.free(lidBuf);
                calloc.free(vadBuf);
              }
            }
            hasLid = lid != nullptr;
          }

          final count = b.langCount(models);
          final langs = <String>[];
          for (int i = 0; i < count; i++) {
            final lPtr = b.langAt(models, i);
            if (lPtr != nullptr) {
              langs.add(lPtr.toDartString());
            }
          }

          reply(id, {
            'ok': true,
            'langs': langs,
            'hasPara': hasPara,
            'hasLid': hasLid,
          });
          break;

        case 'setThreads':
          if (models != nullptr) {
            final threads = ((raw['threads'] as int?) ?? 2).clamp(1, 8);
            b.setThreads(models, threads);
            if (lid != nullptr) b.lidSetThreads(lid, threads);
          }
          reply(id, {'ok': true});
          break;

        case 'liveStart':
          if (models == nullptr) {
            reply(id, {'ok': false, 'error': 'لم يتم تحميل أي نموذج بعد'});
            return;
          }
          freeSession();
          final lang = (raw['lang'] as String?) ?? 'ar';
          final beam = ((raw['beam'] as int?) ?? 4).clamp(1, 8);
          final lowCpu = (raw['lowCpu'] as bool?) == true ? 1 : 0;
          final langPtr = lang.toNativeUtf8();
          final errPtr = calloc<Uint8>(512).cast<Utf8>();
          try {
            session = b.sessionNew(models, langPtr, nullptr, beam, lowCpu, errPtr, 512);
            if (session == nullptr) {
              reply(id, {'ok': false, 'error': readErr(errPtr)});
              return;
            }
          } finally {
            calloc.free(langPtr);
            calloc.free(errPtr);
          }
          reply(id, {'ok': true});
          break;

        case 'livePush':
          if (session != nullptr) {
            final ttd = raw['pcm'] as TransferableTypedData;
            final bytes = ttd.materialize().asUint8List();
            final floats = bytes.buffer.asFloat32List(bytes.offsetInBytes, raw['count'] as int);
            final pcmPtr = calloc<Float>(floats.length);
            try {
              pcmPtr.asTypedList(floats.length).setAll(0, floats);
              final resPtr = b.sessionPush(session, pcmPtr, floats.length);
              if (resPtr != nullptr) {
                emitEventsJson(resPtr.toDartString());
              }
            } finally {
              calloc.free(pcmPtr);
            }
          }
          reply(id, {'ok': true});
          break;

        case 'liveFinish':
          if (session != nullptr) {
            final resPtr = b.sessionFinish(session);
            if (resPtr != nullptr) {
              emitEventsJson(resPtr.toDartString());
            }
            freeSession();
          }
          reply(id, {'ok': true});
          break;

        case 'transcribeFile':
          if (models == nullptr) {
            reply(id, {'ok': false, 'error': 'لم يتم تحميل أي نموذج بعد'});
            return;
          }
          cancelFile = false;
          final pcmPath = (raw['pcmPath'] as String?) ?? '';
          final lang = (raw['lang'] as String?) ?? 'ar';
          final beam = ((raw['beam'] as int?) ?? 4).clamp(1, 8);
          final pcmFile = File(pcmPath);
          if (!pcmFile.existsSync()) {
            reply(id, {'ok': false, 'error': 'ملف الصوت المؤقت غير موجود'});
            return;
          }

          final fileSize = pcmFile.lengthSync();
          final totalSamples = fileSize ~/ 4;
          final totalDuration = totalSamples / 16000.0;
          if (totalSamples == 0) {
            reply(id, {'ok': false, 'error': 'الملف لا يحتوي على مسار صوتي قابل للتحويل'});
            return;
          }

          final langPtr = lang.toNativeUtf8();
          final errPtr = calloc<Uint8>(512).cast<Utf8>();
          Pointer<TinyAsrFileHandle> fHandle = nullptr;
          try {
            fHandle = b.fileNew(models, langPtr, beam, errPtr, 512);
            if (fHandle == nullptr) {
              reply(id, {'ok': false, 'error': readErr(errPtr)});
              return;
            }
          } finally {
            calloc.free(langPtr);
            calloc.free(errPtr);
          }

          final raf = pcmFile.openSync(mode: FileMode.read);
          const chunkFloats = 16000 * 4; // 4 seconds per chunk
          final rawBuf = Uint8List(chunkFloats * 4);
          final nativeBuf = calloc<Float>(chunkFloats);
          final sw = Stopwatch()..start();
          int samplesRead = 0;

          try {
            void drainNext() {
              while (true) {
                final nextPtr = b.fileNext(fHandle);
                if (nextPtr == nullptr) break;
                final jsonStr = nextPtr.toDartString();
                if (jsonStr.isEmpty || jsonStr == '[]') continue;
                final decoded = jsonDecode(jsonStr);
                if (decoded is List && decoded.isNotEmpty) {
                  final elapsedSec = sw.elapsedMilliseconds / 1000.0;
                  final pushedSec = samplesRead / 16000.0;
                  final speed = elapsedSec > 0.05 ? pushedSec / elapsedSec : 0.0;
                  final progress = (samplesRead / totalSamples).clamp(0.0, 0.99);
                  mainPort.send({
                    'kind': 'event',
                    'type': 'fileWords',
                    'words': decoded,
                    'progress': progress,
                    'position': pushedSec,
                    'speed': speed,
                  });
                }
              }
            }

            while (!cancelFile) {
              final bytesRead = raf.readIntoSync(rawBuf);
              if (bytesRead < 4) break;
              final floatCount = bytesRead ~/ 4;
              final fView = rawBuf.buffer.asFloat32List(0, floatCount);
              nativeBuf.asTypedList(floatCount).setAll(0, fView);
              b.filePush(fHandle, nativeBuf, floatCount);
              samplesRead += floatCount;
              drainNext();

              final elapsedSec = sw.elapsedMilliseconds / 1000.0;
              final pushedSec = samplesRead / 16000.0;
              final speed = elapsedSec > 0.05 ? pushedSec / elapsedSec : 0.0;
              mainPort.send({
                'kind': 'event',
                'type': 'fileWords',
                'words': const [],
                'progress': (samplesRead / totalSamples).clamp(0.0, 0.98),
                'position': pushedSec,
                'speed': speed,
              });

              // Yield briefly so cancel messages can be processed.
              await Future<void>.delayed(Duration.zero);
            }

            if (!cancelFile) {
              b.fileFinish(fHandle);
              drainNext();
            }

            final elapsedSec = sw.elapsedMilliseconds / 1000.0;
            final speed = elapsedSec > 0.05 ? totalDuration / elapsedSec : 0.0;
            reply(id, {
              'ok': true,
              'cancelled': cancelFile,
              'duration': totalDuration,
              'speed': speed,
            });
          } finally {
            raf.closeSync();
            calloc.free(nativeBuf);
            b.fileFree(fHandle);
          }
          break;

        case 'detectLang':
          if (lid == nullptr) {
            reply(id, {'ok': false, 'error': 'tinylid غير محمل'});
            return;
          }
          final ttd = raw['pcm'] as TransferableTypedData;
          final bytes = ttd.materialize().asUint8List();
          final floats = bytes.buffer.asFloat32List(bytes.offsetInBytes, raw['count'] as int);
          final candidates = (raw['candidates'] as String?) ?? '';
          final pcmPtr = calloc<Float>(floats.length);
          final candPtr = candidates.toNativeUtf8();
          final langOut = calloc<Uint8>(64).cast<Utf8>();
          final pOut = calloc<Float>(1);
          try {
            pcmPtr.asTypedList(floats.length).setAll(0, floats);
            final code = b.lidDetect(lid, pcmPtr, floats.length, candPtr, langOut, 64, pOut);
            if (code == 1) {
              reply(id, {
                'ok': true,
                'lang': langOut.toDartString(),
                'prob': pOut.value,
              });
            } else {
              reply(id, {'ok': false, 'error': 'لا يوجد كلام كافٍ لتحديد اللغة'});
            }
          } finally {
            calloc.free(pcmPtr);
            calloc.free(candPtr);
            calloc.free(langOut);
            calloc.free(pOut);
          }
          break;

        case 'shutdown':
          freeModels();
          freeLid();
          reply(id, {'ok': true});
          cmdPort.close();
          break;

        default:
          reply(id, {'ok': false, 'error': 'Unknown command: $cmd'});
      }
    } catch (e) {
      reply(id, {'ok': false, 'error': e.toString()});
    }
  });
}
