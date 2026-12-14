import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/di/injection.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/locale/languages.dart';
import '../../core/notifications/local_notifications.dart';
import '../../domain/on_device/on_device_model_snapshot.dart';
import 'on_device_ai_runtime.dart';
import 'on_device_model_config.dart';

class OnDeviceModelManager extends ChangeNotifier {
  OnDeviceModelManager(this._runtime);

  final OnDeviceAiRuntime _runtime;
  bool _installInFlight = false;

  /// Persisted intent: true once a download has been requested, false once the
  /// user deletes the model. Lets an interrupted download auto-resume on the
  /// next launch without re-downloading a model the user deliberately removed.
  static const _installDesiredKey = 'model_install_desired';

  Future<void> _setInstallDesired(bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_installDesiredKey, value);
    } catch (_) {}
  }

  /// If a download was previously started but never finished, continue it.
  Future<void> resumeIfInterrupted() async {
    if (isReady || _installInFlight) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_installDesiredKey) ?? false) {
        await install();
      }
    } catch (_) {}
  }
  OnDeviceModelSnapshot _snapshot = const OnDeviceModelSnapshot(
    phase: OnDeviceModelPhase.checking,
  );

  OnDeviceModelSnapshot get snapshot => _snapshot;
  bool get isReady => _snapshot.isReady;

  /// Presents the model as installed without touching the runtime.
  ///
  /// For the store-screenshot entry point only: no simulator has the 2.6 GB
  /// model, so every chat screen would show the "preparing" bar instead of a
  /// conversation. The only caller is `lib/main_store_shots.dart`, which no
  /// release build targets. Not @visibleForTesting — that entry point is not a
  /// test, and the annotation would flag its one legitimate use.
  void debugMarkReadyForScreenshots() {
    _setSnapshot(
      const OnDeviceModelSnapshot(
        phase: OnDeviceModelPhase.ready,
        progress: 1,
      ),
    );
  }

  Future<void> initialize() async {
    try {
      await OnDeviceModelConfig.load();
      await _runtime.initialize();
      final installed = await _runtime.isModelInstalled();
      _setSnapshot(
        OnDeviceModelSnapshot(
          phase: installed
              ? OnDeviceModelPhase.ready
              : OnDeviceModelPhase.notInstalled,
          progress: installed ? 1 : 0,
          backend: _runtime.activeBackend,
        ),
      );
    } catch (error) {
      _setError(error);
    }
  }

  Future<void> install() async {
    if (_installInFlight) return;
    _installInFlight = true;
    unawaited(_setInstallDesired(true));
    // The notification permission is asked by the UI (startModelDownload, or
    // onboarding past the slide that promises a "done" notification), not
    // here: onboarding auto-starts this on its first screen, where an OS
    // prompt arrives with no context.
    _setSnapshot(
      const OnDeviceModelSnapshot(phase: OnDeviceModelPhase.downloading),
    );
    try {
      await _runtime.installModel(
        onProgress: (progress) {
          if (_snapshot.phase != OnDeviceModelPhase.downloading) return;
          _setSnapshot(
            OnDeviceModelSnapshot(
              phase: OnDeviceModelPhase.downloading,
              progress: progress.clamp(0, 1),
            ),
          );
        },
        // Download finished; artifact integrity is being verified (slow hash).
        // Move off `downloading` so late progress updates are ignored and the
        // UI shows a finalizing indicator instead of a stuck 100% bar.
        onVerifying: () => _setSnapshot(
          const OnDeviceModelSnapshot(
            phase: OnDeviceModelPhase.finalizing,
            progress: 1,
          ),
        ),
      );
      _setSnapshot(
        OnDeviceModelSnapshot(
          phase: OnDeviceModelPhase.ready,
          progress: 1,
          backend: _runtime.activeBackend,
        ),
      );
      // Only now — download + integrity verify both done — tell the user the
      // engine is truly ready (useful when they left the app during the wait).
      unawaited(_notifyReady());
    } catch (error) {
      if (_snapshot.phase == OnDeviceModelPhase.notInstalled) return;
      // Leave no broken task behind: a failed/half-finished download would
      // otherwise be picked up as "live" next time and stay stuck forever.
      try {
        await _runtime.resetDownloadState();
      } catch (_) {}
      _setError(error);
    } finally {
      _installInFlight = false;
    }
  }

  /// User-initiated recovery: wipe every trace of the previous attempt and
  /// download again from scratch.
  Future<void> retryInstall() async {
    if (_installInFlight) return;
    try {
      await _runtime.resetDownloadState();
    } catch (_) {}
    _setSnapshot(
      const OnDeviceModelSnapshot(phase: OnDeviceModelPhase.notInstalled),
    );
    await install();
  }

  void cancelInstall() {
    if (_snapshot.phase != OnDeviceModelPhase.downloading) return;
    // Cancelling has to clear the intent too. It did not, so resumeIfInterrupted
    // read a still-true flag on the next launch and started the 2.6 GB download
    // again on its own — the user cancelled and the app overruled them.
    unawaited(_setInstallDesired(false));
    _runtime.cancelInstall();
    _setSnapshot(
      const OnDeviceModelSnapshot(phase: OnDeviceModelPhase.notInstalled),
    );
  }

  Future<void> deleteModel() async {
    try {
      await _setInstallDesired(false);
      await _runtime.deleteModel();
      _setSnapshot(
        const OnDeviceModelSnapshot(phase: OnDeviceModelPhase.notInstalled),
      );
    } catch (error) {
      // A failed DELETE was reported as the generic error phase, which the setup
      // screen renders as "couldn't prepare the chat engine" with a Download
      // button — offering to re-download 2.6 GB of a model still sitting on disk.
      // Re-check what is actually there and say that instead.
      debugPrint('Deleting the model failed: $error');
      try {
        final installed = await _runtime.isModelInstalled();
        _setSnapshot(
          OnDeviceModelSnapshot(
            phase: installed
                ? OnDeviceModelPhase.ready
                : OnDeviceModelPhase.notInstalled,
            progress: installed ? 1 : 0,
            backend: _runtime.activeBackend,
          ),
        );
      } catch (_) {
        _setError(error);
      }
    }
  }

  OnDeviceModelOption get model => OnDeviceModelConfig.current;

  /// Switches to [option]. The model in use (installed or half downloaded) is
  /// removed first: phones have no room for two multi-GB files, and the
  /// runtime only ever looks for the selected one. Leaves the phase at
  /// notInstalled; the caller starts the download.
  Future<void> selectModel(OnDeviceModelOption option) async {
    if (option.id == model.id) return;
    if (_snapshot.phase == OnDeviceModelPhase.downloading) {
      _runtime.cancelInstall();
    }
    try {
      if (_snapshot.phase == OnDeviceModelPhase.ready) {
        await _runtime.deleteModel();
      }
      await _runtime.resetDownloadState();
    } catch (error) {
      debugPrint('Clearing the old model failed: $error');
    }
    await OnDeviceModelConfig.select(option);
    _setSnapshot(
      const OnDeviceModelSnapshot(phase: OnDeviceModelPhase.notInstalled),
    );
  }

  Future<void> _notifyReady() async {
    try {
      // The user's chosen app language — NOT the device locale, which can be
      // a language they never selected.
      final lang = normalizeLang(appLanguageCode);
      await LocalNotifications.showModelReady(
        title: AppStrings.of(lang, 'modelNotifCompleteTitle'),
        body: AppStrings.of(lang, 'modelNotifCompleteBody'),
      );
    } catch (_) {}
  }

  void _setError(Object error) {
    _setSnapshot(
      OnDeviceModelSnapshot(
        phase: OnDeviceModelPhase.error,
        errorMessage: error.toString(),
      ),
    );
  }

  void _setSnapshot(OnDeviceModelSnapshot value) {
    _snapshot = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _runtime.dispose();
    super.dispose();
  }
}
