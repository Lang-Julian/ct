#!/usr/bin/env python3
"""
ct icon generator — translucent PNG watermarks for terminal backgrounds.

Usage:
    gen-icons.py --task <name> --out <path>    Generate one icon (pre-built or custom)
    gen-icons.py --all [--dir DIR]             Generate all pre-built icons
    gen-icons.py --refresh DIR                 Re-render icons made by an older ct
    gen-icons.py --rgb <name>                  Print the task colour as "r;g;b"

Every icon is deterministic: the same name always gives the same shape and colour.
"""

import argparse
import colorsys
import hashlib
import math
import os
import sys

try:
    from PIL import Image, ImageDraw, ImageFilter, ImageFont, PngImagePlugin
except ImportError:  # --rgb works without Pillow
    Image = None

ICON_VERSION = "2"
W, H = 1000, 800          # canvas; iTerm2 stretches it to the pane
ALPHA = 65                # alpha used by the shape primitives below (only a mask now)
SHAPE_ALPHA = 78          # final opacity of the drawing, 0-255
LABEL_ALPHA = 92          # final opacity of the task name
ANCHOR_X = 0.70           # watermark sits right of centre, away from left-aligned output
ANCHOR_Y = 0.56

# ─── Fonts ───────────────────────────────────────────────────────
# (path, index in a .ttc, variable-font instance) — first one present wins.

_LABEL_FONTS = [
    ("/System/Library/Fonts/SFNS.ttf", 0, b"Bold"),
    ("/System/Library/Fonts/HelveticaNeue.ttc", 1, None),
    (os.path.expanduser("~/Library/Fonts/inter-bold.ttf"), 0, None),
    (os.path.expanduser("~/Library/Fonts/Inter-Bold.ttf"), 0, None),
    ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 0, None),
    ("/usr/share/fonts/TTF/DejaVuSans-Bold.ttf", 0, None),
    ("/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf", 0, None),
    ("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 0, None),
    ("C:/Windows/Fonts/arialbd.ttf", 0, None),
]

_font_cache = {}


def _label_font(size):
    if size in _font_cache:
        return _font_cache[size]
    font = None
    for path, index, variation in _LABEL_FONTS:
        if not os.path.isfile(path):
            continue
        try:
            font = ImageFont.truetype(path, size, index=index)
            if variation:
                try:
                    font.set_variation_by_name(variation)
                except Exception:
                    pass
            break
        except Exception:
            continue
    if font is None:
        try:
            font = ImageFont.load_default(size=size)
        except TypeError:  # Pillow < 10.1
            font = ImageFont.load_default()
    _font_cache[size] = font
    return font


# ─── Helpers used by the shape primitives ────────────────────────

def _rgba(r, g, b, a=ALPHA):
    return (r, g, b, a)


def _img():
    return Image.new("RGBA", (W, H), (0, 0, 0, 0))


def _center_text(draw, text, y, color, size=42):
    """The pre-built drawings used to caption themselves; the caption is now set by compose()."""
    return


def hash_rgb(name):
    """Deterministic colour from a task name. Same name → same colour, always."""
    h = int(hashlib.sha256(name.encode()).hexdigest()[:8], 16)
    r, g, b = colorsys.hls_to_rgb((h % 360) / 360.0, 0.5, 0.7)
    return int(r * 255), int(g * 255), int(b * 255)




# ─── Pre-built icons ────────────────────────────────────────────

def gen_deploy():
    img = _img()
    d = ImageDraw.Draw(img)
    c = _rgba(220, 60, 60)
    cx, cy = W // 2, H // 2 - 30
    # Nose cone
    d.polygon([(cx, cy - 180), (cx - 55, cy - 60), (cx + 55, cy - 60)], outline=c, width=4)
    # Body
    d.rectangle([cx - 55, cy - 60, cx + 55, cy + 80], outline=c, width=4)
    # Window
    d.ellipse([cx - 25, cy - 40, cx + 25, cy + 10], outline=c, width=3)
    # Fins
    d.polygon([(cx - 55, cy + 20), (cx - 100, cy + 100), (cx - 55, cy + 80)], outline=c, width=4)
    d.polygon([(cx + 55, cy + 20), (cx + 100, cy + 100), (cx + 55, cy + 80)], outline=c, width=4)
    # Flame
    d.polygon([(cx - 30, cy + 80), (cx, cy + 150), (cx + 30, cy + 80)], fill=c)
    _center_text(d, "DEPLOY", cy + 200, c, 48)
    return img


def gen_api():
    img = _img()
    d = ImageDraw.Draw(img)
    c = _rgba(30, 100, 220)
    cx, cy = W // 2, H // 2 - 20
    nodes = [(cx, cy - 150), (cx - 145, cy - 45), (cx + 145, cy - 45),
             (cx - 90, cy + 125), (cx + 90, cy + 125)]
    for i, a in enumerate(nodes):
        for b in nodes[i + 1:]:
            d.line([a, b], fill=c, width=3)
    for x, y in nodes:
        d.ellipse([x - 22, y - 22, x + 22, y + 22], fill=c)
    _center_text(d, "API", cy + 200, c, 48)
    return img


def gen_web():
    img, d = _img(), None
    d = ImageDraw.Draw(img)
    c = _rgba(40, 180, 70)
    cx, cy = W//2, H//2
    d.rounded_rectangle([cx-220,cy-220,cx+220,cy+180], radius=15, outline=c, width=4)
    d.line([cx-220,cy-170,cx+220,cy-170], fill=c, width=4)
    for o in [-185,-160,-135]:
        d.ellipse([cx+o,cy-205,cx+o+20,cy-185], outline=c, width=3)
    r = 100
    d.ellipse([cx-r,cy+10-r,cx+r,cy+10+r], outline=c, width=4)
    d.ellipse([cx-r//2,cy+10-r,cx+r//2,cy+10+r], outline=c, width=3)
    d.line([cx-r,cy+10,cx+r,cy+10], fill=c, width=3)
    d.line([cx-r+15,cy+10-r//2,cx+r-15,cy+10-r//2], fill=c, width=2)
    d.line([cx-r+15,cy+10+r//2,cx+r-15,cy+10+r//2], fill=c, width=2)
    _center_text(d, "WEBSITE", cy + 10 + r + 80, c, 48)
    return img


def gen_infra():
    img, d = _img(), None
    d = ImageDraw.Draw(img)
    c = _rgba(220, 170, 30)
    cx, cy, rw, rh = W//2, H//2-40, 200, 70
    for i in range(4):
        y = cy - 150 + i * (rh + 8)
        d.rounded_rectangle([cx-rw,y,cx+rw,y+rh], radius=8, outline=c, width=4)
        for j in range(3):
            bx = cx - rw + 25 + j * 30
            d.rectangle([bx,y+18,bx+20,y+52], fill=c)
        d.rectangle([cx-20,y+25,cx+100,y+45], outline=c, width=3)
        d.ellipse([cx+140,y+25,cx+160,y+45], fill=c)
    by = cy - 150 + 4 * (rh + 8)
    d.line([cx-100,by+10,cx+100,by+10], fill=c, width=6)
    d.line([cx,by+10,cx,by+35], fill=c, width=6)
    d.line([cx-80,by+35,cx+80,by+35], fill=c, width=4)
    _center_text(d, "INFRASTRUCTURE", by + 55, c, 44)
    return img


def gen_security():
    img = _img()
    d = ImageDraw.Draw(img)
    c = _rgba(200, 40, 70)
    cx, cy = W // 2, H // 2 - 20
    # Shield outline
    d.polygon([(cx, cy - 200), (cx + 150, cy - 120), (cx + 150, cy + 30),
               (cx, cy + 180), (cx - 150, cy + 30), (cx - 150, cy - 120)], outline=c, width=5)
    # Inner shield
    d.polygon([(cx, cy - 140), (cx + 100, cy - 80), (cx + 100, cy + 20),
               (cx, cy + 120), (cx - 100, cy + 20), (cx - 100, cy - 80)], outline=c, width=3)
    # Lock keyhole
    d.ellipse([cx - 30, cy - 55, cx + 30, cy + 5], outline=c, width=4)
    d.polygon([(cx - 12, cy + 5), (cx + 12, cy + 5), (cx + 6, cy + 55), (cx - 6, cy + 55)], fill=c)
    _center_text(d, "SECURITY", cy + 210, c, 48)
    return img


def gen_data():
    img = _img()
    d = ImageDraw.Draw(img)
    c = _rgba(240, 130, 20)
    cx, cy, bw, gap = W // 2, H // 2, 50, 20
    base_y = cy + 130
    bars = [80, 130, 100, 180, 150, 250, 220, 300]
    total = len(bars) * (bw + gap)
    ax_l, ax_r = cx - total // 2 - 20, cx + total // 2 + 20
    d.line([ax_l, base_y, ax_r, base_y], fill=c, width=4)
    d.line([ax_l, base_y, ax_l, base_y - 350], fill=c, width=4)
    d.polygon([(ax_l - 10, base_y - 340), (ax_l, base_y - 360), (ax_l + 10, base_y - 340)], fill=c)
    sx, pts = cx - total // 2, []
    for i, h in enumerate(bars):
        x = sx + i * (bw + gap)
        d.rectangle([x, base_y - h, x + bw, base_y], fill=c)
        pts.append((x + bw // 2, base_y - h - 15))
    d.line(pts, fill=_rgba(240, 130, 20, ALPHA + 15), width=4)
    _center_text(d, "DATA", base_y + 40, c, 48)
    return img


def gen_docs():
    img = _img()
    d = ImageDraw.Draw(img)
    c = _rgba(140, 60, 200)
    cx, cy = W // 2, H // 2 - 20
    pl, pt, pr, pb, fold = cx - 160, cy - 200, cx + 160, cy + 200, 50
    d.polygon([(pl, pt), (pr - fold, pt), (pr, pt + fold), (pr, pb), (pl, pb)], outline=c, width=4)
    d.line([(pr - fold, pt), (pr - fold, pt + fold), (pr, pt + fold)], fill=c, width=3)
    for i in range(7):
        y = pt + 80 + i * 45
        d.line([cx - 110, y, cx - 110 + (220 if i % 3 != 2 else 150), y], fill=c, width=6)
    d.line([pr + 30, pb - 30, pr + 80, pb - 110], fill=c, width=6)
    d.polygon([(pr + 27, pb - 25), (pr + 33, pb - 25), (pr + 30, pb - 10)], fill=c)
    _center_text(d, "DOCS", pb + 30, c, 48)
    return img


# ─── Semantic icon shapes (keyword-matched) ─────────────────────

def _icon_rocket(d, cx, cy, c, _):
    d.polygon([(cx,cy-160),(cx-40,cy+40),(cx+40,cy+40)], outline=c, width=4)
    d.ellipse([cx-40,cy-80,cx+40,cy+40], outline=c, width=4)
    d.arc([cx-40,cy-160,cx+40,cy-80], start=180, end=0, fill=c, width=4)
    d.polygon([(cx-40,cy+10),(cx-80,cy+80),(cx-40,cy+40)], outline=c, width=4)
    d.polygon([(cx+40,cy+10),(cx+80,cy+80),(cx+40,cy+40)], outline=c, width=4)
    d.polygon([(cx-20,cy+40),(cx,cy+100),(cx+20,cy+40)], fill=c)

def _icon_bug(d, cx, cy, c, _):
    d.ellipse([cx-60,cy-40,cx+60,cy+80], outline=c, width=4)
    d.ellipse([cx-35,cy-80,cx+35,cy-30], outline=c, width=4)
    d.ellipse([cx-20,cy-68,cx-8,cy-52], fill=c)
    d.ellipse([cx+8,cy-68,cx+20,cy-52], fill=c)
    d.line([(cx-20,cy-80),(cx-50,cy-120)], fill=c, width=4)
    d.line([(cx+20,cy-80),(cx+50,cy-120)], fill=c, width=4)
    d.ellipse([cx-55,cy-128,cx-45,cy-118], fill=c)
    d.ellipse([cx+45,cy-128,cx+55,cy-118], fill=c)
    for yoff in [-10, 20, 50]:
        d.line([(cx-60,cy+yoff),(cx-100,cy+yoff-20)], fill=c, width=3)
        d.line([(cx+60,cy+yoff),(cx+100,cy+yoff-20)], fill=c, width=3)

def _icon_database(d, cx, cy, c, _):
    w, h, eh = 120, 160, 35
    d.ellipse([cx-w,cy-h-eh,cx+w,cy-h+eh], outline=c, width=4)
    d.arc([cx-w,cy+h-eh,cx+w,cy+h+eh], start=0, end=180, fill=c, width=4)
    d.line([(cx-w,cy-h),(cx-w,cy+h)], fill=c, width=4)
    d.line([(cx+w,cy-h),(cx+w,cy+h)], fill=c, width=4)
    d.arc([cx-w,cy-60-eh,cx+w,cy-60+eh], start=0, end=180, fill=c, width=3)
    d.arc([cx-w,cy+30-eh,cx+w,cy+30+eh], start=0, end=180, fill=c, width=3)

def _icon_api(d, cx, cy, c, _):
    nodes = [(cx,cy-120),(cx-120,cy),(cx+120,cy),(cx-70,cy+110),(cx+70,cy+110)]
    for i, a in enumerate(nodes):
        for b in nodes[i+1:]:
            d.line([a, b], fill=c, width=3)
    for x, y in nodes:
        d.ellipse([x-18,y-18,x+18,y+18], fill=c)

def _icon_checkmark(d, cx, cy, c, _):
    r = 120
    d.ellipse([cx-r,cy-r,cx+r,cy+r], outline=c, width=5)
    d.line([(cx-55,cy),(cx-15,cy+50),(cx+60,cy-55)], fill=c, width=8)

def _icon_gear(d, cx, cy, c, _):
    r_o, r_i, teeth = 130, 85, 8
    pts = []
    for i in range(teeth * 2):
        a = math.radians(i * 360 / (teeth * 2) - 90)
        r = r_o if i % 2 == 0 else r_i
        pts.append((cx + int(r * math.cos(a)), cy + int(r * math.sin(a))))
    d.polygon(pts, outline=c, width=4)
    d.ellipse([cx-35,cy-35,cx+35,cy+35], outline=c, width=4)

def _icon_envelope(d, cx, cy, c, _):
    w, h = 160, 110
    d.rectangle([cx-w,cy-h,cx+w,cy+h], outline=c, width=4)
    d.line([(cx-w,cy-h),(cx,cy+20),(cx+w,cy-h)], fill=c, width=4)
    d.line([(cx-w,cy+h),(cx-50,cy+10)], fill=c, width=3)
    d.line([(cx+w,cy+h),(cx+50,cy+10)], fill=c, width=3)

def _icon_chat(d, cx, cy, c, _):
    d.rounded_rectangle([cx-140,cy-120,cx+140,cy+60], radius=30, outline=c, width=4)
    d.polygon([(cx-40,cy+60),(cx-80,cy+130),(cx+10,cy+60)], fill=c)
    for dx in [-40, 0, 40]:
        d.ellipse([cx+dx-10,cy-40,cx+dx+10,cy-20], fill=c)

def _icon_lock(d, cx, cy, c, _):
    d.arc([cx-55,cy-160,cx+55,cy-40], start=180, end=0, fill=c, width=5)
    d.line([(cx-55,cy-100),(cx-55,cy-40)], fill=c, width=5)
    d.line([(cx+55,cy-100),(cx+55,cy-40)], fill=c, width=5)
    d.rounded_rectangle([cx-80,cy-50,cx+80,cy+100], radius=10, outline=c, width=4)
    d.ellipse([cx-15,cy-5,cx+15,cy+25], fill=c)
    d.polygon([(cx-8,cy+20),(cx+8,cy+20),(cx+5,cy+60),(cx-5,cy+60)], fill=c)

def _icon_cloud(d, cx, cy, c, _):
    d.ellipse([cx-50,cy-100,cx+80,cy+10], outline=c, width=4)
    d.ellipse([cx-130,cy-60,cx,cy+60], outline=c, width=4)
    d.ellipse([cx+10,cy-50,cx+140,cy+50], outline=c, width=4)
    d.line([(cx-130,cy+50),(cx+140,cy+50)], fill=c, width=5)

def _icon_container(d, cx, cy, c, _):
    d.arc([cx-120,cy-40,cx+120,cy+120], start=180, end=0, fill=c, width=4)
    d.line([(cx-120,cy+40),(cx+120,cy+40)], fill=c, width=4)
    pts = [(x, cy+70+int(12*math.sin((x-cx)*0.05))) for x in range(cx-160,cx+161,20)]
    d.line(pts, fill=c, width=3)
    bw, bh = 30, 22
    for row in range(3):
        for col in range(4-row):
            bx = cx-60+col*(bw+4)+row*17
            by = cy-30-row*(bh+3)
            d.rectangle([bx,by,bx+bw,by+bh], outline=c, width=3)

def _icon_branch(d, cx, cy, c, _):
    d.line([(cx,cy-140),(cx,cy+140)], fill=c, width=5)
    d.line([(cx,cy-40),(cx+90,cy-110)], fill=c, width=4)
    d.line([(cx,cy+30),(cx-90,cy-30)], fill=c, width=4)
    for p in [(cx,cy-140),(cx,cy+140),(cx+90,cy-110),(cx-90,cy-30),(cx,cy-40),(cx,cy+30)]:
        d.ellipse([p[0]-12,p[1]-12,p[0]+12,p[1]+12], fill=c)

def _icon_monitor(d, cx, cy, c, _):
    d.rounded_rectangle([cx-150,cy-130,cx+150,cy+70], radius=8, outline=c, width=4)
    d.line([(cx-40,cy+70),(cx-60,cy+120)], fill=c, width=4)
    d.line([(cx+40,cy+70),(cx+60,cy+120)], fill=c, width=4)
    d.line([(cx-80,cy+120),(cx+80,cy+120)], fill=c, width=4)
    g = [(cx-120,cy+20),(cx-70,cy-10),(cx-20,cy+30),(cx+30,cy-60),(cx+80,cy-30),(cx+120,cy-80)]
    d.line(g, fill=c, width=4)
    d.ellipse([cx+116,cy-86,cx+128,cy-74], fill=c)

def _icon_document(d, cx, cy, c, _):
    fold = 40
    d.polygon([(cx-100,cy-150),(cx+60,cy-150),(cx+100,cy-110),(cx+100,cy+150),(cx-100,cy+150)], outline=c, width=4)
    d.line([(cx+60,cy-150),(cx+60,cy-110),(cx+100,cy-110)], fill=c, width=3)
    for i in range(5):
        y = cy-80+i*40
        d.line([(cx-70,y),(cx-70+(140 if i%3!=2 else 100),y)], fill=c, width=4)

def _icon_phone(d, cx, cy, c, _):
    d.arc([cx-100,cy-100,cx+100,cy+100], start=220, end=320, fill=c, width=8)
    d.rounded_rectangle([cx-120,cy-30,cx-70,cy+40], radius=10, fill=c)
    d.rounded_rectangle([cx+70,cy-30,cx+120,cy+40], radius=10, fill=c)
    for r in [60, 90, 120]:
        d.arc([cx-r,cy-140-r,cx+r,cy-140+r], start=220, end=320, fill=c, width=3)

def _icon_search(d, cx, cy, c, _):
    r = 80
    d.ellipse([cx-r-20,cy-r-60,cx+r-20,cy+r-60], outline=c, width=5)
    d.line([(cx+40,cy+10),(cx+120,cy+110)], fill=c, width=8)
    d.arc([cx-r+10,cy-r-30,cx-20,cy-20], start=200, end=280, fill=c, width=3)

def _icon_money(d, cx, cy, c, _):
    r = 110
    d.arc([cx-r+20,cy-r,cx+r+20,cy+r], start=30, end=330, fill=c, width=6)
    d.line([(cx-r-10,cy-20),(cx+40,cy-20)], fill=c, width=5)
    d.line([(cx-r-10,cy+20),(cx+40,cy+20)], fill=c, width=5)

def _icon_network(d, cx, cy, c, _):
    pos = [(cx,cy-120),(cx-120,cy-40),(cx+120,cy-40),(cx-80,cy+80),(cx+80,cy+80),(cx,cy)]
    for a, b in [(0,1),(0,2),(0,5),(1,3),(1,5),(2,4),(2,5),(3,5),(4,5),(3,4)]:
        d.line([pos[a], pos[b]], fill=c, width=3)
    for x, y in pos:
        d.ellipse([x-14,y-14,x+14,y+14], outline=c, width=4)
        d.ellipse([x-6,y-6,x+6,y+6], fill=c)

def _icon_shield(d, cx, cy, c, _):
    d.polygon([(cx,cy-150),(cx+120,cy-100),(cx+120,cy+20),(cx,cy+150),(cx-120,cy+20),(cx-120,cy-100)], outline=c, width=5)
    d.line([(cx-40,cy-10),(cx-10,cy+30),(cx+50,cy-50)], fill=c, width=6)

def _icon_clock(d, cx, cy, c, _):
    r = 120
    d.ellipse([cx-r,cy-r,cx+r,cy+r], outline=c, width=5)
    d.line([(cx,cy),(cx-30,cy-60)], fill=c, width=5)
    d.line([(cx,cy),(cx+50,cy-70)], fill=c, width=4)
    d.ellipse([cx-8,cy-8,cx+8,cy+8], fill=c)
    for i in range(12):
        a = math.radians(i*30-90)
        x1, y1 = cx+int((r-20)*math.cos(a)), cy+int((r-20)*math.sin(a))
        x2, y2 = cx+int((r-8)*math.cos(a)), cy+int((r-8)*math.sin(a))
        d.line([(x1,y1),(x2,y2)], fill=c, width=3)

def _icon_download(d, cx, cy, c, _):
    d.line([(cx,cy-130),(cx,cy+30)], fill=c, width=6)
    d.polygon([(cx-50,cy+10),(cx,cy+70),(cx+50,cy+10)], fill=c)
    d.line([(cx-100,cy+50),(cx-100,cy+100),(cx+100,cy+100),(cx+100,cy+50)], fill=c, width=5)

def _icon_lightning(d, cx, cy, c, _):
    d.polygon([(cx+10,cy-160),(cx-60,cy-10),(cx-5,cy-10),(cx-30,cy+160),(cx+70,cy-20),(cx+10,cy-20)], outline=c, width=4)

def _icon_link(d, cx, cy, c, _):
    d.rounded_rectangle([cx-130,cy-40,cx-10,cy+40], radius=40, outline=c, width=5)
    d.rounded_rectangle([cx+10,cy-40,cx+130,cy+40], radius=40, outline=c, width=5)
    d.line([(cx-40,cy),(cx+40,cy)], fill=c, width=5)

def _icon_brush(d, cx, cy, c, _):
    d.line([(cx+60,cy-120),(cx-40,cy+40)], fill=c, width=8)
    d.polygon([(cx-50,cy+20),(cx-30,cy+20),(cx-60,cy+70),(cx-80,cy+70)], outline=c, width=4)
    d.polygon([(cx-60,cy+70),(cx-80,cy+70),(cx-90,cy+120),(cx-50,cy+120)], fill=c)

def _icon_server(d, cx, cy, c, _):
    rw, rh = 140, 55
    for i in range(3):
        y = cy-100+i*(rh+10)
        d.rounded_rectangle([cx-rw,y,cx+rw,y+rh], radius=6, outline=c, width=4)
        d.ellipse([cx+rw-30,y+18,cx+rw-12,y+36], fill=c)
        d.line([(cx-rw+15,y+28),(cx-rw+60,y+28)], fill=c, width=4)


# ─── Keyword → icon mapping ─────────────────────────────────────

_KEYWORD_ICONS = {
    ("deploy", "release", "ship", "shipping", "launch", "publish", "rollout"): _icon_rocket,
    ("debug", "bug", "bugs", "fix", "patch", "hotfix", "issue", "issues", "error", "crash"): _icon_bug,
    ("database", "db", "sql", "postgres", "mysql", "sqlite", "supabase", "mongo", "redis", "migration", "schema"): _icon_database,
    ("api", "endpoint", "rest", "graphql", "grpc", "webhook", "sdk"): _icon_api,
    ("test", "tests", "qa", "spec", "jest", "pytest", "cypress", "playwright", "vitest", "lint", "check", "e2e"): _icon_checkmark,
    ("build", "compile", "bundle", "webpack", "vite", "config", "settings", "setup", "init", "dotfiles"): _icon_gear,
    ("design", "ui", "ux", "css", "style", "theme", "layout", "figma", "tailwind", "brand"): _icon_brush,
    ("email", "mail", "outlook", "smtp", "inbox", "newsletter"): _icon_envelope,
    ("chat", "message", "slack", "teams", "discord", "telegram", "whatsapp", "notify"): _icon_chat,
    ("security", "auth", "login", "oauth", "jwt", "token", "password", "encrypt", "ssl", "cert", "secrets"): _icon_lock,
    ("cloud", "aws", "gcp", "azure", "s3", "lambda", "vercel", "netlify", "heroku", "cloudflare"): _icon_cloud,
    ("docker", "container", "kubernetes", "k8s", "pod", "helm", "compose"): _icon_container,
    ("git", "branch", "merge", "rebase", "commit", "pr", "pullrequest", "github", "gitlab", "worktree", "worktrees"): _icon_branch,
    ("monitor", "dashboard", "metric", "metrics", "grafana", "log", "logs", "trace", "alert", "analytics"): _icon_monitor,
    ("write", "blog", "docs", "documentation", "readme", "article", "draft", "notes", "wiki", "paper"): _icon_document,
    ("meeting", "call", "zoom", "standup", "retro", "sync", "interview", "demo", "presentation"): _icon_phone,
    ("research", "search", "explore", "investigate", "analyze", "audit", "review", "discovery"): _icon_search,
    ("money", "finance", "invoice", "billing", "payment", "pricing", "budget", "revenue", "stripe"): _icon_money,
    ("network", "dns", "proxy", "nginx", "cdn", "tunnel", "vpn", "firewall", "routing"): _icon_network,
    ("backup", "protect", "guard", "waf"): _icon_shield,
    ("schedule", "timer", "cron", "reminder", "deadline", "calendar"): _icon_clock,
    ("download", "install", "update", "upgrade", "import", "fetch"): _icon_download,
    ("fast", "perf", "performance", "speed", "optimize", "cache", "benchmark"): _icon_lightning,
    ("url", "link", "redirect", "route", "sitemap"): _icon_link,
    ("server", "host", "rack", "vm", "instance", "compute"): _icon_server,
}

_KW_LOOKUP = {}
for _kws, _fn in _KEYWORD_ICONS.items():
    for _kw in _kws:
        _KW_LOOKUP[_kw] = _fn

_MIN_FUZZY = 4   # keywords shorter than this match whole words or a word's tail only


def _words(name):
    clean = "".join(ch if ch.isalnum() else " " for ch in name.lower())
    return clean.split()


def match_icon(task_name):
    """Semantic icon for a task name, or None.

    1. a whole word is a keyword            fix-login  → bug
    2. a word starts with a keyword (≥4)    deploying  → rocket
    3. the joined name ends with a keyword  mydb       → database
    Short keywords never match inside words: "mothership" is not "ship",
    "guide" is not "ui", "project" is not "pr".
    """
    words = _words(task_name)
    for w in words:
        if w in _KW_LOOKUP:
            return _KW_LOOKUP[w]
    for w in words:
        for kw, fn in _KW_LOOKUP.items():
            if len(kw) >= _MIN_FUZZY and w.startswith(kw):
                return fn
    joined = "".join(words)
    for kw, fn in _KW_LOOKUP.items():
        if joined.endswith(kw) and joined != kw and len(joined) - len(kw) <= 4:
            return fn
    return None


# ─── Hash-based geometric fallbacks ─────────────────────────────

def _shape_rings(d, cx, cy, c, _):
    for i in range(4, 0, -1):
        r = i * 45
        d.ellipse([cx-r,cy-r,cx+r,cy+r], outline=c, width=4 if i%2==0 else 3)

def _shape_hexagon(d, cx, cy, c, _):
    for s in [1.0, 0.6]:
        r = int(150*s)
        pts = [(cx+int(r*math.cos(math.radians(60*i-30))),cy+int(r*math.sin(math.radians(60*i-30)))) for i in range(6)]
        d.polygon(pts, outline=c, width=5 if s==1.0 else 3)

def _shape_diamonds(d, cx, cy, c, _):
    s = 80
    for dx in [-1,0,1]:
        for dy in [-1,0,1]:
            if abs(dx)+abs(dy)>1: continue
            ox, oy = cx+dx*s, cy+dy*s
            d.polygon([(ox,oy-s//2),(ox+s//2,oy),(ox,oy+s//2),(ox-s//2,oy)], outline=c, width=4)

def _shape_crosshair(d, cx, cy, c, _):
    for r in [120,80,40]:
        d.ellipse([cx-r,cy-r,cx+r,cy+r], outline=c, width=3)
    d.line([cx-140,cy,cx-20,cy], fill=c, width=4)
    d.line([cx+20,cy,cx+140,cy], fill=c, width=4)
    d.line([cx,cy-140,cx,cy-20], fill=c, width=4)
    d.line([cx,cy+20,cx,cy+140], fill=c, width=4)

def _shape_brackets(d, cx, cy, c, _):
    s = 100
    d.line([(cx-60,cy-s),(cx-140,cy),(cx-60,cy+s)], fill=c, width=6)
    d.line([(cx+60,cy-s),(cx+140,cy),(cx+60,cy+s)], fill=c, width=6)
    d.line([(cx+20,cy-s+20),(cx-20,cy+s-20)], fill=c, width=5)

def _shape_pulse(d, cx, cy, c, _):
    pts = [(cx-200,cy),(cx-120,cy),(cx-80,cy-100),(cx-40,cy+80),(cx,cy-120),(cx+40,cy+60),(cx+80,cy-40),(cx+120,cy),(cx+200,cy)]
    d.line(pts, fill=c, width=5)
    d.ellipse([cx-8,cy-8,cx+8,cy+8], fill=c)

def _shape_layers(d, cx, cy, c, _):
    for i in range(3):
        off = i*25
        d.rounded_rectangle([cx-160+off,cy-100+off,cx+160+off,cy+60+off], radius=12, outline=c, width=4)

_SHAPES = [_shape_rings, _shape_hexagon, _shape_diamonds, _shape_crosshair, _shape_brackets, _shape_pulse, _shape_layers]



# ─── Composition ─────────────────────────────────────────────────

PREBUILT = {
    "deploy": (gen_deploy, (220, 60, 60), "Deploy"),
    "api": (gen_api, (30, 100, 220), "API"),
    "web": (gen_web, (40, 180, 70), "Frontend"),
    "infra": (gen_infra, (220, 170, 30), "Infrastructure"),
    "security": (gen_security, (200, 40, 70), "Security"),
    "data": (gen_data, (240, 130, 20), "Data"),
    "docs": (gen_docs, (140, 60, 200), "Docs"),
}


def _shape_mask(task):
    """The drawing for a task as an L-mode mask, strokes thickened for distance reading."""
    if task in PREBUILT:
        mask = PREBUILT[task][0]().getchannel("A").point(lambda v: 255 if v else 0)
    else:
        mask = Image.new("L", (W, H), 0)
        d = ImageDraw.Draw(mask)
        fn = match_icon(task)
        if fn is None:
            seed = int(hashlib.sha256(task.encode()).hexdigest()[:8], 16)
            fn = _SHAPES[seed % len(_SHAPES)]
        fn(d, W // 2, H // 2, 255, None)
    box = mask.getbbox()
    return mask.crop(box) if box else mask


def _fit(mask, max_w, max_h):
    s = min(max_w / mask.width, max_h / mask.height)
    size = (max(1, round(mask.width * s)), max(1, round(mask.height * s)))
    return mask.resize(size, Image.LANCZOS)


def _label_lines(text, max_w):
    """Largest size (≤ 104 px) at which the name fits; long names break at separators."""
    words = text.split()
    candidates = [[text]]
    if len(words) > 1:
        best = min(range(1, len(words)),
                   key=lambda i: abs(len(" ".join(words[:i])) - len(" ".join(words[i:]))))
        candidates.append([" ".join(words[:best]), " ".join(words[best:])])
    for size in range(104, 39, -4):
        f = _label_font(size)
        for lines in candidates:
            if all(f.getbbox(ln)[2] - f.getbbox(ln)[0] <= max_w for ln in lines):
                return f, lines
    return _label_font(40), candidates[-1]


def _label_mask(text, max_w):
    f, lines = _label_lines(text, max_w)
    boxes = [f.getbbox(ln) for ln in lines]
    asc, desc = f.getmetrics()
    line_h = asc + desc
    w = max(b[2] - b[0] for b in boxes)
    mask = Image.new("L", (w + 8, line_h * len(lines) + 8), 0)
    d = ImageDraw.Draw(mask)
    for i, (ln, b) in enumerate(zip(lines, boxes)):
        d.text(((w - (b[2] - b[0])) // 2 - b[0] + 4, i * line_h + 4), ln, fill=255, font=f)
    box = mask.getbbox()
    return mask.crop(box) if box else mask


def compose(task, label=None, rgb=None):
    """Watermark: drawing above the task name, both in the task colour, right of centre."""
    if task in PREBUILT:
        rgb = rgb or PREBUILT[task][1]
        label = label or PREBUILT[task][2]
    rgb = rgb or hash_rgb(task)
    label = (label or task).replace("-", " ").replace("_", " ").upper()

    # Thicken after scaling so every drawing ends up with the same stroke weight.
    shape = _fit(_shape_mask(task), 290, 250).filter(ImageFilter.MaxFilter(5))
    text = _label_mask(label, 500)
    gap = 44
    total_h = shape.height + gap + text.height
    cx, cy = int(W * ANCHOR_X), int(H * ANCHOR_Y)
    top = cy - total_h // 2

    alpha = Image.new("L", (W, H), 0)
    alpha.paste(shape.point(lambda v: v * SHAPE_ALPHA // 255), (cx - shape.width // 2, top))
    alpha.paste(text.point(lambda v: v * LABEL_ALPHA // 255),
                (cx - text.width // 2, top + shape.height + gap))
    img = Image.new("RGBA", (W, H), rgb + (0,))
    img.putalpha(alpha)
    return img


def generate(task, out_path):
    os.makedirs(os.path.dirname(out_path) or ".", exist_ok=True)
    meta = PngImagePlugin.PngInfo()
    meta.add_text("ct-icon", ICON_VERSION)
    tmp = out_path + ".tmp"
    compose(task).save(tmp, "PNG", pnginfo=meta)
    os.replace(tmp, out_path)


def refresh(directory):
    """Re-render icons an older ct made. Pictures you put there yourself are left alone:
    only files with an older ct-icon stamp, or unstamped faint 1000×800 v1 icons, change."""
    done = []
    for name in sorted(os.listdir(directory)):
        if not name.endswith(".png"):
            continue
        path = os.path.join(directory, name)
        try:
            with Image.open(path) as im:
                stamp = im.info.get("ct-icon")
                # v1 icons: no stamp, 1000×800, and faint (alpha never above 80).
                legacy = (stamp is None and im.size == (W, H) and im.mode == "RGBA"
                          and im.getchannel("A").getextrema()[1] <= 80)
        except Exception:
            continue
        if stamp == ICON_VERSION or not (legacy or stamp):
            continue
        generate(name[:-4], path)
        done.append(name[:-4])
    return done


def main():
    ap = argparse.ArgumentParser(description="ct icon generator")
    ap.add_argument("--all", action="store_true", help="generate all pre-built icons")
    ap.add_argument("--task", help="task name")
    ap.add_argument("--out", help="output path")
    ap.add_argument("--dir", help="output directory (with --all)")
    ap.add_argument("--refresh", metavar="DIR", help="re-render icons made by an older ct")
    ap.add_argument("--rgb", metavar="NAME", help='print the colour for NAME as "r;g;b"')
    args = ap.parse_args()

    if args.rgb is not None:
        print("%d;%d;%d" % (PREBUILT[args.rgb][1] if args.rgb in PREBUILT else hash_rgb(args.rgb)))
        return
    if Image is None:
        print("error: Pillow required — python3 -m pip install --user Pillow", file=sys.stderr)
        sys.exit(1)
    if args.refresh:
        for name in refresh(args.refresh):
            print("  " + name)
    elif args.all:
        d = args.dir or os.path.expanduser("~/.ct/icons")
        for name in PREBUILT:
            generate(name, os.path.join(d, name + ".png"))
            print("  " + name)
    elif args.task and args.out:
        generate(args.task, args.out)
    else:
        ap.print_help()


if __name__ == "__main__":
    main()
