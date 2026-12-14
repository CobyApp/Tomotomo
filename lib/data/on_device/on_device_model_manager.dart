import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/di/injection.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/locale/languages.dart';
import '../../core/notifications/local_notifications.dart';
import '../../domain/on_device/on_device_model_snapshot.dart';
import 'apple_intelligence.dart';
import 'on_device_ai_runtime.dart';
import 'on_device_model_config.dart';
import 'on_device_runtime_router.dart';

class OnDeviceModelManager extends ChangeNotifier with WidgetsBindingObserver {
  OnDeviceModelManager(this._runtime) {
    final runtime = _runtime;
    if (runtime is OnDeviceRuntimeRouter) {
      runtime.onAppleUnavailable = _fallBackFromApple;
      // Apple Intelligence becomes usable outside the app (turned on in
      // Settings, model finished downloading): check again on return.
      WidgetsBinding.instance.addObserver(this);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _appleCouldTurnOn) {
      unawaited(refreshAvailability());
    }
  }

  static bool get _appleCouldTurnOn =>
      AppleIntelligence.status == 'notEnabled' ||
      AppleIntelligence.status == 'notReady';

  /// The user tapped Apple Intelligence while iOS was not ready: switch to
  /// it by itself once it is, rather than making them come back to tap.
  bool _appleWanted = false;
  bool get appleWanted => _appleWanted;
  Timer? _applePoll;

  static const _appleWantedKey = 'apple_intelligence_wanted';

  void wantApple() {
    _setAppleWanted(true);
    _pollApple();
    notifyListeners();
  }

  void _setAppleWanted(bool value) {
    _appleWanted = value;
    unawaited(
      SharedPreferences.getInstance()
          .then((p) => p.setBool(_appleWantedKey, value))
          .catchError((_) => false),
    );
  }

  /// Apple Intelligence was chosen but iOS is not ready with it (still
  /// downloading its model, or turned off): answer with a downloaded engine
  /// meanwhile and come back to Apple by itself once iOS has it.
  Future<void> _waitForAppleIfNeeded() async {
    var wanted = false;
    try {
      final prefs = await SharedPreferences.getInstance();
      wanted = prefs.getBool(_appleWantedKey) ?? false;
    } catch (_) {}
    final chosenApple =
        OnDeviceModelConfig.current.family == OnDeviceModelFamily.apple;
    if (AppleIntelligence.isAvailable) {
      // It became ready while the app was closed: switch now.
      if (wanted) {
        _setAppleWanted(false);
        if (!chosenApple) {
          await OnDeviceModelConfig.select(kAppleIntelligenceModel);
        }
      }
      return;
    }
    if (!chosenApple && !wanted) return;
    if (!_appleCouldTurnOn) {
      // This phone cannot run it after all: stop waiting.
      if (wanted) _setAppleWanted(false);
      return;
    }
    _appleWanted = true;
    if (!wanted) _setAppleWanted(true);
    if (chosenApple) {
      final have = OnDeviceModelConfig.byPreference
          .where((o) => o.needsDownload && isInstalled(o.id))
          .firstOrNull;
      if (have != null) await OnDeviceModelConfig.select(have);
    }
    _pollApple();
  }

  /// iOS gives no callback when its model finishes downloading; look every
  /// 20 seconds while it is preparing and someone is waiting for it.
  void _pollApple() {
    _applePoll?.cancel();
    if (!_appleCouldTurnOn) return;
    _applePoll = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!_appleCouldTurnOn) {
        _applePoll?.cancel();
        return;
      }
      unawaited(refreshAvailability());
    });
  }

  /// Apple Intelligence failed to run although iOS called it available.
  /// Moves to the best downloaded engine on the device; with none, selects
  /// the recommended one so the app offers to download it.
  Future<bool> _fallBackFromApple() async {
    // Still listed, with why it is off, but not picked or recommended until
    // the user rechecks.
    AppleIntelligence.status = 'failed';
    await _refreshInstalled();
    final downloaded = OnDeviceModelConfig.byPreference
        .where((o) => o.needsDownload && isInstalled(o.id))
        .firstOrNull;
    if (downloaded != null) {
      await selectModel(downloaded);
      return isReady && inUse.id == downloaded.id;
    }
    await _setTarget(null);
    await OnDeviceModelConfig.select(OnDeviceModelConfig.recommended);
    _inUseReady = false;
    _setSnapshot(
      const OnDeviceModelSnapshot(phase: OnDeviceModelPhase.notInstalled),
    );
    return false;
  }

  final OnDeviceAiRuntime _runtime;
  bool _installInFlight = false;

  /// Set by [cancelInstall], so the aborted download's error is not shown.
  bool _cancelled = false;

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

  /// State of [model], the engine on the user's card: the one in use, or the
  /// one downloading to replace it.
  OnDeviceModelSnapshot get snapshot => _snapshot;

  /// Whether chats work now. True while another engine downloads, as long as
  /// the one in use is on the device.
  bool get isReady => _inUseReady || _snapshot.isReady;

  /// The engine on the device that answers until a download replaces it.
  bool _inUseReady = false;

  /// An engine downloading while the one in use keeps answering. Becomes the
  /// one in use once it is downloaded and verified.
  OnDeviceModelOption? _target;
  static const _targetKey = 'on_device_model_target_id';

  /// The model chats use right now.
  OnDeviceModelOption get inUse => OnDeviceModelConfig.current;

  /// The model being downloaded to replace [inUse], if any.
  OnDeviceModelOption? get switchingTo => _target;

  Future<void> _setTarget(OnDeviceModelOption? option) async {
    _target = option;
    try {
      final prefs = await SharedPreferences.getInstance();
      option == null
          ? await prefs.remove(_targetKey)
          : await prefs.setString(_targetKey, option.id);
    } catch (_) {}
  }

  OnDeviceModelSnapshot get _inUseSnapshot => OnDeviceModelSnapshot(
    phase: _inUseReady
        ? OnDeviceModelPhase.ready
        : OnDeviceModelPhase.notInstalled,
    progress: _inUseReady ? 1 : 0,
    backend: _runtime.activeBackend,
  );

  /// Presents the model as installed without touching the runtime.
  ///
  /// For the store-screenshot entry point only: no simulator has the 2.6 GB
  /// model, so every chat screen would show the "preparing" bar instead of a
  /// conversation. The only caller is `lib/main_store_shots.dart`, which no
  /// release build targets. Not @visibleForTesting — that entry point is not a
  /// test, and the annotation would flag its one legitimate use.
  void debugMarkReadyForScreenshots() {
    _setSnapshot(
      const OnDeviceModelSnapshot(phase: OnDeviceModelPhase.ready, progress: 1),
    );
  }

  Future<void> initialize() async {
    try {
      await OnDeviceModelConfig.load();
      await _runtime.initialize();
      await _deleteRetiredModels();
      await _refreshInstalled();
      await _waitForAppleIfNeeded();
      var installed = await _runtime.isModelInstalled();
      if (!installed && !OnDeviceModelConfig.hasSavedChoice) {
        // Nothing chosen yet, so the recommended model was assumed; an
        // install from before the choice existed has another one already.
        // Keep using it rather than asking for a download.
        final have = OnDeviceModelConfig.byPreference
            .where((o) => isInstalled(o.id))
            .firstOrNull;
        if (have != null) {
          await OnDeviceModelConfig.select(have);
          installed = await _runtime.isModelInstalled();
        }
      }
      _inUseReady = installed;
      if (installed) {
        // A switch whose download had not finished: resumeIfInterrupted picks
        // it up, and the engine in use answers meanwhile.
        String? id;
        try {
          final prefs = await SharedPreferences.getInstance();
          id = prefs.getString(_targetKey);
        } catch (_) {}
        if (id != null && id != inUse.id && !isInstalled(id)) {
          _target = OnDeviceModelConfig.byId(id);
          _setSnapshot(
            const OnDeviceModelSnapshot(phase: OnDeviceModelPhase.notInstalled),
          );
          return;
        }
        await _setTarget(null);
      }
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

  /// Frees the space of models no longer offered (see [kRetiredModels]).
  Future<void> _deleteRetiredModels() async {
    for (final option in kRetiredModels) {
      try {
        if (await _runtime.isOptionInstalled(option)) {
          await _runtime.deleteOption(option);
        }
      } catch (e) {
        debugPrint('Removing retired ${option.id} failed: $e');
      }
    }
  }

  final Set<String> _installed = {};

  /// Whether the model [id] is on the device, selected or not.
  bool isInstalled(String id) => _installed.contains(id);

  /// Checks again which engines can run here, e.g. after the user turned on
  /// Apple Intelligence in Settings.
  Future<void> refreshAvailability() async {
    await AppleIntelligence.refreshStatus();
    await _refreshInstalled();
    if (AppleIntelligence.isAvailable) {
      _applePoll?.cancel();
      // Asked for, or nothing else answers yet: use it now.
      if (model.family != OnDeviceModelFamily.apple &&
          (_appleWanted || !isReady) &&
          _snapshot.phase != OnDeviceModelPhase.downloading) {
        _setAppleWanted(false);
        await selectModel(kAppleIntelligenceModel);
        return;
      }
    }
    if (model.family == OnDeviceModelFamily.apple && isInstalled(model.id)) {
      _inUseReady = true;
      _setSnapshot(_inUseSnapshot);
    } else {
      notifyListeners();
    }
  }

  Future<void> _refreshInstalled() async {
    final found = <String>{};
    for (final option in OnDeviceModelConfig.options) {
      try {
        if (await _runtime.isOptionInstalled(option)) found.add(option.id);
      } catch (_) {}
    }
    _installed
      ..clear()
      ..addAll(found);
  }

  Future<void> install() async {
    if (_installInFlight) return;
    _installInFlight = true;
    _cancelled = false;
    unawaited(_setInstallDesired(true));
    // The notification permission is asked by the UI (startModelDownload, or
    // onboarding past the slide that promises a "done" notification), not
    // here: onboarding auto-starts this on its first screen, where an OS
    // prompt arrives with no context.
    _setSnapshot(
      const OnDeviceModelSnapshot(phase: OnDeviceModelPhase.downloading),
    );
    final target = _target;
    try {
      await _runtime.installModel(
        option: target,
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
      _installed.add(model.id);
      if (target != null) {
        // Switch now; the next reply opens the new engine.
        await OnDeviceModelConfig.select(target);
        await _setTarget(null);
      }
      _inUseReady = true;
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
      // Cancelled by the user: the snapshot is already set (back to the
      // engine in use when switching), so this is not a failure.
      if (_cancelled) return;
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
    _cancelled = true;
    // Cancelling has to clear the intent too. It did not, so resumeIfInterrupted
    // read a still-true flag on the next launch and started the 2.6 GB download
    // again on its own — the user cancelled and the app overruled them.
    unawaited(_setInstallDesired(false));
    _runtime.cancelInstall();
    if (_target != null) {
      // Back to the engine in use, which never stopped working.
      unawaited(_setTarget(null));
      _setSnapshot(_inUseSnapshot);
      return;
    }
    _setSnapshot(
      const OnDeviceModelSnapshot(phase: OnDeviceModelPhase.notInstalled),
    );
  }

  Future<void> deleteModel() async {
    try {
      await _setInstallDesired(false);
      await _runtime.deleteModel();
      _inUseReady = false;
      _installed.remove(inUse.id);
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

  OnDeviceModelOption get model => _target ?? OnDeviceModelConfig.current;

  /// Switches to [option]. Downloaded engines stay on the device, so
  /// switching back is instant. If [option] is already here it is used at
  /// once. If not, the engine in use keeps answering while [option]
  /// downloads (the caller starts it), and the switch happens when it is
  /// done. Any other download in progress stops.
  Future<void> selectModel(OnDeviceModelOption option) async {
    if (option.family != OnDeviceModelFamily.apple && _appleWanted) {
      // Picked another engine: stop waiting for Apple Intelligence.
      _applePoll?.cancel();
      _setAppleWanted(false);
    }
    if (option.id == model.id) return;
    final wasDownloading =
        _snapshot.phase == OnDeviceModelPhase.downloading ||
        _snapshot.phase == OnDeviceModelPhase.finalizing;
    if (wasDownloading) {
      _runtime.cancelInstall();
      unawaited(_setInstallDesired(false));
      try {
        await _runtime.resetDownloadState();
      } catch (_) {}
    }
    if (option.id == inUse.id) {
      await _setTarget(null);
      _setSnapshot(_inUseSnapshot);
      return;
    }
    if (!isInstalled(option.id)) {
      if (_inUseReady) {
        await _setTarget(option);
      } else {
        // Nothing to keep using: this simply becomes the selected engine.
        await _setTarget(null);
        await OnDeviceModelConfig.select(option);
      }
      _setSnapshot(
        const OnDeviceModelSnapshot(phase: OnDeviceModelPhase.notInstalled),
      );
      return;
    }
    await _setTarget(null);
    await OnDeviceModelConfig.select(option);
    _setSnapshot(
      const OnDeviceModelSnapshot(
        phase: OnDeviceModelPhase.finalizing,
        progress: 1,
      ),
    );
    try {
      final ok = await _runtime.activateInstalled();
      if (!ok) _installed.remove(option.id);
      _inUseReady = ok;
      _setSnapshot(
        OnDeviceModelSnapshot(
          phase: ok
              ? OnDeviceModelPhase.ready
              : OnDeviceModelPhase.notInstalled,
          progress: ok ? 1 : 0,
          backend: _runtime.activeBackend,
        ),
      );
    } catch (error) {
      _inUseReady = false;
      _setError(error);
    }
  }

  /// Removes a model that is on the device but not in use.
  Future<void> deleteOption(OnDeviceModelOption option) async {
    if (option.id == inUse.id || option.id == _target?.id) return;
    try {
      await _runtime.deleteOption(option);
    } catch (error) {
      debugPrint('Deleting ${option.id} failed: $error');
    }
    await _refreshInstalled();
    notifyListeners();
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
    _applePoll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _runtime.dispose();
    super.dispose();
  }
}
