"""Packs the frames rendered by g_blender.py into sprite sheets for characters/g.

  python tools/g_sprites/pack.py [render dir]      (needs Pillow; default render dir: %TEMP%/g_render)

Full-resolution renders (no downscale, so the sprite stays sharp at its in-game size), cropped to the
smallest box symmetric around the cell center (the root stays centered), high-quality WebP into
characters/g/sprites/. The new frame sizes are written into characters/g/character.json.
"""
import glob
import os
import re
import sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.environ.get("TEMP", "/tmp"), "g_render")
OUT = os.path.join(HERE, "..", "..", "characters", "g", "sprites")
JSON = os.path.join(HERE, "..", "..", "characters", "g", "character.json")
DIRS = 8
CELL = 320
ANIMS = ["idle", "fidget", "walk", "run", "attack", "attack2", "cast_q", "cast_q_emp", "cast_e",
         "cast_e_emp", "cast_r", "cast_r_emp", "spin", "spin_emp", "hurt", "stun", "recall", "spawn", "death"]
SIZES = {}


def save_sheet(sheet, path):
    sheet.save(path, "WEBP", quality=94, alpha_quality=100, method=4)


def update_json():
    with open(JSON, encoding="utf-8") as f:
        text = f.read()
    for name, (w, h) in SIZES.items():
        pat = r'("sheet": "sprites/%s\.webp", "frame_width": )\d+(, "frame_height": )\d+' % re.escape(name)
        text = re.sub(pat, lambda m: "%s%d%s%d" % (m.group(1), w, m.group(2), h), text)
    with open(JSON, "w", encoding="utf-8", newline="") as f:
        f.write(text)


def pack(anim):
    rows = []
    for d in range(DIRS):
        fs = sorted(glob.glob(os.path.join(SRC, "g", anim, "d%d_f*.png" % d)))
        if not fs:
            print("missing", anim)
            return
        rows.append([Image.open(f).convert("RGBA").resize((CELL, CELL), Image.LANCZOS) for f in fs])
    c = CELL // 2
    hx = hy = 1
    for row in rows:
        for im in row:
            b = im.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
            if b:
                hx = max(hx, c - b[0], b[2] - c)
                hy = max(hy, c - b[1], b[3] - c)
    w, h, n = hx * 2, hy * 2, len(rows[0])
    sheet = Image.new("RGBA", (w * n, h * DIRS), (0, 0, 0, 0))
    for r, row in enumerate(rows):
        for i, im in enumerate(row):
            sheet.paste(im.crop((c - hx, c - hy, c + hx, c + hy)), (i * w, r * h))
    b = rows[2][0].getchannel("A").point(lambda a: 255 if a > 100 else 0).getbbox()
    top = c - b[1] if b else 0
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, anim + ".webp")
    save_sheet(sheet, path)
    SIZES[anim] = (w, h)
    print('%-12s "frame_width": %d, "frame_height": %d, "frames": %d   top %d   (%d KB)' % (anim, w, h, n, top, os.path.getsize(path) // 1024))


def main():
    for a in ANIMS:
        pack(a)
    update_json()
    p = os.path.join(SRC, "g", "portrait.png")
    if os.path.exists(p):
        im = Image.open(p).convert("RGBA").resize((96, 96), Image.LANCZOS)
        bg = Image.new("RGBA", (96, 96))
        px = bg.load()
        for y in range(96):
            for x in range(96):
                d = min(1.0, (((x - 48) ** 2 + (y - 40) ** 2) ** 0.5) / 70.0)
                k = (1.0 - d) ** 1.6
                px[x, y] = (int(24 + 120 * k), int(10 + 20 * k), int(10 + 14 * k), 255)
        bg.alpha_composite(im)
        bg.save(os.path.join(OUT, "..", "portrait.png"), optimize=True)
        print("portrait.png")


if __name__ == "__main__":
    main()
