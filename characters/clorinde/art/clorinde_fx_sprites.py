"""Draws Clorinde's projectile sprites (plain Python with Pillow and numpy, no Blender).

    python clorinde_fx_sprites.py [out_dir]         default: ../fx next to this folder

surging_blade.png: the crescent of lightning her W throws, 256 x 256, flying toward +X: the convex, white-hot edge
leads on the right, the horns trail back to the left, like a sword wave. The game draws it about 150 px tall with
normal alpha blending over the map, so it is made of a color and an alpha of its own (not light to add up): the body
goes from white at the leading edge through #b48cff to #6f5bd6 at the trailing side, where it thins out, in a soft
violet glow, with a few filaments of lightning on top. It is drawn at 3x and scaled down; the lightning is seeded, so
the file is the same on every run.
"""
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SIZE = 256
SS = 3                              # drawn at SS x and scaled down
SEED = 20261204

WHITE = (255, 253, 255)
PALE = (233, 220, 255)
VIOLET = (180, 140, 255)            # #b48cff
DEEP = (111, 91, 214)               # #6f5bd6

CENTER = (80.0, 128.0)              # of the circle the leading edge lies on
RADIUS = 104.0                      # the leading edge reaches x = 184
THICK = 36.0                        # thickness of the crescent on the flight axis
SHIFT = 50.0                        # how far left the circle that cuts out its back is: the horns end near (86, 24) and (86, 232)


def _smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def _ramp(u, stops):
    """Color ramp: stops = [(position, rgb)], u = array in 0..1 -> array (..., 3) in 0..1."""
    out = np.zeros(u.shape + (3,))
    for (p0, c0), (p1, c1) in zip(stops, stops[1:]):
        t = np.clip((u - p0) / (p1 - p0), 0.0, 1.0)[..., None]
        seg = ((u >= p0) & (u <= p1))[..., None] if p0 > stops[0][0] else (u <= p1)[..., None]
        out = np.where(seg, np.array(c0) / 255.0 * (1 - t) + np.array(c1) / 255.0 * t, out)
    return np.where((u > stops[-1][0])[..., None], np.array(stops[-1][1]) / 255.0, out)


def _over(dst_rgb, dst_a, rgb, a):
    """Premultiplied "over": puts a layer (straight color in 0..1, alpha) on top."""
    a = a[..., None]
    return rgb * a + dst_rgb * (1 - a), a[..., 0] + dst_a * (1 - a[..., 0])


def _bolt(draw, rnd, r0, r1, a0, a1, jag, width, steps):
    """A jagged filament along the arc from angle a0 to a1 (radians, 0 = +X), drifting from radius r0 to r1."""
    pts = []
    for i in range(steps + 1):
        u = i / steps
        a = a0 + (a1 - a0) * u
        r = r0 + (r1 - r0) * u + (rnd.uniform(-jag, jag) if 0 < i < steps else 0.0)
        pts.append(((CENTER[0] + math.cos(a) * r) * SS, (CENTER[1] + math.sin(a) * r) * SS))
    draw.line(pts, fill=255, width=width, joint="curve")
    return pts


def surging_blade(path):
    n = SIZE * SS
    rnd = random.Random(SEED)
    yy, xx = np.mgrid[0:n, 0:n]
    x, y = (xx + 0.5) / SS, (yy + 0.5) / SS                 # in pixels of the final image
    r_in = RADIUS - THICK + SHIFT
    d_out = RADIUS - np.hypot(x - CENTER[0], y - CENTER[1])             # > 0 behind the leading edge
    d_in = np.hypot(x - CENTER[0] + SHIFT, y - CENTER[1]) - r_in        # > 0 in front of the trailing edge
    u = np.clip(d_out / np.maximum(d_out + d_in, 1e-3), 0.0, 1.0)       # 0 = leading edge .. 1 = trailing edge
    v = np.abs(y - CENTER[1]) / 104.0                                   # 0 on the flight axis .. 1 at the tips of the horns
    tips = np.clip(1.0 - v ** 2.6, 0.0, 1.0)

    # the body: sharp at the leading edge, thinning out toward the trailing edge and the tips of the horns
    inside = _smooth(-0.6, 0.6, d_out) * _smooth(-0.6, 0.6, d_in)
    body_a = inside * (1.0 - 0.86 * _smooth(0.38, 1.0, u)) * _smooth(0.0, 0.3, tips)
    hot = np.exp(-np.maximum(d_out, 0.0) / (2.8 + 4.2 * tips))          # white-hot within a few pixels of the leading edge
    body = _ramp(u, [(0.0, PALE), (0.3, VIOLET), (0.78, DEEP), (1.0, DEEP)])
    body = body + (np.array(WHITE) / 255.0 - body) * np.clip(hot * 1.5, 0.0, 1.0)[..., None]
    # streaks swept back along the blade: a little lighter and darker in bands that follow the arc
    ang = np.arctan2(y - CENTER[1], x - CENTER[0])
    bands = np.zeros_like(ang)
    for k in range(7):
        bands += np.sin(ang * rnd.uniform(9, 30) + rnd.uniform(0, 6.28) + d_out * rnd.uniform(0.05, 0.22)) / 7
    body = np.clip(body * (1.0 + 0.16 * bands[..., None] * (1 - hot[..., None])), 0.0, 1.0)

    # glow: a tight bright rim in front of the leading edge, a wide soft one around everything, a wake behind
    front = np.maximum(-d_out, 0.0)
    back = np.maximum(-d_in, 0.0)
    dist = np.where(d_out < 0, front, back)                             # distance to the crescent (roughly)
    glow_a = np.where(d_out < 0, (0.5 * np.exp(-front / 2.2) + 0.3 * np.exp(-front / 7.0)) * tips * _smooth(-2.0, 6.0, d_in),
                      0.34 * np.exp(-back / 11.0) * _smooth(0.0, 0.5, tips))

    rgb = np.zeros((n, n, 3))
    alpha = np.zeros((n, n))
    rgb, alpha = _over(rgb, alpha, _ramp(np.clip(dist / 14.0, 0, 1), [(0.0, VIOLET), (1.0, DEEP)]), np.clip(glow_a, 0, 1))
    rgb, alpha = _over(rgb, alpha, body, np.clip(body_a, 0, 1))

    # lightning: filaments riding the leading edge and crossing the body, with a few short forks
    mask = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(mask)
    span = math.radians(62)
    lines = [(RADIUS + 2.5, RADIUS - 1.5, -span * 0.95, span * 0.5, 2.6), (RADIUS - 8, RADIUS - 3, -span * 0.45, span * 0.97, 3.0),
             (RADIUS - 15, RADIUS - 9, -span * 0.9, -span * 0.1, 2.4), (RADIUS + 4.5, RADIUS + 0.5, span * 0.2, span * 0.8, 2.2)]
    for r0, r1, a0, a1, jag in lines:
        pts = _bolt(d, rnd, r0, r1, a0, a1, jag, max(SS - 1, 1), 16)
        for _ in range(2):                                              # forks leaving the filament
            fx, fy = pts[rnd.randrange(3, len(pts) - 3)]
            a = math.atan2(fy - CENTER[1] * SS, fx - CENTER[0] * SS) + rnd.uniform(-0.5, 0.5)
            fork = [(fx, fy)]
            for k in range(3):
                step = rnd.uniform(3.0, 6.0) * SS
                a += rnd.uniform(-0.7, 0.7)
                fork.append((fork[-1][0] + math.cos(a) * step, fork[-1][1] + math.sin(a) * step))
            d.line(fork, fill=255, width=max(SS - 1, 1), joint="curve")
    fade = _smooth(0.0, 0.35, tips)
    halo = np.asarray(mask.filter(ImageFilter.GaussianBlur(1.7 * SS)), dtype=np.float64) / 255.0 * fade
    core = np.asarray(mask.filter(ImageFilter.GaussianBlur(0.45 * SS)), dtype=np.float64) / 255.0 * fade
    rgb, alpha = _over(rgb, alpha, np.broadcast_to(np.array(VIOLET) / 255.0, (n, n, 3)), np.clip(halo * 2.2, 0, 0.85))
    rgb, alpha = _over(rgb, alpha, np.broadcast_to(np.array(WHITE) / 255.0, (n, n, 3)), np.clip(core * 1.5, 0, 1))

    # scale down (premultiplied), then back to a straight color; transparent pixels keep the violet so the edges do not darken
    rgb = rgb.reshape(SIZE, SS, SIZE, SS, 3).mean(axis=(1, 3))
    alpha = alpha.reshape(SIZE, SS, SIZE, SS).mean(axis=(1, 3))
    alpha = np.where(alpha < 2.0 / 255.0, 0.0, alpha)
    straight = np.where(alpha[..., None] > 0, rgb / np.maximum(alpha[..., None], 1e-6), np.array(VIOLET) / 255.0)
    out = np.dstack([np.clip(straight, 0, 1), alpha[..., None]])
    im = Image.fromarray((out * 255.0 + 0.5).astype(np.uint8), "RGBA")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    im.save(path, optimize=True)
    box = im.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
    edge = max(int(alpha[0].max() * 255), int(alpha[-1].max() * 255), int(alpha[:, 0].max() * 255), int(alpha[:, -1].max() * 255))
    print(f"{path}: {SIZE}x{SIZE}, drawn part {box[2] - box[0]}x{box[3] - box[1]} at {box[:2]}, alpha at the border {edge}, "
          f"{os.path.getsize(path) // 1024} KB")


if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    out_dir = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(os.path.dirname(here), "fx")
    surging_blade(os.path.join(out_dir, "surging_blade.png"))
