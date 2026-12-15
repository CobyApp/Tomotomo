import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../data/voice/voice_engine.dart';
import '../../data/voice/voice_pack.dart';
import '../locale/languages.dart';
import 'system_voices.dart';

/// Reads friend-language text aloud, offline. One shared instance: starting a
/// new line stops the previous one.
///
/// Each language uses its downloaded voice pack when there is one (much more
/// natural than the phone's voices): Kokoro for English and Mandarin,
/// Supertonic for Japanese and Korean. Without one, or if it fails, the best
/// voice the phone has: Premium, then Enhanced, then the basic one.
class Speaker {
  Speaker._();

  static final Speaker instance = Speaker._();

  /// Set at startup; empty in tests and before the app is ready.
  List<VoicePack> voicePacks = const [];

  FlutterTts? _tts;
  String? _voiceKey;
  final Map<VoiceModel, VoiceEngine> _engines = {};
  AudioPlayer? _player;
  int _turn = 0;

  /// Friends whose voice is a man's. Custom friends default to a woman's
  /// until the app lets the user choose.
  static const _maleFriends = {'junho', 'jack', 'wangwei'};

  static bool isMale(String? friendId) => _maleFriends.contains(friendId);

  /// Normal and slow speech rates. flutter_tts uses 0.5 as the platform's
  /// normal rate on iOS and 1.0 on Android.
  static double _rate({required bool slow}) {
    final normal = defaultTargetPlatform == TargetPlatform.iOS ? 0.5 : 1.0;
    return slow ? normal * 0.6 : normal;
  }

  static String _locale(String language) => switch (normalizeLang(language)) {
    'ko' => 'ko-KR',
    'en' => 'en-US',
    'zh' => 'zh-CN',
    _ => 'ja-JP',
  };

  /// The voice pack that speaks [language], downloaded or not.
  static VoicePackInfo packFor(String language) {
    final lang = normalizeLang(language);
    return VoicePackInfo.all.firstWhere(
      (p) => p.languages.contains(lang),
      orElse: () => VoicePackInfo.kokoro,
    );
  }

  Future<FlutterTts> _engine() async {
    final existing = _tts;
    if (existing != null) return existing;
    final tts = FlutterTts();
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // Play through the silent switch, like any app's "listen" button, and
      // duck other audio instead of stopping it.
      await tts.setSharedInstance(true);
      await tts.setIosAudioCategory(
        IosTextToSpeechAudioCategory.playback,
        [IosTextToSpeechAudioCategoryOptions.duckOthers],
        IosTextToSpeechAudioMode.spokenAudio,
      );
    }
    _tts = tts;
    return tts;
  }

  Future<AudioPlayer> _audio() async {
    final existing = _player;
    if (existing != null) return existing;
    final player = AudioPlayer();
    await player.setAudioContext(
      AudioContext(
        iOS: AudioContextIOS(
          category: AVAudioSessionCategory.playback,
          options: const {AVAudioSessionOptions.duckOthers},
        ),
        android: const AudioContextAndroid(
          contentType: AndroidContentType.speech,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.gainTransientMayDuck,
        ),
      ),
    );
    return _player = player;
  }

  Future<VoiceEngine?> _packEngine(VoiceModel model) async {
    final pack = voicePacks.where((p) => p.info.model == model).firstOrNull;
    if (pack == null || !pack.isReady) return null;
    final dir = await pack.modelDir();
    final existing = _engines[model];
    if (existing != null && existing.modelDir == dir) return existing;
    existing?.dispose();
    return _engines[model] = VoiceEngine(model, dir);
  }

  /// Drops a loaded voice model, e.g. after its pack is deleted.
  void resetVoicePack(VoiceModel model) {
    _engines.remove(model)?.dispose();
  }

  /// Speaks [text] in [language] (`ko|ja|en|zh`) in the voice of [friendId].
  /// Failures are logged and swallowed: a missing voice should never break
  /// the screen.
  Future<void> speak(
    String text,
    String language, {
    bool slow = false,
    String? friendId,
  }) async {
    final line = text.trim();
    if (line.isEmpty) return;
    await stop();
    final turn = _turn;
    final male = isMale(friendId);
    final lang = normalizeLang(language);
    final model = packFor(lang).model;
    try {
      final engine = await _packEngine(model);
      if (engine != null) {
        final path = await engine.synthesize(
          line,
          language: lang,
          speaker: VoiceSpeakers.forLanguage(model, lang, male: male),
          speed: slow ? 0.75 : 1.0,
        );
        // Another line was asked for while this one was being made.
        if (turn != _turn) return;
        final player = await _audio();
        await player.play(DeviceFileSource(path));
        return;
      }
    } catch (e) {
      debugPrint('Voice pack failed, using the phone voice: $e');
    }
    if (turn != _turn) return;
    await _speakWithPhone(line, language, slow: slow, male: male);
  }

  Future<void> _speakWithPhone(
    String line,
    String language, {
    required bool slow,
    required bool male,
  }) async {
    try {
      final tts = await _engine();
      final locale = _locale(language);
      final key = '$locale/${male ? 'm' : 'f'}';
      if (_voiceKey != key) {
        await tts.setLanguage(locale);
        final best = SystemVoices.best(
          await SystemVoices.all(tts),
          locale,
          gender: male ? 'male' : 'female',
        );
        if (best != null) await tts.setVoice(best.asSetting);
        _voiceKey = key;
      }
      await tts.setSpeechRate(_rate(slow: slow));
      await tts.speak(line);
    } catch (e) {
      debugPrint('Speaker failed: $e');
    }
  }

  /// The phone voice each language would use, best first, for Settings.
  Future<SystemVoice?> phoneVoiceFor(String language) async {
    try {
      final tts = await _engine();
      SystemVoices.refresh();
      _voiceKey = null;
      return SystemVoices.best(await SystemVoices.all(tts), _locale(language));
    } catch (_) {
      return null;
    }
  }

  /// Stops what is playing, and a line still being made from playing later.
  Future<void> stop() async {
    _turn++;
    try {
      await _tts?.stop();
    } catch (_) {}
    try {
      await _player?.stop();
    } catch (_) {}
  }
}
