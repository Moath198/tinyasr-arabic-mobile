package com.tinyasr.app.tinyasr_mobile

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val methodChannelName = "com.tinyasr.app/audio_extractor"
    private val progressChannelName = "com.tinyasr.app/audio_extractor_progress"

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null
    private lateinit var extractor: SilentAudioExtractor

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        extractor = SilentAudioExtractor(applicationContext)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, progressChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getMediaInfo" -> {
                        val source = call.argument<String>("source")
                        if (source.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "Missing source", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                val info = extractor.getMediaInfo(source)
                                mainHandler.post {
                                    result.success(
                                        mapOf(
                                            "title" to info.title,
                                            "durationMs" to info.durationMs,
                                            "sampleRate" to info.sampleRate,
                                            "channelCount" to info.channelCount,
                                            "hasVideo" to info.hasVideo,
                                        ),
                                    )
                                }
                            } catch (t: Throwable) {
                                mainHandler.post {
                                    result.error("MEDIA_INFO_ERROR", t.message ?: "تعذر قراءة الملف", null)
                                }
                            }
                        }
                    }

                    "extractToPcmFile" -> {
                        val source = call.argument<String>("source")
                        val outputPath = call.argument<String>("outputPath")
                        if (source.isNullOrBlank() || outputPath.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "Missing source or outputPath", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                val durationMs = extractor.extractToPcm16kMonoFloat(
                                    source = source,
                                    outputPath = outputPath,
                                    onProgress = { progress ->
                                        mainHandler.post {
                                            eventSink?.success(mapOf("progress" to progress))
                                        }
                                    },
                                )
                                mainHandler.post {
                                    result.success(mapOf("durationMs" to durationMs))
                                }
                            } catch (t: Throwable) {
                                mainHandler.post {
                                    result.error("EXTRACT_ERROR", t.message ?: "تعذر استخراج الصوت من الملف", null)
                                }
                            }
                        }
                    }

                    "cancelExtraction" -> {
                        extractor.cancel()
                        result.success(null)
                    }

                    "startForegroundTask" -> {
                        val title = call.argument<String>("title") ?: "تحويل الصوت إلى نص"
                        val text = call.argument<String>("text") ?: ""
                        try {
                            TranscriptionForegroundService.start(applicationContext, title, text)
                        } catch (_: Throwable) {
                        }
                        result.success(null)
                    }

                    "updateForegroundTask" -> {
                        val title = call.argument<String>("title") ?: "تحويل الصوت إلى نص"
                        val text = call.argument<String>("text") ?: ""
                        val progress = call.argument<Int>("progress") ?: 0
                        try {
                            TranscriptionForegroundService.update(applicationContext, title, text, progress)
                        } catch (_: Throwable) {
                        }
                        result.success(null)
                    }

                    "stopForegroundTask" -> {
                        try {
                            TranscriptionForegroundService.stop(applicationContext)
                        } catch (_: Throwable) {
                        }
                        result.success(null)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        extractor.cancel()
        executor.shutdownNow()
        super.onDestroy()
    }
}
