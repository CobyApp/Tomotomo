import 'package:aichat/core/learning/speaker.dart';
import 'package:aichat/core/learning/system_voices.dart';
import 'package:aichat/data/voice/kokoro_engine.dart';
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

  test('friends get a matching Kokoro voice', () {
    expect(Speaker.isMale('jack'), isTrue);
    expect(Speaker.isMale('emily'), isFalse);
    expect(Speaker.isMale(null), isFalse);
    expect(
      KokoroSpeakers.forLanguage('en', male: true),
      KokoroSpeakers.enMale,
    );
    expect(
      KokoroSpeakers.forLanguage('zh', male: false),
      KokoroSpeakers.zhFemale,
    );
    expect(Speaker.usesKokoro('en'), isTrue);
    expect(Speaker.usesKokoro('ja'), isFalse);
  });
}
