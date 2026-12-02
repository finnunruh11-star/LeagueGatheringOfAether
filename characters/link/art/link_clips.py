"""Link's animation clips: key poses per frame (see link_anim.NEUTRAL for the parameters).

Clip names are the engine keys from CONTRACT.md ("#n" marks the n-th variant of a list, e.g.
"attack#1"). Hand positions are in rig space but carried along with the chest's translation, so a
hand at (0.4, 0.1, 1.1) stays in front of him while he bobs, crouches or lunges.
Every one-shot starts and ends on its set's stance (STANCE = idle frame 0, GUARD, CHARGE, DRAW,
PERCH) so cross-fades are seamless, and the feet keep the same anchor: the rig origin is the unit
position in game. Steps that the engine performs (q1/q2 slides, plunge, hookshot_zip, bomb_launch)
are animated in place: the hips stay over the origin and the engine adds the travel and the jump
height. While the engine lifts the sprite (airborne frames, see `ground`) no shadow is baked: the
engine draws its own.
Link is LEFT-handed: the Master Sword is in his left hand (handL / aimL), the Hylian Shield on his
right forearm (handR / shieldN), gadgets in the right hand. For E gadgets the shield is slung on his
back for the duration (shieldback), for the bow both sword and shield are (swordback).
"""
import math

import link_model as model
from link_anim import add, mix, norm, pose, sample


class Clip:
    def __init__(self, name, frames, fps, keys, loop=False, hit=None, land=None, extra=None, stride=0.0, pre=None, props=None,
                 over=None, ground=None):
        self.name, self.frames, self.fps, self.loop = name, frames, fps, loop
        self.pre = pre                  # pose the cloth starts from: it whips into the first key over a couple of frames
        self.keys = sorted([(k[0], k[1], k[2] if len(k) > 2 else 1.0) for k in keys], key=lambda k: k[0])
        self.hit, self.land = hit, land
        self.extra = extra or {}        # extra sprite.json fields (e.g. loop_from)
        self.stride = stride            # meters per loop (locomotion cycles) -> "speed"
        self.props = props or []        # [(from frame, {group: 0/1})] changes to the default visible props
        self.over = over or {}          # {frame: {param: value}} set after interpolation (blinks, shouts)
        self.ground = ground or []      # [(from frame, "ground" | "pillar" | "none")] baked shadow
        self.loop_from = int(self.extra.get("loop_from", 0)) if loop else 0

    def pose_at(self, t):
        if self.loop and self.loop_from:
            # intro plays once; keys must include frame `frames` equal to frame `loop_from`
            lf, span = self.loop_from, self.frames - self.loop_from
            if t >= lf:
                t = lf + (t - lf) % span
            return sample(self.keys, t)
        if self.loop:
            return sample(self.keys, t, self.frames)
        return sample(self.keys, t)

    def shown(self, f):
        vis = set(model.DEFAULT_SHOWN)
        for t, ch in self.props:
            if f >= t:
                for g, v in ch.items():
                    if v:
                        vis.add(g)
                    else:
                        vis.discard(g)
        return vis

    def ground_at(self, f):
        mode = "ground"
        for t, m in self.ground:
            if f >= t:
                mode = m
        return mode


def every(n, fn, step=1):
    """Keys at frames 0, step, ... < n from fn(frame) -> pose (cycles defined by formulas)."""
    return [(f, fn(f)) for f in range(0, n, step)]


def az(deg, el=0.0):
    """Unit vector at azimuth `deg` (0 = forward, +90 = his left, -90 = his right), elevation `el` (+ up)."""
    a, e = math.radians(deg), math.radians(el)
    return (math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e))


def ramp(n, a, b, t0, t1):
    """Value at frame n going from a (at t0) to b (at t1), smoothstep, clamped."""
    u = min(max((n - t0) / max(t1 - t0, 1e-6), 0.0), 1.0)
    u = u * u * (3 - 2 * u)
    return a + (b - a) * u


# ------------------------------------------------------------------------------ stances ---

# Combat-ready stance of a left-handed swordsman: right (shield) side forward, sword low and forward
# in the left hand, shield up on the right forearm, knees soft.
STANCE = pose(
    body=(-0.012, 0.004, -0.045),
    hips=(14, 3, -2), spine=(-3, 2, 1), chest=(6, 3, 2), neck=(-8, -2, 0), head=(-10, -3, 2),
    footR=(0.12, -0.1, 0.08), fyawR=-10, kneeR=(1, -0.1, 0),
    footL=(-0.12, 0.15, 0.08), fyawL=32, kneeL=(1, 0.35, 0),
    handL=(0.13, 0.25, 0.89), aimL=norm((0.86, 0.38, -0.22)), elbowL=(-0.3, 1, -0.4), rollL=0,
    handR=(0.2, -0.08, 1.06), aimR=norm((0.2, 0.3, 1.0)), elbowR=(-0.3, -1, -0.5),
    shieldN=norm((1, -0.35, 0.05)), shieldU=(0, 0, 1),
)

# W: braced behind the raised shield (forearm across the body, face forward), the sword ready over it.
GUARD = pose(
    STANCE,
    body=(-0.02, 0.0, -0.1), hips=(10, 6, 0), spine=(0, 3, 0), chest=(4, 5, 0), neck=(-6, -5, 0), head=(-8, -6, 0),
    footR=(0.17, -0.12, 0.08), fyawR=-6, footL=(-0.17, 0.16, 0.08), fyawL=30,
    handR=(0.22, 0.06, 1.15), aimR=norm((0.2, 0.0, 1.0)), elbowR=(0.2, -1, -0.3),
    shieldN=(1.0, 0.0, 0.08), shieldU=(0, 0, 1),
    handL=(0.1, 0.21, 1.3), aimL=az(-4, 6), elbowL=(-0.4, 1, -0.2),
)

# Q3 charge: sword swept back low behind him on his left, deep crouch, shield forward.
CHARGE = pose(
    STANCE,
    body=(-0.02, 0.02, -0.2), hips=(28, 10, 0), spine=(6, 4, 0), chest=(24, 8, -2), neck=(-20, -6, 0), head=(-30, -8, 4),
    footR=(0.22, -0.15, 0.08), fyawR=-14, kneeR=(1, -0.3, 0), footL=(-0.2, 0.22, 0.08), fyawL=40, kneeL=(1, 0.6, 0),
    handL=(-0.15, 0.31, 0.82), aimL=az(165, -16), elbowL=(-0.4, 1, 0.2),
    handR=(0.26, -0.02, 1.02), aimR=norm((0.3, 0.3, 1.0)), elbowR=(-0.3, -1, -0.5), shieldN=norm((1, 0.1, 0.05)),
)

# R: Bow of Light at full draw. Right (bow) shoulder toward the target, the left hand draws the string
# to the jaw. Sword and shield are on his back.
DRAW = pose(
    STANCE,
    body=(0.0, 0.0, -0.05), hips=(36, 2, 0), spine=(16, 0, 0), chest=(26, -2, 3), neck=(-34, 0, 0), head=(-42, -6, 6),
    footR=(0.15, -0.05, 0.08), fyawR=40, kneeR=(1, -0.2, 0), footL=(-0.15, 0.15, 0.08), fyawL=75, kneeL=(1, 0.5, 0),
    handR=(0.56, -0.05, 1.36), aimR=(0.0, 0.0, 1.0), elbowR=(-0.2, -1, -0.4),
    handL=(0.04, -0.04, 1.42), aimL=(1.0, 0.0, 0.0), elbowL=(-1.0, 0.4, 0.1),
    swordback=1.0, shieldback=1.0, nockw=0.0,
)

# Vantage: crouched lookout on top of the ice pillar, the sword fist shading his eyes with the blade
# resting back over his shoulder, the shield arm on his knee.
PERCH = pose(
    STANCE,
    body=(0.02, 0.0, -0.34), hips=(12, 18, 0), spine=(0, 6, 0), chest=(4, 6, 0), neck=(-6, -10, 0), head=(-8, -10, 2),
    footR=(0.16, -0.13, 0.08), fyawR=-12, kneeR=(1, -0.5, 0.3), footL=(-0.1, 0.17, 0.1), toeL=-28, fyawL=25, kneeL=(1, 0.5, -0.1),
    handL=(0.2, 0.06, 1.5), aimL=az(140, -6), elbowL=(0.3, 1, -0.3),
    handR=(0.26, -0.16, 0.8), aimR=norm((0.4, 0.2, 1.0)), elbowR=(-0.3, -1, -0.2), shieldN=norm((0.85, -0.5, 0.1)),
    wind=(-1.5, 1.0, 0.3),
)


# ---------------------------------------------------------------------------- idle / fidgets ---

def idle():
    """24 frames @12: weight sways onto the back foot and over to the front foot, two breaths,
    the sword tip circles a little and the shield drifts; a blink."""
    b = STANCE

    def at(f):
        ph = 2 * math.pi * f / 24
        w = math.cos(ph)                # +1 weight on the back (left) foot, -1 on the front foot
        s1 = math.sin(ph)
        br = math.sin(2 * ph)           # breathing
        return pose(b,
                    body=add(b["body"], (-0.016 * w, 0.02 * w, -0.004 - 0.005 * w + 0.005 * br)),
                    hips=add(b["hips"], (2.0 * w, 0.0, -3.0 * w)),
                    spine=add(b["spine"], (0.0, -1.0 * br, 2.0 * w)),
                    chest=add(b["chest"], (-1.5 * w, -2.0 * br, 2.4 * w)),
                    neck=add(b["neck"], (0.8 * w, 0.6 * br, -0.6 * w)),
                    head=add(b["head"], (1.2 * w + 2.5 * s1, 1.0 * br, -0.8 * w)),
                    shL=(2.0 + 2.5 * br, 0.0), shR=(2.0 + 2.5 * br, 0.0),
                    handL=add(b["handL"], (0.012 * s1, 0.008 * w, 0.014 * br)),
                    aimL=norm(add(b["aimL"], (0.0, 0.07 * s1, 0.06 * br - 0.03 * w))),
                    handR=add(b["handR"], (-0.012 * w, 0.006 * s1, 0.016 * br)),
                    shieldN=norm(add(b["shieldN"], (0.0, 0.06 * s1, 0.03 * br))))
    keys = [(f, at(f)) for f in range(0, 24, 3)]
    return Clip("idle", 24, 12, keys, loop=True, over={16: {"blink": 1.0}})


def fidget_twirl():
    """Fidget (a): twirls the Master Sword twice at his side, then raises the blade and checks the edge."""
    b = STANCE
    ready = pose(b, handL=(0.18, 0.32, 1.0), aimL=az(5, 0), elbowL=(-0.4, 1, -0.3), chest=(10, 2, 2), head=(-12, 2, 4))
    spin = [az(0, -90), az(180, 0), az(0, 90), az(0, 0)]
    keys = [(0, b, 0), (3, ready)]
    for i in range(8):
        keys.append((4 + i, pose(ready, aimL=norm(add(spin[i % 4], (0.0, 0.08, 0.0))), handL=add(ready["handL"], (0.0, 0.0, 0.01 * (i % 2))))))
    look = pose(b, handL=(0.24, 0.08, 1.36), aimL=az(-62, 6), elbowL=(0.0, 1, -0.5), rollL=0, chest=(-4, 2, 0), neck=(4, 6, 0),
                head=(10, 10, -10), shR=(3, 0))
    look2 = pose(look, aimL=az(-58, 2), rollL=40, head=(12, 12, -12))
    nod = pose(look2, head=(8, 18, -8))
    keys += [(12, ready), (14, look), (17, look2, 0.6), (20, look2), (22, nod), (25, mix(nod, b, 0.6)), (29, b, 0)]
    return Clip("fidget", 30, 15, keys, over={18: {"blink": 1.0}})


def fidget_slate():
    """Fidget (b): takes the Sheikah Slate from his hip, glances at it, taps it, clips it back."""
    b = STANCE
    reach = pose(b, handR=(0.02, -0.21, 0.93), aimR=(1.0, 0.0, 0.0), elbowR=(-0.6, -1, 0.0), shieldN=norm((0.1, -1, -0.5)),
                 chest=(0, 2, -4), head=(-6, 10, -4))
    look = pose(b, handR=(0.3, -0.02, 1.16), aimR=(0.0, 1.0, 0.0), elbowR=(-0.3, -1, -0.6), shieldN=norm((0.0, -1, -0.6)),
                chest=(-2, 8, 0), neck=(-2, 14, 0), head=(4, 16, 0), handL=(0.06, 0.27, 0.88), aimL=az(28, -40))
    tap = pose(look, handR=(0.3, -0.02, 1.18), head=(4, 18, 2))
    keys = [(0, b, 0), (3, reach), (6, look), (11, look, 0), (12, tap, 0), (13, look), (18, look, 0.5), (20, reach), (22, reach, 0.4),
            (26, mix(reach, b, 0.7)), (29, b, 0)]
    return Clip("fidget#1", 30, 15, keys, props=[(4, {"slate": 1, "slate_hip": 0}), (21, {"slate": 0, "slate_hip": 1})],
                over={15: {"blink": 1.0}})


def fidget_cap():
    """Fidget (c): rolls his shield shoulder, stretches his neck, tugs the front of his cap."""
    b = STANCE
    low = pose(b, handR=(0.12, -0.2, 0.96), shieldN=norm((0.5, -1, 0.0)), shR=(4, 0))
    roll = [(8, 4), (4, 10), (-3, 6), (0, -2)]
    keys = [(0, b, 0), (2, low)]
    for i, (lf, fw) in enumerate(roll):
        keys.append((3 + i, pose(low, shR=(lf, fw), chest=(6, 3, 2 + fw * 0.3), head=(-10, -3, 2 + 6 * (1 if i % 2 else -1)))))
    stretch = pose(low, neck=(-8, -2, 10), head=(-10, -2, 14))
    tug = pose(b, handR=(0.17, -0.04, 1.64), aimR=(0.0, 1.0, 0.0), elbowR=(0.2, -1, -0.2), shieldN=norm((0.0, -1, 0.3)), head=(-8, 4, 0),
               neck=(-8, 2, 0))
    tug2 = pose(tug, handR=(0.18, -0.04, 1.6), head=(-8, 10, 0))
    keys += [(8, stretch), (10, stretch, 0.5), (13, tug), (15, tug2, 0), (16, tug2), (18, tug), (21, mix(tug, b, 0.5)), (24, pose(b, head=(-10, -3, -3))),
             (29, b, 0)]
    return Clip("fidget#2", 30, 15, keys, over={22: {"blink": 1.0}})


# ------------------------------------------------------------------------------ locomotion ---

# Walk (slowed, shield forward): crouched guard walk with long steps. Left ankle (x, z, toe pitch) per
# frame; the right foot is half a cycle later. Contact frames 0..8 move WALK_D per frame.
WALK_D = 0.1015         # 16 frames @24 fps: 0.1015 m x 82.13 px/m x 24 fps = 200 units/s
WALK_L = [(0.41 - WALK_D * i, z, t) for i, (z, t) in enumerate([(0.085, 14), (0.08, 4), (0.08, 0), (0.08, 0), (0.08, 0), (0.08, 0),
                                                                  (0.08, -2), (0.09, -10), (0.12, -28)])]
WALK_L += [(-0.43, 0.17, -48), (-0.33, 0.23, -32), (-0.15, 0.26, -12), (0.05, 0.25, 2), (0.23, 0.2, 10), (0.35, 0.14, 14),
           (0.42, 0.1, 16)]


def walk():
    def at(f):
        lx, lz, lt = WALK_L[f]
        rx, rz, rt = WALK_L[(f + 8) % 16]
        c = math.cos(2 * math.pi * f / 16)
        s = math.sin(2 * math.pi * f / 16)
        dz = -0.135 + 0.022 * abs(math.sin(2 * math.pi * f / 16))
        return pose(
            body=(0.0, 0.018 * s, dz),
            hips=(-8 * c, 8, -3 * s), spine=(3 * c, 3, 1.5 * s), chest=(5 * c + 4, 4, 1.5 * s), neck=(-2 * c - 2, -4, 0), head=(-2 * c - 2, -5, 0),
            footL=(lx, 0.1, lz), toeL=lt, footR=(rx, -0.1, rz), toeR=rt, fyawL=6, fyawR=-6,
            kneeL=(1, 0.12, -0.1), kneeR=(1, -0.12, -0.1),
            handR=(0.26 + 0.02 * c, -0.06, 1.1 + 0.01 * s), aimR=norm((0.2, 0.2, 1.0)), elbowR=(-0.3, -1, -0.5),
            shieldN=norm((1.0, -0.2, 0.05)),
            handL=(0.08 - 0.06 * c, 0.27, 0.92 + 0.02 * c), aimL=norm(add(az(25, -25), (0.0, 0.0, 0.08 * c))), elbowL=(-0.4, 1, -0.3),
            wind=(-1.6, 0, 0))
    return Clip("walk", 16, 24, every(16, at), loop=True, stride=WALK_D * 16)


# Run: ground contact frames 0..3 move RUN_STEP per frame = the world speed at 20 fps (~340 units/s).
RUN_STEP = 0.2073
RUN_L = [(0.27, 0.085, 10), (0.27 - RUN_STEP, 0.08, 0), (0.27 - 2 * RUN_STEP, 0.084, -6), (0.27 - 3 * RUN_STEP + 0.02, 0.13, -40),
         (-0.43, 0.24, -62), (-0.38, 0.36, -72), (-0.22, 0.43, -50), (0.02, 0.44, -20), (0.23, 0.37, 2), (0.35, 0.25, 12),
         (0.39, 0.15, 16), (0.35, 0.1, 14)]
RUN_Z = [-0.062, -0.088, -0.078, -0.05, -0.03, -0.04]


def run_pose(f):
    lx, lz, lt = RUN_L[f % 12]
    rx, rz, rt = RUN_L[(f + 6) % 12]
    c = math.cos(2 * math.pi * f / 12)          # +1 at frame 0 (left foot forward), -1 at frame 6
    s = math.sin(2 * math.pi * f / 12)
    return pose(
        body=(0.03, 0.012 * c, RUN_Z[f % 6]),
        hips=(-10 * c, 11, 2 * c), spine=(4 * c, 4, 0), chest=(16 * c, 5, -1.5 * c),
        neck=(-6 * c, -6, 0), head=(-4 * c, -8, 0),
        footL=(lx, 0.1, lz), toeL=lt, footR=(rx, -0.1, rz), toeR=rt, fyawL=5, fyawR=-5,
        kneeL=(1, 0.08, -0.2), kneeR=(1, -0.08, -0.2),
        # sword trailing low behind him in the left hand, swinging against the left leg
        handL=(-0.1 - 0.1 * c, 0.26, 0.92 + 0.03 * c), aimL=norm((-0.82 + 0.1 * c, 0.3, -0.55 - 0.06 * c)), elbowL=(-0.6, 0.8, -0.2),
        # shield arm pumping, shield on the outside of the forearm
        handR=(0.12 + 0.13 * c, -0.17, 1.02 + 0.05 * c), aimR=norm((0.3, 0.25, 1.0)), elbowR=(-0.7, -0.6, -0.3),
        shieldN=norm((0.55, -0.85, 0.05)), shieldU=norm((0.15 * s, 0, 1)),
        wind=(-7.5, 0, 0))


def run():
    return Clip("run", 12, 20, every(12, run_pose), loop=True, stride=RUN_STEP * 12)


def run_start():
    """Push-off into the run (plays while he already moves): rear foot drives, the lean comes first."""
    b = STANCE
    r0 = run_pose(0)
    lean = pose(b, body=(0.02, 0.0, -0.08), hips=(6, 14, 0), spine=(2, 4, 0), chest=(4, 6, 0), neck=(-4, -8, 0), head=(-6, -10, 0),
                footR=(0.06, -0.1, 0.08), footL=(-0.16, 0.13, 0.11), toeL=-34, fyawL=14,
                handL=(0.0, 0.27, 0.92), aimL=norm((-0.3, 0.4, -0.86)), handR=(0.24, -0.12, 1.06), wind=(-2.0, 0, 0))
    drive = pose(mix(lean, r0, 0.45), footR=(-0.14, -0.1, 0.09), toeR=-10, footL=(-0.02, 0.11, 0.3), toeL=-40, wind=(-4.0, 0, 0))
    reach = pose(mix(lean, r0, 0.8), footR=(-0.32, -0.1, 0.15), toeR=-45, footL=(0.2, 0.1, 0.24), toeL=8, wind=(-6.0, 0, 0))
    keys = [(0, b, 0), (1, lean), (2, drive), (3, reach), (4, r0, 0)]
    return Clip("run_start", 5, 24, keys)


def run_stop():
    """Plant the front foot, slide a little, settle back into the stance (ends exactly on idle frame 0)."""
    b = STANCE
    r3 = run_pose(3)
    plant = pose(r3, body=(0.0, -0.01, -0.07), hips=(-6, 0, 0), spine=(0, -2, 0), chest=(4, 0, 0), neck=(-2, 2, 0), head=(-4, 0, 0),
                 footR=(0.15, -0.1, 0.085), toeR=10, footL=(-0.36, 0.12, 0.2), toeL=-50, handL=(0.14, 0.27, 0.95), aimL=az(30, -20),
                 handR=(0.26, -0.12, 1.1), wind=(-3.0, 0, 0))
    slide = pose(plant, body=(0.0, 0.0, -0.11), footR=(0.2, -0.1, 0.08), toeR=4, footL=(-0.22, 0.15, 0.13), toeL=-20, hips=(4, -4, 0),
                 wind=(-1.0, 0, 0))
    catch = pose(mix(slide, b, 0.5), footL=(-0.12, 0.15, 0.08), toeL=0, footR=(0.18, -0.1, 0.08), body=(-0.02, 0.0, -0.1))
    settle = pose(mix(catch, b, 0.6), body=(-0.016, 0.004, -0.07))
    keys = [(0, r3, 0), (1, plant), (2, slide), (3, catch), (4, settle), (5, mix(settle, b, 0.7)), (6, b, 0)]
    return Clip("run_stop", 7, 24, keys)


def turn():
    """Pivot into a new facing (rendered in the new direction): starts turned 150 deg to his left and
    swings round on the lead foot into the run."""
    r0 = run_pose(0)
    piv = pose(STANCE, body=(0.0, 0.0, -0.1), hips=(0, 8, -12), chest=(0, 6, -8), head=(-20, -4, 0), neck=(-10, 0, 0),
               footR=(0.06, -0.1, 0.08), footL=(-0.2, 0.18, 0.14), toeL=-30, handL=(0.0, 0.32, 0.98), aimL=az(150, -20),
               handR=(0.2, -0.16, 1.04))
    keys = [(0, pose(piv, rot=(0, 0, 150)), 0), (1, pose(piv, rot=(0, 0, 112), footL=(-0.05, 0.2, 0.3))),
            (2, pose(mix(piv, r0, 0.45), rot=(0, 0, 58), footL=(0.12, 0.16, 0.28))), (3, pose(mix(piv, r0, 0.8), rot=(0, 0, 16))),
            (4, r0, 0)]
    return Clip("turn", 5, 24, keys)


# -------------------------------------------------------------------------- basic attacks ---

def _sword(p, hand, a, el=0.0, **kw):
    return pose(p, handL=hand, aimL=az(a, el), **kw)


def attack_slash():
    """Attack (a): forehand horizontal slash, his left to his right."""
    b = STANCE
    c1 = _sword(b, (0.02, 0.36, 0.96), 115, -5, body=(-0.03, 0.02, -0.06), hips=(20, 2, 2), chest=(16, 0, 3), head=(-18, 0, 2),
                elbowL=(-0.5, 1, -0.2), handR=(0.25, -0.04, 1.08), shieldN=(1.0, 0.0, 0.05))
    c2 = _sword(c1, (-0.06, 0.4, 1.0), 140, 0, chest=(28, 0, 4), head=(-24, 0, 0))
    c3 = _sword(c2, (-0.1, 0.4, 1.02), 158, 2, hips=(26, 4, 2), chest=(34, 0, 5), footR=(0.13, -0.1, 0.095), toeR=6)
    c4 = _sword(c3, (0.1, 0.41, 1.04), 100, 0, chest=(20, 4, 2), hips=(18, 6, 0), head=(-14, -2, 0))
    hit = _sword(b, (0.46, 0.06, 1.08), -38, 0, body=(0.04, -0.02, -0.085), hips=(-6, 9, 0), spine=(-4, 4, -2), chest=(-26, 8, -4),
                 neck=(10, -4, 0), head=(16, -6, 0), elbowL=(-0.3, 1, -0.2), footR=(0.15, -0.1, 0.08), footL=(-0.14, 0.15, 0.09), toeL=-10,
                 handR=(0.0, -0.3, 1.0), aimR=norm((0.2, -0.3, 1.0)), elbowR=(-0.5, -1, -0.2), shieldN=norm((0.3, -0.95, 0.1)),
                 wind=(-2.0, 0, 0))
    fol = _sword(hit, (0.28, -0.28, 1.02), -100, -5, chest=(-42, 8, -4), hips=(-12, 9, 0), elbowL=(-0.2, 1, -0.6), wind=(0, 0, 0))
    wrap = _sword(fol, (0.1, -0.35, 0.98), -145, -15, chest=(-48, 6, -4), elbowL=(0.0, 1, -0.6))
    settle = _sword(wrap, (0.12, -0.32, 0.96), -140, -22, chest=(-42, 6, -3), body=(0.03, -0.015, -0.08))
    back = mix(settle, b, 0.55, handL=(0.18, 0.06, 0.92), aimL=norm((0.75, -0.2, -0.6)))
    keys = [(0, b, 0), (1, c1), (2, c2), (3, c3, 0.4), (4, c4, 0.6), (5, hit, 0.4), (6, fol, 0.6), (7, wrap, 0.5), (8, settle, 0.4),
            (10, back), (12, mix(back, b, 0.75)), (13, b, 0)]
    return Clip("attack", 14, 24, keys, hit=5, over={5: {"mouth": 1.0}, 6: {"mouth": 0.6}})


def attack_backhand():
    """Attack (b): backhand return slash, his right to his left."""
    b = STANCE
    c1 = _sword(b, (0.16, -0.08, 1.12), -120, 10, chest=(-16, 2, -2), hips=(4, 3, 0), head=(4, -2, 0), elbowL=(0.2, 1, -0.6))
    c2 = _sword(c1, (0.18, -0.2, 1.18), -145, 15, chest=(-28, 2, -3), hips=(-4, 4, 0), head=(10, -2, 0))
    c3 = _sword(c2, (0.16, -0.24, 1.2), -165, 18, chest=(-36, 2, -4), hips=(-10, 4, 0), body=(-0.02, -0.02, -0.06), head=(14, -2, 0),
                footR=(0.13, -0.1, 0.095), toeR=6)
    c4 = _sword(c3, (0.3, -0.18, 1.12), -100, 5, chest=(-20, 4, -2), hips=(-2, 6, 0))
    hit = _sword(b, (0.46, 0.14, 1.08), 38, 0, body=(0.04, 0.02, -0.085), hips=(18, 9, 0), spine=(4, 4, 2), chest=(22, 8, 4),
                 neck=(-12, -4, 0), head=(-16, -6, 0), elbowL=(-0.3, 1, -0.4), footR=(0.15, -0.1, 0.08), footL=(-0.14, 0.15, 0.09), toeL=-10,
                 handR=(0.04, -0.34, 1.02), aimR=norm((0.2, -0.4, 1.0)), elbowR=(-0.5, -1, -0.2), shieldN=norm((0.2, -1.0, 0.1)),
                 wind=(-2.0, 0, 0))
    fol = _sword(hit, (0.3, 0.38, 1.02), 100, -5, chest=(34, 8, 4), hips=(24, 9, 0), elbowL=(-0.5, 1, -0.2), wind=(0, 0, 0))
    wrap = _sword(fol, (0.06, 0.42, 0.98), 145, -12, chest=(40, 6, 4))
    settle = _sword(wrap, (0.06, 0.4, 0.96), 140, -20, chest=(34, 6, 3), body=(0.03, 0.015, -0.08))
    back = mix(settle, b, 0.55, handL=(0.14, 0.3, 0.92), aimL=az(40, -25))
    keys = [(0, b, 0), (1, c1), (2, c2), (3, c3, 0.4), (4, c4, 0.6), (5, hit, 0.4), (6, fol, 0.6), (7, wrap, 0.5), (8, settle, 0.4),
            (10, back), (12, mix(back, b, 0.75)), (13, b, 0)]
    return Clip("attack#1", 14, 24, keys, hit=5, over={5: {"mouth": 1.0}, 6: {"mouth": 0.6}})


def attack_thrust():
    """Attack (c): forward thrust with a step (basic attacks don't move him: the body returns)."""
    b = STANCE
    c1 = _sword(b, (-0.02, 0.3, 1.02), 5, 5, chest=(16, 0, 2), hips=(18, 2, 0), head=(-16, 0, 0), elbowL=(-1, 0.6, -0.2),
                body=(-0.03, 0.01, -0.06))
    c2 = _sword(c1, (-0.1, 0.3, 1.04), 3, 4, chest=(22, 0, 2), footR=(0.16, -0.1, 0.11), toeR=8)
    c3 = _sword(c2, (-0.14, 0.29, 1.05), 2, 4, chest=(26, 0, 0), body=(-0.05, 0.01, -0.075), footR=(0.22, -0.1, 0.13), toeR=12)
    c4 = _sword(c3, (0.18, 0.23, 1.08), 0, 2, body=(0.04, 0.0, -0.09), chest=(4, 2, 0), footR=(0.34, -0.1, 0.1), toeR=6)
    hit = _sword(b, (0.66, 0.06, 1.12), -3, 0, body=(0.13, -0.02, -0.12), hips=(-10, 12, 0), spine=(-4, 4, 0), chest=(-22, 6, 0),
                 neck=(12, -8, 0), head=(18, -8, 0), elbowL=(-0.2, 1, -0.3), footR=(0.42, -0.1, 0.08), toeR=0, footL=(-0.14, 0.15, 0.1),
                 toeL=-20, fyawL=36, handR=(0.0, -0.3, 1.0), aimR=norm((0.2, -0.3, 1.0)), elbowR=(-0.5, -1, -0.2),
                 shieldN=norm((0.3, -0.95, 0.1)), wind=(-2.5, 0, 0))
    over = _sword(hit, (0.7, 0.05, 1.11), -3, -1, body=(0.14, -0.02, -0.122))
    pull = _sword(hit, (0.42, 0.12, 1.05), 2, -6, body=(0.1, -0.01, -0.1), wind=(0, 0, 0))
    step = pose(mix(pull, b, 0.5), footR=(0.25, -0.1, 0.11), toeR=6)
    keys = [(0, b, 0), (1, c1), (2, c2), (3, c3, 0.4), (4, c4, 0.5), (5, hit, 0.3), (6, over, 0.3), (7, pull), (9, step), (11, mix(step, b, 0.7)),
            (13, b, 0)]
    return Clip("attack#2", 14, 24, keys, hit=5, over={5: {"mouth": 1.0}, 6: {"mouth": 0.7}})


# ------------------------------------------------------------------------------------ Q ---

def q1():
    """Hero's Blade 1: quick forehand slash with a step. In place: the engine slides him 60 units during
    the windup; the front foot lifts and plants on the hit frame, the rear foot is left behind in the
    lunge and catches up in the recovery. The hips stay over the origin."""
    b = STANCE
    coil = _sword(b, (-0.08, 0.41, 0.98), 120, -8, body=(-0.02, 0.03, -0.08), hips=(22, 4, 2), spine=(6, 2, 0), chest=(22, 0, 4),
                  neck=(-12, 0, 0), head=(-22, 2, 0), footR=(0.13, -0.1, 0.12), toeR=8, footL=(-0.22, 0.15, 0.08),
                  elbowL=(-0.6, 0.8, -0.3), handR=(0.3, 0.0, 1.1), aimR=norm((0.4, 0.3, 1.0)), shieldN=norm((1, 0.15, 0.05)), wind=(0, 0, 0))
    coil2 = _sword(coil, (-0.13, 0.41, 1.0), 140, -5, hips=(26, 6, 2), chest=(26, 2, 4), footR=(0.12, -0.1, 0.15), toeR=14,
                   footL=(-0.33, 0.15, 0.085), body=(0.0, 0.03, -0.1))
    hit = _sword(b, (0.46, 0.02, 1.08), -40, 0, body=(0.0, -0.02, -0.13), hips=(-8, 14, 0), spine=(-6, 5, -2), chest=(-28, 8, -4),
                 neck=(12, -8, 0), head=(18, -10, 0), footR=(0.14, -0.11, 0.08), toeR=0, fyawR=-6, footL=(-0.42, 0.15, 0.095), toeL=-18,
                 fyawL=36, kneeL=(1, 0.4, -0.2), elbowL=(-0.3, 1, -0.2), handR=(-0.02, -0.32, 1.0), aimR=norm((0.2, -0.3, 1.0)),
                 elbowR=(-0.5, -1, -0.2), shieldN=norm((0.3, -0.95, 0.1)), wind=(-2.5, 0, 0))
    fol = _sword(hit, (0.26, -0.3, 1.02), -100, -5, chest=(-44, 9, -5), hips=(-14, 14, 0), neck=(16, -6, 0), head=(22, -8, 0),
                 elbowL=(-0.2, 1, -0.6), wind=(0, 0, 0))
    wrap = _sword(fol, (0.1, -0.36, 0.98), -145, -15, chest=(-50, 8, -5), elbowL=(0.0, 1, -0.6))
    settle = _sword(wrap, (0.12, -0.32, 0.96), -140, -22, chest=(-44, 7, -4), body=(0.0, -0.015, -0.12))
    lift = pose(mix(settle, b, 0.45), footL=(-0.3, 0.15, 0.14), toeL=-10, footR=(0.13, -0.105, 0.08), body=(-0.005, -0.005, -0.1),
                handL=(0.2, 0.06, 0.92), aimL=norm((0.75, -0.2, -0.6)))
    plant = pose(mix(lift, b, 0.6), footL=(-0.14, 0.15, 0.085), toeL=0)
    keys = [(0, b, 0), (1, coil, 0.6), (2, coil2, 0.3), (3, hit, 0.4), (4, fol, 0.6), (5, wrap, 0.5), (6, settle, 0.4), (8, lift),
            (9, plant), (11, b, 0)]
    return Clip("q1", 12, 24, keys, hit=3, over={3: {"mouth": 1.0}, 4: {"mouth": 0.7}, 5: {"mouth": 0.3}})


def q2():
    """Hero's Blade 2: heavier backhand (right to left) with a bigger in-place lunge (the engine slides him
    90 units), full weight transfer, the cap whips round."""
    b = STANCE
    c1 = _sword(b, (0.18, -0.18, 1.16), -140, 15, chest=(-30, 2, -3), hips=(-14, 4, 0), head=(14, -2, 0), neck=(8, 0, 0),
                elbowL=(0.2, 1, -0.6), footR=(0.13, -0.1, 0.11), toeR=6, footL=(-0.22, 0.15, 0.08), body=(-0.01, -0.02, -0.08))
    c2 = _sword(c1, (0.16, -0.24, 1.24), -162, 25, chest=(-36, 0, -4), hips=(-16, 6, 0), body=(0.0, -0.02, -0.1), footR=(0.12, -0.1, 0.15),
                toeR=14, footL=(-0.33, 0.15, 0.085))
    c3 = _sword(c2, (0.3, -0.2, 1.14), -105, 8, chest=(-15, 4, -2), hips=(-4, 10, 0), footL=(-0.42, 0.16, 0.09))
    hit = _sword(b, (0.42, 0.16, 1.05), 42, -2, body=(0.0, 0.02, -0.15), hips=(22, 16, 0), spine=(6, 6, 2), chest=(26, 10, 4),
                 neck=(-14, -8, 0), head=(-20, -10, 0), footR=(0.15, -0.11, 0.08), toeR=0, footL=(-0.46, 0.17, 0.1), toeL=-24, fyawL=40,
                 kneeL=(1, 0.5, -0.2), elbowL=(-0.4, 1, -0.3), handR=(0.0, -0.34, 1.0), aimR=norm((0.2, -0.4, 1.0)), elbowR=(-0.5, -1, -0.2),
                 shieldN=norm((0.2, -1.0, 0.1)), wind=(-3.0, 0, 0))
    fol = _sword(hit, (0.26, 0.4, 1.0), 105, -8, chest=(40, 10, 4), hips=(28, 16, 0), elbowL=(-0.5, 1, -0.2), wind=(0, 0, 0))
    wrap = _sword(fol, (0.04, 0.42, 0.96), 150, -15, chest=(46, 8, 4))
    settle = _sword(wrap, (0.06, 0.4, 0.95), 145, -22, chest=(40, 7, 3), body=(0.0, 0.015, -0.14))
    lift = pose(mix(settle, b, 0.4), footL=(-0.32, 0.15, 0.15), toeL=-10, body=(-0.005, 0.01, -0.11), handL=(0.16, 0.3, 0.92), aimL=az(40, -25))
    plant = pose(mix(lift, b, 0.55), footL=(-0.14, 0.15, 0.085), toeL=0)
    keys = [(0, b, 0), (1, c1, 0.6), (2, c2, 0.3), (3, c3, 0.5), (4, hit, 0.4), (5, fol, 0.6), (6, wrap, 0.5), (7, settle, 0.4), (9, lift),
            (10, plant), (12, mix(plant, b, 0.75)), (13, b, 0)]
    return Clip("q2", 14, 24, keys, hit=4, over={4: {"mouth": 1.0}, 5: {"mouth": 0.8}, 6: {"mouth": 0.4}})


def enter_spin():
    b = STANCE
    keys = [(0, b, 0), (2, mix(b, CHARGE, 0.45, handL=(-0.05, 0.38, 0.86), aimL=az(130, -12))), (4, mix(b, CHARGE, 0.9)),
            (5, CHARGE, 0)]
    return Clip("enter@spin", 6, 24, keys)


def idle_spin():
    """Holding the charge: the arm trembles with the stored power, slow breath."""
    jit = [(0.0, 0.0), (0.6, -0.4), (-0.5, 0.7), (0.3, -0.8), (-0.7, 0.2), (0.8, 0.5), (-0.2, -0.6), (0.5, 0.8), (-0.8, -0.2), (0.4, -0.5),
           (-0.4, 0.6), (0.7, -0.1)]

    def at(f):
        jx, jy = jit[f]
        br = math.sin(2 * math.pi * f / 12)
        return pose(CHARGE, body=add(CHARGE["body"], (0.002 * jx, 0.002 * jy, 0.004 * br)),
                    handL=add(CHARGE["handL"], (0.005 * jx, 0.005 * jy, 0.004 * jx)),
                    aimL=norm(add(CHARGE["aimL"], (0.0, 0.02 * jy, 0.02 * jx))), chest=add(CHARGE["chest"], (0.5 * jx, -1.0 * br, 0.0)),
                    head=add(CHARGE["head"], (0.4 * jy, 0.5 * br, 0.0)), shL=(2 + 2 * br, 0), shR=(2 + 2 * br, 0))
    return Clip("idle@spin", 12, 12, every(12, at), loop=True)


SHUFFLE_D = 0.1218      # 12 frames @20 fps: 200 units/s


def run_spin():
    """Shuffling forward in the charge stance: step-together, twice per loop."""
    def foot(f, center, swing):
        k = f % 6
        if k not in swing:
            planted = [j for j in range(6) if j not in swing]
            i = planted.index(k)
            return center + 1.5 * SHUFFLE_D - SHUFFLE_D * i, 0.08, 0
        i = swing.index(k)
        return center - 0.5 * SHUFFLE_D + SHUFFLE_D * i, 0.13, -8

    def at(f):
        rx, rz, rt = foot(f, 0.2, (4, 5))           # front foot steps on frames 4-5
        lx, lz, lt = foot((f + 3) % 6, -0.2, (4, 5))  # rear foot catches up three frames later
        k = (f % 6) / 6.0
        bob = -0.012 * math.cos(2 * math.pi * k)
        return pose(CHARGE, body=add(CHARGE["body"], (0.0, 0.0, bob)), footR=(rx, -0.15, rz), toeR=rt, footL=(lx, 0.22, lz), toeL=lt,
                    chest=add(CHARGE["chest"], (0.0, 0.0, 2 * math.sin(2 * math.pi * k))), wind=(-1.8, 0, 0))
    return Clip("run@spin", 12, 20, every(12, at), loop=True, stride=SHUFFLE_D * 12)


SPIN_EXT = pose(
    STANCE,
    body=(0.0, 0.0, -0.16), hips=(4, 8, 0), spine=(0, 3, 0), chest=(6, 4, 0), neck=(-4, -2, 0), head=(-6, -4, 0),
    footR=(0.18, -0.16, 0.08), fyawR=-20, footL=(-0.18, 0.2, 0.08), fyawL=30, kneeR=(1, -0.4, 0), kneeL=(1, 0.5, 0),
    handL=(0.3, 0.44, 1.0), aimL=az(55, -3), elbowL=(-0.2, 1, -0.2),
    handR=(0.08, -0.22, 1.06), aimR=norm((0.2, -0.2, 1.0)), elbowR=(-0.5, -1, -0.2), shieldN=norm((0.4, -0.9, 0.0)),
)


def _spin_keys(angles, ext):
    return [(f, pose(ext, rot=(0, 0, a))) for f, a in angles]


def spin():
    """Spin Attack: one full turn with the sword fully extended, a sharp stop, back to the stance."""
    unwind = pose(CHARGE, handL=(0.0, 0.45, 0.9), aimL=az(120, -6), chest=(14, 6, 0), hips=(16, 8, 0), rot=(0, 0, -18))
    stop = pose(SPIN_EXT, handL=(0.34, 0.36, 1.02), aimL=az(30, -4), chest=(-4, 4, 0), hips=(-2, 8, 0), body=(0.0, 0.0, -0.15), rot=(0, 0, -362))
    settle = pose(stop, rot=(0, 0, -357), handL=(0.32, 0.36, 1.0), aimL=az(34, -8))
    keys = [(0, CHARGE, 0), (1, unwind)]
    keys += _spin_keys([(2, -55), (3, -110), (4, -165), (5, -220), (6, -272), (7, -320)], SPIN_EXT)
    keys += [(8, stop, 0.4), (9, settle, 0), (11, pose(mix(settle, STANCE, 0.55), rot=(0, 0, -360))), (13, pose(STANCE, rot=(0, 0, -360)), 0)]
    return Clip("spin", 14, 30, keys, hit=2, over={2: {"mouth": 1.0}, 3: {"mouth": 1.0}, 4: {"mouth": 0.8}, 5: {"mouth": 0.5}})


SPIN_FULL_EXT = pose(
    SPIN_EXT,
    body=(0.0, 0.0, -0.22), hips=(4, 12, 0), chest=(6, 6, 0), footR=(0.22, -0.2, 0.08), footL=(-0.22, 0.24, 0.08),
    handL=(0.32, 0.48, 0.96), aimL=az(50, -6),
)
HEROIC = pose(
    STANCE,
    body=(0.0, 0.0, -0.1), hips=(14, 2, 0), spine=(0, -2, 0), chest=(4, -6, 0), neck=(-6, -4, 0), head=(-10, -10, 0),
    footR=(0.2, -0.14, 0.08), fyawR=-14, footL=(-0.18, 0.2, 0.08), fyawL=34,
    handL=(0.16, 0.26, 1.6), aimL=az(25, 62), elbowL=(-0.2, 1, -0.4),
    handR=(0.26, -0.04, 1.1), shieldN=(1.0, -0.1, 0.05),
)


def spin_full():
    """Great Spin: a faster double turn, lower and wider, ending raised to the sky."""
    unwind = pose(CHARGE, body=(-0.02, 0.02, -0.24), handL=(0.0, 0.46, 0.88), aimL=az(120, -8), chest=(14, 8, 0), hips=(16, 10, 0),
                  rot=(0, 0, -22))
    angles = [(2, -60), (3, -135), (4, -210), (5, -285), (6, -360), (7, -435), (8, -510), (9, -585), (10, -660), (11, -712)]
    stop = pose(SPIN_FULL_EXT, handL=(0.3, 0.38, 1.0), aimL=az(28, -2), rot=(0, 0, -724))
    hero = pose(HEROIC, rot=(0, 0, -720))
    hero2 = pose(hero, handL=(0.15, 0.26, 1.63), aimL=az(25, 66), body=(0.0, 0.0, -0.095))
    keys = [(0, pose(CHARGE, body=(-0.02, 0.02, -0.23)), 0), (1, unwind)] + _spin_keys(angles, SPIN_FULL_EXT)
    keys += [(12, stop, 0.4), (13, mix(stop, hero, 0.6), 0.6), (14, hero, 0.3), (15, hero2), (16, hero2, 0), (17, pose(mix(hero2, STANCE, 0.45), rot=(0, 0, -720)))]
    return Clip("spin_full", 18, 30, keys, hit=2, over={2: {"mouth": 1.0}, 3: {"mouth": 1.0}, 4: {"mouth": 1.0}, 5: {"mouth": 0.8},
                                                        14: {"mouth": 0.6}, 15: {"mouth": 0.6}})


def plunge():
    """Jump Strike: crouch, leap with the sword reversed point-down, plunge it into the ground on the
    land frame, pull it out and rise. In place: the engine moves him and adds the jump height."""
    b = STANCE
    prep = pose(b, body=(0.0, 0.0, -0.14), hips=(8, 14, 0), chest=(2, 8, 0), head=(-6, -10, 0), handL=(0.12, 0.24, 1.22), aimL=norm((0.1, 0.0, -1.0)),
                elbowL=(-0.4, 1, -0.2), handR=(0.22, -0.12, 1.08), footR=(0.12, -0.12, 0.08), footL=(-0.1, 0.15, 0.08), fyawL=20)
    crouch = pose(prep, body=(0.0, 0.0, -0.22), hips=(6, 20, 0), handL=(0.1, 0.26, 1.14), handR=(0.2, -0.16, 1.0))
    takeoff = pose(prep, body=(0.0, 0.0, -0.02), hips=(4, 2, 0), spine=(0, -4, 0), chest=(0, -8, 0), head=(-6, -16, 0),
                   footR=(0.06, -0.1, 0.1), toeR=-30, footL=(-0.08, 0.12, 0.12), toeL=-40, handL=(0.06, 0.16, 1.74), aimL=norm((0.2, -0.1, -1.0)),
                   elbowL=(-0.2, 1, 0.4), handR=(0.16, -0.24, 1.36), wind=(0, 0, -4))
    tuck = pose(takeoff, body=(0.0, 0.0, 0.0), hips=(4, 16, 0), chest=(0, 6, 0), head=(-6, 0, 0), footR=(0.12, -0.1, 0.38), toeR=-20,
                footL=(0.02, 0.12, 0.34), toeL=-30, kneeR=(1, -0.1, 0.3), kneeL=(1, 0.1, 0.3), handL=(0.1, 0.12, 1.74), wind=(0, 0, -1))
    apex = pose(tuck, chest=(0, -4, 0), head=(-6, -8, 0), handL=(0.04, 0.12, 1.78), aimL=norm((0.3, -0.05, -1.0)), wind=(0, 0, 0))
    dive = pose(tuck, hips=(4, 20, 0), chest=(0, 14, 0), head=(-4, 8, 0), footR=(0.08, -0.12, 0.22), footL=(-0.06, 0.13, 0.2),
                handL=(0.32, 0.08, 1.24), aimL=norm((0.1, 0.0, -1.0)), elbowL=(-0.4, 1, -0.2), wind=(0, 0, 3))
    land = pose(b, body=(0.0, 0.0, -0.33), hips=(8, 24, 0), spine=(0, 10, 0), chest=(0, 12, 0), neck=(-4, -10, 0), head=(-6, -6, 0),
                footR=(0.18, -0.15, 0.08), fyawR=-16, footL=(-0.16, 0.2, 0.1), toeL=-30, kneeR=(1, -0.5, 0.2), kneeL=(1, 0.6, 0),
                handL=(0.42, 0.06, 1.12), aimL=norm((0.06, 0.0, -1.0)), elbowL=(-0.5, 1, 0.0), handR=(0.2, -0.24, 0.98),
                shieldN=norm((0.6, -0.8, 0.0)), wind=(0, 0, 2))
    shake = pose(land, body=(0.0, 0.0, -0.34), handL=(0.42, 0.06, 1.11))
    pull = pose(mix(land, b, 0.4), handL=(0.3, 0.12, 1.2), aimL=norm((0.4, 0.1, -0.9)), body=(0.0, 0.0, -0.2))
    keys = [(0, prep, 0), (1, crouch, 0.5), (2, takeoff, 0.6), (4, tuck), (6, apex), (8, dive, 0.5), (9, land, 0), (10, shake, 0), (11, land, 0),
            (13, pull), (15, b, 0)]
    return Clip("plunge", 16, 24, keys, hit=2, land=9, ground=[(3, "none"), (9, "ground")], over={9: {"mouth": 1.0}, 10: {"mouth": 0.7}})


# ------------------------------------------------------------------------------------ W ---

def enter_shield():
    half = mix(STANCE, GUARD, 0.5, handR=(0.24, -0.06, 1.12))
    over = pose(GUARD, handR=(0.24, 0.07, 1.17), shieldN=(1.0, 0.0, 0.14))
    keys = [(0, STANCE, 0), (1, half, 0.6), (2, over, 0.5), (3, GUARD, 0)]
    return Clip("enter@shield", 4, 30, keys)


def idle_shield():
    def at(f):
        br = math.sin(2 * math.pi * f / 10)
        return pose(GUARD, body=add(GUARD["body"], (0.0, 0.0, -0.004 + 0.004 * br)), chest=add(GUARD["chest"], (0.0, -1.0 * br, 0.0)),
                    shL=(1.5 + 1.5 * br, 0), shR=(1.5 + 1.5 * br, 0), handL=add(GUARD["handL"], (0.0, 0.0, 0.006 * br)),
                    aimL=norm(add(GUARD["aimL"], (0.0, 0.015 * math.cos(2 * math.pi * f / 10), 0.0))),
                    handR=add(GUARD["handR"], (0.004 * br, 0.0, 0.004 * br)))
    return Clip("idle@shield", 10, 10, every(10, at, 2), loop=True)


SHIELD_WALK_D = 0.1339  # 12 frames @20 fps: 220 units/s


def _guard_walk_foot(f, phase):
    k = (f + phase) % 12
    if k <= 6:
        return 0.42 - SHIELD_WALK_D * k, (0.085 if k == 0 else (0.1 if k == 6 else 0.08)), (10 if k == 0 else (-24 if k == 6 else 0))
    sw = [(-0.32, 0.15, -40), (-0.12, 0.21, -18), (0.1, 0.22, 0), (0.28, 0.17, 10), (0.4, 0.11, 14)]
    return sw[k - 7]


def run_shield():
    """Advancing behind the raised shield: a crouched guard walk."""
    def at(f):
        lx, lz, lt = _guard_walk_foot(f, 0)
        rx, rz, rt = _guard_walk_foot(f, 6)
        s = math.sin(2 * math.pi * f / 12)
        c = math.cos(2 * math.pi * f / 12)
        dz = -0.135 + 0.022 * abs(s)
        return pose(GUARD, body=(0.0, 0.015 * s, dz), hips=(10 - 6 * c, 8, -2 * s), footL=(lx, 0.12, lz), toeL=lt, footR=(rx, -0.12, rz),
                    toeR=rt, fyawL=12, fyawR=-6, kneeL=(1, 0.2, -0.1), kneeR=(1, -0.15, -0.1), chest=(4 + 4 * c, 5, 1.5 * s),
                    handR=add(GUARD["handR"], (0.0, 0.0, 0.008 * abs(s))), wind=(-1.8, 0, 0))
    return Clip("run@shield", 12, 20, every(12, at), loop=True, stride=SHIELD_WALK_D * 12)


def exit_shield():
    keys = [(0, GUARD, 0), (2, mix(GUARD, STANCE, 0.45)), (4, mix(GUARD, STANCE, 0.88)), (5, STANCE, 0)]
    return Clip("exit@shield", 6, 24, keys)


def hurt_shield():
    """Blocked hit: the shield is shoved back against him, his heels slide, he braces again."""
    g = GUARD
    hit = pose(g, body=(-0.07, 0.0, -0.12), hips=(10, 0, 0), spine=(0, -4, 0), chest=(4, -6, 0), head=(-8, -2, 4), handR=(0.12, 0.05, 1.16),
               shieldN=(1.0, 0.0, 0.3), handL=(0.04, 0.22, 1.32), aimL=az(-2, 14), footR=(0.12, -0.12, 0.08), toeR=12,
               footL=(-0.22, 0.16, 0.08), wind=(2.0, 0, 0))
    slide = pose(hit, body=(-0.08, 0.0, -0.13), footR=(0.11, -0.12, 0.08), toeR=6, footL=(-0.24, 0.16, 0.08))
    keys = [(0, g, 0), (1, hit, 0), (2, slide, 0.5), (3, mix(slide, g, 0.45)), (5, g, 0)]
    return Clip("hurt@shield", 6, 24, keys, over={1: {"blink": 1.0}})


def parry():
    """Perfect guard: a sharp shield thrust on the hit frame, then a confident ready pose."""
    g = GUARD
    thrust = pose(g, body=(0.04, 0.0, -0.11), hips=(16, 8, 0), chest=(16, 6, 0), neck=(-12, -4, 0), head=(-14, -6, 0),
                  handR=(0.4, 0.04, 1.18), shieldN=(1.0, 0.0, 0.12), footR=(0.2, -0.12, 0.08), handL=(0.0, 0.3, 1.22), aimL=az(10, 22),
                  wind=(-2.5, 0, 0))
    over = pose(thrust, handR=(0.43, 0.04, 1.19))
    ready = pose(STANCE, body=(0.0, 0.0, -0.06), chest=(4, -2, 2), head=(-8, -8, 4), handL=(0.26, 0.22, 1.12), aimL=az(12, 34),
                 elbowL=(-0.3, 1, -0.4), handR=(0.2, -0.12, 1.02))
    keys = [(0, g, 0), (1, thrust, 0), (2, over, 0.4), (3, mix(over, g, 0.3)), (5, ready), (7, ready, 0.5), (9, mix(ready, STANCE, 0.6)), (11, STANCE, 0)]
    return Clip("parry", 12, 24, keys, hit=1, over={1: {"mouth": 0.8}})


def deflect():
    """Perfect parry of a projectile: an angled shield swipe batting it away to his right."""
    g = GUARD
    swipe = pose(g, chest=(-22, 6, -2), hips=(-6, 8, 0), head=(-2, -6, 0), handR=(0.26, -0.28, 1.2), aimR=norm((0.2, -0.3, 1.0)),
                 elbowR=(-0.3, -1, -0.2), shieldN=az(-55, 10), handL=(0.0, 0.3, 1.18), aimL=az(20, 18), wind=(0, 2.0, 0))
    far = pose(swipe, chest=(-30, 6, -2), handR=(0.18, -0.34, 1.18), shieldN=az(-75, 8))
    keys = [(0, g, 0), (1, swipe, 0), (2, far, 0.5), (3, far, 0), (6, mix(far, STANCE, 0.6)), (9, STANCE, 0)]
    return Clip("deflect", 10, 24, keys, hit=1)


def bash():
    """Shoulder charge with the shield, short in-place step (hips stay over the origin)."""
    b = STANCE
    coil = pose(b, body=(-0.02, 0.0, -0.11), hips=(22, 6, 0), chest=(18, 4, 0), neck=(-14, -2, 0), head=(-20, -4, 0),
                handR=(0.14, -0.06, 1.2), aimR=norm((0.2, 0.2, 1.0)), shieldN=(1.0, 0.0, 0.05), footR=(0.13, -0.1, 0.11), toeR=8,
                footL=(-0.2, 0.15, 0.08), handL=(-0.06, 0.3, 0.95), aimL=az(160, -25))
    hit = pose(coil, body=(0.0, 0.0, -0.13), hips=(28, 14, 0), spine=(4, 4, 0), chest=(24, 8, 0), neck=(-22, -6, 0), head=(-26, -8, 0),
               handR=(0.36, -0.04, 1.14), shieldN=(1.0, 0.0, 0.04), footR=(0.15, -0.11, 0.08), toeR=0, footL=(-0.42, 0.15, 0.095), toeL=-20,
               fyawL=36, handL=(-0.1, 0.32, 0.96), aimL=az(165, -25), wind=(-3.0, 0, 0))
    over = pose(hit, handR=(0.39, -0.04, 1.14))
    lift = pose(mix(hit, b, 0.45), footL=(-0.3, 0.15, 0.13), toeL=-10)
    plant = pose(mix(lift, b, 0.6), footL=(-0.14, 0.15, 0.085), toeL=0)
    keys = [(0, b, 0), (1, coil, 0.5), (2, hit, 0), (3, over, 0.4), (5, mix(over, b, 0.25)), (7, lift), (8, plant), (11, b, 0)]
    return Clip("bash", 12, 24, keys, hit=2, over={2: {"mouth": 1.0}, 3: {"mouth": 0.6}})


# ------------------------------------------------------------------------------------ E ---

def _sling(p, k):
    return pose(p, shieldback=k)


def bomb_throw():
    """Raises the Slate (rune), a remote bomb materializes in his right hand, overhand lob."""
    b = STANCE
    reach = _sling(pose(b, handR=(0.03, -0.22, 0.93), aimR=(1.0, 0.0, 0.0), elbowR=(-0.6, -1, 0.0), chest=(0, 2, -4)), 0.5)
    rune = _sling(pose(b, handR=(0.3, -0.06, 1.36), aimR=(0.0, 1.0, 0.0), elbowR=(-0.3, -1, -0.6), chest=(2, 2, 0), head=(-6, 2, 0)), 1.0)
    cock = _sling(pose(b, handR=(-0.06, -0.18, 1.62), aimR=(1.0, 0.0, 0.0), elbowR=(-0.2, -1, 0.4), chest=(-14, -6, -4), hips=(4, -2, 0),
                       head=(-2, -6, 0), footR=(0.14, -0.1, 0.1), toeR=8, items=1.0), 1.0)
    throw = _sling(pose(b, handR=(0.42, -0.1, 1.5), aimR=(0.0, 0.0, 1.0), elbowR=(-0.2, -1, -0.4), chest=(12, 8, 2), hips=(16, 8, 0),
                        head=(-12, -6, 0), footR=(0.15, -0.1, 0.08)), 1.0)
    fol = _sling(pose(throw, handR=(0.36, -0.12, 1.16), aimR=norm((0.6, 0.0, 0.8)), chest=(16, 12, 2)), 1.0)
    keys = [(0, b, 0), (1, reach), (2, pose(rune, items=0.4)), (3, cock, 0.5), (4, throw, 0), (5, fol), (7, fol, 0.5), (9, _sling(mix(fol, b, 0.5), 0.6)),
            (11, _sling(mix(fol, b, 0.85), 0.1)), (13, b, 0)]
    return Clip("bomb_throw", 14, 24, keys, hit=4,
                props=[(1, {"slate": 1, "slate_hip": 0}), (2, {"slate": 0, "slate_hip": 1, "bomb": 1}), (4, {"bomb": 0})],
                over={4: {"mouth": 0.6}})


def detonate():
    """A quick tap on the Slate, a twirl, and it is clipped back on his hip."""
    b = STANCE
    up = _sling(pose(b, handR=(0.3, -0.2, 1.5), aimR=(0.0, 1.0, 0.0), elbowR=(-0.3, -1, -0.4), head=(-6, 4, 0)), 0.7)
    tap = _sling(pose(up, handR=(0.36, -0.22, 1.56), head=(-6, 10, 0), chest=(8, 4, 0)), 1.0)
    tw1 = _sling(pose(tap, handR=(0.26, -0.2, 1.28), rollR=110, aimR=norm((0.0, 1.0, 0.4))), 1.0)
    tw2 = _sling(pose(tap, handR=(0.14, -0.24, 1.1), rollR=220, aimR=norm((0.4, 0.6, 0.2))), 1.0)
    hip = _sling(pose(b, handR=(0.03, -0.22, 0.94), aimR=(1.0, 0.0, 0.0), elbowR=(-0.6, -1, 0.0)), 0.6)
    keys = [(0, up, 0), (1, tap, 0), (2, tw1), (3, tw2), (4, hip), (6, _sling(mix(hip, b, 0.6), 0.2)), (7, b, 0)]
    return Clip("detonate", 8, 24, keys, hit=1, props=[(0, {"slate": 1, "slate_hip": 0}), (5, {"slate": 0, "slate_hip": 1})])


def boomerang_throw():
    """Sidearm throw with the right hand."""
    b = STANCE
    back = _sling(pose(b, handR=(-0.04, -0.33, 1.1), aimR=az(-150, 0), elbowR=(-0.4, -1, 0.2), chest=(-22, 2, -3), hips=(0, 4, 0),
                       head=(8, -2, 0), items=0.7), 0.6)
    back2 = _sling(pose(back, handR=(-0.12, -0.3, 1.12), chest=(-30, 2, -4), items=1.0, footR=(0.13, -0.1, 0.1), toeR=6), 1.0)
    rel = _sling(pose(b, handR=(0.42, -0.02, 1.08), aimR=az(30, 0), elbowR=(-0.3, -1, -0.3), chest=(16, 6, 2), hips=(18, 8, 0),
                      head=(-14, -4, 0), footR=(0.15, -0.1, 0.08)), 1.0)
    fol = _sling(pose(rel, handR=(0.26, 0.24, 1.0), aimR=az(80, -10), chest=(28, 8, 2)), 1.0)
    keys = [(0, b, 0), (1, back), (2, back2, 0.3), (3, rel, 0), (4, fol), (6, fol, 0.4), (8, _sling(mix(fol, b, 0.5), 0.6)),
            (10, _sling(mix(fol, b, 0.85), 0.1)), (11, b, 0)]
    return Clip("boomerang_throw", 12, 24, keys, hit=3, props=[(1, {"boomerang": 1}), (3, {"boomerang": 0})], over={3: {"mouth": 0.6}})


def boomerang_catch():
    """Catches the returning boomerang high, twirls it once and tucks it away."""
    b = STANCE
    catch = _sling(pose(b, handR=(0.32, -0.12, 1.32), aimR=(0.0, 0.0, 1.0), elbowR=(-0.3, -1, -0.4), head=(-8, -10, 0)), 0.8)
    absorb = _sling(pose(catch, handR=(0.24, -0.13, 1.25), body=(-0.02, 0.0, -0.06)), 1.0)
    tw1 = _sling(pose(absorb, handR=(0.2, -0.26, 1.18), rollR=120), 1.0)
    tw2 = _sling(pose(absorb, handR=(0.12, -0.28, 1.1), rollR=240), 1.0)
    tuck = _sling(pose(b, handR=(0.02, -0.24, 0.95), aimR=(1.0, 0.0, 0.0), elbowR=(-0.6, -1, 0.0), rollR=360), 0.6)
    keys = [(0, catch, 0), (1, absorb), (2, tw1), (3, tw2), (4, tuck), (6, _sling(mix(tuck, b, 0.6), 0.15)), (7, b, 0)]
    return Clip("boomerang_catch", 8, 24, keys, props=[(0, {"boomerang": 1}), (5, {"boomerang": 0})])


HOOK_AIM = pose(STANCE, handR=(0.5, -0.1, 1.3), aimR=(0.0, 0.0, 1.0), elbowR=(-0.3, -1, -0.4), chest=(14, 4, 0), hips=(18, 4, 0),
                neck=(-12, 0, 0), head=(-16, -4, 0), footR=(0.15, -0.1, 0.08), shieldback=1.0, pivot=(0, 0, 0.9))


def hookshot_fire():
    """Raises the arm-mounted hookshot, fires (recoil), holds the aim, lowers it."""
    b = STANCE
    rise = _sling(pose(b, handR=(0.3, -0.12, 1.2), aimR=(0.0, 0.0, 1.0), elbowR=(-0.4, -1, -0.3), items=0.8, chest=(8, 2, 0)), 0.6)
    kick = pose(HOOK_AIM, handR=(0.44, -0.1, 1.38), body=(-0.02, 0.0, -0.05), chest=(10, 0, 0))
    keys = [(0, b, 0), (1, rise), (2, HOOK_AIM, 0.4), (3, kick, 0), (4, pose(HOOK_AIM, handR=(0.48, -0.1, 1.33))), (6, HOOK_AIM),
            (7, _sling(mix(HOOK_AIM, b, 0.4), 0.8)), (8, _sling(mix(HOOK_AIM, b, 0.75), 0.4)), (9, b, 0)]
    return Clip("hookshot_fire", 10, 24, keys, hit=3, props=[(1, {"hookshot": 1, "hookclaw": 1}), (3, {"hookclaw": 0}), (8, {"hookshot": 0})])


def hookshot_zip():
    """Yanked off his feet by the hookshot, flying arm-first (in place: the engine moves and lifts him),
    lands on the land frame and recovers."""
    a = HOOK_AIM
    yank = pose(a, hips=(18, 30, 0), spine=(0, 8, 0), chest=(14, 8, 0), head=(-14, -20, 0), handR=(0.56, -0.08, 1.32),
                footR=(0.12, -0.1, 0.1), toeR=-30, footL=(-0.2, 0.15, 0.16), toeL=-50, wind=(-5, 0, 0))
    fly = pose(a, rot=(0, 62, 0), pivot=(0, 0, 0.9), hips=(14, 0, 0), spine=(0, 0, 0), chest=(10, 0, 0), neck=(-10, -30, 0), head=(-10, -30, 0),
               handR=(0.56, -0.08, 1.34), footR=(-0.28, -0.1, 0.36), toeR=-60, footL=(-0.36, 0.1, 0.22), toeL=-70, kneeR=(-0.2, 0, -1),
               kneeL=(-0.2, 0, -1), handL=(-0.24, 0.3, 1.02), aimL=az(172, -58), wind=(-11, 0, 0))
    fly2 = pose(fly, rot=(0, 66, 0), footR=(-0.3, -0.1, 0.32), footL=(-0.33, 0.12, 0.26))
    brake = pose(a, rot=(0, 24, 0), pivot=(0, 0, 0.9), hips=(10, -4, 0), chest=(8, -6, 0), head=(-10, 6, 0), footR=(0.24, -0.12, 0.2),
                 toeR=10, footL=(0.08, 0.16, 0.14), toeL=0, handR=(0.48, -0.1, 1.22), handL=(0.0, 0.36, 1.1), aimL=az(120, 0), wind=(-6, 0, 0))
    land = pose(STANCE, body=(0.0, 0.0, -0.26), hips=(12, 20, 0), chest=(6, 10, 0), head=(-10, -12, 0), footR=(0.18, -0.14, 0.08),
                footL=(-0.16, 0.18, 0.08), fyawL=30, kneeR=(1, -0.4, 0.2), kneeL=(1, 0.5, 0), handR=(0.4, -0.12, 1.06), aimR=(0.0, 0.0, 1.0),
                elbowR=(-0.3, -1, -0.4), handL=(0.06, 0.36, 0.96), aimL=az(140, -10), shieldback=1.0, pivot=(0, 0, 0.9), wind=(-2, 0, 0))
    rise = _sling(mix(land, STANCE, 0.5), 0.9)
    keys = [(0, a, 0), (1, yank, 0), (2, fly, 0.5), (5, fly2), (8, fly), (9, brake, 0.6), (10, land, 0), (11, pose(land, body=(0.0, 0.0, -0.24))),
            (12, rise), (13, STANCE, 0)]
    return Clip("hookshot_zip", 14, 24, keys, hit=1, land=10, ground=[(2, "none"), (10, "ground")],
                props=[(0, {"hookshot": 1}), (12, {"hookshot": 0})], over={1: {"mouth": 0.7}})


def cryonis():
    """Points the Slate down at the target spot; the ice rune pulses on the hit frame."""
    b = STANCE
    reach = _sling(pose(b, handR=(0.03, -0.22, 0.93), aimR=(1.0, 0.0, 0.0), elbowR=(-0.6, -1, 0.0), chest=(0, 2, -4)), 0.5)
    raise_ = _sling(pose(b, handR=(0.28, -0.12, 1.2), aimR=(0.0, 1.0, 0.0), elbowR=(-0.4, -1, -0.4), chest=(6, 4, 0)), 1.0)
    point = _sling(pose(b, handR=(0.5, -0.12, 1.2), aimR=(0.0, 1.0, 0.0), elbowR=(-0.3, -1, -0.3), chest=(12, 10, 0), hips=(18, 8, 0),
                        head=(-12, 10, 0), neck=(-8, 6, 0)), 1.0)
    wind_up = pose(point, handR=(0.44, -0.12, 1.3), body=(-0.01, 0.0, -0.06))
    pulse = pose(point, handR=(0.58, -0.12, 1.08), body=(0.0, 0.0, -0.12), hips=(20, 16, 0), chest=(12, 10, 0), head=(-12, 16, 0),
                 footR=(0.15, -0.1, 0.08), wind=(0.5, 0, 1.5))
    lift = pose(mix(pulse, raise_, 0.6), wind=(0, 0, 0))
    keys = [(0, b, 0), (1, reach), (2, raise_), (3, point), (4, wind_up, 0.4), (5, pulse, 0), (6, pose(pulse, handR=(0.56, -0.12, 1.1))),
            (8, pulse, 0.4), (9, lift), (10, reach), (12, _sling(mix(reach, b, 0.7), 0.2)), (13, b, 0)]
    return Clip("cryonis", 14, 24, keys, hit=5, props=[(2, {"slate": 1, "slate_hip": 0}), (10, {"slate": 0, "slate_hip": 1})])


def stasis():
    """Holds the Slate up like a camera toward the target; a sharp lock-on snap on the hit frame."""
    b = STANCE
    up = _sling(pose(b, handR=(0.22, -0.14, 1.22), aimR=(0.0, 1.0, 0.0), elbowR=(-0.4, -1, -0.4)), 0.6)
    aim = _sling(pose(b, handR=(0.5, -0.1, 1.5), aimR=(0.0, 1.0, 0.0), elbowR=(-0.3, -1, -0.5), chest=(14, 2, 0), hips=(18, 4, 0),
                      head=(-14, 0, 0), neck=(-8, 0, 0)), 1.0)
    snap = pose(aim, handR=(0.55, -0.1, 1.53), head=(-14, 4, -4), body=(0.02, 0.0, -0.05))
    keys = [(0, b, 0), (1, up), (2, aim, 0.4), (3, snap, 0), (4, pose(aim, handR=(0.53, -0.1, 1.52))), (6, aim, 0.5),
            (7, _sling(mix(aim, b, 0.4), 0.9)), (9, _sling(mix(aim, b, 0.75), 0.4)), (11, b, 0)]
    return Clip("stasis", 12, 24, keys, hit=3, props=[(1, {"slate": 1, "slate_hip": 0}), (8, {"slate": 0, "slate_hip": 1})])


def fairy():
    """Uncorks a bottle (the fairy itself is a separate prop), a relieved stretch, back to ready."""
    b = STANCE
    take = _sling(pose(b, handR=(0.2, -0.14, 1.15), aimR=(0.0, 0.0, 1.0), elbowR=(-0.4, -1, -0.3), items=0.7), 0.6)
    show = _sling(pose(b, handR=(0.3, -0.04, 1.38), aimR=(0.0, 0.0, 1.0), elbowR=(-0.3, -1, -0.5), head=(-8, -2, 0)), 1.0)
    pop = pose(show, aimR=norm((0.25, 0.0, 1.0)), handR=(0.31, -0.04, 1.42), head=(-8, -12, 0), chest=(4, -2, 0))
    look = pose(pop, head=(-8, -20, 0), neck=(-6, -8, 0), handR=(0.28, -0.06, 1.48))
    stretch = pose(look, body=(0.0, 0.0, -0.02), spine=(0, -6, 0), chest=(4, -10, 0), neck=(-6, -10, 0), head=(-6, -18, 0),
                   handR=(0.04, -0.24, 1.74), aimR=norm((-0.3, -0.2, 1.0)), elbowR=(0.0, -1, 0.4), handL=(0.0, 0.32, 1.66),
                   aimL=az(160, 40), elbowL=(0.0, 1, 0.4), shL=(10, 0), shR=(10, 0), footR=(0.12, -0.1, 0.08))
    relax = pose(b, body=(-0.01, 0.0, -0.06), chest=(6, 8, 2), head=(-10, 8, 2), shL=(-4, 0), shR=(-4, 0), handR=(0.1, -0.2, 0.98),
                 aimR=(1.0, 0.0, 0.0), shieldback=1.0)
    keys = [(0, b, 0), (1, take), (2, show), (3, pop, 0), (5, look), (7, mix(look, stretch, 0.6)), (9, stretch, 0.5), (11, stretch, 0.4),
            (13, relax), (15, relax, 0.5), (17, _sling(mix(relax, b, 0.5), 0.6)), (19, _sling(mix(relax, b, 0.85), 0.1)), (23, b, 0)]
    return Clip("fairy", 24, 20, keys, hit=3, props=[(1, {"bottle": 1, "cork": 1}), (3, {"cork": 0}), (15, {"bottle": 0})],
                over={3: {"mouth": 0.7}, 8: {"blink": 1.0}, 9: {"blink": 1.0}, 10: {"blink": 1.0}, 11: {"blink": 1.0}, 13: {"mouth": 0.3}})


def bomb_launch():
    """Shield Jump: blasted upward by his own bomb, a tucked forward flip, a three-point landing on the
    land frame, back up. In place (the engine adds the arc); the shield stays on his arm."""
    b = STANCE
    brace = pose(b, body=(0.0, 0.0, -0.15), hips=(10, 14, 0), chest=(4, 8, 0), head=(-8, -8, 0), handR=(0.14, -0.22, 0.92),
                 aimR=norm((0.4, -0.2, 1.0)), shieldN=norm((0.3, -0.5, -1.0)), shieldU=(1, 0, 0), handL=(0.06, 0.3, 0.96), aimL=az(120, -20),
                 pivot=(0, 0, 0.78))
    crouch = pose(brace, body=(0.0, 0.0, -0.22), hips=(8, 20, 0))
    blast = pose(b, body=(0.0, 0.0, 0.0), hips=(4, -4, 0), spine=(0, -6, 0), chest=(0, -10, 0), neck=(-4, -10, 0), head=(-6, -16, 0),
                 footR=(0.02, -0.08, 0.13), toeR=-40, footL=(-0.06, 0.08, 0.12), toeL=-45, handR=(0.04, -0.38, 1.42), aimR=norm((0.2, -0.5, 1.0)),
                 elbowR=(-0.2, -1, 0.2), shieldN=norm((0.0, -0.6, -1.0)), shieldU=(1, 0, 0), handL=(0.04, 0.4, 1.46), aimL=az(100, 40),
                 elbowL=(-0.2, 1, 0.2), pivot=(0, 0, 0.78), wind=(0, 0, -8))
    tuck = pose(b, body=(0.0, 0.0, -0.05), hips=(6, 30, 0), spine=(0, 14, 0), chest=(0, 14, 0), neck=(-4, 10, 0), head=(-6, 10, 0),
                footR=(0.14, -0.1, 0.5), toeR=-30, footL=(0.1, 0.12, 0.5), toeL=-30, kneeR=(1, -0.1, 0.5), kneeL=(1, 0.1, 0.5),
                handR=(0.24, -0.16, 0.98), aimR=norm((0.3, 0.3, 1.0)), shieldN=norm((1.0, -0.5, 0.0)), handL=(0.24, 0.18, 0.96),
                aimL=az(150, 30), pivot=(0, 0, 0.78), wind=(0, 0, -2))
    flip = []
    for f, a in ((3, 40), (4, 95), (5, 150), (6, 205), (7, 260), (8, 310), (9, 350)):
        flip.append((f, pose(tuck, rot=(0, a, 0), pivot=(0, 0, 0.78))))
    untuck = pose(b, body=(0.0, 0.0, -0.04), hips=(6, 10, 0), chest=(0, 4, 0), head=(-8, -6, 0), footR=(0.16, -0.14, 0.2), toeR=-10,
                  footL=(-0.12, 0.2, 0.16), toeL=-20, handR=(0.2, -0.36, 1.2), shieldN=norm((0.6, -0.8, 0.0)), handL=(0.04, 0.42, 1.2),
                  aimL=az(120, 10), rot=(0, 360, 0), pivot=(0, 0, 0.78), wind=(0, 0, 3))
    reach = pose(untuck, footR=(0.18, -0.15, 0.12), footL=(-0.16, 0.2, 0.1))
    land = pose(b, body=(0.02, 0.0, -0.42), hips=(10, 32, 0), spine=(0, 14, 0), chest=(4, 12, 0), neck=(-6, -22, 0), head=(-8, -20, 0),
                footL=(0.2, 0.18, 0.08), fyawL=10, kneeL=(1, 0.4, 0.2), footR=(-0.2, -0.14, 0.1), toeR=-60, fyawR=-10, kneeR=(1, -0.3, -0.6),
                handR=(0.3, -0.2, 0.62), aimR=norm((0.5, 0.2, 0.8)), elbowR=(-0.2, -1, 0.2), shieldN=norm((0.4, -0.9, 0.2)),
                handL=(-0.06, 0.48, 1.0), aimL=az(150, 8), elbowL=(-0.2, 1, -0.2), rot=(0, 360, 0), pivot=(0, 0, 0.78), wind=(0, 0, 2))
    keys = [(0, brace, 0), (1, crouch, 0.5), (2, blast, 0.5)] + flip + [(10, untuck), (11, reach, 0.6), (12, pose(reach, footR=(0.19, -0.15, 0.09))),
                                                                       (13, land, 0), (14, pose(land, body=(0.02, 0.0, -0.41)), 0),
                                                                       (15, pose(mix(land, b, 0.4), rot=(0, 360, 0))),
                                                                       (17, pose(b, rot=(0, 360, 0), pivot=(0, 0, 0.78)), 0)]
    return Clip("bomb_launch", 18, 24, keys, hit=2, land=13, ground=[(3, "none"), (13, "ground")], over={2: {"mouth": 0.8}, 13: {"mouth": 0.4}})


# ------------------------------------------------------------------------------------ R ---

def enter_bow():
    """The Bow of Light materializes in his right hand, the arrow is nocked and the draw begins.
    The feet stay under him (this also plays on top of the ice pillar)."""
    b = STANCE
    lift = pose(b, handL=(0.1, -0.02, 1.4), aimL=az(-140, 55), elbowL=(0.2, 1, 0.3), swordback=0.25, shieldback=0.35, chest=(2, 2, 0))
    over = pose(b, handL=(0.02, -0.11, 1.52), aimL=az(-150, 62), elbowL=(0.2, 1, 0.6), swordback=0.85, shieldback=0.8, head=(-6, -4, 0))
    let_go = pose(mix(b, DRAW, 0.25), handL=(0.06, 0.1, 1.3), aimL=(1.0, 0.0, 0.0), swordback=1.0, shieldback=1.0, nockw=1.0)
    bow_in = pose(mix(b, DRAW, 0.55), handR=(0.44, -0.07, 1.28), items=0.3, handL=(0.18, 0.02, 1.32), swordback=1.0, shieldback=1.0, nockw=1.0)
    grow = pose(mix(b, DRAW, 0.8), handR=(0.52, -0.06, 1.34), items=0.7, handL=(0.33, -0.04, 1.33), swordback=1.0, shieldback=1.0, nockw=1.0)
    nock = pose(DRAW, handL=(0.31, -0.04, 1.35), items=1.0, arrows=0.5)
    keys = [(0, b, 0), (1, lift), (2, over), (3, let_go), (4, bow_in), (5, grow), (6, nock), (7, pose(DRAW, handL=(0.26, -0.04, 1.39))),
            (8, pose(DRAW, handL=(0.14, -0.04, 1.41))), (9, pose(DRAW, handL=(0.08, -0.04, 1.42)), 0)]
    return Clip("enter@bow", 10, 24, keys, props=[(4, {"bow": 1}), (6, {"arrow": 1})])


def idle_bow():
    """Full draw: the string's tension makes the arms shake a little; slow breath."""
    jit = [(0.0, 0.0), (0.5, -0.3), (-0.4, 0.6), (0.3, -0.7), (-0.6, 0.2), (0.7, 0.4), (-0.2, -0.5), (0.4, 0.7), (-0.7, -0.2), (0.3, -0.4),
           (-0.3, 0.5), (0.6, -0.1)]

    def at(f):
        jx, jy = jit[f]
        br = math.sin(2 * math.pi * f / 12)
        return pose(DRAW, handL=add(DRAW["handL"], (0.003 * jx, 0.0, 0.003 * jy)), handR=add(DRAW["handR"], (0.0, 0.003 * jy, 0.003 * jx)),
                    body=add(DRAW["body"], (0.0, 0.0, 0.004 * br)), chest=add(DRAW["chest"], (0.0, -1.0 * br, 0.0)),
                    shL=(1 + br, 0), shR=(1 + br, 0))
    return Clip("idle@bow", 12, 12, every(12, at), loop=True, props=[(0, {"bow": 1, "arrow": 1})])


BOW_WALK_D = 0.1218     # 12 frames @20 fps: 200 units/s


def run_bow():
    """Stepping forward at full draw: the legs walk, the upper body holds the draw."""
    def foot(f, phase):
        k = (f + phase) % 12
        if k <= 6:
            return 0.36 - BOW_WALK_D * k, (0.085 if k == 0 else (0.1 if k == 6 else 0.08)), (10 if k == 0 else (-22 if k == 6 else 0))
        sw = [(-0.28, 0.14, -36), (-0.1, 0.19, -16), (0.08, 0.2, 0), (0.24, 0.16, 8), (0.34, 0.11, 12)]
        return sw[k - 7]

    def at(f):
        lx, lz, lt = foot(f, 0)
        rx, rz, rt = foot(f, 6)
        s = math.sin(2 * math.pi * f / 12)
        dz = -0.1 + 0.02 * abs(s)
        return pose(DRAW, body=(0.0, 0.012 * s, dz), hips=(12, 4, -2 * s), spine=(20, 0, 0), chest=(34, -2, 3), footL=(lx, 0.12, lz), toeL=lt,
                    footR=(rx, -0.1, rz), toeR=rt, fyawL=20, fyawR=0, kneeL=(1, 0.3, 0), kneeR=(1, -0.1, 0), wind=(-1.6, 0, 0))
    return Clip("run@bow", 12, 20, every(12, at), loop=True, stride=BOW_WALK_D * 12, props=[(0, {"bow": 1, "arrow": 1})])


def bow_fire():
    """Looses the Light Arrow (hit frame), recoil, the bow dissolves, sword and shield come back."""
    rel = pose(DRAW, handL=(-0.12, 0.04, 1.46), aimL=az(170, 10), nockw=1.0, handR=(0.53, -0.05, 1.4), head=(-42, -8, 6), wind=(-3, 0, 0))
    fol = pose(rel, handL=(-0.18, 0.08, 1.45), handR=(0.52, -0.05, 1.42), wind=(0, 0, 0))
    fade = pose(mix(fol, STANCE, 0.3), items=0.55, nockw=1.0, swordback=1.0, shieldback=1.0)
    reach = pose(mix(fol, STANCE, 0.55), items=0.15, handL=(0.02, -0.11, 1.52), aimL=az(-150, 62), elbowL=(0.2, 1, 0.6), swordback=1.0,
                 shieldback=0.8, nockw=1.0)
    draw_out = pose(STANCE, handL=(0.22, 0.12, 1.34), aimL=az(40, 30), elbowL=(-0.2, 1, -0.2), swordback=0.45, shieldback=0.45)
    keys = [(0, DRAW, 0), (1, rel, 0), (2, fol, 0.5), (4, fol, 0.4), (6, fade), (8, reach), (10, draw_out), (11, pose(draw_out, swordback=0.0,
                                                                                                                   shieldback=0.0, handL=(0.24, 0.2, 1.08), aimL=az(40, -5))),
            (13, STANCE, 0)]
    return Clip("bow_fire", 14, 24, keys, hit=1, props=[(0, {"bow": 1, "arrow": 1}), (1, {"arrow": 0}), (8, {"bow": 0})], over={1: {"mouth": 0.6}})


def exit_bow():
    """Cancelled: lowers the bow, it dissolves, sword and shield come back."""
    low = pose(DRAW, handL=(0.24, -0.04, 1.36), nockw=0.5, arrows=0.4, handR=(0.48, -0.08, 1.24))
    down = pose(mix(DRAW, STANCE, 0.35), nockw=1.0, items=0.6, swordback=1.0, shieldback=1.0, handR=(0.4, -0.12, 1.12))
    reach = pose(mix(DRAW, STANCE, 0.6), items=0.2, handL=(0.02, -0.11, 1.52), aimL=az(-150, 62), elbowL=(0.2, 1, 0.6), swordback=1.0,
                 shieldback=0.7, nockw=1.0)
    draw_out = pose(STANCE, handL=(0.22, 0.12, 1.3), aimL=az(40, 26), swordback=0.4, shieldback=0.3)
    keys = [(0, DRAW, 0), (1, low), (2, down), (3, reach), (5, draw_out), (6, pose(STANCE, handL=(0.2, 0.22, 1.0), aimL=az(40, -10))), (7, STANCE, 0)]
    return Clip("exit@bow", 8, 24, keys, props=[(0, {"bow": 1, "arrow": 1}), (2, {"arrow": 0}), (4, {"bow": 0})])


def idle_airbow():
    """Aerial Focus: hanging in mid-air at full draw (the engine holds him up), a knee drawn up, the
    other leg hanging, body tilted back, the cap floating."""
    def at(f):
        s = math.sin(2 * math.pi * f / 12)
        c = math.cos(2 * math.pi * f / 12)
        return pose(DRAW, rot=(2 * s, -10 + 2 * c, 0), pivot=(0, 0, 0.9), body=(0.0, 0.0, 0.02 * s), footR=(0.14, -0.08, 0.42 + 0.02 * s), toeR=-20,
                    kneeR=(1, -0.2, 0.4), footL=(-0.12, 0.14, 0.2 + 0.02 * c), toeL=-50, kneeL=(1, 0.3, 0), fyawL=40,
                    handL=add(DRAW["handL"], (0.0, 0.0, 0.004 * s)), wind=(-0.5, 0.0, 2.6 + 0.6 * s))
    return Clip("idle@airbow", 12, 12, every(12, at), loop=True, ground=[(0, "none")], props=[(0, {"bow": 1, "arrow": 1})])


# ----------------------------------------------------------------------------- Vantage ---

def enter_perch():
    """Lands in a crouch on top of the ice pillar."""
    drop = pose(PERCH, body=(0.0, 0.0, -0.06), hips=(6, 4, 0), chest=(0, 0, 0), footR=(0.12, -0.13, 0.16), toeR=-10, footL=(-0.06, 0.16, 0.18),
                toeL=-20, handL=(0.06, 0.42, 1.24), aimL=az(150, -20), handR=(0.2, -0.36, 1.2), wind=(0, 0, 3))
    impact = pose(PERCH, body=(0.02, 0.0, -0.42), hips=(14, 26, 0), handL=(0.18, 0.1, 1.38), handR=(0.3, -0.18, 0.74))
    keys = [(0, drop, 0), (1, impact, 0), (2, pose(PERCH, body=(0.02, 0.0, -0.32))), (5, PERCH, 0)]
    return Clip("enter@perch", 6, 24, keys, ground=[(0, "pillar")])


def idle_perch():
    """Crouched lookout, scanning the field, the wind tugging at his cap."""
    def at(f):
        ph = 2 * math.pi * f / 16
        s, c = math.sin(ph), math.cos(ph)
        g = math.sin(2 * ph)
        return pose(PERCH, head=add(PERCH["head"], (12 * s, 2 * c, 0)), neck=add(PERCH["neck"], (6 * s, 0, 0)),
                    body=add(PERCH["body"], (0.0, 0.0, 0.006 * g)), handL=add(PERCH["handL"], (0.0, 0.01 * s, 0.006 * g)),
                    chest=add(PERCH["chest"], (2 * s, -1.5 * g, 0)), wind=(-1.5 - 1.0 * c, 1.0 + 1.2 * s, 0.3 + 0.4 * g))
    return Clip("idle@perch", 16, 10, every(16, at, 2), loop=True, ground=[(0, "pillar")])


def exit_perch():
    """Hops down off the pillar (the engine lowers him to the ground)."""
    prep = pose(PERCH, body=(0.0, 0.0, -0.38), handL=(0.0, 0.34, 1.0), aimL=az(150, -10), handR=(0.1, -0.3, 0.96))
    jump = pose(STANCE, body=(0.04, 0.0, 0.0), hips=(8, 6, 0), chest=(0, -4, 0), head=(-8, 6, 0), footR=(0.06, -0.1, 0.12), toeR=-40,
                footL=(-0.12, 0.13, 0.14), toeL=-45, handL=(0.2, 0.36, 1.32), aimL=az(60, 20), handR=(0.32, -0.3, 1.3), wind=(0, 0, -2))
    fall = pose(jump, footR=(0.16, -0.12, 0.2), toeR=-5, footL=(0.0, 0.16, 0.16), toeL=-10, kneeR=(1, -0.2, 0.3), kneeL=(1, 0.2, 0.3), wind=(0, 0, 3))
    land = pose(STANCE, body=(0.0, 0.0, -0.17), hips=(14, 14, 0), chest=(6, 8, 0), handL=(0.16, 0.3, 0.92), handR=(0.24, -0.14, 1.0))
    keys = [(0, PERCH, 0), (1, prep), (2, jump, 0.5), (4, fall), (5, pose(fall, footR=(0.14, -0.12, 0.12), footL=(-0.06, 0.16, 0.12))),
            (6, land, 0), (7, mix(land, STANCE, 0.6))]
    return Clip("exit@perch", 8, 24, keys, ground=[(0, "pillar"), (3, "none"), (6, "ground")])


# ----------------------------------------------------------------------------- reactions ---

def hurt():
    b = STANCE
    hit = pose(b, body=(-0.07, 0.0, -0.06), hips=(14, -4, 0), spine=(0, -6, 0), chest=(6, -12, -6), neck=(-4, -6, 0), head=(-4, -14, 10),
               shL=(6, 0), shR=(6, 0), handL=(0.06, 0.36, 1.02), aimL=az(50, -30), handR=(0.14, -0.22, 1.12), shieldN=norm((0.6, -0.8, 0.3)),
               footR=(0.1, -0.1, 0.1), toeR=10, wind=(3, 0, 0))
    keys = [(0, b, 0), (1, hit, 0), (2, pose(hit, body=(-0.08, 0.0, -0.07))), (4, mix(hit, b, 0.5)), (7, b, 0)]
    return Clip("hurt", 8, 24, keys, over={1: {"blink": 1.0, "mouth": 0.7}, 2: {"blink": 1.0, "mouth": 0.5}, 3: {"mouth": 0.2}})


DIZZY = pose(STANCE, body=(-0.01, 0.0, -0.1), hips=(8, 6, 0), spine=(0, 6, 0), chest=(4, 8, 0), neck=(0, 8, 0), head=(-4, 12, 0),
             handL=(0.12, 0.28, 0.82), aimL=az(30, -70), elbowL=(-0.4, 1, -0.2), handR=(0.12, -0.24, 0.88), aimR=(1.0, 0.0, 0.0),
             shieldN=norm((0.4, -0.8, -0.3)), footR=(0.1, -0.12, 0.08), footL=(-0.1, 0.16, 0.08))


def stun():
    """Staggered (frames 0-4, once), then a dizzy circling sway (loop from frame 5)."""
    def sway(f):
        ph = 2 * math.pi * (f - 5) / 11
        s, c = math.sin(ph), math.cos(ph)
        s2 = math.sin(ph + 0.7)
        return pose(DIZZY, body=add(DIZZY["body"], (0.012 * c, 0.014 * s, 0.0)), chest=(4 + 4 * c, 8 + 3 * s, 6 * s),
                    head=(-4 + 8 * s2, 12 + 6 * math.cos(ph + 0.7), 10 * s2), aimL=norm(add(DIZZY["aimL"], (0.1 * s, 0.1 * c, 0.0))),
                    blink=0.7)
    reel = pose(STANCE, body=(-0.06, 0.03, -0.08), chest=(6, -10, 8), head=(-4, -16, 12), handL=(0.08, 0.36, 0.96), aimL=az(60, -30),
                handR=(0.14, -0.26, 1.06), footR=(0.08, -0.1, 0.1), toeR=8)
    keys = [(0, STANCE, 0), (2, reel, 0.5), (4, mix(reel, sway(5), 0.6))] + [(f, sway(f)) for f in range(5, 17)]
    return Clip("stun", 16, 12, keys, loop=True, extra={"loop_from": 5}, over={2: {"blink": 1.0, "mouth": 0.5}})


def death():
    """Hit, drops to his knees, the sword falls from his hand, he collapses onto his shield side."""
    b = STANCE
    hit = pose(b, body=(-0.08, 0.0, -0.06), spine=(0, -8, 0), chest=(6, -14, -6), head=(-6, -18, 10), handL=(0.04, 0.38, 1.04), aimL=az(60, -30),
               handR=(0.14, -0.26, 1.1), wind=(3, 0, 0))
    stagger = pose(hit, body=(-0.06, 0.02, -0.14), footR=(0.04, -0.12, 0.08), footL=(-0.16, 0.18, 0.08), head=(-6, -4, 10))
    kneel = pose(b, body=(0.0, 0.0, -0.4), hips=(8, 6, 0), spine=(0, 8, 0), chest=(4, 12, 0), neck=(0, 10, 0), head=(-4, 16, 0),
                 footL=(-0.36, 0.13, 0.1), toeL=-70, fyawL=10, footR=(-0.36, -0.13, 0.1), toeR=-70, fyawR=-10, kneeL=(1, 0.1, -1.0),
                 kneeR=(1, -0.1, -1.0), handL=(0.16, 0.3, 0.86), aimL=az(40, -60), handR=(0.16, -0.26, 0.86), aimR=(1.0, 0.0, 0.0),
                 shieldN=norm((0.5, -0.8, -0.2)), swordP=(0.3, 0.34, 0.4), swordA=az(40, -50), swordU=az(130, 0), pivot=(0.0, 0.0, 0.06))
    ground = dict(swordP=(0.34, 0.36, 0.025), swordA=az(32, 0), swordU=az(122, 0))
    drop1 = pose(kneel, swordw=0.45)
    drop2 = pose(kneel, swordw=1.0, **ground)
    bounce = pose(drop2, swordP=(0.34, 0.36, 0.05))
    sag = pose(drop2, chest=(4, 18, 0), head=(-4, 26, 4), body=(0.0, 0.0, -0.41))
    tip = pose(sag, rot=(18, 0, 0), pivot=(0.0, 0.0, 0.06))
    fall = pose(sag, rot=(52, 0, 0), pivot=(0.0, 0.0, 0.06), head=(-4, 10, -10), handL=(0.1, 0.4, 1.0), handR=(0.2, -0.3, 1.1))
    down = pose(sag, rot=(82, 0, 0), pivot=(0.0, 0.0, 0.06), head=(-4, 4, -20), chest=(4, 8, -6), handL=(0.06, 0.44, 1.0), aimL=az(90, 0),
                handR=(0.24, -0.3, 1.12), shieldN=norm((0.0, -1.0, 0.0)))
    keys = [(0, b, 0), (1, hit, 0), (3, stagger), (5, kneel, 0.5), (7, drop1), (8, drop2, 0), (9, bounce, 0), (10, drop2, 0), (12, sag),
            (14, tip), (16, fall, 0.5), (17, down, 0), (18, pose(down, rot=(78, 0, 0)), 0), (19, down, 0), (23, down, 0)]
    over = {1: {"blink": 1.0, "mouth": 0.8}, 2: {"mouth": 0.6}}
    for f in range(12, 24):
        over[f] = {"blink": 1.0}
    return Clip("death", 24, 16, keys, over=over)


def spawn():
    """Rises from a crouch, draws the Master Sword over his shoulder, swings the shield onto his arm,
    a flourish, ready."""
    b = STANCE
    kneel = pose(b, body=(0.0, 0.0, -0.36), hips=(8, 14, 0), spine=(0, 8, 0), chest=(2, 10, 0), neck=(0, 12, 0), head=(-4, 22, 0),
                 footL=(0.22, 0.14, 0.08), fyawL=10, kneeL=(1, 0.2, 0.2), footR=(-0.3, -0.12, 0.1), toeR=-70, kneeR=(1, -0.1, -1.0),
                 handL=(0.24, 0.2, 0.94), aimL=(1.0, 0.0, 0.0), elbowL=(-0.3, 1, -0.2), handR=(0.1, -0.22, 0.86), aimR=(1.0, 0.0, 0.0),
                 swordback=1.0, shieldback=1.0)
    rise = pose(b, body=(0.0, 0.0, -0.12), head=(-8, 0, 0), handL=(0.1, 0.24, 1.0), aimL=(1.0, 0.0, 0.0), handR=(0.12, -0.22, 0.95),
                aimR=(1.0, 0.0, 0.0), swordback=1.0, shieldback=1.0)
    grab = pose(rise, handL=(0.02, -0.11, 1.52), aimL=az(-150, 62), elbowL=(0.2, 1, 0.6), head=(-10, -4, 0), body=(0.0, 0.0, -0.06))
    draw1 = pose(grab, handL=(0.18, 0.04, 1.62), aimL=az(-60, 70), swordback=0.5)
    draw2 = pose(grab, handL=(0.38, 0.24, 1.32), aimL=az(30, 40), swordback=0.0, elbowL=(-0.3, 1, -0.2), handR=(-0.04, -0.22, 1.3),
                 aimR=norm((-0.3, 0.0, 1.0)), elbowR=(-0.2, -1, 0.4))
    shield = pose(draw2, shieldback=0.5, handR=(0.1, -0.24, 1.18))
    flour = [az(30, 40), az(-60, 10), az(-150, -30), az(120, -40), az(30, -20)]
    keys = [(0, kneel, 0), (3, kneel, 0), (5, mix(kneel, rise, 0.5)), (7, rise), (8, grab), (9, draw1), (10, draw2), (11, shield),
            (12, pose(STANCE, handL=(0.3, 0.22, 1.12), aimL=flour[0], shieldback=0.0))]
    for i, a in enumerate(flour[1:]):
        keys.append((13 + i, pose(STANCE, handL=(0.26, 0.26, 1.08 - 0.02 * i), aimL=a)))
    keys += [(17, pose(STANCE, handL=(0.18, 0.26, 0.96), aimL=az(30, -20))), (19, b, 0)]
    return Clip("spawn", 20, 16, keys, over={0: {"blink": 1.0}, 1: {"blink": 1.0}, 2: {"blink": 1.0}, 3: {"blink": 1.0}})


def recall():
    """Sheathes the sword, slings the shield, raises the blue ocarina and plays (loop from frame 8)."""
    b = STANCE
    put = pose(b, handL=(0.02, -0.11, 1.52), aimL=az(-150, 62), elbowL=(0.2, 1, 0.6), swordback=0.6, shieldback=0.5)
    free = pose(b, handL=(0.14, 0.2, 1.08), aimL=(1.0, 0.0, 0.0), swordback=1.0, shieldback=1.0)
    raise_ = pose(free, handR=(0.22, -0.06, 1.32), aimR=norm((-0.8, 0.4, 0.2)), elbowR=(-0.3, -1, -0.5), items=0.6,
                  handL=(0.22, 0.06, 1.3), aimL=(0.0, -1.0, 0.0), elbowL=(-0.3, 1, -0.5))

    def play(f):
        ph = 2 * math.pi * (f - 8) / 16
        s, c = math.sin(ph), math.cos(ph)
        s2 = math.sin(2 * ph)
        return pose(b, body=(-0.01, 0.012 * s, -0.05 + 0.006 * s2), hips=(10, 2, -2 * s), spine=(0, 2, 2 * s), chest=(2, 4, 2 * s),
                    neck=(-4, 6, 0), head=(-6, 10 + 2 * s2, 6 * s), handR=(0.2 + 0.004 * s2, -0.02, 1.47 + 0.008 * c), aimR=norm((-0.9, 0.35, 0.15)),
                    elbowR=(-0.3, -1, -0.6), handL=(0.2, 0.05, 1.45 + 0.008 * c), aimL=(0.0, -1.0, 0.0), elbowL=(-0.3, 1, -0.6),
                    swordback=1.0, shieldback=1.0, blink=1.0)
    keys = [(0, b, 0), (2, put), (3, free), (5, raise_), (7, mix(raise_, play(8), 0.7))] + [(f, play(f)) for f in range(8, 25, 2)]
    return Clip("recall", 24, 12, keys, loop=True, extra={"loop_from": 8}, props=[(5, {"ocarina": 1})])


# ------------------------------------------------------------------------------- catalog ---

def all_clips():
    """Every clip in contract order (variants of one name in list order)."""
    return [idle(), fidget_twirl(), fidget_slate(), fidget_cap(), walk(), run(), run_start(), run_stop(), turn(),
            attack_slash(), attack_backhand(), attack_thrust(),
            q1(), q2(), enter_spin(), idle_spin(), run_spin(), spin(), spin_full(), plunge(),
            enter_shield(), idle_shield(), run_shield(), exit_shield(), hurt_shield(), parry(), deflect(), bash(),
            bomb_throw(), detonate(), boomerang_throw(), boomerang_catch(), hookshot_fire(), hookshot_zip(), cryonis(), stasis(), fairy(),
            bomb_launch(),
            enter_bow(), idle_bow(), run_bow(), bow_fire(), exit_bow(), idle_airbow(),
            enter_perch(), idle_perch(), exit_perch(),
            hurt(), stun(), death(), spawn(), recall()]


BATCHES = {
    "A": ["idle", "run", "q1"],
    "B1": ["walk", "run_start", "run_stop", "turn", "attack", "q2", "enter@spin", "idle@spin", "run@spin", "spin", "spin_full", "plunge"],
    "B2": ["enter@shield", "idle@shield", "run@shield", "exit@shield", "hurt@shield", "parry", "deflect", "bash"],
    "C1": ["bomb_throw", "detonate", "boomerang_throw", "boomerang_catch", "hookshot_fire", "hookshot_zip", "cryonis", "stasis", "fairy",
           "bomb_launch"],
    "C2": ["enter@bow", "idle@bow", "run@bow", "bow_fire", "exit@bow", "idle@airbow", "enter@perch", "idle@perch", "exit@perch"],
    "C3": ["fidget", "hurt", "stun", "death", "spawn", "recall"],
}
