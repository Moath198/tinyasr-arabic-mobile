// ignore_for_file: library_private_types_in_public_api
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

final class TinyAsrModelsHandle extends Opaque {}

final class TinyAsrSessionHandle extends Opaque {}

final class TinyAsrFileHandle extends Opaque {}

final class TinyLidModelHandle extends Opaque {}

typedef _VersionC = Uint32 Function();
typedef _VersionDart = int Function();

typedef _LoadFileC = Pointer<TinyAsrModelsHandle> Function(
  Pointer<Utf8> asrPath,
  Pointer<Utf8> vadPath,
  Pointer<Utf8> err,
  Size errLen,
);
typedef _LoadFileDart = Pointer<TinyAsrModelsHandle> Function(
  Pointer<Utf8> asrPath,
  Pointer<Utf8> vadPath,
  Pointer<Utf8> err,
  int errLen,
);

typedef _SetParaFileC = Int32 Function(
  Pointer<TinyAsrModelsHandle> m,
  Pointer<Utf8> paraPath,
  Pointer<Utf8> err,
  Size errLen,
);
typedef _SetParaFileDart = int Function(
  Pointer<TinyAsrModelsHandle> m,
  Pointer<Utf8> paraPath,
  Pointer<Utf8> err,
  int errLen,
);

typedef _FreeModelsC = Void Function(Pointer<TinyAsrModelsHandle> m);
typedef _FreeModelsDart = void Function(Pointer<TinyAsrModelsHandle> m);

typedef _SetThreadsC = Void Function(Pointer<TinyAsrModelsHandle> m, Uint32 threads);
typedef _SetThreadsDart = void Function(Pointer<TinyAsrModelsHandle> m, int threads);

typedef _LangCountC = Uint32 Function(Pointer<TinyAsrModelsHandle> m);
typedef _LangCountDart = int Function(Pointer<TinyAsrModelsHandle> m);

typedef _LangAtC = Pointer<Utf8> Function(Pointer<TinyAsrModelsHandle> m, Uint32 i);
typedef _LangAtDart = Pointer<Utf8> Function(Pointer<TinyAsrModelsHandle> m, int i);

typedef _SessionNewC = Pointer<TinyAsrSessionHandle> Function(
  Pointer<TinyAsrModelsHandle> m,
  Pointer<Utf8> lang,
  Pointer<Void> clockFn,
  Uint32 beam,
  Int32 lowCpu,
  Pointer<Utf8> err,
  Size errLen,
);
typedef _SessionNewDart = Pointer<TinyAsrSessionHandle> Function(
  Pointer<TinyAsrModelsHandle> m,
  Pointer<Utf8> lang,
  Pointer<Void> clockFn,
  int beam,
  int lowCpu,
  Pointer<Utf8> err,
  int errLen,
);

typedef _SessionPushC = Pointer<Utf8> Function(
  Pointer<TinyAsrSessionHandle> s,
  Pointer<Float> pcm,
  Size n,
);
typedef _SessionPushDart = Pointer<Utf8> Function(
  Pointer<TinyAsrSessionHandle> s,
  Pointer<Float> pcm,
  int n,
);

typedef _SessionFinishC = Pointer<Utf8> Function(Pointer<TinyAsrSessionHandle> s);
typedef _SessionFinishDart = Pointer<Utf8> Function(Pointer<TinyAsrSessionHandle> s);

typedef _SessionFreeC = Void Function(Pointer<TinyAsrSessionHandle> s);
typedef _SessionFreeDart = void Function(Pointer<TinyAsrSessionHandle> s);

typedef _FileNewC = Pointer<TinyAsrFileHandle> Function(
  Pointer<TinyAsrModelsHandle> m,
  Pointer<Utf8> lang,
  Uint32 beam,
  Pointer<Utf8> err,
  Size errLen,
);
typedef _FileNewDart = Pointer<TinyAsrFileHandle> Function(
  Pointer<TinyAsrModelsHandle> m,
  Pointer<Utf8> lang,
  int beam,
  Pointer<Utf8> err,
  int errLen,
);

typedef _FilePushC = Void Function(
  Pointer<TinyAsrFileHandle> f,
  Pointer<Float> pcm,
  Size n,
);
typedef _FilePushDart = void Function(
  Pointer<TinyAsrFileHandle> f,
  Pointer<Float> pcm,
  int n,
);

typedef _FileFinishC = Void Function(Pointer<TinyAsrFileHandle> f);
typedef _FileFinishDart = void Function(Pointer<TinyAsrFileHandle> f);

typedef _FileNextC = Pointer<Utf8> Function(Pointer<TinyAsrFileHandle> f);
typedef _FileNextDart = Pointer<Utf8> Function(Pointer<TinyAsrFileHandle> f);

typedef _FileProgressC = Float Function(Pointer<TinyAsrFileHandle> f);
typedef _FileProgressDart = double Function(Pointer<TinyAsrFileHandle> f);

typedef _FileFreeC = Void Function(Pointer<TinyAsrFileHandle> f);
typedef _FileFreeDart = void Function(Pointer<TinyAsrFileHandle> f);

// tinylid
typedef _LidLoadC = Pointer<TinyLidModelHandle> Function(Pointer<Uint8> model, Size len);
typedef _LidLoadDart = Pointer<TinyLidModelHandle> Function(Pointer<Uint8> model, int len);
typedef _LidFreeC = Void Function(Pointer<TinyLidModelHandle> m);
typedef _LidFreeDart = void Function(Pointer<TinyLidModelHandle> m);
typedef _LidSetVadC = Int32 Function(Pointer<TinyLidModelHandle> m, Pointer<Uint8> vad, Size len);
typedef _LidSetVadDart = int Function(Pointer<TinyLidModelHandle> m, Pointer<Uint8> vad, int len);
typedef _LidSetThreadsC = Void Function(Pointer<TinyLidModelHandle> m, Uint32 threads);
typedef _LidSetThreadsDart = void Function(Pointer<TinyLidModelHandle> m, int threads);
typedef _LidDetectC = Int32 Function(
  Pointer<TinyLidModelHandle> m,
  Pointer<Float> audio,
  Size n,
  Pointer<Utf8> candidates,
  Pointer<Utf8> langOut,
  Size langLen,
  Pointer<Float> pOut,
);
typedef _LidDetectDart = int Function(
  Pointer<TinyLidModelHandle> m,
  Pointer<Float> audio,
  int n,
  Pointer<Utf8> candidates,
  Pointer<Utf8> langOut,
  int langLen,
  Pointer<Float> pOut,
);

class TinyAsrBindings {
  TinyAsrBindings._(DynamicLibrary lib)
      : version = lib.lookupFunction<_VersionC, _VersionDart>('tinyasr_version'),
        loadFile = lib.lookupFunction<_LoadFileC, _LoadFileDart>('tinyasr_load_file'),
        setParaFile = lib.lookupFunction<_SetParaFileC, _SetParaFileDart>('tinyasr_set_para_file'),
        freeModels = lib.lookupFunction<_FreeModelsC, _FreeModelsDart>('tinyasr_free'),
        setThreads = lib.lookupFunction<_SetThreadsC, _SetThreadsDart>('tinyasr_set_threads'),
        langCount = lib.lookupFunction<_LangCountC, _LangCountDart>('tinyasr_lang_count'),
        langAt = lib.lookupFunction<_LangAtC, _LangAtDart>('tinyasr_lang'),
        sessionNew = lib.lookupFunction<_SessionNewC, _SessionNewDart>('tinyasr_session_new'),
        sessionPush = lib.lookupFunction<_SessionPushC, _SessionPushDart>('tinyasr_session_push'),
        sessionFinish =
            lib.lookupFunction<_SessionFinishC, _SessionFinishDart>('tinyasr_session_finish'),
        sessionFree = lib.lookupFunction<_SessionFreeC, _SessionFreeDart>('tinyasr_session_free'),
        fileNew = lib.lookupFunction<_FileNewC, _FileNewDart>('tinyasr_file_new'),
        filePush = lib.lookupFunction<_FilePushC, _FilePushDart>('tinyasr_file_push'),
        fileFinish = lib.lookupFunction<_FileFinishC, _FileFinishDart>('tinyasr_file_finish'),
        fileNext = lib.lookupFunction<_FileNextC, _FileNextDart>('tinyasr_file_next'),
        fileProgress =
            lib.lookupFunction<_FileProgressC, _FileProgressDart>('tinyasr_file_progress'),
        fileFree = lib.lookupFunction<_FileFreeC, _FileFreeDart>('tinyasr_file_free'),
        lidLoad = lib.lookupFunction<_LidLoadC, _LidLoadDart>('tinylid_load'),
        lidFree = lib.lookupFunction<_LidFreeC, _LidFreeDart>('tinylid_free'),
        lidSetVad = lib.lookupFunction<_LidSetVadC, _LidSetVadDart>('tinylid_set_vad'),
        lidSetThreads =
            lib.lookupFunction<_LidSetThreadsC, _LidSetThreadsDart>('tinylid_set_threads'),
        lidDetect = lib.lookupFunction<_LidDetectC, _LidDetectDart>('tinylid_detect');

  static TinyAsrBindings? _cached;

  static TinyAsrBindings open() {
    final cached = _cached;
    if (cached != null) return cached;
    final lib = Platform.isAndroid
        ? DynamicLibrary.open('libtinyasr.so')
        : DynamicLibrary.process();
    final b = TinyAsrBindings._(lib);
    _cached = b;
    return b;
  }

  final _VersionDart version;
  final _LoadFileDart loadFile;
  final _SetParaFileDart setParaFile;
  final _FreeModelsDart freeModels;
  final _SetThreadsDart setThreads;
  final _LangCountDart langCount;
  final _LangAtDart langAt;
  final _SessionNewDart sessionNew;
  final _SessionPushDart sessionPush;
  final _SessionFinishDart sessionFinish;
  final _SessionFreeDart sessionFree;
  final _FileNewDart fileNew;
  final _FilePushDart filePush;
  final _FileFinishDart fileFinish;
  final _FileNextDart fileNext;
  final _FileProgressDart fileProgress;
  final _FileFreeDart fileFree;

  final _LidLoadDart lidLoad;
  final _LidFreeDart lidFree;
  final _LidSetVadDart lidSetVad;
  final _LidSetThreadsDart lidSetThreads;
  final _LidDetectDart lidDetect;
}
