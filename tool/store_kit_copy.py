"""Store listing copy for the App Store and Google Play, in four languages.

tool/build_store_kit.py turns this into the release PDF and copy-paste text
files. Keep the facts here in step with the app: points (PointCosts,
AdConfig), download sizes, and the menu names in AppStrings.
"""

SUPPORT_URL = "https://cobyapp.github.io/Tomotomo/docs/support.html"
MARKETING_URL = "https://cobyapp.github.io/Tomotomo/docs/index.html"
PRIVACY_URL = "https://cobyapp.github.io/Tomotomo/docs/privacy.html"
TERMS_URL = "https://cobyapp.github.io/Tomotomo/docs/terms.html"
CONTACT = "coby5502@gmail.com"

LANGS = ["ko", "ja", "en", "zh"]
LANG_NAMES = {
    "ko": "한국어 (ko)",
    "ja": "日本語 (ja)",
    "en": "English (en-US)",
    "zh": "简体中文 (zh-Hans / zh-CN)",
}

# ── App Store ───────────────────────────────────────────────────────────────
# Limits: name 30, subtitle 30, promotional text 170, keywords 100,
# description 4000, what's new 4000.
APPSTORE = {
    "ko": {
        "name": "토모토모 - AI 친구와 외국어 회화",
        "subtitle": "일본어·영어·중국어 대화로 배우기",
        "promo": "AI 친구와 수다 떨며 외국어를 익혀요. 모르는 문장은 톡 눌러 번역·단어·발음까지. 대화는 기기 안에서만 처리돼요.",
        "keywords": "일본어,영어회화,중국어,한국어,회화연습,AI친구,단어장,플래시카드,JLPT,외국어,챗봇,발음,오프라인,어학",
        "description": """토모토모는 AI 친구와 대화하면서 외국어를 익히는 회화 학습 앱이에요.
문제를 푸는 대신, 실제 친구와 메시지를 주고받듯 이야기하며 배워요.

■ 네 가지 언어의 친구
일본어·영어·중국어·한국어 중 친구가 쓸 언어를 골라 만들어요. 일본어 친구와 영어 친구를 한 앱에서 함께 사귈 수 있어요. 친구마다 성격, 말투, 수준(초급·중급·고급)을 따로 정할 수 있어요.

■ 모르는 문장은 바로 학습 노트
친구의 말 아래 노트 버튼을 누르면 문장 번역, 단어 뜻, 읽는 법(후리가나·병음 등)이 한 번에 나와요. 천천히 듣기로 발음도 확인해요.

■ 단어장과 카드 복습
마음에 드는 단어는 바로 단어장에 저장하고, 카드로 넘기며 복습해요. 잘 아는 단어는 더 늦게, 헷갈리는 단어는 더 자주 다시 보여줘요.

■ 하루 5분 대화 습관
오늘의 대화 주제와 연속 대화 기록으로 매일 조금씩 이어가요. 홈 화면 위젯으로 저장한 단어를 볼 수도 있어요.

■ 친구의 목소리
친구의 말을 소리로 들을 수 있어요. 자연스러운 목소리를 내려받아 친구마다 다른 목소리를 고르거나 섞을 수 있어요.

■ 기기 안에서 처리되는 대화
대화는 기기 안의 AI가 처리해요. 처음 한 번 대화 엔진(약 2.6GB)을 내려받으면 그 뒤로는 인터넷 없이도 대화할 수 있고, 대화 내용은 기기 밖으로 나가지 않아요. 회원가입이나 로그인도 없어요.

■ 포인트
처음에 1,000포인트를 드리고, 매일 처음 앱을 열면 50포인트를 무료로 드려요. 광고를 보고 포인트를 더 받을 수도 있어요. 유료 결제는 없어요.

※ 대화 엔진을 쓰려면 저장 공간 4GB 이상이 필요해요. Wi‑Fi에서 내려받는 걸 권해요.
※ AI가 만든 문장은 틀리거나 부적절할 수 있어요. 문제가 있는 답장은 메시지를 길게 눌러 신고해 주세요.

지원: {support}
개인정보처리방침: {privacy}
이용약관: {terms}""",
        "whatsnew": """· 앱이 휴대폰 언어에 맞춰 바뀌고, 친구마다 다른 언어로 대화할 수 있어요
· 친구 목소리: 자연스러운 목소리를 받아 친구마다 고르거나 섞을 수 있어요
· 학습 노트에서 단어 저장이 실패하면 그 자리에서 다시 시도할 수 있어요
· 알림을 누르면 바로 그 친구와의 대화가 열려요
· 화면 전반을 더 간결하고 일관되게 다듬었어요""",
    },
    "ja": {
        "name": "トモトモ - AIの友だちと外国語会話",
        "subtitle": "韓国語・英語・中国語を会話で学ぶ",
        "promo": "AIの友だちとおしゃべりしながら外国語が身につく。わからない一文はタップで訳・単語・発音まで。会話は端末の中だけで処理します。",
        "keywords": "韓国語,英会話,中国語,日本語,会話練習,AI,友だち,単語帳,フラッシュカード,ハングル,語学,発音,オフライン",
        "description": """トモトモは、AIの友だちと会話しながら外国語を身につける会話学習アプリです。
問題を解くのではなく、友だちとメッセージをやり取りするように話して学びます。

■ 4つの言語の友だち
韓国語・英語・中国語・日本語から、友だちが話す言語を選んで作れます。韓国語の友だちと英語の友だちを一つのアプリで。性格・話し方・レベル（初級・中級・上級）も友だちごとに決められます。

■ わからない一文はすぐ学習ノートに
友だちの発言の下にあるノートボタンを押すと、文の訳・単語の意味・読み方がまとめて表示されます。ゆっくり再生で発音も確認できます。

■ 単語帳とカード復習
気に入った単語はすぐ単語帳に保存して、カードでめくりながら復習。覚えた単語は間隔を空けて、あやふやな単語はこまめに出題します。

■ 1日5分の会話習慣
今日の話題と連続記録で、毎日少しずつ続けられます。ホーム画面のウィジェットで保存した単語も確認できます。

■ 友だちの声
友だちの発言を音声で聞けます。自然な声をダウンロードして、友だちごとに声を選んだり混ぜたりできます。

■ 端末の中で処理する会話
会話は端末内のAIが処理します。最初に一度だけ会話エンジン（約2.6GB）をダウンロードすれば、その後はインターネットなしでも会話でき、会話内容が端末の外に出ることはありません。会員登録やログインも不要です。

■ ポイント
はじめに1,000ポイント、毎日はじめてアプリを開くと50ポイントを無料で差し上げます。広告を見てポイントを増やすこともできます。課金はありません。

※ 会話エンジンの利用には4GB以上の空き容量が必要です。Wi‑Fiでのダウンロードをおすすめします。
※ AIが生成する文章は誤っていたり不適切だったりする場合があります。問題のある返事はメッセージを長押しして通報してください。

サポート: {support}
プライバシーポリシー: {privacy}
利用規約: {terms}""",
        "whatsnew": """・アプリの表示がスマホの言語に合わせて切り替わり、友だちごとに違う言語で話せるようになりました
・友だちの声：自然な声をダウンロードして、友だちごとに選んだり混ぜたりできます
・学習ノートで単語の保存に失敗したとき、その場でやり直せるようになりました
・通知をタップすると、その友だちとのトークがすぐ開きます
・画面全体をよりシンプルで統一感のあるデザインに整えました""",
    },
    "en": {
        "name": "Tomotomo: Chat & Learn",
        "subtitle": "Chat with AI friends to learn",
        "promo": "Pick up a language by chatting with AI friends. Tap any line for its translation, words and pronunciation. Your chats are processed on your device.",
        "keywords": "japanese,korean,chinese,language,conversation,practice,vocabulary,flashcards,speaking,AI,offline",
        "description": """Tomotomo is a conversation app for learning languages by chatting with AI friends.
Instead of drills and quizzes, you learn by texting back and forth, the way you would with a friend.

■ Friends in four languages
Create a friend who speaks Japanese, Korean, Chinese or English. Keep a Japanese friend and a Korean friend side by side in one app, each with their own personality, speaking style and level (beginner, intermediate, advanced).

■ A study note for any line
Tap the note button under a message to see the sentence translation, the meaning of each word, and how to read it (furigana, pinyin and more). Play it slowly to check the pronunciation.

■ Word book and flashcards
Save words straight from the chat and review them as flashcards. Words you know come back later; the ones you're unsure of come back sooner.

■ A five-minute daily habit
A topic for today and a chat streak keep you going a little every day. A home screen widget shows your saved words.

■ Friend voices
Hear your friends' messages read aloud. Download natural-sounding voices, then pick a different voice for each friend or blend two together.

■ Chats processed on your device
Conversations are handled by an AI on your device. Download the chat engine (about 2.6 GB) once, and you can chat with no internet at all. Your conversations never leave your device, and there is no sign-up or login.

■ Points
You start with 1,000 points and get 50 free points the first time you open the app each day. You can earn more by watching an ad. There are no in-app purchases.

* The chat engine needs at least 4 GB of free storage. Downloading over Wi‑Fi is recommended.
* AI-written replies can be wrong or inappropriate. Long-press a message to report a problem.

Support: {support}
Privacy Policy: {privacy}
Terms of Service: {terms}""",
        "whatsnew": """• The app now follows your phone's language, and each friend can chat in a different language
• Friend voices: download natural voices and pick or blend one for each friend
• If saving a word from a study note fails, you can retry right there
• Tapping a notification opens that friend's chat
• Cleaner, more consistent screens throughout""",
    },
    "zh": {
        "name": "Tomotomo - 和AI朋友学外语",
        "subtitle": "用聊天学日语、韩语、英语",
        "promo": "和AI朋友聊着天，外语自然进步。看不懂的句子点一下，翻译、单词、发音全都有。对话只在设备上处理。",
        "keywords": "日语,韩语,英语,外语,口语,会话,练习,单词,生词本,卡片,背单词,AI,聊天,离线,发音,学习",
        "description": """Tomotomo 是一款通过和 AI 朋友聊天来学习外语的会话学习应用。
不是做题，而是像和朋友发消息一样聊天，在对话中学习。

■ 四种语言的朋友
从日语、韩语、英语、中文中选择朋友说的语言来创建朋友。日语朋友和韩语朋友可以在同一个应用里一起交。每个朋友的性格、语气和水平（初级·中级·高级）都可以单独设定。

■ 看不懂就打开学习笔记
点朋友消息下方的笔记按钮，就能一次看到整句翻译、单词释义和读音（假名注音等）。还可以慢速播放确认发音。

■ 生词本与卡片复习
喜欢的单词一键存进生词本，用卡片翻着复习。记住的单词隔一段时间再出现，没把握的单词会更常出现。

■ 每天五分钟的对话习惯
每日话题和连续聊天记录，帮你每天坚持一点点。还可以用主屏幕小组件查看收藏的单词。

■ 朋友的声音
可以把朋友的话朗读出来。下载自然的声音后，可以为每个朋友选择或混合不同的声音。

■ 对话在设备上处理
对话由设备上的 AI 处理。首次下载一次对话引擎（约 2.6GB）后，无需联网也能聊天，聊天内容不会离开你的设备。无需注册或登录。

■ 积分
开始时赠送 1,000 积分，每天第一次打开应用再免费赠送 50 积分。也可以通过观看广告获得更多积分。没有应用内购买。

※ 使用对话引擎需要 4GB 以上的可用空间，建议在 Wi‑Fi 下下载。
※ AI 生成的内容可能有误或不当。如遇问题回复，请长按该消息进行举报。

支持：{support}
隐私政策：{privacy}
使用条款：{terms}""",
        "whatsnew": """· 应用界面会跟随手机语言，每个朋友都可以用不同的语言聊天
· 朋友的声音：下载自然的声音，为每个朋友选择或混合声音
· 学习笔记中保存单词失败时，可以当场重试
· 点击通知会直接打开与该朋友的聊天
· 整体界面更加简洁统一""",
    },
}

# ── Google Play ─────────────────────────────────────────────────────────────
# Limits: title 30, short description 80, full description 4000,
# release notes 500.
PLAY = {
    "ko": {
        "title": "토모토모 - AI 친구와 외국어 회화",
        "short": "AI 친구와 대화하며 일본어·영어·중국어를 배워요. 번역·단어·발음까지 한 번에.",
    },
    "ja": {
        "title": "トモトモ - AIの友だちと外国語会話",
        "short": "AIの友だちと話して韓国語・英語・中国語を学ぼう。訳・単語・発音もすぐわかる。",
    },
    "en": {
        "title": "Tomotomo: Chat & Learn",
        "short": "Learn Japanese, Korean & Chinese by chatting with AI friends, on your phone.",
    },
    "zh": {
        "title": "Tomotomo - 和AI朋友学外语",
        "short": "和AI朋友聊天学日语、韩语、英语。翻译、单词、发音一次看懂。",
    },
}

# Play's full description and release notes reuse the App Store text: none
# of it is platform-specific.

# Screenshot captions, in listing order (mirrors tool/compose_store_shots.py).
SHOT_TITLES = {
    "chat": "대화",
    "sheet": "학습 노트",
    "friends": "친구 목록",
    "today": "오늘",
    "words": "단어장",
    "cards": "카드 복습",
}
