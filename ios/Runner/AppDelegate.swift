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
  }
}
