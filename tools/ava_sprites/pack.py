"""Packs the frames rendered by ava_blender.py into sprite sheets for characters/ava.

  python tools/ava_sprites/pack.py [render dir]      (needs Pillow; default render dir: %TEMP%/ava_render)

Each animation: 8 rows (directions) x N frames at the full render resolution (no downscale, so the sprite
stays sharp at its in-game size), cropped to the smallest box symmetric around the cell center (the
character's root stays at the center, like Sir Bonk's build_sir_bonk.py). High-quality WebP into
characters/ava/sprites/. The new frame sizes are written into characters/ava/character.json; it also
prints the head height ("top").
"""
import glob
import os
import re
import sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.environ.get("TEMP", "/tmp"), "ava_render")
OUT = os.path.join(HERE, "..", "..", "characters", "ava", "sprites")
JSON = os.path.join(HERE, "..", "..", "characters", "ava", "character.json")
DIRS = 8
CELL = 256
SIZES = {}


def update_json():
    with open(JSON, encoding="utf-8") as f:
        text = f.read()
    for name, (w, h) in SIZES.items():
        pat = r'("sheet": "sprites/%s\.webp", "frame_width": )\d+(, "frame_height": )\d+' % re.escape(name)
        text = re.sub(pat, lambda m: "%s%d%s%d" % (m.group(1), w, m.group(2), h), text)
    with open(JSON, "w", encoding="utf-8", newline="") as f:
        f.write(text)


def load(what, anim):
    rows = []
    for d in range(DIRS):
        fs = sorted(glob.glob(os.path.join(SRC, what, anim, "d%d_f*.png" % d)))
        if not fs:
            return None
        rows.append([Image.open(f).convert("RGBA").resize((CELL, CELL), Image.LANCZOS) for f in fs])
    return rows


def pack(what, anim, out_name):
    rows = load(what, anim)
    if rows is None:
        print("missing", what, anim)
        return None
    c = CELL // 2
    hx = hy = 1
    for row in rows:
        for im in row:
            b = im.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
            if b:
                hx = max(hx, c - b[0], b[2] - c)
                hy = max(hy, c - b[1], b[3] - c)
    w, h = hx * 2, hy * 2
    n = len(rows[0])
    sheet = Image.new("RGBA", (w * n, h * DIRS), (0, 0, 0, 0))
    top = 0
    for r, row in enumerate(rows):
        for i, im in enumerate(row):
            sheet.paste(im.crop((c - hx, c - hy, c + hx, c + hy)), (i * w, r * h))
    # Head height: highest opaque pixel of the first idle frame facing down, from the cell center.
    b = rows[2][0].getchannel("A").point(lambda a: 255 if a > 100 else 0).getbbox()
    if b:
        top = c - b[1]
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, out_name + ".webp")
    sheet.save(path, "WEBP", quality=94, alpha_quality=100, method=4)
    SIZES[out_name] = (w, h)
    print('%-14s "frame_width": %d, "frame_height": %d, "frames": %d   top %d   (%d KB)' % (out_name, w, h, n, top, os.path.getsize(path) // 1024))
    return w, h, n, top


def main():
    ava = ["idle", "fidget", "walk", "run", "attack", "attack2", "cast_q", "cast_w", "guard", "guard_walk", "cast_e", "cast_r",
           "hurt", "stun", "recall", "spawn", "death", "w_idle", "w_run", "w_attack", "w_cast_w"]
    for a in ava:
        pack("ava", a, a)
    for a in ("fly", "perch"):
        pack("jurgen", a, "jurgen_" + a)
    for a in ("fly", "cling"):
        pack("scarab", a, "scarab_" + a)
    update_json()
    p = os.path.join(SRC, "ava", "portrait.png")
    if os.path.exists(p):
        im = Image.open(p).convert("RGBA").resize((96, 96), Image.LANCZOS)
        bg = Image.new("RGBA", (96, 96))
        px = bg.load()
        for y in range(96):
            for x in range(96):
                d = min(1.0, (((x - 48) ** 2 + (y - 40) ** 2) ** 0.5) / 70.0)
                k = (1.0 - d) ** 1.6
                px[x, y] = (int(18 + 70 * k), int(10 + 30 * k), int(26 + 110 * k), 255)
        bg.alpha_composite(im)
        bg.save(os.path.join(OUT, "..", "portrait.png"), optimize=True)
        print("portrait.png")


if __name__ == "__main__":
    main()
