import Flutter
import UIKit

/// UIScene life cycle (FlutterSceneDelegate + implicit engine). iOS 27 terminates apps
/// built with the iOS 27 SDK that still use the legacy window-only path, so this is required.
/// Plugins register once the scene's implicit engine exists, not in didFinishLaunching.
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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DeviceChannel") {
      DeviceChannel.register(messenger: registrar.messenger())
    }
  }
}

/// Channel `tomotomo/device`: `memory` → physical RAM in bytes, to recommend
/// a chat model the phone can run.
enum DeviceChannel {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "tomotomo/device", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "memory":
        result(Int(ProcessInfo.processInfo.physicalMemory))
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
