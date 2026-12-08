"""Packs the frames rendered by sion_blender.py into Sion's sprite sheets and writes his sprite block.

  python tools/sion_sprites/pack.py [render dir]      (needs Pillow; default render dir: %TEMP%/sion_render)

Each sheet (clips.py) becomes characters/sion/sprites/<clip>.webp: one row per direction, cropped to the smallest
box that holds every frame, with the feet (the middle of the rendered frame) as the clip's "anchor".
characters/sion/sprite.json gets the whole
sprite block: frame sizes and speeds from the render, timing marks from clips.py, and the forms SionKit switches to
(see SionKit.sprite_form): "charge" while Unstoppable Onslaught runs, "zombie" while Glory in Death holds him up.
"""
import glob
import json
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from clips import CLIPS, clip  # noqa: E402

SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.environ.get("TEMP", "/tmp"), "sion_render")
CHAR = os.path.join(HERE, "..", "..", "characters", "sion")
DIRS = 8
MAX_BYTES = 7_800_000   # a character's files may be 8 MB at most
HAZE = 16               # the shadow catcher leaves a faint veil over the whole frame; less alpha than this is cleared
WEBP_MAX = 16383        # the widest and tallest a WebP image can be

# The sprite block: which sheet each of the game's animations plays.
ANIMATIONS = {
    "idle": "idle", "fidget": "fidget", "walk": "walk", "run": "run",
    "attack": ["attack", "attack2", "attack3"],
    "cast_q": "cast_q", "cast_q_recast": "cast_q_recast", "cast_w": "cast_w", "cast_e": "cast_e",
    "cast_r_recast": "cast_r_recast", "stun": "stun", "channel": "channel", "recall": "recall", "death": "death",
}
FORMS = {
    "charge": {"idle": "charge", "walk": "charge", "run": "charge"},
    "zombie": {
        "idle": "zombie_idle", "walk": "zombie_run", "run": "zombie_run",
        "attack": ["zombie_attack", "zombie_attack2"],
        "cast": "zombie_dash", "cast_q": "zombie_dash", "cast_w": "zombie_dash", "cast_e": "zombie_dash",
        "cast_r": "zombie_dash", "stun": "zombie_idle", "death": "zombie_death",
    },
}
SPRITE = {"directions": 8, "offset": [0, 34], "filter": "linear", "blend": 0.12}
HEIGHT = 180            # his head above his feet on screen, in world units (G. stands 154 tall, Clorinde 125)

SHEETS = {}   # sheet -> its clip entry for the sprite block


def clean(im):
    a = im.getchannel("A").point(lambda v: 0 if v < HAZE else v)
    im.putalpha(a)
    return im


def save(sheet, path):
    for q in (94, 90, 85, 80, 74):
        sheet.save(path, "WEBP", quality=q, alpha_quality=100, method=6)
        if os.path.getsize(path) <= MAX_BYTES:
            return q
    raise SystemExit("%s is still over %d bytes" % (path, MAX_BYTES))


def pack(name):
    d_in = os.path.join(SRC, "sion", name)
    meta_path = os.path.join(d_in, "clip.json")
    if not os.path.exists(meta_path):
        print("missing", name)
        return False
    with open(meta_path, encoding="utf-8") as f:
        meta = json.load(f)
    rows = []
    for d in range(DIRS):
        fs = sorted(glob.glob(os.path.join(d_in, "d%d_f*.png" % d)))
        if len(fs) != meta["frames"]:
            print("incomplete", name, "direction", d)
            return False
        rows.append([clean(Image.open(f).convert("RGBA")) for f in fs])
    cell = rows[0][0].width
    c = cell // 2
    box = None
    clipped = False
    for row in rows:
        for im in row:
            a = im.getchannel("A")
            b = a.getbbox()
            if b:
                box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
            s = a.point(lambda v: 255 if v > 100 else 0).getbbox()
            clipped = clipped or (s is not None and (s[0] <= 1 or s[1] <= 1 or s[2] >= cell - 1 or s[3] >= cell - 1))
    x0, y0, x1, y1 = box or (c - 1, c - 1, c + 1, c + 1)
    w, h, n = x1 - x0, y1 - y0, len(rows[0])
    if w * n > WEBP_MAX or h * DIRS > WEBP_MAX:
        raise SystemExit("%s: a %d x %d sheet is too big for WebP; render fewer frames" % (name, w * n, h * DIRS))
    sheet = Image.new("RGBA", (w * n, h * DIRS), (0, 0, 0, 0))
    for r, row in enumerate(rows):
        for i, im in enumerate(row):
            sheet.paste(im.crop((x0, y0, x1, y1)), (i * w, r * h))
    os.makedirs(os.path.join(CHAR, "sprites"), exist_ok=True)
    path = os.path.join(CHAR, "sprites", name + ".webp")
    q = save(sheet, path)
    # The feet (the middle of the rendered frame) in the cropped frame.
    entry = {"sheet": "sprites/%s.webp" % name, "frame_width": w, "frame_height": h, "frames": n, "fps": meta["fps"],
             "anchor": [c - x0, c - y0]}
    entry.update(clip(name)["play"])
    SHEETS[name] = entry
    if name == "idle":
        # The top of his head facing the camera, above the feet (health bar and body box).
        b = rows[2][0].getchannel("A").point(lambda v: 255 if v > 100 else 0).getbbox()
        SPRITE["top"] = c - b[1] if b else c - y0
        SPRITE["scale"] = round(HEIGHT / SPRITE["top"], 3)
    print("%-15s %4d x %-4d x %2d frames  %5.2f fps  q%d  %5d KB%s" % (name, w, h, n, meta["fps"], q,
          os.path.getsize(path) // 1024, "   CLIPPED at the frame edge" if clipped else ""))
    return True


def block(spec):
    out = {}
    for anim, sheets in spec.items():
        if isinstance(sheets, list):
            out[anim] = [SHEETS[s] for s in sheets]
        else:
            out[anim] = SHEETS[sheets]
    return out


def main():
    missing = [name for name in CLIPS if not pack(name)]
    if missing:
        raise SystemExit("not rendered: " + ", ".join(missing))
    sprite = dict(SPRITE)
    sprite["animations"] = block(ANIMATIONS)
    sprite["forms"] = {f: block(spec) for f, spec in FORMS.items()}
    with open(os.path.join(CHAR, "sprite.json"), "w", encoding="utf-8", newline="\n") as f:
        json.dump(sprite, f, indent=1)
        f.write("\n")
    print("sprite.json written (top %d, scale %.3f)" % (sprite["top"], sprite["scale"]))


if __name__ == "__main__":
    main()
