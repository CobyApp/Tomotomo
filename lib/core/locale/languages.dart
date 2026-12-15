import 'dart:ui' show PlatformDispatcher;

/// Stored as the app language to mean "whatever the phone is set to", which
/// is the default: the app follows the phone, English when the phone's
/// language is not one of ours.
const String kFollowDevice = 'system';

/// The phone's language as one of ours (English when unsupported).
String deviceLanguage() =>
    normalizeLang(PlatformDispatcher.instance.locale.languageCode);

/// Canonical UI + friend language codes. `zh` = Simplified (简体).
const Set<String> kSupportedLanguages = {'ko', 'ja', 'en', 'zh'};

/// The same languages in display order, for pickers and segmented rows.
///
/// Four screens each hardcoded their own copy of this list. They happened to
/// agree, but MaterialApp.supportedLocales was a fifth copy that had been left
/// at [ko, ja] — so English and Chinese users saw Korean in every OS-supplied
/// string. One source removes that failure mode.
const List<String> kSupportedLanguageList = ['ko', 'ja', 'en', 'zh'];

/// Normalizes an arbitrary code to a supported one; defaults to `ko`.
/// Anything unsupported (a French or German device, say) falls back to English,
/// the language most such users can read; it used to fall back to Korean.
String normalizeLang(String? code) {
  if (code == null) return 'en';
  final c = code.trim().toLowerCase();
  if (kSupportedLanguages.contains(c)) return c;
  if (c.startsWith('zh')) return 'zh';
  if (c.startsWith('ko')) return 'ko';
  if (c.startsWith('ja')) return 'ja';
  if (c.startsWith('en')) return 'en';
  return 'en';
}

/// The name of a language in its OWN script (endonym), for language pickers —
/// so a user can recognize and pick it regardless of the current UI language.
String languageEndonym(String code) {
  switch (normalizeLang(code)) {
    case 'ja':
      return '日本語';
    case 'en':
      return 'English';
    case 'zh':
      return '中文';
    case 'ko':
    default:
      return '한국어';
  }
}

/// Pronunciation-aid system used for a friend language's vocabulary.
enum ReadingSystem { hiragana, romaja, pinyin, ipa }

ReadingSystem readingSystemFor(String friendLanguage) {
  switch (normalizeLang(friendLanguage)) {
    case 'ja':
      return ReadingSystem.hiragana;
    case 'zh':
      return ReadingSystem.pinyin;
    case 'en':
      return ReadingSystem.ipa;
    case 'ko':
    default:
      return ReadingSystem.romaja;
  }
}
