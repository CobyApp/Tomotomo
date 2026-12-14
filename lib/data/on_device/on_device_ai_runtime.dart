import 'on_device_model_config.dart';

abstract interface class OnDeviceAiRuntime {
  Future<void> initialize();
  Future<bool> isModelInstalled();

  /// Downloads and verifies [option] (default: the model in use). Another
  /// model can download while the one in use keeps answering; flutter_gemma
  /// makes the new file the active one only when its download completes.
  Future<void> installModel({
    OnDeviceModelOption? option,
    required void Function(double progress) onProgress,
    void Function()? onVerifying,
  });
  void cancelInstall();

  /// Wipes all download bookkeeping (queued/failed tasks, records, partial
  /// data) so the next [installModel] starts from a clean slate. Used to
  /// recover from a download that failed or got stuck.
  Future<void> resetDownloadState();
  Future<void> deleteModel();

  /// Whether [option]'s file is on the device, whichever model is selected.
  Future<bool> isOptionInstalled(OnDeviceModelOption option);

  /// Makes the selected model, already on the device, the one that answers.
  /// No download; false if its file turns out to be missing or corrupt.
  Future<bool> activateInstalled();

  /// Removes [option]'s file and caches. Not for the selected model.
  Future<void> deleteOption(OnDeviceModelOption option);
  Future<String> generateText({
    required String systemInstruction,
    required String prompt,
    double temperature = 0.2,
    int maxTokens = 4096,
  });
  String? get activeBackend;
  Future<void> dispose();
}
