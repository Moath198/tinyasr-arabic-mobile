import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/asr_models.dart';

class ExportService {
  static String formatClock(double seconds) {
    final safe = seconds.isFinite && seconds > 0 ? seconds : 0.0;
    final totalSec = safe.floor();
    final h = totalSec ~/ 3600;
    final m = (totalSec % 3600) ~/ 60;
    final s = totalSec % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:$mm:$ss';
    }
    return '$mm:$ss';
  }

  static String formatSrtTime(double seconds) {
    final safe = seconds.isFinite && seconds > 0 ? seconds : 0.0;
    final totalMs = (safe * 1000).round();
    final h = totalMs ~/ 3600000;
    final m = (totalMs % 3600000) ~/ 60000;
    final s = (totalMs % 60000) ~/ 1000;
    final ms = totalMs % 1000;
    return '${h.toString().padLeft(2, '0')}:'
        '${m.toString().padLeft(2, '0')}:'
        '${s.toString().padLeft(2, '0')},'
        '${ms.toString().padLeft(3, '0')}';
  }

  static String buildTxt(
    List<TranscriptWord> words, {
    String? fallbackText,
    bool includeTimestamps = false,
  }) {
    if (words.isEmpty) return (fallbackText ?? '').trim();
    if (!includeTimestamps) return joinTranscriptWords(words);

    final lines = <String>[];
    final current = <TranscriptWord>[];

    void flush() {
      if (current.isEmpty) return;
      final start = formatClock(current.first.start);
      final text = joinTranscriptWords(current);
      if (text.isNotEmpty) {
        lines.add('[$start] $text');
      }
      current.clear();
    }

    for (final w in words) {
      if (w.text == '\n' || w.text == '\n\n') {
        flush();
        continue;
      }
      current.add(w);
      final endsSentence = RegExp(r'[.؟!?。？！]$').hasMatch(w.text);
      if (endsSentence || current.length >= 16) {
        flush();
      }
    }
    flush();
    return lines.join('\n');
  }

  static String buildSrt(
    List<TranscriptWord> words, {
    bool wordByWord = false,
    int maxCharsPerCue = 48,
    double maxCueDuration = 4.5,
    double pauseBreakSeconds = 0.8,
  }) {
    final clean = words
        .where((w) => w.text.trim().isNotEmpty && w.text != '\n' && w.text != '\n\n')
        .toList();
    if (clean.isEmpty) return '';

    final cues = <_SrtCue>[];

    if (wordByWord) {
      for (final w in clean) {
        final end = w.end > w.start ? w.end : w.start + 0.25;
        cues.add(_SrtCue(start: w.start, end: end, text: w.text.trim()));
      }
    } else {
      final bucket = <TranscriptWord>[];

      void flushBucket() {
        if (bucket.isEmpty) return;
        final text = joinTranscriptWords(bucket);
        if (text.isNotEmpty) {
          final start = bucket.first.start;
          final rawEnd = bucket.last.end;
          final end = rawEnd > start ? rawEnd : start + 0.5;
          cues.add(_SrtCue(start: start, end: end, text: text));
        }
        bucket.clear();
      }

      for (final w in words) {
        if (w.text == '\n' || w.text == '\n\n') {
          flushBucket();
          continue;
        }
        if (w.text.trim().isEmpty) continue;

        if (bucket.isNotEmpty) {
          final gap = w.start - bucket.last.end;
          final projectedText = '${joinTranscriptWords(bucket)} ${w.text}';
          final projectedDur = w.end - bucket.first.start;
          if (gap >= pauseBreakSeconds ||
              projectedText.length > maxCharsPerCue ||
              projectedDur > maxCueDuration) {
            flushBucket();
          }
        }

        bucket.add(w);
        final endsSentence = RegExp(r'[.؟!?。？！]$').hasMatch(w.text);
        if (endsSentence) {
          flushBucket();
        }
      }
      flushBucket();
    }

    final sb = StringBuffer();
    for (int i = 0; i < cues.length; i++) {
      final c = cues[i];
      sb.writeln(i + 1);
      sb.writeln('${formatSrtTime(c.start)} --> ${formatSrtTime(c.end)}');
      sb.writeln(c.text);
      sb.writeln();
    }
    return sb.toString().trimRight();
  }

  static Future<void> copyText(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
  }

  static String _safeBaseName(String title) {
    final cleaned = title
        .replaceAll(RegExp(r'[\\/:*?"<>|\r\n]+'), '_')
        .replaceAll(RegExp(r'\s+'), '_')
        .trim();
    if (cleaned.isEmpty) return 'transcript';
    return cleaned.length > 48 ? cleaned.substring(0, 48) : cleaned;
  }

  static Future<File> writeTempExport({
    required String title,
    required String extension,
    required String content,
  }) async {
    final dir = await getTemporaryDirectory();
    final exportDir = Directory('${dir.path}/exports');
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }
    final ts = DateTime.now().millisecondsSinceEpoch;
    final file = File('${exportDir.path}/${_safeBaseName(title)}_$ts.$extension');
    await file.writeAsString(content, flush: true);
    return file;
  }

  static Future<void> shareTxt({
    required String title,
    required List<TranscriptWord> words,
    String? fallbackText,
    bool includeTimestamps = false,
  }) async {
    final content = buildTxt(
      words,
      fallbackText: fallbackText,
      includeTimestamps: includeTimestamps,
    );
    if (content.isEmpty) return;
    final file = await writeTempExport(
      title: title,
      extension: 'txt',
      content: content,
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/plain')],
        subject: title,
      ),
    );
  }

  static Future<void> shareSrt({
    required String title,
    required List<TranscriptWord> words,
    bool wordByWord = false,
  }) async {
    final content = buildSrt(words, wordByWord: wordByWord);
    if (content.isEmpty) return;
    final file = await writeTempExport(
      title: title,
      extension: 'srt',
      content: content,
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/x-subrip')],
        subject: title,
      ),
    );
  }
}

class _SrtCue {
  final double start;
  final double end;
  final String text;

  const _SrtCue({required this.start, required this.end, required this.text});
}
