import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'voice_pack.dart';

/// Which voice in a pack speaks for a friend.
abstract final class VoiceSpeakers {
  // Kokoro v1.0 (sherpa-onnx kokoro-multi-lang-v1_0).
  static const enFemale = 3; // af_heart
  static const enMale = 16; // am_michael
  static const zhFemale = 47; // zf_xiaoxiao
  static const zhMale = 50; // zm_yunxi

  // Supertonic 3: voice.bin holds the styles in file-name order, F1..F5
  // then M1..M5.
  static const supertonicFemale = 0; // F1
  static const supertonicMale = 5; // M1

  static int forLanguage(
    VoiceModel model,
    String language, {
    required bool male,
  }) => switch (model) {
    VoiceModel.supertonic => male ? supertonicMale : supertonicFemale,
    VoiceModel.kokoro =>
      language == 'zh'
          ? (male ? zhMale : zhFemale)
          : (male ? enMale : enFemale),
  };
}

/// Speaks with one voice pack in a worker isolate that keeps the model
/// loaded, so the UI never stalls on loading or synthesis. The first line
/// after launch pays for loading the model (a second or two); later lines
/// only synthesize.
class VoiceEngine {
  VoiceEngine(this.model, this.modelDir);

  final VoiceModel model;
  final String modelDir;

  Isolate? _isolate;
  SendPort? _worker;
  Future<SendPort>? _starting;

  static var _seq = 0;

  Future<SendPort> _start() {
    final existing = _worker;
    if (existing != null) return Future.value(existing);
    return _starting ??= () async {
      final ready = ReceivePort();
      _isolate = await Isolate.spawn(
        _workerMain,
        _WorkerStart(ready.sendPort, model, modelDir),
      );
      final first = await ready.first;
      if (first is! SendPort) {
        _starting = null;
        throw StateError('Voice engine failed to start: $first');
      }
      return _worker = first;
    }();
  }

  /// Writes [text] in [language] as speech to a WAV file; returns its path.
  Future<String> synthesize(
    String text, {
    required String language,
    required int speaker,
    double speed = 1.0,
  }) async {
    final worker = await _start();
    final dir = Directory.systemTemp.path;
    final out = '$dir/tomotomo_voice_${_seq++ % 4}.wav';
    final reply = ReceivePort();
    worker.send(_Job(text, language, speaker, speed, out, reply.sendPort));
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
  const _WorkerStart(this.reply, this.model, this.modelDir);
  final SendPort reply;
  final VoiceModel model;
  final String modelDir;
}

class _Job {
  const _Job(
    this.text,
    this.language,
    this.speaker,
    this.speed,
    this.out,
    this.reply,
  );
  final String text;
  final String language;
  final int speaker;
  final double speed;
  final String out;
  final SendPort reply;
}

sherpa.OfflineTtsConfig _config(VoiceModel model, String dir) {
  String existing(List<String> names) =>
      names.map((n) => '$dir/$n').where((p) => File(p).existsSync()).join(',');
  return switch (model) {
    VoiceModel.kokoro => sherpa.OfflineTtsConfig(
      model: sherpa.OfflineTtsModelConfig(
        kokoro: sherpa.OfflineTtsKokoroModelConfig(
          model: '$dir/model.int8.onnx',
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
    VoiceModel.supertonic => sherpa.OfflineTtsConfig(
      model: sherpa.OfflineTtsModelConfig(
        supertonic: sherpa.OfflineTtsSupertonicModelConfig(
          durationPredictor: '$dir/duration_predictor.int8.onnx',
          textEncoder: '$dir/text_encoder.int8.onnx',
          vectorEstimator: '$dir/vector_estimator.int8.onnx',
          vocoder: '$dir/vocoder.int8.onnx',
          ttsJson: '$dir/tts.json',
          unicodeIndexer: '$dir/unicode_indexer.bin',
          voiceStyle: '$dir/voice.bin',
        ),
        numThreads: 2,
      ),
    ),
  };
}

Future<void> _workerMain(_WorkerStart start) async {
  final sherpa.OfflineTts tts;
  try {
    sherpa.initBindings();
    tts = sherpa.OfflineTts(_config(start.model, start.modelDir));
  } catch (e) {
    start.reply.send('$e');
    return;
  }
  final jobs = ReceivePort();
  start.reply.send(jobs.sendPort);
  await for (final message in jobs) {
    if (message is! _Job) continue;
    try {
      final audio = switch (start.model) {
        VoiceModel.kokoro => tts.generate(
          text: message.text,
          sid: message.speaker,
          speed: message.speed,
        ),
        // The language is a generation option: the same model reads all.
        VoiceModel.supertonic => tts.generateWithConfig(
          text: message.text,
          config: sherpa.OfflineTtsGenerationConfig(
            sid: message.speaker,
            speed: message.speed,
            extra: {'lang': message.language},
          ),
        ),
      };
      if (audio.samples.isEmpty) throw StateError('no audio');
      final ok = sherpa.writeWave(
        filename: message.out,
        samples: audio.samples,
        sampleRate: audio.sampleRate,
      );
      if (!ok) throw StateError('could not write audio');
      message.reply.send(['ok', message.out]);
    } catch (e) {
      debugPrint('Voice synthesis failed: $e');
      message.reply.send(['error', e is StateError ? e.message : '$e']);
    }
  }
}
