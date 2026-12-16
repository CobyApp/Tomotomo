import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:hive_ce/hive.dart';

import '../../core/locale/languages.dart';
import '../../domain/entities/profile.dart';
import '../../domain/repositories/profile_repository.dart';
import '../local/local_json_store.dart';

/// Local profile persistence in the `settings` box.
class ProfileRepositoryImpl implements ProfileRepository {
  ProfileRepositoryImpl(Box box, {String Function()? deviceLanguageCode})
    : _store = LocalJsonStore(box),
      _deviceLanguageCode =
          deviceLanguageCode ??
          (() => PlatformDispatcher.instance.locale.languageCode);
  final LocalJsonStore _store;
  final String Function() _deviceLanguageCode;

  String _deviceLanguage() => normalizeLang(_deviceLanguageCode());

  /// The saved app language, or [kFollowDevice].
  ///
  /// Installs from before the app followed the phone saved the phone's
  /// language outright. Once, those are turned into "follow the phone", so a
  /// later change of the phone's language carries over; after that a language
  /// picked by hand — even the phone's own — stays picked.
  String _storedAppLanguage() {
    final v = _store.getValue(_kAppLanguage) as String?;
    if (v == null) return kFollowDevice;
    if (_store.getValue(_kFollowsDeviceMigrated) != true) {
      unawaited(_store.putValue(_kFollowsDeviceMigrated, true));
      if (v == _deviceLanguage()) {
        unawaited(_store.putValue(_kAppLanguage, kFollowDevice));
        return kFollowDevice;
      }
    }
    return kSupportedLanguages.contains(v) ? v : kFollowDevice;
  }

  static const _kAppLanguage = 'profile_app_language';
  static const _kFollowsDeviceMigrated = 'profile_app_language_follows_device';
  static const _kLearningLanguage = 'profile_learning_language';
  static const _kDisplayName = 'profile_display_name';
  static const _kAvatarUrl = 'profile_avatar_url';
  static const _kCreatedAt = 'profile_created_at';
  static const _kOnboarded = 'profile_onboarded';
  static const _kNationality = 'profile_nationality';
  static const _kFriendLanguage = 'profile_friend_language';

  @override
  Future<Profile?> getProfile(String userId) async {
    final createdAtRaw = _store.getValue(_kCreatedAt) as String?;
    if (createdAtRaw == null) {
      // No local profile yet: create and persist defaults.
      final now = DateTime.now();
      final profile = Profile(
        id: userId,
        // Follows the phone, now and when it changes; an unsupported language
        // reads English.
        appLanguage: kFollowDevice,
        learningLanguage: 'ja',
        createdAt: now,
        updatedAt: now,
      );
      await _persist(profile, createdAt: now);
      return profile;
    }
    final createdAt = DateTime.tryParse(createdAtRaw) ?? DateTime.now();
    return Profile(
      id: userId,
      displayName: _store.getValue(_kDisplayName) as String?,
      avatarUrl: _store.getValue(_kAvatarUrl) as String?,
      appLanguage: _storedAppLanguage(),
      learningLanguage:
          (_store.getValue(_kLearningLanguage) as String?) ?? 'ja',
      createdAt: createdAt,
      updatedAt: DateTime.now(),
    );
  }

  @override
  Future<Profile> updateProfile(Profile profile) async {
    final createdAtRaw = _store.getValue(_kCreatedAt) as String?;
    final createdAt = createdAtRaw != null
        ? DateTime.tryParse(createdAtRaw)
        : null;
    await _persist(profile, createdAt: createdAt ?? profile.createdAt);
    final updated = await getProfile(profile.id);
    return updated ?? profile;
  }

  @override
  Future<bool> isOnboarded() async {
    return _store.getValue(_kOnboarded) == true;
  }

  @override
  Future<void> setOnboarded() async {
    await _store.putValue(_kOnboarded, true);
  }

  @override
  Future<String?> getNationality() async {
    return _store.getValue(_kNationality) as String?;
  }

  @override
  Future<void> setNationality(String? value) async {
    await _store.putValue(_kNationality, value);
  }

  // Validated against kSupportedLanguages, not a hardcoded ko/ja pair: the
  // whitelist predated en/zh support, so picking an English or Chinese friend
  // had its write dropped and reverted to a Japanese friend on next launch.
  @override
  Future<String?> getFriendLanguage() async {
    final v = _store.getValue(_kFriendLanguage) as String?;
    return kSupportedLanguages.contains(v) ? v : null;
  }

  @override
  Future<void> setFriendLanguage(String code) async {
    if (!kSupportedLanguages.contains(code)) return;
    await _store.putValue(_kFriendLanguage, code);
  }

  Future<void> _persist(Profile profile, {required DateTime createdAt}) async {
    await _store.putValue(_kAppLanguage, profile.appLanguage);
    // Written by this version, so already in the new form: no migrating it.
    await _store.putValue(_kFollowsDeviceMigrated, true);
    await _store.putValue(_kLearningLanguage, profile.learningLanguage);
    await _store.putValue(_kDisplayName, profile.displayName);
    await _store.putValue(_kAvatarUrl, profile.avatarUrl);
    await _store.putValue(_kCreatedAt, createdAt.toIso8601String());
  }
}
