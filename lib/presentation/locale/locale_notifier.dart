import 'package:flutter/material.dart';
import '../../core/di/injection.dart';
import '../../core/locale/languages.dart';
import '../../core/notifications/download_notifications.dart';
import '../../domain/entities/profile.dart';
import '../../domain/repositories/profile_repository.dart';

/// The UI language. By default it follows the phone ([kFollowDevice]) and
/// moves with it when the phone's language changes; English when the phone's
/// language is not one of ours. A language picked in Settings is kept instead.
class LocaleNotifier extends ChangeNotifier with WidgetsBindingObserver {
  /// Starts in [initialLanguage], or the device language, so the first frames
  /// before the saved profile loads are already in a language the user can
  /// read.
  LocaleNotifier(this._profileRepo, {String? initialLanguage})
    : _languageCode = normalizeLang(initialLanguage ?? deviceLanguage()) {
    WidgetsBinding.instance.addObserver(this);
  }

  final ProfileRepository _profileRepo;
  String _languageCode;
  bool _followsDevice = true;

  String get languageCode => _languageCode;
  Locale get locale => Locale(_languageCode);

  /// True while the app language is "same as the phone".
  bool get followsDevice => _followsDevice;

  Future<void> loadFromProfile(String userId) async {
    try {
      final p = await _profileRepo.getProfile(userId);
      if (p != null) await _apply(p.appLanguage);
    } catch (_) {}
  }

  /// Saves [code] — a language, or [kFollowDevice] — and switches to it.
  Future<void> setAppLanguage(String code, Profile profile) async {
    if (code != kFollowDevice && !kSupportedLanguages.contains(code)) return;
    await _profileRepo.updateProfile(profile.copyWith(appLanguage: code));
    await _apply(code);
  }

  Future<void> _apply(String stored) async {
    _followsDevice = !kSupportedLanguages.contains(stored);
    _languageCode = _followsDevice ? deviceLanguage() : stored;
    appLanguageCode = _languageCode;
    // The download notification is configured before the widget tree exists,
    // so it holds whatever language was known then; keep it in step.
    await configureDownloadNotifications(_languageCode);
    notifyListeners();
  }

  /// The phone's language changed while the app was running.
  @override
  void didChangeLocales(List<Locale>? locales) {
    if (!_followsDevice) return;
    final next = deviceLanguage();
    if (next == _languageCode) return;
    _languageCode = next;
    appLanguageCode = next;
    notifyListeners();
    configureDownloadNotifications(next).ignore();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
