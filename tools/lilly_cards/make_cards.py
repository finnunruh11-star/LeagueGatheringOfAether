"""Draws Lilly's six tarot cards and the card back (characters/lilly/cards/*.png).

Run from the game folder:  python tools/lilly_cards/make_cards.py
Needs Pillow (pip install pillow). Every card is 96 x 144 px: a dark purple card with a gold frame,
a symbol in the middle and the card's name at the bottom. Drawn at 4x and scaled down (smooth edges).
"""
import math
import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

S = 4
W, H = 96 * S, 144 * S
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "characters", "lilly", "cards")

GOLD = (226, 190, 110, 255)
GOLD_D = (150, 112, 52, 255)
BG = (38, 18, 56, 255)
BG2 = (70, 32, 96, 255)


def font(size):
    for name in ["DejaVuSerif-Bold.ttf", "DejaVuSans-Bold.ttf", "arialbd.ttf", "georgiab.ttf"]:
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def base(title, accent):
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, W - 1, H - 1], radius=10 * S, fill=GOLD_D)
    d.rounded_rectangle([2 * S, 2 * S, W - 1 - 2 * S, H - 1 - 2 * S], radius=9 * S, fill=BG)
    # soft glow of the card's color behind the symbol
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([W * 0.12, H * 0.14, W * 0.88, H * 0.70], fill=accent[:3] + (110,))
    glow = glow.filter(ImageFilter.GaussianBlur(10 * S))
    im.alpha_composite(glow)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([6 * S, 6 * S, W - 1 - 6 * S, H - 1 - 6 * S], radius=6 * S, outline=GOLD, width=S)
    d.rounded_rectangle([9 * S, 9 * S, W - 1 - 9 * S, H - 30 * S], radius=4 * S, outline=GOLD_D, width=S)
    # corner stars
    for cx, cy in [(13, 13), (83, 13), (13, 107), (83, 107)]:
        star(d, cx * S, cy * S, 3 * S, GOLD)
    # name plate
    d.rectangle([9 * S, H - 26 * S, W - 1 - 9 * S, H - 10 * S], fill=BG2, outline=GOLD, width=S)
    f = font(10 * S if len(title) <= 9 else 8 * S)
    tw = d.textlength(title, font=f)
    d.text(((W - tw) / 2, H - 25 * S), title, font=f, fill=GOLD)
    return im, d


def star(d, cx, cy, r, col):
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * 0.45
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    d.polygon(pts, fill=col)


def murder():
    im, d = base("MURDER", (200, 30, 40, 255))
    cx, cy = W / 2, H * 0.42
    # dagger, point down
    d.polygon([(cx - 7 * S, cy - 12 * S), (cx + 7 * S, cy - 12 * S), (cx, cy + 30 * S)], fill=(225, 225, 235, 255), outline=(120, 120, 140, 255))
    d.line([(cx, cy - 12 * S), (cx, cy + 26 * S)], fill=(160, 160, 175, 255), width=S)
    d.rectangle([cx - 16 * S, cy - 16 * S, cx + 16 * S, cy - 12 * S], fill=GOLD)
    d.rectangle([cx - 3 * S, cy - 32 * S, cx + 3 * S, cy - 16 * S], fill=(90, 40, 30, 255))
    d.ellipse([cx - 5 * S, cy - 38 * S, cx + 5 * S, cy - 29 * S], fill=GOLD)
    for i, (dx, dy) in enumerate([(4, 34), (-6, 40), (6, 46)]):
        d.ellipse([cx + dx * S - 3 * S, cy + dy * S - 3 * S, cx + dx * S + 3 * S, cy + dy * S + 4 * S], fill=(190, 20, 30, 255))
    return im


def pox():
    im, d = base("POX", (90, 200, 60, 255))
    cx, cy = W / 2, H * 0.40
    d.ellipse([cx - 22 * S, cy - 24 * S, cx + 22 * S, cy + 16 * S], fill=(205, 220, 170, 255))
    d.rectangle([cx - 12 * S, cy + 8 * S, cx + 12 * S, cy + 22 * S], fill=(205, 220, 170, 255))
    d.ellipse([cx - 14 * S, cy - 10 * S, cx - 3 * S, cy + 2 * S], fill=(30, 60, 20, 255))
    d.ellipse([cx + 3 * S, cy - 10 * S, cx + 14 * S, cy + 2 * S], fill=(30, 60, 20, 255))
    d.polygon([(cx, cy + 3 * S), (cx - 3 * S, cy + 9 * S), (cx + 3 * S, cy + 9 * S)], fill=(30, 60, 20, 255))
    for x in range(-9, 10, 6):
        d.line([(cx + x * S, cy + 12 * S), (cx + x * S, cy + 21 * S)], fill=(30, 60, 20, 255), width=S)
    for dx, dy, r in [(-24, 22, 5), (20, 26, 4), (26, -18, 3), (-26, -14, 4)]:
        d.ellipse([cx + (dx - r) * S, cy + (dy - r) * S, cx + (dx + r) * S, cy + (dy + r) * S], fill=(120, 230, 70, 255))
    return im


def smokestax():
    im, d = base("SMOKESTAX", (150, 150, 165, 255))
    cx, cy = W / 2, H * 0.44
    for i, dx in enumerate([-16, 0, 16]):
        top = cy - [8, 18, 4][i] * S
        d.rectangle([cx + (dx - 5) * S, top, cx + (dx + 5) * S, cy + 26 * S], fill=(110, 70, 60, 255), outline=(60, 35, 30, 255), width=S)
    d.rectangle([cx - 26 * S, cy + 22 * S, cx + 26 * S, cy + 30 * S], fill=(80, 50, 45, 255))
    for k in range(6):
        r = (5 + k * 1.5) * S
        x = cx + (math.sin(k * 1.3) * 10) * S
        y = cy - (22 + k * 5) * S
        d.ellipse([x - r, y - r * 0.7, x + r, y + r * 0.7], fill=(200, 200, 210, 210 - k * 25))
    return im


def bloodmoney():
    im, d = base("BLOODMONEY", (230, 180, 40, 255))
    cx, cy = W / 2, H * 0.42
    d.ellipse([cx - 24 * S, cy - 24 * S, cx + 24 * S, cy + 24 * S], fill=(232, 192, 70, 255), outline=(150, 110, 30, 255), width=2 * S)
    d.ellipse([cx - 17 * S, cy - 17 * S, cx + 17 * S, cy + 17 * S], outline=(170, 125, 40, 255), width=S)
    f = font(26 * S)
    tw = d.textlength("$", font=f)
    d.text((cx - tw / 2, cy - 17 * S), "$", font=f, fill=(150, 100, 25, 255))
    d.polygon([(cx + 10 * S, cy - 30 * S), (cx + 4 * S, cy - 20 * S), (cx + 16 * S, cy - 20 * S)], fill=(200, 20, 30, 255))
    d.ellipse([cx + 4 * S, cy - 24 * S, cx + 16 * S, cy - 13 * S], fill=(200, 20, 30, 255))
    d.ellipse([cx - 14 * S, cy + 26 * S, cx - 6 * S, cy + 34 * S], fill=(200, 20, 30, 255))
    return im


def exsanguinate():
    im, d = base("EXSANGUINATE", (220, 20, 60, 255))
    cx, cy = W / 2, H * 0.42
    # a big drop of blood
    d.polygon([(cx, cy - 32 * S), (cx - 20 * S, cy + 2 * S), (cx + 20 * S, cy + 2 * S)], fill=(190, 15, 35, 255))
    d.ellipse([cx - 21 * S, cy - 14 * S, cx + 21 * S, cy + 28 * S], fill=(190, 15, 35, 255))
    d.ellipse([cx - 12 * S, cy - 4 * S, cx - 4 * S, cy + 8 * S], fill=(255, 120, 130, 255))
    # fangs
    for dx in (-8, 8):
        d.polygon([(cx + (dx - 4) * S, cy + 32 * S), (cx + (dx + 4) * S, cy + 32 * S), (cx + dx * S, cy + 44 * S)], fill=(240, 240, 240, 255))
    return im


def sawinhalf():
    im, d = base("SAWINHALF", (180, 120, 240, 255))
    cx, cy = W / 2, H * 0.42
    teeth = []
    for i in range(32):
        a = i * math.pi / 16
        r = (26 if i % 2 == 0 else 20) * S
        teeth.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    d.polygon(teeth, fill=(200, 200, 215, 255), outline=(110, 110, 125, 255))
    d.ellipse([cx - 7 * S, cy - 7 * S, cx + 7 * S, cy + 7 * S], fill=BG2, outline=GOLD, width=S)
    # the split
    d.line([(cx - 30 * S, cy + 30 * S), (cx + 30 * S, cy - 30 * S)], fill=(255, 255, 255, 230), width=2 * S)
    return im


def back():
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, W - 1, H - 1], radius=10 * S, fill=GOLD_D)
    d.rounded_rectangle([2 * S, 2 * S, W - 1 - 2 * S, H - 1 - 2 * S], radius=9 * S, fill=(60, 26, 84, 255))
    d.rounded_rectangle([6 * S, 6 * S, W - 1 - 6 * S, H - 1 - 6 * S], radius=6 * S, outline=GOLD, width=S)
    cx, cy = W / 2, H / 2
    # the veil's eye
    d.ellipse([cx - 28 * S, cy - 14 * S, cx + 28 * S, cy + 14 * S], fill=(230, 220, 240, 255), outline=GOLD, width=2 * S)
    d.ellipse([cx - 10 * S, cy - 10 * S, cx + 10 * S, cy + 10 * S], fill=(120, 40, 160, 255))
    d.ellipse([cx - 4 * S, cy - 4 * S, cx + 4 * S, cy + 4 * S], fill=(10, 5, 15, 255))
    for k in range(12):
        a = k * math.pi / 6
        d.line([(cx + math.cos(a) * 34 * S, cy + math.sin(a) * 34 * S), (cx + math.cos(a) * 44 * S, cy + math.sin(a) * 44 * S)], fill=GOLD, width=S)
    for cx2, cy2 in [(16, 16), (80, 16), (16, 128), (80, 128)]:
        star(d, cx2 * S, cy2 * S, 4 * S, GOLD)
    return im


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in [("murder", murder), ("pox", pox), ("smokestax", smokestax), ("bloodmoney", bloodmoney),
                     ("exsanguinate", exsanguinate), ("sawinhalf", sawinhalf), ("back", back)]:
        im = fn().resize((W // S, H // S), Image.LANCZOS)
        im.save(os.path.join(OUT, name + ".png"))
        print("wrote", name)


if __name__ == "__main__":
    main()
