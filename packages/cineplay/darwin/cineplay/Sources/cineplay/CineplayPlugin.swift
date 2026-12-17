import AVFoundation
import ImageIO
import UniformTypeIdentifiers
#if os(iOS)
import Flutter
#else
import FlutterMacOS
#endif

public final class CineplayPlugin: NSObject, FlutterPlugin {
    public static func register(with registrar: FlutterPluginRegistrar) {
        #if os(iOS)
        let messenger = registrar.messenger()
        #else
        let messenger = registrar.messenger
        #endif
        let channel = FlutterMethodChannel(name: "cineplay/thumbnail", binaryMessenger: messenger)
        registrar.addMethodCallDelegate(CineplayPlugin(), channel: channel)
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard call.method == "saveThumbnailToBytes" else {
            result(FlutterMethodNotImplemented)
            return
        }
        guard let args = call.arguments as? [String: Any],
              let source = args["srcFile"] as? String,
              let width = args["width"] as? Int, width > 0,
              let height = args["height"] as? Int, height > 0,
              let url = args["srcFileUri"] as? Bool == true
                  ? URL(string: source) : URL(fileURLWithPath: source) else {
            result(nil)
            return
        }
        let quality = Double(args["quality"] as? Int ?? 72) / 100
        let time = CMTime(value: (args["atUs"] as? NSNumber)?.int64Value ?? 0, timescale: 1_000_000)
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: width, height: height)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        // The callback API also supports iOS 14 and macOS 12.
        generator.generateCGImagesAsynchronously(forTimes: [NSValue(time: time)]) {
            [generator] _, image, _, _, _ in
            let bytes = withExtendedLifetime(generator) {
                image.flatMap { Self.jpeg($0, quality: quality) }
            }
            DispatchQueue.main.async {
                result(bytes.map { FlutterStandardTypedData(bytes: $0) })
            }
        }
    }

    private static func jpeg(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let writer = CGImageDestinationCreateWithData(
            data, UTType.jpeg.identifier as CFString, 1, nil
        ) else { return nil }
        CGImageDestinationAddImage(writer, image, [
            kCGImageDestinationLossyCompressionQuality: quality
        ] as CFDictionary)
        return CGImageDestinationFinalize(writer) ? data as Data : nil
    }
}
