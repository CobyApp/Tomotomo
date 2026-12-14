import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'kokoro_voice_pack.dart';

/// Kokoro v1.0 speaker ids (sherpa-onnx kokoro-multi-lang-v1_0).
abstract final class KokoroSpeakers {
  static const enFemale = 3; // af_heart
  static const enMale = 16; // am_michael
  static const zhFemale = 47; // zf_xiaoxiao
  static const zhMale = 50; // zm_yunxi

  static int forLanguage(String language, {required bool male}) =>
      language == 'zh'
      ? (male ? zhMale : zhFemale)
      : (male ? enMale : enFemale);
}

/// Speaks with Kokoro in a worker isolate that keeps the model loaded, so the
/// UI never stalls on loading or synthesis. The first line after launch pays
/// for loading the model (a second or two); later lines only synthesize.
class KokoroEngine {
  KokoroEngine(this.modelDir);

  final String modelDir;

  Isolate? _isolate;
  SendPort? _worker;
  Future<SendPort>? _starting;
  var _seq = 0;

  Future<SendPort> _start() {
    final existing = _worker;
    if (existing != null) return Future.value(existing);
    return _starting ??= () async {
      final ready = ReceivePort();
      _isolate = await Isolate.spawn(
        _workerMain,
        _WorkerStart(ready.sendPort, modelDir),
      );
      final first = await ready.first;
      if (first is! SendPort) {
        _starting = null;
        throw StateError('Voice engine failed to start: $first');
      }
      return _worker = first;
    }();
  }

  /// Writes [text] as speech to a WAV file and returns its path.
  Future<String> synthesize(
    String text, {
    required int speaker,
    double speed = 1.0,
  }) async {
    final worker = await _start();
    final dir = Directory.systemTemp.path;
    final out = '$dir/tomotomo_voice_${_seq++ % 4}.wav';
    final reply = ReceivePort();
    worker.send(_Job(text, speaker, speed, out, reply.sendPort));
    final result = await reply.first;
    if (result is List && result.length == 2 && result[0] == 'ok') {
      return result[1] as String;
    }
    throw StateError(
      'Voice synthesis failed: ${result is List ? result.last : result}',
    );
  }

  void dispose() {
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _worker = null;
    _starting = null;
  }
}

class _WorkerStart {
  const _WorkerStart(this.reply, this.modelDir);
  final SendPort reply;
  final String modelDir;
}

class _Job {
  const _Job(this.text, this.speaker, this.speed, this.out, this.reply);
  final String text;
  final int speaker;
  final double speed;
  final String out;
  final SendPort reply;
}

Future<void> _workerMain(_WorkerStart start) async {
  final sherpa.OfflineTts tts;
  try {
    sherpa.initBindings();
    final dir = start.modelDir;
    String existing(List<String> names) => names
        .map((n) => '$dir/$n')
        .where((p) => File(p).existsSync())
        .join(',');
    tts = sherpa.OfflineTts(
      sherpa.OfflineTtsConfig(
        model: sherpa.OfflineTtsModelConfig(
          kokoro: sherpa.OfflineTtsKokoroModelConfig(
            model: '$dir/${KokoroPackInfo.modelFile}',
            voices: '$dir/voices.bin',
            tokens: '$dir/tokens.txt',
            dataDir: '$dir/espeak-ng-data',
            lexicon: existing(['lexicon-us-en.txt', 'lexicon-zh.txt']),
          ),
          numThreads: 2,
        ),
        // Reads dates, phone numbers and numbers in Chinese as words.
        ruleFsts: existing(['date-zh.fst', 'phone-zh.fst', 'number-zh.fst']),
        maxNumSentences: 1,
      ),
    );
  } catch (e) {
    start.reply.send('$e');
    return;
  }
  final jobs = ReceivePort();
  start.reply.send(jobs.sendPort);
  await for (final message in jobs) {
    if (message is! _Job) continue;
    try {
      final audio = tts.generate(
        text: message.text,
        sid: message.speaker,
        speed: message.speed,
      );
      if (audio.samples.isEmpty) throw StateError('no audio');
      final ok = sherpa.writeWave(
        filename: message.out,
        samples: audio.samples,
        sampleRate: audio.sampleRate,
      );
      if (!ok) throw StateError('could not write audio');
      message.reply.send(['ok', message.out]);
    } catch (e) {
      debugPrint('Kokoro failed: $e');
      message.reply.send(['error', e is StateError ? e.message : '$e']);
    }
  }
}
