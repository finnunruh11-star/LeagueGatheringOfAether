"""Review images for Link's renders (Pillow; never writes into characters/link/).

    python link_contact.py turnaround <render_dir> <out.png>       rest + stance rows, face close-ups
    python link_contact.py clip <render_dir> <clip> <out.png> [zoom] [rows]  rows = 8 directions (or e.g. 1,2), columns = frames
    python link_contact.py anim <render_dir> <clip> <out.gif> [zoom]  animated GIF, 8 directions side by side
    python link_contact.py compare <png_a> <png_b> <out.png>          two renders side by side (size check)

<render_dir> is the output of `link_render.py -- preview|clips`. Frames are composited over a
grass-like background so the toon colors and the ground shadow read like in game.
"""
import json
import os
import sys

from PIL import Image, ImageDraw

BG = (74, 98, 70, 255)
DIRS = 8


def _bbox(ims):
    box = None
    for im in ims:
        b = im.getchannel("A").point(lambda v: 255 if v > 6 else 0).getbbox()
        if b:
            box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
    return box


def _clip_info(render_dir, clip):
    path = os.path.join(render_dir, "manifest.json")
    if os.path.exists(path):
        with open(path) as fh:
            for c in json.load(fh)["clips"]:
                if c["name"] == clip or c["dir"] == clip:
                    return c
    return None


def turnaround(render_dir, out):
    rows = []
    for prefix in ("rest", "stance"):
        ims = [Image.open(os.path.join(render_dir, f"{prefix}{d}.png")).convert("RGBA") for d in range(DIRS)]
        rows.append(ims)
    box = _bbox([im for r in rows for im in r])
    pad = 6
    box = (box[0] - pad, box[1] - pad, box[2] + pad, box[3] + pad)
    w, h = box[2] - box[0], box[3] - box[1]
    zoom = 2
    sheet = Image.new("RGBA", (w * DIRS * zoom, (h * len(rows)) * zoom + 40), BG)
    dr = ImageDraw.Draw(sheet)
    for r, ims in enumerate(rows):
        for d, im in enumerate(ims):
            cell = Image.new("RGBA", (w, h), BG)
            cell.alpha_composite(im.crop(box))
            sheet.paste(cell.resize((w * zoom, h * zoom), Image.LANCZOS), (d * w * zoom, r * h * zoom))
    for d in range(DIRS):
        dr.text((d * w * zoom + 6, len(rows) * h * zoom + 8), f"dir {d}", fill=(255, 255, 255, 255))
    faces = [f for f in sorted(os.listdir(render_dir)) if f.startswith("face")]
    if faces:
        fims = [Image.open(os.path.join(render_dir, f)).convert("RGBA") for f in faces]
        fw = fims[0].width
        strip = Image.new("RGBA", (fw * len(fims), fims[0].height), BG)
        for i, im in enumerate(fims):
            strip.alpha_composite(im, (i * fw, 0))
        out2 = os.path.splitext(out)[0] + "_faces.png"
        strip.save(out2)
        print("->", out2)
    sheet.save(out)
    print("->", out)


def clip_sheet(render_dir, clip, out, zoom=1.0, rows=None):
    info = _clip_info(render_dir, clip)
    cdir = os.path.join(render_dir, info["dir"] if info else clip)
    n = info["frames"] if info else len([f for f in os.listdir(cdir) if f.startswith("0_")])
    dirs = rows if rows else list(range(DIRS))
    frames = [[Image.open(os.path.join(cdir, f"{d}_{f:02d}.png")).convert("RGBA") for f in range(n)] for d in dirs]
    box = _bbox([im for r in frames for im in r])
    box = (box[0] - 2, box[1] - 2, box[2] + 2, box[3] + 2)
    w, h = box[2] - box[0], box[3] - box[1]
    zw, zh = int(w * zoom), int(h * zoom)
    top = 18
    sheet = Image.new("RGBA", (zw * n, zh * len(dirs) + top), BG)
    dr = ImageDraw.Draw(sheet)
    hit = info.get("hit") if info else None
    land = info.get("land") if info else None
    for f in range(n):
        label = str(f) + (" HIT" if f == hit else "") + (" LAND" if f == land else "")
        dr.text((f * zw + 3, 3), label, fill=(255, 230, 120, 255) if f in (hit, land) else (255, 255, 255, 255))
    for d, row in enumerate(frames):
        for f, im in enumerate(row):
            cell = Image.new("RGBA", (w, h), BG)
            cell.alpha_composite(im.crop(box))
            if zoom != 1.0:
                cell = cell.resize((zw, zh), Image.LANCZOS)
            sheet.paste(cell, (f * zw, top + d * zh))
            if f == hit:
                dr.rectangle((f * zw, top + d * zh, f * zw + zw - 1, top + d * zh + zh - 1), outline=(255, 210, 80, 255))
    sheet.save(out)
    print("->", out, sheet.size)


def anim(render_dir, clip, out, zoom=1.0):
    info = _clip_info(render_dir, clip)
    cdir = os.path.join(render_dir, info["dir"] if info else clip)
    n = info["frames"] if info else len([f for f in os.listdir(cdir) if f.startswith("0_")])
    fps = info["fps"] if info else 12
    frames = [[Image.open(os.path.join(cdir, f"{d}_{f:02d}.png")).convert("RGBA") for f in range(n)] for d in range(DIRS)]
    box = _bbox([im for r in frames for im in r])
    w, h = box[2] - box[0], box[3] - box[1]
    zw, zh = int(w * zoom), int(h * zoom)
    out_frames = []
    for f in range(n):
        canvas = Image.new("RGBA", (zw * DIRS, zh), BG)
        for d in range(DIRS):
            cell = Image.new("RGBA", (w, h), BG)
            cell.alpha_composite(frames[d][f].crop(box))
            if zoom != 1.0:
                cell = cell.resize((zw, zh), Image.LANCZOS)
            canvas.paste(cell, (d * zw, 0))
        out_frames.append(canvas.convert("RGB"))
    out_frames[0].save(out, save_all=True, append_images=out_frames[1:], duration=int(1000 / fps), loop=0)
    print("->", out)


def compare(a, b, out):
    ims = [Image.open(p).convert("RGBA") for p in (a, b)]
    W = sum(im.width for im in ims)
    H = max(im.height for im in ims)
    sheet = Image.new("RGBA", (W, H), BG)
    x = 0
    for im in ims:
        sheet.alpha_composite(im, (x, 0))
        x += im.width
    sheet.save(out)
    print("->", out)


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "turnaround":
        turnaround(sys.argv[2], sys.argv[3])
    elif cmd == "clip":
        rows = [int(x) for x in sys.argv[6].split(",")] if len(sys.argv) > 6 else None
        clip_sheet(sys.argv[2], sys.argv[3], sys.argv[4], float(sys.argv[5]) if len(sys.argv) > 5 else 1.0, rows)
    elif cmd == "anim":
        anim(sys.argv[2], sys.argv[3], sys.argv[4], float(sys.argv[5]) if len(sys.argv) > 5 else 1.0)
    elif cmd == "compare":
        compare(sys.argv[2], sys.argv[3], sys.argv[4])
