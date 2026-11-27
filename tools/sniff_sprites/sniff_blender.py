"""Renders Sniff, the Unchained as 8-direction sprite frames (same camera, light and format as Ava and G.).

  blender -b --factory-startup --python tools/sniff_sprites/sniff_blender.py -- <out dir> <base|red|black|preview|portrait> [anim,anim...]
Frames go to <out dir>/<version>/<anim>/d<dir>_f<frame>.png (320 px). tools/sniff_sprites/pack.py makes the sheets.
A slim hooded archer: long hooded cloak, scarf mask, glowing eyes, a recurve bow, a quiver, and broken shackles
with dangling chain links on both wrists. "base" is mostly blue; "red" is crimson with blue trim and crackling
lightning; "black" is near-black with blue trim, drifting shadow smoke and a dagger for melee.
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
from mathutils import Vector  # noqa: E402

OUT = argv[0] if argv else os.path.join(os.environ.get("TEMP", "/tmp"), "sniff_render")
WHAT = argv[1] if len(argv) > 1 else "preview"
ONLY = [a for a in argv[2].split(",") if a] if len(argv) > 2 else []

J.clear()
FX.clear()
RES = 320
ORTHO["sniff"] = 3.3

PALETTES = {
    "base": {"main": (0.045, 0.14, 0.52), "dark": (0.02, 0.05, 0.2), "inner": (0.07, 0.2, 0.6), "trim": (0.62, 0.74, 0.95),
             "glow": (0.2, 0.5, 1.0), "eye": (0.45, 0.75, 1.0), "accent": (0.1, 0.3, 0.9)},
    "red": {"main": (0.42, 0.025, 0.05), "dark": (0.16, 0.012, 0.03), "inner": (0.06, 0.16, 0.55), "trim": (0.25, 0.45, 0.95),
            "glow": (1.0, 0.22, 0.12), "eye": (1.0, 0.45, 0.3), "accent": (0.1, 0.3, 0.9)},
    "black": {"main": (0.022, 0.022, 0.035), "dark": (0.01, 0.01, 0.016), "inner": (0.05, 0.12, 0.45), "trim": (0.16, 0.3, 0.8),
              "glow": (0.42, 0.32, 1.0), "eye": (0.6, 0.5, 1.0), "accent": (0.12, 0.25, 0.8)},
}
VERSION = WHAT.split("_")[-1] if WHAT.split("_")[-1] in PALETTES else "base"

BASE.clear()
BASE.update({
    "hips": (0.0, 0.0, 0.0), "spine": (5.0, 0.0, 0.0), "chest": (2.0, 0.0, 0.0), "head": (4.0, 0.0, 0.0),
    "shoulder_L": (-14.0, -12.0, 0.0), "elbow_L": (-30.0, 0.0, 0.0), "wrist_L": (0.0, 0.0, 0.0),
    "shoulder_R": (-8.0, 12.0, 0.0), "elbow_R": (-24.0, 0.0, 0.0), "wrist_R": (0.0, 0.0, 0.0),
    "thigh_L": (-3.0, -4.0, 0.0), "knee_L": (6.0, 0.0, 0.0), "ankle_L": (-3.0, 0.0, 0.0),
    "thigh_R": (3.0, 4.0, 0.0), "knee_R": (6.0, 0.0, 0.0), "ankle_R": (-9.0, 0.0, 0.0),
    "cape1": (8.0, 0.0, 0.0), "cape2": (4.0, 0.0, 0.0), "cape3": (3.0, 0.0, 0.0),
    "chain_L": (0.0, 0.0, 0.0), "chain_R": (0.0, 0.0, 0.0),
    "bow": (90.0, 0.0, 0.0), "draw": 0.0, "arrow": 0.0, "arrow_glow": 0.0, "dagger": 0.0,
    "hips_z": 0.0, "hips_y": 0.0, "root_x": 0.0, "root_y": 0.0, "root_z": 0.0, "spin": 0.0,
    "glow": 0.0, "aura": 0.0, "orb": 0.0, "burst": 0.0, "trail": 0.0, "fx_t": 0.0,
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

def curve_tube(name, pts, parent, m, radius):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 3
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for i, p in enumerate(pts):
        sp.points[i].co = (p[0], p[1], p[2], 1.0)
    o = bpy.data.objects.new(name, cu)
    bpy.context.scene.collection.objects.link(o)
    o.parent = parent
    o.data.materials.append(m)
    return o


def stretch(o, a, b, thick):
    """A unit cylinder/cube `o` (depth 1 along z) placed from a to b (parent space)."""
    a, b = Vector(a), Vector(b)
    d = b - a
    o.location = (a + b) * 0.5
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized()) if d.length > 1e-6 else (1, 0, 0, 0)
    o.scale = (thick, thick, max(d.length, 1e-4))


def build_sniff():
    pal = PALETTES[VERSION]
    main = mat("s_main", pal["main"], 0.0, 0.75, sheen=0.25)
    dark = mat("s_dark", pal["dark"], 0.0, 0.8)
    inner = mat("s_inner", pal["inner"], 0.0, 0.7, sheen=0.2)
    trim = mat("s_trim", pal["trim"], 0.7, 0.3)
    leather = mat("s_leather", (0.07, 0.05, 0.045), 0.0, 0.6)
    leather_lt = mat("s_leather_lt", (0.16, 0.11, 0.08), 0.0, 0.55)
    skin = mat("s_skin", (0.74, 0.56, 0.47), 0.0, 0.5)
    iron = mat("s_iron", (0.32, 0.32, 0.35), 0.9, 0.35)
    wood = mat("s_wood", (0.18, 0.1, 0.06), 0.0, 0.5, coat=0.3)
    string = mat("s_string", (0.85, 0.85, 0.8), 0.0, 0.5)
    glow = mat("s_glow", pal["glow"], 0.0, 0.4, emit=pal["glow"], strength=1.5)
    glow_soft = mat("s_glow_soft", pal["glow"], 0.0, 0.4, emit=pal["glow"], strength=0.9, alpha=0.7)
    eye = mat("s_eye", pal["eye"], 0.0, 0.4, emit=pal["eye"], strength=5.0)
    vest = mat("s_vest", tuple(0.5 * a + 0.5 * b for a, b in zip(pal["dark"], (0.09, 0.07, 0.06))), 0.1, 0.55)
    steel = mat("s_steel", (0.6, 0.62, 0.68), 0.95, 0.2)
    smoke = mat("s_smoke", (0.05, 0.04, 0.1), 0.0, 1.0, emit=(0.12, 0.08, 0.35), strength=0.25, alpha=0.28)
    spark = mat("s_spark", (0.9, 0.2, 0.1), 0.0, 0.4, emit=(1.0, 0.3, 0.12), strength=2.2)
    spark_b = mat("s_spark_b", (0.3, 0.5, 1.0), 0.0, 0.4, emit=(0.3, 0.55, 1.0), strength=2.2)

    root = J["root"] = empty("root")
    hips = J["hips"] = empty("hips", (0, 0, 0.98), root)
    part("cube", "pelvis", (0.27, 0.18, 0.15), (0, 0, 0), hips, dark, subd=2)
    part("cyl", "belt", (0.31, 0.22, 0.055), (0, 0, 0.06), hips, leather, subd=1)
    part("cube", "buckle", (0.06, 0.02, 0.05), (0, -0.11, 0.06), hips, trim, bev=0.008)
    FX["belt_gem"] = part("sphere", "belt_gem", (0.03, 0.02, 0.03), (0, -0.125, 0.06), hips, glow, verts=12)
    part("cube", "pouch", (0.07, 0.05, 0.07), (0.13, -0.06, 0.0), hips, leather_lt, bev=0.01)
    # Dagger sheath on the right hip (the dagger itself is in the hand only for Black's melee stab).
    part("cube", "sheath", (0.035, 0.05, 0.22), (-0.15, 0.0, -0.07), hips, leather, rot=(0, -12, 0), bev=0.008)
    part("cube", "loin", (0.17, 0.02, 0.36), (0, -0.12, -0.15), hips, main, rot=(-5, 0, 0), bev=0.006)
    part("cube", "loin_trim", (0.17, 0.025, 0.03), (0, -0.125, -0.32), hips, trim)

    spine = J["spine"] = empty("spine", (0, 0, 0.08), hips)
    part("cube", "abdomen", (0.25, 0.17, 0.17), (0, 0, 0.07), spine, dark, subd=2)
    chest = J["chest"] = empty("chest", (0, 0, 0.17), spine)
    part("cube", "tunic", (0.34, 0.22, 0.28), (0, 0, 0.1), chest, vest, subd=2)
    part("cube", "collar", (0.3, 0.2, 0.07), (0, 0.0, 0.23), chest, main, subd=2)
    part("cube", "tunic_trim", (0.035, 0.235, 0.26), (0, 0, 0.1), chest, trim, bev=0.005)
    part("cube", "strap", (0.05, 0.24, 0.42), (0, 0, 0.1), chest, leather, rot=(0, 38, 0), bev=0.006)
    FX["chest_rune"] = part("cube", "chest_rune", (0.04, 0.02, 0.1), (0.07, -0.115, 0.12), chest, glow, rot=(0, 20, 0))
    # Quiver on the back with fletchings.
    qv = empty("quiver", (0.07, 0.15, 0.08), chest, rot=(14, 0, -18))
    part("cyl", "quiver_m", (0.09, 0.09, 0.42), (0, 0, 0), qv, leather_lt, verts=16)
    part("torus", "quiver_rim", (0.1, 0.1, 0.06), (0, 0, 0.2), qv, trim, r2=0.12, verts=16)
    for i, (x, y) in enumerate(((0.02, 0.0), (-0.02, 0.02), (0.0, -0.025))):
        part("cyl", "shaft%d" % i, (0.01, 0.01, 0.12), (x, y, 0.26), qv, wood, verts=6)
        part("cube", "fletch%d" % i, (0.004, 0.035, 0.06), (x, y, 0.3), qv, inner)

    neck = empty("neck", (0, 0, 0.24), chest)
    part("cyl", "neckm", (0.085, 0.085, 0.1), (0, 0, 0.03), neck, skin)
    head = J["head"] = empty("head", (0, 0, 0.07), neck)
    head.scale = (1.1, 1.1, 1.1)
    part("sphere", "face", (0.18, 0.2, 0.23), (0, -0.005, 0.1), head, skin)
    # Scarf mask over the lower face, hood over the head (open at the front).
    part("sphere", "mask", (0.19, 0.18, 0.1), (0, -0.025, 0.035), head, dark)
    part("sphere", "hood", (0.25, 0.27, 0.27), (0, 0.035, 0.14), head, main, subd=1)
    part("torus", "hood_rim", (0.2, 0.08, 0.24), (0, -0.075, 0.12), head, trim, rot=(90, 0, 0), r2=0.05, verts=24)
    part("cone", "hood_tip", (0.1, 0.08, 0.16), (0, 0.17, 0.12), head, main, rot=(-118, 0, 0), r2=0.0, verts=16)
    part("sphere", "eye_L", (0.035, 0.018, 0.014), (0.045, -0.098, 0.11), head, eye, verts=12)
    part("sphere", "eye_R", (0.035, 0.018, 0.014), (-0.045, -0.098, 0.11), head, eye, verts=12)

    for side, sx in (("L", 1.0), ("R", -1.0)):
        sh = J["shoulder_" + side] = empty("shoulder_" + side, (0.19 * sx, 0, 0.17), chest)
        part("sphere", "shoulderm_" + side, (0.14, 0.15, 0.12), (0.02 * sx, 0, 0.01), sh, main, subd=1)
        if side == "L":
            part("sphere", "pauldron_L", (0.17, 0.18, 0.1), (0.04, 0, 0.05), sh, leather_lt, subd=1)
            part("torus", "ptrim_L", (0.16, 0.17, 0.08), (0.04, 0, 0.03), sh, trim, r2=0.06)
        part("cyl", "upperarm_" + side, (0.085, 0.085, 0.27), (0, 0, -0.13), sh, dark)
        el = J["elbow_" + side] = empty("elbow_" + side, (0, 0, -0.27), sh)
        part("sphere", "elbowm_" + side, (0.085, 0.085, 0.08), (0, 0, 0), el, dark)
        part("cone", "bracer_" + side, (0.095, 0.095, 0.2), (0, 0, -0.13), el, leather, r2=0.8)
        wr = J["wrist_" + side] = empty("wrist_" + side, (0, 0, -0.24), el)
        part("sphere", "hand_" + side, (0.075, 0.07, 0.09), (0, 0, -0.03), wr, leather)
        # Broken shackle with a few dangling links.
        part("torus", "shackle_" + side, (0.12, 0.12, 0.12), (0, 0, 0.04), wr, iron, r2=0.2, verts=20)
        ch = J["chain_" + side] = empty("chain_" + side, (0.05 * sx, 0.0, 0.03), wr)
        for k in range(4):
            part("torus", "link%d_%s" % (k, side), (0.045, 0.03, 0.045), (0.0, 0.0, -0.035 * k), ch, iron,
                 rot=(90 if k % 2 else 0, 0, 90 if k % 2 else 0), r2=0.28, verts=12)
        th = J["thigh_" + side] = empty("thigh_" + side, (0.095 * sx, 0, -0.04), hips)
        part("cyl", "thighm_" + side, (0.13, 0.13, 0.44), (0, 0, -0.21), th, dark)
        kn = J["knee_" + side] = empty("knee_" + side, (0, 0, -0.44), th)
        part("sphere", "kneem_" + side, (0.11, 0.11, 0.1), (0, -0.02, 0), kn, leather)
        part("cone", "boot_" + side, (0.12, 0.12, 0.42), (0, 0, -0.2), kn, leather, r2=0.8)
        part("torus", "bootcuff_" + side, (0.13, 0.13, 0.06), (0, 0, -0.03), kn, main, r2=0.15)
        an = J["ankle_" + side] = empty("ankle_" + side, (0, 0, -0.43), kn)
        part("cube", "foot_" + side, (0.1, 0.22, 0.08), (0, -0.04, -0.01), an, leather, subd=2)

    # Long cloak from the shoulders: three curved segments, blue lining inside.
    def cape_seg(name, parent, w0, w1, h):
        verts = []
        cols = 9
        for z, w in ((0.0, w0), (-h, w1)):
            for k in range(cols):
                u = k / (cols - 1.0) - 0.5
                # Rounded around the back, the edges curling forward a little.
                verts.append((u * w, 0.17 * (1.0 - (2.0 * u) ** 2) - 0.04 * (2.0 * u) ** 4, z))
        faces = [(i, i + 1, i + cols + 1, i + cols) for i in range(cols - 1)]
        o = poly(name, verts, faces, parent, main, solidify=0.016)
        o.data.materials.append(inner)
        o.modifiers["solid"].material_offset = 1
        sub = o.modifiers.new("subd", "SUBSURF")
        sub.levels = sub.render_levels = 1
        return o
    c1 = J["cape1"] = empty("cape1", (0, 0.11, 0.25), chest)
    cape_seg("capem1", c1, 0.36, 0.4, 0.4)
    c2 = J["cape2"] = empty("cape2", (0, 0, -0.4), c1)
    cape_seg("capem2", c2, 0.4, 0.44, 0.36)
    c3 = J["cape3"] = empty("cape3", (0, 0, -0.36), c2)
    cape_seg("capem3", c3, 0.44, 0.46, 0.22)
    part("cube", "capehem", (0.44, 0.03, 0.03), (0, 0.11, -0.22), c3, trim)
    FX["cape_rune"] = part("cube", "cape_rune", (0.22, 0.012, 0.025), (0, 0.19, -0.16), c3, glow)

    # Recurve bow in the left hand. Bow space: grip at the origin, limbs along +-z, belly toward -y.
    bw = FX["bow"] = empty("bow", (0, 0, -0.05), J["wrist_L"])
    pts = []
    for k in range(15):
        u = k / 14.0 * 2.0 - 1.0           # -1 .. 1 along the bow
        z = 0.62 * u
        y = 0.13 * (1.0 - u * u) - 0.06 * abs(u) ** 6   # deep curve, tips curling back (recurve)
        pts.append((0.0, -y, z))
    curve_tube("bow_limb", pts, bw, wood, 0.018)
    part("cyl", "bow_grip", (0.03, 0.03, 0.13), (0, -0.13, 0), bw, leather_lt, verts=12)
    for sz in (1.0, -1.0):
        part("sphere", "bow_tip", (0.03, 0.03, 0.03), (0, 0.0, 0.62 * sz), bw, trim, verts=10)
        part("cube", "bow_inlay", (0.01, 0.012, 0.18), (0, -0.115, 0.22 * sz), bw, glow, rot=(-22 * sz, 0, 0))
    FX["bow_tip_t"] = (0.0, 0.0, 0.62)
    FX["bow_tip_b"] = (0.0, 0.0, -0.62)
    FX["string_t"] = part("cyl", "string_t", (1, 1, 1), (0, 0, 0), bw, string, verts=6)
    FX["string_b"] = part("cyl", "string_b", (1, 1, 1), (0, 0, 0), bw, string, verts=6)
    ar = FX["arrow"] = empty("arrow", (0, 0, 0), bw)
    part("cyl", "arrow_shaft", (0.012, 0.012, 1.0), (0, 0, 0.5), ar, wood, verts=8)
    FX["arrow_head"] = part("cone", "arrow_head", (0.035, 0.035, 0.08), (0, 0, 1.02), ar, steel, r2=0.0, verts=8)
    FX["arrow_glow"] = part("sphere", "arrow_glow", (0.12, 0.12, 0.12), (0, 0, 1.0), ar, glow_soft)
    part("cube", "arrow_fletch", (0.005, 0.05, 0.09), (0, 0, 0.06), ar, inner)

    # Black's dagger, in the right hand (blade along -y of the wrist).
    dg = FX["dagger"] = empty("dagger", (0, 0, -0.06), J["wrist_R"])
    part("cyl", "dg_grip", (0.03, 0.03, 0.1), (0, 0.03, 0), dg, leather, rot=(90, 0, 0), verts=10)
    part("cube", "dg_guard", (0.16, 0.03, 0.03), (0, -0.03, 0), dg, trim, bev=0.006)
    part("cube", "dg_blade", (0.05, 0.3, 0.012), (0, -0.19, 0), dg, steel, bev=0.004)
    part("cube", "dg_edge", (0.012, 0.28, 0.014), (0, -0.19, 0), dg, glow)

    FX["orb"] = part("sphere", "orb", (0.16, 0.16, 0.16), (0, 0, -0.12), J["wrist_R"], glow)
    FX["burst"] = part("torus", "sburst", (1.0, 1.0, 1.0), (0, 0, 0.03), root, glow, r2=0.025, verts=48)

    # Version particles: crackling lightning (red), drifting smoke (black), sparkling motes (base and accents).
    rnd = random.Random(11)
    PS["spark"] = [(part("cube", "spk%d" % i, (1, 1, 1), (0, 0, 0), root, spark if i % 3 else spark_b), [rnd.random() for _ in range(6)])
                   for i in range(48)] if VERSION == "red" else []
    PS["smoke"] = [(part("sphere", "smk%d" % i, (1, 1, 1), (0, 0, 0), root, smoke, verts=10), [rnd.random() for _ in range(6)])
                   for i in range(30)] if VERSION == "black" else []
    PS["mote"] = [(part("sphere", "mote%d" % i, (1, 1, 1), (0, 0, 0), root, glow, verts=8), [rnd.random() for _ in range(6)])
                  for i in range(30)]


PS = {}


def apply_particles(p):
    t = p["fx_t"]
    aura = p["aura"]
    # Red: short lightning crackles close around the body and the hands (each one a little zigzag of 2 segments).
    pool = PS["spark"]
    n = int(len(pool) * min(0.12 + 0.6 * aura, 0.8)) if pool else 0
    for i, (o, r) in enumerate(pool):
        o.hide_render = i >= n
        if i >= n:
            continue
        rr = random.Random(int(r[0] * 1e6) + int(t * 40) * 7919 + (i // 2) * 31)
        a = TAU * rr.random()
        rad = 0.18 + 0.22 * rr.random() + 0.15 * aura
        z = 0.35 + 1.25 * rr.random()
        bend = 1.0 if i % 2 else -1.0
        o.location = (math.cos(a) * rad + 0.03 * bend, math.sin(a) * rad, z + 0.03 * bend)
        o.rotation_euler = (rr.uniform(-0.6, 0.6) + 0.7 * bend, rr.uniform(-0.6, 0.6), a)
        s = 0.007 + 0.006 * aura
        o.scale = (s, s, 0.05 + 0.05 * rr.random())
    # Black: dark smoke curling up from the feet (loops at t = 1).
    pool = PS["smoke"]
    n = int(len(pool) * min(0.4 + aura, 1.0)) if pool else 0
    for i, (o, r) in enumerate(pool):
        o.hide_render = i >= n
        if i >= n:
            continue
        h = (r[0] + t * (1 + i % 2)) % 1.0
        a = TAU * r[1] + 1.4 * h
        rad = 0.15 + 0.3 * r[2] + 0.3 * h
        o.location = (math.cos(a) * rad, math.sin(a) * rad, 0.15 + (0.9 + 0.8 * aura) * h)
        s = (0.1 + 0.12 * r[3]) * (0.5 + 1.0 * h) * (1.0 - h) ** 0.6
        o.scale = (s, s, s * 0.85)
    # Glowing motes rising while he channels power (glow), every version.
    pool = PS["mote"]
    g = p["glow"]
    n = int(len(pool) * min(g, 1.0)) if g > 0.1 else 0
    for i, (o, r) in enumerate(pool):
        o.hide_render = i >= n
        if i >= n:
            continue
        h = (r[0] + t * (1 + i % 2)) % 1.0
        a = TAU * r[1] - 1.8 * h
        rad = 0.3 + 0.45 * r[2]
        o.location = (math.cos(a) * rad, math.sin(a) * rad, 0.2 + 1.8 * h)
        s = (0.012 + 0.02 * r[3]) * (1.0 - h) ** 0.5
        o.scale = (s, s, s)


def apply_s(p, yaw):
    root = J["root"]
    root.rotation_euler = (R(p["root_x"]), R(p["root_y"]), yaw + R(p["spin"]))
    root.location = (0, 0, p["root_z"])
    J["hips"].location = (0, p["hips_y"], 0.98 + p["hips_z"])
    for k, v in p.items():
        if k in J and isinstance(v, tuple):
            J[k].rotation_euler = (R(v[0]), R(v[1]), R(v[2]))
    bw = FX["bow"]
    bw.rotation_euler = tuple(R(a) for a in p["bow"])
    # Bow string: from both tips to the nock point, pulled toward the right hand by "draw".
    bpy.context.view_layer.update()
    rest = Vector((0.0, 0.0, 0.0))
    hand = bw.matrix_world.inverted() @ (J["wrist_R"].matrix_world @ Vector((0, 0, -0.05)))
    nock = rest.lerp(hand, clamp(p["draw"]))
    stretch(FX["string_t"], FX["bow_tip_t"], nock, 0.006)
    stretch(FX["string_b"], FX["bow_tip_b"], nock, 0.006)
    ar = FX["arrow"]
    show_arrow = p["arrow"] > 0.5
    for c in ar.children:
        c.hide_render = not show_arrow
    if show_arrow:
        front = Vector((0.0, -0.2, 0.0))
        d = front - nock
        ar.location = nock
        ar.rotation_mode = "QUATERNION"
        ar.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized()) if d.length > 1e-4 else (1, 0, 0, 0)
        ar.scale = (1.0, 1.0, max(d.length + 0.12, 0.5))
        FX["arrow_glow"].hide_render = p["arrow_glow"] < 0.1
        FX["arrow_glow"].scale = (0.12 * (0.5 + p["arrow_glow"]),) * 3
    for c in FX["dagger"].children:
        c.hide_render = p["dagger"] < 0.5
    for c in bw.children:
        if c.name.startswith(("bow_", "string_")):
            c.hide_render = p["dagger"] > 0.5 and False
    o = max(p["orb"], 0.001)
    FX["orb"].scale = (0.16 * o,) * 3
    FX["orb"].hide_render = p["orb"] < 0.03
    b = p["burst"]
    FX["burst"].hide_render = b < 0.02
    FX["burst"].scale = (0.3 + 1.4 * b, 0.3 + 1.4 * b, 1.0)
    for k in ("belt_gem", "chest_rune", "cape_rune"):
        FX[k].hide_render = False
    apply_particles(p)


# ------------------------------------------------------------- animation ---

def legs(p, amp, knee_amp, lean, bob, phase):
    s, c = math.sin(phase), math.cos(phase)
    p.update({
        "thigh_L": (-amp * s - 4.0, -4.0, 0.0), "thigh_R": (amp * s - 4.0, 4.0, 0.0),
        "knee_L": (6.0 + knee_amp * max(0.0, c) ** 1.3, 0.0, 0.0), "knee_R": (6.0 + knee_amp * max(0.0, -c) ** 1.3, 0.0, 0.0),
        "hips": (0.0, 0.0, 7.0 * s), "spine": (lean, 0.0, 0.0), "chest": (2.0, 0.0, -6.0 * s), "hips_z": -bob * abs(s),
    })
    p["ankle_L"] = (-0.55 * (p["thigh_L"][0] + p["knee_L"][0]), 0.0, 0.0)
    p["ankle_R"] = (-0.55 * (p["thigh_R"][0] + p["knee_R"][0]), 0.0, 0.0)
    return p


def cape(p, base, amp, ph):
    p.update(cape1=(base + amp * math.sin(ph), 0, 0), cape2=(base * 0.45 + amp * math.sin(ph - 0.8), 0, 0),
             cape3=(base * 0.35 + amp * 1.2 * math.sin(ph - 1.6), 0, 0),
             chain_L=(8.0 * math.sin(ph * 2 + 0.4), 0, 6.0 * math.sin(ph)), chain_R=(8.0 * math.sin(ph * 2 + 1.4), 0, 6.0 * math.sin(ph + 1)))
    return p


def a_idle(t):
    ph = t * TAU
    s = math.sin(ph)
    p = P(spine=(5.0 + 1.5 * s, 0, 0), head=(4.0 - 1.2 * s, 0, 3.0 * math.sin(ph + 1)), hips_z=0.006 * s,
          shoulder_L=(-14.0 + 2.0 * s, -12.0, 0), shoulder_R=(-8.0 + 2.0 * math.sin(ph + 0.6), 12.0, 0))
    return cape(p, 8.0, 2.0, ph)


def a_fidget(t):
    # Spins the bow in his hand and checks the quiver.
    spin_bow = P(shoulder_L=(-55.0, -20.0, 0), elbow_L=(-70.0, 0, 0), bow=(90.0, 0.0, 180.0), head=(10.0, 0, 18.0))
    check = P(shoulder_R=(-150.0, 40.0, 0), elbow_R=(-120.0, 0, 0), head=(-4.0, 0, -28.0), chest=(2.0, 0, -12.0))
    return keyed(t, [(0.0, P()), (0.25, spin_bow), (0.45, dict(spin_bow, bow=(90.0, 0.0, 360.0))), (0.7, check), (1.0, P())])


def a_walk(t):
    ph = t * TAU
    p = legs(P(), 26.0, 38.0, 7.0, 0.03, ph)
    s = math.sin(ph)
    p.update(shoulder_R=(-8.0 - 20.0 * s, 12.0, 0), shoulder_L=(-14.0 + 16.0 * s, -12.0, 0), head=(4.0, 0, -4.0 * s))
    return cape(p, 14.0, 5.0, 2 * ph)


def a_run(t):
    ph = t * TAU
    p = legs(P(), 44.0, 82.0, 16.0, 0.06, ph)
    s = math.sin(ph)
    p.update(shoulder_R=(-10.0 - 45.0 * s, 16.0, 0), elbow_R=(-70.0, 0, 0), shoulder_L=(-25.0 + 30.0 * s, -14.0, 0),
             elbow_L=(-50.0, 0, 0), head=(-4.0, 0, -6.0 * s), hips_z=0.03 - 0.07 * abs(s))
    return cape(p, 34.0, 6.0, 2 * ph)


# Archery: the body turns side-on (chest z), the bow arm points at the target, the right hand draws to the cheek.
AIM = dict(chest=(0.0, 0.0, -38.0), hips=(0, 0, -14.0), spine=(6.0, 0, 0), head=(4.0, 0, 34.0),
           shoulder_L=(-90.0, -38.0, 0.0), elbow_L=(-4.0, 0, 0), bow=(90.0, 0.0, -10.0),
           thigh_L=(-14.0, -8.0, 0), knee_L=(14.0, 0, 0), thigh_R=(12.0, 8.0, 0), knee_R=(10.0, 0, 0), hips_z=-0.03)


def a_attack(t):
    nock = P(**AIM)
    nock.update(shoulder_R=(-80.0, -30.0, 0), elbow_R=(-60.0, 0, 0), draw=0.15, arrow=1.0)
    full = dict(nock)
    full.update(shoulder_R=(-95.0, 55.0, 0), elbow_R=(-140.0, 0, 0), draw=1.0, arrow=1.0)
    loose = dict(full)
    loose.update(draw=0.0, arrow=0.0, shoulder_R=(-100.0, 75.0, 0), elbow_R=(-100.0, 0, 0), chest=(-2.0, 0, -42.0))
    return keyed(t, [(0.0, P()), (0.18, nock), (0.46, full), (0.5, loose), (0.68, loose), (1.0, P())])


def a_attack_finisher(t):
    # Black's dagger: a quick reverse-grip stab with the right hand, bow lowered.
    wind = P(dagger=1.0, shoulder_R=(-40.0, 50.0, 0), elbow_R=(-110.0, 0, 0), chest=(0, 0, 28.0), hips=(0, 0, 10.0),
             spine=(8.0, 0, 0), thigh_R=(16.0, 6.0, 0), knee_R=(20.0, 0, 0), glow=0.3, aura=0.4)
    stab = P(dagger=1.0, shoulder_R=(-95.0, -10.0, 0), elbow_R=(-4.0, 0, 0), chest=(6.0, 0, -24.0), hips=(0, 0, -10.0),
             spine=(18.0, 0, 0), thigh_L=(-34.0, -8.0, 0), knee_L=(36.0, 0, 0), hips_y=-0.08, hips_z=-0.08, aura=0.8)
    after = dict(stab)
    after.update(shoulder_R=(-80.0, 10.0, 0), elbow_R=(-30.0, 0, 0))
    return keyed(t, [(0.0, P(dagger=1.0)), (0.3, wind), (0.45, stab), (0.62, after), (1.0, P(dagger=1.0))])


def a_cast_q(t):
    # Pierce: a big glowing shot, drawn longer and deeper.
    nock = P(**AIM)
    nock.update(shoulder_R=(-80.0, -30.0, 0), elbow_R=(-60.0, 0, 0), draw=0.2, arrow=1.0, arrow_glow=0.4, glow=0.4)
    full = dict(nock)
    full.update(shoulder_R=(-98.0, 62.0, 0), elbow_R=(-145.0, 0, 0), draw=1.15, arrow_glow=1.2, glow=1.0, aura=0.8,
                hips_z=-0.07, knee_L=(24.0, 0, 0), knee_R=(20.0, 0, 0), cape1=(22.0, 0, 0))
    loose = dict(full)
    loose.update(draw=0.0, arrow=0.0, arrow_glow=0.0, shoulder_R=(-110.0, 85.0, 0), elbow_R=(-90.0, 0, 0), chest=(-4.0, 0, -46.0),
                 burst=0.3, aura=1.0, hips_y=0.05, cape1=(24.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.15, nock), (0.6, full), (0.64, loose), (0.8, dict(loose, burst=0.0, glow=0.4)), (1.0, P())])


def a_cast_w(t):
    # Mind: raises the right hand, gathers an orb, flings it toward the target point.
    gather = P(shoulder_R=(-160.0, 20.0, 0), elbow_R=(-30.0, 0, 0), orb=0.7, glow=0.8, aura=0.6, spine=(-6.0, 0, 0), head=(-14.0, 0, 0),
               shoulder_L=(-40.0, -30.0, 0), cape1=(14.0, 0, 0))
    fling = P(shoulder_R=(-80.0, -10.0, 0), elbow_R=(-6.0, 0, 0), orb=1.1, glow=1.0, aura=0.9, spine=(16.0, 0, 0), chest=(4.0, 0, 18.0),
              thigh_L=(-22.0, -6.0, 0), knee_L=(24.0, 0, 0), hips_y=-0.05)
    after = dict(fling)
    after.update(orb=0.0, glow=0.5)
    return keyed(t, [(0.0, P()), (0.35, gather), (0.55, dict(gather, orb=1.0)), (0.68, fling), (0.74, after), (1.0, P())])


def a_cast_e(t):
    # Dodge: a low, fast lunge with the cloak streaming behind.
    crouch = P(spine=(30.0, 0, 0), thigh_L=(-50.0, -8.0, 0), knee_L=(70.0, 0, 0), thigh_R=(20.0, 8.0, 0), knee_R=(40.0, 0, 0),
               hips_z=-0.2, shoulder_R=(30.0, 30.0, 0), shoulder_L=(20.0, -30.0, 0), elbow_L=(-30.0, 0, 0), aura=0.7, glow=0.5)
    dash = P(spine=(42.0, 0, 0), hips_y=-0.15, thigh_L=(-60.0, -8.0, 0), knee_L=(40.0, 0, 0), thigh_R=(40.0, 8.0, 0), knee_R=(70.0, 0, 0),
             hips_z=-0.14, shoulder_R=(50.0, 30.0, 0), shoulder_L=(40.0, -30.0, 0), cape1=(48.0, 0, 0), cape2=(22.0, 0, 0),
             cape3=(12.0, 0, 0), aura=1.0, glow=0.8, head=(-20.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.2, crouch), (0.45, dash), (0.8, dict(dash, cape1=(36.0, 0, 0))), (1.0, P())])


def a_cast_r(t):
    # Complaints: crouches, gathers, then throws both arms out in a burst all around him.
    crouch = P(spine=(26.0, 0, 0), head=(-6.0, 0, 0), thigh_L=(-45.0, -8.0, 0), knee_L=(70.0, 0, 0), thigh_R=(-10.0, 8.0, 0),
               knee_R=(60.0, 0, 0), ankle_L=(-25.0, 0, 0), ankle_R=(-40.0, 0, 0), hips_z=-0.24,
               shoulder_R=(-40.0, 50.0, 0), elbow_R=(-100.0, 0, 0), shoulder_L=(-40.0, -50.0, 0), elbow_L=(-100.0, 0, 0),
               glow=1.0, aura=1.0, cape1=(4.0, 0, 0))
    out = P(spine=(-10.0, 0, 0), head=(-18.0, 0, 0), shoulder_R=(-100.0, 80.0, 0), elbow_R=(-6.0, 0, 0),
            shoulder_L=(-100.0, -80.0, 0), elbow_L=(-6.0, 0, 0), glow=1.0, aura=1.0, burst=1.0, root_z=0.08,
            cape1=(24.0, 0, 0), cape2=(12.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.35, crouch), (0.6, dict(out, burst=0.3)), (0.75, out), (1.0, P(glow=0.2))])


def a_hurt(t):
    hit = P(spine=(-16.0, 0, 6.0), head=(-22.0, 0, 10.0), hips_y=0.05, shoulder_L=(-10.0, -30.0, 0), knee_L=(14.0, 0, 0),
            knee_R=(14.0, 0, 0), hips_z=-0.03, shoulder_R=(-20.0, 40.0, 0))
    return keyed(t, [(0.0, P()), (0.18, hit), (0.35, hit), (1.0, P())])


def a_stun(t):
    sway = 0.0 if t < 0.4 else math.sin((t - 0.4) / 0.6 * TAU)
    daze = P(spine=(16.0, 0, 6.0 * sway), head=(24.0, 0, 14.0 * sway), shoulder_R=(2.0, 8.0, 0), elbow_R=(-10.0, 0, 0),
             shoulder_L=(0.0, -10.0, 0), elbow_L=(-10.0, 0, 0), hips=(0, 0, 5.0 * sway), knee_L=(16.0, 0, 0), knee_R=(12.0, 0, 0),
             hips_z=-0.03, hips_y=0.02 * sway, bow=(60.0, 0.0, 0.0))
    return keyed(t, [(0.0, P()), (0.4, daze), (1.0, daze)]) if t < 0.4 else daze


KNEEL = P(thigh_L=(-85.0, -6.0, 0), knee_L=(88.0, 0, 0), ankle_L=(-6.0, 0, 0), thigh_R=(12.0, 8.0, 0), knee_R=(112.0, 0, 0),
          ankle_R=(40.0, 0, 0), hips_z=-0.42, spine=(12.0, 0, 0), head=(24.0, 0, 0), shoulder_L=(-40.0, -10.0, 0),
          elbow_L=(-60.0, 0, 0), bow=(90.0, 0.0, 0.0), shoulder_R=(-60.0, 10.0, 0), elbow_R=(-90.0, 0, 0),
          cape1=(30.0, 0, 0), cape2=(40.0, 0, 0), cape3=(20.0, 0, 0))


def a_recall(t):
    if t < 0.3:
        return keyed(t / 0.3, [(0.0, P()), (1.0, KNEEL)])
    s = math.sin((t - 0.3) / 0.7 * TAU)
    p = dict(KNEEL)
    p.update(spine=(12.0 + 2.0 * s, 0, 0), glow=0.6 + 0.3 * s, aura=0.6, orb=0.5 + 0.2 * s, burst=0.3 + 0.15 * s)
    return p


def a_spawn(t):
    pose = P(shoulder_L=(-90.0, -38.0, 0), elbow_L=(-4.0, 0, 0), chest=(0, 0, -30.0), head=(4.0, 0, 26.0), glow=0.5, aura=0.6)
    return keyed(t, [(0.0, dict(KNEEL, burst=1.0, aura=1.0)), (0.2, dict(KNEEL, burst=0.4, aura=0.8)), (0.6, pose), (1.0, P())])


def a_death(t):
    buckle = P(thigh_L=(-30.0, -6.0, 0), knee_L=(70.0, 0, 0), thigh_R=(-20.0, 6.0, 0), knee_R=(80.0, 0, 0), hips_z=-0.32,
               spine=(30.0, 0, 0), head=(30.0, 0, 0), shoulder_R=(0.0, 20.0, 0), elbow_R=(-10.0, 0, 0),
               shoulder_L=(-10.0, -20.0, 0), elbow_L=(-30.0, 0, 0), cape1=(30.0, 0, 0))
    fall = dict(buckle)
    fall.update(root_y=84.0, root_z=0.12, spine=(10.0, 0, 0), head=(-10.0, 0, 20.0), knee_L=(40.0, 0, 0), knee_R=(50.0, 0, 0),
                hips_z=-0.5, shoulder_R=(-40.0, 70.0, 0), shoulder_L=(20.0, -60.0, 0), cape1=(60.0, 0, 0), cape2=(20.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.3, buckle), (0.75, fall), (1.0, fall)])


S_ANIMS = {
    "idle": (15, a_idle, True), "fidget": (15, a_fidget, False), "walk": (15, a_walk, True), "run": (15, a_run, True),
    "attack": (15, a_attack, False), "cast_q": (15, a_cast_q, False), "cast_w": (13, a_cast_w, False),
    "cast_e": (12, a_cast_e, False), "cast_r": (15, a_cast_r, False), "hurt": (12, a_hurt, False),
    "stun": (12, a_stun, False), "recall": (15, a_recall, False), "spawn": (15, a_spawn, False), "death": (15, a_death, False),
}
if VERSION == "black":
    S_ANIMS["attack_finisher"] = (12, a_attack_finisher, False)

# Each version keeps a faint identity aura even at rest (red crackles, black smoke).
VERSION_AURA = {"base": 0.0, "red": 0.15, "black": 0.25}


def pose_at(fn, t):
    p = fn(t)
    p["aura"] = max(p.get("aura", 0.0), VERSION_AURA[VERSION])
    p["fx_t"] = t
    return p


def smain():
    s = reset_scene("ava")      # the shadow catcher comes with "ava"/"g"
    s.camera.data.ortho_scale = ORTHO["sniff"]
    s.render.resolution_x = s.render.resolution_y = RES
    build_sniff()
    if WHAT.startswith("preview"):
        pdir = os.path.join(OUT, "preview_" + VERSION)
        os.makedirs(pdir, exist_ok=True)
        for name, t in (("idle", 0.0), ("run", 0.25), ("attack", 0.46), ("cast_q", 0.6), ("cast_w", 0.55), ("cast_e", 0.45),
                        ("cast_r", 0.75), ("recall", 0.6)):
            for d in (1, 2, 6):
                apply_s(pose_at(S_ANIMS[name][1], t), yaw(d))
                render_to(os.path.join(pdir, "%s_d%d.png" % (name, d)))
        return
    if WHAT == "portrait":
        cam = s.camera
        cam.data.type = "PERSP"
        cam.data.lens = 85.0
        cam.location = (0.9, -3.4, 2.2)
        cam.rotation_euler = (R(80.0), 0, R(15.0))
        s.render.resolution_x = s.render.resolution_y = 192
        for o in s.objects:
            if o.is_shadow_catcher:
                o.hide_render = True
        apply_s(pose_at(a_idle, 0.25), yaw(2) + R(-25.0))
        os.makedirs(os.path.join(OUT, "base"), exist_ok=True)
        render_to(os.path.join(OUT, "base", "portrait.png"))
        return
    base = os.path.join(OUT, VERSION)
    for name, (n, fn, loop) in S_ANIMS.items():
        if ONLY and name not in ONLY:
            continue
        d_out = os.path.join(base, name)
        os.makedirs(d_out, exist_ok=True)
        for d in range(DIRS):
            for f in range(n):
                t = f / n if loop else f / max(n - 1, 1)
                apply_s(pose_at(fn, t), yaw(d))
                render_to(os.path.join(d_out, "d%d_f%02d.png" % (d, f)))
        print("RENDERED", VERSION, name, n, "frames x", DIRS)


smain()
