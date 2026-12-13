import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import '../../core/di/injection.dart';
import '../../core/locale/languages.dart';
import '../../core/notifications/download_notifications.dart';
import '../../domain/entities/profile.dart';
import '../../domain/repositories/profile_repository.dart';

/// UI language from profile `app_language` (`ko` | `ja` | `en` | `zh`).
class LocaleNotifier extends ChangeNotifier {
  /// Starts in [initialLanguage], or the device language (English when it is
  /// unsupported), so the first frames before the saved profile loads are
  /// already in a language the user can read.
  LocaleNotifier(this._profileRepo, {String? initialLanguage})
    : _languageCode = normalizeLang(
        initialLanguage ??
            PlatformDispatcher.instance.locale.languageCode,
      );

  final ProfileRepository _profileRepo;
  String _languageCode;

  String get languageCode => _languageCode;
  Locale get locale => Locale(_languageCode);

  Future<void> loadFromProfile(String userId) async {
    try {
      final p = await _profileRepo.getProfile(userId);
      if (p != null && kSupportedLanguages.contains(p.appLanguage)) {
        _languageCode = p.appLanguage;
        appLanguageCode = _languageCode;
        await configureDownloadNotifications(_languageCode);
        notifyListeners();
      }
    } catch (_) {}
  }

  /// Persists locally and updates the in-memory locale.
  Future<void> setAppLanguage(String code, Profile profile) async {
    if (!kSupportedLanguages.contains(code)) return;
    final updated = profile.copyWith(appLanguage: code);
    await _profileRepo.updateProfile(updated);
    _languageCode = code;
    appLanguageCode = _languageCode;
    // The download notification is configured before the widget tree exists, so
    // it holds whatever language was known at startup. Onboarding sets the
    // language from the device locale and starts the download in the same breath,
    // and Settings can change it mid-download — both left the notification in the
    // old language until the next cold start.
    await configureDownloadNotifications(_languageCode);
    notifyListeners();
  }
}
