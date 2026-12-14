import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// One of the phone's own voices, as flutter_tts lists them.
@immutable
class SystemVoice {
  const SystemVoice({
    required this.name,
    required this.locale,
    required this.quality,
    this.gender,
  });

  final String name;
  final String locale;

  /// iOS: `premium`, `enhanced` or `default`. Other platforms: `default`.
  final String quality;

  /// `male` / `female` where the platform says; null otherwise.
  final String? gender;

  int get rank => switch (quality) {
    'premium' => 2,
    'enhanced' => 1,
    _ => 0,
  };

  Map<String, String> get asSetting => {'name': name, 'locale': locale};

  static SystemVoice? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final name = raw['name']?.toString();
    final locale = raw['locale']?.toString();
    if (name == null || locale == null) return null;
    final gender = raw['gender']?.toString().toLowerCase();
    return SystemVoice(
      name: name,
      locale: locale,
      quality: raw['quality']?.toString().toLowerCase() ?? 'default',
      gender: gender == 'male' || gender == 'female' ? gender : null,
    );
  }
}

/// Picks the most natural voice the phone has for a language.
///
/// Setting only the language left iOS on its basic compact voice, the robotic
/// one, even on phones that had downloaded the Enhanced or Premium voices in
/// Settings > Accessibility > Spoken Content > Voices.
abstract final class SystemVoices {
  static List<SystemVoice>? _all;

  static Future<List<SystemVoice>> all(FlutterTts tts) async {
    final cached = _all;
    if (cached != null) return cached;
    try {
      final raw = await tts.getVoices;
      final list = raw is List
          ? raw.map(SystemVoice.fromMap).whereType<SystemVoice>().toList()
          : <SystemVoice>[];
      return _all = list;
    } catch (e) {
      debugPrint('Listing voices failed: $e');
      return const [];
    }
  }

  /// Forget the list, e.g. after the user downloaded a voice in Settings.
  static void refresh() => _all = null;

  /// The best voice for [locale] (`ja-JP`), preferring [gender] among voices
  /// of the same quality. Null if the phone lists none for that language.
  static SystemVoice? best(
    List<SystemVoice> voices,
    String locale, {
    String? gender,
  }) {
    final lang = locale.split('-').first.toLowerCase();
    bool sameLanguage(SystemVoice v) =>
        v.locale.toLowerCase().replaceAll('_', '-').split('-').first == lang;
    bool exact(SystemVoice v) =>
        v.locale.toLowerCase().replaceAll('_', '-') == locale.toLowerCase();
    final candidates = voices.where(sameLanguage).toList();
    if (candidates.isEmpty) return null;
    int score(SystemVoice v) =>
        v.rank * 100 +
        (exact(v) ? 10 : 0) +
        (gender != null && v.gender == gender ? 1 : 0);
    candidates.sort((a, b) => score(b).compareTo(score(a)));
    return candidates.first;
  }
}
