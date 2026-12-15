import 'package:aichat/core/learning/speaker.dart';
import 'package:aichat/core/learning/system_voices.dart';
import 'package:aichat/data/voice/voice_engine.dart';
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
    expect(
      VoiceSpeakers.forLanguage(VoiceModel.kokoro, 'en', male: true),
      VoiceSpeakers.enMale,
    );
    expect(
      VoiceSpeakers.forLanguage(VoiceModel.kokoro, 'zh', male: false),
      VoiceSpeakers.zhFemale,
    );
    expect(
      VoiceSpeakers.forLanguage(VoiceModel.supertonic, 'ko', male: true),
      VoiceSpeakers.supertonicMale,
    );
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
