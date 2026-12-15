import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'friend_voice.dart';
import 'voice_pack.dart';

/// One blended voice: [a] with a share of [b].
class VoiceBlend {
  const VoiceBlend(this.a, this.b, this.mixStep);

  final String a, b;

  /// Tenths of [b]: 1 to 9.
  final int mixStep;

  String get key => '$a+$b@$mixStep';

  static VoiceBlend? of(FriendVoice v) =>
      v.isBlended ? VoiceBlend(v.main, v.blend!, v.mixStep) : null;
}

/// Writes a copy of a pack's voice file that also holds blended voices: each
/// is the weighted average of two voices' style values, which the models
/// read as a voice in between.
abstract final class VoiceMix {
  /// The file the engine reads instead of the pack's own when blends exist.
  static String customFile(VoiceModel model, String dir) => switch (model) {
    VoiceModel.supertonic => '$dir/voice_custom.bin',
    VoiceModel.kokoro => '$dir/voices_custom.bin',
  };

  /// Writes [blends] for [model] into [dir]'s custom voice file and returns
  /// each blend's speaker id. Kokoro has room for
  /// [VoiceCatalog.kokoroFreeSlots] blends; ones past that are left out.
  static Future<Map<String, int>> write(
    VoiceModel model,
    String dir,
    List<VoiceBlend> blends,
  ) {
    final plan = [for (final b in blends) (b.key, b.a, b.b, b.mixStep)];
    return Isolate.run(() => _write(model, dir, plan));
  }

  static Map<String, int> _write(
    VoiceModel model,
    String dir,
    List<(String, String, String, int)> blends,
  ) {
    final out = File(customFile(model, dir));
    final tmp = File('${out.path}.tmp');
    final Map<String, int> sids;
    final Uint8List bytes;
    switch (model) {
      case VoiceModel.supertonic:
        (bytes, sids) = supertonicWithBlends(
          File('$dir/voice.bin').readAsBytesSync(),
          blends,
        );
      case VoiceModel.kokoro:
        (bytes, sids) = kokoroWithBlends(
          File('$dir/voices.bin').readAsBytesSync(),
          blends,
        );
    }
    tmp.writeAsBytesSync(bytes, flush: true);
    tmp.renameSync(out.path);
    return sids;
  }

  static void _blendInto(
    Float32List dst,
    int dstAt,
    Float32List src,
    int aAt,
    int bAt,
    int len,
    double w,
  ) {
    for (var i = 0; i < len; i++) {
      dst[dstAt + i] = src[aAt + i] * (1 - w) + src[bAt + i] * w;
    }
  }

  /// Supertonic voice.bin: int64 ttl dims [n, d1, d2], int64 dp dims
  /// [n, e1, e2], then all ttl floats, then all dp floats. Blends go after the
  /// pack's voices, so their ids start at n.
  static (Uint8List, Map<String, int>) supertonicWithBlends(
    Uint8List src,
    List<(String, String, String, int)> blends,
  ) {
    final head = ByteData.sublistView(src, 0, 48);
    int dim(int i) => head.getInt64(i * 8, Endian.little);
    final n = dim(0), ttlEach = dim(1) * dim(2), dpEach = dim(4) * dim(5);
    if (dim(3) != n) throw const FormatException('voice.bin dims differ');
    final floats = Float32List.sublistView(Uint8List.fromList(src.sublist(48)));
    if (floats.length != n * (ttlEach + dpEach)) {
      throw const FormatException('voice.bin size does not match its dims');
    }
    final k = blends.length, total = n + k;
    final out = Float32List(total * (ttlEach + dpEach));
    // ttl block, then dp block.
    out.setRange(0, n * ttlEach, floats);
    out.setRange(
      total * ttlEach,
      total * ttlEach + n * dpEach,
      floats,
      n * ttlEach,
    );
    final sids = <String, int>{};
    for (final (i, (key, a, b, step)) in blends.indexed) {
      final sa = VoiceCatalog.sid(a), sb = VoiceCatalog.sid(b);
      final w = step / 10;
      _blendInto(
        out,
        (n + i) * ttlEach,
        floats,
        sa * ttlEach,
        sb * ttlEach,
        ttlEach,
        w,
      );
      _blendInto(
        out,
        total * ttlEach + (n + i) * dpEach,
        floats,
        n * ttlEach + sa * dpEach,
        n * ttlEach + sb * dpEach,
        dpEach,
        w,
      );
      sids[key] = n + i;
    }
    final header = ByteData(48);
    for (final (i, v) in [
      total,
      dim(1),
      dim(2),
      total,
      dim(4),
      dim(5),
    ].indexed) {
      header.setInt64(i * 8, v, Endian.little);
    }
    return (
      Uint8List.fromList([
        ...header.buffer.asUint8List(),
        ...out.buffer.asUint8List(),
      ]),
      sids,
    );
  }

  /// Kokoro voices.bin: n speakers of equal-size float blocks, n fixed by the
  /// model. Blends replace speakers the app never uses.
  static (Uint8List, Map<String, int>) kokoroWithBlends(
    Uint8List src,
    List<(String, String, String, int)> blends,
  ) {
    final n = VoiceCatalog.kokoro.length;
    final floats = Float32List.fromList(
      Float32List.sublistView(Uint8List.fromList(src)),
    );
    if (floats.length % n != 0) {
      throw const FormatException('voices.bin size is not a speaker multiple');
    }
    final each = floats.length ~/ n;
    final original = Float32List.fromList(floats);
    final sids = <String, int>{};
    for (final (i, (key, a, b, step)) in blends.indexed) {
      if (i >= VoiceCatalog.kokoroFreeSlots.length) break;
      final slot = VoiceCatalog.kokoroFreeSlots[i];
      _blendInto(
        floats,
        slot * each,
        original,
        VoiceCatalog.sid(a) * each,
        VoiceCatalog.sid(b) * each,
        each,
        step / 10,
      );
      sids[key] = slot;
    }
    return (floats.buffer.asUint8List(), sids);
  }
}
