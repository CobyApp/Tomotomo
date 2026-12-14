import 'package:flutter/foundation.dart' show visibleForTesting;
import 'dart:convert';

import '../../domain/entities/character.dart';
import '../../domain/entities/chat_message.dart';

/// Reads a JSON string value for [key] after `"key": "` with escape handling (recovery when full JSON is invalid).
String? _extractJsonStringValue(String s, String key) {
  final re = RegExp('"${RegExp.escape(key)}"\\s*:\\s*"');
  final m = re.firstMatch(s);
  if (m == null) return null;
  var i = m.end;
  final out = StringBuffer();
  while (i < s.length) {
    final c = s[i];
    if (c == r'\') {
      if (i + 1 >= s.length) break;
      final n = s[i + 1];
      switch (n) {
        case 'n':
          out.write('\n');
          i += 2;
          continue;
        case 'r':
          out.write('\r');
          i += 2;
          continue;
        case 't':
          out.write('\t');
          i += 2;
          continue;
        case r'\':
          out.write(r'\');
          i += 2;
          continue;
        case '"':
          out.write('"');
          i += 2;
          continue;
        case 'u':
          if (i + 5 < s.length) {
            final hex = s.substring(i + 2, i + 6);
            final code = int.tryParse(hex, radix: 16);
            if (code != null) {
              out.writeCharCode(code);
              i += 6;
              continue;
            }
          }
          break;
        default:
          out.write(n);
          i += 2;
          continue;
      }
    }
    if (c == '"' && _closesString(s, i)) break;
    out.write(c);
    i++;
  }
  return out.toString();
}

/// Whether the `"` at [i] in [s] ends a JSON string: only when what follows
/// (after spaces) is JSON structure — `,` `}` `]` `:` — or the end.
bool _closesString(String s, int i) {
  var j = i + 1;
  while (j < s.length && ' \t\r\n'.contains(s[j])) {
    j++;
  }
  return j >= s.length || ',}]:'.contains(s[j]);
}

/// Escapes double quotes that a model left raw inside JSON string values, e.g.
/// `{"meaning_en":"Means "movie"; ..."}` → `... "Means \"movie\"; ..."`.
/// Text outside strings and already-escaped quotes are left alone.
@visibleForTesting
String repairInnerQuotes(String s) {
  final out = StringBuffer();
  var inString = false;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (inString && c == r'\' && i + 1 < s.length) {
      out
        ..write(c)
        ..write(s[i + 1]);
      i++;
      continue;
    }
    if (c == '"') {
      if (!inString) {
        inString = true;
      } else if (_closesString(s, i)) {
        inString = false;
      } else {
        out.write(r'\"');
        continue;
      }
    }
    out.write(c);
  }
  return out.toString();
}

/// When [json.decode] fails, recover `content` and optional flat vocabulary fields from broken output.
Map<String, dynamic>? _fallbackMapFromLooseJsonText(String s) {
  final content = _extractJsonStringValue(s, 'content') ??
      _extractJsonStringValue(s, 'message') ??
      _extractJsonStringValue(s, 'reply') ??
      _extractJsonStringValue(s, 'text');
  if (content == null || content.isEmpty) return null;

  final meaningJa = _extractJsonStringValue(s, 'meaning_ja') ?? _extractJsonStringValue(s, 'meaningJa');
  final meaningKo = _extractJsonStringValue(s, 'meaning_ko') ?? _extractJsonStringValue(s, 'meaningKo');
  final meaningEn = _extractJsonStringValue(s, 'meaning_en') ?? _extractJsonStringValue(s, 'meaningEn');
  final meaningZh = _extractJsonStringValue(s, 'meaning_zh') ?? _extractJsonStringValue(s, 'meaningZh');
  final meaning = _extractJsonStringValue(s, 'meaning');
  final hasMeaning = [meaningJa, meaningKo, meaningEn, meaningZh, meaning]
      .any((e) => e != null && e.toString().trim().isNotEmpty);
  if (!hasMeaning) {
    return {'content': content};
  }

  final word = _extractJsonStringValue(s, 'word') ?? _extractJsonStringValue(s, 'term');
  final w = (word != null && word.trim().isNotEmpty) ? word.trim() : content.trim();

  final item = <String, dynamic>{'word': w};
  final reading = _extractJsonStringValue(s, 'reading');
  if (reading != null && reading.trim().isNotEmpty) item['reading'] = reading.trim();
  if (meaningJa != null && meaningJa.trim().isNotEmpty) item['meaning_ja'] = meaningJa.trim();
  if (meaningKo != null && meaningKo.trim().isNotEmpty) item['meaning_ko'] = meaningKo.trim();
  if (meaningEn != null && meaningEn.trim().isNotEmpty) item['meaning_en'] = meaningEn.trim();
  if (meaningZh != null && meaningZh.trim().isNotEmpty) item['meaning_zh'] = meaningZh.trim();
  if (meaning != null && meaning.trim().isNotEmpty) item['meaning'] = meaning.trim();

  return {'content': content, 'vocabulary': [item]};
}

/// Pulls a JSON object from model output (handles extra prose / fences / mildly invalid JSON).
Map<String, dynamic> extractJsonObject(String raw) {
  var s = raw.trim();
  if (s.isEmpty) throw FormatException('Empty model response');
  s = s.replaceAll('```json', '').replaceAll('```JSON', '').replaceAll('```', '').trim();

  final start = s.indexOf('{');
  if (start == -1) {
    if (s.isNotEmpty) return {'content': s};
    throw FormatException('No JSON object in response');
  }

  // Small models copy quotes into values unescaped ("Means "movie"; ...").
  // That broke the whole object, and the fallback below keeps one word, so the
  // word list collapsed to a single entry glossed "Means". Repair first.
  final repaired = repairInnerQuotes(s);
  if (repaired != s) {
    final r = repaired.lastIndexOf('}');
    if (r > start) {
      try {
        final decoded = json.decode(repaired.substring(start, r + 1));
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
  }

  Object? lastError;
  var end = s.lastIndexOf('}');
  while (end > start) {
    final slice = s.substring(start, end + 1);
    try {
      final decoded = json.decode(slice);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
      lastError = 'JSON root is not an object';
    } catch (e) {
      lastError = e;
    }
    end = s.lastIndexOf('}', end - 1);
  }

  final recovered = _fallbackMapFromLooseJsonText(s);
  if (recovered != null) return recovered;

  // A reply written as plain text followed by a broken object: the text is
  // the reply. Better a reply without a study note (the repair pass may
  // still add one) than no reply at all.
  final lead = s.substring(0, start).trim();
  if (lead.isNotEmpty) return {'content': lead};

  throw FormatException('No valid JSON object in response (${lastError ?? 'unknown'})');
}

String? _firstNonEmptyString(Map<String, dynamic> m, List<String> keys) {
  for (final k in keys) {
    final v = m[k];
    if (v == null) continue;
    final t = v.toString().trim();
    if (t.isNotEmpty) return t;
  }
  return null;
}

/// If the model wraps payload in `response` / `data` / `result`, use the inner map for lookups.
Map<String, dynamic> _effectiveRoot(Map<String, dynamic> json) {
  if (_firstNonEmptyString(json, const ['content', 'message', 'reply', 'text']) != null) {
    return json;
  }
  for (final k in const ['response', 'data', 'result', 'body', 'output', 'payload']) {
    final inner = json[k];
    if (inner is Map) {
      return Map<String, dynamic>.from(inner);
    }
  }
  return json;
}

const List<String> _vocabularyArrayKeys = [
  'vocabulary',
  'words',
  'vocabs',
  'terms',
  'key_terms',
  'keyTerms',
  'items',
  'list',
  'entries',
  'vocab_list',
  'vocabList',
];

/// Picks vocabulary array/object from [root] or nested `data` / `response` maps.
dynamic _pickVocabularyRawFromMap(Map<String, dynamic> root) {
  for (final k in _vocabularyArrayKeys) {
    final v = root[k];
    if (v != null) return v;
  }
  for (final wrap in const ['data', 'response', 'result', 'payload', 'body', 'output']) {
    final inner = root[wrap];
    if (inner is Map) {
      final m = Map<String, dynamic>.from(inner);
      for (final k in _vocabularyArrayKeys) {
        final v = m[k];
        if (v != null) return v;
      }
    }
  }
  return null;
}

/// Unwrap JSON-in-string, `{ "items": [...] }`, etc.
dynamic _unwrapVocabularyDynamic(dynamic raw) {
  if (raw == null) return null;
  if (raw is String) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    try {
      return _unwrapVocabularyDynamic(json.decode(t));
    } catch (_) {
      return null;
    }
  }
  if (raw is List) return raw;
  if (raw is Map) {
    final m = Map<String, dynamic>.from(raw);
    for (final k in _vocabularyArrayKeys) {
      final v = m[k];
      if (v is List && v.isNotEmpty) return v;
      if (v is String) {
        final u = _unwrapVocabularyDynamic(v);
        if (u is List) return u;
      }
    }
    return raw;
  }
  return null;
}

/// Maps common alternate LLM keys onto the names [Vocabulary.tryParseLoose] expects.
Map<String, dynamic> _normalizeVocabularyEntryAliases(Map<String, dynamic> m) {
  final o = Map<String, dynamic>.from(m);

  void copyIfEmpty(String target, List<String> sources) {
    if (_firstNonEmptyString(o, [target]) != null) return;
    final v = _firstNonEmptyString(o, sources);
    if (v != null) o[target] = v;
  }

  copyIfEmpty('meaning_ko', ['korean', 'ko_gloss', 'korean_gloss', 'definition_ko', 'def_ko']);
  copyIfEmpty('meaning_ja', ['ja_gloss', 'ja_meaning', 'japanese_meaning', 'nihongo', 'def_ja', 'definition_ja']);
  copyIfEmpty('meaning_en', ['english', 'en_gloss', 'english_meaning', 'definition_en', 'def_en']);
  copyIfEmpty('meaning_zh', ['chinese', 'zh_gloss', 'chinese_meaning', 'definition_zh', 'def_zh']);
  copyIfEmpty('word', [
    'headword', 'lemma', 'token', 'surface_form', 'surfaceForm',
    '表記', '見出し語', // ja
    '단어', '낱말', // ko
    '单词', '词', '词语', '汉字', // zh
  ]);
  copyIfEmpty('reading', [
    'pronunciation',
    'yomi', 'furigana', 'romaji', // ja
    'romaja', 'romanization', // ko
    'pinyin', // zh
    'ipa', 'phonetic', // en
  ]);

  return o;
}

/// If the model nested one entry as `vocab` / `entry` / `item`.
Map<String, dynamic>? _unwrapNestedVocabEntry(Map<String, dynamic> m) {
  for (final k in const ['vocab', 'entry', 'item', 'row', 'card']) {
    final inner = m[k];
    if (inner is Map) return Map<String, dynamic>.from(inner);
  }
  return null;
}

List<Vocabulary>? _parseVocabularyField(
  dynamic raw, {
  required VocabularyMeaningPickMode meaningMode,
  required String friendLanguage,
}) {
  raw = _unwrapVocabularyDynamic(raw);
  if (raw == null) return null;

  if (raw is Map) {
    final nested = _unwrapNestedVocabEntry(Map<String, dynamic>.from(raw));
    final map = _normalizeVocabularyEntryAliases(nested ?? Map<String, dynamic>.from(raw));
    final v = Vocabulary.tryParseLoose(
      map,
      meaningMode: meaningMode,
      friendLanguage: friendLanguage,
    );
    return v == null ? null : [v];
  }
  if (raw is! List) return null;
  final out = <Vocabulary>[];
  for (final item in raw) {
    if (item is! Map) continue;
    var map = Map<String, dynamic>.from(item);
    final nested = _unwrapNestedVocabEntry(map);
    if (nested != null) map = nested;
    map = _normalizeVocabularyEntryAliases(map);
    final v = Vocabulary.tryParseLoose(
      map,
      meaningMode: meaningMode,
      friendLanguage: friendLanguage,
    );
    if (v != null) out.add(v);
  }
  return out.isEmpty ? null : out;
}

/// If the model put a single vocabulary row on the root (valid JSON but wrong shape), hoist into `vocabulary`.
Map<String, dynamic> _hoistFlatVocabularyIntoArray(Map<String, dynamic> root) {
  final raw = _pickVocabularyRawFromMap(root);
  if (raw is List && raw.isNotEmpty) return root;

  final meaningJa = _firstNonEmptyString(root, const ['meaning_ja', 'meaningJa', 'gloss_ja']);
  final meaningKo = _firstNonEmptyString(root, const [
    'meaning_ko',
    'meaningKo',
    'korean_meaning',
    'gloss_ko',
    'ko_meaning',
  ]);
  final meaningEn = _firstNonEmptyString(root, const ['meaning_en', 'meaningEn', 'gloss_en']);
  final meaningZh = _firstNonEmptyString(root, const ['meaning_zh', 'meaningZh', 'gloss_zh']);
  final meaning = _firstNonEmptyString(root, const [
    'meaning', 'definition', 'gloss', 'translation', 'mean', 'sense',
    '意味', '訳', // ja
    '뜻', '의미', // ko
    '意思', '释义', '含义', // zh
  ]);
  if (meaningJa == null &&
      meaningKo == null &&
      meaningEn == null &&
      meaningZh == null &&
      meaning == null) {
    return root;
  }

  final content = _firstNonEmptyString(root, const [
        'content',
        'message',
        'reply',
        'text',
        'response',
        'answer',
        'utterance',
        '発話', // ja
        '발화', // ko
        '回复', '回答', // zh
      ]) ??
      '';
  final word = _firstNonEmptyString(root, const [
    'word', 'term', 'expression', 'surface',
    '単語', // ja
    '단어', // ko
    '单词', '词', // zh
  ]);
  final w = (word != null && word.isNotEmpty) ? word : content.trim();
  if (w.isEmpty) return root;

  // Four reading systems, not one: hiragana, Revised Romanization, Hanyu Pinyin
  // and IPA. A model often names this key after the system it was asked for.
  final reading = _firstNonEmptyString(root, const [
    'reading', 'read', 'pronunciation',
    'yomi', 'hiragana', 'kana', 'furigana', // ja
    'romaja', 'romanization', 'romanized', // ko
    'pinyin', '拼音', // zh
    'ipa', 'phonetic', // en
  ]);

  final item = <String, dynamic>{'word': w};
  if (reading != null && reading.isNotEmpty) item['reading'] = reading;
  if (meaningJa != null && meaningJa.isNotEmpty) item['meaning_ja'] = meaningJa;
  if (meaningKo != null && meaningKo.isNotEmpty) item['meaning_ko'] = meaningKo;
  if (meaningEn != null && meaningEn.isNotEmpty) item['meaning_en'] = meaningEn;
  if (meaningZh != null && meaningZh.isNotEmpty) item['meaning_zh'] = meaningZh;
  if (meaning != null && meaning.isNotEmpty) item['meaning'] = meaning;

  final out = Map<String, dynamic>.from(root);
  out['vocabulary'] = [item];
  return out;
}

/// Maps LLM JSON payload to [ChatMessage] with alternate key names.
/// [meaningMode] is required on purpose: it used to fall back to a value derived
/// from the character, which could only ever answer "Korean or Japanese gloss",
/// so any new caller that forgot to pass it silently gave English and Chinese
/// learners Korean glosses. Build it with [meaningPickModeForApp].
ChatMessage chatMessageFromAiJsonMap(
  Map<String, dynamic> json,
  Character character, {
  required VocabularyMeaningPickMode meaningMode,
}) {
  final root = _hoistFlatVocabularyIntoArray(_effectiveRoot(json));

  final content = _firstNonEmptyString(root, const [
        'content',
        'message',
        'reply',
        'text',
        'response',
        'answer',
        'utterance',
        '発話', // ja
        '발화', // ko
        '回复', '回答', // zh
      ]) ??
      '';

  final lineTranslation = _firstNonEmptyString(root, const [
    'full_translation',
    'message_translation',
    'utterance_translation',
    'line_translation',
    'sentence_translation',
    'translation_full',
    'whole_line_translation',
  ]);

  final explanation = _firstNonEmptyString(root, const [
    'explanation',
    'grammar_explanation',
    'grammarExplanation',
    'grammar_note',
    'note',
    'notes',
    '설명', '한글설명', 'korean_explanation', // ko
    '解説', '説明', // ja
    '说明', '解释', // zh
    'english_explanation', // en
    'learning_note',
    'learningNote',
    'brief_explanation',
    'line_note',
    'hint',
    'hints',
    'details',
    'detail',
    'description',
    'analysis',
  ]);

  final vocabulary = _parseVocabularyField(
    _pickVocabularyRawFromMap(root),
    meaningMode: meaningMode,
    friendLanguage: character.friendLanguage,
  );

  // The learner's message, rewritten naturally. Also accepts a nested
  // {"natural": ..., "why": ...} object, a shape small models drift into.
  String? correction = _firstNonEmptyString(root, const [
    'correction',
    'natural',
    'corrected',
    'natural_version',
  ]);
  String? correctionNote = _firstNonEmptyString(root, const [
    'correction_note',
    'correctionNote',
    'correction_reason',
  ]);
  final nested = root['correction'];
  if (nested is Map) {
    final m = Map<String, dynamic>.from(nested);
    correction = _firstNonEmptyString(m, const ['natural', 'text', 'correction']);
    correctionNote ??= _firstNonEmptyString(m, const ['why', 'note', 'reason']);
  }

  return ChatMessage(
    content: content,
    role: 'assistant',
    timestamp: DateTime.now(),
    explanation: explanation,
    lineTranslation: lineTranslation,
    vocabulary: vocabulary,
    correction: correction,
    correctionNote: correction == null ? null : correctionNote,
  );
}
