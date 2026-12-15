import 'friend_voice.dart';

/// How a voice comes across, in the few words a profile can support.
enum VoiceMood { calm, bright, gentle, strong }

enum VoicePitch { low, mid, high }

/// The voice impression the model reads from a profile: who the person
/// sounds like, not a copy of anyone's real voice.
class VoiceTraits {
  const VoiceTraits({
    required this.male,
    this.pitch = VoicePitch.mid,
    this.mood = VoiceMood.bright,
    this.pace = 1.0,
  });

  final bool male;
  final VoicePitch pitch;
  final VoiceMood mood;

  /// 0.9 slow, 1.0 normal, 1.1 fast.
  final double pace;

  /// Reads the model's `voice` object; unknown words fall back to defaults.
  static VoiceTraits? fromJson(Object? v) {
    if (v is! Map) return null;
    String word(String k) => (v[k]?.toString() ?? '').trim().toLowerCase();
    final gender = word('gender');
    if (gender != 'male' && gender != 'female') return null;
    return VoiceTraits(
      male: gender == 'male',
      pitch: VoicePitch.values.firstWhere(
        (p) => p.name == word('pitch'),
        orElse: () => VoicePitch.mid,
      ),
      mood: VoiceMood.values.firstWhere(
        (m) => m.name == word('mood'),
        orElse: () => VoiceMood.bright,
      ),
      pace: switch (word('pace')) {
        'slow' => 0.9,
        'fast' => 1.1,
        _ => 1.0,
      },
    );
  }
}

/// One voice's character, from the voice makers' own descriptions
/// (Supertonic) and the Kokoro community's notes, with a quality rank so a
/// clearer voice wins ties.
class _Profile {
  const _Profile(this.id, this.pitch, this.moods, this.quality);
  final String id;
  final VoicePitch pitch;
  final Set<VoiceMood> moods;

  /// Higher is clearer.
  final int quality;
}

const _c = VoiceMood.calm, _b = VoiceMood.bright;
const _g = VoiceMood.gentle, _s = VoiceMood.strong;
const _lo = VoicePitch.low, _mi = VoicePitch.mid, _hi = VoicePitch.high;

const _profiles = <_Profile>[
  // Supertonic 3 (supertone-inc voice notes).
  _Profile('F1', _lo, {_c}, 3), // calm, slightly low, steady
  _Profile('F2', _hi, {_b}, 3), // bright, playful, youthful
  _Profile('F3', _mi, {_s, _c}, 3), // clear announcer
  _Profile('F4', _mi, {_s, _b}, 3), // crisp, confident, expressive
  _Profile('F5', _mi, {_g, _c}, 3), // kind, soft-spoken
  _Profile('M1', _mi, {_b}, 3), // lively, upbeat
  _Profile('M2', _lo, {_c, _s}, 3), // deep, grounded
  _Profile('M3', _mi, {_s}, 3), // polished, authoritative
  _Profile('M4', _mi, {_b, _c}, 2), // no published note
  _Profile('M5', _lo, {_g, _c}, 3), // warm storyteller
  // Kokoro English.
  _Profile('af_heart', _mi, {_b, _g}, 5),
  _Profile('af_bella', _mi, {_b, _g}, 5),
  _Profile('af_nicole', _mi, {_g, _c}, 3),
  _Profile('af_sky', _hi, {_b}, 1),
  _Profile('af_aoede', _mi, {_c}, 2),
  _Profile('af_kore', _mi, {_c, _s}, 2),
  _Profile('af_sarah', _mi, {_b}, 2),
  _Profile('bf_emma', _mi, {_c, _s}, 3),
  _Profile('bf_isabella', _mi, {_g}, 2),
  _Profile('am_michael', _mi, {_c, _b}, 3),
  _Profile('am_fenrir', _lo, {_s}, 3),
  _Profile('am_puck', _mi, {_b}, 3),
  _Profile('am_onyx', _lo, {_c}, 2),
  _Profile('am_echo', _mi, {_c}, 2),
  _Profile('bm_george', _lo, {_s, _c}, 2),
  _Profile('bm_fable', _mi, {_g, _c}, 2),
  // Kokoro Mandarin.
  _Profile('zf_xiaoxiao', _mi, {_g, _b}, 3),
  _Profile('zf_xiaoyi', _hi, {_b}, 2),
  _Profile('zf_xiaobei', _mi, {_b}, 1),
  _Profile('zf_xiaoni', _mi, {_c}, 1),
  _Profile('zm_yunxi', _mi, {_b}, 3),
  _Profile('zm_yunyang', _lo, {_s, _c}, 2),
  _Profile('zm_yunjian', _mi, {_s}, 2),
  _Profile('zm_yunxia', _hi, {_b}, 1),
];

/// Picks a friend's voice from a profile's voice impression: the closest
/// voice in the language, blended with the next closest so friends made
/// this way do not all sound the same.
abstract final class VoiceMatcher {
  static FriendVoice pick(
    String language,
    VoiceTraits traits, {
    required String seed,
  }) {
    final offered = VoiceCatalog.forLanguage(language).toSet();
    final candidates = [
      for (final p in _profiles)
        if (offered.contains(p.id) && VoiceCatalog.isMale(p.id) == traits.male)
          p,
    ];
    if (candidates.isEmpty) {
      return FriendVoice(
        main: VoiceCatalog.defaultFor(language, male: traits.male),
        speed: traits.pace,
      );
    }
    int score(_Profile p) =>
        (p.moods.contains(traits.mood) ? 6 : 0) +
        (p.pitch == traits.pitch ? 3 : 0) +
        p.quality;
    candidates.sort((a, b) {
      final d = score(b) - score(a);
      return d != 0 ? d : a.id.compareTo(b.id);
    });
    final main = candidates.first;
    // The second voice: among the next three, chosen by the friend's name,
    // mixed in lightly (20–40%) so the main voice's character stays.
    final rest = candidates.skip(1).take(3).toList();
    if (rest.isEmpty) return FriendVoice(main: main.id, speed: traits.pace);
    final h = seed.codeUnits.fold<int>(7, (a, c) => (a * 31 + c) & 0x7fffffff);
    return FriendVoice(
      main: main.id,
      blend: rest[h % rest.length].id,
      mix: (2 + h % 3) / 10,
      speed: traits.pace,
    );
  }
}
