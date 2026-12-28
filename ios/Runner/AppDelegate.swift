import AVFoundation
import AppTrackingTransparency
import Flutter
import Foundation
import Photos
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var audioDecodeChannel: FlutterMethodChannel?
  private var videoClipChannel: FlutterMethodChannel?
  private var socialShareChannel: FlutterMethodChannel?
  private var videoGalleryChannel: FlutterMethodChannel?
  private var appIconChannel: FlutterMethodChannel?
  private var appInfoChannel: FlutterMethodChannel?
  private var trackingChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let tracking = FlutterMethodChannel(
      name: "tripply/app_tracking",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    trackingChannel = tracking
    tracking.setMethodCallHandler { call, result in
      guard call.method == "requestTrackingAuthorization" else {
        result(FlutterMethodNotImplemented)
        return
      }
      if #available(iOS 14, *) {
        ATTrackingManager.requestTrackingAuthorization { status in
          DispatchQueue.main.async { result(Int(status.rawValue)) }
        }
      } else {
        result(3)
      }
    }
    let infoChannel = FlutterMethodChannel(
      name: "tripply/app_info",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    appInfoChannel = infoChannel
    infoChannel.setMethodCallHandler { call, result in
      guard call.method == "getVersion" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
    }
    let iconChannel = FlutterMethodChannel(
      name: "tripply/app_icon",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    appIconChannel = iconChannel
    iconChannel.setMethodCallHandler { call, result in
      guard call.method == "getAppIcon" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let key = UIDevice.current.userInterfaceIdiom == .pad ? "CFBundleIcons~ipad" : "CFBundleIcons"
      let icons = Bundle.main.object(forInfoDictionaryKey: key) as? [String: Any]
        ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
      let primary = icons?["CFBundlePrimaryIcon"] as? [String: Any]
      let files = primary?["CFBundleIconFiles"] as? [String] ?? []
      for name in files.reversed() {
        if let png = UIImage(named: name)?.pngData() {
          result(FlutterStandardTypedData(bytes: png))
          return
        }
      }
      result(nil)
    }
    let clipChannel = FlutterMethodChannel(
      name: "tripply/video_clip",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    videoClipChannel = clipChannel
    clipChannel.setMethodCallHandler { call, result in
      guard call.method == "extract" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let arguments = call.arguments as? [String: Any],
        let path = arguments["path"] as? String, !path.isEmpty,
        let fps = arguments["fps"] as? Int, (1...30).contains(fps),
        let maxFrames = arguments["maxFrames"] as? Int, (2...30).contains(maxFrames)
      else {
        result(FlutterError(code: "video_clip", message: "Invalid clip", details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 640)
        let tolerance = CMTime(value: 1, timescale: CMTimeScale(fps * 2))
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance
        var frames: [FlutterStandardTypedData] = []
        for index in 0..<maxFrames {
          let time = CMTime(value: CMTimeValue(index), timescale: CMTimeScale(fps))
          guard CMTimeCompare(time, asset.duration) < 0 else { break }
          let bytes = autoreleasepool { () -> Data? in
            guard let image = try? generator.copyCGImage(at: time, actualTime: nil) else {
              return nil
            }
            return UIImage(cgImage: image).jpegData(compressionQuality: 0.85)
          }
          guard let bytes else { break }
          frames.append(FlutterStandardTypedData(bytes: bytes))
        }
        let extracted = frames
        DispatchQueue.main.async { result(extracted) }
      }
    }
    let channel = FlutterMethodChannel(
      name: "tripply/audio_decode",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    audioDecodeChannel = channel
    channel.setMethodCallHandler { call, result in
      guard call.method == "decodeToPcm" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard
        let arguments = call.arguments as? [String: Any],
        let path = arguments["path"] as? String,
        !path.isEmpty
      else {
        result(
          FlutterError(
            code: "decode_audio",
            message: "Falta la ruta del archivo de audio.",
            details: nil
          )
        )
        return
      }
      let maxSeconds = (arguments["maxSeconds"] as? NSNumber)?.doubleValue ?? 0
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let decoded = try TripplyAudioDecoder.decode(path: path, maxSeconds: maxSeconds)
          DispatchQueue.main.async { result(decoded) }
        } catch {
          DispatchQueue.main.async {
            result(
              FlutterError(
                code: "decode_audio",
                message: error.localizedDescription,
                details: nil
              )
            )
          }
        }
      }
    }

    let socialChannel = FlutterMethodChannel(
      name: "tripply/social_share",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    socialShareChannel = socialChannel
    socialChannel.setMethodCallHandler { call, result in
      switch call.method {
      case "availableTargets":
        let instagram = URL(string: "instagram://app").map {
          UIApplication.shared.canOpenURL($0)
        } ?? false
        let tiktok = ["tiktok://", "snssdk1128://"].contains { scheme in
          guard let url = URL(string: scheme) else { return false }
          return UIApplication.shared.canOpenURL(url)
        }
        result(["instagram": instagram, "tiktok": tiktok])
      case "shareTo":
        // Direct file hand-off to Instagram/TikTok is restricted on iOS;
        // returning false makes the app open the system share sheet instead.
        result(false)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let galleryChannel = FlutterMethodChannel(
      name: "tripply/video_gallery",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    videoGalleryChannel = galleryChannel
    galleryChannel.setMethodCallHandler { call, result in
      guard call.method == "saveToGallery" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard
        let arguments = call.arguments as? [String: Any],
        let path = arguments["path"] as? String,
        !path.isEmpty,
        FileManager.default.fileExists(atPath: path)
      else {
        result(false)
        return
      }
      let url = URL(fileURLWithPath: path)
      let performSave: () -> Void = {
        PHPhotoLibrary.shared().performChanges({
          PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }) { success, _ in
          DispatchQueue.main.async { result(success) }
        }
      }
      if #available(iOS 14, *) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
          if status == .authorized || status == .limited {
            performSave()
          } else {
            DispatchQueue.main.async { result(false) }
          }
        }
      } else {
        PHPhotoLibrary.requestAuthorization { status in
          if status == .authorized {
            performSave()
          } else {
            DispatchQueue.main.async { result(false) }
          }
        }
      }
    }
  }
}

private enum TripplyAudioDecoder {
  private enum DecodeError: LocalizedError {
    case message(String)

    var errorDescription: String? {
      switch self {
      case .message(let text):
        return text
      }
    }
  }

  static func decode(path: String, maxSeconds: Double) throws -> [String: Any] {
    guard FileManager.default.fileExists(atPath: path) else {
      throw DecodeError.message("No se encontró el archivo de audio.")
    }
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    guard let track = asset.tracks(withMediaType: .audio).first else {
      throw DecodeError.message("El archivo no contiene una pista de audio.")
    }
    let reader = try AVAssetReader(asset: asset)
    let settings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: 44100.0,
      AVNumberOfChannelsKey: 2,
      AVLinearPCMBitDepthKey: 16,
      AVLinearPCMIsBigEndianKey: false,
      AVLinearPCMIsFloatKey: false,
      AVLinearPCMIsNonInterleaved: false,
    ]
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
    output.alwaysCopiesSampleData = false
    guard reader.canAdd(output) else {
      throw DecodeError.message("No se pudo preparar la lectura del audio.")
    }
    reader.add(output)
    guard reader.startReading() else {
      throw DecodeError.message(
        reader.error?.localizedDescription ?? "No se pudo leer el archivo de audio."
      )
    }
    let sampleRate = 44100
    let frameBytes = 2 * 2
    let maxBytes: Int =
      maxSeconds > 0
      ? Int(ceil(maxSeconds) * Double(sampleRate) * Double(frameBytes)) + 4096
      : Int.max
    var data = Data()
    while reader.status == .reading && data.count < maxBytes {
      guard let sampleBuffer = output.copyNextSampleBuffer() else { break }
      defer { CMSampleBufferInvalidate(sampleBuffer) }
      guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }
      var length = 0
      var pointer: UnsafeMutablePointer<Int8>?
      let status = CMBlockBufferGetDataPointer(
        blockBuffer,
        atOffset: 0,
        lengthAtOffsetOut: nil,
        totalLengthOut: &length,
        dataPointerOut: &pointer
      )
      guard status == kCMBlockBufferNoErr, let pointer = pointer, length > 0 else {
        continue
      }
      let remaining = maxBytes == Int.max ? length : maxBytes - data.count
      var chunk = min(length, remaining)
      chunk -= chunk % frameBytes
      if chunk > 0 {
        data.append(
          contentsOf: UnsafeRawBufferPointer(start: pointer, count: chunk)
        )
      }
    }
    if reader.status == .failed {
      throw DecodeError.message(
        reader.error?.localizedDescription ?? "No se pudo leer el archivo de audio."
      )
    }
    reader.cancelReading()
    let usable = data.count - (data.count % frameBytes)
    guard usable > 0 else {
      throw DecodeError.message("No se pudo decodificar la canción.")
    }
    return [
      "sampleRate": sampleRate,
      "channels": 2,
      "pcm": FlutterStandardTypedData(bytes: Data(data.prefix(usable))),
    ]
  }
}
