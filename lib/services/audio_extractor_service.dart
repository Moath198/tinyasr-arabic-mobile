import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

class MediaExtractInfo {
  final String title;
  final double durationSeconds;
  final int sampleRate;
  final int channelCount;
  final bool hasVideo;

  const MediaExtractInfo({
    required this.title,
    required this.durationSeconds,
    required this.sampleRate,
    required this.channelCount,
    required this.hasVideo,
  });

  factory MediaExtractInfo.fromMap(Map<dynamic, dynamic> map) {
    return MediaExtractInfo(
      title: (map['title'] as String?) ?? 'ملف صوتي',
      durationSeconds: ((map['durationMs'] as num?) ?? 0).toDouble() / 1000.0,
      sampleRate: ((map['sampleRate'] as num?) ?? 16000).toInt(),
      channelCount: ((map['channelCount'] as num?) ?? 1).toInt(),
      hasVideo: (map['hasVideo'] as bool?) ?? false,
    );
  }
}

class AudioExtractorService {
  static const _methodChannel = MethodChannel('com.tinyasr.app/audio_extractor');
  static const _progressChannel = EventChannel('com.tinyasr.app/audio_extractor_progress');

  StreamSubscription<dynamic>? _progressSub;

  Future<MediaExtractInfo> getMediaInfo(String source) async {
    final res = await _methodChannel.invokeMapMethod<String, dynamic>(
      'getMediaInfo',
      {'source': source},
    );
    return MediaExtractInfo.fromMap(res ?? const {});
  }

  /// Extracts & decodes the audio track of an audio or video file silently
  /// into mono 16 kHz Float32 little-endian PCM on disk, WITHOUT playing
  /// anything through the device speakers.
  Future<double> extractToPcm16kMonoFloat({
    required String source,
    required String outputPath,
    required void Function(double progress) onProgress,
  }) async {
    await _progressSub?.cancel();
    _progressSub = _progressChannel.receiveBroadcastStream().listen((dynamic event) {
      if (event is Map) {
        final p = ((event['progress'] as num?) ?? 0).toDouble().clamp(0.0, 1.0);
        onProgress(p);
      }
    });

    try {
      final res = await _methodChannel.invokeMapMethod<String, dynamic>(
        'extractToPcmFile',
        {
          'source': source,
          'outputPath': outputPath,
        },
      );
      return ((res?['durationMs'] as num?) ?? 0).toDouble() / 1000.0;
    } finally {
      await _progressSub?.cancel();
      _progressSub = null;
    }
  }

  Future<void> cancelExtraction() async {
    try {
      await _methodChannel.invokeMethod<void>('cancelExtraction');
    } catch (_) {}
  }

  Future<void> startForegroundTask({
    required String title,
    required String text,
  }) async {
    if (!Platform.isAndroid) return;
    try {
      await _methodChannel.invokeMethod<void>('startForegroundTask', {
        'title': title,
        'text': text,
      });
    } catch (_) {}
  }

  Future<void> updateForegroundTask({
    required String title,
    required String text,
    required int progressPercent,
  }) async {
    if (!Platform.isAndroid) return;
    try {
      await _methodChannel.invokeMethod<void>('updateForegroundTask', {
        'title': title,
        'text': text,
        'progress': progressPercent.clamp(0, 100),
      });
    } catch (_) {}
  }

  Future<void> stopForegroundTask() async {
    if (!Platform.isAndroid) return;
    try {
      await _methodChannel.invokeMethod<void>('stopForegroundTask');
    } catch (_) {}
  }
}
