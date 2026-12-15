import 'package:aichat/core/learning/speaker.dart';
import 'package:aichat/core/learning/system_voices.dart';
import 'package:aichat/data/voice/friend_voice.dart';
import 'package:aichat/data/voice/voice_pack.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  SystemVoice v(String name, String locale, String quality, [String? g]) =>
      SystemVoice(name: name, locale: locale, quality: quality, gender: g);

  final voices = [
    v('Kyoko', 'ja-JP', 'default', 'female'),
    v('Kyoko (Enhanced)', 'ja-JP', 'enhanced', 'female'),
    v('Otoya (Premium)', 'ja-JP', 'premium', 'male'),
    v('Yuna', 'ko-KR', 'default', 'female'),
    v('Samantha', 'en-US', 'default', 'female'),
  ];

  test('the best quality wins, then the asked-for gender', () {
    expect(SystemVoices.best(voices, 'ja-JP')!.name, 'Otoya (Premium)');
    expect(
      SystemVoices.best(voices, 'ja-JP', gender: 'female')!.name,
      'Otoya (Premium)',
      reason: 'quality comes before gender',
    );
    expect(SystemVoices.best(voices, 'ko-KR')!.name, 'Yuna');
    expect(SystemVoices.best(voices, 'zh-CN'), isNull);
  });

  test('flutter_tts maps are read, odd entries skipped', () {
    final voice = SystemVoice.fromMap({
      'name': 'Kyoko',
      'locale': 'ja-JP',
      'quality': 'Enhanced',
      'gender': 'female',
    })!;
    expect(voice.rank, 1);
    expect(voice.gender, 'female');
    expect(SystemVoice.fromMap({'name': 'x'}), isNull);
    expect(SystemVoice.fromMap('nope'), isNull);
  });

  test('each language goes to its pack, in the friend\'s gender', () {
    expect(Speaker.isMale('jack'), isTrue);
    expect(Speaker.isMale('emily'), isFalse);
    expect(Speaker.isMale(null), isFalse);
    expect(Speaker.packFor('en').model, VoiceModel.kokoro);
    expect(Speaker.packFor('zh').model, VoiceModel.kokoro);
    expect(Speaker.packFor('ja').model, VoiceModel.supertonic);
    expect(Speaker.packFor('ko').model, VoiceModel.supertonic);
    // A friend with no saved voice keeps the voice it always had.
    final speaker = Speaker.instance;
    expect(speaker.voiceFor('jack', 'en').main, 'am_michael');
    expect(speaker.voiceFor('emily', 'en').main, 'af_heart');
    expect(speaker.voiceFor('wangwei', 'zh').main, 'zm_yunxi');
    expect(speaker.voiceFor(null, 'zh').main, 'zf_xiaoxiao');
    expect(speaker.voiceFor('junho', 'ko').main, 'M1');
    expect(speaker.voiceFor('yuna', 'ja').main, 'F1');
    expect(VoiceCatalog.sid('af_heart'), 3);
    expect(VoiceCatalog.sid('am_michael'), 16);
    expect(VoiceCatalog.sid('zf_xiaoxiao'), 47);
    expect(VoiceCatalog.sid('zm_yunxi'), 50);
    expect(VoiceCatalog.sid('M1'), 5);
  });

  test('every language has exactly one pack', () {
    for (final lang in const ['ja', 'ko', 'en', 'zh']) {
      expect(
        VoicePackInfo.all.where((p) => p.languages.contains(lang)),
        hasLength(1),
        reason: lang,
      );
    }
  });
}
