import '../../core/locale/languages.dart';

/// Which JSON keys to prefer when filling [Vocabulary.meaning] (LLMs often send both JA/KO fields).
enum VocabularyMeaningPickMode {
  /// Japanese-speaking tutor, Korean study notes: prefer Korean gloss keys; do not take `meaning_ja` before `meaning`.
  preferKoreanGloss,

  /// Korean friend, Japanese study notes: prefer Japanese gloss keys.
  preferJapaneseGloss,

  /// Japanese immersion or local cache: prefer generic `meaning`, then others.
  neutral,

  /// English study notes: prefer English gloss keys.
  preferEnglishGloss,

  /// Chinese study notes: prefer Chinese gloss keys.
  preferChineseGloss,
}

/// Gloss preference driven by the learner's app UI language, so cached and
/// freshly-parsed vocabulary meanings are picked consistently in every language.
VocabularyMeaningPickMode meaningPickModeForApp(String appLanguageCode) {
  final lang = appLanguageCode.toLowerCase();
  if (lang.startsWith('ja')) return VocabularyMeaningPickMode.preferJapaneseGloss;
  if (lang.startsWith('en')) return VocabularyMeaningPickMode.preferEnglishGloss;
  if (lang.startsWith('zh')) return VocabularyMeaningPickMode.preferChineseGloss;
  return VocabularyMeaningPickMode.preferKoreanGloss;
}

/// Key aliases the model may use instead of the ones the prompt asks for.
///
/// These lists were written when the app taught only Japanese and Korean, so
/// they covered `単語` / `読み` / `뜻` and nothing else. A model prompted about
/// Chinese naturally emits `单词` or `拼音`, and one prompted about English emits
/// `ipa` — neither was listed, so the field was silently dropped. Every list now
/// covers all four languages, and lives in ONE place instead of being repeated
/// per gloss mode, which is how the gap went unnoticed.
const List<String> _wordKeyAliases = [
  'word', 'term', 'expression', 'surface', 'headword', 'lemma', 'token',
  'phrase',
  // Japanese
  '単語', '表記', '見出し語', 'japanese',
  // Korean
  '단어', '낱말', 'hangul', 'korean_word', 'word_ko', 'wordKo', 'phrase_ko',
  'surface_ko', 'expression_ko',
  // Chinese
  '单词', '词', '词语', '生词', '汉字', 'hanzi', 'chinese_word', 'pinyin_word',
  // English
  'english_word', 'word_en',
];

const List<String> _meaningKeyAliases = [
  'meaning', 'definition', 'gloss', 'translation', 'mean', 'sense',
  // Japanese
  '意味', '訳',
  // Korean
  '뜻', '의미',
  // Chinese
  '意思', '释义', '含义',
];

/// Pronunciation aid. The app uses four systems — hiragana, Revised
/// Romanization, Hanyu Pinyin and IPA — and a model often names the key after
/// the system rather than using the requested `reading`.
const List<String> _readingKeyAliases = [
  'reading', 'read', 'pronunciation', 'transcription',
  // Japanese
  'yomi', 'hiragana', 'kana', 'katakana', 'yomikata', 'furigana', 'ruby',
  'pronunciation_ja', 'pronunciationJa', 'yomi_ja', 'よみ', '読み', '読み方',
  // Korean
  'romaja', 'romanization', 'romanized', 'romanisation', '발음', '읽기',
  // Chinese
  'pinyin', 'pin_yin', 'pinyin_tone', '拼音', '注音',
  // English
  'ipa', 'phonetic', 'phonetics', 'phonemic',
];

class ChatMessage {
  /// Persistent local message identifier; null for optimistic rows.
  final String? serverId;
  final String content;
  final String role;
  final DateTime timestamp;
  final String? explanation;

  /// Full-line translation for learners (e.g. Japanese line → Korean).
  final String? lineTranslation;

  final List<Vocabulary>? vocabulary;

  /// On a friend reply: a more natural way to say the learner's message just
  /// before it, in the friend's language. Null when it was already natural.
  final String? correction;

  /// Why [correction] reads better, in the learner's UI language.
  final String? correctionNote;

  ChatMessage({
    this.serverId,
    required this.content,
    required this.role,
    required this.timestamp,
    this.explanation,
    this.lineTranslation,
    this.vocabulary,
    this.correction,
    this.correctionNote,
  });

  ChatMessage copyWith({
    String? serverId,
    String? content,
    String? role,
    DateTime? timestamp,
    String? explanation,
    String? lineTranslation,
    List<Vocabulary>? vocabulary,
    String? correction,
    String? correctionNote,
  }) {
    return ChatMessage(
      serverId: serverId ?? this.serverId,
      content: content ?? this.content,
      role: role ?? this.role,
      timestamp: timestamp ?? this.timestamp,
      explanation: explanation ?? this.explanation,
      lineTranslation: lineTranslation ?? this.lineTranslation,
      vocabulary: vocabulary ?? this.vocabulary,
      correction: correction ?? this.correction,
      correctionNote: correctionNote ?? this.correctionNote,
    );
  }

  Map<String, dynamic> toJson() => {
    if (serverId != null) 'serverId': serverId,
    'content': content,
    'role': role,
    'timestamp': timestamp.toIso8601String(),
    'explanation': explanation,
    'lineTranslation': lineTranslation,
    'vocabulary': vocabulary?.map((v) => v.toJson()).toList(),
    if (correction != null) 'correction': correction,
    if (correctionNote != null) 'correctionNote': correctionNote,
  };

  /// Reads a stored row.
  ///
  /// `content`, `role` and `timestamp` used to be cast and parsed unguarded. One
  /// malformed row — a legacy write, a partial save — made getMessages throw
  /// mid-loop, the caller swallowed it, and the room rendered COMPLETELY EMPTY
  /// while the Chats tab still showed a preview. A defaulted field loses far less
  /// than a whole conversation.
  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    serverId: json['serverId'] as String?,
    content: json['content']?.toString() ?? '',
    role: json['role']?.toString() ?? 'assistant',
    timestamp:
        DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    explanation: json['explanation'] as String?,
    lineTranslation: json['lineTranslation'] as String?,
    correction: json['correction'] as String?,
    correctionNote: json['correctionNote'] as String?,
    vocabulary: json['vocabulary'] != null
        ? () {
            final out = <Vocabulary>[];
            for (final v in json['vocabulary'] as List) {
              if (v is! Map) continue;
              final m = Map<String, dynamic>.from(v);
              final p = Vocabulary.tryParseLoose(
                m,
                meaningMode: VocabularyMeaningPickMode.neutral,
              );
              if (p != null) out.add(p);
            }
            return out.isEmpty ? null : out;
          }()
        : null,
  );
}

class Vocabulary {
  final String word;
  final String? reading;
  final String meaning;

  Vocabulary({required this.word, this.reading, required this.meaning});

  Map<String, dynamic> toJson() {
    return {'word': word, 'reading': reading, 'meaning': meaning};
  }

  factory Vocabulary.fromJson(Map<String, dynamic> json) {
    final parsed = tryParseLoose(json);
    if (parsed == null) {
      throw FormatException('Vocabulary.fromJson: missing word/meaning: $json');
    }
    return parsed;
  }

  static bool _hasHangul(String s) => RegExp(r'[가-힣]').hasMatch(s);

  static bool _hasKana(String s) => RegExp(r'[\u3040-\u30ff]').hasMatch(s);

  static bool _hasCjkUnified(String s) =>
      RegExp(r'[\u4e00-\u9fff]').hasMatch(s);

  /// Whether [t] can be a Korean gloss. Hangul says yes; kana, Han or Latin-only
  /// text says no — the last of those used to return true, so an English gloss
  /// was accepted as Korean and shown to a Korean-UI learner untranslated.
  static bool _looksLikeKoreanVocabMeaning(String t) {
    if (_hasHangul(t)) return true;
    if (_hasKana(t) || _hasCjkUnified(t)) return false;
    return !RegExp(r'[A-Za-z]').hasMatch(t);
  }

  /// Accepts common alternate keys from LLM / legacy rows.
  /// [friendLanguage] is the language of the HEADWORD; [meaningMode] is the
  /// language of the gloss. They are independent — a Chinese-UI learner can have
  /// a Korean friend — and the Hangul-preferring headword pick used to be gated
  /// on the gloss mode being Japanese, which in the two-language app implied
  /// "Korean friend" and no longer does.
  static Vocabulary? tryParseLoose(
    Map<String, dynamic> json, {
    VocabularyMeaningPickMode meaningMode = VocabularyMeaningPickMode.neutral,
    String? friendLanguage,
  }) {
    String? pickString(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v == null) continue;
        final t = v.toString().trim();
        if (t.isNotEmpty) return t;
      }
      return null;
    }

    String? pickFirstWhere(List<String> keys, bool Function(String t) accept) {
      for (final k in keys) {
        final v = json[k];
        if (v == null) continue;
        final t = v.toString().trim();
        if (t.isNotEmpty && accept(t)) return t;
      }
      return null;
    }

    // A Korean-speaking friend's headword is Hangul, so when several candidate
    // keys are present prefer the one that actually holds Hangul.
    final String? word = normalizeLang(friendLanguage) == 'ko'
        ? pickString(const [
                'word_ko', 'wordKo', 'korean_word', 'phrase_ko', 'surface_ko',
                'expression_ko', 'hangul',
              ]) ??
              pickFirstWhere(_wordKeyAliases, _hasHangul) ??
              pickString(_wordKeyAliases)
        : pickString(_wordKeyAliases);

    final String? meaning = switch (meaningMode) {
      VocabularyMeaningPickMode.preferKoreanGloss => () {
        const strictKo = [
          'meaning_ko',
          'meaningKo',
          'korean_meaning',
          'gloss_ko',
          'ko_meaning',
          'hint_ko',
          'korean',
          'ko_gloss',
        ];
        const jaFallback = ['meaning_ja', 'meaningJa', 'gloss_ja'];
        return pickString(strictKo) ??
            pickFirstWhere(_meaningKeyAliases, _looksLikeKoreanVocabMeaning) ??
            pickString(_meaningKeyAliases) ??
            pickString(jaFallback);
      }(),
      VocabularyMeaningPickMode.preferJapaneseGloss => pickString(const [
        'meaning_ja', 'meaningJa', 'gloss_ja', 'ja_meaning', 'ja_gloss',
        'japanese_meaning', 'nihongo',
        ..._meaningKeyAliases,
        'meaning_ko', 'meaningKo', 'korean_meaning', 'gloss_ko',
      ]),
      VocabularyMeaningPickMode.neutral => pickString(const [
        ..._meaningKeyAliases,
        'meaning_ko', 'meaningKo', 'korean_meaning', 'gloss_ko',
        'meaning_ja', 'meaningJa', 'gloss_ja',
      ]),
      VocabularyMeaningPickMode.preferEnglishGloss => pickString(const [
        'meaning_en', 'meaningEn', 'english_meaning', 'gloss_en', 'en_meaning',
        'english', 'en_gloss',
        ..._meaningKeyAliases,
        'meaning_ko', 'meaningKo', 'meaning_ja', 'meaningJa',
      ]),
      VocabularyMeaningPickMode.preferChineseGloss => pickString(const [
        'meaning_zh', 'meaningZh', 'chinese_meaning', 'gloss_zh', 'zh_meaning',
        'chinese', 'zh_gloss',
        ..._meaningKeyAliases,
        'meaning_ko', 'meaningKo', 'meaning_ja', 'meaningJa',
      ]),
    };
    if (word == null || meaning == null) return null;

    final reading = pickString(_readingKeyAliases);

    return Vocabulary(word: word, reading: reading, meaning: meaning);
  }
}
