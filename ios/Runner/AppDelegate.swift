import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SiftShare") {
      SiftShare.attach(messenger: registrar.messenger())
    }
  }
}

/// NOTE: only used by Xcode builds. xcross ships its own Objective-C Runner and
/// does not compile this file; the Dart side (ShareIntake) reads the App Group
/// directly via shared_preferences, so sharing works either way.
///
/// Links queued by the Share Extension (in the shared App Group), handed to
/// Flutter on the `sift/share` channel. Flutter asks with `takeShared` on
/// launch and whenever the app returns to the foreground (which is also what
/// happens when the extension's "Open Sift" button opens sift://share).
enum SiftShare {
  static let queueKey = "sift.pending_shares"
  private static var channel: FlutterMethodChannel?

  static var defaults: UserDefaults? {
    // Set from CUSTOM_GROUP_ID; xcross rewrites it to the group the profile grants.
    guard let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupId") as? String,
          !group.isEmpty, !group.hasPrefix("$") else { return nil }
    return UserDefaults(suiteName: group)
  }

  static func attach(messenger: FlutterBinaryMessenger) {
    let c = FlutterMethodChannel(name: "sift/share", binaryMessenger: messenger)
    c.setMethodCallHandler { call, result in
      switch call.method {
      case "takeShared":
        result(take())
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    channel = c
  }

  /// Returns and clears the queue.
  static func take() -> [String] {
    guard let d = defaults else { return [] }
    let items = d.stringArray(forKey: queueKey) ?? []
    if !items.isEmpty { d.removeObject(forKey: queueKey) }
    return items
  }
}
