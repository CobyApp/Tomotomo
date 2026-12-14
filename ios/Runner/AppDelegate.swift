import Flutter
import UIKit
// Weak-linked (-weak_framework in the Runner target): the app still runs on
// iOS 16-25, where this framework does not exist. Every use is behind
// `#available(iOS 26.0, *)`.
import FoundationModels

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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AppleIntelligenceChannel") {
      AppleIntelligenceChannel.register(messenger: registrar.messenger())
    }
  }
}

/// Apple Intelligence's on-device model (Foundation Models framework) as a
/// chat engine that needs no download. Channel `tomotomo/apple_intelligence`:
/// - `status` → available | deviceNotEligible | notEnabled | notReady |
///   unavailable | unsupportedOS
/// - `generate` {system, prompt, temperature?} → the reply text, or an error
///   coded context_too_long | guardrail | unavailable | unsupported_language |
///   busy | generation_failed
/// - `memory` → physical RAM in bytes
enum AppleIntelligenceChannel {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "tomotomo/apple_intelligence",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "status":
        result(status())
      case "memory":
        // Physical RAM in bytes, to recommend a model the phone can run.
        result(Int(ProcessInfo.processInfo.physicalMemory))
      case "generate":
        let args = call.arguments as? [String: Any] ?? [:]
        generate(
          system: args["system"] as? String ?? "",
          prompt: args["prompt"] as? String ?? "",
          temperature: args["temperature"] as? Double,
          result: result
        )
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  static func status() -> String {
    guard #available(iOS 26.0, *) else { return "unsupportedOS" }
    recordDiagnostics()
    switch SystemLanguageModel.default.availability {
    case .available:
      return "available"
    case .unavailable(.deviceNotEligible):
      return "deviceNotEligible"
    case .unavailable(.appleIntelligenceNotEnabled):
      return "notEnabled"
    case .unavailable(.modelNotReady):
      return "notReady"
    case .unavailable:
      return "unavailable"
    }
  }

  /// What iOS said, written to Library/Caches/apple_intelligence.txt: the
  /// only way to see the exact availability on a phone without a debugger.
  @available(iOS 26.0, *)
  private static func recordDiagnostics() {
    let model = SystemLanguageModel.default
    let permissive = SystemLanguageModel(guardrails: .permissiveContentTransformations)
    let lines = [
      "time: \(Date())",
      "os: \(ProcessInfo.processInfo.operatingSystemVersionString)",
      "default.availability: \(model.availability)",
      "default.isAvailable: \(model.isAvailable)",
      "permissive.availability: \(permissive.availability)",
      "supportsLocale(current): \(model.supportsLocale())",
      "locale: \(Locale.current.identifier)",
      "preferredLanguages: \(Locale.preferredLanguages)",
      "lowPower: \(ProcessInfo.processInfo.isLowPowerModeEnabled)",
      "thermal: \(ProcessInfo.processInfo.thermalState.rawValue)",
    ]
    guard let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    else { return }
    try? lines.joined(separator: "\n").write(
      to: dir.appendingPathComponent("apple_intelligence.txt"),
      atomically: true,
      encoding: .utf8
    )
  }

  private static func generate(
    system: String,
    prompt: String,
    temperature: Double?,
    result: @escaping FlutterResult
  ) {
    guard #available(iOS 26.0, *) else {
      result(FlutterError(code: "unsupported", message: "Needs iOS 26", details: nil))
      return
    }
    Task { @MainActor in
      do {
        // A fresh session per call: the app sends the whole conversation in
        // the prompt each time, as it does for the downloaded engines.
        // Permissive guardrails: casual chat in a learner's language tripped
        // the default filter, and its content model is not always on device.
        let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
        let session = LanguageModelSession(model: model, instructions: system)
        let response = try await session.respond(
          to: prompt,
          options: GenerationOptions(temperature: temperature)
        )
        result(response.content)
      } catch let error as LanguageModelSession.GenerationError {
        // Codes the app acts on: a too-long prompt is retried shorter, an
        // unavailable model falls back to a downloaded one.
        let code: String
        switch error {
        case .exceededContextWindowSize: code = "context_too_long"
        case .guardrailViolation, .refusal: code = "guardrail"
        case .assetsUnavailable: code = "unavailable"
        case .unsupportedLanguageOrLocale: code = "unsupported_language"
        case .rateLimited, .concurrentRequests: code = "busy"
        default: code = "generation_failed"
        }
        result(FlutterError(code: code, message: String(describing: error), details: nil))
      } catch {
        // Errors outside GenerationError come from the system model service
        // (model not ready, assets missing): treat the model as unavailable.
        result(FlutterError(
          code: "unavailable",
          message: String(describing: error),
          details: nil
        ))
      }
    }
  }
}
