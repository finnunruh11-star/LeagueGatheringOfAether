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

from mathutils import Vector

import link_anim as A
import link_model as model
from link_anim import add, mix, norm, pose, sample


class Clip:
    def __init__(self, name, frames, fps, keys, loop=False, hit=None, land=None, extra=None, stride=0.0, pre=None, props=None,
                 over=None, ground=None, blade=None):
        self.name, self.frames, self.fps, self.loop = name, frames, fps, loop
        self.pre = pre                  # pose the cloth starts from: it whips into the first key over a couple of frames
        self.keys = sorted([(k[0], k[1], k[2] if len(k) > 2 else 1.0) for k in keys], key=lambda k: k[0])
        self.hit, self.land = hit, land
        self.extra = extra or {}        # extra sprite.json fields (loop_from, strike, trail, move_variant, while_moving)
        self.stride = stride            # meters per loop (locomotion cycles) -> "speed"
        self.props = props or []        # [(from frame, {group: 0/1})] changes to the default visible props
        self.over = over or {}          # {frame: {param: value}} set after interpolation (blinks, shouts)
        self.ground = ground or []      # [(from frame, "ground" | "pillar" | "none")] baked shadow
        self.loop_from = int(self.extra.get("loop_from", 0)) if loop else 0
        # (from, to) frames of the dense blade path in sockets.json: the trail range, or given (attacks)
        tr = self.extra.get("trail")
        self.blade = tuple(blade) if blade else ((tr["from"], tr["to"]) if tr else None)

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


ARM = 0.5               # shoulder joint to the closed fist with the arm straight (upper arm + forearm + grip, m)


def at_grip(p, G):
    """handL / handR value that closes the fist at rig-space point G in pose p (hand targets ride on the chest)."""
    return tuple(Vector(G) - A.hand_carry(p))


def reach_arm(p, side, a, el, k=0.97):
    """Hand target of an arm stretched from its real shoulder toward azimuth a / elevation el, at k x full length."""
    return at_grip(p, A.shoulder_joint(p, side) + Vector(az(a, el)) * (k * ARM))


def strike(p, a, el, ba, bel, k=0.97, **kw):
    """Pose p (+ overrides) with the sword arm extended toward (a, el) from the shoulder and the blade toward (ba, bel)."""
    p = pose(p, **kw)
    return pose(p, handL=reach_arm(p, "L", a, el, k), aimL=az(ba, bel))


def pump_arm(p, side, theta, bend=90.0, out=0.2):
    """(hand target, elbow pole) of an arm swung theta degrees forward from hanging with the elbow bent by `bend`
    degrees, in the chest's frame (run / walk arm swing)."""
    R3 = A.fk_deltas(p)["chest"].to_3x3()
    S = A.shoulder_joint(p, side)
    sg = 1 if side == "L" else -1
    t, u = math.radians(theta), math.radians(theta + bend)
    E = S + R3 @ Vector((math.sin(t), sg * out, -math.cos(t))).normalized() * 0.25
    G = E + R3 @ Vector((math.sin(u), sg * out * 0.4, -math.cos(u))).normalized() * 0.262
    return at_grip(p, G), tuple((E - (S + G) * 0.5).normalized())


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

# W: braced low behind the raised shield (forearm across the body, face forward), weight forward, knees bent,
# the sword ready over it.
GUARD = pose(
    STANCE,
    body=(-0.01, 0.0, -0.13), hips=(10, 9, 0), spine=(0, 4, 0), chest=(4, 6, 0), neck=(-6, -7, 0), head=(-8, -8, 0),
    footR=(0.18, -0.12, 0.08), fyawR=-6, footL=(-0.18, 0.17, 0.08), fyawL=30, kneeR=(1, -0.2, 0), kneeL=(1, 0.4, 0),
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
CHARGE = pose(CHARGE, handL=reach_arm(CHARGE, "L", 150, -55, 0.95), aimL=az(170, -48))     # blade back and low, tip near the ground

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
    """24 frames @12 (2 s): the weight rolls onto the back foot and over to the front foot (pelvis ~4 px side to
    side, the unweighted hip drops), two breaths lift the chest and shoulders, the sword hand turns the blade,
    the head glances off to the side and back; a blink. Frame 0 is exactly STANCE."""
    b = STANCE

    def at(f):
        ph = 2 * math.pi * f / 24
        w = math.sin(ph)                # +1 weight on the back (left) foot (frame 6), -1 on the front foot (18)
        br = math.sin(2 * ph)           # two breaths, + = inhaled
        look = 0.5 - 0.5 * math.cos(ph)
        s1 = math.sin(ph) * math.cos(ph)
        return pose(b,
                    body=add(b["body"], (-0.02 * w, 0.028 * w, -0.008 * w * w + 0.006 * br)),
                    hips=add(b["hips"], (3.0 * w, 1.0 * s1, -3.5 * w)),
                    spine=add(b["spine"], (-0.5 * w, -1.5 * br, 2.0 * w)),
                    chest=add(b["chest"], (-2.0 * w, -2.8 * br, 2.8 * w)),
                    neck=add(b["neck"], (1.0 * w + 2.0 * look, 1.2 * br, -1.2 * w)),
                    head=add(b["head"], (1.5 * w + 6.0 * look, 1.5 * br - 2.0 * look, -1.4 * w + 2.0 * look)),
                    shL=(3.5 * br, 0.5 * br), shR=(3.5 * br, 0.5 * br),
                    handL=add(b["handL"], (0.016 * s1, 0.01 * w, 0.018 * br)),
                    aimL=norm(add(b["aimL"], (0.0, 0.1 * w, 0.08 * br - 0.04 * w))), rollL=12 * s1,
                    handR=add(b["handR"], (-0.014 * w, 0.008 * s1, 0.02 * br)),
                    shieldN=norm(add(b["shieldN"], (0.0, 0.07 * w, 0.04 * br))),
                    wind=(0.4 * s1, 0.3 * w, 0.0))
    keys = [(f, at(f)) for f in range(0, 24, 2)]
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

# Walk (slowed, shield forward): a crouched guard walk with long steps and a heel-toe roll. Left ankle
# (x, z, toe pitch) per frame; the right foot is half a cycle later. Contact frames 0..8 move WALK_D per frame.
WALK_D = 0.1015         # 16 frames @24 fps: 0.1015 m x 82.13 px/m x 24 fps = 200 units/s
WALK_L = [(0.41 - WALK_D * i, z, t) for i, (z, t) in enumerate([(0.088, 18), (0.08, 6), (0.08, 0), (0.08, 0), (0.08, 0), (0.08, -2),
                                                                  (0.088, -8), (0.105, -18), (0.135, -34)])]
WALK_L += [(-0.42, 0.18, -50), (-0.32, 0.245, -34), (-0.14, 0.275, -14), (0.06, 0.265, 2), (0.24, 0.215, 12), (0.36, 0.15, 18),
           (0.42, 0.105, 21)]


def walk():
    """Slowed walk, shield forward (16 @24): heel strike, roll over the flat foot, toe-off; the pelvis dips at
    each contact and rises over the planted foot (~4.5 px), sways over the supporting foot, the hips twist with
    the stride and the chest counters; the shield bobs forward, the sword arm swings a little."""
    def at(f):
        lx, lz, lt = WALK_L[f]
        rx, rz, rt = WALK_L[(f + 8) % 16]
        ph = 2 * math.pi * f / 16
        c, s = math.cos(ph), math.sin(ph)
        c2 = math.cos(2 * ph)               # +1 at the contacts (0, 8), -1 passing (4, 12)
        p = pose(
            body=(0.01, 0.022 * s, -0.1 - 0.036 * c2),
            hips=(-9 * c, 9 - 1.5 * c2, -3 * s), spine=(3 * c, 3 - 1.0 * c2, 1.5 * s), chest=(10 * c, 4 - 1.0 * c2, 1.0 * s),
            neck=(-2 * c, -4 + 1.0 * c2, -0.5 * s), head=(-2 * c, -6 + 1.5 * c2, 0),
            footL=(lx, 0.1, lz), toeL=lt, footR=(rx, -0.1, rz), toeR=rt, fyawL=6, fyawR=-6,
            kneeL=(1, 0.12, -0.1), kneeR=(1, -0.12, -0.1),
            aimR=norm((0.2, 0.2, 1.0)), shieldN=norm((1.0, -0.22, 0.05)),
            wind=(-1.8, 0, 0.3 * c2))
        hL, eL = pump_arm(p, "L", -18 * c - 4, 55, 0.35)
        return pose(p, handR=(0.27 + 0.035 * c, -0.06, 1.1 + 0.012 * c2), elbowR=(-0.3, -1, -0.5), handL=hL, elbowL=eL,
                    aimL=norm(add(az(25, -28), (-0.12 * c, 0.0, 0.06 * c))))
    return Clip("walk", 16, 24, every(16, at), loop=True, stride=WALK_D * 16)


# Run: ground contact frames 0..3 move RUN_STEP per frame = the world speed at 20 fps (~340 units/s).
RUN_STEP = 0.2073
# left ankle (x, z, toe pitch): heel strike 0, flat 1-2, toe-off 3, flight 4-5 (and 10-11), the heel kicks up
# under the seat 5-7, the knee drives through 7-9, the foot reaches and claws back 10-11
RUN_L = [(0.29, 0.088, 14), (0.29 - RUN_STEP, 0.08, 2), (0.29 - 2 * RUN_STEP, 0.082, -6), (0.29 - 3 * RUN_STEP, 0.155, -46),
         (-0.47, 0.28, -72), (-0.43, 0.43, -84), (-0.26, 0.51, -64), (-0.01, 0.51, -30), (0.21, 0.43, -4), (0.35, 0.3, 12),
         (0.41, 0.175, 18), (0.37, 0.112, 17)]
RUN_Z = [-0.07, -0.125, -0.1, -0.045, -0.008, -0.03]     # pelvis per step: contact, down (lowest), mid, push-off, flight (highest)


def run_pose(f):
    """Run frame f (0..11): contact / down / passing / up with a real flight phase; pelvis bob ~7 px, sway
    over the supporting foot, hips twist +-12 deg against a chest counter-twist, arms pumping with bent
    elbows (the sword trailing low and back), the head steadied."""
    lx, lz, lt = RUN_L[f % 12]
    rx, rz, rt = RUN_L[(f + 6) % 12]
    ph = 2 * math.pi * f / 12
    c, s = math.cos(ph), math.sin(ph)           # c = +1 at frame 0 (left foot strikes ahead), -1 at frame 6
    z = RUN_Z[f % 6]
    up = (z + 0.067) / 0.059                    # -1 down ... +1 flight: a little more lean when high steadies the head
    sup = math.cos(2 * math.pi * (f - 1.5) / 12)  # +1 over the left foot (mid-stance), -1 over the right
    p = pose(
        body=(0.045, 0.035 * sup, z),
        hips=(-12 * c, 11.5 + 1.2 * up, -4 * sup), spine=(4 * c, 4.5 + 1 * up, 2 * sup), chest=(16 * c, 3.5 + 1 * up, 1.5 * sup),
        neck=(-4 * c, -8 - 1 * up, -1.5 * sup), head=(-4 * c, -9 - 1.5 * up, -0.5 * sup),
        footL=(lx, 0.09, lz), toeL=lt, footR=(rx, -0.09, rz), toeR=rt, fyawL=4, fyawR=-4,
        kneeL=(1, 0.08, -0.2), kneeR=(1, -0.08, -0.2),
        aimR=norm((0.3, 0.25, 1.0)), shieldN=norm((0.5, -0.86, 0.05)), shieldU=norm((0.15 * s, 0, 1)),
        wind=(-7.5, 0, 0.8 * up))
    hR, eR = pump_arm(p, "R", 30 * c - 8, 78, 0.3)
    hL, eL = pump_arm(p, "L", -44 * c - 6, 75, 0.32)
    return pose(p, handR=hR, elbowR=eR, handL=hL, elbowL=eL, aimL=norm((-0.72 - 0.08 * c, 0.32, -0.6 + 0.1 * c)))


def run():
    return Clip("run", 12, 20, every(12, run_pose), loop=True, stride=RUN_STEP * 12)


def _runlike(base, body, hips, chest, footL, footR, armR, armL, lean=0.0, wind=(-4.0, 0, 0)):
    """A run-start / stop / turn frame: torso + feet ((x, y, z, toe)), arms swung armR / armL degrees."""
    p = pose(base, body=body, hips=hips, spine=(hips[0] * -0.3, 3 + lean * 0.3, 0), chest=chest,
             neck=(-chest[0] * 0.4 - hips[0] * 0.3, -6 - lean * 0.4, 0), head=(-chest[0] * 0.4 - hips[0] * 0.3, -8 - lean * 0.4, 0),
             footL=footL[:3], toeL=footL[3], footR=footR[:3], toeR=footR[3], wind=wind)
    hR, eR = pump_arm(p, "R", armR * 0.85 - 6, 78, 0.3)
    hL, eL = pump_arm(p, "L", armL, 75, 0.32)
    return pose(p, handR=hR, elbowR=eR, handL=hL, elbowL=eL)


def run_start():
    """Push-off into the run (8 @30, plays while he already moves): he drops and pitches forward over the
    front (right) foot, which drives back and pushes off, the left knee drives through and reaches for the
    first contact; ends on run frame 0."""
    b = STANCE
    r0 = run_pose(0)
    base = pose(r0, aimL=norm((-0.7, 0.35, -0.6)))
    f1 = _runlike(base, (0.0, -0.01, -0.105), (6, 18, -2), (6, 6, 0), (-0.22, 0.14, 0.11, -30), (-0.01, -0.1, 0.08, 0), -14, 10, 6,
                  (-1.0, 0, 0))
    f2 = _runlike(base, (0.03, -0.02, -0.135), (0, 21, -3), (4, 7, 0), (-0.27, 0.12, 0.2, -55), (-0.15, -0.1, 0.082, -6), 4, -12, 8,
                  (-2.5, 0, 0))
    f3 = _runlike(base, (0.05, -0.02, -0.085), (-6, 18, -3), (8, 6, 0), (-0.02, 0.1, 0.42, -40), (-0.29, -0.095, 0.11, -28), 20, -30, 6,
                  (-4.0, 0, 0))
    f4 = _runlike(base, (0.05, -0.01, -0.035), (-10, 15, -1), (13, 4, 0), (0.2, 0.09, 0.42, -8), (-0.42, -0.09, 0.2, -62), 30, -42, 4,
                  (-5.5, 0, 0))
    f5 = _runlike(base, (0.05, 0.01, -0.006), (-11, 13, 1), (15, 4, 1), (0.36, 0.09, 0.28, 10), (-0.46, -0.09, 0.36, -80), 33, -48, 2,
                  (-6.5, 0, 0))
    f6 = _runlike(base, (0.048, 0.02, -0.03), (-12, 12, 2), (16, 3, 1), (0.39, 0.09, 0.15, 17), (-0.38, -0.09, 0.47, -72), 32, -50, 1,
                  (-7.0, 0, 0))
    keys = [(0, b, 0), (1, pose(f1, aimL=norm((0.2, 0.4, -0.9)))), (2, f2), (3, f3), (4, f4), (5, f5), (6, f6), (7, r0, 0.6)]
    return Clip("run_start", 8, 30, keys)


def run_stop():
    """Stop from the run (10 @30): the right heel plants and skids, he drops low, the upper body and arms
    overshoot forward, recoil past upright, then a small step back settles him on idle frame 0."""
    b = STANCE
    r4 = run_pose(4)
    base = pose(b, aimL=az(30, -30))
    f1 = _runlike(base, (0.07, 0.0, -0.065), (-6, 14, 0), (6, 4, 0), (-0.44, 0.1, 0.36, -80), (0.36, -0.1, 0.09, 22), 18, -24, 4,
                  (-5.0, 0, 0))
    f2 = _runlike(base, (0.1, -0.01, -0.125), (-2, 17, 0), (8, 8, 0), (-0.3, 0.12, 0.2, -50), (0.42, -0.1, 0.085, 26), 30, 10, 8,
                  (-3.5, 0, 0))
    f3 = _runlike(base, (0.1, 0.0, -0.165), (6, 15, 0), (8, 12, 0), (-0.16, 0.14, 0.088, -10), (0.42, -0.1, 0.08, 14), 42, 34, 12,
                  (-2.0, 0, 0))
    f4 = pose(f3, body=(0.09, 0.0, -0.155), spine=(0, 10, 0), chest=(8, 13, 0), neck=(-6, -12, 0), head=(-8, -16, 0), toeR=4,
              wind=(-0.5, 0, 0))
    f5 = pose(mix(f4, b, 0.45), body=(0.03, 0.0, -0.1), hips=(12, 6, 0), chest=(6, -1, 1), footR=(0.4, -0.1, 0.08), toeR=0,
              footL=(-0.14, 0.15, 0.085), toeL=0, wind=(1.0, 0, 0))
    f6 = pose(mix(f5, b, 0.5), body=(-0.03, 0.004, -0.07), chest=(5, -4, 2), footR=(0.33, -0.1, 0.12), toeR=6)
    f7 = pose(mix(f6, b, 0.6), footR=(0.2, -0.1, 0.11), toeR=8)
    f8 = pose(mix(f7, b, 0.7), footR=(0.13, -0.1, 0.085), toeR=0)
    keys = [(0, r4, 0.6), (1, f1), (2, f2), (3, f3), (4, f4, 0.6), (5, f5), (6, f6), (7, f7), (8, f8), (9, b, 0)]
    return Clip("run_stop", 10, 30, keys)


def turn():
    """Pivot into a new facing (8 @30, rendered facing the new direction): starts turned 150 deg to his left
    on the planted right foot; the head and chest whip round first, the hips and the swinging left leg
    follow, he leans into the turn and pushes off into run frame 0. The cap swings wide."""
    r0 = run_pose(0)
    base = pose(r0, aimL=norm((-0.8, 0.4, -0.45)))
    piv = (0.02, -0.09, 0.0)
    f0 = _runlike(base, (0.0, 0.0, -0.1), (-4, 12, -2), (-10, 6, 0), (-0.35, 0.1, 0.3, -60), (0.02, -0.09, 0.08, 0), -20, 20, 4)
    f0 = pose(f0, neck=(-14, -6, 0), head=(-20, -8, 0), rot=(0, 0, 150), pivot=piv)
    f1 = _runlike(base, (0.0, -0.02, -0.13), (-6, 14, -8), (-30, 6, -4), (-0.25, 0.14, 0.34, -50), (0.02, -0.09, 0.08, -4), -10, 10, 6,
                  (-2.0, 1.5, 0))
    f1 = pose(f1, neck=(-16, -6, -4), head=(-28, -8, -6), rot=(0, 0, 132), pivot=piv)
    f2 = _runlike(base, (0.02, -0.03, -0.13), (-10, 15, -10), (-26, 6, -5), (-0.05, 0.18, 0.36, -36), (0.02, -0.09, 0.085, -10), 6, -8,
                  6, (-3.0, 2.5, 0))
    f2 = pose(f2, neck=(-10, -6, -4), head=(-16, -8, -6), rot=(0, 0, 100), pivot=piv)
    f3 = _runlike(base, (0.04, -0.03, -0.1), (-12, 15, -8), (-12, 5, -3), (0.18, 0.15, 0.34, -18), (-0.06, -0.09, 0.1, -24), 20, -26, 5,
                  (-4.5, 2.0, 0))
    f3 = pose(f3, rot=(0, 0, 62), pivot=piv)
    f4 = _runlike(base, (0.045, -0.02, -0.06), (-12, 13, -5), (6, 4, -2), (0.33, 0.11, 0.27, 4), (-0.2, -0.09, 0.15, -50), 30, -40, 3,
                  (-6.0, 1.0, 0))
    f4 = pose(f4, rot=(0, 0, 28), pivot=piv)
    f5 = _runlike(base, (0.045, 0.0, -0.02), (-12, 12, -2), (14, 3, 0), (0.4, 0.1, 0.17, 16), (-0.36, -0.09, 0.3, -74), 34, -48, 2)
    f5 = pose(f5, rot=(0, 0, 8), pivot=piv)
    f6 = pose(mix(f5, r0, 0.5), rot=(0, 0, -2), pivot=piv)
    keys = [(0, f0, 0), (1, f1), (2, f2), (3, f3), (4, f4), (5, f5), (6, f6), (7, r0, 0.6)]
    return Clip("turn", 8, 30, keys)


def turn_ccw():
    """turn mirrored (8 @30): starts turned 150 deg to his RIGHT and pivots counter-clockwise (on screen) on the
    planted left foot, head and chest leading; the right leg swings round and plants, he pushes off it and the
    left foot reaches for run frame 0."""
    r0 = run_pose(0)
    base = pose(r0, aimL=norm((-0.8, 0.4, -0.45)))
    piv = (0.02, 0.09, 0.0)
    f0 = _runlike(base, (0.0, 0.0, -0.1), (4, 12, 2), (10, 6, 0), (0.02, 0.09, 0.08, 0), (-0.35, -0.1, 0.3, -60), 20, -20, 4)
    f0 = pose(f0, neck=(14, -6, 0), head=(20, -8, 0), rot=(0, 0, -150), pivot=piv)
    f1 = _runlike(base, (0.0, 0.02, -0.13), (6, 14, 8), (30, 6, 4), (0.02, 0.09, 0.08, -4), (-0.25, -0.14, 0.34, -50), 10, -10, 6,
                  (-2.0, -1.5, 0))
    f1 = pose(f1, neck=(16, -6, 4), head=(28, -8, 6), rot=(0, 0, -132), pivot=piv)
    f2 = _runlike(base, (0.02, 0.03, -0.13), (10, 15, 10), (26, 6, 5), (0.02, 0.09, 0.085, -10), (-0.05, -0.18, 0.36, -36), -8, 6,
                  6, (-3.0, -2.5, 0))
    f2 = pose(f2, neck=(10, -6, 4), head=(16, -8, 6), rot=(0, 0, -100), pivot=piv)
    f3 = _runlike(base, (0.03, 0.02, -0.11), (8, 15, 8), (14, 5, 3), (0.0, 0.09, 0.1, -16), (0.12, -0.15, 0.3, -14), -18, 16, 5,
                  (-4.5, -2.0, 0))
    f3 = pose(f3, rot=(0, 0, -62), pivot=piv)
    f4 = _runlike(base, (0.04, 0.0, -0.1), (0, 14, 2), (2, 4, 0), (-0.06, 0.09, 0.13, -34), (0.08, -0.1, 0.09, 0), -6, 4, 4,
                  (-5.5, -1.0, 0))
    f4 = pose(f4, rot=(0, 0, -28), pivot=piv)
    f5 = _runlike(base, (0.045, -0.02, -0.05), (-8, 13, -3), (10, 3, -1), (0.18, 0.09, 0.32, -18), (-0.08, -0.1, 0.1, -30), 24, -34, 3)
    f5 = pose(f5, rot=(0, 0, -8), pivot=piv)
    f6 = _runlike(base, (0.045, 0.0, -0.025), (-11, 12, -1), (14, 3, 0), (0.38, 0.09, 0.16, 15), (-0.3, -0.09, 0.22, -66), 32, -48, 2)
    f6 = pose(f6, rot=(0, 0, 2), pivot=piv)
    keys = [(0, f0, 0), (1, f1), (2, f2), (3, f3), (4, f4), (5, f5), (6, f6), (7, r0, 0.6)]
    return Clip("turn_ccw", 8, 30, keys)


# -------------------------------------------------------------------------- basic attacks ---
# 18 @30, strike 5, hit 8 (CONTRACT §4, §6): 0 stance; 1-4 the anticipation (the coil is reached by 3, 4 is
# the held pose); 5-7 the swing (hips first, then chest, arm and blade, big spacing); 8 the blade fully
# extended toward the target, its tip ~1.6 m ahead of his feet at hip height (the reach the engine needs in
# every row); 9 overshoot; 10-13 follow-through and a counter-bounce; 14-17 he steps back into the stance.

def attack_slash():
    """Attack (a): forehand slash, a falling diagonal from high on his left to low on his right. Weight back,
    blade cocked over his left shoulder; a lunge (front foot +0.3 m, hips +0.15 m) with the hips leading, the
    arm whips through fully extended toward the target on the hit, the blade wraps across his body."""
    b = STANCE
    load = pose(b, body=(-0.05, 0.03, -0.075), hips=(24, 2, 4), spine=(5, -1, 2), chest=(18, -4, 4), neck=(-14, 2, -1), head=(-22, 3, -2),
                footR=(0.13, -0.1, 0.09), toeR=8, handL=(-0.08, 0.37, 1.34), aimL=az(148, 30), elbowL=(0.2, 1, 0.3),
                handR=(0.27, -0.03, 1.14), aimR=norm((0.3, 0.3, 1.0)), shieldN=norm((1, 0.1, 0.1)), wind=(1.0, 0, 0))
    coil = pose(load, body=(-0.075, 0.035, -0.095), hips=(31, 1, 5), chest=(26, -6, 5), neck=(-16, 2, -1), head=(-28, 3, -3),
                handL=(-0.15, 0.34, 1.43), aimL=az(164, 26), footR=(0.14, -0.1, 0.11), toeR=12, kneeR=(1, -0.2, 0.2))
    s1 = pose(coil, body=(-0.02, 0.03, -0.1), hips=(14, 6, 3), chest=(24, -4, 4), head=(-20, 0, -2), footR=(0.27, -0.11, 0.14), toeR=10,
              handL=(-0.02, 0.4, 1.48), aimL=az(124, 40), wind=(-1.0, 0, 0))
    s2 = pose(s1, body=(0.08, 0.01, -0.115), hips=(-4, 11, 2), spine=(-2, 2, 0), chest=(6, 2, 0), neck=(2, -2, 0), head=(4, -4, 0),
              footR=(0.42, -0.12, 0.085), toeR=4, footL=(-0.13, 0.16, 0.1), toeL=-18, fyawL=34,
              handL=(0.22, 0.38, 1.36), aimL=az(78, 16), elbowL=(-0.4, 1, 0.2), wind=(-2.5, 0, 0))
    s3 = strike(s2, 30, -6, 22, -6, 0.95, body=(0.13, -0.01, -0.12), hips=(-13, 13, 2), spine=(-5, 3, -1), chest=(-10, 4, -2),
                neck=(9, -4, 0), head=(12, -6, 1), footR=(0.42, -0.12, 0.08), toeR=0, toeL=-28)
    hit = strike(s3, -2, -14, -10, -18, 0.97, body=(0.17, -0.02, -0.125), hips=(-17, 14, 2), spine=(-6, 4, -1), chest=(-17, 6, -3),
                 neck=(12, -4, 0), head=(16, -6, 2), footL=(-0.13, 0.16, 0.12), toeL=-32,
                 handR=(0.02, -0.34, 1.02), aimR=norm((0.2, -0.3, 1.0)), elbowR=(-0.5, -1, -0.2), shieldN=norm((0.3, -0.95, 0.1)))
    over = strike(hit, -42, -22, -58, -26, 0.95, chest=(-28, 7, -4), hips=(-20, 14, 2), wind=(-1.0, 0, 0))
    wrap = pose(over, handL=(0.32, -0.27, 0.98), aimL=az(-112, -30), elbowL=(-0.2, 1, -0.6), chest=(-42, 8, -4), hips=(-21, 13, 1),
                wind=(0, 0, 0))
    wrap2 = pose(wrap, handL=(0.15, -0.33, 0.94), aimL=az(-150, -28), chest=(-49, 7, -4))
    bounce = pose(wrap2, handL=(0.17, -0.31, 0.97), aimL=az(-140, -20), chest=(-44, 6, -3), body=(0.14, -0.015, -0.12))
    rec1 = pose(mix(bounce, b, 0.3), body=(0.08, -0.01, -0.11), footR=(0.36, -0.11, 0.13), toeR=6, footL=(-0.13, 0.16, 0.09), toeL=-6)
    rec2 = pose(mix(bounce, b, 0.65), footR=(0.21, -0.105, 0.12), toeR=8, handL=(0.18, 0.08, 0.94), aimL=norm((0.75, -0.15, -0.6)))
    rec3 = pose(mix(rec2, b, 0.75), footR=(0.13, -0.1, 0.085), toeR=0)
    keys = [(0, b, 0), (1, mix(b, load, 0.45)), (2, load), (3, mix(load, coil, 0.85)), (4, coil, 0), (5, s1), (6, s2), (7, s3), (8, hit),
            (9, over), (10, wrap), (11, wrap2, 0.6), (12, bounce), (13, mix(bounce, rec1, 0.4)), (14, rec1), (15, rec2), (16, rec3), (17, b, 0)]
    return Clip("attack", 18, 30, keys, hit=8, extra={"strike": 5}, blade=(4, 12), over={8: {"mouth": 1.0}, 9: {"mouth": 0.8}, 10: {"mouth": 0.4}})


def attack_backhand():
    """Attack (b): backhand return slash, a rising diagonal from low on his right to high on his left. The
    blade is drawn back low across his body on the right, he lunges, the hips unwind to the left, the arm
    extends toward the target on the hit and the blade carries on up over his left shoulder."""
    b = STANCE
    load = pose(b, body=(-0.04, -0.02, -0.08), hips=(-8, 3, -2), spine=(-4, 1, -1), chest=(-22, 2, -3), neck=(10, -2, 0), head=(16, -4, 2),
                footR=(0.13, -0.1, 0.09), toeR=8, handL=(0.1, -0.14, 1.0), aimL=az(-150, -22), elbowL=(0.6, 0.4, -0.3),
                handR=(0.2, -0.3, 1.08), aimR=norm((0.2, -0.3, 1.0)), elbowR=(-0.5, -1, -0.2), shieldN=norm((0.4, -0.9, 0.1)), wind=(1.0, 0, 0))
    coil = pose(load, body=(-0.065, -0.025, -0.1), hips=(-13, 2, -3), chest=(-32, 0, -4), neck=(12, -2, 0), head=(22, -4, 2),
                handL=(0.02, -0.2, 0.97), aimL=az(-166, -26), footR=(0.14, -0.1, 0.11), toeR=12, kneeR=(1, -0.2, 0.2))
    s1 = pose(coil, body=(-0.01, -0.02, -0.11), hips=(0, 6, -2), chest=(-28, 2, -4), head=(18, -2, 2), footR=(0.27, -0.11, 0.14), toeR=10,
              handL=(0.15, -0.24, 0.98), aimL=az(-132, -20), wind=(-1.0, 0, 0))
    s2 = pose(s1, body=(0.08, 0.0, -0.12), hips=(8, 11, 0), spine=(0, 3, 0), chest=(-18, 4, -2), neck=(4, -3, 0), head=(6, -4, 0),
              footR=(0.42, -0.12, 0.085), toeR=4, footL=(-0.13, 0.16, 0.1), toeL=-18, fyawL=34, elbowL=(0.2, 1, -0.6), wind=(-2.5, 0, 0))
    s2 = strike(s2, -62, -16, -92, -10, 0.9)
    s3 = strike(s2, -30, -16, -42, -12, 0.94, body=(0.13, 0.01, -0.12), hips=(8, 13, 1), spine=(0, 3, 0), chest=(-16, 5, -1),
                neck=(4, -4, 0), head=(6, -6, 0), footR=(0.42, -0.12, 0.08), toeR=0, toeL=-28)
    hit = strike(s3, -7, -13, -3, -12, 0.97, body=(0.18, 0.01, -0.125), hips=(4, 15, 1), spine=(0, 4, 0), chest=(-14, 7, 0),
                 neck=(4, -4, 0), head=(8, -6, -1), footL=(-0.13, 0.16, 0.12), toeL=-32,
                 handR=(0.04, -0.34, 1.02), aimR=norm((0.2, -0.4, 1.0)), elbowR=(-0.5, -1, -0.2), shieldN=norm((0.2, -1.0, 0.1)))
    over = strike(hit, 26, 2, 50, 14, 0.94, chest=(12, 6, 3), hips=(16, 13, 2), neck=(-6, -4, 0), head=(-10, -6, 0), wind=(-1.0, 0, 0))
    wrap = pose(over, handL=(0.24, 0.38, 1.3), aimL=az(108, 36), elbowL=(-0.3, 1, -0.2), chest=(32, 5, 4), hips=(22, 12, 2), wind=(0, 0, 0))
    wrap2 = pose(wrap, handL=(0.07, 0.42, 1.36), aimL=az(146, 40), chest=(36, 4, 4))
    bounce = pose(wrap2, handL=(0.09, 0.41, 1.31), aimL=az(138, 32), chest=(33, 4, 3), body=(0.14, 0.015, -0.12))
    rec1 = pose(mix(bounce, b, 0.3), body=(0.08, 0.01, -0.11), footR=(0.36, -0.11, 0.13), toeR=6, footL=(-0.13, 0.16, 0.09), toeL=-6)
    rec2 = pose(mix(bounce, b, 0.65), footR=(0.21, -0.105, 0.12), toeR=8, handL=(0.16, 0.3, 0.98), aimL=az(40, -20))
    rec3 = pose(mix(rec2, b, 0.75), footR=(0.13, -0.1, 0.085), toeR=0)
    keys = [(0, b, 0), (1, mix(b, load, 0.45)), (2, load), (3, mix(load, coil, 0.85)), (4, coil, 0), (5, s1), (6, s2), (7, s3), (8, hit),
            (9, over), (10, wrap), (11, wrap2, 0.6), (12, bounce), (13, mix(bounce, rec1, 0.4)), (14, rec1), (15, rec2), (16, rec3), (17, b, 0)]
    return Clip("attack#1", 18, 30, keys, hit=8, extra={"strike": 5}, blade=(4, 12), over={8: {"mouth": 1.0}, 9: {"mouth": 0.8}, 10: {"mouth": 0.4}})


def attack_thrust():
    """Attack (c): forward thrust. The blade is drawn back level at his hip (left side turned away, shield
    forward), then a long lunge drives arm and blade in one line at the target, slightly downward; recoil,
    pull back, step back into the stance."""
    b = STANCE
    load = pose(b, body=(-0.05, 0.02, -0.08), hips=(24, 2, 2), spine=(4, 0, 0), chest=(22, 0, 2), neck=(-14, 0, 0), head=(-22, 0, 0),
                footR=(0.13, -0.1, 0.09), toeR=8, handL=(-0.14, 0.27, 1.02), aimL=az(4, 6), elbowL=(-1, 0.5, -0.1),
                handR=(0.3, -0.02, 1.15), aimR=norm((0.3, 0.3, 1.0)), shieldN=norm((1, 0.05, 0.1)), wind=(1.0, 0, 0))
    coil = pose(load, body=(-0.08, 0.02, -0.1), hips=(30, 2, 2), chest=(28, 0, 2), neck=(-16, 0, 0), head=(-28, 0, 0),
                handL=(-0.22, 0.25, 1.03), aimL=az(4, 6), footR=(0.14, -0.1, 0.11), toeR=12, kneeR=(1, -0.2, 0.2))
    s1 = pose(coil, body=(-0.01, 0.01, -0.11), hips=(14, 6, 1), chest=(24, 2, 1), head=(-22, 0, 0), footR=(0.27, -0.11, 0.14), toeR=10,
              handL=(-0.06, 0.24, 1.02), aimL=az(2, 2), wind=(-1.0, 0, 0))
    s2 = pose(s1, body=(0.09, 0.0, -0.12), hips=(-2, 10, 0), spine=(-2, 3, 0), chest=(8, 4, 0), neck=(-4, -2, 0), head=(-6, -4, 0),
              footR=(0.44, -0.12, 0.085), toeR=4, footL=(-0.13, 0.16, 0.1), toeL=-18, fyawL=34, handL=(0.14, 0.2, 1.0), aimL=az(0, -4),
              wind=(-3.0, 0, 0))
    s3 = strike(s2, 2, -10, -1, -12, 0.85, body=(0.14, -0.01, -0.125), hips=(-8, 13, 0), spine=(-4, 4, 0), chest=(-8, 6, 0),
                footR=(0.44, -0.12, 0.08), toeR=0, toeL=-28)
    hit = strike(s3, -3, -12, -5, -15, 0.98, body=(0.17, -0.01, -0.13), hips=(-10, 14, 0), spine=(-4, 5, 0), chest=(-14, 8, 0),
                 neck=(10, -6, 0), head=(14, -8, 0), footL=(-0.13, 0.16, 0.12), toeL=-32,
                 handR=(0.0, -0.3, 1.0), aimR=norm((0.2, -0.3, 1.0)), elbowR=(-0.5, -1, -0.2), shieldN=norm((0.3, -0.95, 0.1)))
    over = strike(hit, -3, -13, -5, -16, 0.99, body=(0.19, -0.01, -0.135), chest=(-16, 9, 0), wind=(-1.0, 0, 0))
    pull = strike(hit, 0, -10, -2, -8, 0.78, body=(0.14, -0.005, -0.125), chest=(-6, 6, 0), wind=(0, 0, 0))
    pull2 = pose(pull, handL=(0.34, 0.18, 1.0), aimL=az(2, -4), chest=(0, 5, 0), body=(0.13, 0.0, -0.12))
    bounce = pose(pull2, handL=(0.32, 0.19, 1.01), aimL=az(4, 0))
    rec1 = pose(mix(bounce, b, 0.3), body=(0.08, 0.0, -0.11), footR=(0.37, -0.11, 0.13), toeR=6, footL=(-0.13, 0.16, 0.09), toeL=-6)
    rec2 = pose(mix(bounce, b, 0.65), footR=(0.22, -0.105, 0.12), toeR=8)
    rec3 = pose(mix(rec2, b, 0.75), footR=(0.13, -0.1, 0.085), toeR=0)
    keys = [(0, b, 0), (1, mix(b, load, 0.45)), (2, load), (3, mix(load, coil, 0.85)), (4, coil, 0), (5, s1), (6, s2), (7, s3), (8, hit),
            (9, over, 0.5), (10, pull), (11, pull2), (12, bounce), (13, mix(bounce, rec1, 0.4)), (14, rec1), (15, rec2), (16, rec3), (17, b, 0)]
    return Clip("attack#2", 18, 30, keys, hit=8, extra={"strike": 5}, blade=(4, 12), over={8: {"mouth": 1.0}, 9: {"mouth": 0.8}, 10: {"mouth": 0.4}})


# ------------------------------------------------------------------------------------ Q ---

def q1():
    """Hero's Blade 1 (16 @30, strike 3, hit 5): a quick, flat forehand slash with a lunge (the engine slides
    him 60 units during the windup). A fast coil to his left, the hips fire, the front foot plants as the
    arm and blade sweep level across at full length, a wrap and a counter-bounce, then back into the stance."""
    b = STANCE
    coil = pose(b, body=(-0.05, 0.03, -0.09), hips=(26, 3, 4), spine=(6, 1, 1), chest=(24, -2, 4), neck=(-14, 0, 0), head=(-24, 0, -2),
                footR=(0.14, -0.1, 0.1), toeR=10, handL=(-0.12, 0.4, 1.2), aimL=az(150, 10), elbowL=(-0.2, 1, 0.2),
                handR=(0.3, 0.0, 1.12), aimR=norm((0.4, 0.3, 1.0)), shieldN=norm((1, 0.15, 0.05)), wind=(0.5, 0, 0))
    coil2 = pose(coil, body=(-0.06, 0.035, -0.1), hips=(30, 4, 4), chest=(28, -2, 4), head=(-28, 0, -2), handL=(-0.16, 0.39, 1.22),
                 aimL=az(162, 8), footR=(0.15, -0.1, 0.12), toeR=12)
    s1 = pose(coil2, body=(0.04, 0.0, -0.12), hips=(8, 10, 1), spine=(0, 3, 0), chest=(16, 2, 1), head=(-12, -2, 0),
              footR=(0.3, -0.11, 0.14), toeR=8, handL=(0.02, 0.43, 1.22), aimL=az(115, 6), wind=(-2.0, 0, 0))
    s2 = strike(s1, 40, -4, 46, -2, 0.94, body=(0.12, -0.01, -0.125), hips=(-10, 13, 1), spine=(-4, 4, -1), chest=(-6, 5, -2),
                neck=(6, -4, 0), head=(8, -6, 0), footR=(0.42, -0.12, 0.085), toeR=2, footL=(-0.13, 0.16, 0.1), toeL=-22, fyawL=34,
                wind=(-3.0, 0, 0))
    hit = strike(s2, -2, -12, -10, -13, 0.97, body=(0.15, -0.02, -0.13), hips=(-17, 14, 2), spine=(-6, 4, -1), chest=(-18, 6, -3),
                 neck=(12, -4, 0), head=(16, -8, 1), footR=(0.42, -0.12, 0.08), toeR=0, footL=(-0.13, 0.16, 0.12), toeL=-32,
                 handR=(0.0, -0.33, 1.0), aimR=norm((0.2, -0.3, 1.0)), elbowR=(-0.5, -1, -0.2), shieldN=norm((0.3, -0.95, 0.1)))
    over = strike(hit, -46, -14, -62, -16, 0.95, chest=(-32, 7, -4), hips=(-20, 14, 2), wind=(-1.0, 0, 0))
    wrap = pose(over, handL=(0.3, -0.29, 1.02), aimL=az(-112, -18), elbowL=(-0.2, 1, -0.6), chest=(-44, 8, -4), hips=(-21, 13, 1),
                wind=(0, 0, 0))
    wrap2 = pose(wrap, handL=(0.13, -0.35, 0.98), aimL=az(-150, -20), chest=(-50, 7, -4))
    bounce = pose(wrap2, handL=(0.15, -0.33, 1.0), aimL=az(-141, -13), chest=(-45, 6, -3), body=(0.14, -0.015, -0.125))
    rec1 = pose(mix(bounce, b, 0.3), body=(0.08, -0.01, -0.11), footR=(0.36, -0.11, 0.13), toeR=6, footL=(-0.13, 0.16, 0.09), toeL=-6)
    rec2 = pose(mix(bounce, b, 0.65), footR=(0.21, -0.105, 0.12), toeR=8, handL=(0.18, 0.08, 0.94), aimL=norm((0.75, -0.15, -0.6)))
    rec3 = pose(mix(rec2, b, 0.75), footR=(0.13, -0.1, 0.085), toeR=0)
    keys = [(0, b, 0), (1, coil), (2, coil2, 0), (3, s1), (4, s2), (5, hit), (6, over), (7, wrap), (8, wrap2, 0.6), (9, bounce),
            (10, mix(bounce, rec1, 0.4)), (11, rec1), (12, rec2), (13, rec3), (15, b, 0)]
    return Clip("q1", 16, 30, keys, hit=5, extra={"strike": 3, "trail": {"from": 3, "to": 9, "fade": 0.12}},
                over={5: {"mouth": 1.0}, 6: {"mouth": 0.8}, 7: {"mouth": 0.4}})


def q2():
    """Hero's Blade 2 (18 @30, strike 4, hit 7): a heavy reverse slash. The blade is hauled up high over his
    right shoulder with the body wound to the right and the weight back, then a big weight transfer into a
    deep lunge (the engine slides him 90 units): the blade falls diagonally across at full length to the
    target and on down to his left, the body wrapping round after it, the cap whipping."""
    b = STANCE
    c1 = pose(b, body=(-0.04, -0.02, -0.08), hips=(-12, 2, -3), spine=(-4, 0, -1), chest=(-26, -2, -3), neck=(10, 0, 0), head=(16, -2, 2),
              footR=(0.13, -0.1, 0.1), toeR=8, handL=(0.16, -0.16, 1.34), aimL=az(-140, 34), elbowL=(0.6, 0.6, 0.3),
              handR=(0.18, -0.32, 1.06), aimR=norm((0.2, -0.3, 1.0)), elbowR=(-0.5, -1, -0.2), shieldN=norm((0.4, -0.9, 0.1)), wind=(1.0, 0, 0))
    c2 = pose(c1, body=(-0.075, -0.03, -0.1), hips=(-18, 1, -4), chest=(-36, -4, -4), neck=(12, 0, 0), head=(22, -2, 2),
              handL=(0.12, -0.2, 1.44), aimL=az(-152, 42), footR=(0.14, -0.1, 0.11), toeR=12)
    c3 = pose(c2, body=(-0.085, -0.03, -0.105), hips=(-20, 0, -4), chest=(-39, -5, -4), handL=(0.1, -0.21, 1.46), aimL=az(-156, 44))
    s1 = pose(c3, body=(0.0, -0.02, -0.12), hips=(-4, 8, -2), spine=(0, 3, 0), chest=(-30, 0, -4), head=(16, -2, 1),
              footR=(0.3, -0.11, 0.15), toeR=10, handL=(0.24, -0.23, 1.46), aimL=az(-116, 44), wind=(-2.0, 0, 0))
    s2 = pose(s1, body=(0.1, 0.0, -0.13), hips=(8, 12, 0), spine=(2, 4, 0), chest=(-14, 4, -2), neck=(2, -3, 0), head=(4, -4, 0),
              footR=(0.44, -0.12, 0.085), toeR=4, footL=(-0.14, 0.16, 0.1), toeL=-20, fyawL=36,
              handL=(0.4, -0.2, 1.32), aimL=az(-92, 26), elbowL=(0.2, 1, -0.4), wind=(-3.0, 0, 0))
    s3 = strike(s2, -30, -2, -44, 6, 0.94, body=(0.14, 0.01, -0.135), hips=(8, 14, 1), spine=(0, 4, 0), chest=(-18, 6, -1),
                neck=(4, -4, 0), head=(6, -6, 0), footR=(0.44, -0.12, 0.08), toeR=0, toeL=-28)
    hit = strike(s3, -7, -15, -3, -17, 0.98, body=(0.18, 0.01, -0.14), hips=(6, 16, 1), spine=(0, 5, 0), chest=(-14, 8, 0),
                 neck=(4, -5, 0), head=(8, -7, -1), footL=(-0.14, 0.16, 0.12), toeL=-34,
                 handR=(0.04, -0.36, 1.0), aimR=norm((0.2, -0.4, 1.0)), elbowR=(-0.5, -1, -0.2), shieldN=norm((0.2, -1.0, 0.1)), wind=(-3.0, 0, 0))
    over = strike(hit, 34, -22, 56, -30, 0.94, chest=(16, 8, 3), hips=(20, 15, 2), neck=(-6, -4, 0), head=(-10, -6, 0), wind=(-1.0, 0, 0))
    wrap = strike(over, 78, -30, 108, -32, 0.9, elbowL=(-0.4, 1, -0.3), chest=(36, 9, 4), hips=(26, 15, 2), wind=(0, 0, 0))
    wrap2 = strike(wrap, 112, -34, 148, -26, 0.86, chest=(44, 8, 4))
    bounce = strike(wrap2, 106, -30, 140, -18, 0.86, chest=(40, 7, 3), body=(0.15, 0.015, -0.135))
    rec1 = pose(mix(bounce, b, 0.3), body=(0.09, 0.01, -0.12), footR=(0.37, -0.11, 0.13), toeR=6, footL=(-0.14, 0.16, 0.09), toeL=-6)
    rec2 = pose(mix(bounce, b, 0.62), footR=(0.22, -0.105, 0.12), toeR=8, handL=(0.16, 0.3, 0.95), aimL=az(40, -25))
    rec3 = pose(mix(rec2, b, 0.75), footR=(0.13, -0.1, 0.085), toeR=0)
    keys = [(0, b, 0), (1, c1), (2, c2), (3, c3, 0), (4, s1), (5, s2), (6, s3), (7, hit), (8, over), (9, wrap), (10, wrap2, 0.6),
            (11, bounce), (12, mix(bounce, rec1, 0.5)), (13, rec1), (14, rec2), (15, rec3), (17, b, 0)]
    return Clip("q2", 18, 30, keys, hit=7, extra={"strike": 4, "trail": {"from": 4, "to": 11, "fade": 0.12}},
                over={7: {"mouth": 1.0}, 8: {"mouth": 1.0}, 9: {"mouth": 0.6}, 10: {"mouth": 0.3}})


def enter_spin():
    """Into the charge (8 @30): the blade lifts a little first, then sweeps down and back past his left leg
    as he sinks into the crouch, overshoots low and settles into CHARGE."""
    b = STANCE
    lift = pose(b, body=(-0.01, 0.0, -0.035), hips=(16, 1, 0), chest=(4, -2, 0), handL=(0.18, 0.3, 1.0), aimL=az(40, 6),
                elbowL=(-0.3, 1, -0.4), handR=(0.24, -0.06, 1.08))
    sweep = pose(mix(b, CHARGE, 0.45), handL=(0.1, 0.42, 0.9), aimL=az(92, -28), elbowL=(-0.4, 1, -0.2))
    sweep2 = pose(mix(b, CHARGE, 0.85), handL=(-0.08, 0.38, 0.84), aimL=az(150, -24))
    low = pose(CHARGE, body=add(CHARGE["body"], (-0.01, 0.005, -0.045)), hips=add(CHARGE["hips"], (4, 3, 0)), chest=add(CHARGE["chest"], (5, 3, 0)),
               neck=add(CHARGE["neck"], (-2, 2, 0)))
    low = pose(low, handL=reach_arm(low, "L", 156, -56, 0.97), aimL=az(176, -44))
    keys = [(0, b, 0), (1, lift, 0.6), (2, sweep), (3, sweep2), (4, low, 0.5), (5, mix(low, CHARGE, 0.55)), (7, CHARGE, 0)]
    return Clip("enter@spin", 8, 30, keys)


def idle_spin():
    """Holding the charge (16 @15): coiled low, breathing hard (two quick breaths), the sword arm trembling
    with the stored power, the body rocking a little over the back foot."""
    jit = [(0.0, 0.0), (0.6, -0.4), (-0.5, 0.7), (0.3, -0.8), (-0.7, 0.2), (0.8, 0.5), (-0.2, -0.6), (0.5, 0.8), (-0.8, -0.2), (0.4, -0.5),
           (-0.4, 0.6), (0.7, -0.1), (-0.6, -0.5), (0.2, 0.7), (-0.3, -0.3), (0.5, 0.3)]

    def at(f):
        jx, jy = jit[f]
        ph = 2 * math.pi * f / 16
        br = math.sin(2 * ph)
        rk = math.sin(ph)
        c = CHARGE
        return pose(c, body=add(c["body"], (0.006 * rk + 0.002 * jx, 0.006 * rk + 0.002 * jy, 0.01 * br)),
                    hips=add(c["hips"], (1.5 * rk, 0.0, -1.5 * rk)), chest=add(c["chest"], (0.6 * jx, -3.0 * br, 0.0)),
                    neck=add(c["neck"], (0.0, 1.5 * br, 0.0)), head=add(c["head"], (0.4 * jy, 2.0 * br, 0.0)),
                    shL=(3 + 4 * br, 0), shR=(3 + 4 * br, 0),
                    handL=add(c["handL"], (0.006 * jx, 0.006 * jy, 0.005 * jx)), aimL=norm(add(c["aimL"], (0.0, 0.025 * jy, 0.025 * jx))),
                    handR=add(c["handR"], (0.003 * jy, 0.0, 0.01 * br)), mouth=0.25 + 0.25 * br, wind=(0.3 * rk, 0.0, 0.4))
    return Clip("idle@spin", 16, 15, every(16, at), loop=True)


SHUFFLE_D = 0.12418     # 12 frames @20 fps: 0.12418 m x 82.13 px/m x 20 fps = 204 units/s


def run_spin():
    """Shuffling forward in the charge stance (12 @20): step-together twice per loop, the front foot reaching,
    the back foot dragging up, a heavy bob on each step, the blade held low behind."""
    def foot(f, center, swing):
        k = f % 6
        if k not in swing:
            planted = [j for j in range(6) if j not in swing]
            i = planted.index(k)
            return center + 1.5 * SHUFFLE_D - SHUFFLE_D * i, 0.08, 0
        i = swing.index(k)
        return center - 0.5 * SHUFFLE_D + SHUFFLE_D * i, 0.14, -10

    def at(f):
        rx, rz, rt = foot(f, 0.22, (4, 5))            # front foot steps on frames 4-5
        lx, lz, lt = foot((f + 3) % 6, -0.2, (4, 5))  # rear foot drags up three frames later
        k = (f % 6) / 6.0
        bob = -0.022 * math.cos(2 * math.pi * k)
        c = CHARGE
        return pose(c, body=add(c["body"], (0.0, 0.008 * math.sin(2 * math.pi * f / 12), bob)), footR=(rx, -0.15, rz), toeR=rt,
                    footL=(lx, 0.22, lz), toeL=lt, hips=add(c["hips"], (2 * math.sin(2 * math.pi * k), 2 * math.cos(2 * math.pi * k), 0)),
                    chest=add(c["chest"], (0.0, -2 * math.cos(2 * math.pi * k), 2 * math.sin(2 * math.pi * k))),
                    handL=add(c["handL"], (0.0, 0.0, 0.012 * math.cos(2 * math.pi * k))), wind=(-2.0, 0, 0))
    return Clip("run@spin", 12, 20, every(12, at), loop=True, stride=SHUFFLE_D * 12)


def _spin_ext(base, a=82, el=-3, ba=74, bel=-2, k=0.98):
    """Spin pose: sword arm straight out to his left with the blade level at full reach, the shield arm out to
    his right (both arms extended), wide low stance, leaning out over the sword side."""
    p = strike(base, a, el, ba, bel, k, elbowL=(-0.2, 0.3, -1.0))
    return pose(p, handR=reach_arm(p, "R", -100, -4, 0.9), aimR=norm((0.3, -0.2, 1.0)), elbowR=(-0.3, -0.3, -1.0),
                shieldN=norm((1.0, -0.15, 0.2)))


SPIN_BASE = pose(
    STANCE,
    body=(0.0, 0.13, -0.2), hips=(6, 8, 12), spine=(0, 2, 5), chest=(4, 4, 6), neck=(-4, -2, -6), head=(-6, -4, -10),
    footR=(0.2, -0.24, 0.08), fyawR=-25, footL=(-0.16, 0.28, 0.08), fyawL=35, kneeR=(1, -0.5, 0), kneeL=(1, 0.6, 0),
)
SPIN_EXT = _spin_ext(SPIN_BASE, 82, -4, 74, -3, 0.99)


def _wrap(base, rot, rel, el, chest, k=0.94, **kw):
    """Spin follow-through: the body has stopped at `rot`, the blade carries on round to `rel` degrees
    (relative to the body) at elevation el, the chest following it; the shield arm folds in."""
    p = pose(base, chest=chest, **kw)
    p = strike(p, rel + 12 if rel < 0 else rel + 10, el, rel, el - 2, k, elbowL=(-0.2, 1, -0.6) if rel < 0 else (-0.2, 0.3, -1.0))
    if rel < 10:
        p = pose(p, handR=(0.18, -0.3, 1.04), aimR=norm((0.3, 0.25, 1.0)), elbowR=(-0.5, -1, -0.3), shieldN=norm((0.6, -0.8, 0.1)))
    return pose(p, rot=(0, 0, rot))


def spin():
    """Spin Attack (20 @30, hit 2, land 13): released from the charge the hips unwind first and the arm sweeps
    the blade out to full length, level at hip-chest height (hit 2); one fast full turn in a wide low stance
    with both arms out and the cloth flaring; the body stops crisply (a small overshoot) while the blade
    carries its momentum on round across his body and slows over four frames (land 13), then back up into
    the stance."""
    unwind = _spin_ext(pose(SPIN_BASE, body=(-0.01, 0.06, -0.2), hips=(18, 9, 6), chest=(14, 6, 3)), 125, -12, 118, -14, 0.9)
    unwind = pose(unwind, rot=(0, 0, -28), wind=(0, 0, 0.5))
    ext = pose(SPIN_EXT, wind=(0, 0, 1.5))
    angles = [(2, -72), (3, -118), (4, -164), (5, -210), (6, -256), (7, -302), (8, -344)]
    keys = [(0, CHARGE, 0), (1, unwind, 0.7)] + [(f, pose(ext, rot=(0, 0, a))) for f, a in angles]
    b = pose(SPIN_BASE, wind=(0, 0, 0.5))
    keys += [(9, _wrap(b, -362, 46, -4, (-2, 4, 6), 0.98)),
             (10, _wrap(pose(b, body=(0.0, 0.09, -0.19)), -370, 12, -8, (-12, 4, 4), 0.96)),
             (11, _wrap(pose(b, body=(0.0, 0.06, -0.185), hips=(-4, 8, 6), wind=(0, 0, 0)), -368, -28, -12, (-24, 4, 2), 0.94)),
             (12, _wrap(pose(b, body=(0.0, 0.05, -0.18), hips=(-6, 8, 5), wind=(0, 0, 0)), -364, -64, -18, (-34, 4, 0), 0.92)),
             (13, _wrap(pose(b, body=(0.0, 0.04, -0.175), hips=(-6, 8, 4), wind=(0, 0, 0)), -362, -84, -20, (-38, 4, 0), 0.9), 0.6),
             (14, _wrap(pose(b, body=(0.0, 0.04, -0.17), hips=(-6, 8, 4), wind=(0, 0, 0)), -361, -90, -22, (-36, 4, 0), 0.9), 0.4)]
    back = keys[-1][1]
    keys += [(16, pose(mix(back, STANCE, 0.5), rot=(0, 0, -360))), (18, pose(mix(back, STANCE, 0.88), rot=(0, 0, -360))),
             (19, pose(STANCE, rot=(0, 0, -360)), 0)]
    return Clip("spin", 20, 30, keys, hit=2, land=13, extra={"trail": {"from": 1, "to": 14, "fade": 0.22}},
                over={2: {"mouth": 1.0}, 3: {"mouth": 1.0}, 4: {"mouth": 1.0}, 5: {"mouth": 0.8}, 6: {"mouth": 0.5}})


SPIN_FULL_BASE = pose(SPIN_BASE, body=(0.0, 0.14, -0.26), hips=(6, 10, 13), footR=(0.24, -0.27, 0.08), footL=(-0.2, 0.31, 0.08))
SPIN_FULL_EXT = _spin_ext(SPIN_FULL_BASE, 84, -4, 76, -3, 0.99)
HEROIC = pose(
    STANCE,
    body=(0.0, 0.0, -0.1), hips=(14, 2, 0), spine=(0, -2, 0), chest=(4, -6, 0), neck=(-6, -4, 0), head=(-10, -10, 0),
    footR=(0.2, -0.14, 0.08), fyawR=-14, footL=(-0.18, 0.2, 0.08), fyawL=34,
    handL=(0.16, 0.26, 1.6), aimL=az(25, 62), elbowL=(-0.2, 1, -0.4),
    handR=(0.26, -0.04, 1.1), shieldN=(1.0, -0.1, 0.05),
)


def spin_full():
    """Great Spin (28 @30, hit 2, land 20): two full turns, even lower and wider, a small hop on the second
    turn (feet tucked, cloth floating), touch-down, a crisp stop with the blade wrapping across, then the
    heroic finish - blade raised to the sky - and back to the stance."""
    unwind = _spin_ext(pose(SPIN_FULL_BASE, body=(-0.01, 0.07, -0.26), hips=(18, 10, 8), chest=(14, 6, 3)), 125, -12, 118, -14, 0.9)
    unwind = pose(unwind, rot=(0, 0, -28), wind=(0, 0, 0.5))
    ext = pose(SPIN_FULL_EXT, wind=(0, 0, 1.5))
    hop = pose(_spin_ext(pose(SPIN_FULL_BASE, body=(0.0, 0.1, -0.06), hips=(6, 14, 8), footR=(0.16, -0.2, 0.3), toeR=-30,
                              footL=(-0.12, 0.24, 0.34), toeL=-40, kneeR=(1, -0.3, 0.5), kneeL=(1, 0.4, 0.5)), 84, 2, 76, 2, 0.98),
               wind=(0, 0, 2.5))
    crouch = pose(SPIN_FULL_EXT, body=(0.0, 0.12, -0.3), wind=(0, 0, 1.0))
    seq = [(2, ext, -74), (3, ext, -120), (4, ext, -166), (5, ext, -212), (6, ext, -258), (7, ext, -304), (8, ext, -350), (9, ext, -396),
           (10, crouch, -442), (11, hop, -488), (12, hop, -534), (13, pose(hop, body=(0.0, 0.1, -0.1)), -580), (14, crouch, -626),
           (15, ext, -672)]
    keys = [(0, CHARGE, 0), (1, unwind, 0.7)] + [(f, pose(p, rot=(0, 0, a))) for f, p, a in seq]
    b = pose(SPIN_FULL_BASE, wind=(0, 0, 0.5))
    keys += [(16, _wrap(b, -708, 68, -4, (0, 4, 6), 0.99)),
             (17, _wrap(pose(b, body=(0.0, 0.1, -0.25)), -726, 44, -6, (-8, 4, 5), 0.97)),
             (18, _wrap(pose(b, body=(0.0, 0.07, -0.24), hips=(-4, 10, 6), wind=(0, 0, 0)), -724, 6, -10, (-18, 4, 3), 0.95)),
             (19, _wrap(pose(b, body=(0.0, 0.05, -0.23), hips=(-6, 10, 5), wind=(0, 0, 0)), -722, -24, -14, (-28, 4, 1), 0.93)),
             (20, _wrap(pose(b, body=(0.0, 0.04, -0.22), hips=(-6, 10, 4), wind=(0, 0, 0)), -720, -44, -16, (-32, 4, 0), 0.92))]
    hero = pose(HEROIC, rot=(0, 0, -720))
    rise1 = pose(mix(keys[-1][1], hero, 0.3), rot=(0, 0, -720))
    rise1 = strike(rise1, 0, 8, -10, 10, 0.94)
    rise2 = pose(mix(keys[-1][1], hero, 0.7), rot=(0, 0, -720))
    rise2 = strike(rise2, 14, 34, 15, 45, 0.94)
    hero_over = pose(hero, handL=(0.15, 0.25, 1.66), aimL=az(22, 70), body=(0.0, 0.0, -0.085))
    keys += [(21, rise1), (22, rise2), (23, hero_over, 0.6), (24, hero, 0), (26, pose(mix(hero, STANCE, 0.6), rot=(0, 0, -720))),
             (27, pose(STANCE, rot=(0, 0, -720)), 0)]
    return Clip("spin_full", 28, 30, keys, hit=2, land=20, extra={"trail": {"from": 1, "to": 20, "fade": 0.28}},
                over={2: {"mouth": 1.0}, 3: {"mouth": 1.0}, 4: {"mouth": 1.0}, 5: {"mouth": 1.0}, 6: {"mouth": 0.8}, 22: {"mouth": 0.7},
                      23: {"mouth": 0.6}})


def plunge():
    """Jump Strike (20 @30, hit 3, land 11): he sinks and flips the sword to a reverse grip, springs up (hit:
    the leap) with the blade raised point-down, tucks at the apex, pitches forward and drives the point down
    into the ground on landing (land) in a deep crouch, holds, pulls it out and rises. In place: the engine
    moves and lifts him between hit and land."""
    b = STANCE
    sink = pose(b, body=(0.0, 0.0, -0.15), hips=(10, 16, 0), chest=(4, 10, 0), neck=(-6, -10, 0), head=(-8, -10, 0),
                handL=(0.12, 0.3, 1.02), aimL=norm((0.4, 0.2, -0.9)), elbowL=(-0.4, 1, -0.2), handR=(0.16, -0.24, 0.98),
                footR=(0.13, -0.11, 0.08), footL=(-0.12, 0.16, 0.08), fyawL=24)
    crouch = pose(sink, body=(0.0, 0.0, -0.27), hips=(8, 24, 0), chest=(2, 12, 0), head=(-8, -18, 0), handL=(0.04, 0.36, 1.12),
                  aimL=norm((0.15, 0.15, -1.0)), handR=(0.06, -0.3, 0.94), toeL=-10)
    leap = pose(b, body=(0.02, 0.0, 0.02), hips=(4, 2, 0), spine=(0, -4, 0), chest=(0, -10, 0), neck=(-6, -8, 0), head=(-8, -16, 0),
                footR=(0.05, -0.1, 0.15), toeR=-42, footL=(-0.08, 0.12, 0.17), toeL=-48, kneeR=(1, -0.1, 0), kneeL=(1, 0.1, 0),
                elbowL=(-0.2, 1, 0.4), aimR=norm((0.3, 0.25, 1.0)), elbowR=(-0.4, -1, -0.4), shieldN=norm((1.0, -0.25, 0.1)), wind=(0, 0, -5))
    leap = strike(pose(leap, handR=(0.22, -0.13, 1.2)), 2, 58, 18, -72, 0.95)      # shield guarding in front of the chest
    rise = pose(leap, body=(0.0, 0.0, 0.02), hips=(4, 10, 0), chest=(0, 0, 0), footR=(0.1, -0.1, 0.32), toeR=-30, footL=(0.0, 0.12, 0.34),
                toeL=-38, kneeR=(1, -0.1, 0.4), kneeL=(1, 0.1, 0.4), wind=(0, 0, -3))
    rise = strike(rise, 4, 64, 16, -70, 0.95)
    tuck = pose(rise, hips=(4, 18, 0), chest=(0, 8, 0), head=(-6, 4, 0), footR=(0.14, -0.1, 0.46), footL=(0.06, 0.12, 0.46), wind=(0, 0, -1))
    tuck = strike(tuck, 6, 66, 18, -68, 0.95)
    apex = pose(tuck, chest=(0, 10, 0), head=(-4, 10, 0), wind=(0, 0, 0))
    apex = strike(apex, 8, 70, 20, -66, 0.96)
    dive = pose(tuck, hips=(4, 22, 0), chest=(0, 16, 0), head=(-4, 12, 0), footR=(0.1, -0.12, 0.3), footL=(-0.02, 0.13, 0.28),
                elbowL=(-0.4, 1, -0.2), wind=(0, 0, 3))
    dive = strike(dive, 4, 10, 10, -80, 0.95)
    reach = pose(dive, body=(0.0, 0.0, -0.03), hips=(4, 18, 0), footR=(0.17, -0.14, 0.16), footL=(-0.1, 0.17, 0.15), toeR=-6, toeL=-14,
                 wind=(0, 0, 4))
    reach = strike(reach, 4, -24, 6, -84, 0.95)
    land = pose(b, body=(0.02, 0.0, -0.37), hips=(8, 26, 0), spine=(0, 12, 0), chest=(0, 14, 0), neck=(-4, -12, 0), head=(-6, -8, 0),
                footR=(0.18, -0.15, 0.08), fyawR=-16, footL=(-0.16, 0.2, 0.1), toeL=-32, kneeR=(1, -0.5, 0.2), kneeL=(1, 0.6, 0),
                aimL=norm((0.05, 0.0, -1.0)), elbowL=(-0.5, 1, 0.0), handR=(0.18, -0.28, 0.94), shieldN=norm((0.6, -0.8, 0.0)), wind=(0, 0, 2))
    land = pose(land, handL=at_grip(land, (0.5, 0.07, 0.86)))
    shake = pose(land, body=(0.02, 0.0, -0.375))
    pull = pose(mix(land, b, 0.35), body=(0.0, 0.0, -0.24), aimL=norm((0.3, 0.05, -0.95)))
    pull = pose(pull, handL=at_grip(pull, (0.44, 0.1, 1.04)))
    up = pose(mix(pull, b, 0.6), handL=(0.24, 0.2, 1.08), aimL=norm((0.6, 0.15, -0.8)))
    keys = [(0, b, 0), (1, sink, 0.6), (2, crouch, 0), (3, leap, 0.7), (4, rise), (5, tuck), (7, apex), (8, dive), (9, reach, 0.6),
            (10, pose(reach, body=(0.0, 0.0, -0.08), handL=(0.44, 0.07, 1.06))), (11, land, 0), (12, shake, 0), (13, land, 0), (15, pull),
            (17, up), (19, b, 0)]
    return Clip("plunge", 20, 30, keys, hit=3, land=11, extra={"trail": {"from": 3, "to": 11, "fade": 0.15}},
                ground=[(4, "none"), (11, "ground")], over={3: {"mouth": 0.6}, 11: {"mouth": 1.0}, 12: {"mouth": 0.8}, 13: {"mouth": 0.4}})


# ------------------------------------------------------------------------------------ W ---

def _glint_props(first=2):
    """The Perfect Parry glint sweeping across the shield face, one position per frame from `first`."""
    props = []
    for i in range(model.GLINT_STEPS):
        ch = {f"glint{i}": 1}
        if i:
            ch[f"glint{i - 1}"] = 0
        props.append((first + i, ch))
    props.append((first + model.GLINT_STEPS, {f"glint{model.GLINT_STEPS - 1}": 0}))
    return props


def enter_shield():
    """Shield up (9 @30): the shield snaps up with a brace step (front foot forward, weight dropping), fully up
    and pushed a touch past GUARD on 2, a small settle back; the parry glint sweeps across the shield face on
    frames 2-7 (the 0.3 s Perfect Parry window), none on 8 (= GUARD)."""
    b = STANCE
    snap = pose(mix(b, GUARD, 0.62), body=(0.01, 0.0, -0.1), footR=(0.25, -0.12, 0.12), toeR=8, handR=(0.25, 0.0, 1.13),
                shieldN=norm((1.0, -0.1, 0.14)), wind=(-1.5, 0, 0))
    over = pose(GUARD, body=(0.02, 0.0, -0.15), hips=add(GUARD["hips"], (0, 2, 0)), handR=(0.26, 0.07, 1.15), shieldN=(1.0, 0.0, 0.12),
                footR=(0.2, -0.12, 0.08), wind=(-1.0, 0, 0))
    back = pose(GUARD, body=(-0.025, 0.0, -0.125), handR=(0.21, 0.06, 1.14), shieldN=(1.0, 0.0, 0.06))
    keys = [(0, b, 0), (1, snap), (2, over, 0.5), (4, back), (6, pose(GUARD, body=(-0.012, 0.0, -0.132))), (8, GUARD, 0)]
    return Clip("enter@shield", 9, 30, keys, props=_glint_props(2), over={1: {"mouth": 0.4}})


def idle_shield():
    """Braced behind the raised shield (12 @12): low and forward, breathing (the shield rides up and down with
    it), the weight rocking a little between the feet, the sword tip twitching over the rim. No glint."""
    g = GUARD

    def at(f):
        ph = 2 * math.pi * f / 12
        br = math.sin(ph)
        w = math.sin(ph) * math.cos(ph)
        return pose(g, body=add(g["body"], (0.006 * w, 0.01 * w, 0.006 * br)), hips=add(g["hips"], (1.5 * w, 0.0, -1.5 * w)),
                    chest=add(g["chest"], (0.0, -1.6 * br, 0.8 * w)), neck=add(g["neck"], (0.0, 0.8 * br, 0.0)),
                    shL=(2.5 * br, 0), shR=(2.5 * br, 0), handL=add(g["handL"], (0.0, 0.004 * w, 0.01 * br)),
                    aimL=norm(add(g["aimL"], (0.0, 0.03 * w, 0.02 * br))), handR=add(g["handR"], (0.005 * br, 0.0, 0.012 * br)),
                    wind=(0.3 * w, 0.0, 0.0))
    return Clip("idle@shield", 12, 12, every(12, at, 2), loop=True, over={8: {"blink": 1.0}})


SHIELD_WALK_D = 0.1339  # 12 frames @20 fps: 220 units/s


def _guard_walk_foot(f, phase):
    k = (f + phase) % 12
    if k <= 6:
        return 0.42 - SHIELD_WALK_D * k, (0.088 if k == 0 else (0.1 if k == 6 else 0.08)), (12 if k == 0 else (-24 if k == 6 else 0))
    sw = [(-0.32, 0.16, -42), (-0.12, 0.23, -18), (0.1, 0.24, 0), (0.28, 0.18, 10), (0.4, 0.115, 16)]
    return sw[k - 7]


def run_shield():
    """Advancing behind the raised shield (12 @20): a crouched guard walk, the pelvis dipping on each contact and
    swaying over the supporting foot, the shield steady in front, the sword arm bobbing."""
    def at(f):
        lx, lz, lt = _guard_walk_foot(f, 0)
        rx, rz, rt = _guard_walk_foot(f, 6)
        s = math.sin(2 * math.pi * f / 12)
        c = math.cos(2 * math.pi * f / 12)
        c2 = math.cos(4 * math.pi * f / 12)
        g = GUARD
        return pose(g, body=(0.01, 0.02 * s, -0.14 - 0.025 * c2), hips=(10 - 7 * c, 9 - 1.5 * c2, -2.5 * s), chest=(4 + 5 * c, 6, 1.5 * s),
                    neck=(-6 - 2 * c, -7, 0), head=(-8 - 2 * c, -8 + 1.0 * c2, 0),
                    footL=(lx, 0.12, lz), toeL=lt, footR=(rx, -0.12, rz), toeR=rt, fyawL=12, fyawR=-6, kneeL=(1, 0.2, -0.1),
                    kneeR=(1, -0.15, -0.1), handR=add(g["handR"], (0.0, 0.0, 0.008 * c2)), handL=add(g["handL"], (0.0, 0.0, 0.012 * c2)),
                    wind=(-2.0, 0, 0))
    return Clip("run@shield", 12, 20, every(12, at), loop=True, stride=SHIELD_WALK_D * 12)


def exit_shield():
    """Shield down (8 @30): the arm drops a little past the stance with the weight, rises back into STANCE."""
    low = pose(mix(GUARD, STANCE, 0.7), body=(-0.01, 0.0, -0.08), handR=(0.18, -0.12, 1.0), shieldN=norm((1, -0.4, 0.0)))
    keys = [(0, GUARD, 0), (2, mix(GUARD, STANCE, 0.4)), (4, low), (5, mix(low, STANCE, 0.6)), (7, STANCE, 0)]
    return Clip("exit@shield", 8, 30, keys)


def hurt_shield():
    """Blocked hit (8 @30): the shield is shoved back into him, chest and head rock back, the heels slide back,
    he leans into it again and braces (GUARD)."""
    g = GUARD
    hit = pose(g, body=(-0.08, 0.0, -0.13), hips=(10, 2, 0), spine=(0, -5, 0), chest=(4, -8, 0), head=(-8, -4, 4), handR=(0.1, 0.05, 1.16),
               shieldN=(1.0, 0.0, 0.32), handL=(0.03, 0.22, 1.3), aimL=az(-2, 16), footR=(0.14, -0.12, 0.08), toeR=14,
               footL=(-0.22, 0.17, 0.08), wind=(2.5, 0, 0))
    slide = pose(hit, body=(-0.095, 0.0, -0.14), footR=(0.12, -0.12, 0.08), toeR=6, footL=(-0.24, 0.17, 0.08), chest=(4, -4, 0))
    push = pose(mix(slide, g, 0.6), body=(0.0, 0.0, -0.14), chest=add(g["chest"], (0, 3, 0)))
    keys = [(0, g, 0), (1, hit, 0), (2, slide, 0.5), (4, push), (5, pose(push, footL=(-0.2, 0.17, 0.1), toeL=-10)), (7, g, 0)]
    return Clip("hurt@shield", 8, 30, keys, over={1: {"blink": 1.0, "mouth": 0.6}, 2: {"mouth": 0.3}})


def parry():
    """Perfect Parry (14 @30, hit 1): a sharp shield thrust with a small hop-step forward, a beat, then a
    confident ready pose (blade up at the ready) and back into the stance."""
    g = GUARD
    thrust = pose(g, body=(0.07, 0.0, -0.11), hips=(16, 9, 0), chest=(14, 7, 0), neck=(-12, -5, 0), head=(-14, -7, 0),
                  handR=(0.42, 0.04, 1.17), shieldN=(1.0, 0.0, 0.12), footR=(0.3, -0.12, 0.1), toeR=6, footL=(-0.1, 0.16, 0.12), toeL=-22,
                  handL=(0.0, 0.3, 1.22), aimL=az(10, 22), wind=(-3.0, 0, 0))
    over = pose(thrust, body=(0.08, 0.0, -0.105), handR=(0.45, 0.04, 1.18), footR=(0.3, -0.12, 0.085), toeR=0, footL=(-0.06, 0.16, 0.09),
                toeL=-6)
    ready = pose(STANCE, body=(0.02, 0.0, -0.06), hips=(16, 2, 0), chest=(4, -3, 2), head=(-8, -9, 4), handL=(0.26, 0.22, 1.12),
                 aimL=az(12, 36), elbowL=(-0.3, 1, -0.4), handR=(0.2, -0.12, 1.02), footR=(0.2, -0.11, 0.08))
    keys = [(0, g, 0), (1, thrust, 0), (2, over, 0.4), (3, mix(over, g, 0.3)), (5, ready), (7, pose(ready, handL=(0.26, 0.22, 1.14)), 0.5),
            (9, pose(mix(ready, STANCE, 0.5), footR=(0.15, -0.105, 0.09))), (11, mix(ready, STANCE, 0.85)), (13, STANCE, 0)]
    return Clip("parry", 14, 30, keys, hit=1, over={1: {"mouth": 0.8}, 2: {"mouth": 0.5}})


def deflect():
    """Projectile deflect (12 @30, hit 1): an angled swipe of the shield out to his right batting it aside, the
    chest turning with it, a short hold, back into the stance."""
    g = GUARD
    swipe = pose(g, body=(0.02, -0.02, -0.12), chest=(-24, 6, -3), hips=(-6, 9, 0), head=(-2, -7, 0), handR=(0.26, -0.3, 1.18),
                 aimR=norm((0.2, -0.3, 1.0)), elbowR=(-0.3, -1, -0.2), shieldN=az(-55, 10), handL=(0.0, 0.3, 1.16), aimL=az(20, 18),
                 footR=(0.2, -0.13, 0.085), wind=(0, 2.5, 0))
    far = pose(swipe, chest=(-32, 6, -3), handR=(0.17, -0.35, 1.16), shieldN=az(-78, 6))
    keys = [(0, g, 0), (1, swipe, 0), (2, far, 0.5), (4, far, 0), (7, mix(far, STANCE, 0.6)), (9, mix(far, STANCE, 0.9)), (11, STANCE, 0)]
    return Clip("deflect", 12, 30, keys, hit=1, over={1: {"mouth": 0.5}})


def bash():
    """Shield bash (14 @30, strike 2, hit 4): the shield pulled in tight, weight back, head tucked behind it; he
    launches off the back foot and drives his shoulder behind the shield into the target with a short step;
    recoil, step back into the stance."""
    b = STANCE
    coil = pose(b, body=(-0.05, 0.0, -0.12), hips=(24, 6, 0), chest=(20, 6, 0), neck=(-14, -2, 0), head=(-20, -6, 0),
                handR=(0.12, -0.04, 1.2), aimR=norm((0.2, 0.2, 1.0)), shieldN=(1.0, 0.0, 0.05), footR=(0.13, -0.1, 0.11), toeR=8,
                footL=(-0.2, 0.15, 0.08), handL=(-0.06, 0.3, 0.95), aimL=az(160, -25), wind=(1.0, 0, 0))
    s1 = pose(coil, body=(0.03, 0.0, -0.125), hips=(26, 10, 0), chest=(22, 8, 0), footR=(0.24, -0.11, 0.13), toeR=6, footL=(-0.22, 0.15, 0.1),
              toeL=-16, wind=(-2.0, 0, 0))
    s2 = pose(s1, body=(0.1, 0.0, -0.13), hips=(28, 13, 0), handR=(0.28, -0.04, 1.16), footR=(0.36, -0.11, 0.09), toeR=2, toeL=-22,
              wind=(-3.0, 0, 0))
    hit = pose(s2, body=(0.15, 0.0, -0.135), hips=(28, 15, 0), spine=(4, 4, 0), chest=(24, 9, 0), neck=(-22, -6, 0), head=(-26, -9, 0),
               handR=(0.38, -0.04, 1.14), shieldN=(1.0, 0.0, 0.04), footR=(0.4, -0.11, 0.08), toeR=0, footL=(-0.2, 0.15, 0.11), toeL=-26,
               fyawL=36, handL=(-0.1, 0.32, 0.96), aimL=az(165, -25))
    over = pose(hit, body=(0.16, 0.0, -0.13), handR=(0.41, -0.04, 1.14))
    back = pose(mix(hit, b, 0.35), body=(0.09, 0.0, -0.12), footR=(0.36, -0.11, 0.09))
    lift = pose(mix(back, b, 0.55), footR=(0.26, -0.105, 0.13), toeR=8)
    keys = [(0, b, 0), (1, coil, 0), (2, s1), (3, s2), (4, hit, 0.4), (5, over, 0.4), (7, back), (9, lift), (10, pose(mix(lift, b, 0.6),
                                                                                                                    footR=(0.14, -0.1, 0.09))),
            (13, b, 0)]
    return Clip("bash", 14, 30, keys, hit=4, extra={"strike": 2}, over={4: {"mouth": 1.0}, 5: {"mouth": 0.6}})


# ------------------------------------------------------------------------------------ E ---
# Gadgets go in the right hand; for the throws and the Slate actions the shield swings onto his back first
# (shieldback) and comes back at the end. Casts (CONTRACT §6): the prop is in the hand from frame 0, a real
# load, the strike 2-4 frames before the hit with big spacing, a follow-through walking may cut.

def _sling(p, k):
    return pose(p, shieldback=k)


def bomb_throw():
    """Remote bomb (24 @30, strike 6, hit 9): the bomb is already glowing in his right hand (tapped from the hip
    Slate); the shield swings onto his back as he steps back with the right foot, weight back, arm cocked high
    behind his head, sword arm pointing at the target; the hips fire, the arm whips over the shoulder and
    releases overhand above shoulder height on 9 (the bomb leaves hand_item); follow-through onto the front
    foot, the right foot steps through, back into the stance."""
    b = STANCE
    f1 = _sling(pose(b, body=(-0.02, -0.01, -0.06), hips=(4, 2, -2), chest=(-4, 0, -2), footR=(0.02, -0.12, 0.12), toeR=-10,
                     handR=(0.04, -0.27, 1.02), aimR=(1.0, 0.0, 0.0), elbowR=(-0.4, -1, 0.1), wind=(1.0, 0, 0)), 0.55)
    load = _sling(pose(b, body=(-0.06, -0.02, -0.1), hips=(-16, 3, -4), spine=(-4, 0, -2), chest=(-18, -6, -4), neck=(8, 2, 0),
                       head=(14, -2, 2), footR=(-0.2, -0.14, 0.08), fyawR=-30, footL=(-0.08, 0.13, 0.08), fyawL=18, kneeL=(1, 0.2, 0),
                       handR=(-0.14, -0.22, 1.5), aimR=norm((-0.3, 0.0, 1.0)), elbowR=(-0.3, -1, 0.6),
                       handL=(0.26, 0.26, 1.12), aimL=az(20, 10), elbowL=(-0.3, 1, -0.4), wind=(1.5, 0, 0)), 1.0)
    cock = _sling(pose(load, body=(-0.085, -0.03, -0.115), hips=(-22, 2, -5), chest=(-26, -10, -5), head=(20, -4, 2),
                       handR=(-0.24, -0.18, 1.64), aimR=norm((-0.6, 0.0, 0.8)), footL=(-0.06, 0.13, 0.1), toeL=12,
                       handL=(0.32, 0.26, 1.2), aimL=az(16, 18)), 1.0)
    s1 = _sling(pose(cock, body=(-0.04, -0.02, -0.12), hips=(-6, 4, -3), chest=(-22, -8, -4), footL=(-0.04, 0.13, 0.085), toeL=0,
                     handR=(-0.22, -0.2, 1.7), aimR=norm((-0.4, 0.0, 1.0)), handL=(0.24, 0.27, 1.12), wind=(-1.0, 0, 0)), 1.0)
    s2 = _sling(pose(s1, body=(0.0, -0.01, -0.12), hips=(6, 7, 0), chest=(-4, -2, -1), neck=(0, -2, 0), head=(2, -4, 0),
                     handR=(-0.04, -0.21, 1.76), aimR=norm((0.2, 0.0, 1.0)), elbowR=(-0.4, -1, 0.5), handL=(0.12, 0.28, 1.04),
                     aimL=az(30, -10), wind=(-2.0, 0, 0)), 1.0)
    s3 = _sling(pose(s2, body=(0.04, 0.0, -0.12), hips=(12, 9, 2), chest=(8, 6, 2), neck=(-6, -4, 0), head=(-8, -6, 0),
                     handR=(0.2, -0.18, 1.72), aimR=norm((0.9, 0.0, 0.5)), elbowR=(-0.5, -1, 0.2), handL=(0.04, 0.3, 0.98),
                     aimL=az(60, -20), wind=(-3.0, 0, 0)), 1.0)
    rel = _sling(pose(s3, body=(0.08, 0.0, -0.12), hips=(16, 11, 3), spine=(2, 4, 1), chest=(14, 10, 3), neck=(-10, -6, 0), head=(-12, -8, 0),
                      footR=(-0.2, -0.14, 0.12), toeR=-34, handL=(-0.02, 0.32, 0.96), aimL=az(110, -30), wind=(-3.0, 0, 0)), 1.0)
    rel = pose(rel, handR=reach_arm(rel, "R", -6, 30, 0.97), aimR=norm((1.0, 0.0, -0.3)), elbowR=(-0.3, -1, -0.2))
    fol = _sling(pose(rel, body=(0.1, 0.0, -0.14), hips=(20, 16, 3), chest=(20, 16, 2), head=(-14, -6, 0), handR=(0.32, 0.04, 1.18),
                      aimR=norm((0.4, 0.4, -0.8)), elbowR=(-0.3, -1, -0.3), footR=(-0.16, -0.13, 0.16), toeR=-46), 1.0)
    step = _sling(pose(fol, body=(0.08, 0.0, -0.13), chest=(16, 14, 2), handR=(0.2, 0.14, 1.0), footR=(0.02, -0.12, 0.2), toeR=-20), 1.0)
    plant = _sling(pose(step, body=(0.04, 0.0, -0.11), hips=(16, 10, 2), chest=(10, 8, 2), handR=(0.16, 0.08, 1.02), footR=(0.14, -0.1, 0.09),
                        toeR=0, footL=(-0.1, 0.14, 0.08), wind=(0, 0, 0)), 1.0)
    settle = _sling(mix(plant, b, 0.35), 1.0)
    keys = [(0, b, 0), (1, f1), (2, load), (3, mix(load, cock, 0.75)), (4, cock), (5, pose(cock, handR=(-0.25, -0.18, 1.65)), 0), (6, s1),
            (7, s2), (8, s3), (9, rel), (10, fol), (11, step), (12, plant), (14, settle), (16, _sling(mix(plant, b, 0.6), 0.9)),
            (18, _sling(mix(plant, b, 0.8), 0.45)), (20, _sling(mix(plant, b, 0.93), 0.1)), (23, b, 0)]
    return Clip("bomb_throw", 24, 30, keys, hit=9, extra={"strike": 6},
                props=[(0, {"bomb": 1}), (9, {"bomb": 0})], over={0: {"items": 0.85}, 9: {"mouth": 0.7}, 10: {"mouth": 0.4}})


def detonate():
    """Detonate (10 @30, hit 1, instant): the Slate already in his hand, a quick raise and a decisive thumb tap
    on 1 (head nod), a flourish twirl and it is clipped back onto his hip."""
    b = STANCE
    up = pose(b, handR=(0.26, -0.18, 1.24), aimR=(0.0, 1.0, 0.0), elbowR=(-0.3, -1, -0.4), head=(-8, 4, 0), shieldN=norm((0.3, -1, -0.3)))
    tap = pose(up, handR=(0.33, -0.18, 1.36), head=(-6, 12, 0), neck=(-8, 6, 0), chest=(8, 5, 0), body=(0.01, 0.0, -0.06))
    tw1 = pose(tap, handR=(0.26, -0.2, 1.22), rollR=120, aimR=norm((0.0, 1.0, 0.4)), head=(-8, 6, 0))
    tw2 = pose(tap, handR=(0.14, -0.24, 1.08), rollR=240, aimR=norm((0.4, 0.6, 0.2)), head=(-8, 2, 0))
    hip = pose(b, handR=(0.03, -0.22, 0.95), aimR=(1.0, 0.0, 0.0), elbowR=(-0.6, -1, 0.0), rollR=360, shieldN=norm((0.2, -1, -0.4)))
    keys = [(0, mix(b, up, 0.4), 0), (1, tap, 0), (2, tw1), (3, tw2), (4, hip), (6, mix(hip, b, 0.6)), (9, b, 0)]
    return Clip("detonate", 10, 30, keys, hit=1, props=[(0, {"slate": 1, "slate_hip": 0}), (5, {"slate": 0, "slate_hip": 1})],
                over={1: {"mouth": 0.4}})


def boomerang_throw():
    """Boomerang (20 @30, strike 5, hit 8): boomerang in hand from 0, the shield swings to his back; the torso
    coils away with the arm drawn back low at hip height, weight on the back foot; he steps in, hips, chest
    and arm whip round sidearm and it leaves the hand on 8 with the arm extended at chest height (wrist
    flick); the arm wraps across, the back foot steps through, back to the stance."""
    b = STANCE
    f1 = _sling(pose(b, body=(-0.02, -0.01, -0.07), hips=(4, 3, -2), chest=(-10, 2, -2), handR=(-0.02, -0.3, 1.0), aimR=az(-150, 0),
                     elbowR=(-0.4, -1, 0.2), footR=(0.04, -0.12, 0.12), toeR=-8, wind=(1.0, 0, 0)), 0.55)
    coil = _sling(pose(b, body=(-0.07, -0.02, -0.1), hips=(-12, 3, -3), spine=(-4, 1, -1), chest=(-30, 2, -4), neck=(10, -1, 0),
                       head=(18, -3, 2), footR=(-0.12, -0.13, 0.08), fyawR=-24, footL=(-0.06, 0.14, 0.08), fyawL=20,
                       handR=(-0.24, -0.32, 1.02), aimR=az(-165, 4), elbowR=(-0.3, -1, 0.3), handL=(0.24, 0.27, 1.06), aimL=az(24, -6),
                       elbowL=(-0.3, 1, -0.4), wind=(1.5, 0, 0)), 1.0)
    coil2 = _sling(pose(coil, body=(-0.085, -0.02, -0.11), chest=(-36, 2, -5), handR=(-0.29, -0.3, 1.03), aimR=az(-172, 6)), 1.0)
    s1 = _sling(pose(coil2, body=(-0.03, -0.01, -0.12), hips=(0, 6, -2), chest=(-32, 3, -4), footL=(0.06, 0.14, 0.12), toeL=10,
                     handR=(-0.22, -0.36, 1.04), aimR=az(-140, 4), wind=(-1.0, 0, 0)), 1.0)
    s2 = _sling(pose(s1, body=(0.03, 0.0, -0.12), hips=(10, 9, 0), chest=(-12, 5, -2), neck=(2, -3, 0), head=(4, -4, 0),
                     footL=(0.12, 0.14, 0.085), toeL=0, handR=(0.06, -0.4, 1.06), aimR=az(-80, 4), handL=(0.16, 0.3, 1.0), wind=(-2.0, 0, 0)), 1.0)
    s3 = _sling(pose(s2, body=(0.06, 0.0, -0.12), hips=(16, 10, 2), chest=(8, 7, 1), neck=(-6, -4, 0), head=(-8, -6, 0),
                     handR=(0.34, -0.28, 1.1), aimR=az(-20, 4), handL=(0.06, 0.32, 0.98), aimL=az(60, -15), wind=(-3.0, 0, 0)), 1.0)
    rel = _sling(pose(s3, body=(0.08, 0.0, -0.12), hips=(20, 11, 3), chest=(20, 9, 2), neck=(-12, -5, 0), head=(-14, -7, 0),
                      footR=(-0.12, -0.13, 0.12), toeR=-30, handL=(-0.04, 0.33, 0.97), aimL=az(120, -26)), 1.0)
    rel = pose(rel, handR=reach_arm(rel, "R", -6, 2, 0.97), aimR=az(28, 0), elbowR=(-0.3, -1, -0.2))
    flick = _sling(pose(rel, chest=(30, 9, 2), handR=(0.34, 0.06, 1.1), aimR=az(80, -5), elbowR=(-0.3, -1, -0.3)), 1.0)
    wrap = _sling(pose(flick, body=(0.08, 0.0, -0.13), chest=(34, 10, 2), handR=(0.2, 0.2, 1.02), aimR=az(110, -10),
                       footR=(0.0, -0.12, 0.18), toeR=-16, wind=(0, 0, 0)), 1.0)
    plant = _sling(pose(wrap, body=(0.04, 0.0, -0.11), hips=(18, 9, 2), chest=(20, 7, 2), handR=(0.18, 0.1, 1.02), footR=(0.14, -0.1, 0.09),
                        toeR=0, footL=(-0.1, 0.14, 0.08)), 1.0)
    keys = [(0, b, 0), (1, f1), (2, coil), (3, mix(coil, coil2, 0.8)), (4, coil2, 0), (5, s1), (6, s2), (7, s3), (8, rel), (9, flick),
            (10, wrap), (11, plant), (13, _sling(mix(plant, b, 0.35), 1.0)), (15, _sling(mix(plant, b, 0.65), 0.75)),
            (17, _sling(mix(plant, b, 0.9), 0.2)), (19, b, 0)]
    return Clip("boomerang_throw", 20, 30, keys, hit=8, extra={"strike": 5}, props=[(0, {"boomerang": 1}), (8, {"boomerang": 0})],
                over={8: {"mouth": 0.6}, 9: {"mouth": 0.3}})


def _catch_arm(p, f):
    """The right arm of the boomerang catch at frame f (0..11): reach forward and up, palm open (0-3), catch on 4
    (fully extended), absorb (5-6), twirl (7-8), tuck at the belt (9-10). Returns the pose."""
    if f == 0:
        return p
    if f <= 4:
        k = (0.6, 0.85, 0.95, 0.98)[f - 1]
        el = (14, 26, 32, 33)[f - 1]
        return pose(p, handR=reach_arm(p, "R", -8, el, k), aimR=norm((0.1, 0.2, 1.0)), elbowR=(-0.2, -1, -0.5), rollR=0,
                    shieldN=norm((0.2, -0.8, -0.6)), head=add(p["head"], (0, -10, 0)))
    if f <= 6:
        k, el = ((0.8, 30), (0.62, 24))[f - 5]
        return pose(p, handR=reach_arm(p, "R", -14, el, k), aimR=norm((0.2, 0.2, 1.0)), elbowR=(-0.4, -1, -0.4),
                    shieldN=norm((0.3, -0.9, -0.3)), head=add(p["head"], (0, -6, 0)))
    if f <= 8:
        return pose(p, handR=reach_arm(p, "R", -20, 12, 0.6), aimR=norm((0.4, 0.2, 1.0)), rollR=(120, 240)[f - 7], elbowR=(-0.4, -1, -0.3),
                    shieldN=norm((0.4, -0.9, -0.1)))
    if f <= 10:
        return pose(p, handR=((0.06, -0.24, 0.98) if f == 9 else (0.1, -0.2, 1.0)), aimR=(1.0, 0.0, 0.0), elbowR=(-0.6, -1, 0.0),
                    rollR=360 if f == 9 else 0, shieldN=norm((0.6, -0.8, 0.0)))
    return p


def boomerang_catch():
    """Boomerang catch (12 @30, hit 4): the engine starts it so 4 lands when the boomerang arrives. 0-3 the right
    arm reaches forward and up, palm open, eyes on it; 4 catch (it appears in hand_item, arm extended); 5-6
    absorb (elbow folds, shoulder and hips dip); 7-8 a twirl; tucked at the belt from 10."""
    b = STANCE
    lean = [pose(b), pose(b, body=(-0.01, 0.0, -0.05), chest=(4, -4, 0)), pose(b, body=(-0.015, 0.0, -0.045), chest=(4, -7, 0)),
            pose(b, body=(-0.02, 0.0, -0.045), chest=(4, -8, 0)), pose(b, body=(-0.02, 0.0, -0.05), chest=(4, -6, 0)),
            pose(b, body=(-0.03, 0.0, -0.085), chest=(6, 2, 0)), pose(b, body=(-0.035, 0.0, -0.1), hips=(14, 6, 0), chest=(6, 5, 0)),
            pose(b, body=(-0.025, 0.0, -0.08), chest=(6, 3, 0)), pose(b, body=(-0.02, 0.0, -0.065)), pose(b, body=(-0.015, 0.0, -0.055)),
            pose(b, body=(-0.012, 0.0, -0.05)), b]
    keys = [(f, _catch_arm(lean[f], f)) for f in range(12)]
    keys[0] = (0, b, 0)
    keys[-1] = (11, b, 0)
    return Clip("boomerang_catch", 12, 30, keys, hit=4, extra={"move_variant": "boomerang_catch_run"},
                props=[(4, {"boomerang": 1}), (10, {"boomerang": 0})], over={4: {"mouth": 0.4}})


def run_at(t):
    """Run pose at fractional run frame t (the run cycle sampled between its frames)."""
    i = math.floor(t)
    u = t - i
    a = run_pose(i % 12)
    return a if u < 1e-6 else mix(a, run_pose((i + 1) % 12), u)


def boomerang_catch_run():
    """The catch over running legs (12 @30, hit 4): the legs keep a run stride at the run's speed (run frames
    4.7 -> 12, ending on run frame 0), the left arm pumps, the right arm reaches out front for the catch on 4,
    absorbs, twirls and tucks it away while he runs on."""
    keys = []
    for f in range(12):
        p = run_at(4.6667 + f * 20 / 30)
        p = _catch_arm(pose(p, head=add(p["head"], (0, -4, 0))), f) if 0 < f < 11 else p
        keys.append((f, p))
    return Clip("boomerang_catch_run", 12, 30, keys, hit=4, extra={"while_moving": True},
                props=[(4, {"boomerang": 1}), (10, {"boomerang": 0})], over={4: {"mouth": 0.4}})


HOOK_AIM = pose(STANCE, body=(-0.01, 0.0, -0.12), hips=(18, 6, 0), chest=(14, 4, 0), neck=(-12, 0, 0), head=(-16, -4, 0),
                footR=(0.2, -0.12, 0.08), fyawR=-10, footL=(-0.22, 0.17, 0.08), fyawL=34, kneeR=(1, -0.2, 0), kneeL=(1, 0.4, 0),
                aimR=(0.0, 0.0, 1.0), elbowR=(-0.3, -1, -0.4), aimL=az(-10, -60), elbowL=(-0.2, 1, -0.5), shieldback=1.0, pivot=(0, 0, 0.9))


def _hook(p, k=0.96, el=2.0, a=-4.0):
    """Hookshot arm aimed forward (k = extension, el = elevation), the sword fist braced under the forearm."""
    p = pose(p, handR=reach_arm(p, "R", a, el, k))
    S = A.shoulder_joint(p, "R")
    G = Vector(p["handR"]) + A.hand_carry(p)
    sup = S.lerp(G, 0.5) + Vector((0.0, 0.04, -0.06))
    return pose(p, handL=at_grip(p, sup))


def hookshot_fire():
    """Hookshot (18 @30, strike 4, hit 7): hookshot on the fist from 0, the shield swings to his back; he braces
    wide and raises it, the sword fist under the forearm, aims with the arm drawn in; the arm punches out and
    it fires on 7 (the chain runs from item_tip); strong recoil (the arm kicks up, the chest rocks back, the
    back foot slides), he re-aims and holds, then lowers it."""
    b = STANCE
    up = _sling(pose(mix(b, HOOK_AIM, 0.45), shieldback=0.55, handR=(0.26, -0.15, 1.16), aimR=(0.0, 0.0, 1.0)), 0.55)
    aim = _hook(HOOK_AIM, 0.72, 4)
    aim2 = _hook(pose(HOOK_AIM, body=(-0.025, 0.0, -0.125), chest=(12, 3, 0)), 0.7, 5)
    s1 = _hook(pose(HOOK_AIM, body=(0.0, 0.0, -0.125), chest=(16, 5, 0)), 0.8, 3)
    s2 = _hook(pose(HOOK_AIM, body=(0.03, 0.0, -0.13), chest=(18, 6, 0)), 0.9, 2)
    fire = _hook(pose(HOOK_AIM, body=(0.05, 0.0, -0.13), chest=(18, 7, 0), head=(-18, -5, 0)), 0.98, 2)
    kick = _hook(pose(HOOK_AIM, body=(-0.02, 0.0, -0.11), chest=(14, -8, 0), head=(-14, -10, 2), footL=(-0.27, 0.17, 0.08)), 0.9, 26)
    kick2 = _hook(pose(HOOK_AIM, body=(-0.035, 0.0, -0.105), chest=(14, -10, 0), head=(-14, -10, 2), footL=(-0.29, 0.17, 0.08)), 0.88, 32)
    hold = _hook(pose(HOOK_AIM, footL=(-0.28, 0.17, 0.08)), 0.96, 4)
    low = _sling(pose(mix(hold, b, 0.45), handR=(0.24, -0.16, 1.06), aimR=(0.0, 0.0, 1.0)), 0.7)
    keys = [(0, b, 0), (1, up), (2, aim), (3, aim2, 0), (4, s1), (5, s2), (6, pose(fire, handR=s2["handR"]), 0.6), (7, fire, 0),
            (8, kick), (9, kick2, 0.5), (11, mix(kick2, hold, 0.7)), (12, hold), (13, hold, 0), (15, low), (16, _sling(mix(low, b, 0.6), 0.3)),
            (17, b, 0)]
    return Clip("hookshot_fire", 18, 30, keys, hit=7, extra={"strike": 4},
                props=[(0, {"hookshot": 1, "hookclaw": 1}), (7, {"hookclaw": 0}), (16, {"hookshot": 0, "hookclaw": 0})],
                over={7: {"mouth": 0.6}, 8: {"blink": 1.0}})


def hookshot_zip():
    """Hookshot zip (18 @30, hit 1, land 13): yanked forward off his feet, flying arm-first with the legs trailing
    and the cloth streaming (the engine moves him between 1 and 13), swings his legs under, touch-down crouch
    on 13, rises; the shield comes back to his arm."""
    a = _hook(HOOK_AIM, 0.96, 4)
    yank = _hook(pose(HOOK_AIM, body=(0.05, 0.0, -0.08), hips=(18, 30, 0), spine=(0, 8, 0), chest=(14, 8, 0), head=(-14, -20, 0),
                      footR=(0.12, -0.1, 0.12), toeR=-34, footL=(-0.22, 0.15, 0.2), toeL=-56, wind=(-6, 0, 0)), 0.98, 4)
    fly = pose(HOOK_AIM, rot=(0, 62, 0), body=(0.0, 0.0, -0.02), hips=(14, 0, 0), spine=(0, 0, 0), chest=(10, 0, 0), neck=(-10, -30, 0),
               head=(-10, -32, 0), footR=(-0.28, -0.1, 0.36), toeR=-60, footL=(-0.36, 0.1, 0.22), toeL=-70, kneeR=(-0.2, 0, -1),
               kneeL=(-0.2, 0, -1), handL=(-0.24, 0.3, 1.02), aimL=az(172, -58), elbowL=(-0.4, 1, 0.2), wind=(-12, 0, 0))
    fly = pose(fly, handR=reach_arm(fly, "R", -2, 2, 0.98))
    fly2 = pose(fly, rot=(0, 66, 0), footR=(-0.3, -0.1, 0.32), footL=(-0.33, 0.12, 0.26), handL=(-0.26, 0.31, 1.0))
    brake = pose(HOOK_AIM, rot=(0, 24, 0), hips=(10, -4, 0), chest=(8, -6, 0), head=(-10, 6, 0), footR=(0.24, -0.12, 0.2), toeR=10,
                 footL=(0.08, 0.16, 0.14), toeL=0, handL=(0.0, 0.36, 1.1), aimL=az(120, 0), wind=(-7, 0, 0))
    brake = pose(brake, handR=reach_arm(brake, "R", -2, 6, 0.95))
    land = pose(STANCE, body=(0.0, 0.0, -0.27), hips=(12, 22, 0), chest=(6, 10, 0), head=(-10, -14, 0), footR=(0.18, -0.14, 0.08),
                footL=(-0.16, 0.18, 0.08), fyawL=30, kneeR=(1, -0.4, 0.2), kneeL=(1, 0.5, 0), aimR=(0.0, 0.0, 1.0),
                elbowR=(-0.3, -1, -0.4), handL=(0.06, 0.36, 0.96), aimL=az(140, -10), shieldback=1.0, pivot=(0, 0, 0.9), wind=(-2, 0, 0))
    land = pose(land, handR=reach_arm(land, "R", -4, -2, 0.8))
    rise = _sling(mix(land, STANCE, 0.5), 0.6)
    keys = [(0, a, 0), (1, yank, 0), (2, fly, 0.5), (5, fly2), (8, fly), (10, pose(fly2, rot=(0, 56, 0))), (11, brake, 0.6), (12, pose(brake, rot=(0, 14, 0), footR=(0.22, -0.13, 0.13))),
            (13, land, 0), (14, pose(land, body=(0.0, 0.0, -0.25))), (15, rise), (17, STANCE, 0)]
    return Clip("hookshot_zip", 18, 30, keys, hit=1, land=13, ground=[(2, "none"), (13, "ground")],
                props=[(0, {"hookshot": 1}), (15, {"hookshot": 0})], over={1: {"mouth": 0.7}, 13: {"mouth": 0.4}})


def _slate_up(p, a, el, k, roll=0.0):
    """The Slate in the right hand, arm toward (a, el) at k, held landscape with its glyph toward the target."""
    return pose(p, handR=reach_arm(p, "R", a, el, k), aimR=(0.0, 1.0, 0.0), rollR=roll, elbowR=(-0.3, -1, -0.4))


def cryonis():
    """Cryonis (22 @30, strike 5, hit 9): Slate in hand from 0, the shield swings to his back; he raises the Slate
    high toward the spot and leans back (charging), then thrusts it down-forward in a big arc and the rune
    pulses on 9 (the ray comes from item_tip); a small recoil, hold, the Slate back to the hip, shield back."""
    b = STANCE
    f1 = _sling(_slate_up(pose(b, body=(-0.01, 0.0, -0.05), chest=(2, 0, 0), head=(-8, 4, 0)), -8, 10, 0.6), 0.55)
    rise = _sling(_slate_up(pose(b, body=(-0.04, 0.0, -0.07), hips=(12, 0, 0), chest=(4, -8, 0), neck=(-4, -6, 0), head=(-10, -6, 0),
                                 footR=(0.15, -0.1, 0.09)), -6, 42, 0.86), 1.0)
    charge = _sling(_slate_up(pose(rise, body=(-0.06, 0.0, -0.08), chest=(4, -12, 0), head=(-12, -8, 0), footR=(0.16, -0.1, 0.1), toeR=8),
                              -6, 48, 0.9), 1.0)
    s1 = _sling(_slate_up(pose(charge, body=(-0.03, 0.0, -0.09), chest=(6, -6, 0), toeR=4), -6, 34, 0.92), 1.0)
    s2 = _sling(_slate_up(pose(charge, body=(0.0, 0.0, -0.1), hips=(14, 6, 0), chest=(8, 4, 0), head=(-10, 2, 0), footR=(0.2, -0.1, 0.09),
                               toeR=0), -6, 12, 0.94), 1.0)
    s3 = _sling(_slate_up(pose(s2, body=(0.04, 0.0, -0.11), hips=(16, 12, 0), chest=(10, 10, 0), head=(-10, 8, 0), footR=(0.24, -0.11, 0.085)),
                          -6, -8, 0.95), 1.0)
    s4 = _sling(_slate_up(pose(s3, body=(0.06, 0.0, -0.12), hips=(18, 15, 0), chest=(12, 13, 0), head=(-10, 12, 0)), -6, -20, 0.96), 1.0)
    pulse = _sling(_slate_up(pose(s4, body=(0.08, 0.0, -0.13), hips=(20, 17, 0), chest=(12, 14, 0), head=(-12, 16, 0), neck=(-8, 6, 0),
                                  footR=(0.26, -0.11, 0.08), footL=(-0.12, 0.15, 0.1), toeL=-16, wind=(0.5, 0, 1.5)), -6, -26, 0.97), 1.0)
    recoil = _sling(_slate_up(pose(pulse, body=(0.06, 0.0, -0.12), chest=(12, 11, 0)), -6, -18, 0.9, 6), 1.0)
    hold = _sling(_slate_up(pose(pulse, body=(0.06, 0.0, -0.12), wind=(0, 0, 0)), -6, -22, 0.93), 1.0)
    back = _sling(pose(mix(hold, b, 0.5), handR=(0.1, -0.24, 1.0), aimR=(1.0, 0.0, 0.0), elbowR=(-0.6, -1, 0.0)), 1.0)
    hip = _sling(pose(b, handR=(0.03, -0.22, 0.94), aimR=(1.0, 0.0, 0.0), elbowR=(-0.6, -1, 0.0), footR=(0.16, -0.1, 0.09)), 0.9)
    keys = [(0, b, 0), (1, f1), (2, rise), (3, mix(rise, charge, 0.8)), (4, charge, 0), (5, s1), (6, s2), (7, s3), (8, s4), (9, pulse, 0),
            (10, recoil, 0.5), (12, hold), (14, back), (16, hip), (18, _sling(mix(hip, b, 0.6), 0.45)), (21, b, 0)]
    return Clip("cryonis", 22, 30, keys, hit=9, extra={"strike": 5}, props=[(0, {"slate": 1, "slate_hip": 0}), (16, {"slate": 0, "slate_hip": 1})],
                over={9: {"mouth": 0.6}})


def stasis():
    """Stasis (20 @30, strike 5, hit 8): Slate in hand from 0, the shield swings to his back; the Slate comes up
    to eye level like a camera, framing the target (head tilting along); the arm pushes it out at the target
    and it locks on with a wrist snap on 8 (the ray comes from item_tip), small recoil, hold, lower, hip."""
    b = STANCE
    f1 = _sling(_slate_up(pose(b, body=(-0.01, 0.0, -0.05), head=(-8, 2, 0)), -6, 10, 0.55), 0.55)
    frame = _sling(_slate_up(pose(b, body=(-0.03, 0.0, -0.07), hips=(18, 4, 0), chest=(12, 2, 0), neck=(-10, 0, 0), head=(-14, 2, -4),
                                  footR=(0.16, -0.1, 0.09)), -4, 20, 0.58), 1.0)
    frame2 = _sling(_slate_up(pose(frame, head=(-14, 3, 4), chest=(13, 3, 0)), -4, 21, 0.56, -4), 1.0)
    s1 = _sling(_slate_up(pose(frame, body=(-0.01, 0.0, -0.08), chest=(14, 4, 0)), -4, 18, 0.7), 1.0)
    s2 = _sling(_slate_up(pose(frame, body=(0.02, 0.0, -0.09), chest=(16, 6, 0), head=(-14, 4, 0), footR=(0.2, -0.1, 0.09)), -4, 15, 0.84), 1.0)
    s3 = _sling(_slate_up(pose(s2, body=(0.04, 0.0, -0.1), chest=(17, 7, 0)), -4, 13, 0.93), 1.0)
    snap = _sling(_slate_up(pose(s3, body=(0.05, 0.0, -0.1), chest=(18, 8, 0), head=(-14, 6, -2)), -4, 12, 0.98, 14), 1.0)
    recoil = _sling(_slate_up(pose(snap, body=(0.02, 0.0, -0.095), chest=(16, 4, 0)), -4, 18, 0.9, 4), 1.0)
    hold = _sling(_slate_up(pose(snap, body=(0.03, 0.0, -0.095)), -4, 14, 0.94), 1.0)
    back = _sling(pose(mix(hold, b, 0.5), handR=(0.1, -0.24, 1.0), aimR=(1.0, 0.0, 0.0), elbowR=(-0.6, -1, 0.0)), 1.0)
    hip = _sling(pose(b, handR=(0.03, -0.22, 0.94), aimR=(1.0, 0.0, 0.0), elbowR=(-0.6, -1, 0.0)), 0.9)
    keys = [(0, b, 0), (1, f1), (2, frame), (3, frame2), (4, frame, 0), (5, s1), (6, s2), (7, s3), (8, snap, 0), (9, recoil, 0.5), (11, hold),
            (13, back), (15, hip), (17, _sling(mix(hip, b, 0.6), 0.4)), (19, b, 0)]
    return Clip("stasis", 20, 30, keys, hit=8, extra={"strike": 5}, props=[(0, {"slate": 1, "slate_hip": 0}), (15, {"slate": 0, "slate_hip": 1})],
                over={8: {"blink": 0.5}})


def fairy():
    """Fairy bottle (18 @30, hit 1; the heal is instant and moving cuts it): the shield is already slung on his back
    and the bottle up in his hand on 0 (readable in every row), uncorked on 1, raised high on 2-3 (the engine
    draws the fairy spiraling around him), a relieved stretch with the eyes closed, he relaxes, puts it away
    and the shield comes back to his arm."""
    b = STANCE
    hold = pose(b, handR=(0.26, -0.06, 1.3), aimR=(0.0, 0.0, 1.0), elbowR=(-0.3, -1, -0.5), head=(-8, -2, 0), shieldN=norm((0.3, -1, -0.3)))
    pop = pose(hold, aimR=norm((0.25, 0.0, 1.0)), handR=(0.31, -0.04, 1.44), head=(-8, -12, 0), chest=(4, -2, 0))
    high = pose(pop, handR=(0.24, -0.06, 1.62), aimR=norm((0.4, 0.0, 1.0)), head=(-8, -22, 0), neck=(-6, -8, 0), chest=(4, -6, 0))
    stretch = pose(high, body=(0.0, 0.0, -0.02), spine=(0, -6, 0), chest=(4, -10, 0), neck=(-6, -10, 0), head=(-6, -18, 0),
                   handR=(0.04, -0.26, 1.74), aimR=norm((-0.3, -0.2, 1.0)), elbowR=(0.0, -1, 0.4), handL=(0.0, 0.32, 1.66),
                   aimL=az(160, 40), elbowL=(0.0, 1, 0.4), shL=(10, 0), shR=(10, 0), footR=(0.12, -0.1, 0.08))
    relax = pose(b, body=(-0.01, 0.0, -0.07), chest=(6, 8, 2), head=(-10, 8, 2), shL=(-4, 0), shR=(-4, 0), handR=(0.1, -0.2, 0.98),
                 aimR=(1.0, 0.0, 0.0))
    keys = [(0, _sling(hold, 1.0), 0), (1, _sling(pop, 1.0), 0), (2, _sling(mix(pop, high, 0.7), 1.0)), (3, _sling(high, 1.0)),
            (5, _sling(mix(high, stretch, 0.7), 1.0)), (7, _sling(stretch, 1.0), 0.5), (9, _sling(stretch, 1.0), 0.4), (11, _sling(relax, 1.0)),
            (13, _sling(relax, 0.8), 0.5), (15, _sling(mix(relax, b, 0.6), 0.3)), (17, b, 0)]
    return Clip("fairy", 18, 30, keys, hit=1, props=[(0, {"bottle": 1, "cork": 1}), (1, {"cork": 0}), (13, {"bottle": 0})],
                over={1: {"mouth": 0.7}, 6: {"blink": 1.0}, 7: {"blink": 1.0}, 8: {"blink": 1.0}, 9: {"blink": 1.0}, 11: {"mouth": 0.3}})


def bomb_launch():
    """Shield Jump (24 @30, hit 2, land 17): braced low with the shield under him, blasted upward (hit 2), a
    tucked forward flip, untucks and reaches for the ground, a three-point landing on 17 (both feet and the
    shield hand down), back up. In place: the engine adds the arc. Also the hookshot + bomb vault."""
    b = STANCE
    brace = pose(b, body=(0.0, 0.0, -0.17), hips=(10, 16, 0), chest=(4, 10, 0), head=(-8, -10, 0), handR=(0.16, -0.22, 0.9),
                 aimR=norm((0.4, -0.2, 1.0)), shieldN=norm((0.3, -0.5, -1.0)), shieldU=(1, 0, 0), handL=(0.06, 0.3, 0.96), aimL=az(120, -20),
                 pivot=(0, 0, 0.78))
    crouch = pose(brace, body=(0.0, 0.0, -0.24), hips=(8, 22, 0))
    blast = pose(b, body=(0.0, 0.0, 0.02), hips=(4, -4, 0), spine=(0, -6, 0), chest=(0, -10, 0), neck=(-4, -10, 0), head=(-6, -16, 0),
                 footR=(0.02, -0.08, 0.14), toeR=-42, footL=(-0.06, 0.08, 0.13), toeL=-46, handR=(0.04, -0.38, 1.42), aimR=norm((0.2, -0.5, 1.0)),
                 elbowR=(-0.2, -1, 0.2), shieldN=norm((0.0, -0.6, -1.0)), shieldU=(1, 0, 0), handL=(0.04, 0.4, 1.46), aimL=az(100, 40),
                 elbowL=(-0.2, 1, 0.2), pivot=(0, 0, 0.78), wind=(0, 0, -8))
    tuck = pose(b, body=(0.0, 0.0, -0.05), hips=(6, 30, 0), spine=(0, 14, 0), chest=(0, 14, 0), neck=(-4, 10, 0), head=(-6, 10, 0),
                footR=(0.14, -0.1, 0.5), toeR=-30, footL=(0.1, 0.12, 0.5), toeL=-30, kneeR=(1, -0.1, 0.5), kneeL=(1, 0.1, 0.5),
                handR=(0.24, -0.16, 0.98), aimR=norm((0.3, 0.3, 1.0)), shieldN=norm((1.0, -0.5, 0.0)), handL=(0.24, 0.18, 0.96),
                aimL=az(150, 30), pivot=(0, 0, 0.78), wind=(0, 0, -2))
    flip = [(f, pose(tuck, rot=(0, a, 0))) for f, a in ((4, 30), (5, 72), (6, 118), (7, 165), (8, 212), (9, 258), (10, 302), (11, 338))]
    untuck = pose(b, body=(0.0, 0.0, -0.04), hips=(6, 10, 0), chest=(0, 4, 0), head=(-8, -6, 0), footR=(0.16, -0.14, 0.2), toeR=-10,
                  footL=(-0.12, 0.2, 0.16), toeL=-20, handR=(0.2, -0.36, 1.2), shieldN=norm((0.6, -0.8, 0.0)), handL=(0.04, 0.42, 1.2),
                  aimL=az(120, 10), rot=(0, 360, 0), pivot=(0, 0, 0.78), wind=(0, 0, 3))
    reach = pose(untuck, footR=(0.18, -0.15, 0.13), footL=(-0.16, 0.2, 0.11), body=(0.0, 0.0, -0.08), hips=(8, 14, 0))
    land = pose(b, body=(0.04, 0.0, -0.44), hips=(10, 34, 0), spine=(0, 16, 0), chest=(4, 16, 0), neck=(-6, -24, 0), head=(-8, -22, 0),
                footL=(0.2, 0.18, 0.08), fyawL=10, kneeL=(1, 0.4, 0.2), footR=(-0.2, -0.14, 0.1), toeR=-60, fyawR=-10, kneeR=(1, -0.3, -0.6),
                aimR=norm((0.5, 0.2, 0.8)), elbowR=(-0.2, -1, 0.2), shieldN=norm((0.4, -0.9, 0.2)),
                handL=(-0.06, 0.48, 1.0), aimL=az(150, 8), elbowL=(-0.2, 1, -0.2), rot=(0, 360, 0), pivot=(0, 0, 0.78), wind=(0, 0, 2))
    land = pose(land, handR=reach_arm(land, "R", -10, -78, 0.96))
    shake = pose(land, body=(0.04, 0.0, -0.45))
    rise = pose(mix(land, b, 0.45), rot=(0, 360, 0))
    keys = [(0, brace, 0), (1, crouch, 0.5), (2, blast, 0.5), (3, pose(blast, body=(0.0, 0.0, 0.0), hips=(4, 8, 0)))] + flip + \
        [(12, pose(untuck, rot=(0, 352, 0))), (14, untuck), (15, reach, 0.6), (16, pose(reach, footR=(0.19, -0.15, 0.095), footL=(-0.17, 0.2, 0.09))),
         (17, land, 0), (18, shake, 0), (19, land, 0), (21, rise), (23, pose(b, rot=(0, 360, 0), pivot=(0, 0, 0.78)), 0)]
    return Clip("bomb_launch", 24, 30, keys, hit=2, land=17, ground=[(3, "none"), (17, "ground")], over={2: {"mouth": 0.8}, 17: {"mouth": 0.5}})


# ------------------------------------------------------------------------------------ R ---

def enter_bow():
    """Bow of Light (12 @30): he slides the sword over his shoulder onto his back (the shield follows), the bow
    materializes in his right hand as the arm comes up, the arrow is nocked and drawn to full on 11."""
    b = STANCE
    lift = pose(b, handL=(0.1, -0.02, 1.4), aimL=az(-140, 55), elbowL=(0.2, 1, 0.3), swordback=0.25, shieldback=0.35, chest=(2, 2, 0))
    over = pose(b, handL=(0.02, -0.11, 1.52), aimL=az(-150, 62), elbowL=(0.2, 1, 0.6), swordback=0.85, shieldback=0.8, head=(-6, -4, 0))
    let_go = pose(mix(b, DRAW, 0.25), handL=(0.06, 0.1, 1.3), aimL=(1.0, 0.0, 0.0), swordback=1.0, shieldback=1.0, nockw=1.0)
    bow_in = pose(mix(b, DRAW, 0.55), handR=(0.44, -0.07, 1.28), items=0.25, handL=(0.18, 0.02, 1.32), swordback=1.0, shieldback=1.0, nockw=1.0)
    grow = pose(mix(b, DRAW, 0.8), handR=(0.52, -0.06, 1.34), items=0.7, handL=(0.33, -0.04, 1.33), swordback=1.0, shieldback=1.0, nockw=1.0)
    nock = pose(DRAW, handL=(0.31, -0.04, 1.36), items=1.0, arrows=0.4)
    keys = [(0, b, 0), (1, lift), (2, over), (3, let_go), (4, bow_in), (5, grow), (6, pose(DRAW, handL=(0.33, -0.04, 1.35), items=0.95, arrows=0.0)),
            (7, nock), (8, pose(DRAW, handL=(0.25, -0.04, 1.38), arrows=0.85)), (9, pose(DRAW, handL=(0.17, -0.04, 1.4))),
            (10, pose(DRAW, handL=(0.09, -0.04, 1.42))), (11, DRAW, 0)]
    return Clip("enter@bow", 12, 30, keys, props=[(4, {"bow": 1}), (7, {"arrow": 1})])


def idle_bow():
    """Full draw (12 @12): the string's tension shakes the arms a little; slow breath."""
    jit = [(0.0, 0.0), (0.5, -0.3), (-0.4, 0.6), (0.3, -0.7), (-0.6, 0.2), (0.7, 0.4), (-0.2, -0.5), (0.4, 0.7), (-0.7, -0.2), (0.3, -0.4),
           (-0.3, 0.5), (0.6, -0.1)]

    def at(f):
        jx, jy = jit[f]
        br = math.sin(2 * math.pi * f / 12)
        return pose(DRAW, handL=add(DRAW["handL"], (0.003 * jx, 0.0, 0.003 * jy)), handR=add(DRAW["handR"], (0.0, 0.003 * jy, 0.003 * jx)),
                    body=add(DRAW["body"], (0.0, 0.0, 0.006 * br)), chest=add(DRAW["chest"], (0.0, -1.6 * br, 0.0)),
                    shL=(1.5 + 1.5 * br, 0), shR=(1.5 + 1.5 * br, 0))
    return Clip("idle@bow", 12, 12, every(12, at), loop=True, props=[(0, {"bow": 1, "arrow": 1})])


BOW_WALK_D = 0.12418    # 12 frames @20 fps: 204 units/s


def run_bow():
    """Stepping forward at full draw (12 @20): the legs walk, the hips absorb the bob, the upper body holds the draw."""
    def foot(f, phase):
        k = (f + phase) % 12
        if k <= 6:
            return 0.37 - BOW_WALK_D * k, (0.087 if k == 0 else (0.1 if k == 6 else 0.08)), (10 if k == 0 else (-22 if k == 6 else 0))
        sw = [(-0.29, 0.15, -36), (-0.1, 0.2, -16), (0.08, 0.21, 0), (0.25, 0.17, 8), (0.35, 0.115, 12)]
        return sw[k - 7]

    def at(f):
        lx, lz, lt = foot(f, 0)
        rx, rz, rt = foot(f, 6)
        s = math.sin(2 * math.pi * f / 12)
        c2 = math.cos(4 * math.pi * f / 12)
        return pose(DRAW, body=(0.0, 0.015 * s, -0.09 - 0.02 * c2), hips=(12, 4, -2 * s), spine=(20, 0, 0), chest=(34, -2, 3), footL=(lx, 0.12, lz),
                    toeL=lt, footR=(rx, -0.1, rz), toeR=rt, fyawL=20, fyawR=0, kneeL=(1, 0.3, 0), kneeR=(1, -0.1, 0), wind=(-1.8, 0, 0))
    return Clip("run@bow", 12, 20, every(12, at), loop=True, stride=BOW_WALK_D * 12, props=[(0, {"bow": 1, "arrow": 1})])


def _bow_out(rel, pre):
    """After a release: the bow dissolves and he draws the sword back from his back (frame list from `pre`)."""
    fade = pose(mix(rel, STANCE, 0.3), items=0.55, nockw=1.0, swordback=1.0, shieldback=1.0)
    reach = pose(mix(rel, STANCE, 0.55), items=0.15, handL=(0.02, -0.11, 1.52), aimL=az(-150, 62), elbowL=(0.2, 1, 0.6), swordback=1.0,
                 shieldback=0.8, nockw=1.0)
    draw_out = pose(STANCE, handL=(0.22, 0.12, 1.34), aimL=az(40, 30), elbowL=(-0.2, 1, -0.2), swordback=0.45, shieldback=0.45, items=0.0)
    return fade, reach, draw_out


def bow_fire():
    """Loose (16 @30, hit 1): the Light Arrow leaves `bow` on 1; strong recoil (the string hand flies back past his
    ear, the bow arm kicks up, the chest rocks back), hold the follow-through, the bow dissolves on 6-10 and he
    draws the sword back out over his shoulder into the stance."""
    rel = pose(DRAW, handL=(-0.14, 0.05, 1.47), aimL=az(172, 12), nockw=1.0, handR=(0.53, -0.05, 1.42), chest=(26, -5, 3), head=(-42, -8, 6),
               wind=(-3, 0, 0))
    kick = pose(rel, handL=(-0.2, 0.09, 1.46), handR=(0.5, -0.05, 1.47), chest=(24, -7, 3), body=(-0.02, 0.0, -0.045), wind=(0, 0, 0))
    fade, reach, draw_out = _bow_out(kick, 0)
    keys = [(0, DRAW, 0), (1, rel, 0), (2, kick, 0.5), (4, pose(kick, handR=(0.5, -0.05, 1.45)), 0.4), (6, fade), (8, reach), (10, draw_out),
            (12, pose(draw_out, swordback=0.0, shieldback=0.0, handL=(0.24, 0.2, 1.08), aimL=az(40, -5))), (15, STANCE, 0)]
    return Clip("bow_fire", 16, 30, keys, hit=1, props=[(0, {"bow": 1, "arrow": 1}), (1, {"arrow": 0}), (10, {"bow": 0})],
                over={1: {"mouth": 0.6}})


def exit_bow():
    """Cancelled (10 @30): lowers the bow, it dissolves, sword and shield come back."""
    low = pose(DRAW, handL=(0.24, -0.04, 1.36), nockw=0.5, arrows=0.4, handR=(0.48, -0.08, 1.24))
    down = pose(mix(DRAW, STANCE, 0.35), nockw=1.0, items=0.6, swordback=1.0, shieldback=1.0, handR=(0.4, -0.12, 1.12))
    reach = pose(mix(DRAW, STANCE, 0.6), items=0.2, handL=(0.02, -0.11, 1.52), aimL=az(-150, 62), elbowL=(0.2, 1, 0.6), swordback=1.0,
                 shieldback=0.7, nockw=1.0)
    draw_out = pose(STANCE, handL=(0.22, 0.12, 1.3), aimL=az(40, 26), swordback=0.4, shieldback=0.3, items=0.0)
    keys = [(0, DRAW, 0), (1, low), (3, down), (4, reach), (6, draw_out), (7, pose(STANCE, handL=(0.2, 0.22, 1.0), aimL=az(40, -10))), (9, STANCE, 0)]
    return Clip("exit@bow", 10, 30, keys, props=[(0, {"bow": 1, "arrow": 1}), (2, {"arrow": 0}), (5, {"bow": 0})])


# Aerial Focus: hanging at full draw (the engine holds him up in slow motion), a knee drawn up, the other leg
# hanging, body tilted back, the cloth drifting up.
AIRDRAW = pose(DRAW, rot=(0, -10, 0), pivot=(0, 0, 0.9), body=(0.0, 0.0, 0.0), footR=(0.14, -0.08, 0.42), toeR=-20, kneeR=(1, -0.2, 0.4),
               footL=(-0.12, 0.14, 0.2), toeL=-50, kneeL=(1, 0.3, 0), fyawL=40, wind=(-0.4, 0.0, 2.2))


def _airdraw(f, n=16):
    ph = 2 * math.pi * f / n
    s, c = math.sin(ph), math.cos(ph)
    return pose(AIRDRAW, rot=(2.5 * s, -10 + 2.5 * (1 - c), 0), body=(0.0, 0.0, 0.025 * s), footR=(0.14, -0.08, 0.42 + 0.03 * s),
                footL=(-0.12 + 0.02 * s, 0.14, 0.2 + 0.03 * (1 - c)), handL=add(DRAW["handL"], (0.0, 0.0, 0.004 * s)),
                chest=add(DRAW["chest"], (0.0, -1.2 * s, 0.0)), wind=(-0.4 + 0.3 * s, 0.25 * c, 2.2 + 0.5 * s))


# Falling / lifted with no action: limbs loose and slightly spread, the cloth streaming up.
FALL = pose(STANCE, body=(0.0, 0.0, 0.0), hips=(6, 8, 0), spine=(0, 0, 0), chest=(4, -6, 0), neck=(-4, -6, 0), head=(-8, -4, 0),
            footR=(0.12, -0.14, 0.26), toeR=-36, kneeR=(1, -0.2, 0.3), footL=(-0.12, 0.16, 0.22), toeL=-48, kneeL=(1, 0.3, 0.1), fyawL=24,
            handL=(0.06, 0.42, 1.24), aimL=az(60, -30), elbowL=(-0.3, 1, 0.2), handR=(0.12, -0.42, 1.22), aimR=norm((0.2, -0.3, 1.0)),
            elbowR=(-0.3, -1, 0.2), shieldN=norm((0.4, -0.9, -0.2)), wind=(0.0, 0.0, 5.5))


def _fall(f, n=8):
    ph = 2 * math.pi * f / n
    s, c = math.sin(ph), math.cos(ph)
    return pose(FALL, body=add(FALL["body"], (0.0, 0.0, 0.012 * c)), hips=add(FALL["hips"], (0, 3 * s, 0)),
                chest=add(FALL["chest"], (4 * s, -3 * c, 2 * s)), head=add(FALL["head"], (-2 * s, 3 * c, 0)),
                handL=add(FALL["handL"], (0.03 * c, 0.04 * s, 0.07 * c)), handR=add(FALL["handR"], (-0.03 * c, -0.04 * s, -0.07 * c)),
                footR=add(FALL["footR"], (0.07 * s, 0.0, 0.05 * c)), footL=add(FALL["footL"], (-0.07 * s, 0.0, -0.05 * c)),
                toeR=FALL["toeR"] + 10 * c, toeL=FALL["toeL"] - 10 * c, wind=(0.6 * s, 0.4 * c, 5.5 + 1.0 * c))


def enter_airbow():
    """Into Aerial Focus (10 @30): from a mid-leap pose (sword and shield out for balance) the gear flicks onto his
    back, the bow materializes fast in the right hand, nock, draw to full on 9 (= idle@airbow frame 0)."""
    leap = pose(FALL, body=(0.0, 0.0, 0.0), footR=(0.16, -0.12, 0.38), toeR=-24, footL=(-0.14, 0.15, 0.24), wind=(0.0, 0.0, -2.0))
    g1 = pose(mix(leap, AIRDRAW, 0.3), swordback=0.55, shieldback=0.55, items=0.3, handR=(0.42, -0.1, 1.3), aimR=(0.0, 0.0, 1.0))
    g2 = pose(mix(leap, AIRDRAW, 0.6), swordback=1.0, shieldback=1.0, items=0.75, handR=(0.5, -0.06, 1.34), handL=(0.26, 0.0, 1.34),
              aimL=(1.0, 0.0, 0.0), nockw=1.0)
    nock = pose(AIRDRAW, handL=(0.31, -0.04, 1.36), items=1.0, arrows=0.5)
    keys = [(0, leap, 0), (1, g1), (2, g2), (3, pose(AIRDRAW, handL=(0.33, -0.04, 1.35), items=0.95, arrows=0.0)), (4, nock),
            (5, pose(AIRDRAW, handL=(0.24, -0.04, 1.38), arrows=0.9)), (6, pose(AIRDRAW, handL=(0.16, -0.04, 1.4))),
            (7, pose(AIRDRAW, handL=(0.1, -0.04, 1.41))), (9, _airdraw(0), 0)]
    return Clip("enter@airbow", 10, 30, keys, ground=[(0, "none")], props=[(1, {"bow": 1}), (4, {"arrow": 1})])


def idle_airbow():
    """Aerial Focus loop (16 @12): slow-motion float at full draw, cloth and hair drifting up, a gentle sway."""
    return Clip("idle@airbow", 16, 12, [(f, _airdraw(f)) for f in range(0, 16, 2)], loop=True, ground=[(0, "none")],
                props=[(0, {"bow": 1, "arrow": 1})], over={10: {"blink": 1.0}})


def bow_fire_air():
    """Loose in mid-air (16 @30, hit 1): the arrow leaves `bow` on 1, the recoil tips him back and a little up,
    legs swinging forward; the bow dissolves, sword and shield come back, he drops into fall frame 0 on 15."""
    a = _airdraw(0)
    rel = pose(a, handL=(-0.14, 0.05, 1.47), aimL=az(172, 12), nockw=1.0, rot=(0, -20, 0), body=(-0.03, 0.0, 0.03), footR=(0.2, -0.08, 0.36),
               footL=(-0.02, 0.14, 0.24), wind=(1.5, 0, 1.0))
    kick = pose(rel, handL=(-0.2, 0.09, 1.46), handR=(0.5, -0.05, 1.48), rot=(0, -26, 0), body=(-0.05, 0.0, 0.05), footR=(0.22, -0.08, 0.32),
                footL=(0.04, 0.14, 0.28), wind=(1.0, 0, 0.5))
    fade = pose(mix(kick, FALL, 0.3), items=0.5, nockw=1.0, swordback=1.0, shieldback=1.0, rot=(0, -18, 0))
    reach = pose(mix(kick, FALL, 0.55), items=0.1, handL=(0.02, -0.11, 1.52), aimL=az(-150, 62), elbowL=(0.2, 1, 0.6), swordback=1.0,
                 shieldback=0.8, nockw=1.0, rot=(0, -10, 0))
    draw_out = pose(FALL, handL=(0.22, 0.2, 1.36), aimL=az(40, 30), elbowL=(-0.2, 1, -0.2), swordback=0.4, shieldback=0.4, items=0.0, rot=(0, -4, 0))
    f0 = _fall(0)
    keys = [(0, a, 0), (1, rel, 0), (2, kick, 0.5), (4, pose(kick, rot=(0, -22, 0)), 0.5), (6, fade), (8, reach), (10, draw_out),
            (12, pose(mix(draw_out, f0, 0.6), swordback=0.0, shieldback=0.0)), (15, f0, 0)]
    return Clip("bow_fire_air", 16, 30, keys, hit=1, extra={"while_moving": True}, ground=[(0, "none")],
                props=[(0, {"bow": 1, "arrow": 1}), (1, {"arrow": 0}), (9, {"bow": 0})], over={1: {"mouth": 0.6}})


def fall():
    """Falling or lifted with no action (8 @15 loop): limbs loose and slightly spread, a slow paddle of the arms
    and legs, the cap and tunic streaming upward. No baked shadow (the engine draws it)."""
    return Clip("fall", 8, 15, [(f, _fall(f)) for f in range(8)], loop=True, ground=[(0, "none")])


def land():
    """Touch-down (12 @30, land 1): fall frame 0 airborne, the feet hit on 1, a deep absorb (knees, hips, arms
    swing down) on 2-3, he rises, a small overshoot and settles on idle frame 0. Shadow from 1."""
    b = STANCE
    hit = pose(b, body=(0.0, 0.0, -0.12), hips=(10, 10, 0), chest=(4, 2, 0), head=(-8, -6, 0), footR=(0.14, -0.13, 0.08), footL=(-0.13, 0.17, 0.08),
               handL=(0.06, 0.4, 1.12), aimL=az(60, -20), handR=(0.14, -0.38, 1.1), shieldN=norm((0.5, -0.85, 0.0)), wind=(0, 0, 3.0))
    absorb = pose(hit, body=(0.02, 0.0, -0.31), hips=(12, 24, 0), spine=(0, 8, 0), chest=(4, 10, 0), neck=(-6, -10, 0), head=(-8, -10, 0),
                  kneeR=(1, -0.4, 0.2), kneeL=(1, 0.5, 0), handL=(0.18, 0.34, 0.86), aimL=az(40, -50), handR=(0.22, -0.3, 0.92), wind=(0, 0, 1.0))
    deep = pose(absorb, body=(0.02, 0.0, -0.34), hips=(12, 26, 0), head=(-8, -12, 0))
    up = pose(mix(deep, b, 0.55), body=(0.0, 0.0, -0.14), wind=(0, 0, 0))
    over = pose(b, body=(-0.01, 0.0, -0.025), chest=(4, -1, 2))
    keys = [(0, _fall(0), 0), (1, hit, 0), (2, absorb, 0.6), (3, deep, 0), (5, up), (7, over, 0.6), (9, mix(over, b, 0.7)), (11, b, 0)]
    return Clip("land", 12, 30, keys, land=1, ground=[(0, "none"), (1, "ground")], over={1: {"mouth": 0.4}, 2: {"blink": 1.0}})


# ----------------------------------------------------------------------------- Vantage ---

def enter_perch():
    """Lands in a crouch on top of the ice pillar."""
    drop = pose(PERCH, body=(0.0, 0.0, -0.06), hips=(6, 4, 0), chest=(0, 0, 0), footR=(0.12, -0.13, 0.16), toeR=-10, footL=(-0.06, 0.16, 0.18),
                toeL=-20, handL=(0.06, 0.42, 1.24), aimL=az(150, -20), handR=(0.2, -0.36, 1.2), wind=(0, 0, 3))
    impact = pose(PERCH, body=(0.02, 0.0, -0.42), hips=(14, 26, 0), handL=(0.18, 0.1, 1.38))
    impact = pose(impact, handR=reach_arm(impact, "R", -20, -62, 0.95))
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
    """Hit (10 @30): the hit snaps the head and chest back and round, the arms fly out, he staggers half a step
    back, sags, recovers forward and settles back into the stance."""
    b = STANCE
    hit = pose(b, body=(-0.08, 0.0, -0.06), hips=(14, -6, 0), spine=(0, -7, 0), chest=(6, -14, -7), neck=(-4, -6, 0), head=(-4, -16, 12),
               shL=(8, 0), shR=(8, 0), handL=(0.04, 0.38, 1.06), aimL=az(52, -26), handR=(0.12, -0.26, 1.16), shieldN=norm((0.6, -0.8, 0.3)),
               footR=(0.1, -0.1, 0.1), toeR=12, wind=(3.5, 0, 0))
    stag = pose(hit, body=(-0.1, 0.0, -0.09), chest=(6, -10, -5), head=(-4, -10, 8), footR=(0.04, -0.11, 0.085), toeR=0,
                footL=(-0.16, 0.16, 0.09))
    sag = pose(mix(stag, b, 0.35), body=(-0.05, 0.0, -0.1), chest=(6, 6, 0), head=(-8, 6, 0), shL=(-2, 0), shR=(-2, 0))
    keys = [(0, b, 0), (1, hit, 0), (2, stag, 0.6), (3, pose(stag, body=(-0.105, 0.0, -0.1))), (5, sag), (7, mix(sag, b, 0.7)), (9, b, 0)]
    return Clip("hurt", 10, 30, keys, over={1: {"blink": 1.0, "mouth": 0.8}, 2: {"blink": 1.0, "mouth": 0.6}, 3: {"mouth": 0.3}})


DIZZY = pose(STANCE, body=(-0.01, 0.0, -0.1), hips=(8, 6, 0), spine=(0, 6, 0), chest=(4, 8, 0), neck=(0, 8, 0), head=(-4, 12, 0),
             aimL=az(30, -70), elbowL=(-0.4, 1, -0.2), handR=(0.12, -0.24, 0.88), aimR=(1.0, 0.0, 0.0),
             shieldN=norm((0.4, -0.8, -0.3)), footR=(0.1, -0.12, 0.08), footL=(-0.1, 0.16, 0.08))
DIZZY = pose(DIZZY, handL=reach_arm(DIZZY, "L", 40, -72, 0.9))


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
    return [idle(), fidget_twirl(), fidget_slate(), fidget_cap(), walk(), run(), run_start(), run_stop(), turn(), turn_ccw(), fall(), land(),
            attack_slash(), attack_backhand(), attack_thrust(),
            q1(), q2(), enter_spin(), idle_spin(), run_spin(), spin(), spin_full(), plunge(),
            enter_shield(), idle_shield(), run_shield(), exit_shield(), hurt_shield(), parry(), deflect(), bash(),
            bomb_throw(), detonate(), boomerang_throw(), boomerang_catch(), boomerang_catch_run(), hookshot_fire(), hookshot_zip(), cryonis(),
            stasis(), fairy(), bomb_launch(),
            enter_bow(), idle_bow(), run_bow(), bow_fire(), exit_bow(), enter_airbow(), idle_airbow(), bow_fire_air(),
            enter_perch(), idle_perch(), exit_perch(),
            hurt(), stun(), death(), spawn(), recall()]


BATCHES = {
    "A": ["idle", "run", "q1"],
    "B1": ["walk", "run_start", "run_stop", "turn", "turn_ccw", "attack", "q2", "enter@spin", "idle@spin", "run@spin", "spin", "spin_full",
           "plunge"],
    "B2": ["enter@shield", "idle@shield", "run@shield", "exit@shield", "hurt@shield", "parry", "deflect", "bash"],
    "C1": ["bomb_throw", "detonate", "boomerang_throw", "boomerang_catch", "boomerang_catch_run", "hookshot_fire", "hookshot_zip", "cryonis",
           "stasis", "fairy", "bomb_launch"],
    "C2": ["enter@bow", "idle@bow", "run@bow", "bow_fire", "exit@bow", "enter@airbow", "idle@airbow", "bow_fire_air", "fall", "land",
           "enter@perch", "idle@perch", "exit@perch"],
    "C3": ["fidget", "hurt", "stun", "death", "spawn", "recall"],
    "D1": ["idle", "walk", "run", "run_start", "run_stop", "turn", "turn_ccw", "attack", "q1", "q2", "enter@spin", "idle@spin", "run@spin",
           "spin", "spin_full", "plunge"],
    "D2": ["enter@shield", "idle@shield", "run@shield", "exit@shield", "hurt@shield", "parry", "deflect", "bash", "bomb_throw", "detonate",
           "boomerang_throw", "boomerang_catch", "boomerang_catch_run", "hookshot_fire", "hookshot_zip", "cryonis", "stasis", "fairy",
           "bomb_launch", "enter@bow", "idle@bow", "run@bow", "bow_fire", "exit@bow", "enter@airbow", "idle@airbow", "bow_fire_air", "fall",
           "land", "hurt"],
}
