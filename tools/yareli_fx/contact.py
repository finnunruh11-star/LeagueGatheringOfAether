"""Contact sheets for Yareli's effect captures (tests/yareli_fx_capture.tscn writes <out>/<tag>/<stage>/fNNN.png).

  python contact.py sheet  <out> <tag> [--stages a,b] [--every 2] [--cols 8] [--scale 0.5] [--dest DIR]
      one sheet per stage: every Nth frame, time on each tile
  python contact.py compare <out> --rows tagA/stage,tagB/stage,... [--labels A,B] [--times 0,0.1,0.2] [--every 2]
      [--max 10] [--scale 0.5] --dest FILE
      rows of different runs side by side, frames matched by time (before/after, Yareli/Hackan/Lilly)
  python contact.py pairs <out> <before> <after> [--stages ...] [--every 2] [--max 12] --dest DIR
      for every stage both runs have: the before row over the after row
"""
import argparse
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFont

BG = (18, 20, 24)
FG = (230, 236, 240)


def font(size):
    for name in ("consola.ttf", "arial.ttf", "DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    return ImageFont.load_default()


def load_stage(path):
    with open(os.path.join(path, "index.json"), encoding="utf-8") as fh:
        idx = json.load(fh)
    return [(t, os.path.join(path, "f%03d.png" % i)) for i, t in enumerate(idx["t"])]


def pick(frames, every, count, times=None):
    if times:
        return [min(frames, key=lambda f: abs(f[0] - want)) for want in times]
    sel = frames[::max(every, 1)]
    return sel[:count] if count else sel


def tile(path, t, scale, label_font):
    im = Image.open(path).convert("RGB")
    if scale != 1.0:
        im = im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)
    d = ImageDraw.Draw(im)
    s = "%.2fs" % t
    d.rectangle((0, 0, 8 + 8 * len(s), 18), fill=(0, 0, 0))
    d.text((4, 2), s, fill=FG, font=label_font)
    return im


def grid(rows, labels, scale, title, dest):
    """rows: lists of (t, path)."""
    lf = font(13)
    tf = font(18)
    tiles = [[tile(p, t, scale, lf) for t, p in r] for r in rows]
    tw = max((im.width for r in tiles for im in r), default=10)
    th = max((im.height for r in tiles for im in r), default=10)
    cols = max((len(r) for r in tiles), default=1)
    lab_w = 120 if labels else 0
    W = lab_w + cols * (tw + 4) + 4
    H = 34 + len(tiles) * (th + 4) + 4
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    d.text((8, 8), title, fill=FG, font=tf)
    for ri, r in enumerate(tiles):
        y = 34 + ri * (th + 4)
        if labels:
            d.text((8, y + th // 2 - 8), labels[ri], fill=FG, font=tf)
        for ci, im in enumerate(r):
            sheet.paste(im, (lab_w + 4 + ci * (tw + 4), y))
    os.makedirs(os.path.dirname(os.path.abspath(dest)), exist_ok=True)
    sheet.save(dest)
    print("wrote", dest, sheet.size)


def cmd_sheet(a):
    base = os.path.join(a.out, a.tag)
    stages = a.stages.split(",") if a.stages else sorted(os.listdir(base))
    dest = a.dest or os.path.join(a.out, "sheets_" + a.tag)
    for st in stages:
        p = os.path.join(base, st)
        if not os.path.isfile(os.path.join(p, "index.json")):
            continue
        frames = pick(load_stage(p), a.every, 0)
        rows = [frames[i:i + a.cols] for i in range(0, len(frames), a.cols)]
        grid(rows, None, a.scale, "%s  [%s]  every %d captures" % (st, a.tag, a.every), os.path.join(dest, "%s_%s.png" % (st, a.tag)))


def cmd_compare(a):
    rows = []
    labels = []
    times = [float(x) for x in a.times.split(",")] if a.times else None
    names = a.labels.split(",") if a.labels else None
    for i, r in enumerate(a.rows.split(",")):
        p = os.path.join(a.out, r)
        if not os.path.isfile(os.path.join(p, "index.json")):
            print("missing", p)
            continue
        rows.append(pick(load_stage(p), a.every, a.max, times))
        labels.append(names[i] if names and i < len(names) else r.split("/")[0])
    grid(rows, labels, a.scale, a.title or a.rows, a.dest)


def cmd_pairs(a):
    b = os.path.join(a.out, a.before)
    f = os.path.join(a.out, a.after)
    stages = a.stages.split(",") if a.stages else sorted(set(os.listdir(b)) & set(os.listdir(f)))
    for st in stages:
        pb, pf = os.path.join(b, st), os.path.join(f, st)
        if not (os.path.isfile(os.path.join(pb, "index.json")) and os.path.isfile(os.path.join(pf, "index.json"))):
            continue
        fb = pick(load_stage(pb), a.every, a.max)
        ff = pick(load_stage(pf), 1, 0, [t for t, _ in fb])
        grid([fb, ff], [a.before, a.after], a.scale, "%s: %s vs %s" % (st, a.before, a.after), os.path.join(a.dest, "%s.png" % st))


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd")
    s = sub.add_parser("sheet")
    s.add_argument("out")
    s.add_argument("tag")
    s.add_argument("--stages", default="")
    s.add_argument("--every", type=int, default=2)
    s.add_argument("--cols", type=int, default=8)
    s.add_argument("--scale", type=float, default=0.5)
    s.add_argument("--dest", default="")
    c = sub.add_parser("compare")
    c.add_argument("out")
    c.add_argument("--rows", required=True)
    c.add_argument("--labels", default="")
    c.add_argument("--times", default="")
    c.add_argument("--every", type=int, default=2)
    c.add_argument("--max", type=int, default=10)
    c.add_argument("--scale", type=float, default=0.5)
    c.add_argument("--title", default="")
    c.add_argument("--dest", required=True)
    p = sub.add_parser("pairs")
    p.add_argument("out")
    p.add_argument("before")
    p.add_argument("after")
    p.add_argument("--stages", default="")
    p.add_argument("--every", type=int, default=2)
    p.add_argument("--max", type=int, default=12)
    p.add_argument("--scale", type=float, default=0.5)
    p.add_argument("--dest", required=True)
    a = ap.parse_args()
    if a.cmd == "sheet":
        cmd_sheet(a)
    elif a.cmd == "compare":
        cmd_compare(a)
    elif a.cmd == "pairs":
        cmd_pairs(a)
    else:
        ap.print_help()
        sys.exit(1)


if __name__ == "__main__":
    main()
