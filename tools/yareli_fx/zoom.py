"""Zoomed strips of chosen frames: python zoom.py <stage_dir> <out.png> <frames comma> [x0,y0,x1,y1] [scale]"""
import sys
from PIL import Image

d, out, frames = sys.argv[1], sys.argv[2], [int(x) for x in sys.argv[3].split(",")]
box = tuple(int(v) for v in sys.argv[4].split(",")) if len(sys.argv) > 4 else None
sc = float(sys.argv[5]) if len(sys.argv) > 5 else 1.0
ims = []
for f in frames:
    im = Image.open("%s/f%03d.png" % (d, f)).convert("RGB")
    if box:
        im = im.crop(box)
    if sc != 1.0:
        im = im.resize((int(im.width * sc), int(im.height * sc)), Image.NEAREST if sc >= 1.5 else Image.LANCZOS)
    ims.append(im)
W = sum(i.width for i in ims) + 4 * len(ims)
H = max(i.height for i in ims)
o = Image.new("RGB", (W, H), (18, 20, 24))
x = 0
for i in ims:
    o.paste(i, (x, 0))
    x += i.width + 4
o.save(out)
print("wrote", out, o.size)
