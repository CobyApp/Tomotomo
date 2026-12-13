import '../text/script_checks.dart';

/// Whether a suggested rewrite of the learner's message is worth showing.
///
/// A small on-device model sometimes "corrects" a message that was fine, or
/// answers with a translation of a message written in another language. Only a
/// rewrite of a message the learner wrote in the friend's language, that is in
/// that language itself and actually differs, survives.
bool correctionIsUseful({
  required String userMessage,
  required String? correction,
  required String friendLanguage,
}) {
  final fix = correction?.trim() ?? '';
  if (fix.isEmpty) return false;
  if (!dominantScriptIs(userMessage, friendLanguage)) return false;
  if (!dominantScriptIs(fix, friendLanguage)) return false;
  return _comparable(fix) != _comparable(userMessage);
}

/// Lower-cased, with whitespace and punctuation removed, so a rewrite that only
/// adds a full stop or changes "!" to "！" is not shown as a correction.
String _comparable(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[\s\p{P}\p{S}]', unicode: true), '');
