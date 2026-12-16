#!/usr/bin/env python3
"""Composes the raw captures into captioned store images.

Reads build/store_shots_raw/<store>/<lang>/<screen>.png and writes
build/store_shots/out/<store>/<lang>/<n>-<screen>.png, plus the Play feature
graphic and 512px icon in build/store_shots/out/play/.

Captures come from lib/main_store_shots.dart on an iPhone simulator; the Play
set is taken with {"platform": "android"} (Material back arrows, Android
wording) and its iOS status bar is cropped off here.

Two sizes:
  appstore  1320x2868  the capture's own size, which App Store Connect accepts
                       for the required 6.9-inch slot
  play      1080x1920  Google Play phone

The background is a soft lavender built from the app's accent (#7A3FE0) so
the frame and the screen inside it read as one image.

Fonts are chosen per language by coverage, and every caption is checked against
the font's cmap before drawing — a missing glyph renders as an empty box, which
is easy to miss in a language you do not read.
"""
from __future__ import annotations

import shutil
import struct
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
RAW_IOS = ROOT / "build" / "store_shots_raw" / "appstore"
RAW_ANDROID = ROOT / "build" / "store_shots_raw" / "play"
OUT = ROOT / "build" / "store_shots" / "out"

# Each store gets captures in its own platform's look. The Play captures still
# carry the simulator's iOS status bar and Dynamic Island, which would plainly
# be the wrong device in an Android listing, so their top is cropped away.
STORES = {
    "appstore": {"size": (1320, 2868), "raw": RAW_IOS, "crop_top": 0},
    "play": {"size": (1080, 1920), "raw": RAW_ANDROID, "crop_top": 176},
}

TOP = (229, 216, 255)
BOTTOM = (248, 244, 255)
INK = (36, 22, 64)
ACCENT = (122, 63, 224)

FONTS = {
    # Full Hangul and Latin; the app's own body face.
    "ko": ROOT / "assets/fonts/Pretendard-Bold.otf",
    "en": ROOT / "assets/fonts/Pretendard-Bold.otf",
    # The app's Japanese display face: all kana plus 4,954 Han.
    "ja": ROOT / "assets/fonts/MPLUSRounded1c-Bold.ttf",
    # Simplified Chinese needs a face built for it; nothing bundled has enough
    # Han, and MPLUS covers only part of the Simplified set.
    "zh": Path("/System/Library/Fonts/Hiragino Sans GB.ttc"),
}
# Face inside a collection: Hiragino Sans GB holds W3, W3 (UI), W6, W6 (UI);
# index 2 is the W6 that matches the other languages' bold captions.
FONT_INDEX = {"zh": 2}


def load_font(path: Path, size: int) -> ImageFont.FreeTypeFont:
    index = next((i for lang, i in FONT_INDEX.items() if FONTS[lang] == path), 0)
    return ImageFont.truetype(str(path), size, index=index)

# Screen order is the order they appear in the listing.
#
# Settings is deliberately absent (an ad button in a loading state), and so is
# the X import: a friend built from a real person's profile is a review risk to
# lead with.
SCREENS = ["chat", "sheet", "friends", "today", "words", "cards"]

CAPTIONS = {
    "ko": {
        "chat": "AI 친구와 수다 떨며\n외국어가 늘어요",
        "sheet": "모르는 문장은 톡!\n번역·단어·발음까지",
        "friends": "일본어·영어·중국어·한국어\n원하는 친구를 만들어요",
        "today": "하루 5분,\n대화 습관 만들기",
        "words": "대화 속 단어를\n바로 단어장에",
        "cards": "카드로 복습하면\n오래 기억나요",
    },
    "ja": {
        "chat": "AIの友だちとおしゃべり\nして語学が上達",
        "sheet": "わからない一文はタップ\n訳・単語・発音まで",
        "friends": "韓国語・英語・中国語・日本語\n好きな友だちを作ろう",
        "today": "1日5分で\n会話の習慣づくり",
        "words": "会話の単語を\nそのまま単語帳へ",
        "cards": "カードで復習して\nしっかり定着",
    },
    "en": {
        "chat": "Chat with AI friends,\npick up a language",
        "sheet": "Tap any line for its\ntranslation, words and sound",
        "friends": "Japanese, Korean, Chinese,\nEnglish: make any friend",
        "today": "Five minutes a day\nbuilds the habit",
        "words": "Save words straight\nfrom the chat",
        "cards": "Flashcards that\nmake words stick",
    },
    "zh": {
        "chat": "和AI朋友聊天\n外语自然进步",
        "sheet": "看不懂就点一下\n翻译·单词·发音全都有",
        "friends": "日语·韩语·英语·中文\n创建你想要的朋友",
        "today": "每天五分钟\n养成对话习惯",
        "words": "聊天里的单词\n一键存进生词本",
        "cards": "用卡片复习\n记得更牢",
    },
}


def font_charset(path: Path) -> set[int]:
    """Every code point the font's cmap covers."""
    data = path.read_bytes()
    (tag,) = struct.unpack(">I", data[:4])
    base = 0
    if tag == 0x74746366:  # ttcf: use the first face
        (base,) = struct.unpack(">I", data[12:16])
    (count,) = struct.unpack(">H", data[base + 4 : base + 6])
    tables = {}
    for i in range(count):
        p = base + 12 + 16 * i
        name = data[p : p + 4].decode("latin1")
        offset, _length = struct.unpack(">II", data[p + 8 : p + 16])
        tables[name] = offset
    cmap = tables["cmap"]
    (n,) = struct.unpack(">H", data[cmap + 2 : cmap + 4])
    chosen = None
    for i in range(n):
        _pid, _eid, sub = struct.unpack(">HHI", data[cmap + 4 + 8 * i : cmap + 12 + 8 * i])
        (fmt,) = struct.unpack(">H", data[cmap + sub : cmap + sub + 2])
        if fmt in (4, 12):
            chosen = (fmt, cmap + sub)
            if fmt == 12:
                break
    fmt, sub = chosen
    chars: set[int] = set()
    if fmt == 4:
        (seg_x2,) = struct.unpack(">H", data[sub + 6 : sub + 8])
        seg = seg_x2 // 2
        ends = struct.unpack(f">{seg}H", data[sub + 14 : sub + 14 + seg_x2])
        sp = sub + 16 + seg_x2
        starts = struct.unpack(f">{seg}H", data[sp : sp + seg_x2])
        for s, e in zip(starts, ends):
            if s != 0xFFFF:
                chars.update(range(s, min(e, 0xFFFF) + 1))
    else:
        (groups,) = struct.unpack(">I", data[sub + 12 : sub + 16])
        for i in range(groups):
            s, e, _g = struct.unpack(">III", data[sub + 16 + 12 * i : sub + 28 + 12 * i])
            chars.update(range(s, e + 1))
    return chars


def gradient(size: tuple[int, int]) -> Image.Image:
    w, h = size
    base = Image.new("RGB", (1, h))
    px = base.load()
    for y in range(h):
        t = y / max(h - 1, 1)
        px[0, y] = tuple(round(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3))
    return base.resize((w, h), Image.BILINEAR)


def rounded(img: Image.Image, radius: int) -> Image.Image:
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([(0, 0), img.size], radius, fill=255)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


def compose(
    shot: Path, caption: str, font_path: Path, size: tuple[int, int], crop_top: int = 0
) -> Image.Image:
    w, h = size
    canvas = gradient(size).convert("RGBA")

    # Caption block across the top, then the screen below it, bleeding off the
    # bottom edge so the image reads as a device rather than a floating card.
    caption_top = round(h * 0.055)
    draw = ImageDraw.Draw(canvas)

    # Shrink until the longest line clears the margins. A caption sized purely
    # by canvas height ran to the edge in English, and a longer translation in
    # any language would have run past it.
    max_width = w * 0.86
    font_size = round(h * 0.042)
    lines = caption.split("\n")
    while font_size > 12:
        font = load_font(font_path, font_size)
        widest = max(draw.textlength(line, font=font) for line in lines)
        if widest <= max_width:
            break
        font_size -= 2
    line_gap = round(font_size * 0.30)

    y = caption_top
    for line in lines:
        box = draw.textbbox((0, 0), line, font=font)
        draw.text(
            ((w - (box[2] - box[0])) / 2 - box[0], y),
            line,
            font=font,
            fill=INK,
        )
        y += (box[3] - box[1]) + line_gap

    shot_img = Image.open(shot).convert("RGB")
    if crop_top:
        shot_img = shot_img.crop((0, crop_top, shot_img.width, shot_img.height))
    target_w = round(w * 0.80)
    target_h = round(target_w * shot_img.height / shot_img.width)
    shot_img = shot_img.resize((target_w, target_h), Image.LANCZOS)
    framed = rounded(shot_img, round(target_w * 0.055))

    x = (w - target_w) // 2
    # Follow the caption rather than sitting at a fixed fraction: a two-line
    # caption at a fixed offset left a band of empty gradient between the two,
    # and the gap would change again with a three-line translation.
    top = y - line_gap + round(h * 0.045)

    shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    shadow.paste(
        Image.new("RGBA", framed.size, (60, 30, 80, 90)),
        (x, top + round(h * 0.006)),
        framed,
    )
    canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(18)))
    canvas.paste(framed, (x, top), framed)
    return canvas.convert("RGB")


FEATURE = {
    "ko": ("토모토모", "AI 친구와 대화하며\n배우는 외국어"),
    "ja": ("トモトモ", "AIの友だちと話して\n学ぶ外国語"),
    "en": ("Tomotomo", "Learn languages by\nchatting with AI friends"),
    "zh": ("Tomotomo", "和AI朋友聊天\n轻松学外语"),
}


def play_assets() -> None:
    """The Play feature graphic (1024x500, per language) and 512px icon."""
    out = OUT / "play"
    out.mkdir(parents=True, exist_ok=True)
    icon = Image.open(ROOT / "assets/images/app_icon.png").convert("RGBA")
    icon.resize((512, 512), Image.LANCZOS).convert("RGB").save(out / "icon-512.png")

    for lang, (title, line) in FEATURE.items():
        w, h = 1024, 500
        canvas = Image.new("RGB", (w, h))
        px = canvas.load()
        for x in range(w):
            t = x / (w - 1)
            c = tuple(round(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3))
            for y in range(h):
                px[x, y] = c
        canvas = canvas.convert("RGBA")
        size = 300
        ic = rounded(icon.resize((size, size), Image.LANCZOS).convert("RGB"), 66)
        canvas.paste(ic, (w - size - 70, (h - size) // 2), ic)
        draw = ImageDraw.Draw(canvas)
        left, max_w = 70, w - size - 70 - 70 - 40
        ts = 96
        title_font = load_font(FONTS[lang], ts)
        while draw.textlength(title, font=title_font) > max_w and ts > 40:
            ts -= 4
            title_font = load_font(FONTS[lang], ts)
        draw.text((left, 140), title, font=title_font, fill=ACCENT)
        rows = line.split("\n")
        fs = 48
        while fs > 20:
            line_font = load_font(FONTS[lang], fs)
            if max(draw.textlength(r, font=line_font) for r in rows) <= max_w:
                break
            fs -= 2
        y = 270
        for row in rows:
            draw.text((left, y), row, font=line_font, fill=INK)
            y += round(fs * 1.35)
        canvas.convert("RGB").save(out / f"feature-{lang}.png")


def main() -> int:
    missing_raw = [
        f"{name}: {spec['raw']}"
        for name, spec in STORES.items()
        if not spec["raw"].exists()
    ]
    if missing_raw:
        print(
            "Missing captures — run lib/main_store_shots.dart on a simulator "
            "and capture into build/store_shots_raw/<store>/<lang>/ first:\n  "
            + "\n  ".join(missing_raw),
            file=sys.stderr,
        )
        return 1

    problems: list[str] = []
    charsets = {lang: font_charset(path) for lang, path in FONTS.items()}
    for lang, screens in CAPTIONS.items():
        missing = {
            ch
            for text in screens.values()
            for ch in text
            if ch != "\n" and ord(ch) not in charsets[lang]
        }
        if missing:
            problems.append(f"{lang}: {FONTS[lang].name} lacks {sorted(missing)}")
    if problems:
        # A missing glyph draws an empty box, which is easy to miss in a language
        # you cannot read — so refuse rather than ship it.
        print("\n".join(problems), file=sys.stderr)
        return 1

    # Clear first: renumbering the screens leaves the previous run's files
    # beside the new ones (2-friends next to 2-sheet), and the wrong set is easy
    # to upload by mistake.
    if OUT.exists():
        shutil.rmtree(OUT)

    written = 0
    gaps: list[str] = []
    for store, spec in STORES.items():
        for lang, screens in CAPTIONS.items():
            out_dir = OUT / store / lang
            out_dir.mkdir(parents=True, exist_ok=True)
            for index, screen in enumerate(SCREENS, start=1):
                shot = spec["raw"] / lang / f"{screen}.png"
                if not shot.exists():
                    gaps.append(str(shot))
                    continue
                image = compose(
                    shot, screens[screen], FONTS[lang], spec["size"], spec["crop_top"]
                )
                image.save(out_dir / f"{index}-{screen}.png")
                written += 1
    play_assets()
    if gaps:
        # Silently skipping would ship a listing with a screen missing from one
        # language, which nobody notices until the store rejects the set.
        print("missing captures:\n  " + "\n  ".join(gaps), file=sys.stderr)
        return 1
    print(f"Wrote {written} images to {OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
