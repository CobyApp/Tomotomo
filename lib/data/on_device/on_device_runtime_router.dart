import 'apple_intelligence.dart';
import 'flutter_gemma_ai_runtime.dart';
import 'on_device_ai_runtime.dart';
import 'on_device_model_config.dart';

/// Sends each call to the engine of the selected model: Apple Intelligence,
/// which iOS runs, or a downloaded model run by [FlutterGemmaAiRuntime].
/// Downloads always go to the latter; Apple Intelligence has nothing to get.
class OnDeviceRuntimeRouter implements OnDeviceAiRuntime {
  OnDeviceRuntimeRouter([OnDeviceAiRuntime? downloaded])
    : _downloaded = downloaded ?? FlutterGemmaAiRuntime();

  final OnDeviceAiRuntime _downloaded;

  /// Set by the model manager: switches to a downloaded engine when Apple
  /// Intelligence fails to run. True if one is now in use and ready.
  Future<bool> Function()? onAppleUnavailable;

  static bool _isApple(OnDeviceModelOption option) =>
      option.family == OnDeviceModelFamily.apple;

  bool get _appleInUse => _isApple(OnDeviceModelConfig.current);

  @override
  Future<void> initialize() => _downloaded.initialize();

  @override
  Future<bool> isModelInstalled() async {
    if (!_appleInUse) return _downloaded.isModelInstalled();
    return await AppleIntelligence.refreshStatus() == 'available';
  }

  @override
  Future<bool> isOptionInstalled(OnDeviceModelOption option) async =>
      _isApple(option)
      ? AppleIntelligence.isAvailable
      : _downloaded.isOptionInstalled(option);

  @override
  Future<bool> activateInstalled() =>
      _appleInUse ? isModelInstalled() : _downloaded.activateInstalled();

  @override
  Future<void> installModel({
    OnDeviceModelOption? option,
    required void Function(double progress) onProgress,
    void Function()? onVerifying,
  }) async {
    final target = option ?? OnDeviceModelConfig.current;
    if (_isApple(target)) {
      // Nothing to download. If iOS has it off or still preparing it, say so.
      if (await AppleIntelligence.refreshStatus() != 'available') {
        throw StateError('Apple Intelligence is ${AppleIntelligence.status}');
      }
      onProgress(1);
      return;
    }
    await _downloaded.installModel(
      option: target,
      onProgress: onProgress,
      onVerifying: onVerifying,
    );
  }

  @override
  void cancelInstall() => _downloaded.cancelInstall();

  @override
  Future<void> resetDownloadState() => _downloaded.resetDownloadState();

  @override
  Future<void> deleteModel() async {
    if (!_appleInUse) await _downloaded.deleteModel();
  }

  @override
  Future<void> deleteOption(OnDeviceModelOption option) async {
    if (!_isApple(option)) await _downloaded.deleteOption(option);
  }

  @override
  Future<String> generateText({
    required String systemInstruction,
    required String prompt,
    double temperature = 0.2,
    int maxTokens = 4096,
  }) {
    if (!_appleInUse) {
      return _downloaded.generateText(
        systemInstruction: systemInstruction,
        prompt: prompt,
        temperature: temperature,
        maxTokens: maxTokens,
      );
    }
    return AppleIntelligence.generate(
      systemInstruction: systemInstruction,
      prompt: prompt,
      temperature: temperature,
    ).catchError((Object error) async {
      // Answer with a downloaded engine instead of failing the reply.
      final switched = await onAppleUnavailable?.call() ?? false;
      if (!switched || _appleInUse) throw error;
      return _downloaded.generateText(
        systemInstruction: systemInstruction,
        prompt: prompt,
        temperature: temperature,
        maxTokens: maxTokens,
      );
    }, test: (e) => e is AppleIntelligenceUnavailable);
  }

  @override
  String? get activeBackend =>
      _appleInUse ? 'apple' : _downloaded.activeBackend;

  @override
  Future<void> dispose() => _downloaded.dispose();
}
