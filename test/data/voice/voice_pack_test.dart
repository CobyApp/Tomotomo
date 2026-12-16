import 'dart:io';
import 'dart:typed_data';

import 'package:aichat/data/voice/voice_pack.dart';
import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

/// A tar.bz2 holding [dir]/a.txt and [dir]/b.bin, like a real pack.
Uint8List _packArchive(String dir) {
  final archive = Archive()
    ..addFile(ArchiveFile.string('$dir/a.txt', 'hello $dir'))
    ..addFile(
      ArchiveFile.bytes(
        '$dir/b.bin',
        Uint8List.fromList(
          List.generate(300000, (i) => (i * 7 + i ~/ 13) % 251),
        ),
      ),
    );
  final tar = TarEncoder().encodeBytes(archive);
  return Uint8List.fromList(BZip2Encoder().encodeBytes(tar));
}

void main() {
  late HttpServer server;
  late Directory root;
  final files = <String, Uint8List>{};
  // Paths whose first request is cut off halfway, to exercise resuming.
  final dropOnce = <String>{};
  final rangeRequests = <String>[];

  setUp(() async {
    root = await Directory.systemTemp.createTemp('voice_pack_test');
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final body = files[req.uri.path];
      if (body == null) {
        req.response.statusCode = 404;
        await req.response.close();
        return;
      }
      final range = req.headers.value('range');
      var start = 0;
      if (range != null) {
        rangeRequests.add(req.uri.path);
        start = int.parse(range.substring(6, range.length - 1));
        req.response.statusCode = 206;
      }
      final rest = body.sublist(start);
      req.response.contentLength = rest.length;
      if (dropOnce.remove(req.uri.path)) {
        // Send half, then kill the socket mid-body.
        final socket = await req.response.detachSocket(writeHeaders: true);
        socket.add(rest.sublist(0, rest.length ~/ 2));
        await socket.flush();
        socket.destroy();
        return;
      }
      req.response.add(rest);
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await root.delete(recursive: true);
    files.clear();
    dropOnce.clear();
    rangeRequests.clear();
  });

  VoicePackInfo infoFor(String name, VoiceModel model) {
    final bytes = files['/$name.tar.bz2'] = _packArchive(name);
    return VoicePackInfo(
      model: model,
      displayName: name,
      dirName: name,
      url: 'http://${server.address.host}:${server.port}/$name.tar.bz2',
      byteCount: bytes.length,
      sha256Hex: sha256.convert(bytes).toString(),
      requiredFiles: const ['a.txt', 'b.bin'],
      languages: const {'ja'},
    );
  }

  test('two packs download and unpack at the same time', () async {
    final a = VoicePack(
      infoFor('pack_a', VoiceModel.supertonic),
      root: () async => root,
    );
    final b = VoicePack(
      infoFor('pack_b', VoiceModel.kokoro),
      root: () async => root,
    );
    await Future.wait([a.install(), b.install()]);
    expect(a.phase, VoicePackPhase.ready);
    expect(b.phase, VoicePackPhase.ready);
    expect(
      File('${root.path}/voices/pack_a/a.txt').readAsStringSync(),
      'hello pack_a',
    );
    expect(
      File('${root.path}/voices/pack_b/a.txt').readAsStringSync(),
      'hello pack_b',
    );
    // No archive left lying around.
    expect(File('${root.path}/voices/pack_a.tar.bz2').existsSync(), isFalse);
  });

  test('a dropped connection resumes from where it stopped', () async {
    final info = infoFor('pack_c', VoiceModel.supertonic);
    dropOnce.add('/pack_c.tar.bz2');
    final pack = VoicePack(info, root: () async => root);
    await pack.install();
    expect(pack.phase, VoicePackPhase.ready);
    expect(rangeRequests, ['/pack_c.tar.bz2']);
  });

  test('cancel then download again ends ready, not failed', () async {
    final pack = VoicePack(
      infoFor('pack_d', VoiceModel.supertonic),
      root: () async => root,
    );
    final first = pack.install();
    while (pack.phase != VoicePackPhase.downloading) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    pack.cancel();
    expect(pack.phase, VoicePackPhase.notInstalled);
    await pack.install();
    await first;
    expect(pack.phase, VoicePackPhase.ready);
  });

  test(
    'an unpack the app never finished does not count as installed',
    () async {
      final info = infoFor('pack_e', VoiceModel.supertonic);
      final pack = VoicePack(info, root: () async => root);
      await pack.install();
      expect(pack.phase, VoicePackPhase.ready);
      // The app was killed mid-unpack: the files are there, the marker too.
      File('${root.path}/voices/pack_e.unpacking').createSync();
      final relaunched = VoicePack(info, root: () async => root);
      await relaunched.initialize();
      expect(relaunched.phase, VoicePackPhase.notInstalled);
      // Installing again repairs it.
      await relaunched.install();
      expect(relaunched.phase, VoicePackPhase.ready);
      expect(
        File('${root.path}/voices/pack_e.unpacking').existsSync(),
        isFalse,
      );
    },
  );

  test('a pack unpacked before the marker existed still counts', () async {
    final info = infoFor('pack_f', VoiceModel.supertonic);
    final dir = Directory('${root.path}/voices/pack_f')
      ..createSync(recursive: true);
    File('${dir.path}/a.txt').writeAsStringSync('old');
    File('${dir.path}/b.bin').writeAsStringSync('old');
    final pack = VoicePack(info, root: () async => root);
    await pack.initialize();
    expect(pack.phase, VoicePackPhase.ready);
  });

  test('delete also clears a leftover partial download', () async {
    final info = infoFor('pack_g', VoiceModel.supertonic);
    final partial = File('${root.path}/voices/pack_g.tar.bz2')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    final pack = VoicePack(info, root: () async => root);
    await pack.delete();
    expect(partial.existsSync(), isFalse);
  });
}
