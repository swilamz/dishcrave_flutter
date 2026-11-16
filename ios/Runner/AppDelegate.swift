import AVFoundation
import Flutter
import Photos
import UIKit
import UserNotifications
import Vision
import ImageIO

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    application.registerForRemoteNotifications()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DishcravePermissions") else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "dishcrave/permissions",
      binaryMessenger: registrar.messenger()
    )
    let menuChannel = FlutterMethodChannel(name: "dishcrave/menuScanner", binaryMessenger: registrar.messenger())
    menuChannel.setMethodCallHandler { call, result in
      guard call.method == "recognize" else { result(FlutterMethodNotImplemented); return }
      guard let path = (call.arguments as? [String: Any])?["path"] as? String else {
        result(FlutterError(code: "image", message: "Select a menu image", details: nil)); return
      }
      Self.recognizeMenu(path: path, result: result)
    }
    channel.setMethodCallHandler { call, result in
      let kind = (call.arguments as? [String: Any])?["kind"] as? String
      switch call.method {
      case "status":
        Self.reportStatus(kind: kind, result: result)
      case "request":
        Self.request(kind: kind, result: result)
      case "openSettings":
        DispatchQueue.main.async {
          if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url, options: [:]) { opened in
              result(opened ? nil : FlutterError(code: "settings", message: "Settings unavailable", details: nil))
            }
          } else { result(FlutterError(code: "settings", message: "Settings unavailable", details: nil)) }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  static func recognizeMenu(path: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      guard let image = UIImage(contentsOfFile: path), let cgImage = image.cgImage else {
        DispatchQueue.main.async { result(FlutterError(code: "image", message: "Image unavailable", details: nil)) }
        return
      }
      let orientation: CGImagePropertyOrientation
      switch image.imageOrientation {
      case .up: orientation = .up
      case .down: orientation = .down
      case .left: orientation = .left
      case .right: orientation = .right
      case .upMirrored: orientation = .upMirrored
      case .downMirrored: orientation = .downMirrored
      case .leftMirrored: orientation = .leftMirrored
      case .rightMirrored: orientation = .rightMirrored
      @unknown default: orientation = .up
      }
      do {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        if #available(iOS 16.0, *) { request.automaticallyDetectsLanguage = true }
        if #available(iOS 15.0, *) {
          let supported = try request.supportedRecognitionLanguages()
          let languages = supported.filter { $0 == "en-US" || $0.hasPrefix("ar") }
          if !languages.isEmpty { request.recognitionLanguages = languages }
        }
        try VNImageRequestHandler(cgImage: cgImage, orientation: orientation).perform([request])
        let rows: [[String: Any]] = (request.results ?? []).prefix(1000).compactMap { row in
          guard let text = row.topCandidates(1).first?.string else { return nil }
          return ["text": text, "x": row.boundingBox.minX, "y": row.boundingBox.minY,
                  "width": row.boundingBox.width, "height": row.boundingBox.height]
        }
        DispatchQueue.main.async { result(rows) }
      } catch {
        DispatchQueue.main.async { result(FlutterError(code: "recognition", message: "Text recognition unavailable", details: nil)) }
      }
    }
  }

  private static func reportStatus(kind: String?, result: @escaping FlutterResult) {
    switch kind {
    case "photos":
      result(photoStatus())
    case "camera":
      result(UIImagePickerController.isSourceTypeAvailable(.camera) ? cameraStatus() : "unavailable")
    case "notifications":
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        let value: String
        switch settings.authorizationStatus {
        case .authorized:
          value = "granted"
        case .provisional, .ephemeral:
          value = "provisional"
        case .denied:
          value = "permanent"
        case .notDetermined:
          value = "unknown"
        @unknown default:
          value = "unknown"
        }
        DispatchQueue.main.async { result(value) }
      }
    default:
      result("unknown")
    }
  }

  private static func request(kind: String?, result: @escaping FlutterResult) {
    switch kind {
    case "photos":
      result("picker")
    case "camera":
      guard UIImagePickerController.isSourceTypeAvailable(.camera) else { result("unavailable"); return }
      let current = cameraStatus()
      if current != "unknown" {
        result(current)
        return
      }
      AVCaptureDevice.requestAccess(for: .video) { allowed in
        DispatchQueue.main.async { result(allowed ? "granted" : "denied") }
      }
    case "notifications":
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        if settings.authorizationStatus == .notDetermined {
          UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { allowed, _ in
            DispatchQueue.main.async { result(allowed ? "granted" : "denied") }
          }
        } else {
          let value = settings.authorizationStatus == .denied ? "permanent" : "granted"
          DispatchQueue.main.async { result(value) }
        }
      }
    default:
      result("unknown")
    }
  }

  private static func cameraStatus() -> String {
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized: return "granted"
    case .denied: return "permanent"
    case .restricted: return "restricted"
    case .notDetermined: return "unknown"
    @unknown default: return "unknown"
    }
  }

  private static func photoStatus() -> String {
    let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    switch status {
    case .authorized: return "granted"
    case .limited: return "limited"
    case .denied: return "picker"
    case .restricted: return "restricted"
    case .notDetermined: return "picker"
    @unknown default: return "picker"
    }
  }
}
