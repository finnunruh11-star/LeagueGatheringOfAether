"""Screen wash: share of the captured view whose luminance is lifted >= 1.5x against the frame before the cast (frame 0),
per stage: the maximum, when, and how long it stays above 10 % and 20 %. (The reviewer's wash.txt measure.)
   python wash.py <root> tag/stage [tag/stage ...] [--from T] [--to T] [--ref TAG]
--ref TAG: compare each frame with the same frame of TAG/stage captured with the layer off (capture.ps1 -NoFx), so
units that move or fly (dragged victims, walkers, bars, combat text) do not count as wash; only the effects do."""
import json
import os
import sys

import numpy as np
from PIL import Image


def lum(a):
    c = a / 255.0
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return 0.2126 * c[..., 0] + 0.7152 * c[..., 1] + 0.0722 * c[..., 2]


args = sys.argv[1:]
t0, t1 = -1.0, 99.0
ref_tag = None
if "--ref" in args:
    i = args.index("--ref")
    ref_tag = args[i + 1]
    del args[i:i + 2]
if "--from" in args:
    i = args.index("--from")
    t0 = float(args[i + 1])
    del args[i:i + 2]
if "--to" in args:
    i = args.index("--to")
    t1 = float(args[i + 1])
    del args[i:i + 2]
root = args[0]
for st in args[1:]:
    d = os.path.join(root, st)
    times = json.load(open(os.path.join(d, "index.json")))["t"]
    ref = lum(np.asarray(Image.open(os.path.join(d, "f000.png")).convert("RGB")).astype(float))
    shares = []
    for i in range(1, len(times)):
        if not (t0 <= times[i] <= t1):
            shares.append(0.0)
            continue
        f = lum(np.asarray(Image.open(os.path.join(d, "f%03d.png" % i)).convert("RGB")).astype(float))
        if ref_tag:
            rp = os.path.join(root, ref_tag, st.split("/", 1)[1], "f%03d.png" % i)
            ref = lum(np.asarray(Image.open(rp).convert("RGB")).astype(float))
        shares.append(float(((f + 0.01) >= 1.5 * (ref + 0.01)).mean()))
    dt = times[1] - times[0] if len(times) > 1 else 0.05
    k = int(np.argmax(shares))
    print("%-24s max lifted %4.1f %% at %.2fs; time > 10 %%: %.2fs; time > 20 %%: %.2fs" % (
        st, 100 * shares[k], times[k + 1], dt * sum(s > 0.10 for s in shares), dt * sum(s > 0.20 for s in shares)))
