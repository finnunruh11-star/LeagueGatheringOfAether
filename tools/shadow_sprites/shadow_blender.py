"""Renders XxTheRealShadowSniperKing2(FirstWasTaken)xX as 8-direction sprite frames (same camera and format as Ava, G. and Sniff).

  blender -b --factory-startup --python tools/shadow_sprites/shadow_blender.py -- <out dir> <base|preview|portrait> [anim,anim...]
Frames go to <out dir>/base/<anim>/d<dir>_f<frame>.png (320 px). tools/shadow_sprites/pack.py makes the sheets.

Edgy to the point of cringe, played completely straight: a long black hooded coat (hood down) with far too many
belts, buckles and chains, spiky white hair with one red streak covering one eye, the other eye glowing red,
a half mask, a torn red scarf that blows in a wind nobody else feels, a tanto in a reverse grip that never stops
dripping blood, a huge back katana drawn for empowered strikes, and black feathers that keep falling although he has
no wings. A crimson rim light keeps the black-on-black readable on the battlefield.
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SPRITE_LIB = True
_src = open(os.path.join(HERE, "..", "ava_sprites", "ava_blender.py"), encoding="utf-8").read()
exec(compile(_src, "ava_blender.py", "exec"))    # scene, materials, parts, easing, render helpers

import bpy  # noqa: E402
from mathutils import Vector, Matrix  # noqa: E402

OUT = argv[0] if argv else os.path.join(os.environ.get("TEMP", "/tmp"), "shadow_render")
WHAT = argv[1] if len(argv) > 1 else "preview"
ONLY = [a for a in argv[2].split(",") if a] if len(argv) > 2 else []

J.clear()
FX.clear()
RES = 320
ORTHO["shadow"] = 3.5

BASE.clear()
BASE.update({
    "hips": (0.0, 0.0, 0.0), "spine": (6.0, 0.0, 0.0), "chest": (2.0, 0.0, 0.0), "head": (4.0, 0.0, 0.0),
    "shoulder_L": (-6.0, -10.0, 0.0), "elbow_L": (-18.0, 0.0, 0.0), "wrist_L": (0.0, 0.0, 0.0),
    "shoulder_R": (-6.0, 10.0, 0.0), "elbow_R": (-22.0, 0.0, 0.0), "wrist_R": (0.0, 0.0, 0.0),
    "thigh_L": (-2.0, -5.0, 0.0), "knee_L": (5.0, 0.0, 0.0), "ankle_L": (-3.0, 0.0, 0.0),
    "thigh_R": (2.0, 5.0, 0.0), "knee_R": (5.0, 0.0, 0.0), "ankle_R": (-7.0, 0.0, 0.0),
    "coat_FL": (0.0, 0.0, 0.0), "coat_FR": (0.0, 0.0, 0.0), "coat_BL": (0.0, 0.0, 0.0), "coat_BR": (0.0, 0.0, 0.0),
    "coat_FL2": (0.0, 0.0, 0.0), "coat_FR2": (0.0, 0.0, 0.0), "coat_BL2": (0.0, 0.0, 0.0), "coat_BR2": (0.0, 0.0, 0.0),
    "hips_z": 0.0, "hips_y": 0.0, "root_x": 0.0, "root_y": 0.0, "root_z": 0.0, "root_fy": 0.0, "spin": 0.0, "turn": 0.0,
    "glow": 0.0, "dark": 0.0, "burst": 0.0, "gather": 0.0, "tear": -1.0, "tanto": 1.0, "sheathe": 0.0,
    "heart": 0.0, "fx_t": 0.0, "katana": 0.0,
})


def P(**kw):
    p = dict(BASE)
    p.update(kw)
    return p


def keyed(t, keys):
    if t <= keys[0][0]:
        return dict(keys[0][1])
    for (t0, p0), (t1, p1) in zip(keys, keys[1:]):
        if t <= t1:
            return lerp_pose(p0, p1, ease((t - t0) / max(t1 - t0, 1e-6)))
    return dict(keys[-1][1])


# ------------------------------------------------------------------ model ---

def ribbon(name, parent, m, w0, w1, h, cols=6, curl=0.0, torn=0.0, seed=1, solid=0.012, inner=None):
    """A cloth strip hanging along -z from its joint: width w0 at the top, w1 at the bottom, a torn hem."""
    rr = random.Random(seed)
    verts = []
    for row, (z, w) in enumerate(((0.0, w0), (-h * 0.5, (w0 + w1) * 0.5), (-h, w1))):
        for k in range(cols):
            u = k / (cols - 1.0) - 0.5
            zz = z
            if row == 2 and torn > 0.0:
                zz -= torn * (rr.random() if k % 2 else 0.35 * rr.random()) * h
            verts.append((u * w, curl * (1.0 - (2.0 * u) ** 2), zz))
    faces = []
    for row in range(2):
        for k in range(cols - 1):
            i = row * cols + k
            faces.append((i, i + 1, i + cols + 1, i + cols))
    o = poly(name, verts, faces, parent, m, solidify=solid)
    if inner is not None:
        o.data.materials.append(inner)
        o.modifiers["solid"].material_offset = 1
    sub = o.modifiers.new("subd", "SUBSURF")
    sub.levels = sub.render_levels = 1
    return o


def chain(name, parent, a, b, sag, n, m, size=0.035):
    """A hanging chain of `n` alternating links from a to b (parent space), sagging by `sag`."""
    a, b = Vector(a), Vector(b)
    for k in range(n):
        u = (k + 0.5) / n
        p = a.lerp(b, u) + Vector((0, 0, -sag * 4.0 * u * (1.0 - u)))
        u2 = min(u + 0.5 / n, 1.0)
        nxt = a.lerp(b, u2) + Vector((0, 0, -sag * 4.0 * u2 * (1.0 - u2)))
        d = (nxt - p)
        o = part("torus", "%s%d" % (name, k), (size, size * 0.62, size), tuple(p), parent, m, r2=0.26, verts=10)
        o.rotation_mode = "QUATERNION"
        q = Vector((0, 0, 1)).rotation_difference(d.normalized()) if d.length > 1e-6 else Matrix.Identity(4).to_quaternion()
        twist = Matrix.Rotation(math.pi / 2 if k % 2 else 0.0, 4, "Z").to_quaternion()
        o.rotation_quaternion = q @ Matrix.Rotation(math.pi / 2, 4, "X").to_quaternion() @ twist


def belt(name, parent, loc, rx, ry, rot, m, buckle_m, buckle_at=(0.0, -1.0), thick=0.035, width=0.045):
    """A flat strap (a torus squashed in z) with a buckle on it."""
    part("torus", name, (rx * 2.0, ry * 2.0, width * 2.0), loc, parent, m, rot=rot, r2=thick / max(rx, 0.05) * 0.5, verts=28)
    bx, by = buckle_at
    e = empty(name + "_bk", loc, parent, rot=rot)
    part("cube", name + "_buckle", (0.055, 0.016, width * 1.6), (bx * rx, by * ry, 0.0), e, buckle_m, bev=0.006)
    part("cube", name + "_prong", (0.012, 0.02, width * 1.0), (bx * rx, by * ry - 0.006, 0.0), e, m)
    return e


def build_shadow():
    coat = mat("k_coat", (0.02, 0.019, 0.024), 0.0, 0.52, coat=0.2)
    coat_dk = mat("k_coat_dk", (0.01, 0.009, 0.012), 0.0, 0.55, coat=0.3)
    lining = mat("k_lining", (0.3, 0.005, 0.018), 0.0, 0.5)
    shirt = mat("k_shirt", (0.02, 0.02, 0.025), 0.0, 0.75)
    leather = mat("k_leather", (0.028, 0.02, 0.02), 0.0, 0.42, coat=0.35)
    steel = mat("k_steel", (0.78, 0.78, 0.82), 1.0, 0.18)
    iron = mat("k_iron", (0.42, 0.42, 0.46), 1.0, 0.3)
    skin = mat("k_skin", (0.78, 0.68, 0.64), 0.0, 0.5)
    hair = mat("k_hair", (0.86, 0.87, 0.9), 0.0, 0.45)
    streak = mat("k_streak", (0.7, 0.02, 0.05), 0.0, 0.4, emit=(0.9, 0.02, 0.06), strength=0.8)
    scarf = mat("k_scarf", (0.55, 0.01, 0.03), 0.0, 0.6)
    scarf_dk = mat("k_scarf_dk", (0.22, 0.004, 0.012), 0.0, 0.7)
    eye = mat("k_eye", (0.8, 0.0, 0.0), 0.0, 0.3, emit=(1.0, 0.0, 0.0), strength=3.0)
    blood = mat("k_blood", (0.32, 0.0, 0.02), 0.0, 0.1, emit=(0.55, 0.0, 0.03), strength=1.6, coat=1.0)
    blade = mat("k_blade", (0.75, 0.74, 0.78), 1.0, 0.12)
    blade_edge = mat("k_blade_edge", (1.0, 0.1, 0.12), 0.0, 0.2, emit=(1.0, 0.05, 0.08), strength=2.5)
    redtrim = mat("k_redtrim", (0.42, 0.01, 0.03), 0.3, 0.35, emit=(0.5, 0.0, 0.03), strength=0.35)
    feather = mat("k_feather", (0.015, 0.014, 0.018), 0.0, 0.3, coat=0.6)
    smoke = mat("k_smoke", (0.01, 0.006, 0.01), 0.0, 1.0, emit=(0.18, 0.0, 0.02), strength=0.12, alpha=0.22)
    glowr = mat("k_glowr", (0.8, 0.02, 0.05), 0.0, 0.4, emit=(0.9, 0.02, 0.06), strength=1.3)
    heart_m = mat("k_heart", (0.01, 0.005, 0.008), 0.2, 0.25, emit=(0.6, 0.0, 0.05), strength=0.6, coat=1.0)

    root = J["root"] = empty("root")
    hips = J["hips"] = empty("hips", (0, 0, 0.98), root)
    part("cube", "pelvis", (0.28, 0.19, 0.16), (0, 0, 0), hips, shirt, subd=2)
    # Far too many belts: three slanted around the waist, each with a buckle.
    belt("belt1", hips, (0, 0, 0.07), 0.165, 0.115, (0, 6, 0), leather, steel, (0.2, -1.0))
    belt("belt2", hips, (0, 0, -0.01), 0.17, 0.12, (0, -9, 0), leather, steel, (-0.35, -0.95))
    belt("belt3", hips, (0, 0, -0.08), 0.172, 0.122, (0, 14, 0), leather, steel, (0.55, -0.85))
    # Chains that hold nothing.
    chain("hipchain_L", hips, (0.07, -0.12, 0.0), (0.17, 0.05, -0.02), 0.07, 9, iron, 0.03)
    chain("hipchain_R", hips, (-0.1, -0.12, 0.05), (-0.17, 0.06, 0.02), 0.09, 9, iron, 0.03)
    chain("frontchain", hips, (0.08, -0.125, 0.06), (-0.08, -0.125, -0.06), 0.06, 7, iron, 0.028)
    # Long coat skirt in four panels: front left/right (open in the middle) and back left/right (split).
    for side, sx in (("L", 1.0), ("R", -1.0)):
        for fb, fy in (("F", -1.0), ("B", 1.0)):
            nm = "coat_%s%s" % (fb, side)
            j = J[nm] = empty(nm, (0.1 * sx, 0.06 * fy, 0.02), hips)
            pe = empty(nm + "_o", (0, 0, 0), j, rot=(0, 0, (0 if fy < 0 else 180) + (-22 if (sx > 0) == (fy < 0) else 22)))
            ribbon(nm + "_m", pe, coat, 0.2, 0.23, 0.42, curl=-0.05, seed=3, solid=0.012)
            j2 = J[nm + "2"] = empty(nm + "2", (0, 0, -0.42), pe)
            ribbon(nm + "_m2", j2, coat, 0.23, 0.29, 0.44, curl=-0.03, torn=0.35 if fy > 0 else 0.15, seed=7 + int(sx * 3 + fy),
                   solid=0.014)
            part("cube", nm + "_hem", (0.27, 0.02, 0.018), (0, 0.0, -0.35), j2, redtrim)

    spine = J["spine"] = empty("spine", (0, 0, 0.08), hips)
    part("cube", "abdomen", (0.26, 0.18, 0.18), (0, 0, 0.07), spine, shirt, subd=2)
    chest = J["chest"] = empty("chest", (0, 0, 0.17), spine)
    part("cube", "torso", (0.36, 0.24, 0.3), (0, 0.0, 0.1), chest, shirt, subd=2)
    # The coat over the torso, open at the front (two red lapels) and a tall collar.
    for sx in (1.0, -1.0):
        part("cube", "coatside%d" % (sx > 0), (0.16, 0.27, 0.33), (0.11 * sx, 0.015, 0.1), chest, coat, subd=2)
        part("cube", "lapel%d" % (sx > 0), (0.07, 0.03, 0.3), (0.075 * sx, -0.125, 0.12), chest, lining, rot=(0, 10 * sx, 14 * sx),
             bev=0.006)
    part("cube", "coatback", (0.38, 0.06, 0.34), (0, 0.11, 0.1), chest, coat, subd=2)
    part("cyl", "collar", (0.34, 0.3, 0.14), (0, 0.02, 0.27), chest, coat, verts=20)
    part("cyl", "collar_in", (0.3, 0.26, 0.15), (0, 0.02, 0.275), chest, lining, verts=20)
    # Crossed chest straps with buckles, and a chain between them.
    for sx, nm in ((1.0, "strapA"), (-1.0, "strapB")):
        e = empty(nm, (0, 0, 0.1), chest, rot=(0, 34 * sx, 0))
        part("cube", nm + "_m", (0.05, 0.27, 0.48), (0, 0, 0), e, leather, bev=0.006)
        part("cube", nm + "_bk", (0.07, 0.03, 0.06), (0, -0.135, 0.06 * sx), e, steel, bev=0.006)
    chain("chestchain", chest, (0.1, -0.13, 0.17), (-0.1, -0.13, 0.17), 0.05, 7, iron, 0.025)
    # The hood, down: bunched up behind the neck.
    part("sphere", "hood", (0.3, 0.16, 0.16), (0, 0.13, 0.27), chest, coat, subd=1)
    part("torus", "hood_rim", (0.26, 0.12, 0.08), (0, 0.15, 0.3), chest, lining, rot=(70, 0, 0), r2=0.12, verts=20)
    # The sheath stays on the back; its hilt can travel into the right hand.
    kt = FX["katana"] = empty("katana", (-0.03, 0.18, 0.02), chest, rot=(0, -38, 0))
    part("cube", "saya", (0.06, 0.04, 1.2), (0, 0, -0.05), kt, coat_dk, bev=0.012)
    part("cube", "saya_tip", (0.065, 0.045, 0.07), (0, 0, -0.65), kt, redtrim, bev=0.01)
    for k in range(4):
        part("cube", "saya_wrap%d" % k, (0.068, 0.048, 0.025), (0, 0, 0.42 - 0.2 * k), kt, redtrim, bev=0.004)
    hilt = FX["katana_hilt"] = empty("katana_hilt", (0, 0, 0.56), kt)
    part("cyl", "tsuba", (0.15, 0.15, 0.02), (0, 0, 0), hilt, iron, verts=8)
    part("cube", "tsuka", (0.045, 0.04, 0.34), (0, 0, 0.18), hilt, leather, bev=0.008)
    for k in range(5):
        part("cube", "tsuka_x%d" % k, (0.05, 0.045, 0.02), (0, 0, 0.04 + 0.07 * k), hilt, scarf, rot=(0, 0, 45), bev=0.004)
    part("sphere", "kashira", (0.055, 0.05, 0.04), (0, 0, 0.36), hilt, iron, verts=10)
    FX["katana_blade"] = [
        part("cube", "katana_blade", (0.05, 0.025, 1.05), (0, 0, -0.55), hilt, blade, bev=0.004),
        part("cube", "katana_edge", (0.012, 0.027, 1.02), (0.03, 0, -0.55), hilt, blade_edge),
        part("cone", "katana_point", (0.05, 0.025, 0.12), (0, 0, -1.13), hilt, blade,
             rot=(180, 0, 0), r2=0, verts=4),
    ]

    neck = empty("neck", (0, 0, 0.25), chest)
    part("cyl", "neckm", (0.09, 0.09, 0.1), (0, 0, 0.03), neck, skin)
    # The torn red scarf: a wrap around the neck and three tails in their own wind.
    part("torus", "scarf_wrap", (0.26, 0.24, 0.16), (0, 0.0, 0.04), neck, scarf, r2=0.34, verts=24)
    part("torus", "scarf_wrap2", (0.24, 0.22, 0.1), (0, -0.01, 0.1), neck, scarf_dk, rot=(-8, 0, 0), r2=0.3, verts=24)
    for k, (x, w, h, seed) in enumerate(((0.06, 0.13, 0.42, 21), (-0.05, 0.1, 0.5, 22), (0.0, 0.08, 0.34, 23))):
        prev = neck
        loc = (x, 0.11, 0.04)
        for s in range(3):
            nm = "scarf%d_%d" % (k, s)
            j = J[nm] = empty(nm, loc, prev)
            ribbon(nm + "_m", j, scarf, w * (1.0 - 0.12 * s), w * (0.9 - 0.15 * s), h / 3.0, cols=4, curl=0.01,
                   torn=0.6 if s == 2 else 0.0, seed=seed + s, solid=0.01, inner=scarf_dk)
            prev = j
            loc = (0, 0, -h / 3.0)
    head = J["head"] = empty("head", (0, 0, 0.07), neck)
    head.scale = (1.08, 1.08, 1.08)
    part("sphere", "face", (0.18, 0.2, 0.23), (0, -0.005, 0.11), head, skin)
    part("sphere", "skull", (0.2, 0.19, 0.18), (0, 0.055, 0.175), head, hair)
    # Half mask over mouth and nose, with a red stitched seam.
    part("sphere", "mask", (0.195, 0.19, 0.12), (0, -0.03, 0.05), head, coat_dk)
    part("cube", "mask_seam", (0.012, 0.02, 0.1), (0, -0.124, 0.05), head, redtrim)
    for k in range(3):
        part("cube", "mask_stitch%d" % k, (0.04, 0.012, 0.008), (0, -0.126, 0.02 + 0.025 * k), head, redtrim)
    # One glowing red eye, wide open and burning; the bangs hide the other.
    FX["eye"] = part("sphere", "eye_R", (0.06, 0.026, 0.03), (-0.05, -0.1, 0.128), head, eye, verts=12)
    FX["eye_glow"] = part("sphere", "eye_glow", (0.13, 0.05, 0.08), (-0.05, -0.105, 0.128), head,
                          mat("k_eye_glow", (0.7, 0.0, 0.0), 0, 0.5, emit=(1.0, 0.0, 0.0), strength=1.5, alpha=0.4), verts=12)
    part("cube", "brow_R", (0.07, 0.02, 0.014), (-0.05, -0.104, 0.162), head, coat_dk, rot=(0, -22, 0))
    FX["tear"] = part("sphere", "tear", (0.02, 0.02, 0.03), (-0.06, -0.1, 0.1), head, blood, verts=10)
    # Spiky white hair: spikes all over the back and top, a big swept fringe over his left eye with a red streak.
    rr = random.Random(5)
    for k in range(18):
        a = TAU * k / 18.0 + rr.uniform(-0.15, 0.15)
        tilt = rr.uniform(30, 75)
        ln = rr.uniform(0.12, 0.18)
        d = Vector((math.cos(a) * math.sin(R(tilt)), math.sin(a) * math.sin(R(tilt)) * 0.9 + 0.35, math.cos(R(tilt)) * 0.8 + 0.2))
        d.normalize()
        if d.y < -0.25:
            continue   # nothing over the face
        base = Vector((0, 0.03, 0.17)) + d * 0.15
        o = part("cone", "spike%d" % k, (0.11, 0.11, ln), tuple(base + d * ln * 0.45), head, streak if k == 4 else hair, r2=0.0,
                 verts=8)
        o.rotation_mode = "QUATERNION"
        o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d)
    # The fringe sweeps down over his left eye only (screen right when he faces the camera), red streak included.
    for k, (x, z, ln, tilt) in enumerate(((0.03, 0.24, 0.2, 8), (0.065, 0.24, 0.22, 16), (0.1, 0.22, 0.2, 26), (0.13, 0.19, 0.16, 38))):
        e = empty("bang%d" % k, (x, -0.11, z), head, rot=(-14, -tilt, 0))
        part("cone", "bang%d_m" % k, (0.055, 0.04, ln), (0, 0, -ln * 0.45), e, streak if k == 1 else hair,
             rot=(180, 0, 0), r2=0.0, verts=8)

    for side, sx in (("L", 1.0), ("R", -1.0)):
        sh = J["shoulder_" + side] = empty("shoulder_" + side, (0.2 * sx, 0, 0.17), chest)
        part("sphere", "shoulderm_" + side, (0.16, 0.17, 0.14), (0.02 * sx, 0, 0.02), sh, coat, subd=1)
        part("torus", "shoulderbelt_" + side, (0.17, 0.18, 0.06), (0.02 * sx, 0, -0.02), sh, leather, r2=0.16)
        part("cyl", "upperarm_" + side, (0.1, 0.1, 0.28), (0, 0, -0.13), sh, coat)
        for k in range(2):
            belt("armbelt%d_%s" % (k, side), sh, (0, 0, -0.1 - 0.1 * k), 0.058, 0.058, (0, 0, 0), leather, steel, (sx, 0.0),
                 thick=0.02, width=0.025)
        el = J["elbow_" + side] = empty("elbow_" + side, (0, 0, -0.27), sh)
        part("sphere", "elbowm_" + side, (0.095, 0.095, 0.09), (0, 0, 0), el, coat)
        part("cone", "sleeve_" + side, (0.13, 0.13, 0.22), (0, 0, -0.12), el, coat, r2=0.62)
        part("torus", "cuff_" + side, (0.13, 0.13, 0.05), (0, 0, -0.21), el, lining, r2=0.16)
        wr = J["wrist_" + side] = empty("wrist_" + side, (0, 0, -0.24), el)
        part("sphere", "hand_" + side, (0.08, 0.075, 0.095), (0, 0, -0.03), wr, leather)
        FX["hglow_" + side] = part("sphere", "hand_glow_" + side, (0.09, 0.09, 0.09), (0, -0.02, -0.05), wr,
                                   mat("k_hand_glow", (1, 0.04, 0.07), 0, 0.4, emit=(1.0, 0.03, 0.06), strength=9.0), verts=12)
        th = J["thigh_" + side] = empty("thigh_" + side, (0.095 * sx, 0, -0.04), hips)
        part("cyl", "thighm_" + side, (0.13, 0.13, 0.44), (0, 0, -0.21), th, shirt)
        for k in range(2):
            belt("thighbelt%d_%s" % (k, side), th, (0, 0, -0.12 - 0.13 * k), 0.07, 0.07, (0, 0, 8 * k), leather, steel, (sx, 0.0),
                 thick=0.022, width=0.028)
        kn = J["knee_" + side] = empty("knee_" + side, (0, 0, -0.44), th)
        part("sphere", "kneem_" + side, (0.115, 0.115, 0.1), (0, -0.02, 0), kn, leather)
        part("cone", "boot_" + side, (0.125, 0.125, 0.42), (0, 0, -0.2), kn, leather, r2=0.82)
        for k in range(3):
            belt("bootbelt%d_%s" % (k, side), kn, (0, 0, -0.1 - 0.1 * k), 0.066, 0.066, (0, 0, 0), leather, steel, (sx * 0.8, -0.6),
                 thick=0.02, width=0.022)
        an = J["ankle_" + side] = empty("ankle_" + side, (0, 0, -0.43), kn)
        part("cube", "foot_" + side, (0.105, 0.24, 0.08), (0, -0.04, -0.01), an, leather, subd=2)
        part("cube", "toecap_" + side, (0.08, 0.06, 0.05), (0, -0.15, -0.01), an, iron, bev=0.01)

    # The tanto, reverse grip in the right hand: the blade runs back along the forearm, always dripping blood.
    tt = FX["tanto"] = empty("tanto", (0, 0, -0.05), J["wrist_R"])
    part("cyl", "tt_grip", (0.035, 0.035, 0.13), (0, 0, 0), tt, leather, rot=(90, 0, 0), verts=10)
    part("cube", "tt_wrap", (0.04, 0.12, 0.04), (0, 0, 0), tt, scarf, bev=0.004)
    part("cyl", "tt_tsuba", (0.07, 0.07, 0.012), (0, 0.07, 0), tt, iron, rot=(90, 0, 0), verts=8)
    part("cube", "tt_blade", (0.018, 0.36, 0.05), (0, 0.25, 0.012), tt, blade, bev=0.004)
    part("cube", "tt_edge", (0.02, 0.33, 0.012), (0, 0.24, -0.018), tt, blade_edge)
    part("cube", "tt_blood", (0.022, 0.16, 0.03), (0, 0.33, 0.0), tt, blood, bev=0.004)
    FX["tanto_tip"] = empty("tanto_tip", (0, 0.43, 0.0), tt)
    # Sheath on the left hip for the sheathe after the R recast.
    part("cube", "tt_saya", (0.04, 0.06, 0.3), (0.19, -0.02, -0.12), hips, coat_dk, rot=(0, 18, 0), bev=0.008)

    # Things that live in world space (no parent): blood drops, falling feathers, dark smoke. Plus the heart.
    rnd = random.Random(17)
    PS["drops"] = [part("sphere", "drop%d" % i, (0.022, 0.022, 0.034), (0, 0, 0), None, blood, verts=10) for i in range(4)]

    def feather_mesh(i):
        e = empty("fth%d" % i)
        part("cone", "fth%d_v" % i, (0.06, 0.015, 0.18), (0, 0, 0), e, feather, r2=0.0, verts=10)
        part("cyl", "fth%d_q" % i, (0.006, 0.006, 0.2), (0, -0.004, -0.02), e, coat_dk, verts=6)
        return e
    PS["feathers"] = [(feather_mesh(i), [rnd.random() for _ in range(8)]) for i in range(46)]
    PS["smoke"] = [(part("sphere", "smk%d" % i, (1, 1, 1), (0, 0, 0), None, smoke, verts=10), [rnd.random() for _ in range(6)])
                   for i in range(28)]
    hrt = FX["heart"] = empty("heart_fx", (0.03, -0.18, 0.1), chest)
    part("sphere", "heart_l", (0.1, 0.06, 0.1), (0.035, 0, 0.02), hrt, heart_m, verts=14)
    part("sphere", "heart_r", (0.1, 0.06, 0.1), (-0.035, 0, 0.02), hrt, heart_m, verts=14)
    part("cone", "heart_b", (0.14, 0.06, 0.1), (0, 0, -0.05), hrt, heart_m, rot=(180, 0, 0), r2=0.0, verts=14)
    FX["heart_glow"] = part("sphere", "heart_glow", (0.2, 0.2, 0.2), (0, 0, 0), hrt, mat("k_heart_glow", (1, 0.05, 0.1), 0, 0.5,
                            emit=(1.0, 0.03, 0.08), strength=1.4, alpha=0.22), verts=14)
    FX["burst_ring"] = part("torus", "kburst", (1.0, 1.0, 1.0), (0, 0, 0.03), root, glowr, r2=0.02, verts=48)


PS = {}


def _world_tip():
    bpy.context.view_layer.update()
    return FX["tanto_tip"].matrix_world.translation.copy()


def apply_particles(p):
    t = p["fx_t"]
    # Blood dripping off the tanto tip, falling straight down (loops with the animation).
    tip = _world_tip()
    show_t = p["tanto"] > 0.5 and p["sheathe"] < 0.6
    for i, o in enumerate(PS["drops"]):
        h = (t * 2.0 + i / len(PS["drops"])) % 1.0
        o.hide_render = not show_t or tip.z < 0.12
        o.location = (tip.x, tip.y, max(tip.z - 1.6 * h * h, 0.02))
        s = 1.0 - 0.4 * h
        o.scale = (0.022 * s, 0.022 * s, 0.03 + 0.03 * h)
    # Black feathers falling from nowhere all the time; a burst flings them out, gather pulls them in.
    burst = p["burst"]
    gather = p["gather"]
    base = J["root"].matrix_world.translation
    for i, (o, r) in enumerate(PS["feathers"]):
        ambient = i < 9
        if not ambient and burst < 0.02 and gather < 0.02:
            for c in o.children:
                c.hide_render = True
            continue
        for c in o.children:
            c.hide_render = False
        a = TAU * r[0]
        if ambient:
            h = (r[1] + t) % 1.0
            rad = 0.28 + 0.4 * r[2]
            pos = Vector((math.cos(a + 1.5 * h) * rad, math.sin(a + 1.5 * h) * rad, 2.1 - 2.0 * h))
            s = 0.55 + 0.35 * r[3]
        else:
            k = max(burst, gather)
            rad = (0.15 + 1.25 * r[2]) * (k if burst >= gather else 1.0 - k)
            pos = Vector((math.cos(a) * rad, math.sin(a) * rad, 0.25 + 1.6 * r[1] + 0.4 * k * (r[4] - 0.3)))
            s = (0.6 + 0.6 * r[3]) * (1.0 - 0.6 * max(burst - 0.6, 0.0) / 0.4)
        o.location = base + pos
        o.rotation_euler = (R(60.0 * math.sin(TAU * (t * 2 + r[5]))) + r[6] * 3.0, R(40.0 * math.cos(TAU * (t + r[7]))), a + TAU * t)
        o.scale = (s, s, s)
    # Dark smoke pouring out of him (R cast, recall, spawn, death).
    dk = p["dark"]
    pool = PS["smoke"]
    n = int(len(pool) * min(dk, 1.0)) if dk > 0.03 else 0
    for i, (o, r) in enumerate(pool):
        o.hide_render = i >= n
        if i >= n:
            continue
        h = (r[0] + t * (1 + i % 2)) % 1.0
        a = TAU * r[1] + 1.4 * h
        rad = 0.12 + 0.35 * r[2] + 0.4 * h * dk
        o.location = base + Vector((math.cos(a) * rad, math.sin(a) * rad, 0.2 + (0.8 + 1.0 * dk) * h + 0.6 * r[4]))
        s = (0.16 + 0.2 * r[3]) * (0.5 + 1.0 * h) * (1.0 - h) ** 0.6 * (0.6 + 0.6 * dk)
        o.scale = (s, s, s * 0.85)


def flutter(p, t, wind, flow):
    """The scarf and coat in their own wind (always), plus streaming back with movement (flow 0..1)."""
    ph = t * TAU
    for k in range(3):
        for s in range(3):
            amp = (14.0 + 10.0 * s) * wind
            base = 30.0 + 30.0 * flow + 8.0 * s + (6.0 * k)
            p["scarf%d_%d" % (k, s)] = (base * (0.6 if s else 1.0) + amp * math.sin(2 * ph + 0.9 * s + 1.7 * k),
                                       (8.0 + 10.0 * s) * math.sin(ph + k) * wind, (12.0 * k - 12.0) + 10.0 * math.sin(ph + s))
    for nm, ph0, back in (("coat_BL", 0.0, 1.0), ("coat_BR", 1.2, 1.0), ("coat_FL", 2.1, -0.3), ("coat_FR", 3.3, -0.3)):
        a = (3.0 * wind + 4.0 * flow) * math.sin(ph + ph0)
        lift = 38.0 * flow * back
        cur = p.get(nm, (0.0, 0.0, 0.0))
        p[nm] = (cur[0] + lift + a, cur[1], cur[2])
        cur2 = p.get(nm + "2", (0.0, 0.0, 0.0))
        p[nm + "2"] = (cur2[0] + 0.6 * lift + 1.6 * a * (1.0 + flow), cur2[1], cur2[2])
    return p


def coat_follow_legs(p):
    """Coat panels follow the thighs so the legs don't poke through the coat."""
    for side in ("L", "R"):
        tx = p["thigh_" + side][0]
        f = p.get("coat_F" + side, (0, 0, 0))
        b = p.get("coat_B" + side, (0, 0, 0))
        p["coat_F" + side] = (f[0] + min(tx, 0.0) * 0.85, f[1], f[2])
        p["coat_B" + side] = (b[0] + max(tx, 0.0) * 0.7, b[1], b[2])
        kx = max(p["knee_" + side][0] - 10.0, 0.0)
        b2 = p.get("coat_B" + side + "2", (0, 0, 0))
        p["coat_B" + side + "2"] = (b2[0] + kx * 0.25, b2[1], b2[2])
    return p


def apply_k(p, yaw_):
    root = J["root"]
    y = yaw_ + R(p["spin"])
    if abs(p["turn"]) > 1e-3:
        # Turn the back toward the camera (yaw pi = facing away): the "too cool to look at you" idle.
        dd = (math.pi - y + math.pi) % TAU - math.pi
        if abs(abs(dd) - math.pi) < 1e-3:
            dd = math.pi
        y += dd * p["turn"]
    root.rotation_euler = (R(p["root_x"]), R(p["root_y"]), y)
    fwd = Vector((math.sin(y), -math.cos(y), 0.0)) * p["root_fy"]
    root.location = (fwd.x, fwd.y, p["root_z"])
    if abs(p["root_x"]) > 1e-3:
        # Somersault around the hips, not the feet (which drove the body through the ground).
        pivot = Vector((0, 0, 0.98))
        root.location += pivot - root.rotation_euler.to_matrix() @ pivot
    J["hips"].location = (0, p["hips_y"], 0.98 + p["hips_z"])
    for k, v in p.items():
        if k in J and isinstance(v, tuple):
            J[k].rotation_euler = (R(v[0]), R(v[1]), R(v[2]))
    show = p["tanto"] > 0.5
    for c in FX["tanto"].children:
        c.hide_render = not show
    bpy.context.view_layer.update()
    back = FX["katana"].matrix_world @ Matrix.Translation((0, 0, 0.56))
    hand = J["wrist_R"].matrix_world @ Matrix.Translation((0, 0, -0.04))
    draw = p["katana"]
    FX["katana_hilt"].matrix_world = Matrix.LocRotScale(
        back.translation.lerp(hand.translation, draw),
        back.to_quaternion().slerp(hand.to_quaternion(), draw), Vector((1, 1, 1)))
    for blade_part in FX["katana_blade"]:
        blade_part.hide_render = draw < 0.05
    FX["tear"].hide_render = p["tear"] < 0.0
    if p["tear"] >= 0.0:
        FX["tear"].location = (-0.06, -0.1, 0.1 - 0.09 * p["tear"])
        s = 1.0 - 0.3 * p["tear"]
        FX["tear"].scale = (0.02 * s, 0.02 * s, 0.03 + 0.02 * p["tear"])
    g = p["glow"]
    FX["eye"].scale = (0.06 * (1.0 + 0.4 * g), 0.026, 0.03 * (1.0 + 0.3 * g))
    FX["eye_glow"].scale = (0.13 * (1.0 + 0.6 * g), 0.05, 0.08 * (1.0 + 0.6 * g))
    for side in ("L", "R"):
        FX["hglow_" + side].scale = (0.09 * (1.0 + 0.4 * g),) * 3
    h = p["heart"]
    for c in FX["heart"].children:
        c.hide_render = h <= 0.02 or h >= 0.98
    FX["heart"].scale = (0.3 + 0.55 * min(h * 3.0, 1.0),) * 3
    FX["heart_glow"].scale = (0.12 + 0.16 * h,) * 3
    b = max(p["burst"] - 0.15, 0.0)
    FX["burst_ring"].hide_render = b < 0.02 or b > 0.95
    FX["burst_ring"].scale = (0.3 + 1.6 * b, 0.3 + 1.6 * b, 1.0)
    apply_particles(p)


# ------------------------------------------------------------- animation ---

def legs(p, amp, knee_amp, lean, bob, phase):
    s, c = math.sin(phase), math.cos(phase)
    p.update({
        "thigh_L": (-amp * s - 4.0, -5.0, 0.0), "thigh_R": (amp * s - 4.0, 5.0, 0.0),
        "knee_L": (6.0 + knee_amp * max(0.0, c) ** 1.3, 0.0, 0.0), "knee_R": (6.0 + knee_amp * max(0.0, -c) ** 1.3, 0.0, 0.0),
        "hips": (0.0, 0.0, 8.0 * s), "spine": (lean, 0.0, 0.0), "chest": (2.0, 0.0, -7.0 * s), "hips_z": -bob * abs(s),
    })
    p["ankle_L"] = (-0.55 * (p["thigh_L"][0] + p["knee_L"][0]), 0.0, 0.0)
    p["ankle_R"] = (-0.55 * (p["thigh_R"][0] + p["knee_R"][0]), 0.0, 0.0)
    return p


# Arms crossed over the chest, the tanto held against the left upper arm, blade up and back.
CROSSED = dict(shoulder_L=(-58.0, -4.0, 32.0), elbow_L=(-102.0, 0.0, 0.0), shoulder_R=(-52.0, 6.0, -36.0), elbow_R=(-104.0, 0.0, 0.0),
               wrist_R=(0.0, 0.0, 70.0), chest=(2.0, 0.0, 12.0), head=(-6.0, 0.0, -42.0), spine=(-2.0, 0.0, 0.0),
               thigh_L=(-1.0, -10.0, 0.0), thigh_R=(4.0, 7.0, 0.0), knee_R=(9.0, 0, 0), hips=(0.0, 4.0, -10.0))


def a_idle(t):
    ph = t * TAU
    s = math.sin(ph)
    p = P(**CROSSED)
    p.update(turn=0.5, spine=(-2.0 + 1.2 * s, 0, 0), head=(-6.0 - 1.5 * s, 0.0, -42.0 + 3.0 * math.sin(ph + 1.0)), hips_z=0.006 * s,
             chest=(2.0 + 1.0 * s, 0.0, 12.0))
    return coat_follow_legs(flutter(p, t, 1.0, 0.0))


def a_fidget(t):
    # Uncrosses one arm to flick the blood off the tanto, then a single tear of blood runs down his cheek.
    look = dict(P(**CROSSED), turn=0.5)
    flick = dict(look, shoulder_R=(-70.0, 40.0, 0.0), elbow_R=(-40.0, 0, 0), wrist_R=(0, 0, 0), chest=(2.0, 0, -6.0), head=(4.0, 0, -18.0))
    flick2 = dict(flick, shoulder_R=(-20.0, 55.0, 0.0), elbow_R=(-8.0, 0, 0))
    cry = dict(look, head=(10.0, 0, -12.0), tear=0.0, glow=0.6)
    p = keyed(t, [(0.0, look), (0.18, flick), (0.3, flick2), (0.45, look), (0.6, cry), (0.92, dict(cry, tear=1.0)), (1.0, look)])
    if t < 0.55:
        p["tear"] = -1.0
    return coat_follow_legs(flutter(p, t, 1.0, 0.0))


def a_walk(t):
    # A slow, too-cool slouch; the tanto hangs reversed at his side.
    ph = t * TAU
    p = legs(P(), 24.0, 34.0, 4.0, 0.025, ph)
    s = math.sin(ph)
    p.update(shoulder_R=(-4.0 - 10.0 * s, 14.0, 0), elbow_R=(-30.0, 0, 0), shoulder_L=(-4.0 + 12.0 * s, -10.0, 0), elbow_L=(-14.0, 0, 0),
             head=(10.0, 0, -4.0 * s), chest=(4.0, 0.0, -7.0 * s))
    return coat_follow_legs(flutter(p, t, 1.0, 0.35))


def a_run(t):
    # He runs leaning far forward with both arms stretched out behind him.
    ph = t * TAU
    p = legs(P(), 50.0, 92.0, 42.0, 0.05, ph)
    s = math.sin(ph)
    p.update(shoulder_R=(68.0 + 4.0 * s, 18.0, 0), elbow_R=(-6.0, 0, 0), wrist_R=(0, 0, 0),
             shoulder_L=(68.0 - 4.0 * s, -18.0, 0), elbow_L=(-6.0, 0, 0), head=(-36.0, 0, 0), hips_z=0.02 - 0.08 * abs(s),
             chest=(6.0, 0, -4.0 * s))
    return coat_follow_legs(flutter(p, t, 1.0, 1.0))


# Combat stance: low, tanto forward in reverse grip, left hand out.
STANCE = dict(spine=(14.0, 0, 0), chest=(0, 0, -18.0), hips=(0, 0, -10.0), thigh_L=(-26.0, -10.0, 0), knee_L=(30.0, 0, 0),
              thigh_R=(14.0, 10.0, 0), knee_R=(26.0, 0, 0), hips_z=-0.08, shoulder_L=(-40.0, -30.0, 0), elbow_L=(-50.0, 0, 0))


def a_attack(t):
    # Reverse-grip horizontal slash: wind the blade back, rip it across in front of him.
    wind = P(**STANCE)
    wind.update(shoulder_R=(-60.0, 70.0, 20.0), elbow_R=(-110.0, 0, 0), wrist_R=(0, 0, -30.0), chest=(0, 0, 30.0))
    cut = P(**STANCE)
    cut.update(shoulder_R=(-85.0, -40.0, -20.0), elbow_R=(-20.0, 0, 0), wrist_R=(0, 0, 40.0), chest=(0, 0, -40.0), hips_y=-0.06,
               glow=0.4)
    after = dict(cut, shoulder_R=(-70.0, -55.0, -10.0), elbow_R=(-40.0, 0, 0))
    p = keyed(t, [(0.0, P(**STANCE)), (0.35, wind), (0.5, cut), (0.66, after), (1.0, P(**STANCE))])
    return coat_follow_legs(flutter(p, t, 1.0, 0.3))


def a_attack2(t):
    # Backhand rising slash, a half spin.
    wind = P(**STANCE)
    wind.update(shoulder_R=(10.0, -30.0, 0), elbow_R=(-120.0, 0, 0), chest=(0, 0, -36.0), spin=-20.0)
    cut = P(**STANCE)
    cut.update(shoulder_R=(-150.0, 50.0, 0), elbow_R=(-10.0, 0, 0), chest=(-4.0, 0, 26.0), spin=10.0, hips_y=-0.05, glow=0.4,
               spine=(4.0, 0, 0))
    p = keyed(t, [(0.0, P(**STANCE)), (0.33, wind), (0.5, cut), (0.66, dict(cut, elbow_R=(-40.0, 0, 0))), (1.0, P(**STANCE))])
    return coat_follow_legs(flutter(p, t, 1.0, 0.3))


def a_attack_finisher(t):
    # Four independently timed views of this sheet: draw, flight, tear-out, resheathe.
    reach = P(shoulder_R=(-155, 0, -15), elbow_R=(-115, 0, 0), tanto=0, glow=0.4)
    ready = P(shoulder_R=(-90, 10, 0), elbow_R=(-8, 0, 0), shoulder_L=(-20, -35, 0),
              spine=(12, 0, 0), katana=1, tanto=0, glow=0.5)
    flight = dict(ready, spine=(25, 0, 0), hips_z=-0.12, root_z=0.08,
                  thigh_L=(-35, -5, 0), knee_L=(70, 0, 0), thigh_R=(20, 5, 0), knee_R=(55, 0, 0))
    embedded = dict(ready, spine=(30, 0, 0), hips_z=-0.15, shoulder_R=(-95, 5, 0))
    rip = dict(embedded, chest=(0, 0, -55), shoulder_R=(-80, -65, -20),
               wrist_R=(0, 0, -25), shoulder_L=(15, -45, 0), glow=0.8)
    p = keyed(t * 23, [(0, P()), (1, reach), (3, dict(reach, katana=0.45)), (5, ready),
                       (6, flight), (7, flight), (8, embedded), (10, dict(embedded, chest=(0, 0, -15))),
                       (12, rip), (15, rip), (16, rip), (18, ready),
                       (20, dict(reach, katana=1)), (22, reach), (23, P())])
    return coat_follow_legs(flutter(p, t, 1.0, 0.25))


def a_cast_q(t):
    # Darkness Stab: crouch, burst into feathers, dash low with the blade forward, reform.
    crouch = P(**STANCE)
    crouch.update(spine=(34.0, 0, 0), hips_z=-0.2, thigh_L=(-52.0, -10.0, 0), knee_L=(80.0, 0, 0), thigh_R=(24.0, 10.0, 0),
                  knee_R=(60.0, 0, 0), shoulder_R=(30.0, 40.0, 0), elbow_R=(-60.0, 0, 0), glow=0.6, dark=0.3)
    dash = P(spine=(48.0, 0, 0), hips_z=-0.16, hips_y=-0.1, thigh_L=(-70.0, -10.0, 0), knee_L=(40.0, 0, 0), thigh_R=(46.0, 10.0, 0),
             knee_R=(80.0, 0, 0), shoulder_R=(-90.0, -10.0, 0), elbow_R=(-4.0, 0, 0), shoulder_L=(60.0, -20.0, 0), head=(-30.0, 0, 0),
             burst=0.7, glow=1.0, dark=0.5)
    reform = dict(dash, burst=1.0, dark=0.2)
    p = keyed(t, [(0.0, P(**STANCE)), (0.25, crouch), (0.42, dash), (0.75, reform), (1.0, P(**STANCE))])
    return coat_follow_legs(flutter(p, t, 1.0, 1.0 if 0.35 < t < 0.8 else 0.4))


def a_cast_w(t):
    # Eclipse: raises the blade to the sky (channel), sweeps a huge crescent, backflips away and lands in a crouch,
    # one hand on the ground, head down.
    raise_ = P(shoulder_R=(-175.0, 10.0, 0), elbow_R=(-10.0, 0, 0), shoulder_L=(-20.0, -40.0, 0), head=(-26.0, 0, 0), spine=(-8.0, 0, 0),
               glow=1.0, dark=0.4)
    sweep0 = P(**STANCE)
    sweep0.update(shoulder_R=(-80.0, 80.0, 0), elbow_R=(-10.0, 0, 0), chest=(0, 0, 50.0), glow=1.0)
    flip0 = dict(P(), root_z=0.35, root_fy=0.0, root_x=-160.0, thigh_L=(-90.0, -8.0, 0), knee_L=(120.0, 0, 0),
                 thigh_R=(-90.0, 8.0, 0), knee_R=(120.0, 0, 0), shoulder_R=(-150.0, 30.0, 0), shoulder_L=(-150.0, -30.0, 0), burst=0.4)
    flip1 = dict(flip0, root_z=0.2, root_fy=0.0, root_x=-300.0, burst=0.8)
    land = P(thigh_L=(-85.0, -12.0, 0), knee_L=(100.0, 0, 0), thigh_R=(10.0, 12.0, 0), knee_R=(115.0, 0, 0), ankle_R=(40.0, 0, 0),
             hips_z=-0.42, spine=(40.0, 0, 0), head=(36.0, 0, 0), shoulder_L=(-50.0, -20.0, 0), elbow_L=(-4.0, 0, 0),
             shoulder_R=(30.0, 50.0, 0), elbow_R=(-30.0, 0, 0), root_fy=0.0, burst=1.0, root_x=-360.0)
    p = keyed(t, [(0.0, P()), (0.12, raise_), (0.24, sweep0), (0.4, flip0), (0.54, flip1),
                  (0.7, land), (0.88, land), (1.0, dict(P(), root_x=-360.0))])
    if p["root_x"] <= -359.0:
        p["root_x"] = 0.0
    return coat_follow_legs(flutter(p, t, 1.0, 0.9 if 0.45 < t < 0.8 else 0.3))


def a_cast_w_recast(t):
    # Points the tanto at the circle and closes his fist: the eclipse drops.
    point = P(**STANCE)
    point.update(shoulder_R=(-95.0, -5.0, 0), elbow_R=(-4.0, 0, 0), shoulder_L=(-110.0, -30.0, 0), elbow_L=(-20.0, 0, 0), glow=0.8,
                 head=(4.0, 0, 0))
    clench = dict(point, shoulder_L=(-80.0, -25.0, 0), elbow_L=(-70.0, 0, 0), glow=1.0, dark=0.4)
    p = keyed(t, [(0.0, P()), (0.35, point), (0.6, clench), (0.8, clench), (1.0, P())])
    return coat_follow_legs(flutter(p, t, 1.0, 0.4))


def a_cast_e(t):
    # The Lone Wolf: raises his head to the blood moon and howls, arms flung down and back.
    lift = P(head=(-40.0, 0, 0), spine=(-14.0, 0, 0), chest=(-6.0, 0, 0), shoulder_R=(30.0, 40.0, 0), elbow_R=(-10.0, 0, 0),
             shoulder_L=(30.0, -40.0, 0), elbow_L=(-10.0, 0, 0), glow=1.0, dark=0.3)
    howl = dict(lift, head=(-58.0, 0, 0), spine=(-20.0, 0, 0), shoulder_R=(40.0, 55.0, 0), shoulder_L=(40.0, -55.0, 0), dark=0.6)
    p = keyed(t, [(0.0, P()), (0.25, lift), (0.45, howl), (0.8, dict(howl, head=(-52.0, 0, 3.0))), (1.0, P())])
    return coat_follow_legs(flutter(p, t, 1.8, 0.6))


def a_cast_r(t):
    # The Darkness in my Heart: clutches his chest, a black heart shows, cracks, and darkness swallows him.
    hunch = P(spine=(26.0, 0, 0), head=(20.0, 0, 0), shoulder_L=(-70.0, 20.0, 40.0), elbow_L=(-120.0, 0, 0),
              shoulder_R=(-10.0, 50.0, 0), elbow_R=(-30.0, 0, 0), thigh_L=(-20.0, -8.0, 0), knee_L=(30.0, 0, 0), hips_z=-0.06,
              heart=0.4, glow=0.6)
    agony = dict(hunch, spine=(-18.0, 0, 0), head=(-40.0, 0, 0), shoulder_R=(-60.0, 80.0, 0), elbow_R=(-10.0, 0, 0), heart=0.85,
                 glow=1.0, dark=0.6)
    swallow = dict(agony, heart=1.0, dark=1.0, burst=0.7)
    p = keyed(t, [(0.0, P()), (0.3, hunch), (0.55, agony), (0.72, swallow), (1.0, dict(P(), dark=0.7, burst=1.0))])
    return coat_follow_legs(flutter(p, t, 1.6, 0.4))


def a_cast_r_recast(t):
    # Black Wings: a wide lunge, arms flung back as the wings burst out (the wings are drawn in game); then he
    # turns his back to the enemies and slowly sheathes the tanto.
    lunge = P(spine=(40.0, 0, 0), chest=(-10.0, 0, 0), hips_z=-0.18, hips_y=-0.1, thigh_L=(-60.0, -10.0, 0), knee_L=(50.0, 0, 0),
              thigh_R=(40.0, 10.0, 0), knee_R=(70.0, 0, 0), shoulder_R=(50.0, 80.0, 0), elbow_R=(-6.0, 0, 0),
              shoulder_L=(50.0, -80.0, 0), elbow_L=(-6.0, 0, 0), head=(-24.0, 0, 0), glow=1.0, burst=0.6)
    turn = P(spin=180.0, shoulder_R=(-30.0, 10.0, -20.0), elbow_R=(-90.0, 0, 0), wrist_R=(0, 0, 40.0), head=(10.0, 0, 30.0),
             burst=1.0, sheathe=0.3)
    sheathe = dict(turn, shoulder_R=(-10.0, -20.0, -30.0), elbow_R=(-60.0, 0, 0), sheathe=1.0, tanto=0.0)
    p = keyed(t, [(0.0, P()), (0.2, lunge), (0.45, dict(lunge, burst=0.9)), (0.65, turn), (0.88, sheathe), (1.0, dict(sheathe, burst=0.0))])
    if t > 0.85:
        p["tanto"] = 0.0
    return coat_follow_legs(flutter(p, t, 1.0, 0.7 if t < 0.5 else 0.2))


def a_hurt(t):
    hit = P(spine=(-16.0, 0, 6.0), head=(-24.0, 0, 12.0), hips_y=0.05, shoulder_L=(-10.0, -30.0, 0), knee_L=(14.0, 0, 0),
            knee_R=(14.0, 0, 0), hips_z=-0.03, shoulder_R=(-20.0, 40.0, 0))
    p = keyed(t, [(0.0, P()), (0.18, hit), (0.35, hit), (1.0, P())])
    return coat_follow_legs(flutter(p, t, 1.0, 0.2))


def a_stun(t):
    sway = 0.0 if t < 0.4 else math.sin((t - 0.4) / 0.6 * TAU)
    daze = P(spine=(16.0, 0, 6.0 * sway), head=(26.0, 0, 14.0 * sway), shoulder_R=(2.0, 8.0, 0), elbow_R=(-10.0, 0, 0),
             shoulder_L=(0.0, -10.0, 0), elbow_L=(-10.0, 0, 0), hips=(0, 0, 5.0 * sway), knee_L=(16.0, 0, 0), knee_R=(12.0, 0, 0),
             hips_z=-0.03, hips_y=0.02 * sway)
    p = keyed(t, [(0.0, P()), (0.4, daze), (1.0, daze)]) if t < 0.4 else daze
    return coat_follow_legs(flutter(p, t, 0.6, 0.0))


def a_recall(t):
    # Arms crossed, back turned, feathers swirling in and darkness rising.
    if t < 0.3:
        p = keyed(t / 0.3, [(0.0, P()), (1.0, dict(P(**CROSSED), turn=0.5, dark=0.4))])
    else:
        s = math.sin((t - 0.3) / 0.7 * TAU)
        p = dict(P(**CROSSED), turn=0.5, dark=0.6 + 0.3 * s, gather=0.5 + 0.3 * s, glow=0.6 + 0.4 * s)
    return coat_follow_legs(flutter(p, t, 1.4, 0.0))


def a_spawn(t):
    # Reforms out of a storm of feathers, then crosses his arms.
    p = keyed(t, [(0.0, P(burst=1.0, dark=1.0)), (0.25, P(burst=0.6, dark=0.7, glow=1.0)), (0.55, P(glow=0.8, dark=0.2)),
                  (1.0, dict(P(**CROSSED), turn=0.5))])
    return coat_follow_legs(flutter(p, t, 1.4, 0.0))


def a_death(t):
    buckle = P(thigh_L=(-30.0, -6.0, 0), knee_L=(80.0, 0, 0), thigh_R=(-20.0, 6.0, 0), knee_R=(90.0, 0, 0), hips_z=-0.36,
               spine=(30.0, 0, 0), head=(36.0, 0, 0), shoulder_R=(0.0, 20.0, 0), elbow_R=(-10.0, 0, 0),
               shoulder_L=(-70.0, 10.0, 30.0), elbow_L=(-120.0, 0, 0), heart=0.5)
    fall = dict(buckle)
    fall.update(root_y=84.0, root_z=0.12, spine=(10.0, 0, 0), head=(-10.0, 0, 20.0), knee_L=(40.0, 0, 0), knee_R=(50.0, 0, 0),
                hips_z=-0.5, shoulder_R=(-40.0, 70.0, 0), shoulder_L=(20.0, -60.0, 0), heart=0.0, burst=0.8, dark=0.6)
    p = keyed(t, [(0.0, P()), (0.3, buckle), (0.75, fall), (1.0, dict(fall, burst=1.0, dark=0.3))])
    return coat_follow_legs(flutter(p, t, 0.6, 0.0))


K_ANIMS = {
    "idle": (16, a_idle, True), "fidget": (18, a_fidget, False), "walk": (16, a_walk, True), "run": (14, a_run, True),
    "attack": (14, a_attack, False), "attack2": (14, a_attack2, False), "attack_finisher": (24, a_attack_finisher, False),
    "cast_q": (14, a_cast_q, False), "cast_w": (18, a_cast_w, False), "cast_w_recast": (12, a_cast_w_recast, False),
    "cast_e": (16, a_cast_e, False), "cast_r": (16, a_cast_r, False), "cast_r_recast": (16, a_cast_r_recast, False),
    "hurt": (12, a_hurt, False), "stun": (12, a_stun, False), "recall": (16, a_recall, False), "spawn": (16, a_spawn, False),
    "death": (16, a_death, False),
}


def pose_at(fn, t):
    p = fn(t)
    p["fx_t"] = t
    return p


def crimson_rim(s):
    # His own crimson back light: black on black stays readable on any ground.
    rim = bpy.data.objects.new("rim_red", bpy.data.lights.new("rim_red", "SUN"))
    rim.data.energy = 1.5
    rim.data.use_shadow = False
    rim.data.color = (1.0, 0.12, 0.15)
    rim.rotation_euler = (R(-58.0), R(18.0), R(10.0))
    s.collection.objects.link(rim)
    top = bpy.data.objects.new("top_cool", bpy.data.lights.new("top_cool", "SUN"))
    top.data.energy = 0.9
    top.data.use_shadow = False
    top.data.color = (0.75, 0.8, 1.0)
    top.rotation_euler = (R(5.0), R(0.0), R(0.0))
    s.collection.objects.link(top)


def kmain():
    s = reset_scene("ava")      # "ava" adds the shadow catcher
    s.camera.data.ortho_scale = ORTHO["shadow"]
    s.render.resolution_x = s.render.resolution_y = RES
    s.cycles.samples = int(os.environ.get("SHADOW_SAMPLES", "8"))
    crimson_rim(s)
    build_shadow()
    if WHAT.startswith("preview"):
        if WHAT == "preview_face":
            s.camera.data.ortho_scale = 0.9
            s.camera.location = (s.camera.location[0], s.camera.location[1], s.camera.location[2] + 1.85)
        if WHAT == "preview_zoom":
            s.camera.data.ortho_scale = 2.4
            s.camera.location = (s.camera.location[0], s.camera.location[1] + 0.45, s.camera.location[2] + 0.55)
        pdir = os.path.join(OUT, "preview")
        os.makedirs(pdir, exist_ok=True)
        pick = [("idle", 0.0), ("run", 0.25), ("attack", 0.5), ("cast_q", 0.45), ("cast_w", 0.4), ("cast_e", 0.5),
                ("cast_r", 0.6), ("cast_r_recast", 0.35), ("attack_finisher", 0.42)]
        if ONLY:
            pick = [x for x in pick if x[0] in ONLY]
        for name, t in pick:
            for d in (1, 2, 6):
                apply_k(pose_at(K_ANIMS[name][1], t), yaw(d))
                render_to(os.path.join(pdir, "%s_d%d.png" % (name, d)))
        return
    if WHAT == "portrait":
        cam = s.camera
        cam.data.type = "PERSP"
        cam.data.lens = 85.0
        cam.location = (0.75, -3.3, 2.25)
        cam.rotation_euler = (R(80.0), 0, R(13.0))
        s.render.resolution_x = s.render.resolution_y = 192
        for o in s.objects:
            if o.is_shadow_catcher:
                o.hide_render = True
        p = pose_at(a_idle, 0.25)
        p.update(turn=0.0, head=(-4.0, 0, -18.0), glow=0.8)
        apply_k(p, yaw(2) + R(-20.0))
        os.makedirs(os.path.join(OUT, "base"), exist_ok=True)
        render_to(os.path.join(OUT, "base", "portrait.png"))
        return
    base = os.path.join(OUT, "base")
    for name, (n, fn, loop) in K_ANIMS.items():
        if ONLY and name not in ONLY:
            continue
        # Keep the flip and drawn katana inside the canvas without changing world scale.
        width, height = (384, 448) if name == "attack_finisher" else (RES, 384) if name == "cast_w" else (RES, RES)
        s.render.resolution_x, s.render.resolution_y = width, height
        s.camera.data.sensor_fit = "HORIZONTAL"
        s.camera.data.ortho_scale = ORTHO["shadow"] * width / RES
        d_out = os.path.join(base, name)
        os.makedirs(d_out, exist_ok=True)
        for d in range(DIRS):
            for f in range(n):
                t = f / n if loop else f / max(n - 1, 1)
                apply_k(pose_at(fn, t), yaw(d))
                render_to(os.path.join(d_out, "d%d_f%02d.png" % (d, f)))
        print("RENDERED", name, n, "frames x", DIRS)


kmain()
