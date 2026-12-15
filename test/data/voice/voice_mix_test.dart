import 'dart:typed_data';

import 'package:aichat/data/voice/friend_voice.dart';
import 'package:aichat/data/voice/voice_mix.dart';
import 'package:flutter_test/flutter_test.dart';

/// A Supertonic voice.bin with [n] speakers whose values are the speaker
/// index (ttl) and 100 + the index (dp).
Uint8List supertonicFile(
  int n, {
  int d1 = 2,
  int d2 = 3,
  int e1 = 2,
  int e2 = 2,
}) {
  final header = ByteData(48);
  for (final (i, v) in [n, d1, d2, n, e1, e2].indexed) {
    header.setInt64(i * 8, v, Endian.little);
  }
  final ttl = [
    for (var s = 0; s < n; s++) ...List.filled(d1 * d2, s.toDouble()),
  ];
  final dp = [for (var s = 0; s < n; s++) ...List.filled(e1 * e2, 100.0 + s)];
  return Uint8List.fromList([
    ...header.buffer.asUint8List(),
    ...Float32List.fromList([...ttl, ...dp]).buffer.asUint8List(),
  ]);
}

void main() {
  test('Supertonic blends go after the voices, with a matching header', () {
    final src = supertonicFile(10);
    final (out, ids) = VoiceMix.supertonicWithBlends(src, [
      ('F1+M1@5', 'F1', 'M1', 5), // speakers 0 and 5, half each
      ('F2+F4@2', 'F2', 'F4', 2), // speakers 1 and 3, 20% of 3
    ]);
    expect(ids, {'F1+M1@5': 10, 'F2+F4@2': 11});
    final head = ByteData.sublistView(out, 0, 48);
    final dims = [
      for (var i = 0; i < 6; i++) head.getInt64(i * 8, Endian.little),
    ];
    expect(dims, [12, 2, 3, 12, 2, 2]);
    final f = Float32List.sublistView(Uint8List.fromList(out.sublist(48)));
    expect(f.length, 12 * 6 + 12 * 4);
    // ttl: originals untouched, then the blends.
    expect(f.sublist(0, 6), everyElement(0.0));
    expect(f.sublist(9 * 6, 10 * 6), everyElement(9.0));
    expect(f.sublist(10 * 6, 11 * 6), everyElement(2.5));
    expect(f.sublist(11 * 6, 12 * 6), everyElement(closeTo(1.4, 1e-6)));
    // dp block starts after all 12 ttl styles.
    final dp = f.sublist(12 * 6);
    expect(dp.sublist(0, 4), everyElement(100.0));
    expect(dp.sublist(9 * 4, 10 * 4), everyElement(109.0));
    expect(dp.sublist(10 * 4, 11 * 4), everyElement(102.5));
    expect(dp.sublist(11 * 4, 12 * 4), everyElement(closeTo(101.4, 1e-4)));
  });

  test('a broken Supertonic file is refused rather than passed on', () {
    final src = supertonicFile(10);
    expect(
      () => VoiceMix.supertonicWithBlends(
        Uint8List.fromList(src.sublist(0, src.length - 4)),
        [('F1+M1@5', 'F1', 'M1', 5)],
      ),
      throwsFormatException,
    );
  });

  test('Kokoro blends replace unused speakers and keep the file size', () {
    const n = 53, each = 4;
    final src = Float32List.fromList([
      for (var s = 0; s < n; s++) ...List.filled(each, s.toDouble()),
    ]).buffer.asUint8List();
    final blends = [
      for (var i = 0; i < 20; i++) ('k$i', 'af_heart', 'am_michael', 5),
    ];
    final (out, ids) = VoiceMix.kokoroWithBlends(src, blends);
    expect(out.length, src.length);
    // Only as many blends as free slots.
    expect(ids, hasLength(VoiceCatalog.kokoroFreeSlots.length));
    final f = Float32List.sublistView(out);
    final slot = ids['k0']!;
    expect(VoiceCatalog.kokoroFreeSlots, contains(slot));
    expect(
      f.sublist(slot * each, (slot + 1) * each),
      everyElement(9.5),
    ); // (3+16)/2
    // Voices friends use are untouched.
    for (final id in ['af_heart', 'am_michael', 'zf_xiaoxiao', 'zm_yunxi']) {
      final s = VoiceCatalog.sid(id);
      expect(f.sublist(s * each, (s + 1) * each), everyElement(s.toDouble()));
    }
  });

  test('no free Kokoro slot is a voice the app offers', () {
    final offered = {
      for (final lang in ['en', 'zh']) ...VoiceCatalog.forLanguage(lang),
    }.map(VoiceCatalog.sid);
    expect(
      offered.toSet().intersection(VoiceCatalog.kokoroFreeSlots.toSet()),
      isEmpty,
    );
  });

  test('a saved voice round-trips and only fits its language', () {
    const v = FriendVoice(main: 'F2', blend: 'M3', mix: 0.3, speed: 1.1);
    expect(FriendVoice.fromJson(v.toJson()), v);
    expect(v.blendKey, 'F2+M3@3');
    expect(v.fitsLanguage('ko'), isTrue);
    expect(v.fitsLanguage('en'), isFalse);
    expect(const FriendVoice(main: 'bf_emma').fitsLanguage('en'), isTrue);
    expect(const FriendVoice(main: 'bf_emma').fitsLanguage('zh'), isFalse);
    expect(
      FriendVoice.fromJson({'main': 'F1', 'speed': 9})!.speed,
      FriendVoice.maxSpeed,
    );
    expect(FriendVoice.fromJson('junk'), isNull);
  });
}
