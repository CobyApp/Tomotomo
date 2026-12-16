/// Demo content for the store-screenshot entry point (`main_store_shots.dart`).
///
/// Screenshot-only: nothing here is reachable from a release build.
///
/// Each locale gets its own set because a listing has to be believable in the
/// language it is read in. The friend speaks the STUDY language and the
/// translation line is in the UI language, which is exactly how the app behaves
/// — a Korean speaker learning Japanese sees Japanese with Korean underneath.
library;

class DemoTurn {
  const DemoTurn({
    required this.text,
    required this.fromLearner,
    this.translation,
    this.explanation,
    this.vocabulary = const [],
  });

  final String text;
  final bool fromLearner;
  final String? translation;
  final String? explanation;

  /// Words the study sheet lists under the translation. Without these the sheet
  /// shows only its empty-vocabulary line, which is not what the feature does.
  final List<DemoWord> vocabulary;
}

class DemoFriend {
  const DemoFriend({
    required this.id,
    required this.name,
    required this.tagline,
    required this.speechStyle,
    required this.level,
    required this.avatarAsset,
    required this.language,
  });

  final String id;
  final String name;
  final String tagline;
  final String speechStyle;
  final String level;
  final String avatarAsset;

  /// Each friend has their own, so the friends screenshot shows the language
  /// chips differing down the list — which is the feature the listing is for.
  /// Tagging a Chinese-named friend with a Japanese chip, as a single shared
  /// study language did, read as a bug.
  final String language;
}

class DemoWord {
  const DemoWord({
    required this.term,
    required this.reading,
    required this.meaning,
  });

  final String term;
  final String reading;
  final String meaning;
}

class DemoContent {
  const DemoContent({
    required this.learnerName,
    required this.studyLanguage,
    required this.friends,
    required this.conversation,
    required this.secondConversation,
    required this.words,
  });

  final String learnerName;
  final String studyLanguage;
  final List<DemoFriend> friends;
  final List<DemoTurn> conversation;

  /// A short second thread, so the chat list is not a single lonely row.
  final List<DemoTurn> secondConversation;
  final List<DemoWord> words;
}

const String _img = 'assets/images';

/// Learning Japanese — used by the Korean, English and Chinese listings, which
/// differ only in the translation line and the learner's name.
List<DemoFriend> _japaneseFriends() => const [
  DemoFriend(
    id: 'shot-yuna',
    name: 'ゆうな',
    tagline: 'カフェ巡りと猫が好き',
    speechStyle: 'やさしい話し方',
    level: 'beginner',
    avatarAsset: '$_img/yuna.png',
    language: 'ja',
  ),
  DemoFriend(
    id: 'shot-emily',
    name: 'Emily',
    tagline: 'Talks about films and food',
    speechStyle: 'Warm and chatty',
    level: 'intermediate',
    avatarAsset: '$_img/emily.png',
    language: 'en',
  ),
  DemoFriend(
    id: 'shot-lina',
    name: '李娜',
    tagline: '喜欢旅行和摄影',
    speechStyle: '温柔的语气',
    level: 'beginner',
    avatarAsset: '$_img/lina.png',
    language: 'zh',
  ),
];

List<DemoFriend> _koreanFriends() => const [
  DemoFriend(
    id: 'shot-junho',
    name: '준호',
    tagline: '농구랑 라면을 좋아해요',
    speechStyle: '편하게 반말로',
    level: 'beginner',
    avatarAsset: '$_img/junho.png',
    language: 'ko',
  ),
  DemoFriend(
    id: 'shot-emily',
    name: 'Emily',
    tagline: 'Talks about films and food',
    speechStyle: 'Warm and chatty',
    level: 'intermediate',
    avatarAsset: '$_img/emily.png',
    language: 'en',
  ),
  DemoFriend(
    id: 'shot-wangwei',
    name: '王伟',
    tagline: '爱看球，也爱做饭',
    speechStyle: '直爽',
    level: 'intermediate',
    avatarAsset: '$_img/wangwei.png',
    language: 'zh',
  ),
];

/// The same Japanese conversation, with the translation line in [uiLang].
List<DemoTurn> _japaneseConversation(String uiLang) {
  final under = <String, List<String>>{
    'ko': [
      '오늘 학교 어땠어?',
      '수업이 좀 길었는데, 점심은 맛있었어!',
      '뭐 먹었어?',
      '카레! 매웠지만 맛있었어.',
      '매운 거 좋아해?',
      '응, 엄청 좋아해! 다음에 같이 카레집 가자.',
      '좋아! 어디가 맛있어?',
      '역 앞에 있는 작은 가게가 맛있어. 주말 어때?',
    ],
    'en': [
      'How was school today?',
      'Class ran long, but lunch was good!',
      'What did you have?',
      'Curry! Spicy, but tasty.',
      'Do you like spicy food?',
      'I love it! Let\'s go to a curry place together sometime.',
      'Sounds good! Where do you recommend?',
      'The little place by the station is great. How about this weekend?',
    ],
    'zh': [
      '今天学校怎么样？',
      '课有点长，不过午饭很好吃！',
      '你吃了什么？',
      '咖喱！有点辣，但很好吃。',
      '你喜欢吃辣吗？',
      '嗯，超喜欢！下次一起去吃咖喱吧。',
      '好啊！哪家好吃？',
      '车站前那家小店很好吃。周末怎么样？',
    ],
  }[uiLang]!;

  return [
    DemoTurn(text: '今日、学校どうだった？', fromLearner: true, translation: under[0]),
    DemoTurn(
      text: '授業はちょっと長かったけど、お昼はおいしかったよ！',
      fromLearner: false,
      translation: under[1],
      explanation: '「〜けど」で前と後ろをやわらかくつなげています。',
    ),
    DemoTurn(text: '何を食べたの？', fromLearner: true, translation: under[2]),
    DemoTurn(
      text: 'カレー！ちょっと辛かったけど、おいしかった。',
      fromLearner: false,
      translation: under[3],
      explanation: '「ちょっと」は程度をやわらげる言い方です。',
      vocabulary: _japaneseWords(uiLang),
    ),
    DemoTurn(text: '辛いの好き？', fromLearner: true, translation: under[4]),
    DemoTurn(
      text: 'うん、大好き！今度いっしょにカレー屋さん行こうよ。',
      fromLearner: false,
      translation: under[5],
      explanation: '「〜よう」は相手を誘うときの言い方です。',
    ),
    DemoTurn(text: 'いいね！どこがおすすめ？', fromLearner: true, translation: under[6]),
    DemoTurn(
      text: '駅前の小さいお店がおいしいよ。週末はどう？',
      fromLearner: false,
      translation: under[7],
      explanation: '「〜はどう？」で予定を気軽にたずねています。',
    ),
  ];
}

/// A Korean conversation for the Japanese listing.
List<DemoTurn> _koreanConversation() => [
  DemoTurn(text: '오늘 뭐 했어?', fromLearner: true, translation: '今日は何をしたの？'),
  DemoTurn(
    text: '친구랑 농구했어! 완전 재밌었어.',
    fromLearner: false,
    translation: '友だちとバスケをしたよ！すごく楽しかった。',
    explanation: '「완전」は「すごく」に近い、くだけた強調です。',
  ),
  DemoTurn(text: '나도 같이 하고 싶다', fromLearner: true, translation: '私も一緒にやりたいな'),
  DemoTurn(
    text: '다음에 같이 가자! 내가 알려줄게.',
    fromLearner: false,
    translation: '今度いっしょに行こう！ぼくが教えてあげる。',
    explanation: '「-을게」は話し手の意思をやわらかく伝えます。',
    vocabulary: [
      DemoWord(term: '다음에', reading: 'タウメ', meaning: '今度、次に'),
      DemoWord(term: '같이', reading: 'カチ', meaning: 'いっしょに'),
      DemoWord(term: '알려주다', reading: 'アルリョジュダ', meaning: '教えてあげる'),
    ],
  ),
  DemoTurn(text: '농구 잘해?', fromLearner: true, translation: 'バスケ、上手なの？'),
  DemoTurn(
    text: '음… 그냥 좋아하는 정도야 ㅋㅋ 너는 무슨 운동 좋아해?',
    fromLearner: false,
    translation: 'うーん…好きなだけだよ（笑）きみはどんな運動が好き？',
    explanation: '「ㅋㅋ」はメッセージでよく使う笑いの表現です。',
  ),
  DemoTurn(text: '나는 수영 좋아해', fromLearner: true, translation: '私は水泳が好き'),
  DemoTurn(
    text: '오, 멋있다! 수영은 오래 했어?',
    fromLearner: false,
    translation: 'おお、かっこいい！水泳は長くやってるの？',
    explanation: '「멋있다」は人や物をほめるときによく使います。',
  ),
];

List<DemoWord> _japaneseWords(String uiLang) {
  final meanings = <String, List<String>>{
    'ko': ['수업', '맛있다', '조금', '즐겁다'],
    'en': ['class, lesson', 'delicious', 'a little', 'fun, enjoyable'],
    'zh': ['课，课程', '好吃', '一点点', '开心，快乐'],
  }[uiLang]!;
  return [
    DemoWord(term: '授業', reading: 'じゅぎょう', meaning: meanings[0]),
    DemoWord(term: 'おいしい', reading: 'おいしい', meaning: meanings[1]),
    DemoWord(term: 'ちょっと', reading: 'ちょっと', meaning: meanings[2]),
    DemoWord(term: '楽しい', reading: 'たのしい', meaning: meanings[3]),
  ];
}

/// The word book for the Japanese sets: two words from the study note (shown
/// with a ✓ there) and two from elsewhere, so the note shows both a saved
/// word and the "+" to save one.
List<DemoWord> _japaneseSavedWords(String uiLang) {
  final meanings = <String, List<String>>{
    'ko': ['수업', '즐겁다', '주말', '다음에, 이번에'],
    'en': ['class, lesson', 'fun, enjoyable', 'weekend', 'next time'],
    'zh': ['课，课程', '开心，快乐', '周末', '下次'],
  }[uiLang]!;
  return [
    DemoWord(term: '授業', reading: 'じゅぎょう', meaning: meanings[0]),
    DemoWord(term: '楽しい', reading: 'たのしい', meaning: meanings[1]),
    DemoWord(term: '週末', reading: 'しゅうまつ', meaning: meanings[2]),
    DemoWord(term: '今度', reading: 'こんど', meaning: meanings[3]),
  ];
}

List<DemoWord> _koreanWords() => const [
  DemoWord(term: '농구', reading: 'ノング', meaning: 'バスケットボール'),
  DemoWord(term: '재밌다', reading: 'チェミッタ', meaning: 'おもしろい'),
  DemoWord(term: '완전', reading: 'ワンジョン', meaning: 'すごく、完全に'),
  DemoWord(term: '알려주다', reading: 'アルリョジュダ', meaning: '教えてあげる'),
];

/// Emily speaks English in every set, so her thread needs no per-locale variant
/// beyond the translation line.
List<DemoTurn> _englishConversation(String uiLang) {
  final under = <String, List<String>>{
    'ko': ['주말에 뭐 할 거야?', '오래된 영화 한 편 볼까 해. 너도 같이 볼래?'],
    'ja': ['週末は何をするの？', '古い映画を観ようと思って。いっしょにどう？'],
    'en': [
      'What are you up to this weekend?',
      'Watching an old film. Want to join?',
    ],
    'zh': ['你周末打算做什么？', '想看一部老电影。要一起吗？'],
  }[uiLang]!;
  return [
    DemoTurn(
      text: 'What are you up to this weekend?',
      fromLearner: true,
      translation: under[0],
    ),
    DemoTurn(
      text: "I'm watching an old film. Want to join?",
      fromLearner: false,
      translation: under[1],
      explanation: '"Want to join?" is a casual way to invite someone.',
    ),
  ];
}

/// The demo set for a UI language.
DemoContent demoContentFor(String uiLang) => switch (uiLang) {
  // A Japanese speaker learning Korean.
  'ja' => DemoContent(
    learnerName: 'あかり',
    studyLanguage: 'ko',
    friends: _koreanFriends(),
    conversation: _koreanConversation(),
    secondConversation: _englishConversation('ja'),
    words: _koreanWords(),
  ),
  'en' => DemoContent(
    learnerName: 'Sam',
    studyLanguage: 'ja',
    friends: _japaneseFriends(),
    conversation: _japaneseConversation('en'),
    secondConversation: _englishConversation('en'),
    words: _japaneseSavedWords('en'),
  ),
  'zh' => DemoContent(
    learnerName: '小雨',
    studyLanguage: 'ja',
    friends: _japaneseFriends(),
    conversation: _japaneseConversation('zh'),
    secondConversation: _englishConversation('zh'),
    words: _japaneseSavedWords('zh'),
  ),
  // Korean UI, learning Japanese.
  _ => DemoContent(
    learnerName: '하늘',
    studyLanguage: 'ja',
    friends: _japaneseFriends(),
    conversation: _japaneseConversation('ko'),
    secondConversation: _englishConversation('ko'),
    words: _japaneseSavedWords('ko'),
  ),
};
