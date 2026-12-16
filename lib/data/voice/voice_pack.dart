import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

enum VoiceModel { kokoro, supertonic }

/// A downloadable voice model for sherpa-onnx: where to get it, how to check
/// it, and which friend languages it speaks.
class VoicePackInfo {
  const VoicePackInfo({
    required this.model,
    required this.displayName,
    required this.dirName,
    required this.url,
    required this.byteCount,
    required this.sha256Hex,
    required this.requiredFiles,
    required this.languages,
  });

  final VoiceModel model;

  /// The model's own name, shown as is in every language.
  final String displayName;
  final String dirName;
  final String url;
  final int byteCount;

  /// Pinned: a release asset can be replaced under the same name.
  final String sha256Hex;

  /// Files the engine needs; their presence means the pack is usable.
  final List<String> requiredFiles;

  /// Friend languages (`ko|ja|en|zh`) it speaks.
  final Set<String> languages;

  String get sizeMb => '${(byteCount / (1024 * 1024)).round()}MB';

  /// Kokoro v1.0 (Apache-2.0): natural English and Mandarin voices.
  static const kokoro = VoicePackInfo(
    model: VoiceModel.kokoro,
    displayName: 'Kokoro',
    dirName: 'kokoro-int8-multi-lang-v1_0',
    url:
        'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/'
        'kokoro-int8-multi-lang-v1_0.tar.bz2',
    byteCount: 132353410,
    sha256Hex:
        '72c347230107ef8a31098ec4d468a605244beef5f1ed00db97efa13518800653',
    requiredFiles: [
      'model.int8.onnx',
      'voices.bin',
      'tokens.txt',
      'espeak-ng-data',
    ],
    languages: {'en', 'zh'},
  );

  /// Supertonic 3 by Supertone (OpenRAIL-M): Japanese and Korean read
  /// straight from text, kanji included; no pronunciation front end needed.
  static const supertonic = VoicePackInfo(
    model: VoiceModel.supertonic,
    displayName: 'Supertonic 3',
    dirName: 'sherpa-onnx-supertonic-3-tts-int8-2026-05-11',
    url:
        'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/'
        'sherpa-onnx-supertonic-3-tts-int8-2026-05-11.tar.bz2',
    byteCount: 128774318,
    sha256Hex:
        '82fa96f91c4ef8abaae3a14a3f4153facf88bed821d1f7331cec2700f432c427',
    requiredFiles: [
      'duration_predictor.int8.onnx',
      'text_encoder.int8.onnx',
      'vector_estimator.int8.onnx',
      'vocoder.int8.onnx',
      'tts.json',
      'unicode_indexer.bin',
      'voice.bin',
    ],
    languages: {'ja', 'ko'},
  );

  static const all = [kokoro, supertonic];
}

enum VoicePackPhase {
  checking,
  notInstalled,
  downloading,
  extracting,
  ready,
  error,
}

/// Downloads, unpacks, verifies and deletes one voice pack.
class VoicePack extends ChangeNotifier {
  VoicePack(this.info, {Future<Directory> Function()? root})
    : _root = root ?? getApplicationSupportDirectory;

  final VoicePackInfo info;
  final Future<Directory> Function() _root;

  VoicePackPhase _phase = VoicePackPhase.checking;
  VoicePackPhase get phase => _phase;
  bool get isReady => _phase == VoicePackPhase.ready;

  double _progress = 0;
  double get progress => _progress;

  Object? _error;
  Object? get error => _error;

  http.Client? _client;

  /// Bumped by every [install] and [cancel]: a run that is no longer the
  /// current one stops quietly instead of reporting on behalf of a newer one
  /// (cancel, then download again before the old request has wound down).
  int _run = 0;

  /// Bytes in hand during [VoicePackPhase.downloading], for "52 / 123MB".
  int get receivedBytes => (_progress * info.byteCount).round();

  /// One unpack at a time across every pack: each holds a whole archive's
  /// worth of work, and two at once on a phone risks running out of memory.
  static Future<void> _unpacking = Future.value();

  Future<Directory> _voicesDir() async =>
      Directory('${(await _root()).path}/voices');

  /// Where the unpacked model lives once [isReady].
  Future<String> modelDir() async =>
      '${(await _voicesDir()).path}/${info.dirName}';

  void _set(VoicePackPhase phase, {double? progress}) {
    _phase = phase;
    if (progress != null) _progress = progress;
    notifyListeners();
  }

  Future<void> initialize() async {
    try {
      final dir = await modelDir();
      final ok = await _complete(dir);
      _set(ok ? VoicePackPhase.ready : VoicePackPhase.notInstalled);
    } catch (e) {
      debugPrint('Voice pack check failed: $e');
      _set(VoicePackPhase.notInstalled);
    }
  }

  /// Present while an unpack is under way. Still there at launch means the
  /// app stopped mid-unpack, so the folder is not to be trusted even when the
  /// files it needs are there. Packs unpacked before this marker existed
  /// never have one.
  Future<File> _unpackingMarker() async =>
      File('${(await _voicesDir()).path}/${info.dirName}.unpacking');

  Future<bool> _complete(String dir) async {
    if (await (await _unpackingMarker()).exists()) return false;
    for (final name in info.requiredFiles) {
      final type = await FileSystemEntity.type('$dir/$name');
      if (type == FileSystemEntityType.notFound) return false;
    }
    return true;
  }

  Future<File> _archive() async =>
      File('${(await _voicesDir()).path}/${info.dirName}.tar.bz2');

  Future<void> install() async {
    if (_phase == VoicePackPhase.downloading ||
        _phase == VoicePackPhase.extracting) {
      return;
    }
    final run = ++_run;
    _error = null;
    // Already unpacked (an earlier check ran before the files were done).
    if (await _complete(await modelDir())) {
      _set(VoicePackPhase.ready, progress: 1);
      return;
    }
    _set(VoicePackPhase.downloading, progress: 0);
    final voices = await _voicesDir();
    await voices.create(recursive: true);
    final archive = await _archive();
    var keepPartial = false;
    try {
      await _download(archive, run);
      if (run != _run) return;
      _set(VoicePackPhase.extracting, progress: 1);
      final out = voices.path;
      final target = await modelDir();
      final turn = _unpacking;
      final done = Completer<void>();
      _unpacking = done.future;
      final marker = await _unpackingMarker();
      try {
        await turn;
        await marker.create(recursive: true);
        await Isolate.run(() async {
          final partial = Directory(target);
          if (await partial.exists()) await partial.delete(recursive: true);
          await extractFileToDisk(archive.path, out, verify: true);
        });
      } catch (_) {
        // Half a folder is worse than none: it would pass for installed.
        try {
          final partial = Directory(target);
          if (await partial.exists()) await partial.delete(recursive: true);
        } catch (_) {}
        rethrow;
      } finally {
        done.complete();
      }
      if (await marker.exists()) await marker.delete();
      if (!await _complete(target)) {
        throw StateError('The voice pack is missing files after unpacking');
      }
      if (run == _run) _set(VoicePackPhase.ready);
    } catch (e) {
      if (run != _run) return;
      debugPrint('Voice pack install failed: $e');
      // A dropped connection keeps what came in, so "retry" carries on from
      // there instead of starting the whole pack again.
      keepPartial = e is _NetworkDrop;
      _error = e;
      _set(VoicePackPhase.error);
    } finally {
      if (run == _run) {
        _client?.close();
        _client = null;
      }
      if (!keepPartial && run == _run && await archive.exists()) {
        try {
          await archive.delete();
        } catch (_) {}
      }
    }
  }

  /// Fetches the archive into [into], picking up after any bytes already
  /// there, and retrying a dropped connection a few times on its own.
  Future<void> _download(File into, int run) async {
    const attempts = 5;
    for (var attempt = 1; ; attempt++) {
      try {
        await _fetch(into, run);
        break;
      } on _NetworkDrop {
        if (run != _run || attempt >= attempts) rethrow;
        await Future<void>.delayed(Duration(seconds: 2 * attempt));
        if (run != _run) throw const _Cancelled();
      }
    }
    if (run != _run) throw const _Cancelled();
    // Checked over the whole file, so a resumed download is checked too.
    final digest = await sha256.bind(into.openRead()).first;
    if (digest.toString() != info.sha256Hex) {
      // Bad bytes: start over next time rather than resuming onto them.
      await into.delete();
      throw StateError('Voice pack checksum mismatch ($digest)');
    }
  }

  Future<void> _fetch(File into, int run) async {
    final have = await into.exists() ? await into.length() : 0;
    if (have >= info.byteCount) return;
    _client?.close();
    final client = _client = http.Client();
    final request = http.Request('GET', Uri.parse(info.url));
    if (have > 0) request.headers['Range'] = 'bytes=$have-';
    final http.StreamedResponse response;
    try {
      response = await client.send(request);
    } catch (e) {
      if (run != _run) throw const _Cancelled();
      throw _NetworkDrop(e);
    }
    final resumed = response.statusCode == 206;
    if (!resumed && response.statusCode != 200) {
      throw _NetworkDrop(HttpException('HTTP ${response.statusCode}'));
    }
    final sink = into.openWrite(
      mode: resumed ? FileMode.writeOnlyAppend : FileMode.writeOnly,
    );
    var received = resumed ? have : 0;
    var lastShown = -1.0;
    try {
      await for (final chunk in response.stream) {
        if (run != _run) throw const _Cancelled();
        sink.add(chunk);
        received += chunk.length;
        final p = (received / info.byteCount).clamp(0.0, 1.0);
        if (p - lastShown >= 0.005) {
          lastShown = p;
          _set(VoicePackPhase.downloading, progress: p);
        }
      }
    } on _Cancelled {
      rethrow;
    } catch (e) {
      if (run != _run) throw const _Cancelled();
      throw _NetworkDrop(e);
    } finally {
      await sink.close();
    }
    if (received < info.byteCount) {
      throw _NetworkDrop(StateError('Connection closed early'));
    }
  }

  /// Stops a download, or clears up after a failed one: either way the
  /// partial archive goes too, so nothing is left taking up space.
  void cancel() {
    if (_phase != VoicePackPhase.downloading &&
        _phase != VoicePackPhase.error) {
      return;
    }
    _run++;
    _client?.close();
    _client = null;
    _set(VoicePackPhase.notInstalled, progress: 0);
    // Cancel means "not now": drop the partial file too.
    unawaited(() async {
      try {
        final archive = await _archive();
        if (await archive.exists()) await archive.delete();
      } catch (_) {}
    }());
  }

  Future<void> delete() async {
    try {
      final dir = Directory(await modelDir());
      if (await dir.exists()) await dir.delete(recursive: true);
      for (final f in [await _archive(), await _unpackingMarker()]) {
        if (await f.exists()) await f.delete();
      }
    } catch (e) {
      debugPrint('Voice pack delete failed: $e');
    }
    _set(VoicePackPhase.notInstalled, progress: 0);
  }
}

/// The connection broke or the server refused: worth resuming.
class _NetworkDrop implements Exception {
  const _NetworkDrop(this.cause);
  final Object cause;

  @override
  String toString() => 'Network drop: $cause';
}

class _Cancelled implements Exception {
  const _Cancelled();
}

/// Every voice pack, as one thing to listen to.
class VoicePacks extends ChangeNotifier {
  VoicePacks({Future<Directory> Function()? root})
    : packs = [
        for (final info in VoicePackInfo.all) VoicePack(info, root: root),
      ] {
    for (final pack in packs) {
      pack.addListener(notifyListeners);
    }
  }

  final List<VoicePack> packs;

  VoicePack of(VoiceModel model) =>
      packs.firstWhere((p) => p.info.model == model);

  Future<void> initialize() =>
      Future.wait([for (final pack in packs) pack.initialize()]);

  @override
  void dispose() {
    for (final pack in packs) {
      pack.dispose();
    }
    super.dispose();
  }
}
