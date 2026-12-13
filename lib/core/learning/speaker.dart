import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../locale/languages.dart';

/// Reads friend-language text aloud with the platform's built-in voices, so it
/// works offline and costs nothing. One shared instance: starting a new line
/// stops the previous one.
class Speaker {
  Speaker._();

  static final Speaker instance = Speaker._();

  FlutterTts? _tts;
  String? _language;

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

  /// Speaks [text] in [language] (`ko|ja|en|zh`). Failures are logged and
  /// swallowed: a missing voice should never break the screen.
  Future<void> speak(String text, String language, {bool slow = false}) async {
    final line = text.trim();
    if (line.isEmpty) return;
    try {
      final tts = await _engine();
      await tts.stop();
      final locale = _locale(language);
      if (_language != locale) {
        await tts.setLanguage(locale);
        _language = locale;
      }
      await tts.setSpeechRate(_rate(slow: slow));
      await tts.speak(line);
    } catch (e) {
      debugPrint('Speaker failed: $e');
    }
  }

  Future<void> stop() async {
    try {
      await _tts?.stop();
    } catch (_) {}
  }
}
