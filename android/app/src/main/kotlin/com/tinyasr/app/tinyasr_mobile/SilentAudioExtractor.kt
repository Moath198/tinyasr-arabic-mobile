package com.tinyasr.app.tinyasr_mobile

import android.content.Context
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.Build
import android.provider.OpenableColumns
import java.io.BufferedOutputStream
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.max

data class MediaExtractMetadata(
    val title: String,
    val durationMs: Long,
    val sampleRate: Int,
    val channelCount: Int,
    val hasVideo: Boolean,
)

/**
 * Extracts and decodes the audio track from any audio or video file silently into
 * mono 16 kHz Float32 little-endian PCM on disk.
 *
 * Strictly zero playback: uses MediaExtractor + MediaCodec only (no AudioTrack,
 * no MediaPlayer), so device speakers stay completely silent even in background.
 */
class SilentAudioExtractor(private val context: Context) {
    private val cancelled = AtomicBoolean(false)

    fun cancel() {
        cancelled.set(true)
    }

    private fun openExtractor(source: String): MediaExtractor {
        val extractor = MediaExtractor()
        if (source.startsWith("content://") || source.startsWith("file://")) {
            extractor.setDataSource(context, Uri.parse(source), null)
        } else {
            extractor.setDataSource(source)
        }
        return extractor
    }

    private fun resolveTitle(source: String): String {
        if (source.startsWith("content://")) {
            try {
                context.contentResolver.query(
                    Uri.parse(source),
                    arrayOf(OpenableColumns.DISPLAY_NAME),
                    null,
                    null,
                    null,
                )?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) {
                            val name = cursor.getString(idx)
                            if (!name.isNullOrBlank()) return name
                        }
                    }
                }
            } catch (_: Throwable) {
            }
        }
        return File(Uri.parse(source).path ?: source).name.ifBlank { "ملف وسائط" }
    }

    fun getMediaInfo(source: String): MediaExtractMetadata {
        val extractor = openExtractor(source)
        try {
            var audioFormat: MediaFormat? = null
            var hasVideo = false
            for (i in 0 until extractor.trackCount) {
                val fmt = extractor.getTrackFormat(i)
                val mime = fmt.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("video/")) {
                    hasVideo = true
                } else if (mime.startsWith("audio/") && audioFormat == null) {
                    audioFormat = fmt
                }
            }
            if (audioFormat == null) {
                throw IllegalStateException("هذا الملف لا يحتوي على مسار صوتي")
            }
            val durationUs = if (audioFormat.containsKey(MediaFormat.KEY_DURATION)) {
                audioFormat.getLong(MediaFormat.KEY_DURATION)
            } else {
                0L
            }
            val sampleRate = if (audioFormat.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                audioFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            } else {
                16000
            }
            val channels = if (audioFormat.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                audioFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            } else {
                1
            }
            return MediaExtractMetadata(
                title = resolveTitle(source),
                durationMs = durationUs / 1000L,
                sampleRate = sampleRate,
                channelCount = channels,
                hasVideo = hasVideo,
            )
        } finally {
            extractor.release()
        }
    }

    fun extractToPcm16kMonoFloat(
        source: String,
        outputPath: String,
        onProgress: (Double) -> Unit,
    ): Long {
        cancelled.set(false)
        val extractor = openExtractor(source)
        var codec: MediaCodec? = null
        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()

        try {
            var audioTrackIndex = -1
            var inputFormat: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val fmt = extractor.getTrackFormat(i)
                val mime = fmt.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("audio/")) {
                    audioTrackIndex = i
                    inputFormat = fmt
                    break
                }
            }
            if (audioTrackIndex < 0 || inputFormat == null) {
                throw IllegalStateException("لا يوجد مسار صوتي في هذا الملف")
            }

            extractor.selectTrack(audioTrackIndex)
            val mime = inputFormat.getString(MediaFormat.KEY_MIME)!!
            val durationUs = if (inputFormat.containsKey(MediaFormat.KEY_DURATION)) {
                max(1L, inputFormat.getLong(MediaFormat.KEY_DURATION))
            } else {
                0L
            }

            codec = MediaCodec.createDecoderByType(mime)
            codec.configure(inputFormat, null, null, 0)
            codec.start()

            val bufferInfo = MediaCodec.BufferInfo()
            var inputDone = false
            var outputDone = false

            var srcSampleRate = if (inputFormat.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                inputFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            } else {
                16000
            }
            var srcChannels = if (inputFormat.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                max(1, inputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT))
            } else {
                1
            }
            var pcmEncoding = AudioFormat.ENCODING_PCM_16BIT

            // Streaming linear resampler state -> 16000 Hz mono float32
            val targetRate = 16000.0
            var resamplePhase = 0.0
            var prevSample = 0f
            var hasPrev = false

            val outByteBuf = ByteBuffer.allocate(16384).order(ByteOrder.LITTLE_ENDIAN)
            var lastReported = -1.0
            var totalOutSamples = 0L

            BufferedOutputStream(FileOutputStream(outFile), 65536).use { out ->
                fun writeFloatSample(sample: Float) {
                    val clamped = when {
                        sample > 1f -> 1f
                        sample < -1f -> -1f
                        sample.isNaN() -> 0f
                        else -> sample
                    }
                    if (outByteBuf.remaining() < 4) {
                        out.write(outByteBuf.array(), 0, outByteBuf.position())
                        outByteBuf.clear()
                    }
                    outByteBuf.putFloat(clamped)
                    totalOutSamples++
                }

                fun pushMonoSample(sample: Float) {
                    val step = srcSampleRate.toDouble() / targetRate
                    if (srcSampleRate == 16000) {
                        writeFloatSample(sample)
                        return
                    }
                    if (!hasPrev) {
                        prevSample = sample
                        hasPrev = true
                        writeFloatSample(sample)
                        resamplePhase = step
                        return
                    }
                    // Linear interpolation from prevSample (at index 0) to sample (at index 1).
                    while (resamplePhase <= 1.0) {
                        val interp = prevSample + ((sample - prevSample) * resamplePhase.toFloat())
                        writeFloatSample(interp)
                        resamplePhase += step
                    }
                    resamplePhase -= 1.0
                    prevSample = sample
                }

                fun drainPcmBuffer(buf: ByteBuffer, offset: Int, size: Int) {
                    if (size <= 0) return
                    val slice = buf.duplicate()
                    slice.position(offset)
                    slice.limit(offset + size)
                    slice.order(ByteOrder.LITTLE_ENDIAN)

                    val bytesPerSample = when (pcmEncoding) {
                        AudioFormat.ENCODING_PCM_8BIT -> 1
                        AudioFormat.ENCODING_PCM_16BIT -> 2
                        AudioFormat.ENCODING_PCM_FLOAT -> 4
                        AudioFormat.ENCODING_PCM_32BIT -> 4
                        AudioFormat.ENCODING_PCM_24BIT_PACKED -> 3
                        else -> 2
                    }
                    val frameBytes = bytesPerSample * srcChannels
                    val frameCount = size / frameBytes
                    val invCh = 1f / srcChannels.toFloat()

                    for (frame in 0 until frameCount) {
                        var sum = 0f
                        for (ch in 0 until srcChannels) {
                            val s = when (pcmEncoding) {
                                AudioFormat.ENCODING_PCM_FLOAT -> slice.float
                                AudioFormat.ENCODING_PCM_16BIT -> slice.short.toFloat() / 32768f
                                AudioFormat.ENCODING_PCM_8BIT -> ((slice.get().toInt() and 0xFF) - 128).toFloat() / 128f
                                AudioFormat.ENCODING_PCM_32BIT -> slice.int.toFloat() / 2147483648f
                                AudioFormat.ENCODING_PCM_24BIT_PACKED -> {
                                    val b0 = slice.get().toInt() and 0xFF
                                    val b1 = slice.get().toInt() and 0xFF
                                    val b2 = slice.get().toInt()
                                    val v = (b2 shl 16) or (b1 shl 8) or b0
                                    v.toFloat() / 8388608f
                                }
                                else -> slice.short.toFloat() / 32768f
                            }
                            sum += s
                        }
                        pushMonoSample(sum * invCh)
                    }
                }

                while (!outputDone && !cancelled.get()) {
                    if (!inputDone) {
                        val inIdx = codec.dequeueInputBuffer(10_000)
                        if (inIdx >= 0) {
                            val inBuf = codec.getInputBuffer(inIdx)
                            if (inBuf != null) {
                                inBuf.clear()
                                val sampleSize = extractor.readSampleData(inBuf, 0)
                                if (sampleSize < 0) {
                                    codec.queueInputBuffer(
                                        inIdx,
                                        0,
                                        0,
                                        0L,
                                        MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                                    )
                                    inputDone = true
                                } else {
                                    val ptsUs = extractor.sampleTime
                                    codec.queueInputBuffer(inIdx, 0, sampleSize, ptsUs, 0)
                                    extractor.advance()
                                }
                            }
                        }
                    }

                    val outIdx = codec.dequeueOutputBuffer(bufferInfo, 10_000)
                    when {
                        outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                            val outFmt = codec.outputFormat
                            if (outFmt.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                                srcSampleRate = outFmt.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                            }
                            if (outFmt.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                                srcChannels = max(1, outFmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT))
                            }
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
                                outFmt.containsKey(MediaFormat.KEY_PCM_ENCODING)
                            ) {
                                pcmEncoding = outFmt.getInteger(MediaFormat.KEY_PCM_ENCODING)
                            }
                        }
                        outIdx >= 0 -> {
                            val outBuf = codec.getOutputBuffer(outIdx)
                            if (outBuf != null && bufferInfo.size > 0) {
                                drainPcmBuffer(outBuf, bufferInfo.offset, bufferInfo.size)
                            }
                            codec.releaseOutputBuffer(outIdx, false)

                            if (durationUs > 0 && bufferInfo.presentationTimeUs >= 0) {
                                val p = (bufferInfo.presentationTimeUs.toDouble() / durationUs.toDouble())
                                    .coerceIn(0.0, 0.99)
                                if (p - lastReported >= 0.01) {
                                    lastReported = p
                                    onProgress(p)
                                }
                            }
                            if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                                outputDone = true
                            }
                        }
                    }
                }

                if (outByteBuf.position() > 0) {
                    out.write(outByteBuf.array(), 0, outByteBuf.position())
                    outByteBuf.clear()
                }
                out.flush()
            }

            if (cancelled.get()) {
                outFile.delete()
                throw InterruptedException("تم إلغاء استخراج الصوت")
            }

            onProgress(1.0)
            return (totalOutSamples * 1000L) / 16000L
        } catch (t: Throwable) {
            if (cancelled.get()) {
                outFile.delete()
            }
            throw t
        } finally {
            try {
                codec?.stop()
            } catch (_: Throwable) {
            }
            try {
                codec?.release()
            } catch (_: Throwable) {
            }
            extractor.release()
        }
    }
}
