import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
    private let extractor = SilentAudioExtractor()
    private var eventSink: FlutterEventSink?
    private let workQueue = DispatchQueue(label: "com.tinyasr.app.audio_extractor", qos: .userInitiated)

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
        GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
        guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SilentAudioExtractorPlugin") else {
            return
        }
        let messenger = registrar.messenger()
        let eventChannel = FlutterEventChannel(
            name: "com.tinyasr.app/audio_extractor_progress",
            binaryMessenger: messenger
        )
        eventChannel.setStreamHandler(self)

        let methodChannel = FlutterMethodChannel(
            name: "com.tinyasr.app/audio_extractor",
            binaryMessenger: messenger
        )
        methodChannel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else { return }
            switch call.method {
            case "getMediaInfo":
                guard let args = call.arguments as? [String: Any],
                      let source = args["source"] as? String else {
                    result(FlutterError(code: "INVALID_ARGS", message: "Missing source", details: nil))
                    return
                }
                self.workQueue.async {
                    do {
                        let info = try self.extractor.getMediaInfo(source: source)
                        DispatchQueue.main.async { result(info) }
                    } catch {
                        DispatchQueue.main.async {
                            result(FlutterError(code: "MEDIA_INFO_ERROR", message: error.localizedDescription, details: nil))
                        }
                    }
                }
            case "extractToPcmFile":
                guard let args = call.arguments as? [String: Any],
                      let source = args["source"] as? String,
                      let outputPath = args["outputPath"] as? String else {
                    result(FlutterError(code: "INVALID_ARGS", message: "Missing arguments", details: nil))
                    return
                }
                self.workQueue.async {
                    do {
                        let durationMs = try self.extractor.extractToPcm16kMonoFloat(
                            source: source,
                            outputPath: outputPath,
                            onProgress: { progress in
                                DispatchQueue.main.async {
                                    self.eventSink?(["progress": progress])
                                }
                            }
                        )
                        DispatchQueue.main.async { result(["durationMs": durationMs]) }
                    } catch {
                        DispatchQueue.main.async {
                            result(FlutterError(code: "EXTRACT_ERROR", message: error.localizedDescription, details: nil))
                        }
                    }
                }
            case "cancelExtraction":
                self.extractor.cancel()
                result(nil)
            case "startForegroundTask", "updateForegroundTask", "stopForegroundTask":
                result(nil)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }
}

extension AppDelegate: FlutterStreamHandler {
    func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        eventSink = events
        return nil
    }

    func onCancel(withArguments arguments: Any?) -> FlutterError? {
        eventSink = nil
        return nil
    }
}
