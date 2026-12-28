import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../models/asr_models.dart';
import '../services/audio_extractor_service.dart';
import '../services/export_service.dart';
import '../services/history_service.dart';
import '../services/model_manager.dart';
import '../services/tinyasr_engine.dart';
import 'transcript_detail_screen.dart';

enum _BusyStage { idle, downloading, loadingModel, recording, extractingAudio, transcribingFile }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  final _engine = TinyAsrEngine();
  final _models = ModelManager();
  final _extractor = AudioExtractorService();
  final _historyService = HistoryService();
  final _recorder = AudioRecorder();

  final _searchModelsCtrl = TextEditingController();
  final _searchHistoryCtrl = TextEditingController();
  final _transcriptScrollCtrl = ScrollController();

  int _tabIndex = 0;
  AsrSettings _settings = const AsrSettings();
  List<TranscriptRecord> _history = [];
  bool _initializing = true;
  int _installedSizeMb = 0;

  // Busy & progress state
  _BusyStage _stage = _BusyStage.idle;
  double _stageProgress = 0.0;
  String _stageStatusText = '';
  double _fileSpeed = 0.0;
  double _filePosition = 0.0;
  double _fileDuration = 0.0;
  String? _activeFileTitle;
  bool _cancelRequested = false;

  // Model download progress map
  final Map<String, ModelDownloadProgress> _downloadProgress = {};

  // Live & active transcript state
  List<TranscriptWord> _committedWords = [];
  List<TranscriptWord> _partialWords = [];
  List<TranscriptWord> _tailWords = [];
  String _activeTitle = 'تفريغ مباشر';
  TranscriptSourceType _activeSourceType = TranscriptSourceType.mic;
  double _activeDurationSeconds = 0.0;
  bool _showInlineTimestamps = false;

  // Recording state
  StreamSubscription<Uint8List>? _micSub;
  StreamSubscription<EngineEvent>? _engineSub;
  Timer? _recTimer;
  DateTime? _recStartedAt;
  double _recElapsedSec = 0.0;
  double _audioLevel = 0.0;
  final List<double> _waveBars = List<double>.filled(24, 0.08);
  final BytesBuilder _pcmRemainder = BytesBuilder(copy: false);
  bool _micPushing = false;
  final List<Float32List> _micQueue = [];

  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _engineSub = _engine.events.listen(_onEngineEvent);
    _bootstrap();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _recTimer?.cancel();
    _micSub?.cancel();
    _engineSub?.cancel();
    _recorder.dispose();
    _engine.dispose();
    _searchModelsCtrl.dispose();
    _searchHistoryCtrl.dispose();
    _transcriptScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    try {
      _settings = await _historyService.loadSettings();
      _history = await _historyService.loadHistory();
      await _models.refreshInstalled();
      _installedSizeMb = await _models.getInstalledSizeMb();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _initializing = false);

    // If the selected model and VAD are already downloaded, warm them up quietly.
    if (_models.isInstalled(_settings.selectedModelFile) &&
        _models.isInstalled(kSileroVadModel.file)) {
      unawaited(_ensureActiveModelLoaded(silentIfMissing: true));
    }
  }

  bool get _isBusy => _stage != _BusyStage.idle;

  TinyAsrModelPack get _activePack => findModelPack(_settings.selectedModelFile);

  String get _fullTranscriptText {
    final committed = joinTranscriptWords(_committedWords);
    final open = joinTranscriptWords(_partialWords);
    final tail = joinTranscriptWords(_tailWords);
    final parts = [committed, open, tail].where((p) => p.isNotEmpty).toList();
    return parts.join(' ').trim();
  }

  void _toast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: isError ? Theme.of(context).colorScheme.error : null,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  Future<void> _updateSettings(AsrSettings next) async {
    setState(() => _settings = next);
    await _historyService.saveSettings(next);
  }

  void _onEngineEvent(EngineEvent e) {
    if (!mounted) return;
    switch (e.type) {
      case EngineEventType.liveCommit:
        setState(() {
          _committedWords = [..._committedWords, ...e.words];
          _partialWords = [];
          _tailWords = [];
        });
        _scrollTranscriptToBottom();
        break;
      case EngineEventType.liveReplace:
        setState(() {
          _committedWords = List<TranscriptWord>.from(e.words);
          _partialWords = [];
          _tailWords = [];
        });
        _scrollTranscriptToBottom();
        break;
      case EngineEventType.livePartial:
        setState(() {
          _partialWords = e.words;
          _tailWords = e.tailWords;
        });
        _scrollTranscriptToBottom();
        break;
      case EngineEventType.fileWords:
        setState(() {
          if (e.words.isNotEmpty) {
            _committedWords = [..._committedWords, ...e.words];
          }
          if (_stage == _BusyStage.transcribingFile) {
            _stageProgress = e.progress;
            _filePosition = e.positionSeconds;
            _fileSpeed = e.speedFactor;
            final pct = (e.progress * 100).round();
            final speedText = e.speedFactor > 0.2 ? ' • ${e.speedFactor.toStringAsFixed(1)}×' : '';
            _stageStatusText = 'جاري التفريغ محلياً ($pct%)$speedText';
          }
        });
        if (e.words.isNotEmpty) {
          _scrollTranscriptToBottom();
        }
        if (_stage == _BusyStage.transcribingFile) {
          final pct = (e.progress * 100).round();
          unawaited(_extractor.updateForegroundTask(
            title: _activeFileTitle ?? 'تفريغ ملف',
            text: 'جاري التفريغ بدون تشغيل الصوت... $pct%',
            progressPercent: pct,
          ));
        }
        break;
      case EngineEventType.error:
        if (e.message != null && e.message!.isNotEmpty) {
          _toast(e.message!, isError: true);
        }
        break;
      default:
        break;
    }
  }

  void _scrollTranscriptToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_transcriptScrollCtrl.hasClients) return;
      _transcriptScrollCtrl.animateTo(
        _transcriptScrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  Future<bool> _ensureActiveModelLoaded({bool silentIfMissing = false}) async {
    final modelFile = _settings.selectedModelFile;
    if (_engine.isModelLoaded && _engine.loadedModelFile == modelFile) {
      return true;
    }
    if (!_models.isInstalled(modelFile) || !_models.isInstalled(kSileroVadModel.file)) {
      if (!silentIfMissing) {
        await _downloadPackAndLoad(_activePack);
        return _engine.isModelLoaded && _engine.loadedModelFile == modelFile;
      }
      return false;
    }

    setState(() {
      _stage = _BusyStage.loadingModel;
      _stageProgress = 0.0;
      _stageStatusText = 'جاري تجهيز نموذج ${_activePack.titleAr}...';
    });
    try {
      final asrPath = await _models.getModelPath(modelFile);
      final vadPath = await _models.getModelPath(kSileroVadModel.file);
      final paraInstalled = _settings.enableParagraphs && _models.isInstalled(kTinyParModel.file);
      final paraPath = paraInstalled ? await _models.getModelPath(kTinyParModel.file) : null;
      final lidPath =
          _models.isInstalled(kTinyLidModel.file) ? await _models.getModelPath(kTinyLidModel.file) : null;

      await _engine.loadModel(
        modelFile: modelFile,
        asrPath: asrPath,
        vadPath: vadPath,
        paraPath: paraPath,
        lidPath: lidPath,
        threads: _settings.threads,
      );
      return true;
    } catch (e) {
      _toast('تعذر تحميل النموذج: $e', isError: true);
      return false;
    } finally {
      if (mounted && _stage == _BusyStage.loadingModel) {
        setState(() {
          _stage = _BusyStage.idle;
          _stageStatusText = '';
        });
      }
    }
  }

  Future<void> _downloadPackAndLoad(TinyAsrModelPack pack, {bool autoSelect = true}) async {
    if (_downloadProgress.containsKey(pack.file)) return;
    setState(() {
      _stage = _BusyStage.downloading;
      _stageProgress = 0;
      _stageStatusText = 'جاري تحميل ${pack.titleAr}...';
      _downloadProgress[pack.file] = ModelDownloadProgress(
        file: pack.file,
        progress: 0,
        receivedBytes: 0,
        totalBytes: 0,
      );
    });

    try {
      await _models.ensureSupportModels(
        includeParagrapher: true,
        onProgress: (name, p) {
          if (!mounted) return;
          setState(() {
            _downloadProgress[name] = p;
            _stageProgress = p.progress;
            _stageStatusText = p.extracting
                ? 'جاري فك الضغط عن $name...'
                : 'جاري تحميل المكون الأساسي ($name)... ${(p.progress * 100).round()}%';
          });
        },
      );
      _downloadProgress.remove(kSileroVadModel.file);
      _downloadProgress.remove(kTinyParModel.file);

      await _models.downloadModelFile(
        pack.file,
        onProgress: (p) {
          if (!mounted) return;
          setState(() {
            _downloadProgress[pack.file] = p;
            _stageProgress = p.progress;
            final mbRec = (p.receivedBytes / (1024 * 1024)).toStringAsFixed(1);
            final mbTot =
                p.totalBytes > 0 ? (p.totalBytes / (1024 * 1024)).toStringAsFixed(1) : pack.sizeMb.toStringAsFixed(1);
            _stageStatusText = p.extracting
                ? 'جاري فك الضغط وتجهيز النموذج...'
                : 'تحميل ${pack.titleAr}: $mbRec / $mbTot ميجا';
          });
        },
      );

      _installedSizeMb = await _models.getInstalledSizeMb();
      if (mounted) {
        setState(() {
          _downloadProgress.remove(pack.file);
          _stage = _BusyStage.idle;
        });
      }

      if (autoSelect) {
        final langCode = pack.file == _settings.selectedModelFile
            ? _settings.selectedLangCode
            : pack.languages.first.code;
        await _updateSettings(_settings.copyWith(
          selectedModelFile: pack.file,
          selectedLangCode: langCode,
        ));
        await _ensureActiveModelLoaded(silentIfMissing: true);
      }
      _toast('تم تحميل ${pack.titleAr} بنجاح — يعمل الآن بدون إنترنت');
    } catch (e) {
      if (mounted) {
        setState(() {
          _downloadProgress.remove(pack.file);
          _downloadProgress.remove(kSileroVadModel.file);
          _downloadProgress.remove(kTinyParModel.file);
          _stage = _BusyStage.idle;
          _stageStatusText = '';
        });
      }
      _toast('فشل التحميل. تأكد من الاتصال بالإنترنت: $e', isError: true);
    }
  }

  Future<void> _downloadSupportModel(SupportModelFile m) async {
    if (_downloadProgress.containsKey(m.file)) return;
    setState(() {
      _downloadProgress[m.file] = ModelDownloadProgress(
        file: m.file,
        progress: 0,
        receivedBytes: 0,
        totalBytes: 0,
      );
    });
    try {
      await _models.downloadModelFile(
        m.file,
        onProgress: (p) {
          if (!mounted) return;
          setState(() => _downloadProgress[m.file] = p);
        },
      );
      _installedSizeMb = await _models.getInstalledSizeMb();
      _toast('تم تحميل ${m.titleAr}');
    } catch (e) {
      _toast('تعذر تحميل ${m.titleAr}: $e', isError: true);
    } finally {
      if (mounted) {
        setState(() => _downloadProgress.remove(m.file));
      }
    }
  }

  // -------------------------------------------------------------------------
  // Live microphone streaming
  // -------------------------------------------------------------------------

  Future<void> _toggleRecording() async {
    if (_stage == _BusyStage.recording) {
      await _stopRecording();
      return;
    }
    if (_isBusy) return;

    final perm = await Permission.microphone.request();
    if (!perm.isGranted) {
      _toast('يرجى السماح بصلاحية الميكروفون للتسجيل المباشر', isError: true);
      return;
    }

    final ok = await _ensureActiveModelLoaded();
    if (!ok) return;

    try {
      await _engine.startLiveSession(
        langCode: _settings.selectedLangCode,
        beam: _settings.beamWidth,
      );
    } catch (e) {
      _toast('تعذر بدء الجلسة: $e', isError: true);
      return;
    }

    try {
      _pcmRemainder.clear();
      _micQueue.clear();
      final stream = await _recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: 16000,
          numChannels: 1,
          autoGain: true,
          noiseSuppress: true,
          echoCancel: false,
        ),
      );

      setState(() {
        _stage = _BusyStage.recording;
        _stageStatusText = 'جاري الاستماع والتحويل المباشر...';
        _committedWords = [];
        _partialWords = [];
        _tailWords = [];
        _activeSourceType = TranscriptSourceType.mic;
        _activeTitle = 'تسجيل صوتي ${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')}';
        _recStartedAt = DateTime.now();
        _recElapsedSec = 0.0;
        _activeDurationSeconds = 0.0;
      });
      _pulseCtrl.repeat(reverse: true);
      HapticFeedback.mediumImpact();

      _recTimer?.cancel();
      _recTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted || _recStartedAt == null) return;
        setState(() {
          _recElapsedSec = DateTime.now().difference(_recStartedAt!).inMilliseconds / 1000.0;
          _activeDurationSeconds = _recElapsedSec;
        });
      });

      _micSub = stream.listen(
        _onMicBytes,
        onError: (Object err) {
          _toast('خطأ في الميكروفون: $err', isError: true);
          unawaited(_stopRecording());
        },
      );
    } catch (e) {
      await _engine.finishLiveSession().catchError((_) {});
      _toast('تعذر تشغيل الميكروفون: $e', isError: true);
      if (mounted) setState(() => _stage = _BusyStage.idle);
    }
  }

  void _onMicBytes(Uint8List chunk) {
    _pcmRemainder.add(chunk);
    final available = _pcmRemainder.length;
    final sampleCount = available ~/ 2;
    if (sampleCount < 1600) return; // Wait for ~100ms chunks

    final all = _pcmRemainder.takeBytes();
    final usableBytes = sampleCount * 2;
    if (all.length > usableBytes) {
      _pcmRemainder.add(all.sublist(usableBytes));
    }

    final byteData = ByteData.sublistView(all, 0, usableBytes);
    final floats = Float32List(sampleCount);
    double sumSq = 0.0;
    for (int i = 0; i < sampleCount; i++) {
      final s = byteData.getInt16(i * 2, Endian.little) / 32768.0;
      floats[i] = s;
      sumSq += s * s;
    }
    final rms = math.sqrt(sumSq / sampleCount);
    final norm = (rms * 5.2).clamp(0.06, 1.0);
    if (mounted) {
      setState(() {
        _audioLevel = norm;
        _waveBars.removeAt(0);
        _waveBars.add(norm);
      });
    }

    _micQueue.add(floats);
    _drainMicQueue();
  }

  Future<void> _drainMicQueue() async {
    if (_micPushing) return;
    _micPushing = true;
    try {
      while (_micQueue.isNotEmpty) {
        final next = _micQueue.removeAt(0);
        await _engine.pushLivePcm(next);
      }
    } finally {
      _micPushing = false;
    }
  }

  Future<void> _stopRecording() async {
    _pulseCtrl.stop();
    _pulseCtrl.reset();
    _recTimer?.cancel();
    _recTimer = null;
    await _micSub?.cancel();
    _micSub = null;
    try {
      await _recorder.stop();
    } catch (_) {}
    HapticFeedback.lightImpact();

    setState(() {
      _stageStatusText = 'جاري تحسين النص وتقسيم الفقرات...';
      _audioLevel = 0.0;
    });

    // Wait briefly for remaining queued PCM chunks to push.
    while (_micPushing || _micQueue.isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }

    try {
      await _engine.finishLiveSession();
    } catch (e) {
      _toast('خطأ أثناء إنهاء الجلسة: $e', isError: true);
    }

    final finalWords = List<TranscriptWord>.from(_committedWords);
    final fullText = joinTranscriptWords(finalWords);

    if (mounted) {
      setState(() {
        _stage = _BusyStage.idle;
        _stageStatusText = '';
        _partialWords = [];
        _tailWords = [];
        _waveBars.fillRange(0, _waveBars.length, 0.08);
      });
    }

    if (fullText.isNotEmpty) {
      await _saveCurrentRecord(
        title: _activeTitle,
        words: finalWords,
        durationSeconds: _activeDurationSeconds,
        sourceType: TranscriptSourceType.mic,
      );
      if (_settings.autoCopyOnFinish) {
        await ExportService.copyText(fullText);
        _toast('تم الحفظ ونسخ النص تلقائياً');
      } else {
        _toast('تم حفظ التفريغ في السجل');
      }
    }
  }

  // -------------------------------------------------------------------------
  // Silent background audio/video file transcription
  // -------------------------------------------------------------------------

  Future<void> _pickAndTranscribeMedia() async {
    if (_isBusy) return;

    final picked = await FilePicker.pickFile(
      dialogTitle: 'اختر ملف صوت أو فيديو',
      type: FileType.custom,
      allowedExtensions: [
        'mp3', 'wav', 'm4a', 'aac', 'ogg', 'opus', 'flac', 'wma', 'amr', '3gp',
        'mp4', 'mkv', 'mov', 'webm', 'avi', 'm4v', 'ts',
      ],
    );
    if (picked == null) return;

    // On Android prefer content:// URI (zero copy!), fallback to file path.
    final source = picked.uri.toString();
    if (source.isEmpty) {
      _toast('تعذر الوصول للملف المختار', isError: true);
      return;
    }

    final ok = await _ensureActiveModelLoaded();
    if (!ok) return;

    // Ask notification permission softly on Android 13+ for silent bg progress.
    if (Platform.isAndroid) {
      unawaited(Permission.notification.request());
    }

    _cancelRequested = false;
    final tmpDir = await getTemporaryDirectory();
    final pcmFile = File('${tmpDir.path}/silent_extract_${DateTime.now().millisecondsSinceEpoch}.f32');

    String title = picked.name;
    double durationSec = 0.0;
    bool isVideo = false;
    try {
      final info = await _extractor.getMediaInfo(source);
      if (info.title.isNotEmpty) title = info.title;
      durationSec = info.durationSeconds;
      isVideo = info.hasVideo;
    } catch (e) {
      _toast('تعذر قراءة الملف: $e', isError: true);
      return;
    }

    setState(() {
      _stage = _BusyStage.extractingAudio;
      _stageProgress = 0.0;
      _filePosition = 0.0;
      _fileSpeed = 0.0;
      _fileDuration = durationSec;
      _activeFileTitle = title;
      _activeTitle = title;
      _activeSourceType = isVideo ? TranscriptSourceType.videoFile : TranscriptSourceType.audioFile;
      _activeDurationSeconds = durationSec;
      _committedWords = [];
      _partialWords = [];
      _tailWords = [];
      _stageStatusText = isVideo
          ? 'جاري استخراج صوت الفيديو بصمت (بدون تشغيل السماعات)...'
          : 'جاري فك ترميز الملف الصوتي بصمت...';
    });

    await _extractor.startForegroundTask(
      title: title,
      text: isVideo ? 'استخراج صوت الفيديو بصمت في الخلفية...' : 'تجهيز الصوت للتفريغ...',
    );

    try {
      final extractedDuration = await _extractor.extractToPcm16kMonoFloat(
        source: source,
        outputPath: pcmFile.path,
        onProgress: (p) {
          if (!mounted || _stage != _BusyStage.extractingAudio) return;
          final pct = (p * 100).round();
          setState(() {
            _stageProgress = p;
            _stageStatusText = isVideo
                ? 'استخراج صوت الفيديو بصمت ($pct%) — السماعات مغلقة'
                : 'فك ترميز الصوت بصمت ($pct%)';
          });
          unawaited(_extractor.updateForegroundTask(
            title: title,
            text: isVideo ? 'استخراج الصوت بصمت... $pct%' : 'تجهيز الصوت... $pct%',
            progressPercent: pct,
          ));
        },
      );

      if (_cancelRequested) {
        _toast('تم إلغاء العملية');
        return;
      }

      if (extractedDuration > 0) {
        durationSec = extractedDuration;
      }

      setState(() {
        _stage = _BusyStage.transcribingFile;
        _stageProgress = 0.0;
        _fileDuration = durationSec;
        _activeDurationSeconds = durationSec;
        _stageStatusText = 'جاري التفريغ محلياً (0%)';
      });

      final words = await _engine.transcribePcmFile(
        pcmPath: pcmFile.path,
        langCode: _settings.selectedLangCode,
        beam: _settings.beamWidth,
        title: title,
      );

      if (_cancelRequested) {
        _toast('تم إلغاء التفريغ');
        return;
      }

      final fullText = joinTranscriptWords(words);
      if (fullText.isNotEmpty) {
        setState(() => _committedWords = words);
        await _saveCurrentRecord(
          title: title,
          words: words,
          durationSeconds: durationSec,
          sourceType: _activeSourceType,
        );
        if (_settings.autoCopyOnFinish) {
          await ExportService.copyText(fullText);
          _toast('اكتمل التفريغ وتم النسخ والحفظ في السجل');
        } else {
          _toast('اكتمل تفريغ الملف وتم حفظه في السجل');
        }
      } else {
        _toast('لم يتم اكتشاف كلام واضح في الملف');
      }
    } catch (e) {
      if (!_cancelRequested) {
        _toast('خطأ أثناء معالجة الملف: $e', isError: true);
      }
    } finally {
      await _extractor.stopForegroundTask();
      try {
        if (await pcmFile.exists()) await pcmFile.delete();
      } catch (_) {}
      if (mounted) {
        setState(() {
          _stage = _BusyStage.idle;
          _stageStatusText = '';
          _stageProgress = 0.0;
        });
      }
    }
  }

  Future<void> _cancelActiveJob() async {
    _cancelRequested = true;
    if (_stage == _BusyStage.extractingAudio) {
      await _extractor.cancelExtraction();
    } else if (_stage == _BusyStage.transcribingFile) {
      _engine.cancelFileTranscription();
    }
  }

  Future<void> _saveCurrentRecord({
    required String title,
    required List<TranscriptWord> words,
    required double durationSeconds,
    required TranscriptSourceType sourceType,
  }) async {
    final fullText = joinTranscriptWords(words);
    if (fullText.isEmpty) return;
    final rec = TranscriptRecord(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: title,
      modelFile: _settings.selectedModelFile,
      languageCode: _settings.selectedLangCode,
      createdAt: DateTime.now(),
      durationSeconds: durationSeconds,
      sourceType: sourceType,
      words: words,
      fullText: fullText,
    );
    setState(() => _history = [rec, ..._history]);
    await _historyService.saveHistory(_history);
  }

  Future<void> _deleteHistoryItem(String id) async {
    setState(() => _history.removeWhere((r) => r.id == id));
    await _historyService.saveHistory(_history);
  }

  Future<void> _selectLanguage(TinyAsrModelPack pack, String langCode) async {
    if (_isBusy) {
      _toast('يرجى إيقاف العملية الحالية أولاً');
      return;
    }
    await _updateSettings(_settings.copyWith(
      selectedModelFile: pack.file,
      selectedLangCode: langCode,
    ));
    if (_models.isInstalled(pack.file) && _models.isInstalled(kSileroVadModel.file)) {
      await _ensureActiveModelLoaded(silentIfMissing: true);
    }
  }

  void _showLanguageSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final installedPacks = kTinyAsrModels.where((p) => _models.isInstalled(p.file)).toList();
        final allPacks = [
          ...installedPacks,
          ...kTinyAsrModels.where((p) => !_models.isInstalled(p.file)),
        ];
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          builder: (_, ctrl) => ListView(
            controller: ctrl,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Text(
                'اختر اللغة أو اللهجة',
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'كل نموذج يعمل محلياً على الجهاز بعد تحميله لمرة واحدة.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              ...allPacks.map((pack) {
                final isInstalled = _models.isInstalled(pack.file);
                final isSelected = pack.file == _settings.selectedModelFile;
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  color: isSelected
                      ? Theme.of(ctx).colorScheme.primaryContainer.withValues(alpha: 0.45)
                      : Theme.of(ctx).colorScheme.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                pack.titleAr,
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                            ),
                            if (isInstalled)
                              Chip(
                                label: const Text('جاهز', style: TextStyle(fontSize: 11)),
                                visualDensity: VisualDensity.compact,
                                side: BorderSide.none,
                                backgroundColor: Theme.of(ctx).colorScheme.primaryContainer,
                              )
                            else
                              TextButton.icon(
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  _downloadPackAndLoad(pack);
                                },
                                icon: const Icon(Icons.download_rounded, size: 17),
                                label: Text('${pack.sizeMb.toStringAsFixed(0)} MB'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: pack.languages.map((lang) {
                            final selected = isSelected && lang.code == _settings.selectedLangCode;
                            return ChoiceChip(
                              label: Text(lang.labelAr),
                              selected: selected,
                              onSelected: (_) async {
                                Navigator.pop(ctx);
                                await _selectLanguage(pack, lang.code);
                                if (!isInstalled) {
                                  await _downloadPackAndLoad(pack);
                                }
                              },
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  // -------------------------------------------------------------------------
  // UI Builders
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (_initializing) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.graphic_eq_rounded,
                size: 20,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('صوت إلى نص', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                Text(
                  'محلي 100% • TinyASR',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: ActionChip(
              avatar: Icon(
                _models.isInstalled(_settings.selectedModelFile)
                    ? Icons.offline_pin_rounded
                    : Icons.cloud_download_outlined,
                size: 16,
              ),
              label: Text(
                findLanguageLabelAr(_settings.selectedLangCode).replaceFirst('العربية • ', ''),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              onPressed: _showLanguageSheet,
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _tabIndex,
        children: [
          _buildTranscribeTab(context),
          _buildHistoryTab(context),
          _buildModelsTab(context),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.mic_none_rounded),
            selectedIcon: Icon(Icons.mic_rounded),
            label: 'التحويل',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_rounded),
            selectedIcon: Icon(Icons.history_rounded),
            label: 'السجل',
          ),
          NavigationDestination(
            icon: Icon(Icons.tune_rounded),
            selectedIcon: Icon(Icons.tune_rounded),
            label: 'النماذج',
          ),
        ],
      ),
    );
  }

  Widget _buildTranscribeTab(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pack = _activePack;
    final isInstalled = _models.isInstalled(pack.file) && _models.isInstalled(kSileroVadModel.file);
    final isRecording = _stage == _BusyStage.recording;
    final isProcessingFile =
        _stage == _BusyStage.extractingAudio || _stage == _BusyStage.transcribingFile;
    final hasText = _fullTranscriptText.isNotEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      children: [
        // Arabic Dialect / Language Quick Strip
        if (pack.languages.length > 1) ...[
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: pack.languages.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final lang = pack.languages[i];
                final selected = lang.code == _settings.selectedLangCode;
                return ChoiceChip(
                  label: Text(lang.labelAr),
                  selected: selected,
                  visualDensity: VisualDensity.compact,
                  onSelected: _isBusy ? null : (_) => _selectLanguage(pack, lang.code),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
        ],

        // First-time model download prompt
        if (!isInstalled && _stage != _BusyStage.downloading)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  scheme.primaryContainer,
                  scheme.secondaryContainer.withValues(alpha: 0.7),
                ],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.download_for_offline_rounded, color: scheme.onPrimaryContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'تحميل ${pack.titleAr} (~${pack.sizeMb.toStringAsFixed(0)} ميجا)',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'يتم التحميل لمرة واحدة فقط، وبعدها يعمل التطبيق بالكامل بدون إنترنت وبدون إرسال أي صوت خارج جهازك.',
                  style: TextStyle(fontSize: 13, color: scheme.onPrimaryContainer.withValues(alpha: 0.85)),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => _downloadPackAndLoad(pack),
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('تحميل وتفعيل الآن'),
                ),
              ],
            ),
          ),

        // Hero Controls Card (Live Mic + Silent Video/Audio Upload)
        Container(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
          ),
          child: Column(
            children: [
              // Animated waveform strip during recording
              SizedBox(
                height: 38,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: _waveBars.map((level) {
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 90),
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      width: 4,
                      height: isRecording ? (6 + level * 30) : 6,
                      decoration: BoxDecoration(
                        color: isRecording
                            ? scheme.error
                            : scheme.primary.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 12),

              // Big Record/Stop button
              GestureDetector(
                onTap: (_isBusy && !isRecording) ? null : _toggleRecording,
                child: AnimatedBuilder(
                  animation: _pulseCtrl,
                  builder: (context, child) {
                    final scale = isRecording ? 1.0 + (_pulseCtrl.value * 0.08) : 1.0;
                    return Transform.scale(
                      scale: scale,
                      child: Container(
                        width: 82,
                        height: 82,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isRecording
                              ? scheme.error
                              : (_isBusy ? scheme.surfaceContainerHighest : scheme.primary),
                          boxShadow: [
                            BoxShadow(
                              color: (isRecording ? scheme.error : scheme.primary)
                                  .withValues(alpha: isRecording ? 0.42 : 0.25),
                              blurRadius: isRecording ? 22 : 14,
                              spreadRadius: isRecording ? 4 : 1,
                            ),
                          ],
                        ),
                        child: Icon(
                          isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                          color: isRecording ? scheme.onError : scheme.onPrimary,
                          size: 38,
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),

              Text(
                isRecording
                    ? 'جاري التسجيل • ${ExportService.formatClock(_recElapsedSec)}'
                    : (_stage == _BusyStage.idle
                        ? 'اضغط للتسجيل والكتابة الفورية'
                        : _stageStatusText),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                  color: isRecording ? scheme.error : scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (isRecording && _audioLevel > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    'يتوقف ويحسّن النص تلقائياً بالفقرات عند الضغط على إيقاف',
                    style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                  ),
                ),

              // Active progress bar (download / load / extract / transcribe)
              if (_stage == _BusyStage.downloading ||
                  _stage == _BusyStage.loadingModel ||
                  isProcessingFile) ...[
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    minHeight: 8,
                    value: _stage == _BusyStage.loadingModel ? null : _stageProgress.clamp(0.0, 1.0),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (isProcessingFile && _fileDuration > 0)
                      Expanded(
                        child: Text(
                          '${ExportService.formatClock(_filePosition)} / ${ExportService.formatClock(_fileDuration)}'
                          '${_fileSpeed > 0.2 ? '  •  ${_fileSpeed.toStringAsFixed(1)}×' : ''}',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      )
                    else
                      const Spacer(),
                    if (isProcessingFile)
                      TextButton.icon(
                        onPressed: _cancelActiveJob,
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: const Text('إلغاء'),
                        style: TextButton.styleFrom(
                          foregroundColor: scheme.error,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                  ],
                ),
              ],

              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 14),

              // Pick Audio / Video silently button
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: _isBusy ? null : _pickAndTranscribeMedia,
                  icon: const Icon(Icons.video_file_outlined),
                  label: const Text('تفريغ ملف صوت أو فيديو'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.volume_off_rounded, size: 14, color: scheme.primary),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      'يستخرج صوت الفيديو في الخلفية بدون تشغيل السماعات الخارجية',
                      style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Transcript Output Card
        Container(
          constraints: const BoxConstraints(minHeight: 220, maxHeight: 420),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: Row(
                  children: [
                    Icon(
                      _activeSourceType == TranscriptSourceType.videoFile
                          ? Icons.videocam_outlined
                          : _activeSourceType == TranscriptSourceType.audioFile
                              ? Icons.audio_file_outlined
                              : Icons.article_outlined,
                      size: 18,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        hasText ? _activeTitle : 'النص المُفرّغ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                    if (hasText) ...[
                      IconButton(
                        tooltip: 'عرض التوقيت',
                        visualDensity: VisualDensity.compact,
                        isSelected: _showInlineTimestamps,
                        icon: const Icon(Icons.timer_outlined, size: 19),
                        selectedIcon: Icon(Icons.timer_rounded, size: 19, color: scheme.primary),
                        onPressed: () =>
                            setState(() => _showInlineTimestamps = !_showInlineTimestamps),
                      ),
                      IconButton(
                        tooltip: 'مسح النص',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                        onPressed: _isBusy
                            ? null
                            : () => setState(() {
                                  _committedWords = [];
                                  _partialWords = [];
                                  _tailWords = [];
                                }),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  controller: _transcriptScrollCtrl,
                  padding: const EdgeInsets.all(16),
                  child: hasText
                      ? (_showInlineTimestamps
                          ? _buildInlineTimedWords(scheme)
                          : _buildLiveTranscriptRichText(scheme))
                      : Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 34),
                            child: Column(
                              children: [
                                Icon(
                                  Icons.subtitles_outlined,
                                  size: 36,
                                  color: scheme.outline.withValues(alpha: 0.6),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'سيظهر النص هنا فوراً أثناء الكلام\nأو بعد اختيار ملف صوت / فيديو.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: scheme.onSurfaceVariant, height: 1.5),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
              ),
              if (hasText) ...[
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            await ExportService.copyText(_fullTranscriptText);
                            _toast('تم نسخ النص');
                          },
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          label: const Text('نسخ'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => ExportService.shareTxt(
                          title: _activeTitle,
                          words: _committedWords,
                          fallbackText: _fullTranscriptText,
                          includeTimestamps: _settings.includeTimestampsInTxt,
                        ),
                        icon: const Icon(Icons.description_outlined, size: 18),
                        label: const Text('TXT'),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _committedWords.isEmpty
                            ? null
                            : () => ExportService.shareSrt(
                                  title: _activeTitle,
                                  words: _committedWords,
                                  wordByWord: _settings.wordByWordSrt,
                                ),
                        icon: const Icon(Icons.subtitles_outlined, size: 18),
                        label: const Text('SRT'),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLiveTranscriptRichText(ColorScheme scheme) {
    final committed = joinTranscriptWords(_committedWords);
    final open = joinTranscriptWords(_partialWords);
    final tail = joinTranscriptWords(_tailWords);

    return SizedBox(
      width: double.infinity,
      child: SelectableText.rich(
        TextSpan(
          style: TextStyle(fontSize: 17, height: 1.85, color: scheme.onSurface),
          children: [
            if (committed.isNotEmpty) TextSpan(text: committed),
            if (open.isNotEmpty)
              TextSpan(
                text: committed.isNotEmpty ? ' $open' : open,
                style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w500),
              ),
            if (tail.isNotEmpty)
              TextSpan(
                text: (committed.isNotEmpty || open.isNotEmpty) ? ' $tail' : tail,
                style: TextStyle(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                  fontStyle: FontStyle.italic,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInlineTimedWords(ColorScheme scheme) {
    final clean = _committedWords
        .where((w) => w.text.trim().isNotEmpty && w.text != '\n' && w.text != '\n\n')
        .toList();
    return SizedBox(
      width: double.infinity,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: clean.map((w) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${w.text}  ${ExportService.formatClock(w.start)}',
              style: TextStyle(fontSize: 13.5, color: scheme.onSurface),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildHistoryTab(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final query = _searchHistoryCtrl.text.trim().toLowerCase();
    final items = query.isEmpty
        ? _history
        : _history
            .where((r) =>
                r.title.toLowerCase().contains(query) || r.fullText.toLowerCase().contains(query))
            .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: TextField(
            controller: _searchHistoryCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'ابحث في سجل التفريغات...',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: scheme.surfaceContainerLow,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.history_toggle_off_rounded,
                          size: 48, color: scheme.outline.withValues(alpha: 0.5)),
                      const SizedBox(height: 10),
                      Text(
                        query.isEmpty ? 'لا توجد تفريغات محفوظة بعد.' : 'لا توجد نتائج مطابقة.',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final rec = items[i];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      color: scheme.surfaceContainerLow,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => TranscriptDetailScreen(
                                record: rec,
                                wordByWordSrt: _settings.wordByWordSrt,
                                includeTimestampsInTxt: _settings.includeTimestampsInTxt,
                                onDelete: () => _deleteHistoryItem(rec.id),
                              ),
                            ),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    rec.sourceType == TranscriptSourceType.videoFile
                                        ? Icons.videocam_outlined
                                        : rec.sourceType == TranscriptSourceType.audioFile
                                            ? Icons.audio_file_outlined
                                            : Icons.mic_none_rounded,
                                    size: 19,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      rec.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold, fontSize: 14.5),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'نسخ',
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.copy_rounded, size: 18),
                                    onPressed: () async {
                                      await ExportService.copyText(rec.fullText);
                                      _toast('تم النسخ');
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                rec.fullText,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.5),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Text(
                                    findLanguageLabelAr(rec.languageCode),
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        color: scheme.primary,
                                        fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '${ExportService.formatClock(rec.durationSeconds)} • ${rec.wordCount} كلمة',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: scheme.onSurfaceVariant,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildModelsTab(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final query = _searchModelsCtrl.text.trim().toLowerCase();
    final filteredPacks = query.isEmpty
        ? kTinyAsrModels
        : kTinyAsrModels
            .where((p) =>
                p.titleAr.toLowerCase().contains(query) ||
                p.titleEn.toLowerCase().contains(query) ||
                p.languages.any((l) =>
                    l.labelAr.toLowerCase().contains(query) ||
                    l.code.toLowerCase().contains(query)))
            .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
      children: [
        // Storage overview
        Card(
          color: scheme.primaryContainer.withValues(alpha: 0.45),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.storage_rounded, color: scheme.primary, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('النماذج المحفوظة على الجهاز',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      const SizedBox(height: 2),
                      Text(
                        '${_models.installedFiles.length} ملف • $_installedSizeMb ميجابايت • يعمل بدون إنترنت',
                        style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Settings Card
        Text('إعدادات المحرك والتصدير',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Card(
          color: scheme.surfaceContainerLow,
          child: Column(
            children: [
              ListTile(
                title: const Text('دقة الفحص النهائي (Beam Width)'),
                subtitle: Text(
                  _settings.beamWidth == 1
                      ? 'سريع جداً (1 - Greedy)'
                      : _settings.beamWidth == 2
                          ? 'متوازن (2)'
                          : 'أعلى دقة (4 - الافتراضي)',
                ),
                trailing: DropdownButton<int>(
                  value: [1, 2, 4].contains(_settings.beamWidth) ? _settings.beamWidth : 4,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('1 سريع')),
                    DropdownMenuItem(value: 2, child: Text('2 متوازن')),
                    DropdownMenuItem(value: 4, child: Text('4 دقيق')),
                  ],
                  onChanged: (v) {
                    if (v != null) _updateSettings(_settings.copyWith(beamWidth: v));
                  },
                ),
              ),
              const Divider(height: 1),
              ListTile(
                title: const Text('عدد الأنوية (Threads)'),
                subtitle: Text('${_settings.threads} أنوية للمعالجة المحلية'),
                trailing: DropdownButton<int>(
                  value: _settings.threads.clamp(1, 6),
                  underline: const SizedBox.shrink(),
                  items: [1, 2, 3, 4, 6]
                      .map((n) => DropdownMenuItem(value: n, child: Text('$n')))
                      .toList(),
                  onChanged: (v) async {
                    if (v != null) {
                      await _updateSettings(_settings.copyWith(threads: v));
                      await _engine.setThreads(v);
                    }
                  },
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('تنظيم الفقرات تلقائياً (tinypar)'),
                subtitle: const Text('يقسم النصوص الطويلة إلى فقرات واضحة'),
                value: _settings.enableParagraphs,
                onChanged: (v) => _updateSettings(_settings.copyWith(enableParagraphs: v)),
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('نسخ النص تلقائياً بعد الانتهاء'),
                value: _settings.autoCopyOnFinish,
                onChanged: (v) => _updateSettings(_settings.copyWith(autoCopyOnFinish: v)),
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('ترجمة SRT كلمة بكلمة'),
                subtitle: const Text('بدلاً من تجميع الجمل في أسطر عادية'),
                value: _settings.wordByWordSrt,
                onChanged: (v) => _updateSettings(_settings.copyWith(wordByWordSrt: v)),
              ),
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('إضافة التوقيت في ملف TXT'),
                value: _settings.includeTimestampsInTxt,
                onChanged: (v) => _updateSettings(_settings.copyWith(includeTimestampsInTxt: v)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Support Models
        Text('المكونات الأساسية',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ...kSupportModels.map((m) {
          final installed = _models.isInstalled(m.file);
          final dl = _downloadProgress[m.file];
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            color: scheme.surfaceContainerLow,
            child: ListTile(
              title: Text(m.titleAr, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: dl != null
                  ? Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: LinearProgressIndicator(value: dl.progress),
                    )
                  : Text('${m.descriptionAr} • ${m.sizeMb} MB'),
              trailing: installed
                  ? Icon(Icons.check_circle_rounded, color: scheme.primary)
                  : IconButton(
                      icon: const Icon(Icons.download_rounded),
                      onPressed: dl != null ? null : () => _downloadSupportModel(m),
                    ),
            ),
          );
        }),

        const SizedBox(height: 16),
        Text('حزم اللغات (75 لغة)',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        TextField(
          controller: _searchModelsCtrl,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'ابحث عن لغة (مثلاً: العربية، الإنجليزية، الفرنسية)...',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: scheme.surfaceContainerLow,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
          ),
        ),
        const SizedBox(height: 10),

        ...filteredPacks.map((pack) {
          final installed = _models.isInstalled(pack.file);
          final isActive = pack.file == _settings.selectedModelFile;
          final dl = _downloadProgress[pack.file];
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            color: isActive
                ? scheme.primaryContainer.withValues(alpha: 0.35)
                : scheme.surfaceContainerLow,
            child: ListTile(
              title: Text(pack.titleAr, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: dl != null
                  ? Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: LinearProgressIndicator(value: dl.progress),
                    )
                  : Text('${pack.sizeMb.toStringAsFixed(1)} MB • ${pack.titleEn}'),
              trailing: installed
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isActive)
                          Icon(Icons.check_circle_rounded, color: scheme.primary)
                        else
                          TextButton(
                            onPressed: _isBusy
                                ? null
                                : () => _selectLanguage(pack, pack.languages.first.code),
                            child: const Text('تفعيل'),
                          ),
                        IconButton(
                          tooltip: 'حذف النموذج',
                          icon: const Icon(Icons.delete_outline_rounded, size: 20),
                          onPressed: _isBusy
                              ? null
                              : () async {
                                  await _models.deleteModel(pack.file);
                                  _installedSizeMb = await _models.getInstalledSizeMb();
                                  if (mounted) setState(() {});
                                  _toast('تم حذف ${pack.titleAr}');
                                },
                        ),
                      ],
                    )
                  : IconButton(
                      tooltip: 'تحميل',
                      icon: const Icon(Icons.download_rounded),
                      onPressed: dl != null ? null : () => _downloadPackAndLoad(pack),
                    ),
            ),
          );
        }),

        const SizedBox(height: 18),
        Card(
          color: scheme.surfaceContainerLow,
          child: const Padding(
            padding: EdgeInsets.all(14),
            child: Text(
              'يعتمد هذا التطبيق على مكتبة ونماذج tinyasr المفتوحة المصدر (dkaraush/tinyasr) المرخصة بموجب GPL-3.0-or-later، وكاشف الصوت Silero VAD (MIT). جميع عمليات تحويل الصوت إلى نص تتم محلياً بالكامل على جهازك دون إرسال أي تسجيلات إلى الإنترنت.',
              style: TextStyle(fontSize: 12, height: 1.6),
            ),
          ),
        ),
      ],
    );
  }
}
