import 'package:aichat/data/voice/friend_voice.dart';
import 'package:aichat/data/voice/voice_traits.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every impression gets a voice of the right language and gender', () {
    for (final lang in const ['ko', 'ja', 'en', 'zh']) {
      for (final male in const [false, true]) {
        for (final mood in VoiceMood.values) {
          for (final pitch in VoicePitch.values) {
            final v = VoiceMatcher.pick(
              lang,
              VoiceTraits(male: male, mood: mood, pitch: pitch),
              seed: 'yuna',
            );
            final why = '$lang $male $mood $pitch';
            expect(v.fitsLanguage(lang), isTrue, reason: why);
            expect(VoiceCatalog.isMale(v.main), male, reason: why);
            if (v.blend != null) {
              expect(VoiceCatalog.isMale(v.blend!), male, reason: why);
              expect(v.blend, isNot(v.main), reason: why);
              expect(v.mix, inInclusiveRange(0.2, 0.4), reason: why);
            }
          }
        }
      }
    }
  });

  test('the impression steers the voice, and the name the blend', () {
    final calmLow = VoiceMatcher.pick(
      'ko',
      const VoiceTraits(
        male: false,
        mood: VoiceMood.calm,
        pitch: VoicePitch.low,
      ),
      seed: 'a',
    );
    expect(calmLow.main, 'F1');
    final brightHigh = VoiceMatcher.pick(
      'ja',
      const VoiceTraits(
        male: false,
        mood: VoiceMood.bright,
        pitch: VoicePitch.high,
      ),
      seed: 'a',
    );
    expect(brightHigh.main, 'F2');
    final deep = VoiceMatcher.pick(
      'en',
      const VoiceTraits(
        male: true,
        mood: VoiceMood.strong,
        pitch: VoicePitch.low,
      ),
      seed: 'a',
    );
    expect(deep.main, 'am_fenrir');
    // Same profile, same voice; the pace carries over.
    const t = VoiceTraits(male: true, pace: 1.1);
    expect(
      VoiceMatcher.pick('zh', t, seed: 'li'),
      VoiceMatcher.pick('zh', t, seed: 'li'),
    );
    expect(VoiceMatcher.pick('zh', t, seed: 'li').speed, 1.1);
  });

  test('the model\'s voice object is read defensively', () {
    final t = VoiceTraits.fromJson({
      'gender': 'Male',
      'pitch': 'low',
      'mood': 'whatever',
      'pace': 'fast',
    })!;
    expect(t.male, isTrue);
    expect(t.pitch, VoicePitch.low);
    expect(t.mood, VoiceMood.bright);
    expect(t.pace, 1.1);
    expect(VoiceTraits.fromJson({'gender': null}), isNull);
    expect(VoiceTraits.fromJson('nope'), isNull);
  });
}
