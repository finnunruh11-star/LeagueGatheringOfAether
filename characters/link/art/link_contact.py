"""Review images for Link's renders (Pillow; never writes into characters/link/).

    python link_contact.py turnaround <render_dir> <out.png>       rest + stance rows, face close-ups
    python link_contact.py clip <render_dir> <clip> <out.png> [zoom] [rows]  rows = 8 directions (or e.g. 1,2), columns = frames
    python link_contact.py anim <render_dir> <clip> <out.gif> [zoom] [rows]  animated GIF, the directions side by side
    python link_contact.py compare <png_a> <png_b> <out.png>          two renders side by side (size check)
    python link_contact.py sockets <sprite.json> <sockets.json> <clip> <out.png> [rows 0,2,4,6] [frames a-b|auto] [zoom]
                                    socket dots + blade path over the packed sheet's cells (validates sockets.json)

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


def _marks(info):
    """{frame: label} for the clip's marks (hit, strike, land) and the trail range."""
    info = info or {}
    ex = info.get("extra") or {}
    lab = {}
    for k, f in (("strike", ex.get("strike")), ("hit", info.get("hit")), ("land", info.get("land"))):
        if f is not None:
            lab[f] = (lab.get(f, "") + " " + k.upper()).strip()
    return lab, ex.get("trail")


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
    marks, trail = _marks(info)
    hit = info.get("hit") if info else None
    for f in range(n):
        dr.text((f * zw + 3, 3), f"{f} {marks.get(f, '')}", fill=(255, 230, 120, 255) if f in marks else (255, 255, 255, 255))
        if trail and trail["from"] <= f <= trail["to"]:
            dr.line((f * zw, top - 2, f * zw + zw - 1, top - 2), fill=(255, 90, 90, 255), width=2)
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


def anim(render_dir, clip, out, zoom=1.0, rows=None):
    info = _clip_info(render_dir, clip)
    cdir = os.path.join(render_dir, info["dir"] if info else clip)
    n = info["frames"] if info else len([f for f in os.listdir(cdir) if f.startswith("0_")])
    fps = info["fps"] if info else 12
    dirs = rows if rows else list(range(DIRS))
    frames = [[Image.open(os.path.join(cdir, f"{d}_{f:02d}.png")).convert("RGBA") for f in range(n)] for d in dirs]
    box = _bbox([im for r in frames for im in r])
    w, h = box[2] - box[0], box[3] - box[1]
    zw, zh = int(w * zoom), int(h * zoom)
    out_frames = []
    for f in range(n):
        canvas = Image.new("RGBA", (zw * len(dirs), zh), BG)
        for i in range(len(dirs)):
            cell = Image.new("RGBA", (w, h), BG)
            cell.alpha_composite(frames[i][f].crop(box))
            if zoom != 1.0:
                cell = cell.resize((zw, zh), Image.LANCZOS)
            canvas.paste(cell, (i * zw, 0))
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


SOCKET_COLORS = {"sword_tip": (255, 40, 40), "sword_base": (255, 165, 0), "hand_sword": (255, 255, 0), "hand_item": (0, 255, 255),
                 "item_tip": (255, 0, 255), "shield": (40, 90, 255), "bow": (255, 255, 255), "head": (255, 150, 210), "chest": (110, 255, 110)}


def sockets_overlay(sprite_json, sockets_json, clip, out, rows=(0, 2, 4, 6), frames=None, zoom=2.0):
    """Validation: the socket points (dots) and the blade path (red tip / orange base polylines over the
    blade range) drawn over the packed sheet's cells, around the anchor. The white cross is the unit
    position (0, -49), the black one the anchor (feet)."""
    with open(sprite_json) as fh:
        spr = json.load(fh)
    with open(sockets_json) as fh:
        sk = json.load(fh)
    base, _, var = clip.partition("#")
    a = spr["animations"][base]
    a = a[int(var)] if var else (a[0] if isinstance(a, list) else a)
    s = sk["clips"][clip]
    names = sk["names"]
    N = len(names)
    sheet = Image.open(os.path.join(os.path.dirname(sprite_json), a["sheet"])).convert("RGBA")
    w, h, n = a["frame_width"], a["frame_height"], a["frames"]
    ax, ay = a["anchor"]
    bl = s.get("blade")
    if frames is None:
        frames = list(range(bl["from"], bl["to"] + 1)) if bl else list(range(n))
    if a.get("hit") is not None and a["hit"] not in frames:
        frames = sorted(frames + [a["hit"]])
    zw, zh = int(w * zoom), int(h * zoom)
    top = 18
    img = Image.new("RGBA", (zw * len(frames), zh * len(rows) + top + 16), BG)
    dr = ImageDraw.Draw(img)
    marks = {k: a[k] for k in ("hit", "strike", "land") if a.get(k) is not None}
    for i, f in enumerate(frames):
        lab = f"{f}" + "".join(f" {k.upper()}" for k, v in marks.items() if v == f)
        dr.text((i * zw + 3, 3), lab, fill=(255, 230, 120, 255) if f in marks.values() else (255, 255, 255, 255))
    x = 4
    for nm in names:
        dr.text((x, zh * len(rows) + top + 2), nm, fill=SOCKET_COLORS[nm] + (255,))
        x += 8 + 6 * len(nm)

    def P(cx, cy, px, py):
        return cx + (ax + px) * zoom, cy + (ay + py) * zoom
    for r, d in enumerate(rows):
        dd = s["d"][d]
        for i, f in enumerate(frames):
            cx, cy = i * zw, top + r * zh
            cell = Image.new("RGBA", (w, h), BG)
            cell.alpha_composite(sheet.crop((f * w, d * h, f * w + w, d * h + h)))
            img.paste(cell.resize((zw, zh), Image.LANCZOS), (cx, cy))
            dr.rectangle((cx, cy, cx + zw - 1, cy + zh - 1), outline=(40, 60, 40, 255))
            if bl:
                bd = bl["d"][d]
                k = len(bd) // 6
                tip = [P(cx, cy, bd[j * 6], bd[j * 6 + 1]) for j in range(k)]
                bas = [P(cx, cy, bd[j * 6 + 3], bd[j * 6 + 4]) for j in range(k)]
                dr.line(bas, fill=(255, 165, 0, 255), width=1)
                dr.line(tip, fill=(255, 40, 40, 255), width=1)
            for (px, py), col in (((0, -49), (255, 255, 255)), ((0, 0), (0, 0, 0))):
                q = P(cx, cy, px, py)
                dr.line((q[0] - 4, q[1], q[0] + 4, q[1]), fill=col + (255,))
                dr.line((q[0], q[1] - 4, q[0], q[1] + 4), fill=col + (255,))
            o = f * N * 3
            pts = {nm: P(cx, cy, dd[o + j * 3], dd[o + j * 3 + 1]) for j, nm in enumerate(names)}
            for nm in names:
                q = pts[nm]
                rr = 3 if nm in ("sword_tip", "item_tip", "bow") else 2.5
                dr.ellipse((q[0] - rr, q[1] - rr, q[0] + rr, q[1] + rr), fill=SOCKET_COLORS[nm] + (255,), outline=(0, 0, 0, 255))
        dr.text((3, top + r * zh + zh - 14), f"dir {d}", fill=(255, 255, 255, 255))
    img.save(out)
    print("->", out, img.size)


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "turnaround":
        turnaround(sys.argv[2], sys.argv[3])
    elif cmd == "clip":
        rows = [int(x) for x in sys.argv[6].split(",")] if len(sys.argv) > 6 else None
        clip_sheet(sys.argv[2], sys.argv[3], sys.argv[4], float(sys.argv[5]) if len(sys.argv) > 5 else 1.0, rows)
    elif cmd == "anim":
        rows = [int(x) for x in sys.argv[6].split(",")] if len(sys.argv) > 6 else None
        anim(sys.argv[2], sys.argv[3], sys.argv[4], float(sys.argv[5]) if len(sys.argv) > 5 else 1.0, rows)
    elif cmd == "compare":
        compare(sys.argv[2], sys.argv[3], sys.argv[4])
    elif cmd == "sockets":
        # sockets <sprite.json> <sockets.json> <clip> <out.png> [rows 0,2,4,6] [frames a-b|all] [zoom]
        rows = [int(x) for x in sys.argv[6].split(",")] if len(sys.argv) > 6 else (0, 2, 4, 6)
        fr = None
        if len(sys.argv) > 7 and sys.argv[7] != "auto":
            lo, _, hi = sys.argv[7].partition("-")
            fr = list(range(int(lo), int(hi or lo) + 1))
        sockets_overlay(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5], rows, fr, float(sys.argv[8]) if len(sys.argv) > 8 else 2.0)
