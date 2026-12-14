import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:background_downloader/background_downloader.dart'
    show FileDownloader;
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_gemma_litertlm/flutter_gemma_litertlm.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'on_device_ai_runtime.dart';
import 'on_device_model_config.dart';

final class FlutterGemmaAiRuntime implements OnDeviceAiRuntime {
  CancelToken? _cancelToken;
  InferenceModel? _model;
  Future<void> _queue = Future<void>.value();
  String? _activeBackend;

  /// Before several models could be kept, this held the one verified hash.
  /// Still read, so an E2B verified by an older build is not hashed again.
  static const _verifiedPreference = 'gemma4_e2b_artifact_verified';

  /// SHA-256 of every model file verified on this device.
  static const _verifiedListPreference = 'model_artifacts_verified';

  static bool _isVerified(SharedPreferences prefs, String sha) =>
      prefs.getString(_verifiedPreference) == sha ||
      (prefs.getStringList(_verifiedListPreference) ?? const []).contains(sha);

  static Future<void> _setVerified(
    SharedPreferences prefs,
    String sha,
    bool verified,
  ) async {
    final list = {...?prefs.getStringList(_verifiedListPreference)};
    verified ? list.add(sha) : list.remove(sha);
    await prefs.setStringList(_verifiedListPreference, list.toList());
    if (!verified && prefs.getString(_verifiedPreference) == sha) {
      await prefs.remove(_verifiedPreference);
    }
  }

  /// The file the loaded [_model] was opened from; a different selection
  /// must reopen it.
  String? _modelFile;

  /// The file flutter_gemma last made active, when this runtime changed it.
  /// A finished background download makes the new file active before the
  /// app switches to it; opening a model in that gap must not pick it up.
  String? _gemmaActiveFile;

  Future<void> _activateCurrent() async {
    await FlutterGemma.installModel(
      modelType: _modelType,
      fileType: ModelFileType.litertlm,
    ).fromNetwork(OnDeviceModelConfig.downloadUri.toString()).install();
    _gemmaActiveFile = OnDeviceModelConfig.fileName;
  }

  // Download group used by flutter_gemma's SmartDownloader.
  static const _downloadGroup = 'smart_downloads';

  @override
  String? get activeBackend => _activeBackend;

  static ModelType get _modelType => _typeOf(OnDeviceModelConfig.current);

  static ModelType _typeOf(OnDeviceModelOption option) =>
      switch (option.family) {
        OnDeviceModelFamily.gemma4 => ModelType.gemma4,
        OnDeviceModelFamily.qwen => ModelType.qwen,
        // flutter_gemma appends /no_think for qwen3 so it answers directly.
        OnDeviceModelFamily.qwen3 => ModelType.qwen3,
        // Never reaches this runtime: OnDeviceRuntimeRouter sends it to iOS.
        OnDeviceModelFamily.apple => ModelType.general,
      };

  /// Qwen3 can still open its reply with an (empty) `<think>` block even when
  /// thinking is off; the JSON parser would choke on it.
  @visibleForTesting
  static String stripThinking(String text) => text
      .replaceAll(RegExp(r'<think>[\s\S]*?</think>'), '')
      .replaceAll(RegExp(r'^\s*<think>[\s\S]*$'), '')
      .trim();

  @override
  Future<void> initialize() async {
    FlutterGemma.logLevel = GemmaLogLevel.none;
    await FlutterGemma.initialize(
      inferenceEngines: const [LiteRtLmEngine()],
      maxDownloadRetries: 5,
    );
  }

  @override
  Future<bool> isModelInstalled() async {
    if (!await FlutterGemma.isModelInstalled(OnDeviceModelConfig.fileName)) {
      return false;
    }
    if (await _verifyInstalledArtifact(OnDeviceModelConfig.current)) {
      return true;
    }
    // The check reads the file flutter_gemma has active. With several models
    // on the device that can be another one (the last downloaded, say) than
    // the one selected: make the selected one active and look again.
    try {
      await _activateCurrent();
    } catch (_) {
      return false;
    }
    return _verifyInstalledArtifact(OnDeviceModelConfig.current);
  }

  @override
  Future<void> installModel({
    OnDeviceModelOption? option,
    required void Function(double progress) onProgress,
    void Function()? onVerifying,
  }) async {
    final target = option ?? OnDeviceModelConfig.current;
    _cancelToken = CancelToken();
    // Resume, don't restart. iOS runs the download in a background URLSession
    // that keeps going while the app is backgrounded or even after it's killed,
    // and flutter_gemma's SmartDownloader reattaches to that still-running task
    // by its deterministic id. So if a live task exists (app backgrounded /
    // relaunched mid-download), we must NOT wipe it — otherwise the 2.59GB
    // download starts over from 0%. Only clear when there's nothing live to
    // attach to (a genuinely dead/absent task), which also avoids the
    // stuck-at-0% orphan-task case the clear originally guarded against.
    // Always drop the abandoned self-managed task first (see below) so it can
    // never keep re-pulling 2.59GB alongside the real download.
    await _clearAbandonedSelfManagedTask();
    if (!await _hasLiveDownloadTask()) {
      await _clearStaleDownloadState();
    }
    try {
      await FlutterGemma.installModel(
            modelType: _typeOf(target),
            fileType: ModelFileType.litertlm,
          )
          .fromNetwork(target.downloadUri, foreground: true)
          .withCancelToken(_cancelToken!)
          .withProgress((value) => onProgress(value / 100))
          .install();
      _gemmaActiveFile = target.fileName;
      // The download is complete; hashing the ~2.59GB artifact takes tens of
      // seconds. Signal the UI so 100% isn't perceived as a frozen download.
      onVerifying?.call();
      if (!await _verifyInstalledArtifact(target, forceHash: true)) {
        await _deleteInstalledArtifact(target);
        throw const FormatException('다운로드한 대화 엔진의 무결성 검증에 실패했습니다.');
      }
    } finally {
      _cancelToken = null;
    }
  }

  @override
  void cancelInstall() {
    _cancelToken?.cancel('사용자가 다운로드를 취소했습니다.');
    // Remove the task so the next attempt starts a fresh download.
    unawaited(_clearStaleDownloadState());
  }

  @override
  Future<void> resetDownloadState() async {
    _cancelToken?.cancel('다운로드를 초기화합니다.');
    _cancelToken = null;
    await _clearStaleDownloadState();
    // Drop a half-written artifact too, so the retry can't trip over it.
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(_verifiedPreference);
      await FlutterGemmaPlugin.instance.modelManager.clearModelCache();
    } catch (_) {}
  }

  /// True when a download task is still enqueued/running in the background
  /// downloader (e.g. the app was backgrounded or relaunched mid-download).
  /// In that case we reattach and continue instead of restarting.
  ///
  /// `includeTasksWaitingToRetry` is deliberately FALSE: a task stuck in
  /// waitingToRetry counts as "active" by default, which made us attach to a
  /// dead task forever instead of clearing it — the download then sits frozen
  /// and never recovers. A retry-waiting task is treated as not live so the
  /// next attempt starts clean.
  Future<bool> _hasLiveDownloadTask() async {
    try {
      final tasks = await FileDownloader().allTasks(
        group: _downloadGroup,
        includeTasksWaitingToRetry: false,
      );
      return tasks.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Removes any orphaned/stale download task left by a previous interrupted
  /// download so a re-download starts cleanly (prevents the stuck-at-0% bug).
  Future<void> _clearStaleDownloadState() async {
    try {
      await FileDownloader().reset(group: _downloadGroup);
      await FileDownloader().database.deleteAllRecords(group: _downloadGroup);
    } catch (_) {
      // Best-effort: an empty/absent group is fine.
    }
    await _clearAbandonedSelfManagedTask();
  }

  /// One-time cleanup for builds that briefly downloaded the model through our
  /// own `tomotomo_model` group: an abandoned task there can sit in
  /// waitingToRetry and keep pulling 2.59GB in the background forever.
  Future<void> _clearAbandonedSelfManagedTask() async {
    const abandonedGroup = 'tomotomo_model';
    try {
      await FileDownloader().cancelAll(group: abandonedGroup);
      await FileDownloader().database.deleteAllRecords(group: abandonedGroup);
    } catch (_) {}
  }

  @override
  Future<bool> isOptionInstalled(OnDeviceModelOption option) async {
    try {
      return await FlutterGemma.isModelInstalled(option.fileName);
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> activateInstalled() async {
    await _model?.close();
    _model = null;
    _activeBackend = null;
    // flutter_gemma skips the download for a file it already has and just
    // makes it the active model.
    await _activateCurrent();
    return _verifyInstalledArtifact(OnDeviceModelConfig.current);
  }

  @override
  Future<void> deleteOption(OnDeviceModelOption option) async {
    if (option.fileName == OnDeviceModelConfig.fileName) {
      throw StateError('delete the selected model with deleteModel');
    }
    final preferences = await SharedPreferences.getInstance();
    await _setVerified(preferences, option.sha256, false);
    if (await FlutterGemma.isModelInstalled(option.fileName)) {
      await FlutterGemma.uninstallModel(option.fileName);
    }
    await _deleteEngineCaches(option.fileName);
  }

  @override
  Future<void> deleteModel() async {
    await _model?.close();
    _model = null;
    _activeBackend = null;
    await _deleteInstalledArtifact(OnDeviceModelConfig.current);
  }

  Future<void> _deleteInstalledArtifact(OnDeviceModelOption option) async {
    final preferences = await SharedPreferences.getInstance();
    await _setVerified(preferences, option.sha256, false);
    if (await FlutterGemma.isModelInstalled(option.fileName)) {
      await FlutterGemma.uninstallModel(option.fileName);
      await FlutterGemmaPlugin.instance.modelManager.clearModelCache();
    }
    await _deleteEngineCaches(option.fileName);
  }

  /// LiteRT-LM writes compiled weight and program caches next to the app's
  /// support files, named after the model file (for E2B about 2.2 GB). Neither
  /// uninstallModel nor clearModelCache removes them, so deleting or switching
  /// the model left them behind for good.
  static Future<void> _deleteEngineCaches(String modelFileName) async {
    try {
      final dir = await getApplicationSupportDirectory();
      await for (final entry in dir.list(followLinks: false)) {
        final name = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
        if (isEngineCacheFor(name, modelFileName)) {
          await entry.delete(recursive: true);
        }
      }
    } catch (e) {
      debugPrint('Removing engine caches failed: $e');
    }
  }

  /// Whether [name] is one of the engine's cache files for [modelFileName]:
  /// `<model>_<…>_cache.bin` or `<model>.<…>_cache_<…>`. Never the model.
  static bool isEngineCacheFor(String name, String modelFileName) {
    if (name == modelFileName) return false;
    if (!name.startsWith('${modelFileName}_') &&
        !name.startsWith('$modelFileName.')) {
      return false;
    }
    return name.contains('cache');
  }

  Future<bool> _verifyInstalledArtifact(
    OnDeviceModelOption option, {
    bool forceHash = false,
  }) async {
    final manager = FlutterGemmaPlugin.instance.modelManager;
    final spec = manager.activeInferenceModel;
    if (spec == null) return false;
    final paths = await manager.getModelFilePaths(spec);
    final path = paths?.values
        .where((value) => value.endsWith(option.fileName))
        .firstOrNull;
    if (path == null) return false;
    final file = File(path);
    if (!await file.exists() || await file.length() != option.byteCount) {
      return false;
    }

    final preferences = await SharedPreferences.getInstance();
    if (!forceHash && _isVerified(preferences, option.sha256)) {
      return true;
    }
    final digest = await Isolate.run(() async {
      final value = await sha256.bind(File(path).openRead()).first;
      return value.toString();
    });
    final valid = digest == option.sha256;
    if (valid) {
      await _setVerified(preferences, option.sha256, true);
    }
    return valid;
  }

  Future<InferenceModel> _getModel(int maxTokens) async {
    final existing = _model;
    final file = OnDeviceModelConfig.fileName;
    if (existing != null &&
        existing.maxTokens == maxTokens &&
        _modelFile == file) {
      return existing;
    }
    await existing?.close();
    if (_gemmaActiveFile != null && _gemmaActiveFile != file) {
      await _activateCurrent();
    }
    _modelFile = file;
    final model = await FlutterGemma.getActiveModel(
      maxTokens: maxTokens,
      preferredBackend: PreferredBackend.gpu,
      // Multi-token prediction exists only in Gemma 4 files.
      enableSpeculativeDecoding:
          OnDeviceModelConfig.current.family == OnDeviceModelFamily.gemma4
          ? true
          : null,
      maxConcurrentSessions: 1,
    );
    _model = model;
    _activeBackend = model.activeBackend?.name;
    return model;
  }

  /// Longest a single on-device generation may take before it is abandoned.
  /// Generous: a slow device answering a long prompt can legitimately take a
  /// minute or more.
  static const Duration _generationTimeout = Duration(minutes: 3);

  @override
  Future<String> generateText({
    required String systemInstruction,
    required String prompt,
    double temperature = 0.2,
    int maxTokens = 2048,
  }) {
    final result = Completer<String>();
    // Every generation shares one serial queue, so a native call that never
    // returns — iOS suspending the inference session while the app is in the
    // background is the realistic case — used to hang the room forever AND every
    // other room behind it, with no cancel and no expiry. Only a restart
    // recovered. A generation that overruns this now fails like any other error,
    // so the user gets the friendly error bubble and can try again.
    Timer? watchdog;
    void finish(void Function() complete) {
      watchdog?.cancel();
      if (!result.isCompleted) complete();
    }

    watchdog = Timer(_generationTimeout, () {
      if (!result.isCompleted) {
        result.completeError(
          TimeoutException('on-device generation', _generationTimeout),
        );
      }
    });

    _queue = _queue.catchError((_) {}).then((_) async {
      try {
        if (!await isModelInstalled()) {
          throw StateError('대화 엔진이 아직 준비되지 않았습니다.');
        }
        final model = await _getModel(maxTokens);
        final chat = await model.createChat(
          temperature: temperature,
          topK: 40,
          topP: 0.95,
          tokenBuffer: 128,
          modelType: _modelType,
          systemInstruction: systemInstruction,
        );
        await chat.addQueryChunk(Message.text(text: prompt, isUser: true));
        final response = await chat.generateChatResponse();
        var text = switch (response) {
          TextResponse(:final token) => token,
          ThinkingResponse(:final content) => content,
          _ => throw const FormatException('대화 엔진이 텍스트가 아닌 응답을 반환했습니다.'),
        };
        text = stripThinking(text);
        if (text.trim().isEmpty) {
          throw const FormatException('대화 엔진 응답이 비어 있습니다.');
        }
        finish(() => result.complete(text.trim()));
      } catch (error, stackTrace) {
        finish(() => result.completeError(error, stackTrace));
      }
    });
    return result.future;
  }

  @override
  Future<void> dispose() async {
    cancelInstall();
    await _model?.close();
    _model = null;
  }
}
