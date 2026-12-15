import 'package:flutter/material.dart';
import '../../core/locale/languages.dart';
import '../../core/locale/study_language.dart';
import '../../domain/repositories/profile_repository.dart';

/// The language the user last practised: the language of the friend they
/// most recently made or talked to. Never asked for — each friend has their
/// own language — it only picks sensible defaults: the word book's first
/// segment, the home widget, and a new friend's language.
///
/// Before anything is recorded it falls back to a guess from the app
/// language.
class FriendLanguageNotifier extends ChangeNotifier {
  FriendLanguageNotifier(this._profileRepo);

  final ProfileRepository _profileRepo;

  /// Explicitly chosen friend language (`ko` | `ja` | `en` | `zh`), or null when unset.
  String? _chosen;
  String? get chosen => _chosen;

  /// Effective friend/target language for [appLanguageCode].
  String resolve(String appLanguageCode) =>
      _chosen ?? studyLanguageForApp(appLanguageCode);

  /// Loads the persisted choice (call once at startup).
  Future<void> load() async {
    try {
      _chosen = await _profileRepo.getFriendLanguage();
      notifyListeners();
    } catch (_) {}
  }

  /// Records [code] as the language just practised.
  Future<void> setLanguage(String code) async {
    if (!kSupportedLanguages.contains(code) || code == _chosen) return;
    await _profileRepo.setFriendLanguage(code);
    _chosen = code;
    notifyListeners();
  }
}
