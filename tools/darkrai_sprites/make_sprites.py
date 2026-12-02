"""Darkrai's sprite sheet and portrait (characters/darkrai/sprites/darkrai.png, characters/darkrai/portrait.png).

An original design: a hooded shadow spirit made of smoke, with no legs (it floats on trailing wisps), a pale
mask with two slanted red eye slits, thin clawed shadow arms and a red ember glowing in its chest.
Everything is drawn here with Pillow, so the look can be changed freely without touching the gameplay:
edit the colors / shapes below and run

    python tools/darkrai_sprites/make_sprites.py

Rows (each FRAMES[name] frames, 160 x 192 px, facing right): idle, run, attack, cast, death.
The character.json "sprite" block lists the same rows.
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "characters", "darkrai")
W, H = 160, 192
SS = 3                      # supersampling
ROWS = [("idle", 8), ("run", 8), ("attack", 6), ("cast", 6), ("death", 8)]

INK = (14, 10, 22)
BODY = (34, 24, 52)
BODY_HI = (70, 48, 104)
SMOKE = (44, 32, 66)
MASK = (226, 222, 236)
MASK_SH = (150, 144, 170)
RED = (240, 34, 52)
EMBER = (255, 96, 60)


def lerp(a, b, t):
    return a + (b - a) * t


def blob(draw, cx, cy, r, col, a):
    draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=col + (int(a),))


def frame(kind, i, n):
    """One frame as an RGBA image (W x H)."""
    S = SS
    img = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
    glow = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
    smoke = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    g = ImageDraw.Draw(glow)
    sm = ImageDraw.Draw(smoke)
    t = i / n
    ph = t * math.tau
    rnd = random.Random(1000 * ROWS.index(next(r for r in ROWS if r[0] == kind)) + i)

    bob = math.sin(ph) * 3.0
    lean = {"idle": 0.0, "run": 0.28, "attack": 0.12, "cast": -0.05, "death": 0.0}[kind]
    fade = 1.0
    sink = 0.0
    if kind == "death":
        fade = 1.0 - t * 0.95
        sink = t * 30.0
    cx = W / 2
    top = 34 + bob + sink          # top of the hood
    base = 138 + bob * 0.5 + sink  # where the body turns into wisps

    def P(x, y):
        # lean: shift by height (the head goes forward when running)
        k = (base - y) / max(base - top, 1)
        return ((x + lean * 40 * k) * S, y * S)

    # Trailing wisps under the body (it floats).
    for w in range(5):
        wx = cx - 22 + w * 11
        pts = []
        for s in range(11):
            y = base - 6 + s * 4.6
            sway = math.sin(ph * (1.5 if kind == "run" else 1.0) + w * 1.3 + s * 0.6) * (3 + s * 0.8)
            drift = -s * (5.0 if kind == "run" else 1.2)
            pts.append(P(wx + sway + drift, y))
        for s in range(len(pts) - 1):
            r = (8.5 - s * 0.7) * S
            if r <= 0:
                continue
            x0, y0 = pts[s]
            sm.ellipse([x0 - r, y0 - r, x0 + r, y0 + r], fill=BODY + (int(235 * fade * (1 - s / 11)),))

    # Body: a tall teardrop of smoke (wide shoulders, narrowing to the wisps).
    body = []
    for s in range(41):
        a = s / 40 * math.pi
        y = lerp(top + 26, base, (1 - math.cos(a)) / 2)
        k = (y - top) / (base - top)
        half = 34 * math.sin(min(k * 1.25, 1.0) * math.pi * 0.62 + 0.35) * (1.0 - 0.72 * k) + math.sin(ph + k * 5) * 1.5
        body.append((y, half))
    left = [P(cx - h, y) for y, h in body]
    right = [P(cx + h, y) for y, h in reversed(body)]
    d.polygon(left + right, fill=BODY + (int(255 * fade),))
    # Shading: a lighter band on the leading side.
    hi = [P(cx + h * 0.35, y) for y, h in body] + [P(cx + h * 0.9, y) for y, h in reversed(body)]
    d.polygon(hi, fill=BODY_HI + (int(110 * fade),))

    # Hood: a rounded cowl over the head, its tip bent back.
    hood_c = P(cx + 4, top + 26)
    hr = 27 * S
    d.ellipse([hood_c[0] - hr, hood_c[1] - hr, hood_c[0] + hr, hood_c[1] + hr * 1.05], fill=INK + (int(255 * fade),))
    tip = [P(cx - 6, top + 2), P(cx - 26, top + 2 + 2 * math.cos(ph)), P(cx - 40 - 5 * math.sin(ph), top + 16 + 3 * math.cos(ph)),
           P(cx - 22, top + 22)]
    d.polygon(tip, fill=INK + (int(255 * fade),))
    # Inside of the hood (darker), then the mask.
    ir = 19 * S
    mc = P(cx + 9, top + 30)
    d.ellipse([mc[0] - ir, mc[1] - ir * 1.05, mc[0] + ir, mc[1] + ir * 1.1], fill=(6, 4, 10, int(255 * fade)))
    # Mask: a pale oval with a pointed chin, turned toward the right.
    mw, mh = 12 * S, 16 * S
    m0 = (mc[0] + 3 * S, mc[1] + 1 * S)
    d.polygon([(m0[0] - mw, m0[1] - mh * 0.55), (m0[0] - mw * 0.6, m0[1] - mh), (m0[0] + mw * 0.7, m0[1] - mh * 0.95),
               (m0[0] + mw, m0[1] - mh * 0.3), (m0[0] + mw * 0.55, m0[1] + mh * 0.6), (m0[0], m0[1] + mh),
               (m0[0] - mw * 0.75, m0[1] + mh * 0.45)], fill=MASK + (int(255 * fade),))
    d.polygon([(m0[0] - mw, m0[1] - mh * 0.55), (m0[0] - mw * 0.75, m0[1] + mh * 0.45), (m0[0], m0[1] + mh),
               (m0[0] - mw * 0.2, m0[1] + mh * 0.2)], fill=MASK_SH + (int(255 * fade),))
    # Eye slits: slanted, glowing red.
    blink = kind == "idle" and i == n - 1
    for sx in (-1, 1):
        ex, ey = m0[0] + sx * mw * 0.42 + 2 * S, m0[1] - mh * 0.28
        dx, dy = 5.5 * S, (-2.2 if sx > 0 else 2.2) * S * -1
        thick = (1.0 if blink else 2.6) * S
        d.line([(ex - dx, ey + dy), (ex + dx, ey - dy)], fill=RED + (int(255 * fade),), width=int(thick))
        r = 9 * S
        g.ellipse([ex - r, ey - r, ex + r, ey + r], fill=RED + (int(150 * fade),))

    # Chest ember: a small crack of red light.
    ec = P(cx + 6, top + 66)
    pulse = 0.7 + 0.3 * math.sin(ph * 2)
    d.line([(ec[0] - 3 * S, ec[1] - 7 * S), (ec[0] + 2 * S, ec[1]), (ec[0] - 2 * S, ec[1] + 8 * S)], fill=EMBER + (int(230 * fade),), width=2 * S)
    r = 14 * S * pulse
    g.ellipse([ec[0] - r, ec[1] - r, ec[0] + r, ec[1] + r], fill=RED + (int(120 * fade),))

    # Arms: thin shadow limbs with three claws. (attack: the front arm slashes; cast: both arms raised)
    def arm(shoulder, angle, length, claw_open):
        sx_, sy_ = P(*shoulder)
        ex_ = sx_ + math.cos(angle) * length * 0.55 * S
        ey_ = sy_ + math.sin(angle) * length * 0.55 * S
        hx = ex_ + math.cos(angle + 0.35) * length * 0.45 * S
        hy = ey_ + math.sin(angle + 0.35) * length * 0.45 * S
        d.line([(sx_, sy_), (ex_, ey_), (hx, hy)], fill=INK + (int(255 * fade),), width=int(6 * S), joint="curve")
        for c in (-1, 0, 1):
            ca = angle + 0.35 + c * claw_open
            d.line([(hx, hy), (hx + math.cos(ca) * 13 * S, hy + math.sin(ca) * 13 * S)], fill=(20, 14, 30, int(255 * fade)), width=int(2.4 * S))
        return hx, hy

    fa = 1.2 + 0.12 * math.sin(ph)     # front arm hangs down-forward
    ba = 1.75 + 0.1 * math.sin(ph + 1)
    if kind == "run":
        fa, ba = 2.3, 2.5               # trailing behind
    if kind == "attack":
        k = i / max(n - 1, 1)
        fa = lerp(-1.9, 1.2, min(k * 1.6, 1.0))   # wind up high, slash down-forward
    if kind == "cast":
        k = math.sin(min(i / max(n - 2, 1), 1.0) * math.pi * 0.5)
        fa = lerp(1.2, -0.9, k)
        ba = lerp(1.75, -1.6, k)
    arm((cx - 22, top + 52), ba, 46, 0.32)
    hx, hy = arm((cx + 22, top + 50), fa, 50, 0.38 if kind != "attack" else 0.5)
    if kind == "attack" and 2 <= i <= 4:
        # the slash: a red crescent trailing the claws
        r = 44 * S
        cxs, cys = P(cx + 30, top + 62)
        g.arc([cxs - r, cys - r, cxs + r, cys + r], start=-80 + i * 25, end=40 + i * 25, fill=RED + (200,), width=int(5 * S))
    if kind == "cast" and i >= 2:
        r = (8 + i * 2) * S
        ox, oy = P(cx + 12, top - 4)
        g.ellipse([ox - r, oy - r, ox + r, oy + r], fill=RED + (170,))
        d.ellipse([ox - r * 0.45, oy - r * 0.45, ox + r * 0.45, oy + r * 0.45], fill=(30, 10, 30, 230))

    # Loose smoke specks drifting off the body.
    for k in range(10 if kind != "death" else 26):
        px_ = cx + rnd.uniform(-34, 34)
        py_ = lerp(base, top, rnd.random()) - (t * 30 if kind == "death" else (ph * 3) % 12)
        r = rnd.uniform(2.0, 5.5) * (1.6 if kind == "death" else 1.0) * S
        x0, y0 = P(px_, py_)
        sm.ellipse([x0 - r, y0 - r, x0 + r, y0 + r], fill=SMOKE + (int(rnd.uniform(60, 140) * (0.5 + fade)),))

    smoke = smoke.filter(ImageFilter.GaussianBlur(3 * S))
    glow = glow.filter(ImageFilter.GaussianBlur(5 * S))
    out = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
    out = Image.alpha_composite(out, smoke)
    soft = img.filter(ImageFilter.GaussianBlur(1.2 * S))      # soft, smoky edges
    out = Image.alpha_composite(out, soft)
    out = Image.alpha_composite(out, img)
    out = Image.alpha_composite(out, glow)
    if kind == "death":
        a = out.split()[3].point(lambda v: int(v * fade))
        out.putalpha(a)
    return out.resize((W, H), Image.LANCZOS)


def main():
    os.makedirs(os.path.join(OUT, "sprites"), exist_ok=True)
    cols = max(n for _, n in ROWS)
    sheet = Image.new("RGBA", (W * cols, H * len(ROWS)), (0, 0, 0, 0))
    for r, (kind, n) in enumerate(ROWS):
        for i in range(n):
            sheet.paste(frame(kind, i, n), (i * W, r * H))
    sheet.save(os.path.join(OUT, "sprites", "darkrai.png"), optimize=True)
    # Portrait: the head and shoulders of the idle pose on a dark violet card.
    f = frame("idle", 0, 8)
    crop = f.crop((22, 14, 22 + 120, 14 + 120)).resize((128, 128), Image.LANCZOS)
    card = Image.new("RGBA", (128, 128), (24, 16, 36, 255))
    dc = ImageDraw.Draw(card)
    for k in range(40):
        dc.ellipse([64 - 90 + k, 70 - 90 + k, 64 + 90 - k, 70 + 90 - k], fill=(24 + k, 16 + k // 3, 36 + k, 255))
    card = Image.alpha_composite(card, crop)
    card.save(os.path.join(OUT, "portrait.png"), optimize=True)
    print("wrote", os.path.join(OUT, "sprites", "darkrai.png"), "and portrait.png")


if __name__ == "__main__":
    main()
