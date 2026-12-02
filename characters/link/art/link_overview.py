"""Overview of many clips in one review image: one row per clip (one direction), frames left to right.

    python link_overview.py <render_dir> <out.png> <dir> <clip,clip,...> [zoom]

Hit frames get a yellow frame, land frames a cyan one. Never writes into characters/link/.
"""
import json
import os
import sys

from PIL import Image, ImageDraw

BG = (74, 98, 70, 255)


def main(render_dir, out, d, names, zoom=1.0):
    with open(os.path.join(render_dir, "manifest.json")) as fh:
        man = {c["name"]: c for c in json.load(fh)["clips"]}
    rows = []
    for n in names:
        c = man.get(n)
        if not c:
            print("missing", n)
            continue
        ims = [Image.open(os.path.join(render_dir, c["dir"], f"{d}_{f:02d}.png")).convert("RGBA") for f in range(c["frames"])]
        box = None
        for im in ims:
            b = im.getchannel("A").point(lambda v: 255 if v > 6 else 0).getbbox()
            if b:
                box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
        rows.append((c, ims, box))
    y0 = min(r[2][1] for r in rows) - 2
    y1 = max(r[2][3] for r in rows) + 2
    cw = max(r[2][2] - r[2][0] for r in rows) + 4
    h = y1 - y0
    zw, zh = int(cw * zoom), int(h * zoom)
    label = 110
    ncol = max(len(r[1]) for r in rows)
    sheet = Image.new("RGBA", (label + zw * ncol, zh * len(rows)), BG)
    dr = ImageDraw.Draw(sheet)
    for i, (c, ims, box) in enumerate(rows):
        cx = (box[0] + box[2]) // 2
        x0 = cx - cw // 2
        dr.text((4, i * zh + 4), f"{c['name']}\n{c['frames']}@{c['fps']}" + (f"\nhit {c['hit']}" if c.get("hit") is not None else "")
                + (f"\nland {c['land']}" if c.get("land") is not None else ""), fill=(255, 255, 255, 255))
        for f, im in enumerate(ims):
            cell = Image.new("RGBA", (cw, h), BG)
            cell.alpha_composite(im.crop((x0, y0, x0 + cw, y1)))
            if zoom != 1.0:
                cell = cell.resize((zw, zh), Image.LANCZOS)
            sheet.paste(cell, (label + f * zw, i * zh))
            col = (255, 210, 80, 255) if f == c.get("hit") else ((90, 220, 255, 255) if f == c.get("land") else None)
            if col:
                dr.rectangle((label + f * zw, i * zh, label + f * zw + zw - 1, i * zh + zh - 1), outline=col, width=2)
    sheet.save(out)
    print("->", out, sheet.size)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4].split(","), float(sys.argv[5]) if len(sys.argv) > 5 else 1.0)
