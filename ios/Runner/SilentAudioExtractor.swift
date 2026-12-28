import AVFoundation
import Foundation

/// Silently extracts and decodes the audio track from any audio or video file
/// into mono 16 kHz Float32 little-endian PCM on disk using AVAssetReader.
/// Zero speaker playback occurs.
final class SilentAudioExtractor {
    private var cancelled = false
    private var activeReader: AVAssetReader?

    func cancel() {
        cancelled = true
        activeReader?.cancelReading()
    }

    private func makeUrl(from source: String) -> URL {
        if source.hasPrefix("file://"), let u = URL(string: source) {
            return u
        }
        return URL(fileURLWithPath: source)
    }

    func getMediaInfo(source: String) throws -> [String: Any] {
        let url = makeUrl(from: source)
        let asset = AVURLAsset(url: url)
        let durationSec = CMTimeGetSeconds(asset.duration)
        let hasVideo = !asset.tracks(withMediaType: .video).isEmpty
        guard let audioTrack = asset.tracks(withMediaType: .audio).first else {
            throw NSError(
                domain: "SilentAudioExtractor",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "هذا الملف لا يحتوي على مسار صوتي"]
            )
        }
        var sampleRate = 16000
        var channels = 1
        if let desc = audioTrack.formatDescriptions.first {
            let fmt = desc as! CMAudioFormatDescription
            if let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(fmt)?.pointee {
                sampleRate = Int(asbd.mSampleRate)
                channels = Int(asbd.mChannelsPerFrame)
            }
        }
        return [
            "title": url.lastPathComponent.isEmpty ? "ملف وسائط" : url.lastPathComponent,
            "durationMs": Int(max(0, durationSec) * 1000.0),
            "sampleRate": sampleRate,
            "channelCount": channels,
            "hasVideo": hasVideo,
        ]
    }

    func extractToPcm16kMonoFloat(
        source: String,
        outputPath: String,
        onProgress: @escaping (Double) -> Void
    ) throws -> Int {
        cancelled = false
        let url = makeUrl(from: source)
        let asset = AVURLAsset(url: url)
        guard let audioTrack = asset.tracks(withMediaType: .audio).first else {
            throw NSError(
                domain: "SilentAudioExtractor",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "لا يوجد مسار صوتي في هذا الملف"]
            )
        }

        let reader = try AVAssetReader(asset: asset)
        activeReader = reader
        let outputSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16000.0,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: outputSettings)
        output.alwaysCopiesSampleData = false
        reader.add(output)

        let outUrl = URL(fileURLWithPath: outputPath)
        FileManager.default.createFile(atPath: outUrl.path, contents: nil)
        guard let handle = FileHandle(forWritingAtPath: outUrl.path) else {
            throw NSError(
                domain: "SilentAudioExtractor",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "تعذر إنشاء ملف الصوت المؤقت"]
            )
        }

        defer {
            try? handle.close()
            activeReader = nil
        }

        guard reader.startReading() else {
            throw reader.error ?? NSError(
                domain: "SilentAudioExtractor",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "تعذر بدء قراءة الملف الصوتي"]
            )
        }

        let totalSec = max(0.001, CMTimeGetSeconds(asset.duration))
        var totalBytes = 0
        var lastReported = -1.0

        while reader.status == .reading && !cancelled {
            guard let sampleBuffer = output.copyNextSampleBuffer() else {
                break
            }
            if let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) {
                var length = 0
                var dataPointer: UnsafeMutablePointer<Int8>?
                let status = CMBlockBufferGetDataPointer(
                    blockBuffer,
                    atOffset: 0,
                    lengthAtOffsetOut: nil,
                    totalLengthOut: &length,
                    dataPointerOut: &dataPointer
                )
                if status == kCMBlockBufferNoErr, let ptr = dataPointer, length > 0 {
                    let data = Data(bytes: ptr, count: length)
                    handle.write(data)
                    totalBytes += length
                }
            }
            let pts = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
            if pts.isFinite && totalSec > 0 {
                let p = min(0.99, max(0.0, pts / totalSec))
                if p - lastReported >= 0.01 {
                    lastReported = p
                    onProgress(p)
                }
            }
            CMSampleBufferInvalidate(sampleBuffer)
        }

        if cancelled {
            try? FileManager.default.removeItem(at: outUrl)
            throw NSError(
                domain: "SilentAudioExtractor",
                code: 4,
                userInfo: [NSLocalizedDescriptionKey: "تم إلغاء استخراج الصوت"]
            )
        }

        if reader.status == .failed {
            try? FileManager.default.removeItem(at: outUrl)
            throw reader.error ?? NSError(
                domain: "SilentAudioExtractor",
                code: 5,
                userInfo: [NSLocalizedDescriptionKey: "فشل فك ترميز الصوت"]
            )
        }

        onProgress(1.0)
        let totalSamples = totalBytes / 4
        return (totalSamples * 1000) / 16000
    }
}
