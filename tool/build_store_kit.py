#!/usr/bin/env python3
"""Builds the store release kit: a PDF guide, copy-paste text and upload images.

Run tool/compose_store_shots.py first. Writes store_release/ (gitignored):
  Tomotomo_스토어_출시자료.pdf   everything in one document
  text/<store>_<lang>.txt        each listing's fields, ready to paste
  upload/appstore/<lang>/        1320x2868 screenshots (6.9-inch slot)
  upload/play/<lang>/            1080x1920 screenshots
  upload/play/feature-<lang>.png 1024x500 feature graphic
  upload/play/icon-512.png       512x512 icon

The PDF is printed by headless Chrome from an HTML page, so CJK text uses the
system fonts and wraps properly.
"""
from __future__ import annotations

import html
import io
import shutil
import subprocess
import sys
from base64 import b64encode
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import store_kit_copy as C  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
SHOTS = ROOT / "build" / "store_shots" / "out"
OUT = ROOT / "store_release"
PDF = OUT / "Tomotomo_스토어_출시자료.pdf"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
SCREENS = list(C.SHOT_TITLES)

LIMITS = {
    "appstore": {"name": 30, "subtitle": 30, "promo": 170, "keywords": 100,
                 "description": 4000, "whatsnew": 4000},
    "play": {"title": 30, "short": 80, "description": 4000, "whatsnew": 500},
}


def fields(store: str, lang: str) -> dict[str, str]:
    a = C.APPSTORE[lang]
    desc = a["description"].format(
        support=C.SUPPORT_URL, privacy=C.PRIVACY_URL, terms=C.TERMS_URL
    )
    if store == "appstore":
        return {**a, "description": desc}
    return {**C.PLAY[lang], "description": desc, "whatsnew": a["whatsnew"]}


def check_limits() -> list[str]:
    problems = []
    for store, limits in LIMITS.items():
        for lang in C.LANGS:
            f = fields(store, lang)
            for key, limit in limits.items():
                if len(f[key]) > limit:
                    problems.append(f"{store}/{lang}/{key}: {len(f[key])} > {limit}")
    return problems


LABELS = {
    "appstore": [("name", "앱 이름 (30자)"), ("subtitle", "부제 (30자)"),
                 ("promo", "프로모션 텍스트 (170자)"), ("keywords", "키워드 (100자, 쉼표 구분·띄어쓰기 없이)"),
                 ("description", "설명 (4000자)"), ("whatsnew", "이 버전의 새로운 기능")],
    "play": [("title", "앱 이름 (30자)"), ("short", "간단한 설명 (80자)"),
             ("description", "자세한 설명 (4000자)"), ("whatsnew", "출시 노트 (500자)")],
}


def write_texts() -> None:
    d = OUT / "text"
    d.mkdir(parents=True, exist_ok=True)
    for store, labels in LABELS.items():
        for lang in C.LANGS:
            f = fields(store, lang)
            parts = [f"[{store} · {C.LANG_NAMES[lang]}]\n"]
            for key, label in labels:
                parts.append(f"── {label} · {len(f[key])}자 ──\n{f[key]}\n")
            (d / f"{store}_{lang}.txt").write_text("\n".join(parts), encoding="utf-8")


def copy_uploads() -> None:
    dest = OUT / "upload"
    if dest.exists():
        shutil.rmtree(dest)
    shutil.copytree(SHOTS, dest)


def thumb(path: Path, width: int) -> str:
    im = Image.open(path).convert("RGB")
    h = round(im.height * width / im.width)
    buf = io.BytesIO()
    im.resize((width, h), Image.LANCZOS).save(buf, "JPEG", quality=82)
    return "data:image/jpeg;base64," + b64encode(buf.getvalue()).decode()


def esc(s: str) -> str:
    return html.escape(s).replace("\n", "<br>")


def field_table(store: str, lang: str) -> str:
    f = fields(store, lang)
    rows = []
    for key, label in LABELS[store]:
        cls = "long" if key in ("description",) else ""
        rows.append(
            f'<tr class="{cls}"><th>{label}<div class="n">{len(f[key])}자</div></th>'
            f'<td class="{cls}">{esc(f[key])}</td></tr>'
        )
    return f'<table class="f">{"".join(rows)}</table>'


def shot_row(store: str, lang: str) -> str:
    cells = []
    for i, s in enumerate(SCREENS, 1):
        p = SHOTS / store / lang / f"{i}-{s}.png"
        cells.append(
            f'<figure><img src="{thumb(p, 260)}"><figcaption>{i}. {C.SHOT_TITLES[s]}</figcaption></figure>'
        )
    return f'<div class="shots">{"".join(cells)}</div>'


def kv(rows: list[tuple[str, str]]) -> str:
    return '<table class="kv">' + "".join(
        f"<tr><th>{k}</th><td>{v}</td></tr>" for k, v in rows
    ) + "</table>"


def build_html() -> str:
    L = C
    parts: list[str] = []
    add = parts.append

    add(f"""<section class="cover">
<div class="logo"><img src="{thumb(ROOT / 'assets/images/app_icon.png', 220)}"></div>
<h1>토모토모 · Tomotomo<br><span>App Store · Google Play 출시 자료</span></h1>
<p class="meta">버전 3.1.0 이후 업데이트 · 번들 ID com.dime.tomotomo · 2026년 12월 16일 작성</p>
<p class="meta">한국어 · 日本語 · English · 中文</p>
</section>""")

    add("""<h1>0. 한눈에 보기</h1>
<h2>이 문서에 들어 있는 것</h2>
<ol>
<li>공통 정보: URL, 연락처, 카테고리, 가격 등 두 스토어에 똑같이 넣는 값</li>
<li>App Store Connect: 4개 언어 문구, 스크린샷, 앱 개인정보 보호, 연령 등급, 수출 규정, 심사 메모</li>
<li>Google Play Console: 4개 언어 문구, 스크린샷·그래픽 이미지, 데이터 보안, 콘텐츠 등급, 타겟층, 광고, 앱 액세스</li>
<li>제출 전 확인할 위험 요소와 순서</li>
</ol>
<h2>같이 들어 있는 파일 (store_release 폴더)</h2>
<ul>
<li><b>text/</b>: 스토어·언어별 문구 txt. 여기서 복사해 붙여넣으면 줄바꿈이 그대로 유지돼요.</li>
<li><b>upload/appstore/&lt;언어&gt;/</b>: 1320×2868 스크린샷 6장 (iPhone 6.9″ 칸. 더 작은 크기는 자동 축소돼요)</li>
<li><b>upload/play/&lt;언어&gt;/</b>: 1080×1920 스크린샷 6장 (휴대전화)</li>
<li><b>upload/play/feature-&lt;언어&gt;.png</b>: 1024×500 그래픽 이미지 · <b>icon-512.png</b>: 512×512 앱 아이콘</li>
</ul>
<h2>제출 순서</h2>
<ol>
<li>아래 9장 체크리스트의 <b>위험 요소</b>를 먼저 확인</li>
<li>pubspec.yaml의 버전을 올리고(예: 3.2.0+8) <code>release</code> 브랜치로 푸시 → GitHub Actions가 Play(프로덕션, 검토 미제출)와 App Store Connect에 빌드를 올림</li>
<li>App Store Connect: 새 버전 만들기 → 1~5장 내용 입력 → 빌드 선택 → 심사 제출</li>
<li>Play Console: 프로덕션 출시 초안에 6~8장 내용 입력 → <b>검토를 위해 변경사항 전송</b></li>
<li>두 스토어 모두 승인된 뒤 docs/version.json의 latest_build와 store_url 갱신</li>
</ol>""")

    add("<h1>1. 공통 정보</h1>" + kv([
        ("지원 URL", L.SUPPORT_URL),
        ("마케팅 URL", L.MARKETING_URL),
        ("개인정보처리방침 URL", L.PRIVACY_URL),
        ("이용약관 (EULA)", f"{L.TERMS_URL}<br><span class='muted'>App Store는 Apple 표준 EULA를 써도 되고, 위 약관을 '사용권 계약'에 지정해도 됩니다.</span>"),
        ("연락 이메일", L.CONTACT),
        ("개발자 / 저작권", "© 2026 coby"),
        ("카테고리", "주 카테고리 <b>교육 (Education)</b> · 보조 카테고리 없음 권장"),
        ("가격", "무료 · 앱 내 구입 없음"),
        ("광고", "있음 (Google AdMob 보상형 광고, 콘텐츠 등급 G로 제한)"),
        ("계정·로그인", "없음 (회원가입 없이 사용)"),
        ("지원 언어", "한국어, 일본어, 영어, 중국어 간체 · 기본(주) 언어: 영어 권장"),
        ("배포 지역", "전 세계 (중국 본토 App Store는 생성형 AI 앱 허가가 필요해 <b>제외 권장</b>)"),
    ]))

    add("""<h1>2. App Store · 문구</h1>
<p class="muted">App Store Connect → 앱 → 해당 언어 선택 → 버전 정보. 언어는 '현지화 추가'로 한국어, 일본어, 영어(미국), 중국어(간체)를 만듭니다.
이름은 App Store 전체에서 겹치면 안 돼요. 이미 쓰이고 있으면 대시 뒤를 조금 바꾸면 됩니다.</p>""")
    for lang in L.LANGS:
        add(f'<h2 class="lang">{L.LANG_NAMES[lang]}</h2>' + field_table("appstore", lang))

    add("""<h1>3. App Store · 스크린샷</h1>
<p class="muted">'iPhone 6.9″ 디스플레이' 칸에 upload/appstore/&lt;언어&gt;/ 의 6장을 1→6 순서로 올립니다. iPad는 지원하지 않으므로 필요 없어요.
실제 앱 화면을 시뮬레이터(iPhone 18 Pro Max)에서 데모 데이터로 찍었고, 상태 표시줄은 9:41로 맞췄어요.</p>""")
    for lang in L.LANGS:
        add(f'<h3>{L.LANG_NAMES[lang]}</h3>' + shot_row("appstore", lang))

    add("<h1>4. App Store · 앱 개인정보 보호 (App Privacy)</h1>")
    add("""<p>App Store Connect → 앱 → <b>앱 개인정보 보호</b>. 대화는 기기 밖으로 나가지 않아요. 수집되는 건 Google AdMob SDK의 광고 데이터와, 사용자가 직접 보낸 신고 내용(Google Forms)뿐이에요. AdMob 부분은 Google이 공개한 데이터 공개 기준에 맞춘 답변입니다.</p>""")
    add(kv([
        ("데이터를 수집합니까?", "<b>예</b> (광고 SDK, 사용자가 보낸 신고)"),
        ("사용자 콘텐츠 → 기타 사용자 콘텐츠", "수집 (신고를 보낼 때만: 신고한 메시지·이유·메모) · 용도: <b>앱 기능</b> · 연결: 아니요 · 추적: 아니요"),
        ("식별자 → 기기 ID", "수집 · 용도: <b>제3자 광고</b> · 사용자와 연결: 아니요 · 추적: 아니요"),
        ("사용 데이터 → 제품 상호작용", "수집 · 용도: 제3자 광고, 분석 · 연결: 아니요 · 추적: 아니요"),
        ("사용 데이터 → 광고 데이터", "수집 · 용도: 제3자 광고 · 연결: 아니요 · 추적: 아니요"),
        ("진단 → 충돌 데이터, 성능 데이터, 기타 진단 데이터", "수집 · 용도: 제3자 광고, 앱 기능 · 연결: 아니요 · 추적: 아니요"),
        ("위치 → 대략적인 위치", "수집 (IP 기반 추정) · 용도: 제3자 광고 · 연결: 아니요 · 추적: 아니요"),
        ("나머지 항목", "수집 안 함: 연락처, 건강, 금융, 사진·동영상, 이메일·문자, 검색 기록, 구매 등 (대화·사진은 기기에만 저장)"),
        ("추적 (Tracking)", "<b>아니요</b>. 앱이 ATT 권한을 요청하지 않아 IDFA를 쓰지 않아요. '예'로 답하면 ATT 프롬프트가 없다는 이유로 거절될 수 있어요."),
    ]))
    add("""<p class="muted">사진: 프로필·친구 사진을 고를 때만 사진 보관함에 접근하고(NSPhotoLibraryUsageDescription), 이미지는 기기에만 저장돼 '수집'에 해당하지 않아요.
X 프로필 가져오기는 사용자가 직접 입력한 공개 계정을 X에서 읽어오는 동작으로, 개발자가 받는 데이터가 아니에요.</p>""")

    add("<h1>5. App Store · 연령 등급 · 규정 · 심사 메모</h1>")
    add("<h2>연령 등급 설문</h2>" + kv([
        ("결론", "<b>13+</b>로 맞추는 것을 권장. 설문 답만으로 낮게 나오면 '연령 등급 재정의'로 13+를 선택"),
        ("이유", "대화는 기기 안의 생성형 AI가 만들고 서버 필터가 없어요. Apple은 AI 챗봇 기능이 민감한 내용의 빈도에 미치는 영향까지 반영하라고 안내합니다."),
        ("폭력·성적 콘텐츠·약물·도박·공포 등", "없음"),
        ("저속한 언어 또는 상스러운 유머", "드물게/경미함 (AI 생성 문장 특성상)"),
        ("성인/암시적 주제", "없음"),
        ("의료·건강 정보", "없음"),
        ("무제한 웹 접근", "아니요"),
        ("사용자 생성 콘텐츠", "아니요 (만든 친구·대화는 다른 사람과 공유되지 않음)"),
        ("메시징 및 채팅 (다른 사용자와)", "아니요 (대화 상대는 AI뿐)"),
        ("광고", "예"),
        ("소셜 미디어 기능", "아니요"),
        ("위치 공유", "아니요"),
        ("자녀 보호 기능 / 연령 확인", "아니요"),
    ]))
    add("""<p class="muted">주의: 2026년 11월 보도에 따르면 Apple이 'AI 연인/로맨틱 컴패니언' 앱에 18+를 요구한다고 해요. 토모토모는 외국어 학습용 친구 대화라서 해당하지 않지만,
설명·스크린샷·키워드에 연애/애인 표현을 쓰지 않았어요. 앞으로도 그 방향으로 홍보하지 않는 게 안전해요.</p>""")
    add("<h2>수출 규정 (암호화)</h2>" + kv([
        ("암호화 사용", "HTTPS(표준 OS 암호화)만 사용 → <b>면제</b>"),
        ("Info.plist", "ITSAppUsesNonExemptEncryption = NO 가 이미 들어 있어 빌드마다 묻지 않아요"),
    ]))
    add("<h2>콘텐츠 권한 · 기타</h2>" + kv([
        ("제3자 콘텐츠 포함", "<b>예</b>. AI 모델(Gemma, Apache-2.0 / Gemma 약관), 음성 모델(Supertonic 3 OpenRAIL-M, Kokoro Apache-2.0), 친구 일러스트(자체 제작). 사용할 권리가 있음"),
        ("Sign in with Apple", "해당 없음 (로그인 없음)"),
        ("앱 내 구입", "없음"),
    ]))
    add("""<h2>심사 메모 (App Review Information → 메모)</h2>
<p class="muted">로그인 정보: '로그인 필요 없음' 체크. 연락처는 본인 이름·전화·이메일 입력.</p>
<pre>Tomotomo is a language-learning app where you chat with AI friends.
No account or login is needed.

How to test:
1. On first launch, enter a name and pick a starter friend.
2. The app downloads the on-device chat engine (Gemma, about 2.6 GB) from
   Hugging Face. Please use Wi-Fi; it takes a few minutes. All replies are then
   generated on the device - no chat content is sent to any server.
3. Send a message to the friend. Tap the note button under a reply to see the
   translation and vocabulary, and tap + to save a word to the word book.
4. Vocabulary tab -> Study with Cards for flashcard review.
5. Settings -> Voices lets you download optional voices (about 120 MB).

Points: replies cost points. New users get 1,000 points and 50 free points
daily; rewarded ads (Google AdMob, G-rated) give more. There are no in-app
purchases.

AI safety: replies are generated by an on-device model. Users can report a
reply by long-pressing it or from the chat menu -> Report.

Contact: coby5502@gmail.com</pre>""")

    add("""<h1>6. Google Play · 문구</h1>
<p class="muted">Play Console → 성장 → 스토어 등록정보 → 기본 스토어 등록정보. 언어는 '번역 관리'에서 한국어(ko-KR), 일본어(ja-JP), 영어(en-US), 중국어 간체(zh-CN)를 추가합니다.
자세한 설명은 App Store 설명과 같은 문구를 씁니다. 출시 노트는 프로덕션 출시 화면에서 언어별 태그(&lt;ko-KR&gt; … &lt;/ko-KR&gt;)로 넣어요.</p>""")
    for lang in L.LANGS:
        add(f'<h2 class="lang">{L.LANG_NAMES[lang]}</h2>' + field_table("play", lang))

    add("""<h1>7. Google Play · 그래픽 · 스크린샷</h1>
<p class="muted">앱 아이콘 512×512: upload/play/icon-512.png · 그래픽 이미지 1024×500: upload/play/feature-&lt;언어&gt;.png · 휴대전화 스크린샷: upload/play/&lt;언어&gt;/ 6장.
Play용은 같은 화면을 안드로이드 모양(← 뒤로가기, 안드로이드 문구)으로 찍고 iOS 상태 표시줄을 잘라냈어요. 태블릿 스크린샷은 선택 사항이에요.</p>""")
    feats = "".join(
        f'<figure class="feat"><img src="{thumb(SHOTS / "play" / f"feature-{l}.png", 480)}"><figcaption>{L.LANG_NAMES[l]}</figcaption></figure>'
        for l in L.LANGS
    )
    add(f'<div class="feats">{feats}</div>')
    for lang in L.LANGS:
        add(f'<h3>{L.LANG_NAMES[lang]}</h3>' + shot_row("play", lang))

    add("<h1>8. Google Play · 앱 콘텐츠 (정책) 양식</h1>")
    add("<h2>개인정보처리방침</h2>" + kv([("URL", L.PRIVACY_URL)]))
    add("<h2>앱 액세스 권한</h2>" + kv([("답변", "<b>모든 기능을 특별한 액세스 권한 없이 사용 가능</b> (로그인 없음)")]))
    add("<h2>광고</h2>" + kv([("앱에 광고가 있나요?", "<b>예</b> (AdMob 보상형 광고)")]))
    add("<h2>콘텐츠 등급 (IARC 설문)</h2>" + kv([
        ("이메일", L.CONTACT),
        ("카테고리", "<b>참고, 뉴스 또는 교육</b> (Reference, News, or Educational)"),
        ("폭력·성·언어·약물·도박", "모두 아니요"),
        ("사용자 간 상호작용 / 콘텐츠 공유", "아니요 (AI와만 대화, 공유 기능 없음)"),
        ("사용자 위치 공유", "아니요"),
        ("디지털 상품 구매", "아니요"),
        ("생성형 AI 기능", "예. 텍스트(대화) 생성, 앱 내 신고 기능 있음"),
        ("예상 결과", "전체이용가~12세 수준 (지역별로 다름)"),
    ]))
    add("<h2>타겟층 및 콘텐츠</h2>" + kv([
        ("타겟 연령", "<b>13~15세, 16~17세, 18세 이상</b> (13세 미만은 선택하지 않음)"),
        ("아동의 관심을 끌 수 있나요?", "아니요 (학습 앱이지만 13세 미만을 대상으로 하지 않음)"),
        ("참고", "2025년 6월 가족 정책(광고)으로 삭제된 이력이 있어요. 13세 미만을 넣으면 가족 정책·인증 광고 SDK 요건이 다시 적용되므로 반드시 13세 이상만 선택하세요."),
    ]))
    add("<h2>데이터 보안 (Data safety)</h2>" + kv([
        ("데이터를 수집하거나 공유하나요?", "<b>예</b> (AdMob SDK, 사용자가 보낸 신고)"),
        ("앱 활동 → 기타 사용자 생성 콘텐츠", "수집 · 공유 안 함 · <b>선택사항</b>(신고를 보낼 때만) · 용도: 앱 기능 (부적절한 답변 개선)"),
        ("전송 중 암호화", "예"),
        ("데이터 삭제 요청 방법", "계정이 없어 서버에 저장되는 사용자 데이터가 없음 → '삭제 요청 방법을 제공하지 않음'을 선택하고, 앱 삭제로 기기 데이터가 모두 지워진다고 안내"),
        ("위치 → 대략적인 위치", "수집 · 공유 · 광고 또는 마케팅, 사기 방지·보안 · 필수(사용자 선택 불가)"),
        ("앱 활동 → 앱 상호작용", "수집 · 공유 · 광고 또는 마케팅, 분석"),
        ("앱 정보 및 성능 → 비정상 종료 로그, 진단", "수집 · 공유 · 분석, 광고"),
        ("기기 또는 기타 ID", "수집 · 공유 · 광고 또는 마케팅, 사기 방지·보안"),
        ("수집 안 함", "개인 정보(이름·이메일 등), 메시지(대화는 기기에만), 사진·동영상, 오디오, 파일, 캘린더, 연락처, 금융, 건강, 웹 기록"),
    ]))
    add("""<p class="muted">사진 선택(image_picker)과 X 프로필 가져오기는 사용자가 직접 시작하는 동작이고 개발자에게 전송되지 않아 '수집'에서 제외됩니다.</p>""")
    add("<h2>기타 선언</h2>" + kv([
        ("정부 앱", "아니요"),
        ("금융 기능", "없음"),
        ("건강 앱", "아니요"),
        ("뉴스 앱", "아니요"),
        ("포그라운드 서비스 (데이터 동기화)", "대화 엔진·목소리 파일 다운로드를 사용자가 시작했을 때 백그라운드에서 이어받기 위해 사용 (FOREGROUND_SERVICE_DATA_SYNC). 시연 영상 링크가 요구되면 다운로드 화면 녹화를 올리세요."),
        ("알림 권한", "답장 도착·다운로드 완료 알림 (POST_NOTIFICATIONS)"),
    ]))

    add("""<h1>9. 제출 전 체크리스트 · 위험 요소</h1>
<h2>꼭 확인할 것</h2>
<table class="kv">
<tr><th>⚠️ 신고 폼 만들기 (필수)</th><td>신고는 앱 안에서 이유를 고르고 바로 보내요(Play AI 콘텐츠 정책 대응). 받는 곳은 Google Forms라서, 출시 빌드 전에 한 번 만들어야 해요.
<ol>
<li>Google Forms에서 새 양식 → 질문 1개, 유형 <b>장문형</b>, 제목 "report". 설정 → 응답 → 이메일 수집 끄기, 로그인 필요 끄기</li>
<li>⋮ → <b>미리 채워진 링크 가져오기</b> → 칸에 아무 글자 → 링크 복사. 링크 안의 <code>entry.숫자</code>가 필드 이름</li>
<li>링크의 <code>…/viewform</code>을 <code>…/formResponse</code>로 바꾼 주소가 폼 URL</li>
<li>GitHub → Settings → Secrets에 <code>REPORT_FORM_URL</code>(폼 URL), <code>REPORT_FORM_FIELD</code>(entry.숫자) 추가. release.yml이 두 빌드에 넘겨줘요</li>
<li>응답 탭 → 스프레드시트 연결하면 신고가 시트에 쌓여요</li>
</ol>
설정하지 않은 빌드에서도 신고는 기기에 저장됐다가, 폼이 들어간 빌드로 업데이트되면 자동으로 보내져요.</td></tr>
<tr><th>⚠️ 중국 본토</th><td>App Store 중국 본토는 생성형 AI 앱에 별도 허가가 필요해요. 배포 지역에서 중국 본토를 빼세요. (Play는 중국에서 서비스되지 않음)</td></tr>
<tr><th>버전 번호</th><td>pubspec.yaml이 아직 3.1.0+7이에요. 이번 변경이 커서 3.2.0+8처럼 올린 뒤 release로 푸시하세요.</td></tr>
<tr><th>AdMob 시크릿</th><td>GitHub Secrets에 ADMOB_APP_ID_IOS/ANDROID, ADMOB_REWARDED_IOS/ANDROID가 있어야 실제 광고가 나와요. 없으면 테스트 광고 빌드가 올라갑니다.</td></tr>
<tr><th>Play 서비스 계정</th><td>Play Console에서 서비스 계정에 '출시' 권한이 없으면 업로드가 'The caller does not have permission'으로 실패해요. 미리 권한을 확인하세요.</td></tr>
<tr><th>App Store 업로드</th><td>워크플로의 altool 업로드는 실패해도 초록색으로 끝나요. Actions 로그에서 업로드 성공을 꼭 확인하세요 (IPA는 아티팩트로 남음).</td></tr>
<tr><th>docs 페이지</th><td>지원·개인정보·소개 페이지를 이번 앱 내용(포인트, 목소리, 대화 엔진 메뉴, 언어)에 맞게 고쳤어요. GitHub Pages에 반영된 뒤 제출하세요.</td></tr>
<tr><th>version.json</th><td>심사 승인 전에는 올리지 마세요. 승인 후 latest_build와 store_url을 갱신합니다.</td></tr>
</table>
<h2>App Store Connect 입력 체크</h2>
<ul class="check">
<li>4개 언어: 이름 · 부제 · 프로모션 텍스트 · 키워드 · 설명 · 새로운 기능</li>
<li>4개 언어: 6.9″ 스크린샷 6장</li>
<li>지원 URL · 마케팅 URL · 개인정보처리방침 URL</li>
<li>카테고리 교육 · 가격 무료 · 배포 지역(중국 본토 제외)</li>
<li>앱 개인정보 보호 · 연령 등급(13+) · 콘텐츠 권한</li>
<li>빌드 선택 · 수출 규정 · 심사 메모 · 연락처</li>
</ul>
<h2>Play Console 입력 체크</h2>
<ul class="check">
<li>4개 언어: 이름 · 간단한 설명 · 자세한 설명 · 그래픽 이미지 · 스크린샷 · 아이콘</li>
<li>앱 콘텐츠: 개인정보처리방침 · 앱 액세스 · 광고 · 콘텐츠 등급 · 타겟층(13+) · 데이터 보안 · 기타 선언</li>
<li>앱 카테고리 교육 · 연락처 이메일 · 웹사이트</li>
<li>프로덕션 출시: 출시 노트(4개 언어) → 검토를 위해 변경사항 전송</li>
</ul>""")

    body = "\n".join(parts)
    return f"""<!doctype html><html lang="ko"><head><meta charset="utf-8"><style>
@page {{ size: A4; margin: 16mm 14mm; }}
body {{ font-family: 'Apple SD Gothic Neo','Hiragino Sans','PingFang SC',sans-serif; color:#24163f; font-size:10.5pt; line-height:1.55; }}
h1 {{ color:#7A3FE0; font-size:19pt; border-bottom:3px solid #e6dcff; padding-bottom:6px; margin:0 0 12px; page-break-before:always; }}
section.cover + h1 {{ page-break-before:always; }}
h2 {{ font-size:13pt; margin:18px 0 8px; }}
h2.lang {{ background:#f3eeff; padding:6px 10px; border-radius:8px; margin-top:22px; }}
h2, h3 {{ break-after:avoid; }}
h3 {{ font-size:11pt; margin:14px 0 6px; color:#5a3fa0; }}
table {{ border-collapse:collapse; width:100%; margin:6px 0 10px; }}
th, td {{ border:1px solid #e4def2; padding:6px 8px; vertical-align:top; text-align:left; }}
th {{ background:#faf8ff; width:28%; font-weight:600; }}
table.f th {{ width:22%; }}
td.long {{ font-size:9.5pt; }}
tr {{ page-break-inside:avoid; }}
tr.long {{ page-break-inside:auto; }}
.n {{ color:#8a7fa8; font-weight:400; font-size:8.5pt; }}
.muted {{ color:#6b6185; font-size:9.5pt; }}
pre {{ background:#f6f4fb; padding:10px; border-radius:8px; font-size:8.8pt; white-space:pre-wrap; }}
code {{ background:#f3eeff; padding:1px 4px; border-radius:4px; }}
.shots {{ display:flex; gap:6px; page-break-inside:avoid; }}
.shots figure {{ margin:0; flex:1; text-align:center; }}
.shots img {{ width:100%; border-radius:6px; border:1px solid #e4def2; }}
figcaption {{ font-size:8.5pt; color:#6b6185; }}
.feats {{ display:grid; grid-template-columns:1fr 1fr; gap:10px; }}
.feat {{ margin:0; text-align:center; }} .feat img {{ width:100%; border-radius:6px; border:1px solid #e4def2; }}
.cover {{ text-align:center; padding-top:70mm; }}
.cover .logo img {{ width:44mm; border-radius:10mm; }}
.cover h1 {{ border:none; page-break-before:avoid; font-size:28pt; color:#24163f; }}
.cover h1 span {{ font-size:16pt; color:#7A3FE0; }}
.meta {{ color:#6b6185; }}
ul.check li {{ list-style:'☐  '; }}
</style></head><body>{body}</body></html>"""


def main() -> int:
    problems = check_limits()
    if problems:
        print("over limit:\n  " + "\n  ".join(problems), file=sys.stderr)
        return 1
    if not SHOTS.exists():
        print("run tool/compose_store_shots.py first", file=sys.stderr)
        return 1
    OUT.mkdir(exist_ok=True)
    write_texts()
    copy_uploads()
    page = OUT / ".kit.html"
    page.write_text(build_html(), encoding="utf-8")
    subprocess.run(
        [CHROME, "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
         f"--print-to-pdf={PDF}", page.as_uri()],
        check=True, capture_output=True,
    )
    page.unlink()
    print(f"Wrote {PDF} ({PDF.stat().st_size // 1024} KB)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
