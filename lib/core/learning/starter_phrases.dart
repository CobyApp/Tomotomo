import '../locale/languages.dart';

/// First lines a learner can send to open a conversation, in the friend's
/// language. Shown as tappable suggestions in an empty chat room: writing the
/// very first sentence in a foreign language is the hardest step.
List<String> starterPhrasesFor(String friendLanguage) =>
    switch (normalizeLang(friendLanguage)) {
      'ko' => const ['안녕! 만나서 반가워', '오늘 뭐 했어?', '요즘 빠져 있는 거 있어?'],
      'en' => const ['Hi! Nice to meet you', 'How was your day?', 'What are you into lately?'],
      'zh' => const ['你好！很高兴认识你', '你今天做了什么？', '你最近喜欢什么？'],
      _ => const ['はじめまして！よろしくね', '今日なにしてた？', '最近ハマってることある？'],
    };

/// A daily conversation topic: an opening line in the friend's language plus
/// its gloss in each UI language.
class DailyTopic {
  const DailyTopic(this.lines, this.glosses);

  /// Opening line per friend language.
  final Map<String, String> lines;

  /// Meaning per UI language.
  final Map<String, String> glosses;

  String lineFor(String friendLanguage) =>
      lines[normalizeLang(friendLanguage)] ?? lines['ja']!;

  String glossFor(String uiLanguage) =>
      glosses[normalizeLang(uiLanguage)] ?? glosses['en']!;
}

const _topics = <DailyTopic>[
  DailyTopic(
    {'ja': '週末なにしてた？', 'ko': '주말에 뭐 했어?', 'en': 'What did you do on the weekend?', 'zh': '你周末做了什么？'},
    {'ko': '주말에 뭐 했어?', 'ja': '週末なにしてた？', 'en': 'What did you do on the weekend?', 'zh': '你周末做了什么？'},
  ),
  DailyTopic(
    {'ja': '最近ハマってることある？', 'ko': '요즘 빠져 있는 거 있어?', 'en': 'What are you into lately?', 'zh': '你最近迷上了什么？'},
    {'ko': '요즘 빠져 있는 거 있어?', 'ja': '最近ハマってることある？', 'en': 'What are you into lately?', 'zh': '你最近迷上了什么？'},
  ),
  DailyTopic(
    {'ja': '好きな食べ物はなに？', 'ko': '제일 좋아하는 음식이 뭐야?', 'en': "What's your favorite food?", 'zh': '你最喜欢吃什么？'},
    {'ko': '제일 좋아하는 음식이 뭐야?', 'ja': '好きな食べ物はなに？', 'en': "What's your favorite food?", 'zh': '你最喜欢吃什么？'},
  ),
  DailyTopic(
    {'ja': '行ってみたい国はある？', 'ko': '가 보고 싶은 나라 있어?', 'en': 'Is there a country you want to visit?', 'zh': '你有想去的国家吗？'},
    {'ko': '가 보고 싶은 나라 있어?', 'ja': '行ってみたい国はある？', 'en': 'Is there a country you want to visit?', 'zh': '你有想去的国家吗？'},
  ),
  DailyTopic(
    {'ja': 'おすすめの映画を教えて！', 'ko': '추천하는 영화 알려 줘!', 'en': 'Recommend me a movie!', 'zh': '给我推荐一部电影吧！'},
    {'ko': '추천하는 영화 알려 줘!', 'ja': 'おすすめの映画を教えて！', 'en': 'Recommend me a movie!', 'zh': '给我推荐一部电影吧！'},
  ),
  DailyTopic(
    {'ja': '今日いちばん楽しかったことは？', 'ko': '오늘 제일 즐거웠던 일은 뭐야?', 'en': 'What was the best part of your day?', 'zh': '你今天最开心的事是什么？'},
    {'ko': '오늘 제일 즐거웠던 일은 뭐야?', 'ja': '今日いちばん楽しかったことは？', 'en': 'What was the best part of your day?', 'zh': '你今天最开心的事是什么？'},
  ),
  DailyTopic(
    {'ja': '朝ごはんなに食べた？', 'ko': '아침 뭐 먹었어?', 'en': 'What did you have for breakfast?', 'zh': '你早饭吃了什么？'},
    {'ko': '아침 뭐 먹었어?', 'ja': '朝ごはんなに食べた？', 'en': 'What did you have for breakfast?', 'zh': '你早饭吃了什么？'},
  ),
];

/// Today's topic: one per calendar day, the same all day.
DailyTopic topicForDay(DateTime day) {
  final dayNumber = DateTime.utc(day.year, day.month, day.day)
      .difference(DateTime.utc(2026))
      .inDays;
  return _topics[dayNumber % _topics.length];
}
