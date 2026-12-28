import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/asr_models.dart';

class HistoryService {
  File? _historyFile;
  File? _settingsFile;

  Future<File> _getHistoryFile() async {
    final cached = _historyFile;
    if (cached != null) return cached;
    final dir = await getApplicationDocumentsDirectory();
    final f = File('${dir.path}/tinyasr_history.json');
    _historyFile = f;
    return f;
  }

  Future<File> _getSettingsFile() async {
    final cached = _settingsFile;
    if (cached != null) return cached;
    final dir = await getApplicationDocumentsDirectory();
    final f = File('${dir.path}/tinyasr_settings.json');
    _settingsFile = f;
    return f;
  }

  Future<List<TranscriptRecord>> loadHistory() async {
    try {
      final f = await _getHistoryFile();
      if (!await f.exists()) return [];
      final raw = await f.readAsString();
      final list = jsonDecode(raw);
      if (list is! List) return [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(TranscriptRecord.fromJson)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<TranscriptRecord> records) async {
    final f = await _getHistoryFile();
    final jsonStr = jsonEncode(records.map((r) => r.toJson()).toList());
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonStr, flush: true);
    await tmp.rename(f.path);
  }

  Future<AsrSettings> loadSettings() async {
    try {
      final f = await _getSettingsFile();
      if (!await f.exists()) return const AsrSettings();
      final raw = await f.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return AsrSettings.fromJson(decoded);
      }
      return const AsrSettings();
    } catch (_) {
      return const AsrSettings();
    }
  }

  Future<void> saveSettings(AsrSettings settings) async {
    final f = await _getSettingsFile();
    await f.writeAsString(jsonEncode(settings.toJson()), flush: true);
  }
}
