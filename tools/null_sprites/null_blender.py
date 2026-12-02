"""Renders Null as 8-direction sprite frames (same camera and format as Ava, G., Sniff and the Shadow Sniper King).

  blender -b --factory-startup --python tools/null_sprites/null_blender.py -- <out dir> <base|preview|preview_zoom|portrait> [anim,...]
Frames go to <out dir>/base/<anim>/d<dir>_f<frame>.png (320 px). tools/null_sprites/pack.py makes the sheets.

A glitchy cyborg: graphite and chrome plating, a cyan visor screen, a power-symbol core on his chest, an arm
cannon, a spinning cooling fan on his back, cyan LED strips, and a halo of pixel cubes. He glitches: some frames
jump sideways with the visor gone magenta; parts of him dissolve into pixels and rebuild ("vis").
"""
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SPRITE_LIB = True
_src = open(os.path.join(HERE, "..", "ava_sprites", "ava_blender.py"), encoding="utf-8").read()
exec(compile(_src, "ava_blender.py", "exec"))

import bpy  # noqa: E402
from mathutils import Vector  # noqa: E402

OUT = argv[0] if argv else os.path.join(os.environ.get("TEMP", "/tmp"), "null_render")
WHAT = argv[1] if len(argv) > 1 else "preview"
ONLY = [a for a in argv[2].split(",") if a] if len(argv) > 2 else []

J.clear()
FX.clear()
RES = 320
ORTHO["null"] = 3.4
CYAN = (0.13, 0.76, 0.9)
MAGENTA = (1.0, 0.08, 0.6)

BASE.clear()
BASE.update({
    "hips": (0.0, 0.0, 0.0), "spine": (4.0, 0.0, 0.0), "chest": (2.0, 0.0, 0.0), "head": (2.0, 0.0, 0.0),
    "shoulder_L": (-8.0, -10.0, 0.0), "elbow_L": (-20.0, 0.0, 0.0), "wrist_L": (0.0, 0.0, 0.0),
    "shoulder_R": (-10.0, 10.0, 0.0), "elbow_R": (-30.0, 0.0, 0.0), "wrist_R": (0.0, 0.0, 0.0),
    "thigh_L": (-2.0, -4.0, 0.0), "knee_L": (6.0, 0.0, 0.0), "ankle_L": (-4.0, 0.0, 0.0),
    "thigh_R": (2.0, 4.0, 0.0), "knee_R": (6.0, 0.0, 0.0), "ankle_R": (-6.0, 0.0, 0.0),
    "hips_z": 0.0, "hips_y": 0.0, "root_x": 0.0, "root_y": 0.0, "root_z": 0.0, "root_fy": 0.0, "spin": 0.0,
    "charge": 0.0, "flash": 0.0, "glitch": 0.12, "vis": 1.0, "burst": 0.0, "gather": 0.0, "error": 0.0, "fan": 1.0,
    "fx_t": 0.0,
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


PARTS = []      # (object, dissolve threshold): parts vanish into pixels when "vis" drops below their threshold
PS = {}


def body(kind, name, size, loc, parent, m, **kw):
    o = part(kind, name, size, loc, parent, m, **kw)
    PARTS.append((o, random.Random(sum(ord(ch) * (i + 1) for i, ch in enumerate(name))).random()))
    return o


def build_null():
    graphite = mat("n_graphite", (0.045, 0.05, 0.06), 0.8, 0.35)
    plate = mat("n_plate", (0.17, 0.18, 0.2), 0.7, 0.32)
    chrome = mat("n_chrome", (0.72, 0.74, 0.78), 1.0, 0.14)
    rubber = mat("n_rubber", (0.02, 0.02, 0.025), 0.0, 0.7)
    cyan = mat("n_cyan", CYAN, 0.0, 0.3, emit=CYAN, strength=5.0)
    cyan_soft = mat("n_cyan_soft", CYAN, 0.0, 0.3, emit=CYAN, strength=2.0)
    magenta = mat("n_magenta", MAGENTA, 0.0, 0.3, emit=MAGENTA, strength=4.0)
    white = mat("n_white", (1, 1, 1), 0.0, 0.3, emit=(0.8, 1.0, 1.0), strength=8.0)
    visor_m = mat("n_visor", (0.02, 0.2, 0.25), 0.2, 0.15, emit=CYAN, strength=1.6, coat=1.0)
    visor_err = mat("n_visor_err", (0.25, 0.02, 0.15), 0.2, 0.15, emit=MAGENTA, strength=2.2, coat=1.0)
    FX["mats"] = {"visor": visor_m, "visor_err": visor_err}

    root = J["root"] = empty("root")
    hips = J["hips"] = empty("hips", (0, 0, 0.98), root)
    body("cube", "pelvis", (0.27, 0.18, 0.15), (0, 0, 0), hips, graphite, subd=2)
    body("cube", "belt_led", (0.29, 0.2, 0.025), (0, 0, 0.06), hips, cyan_soft)
    body("cube", "codpiece", (0.12, 0.05, 0.12), (0, -0.1, -0.04), hips, plate, bev=0.01)
    spine = J["spine"] = empty("spine", (0, 0, 0.08), hips)
    for k in range(3):
        body("torus", "vert%d" % k, (0.2 - 0.01 * k, 0.15, 0.05), (0, 0, 0.02 + 0.06 * k), spine, chrome, r2=0.25)
    body("cyl", "core_spine", (0.1, 0.1, 0.2), (0, 0, 0.08), spine, rubber)
    chest = J["chest"] = empty("chest", (0, 0, 0.17), spine)
    body("cube", "chestplate", (0.36, 0.24, 0.28), (0, 0, 0.1), chest, graphite, subd=2)
    body("cube", "pec_L", (0.15, 0.05, 0.14), (0.08, -0.12, 0.13), chest, plate, rot=(0, 0, -8), bev=0.01)
    body("cube", "pec_R", (0.15, 0.05, 0.14), (-0.08, -0.12, 0.13), chest, plate, rot=(0, 0, 8), bev=0.01)
    # The power symbol: a broken ring with a bar, glowing on his chest (Passive - Power).
    pw = empty("power", (0, -0.15, 0.08), chest, rot=(90, 0, 0))
    body("torus", "power_ring", (0.12, 0.12, 0.12), (0, 0, 0), pw, cyan, r2=0.14, verts=24)
    body("cube", "power_bar", (0.018, 0.018, 0.07), (0, 0.035, 0.0), pw, cyan, rot=(90, 0, 0))
    body("cube", "power_gap", (0.04, 0.03, 0.035), (0, 0.055, 0.0), pw, graphite)
    FX["power"] = pw
    for sx in (1, -1):
        body("cube", "ledstrip%d" % sx, (0.012, 0.02, 0.2), (0.15 * sx, -0.115, 0.08), chest, cyan_soft)
    # Back: cooling fan (spins) and a cable bundle.
    body("cube", "backpack", (0.26, 0.1, 0.24), (0, 0.15, 0.1), chest, plate, bev=0.015)
    fan = FX["fan"] = empty("fan", (0, 0.205, 0.11), chest, rot=(90, 0, 0))
    body("torus", "fan_ring", (0.18, 0.18, 0.18), (0, 0, 0), fan, chrome, r2=0.1, verts=20)
    for k in range(5):
        e = empty("blade%d" % k, (0, 0, 0), fan, rot=(0, 0, 72 * k))
        body("cube", "fan_blade%d" % k, (0.03, 0.075, 0.01), (0, 0.04, 0), e, rubber, rot=(0, 25, 0))
    body("sphere", "fan_hub", (0.04, 0.04, 0.02), (0, 0, 0), fan, cyan)
    for k, x in enumerate((-0.07, 0.07)):
        body("cyl", "cable%d" % k, (0.025, 0.025, 0.5), (x, 0.17, -0.22), chest, rubber, rot=(8, 0, 0))
        body("sphere", "cable_led%d" % k, (0.03, 0.03, 0.03), (x, 0.18, -0.46), chest, magenta if k else cyan)
    neck = empty("neck", (0, 0, 0.25), chest)
    body("cyl", "neckm", (0.08, 0.08, 0.1), (0, 0, 0.03), neck, chrome)
    head = J["head"] = empty("head", (0, 0, 0.07), neck)
    head.scale = (1.05, 1.05, 1.05)
    body("cube", "helmet", (0.26, 0.28, 0.27), (0, 0.01, 0.12), head, graphite, subd=2)
    body("cube", "crest", (0.04, 0.22, 0.05), (0, 0.02, 0.27), head, plate, bev=0.01)
    FX["visor"] = body("cube", "visor", (0.22, 0.04, 0.1), (0, -0.13, 0.13), head, visor_m, bev=0.01)
    FX["eyes"] = [body("cube", "eye%d" % (s + 1), (0.05, 0.02, 0.015), (0.045 * s, -0.152, 0.14), head, white) for s in (-1, 1)]
    for sx in (1, -1):
        body("cyl", "earpod%d" % (sx + 1), (0.09, 0.09, 0.05), (0.14 * sx, 0.0, 0.12), head, plate, rot=(0, 90, 0))
        body("torus", "earring%d" % (sx + 1), (0.09, 0.09, 0.09), (0.165 * sx, 0.0, 0.12), head, cyan, rot=(0, 90, 0), r2=0.12)
    body("cyl", "antenna", (0.012, 0.012, 0.22), (-0.09, 0.05, 0.33), head, chrome, rot=(0, -12, 0))
    body("sphere", "antenna_tip", (0.03, 0.03, 0.03), (-0.112, 0.05, 0.44), head, magenta)
    # Halo of pixel cubes orbiting the head.
    PS["halo"] = [part("cube", "halo%d" % i, (0.035, 0.035, 0.035), (0, 0, 0), head, (cyan, magenta, white)[i % 3]) for i in range(9)]

    for side, sx in (("L", 1.0), ("R", -1.0)):
        sh = J["shoulder_" + side] = empty("shoulder_" + side, (0.2 * sx, 0, 0.17), chest)
        body("cube", "pauldron_" + side, (0.17, 0.2, 0.1), (0.03 * sx, 0, 0.05), sh, plate, rot=(0, 15 * sx, 0), bev=0.015)
        body("cube", "pled_" + side, (0.15, 0.015, 0.012), (0.03 * sx, -0.1, 0.05), sh, cyan_soft, rot=(0, 15 * sx, 0))
        body("cyl", "upperarm_" + side, (0.085, 0.085, 0.27), (0, 0, -0.13), sh, chrome)
        el = J["elbow_" + side] = empty("elbow_" + side, (0, 0, -0.27), sh)
        body("sphere", "elbowm_" + side, (0.09, 0.09, 0.09), (0, 0, 0), el, rubber)
        wr = J["wrist_" + side] = empty("wrist_" + side, (0, 0, -0.24), el)
        if side == "R":
            # Arm cannon: forearm barrel along the arm, cyan rings, muzzle at the end.
            body("cyl", "cannon", (0.13, 0.13, 0.32), (0, 0, -0.12), el, graphite, verts=16)
            for k in range(3):
                body("torus", "cring%d" % k, (0.14, 0.14, 0.14), (0, 0, -0.04 - 0.09 * k), el, cyan, r2=0.08)
            body("cyl", "muzzle", (0.09, 0.09, 0.08), (0, 0, -0.3), el, chrome, verts=16)
            body("cube", "cannon_fin", (0.02, 0.1, 0.18), (0, 0.07, -0.12), el, plate, bev=0.005)
            FX["muzzle"] = part("sphere", "muzzle_glow", (0.1, 0.1, 0.1), (0, 0, -0.36), el, cyan)
            FX["flash"] = part("sphere", "muzzle_flash", (0.1, 0.1, 0.1), (0, 0, -0.38), el, cyan)
        else:
            body("cone", "forearm_" + side, (0.1, 0.1, 0.22), (0, 0, -0.11), el, plate, r2=0.7)
            body("sphere", "hand_" + side, (0.08, 0.07, 0.09), (0, 0, -0.03), wr, graphite)
            for k in range(3):
                body("cube", "finger%d" % k, (0.018, 0.018, 0.08), (0.02 * (k - 1), -0.03, -0.09), wr, chrome)
                body("cube", "fingertip%d" % k, (0.02, 0.02, 0.018), (0.02 * (k - 1), -0.03, -0.135), wr, cyan)
        th = J["thigh_" + side] = empty("thigh_" + side, (0.095 * sx, 0, -0.04), hips)
        body("cube", "thighm_" + side, (0.13, 0.14, 0.42), (0, 0, -0.2), th, graphite, subd=1)
        body("cube", "thighled_" + side, (0.012, 0.15, 0.3), (0.066 * sx, 0, -0.2), th, cyan_soft)
        kn = J["knee_" + side] = empty("knee_" + side, (0, 0, -0.42), th)
        body("sphere", "kneem_" + side, (0.1, 0.1, 0.1), (0, -0.02, 0), kn, chrome)
        body("cyl", "piston_" + side, (0.03, 0.03, 0.3), (0, 0.06, -0.16), kn, chrome)
        body("cube", "shin_" + side, (0.12, 0.12, 0.4), (0, -0.01, -0.2), kn, plate, bev=0.02)
        an = J["ankle_" + side] = empty("ankle_" + side, (0, 0, -0.42), kn)
        body("cube", "foot_" + side, (0.11, 0.23, 0.07), (0, -0.04, -0.01), an, graphite, bev=0.015)
        body("cube", "sole_" + side, (0.115, 0.235, 0.012), (0, -0.04, -0.045), an, cyan)

    # Pixel cubes in world space: a few always drifting up off him; "burst" flings them out, "gather" pulls them in.
    rnd = random.Random(23)
    pool = []
    for i in range(54):
        m = (cyan, magenta, white, cyan_soft)[i % 4]
        pool.append((part("cube", "px%d" % i, (1, 1, 1), (0, 0, 0), None, m), [rnd.random() for _ in range(8)]))
    PS["px"] = pool
    FX["ring"] = part("torus", "nburst", (1, 1, 1), (0, 0, 0.03), root, cyan, r2=0.02, verts=48)


def apply_particles(p):
    t = p["fx_t"]
    base = J["root"].matrix_world.translation
    for i, o in enumerate(PS["halo"]):
        a = TAU * (i / len(PS["halo"]) + t)
        o.location = (math.cos(a) * 0.24, math.sin(a) * 0.24, 0.42 + 0.03 * math.sin(a * 3))
        o.rotation_euler = (a, a * 2, 0)
        o.hide_render = p["vis"] < 0.5
    burst, gather, vis = p["burst"], p["gather"], p["vis"]
    for i, (o, r) in enumerate(PS["px"]):
        ambient = i < 10
        k = max(burst, gather, 1.0 - vis)
        if not ambient and k < 0.03:
            o.hide_render = True
            continue
        o.hide_render = False
        a = TAU * r[0]
        if ambient and k < 0.03:
            h = (r[1] + t * 1.5) % 1.0
            rad = 0.22 + 0.3 * r[2]
            pos = Vector((math.cos(a) * rad, math.sin(a) * rad, 0.3 + 1.6 * h))
            s = 0.025 * (1.0 - h) + 0.008
        else:
            if burst >= gather and burst >= 1.0 - vis:
                rad = (0.1 + 1.1 * r[2]) * burst
            elif gather >= 1.0 - vis:
                rad = (0.1 + 1.1 * r[2]) * (1.0 - gather)
            else:
                rad = 0.15 + 0.35 * r[2]
            pos = Vector((math.cos(a) * rad, math.sin(a) * rad, 0.15 + 1.6 * r[1] + 0.6 * k * (r[3] - 0.2)))
            s = 0.02 + 0.03 * r[4]
        o.location = base + pos
        o.rotation_euler = (r[5] * 3 + t * 6, r[6] * 3, r[7] * 3)
        o.scale = (s, s, s)


def apply_n(p, yaw_):
    t = p["fx_t"]
    root = J["root"]
    # Glitch: in some frames the whole body jumps sideways and the visor errors out (magenta).
    rr = random.Random(int(t * 1000) * 7 + 13)
    glitched = rr.random() < p["glitch"]
    jump = (rr.choice((-1, 1)) * rr.uniform(0.05, 0.11)) if glitched else 0.0
    y = yaw_ + R(p["spin"])
    root.rotation_euler = (R(p["root_x"]), R(p["root_y"]), y)
    fwd = Vector((math.sin(y), -math.cos(y), 0.0)) * p["root_fy"]
    side = Vector((math.cos(y), math.sin(y), 0.0)) * jump
    root.location = (fwd.x + side.x, fwd.y + side.y, p["root_z"])
    J["hips"].location = (0, p["hips_y"], 0.98 + p["hips_z"])
    for k, v in p.items():
        if k in J and isinstance(v, tuple):
            J[k].rotation_euler = (R(v[0]), R(v[1]), R(v[2]))
    err = glitched or p["error"] > 0.5
    FX["visor"].data.materials[0] = FX["mats"]["visor_err"] if err else FX["mats"]["visor"]
    for e in FX["eyes"]:
        e.scale = (0.05 * (0.3 if err else 1.0), 0.02, 0.015 * (2.5 if err else 1.0))
    FX["fan"].rotation_euler = (R(90), 0, TAU * t * 3.0 * p["fan"])
    c = p["charge"]
    FX["muzzle"].hide_render = c < 0.05
    FX["muzzle"].scale = (0.04 + 0.07 * c,) * 3
    f = p["flash"]
    FX["flash"].hide_render = f < 0.05
    FX["flash"].scale = (0.04 + 0.08 * f, 0.04 + 0.08 * f, 0.05 + 0.2 * f)
    FX["power"].scale = (1.0 + 0.3 * c,) * 3
    b = max(p["burst"] - 0.1, 0.0)
    FX["ring"].hide_render = b < 0.02 or b > 0.95
    FX["ring"].scale = (0.3 + 1.6 * b, 0.3 + 1.6 * b, 1.0)
    # Dissolve: parts vanish into pixels below "vis" (and in glitched frames a few random parts drop out).
    vis = p["vis"]
    for o, th in PARTS:
        hid = th > vis
        if glitched and not hid and rr.random() < 0.06:
            hid = True
        o.hide_render = hid
    apply_particles(p)


# ------------------------------------------------------------- animation ---

def legs(p, amp, knee_amp, lean, bob, phase):
    s, c = math.sin(phase), math.cos(phase)
    p.update({
        "thigh_L": (-amp * s - 4.0, -4.0, 0.0), "thigh_R": (amp * s - 4.0, 4.0, 0.0),
        "knee_L": (6.0 + knee_amp * max(0.0, c) ** 1.3, 0.0, 0.0), "knee_R": (6.0 + knee_amp * max(0.0, -c) ** 1.3, 0.0, 0.0),
        "hips": (0.0, 0.0, 6.0 * s), "spine": (lean, 0.0, 0.0), "chest": (2.0, 0.0, -6.0 * s), "hips_z": -bob * abs(s),
    })
    p["ankle_L"] = (-0.55 * (p["thigh_L"][0] + p["knee_L"][0]), 0.0, 0.0)
    p["ankle_R"] = (-0.55 * (p["thigh_R"][0] + p["knee_R"][0]), 0.0, 0.0)
    return p


AIM = dict(shoulder_R=(-88.0, 0.0, 0.0), elbow_R=(-4.0, 0, 0), chest=(0, 0, -10.0), spine=(6.0, 0, 0),
           shoulder_L=(-30.0, -20.0, 0), elbow_L=(-70.0, 0, 0), thigh_L=(-14.0, -6.0, 0), knee_L=(14.0, 0, 0),
           thigh_R=(10.0, 6.0, 0), knee_R=(10.0, 0, 0), hips_z=-0.03, head=(4.0, 0, -6.0))


def a_idle(t):
    ph = t * TAU
    s = math.sin(ph)
    tw = 18.0 if 0.55 < t < 0.6 else 0.0      # a twitch: the head snaps sideways for a moment
    return P(spine=(4.0 + 1.0 * s, 0, 0), head=(2.0 - 1.5 * s, 0, 4.0 * math.sin(ph + 1) + tw), hips_z=0.006 * s,
             shoulder_R=(-10.0 + 2.0 * s, 10.0, 0), glitch=0.16)


def a_fidget(t):
    # Error: the head jerks three times, the visor flashes, then a reboot.
    def jerk(z, x):
        return P(head=(x, 0, z), error=1.0, glitch=0.4, spine=(6.0, 0, 3.0))
    reboot = P(head=(24.0, 0, 0), spine=(14.0, 0, 0), shoulder_R=(10.0, 20.0, 0), shoulder_L=(10.0, -20.0, 0), vis=0.7, fan=0.0,
               glitch=0.0)
    return keyed(t, [(0.0, P()), (0.1, jerk(35.0, -10.0)), (0.18, jerk(-30.0, 8.0)), (0.26, jerk(20.0, -18.0)), (0.45, reboot),
                     (0.6, dict(reboot, vis=0.85)), (0.8, P(error=0.0, glitch=0.3)), (1.0, P())])


def a_walk(t):
    ph = t * TAU
    p = legs(P(), 24.0, 34.0, 5.0, 0.025, ph)
    s = math.sin(ph)
    p.update(shoulder_R=(-10.0 - 14.0 * s, 10.0, 0), elbow_R=(-36.0, 0, 0), shoulder_L=(-8.0 + 18.0 * s, -10.0, 0),
             head=(2.0, 0, -4.0 * s), glitch=0.1)
    return p


def a_run(t):
    ph = t * TAU
    p = legs(P(), 46.0, 84.0, 18.0, 0.055, ph)
    s = math.sin(ph)
    p.update(shoulder_R=(30.0 + 10.0 * s, 16.0, 0), elbow_R=(-40.0, 0, 0), shoulder_L=(-30.0 + 40.0 * s, -14.0, 0),
             elbow_L=(-70.0, 0, 0), head=(-8.0, 0, 0), hips_z=0.03 - 0.07 * abs(s), glitch=0.1)
    return p


def a_attack(t):
    aim = P(**AIM)
    aim.update(charge=0.6)
    fire = dict(aim, shoulder_R=(-108.0, 0.0, 0), elbow_R=(-24.0, 0, 0), charge=0.0, flash=1.0, chest=(0, 0, -4.0), hips_y=0.04)
    return keyed(t, [(0.0, P()), (0.3, aim), (0.46, dict(aim, charge=1.0)), (0.5, fire), (0.6, dict(fire, flash=0.0)), (1.0, P())])


def a_attack2(t):
    aim = P(**AIM)
    aim.update(shoulder_R=(-80.0, 20.0, 0), chest=(0, 0, 14.0), charge=0.6, spine=(10.0, 0, 0))
    fire = dict(aim, shoulder_R=(-100.0, 22.0, 0), elbow_R=(-20.0, 0, 0), charge=0.0, flash=1.0, hips_y=0.04, glitch=0.5)
    return keyed(t, [(0.0, P()), (0.3, aim), (0.46, dict(aim, charge=1.0)), (0.5, fire), (0.6, dict(fire, flash=0.0)), (1.0, P())])


def a_cast_q(t):
    # Tab: holds the cannon up and back while it loads (pixels gather), then flings the shot.
    load = P(shoulder_R=(-150.0, 40.0, 0), elbow_R=(-60.0, 0, 0), chest=(0, 0, 24.0), spine=(-4.0, 0, 0), shoulder_L=(-60.0, -40.0, 0),
             elbow_L=(-30.0, 0, 0), thigh_R=(14.0, 6.0, 0), knee_R=(20.0, 0, 0), charge=0.5, gather=0.4)
    full = dict(load, charge=1.0, gather=0.9, error=1.0)
    fling = P(**AIM)
    fling.update(shoulder_R=(-95.0, -20.0, 0), chest=(4.0, 0, -28.0), spine=(14.0, 0, 0), flash=1.0, burst=0.4, hips_y=-0.05)
    return keyed(t, [(0.0, P()), (0.2, load), (0.82, full), (0.88, fling), (1.0, dict(fling, flash=0.0, burst=0.8))])


def a_cast_w(t):
    # Shift: he arrives as a cloud of pixels that snaps together, glitching hard.
    return keyed(t, [(0.0, P(vis=0.0, burst=1.0, glitch=0.6)), (0.2, P(vis=0.25, gather=0.5, glitch=0.6)),
                     (0.55, P(vis=0.8, gather=0.9, glitch=0.5)), (0.8, P(vis=1.0, glitch=0.4, error=1.0)), (1.0, P())])


def a_cast_e(t):
    # Select: points at the target with the left hand, visor scanning.
    point = P(shoulder_L=(-92.0, -8.0, 0), elbow_L=(-4.0, 0, 0), chest=(0, 0, 18.0), head=(2.0, 0, 10.0), spine=(6.0, 0, 0), glitch=0.3)
    click = dict(point, shoulder_L=(-86.0, -8.0, 0), elbow_L=(-14.0, 0, 0), error=1.0)
    return keyed(t, [(0.0, P()), (0.35, point), (0.5, click), (0.7, point), (1.0, P())])


def a_cast_r(t):
    # Delete: crouch (start-up), dash low, then 0.6 s later a spinning roundhouse kick.
    crouch = P(spine=(26.0, 0, 0), thigh_L=(-50.0, -8.0, 0), knee_L=(80.0, 0, 0), thigh_R=(20.0, 8.0, 0), knee_R=(60.0, 0, 0),
               hips_z=-0.2, shoulder_R=(40.0, 30.0, 0), shoulder_L=(30.0, -30.0, 0), error=1.0, glitch=0.5)
    dash = P(spine=(42.0, 0, 0), hips_y=-0.12, hips_z=-0.12, thigh_L=(-60.0, -8.0, 0), knee_L=(40.0, 0, 0), thigh_R=(40.0, 8.0, 0),
             knee_R=(70.0, 0, 0), shoulder_R=(60.0, 30.0, 0), shoulder_L=(50.0, -30.0, 0), head=(-20.0, 0, 0), glitch=0.5, burst=0.3)
    chamber = P(spin=-90.0, thigh_R=(-80.0, 30.0, 0), knee_R=(90.0, 0, 0), spine=(-10.0, 0, 0), shoulder_L=(-40.0, -60.0, 0),
                shoulder_R=(-40.0, 60.0, 0), glitch=0.3)
    kick = P(spin=-270.0, thigh_R=(-95.0, 80.0, 0), knee_R=(5.0, 0, 0), spine=(-18.0, 0, -20.0), shoulder_L=(-30.0, -80.0, 0),
             shoulder_R=(-30.0, 80.0, 0), burst=0.9, glitch=0.6, error=1.0)
    return keyed(t, [(0.0, P()), (0.12, crouch), (0.22, dash), (0.62, dash), (0.74, chamber), (0.84, kick), (0.92, dict(kick, spin=-360.0)),
                     (1.0, P(spin=-360.0))])


def a_hurt(t):
    hit = P(spine=(-16.0, 0, 6.0), head=(-24.0, 0, 14.0), hips_y=0.05, shoulder_L=(-10.0, -30.0, 0), knee_L=(14.0, 0, 0),
            knee_R=(14.0, 0, 0), hips_z=-0.03, error=1.0, glitch=0.8)
    return keyed(t, [(0.0, P()), (0.15, hit), (0.35, hit), (1.0, P())])


def a_stun(t):
    sway = 0.0 if t < 0.4 else math.sin((t - 0.4) / 0.6 * TAU)
    daze = P(spine=(18.0, 0, 6.0 * sway), head=(34.0, 0, 18.0 * sway), shoulder_R=(2.0, 8.0, 0), elbow_R=(-10.0, 0, 0),
             shoulder_L=(0.0, -10.0, 0), elbow_L=(-10.0, 0, 0), knee_L=(16.0, 0, 0), knee_R=(12.0, 0, 0), hips_z=-0.03,
             error=1.0, glitch=0.7, fan=0.0)
    return keyed(t, [(0.0, P()), (0.4, daze), (1.0, daze)]) if t < 0.4 else daze


def a_recall(t):
    # Uploading: he dissolves into rising pixels and rebuilds (loop).
    if t < 0.3:
        return keyed(t / 0.3, [(0.0, P()), (1.0, P(head=(-14.0, 0, 0), glitch=0.3, vis=0.8))])
    s = math.sin((t - 0.3) / 0.7 * TAU)
    return P(head=(-14.0, 0, 0), glitch=0.35, vis=0.55 + 0.2 * s, error=1.0 if s > 0.7 else 0.0)


def a_spawn(t):
    return keyed(t, [(0.0, P(vis=0.0, burst=1.0, glitch=0.8)), (0.3, P(vis=0.3, gather=0.6, glitch=0.8)), (0.65, P(vis=0.9, gather=0.9, glitch=0.5)),
                     (0.85, P(vis=1.0, error=1.0, glitch=0.4)), (1.0, P())])


def a_death(t):
    buckle = P(thigh_L=(-30.0, -6.0, 0), knee_L=(80.0, 0, 0), thigh_R=(-20.0, 6.0, 0), knee_R=(90.0, 0, 0), hips_z=-0.36,
               spine=(30.0, 0, 0), head=(40.0, 0, 20.0), shoulder_R=(0.0, 20.0, 0), shoulder_L=(0.0, -20.0, 0), error=1.0, glitch=0.9,
               fan=0.0)
    gone = dict(buckle, vis=0.15, burst=1.0, glitch=0.5)
    return keyed(t, [(0.0, P()), (0.3, buckle), (0.6, dict(buckle, vis=0.6, burst=0.4)), (1.0, gone)])


N_ANIMS = {
    "idle": (16, a_idle, True), "fidget": (18, a_fidget, False), "walk": (16, a_walk, True), "run": (14, a_run, True),
    "attack": (12, a_attack, False), "attack2": (12, a_attack2, False), "cast_q": (20, a_cast_q, False),
    "cast_w": (12, a_cast_w, False), "cast_e": (12, a_cast_e, False), "cast_r": (24, a_cast_r, False),
    "hurt": (12, a_hurt, False), "stun": (12, a_stun, False), "recall": (16, a_recall, False), "spawn": (16, a_spawn, False),
    "death": (16, a_death, False),
}


def pose_at(fn, t):
    p = fn(t)
    p["fx_t"] = t
    return p


def cyber_lights(s):
    rim = bpy.data.objects.new("rim_cyan", bpy.data.lights.new("rim_cyan", "SUN"))
    rim.data.energy = 1.6
    rim.data.use_shadow = False
    rim.data.color = CYAN
    rim.rotation_euler = (R(-58.0), R(-20.0), R(10.0))
    s.collection.objects.link(rim)
    mag = bpy.data.objects.new("rim_mag", bpy.data.lights.new("rim_mag", "SUN"))
    mag.data.energy = 0.8
    mag.data.use_shadow = False
    mag.data.color = MAGENTA
    mag.rotation_euler = (R(-50.0), R(30.0), R(-40.0))
    s.collection.objects.link(mag)


def nmain():
    s = reset_scene("ava")
    s.camera.data.ortho_scale = ORTHO["null"]
    s.render.resolution_x = s.render.resolution_y = RES
    s.cycles.samples = 28
    cyber_lights(s)
    build_null()
    if WHAT.startswith("preview"):
        if WHAT == "preview_zoom":
            s.camera.data.ortho_scale = 2.4
            s.camera.location = (s.camera.location[0], s.camera.location[1] + 0.45, s.camera.location[2] + 0.55)
        pdir = os.path.join(OUT, "preview")
        os.makedirs(pdir, exist_ok=True)
        pick = [("idle", 0.0), ("run", 0.25), ("attack", 0.5), ("cast_q", 0.8), ("cast_w", 0.4), ("cast_e", 0.5),
                ("cast_r", 0.86), ("fidget", 0.2), ("death", 0.8)]
        if ONLY:
            pick = [x for x in pick if x[0] in ONLY]
        for name, t in pick:
            for d in (1, 2, 6):
                apply_n(pose_at(N_ANIMS[name][1], t), yaw(d))
                render_to(os.path.join(pdir, "%s_d%d.png" % (name, d)))
        return
    if WHAT == "portrait":
        cam = s.camera
        cam.data.type = "PERSP"
        cam.data.lens = 85.0
        cam.location = (0.75, -3.3, 2.2)
        cam.rotation_euler = (R(80.0), 0, R(13.0))
        s.render.resolution_x = s.render.resolution_y = 192
        for o in s.objects:
            if o.is_shadow_catcher:
                o.hide_render = True
        p = pose_at(a_idle, 0.25)
        p.update(glitch=0.0, head=(-4.0, 0, -10.0))
        apply_n(p, yaw(2) + R(-20.0))
        os.makedirs(os.path.join(OUT, "base"), exist_ok=True)
        render_to(os.path.join(OUT, "base", "portrait.png"))
        return
    base = os.path.join(OUT, "base")
    for name, (n, fn, loop) in N_ANIMS.items():
        if ONLY and name not in ONLY:
            continue
        d_out = os.path.join(base, name)
        os.makedirs(d_out, exist_ok=True)
        for d in range(DIRS):
            for f in range(n):
                t = f / n if loop else f / max(n - 1, 1)
                apply_n(pose_at(fn, t), yaw(d))
                render_to(os.path.join(d_out, "d%d_f%02d.png" % (d, f)))
        print("RENDERED", name, n, "frames x", DIRS)


nmain()
