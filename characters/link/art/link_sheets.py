"""Packs Link's rendered frames into sprite sheets and writes characters/link/sprite.json.

    python link_sheets.py <render_dir> <character_dir>

<render_dir> is what `blender -b --factory-startup -P link_render.py -- clips <render_dir> all` produced
(one folder of <direction>_<frame>.png per clip plus manifest.json). Each clip becomes one WebP
sheet in <character_dir>/sprites/ (columns = frames, rows = the 8 directions), cropped to the
clip's union alpha box + 2 px, with "anchor" = where his feet are in the frame - exactly like
characters/clorinde/art/clorinde_sheets.py. The whole sprite block is written to
<character_dir>/sprite.json (character.json says "sprite": "sprite.json"). Variants "name#n"
become a list under "name", in order. Sheets of clips that no longer exist are removed. Needs Pillow.
"""
import json
import os
import sys

from PIL import Image

SCALE = 1.0             # in-game scale (the frames are rendered at the size they are shown)
GROUND = 49             # the engine's ground point is 0.75 x the champion radius (65) below the unit's origin
DIRS = 8
PAD = 2
SHEET_LIMIT = 4 * 1024 * 1024


def sheet_file(name):
    return name.replace("@", "_").replace("#", "_") + ".webp"


def pack_clip(render_dir, c, out_dir, ax, ay, px_per_m):
    src = os.path.join(render_dir, c["dir"])
    n = c["frames"]
    frames = [[Image.open(os.path.join(src, f"{d}_{f:02d}.png")).convert("RGBA") for f in range(n)] for d in range(DIRS)]
    box = None
    for row in frames:
        for im in row:
            b = im.getchannel("A").point(lambda v: 255 if v > 6 else 0).getbbox()
            if b:
                box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
    x0, y0 = max(box[0] - PAD, 0), max(box[1] - PAD, 0)
    x1, y1 = min(box[2] + PAD, frames[0][0].width), min(box[3] + PAD, frames[0][0].height)
    w, h = x1 - x0, y1 - y0
    sheet = Image.new("RGBA", (w * n, h * DIRS), (0, 0, 0, 0))
    for d, row in enumerate(frames):
        for f, im in enumerate(row):
            sheet.paste(im.crop((x0, y0, x1, y1)), (f * w, d * h))
    file = sheet_file(c["name"])
    path = os.path.join(out_dir, file)
    sheet.save(path, "WEBP", quality=78, alpha_quality=65, method=6)
    a = {"sheet": "sprites/" + file, "frame_width": w, "frame_height": h, "frames": n, "fps": c["fps"],
         "anchor": [round(ax - x0, 1), round(ay - y0, 1)]}
    if c.get("hit") is not None:
        a["hit"] = c["hit"]
    if c.get("land") is not None:
        a["land"] = c["land"]
    if c.get("stride"):
        a["speed"] = round(c["stride"] * px_per_m * SCALE * c["fps"] / n)
    a.update(c.get("extra") or {})
    top = ay - min(im.getbbox()[1] for row in frames for im in row if im.getbbox())
    return a, path, top


def write_json(path, spec):
    """One line per animation (like the sprite block in Clorinde's character.json)."""
    head = {k: v for k, v in spec.items() if k != "animations"}
    lines = ["{" + json.dumps(head)[1:-1] + ",", ' "animations": {']
    items = list(spec["animations"].items())
    for i, (name, a) in enumerate(items):
        end = "," if i < len(items) - 1 else ""
        if isinstance(a, list):
            lines.append(f'  "{name}": [')
            for j, v in enumerate(a):
                lines.append("   " + json.dumps(v) + ("," if j < len(a) - 1 else ""))
            lines.append("  ]" + end)
        else:
            lines.append(f'  "{name}": ' + json.dumps(a) + end)
    lines += [" }", "}"]
    text = "\n".join(lines) + "\n"
    json.loads(text)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)


def main(render_dir, char_dir):
    with open(os.path.join(render_dir, "manifest.json")) as fh:
        man = json.load(fh)
    ax, ay = man["anchor"]
    out_dir = os.path.join(char_dir, "sprites")
    os.makedirs(out_dir, exist_ok=True)
    anims = {}
    top = 0
    used = set()
    total = 0
    for c in man["clips"]:
        a, path, ctop = pack_clip(render_dir, c, out_dir, ax, ay, man["px_per_m"])
        used.add(os.path.basename(path))
        size = os.path.getsize(path)
        total += size
        name = c["name"]
        base = name.split("#")[0]
        if "#" in name:
            if not isinstance(anims.get(base), list):
                anims[base] = [anims[base]] if base in anims else []
            anims[base].append(a)
        else:
            if isinstance(anims.get(base), list):
                anims[base].insert(0, a)
            else:
                anims[name] = a
        if name == "idle":
            top = round(ctop)
        warn = "  <-- OVER 4 MB" if size > SHEET_LIMIT else ""
        print(f"{name}: {a['frame_width']}x{a['frame_height']} x {a['frames']} frames -> {os.path.basename(path)} ({size // 1024} KB){warn}")
    for f in os.listdir(out_dir):
        if f.endswith(".webp") and f not in used:
            os.remove(os.path.join(out_dir, f))
            print("removed stale", f)
    spec = {"directions": DIRS, "scale": SCALE, "offset": [0, GROUND], "top": top, "blend": 0.1, "filter": "linear", "shadow": False,
            "animations": anims}
    write_json(os.path.join(char_dir, "sprite.json"), spec)
    print(f"sprite.json: {len(anims)} animations, top {top}, sheets {total / 1024 / 1024:.2f} MB")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
