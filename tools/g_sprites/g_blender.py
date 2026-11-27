"""Renders G. as 8-direction sprite frames (same camera, light and format as Ava and Sir Bonk).

  blender -b --factory-startup --python tools/g_sprites/g_blender.py -- <out dir> <g|preview|portrait> [anim,anim...]
Frames go to <out dir>/g/<anim>/d<dir>_f<frame>.png (256 px). tools/g_sprites/pack.py makes the sheets.
The model (blonde, bareheaded, dark plate with big pauldrons, red cape, double-bladed greataxe) is built
from primitives; poses come from smooth curves. Unupgraded abilities are fluid and controlled; the
"_emp" versions (empowered abilities) are bigger, heavier and burn red.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SPRITE_LIB = True
_src = open(os.path.join(HERE, "..", "ava_sprites", "ava_blender.py"), encoding="utf-8").read()
exec(compile(_src, "ava_blender.py", "exec"))    # scene, materials, parts, easing, render helpers

import random  # noqa: E402

import bpy  # noqa: E402
from mathutils import Euler, Matrix  # noqa: E402

OUT = argv[0] if argv else os.path.join(os.environ.get("TEMP", "/tmp"), "g_render")
WHAT = argv[1] if len(argv) > 1 else "preview"
ONLY = [a for a in argv[2].split(",") if a] if len(argv) > 2 else []

J.clear()
FX.clear()
# A bigger canvas than Ava's (same pixels per meter): his axe swings reach far.
RES = 320
ORTHO["g"] = 3.8 * 320 / 256
BASE.clear()
BASE.update({
    "hips": (0.0, 0.0, 0.0), "spine": (6.0, 0.0, 0.0), "chest": (2.0, 0.0, 0.0), "head": (4.0, 0.0, 0.0),
    "shoulder_L": (-38.0, -10.0, 0.0), "elbow_L": (-70.0, 0.0, 0.0), "wrist_L": (0.0, 0.0, 0.0),
    "shoulder_R": (-24.0, 16.0, 0.0), "elbow_R": (-60.0, 0.0, 0.0), "wrist_R": (0.0, 0.0, 0.0),
    "thigh_L": (-3.0, -7.0, 0.0), "knee_L": (6.0, 0.0, 0.0), "ankle_L": (-3.0, 0.0, 0.0),
    "thigh_R": (3.0, 7.0, 0.0), "knee_R": (6.0, 0.0, 0.0), "ankle_R": (-9.0, 0.0, 0.0),
    "cape1": (12.0, 0.0, 0.0), "cape2": (5.0, 0.0, 0.0), "cape3": (4.0, 0.0, 0.0),
    "axe": (-82.0, 0.0, -12.0), "axe_s": 1.0, "axe_twist": 0.0,
    "sparks": 0.0, "debris": 0.0, "fx_t": 0.0,
    "hips_z": 0.0, "hips_y": 0.0, "root_x": 0.0, "root_y": 0.0, "root_z": 0.0, "spin": 0.0,
    "rage": 0.0, "trail": 0.0, "trail_rot": 0.0, "trail_tilt": 0.0, "burst": 0.0, "shield": 0.0,
    "thrown": 0.0,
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

def build_g():
    plate = mat("g_plate", (0.11, 0.11, 0.12), 0.8, 0.36)
    plate_lt = mat("g_plate_lt", (0.30, 0.30, 0.32), 0.85, 0.3)
    red = mat("g_red", (0.30, 0.025, 0.02), 0.0, 0.8, sheen=0.1)
    red_dk = mat("g_red_dk", (0.20, 0.02, 0.02), 0.0, 0.8)
    black = mat("g_black", (0.03, 0.03, 0.035), 0.1, 0.7)
    leather = mat("g_leather", (0.09, 0.05, 0.04), 0.0, 0.6)
    skin = mat("g_skin", (0.78, 0.58, 0.47), 0.0, 0.5)
    hair = mat("g_hair", (0.85, 0.68, 0.30), 0.0, 0.45, coat=0.2)
    steel = mat("g_steel", (0.55, 0.55, 0.58), 0.95, 0.22)
    ember = mat("g_ember", (0.9, 0.08, 0.02), 0.0, 0.4, emit=(1.0, 0.07, 0.01), strength=1.6)
    ember_soft = mat("g_ember_soft", (0.8, 0.1, 0.03), 0.0, 0.4, emit=(1.0, 0.1, 0.02), strength=1.1)

    root = J["root"] = empty("root")
    hips = J["hips"] = empty("hips", (0, 0, 1.0), root)
    part("cube", "pelvis", (0.36, 0.24, 0.18), (0, 0, 0), hips, black, subd=2)
    part("cyl", "belt", (0.40, 0.28, 0.07), (0, 0, 0.07), hips, leather, subd=1)
    part("cube", "buckle", (0.1, 0.03, 0.07), (0, -0.14, 0.07), hips, plate_lt, bev=0.01)
    part("cube", "loin", (0.2, 0.025, 0.42), (0, -0.16, -0.17), hips, red, rot=(-6, 0, 0), bev=0.008)
    for sx, nm in ((1.0, "L"), (-1.0, "R")):
        part("cube", "tasset_" + nm, (0.17, 0.05, 0.28), (0.14 * sx, -0.11, -0.14), hips, plate, rot=(-8, 0, -12 * sx), bev=0.015)
        part("cube", "tasset_s_" + nm, (0.05, 0.17, 0.26), (0.2 * sx, 0.02, -0.13), hips, plate, rot=(0, 10 * sx, 0), bev=0.015)

    spine = J["spine"] = empty("spine", (0, 0, 0.09), hips)
    part("cube", "abdomen", (0.32, 0.22, 0.2), (0, 0, 0.07), spine, black, subd=2)
    chest = J["chest"] = empty("chest", (0, 0, 0.18), spine)
    part("cube", "cuirass", (0.46, 0.30, 0.34), (0, 0, 0.11), chest, plate, subd=2)
    part("cube", "cuirass_ridge", (0.05, 0.05, 0.3), (0, -0.15, 0.12), chest, plate_lt, bev=0.01)
    FX["chest_glow"] = part("cube", "chest_glow", (0.2, 0.02, 0.03), (0, -0.16, 0.2), chest, ember)
    part("cube", "gorget", (0.30, 0.22, 0.09), (0, 0, 0.29), chest, plate_lt, subd=2)
    neck = empty("neck", (0, 0, 0.29), chest)
    part("cyl", "neckm", (0.12, 0.12, 0.1), (0, 0, 0.03), neck, skin)
    head = J["head"] = empty("head", (0, 0, 0.07), neck)
    head.scale = (1.12, 1.12, 1.12)
    part("sphere", "face", (0.2, 0.22, 0.25), (0, -0.005, 0.1), head, skin)
    part("cube", "jaw", (0.16, 0.12, 0.08), (0, -0.04, 0.02), head, skin, subd=2)
    # Short blonde hair: a cap and a few spiky tufts.
    part("sphere", "hair_cap", (0.215, 0.225, 0.13), (0, 0.01, 0.19), head, hair)
    for i, (x, y, rx, ry) in enumerate(((0.0, -0.06, -30, 0), (0.06, -0.03, -20, 25), (-0.06, -0.03, -20, -25),
                                        (0.03, 0.05, 20, 15), (-0.03, 0.05, 20, -15), (0.0, 0.08, 35, 0))):
        part("cone", "tuft%d" % i, (0.07, 0.07, 0.1), (x, y, 0.25), head, hair, rot=(rx, ry, 0), r2=0.0, verts=10)
    eye = mat("g_eye", (0.9, 0.9, 1.0), 0.0, 0.4)
    part("sphere", "eye_L", (0.03, 0.02, 0.016), (0.048, -0.105, 0.1), head, eye, verts=12)
    part("sphere", "eye_R", (0.03, 0.02, 0.016), (-0.048, -0.105, 0.1), head, eye, verts=12)
    part("cube", "scar", (0.012, 0.01, 0.08), (0.06, -0.11, 0.09), head, red_dk, rot=(0, 20, 0))

    for side, sx in (("L", 1.0), ("R", -1.0)):
        sh = J["shoulder_" + side] = empty("shoulder_" + side, (0.25 * sx, 0, 0.2), chest)
        # Large layered pauldrons with a ridge and a spike.
        part("sphere", "pauldron_" + side, (0.30, 0.32, 0.22), (0.05 * sx, 0, 0.04), sh, plate, subd=1)
        part("sphere", "pauldron2_" + side, (0.26, 0.28, 0.16), (0.08 * sx, 0, -0.04), sh, plate_lt, subd=1)
        part("torus", "ptrim_" + side, (0.29, 0.31, 0.16), (0.05 * sx, 0, 0.0), sh, red, r2=0.08)
        part("cone", "pspike_" + side, (0.06, 0.06, 0.16), (0.1 * sx, 0, 0.16), sh, plate_lt, rot=(0, 25 * sx, 0), r2=0.0, verts=12)
        part("cyl", "upperarm_" + side, (0.13, 0.13, 0.28), (0, 0, -0.14), sh, black)
        el = J["elbow_" + side] = empty("elbow_" + side, (0, 0, -0.28), sh)
        part("sphere", "elbowcap_" + side, (0.13, 0.13, 0.12), (0, 0, 0), el, plate)
        part("cone", "gauntlet_" + side, (0.13, 0.13, 0.25), (0, 0, -0.12), el, plate, r2=0.65)
        wr = J["wrist_" + side] = empty("wrist_" + side, (0, 0, -0.26), el)
        part("sphere", "hand_" + side, (0.1, 0.09, 0.11), (0, 0, -0.03), wr, black)
        th = J["thigh_" + side] = empty("thigh_" + side, (0.12 * sx, 0, -0.04), hips)
        part("cyl", "thighm_" + side, (0.17, 0.17, 0.44), (0, 0, -0.21), th, black)
        part("cube", "cuisse_" + side, (0.15, 0.06, 0.3), (0, -0.07, -0.2), th, plate, bev=0.02)
        kn = J["knee_" + side] = empty("knee_" + side, (0, 0, -0.44), th)
        part("sphere", "kneecap_" + side, (0.14, 0.14, 0.13), (0, -0.04, 0), kn, plate_lt)
        part("cone", "greave_" + side, (0.15, 0.15, 0.42), (0, 0, -0.2), kn, plate, r2=0.75)
        an = J["ankle_" + side] = empty("ankle_" + side, (0, 0, -0.43), kn)
        part("cube", "boot_" + side, (0.14, 0.25, 0.1), (0, -0.05, -0.01), an, plate, bev=0.02)

    def cape_seg(name, parent, w0, w1, h):
        verts = []
        for z, w in ((0.0, w0), (-h, w1)):
            for k in range(5):
                u = k / 4.0 - 0.5
                verts.append((u * w, 0.07 * (1.0 - (2.0 * u) ** 2), z))
        faces = [(i, i + 1, i + 6, i + 5) for i in range(4)]
        return poly(name, verts, faces, parent, red, solidify=0.02)
    c1 = J["cape1"] = empty("cape1", (0, 0.16, 0.27), chest)
    cape_seg("capem1", c1, 0.46, 0.5, 0.38)
    c2 = J["cape2"] = empty("cape2", (0, 0, -0.38), c1)
    cape_seg("capem2", c2, 0.5, 0.54, 0.36)
    c3 = J["cape3"] = empty("cape3", (0, 0, -0.36), c2)
    cape_seg("capem3", c3, 0.54, 0.56, 0.26)
    part("cube", "capehem", (0.56, 0.03, 0.035), (0, 0.0, -0.26), c3, black)

    # Double-bladed greataxe in the right hand: haft along -y of the wrist, blades in the x-y plane.
    ax = FX["axe"] = empty("axe", (0, 0, -0.05), J["wrist_R"])
    ax.scale = (0.82, 0.82, 0.82)
    part("cyl", "haft", (0.05, 0.05, 1.7), (0, -0.45, 0), ax, leather, rot=(90, 0, 0), verts=12)
    for k, y in enumerate((-0.1, 0.1, 0.3)):
        part("cyl", "wrap%d" % k, (0.058, 0.058, 0.06), (0, y, 0), ax, black, rot=(90, 0, 0), verts=12)
    part("sphere", "pommel", (0.09, 0.09, 0.09), (0, 0.42, 0), ax, plate_lt)
    part("cone", "top_spike", (0.06, 0.06, 0.22), (0, -1.38, 0), ax, steel, rot=(90, 0, 0), r2=0.0, verts=12)
    part("cube", "socket", (0.1, 0.24, 0.1), (0, -1.16, 0), ax, plate, bev=0.015)
    blade_pts = [(0.05, 0.13), (0.2, 0.2), (0.38, 0.3), (0.5, 0.2), (0.55, 0.0), (0.5, -0.2), (0.38, -0.3), (0.2, -0.2), (0.05, -0.13)]
    for sx, nm in ((1.0, "a"), (-1.0, "b")):
        verts = [(x * sx, -1.16 + y, 0.0) for x, y in blade_pts]
        faces = [tuple(range(len(verts)))]
        b = poly("blade_" + nm, verts, faces, ax, steel, solidify=0.035)
        b.modifiers["solid"].offset = 0.0
        edge = [(x * sx * 1.02, -1.16 + y * 1.02, 0.0) for x, y in blade_pts[2:7]]
        FX["edge_" + nm] = part("cube", "edge_" + nm, (0.03, 0.62, 0.04), (0.53 * sx, -1.16, 0), ax, ember_soft)
        part("cube", "rune_" + nm, (0.12, 0.05, 0.04), (0.26 * sx, -1.16, 0), ax, red)
    # Empowered fire: a burning core on the axe head and around the hands.
    FX["axe_fire"] = part("sphere", "axe_fire", (0.5, 0.5, 0.5), (0, -1.16, 0), ax, ember)
    FX["hand_fire"] = part("sphere", "hand_fire", (0.22, 0.22, 0.22), (0, 0, -0.04), J["wrist_R"], ember)

    # Swing trail: a flat burning arc around the hips, shown during big swings.
    tr = FX["trail_root"] = empty("trail_root", (0, 0, 1.15), root)
    pts = []
    n = 24
    for k in range(n + 1):
        a = math.radians(-70 + 140 * k / n)
        for r in (0.55, 1.05):
            pts.append((math.cos(a) * r, math.sin(a) * r, 0.0))
    faces = [(2 * k, 2 * k + 1, 2 * k + 3, 2 * k + 2) for k in range(n)]
    trail_m = mat("g_trail", (0.7, 0.05, 0.02), 0.0, 0.5, emit=(1.0, 0.08, 0.02), strength=1.2, alpha=0.5)
    FX["trail"] = poly("trail", pts, faces, tr, trail_m)
    FX["burst"] = part("torus", "gburst", (1.0, 1.0, 1.0), (0, 0, 0.03), root, ember, r2=0.03, verts=48)
    FX["shield"] = part("sphere", "wshield", (1.3, 1.3, 1.6), (0, 0, 1.0), root, mat("g_shield", (0.9, 0.2, 0.1), 0.0, 0.2,
                        emit=(1.0, 0.15, 0.05), strength=0.35, alpha=0.14))

    # Particle pools: each particle has fixed random seeds; apply_g places them every frame.
    rnd = random.Random(7)
    spark_m = mat("g_spark", (1.0, 0.6, 0.25), 0.0, 0.4, emit=(1.0, 0.5, 0.12), strength=3.0)
    rock = mat("g_rock", (0.16, 0.14, 0.13), 0.0, 0.9)
    PS["sparks"] = [(part("sphere", "spk%d" % i, (0.03, 0.03, 0.03), (0, 0, 0), tr, spark_m if i % 3 else ember, verts=8),
                     [rnd.random() for _ in range(5)]) for i in range(130)]
    PS["embers"] = [(part("sphere", "emb%d" % i, (0.03, 0.03, 0.03), (0, 0, 0), root, ember if i % 3 else spark_m, verts=8),
                     [rnd.random() for _ in range(5)]) for i in range(80)]
    PS["debris"] = [(part("cube", "deb%d" % i, (0.06, 0.06, 0.06), (0, 0, 0), root, ember if i % 4 == 0 else rock),
                     [rnd.random() for _ in range(5)]) for i in range(60)]


PS = {}


def apply_particles(p):
    t = p["fx_t"]
    # Sparks fly off the swing trail (and the spin).
    spk = min(p["trail"] + p["sparks"], 1.4)
    pool = PS["sparks"]
    n = int(len(pool) * spk / 1.4) if spk > 0.05 else 0
    for i, (o, r) in enumerate(pool):
        o.hide_render = i >= n
        if i >= n:
            continue
        a = R(-75.0 + 150.0 * r[0])
        fly = (r[1] + 2.0 * t) % 1.0
        rad = 0.55 + 0.6 * r[2] + 0.5 * fly
        o.location = (math.cos(a) * rad, math.sin(a) * rad, (r[3] - 0.5) * 0.4 + 0.25 * fly * (r[4] - 0.3))
        s = (0.045 + 0.06 * r[4]) * (1.15 - fly)
        o.scale = (s * 2.6, s, s)
        o.rotation_euler = (0, 0, a + R(25.0))
    # Embers rise around him while he burns (the loop closes at t = 1).
    rage = p["rage"]
    pool = PS["embers"]
    n = int(len(pool) * min(rage, 1.0)) if rage > 0.15 else 0
    for i, (o, r) in enumerate(pool):
        o.hide_render = i >= n
        if i >= n:
            continue
        h = (r[0] + t * (1 + i % 2)) % 1.0
        a = TAU * r[1] + 1.6 * h * (1 if i % 2 else -1)
        rad = 0.3 + 0.65 * r[2] + 0.25 * h
        o.location = (math.cos(a) * rad, math.sin(a) * rad, 0.15 + 2.3 * h)
        s = (0.055 + 0.065 * r[3]) * (1.0 - h) ** 0.6
        o.scale = (s, s, s * 1.6)
    # Debris thrown up by slams: "debris" runs 0 -> 1 over the flight.
    d = p["debris"]
    pool = PS["debris"]
    show = 0.02 < d < 0.97
    for i, (o, r) in enumerate(pool):
        o.hide_render = not show
        if not show:
            continue
        a = TAU * r[0]
        rad = (0.35 + 1.5 * d) * (0.45 + 0.55 * r[1])
        o.location = (math.cos(a) * rad, math.sin(a) * rad, 0.03 + (0.3 + 0.9 * r[2]) * 4.0 * d * (1.0 - d))
        s = (0.07 + 0.1 * r[3]) * (1.0 - 0.5 * d)
        o.scale = (s, s * (0.6 + 0.6 * r[4]), s * 0.8)
        o.rotation_euler = (R(720.0 * d * r[4]), R(500.0 * d * r[3]), a)


def apply_g(p, yaw):
    root = J["root"]
    root.rotation_euler = (R(p["root_x"]), R(p["root_y"]), yaw + R(p["spin"]))
    root.location = (0, 0, p["root_z"])
    J["hips"].location = (0, p["hips_y"], 1.0 + p["hips_z"])
    for k, v in p.items():
        if k in J and isinstance(v, tuple):
            J[k].rotation_euler = (R(v[0]), R(v[1]), R(v[2]))
    ax = FX["axe"]
    # axe_twist turns the axe around its own haft (so the edge, not the flat, leads a chop).
    m = Euler(tuple(R(a) for a in p["axe"]), "XYZ").to_matrix() @ Matrix.Rotation(R(p["axe_twist"]), 3, "Y")
    ax.rotation_euler = m.to_euler("XYZ")
    apply_particles(p)
    hide_axe = p["thrown"] > 0.5
    for c in ax.children:
        c.hide_render = hide_axe
    rage = p["rage"]
    FX["axe_fire"].hide_render = hide_axe or rage < 0.15
    FX["axe_fire"].scale = (0.15 + 0.45 * rage,) * 3
    FX["hand_fire"].hide_render = rage < 0.5
    FX["chest_glow"].hide_render = rage < 0.3
    FX["trail"].hide_render = p["trail"] < 0.05
    tr = FX["trail_root"]
    tr.rotation_euler = (R(p["trail_tilt"]), 0, R(p["trail_rot"]))
    s = 0.75 + 0.35 * p["trail"]
    tr.scale = (s, s, s)
    b = p["burst"]
    FX["burst"].hide_render = b < 0.02
    FX["burst"].scale = (0.3 + 1.2 * b, 0.3 + 1.2 * b, 1.0)
    FX["shield"].hide_render = p["shield"] < 0.05
    FX["shield"].scale = (1.3 * p["shield"], 1.3 * p["shield"], 1.6 * p["shield"])


# ------------------------------------------------------------- animation ---

def legs(p, amp, knee_amp, lean, bob, phase):
    s, c = math.sin(phase), math.cos(phase)
    p.update({
        "thigh_L": (-amp * s - 5.0, -7.0, 0.0), "thigh_R": (amp * s - 5.0, 7.0, 0.0),
        "knee_L": (8.0 + knee_amp * max(0.0, c) ** 1.3, 0.0, 0.0), "knee_R": (8.0 + knee_amp * max(0.0, -c) ** 1.3, 0.0, 0.0),
        "hips": (0.0, 0.0, 8.0 * s), "spine": (lean, 0.0, 0.0), "chest": (2.0, 0.0, -7.0 * s), "hips_z": -bob * abs(s),
    })
    p["ankle_L"] = (-0.55 * (p["thigh_L"][0] + p["knee_L"][0]), 0.0, 0.0)
    p["ankle_R"] = (-0.55 * (p["thigh_R"][0] + p["knee_R"][0]), 0.0, 0.0)
    return p


def cape(p, base, amp, ph):
    p.update(cape1=(base + amp * math.sin(ph), 0, 0), cape2=(base * 0.4 + amp * math.sin(ph - 0.8), 0, 0),
             cape3=(base * 0.3 + amp * 1.2 * math.sin(ph - 1.6), 0, 0))
    return p


def a_idle(t):
    ph = t * TAU
    s = math.sin(ph)
    p = P(spine=(6.0 + 1.6 * s, 0, 0), head=(4.0 - 1.2 * s, 0, 2.5 * math.sin(ph + 1)), hips_z=0.007 * s,
          shoulder_R=(-24.0 + 2.0 * s, 16.0, 0), shoulder_L=(-38.0 + 2.0 * s, -10.0, 0), axe=(-82.0 + 2.0 * s, 0, -12.0))
    return cape(p, 12.0, 2.0, ph)


def a_fidget(t):
    shoulder = P(shoulder_R=(-120.0, 30.0, 0), elbow_R=(-120.0, 0, 0), axe=(-60.0, 0, 70.0), shoulder_L=(-20.0, -14.0, 0),
                 elbow_L=(-30.0, 0, 0), head=(2.0, 0, -20.0), chest=(0, 0, 8.0))
    roll = dict(shoulder)
    roll.update(chest=(-4.0, 0, -12.0), head=(-8.0, 0, 18.0), spine=(0.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.3, shoulder), (0.55, roll), (0.75, shoulder), (1.0, P())])


def a_walk(t):
    ph = t * TAU
    p = legs(P(), 26.0, 38.0, 8.0, 0.035, ph)
    s = math.sin(ph)
    p.update(shoulder_R=(-22.0 - 8.0 * s, 16.0, 0), shoulder_L=(-36.0 + 8.0 * s, -10.0, 0), head=(4.0, 0, -4.0 * s),
             axe=(-82.0 + 4.0 * s, 0, -12.0))
    return cape(p, 18.0, 5.0, 2 * ph)


def a_run(t):
    ph = t * TAU
    p = legs(P(), 44.0, 80.0, 16.0, 0.06, ph)
    s = math.sin(ph)
    p.update(shoulder_R=(10.0 - 20.0 * s, 26.0, 0), elbow_R=(-35.0, 0, 0), axe=(-45.0, 0, -10.0),
             shoulder_L=(-30.0 + 40.0 * s, -10.0, 0), elbow_L=(-85.0, 0, 0), head=(-4.0, 0, -6.0 * s), hips_z=0.03 - 0.07 * abs(s))
    return cape(p, 48.0, 8.0, 2 * ph)


GUARD = P()


def a_attack(t):
    # Horizontal sweep from his right to his left, both hands on the haft.
    wind = P(shoulder_R=(-70.0, 60.0, 0), elbow_R=(-50.0, 0, 0), axe=(70.0, 0, -80.0), chest=(0, 0, -38.0), hips=(0, 0, -10.0),
             shoulder_L=(-70.0, 30.0, 0), elbow_L=(-60.0, 0, 0), head=(4.0, 0, 18.0), thigh_R=(16.0, 9.0, 0), knee_R=(20.0, 0, 0))
    hit = P(shoulder_R=(-80.0, -30.0, 0), elbow_R=(-10.0, 0, 0), axe=(80.0, 0, 30.0), chest=(6.0, 0, 34.0), hips=(0, 0, 12.0),
            spine=(14.0, 0, 0), shoulder_L=(-60.0, -40.0, 0), elbow_L=(-30.0, 0, 0), thigh_L=(-22.0, -9.0, 0), knee_L=(24.0, 0, 0),
            hips_z=-0.05, trail=0.6, trail_rot=-120.0)
    after = dict(hit)
    after.update(chest=(6.0, 0, 44.0), trail=0.0, axe=(80.0, 0, 40.0), sparks=0.6)
    return keyed(t, [(0.0, P()), (0.32, wind), (0.47, hit), (0.6, after), (1.0, P())])


def a_attack2(t):
    # Overhead chop.
    up = P(shoulder_R=(-170.0, 10.0, 0), elbow_R=(-40.0, 0, 0), axe=(-30.0, 0, 0.0), shoulder_L=(-160.0, -10.0, 0),
           elbow_L=(-40.0, 0, 0), spine=(-8.0, 0, 0), head=(-10.0, 0, 0), chest=(0, 0, -8.0), axe_twist=90.0)
    hit = P(shoulder_R=(-70.0, 6.0, 0), elbow_R=(-5.0, 0, 0), axe=(60.0, 0, 0.0), shoulder_L=(-65.0, -6.0, 0), elbow_L=(-10.0, 0, 0),
            spine=(26.0, 0, 0), head=(14.0, 0, 0), hips_z=-0.08, thigh_L=(-26.0, -8.0, 0), knee_L=(30.0, 0, 0),
            trail=0.5, trail_rot=-90.0, trail_tilt=80.0, axe_twist=90.0, sparks=0.5)
    after = dict(hit)
    after.update(trail=0.0, sparks=0.6)
    return keyed(t, [(0.0, P()), (0.32, up), (0.47, hit), (0.62, after), (1.0, P())])


# Q: a smooth, quick heavy blow; empowered: a leap and an enormous burning overhead smash.
def a_cast_q(t):
    wind = P(shoulder_R=(-130.0, 40.0, 0), elbow_R=(-60.0, 0, 0), axe=(10.0, 0, -50.0), chest=(0, 0, -24.0), spine=(0.0, 0, 0),
             shoulder_L=(-110.0, 10.0, 0), elbow_L=(-50.0, 0, 0), axe_twist=90.0)
    hit = P(shoulder_R=(-60.0, -10.0, 0), elbow_R=(-6.0, 0, 0), axe=(70.0, 0, 15.0), chest=(6.0, 0, 20.0), spine=(22.0, 0, 0),
            shoulder_L=(-55.0, -20.0, 0), elbow_L=(-20.0, 0, 0), thigh_L=(-26.0, -9.0, 0), knee_L=(28.0, 0, 0), hips_z=-0.08,
            hips_y=-0.05, trail=0.55, trail_rot=-90.0, trail_tilt=60.0, axe_twist=90.0, sparks=0.5)
    after = dict(hit)
    after.update(trail=0.0, sparks=0.6)
    return keyed(t, [(0.0, P()), (0.3, wind), (0.45, hit), (0.6, after), (1.0, P())])


def a_cast_q_emp(t):
    crouch = P(thigh_L=(-40.0, -9.0, 0), knee_L=(70.0, 0, 0), thigh_R=(-10.0, 9.0, 0), knee_R=(60.0, 0, 0), ankle_L=(-25.0, 0, 0),
               ankle_R=(-40.0, 0, 0), hips_z=-0.26, spine=(26.0, 0, 0), shoulder_R=(20.0, 30.0, 0), elbow_R=(-20.0, 0, 0),
               axe=(110.0, 0, -20.0), shoulder_L=(10.0, -20.0, 0), rage=0.6)
    air = P(root_z=0.65, shoulder_R=(-185.0, 10.0, 0), elbow_R=(-50.0, 0, 0), axe=(-40.0, 0, 0), shoulder_L=(-175.0, -10.0, 0),
            elbow_L=(-50.0, 0, 0), spine=(-14.0, 0, 0), head=(-16.0, 0, 0), thigh_L=(-60.0, -9.0, 0), knee_L=(90.0, 0, 0),
            thigh_R=(10.0, 9.0, 0), knee_R=(80.0, 0, 0), rage=1.0, cape1=(70.0, 0, 0), cape2=(30.0, 0, 0), axe_twist=90.0)
    smash = P(shoulder_R=(-50.0, 6.0, 0), elbow_R=(-4.0, 0, 0), axe=(85.0, 0, 0.0), shoulder_L=(-45.0, -6.0, 0), elbow_L=(-10.0, 0, 0),
              spine=(38.0, 0, 0), head=(20.0, 0, 0), hips_z=-0.3, thigh_L=(-60.0, -9.0, 0), knee_L=(80.0, 0, 0), ankle_L=(-20.0, 0, 0),
              thigh_R=(30.0, 9.0, 0), knee_R=(70.0, 0, 0), rage=1.0, trail=1.0, trail_rot=-90.0, trail_tilt=85.0, burst=0.6,
              axe_twist=90.0, sparks=0.4, debris=0.05)
    quake = dict(smash)
    quake.update(trail=0.0, burst=1.0, sparks=1.0, debris=0.6)
    return keyed(t, [(0.0, P()), (0.2, crouch), (0.42, air), (0.55, smash), (0.7, quake), (1.0, P(rage=0.2, debris=1.0))])


# W: shield flash and a shoulder-first dash; empowered: a roar with a burning shell first.
def a_cast_w(t):
    brace = P(spine=(18.0, 0, -10.0), shoulder_L=(-80.0, 40.0, 0), elbow_L=(-110.0, 0, 0), shield=1.0, hips_z=-0.08,
              thigh_L=(-30.0, -9.0, 0), knee_L=(34.0, 0, 0), thigh_R=(20.0, 9.0, 0), knee_R=(20.0, 0, 0), cape1=(40.0, 0, 0))
    dash = dict(brace)
    dash.update(spine=(28.0, 0, -18.0), hips_y=-0.12, shield=0.6, cape1=(60.0, 0, 0), cape2=(30.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.25, brace), (0.6, dash), (1.0, P(shield=0.0))])


def a_cast_w_emp(t):
    roar = P(spine=(-14.0, 0, 0), head=(-26.0, 0, 0), shoulder_R=(-60.0, 70.0, 0), elbow_R=(-30.0, 0, 0), axe=(10.0, 0, -60.0),
             shoulder_L=(-60.0, -70.0, 0), elbow_L=(-30.0, 0, 0), rage=1.0, shield=1.3, burst=0.8, chest=(-6.0, 0, 0))
    dash = P(spine=(30.0, 0, -18.0), hips_y=-0.14, shoulder_L=(-80.0, 40.0, 0), elbow_L=(-110.0, 0, 0), shield=1.0, rage=0.8,
             hips_z=-0.1, thigh_L=(-34.0, -9.0, 0), knee_L=(40.0, 0, 0), cape1=(70.0, 0, 0), cape2=(35.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.3, roar), (0.45, dict(roar, burst=1.0)), (0.7, dash), (1.0, P(rage=0.3))])


# E: 0.6s wind-up, then the axe flies (hidden on him) and comes back to his hand.
def a_cast_e(t):
    wind = P(shoulder_R=(-150.0, 50.0, 0), elbow_R=(-70.0, 0, 0), axe=(0.0, 0, -60.0), chest=(0, 0, -34.0), spine=(-4.0, 0, 0),
             hips=(0, 0, -10.0), thigh_R=(20.0, 9.0, 0), knee_R=(24.0, 0, 0), head=(2.0, 0, 16.0))
    release = P(shoulder_R=(-80.0, -20.0, 0), elbow_R=(-4.0, 0, 0), chest=(8.0, 0, 30.0), spine=(20.0, 0, 0), hips=(0, 0, 10.0),
                thigh_L=(-30.0, -9.0, 0), knee_L=(30.0, 0, 0), hips_z=-0.07, thrown=1.0)
    hold = dict(release)
    hold.update(shoulder_R=(-50.0, 10.0, 0))
    catch = P(thrown=0.0, shoulder_R=(-60.0, 30.0, 0), elbow_R=(-60.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.5, wind), (0.6, release), (0.85, hold), (0.92, catch), (1.0, P())])


def a_cast_e_emp(t):
    wind = P(shoulder_R=(-170.0, 60.0, 0), elbow_R=(-80.0, 0, 0), axe=(-20.0, 0, -70.0), chest=(0, 0, -50.0), spine=(-10.0, 0, 0),
             hips=(0, 0, -16.0), thigh_R=(26.0, 9.0, 0), knee_R=(30.0, 0, 0), head=(-4.0, 0, 20.0), rage=1.0, hips_z=-0.06)
    release = P(shoulder_R=(-85.0, -30.0, 0), elbow_R=(-2.0, 0, 0), chest=(12.0, 0, 44.0), spine=(30.0, 0, 0), hips=(0, 0, 16.0),
                thigh_L=(-40.0, -9.0, 0), knee_L=(40.0, 0, 0), hips_z=-0.12, thrown=1.0, rage=1.0, burst=0.5)
    hold = dict(release)
    hold.update(shoulder_R=(-55.0, 10.0, 0), burst=0.9)
    catch = P(thrown=0.0, shoulder_R=(-60.0, 30.0, 0), elbow_R=(-60.0, 0, 0), rage=0.5)
    return keyed(t, [(0.0, P()), (0.5, wind), (0.6, release), (0.85, hold), (0.92, catch), (1.0, P(rage=0.2))])


# R: the channel (axe raised and gathering), then the spin forms loop.
SPIN = P(shoulder_R=(-90.0, 70.0, 0), elbow_R=(-5.0, 0, 0), axe=(90.0, 0, 0.0), shoulder_L=(-80.0, -40.0, 0), elbow_L=(-30.0, 0, 0),
         spine=(14.0, 0, 0), hips_z=-0.08, thigh_L=(-14.0, -12.0, 0), thigh_R=(14.0, 12.0, 0), knee_L=(20.0, 0, 0), knee_R=(20.0, 0, 0),
         cape1=(70.0, 0, 0), cape2=(30.0, 0, 0), cape3=(15.0, 0, 0), trail_rot=-20.0)


def a_cast_r(t):
    gather = P(shoulder_R=(-170.0, 30.0, 0), elbow_R=(-30.0, 0, 0), axe=(-10.0, 0, 0.0), shoulder_L=(-150.0, -20.0, 0),
               elbow_L=(-40.0, 0, 0), spine=(-10.0, 0, 0), head=(-14.0, 0, 0), hips_z=-0.04)
    return keyed(t, [(0.0, P()), (0.45, gather), (0.75, dict(gather, spin=-40.0)), (1.0, dict(SPIN, trail=0.6))])


def a_cast_r_emp(t):
    gather = P(shoulder_R=(-180.0, 30.0, 0), elbow_R=(-20.0, 0, 0), axe=(-20.0, 0, 0.0), shoulder_L=(-170.0, -20.0, 0),
               elbow_L=(-30.0, 0, 0), spine=(-16.0, 0, 0), head=(-22.0, 0, 0), hips_z=-0.04, rage=1.0, root_z=0.12, axe_twist=90.0)
    slam = P(shoulder_R=(-40.0, 6.0, 0), elbow_R=(-4.0, 0, 0), axe=(95.0, 0, 0.0), spine=(40.0, 0, 0), hips_z=-0.28,
             thigh_L=(-55.0, -9.0, 0), knee_L=(80.0, 0, 0), thigh_R=(30.0, 9.0, 0), knee_R=(70.0, 0, 0), rage=1.0, burst=1.0,
             axe_twist=90.0, sparks=1.0, debris=0.05)
    return keyed(t, [(0.0, P()), (0.4, gather), (0.62, slam), (0.8, dict(slam, burst=0.3, debris=0.6)),
                     (1.0, dict(SPIN, rage=1.0, trail=1.0, debris=1.0))])


def a_spin(t):
    p = dict(SPIN)
    p.update(spin=-360.0 * t, trail=0.85, hips_z=-0.08 + 0.02 * math.sin(t * TAU * 2))
    return p


def a_spin_emp(t):
    p = dict(SPIN)
    p.update(spin=-360.0 * t, trail=1.3, rage=1.0, hips_z=-0.1 + 0.03 * math.sin(t * TAU * 2),
             burst=0.4 + 0.2 * math.sin(t * TAU))
    return p


def a_hurt(t):
    hit = P(spine=(-16.0, 0, 6.0), head=(-22.0, 0, 10.0), hips_y=0.05, shoulder_L=(-10.0, -30.0, 0), knee_L=(14.0, 0, 0),
            knee_R=(14.0, 0, 0), hips_z=-0.03, axe=(-60.0, 0, -30.0))
    return keyed(t, [(0.0, P()), (0.18, hit), (0.35, hit), (1.0, P())])


def a_stun(t):
    sway = 0.0 if t < 0.4 else math.sin((t - 0.4) / 0.6 * TAU)
    daze = P(spine=(18.0, 0, 6.0 * sway), head=(26.0, 0, 14.0 * sway), shoulder_R=(4.0, 10.0, 0), elbow_R=(-14.0, 0, 0),
             axe=(70.0, 0, -10.0), shoulder_L=(0.0, -10.0, 0), elbow_L=(-10.0, 0, 0), hips=(0, 0, 5.0 * sway),
             knee_L=(16.0, 0, 0), knee_R=(12.0, 0, 0), hips_z=-0.03, hips_y=0.02 * sway)
    return keyed(t, [(0.0, P()), (0.4, daze), (1.0, daze)]) if t < 0.4 else daze


KNEEL = P(thigh_L=(-85.0, -8.0, 0), knee_L=(88.0, 0, 0), ankle_L=(-6.0, 0, 0), thigh_R=(12.0, 9.0, 0), knee_R=(112.0, 0, 0),
          ankle_R=(40.0, 0, 0), hips_z=-0.44, spine=(10.0, 0, 0), head=(20.0, 0, 0), shoulder_R=(-80.0, 10.0, 0),
          elbow_R=(-30.0, 0, 0), axe=(80.0, 0, 0.0), shoulder_L=(-60.0, -10.0, 0), elbow_L=(-60.0, 0, 0), cape1=(30.0, 0, 0),
          cape2=(40.0, 0, 0), cape3=(20.0, 0, 0))


def a_recall(t):
    if t < 0.3:
        return keyed(t / 0.3, [(0.0, P()), (1.0, KNEEL)])
    s = math.sin((t - 0.3) / 0.7 * TAU)
    p = dict(KNEEL)
    p.update(spine=(10.0 + 2.0 * s, 0, 0), burst=0.35 + 0.15 * s, rage=0.2 + 0.1 * s)
    return p


def a_spawn(t):
    flex = P(shoulder_R=(-170.0, 20.0, 0), elbow_R=(-20.0, 0, 0), axe=(-20.0, 0, 0), spine=(-8.0, 0, 0), head=(-14.0, 0, 0), rage=0.6)
    return keyed(t, [(0.0, dict(KNEEL, burst=1.0)), (0.2, dict(KNEEL, burst=0.4)), (0.55, flex), (1.0, P())])


def a_death(t):
    buckle = P(thigh_L=(-30.0, -8.0, 0), knee_L=(70.0, 0, 0), thigh_R=(-20.0, 8.0, 0), knee_R=(80.0, 0, 0), hips_z=-0.34,
               spine=(30.0, 0, 0), head=(30.0, 0, 0), shoulder_R=(0.0, 30.0, 0), elbow_R=(-10.0, 0, 0), axe=(80.0, 0, -40.0),
               shoulder_L=(-10.0, -20.0, 0), elbow_L=(-30.0, 0, 0), cape1=(30.0, 0, 0))
    fall = dict(buckle)
    fall.update(root_y=-84.0, root_z=0.12, spine=(10.0, 0, 0), head=(-10.0, 0, -20.0), knee_L=(40.0, 0, 0), knee_R=(50.0, 0, 0),
                hips_z=-0.5, shoulder_R=(-40.0, 80.0, 0), shoulder_L=(20.0, -60.0, 0), cape1=(60.0, 0, 0), cape2=(20.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.3, buckle), (0.75, fall), (1.0, fall)])


G_ANIMS = {
    "idle": (15, a_idle, True), "fidget": (15, a_fidget, False), "walk": (15, a_walk, True), "run": (15, a_run, True),
    "attack": (15, a_attack, False), "attack2": (15, a_attack2, False),
    "cast_q": (15, a_cast_q, False), "cast_q_emp": (15, a_cast_q_emp, False),
    "cast_w": (13, a_cast_w, False), "cast_w_emp": (15, a_cast_w_emp, False),
    "cast_e": (15, a_cast_e, False), "cast_e_emp": (15, a_cast_e_emp, False),
    "cast_r": (13, a_cast_r, False), "cast_r_emp": (15, a_cast_r_emp, False),
    "spin": (12, a_spin, True), "spin_emp": (12, a_spin_emp, True),
    "hurt": (15, a_hurt, False), "stun": (12, a_stun, False), "recall": (15, a_recall, False),
    "spawn": (15, a_spawn, False), "death": (15, a_death, False),
}


def gmain():
    s = reset_scene("g")
    build_g()
    if WHAT == "preview":
        os.makedirs(os.path.join(OUT, "preview"), exist_ok=True)
        for name, t in (("idle", 0.0), ("run", 0.25), ("attack", 0.47), ("cast_q_emp", 0.55), ("cast_w_emp", 0.35),
                        ("cast_e", 0.5), ("spin", 0.2), ("spin_emp", 0.4)):
            for d in (1, 6):
                apply_g(dict(G_ANIMS[name][1](t), fx_t=t), yaw(d))
                render_to(os.path.join(OUT, "preview", "%s_d%d.png" % (name, d)))
        return
    if WHAT == "axe":
        # The thrown axe for E's projectile: seen straight from above, haft centered (the game spins it).
        cam = s.camera
        cam.location = (0.0, 0.0, 20.0)
        cam.rotation_euler = (0.0, 0.0, 0.0)
        cam.data.ortho_scale = 1.75
        s.render.resolution_x = s.render.resolution_y = 256
        ax = FX["axe"]
        apply_g(P(), 0.0)
        ax.parent = None
        ax.location = (0.0, 0.39, 1.0)
        ax.rotation_euler = (0.0, 0.0, 0.0)
        keep = set(ax.children) - {FX["axe_fire"]}
        for o in s.objects:
            if o.type in ("MESH", "CURVE"):
                o.hide_render = o not in keep
        FX["edge_a"].hide_render = FX["edge_b"].hide_render = False
        os.makedirs(os.path.join(OUT, "g"), exist_ok=True)
        render_to(os.path.join(OUT, "g", "axe.png"))
        return
    if WHAT == "portrait":
        cam = s.camera
        cam.data.type = "PERSP"
        cam.data.lens = 85.0
        cam.location = (0.9, -3.4, 2.25)
        cam.rotation_euler = (R(80.0), 0, R(15.0))
        s.render.resolution_x = s.render.resolution_y = 192
        for o in s.objects:
            if o.is_shadow_catcher:
                o.hide_render = True
        apply_g(a_idle(0.25), yaw(2) + R(-25.0))
        os.makedirs(os.path.join(OUT, "g"), exist_ok=True)
        render_to(os.path.join(OUT, "g", "portrait.png"))
        return
    base = os.path.join(OUT, "g")
    for name, (n, fn, loop) in G_ANIMS.items():
        if ONLY and name not in ONLY:
            continue
        d_out = os.path.join(base, name)
        os.makedirs(d_out, exist_ok=True)
        for d in range(DIRS):
            for f in range(n):
                t = f / n if loop else f / max(n - 1, 1)
                apply_g(dict(fn(t), fx_t=t), yaw(d))
                render_to(os.path.join(d_out, "d%d_f%02d.png" % (d, f)))
        print("RENDERED g", name, n, "frames x", DIRS)


gmain()
