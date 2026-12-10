"""Draws store thumbnails for both kits. Usage: python3 make_thumbnails.py <out dir>

These are designed cards. Add real Studio screenshots next to them (see listings/shot-list.md):
buyers trust gameplay screenshots more than graphics.
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
OUT.mkdir(parents=True, exist_ok=True)

FONT_DIR = "/usr/share/fonts/opentype/inter/"
MONO = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf"


def font(weight, size):
    return ImageFont.truetype(FONT_DIR + f"InterDisplay-{weight}.otf", size)


def mono(size):
    return ImageFont.truetype(MONO, size)


BG = (22, 24, 32)
PANEL = (34, 37, 48)
ACCENT = (150, 90, 255)
GOLD = (255, 196, 60)
GREEN = (60, 170, 110)
BLUE = (60, 140, 255)
RED = (220, 60, 70)
WHITE = (255, 255, 255)
MUTED = (175, 180, 198)


def background(w, h):
    img = Image.new("RGB", (w, h), BG)
    glow = Image.new("RGB", (w, h), BG)
    d = ImageDraw.Draw(glow)
    d.ellipse((w * 0.45, -h * 0.4, w * 1.3, h * 0.9), fill=(70, 40, 130))
    d.ellipse((-w * 0.3, h * 0.55, w * 0.4, h * 1.5), fill=(30, 60, 90))
    glow = glow.filter(ImageFilter.GaussianBlur(min(w, h) // 5))
    img = Image.blend(img, glow, 0.9)
    d = ImageDraw.Draw(img)
    # faint grid floor
    for x in range(0, w, 48):
        d.line((x, 0, x, h), fill=(30, 33, 44), width=1)
    for y in range(0, h, 48):
        d.line((0, y, w, y), fill=(30, 33, 44), width=1)
    return img


def pill(d, xy, text, color, f, text_color=WHITE, pad=(18, 10)):
    x, y = xy
    tw = d.textlength(text, font=f)
    th = f.size
    box = (x, y, x + tw + pad[0] * 2, y + th + pad[1] * 2)
    d.rounded_rectangle(box, radius=(th + pad[1] * 2) // 2, fill=color)
    d.text((x + pad[0], y + pad[1] - th * 0.12), text, font=f, fill=text_color)
    return box


def enemy(d, cx, base_y, scale, color):
    """Block enemy like the in-game ones: body, head, glowing eye."""
    bw, bh = 60 * scale, 60 * scale
    hw, hh = 44 * scale, 36 * scale
    body = (cx - bw / 2, base_y - bh, cx + bw / 2, base_y)
    head = (cx - hw / 2, base_y - bh - hh - 4 * scale, cx + hw / 2, base_y - bh - 4 * scale)
    light = tuple(min(255, int(c + (255 - c) * 0.25)) for c in color)
    d.rounded_rectangle(body, radius=6 * scale, fill=color)
    d.rounded_rectangle(head, radius=6 * scale, fill=light)
    ey = head[1] + hh * 0.42
    d.rectangle((cx - hw * 0.32, ey, cx + hw * 0.32, ey + 7 * scale), fill=(255, 170, 40))
    # shadow
    d.ellipse((cx - bw * 0.6, base_y - 6 * scale, cx + bw * 0.6, base_y + 8 * scale), fill=(14, 15, 22))


def wave_banner(d, x, y, w, wave, sub):
    d.rounded_rectangle((x, y, x + w, y + 96), radius=18, fill=(14, 15, 22))
    t = font("Black", 44)
    s = font("Medium", 22)
    title = f"WAVE {wave}"
    d.text((x + (w - d.textlength(title, font=t)) / 2, y + 8), title, font=t, fill=WHITE)
    d.text((x + (w - d.textlength(sub, font=s)) / 2, y + 62), sub, font=s, fill=MUTED)


def wave_kit_main(w=1280, h=720, name="wave-kit-1-main.png"):
    img = background(w, h)
    d = ImageDraw.Draw(img)
    s = w / 1280
    # title block
    d.text((70 * s, 70 * s), "WAVE SURVIVAL", font=font("Black", int(78 * s)), fill=WHITE)
    d.text((70 * s, 160 * s), "STARTER KIT", font=font("Black", int(78 * s)), fill=ACCENT)
    d.text(
        (74 * s, 290 * s),
        "Waves  •  Bosses  •  Saving  •  Shop  •  Daily rewards",
        font=font("SemiBold", int(30 * s)),
        fill=MUTED,
    )
    f = font("Bold", int(26 * s))
    y = 360 * s
    for text, color in (
        ("Plays in an empty baseplate", GREEN),
        ("One settings file", BLUE),
        ("Server-secure Robux purchases", GOLD),
    ):
        tc = BG if color == GOLD else WHITE
        pill(d, (70 * s, y), text, color, f, text_color=tc)
        y += 70 * s
    # scene on the right
    wave_banner(d, 800 * s, 80 * s, 400 * s, 10, "BOSS: BRUTE  •  23 left")
    floor_y = 640 * s
    enemy(d, 1000 * s, floor_y, 3.0 * s, (150, 40, 40))
    enemy(d, 790 * s, floor_y, 1.2 * s, (110, 120, 90))
    enemy(d, 1200 * s, floor_y - 10 * s, 1.0 * s, (60, 170, 170))
    enemy(d, 880 * s, floor_y + 30 * s, 1.5 * s, (70, 140, 70))
    # coin toast
    pill(d, (1000 * s, 600 * s), "+100 coins", (14, 15, 22), font("Bold", int(24 * s)), text_color=GOLD)
    img.save(OUT / name)


def wave_kit_features(w=1280, h=720):
    img = background(w, h)
    d = ImageDraw.Draw(img)
    d.text((70, 50), "Everything a wave game needs", font=font("Black", 56), fill=WHITE)
    cards = [
        ("Waves & bosses", "Intermission, a boss every N waves, endless scaling", ACCENT),
        ("Saving", "Retries, session lock, never saves over a failed load", BLUE),
        ("Shop + Robux", "Coin items, VIP pass, coin pack. No double pays", GOLD),
        ("Daily rewards", "7-day streak, once per UTC day, test clock", GREEN),
        ("HUD included", "Wave banner, toasts, Shop and Daily panels", (255, 120, 160)),
        ("Your map & mobs", "Drop in your own enemies and spawn points", (90, 210, 230)),
    ]
    cw, ch, gap = 360, 230, 30
    x0, y0 = 70, 150
    for i, (title, sub, color) in enumerate(cards):
        cx = x0 + (i % 3) * (cw + gap)
        cy = y0 + (i // 3) * (ch + gap)
        d.rounded_rectangle((cx, cy, cx + cw, cy + ch), radius=20, fill=PANEL, outline=color, width=3)
        d.rounded_rectangle((cx + 26, cy + 26, cx + 74, cy + 74), radius=12, fill=color)
        d.text((cx + 26, cy + 96), title, font=font("ExtraBold", 34), fill=WHITE)
        # wrap sub
        words, line, ly = sub.split(), "", cy + 146
        sf = font("Medium", 22)
        for word in words:
            test = (line + " " + word).strip()
            if d.textlength(test, font=sf) > cw - 52:
                d.text((cx + 26, ly), line, font=sf, fill=MUTED)
                line, ly = word, ly + 30
            else:
                line = test
        d.text((cx + 26, ly), line, font=sf, fill=MUTED)
    d.text(
        (70, 670),
        "Plain, commented --!strict Luau  •  No obfuscation  •  Nothing loaded from outside",
        font=font("SemiBold", 22),
        fill=MUTED,
    )
    img.save(OUT / "wave-kit-2-features.png")


def code_card(d, x, y, w, lines, title):
    d.rounded_rectangle((x, y, x + w, y + 60 + len(lines) * 34), radius=18, fill=(14, 15, 22))
    for i, c in enumerate(((255, 95, 87), (254, 188, 46), (40, 200, 64))):
        d.ellipse((x + 22 + i * 26, y + 20, x + 38 + i * 26, y + 36), fill=c)
    d.text((x + 110, y + 15), title, font=font("SemiBold", 20), fill=MUTED)
    f = mono(24)
    for i, parts in enumerate(lines):
        cx = x + 28
        for text, color in parts:
            d.text((cx, y + 58 + i * 34), text, font=f, fill=color)
            cx += d.textlength(text, font=f)


def wave_kit_config(w=1280, h=720):
    img = background(w, h)
    d = ImageDraw.Draw(img)
    d.text((70, 50), "Tune the whole game", font=font("Black", 56), fill=WHITE)
    d.text((70, 120), "from one file", font=font("Black", 56), fill=ACCENT)
    K, N, S, C, P = (200, 140, 255), (255, 196, 60), (140, 220, 140), (120, 128, 150), (235, 235, 240)
    lines = [
        [("Config", P), (".Waves = {", P)],
        [("  BossEvery = ", P), ("5", N), (",", P), ("  -- 0 = no bosses", C)],
        [("  BaseCount = ", P), ("6", N), (",", P)],
        [("}", P)],
        [("Config", P), (".Enemies = {", P)],
        [("  Walker = { Weight = ", P), ("10", N), (" },", P)],
        [("  Runner = { Weight = ", P), ("6", N), (", MinWave = ", P), ("2", N), (" },", P)],
        [("}", P)],
        [("Config", P), (".CoinsPerBossKill = ", P), ("100", N)],
        [("Config", P), (".VipGamePassId = ", P), ("123456", N)],
        [("Config", P), (".DailyRewards = { { Coins = ", P), ("50", N), (" }, ...", P)],
    ]
    code_card(d, 70, 220, 820, lines, "ServerScriptService / WaveSurvivalKit / Config")
    f = font("Bold", 26)
    y = 240
    for text in ("No digging through scripts", "Every line commented", "Add shop items in seconds"):
        d.rounded_rectangle((930, y, 1220, y + 120), radius=18, fill=PANEL)
        words = text.split()
        mid = len(words) // 2 + (len(words) % 2)
        d.text((955, y + 24), " ".join(words[:mid]), font=f, fill=WHITE)
        d.text((955, y + 62), " ".join(words[mid:]), font=f, fill=MUTED)
        y += 140
    _ = K, S
    img.save(OUT / "wave-kit-3-config.png")


def data_pack_main(w=1280, h=720, name="data-pack-1-main.png"):
    img = background(w, h)
    d = ImageDraw.Draw(img)
    s = w / 1280
    d.text((70 * s, 70 * s), "SAFE PLAYER DATA", font=font("Black", int(80 * s)), fill=WHITE)
    d.text((70 * s, 160 * s), "+ DAILY REWARDS", font=font("Black", int(80 * s)), fill=GOLD)
    d.text(
        (74 * s, 270 * s),
        "Two drop-in modules. No lost progress. Players come back daily.",
        font=font("SemiBold", int(28 * s)),
        fill=MUTED,
    )
    # 7 day strip
    rewards = [50, 75, 100, 150, 200, 300, 500]
    bw, gap = 140 * s, 16 * s
    x0, y0 = 70 * s, 360 * s
    for i, r in enumerate(rewards):
        x = x0 + i * (bw + gap)
        claimed = i < 3
        today = i == 3
        fill = (40, 90, 70) if claimed else (ACCENT if today else PANEL)
        d.rounded_rectangle((x, y0, x + bw, y0 + 170 * s), radius=int(18 * s), fill=fill)
        d.text((x + 18 * s, y0 + 16 * s), f"Day {i + 1}", font=font("Bold", int(26 * s)), fill=WHITE)
        d.ellipse((x + 18 * s, y0 + 66 * s, x + 58 * s, y0 + 106 * s), fill=GOLD)
        d.text((x + 66 * s, y0 + 68 * s), str(r), font=font("ExtraBold", int(32 * s)), fill=WHITE)
        tag = "CLAIMED" if claimed else ("TODAY" if today else "")
        if tag:
            d.text((x + 18 * s, y0 + 126 * s), tag, font=font("Bold", int(20 * s)), fill=WHITE)
    f = font("Bold", int(24 * s))
    x = 70 * s
    for text, color in (
        ("Never saves over a failed load", BLUE),
        ("Session lock", GREEN),
        ("Streak resets on a missed day", ACCENT),
    ):
        box = pill(d, (x, 590 * s), text, color, f)
        x = box[2] + 16 * s
    img.save(OUT / name)


wave_kit_main()
wave_kit_features()
wave_kit_config()
data_pack_main()
print("Thumbnails written to", OUT)
