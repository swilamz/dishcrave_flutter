import AVFoundation
import Flutter
import Photos
import UIKit
import UserNotifications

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
            UIApplication.shared.open(url)
          }
          result(nil)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func reportStatus(kind: String?, result: @escaping FlutterResult) {
    switch kind {
    case "photos":
      result(photoStatus())
    case "camera":
      result(cameraStatus())
    case "notifications":
      UNUserNotificationCenter.current().getNotificationSettings { settings in
        let value: String
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
          value = "granted"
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
    case .denied, .restricted: return "permanent"
    case .notDetermined: return "unknown"
    @unknown default: return "unknown"
    }
  }

  private static func photoStatus() -> String {
    let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    switch status {
    case .authorized, .limited: return "granted"
    case .denied, .restricted: return "permanent"
    case .notDetermined: return "picker"
    @unknown default: return "picker"
    }
  }
}
