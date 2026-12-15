import 'package:hive_ce/hive.dart';

import '../../core/locale/languages.dart';
import 'voice_pack.dart';

/// The voices each pack offers, by language, and where each sits in the
/// pack's voice file.
abstract final class VoiceCatalog {
  /// Supertonic 3: voice.bin holds the styles in file-name order.
  static const supertonic = [
    'F1', 'F2', 'F3', 'F4', 'F5', //
    'M1', 'M2', 'M3', 'M4', 'M5',
  ];

  /// Kokoro v1.0 (sherpa-onnx kokoro-multi-lang-v1_0), speaker id order.
  static const kokoro = [
    'af_alloy', 'af_aoede', 'af_bella', 'af_heart', 'af_jessica', // 0
    'af_kore', 'af_nicole', 'af_nova', 'af_river', 'af_sarah', // 5
    'af_sky', 'am_adam', 'am_echo', 'am_eric', 'am_fenrir', // 10
    'am_liam', 'am_michael', 'am_onyx', 'am_puck', 'am_santa', // 15
    'bf_alice', 'bf_emma', 'bf_isabella', 'bf_lily', 'bm_daniel', // 20
    'bm_fable', 'bm_george', 'bm_lewis', 'ef_dora', 'em_alex', // 25
    'ff_siwis', 'hf_alpha', 'hf_beta', 'hm_omega', 'hm_psi', // 30
    'if_sara', 'im_nicola', 'jf_alpha', 'jf_gongitsune', 'jf_nebula', // 35
    'jf_tebukuro', 'jm_kumo', 'pf_dora', 'pm_alex', 'pm_santa', // 40
    'zf_xiaobei', 'zf_xiaoni', 'zf_xiaoxiao', 'zf_xiaoyi', 'zm_yunjian', // 45
    'zm_yunxi', 'zm_yunxia', 'zm_yunyang', // 50
  ];

  /// Kokoro speakers no friend uses (Spanish, French, Hindi, Italian,
  /// Japanese, Portuguese: those languages are not in the app, and Japanese
  /// uses Supertonic). Their slots hold blended voices.
  static const kokoroFreeSlots = [
    28,
    29,
    30,
    31,
    32,
    33,
    34,
    35,
    36,
    37,
    38,
    39,
    40,
    41,
    42,
    43,
    44,
  ];

  static VoiceModel modelFor(String language) =>
      switch (normalizeLang(language)) {
        'en' || 'zh' => VoiceModel.kokoro,
        _ => VoiceModel.supertonic,
      };

  /// The voices a friend speaking [language] can use: women first.
  static List<String> forLanguage(String language) {
    final lang = normalizeLang(language);
    final List<String> ids = switch (lang) {
      'en' => kokoro.where((v) => 'ab'.contains(v[0])).toList(),
      'zh' => kokoro.where((v) => v.startsWith('z')).toList(),
      _ => supertonic,
    };
    return [...ids.where((v) => !isMale(v)), ...ids.where(isMale)];
  }

  /// Where [id] sits in its pack's voice file.
  static int sid(String id) {
    final s = supertonic.indexOf(id);
    return s >= 0 ? s : kokoro.indexOf(id);
  }

  static bool isMale(String id) =>
      id.startsWith('M') || (id.length > 1 && id[1] == 'm');

  /// UK English, for the voice's label.
  static bool isBritish(String id) => id.startsWith('b');

  /// The name a voice shows: "Heart", "Xiaoxiao"; Supertonic's are numbered
  /// by the screen.
  static String displayName(String id) {
    final i = id.indexOf('_');
    if (i < 0) return id.substring(1);
    final name = id.substring(i + 1);
    return name[0].toUpperCase() + name.substring(1);
  }

  /// The voice a friend has until the user picks one.
  static String defaultFor(String language, {required bool male}) =>
      switch (normalizeLang(language)) {
        'en' => male ? 'am_michael' : 'af_heart',
        'zh' => male ? 'zm_yunxi' : 'zf_xiaoxiao',
        _ => male ? 'M1' : 'F1',
      };
}

/// How one friend sounds: a voice, optionally blended with a second, and a
/// speaking speed.
class FriendVoice {
  const FriendVoice({
    required this.main,
    this.blend,
    this.mix = 0.5,
    this.speed = 1.0,
  });

  final String main;

  /// A second voice mixed into [main], or none.
  final String? blend;

  /// How much of [blend]: 0.1 to 0.9, in steps of 0.1.
  final double mix;

  /// 1.0 is the voice's normal pace.
  final double speed;

  static const minSpeed = 0.8, maxSpeed = 1.2;

  bool get isBlended => blend != null && blend != main;

  /// Blends that sound the same share one slot in the voice file.
  String? get blendKey => isBlended ? '$main+$blend@$mixStep' : null;

  int get mixStep => (mix * 10).round().clamp(1, 9);

  bool fitsLanguage(String language) {
    final ids = VoiceCatalog.forLanguage(language);
    return ids.contains(main) && (blend == null || ids.contains(blend));
  }

  FriendVoice copyWith({
    String? main,
    String? blend,
    bool clearBlend = false,
    double? mix,
    double? speed,
  }) => FriendVoice(
    main: main ?? this.main,
    blend: clearBlend ? null : (blend ?? this.blend),
    mix: mix ?? this.mix,
    speed: speed ?? this.speed,
  );

  Map<String, dynamic> toJson() => {
    'main': main,
    if (blend != null) 'blend': blend,
    'mix': mix,
    'speed': speed,
  };

  static FriendVoice? fromJson(Object? v) {
    if (v is! Map) return null;
    final main = v['main'];
    if (main is! String) return null;
    final blend = v['blend'];
    return FriendVoice(
      main: main,
      blend: blend is String ? blend : null,
      mix: (v['mix'] as num?)?.toDouble().clamp(0.1, 0.9) ?? 0.5,
      speed:
          (v['speed'] as num?)?.toDouble().clamp(
            FriendVoice.minSpeed,
            FriendVoice.maxSpeed,
          ) ??
          1.0,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FriendVoice &&
      other.main == main &&
      other.blend == blend &&
      other.mixStep == mixStep &&
      other.speed == speed;

  @override
  int get hashCode => Object.hash(main, blend, mixStep, speed);
}

/// Each friend's chosen voice, in the `settings` box under
/// `friend_voice/<characterId>`.
class FriendVoiceStore {
  FriendVoiceStore(this._box);
  final Box _box;

  static const _prefix = 'friend_voice/';

  /// The friend's saved voice, or null for the default.
  FriendVoice? get(String characterId) =>
      FriendVoice.fromJson(_box.get('$_prefix$characterId'));

  Future<void> set(String characterId, FriendVoice voice) =>
      _box.put('$_prefix$characterId', voice.toJson());

  /// Back to the default voice; also when a friend is deleted.
  Future<void> remove(String characterId) =>
      _box.delete('$_prefix$characterId');

  /// Every saved voice, to build the blended-voice file.
  Iterable<FriendVoice> all() sync* {
    for (final key in _box.keys) {
      if (key is String && key.startsWith(_prefix)) {
        final v = FriendVoice.fromJson(_box.get(key));
        if (v != null) yield v;
      }
    }
  }
}
