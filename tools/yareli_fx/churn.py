"""Water churn: rv_rim's churn (mean |frame difference| inside 80 % of the kit's live radius) but only over pixels
where the same frames captured with the layer off (capture.ps1 -NoFx) do not change, i.e. without moving units.
   python churn.py <root> tag/stage ref_tag cx cy [--px 0.8]"""
import json, os, sys
import numpy as np
from PIL import Image

root, st, ref, cx, cy = sys.argv[1], sys.argv[2], sys.argv[3], float(sys.argv[4]), float(sys.argv[5])
PX = 0.8
d = os.path.join(root, st)
dr = os.path.join(root, ref, st.split("/", 1)[1])
times = json.load(open(os.path.join(d, "index.json")))["t"]


def kit_r(t, warn=0.75, pull=1.0, r0=300.0, r1=100.0, curve=1.6):
    q = min(max((t - warn) / pull, 0.0), 1.0) ** curve
    return r0 + (r1 - r0) * q


def load(p):
    return np.asarray(Image.open(p).convert("RGB")).astype(float)


prev = prevr = None
rows = []
for i, t in enumerate(times):
    a = load(os.path.join(d, "f%03d.png" % i))
    b = load(os.path.join(dr, "f%03d.png" % i))
    if prev is not None:
        H, W = a.shape[:2]
        yy, xx = np.mgrid[0:H, 0:W]
        inside = np.hypot(xx - cx, yy - cy) < kit_r(t) * PX * 0.8
        still = np.abs(b - prevr).max(axis=2) < 6
        m = inside & still
        rows.append((t, float(np.abs(a - prev).max(axis=2)[inside].mean()), float(np.abs(a - prev).max(axis=2)[m].mean()), float(m.sum() / max(inside.sum(), 1))))
    prev, prevr = a, b
for t, c, w, s in rows:
    if 0.7 <= t <= 1.8:
        print("%5.2f  churn %5.1f  water churn %5.1f  (static share %.2f)" % (t, c, w, s))
