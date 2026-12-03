"""Packs the frames rendered by shadow_blender.py (and wolf_blender.py) for characters/shadowsniper.

  python tools/shadow_sprites/pack.py [render dir] [fx render dir] [sheet names...]
      (needs Pillow; defaults: %TEMP%/shadow_render and %TEMP%/shadow_fxr)

Preserves existing character.json geometry and timing. Crops original renders
around their center (including expanded flip/sword canvases) and downsamples each cell independently into quality-80
WebP with 32 alpha levels. Named clip aliases share one packed sheet. An optional sheet-name filter skips the
portrait and ghost-wolf strips; otherwise those are packed when present.
"""
import glob
import json
import os
import sys
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
TMP = os.environ.get("TEMP", "/tmp")
SRC = sys.argv[1] if len(sys.argv) > 1 else os.path.join(TMP, "shadow_render")
FXSRC = sys.argv[2] if len(sys.argv) > 2 else os.path.join(TMP, "shadow_fxr")
ONLY = set(sys.argv[3:])
CHAR = os.path.join(HERE, "..", "..", "characters", "shadowsniper")
OUT = os.path.join(CHAR, "sprites")
DIRS = 8
CELL = 320


def pack(anim, spec):
    rows = []
    for d in range(DIRS):
        fs = sorted(glob.glob(os.path.join(SRC, "base", anim, "d%d_f*.png" % d)))
        if not fs:
            raise ValueError(f"{anim}: missing direction {d}")
        if len(fs) != spec["frames"]:
            raise ValueError(f"{anim}: expected {spec['frames']} frames, found {len(fs)}")
        rows.append([Image.open(f).convert("RGBA") for f in fs])
    w, h, n = spec["frame_width"], spec["frame_height"], spec["frames"]
    source_size = (max(CELL, w * 2), max(CELL, h * 2))
    # Metadata describes half-resolution cells; crop before resizing to preserve world scale.
    hx, hy = w, h
    sheet = Image.new("RGBA", (w * n, h * DIRS), (0, 0, 0, 0))
    for r, row in enumerate(rows):
        for i, im in enumerate(row):
            if im.size != source_size:
                raise ValueError(f"{anim}: expected {source_size} original render, found {im.size}")
            cx, cy = im.width // 2, im.height // 2
            frame = im.crop((cx - hx, cy - hy, cx + hx, cy + hy)).resize((w, h), Image.Resampling.LANCZOS)
            sheet.paste(frame, (i * w, r * h))
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, anim + ".webp")
    sheet.putalpha(sheet.getchannel("A").point([round(round(i * 31 / 255) * 255 / 31) for i in range(256)]))
    sheet.save(path, "WEBP", quality=80, method=5)
    print("%-18s %dx%d x %d (%d KB)" % (anim, w, h, n, os.path.getsize(path) // 1024))


def pack_strip(name):
    fs = sorted(glob.glob(os.path.join(FXSRC, name, "f*.png")))
    if not fs:
        return
    ims = [Image.open(f).convert("RGBA") for f in fs]
    box = None
    for im in ims:
        b = im.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
        if b:
            box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
    w, h = box[2] - box[0], box[3] - box[1]
    sheet = Image.new("RGBA", (w * len(ims), h))
    for i, im in enumerate(ims):
        sheet.paste(im.crop(box), (i * w, 0))
    os.makedirs(os.path.join(CHAR, "fx"), exist_ok=True)
    path = os.path.join(CHAR, "fx", name + ".webp")
    sheet.save(path, "WEBP", quality=92, alpha_quality=100, method=4)
    print("%-18s %dx%d x %d   (%d KB)" % ("fx/" + name, w, h, len(ims), os.path.getsize(path) // 1024))


def main():
    path = os.path.join(CHAR, "character.json")
    with open(path, encoding="utf-8") as source:
        sprite = json.load(source)["sprite"]
    jobs = {}
    for clips in sprite["animations"].values():
        for clip in clips if isinstance(clips, list) else [clips]:
            name = os.path.splitext(os.path.basename(clip["sheet"]))[0]
            count = clip.get("start", 0) + clip["frames"]
            if name not in jobs:
                jobs[name] = dict(clip, frames=count)
            else:
                if any(jobs[name][key] != clip[key] for key in ("frame_width", "frame_height")):
                    raise ValueError(f"{name}: clip aliases must share frame geometry")
                jobs[name]["frames"] = max(jobs[name]["frames"], count)
    if ONLY - jobs.keys():
        raise ValueError(f"Unknown sheets: {sorted(ONLY - jobs.keys())}")
    for name, spec in jobs.items():
        if not ONLY or name in ONLY:
            pack(name, spec)
    p = os.path.join(SRC, "base", "portrait.png")
    if not ONLY and os.path.exists(p):
        im = Image.open(p).convert("RGBA").resize((96, 96), Image.LANCZOS)
        bg = Image.new("RGBA", (96, 96))
        px = bg.load()
        for y in range(96):
            for x in range(96):
                d = min(1.0, (((x - 48) ** 2 + (y - 40) ** 2) ** 0.5) / 70.0)
                k = (1.0 - d) ** 1.6
                px[x, y] = (int(14 + 150 * k), int(4 + 6 * k), int(8 + 18 * k), 255)
        bg.alpha_composite(im)
        bg.save(os.path.join(CHAR, "portrait.png"), optimize=True)
        print("portrait.png")
    if not ONLY:
        for name in ("wolf_howl", "wolf_run"):
            pack_strip(name)


if __name__ == "__main__":
    main()
