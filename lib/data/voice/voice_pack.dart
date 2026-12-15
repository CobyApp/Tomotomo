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
    required this.dirName,
    required this.url,
    required this.byteCount,
    required this.sha256Hex,
    required this.requiredFiles,
    required this.languages,
  });

  final VoiceModel model;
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
  bool _cancelled = false;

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

  Future<bool> _complete(String dir) async {
    for (final name in info.requiredFiles) {
      final type = await FileSystemEntity.type('$dir/$name');
      if (type == FileSystemEntityType.notFound) return false;
    }
    return true;
  }

  Future<void> install() async {
    if (_phase == VoicePackPhase.downloading ||
        _phase == VoicePackPhase.extracting) {
      return;
    }
    _cancelled = false;
    _error = null;
    // Already unpacked (an earlier check ran before the files were done).
    if (await _complete(await modelDir())) {
      _set(VoicePackPhase.ready, progress: 1);
      return;
    }
    _set(VoicePackPhase.downloading, progress: 0);
    final voices = await _voicesDir();
    await voices.create(recursive: true);
    final archive = File('${voices.path}/${info.dirName}.tar.bz2');
    try {
      await _download(archive);
      if (_cancelled) return;
      _set(VoicePackPhase.extracting, progress: 1);
      final out = voices.path;
      final target = await modelDir();
      await Isolate.run(() async {
        final partial = Directory(target);
        if (await partial.exists()) await partial.delete(recursive: true);
        await extractFileToDisk(archive.path, out, verify: true);
      });
      final complete = await _complete(target);
      if (!complete) {
        throw StateError('The voice pack is missing files after unpacking');
      }
      _set(VoicePackPhase.ready);
    } catch (e) {
      if (_cancelled) return;
      debugPrint('Voice pack install failed: $e');
      _error = e;
      _set(VoicePackPhase.error);
    } finally {
      _client?.close();
      _client = null;
      if (await archive.exists()) {
        try {
          await archive.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _download(File into) async {
    final client = _client = http.Client();
    final response = await client.send(
      http.Request('GET', Uri.parse(info.url)),
    );
    if (response.statusCode != 200) {
      throw HttpException('Voice pack HTTP ${response.statusCode}');
    }
    final total = response.contentLength ?? info.byteCount;
    final sink = into.openWrite();
    final digestSink = _DigestSink();
    final hasher = sha256.startChunkedConversion(digestSink);
    var received = 0;
    var lastShown = 0.0;
    try {
      await for (final chunk in response.stream) {
        if (_cancelled) throw const _Cancelled();
        sink.add(chunk);
        hasher.add(chunk);
        received += chunk.length;
        final p = (received / total).clamp(0.0, 1.0);
        if (p - lastShown >= 0.005) {
          lastShown = p;
          _set(VoicePackPhase.downloading, progress: p);
        }
      }
    } finally {
      await sink.close();
    }
    hasher.close();
    final hex = digestSink.value.toString();
    if (hex != info.sha256Hex) {
      throw StateError('Voice pack checksum mismatch ($hex)');
    }
  }

  void cancel() {
    if (_phase != VoicePackPhase.downloading) return;
    _cancelled = true;
    _client?.close();
    _set(VoicePackPhase.notInstalled, progress: 0);
  }

  Future<void> delete() async {
    try {
      final dir = Directory(await modelDir());
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (e) {
      debugPrint('Voice pack delete failed: $e');
    }
    _set(VoicePackPhase.notInstalled, progress: 0);
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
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
