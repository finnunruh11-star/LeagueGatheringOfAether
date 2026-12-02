"""Packs the frames rendered by null_blender.py for characters/null.

  python tools/null_sprites/pack.py [render dir]
      (needs Pillow; default: %TEMP%/null_render)

Full-resolution cells cropped to the smallest box symmetric around the cell center (the root stays centered),
high-quality WebP into characters/null/sprites/. Writes the "sprite" block into character.json and the portrait.
"""
import glob
import json
import os
import re
import sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
TMP = os.environ.get("TEMP", "/tmp")
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(TMP, "null_render")
CHAR = os.path.join(HERE, "..", "..", "characters", "null")
OUT = os.path.join(CHAR, "sprites")
DIRS = 8
CELL = 320
SCALE = 1.15
# anim: extra keys for character.json (fps, hit frame, loops).
ANIMS = {
    "idle": {"fps": 10}, "fidget": {"fps": 12}, "walk": {"fps": 14, "speed": 190}, "run": {"fps": 20, "speed": 360},
    "attack": {"fps": 20, "hit": 6}, "attack2": {"fps": 20, "hit": 6}, "cast_q": {"fps": 20, "hit": 17},
    "cast_w": {"fps": 18, "hit": 2}, "cast_e": {"fps": 18, "hit": 5}, "cast_r": {"fps": 24, "hit": 5},
    "hurt": {"fps": 26}, "stun": {"fps": 18, "loop_from": 5, "loop_fps": 9}, "recall": {"fps": 14, "loop_from": 5, "loop_fps": 7},
    "spawn": {"fps": 16}, "death": {"fps": 14},
}
LISTS = {"attack": ["attack", "attack2"]}      # clips that take turns


def pack(anim):
    rows = []
    for d in range(DIRS):
        fs = sorted(glob.glob(os.path.join(SRC, "base", anim, "d%d_f*.png" % d)))
        if not fs:
            return None
        rows.append([Image.open(f).convert("RGBA") for f in fs])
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
    sheet.save(path, "WEBP", quality=94, alpha_quality=100, method=4)
    print("%-18s %dx%d x %d   top %d   (%d KB)" % (anim, w, h, n, top, os.path.getsize(path) // 1024))
    spec = {"sheet": "sprites/%s.webp" % anim, "frame_width": w, "frame_height": h, "frames": n}
    spec.update(ANIMS[anim])
    return spec, top


def block_text(anims, top):
    out = ['  "sprite": {', '    "directions": 8,', '    "scale": %s,' % SCALE, '    "offset": [0, 30],',
           '    "top": %d,' % top, '    "filter": "linear",', '    "blend": 0.12,', '    "animations": {']
    out.append(",\n".join('      "%s": %s' % (k, json.dumps(v)) for k, v in anims.items()))
    out.append("    }")
    out.append("  },")
    return "\n".join(out)


def main():
    anims, top = {}, 0
    for a in ANIMS:
        r = pack(a)
        if r is None:
            continue
        spec, t = r
        anims[a] = spec
        if a == "idle":
            top = t
    for k, names in LISTS.items():
        if all(n in anims for n in names):
            lst = [anims.pop(n) for n in names]
            anims[k] = lst
    order = list(ANIMS.keys())
    anims = {k: anims[k] for k in order if k in anims}
    path = os.path.join(CHAR, "character.json")
    with open(path, encoding="utf-8") as f:
        text = f.read()
    block = block_text(anims, top)
    if '\n  "sprite": {' in text:
        text = re.sub(r'\n  "sprite": \{.*?\n  \},', lambda m: "\n" + block, text, count=1, flags=re.S)
    else:
        text = text.replace('  "gameplay_radius": 65,\n', '  "gameplay_radius": 65,\n' + block + "\n", 1)
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(text)
    json.loads(text)
    print("character.json sprite block updated")
    p = os.path.join(SRC, "base", "portrait.png")
    if os.path.exists(p):
        im = Image.open(p).convert("RGBA").resize((96, 96), Image.LANCZOS)
        bg = Image.new("RGBA", (96, 96))
        px = bg.load()
        for y in range(96):
            for x in range(96):
                d = min(1.0, (((x - 48) ** 2 + (y - 40) ** 2) ** 0.5) / 70.0)
                k = (1.0 - d) ** 1.6
                px[x, y] = (int(6 + 10 * k), int(14 + 90 * k), int(22 + 120 * k), 255)
        bg.alpha_composite(im)
        bg.save(os.path.join(CHAR, "portrait.png"), optimize=True)
        print("portrait.png")


if __name__ == "__main__":
    main()
