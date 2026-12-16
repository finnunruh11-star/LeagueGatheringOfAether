"""Yareli's animation clips: key poses per frame (see yareli_anim.NEUTRAL for the parameters).

Hand positions are in rig space but carried along with the translation of the middle of her chest, so a hand at
(0.4, 0.1, 1.1) stays in front of her while she bobs, crouches or rides. On-foot clips are named like the game
names them ("idle", "attack", "attack#1"), riding clips carry the form's prefix ("mounted:idle",
"mounted:attack#3"); the packer writes the first group to the sprite's "animations" and the second to
"forms.mounted". Every one-shot starts and ends on its stance (STAND on foot, CRUISE on the board), so
cross-fades are seamless; the exceptions are the transitions between the two (cast_w, dismount, board_break).

How the game plays a one-shot (see "Sprites" in characters/MODDING.md): the frames up to `hit` are stretched
over the wind-up, the rest plays at `fps`. The frame counts, fps, marks and flags are fixed by the contract:
    idle 18 f @ 10      run 12 f @ 18 (speed 330)      attack, attack#1 10 f @ 20, hit 3 (right / left pistol)
    cast_q 10 f @ 24 hit 3      cast_w 9 f @ 24 hit 6 (her feet land on the board on the hit frame)
    cast_e 12 f @ 24 hit 4      cast_r 14 f @ 24 hit 6
    dismount 10 f @ 24, board_break 12 f @ 24 (both while_moving, no hit)
    death 20 f @ 14      spawn 16 f @ 15      recall 16 f @ 8 (loop)
    mounted: idle / run / accel / brake / bank_l / bank_r / drift_l / drift_r   12 frames each, looping, one phase
    mounted:attack .. attack#8   8 f @ 20, hit 2, while_moving; the upper body aims relative to the board:
        0 ahead (right pistol), 1 ahead (left), 2 / 3 / 4 = 45 / 90 / 135 degrees to her right (right pistol),
        5 straight behind (left), 6 / 7 / 8 = 135 / 90 / 45 degrees to her left (left pistol)
    mounted: cast_q (hit 3), cast_w (the landing, no hit), cast_e (hit 4), cast_r (hit 6): all while_moving
    mounted:death 20 f @ 14 (the board shatters)      mounted:recall 16 f @ 8 (loop)
    optional reactions, on foot and riding: hurt 8 f @ 20, stun 14 f @ 10 (frames 4.. loop), fidget 20 / 18 f @ 15
"Her right" is -Y in rig space and clockwise on screen.

A clip can also name effects per frame (`fx`, drawn by yareli_render.build_fx: the spurt of a shot, the bubble of
Sea Snares, splashes, the water of recall ...), say where each pistol is (`guns`), when she lets go of both (`drop`),
when Merulina breaks into her shards (`shatter`) and which pistol's muzzle is the clip's "muzzle" socket (`fire`).
The water Merulina forms from and dissolves into is drawn whenever a pose's `bvis` is between 0 and 1.

After changing a clip here (from the repo root, see the header of yareli_render.py for the whole pipeline):
    blender -b -P characters/yareli/art/yareli_render.py -- clips <out_dir> <its name or family> 0,2,5    a quick look
    blender -b -P characters/yareli/art/yareli_render.py -- clips <out_dir> <its name or family>          all 8 directions
    blender -b -P characters/yareli/art/yareli_render.py -- sockets <out_dir>
    python characters/yareli/art/yareli_sheets.py <out_dir> characters/yareli
Changing only marks (fps, hit, while_moving ...) needs no render: `sockets` and the packer are enough.
"""
import math

import yareli_model as model
from yareli_anim import ANKLE, add, pose

CM = model.CHEST_MID
GUN_UP = model.MUZZLE_AT.z * model.PISTOL_SCALE         # the barrel lies this far above the middle of the fist
DECK = model.deck_z(0.0)                                # height of the deck in the middle of the board


class Clip:
    def __init__(self, name, frames, fps, keys, loop=False, hit=None, land=None, guns=None, fire="R", fx=None, extra=None,
                 pre=None, shatter=None, drop=None):
        self.name, self.frames, self.fps, self.loop = name, frames, fps, loop
        self.pre = pre                  # pose the cloth starts from: it whips into the first key over a couple of frames
        self.keys = [(k[0], k[1], k[2] if len(k) > 2 else 1.0) for k in keys]
        self.hit, self.land = hit, land
        # where each pistol is: {"L"/"R": [(from frame, "hand" / "holster")]} (in the hands unless said otherwise)
        self.guns = {s: (guns or {}).get(s, [(0, "hand")]) for s in "LR"}
        self.fire = fire                # the pistol whose muzzle is the "muzzle" socket of this clip
        self.fx = fx or {}              # {frame: [effect names]} (see yareli_render.build_fx)
        self.extra = extra or {}        # more keys for the animation's JSON entry, e.g. "while_moving", "speed", "loop"
        self.shatter = shatter          # frame time at which Merulina breaks into her shards
        self.drop = drop                # frame time at which she lets go of both pistols
        self.turn = 0.0                 # degrees per frame Merulina turns on the spot (added to the poses' board yaw)

    @property
    def form(self):
        return self.name.split(":")[0] if ":" in self.name else ""

    def gun_at(self, s, f):
        v = "hand"
        for t, x in self.guns[s]:
            if f >= t:
                v = x
        return v


def mix(a, b, t, **kw):
    """The pose a part `t` of the way from a to b (every parameter), then overrides like pose()."""
    out = {}
    for k, va in a.items():
        vb = b[k]
        out[k] = tuple(x + (y - x) * t for x, y in zip(va, vb)) if isinstance(va, tuple) else va + (vb - va) * t
    return pose(out, **kw)


def step(a, b, t, lift=0.0):
    """Ankle position of a foot on its way from a to b, lifted in the middle of the step."""
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t + lift * 4 * t * (1 - t))


def aimed(s, deg, reach=0.5, rise=0.0, pitch=0.0):
    """Pose parameters that point pistol `s` level along `deg` (degrees, + = to her left) with its muzzle on the line
    from the middle of her chest in that direction and at the chest's height (+ rise): the game fires the shot that
    way, and the sprite's chest -> muzzle line shows it. `pitch` tips the barrel up (degrees)."""
    a, e = math.radians(deg), math.radians(pitch)
    d = (math.cos(a), math.sin(a))
    return {"hand" + s: (CM.x + d[0] * reach, CM.y + d[1] * reach, CM.z - GUN_UP + rise),
            "aim" + s: (d[0] * math.cos(e), d[1] * math.cos(e), math.sin(e)), "gup" + s: (0.0, 0.0, 1.0)}


def kick(p, s, back=0.07, up=0.05, tip=24.0):
    """The recoil of pistol `s` from pose p: the hand jumps back along the barrel and up, the muzzle tips up."""
    ax, ay, az = p["aim" + s]
    n = math.hypot(ax, ay) or 1.0
    e = math.atan2(az, n) + math.radians(tip)
    h = p["hand" + s]
    return pose(p, **{"hand" + s: (h[0] - ax / n * back, h[1] - ay / n * back, h[2] + up),
                      "aim" + s: (ax / n * math.cos(e), ay / n * math.cos(e), math.sin(e))})


# ------------------------------------------------------------------------------ stances ---

STAND = pose(           # relaxed gunslinger: weight on the back leg, pistols low beside the holsters
    body=(-0.01, 0.012, -0.03),
    hips=(12, 2, -3), spine=(-3, 1, 1), chest=(-3, 0, 2), neck=(-3, 0, 0), head=(-6, -3, 2),
    footL=(-0.06, 0.13, ANKLE), fyawL=26, footR=(0.09, -0.085, ANKLE), fyawR=-6,
    handR=(0.11, -0.25, 0.8), aimR=(0.72, -0.22, -0.66), elbowR=(-0.6, -0.7, -0.3),
    handL=(0.05, 0.25, 0.79), aimL=(0.66, 0.26, -0.7), elbowL=(-0.6, 0.7, -0.3),
)

# The riding pose: sideways surf stance, left foot forward, knees bent, head turned to where she is going. Both feet
# are pinned to Merulina's pads and her body moves as one with the board (ride = 1).
CRUISE = pose(
    ride=1.0, bvis=1.0, pinL=1.0, pinR=1.0, fyawL=-32, fyawR=-72,
    body=(-0.035, 0.0, DECK - 0.185),
    hips=(-55, 6, 0), spine=(5, 5, 0), chest=(9, 3, 0), neck=(14, -4, 0), head=(26, -6, 0),
    kneeL=(1.0, 0.25, 0.0), kneeR=(1.0, -0.05, 0.0),
    handL=(0.36, 0.15, 0.98), aimL=(0.9, 0.12, -0.42), elbowL=(-0.3, 0.6, -0.7),
    handR=(-0.3, -0.3, 0.97), aimR=(-0.25, -0.6, -0.76), elbowR=(-0.5, -0.5, -0.7),
    wind=(-8.0, 0.0, 0.0),
)


# ---------------------------------------------------------------------------- idle/run ---

def idle():
    b = pose(STAND, wind=(-0.7, 0.5, 0.0))
    k1 = pose(b, body=(-0.014, 0.02, -0.042), chest=(-3, -2, 3), shL=(2.5, 0), shR=(2.5, 0), head=(-5, -1, 4),
              handR=(0.115, -0.25, 0.79), aimR=(0.76, -0.2, -0.62), handL=(0.05, 0.255, 0.785), aimL=(0.62, 0.26, -0.74),
              wind=(-0.7, -0.5, 0.0))
    return Clip("idle", 18, 10, [(0, b), (9, k1)], loop=True)


RUN_L = [  # left ankle (x, z, toe pitch) over the 12 frame cycle; the right foot is half a cycle later
    (0.36, ANKLE, 8), (0.115, ANKLE, 0), (-0.13, ANKLE + 0.005, -6), (-0.375, 0.12, -34), (-0.5, 0.25, -56), (-0.49, 0.4, -64),
    (-0.34, 0.5, -44), (-0.08, 0.5, -14), (0.19, 0.42, 6), (0.38, 0.31, 14), (0.47, 0.2, 16), (0.45, 0.115, 12)]
RUN_Z = [-0.085, -0.11, -0.1, -0.07, -0.035, -0.03]


def run():
    """Light and springy: long strides with both feet off the ground in between, pistols pumping at her sides."""
    keys = []
    for f in range(12):
        lx, lz, lt = RUN_L[f]
        rx, rz, rt = RUN_L[(f + 6) % 12]
        c = math.cos(f / 12 * 2 * math.pi)             # +1 at frame 0 (left foot forward), -1 at frame 6
        p = pose(
            body=(0.02, 0.012 * c, RUN_Z[f % 6]), hips=(-11 * c, 10, 2 * c), spine=(5 * c, 5, 0), chest=(15 * c, 5, -1 * c),
            neck=(-5 * c, -8, 0), head=(-4 * c, -8, 0),
            footL=(lx, 0.085, lz), toeL=lt, footR=(rx, -0.085, rz), toeR=rt, fyawL=4, fyawR=-4,
            kneeL=(1, 0.1, -0.2), kneeR=(1, -0.1, -0.2),
            handL=(0.1 - 0.17 * c, 0.21, 0.96 - 0.04 * c), aimL=(0.88, 0.06, -0.38 + 0.26 * c), elbowL=(-0.8, 0.5, -0.2),
            handR=(0.1 + 0.17 * c, -0.21, 0.96 + 0.04 * c), aimR=(0.88, -0.06, -0.38 - 0.26 * c), elbowR=(-0.8, -0.5, -0.2),
            wind=(-6.5, 0, 0))
        keys.append((f, p))
    return Clip("run", 12, 18, keys, loop=True, extra={"speed": 330})


# ----------------------------------------------------------------------------- attacks ---

def attack(k):
    """A snappy aimed shot: she turns the firing shoulder to the target, levels the pistol on the hit frame and
    takes the recoil. k = 0: the right pistol, 1: the left one."""
    s, o, sg = ("R", "L", -1) if k == 0 else ("L", "R", 1)
    b = STAND
    tw = -34 * sg                                       # the firing shoulder leads
    aim = pose(b, body=(0.03, 0.0, -0.06), hips=(tw * 0.35, 4, 0), spine=(tw * 0.3, 2, 0), chest=(tw * 0.5, 2, 0),
               neck=(-tw * 0.45, -2, 0), head=(-tw * 0.55, -2, 0),
               **aimed(s, 0.0, 0.5), **{"elbow" + s: (-0.3, 0.9 * sg, -0.6),
                                        "hand" + o: (-0.08, 0.27 * -sg, 0.84), "aim" + o: (0.3, 0.3 * -sg, -0.9),
                                        "elbow" + o: (-0.7, 0.6 * -sg, -0.2)},
               wind=(-1.0, 0, 0))
    raise_ = mix(b, aim, 0.55, **aimed(s, 0.0, 0.36, -0.1, -22.0))
    rec = kick(pose(aim, body=(0.01, 0.0, -0.05), chest=add(aim["chest"], (0, -5, 0)), wind=(1.5, 0, 0)), s)
    hold = pose(aim, **aimed(s, 0.0, 0.47, 0.01, 5.0))
    lower = mix(hold, b, 0.6)
    keys = [(0, b), (1.5, raise_), (3, aim, 0), (4, rec, 0), (5.5, hold, 0.6), (7.5, lower), (9, b, 0)]
    return Clip("attack" if k == 0 else "attack#1", 10, 20, keys, hit=3, fire=s, fx={3: ["spray_" + s], 4: ["mist_" + s]})


# --------------------------------------------------------------------------- abilities ---

# where free feet hang right above Merulina's pads (so pinning them on landing does not move them)
PAD_FOOT_L = (model.PAD_L[0], model.PAD_L[1], model.deck_z(*model.PAD_L) + ANKLE)
PAD_FOOT_R = (model.PAD_R[0], model.PAD_R[1], model.deck_z(*model.PAD_R) + ANKLE)


def cast_q():
    """Toxocyst Overdrive: both pistols twirl up beside her shoulders and snap forward side by side; the bulbs flare."""
    b = STAND
    up = pose(b, body=(-0.02, 0.0, -0.07), hips=(4, 0, 0), spine=(0, -2, 0), chest=(0, -6, 0), neck=(0, 4, 0), head=(0, 4, 0),
              footL=(-0.08, 0.15, ANKLE), footR=(0.1, -0.11, ANKLE),
              handR=(0.12, -0.3, 1.26), aimR=(0.3, -0.1, 0.95), gupR=(-1, 0, 0.2), elbowR=(-0.2, -1, -0.6), spinR=260,
              handL=(0.12, 0.3, 1.26), aimL=(0.3, 0.1, 0.95), gupL=(-1, 0, 0.2), elbowL=(-0.2, 1, -0.6), spinL=260)
    up2 = pose(up, body=(-0.03, 0.0, -0.09), handR=(0.1, -0.31, 1.28), handL=(0.1, 0.31, 1.28), spinR=520, spinL=520)
    snap = pose(b, body=(0.05, 0.0, -0.1), hips=(0, 6, 0), spine=(0, 3, 0), chest=(0, 4, 0), neck=(0, -6, 0), head=(0, -6, 0),
                footL=(-0.12, 0.17, ANKLE), fyawL=30, footR=(0.16, -0.13, ANKLE), fyawR=-8,
                handR=(CM.x + 0.47, -0.105, CM.z - GUN_UP + 0.02), aimR=(1, 0.03, 0), elbowR=(-0.2, -1, -0.5), spinR=720,
                handL=(CM.x + 0.47, 0.105, CM.z - GUN_UP + 0.02), aimL=(1, -0.03, 0), elbowL=(-0.2, 1, -0.5), spinL=720, wind=(-2.5, 0, 0))
    pulse = pose(snap, body=(0.03, 0.0, -0.09), chest=(0, -1, 0), handR=(CM.x + 0.42, -0.11, CM.z - GUN_UP + 0.06), aimR=(0.96, 0.03, 0.27),
                 handL=(CM.x + 0.42, 0.11, CM.z - GUN_UP + 0.06), aimL=(0.96, -0.03, 0.27), wind=(1.5, 0, 0))
    hold = pose(snap, body=(0.04, 0.0, -0.095), wind=(0, 0, 0))
    end = pose(b, spinR=720, spinL=720)
    keys = [(0, b), (1, up), (2, up2), (3, snap, 0), (4, pulse, 0), (5.5, hold, 0.5), (7.5, mix(hold, end, 0.6)), (9, end, 0)]
    return Clip("cast_q", 10, 24, keys, hit=3, fx={3: ["flare"], 4: ["flare"], 5: ["flarefade"]})


# the landing on Merulina: the riding pose deep in the knees, the board dipping under her
LAND = pose(CRUISE, body=add(CRUISE["body"], (0.0, 0.0, -0.075)), board=(0, 0, -0.045), brot=(0, -2.5, 0), hips=(-55, 10, 0),
            handL=(0.34, 0.24, 0.9), aimL=(0.8, 0.3, -0.52), handR=(-0.28, -0.36, 0.9), aimR=(-0.3, -0.5, -0.8), wind=(0.0, 0.0, 2.0))


def cast_w():
    """Merulina: she crouches while water gathers under her, jumps, the board forms out of the water below her and
    she lands on it in her surf stance on the hit frame (the game switches to the riding clips there)."""
    b = pose(STAND, board=(0, 0, -0.19))
    crouch = pose(b, body=(-0.01, 0.0, -0.15), hips=(6, 9, 0), spine=(0, 4, 0), chest=(-4, 4, 0), head=(-4, 5, 0),
                  handR=(-0.05, -0.3, 0.78), aimR=(0.5, -0.3, -0.8), handL=(-0.08, 0.3, 0.78), aimL=(0.5, 0.3, -0.8),
                  board=(0, 0, -0.17), bvis=0.16)
    push = pose(b, body=(0.0, 0.0, 0.03), hips=(-8, 2, 0), chest=(-8, -3, 0), toeL=-32, toeR=-32,
                footL=(-0.05, 0.12, ANKLE + 0.05), footR=(0.08, -0.085, ANKLE + 0.05),
                handR=(0.1, -0.33, 1.04), aimR=(0.7, -0.4, -0.3), handL=(0.06, 0.33, 1.04), aimL=(0.7, 0.4, -0.3),
                board=(0, 0, -0.14), bvis=0.32, wind=(0, 0, -1.5))
    air = pose(LAND, ride=0.0, pinL=0.0, pinR=0.0, board=(0, 0, -0.08), brot=(0, 0, 0), bvis=0.52, body=(0.0, 0.0, 0.25), hips=(-28, 2, 0),
               footL=(0.14, 0.06, 0.44), toeL=-25, footR=(-0.12, -0.05, 0.48), toeR=-25, fyawL=-14, fyawR=-30,
               handL=(0.2, 0.36, 1.2), aimL=(0.7, 0.5, 0.3), handR=(-0.1, -0.42, 1.18), aimR=(-0.2, -0.8, 0.3), wind=(0, 0, -2.5))
    apex = pose(air, board=(0, 0, -0.03), bvis=0.74, body=(-0.02, 0.0, 0.37), hips=(-46, 4, 0),
                footL=(0.24, 0.02, 0.62), toeL=-12, footR=(-0.25, -0.01, 0.64), toeR=-12, fyawL=-26, fyawR=-56,
                handL=(0.3, 0.3, 1.24), aimL=(0.8, 0.4, 0.2), handR=(-0.25, -0.42, 1.22), aimR=(-0.4, -0.7, 0.3), wind=(0, 0, 0))
    fall = pose(apex, board=(0, 0, 0), bvis=1.0, body=(-0.03, 0.0, 0.25), hips=(-55, 5, 0), fyawL=-32, fyawR=-72,
                footL=add(PAD_FOOT_L, (0, 0, 0.13)), toeL=-6, footR=add(PAD_FOOT_R, (0, 0, 0.11)), toeR=-6,
                handL=(0.32, 0.3, 1.14), aimL=(0.8, 0.4, -0.1), handR=(-0.28, -0.42, 1.12), aimR=(-0.4, -0.7, -0.2), wind=(0, 0, 3.0))
    land = pose(LAND, footL=PAD_FOOT_L, footR=PAD_FOOT_R)
    sink = pose(land, body=add(LAND["body"], (0, 0, -0.03)), board=(0, 0, -0.06), brot=(0, -1.0, 0), wind=(0, 0, 0.5))
    rebound = pose(land, body=add(LAND["body"], (0, 0, 0.03)), board=(0, 0, -0.02), brot=(0, 1.0, 0), wind=(0, 0, 0))
    keys = [(0, b), (1, crouch), (2, push), (3, air), (4, apex), (5, fall), (6, land, 0), (7, sink), (8, rebound)]
    return Clip("cast_w", 9, 24, keys, hit=6, fx={6: ["splash_board"], 7: ["splashfade_board"]})


def cast_e():
    """Sea Snares: a bubble swells at the muzzle of the left pistol, held up in front of her, and is flicked forward."""
    b = STAND
    hold = pose(b, body=(-0.03, 0.0, -0.05), hips=(-10, -2, 0), spine=(-4, -3, 0), chest=(-12, -5, 0), neck=(8, 2, 0), head=(12, 4, 0),
                handL=(0.3, 0.1, 1.1), aimL=(0.72, 0.0, 0.69), gupL=(-0.69, 0, 0.72), elbowL=(-0.3, 0.8, -0.6),
                handR=(-0.12, -0.3, 0.86), aimR=(0.2, -0.4, -0.9), elbowR=(-0.7, -0.6, -0.2))
    swell = pose(hold, body=(-0.05, 0.0, -0.065), chest=(-14, -8, 0), handL=(0.27, 0.1, 1.12), aimL=(0.66, 0.0, 0.75))
    swell2 = pose(swell, body=(-0.06, 0.0, -0.07), handL=(0.25, 0.1, 1.13), aimL=(0.62, 0.0, 0.78))
    flick = pose(b, body=(0.06, 0.0, -0.08), hips=(-22, 6, 0), spine=(-6, 3, 0), chest=(-18, 4, 0), neck=(16, -4, 0), head=(22, -4, 0),
                 footR=(0.13, -0.09, ANKLE), **aimed("L", 0.0, 0.5, 0.02), elbowL=(-0.2, 0.8, -0.6),
                 handR=(-0.2, -0.33, 0.92), aimR=(-0.3, -0.5, -0.8), elbowR=(-0.7, -0.6, -0.1), wind=(-1.0, 0, 0))
    over = pose(flick, body=(0.075, 0.0, -0.085), **aimed("L", 0.0, 0.5, -0.03, -10.0), wind=(0, 0, 0))
    rest = pose(flick, body=(0.05, 0.0, -0.07), **aimed("L", 0.0, 0.47, 0.0, -4.0), wind=(0, 0, 0))
    keys = [(0, b), (1, hold), (2, swell), (3, swell2, 0), (4, flick, 0), (5, over, 0.4), (7, rest, 0), (9, mix(rest, b, 0.6)), (11, b, 0)]
    return Clip("cast_e", 12, 24, keys, hit=4, fire="L", fx={1: ["bubble_1"], 2: ["bubble_2"], 3: ["bubble_3"], 4: ["pop_L"], 5: ["mist_L"]})


def cast_r():
    """Riptide: both arms sweep down and back, then up; the right pistol is thrust skyward and fires."""
    b = STAND
    coil = pose(b, body=(-0.02, 0.0, -0.13), hips=(8, 8, 0), spine=(0, 5, 0), chest=(0, 8, 0), neck=(0, 6, 0), head=(-4, 8, 0),
                handR=(-0.12, -0.34, 0.74), aimR=(-0.3, -0.3, -0.9), elbowR=(-0.8, -0.6, 0.1),
                handL=(-0.14, 0.34, 0.74), aimL=(-0.3, 0.3, -0.9), elbowL=(-0.8, 0.6, 0.1))
    sweep = pose(b, body=(0.0, 0.0, -0.06), hips=(4, 2, 0), chest=(0, -2, 0), head=(-4, -6, 0),
                 handR=(0.3, -0.3, 1.12), aimR=(0.8, -0.1, 0.6), gupR=(-0.6, 0, 0.8), elbowR=(-0.3, -1, -0.4),
                 handL=(0.22, 0.42, 1.0), aimL=(0.6, 0.6, 0.3), elbowL=(-0.3, 1, -0.4), wind=(0, 0, 1.5))
    shot = pose(b, body=(0.0, 0.0, 0.035), hips=(2, -2, 0), spine=(0, -3, 0), chest=(0, -8, 0), neck=(0, -8, 0), head=(-4, -16, 0),
                toeL=-22, toeR=-22, footL=(-0.06, 0.13, ANKLE + 0.035), footR=(0.09, -0.085, ANKLE + 0.035),
                handR=(0.08, -0.17, 1.6), aimR=(0.04, 0.0, 1.0), gupR=(-1, 0, 0), elbowR=(0.3, -1, 0.0), shR=(14, 0),
                handL=(-0.02, 0.5, 1.06), aimL=(0.1, 0.9, 0.35), elbowL=(-0.3, 0.6, -0.8), wind=(0, 0, 2.5))
    rec = pose(shot, body=(0.0, 0.0, 0.0), toeL=-6, toeR=-6, footL=b["footL"], footR=b["footR"], handR=(0.07, -0.18, 1.52), aimR=(0.3, 0.0, 0.95),
               chest=(0, -4, 0), wind=(0, 0, -1.5))
    hold = pose(rec, handR=(0.08, -0.18, 1.56), aimR=(0.1, 0.0, 1.0), wind=(0, 0, 0))
    keys = [(0, b), (2, coil, 0.5), (4, sweep), (6, shot, 0), (7, rec, 0), (9, hold, 0.4), (11.5, mix(hold, b, 0.65)), (13, b, 0)]
    return Clip("cast_r", 14, 24, keys, hit=6, fx={6: ["spray_R", "fountain_R"], 7: ["mist_R", "fountainfade_R"]})


# --------------------------------------------------------- leaving Merulina, dying ---

def dismount():
    """Stepping off: from the riding pose she hops up while Merulina dissolves into water under her, lands, straightens."""
    r, b = CRUISE, pose(STAND, board=(0, 0, -0.19), wind=(-1.0, 0, 0))
    dip = pose(r, body=add(r["body"], (0, 0, -0.06)), board=(0, 0, -0.02), brot=(0, -1.5, 0))
    hop = pose(r, ride=0.0, pinL=0.0, pinR=0.0, board=(0, 0, -0.04), bvis=0.68, body=(0.0, 0.0, 0.2), hips=(-36, 2, 0),
               footL=(0.22, 0.03, 0.47), toeL=-28, footR=(-0.2, -0.03, 0.5), toeR=-28, fyawL=-18, fyawR=-40,
               handL=(0.26, 0.34, 1.16), aimL=(0.8, 0.4, 0.1), handR=(-0.2, -0.44, 1.14), aimR=(-0.3, -0.8, 0.1), wind=(-5.0, 0, -1.5))
    apex = pose(hop, board=(0, 0, -0.09), bvis=0.44, body=(0.01, 0.0, 0.27), hips=(-14, 2, 0), spine=(2, 2, 0), chest=(4, 2, 0), neck=(4, -2, 0),
                head=(6, -4, 0), footL=(0.1, 0.09, 0.43), toeL=-18, footR=(-0.02, -0.07, 0.47), toeR=-18, fyawL=4, fyawR=-16,
                handL=(0.16, 0.36, 1.18), handR=(0.02, -0.42, 1.16), aimR=(0.4, -0.8, 0.1), wind=(-3.0, 0, 0.5))
    drop = mix(apex, b, 0.6, board=(0, 0, -0.15), bvis=0.2, body=(0.01, 0.01, 0.1), footL=(-0.02, 0.12, 0.22), footR=(0.08, -0.085, 0.24),
               toeL=-12, toeR=-12, wind=(-1.5, 0, 2.5))
    touch = pose(b, bvis=0.05, body=(0.0, 0.012, -0.13), hips=(12, 10, -3), chest=(-3, 6, 2), handR=(0.14, -0.3, 0.84), handL=(0.08, 0.3, 0.83),
                 wind=(-1.0, 0, 2.0))
    low = pose(touch, bvis=0.0, body=(0.0, 0.012, -0.17), wind=(-1.0, 0, 0))
    keys = [(0, r), (1, dip), (2, hop), (3, apex), (4, drop), (5, touch, 0), (6, low, 0), (8, mix(low, b, 0.7)), (9, b, 0)]
    return Clip("dismount", 10, 24, keys, pre=r, extra={"while_moving": True}, fx={5: ["splash_ground"], 6: ["splashfade_ground"]})


def board_break():
    """Merulina is destroyed under her: the board shatters, she drops, stumbles forward, catches herself."""
    r, b = CRUISE, pose(STAND, wind=(-1.0, 0, 0))
    up = pose(r, ride=0.0, pinL=0.0, pinR=0.0, body=(0.02, 0.0, 0.13), hips=(-40, -6, 0), spine=(4, -6, 0), chest=(8, -8, 0),
              footL=add(PAD_FOOT_L, (0, 0.02, 0.1)), toeL=-20, footR=add(PAD_FOOT_R, (0, -0.02, 0.12)), toeR=-24, fyawL=-26, fyawR=-60,
              handL=(0.24, 0.36, 1.3), aimL=(0.5, 0.4, 0.75), handR=(-0.2, -0.46, 1.28), aimR=(-0.4, -0.6, 0.7), wind=(-4.0, 0, -2.0))
    fall = pose(up, body=(0.04, 0.0, -0.03), hips=(-22, 4, 0), footL=(0.2, 0.08, 0.17), toeL=-10, footR=(-0.2, -0.06, 0.22), toeR=-14,
                fyawL=-8, fyawR=-30, handL=(0.3, 0.38, 1.16), handR=(-0.14, -0.46, 1.14), wind=(-3.0, 0, 3.0))
    crash = pose(b, body=(0.08, 0.0, -0.24), hips=(-6, 22, 0), spine=(0, 8, 0), chest=(4, 10, 0), neck=(0, -12, 0), head=(0, -16, 0),
                 footL=(0.16, 0.13, ANKLE), fyawL=10, footR=(-0.2, -0.1, ANKLE + 0.02), toeR=-26, fyawR=-12,
                 handL=(0.36, 0.3, 0.86), aimL=(0.8, 0.3, -0.5), handR=(0.2, -0.4, 0.8), aimR=(0.6, -0.5, -0.6), wind=(-2.0, 0, 2.0))
    lurch = pose(crash, body=(0.16, -0.01, -0.22), hips=(4, 30, 0), footR=(0.02, -0.1, 0.2), toeR=-30,
                 handL=(0.42, 0.34, 0.98), aimL=(0.7, 0.5, 0.1), handR=(-0.16, -0.44, 1.02), aimR=(-0.5, -0.7, 0.2), wind=(-2.0, 0, 0))
    catch = pose(b, body=(0.1, -0.01, -0.2), hips=(14, 16, -2), spine=(-2, 6, 0), chest=(-4, 6, 0), neck=(-2, -8, 0), head=(-4, -10, 0),
                 footR=(0.24, -0.1, ANKLE), fyawR=-4, footL=(-0.08, 0.13, ANKLE + 0.01), toeL=-18, fyawL=24,
                 handL=(0.2, 0.34, 0.9), aimL=(0.7, 0.3, -0.6), handR=(0.18, -0.34, 0.84), aimR=(0.7, -0.3, -0.6))
    rise = mix(catch, b, 0.55, footR=step(catch["footR"], b["footR"], 0.5, 0.03))
    keys = [(0, r), (1, up), (2, fall), (3, crash, 0), (4, lurch), (5.5, catch, 0), (6.5, catch, 0), (9, rise), (11, b, 0)]
    return Clip("board_break", 12, 24, keys, pre=r, shatter=0.5, extra={"while_moving": True}, fx={1: ["burst"], 2: ["burstfade"]})


def death():
    """She is hit, lets go of both pistols, her knees give way and she falls on her back."""
    b = STAND
    hit = pose(b, body=(-0.1, 0.0, -0.05), spine=(0, -10, 0), chest=(-3, -16, -6), head=(-4, -20, 10),
               handR=(0.05, -0.36, 1.0), aimR=(0.3, -0.6, -0.7), handL=(-0.08, 0.34, 1.02))
    buckle = pose(b, body=(-0.12, 0.0, -0.22), hips=(4, -6, 0), spine=(0, -8, 0), chest=(0, -10, -4), neck=(0, -6, 0), head=(-6, -14, 8),
                  footL=(-0.02, 0.14, ANKLE), footR=(0.11, -0.095, ANKLE), kneeL=(1, 0.3, 0), kneeR=(1, -0.3, 0),
                  handR=(0.1, -0.44, 0.94), aimR=(0.4, -0.7, -0.6), elbowR=(-0.3, -1, 0),
                  handL=(-0.05, 0.44, 0.98), aimL=(0, 0.5, -0.86), elbowL=(-0.3, 1, 0))
    tip = pose(buckle, rot=(0, -40, 0), pivot=(-0.12, 0, 0), body=(-0.08, 0.0, -0.12), head=(-8, -18, 8),
               handR=(0.0, -0.48, 1.12), aimR=(0.3, -0.9, 0.2), handL=(0.0, 0.48, 1.14), aimL=(0.2, 0.9, 0.2))
    lying = pose(b, rot=(0, -86, 0), pivot=(-0.14, 0, 0), move=(0, 0, 0.035), body=(0, 0, 0), hips=(0, 0, 0), spine=(0, 0, 0),
                 chest=(0, 0, 0), neck=(0, 0, 0), head=(24, -4, 0),
                 footL=(0.03, 0.15, ANKLE), fyawL=20, footR=(0.06, -0.12, 0.125), fyawR=-10, kneeR=(1, -0.2, 0.3),
                 handR=(-0.18, -0.5, 1.1), aimR=(0.0, -0.8, -0.6), elbowR=(-0.2, -1, -0.6),
                 handL=(-0.18, 0.48, 1.2), aimL=(0.0, 0.9, -0.3), elbowL=(-0.2, 1, -0.6))
    bounce = pose(lying, rot=(0, -80, 0), move=(0, 0, 0.055))
    return Clip("death", 20, 14, [(0, b), (2, hit, 0), (5, buckle, 0.5), (8, tip), (11, lying, 0), (12, bounce, 0), (14, lying, 0),
                                  (19, lying, 0)], drop=2.2)


KNEEL = pose(STAND, body=(-0.04, 0.0, -0.36), hips=(8, 8, 0), spine=(0, 4, 0), chest=(4, 6, 0), neck=(0, 8, 0), head=(-4, 14, 0),
             footL=(0.22, 0.12, ANKLE), fyawL=8, footR=(-0.3, -0.1, 0.1), toeR=-70, fyawR=-4, kneeR=(1, -0.1, -1),
             handR=(0.2, -0.25, 0.64), aimR=(0.4, -0.2, -0.9), elbowR=(-0.5, -1, -0.2),
             handL=(0.31, 0.15, 0.88), aimL=(0.9, -0.3, -0.3), elbowL=(-0.2, 1, 0.2))


def spawn():
    """She rises out of a splash: a dome of water bursts, she stands up out of it flinging the drops off her pistols."""
    b = STAND
    k = pose(KNEEL, handL=(0.24, 0.2, 0.62), aimL=(0.5, 0.2, -0.85), head=(-4, 20, 0))
    rise = pose(b, body=(-0.02, 0.0, -0.11), hips=(10, 4, 0), chest=(0, 2, 0), head=(-6, 2, 0),
                handR=(0.16, -0.42, 0.98), aimR=(0.5, -0.8, -0.2), elbowR=(-0.4, -0.8, -0.5),
                handL=(0.12, 0.42, 0.98), aimL=(0.5, 0.8, -0.2), elbowL=(-0.4, 0.8, -0.5), wind=(0, 0, 2.0))
    tall = pose(b, body=(-0.01, 0.0, 0.01), hips=(10, -2, 0), chest=(0, -6, 0), head=(-6, -8, 0), toeL=-10, toeR=-10,
                handR=(0.1, -0.5, 1.2), aimR=(0.3, -0.8, 0.5), elbowR=(-0.3, -0.6, -0.8), spinR=200,
                handL=(0.06, 0.5, 1.2), aimL=(0.3, 0.8, 0.5), elbowL=(-0.3, 0.6, -0.8), spinL=200, wind=(0, 0, 0.5))
    twirl = pose(b, body=(-0.01, 0.01, -0.02), handR=(0.16, -0.32, 0.96), aimR=(0.8, -0.3, -0.2), spinR=360,
                 handL=(0.1, 0.32, 0.95), aimL=(0.8, 0.3, -0.2), spinL=360)
    end = pose(b, spinR=360, spinL=360)
    keys = [(0, k), (2, k, 0), (5, rise), (7, tall, 0.5), (10, twirl), (15, end, 0)]
    return Clip("spawn", 16, 15, keys, fx={0: ["geyser_0"], 1: ["geyser_1"], 2: ["geyser_2"], 3: ["geyser_3"], 4: ["geyser_4"], 5: ["geyser_5"],
                                           6: ["geyser_6"]})


def recall():
    """Kneeling, the pistols holstered, one forearm on her knee, while streams of water circle her."""
    k1 = pose(KNEEL, body=(-0.04, 0.0, -0.372), chest=(4, 8, 0), head=(-4, 16, 0), shL=(2, 0), shR=(2, 0), handL=(0.31, 0.15, 0.872))
    return Clip("recall", 16, 8, [(0, KNEEL), (8, k1)], loop=True, guns={"L": [(0, "holster")], "R": [(0, "holster")]},
                fx={f: ["orbit"] for f in range(16)})


# ------------------------------------------------------------------------------ riding ---

def _wave(f, cycles=1.0, phase=0.0):
    return math.sin(2 * math.pi * (cycles * f / 12.0 + phase))


def _rz(deg, v):
    a = math.radians(deg)
    return (v[0] * math.cos(a) - v[1] * math.sin(a), v[0] * math.sin(a) + v[1] * math.cos(a), v[2])


def _glide(name, fps, fn, extra=None, fx=None):
    """A riding locomotion clip: 12 frames, looping; all of them share one phase (s, c: one cycle, s2: two cycles)."""
    keys = [(f, fn(_wave(f), _wave(f, 1, 0.25), _wave(f, 2))) for f in range(12)]
    return Clip("mounted:" + name, 12, fps, keys, loop=True, extra=extra, fx={f: fx for f in range(12)} if fx else None)


def m_idle_pose(s=0.0, c=0.0):
    return pose(CRUISE, board=(0, 0, 0.022 * s), brot=(4.0 * c, 1.2 * s, 1.5 * c),
                body=add(CRUISE["body"], (0.01, 0.0, 0.085 - 0.012 * s)), hips=(-52 - 2.5 * c, 3, 0), chest=(9, 1 - 1.5 * s, 0),
                head=(26 - 1.5 * c, -4, 0),
                handL=(0.3, 0.2, 0.9 + 0.012 * s), aimL=(0.8, 0.2, -0.57), handR=(-0.24, -0.31, 0.88 - 0.012 * s),
                aimR=(-0.1, -0.5, -0.86), wind=(0.0, 0.0, 0.0))


def m_idle():
    """Hovering in place: a slow bob, the board yaws a few degrees back and forth, she rides it out in her knees."""
    return _glide("idle", 10, lambda s, c, s2: m_idle_pose(s, c))


def m_run():
    """Cruising: a steady glide with her knees working, the scarf streaming straight back."""
    def fn(s, c, s2):
        return pose(CRUISE, board=(0, 0, 0.01 * s2 + 0.01 * c), brot=(1.5 * s, 1.5 * s, 4.0 * c),
                    body=add(CRUISE["body"], (0.02 * s, -0.016 * c, -0.02 * c - 0.008 * s2)), hips=(-55 + 2 * s, 6 + 2.5 * c, 2 * c),
                    chest=(9 + 3 * c, 3 - 1.5 * s, -2 * c), head=(26 - 2 * c, -6, 0),
                    handL=(0.36 + 0.02 * s, 0.15 + 0.035 * c, 0.98 + 0.035 * s),
                    handR=(-0.3 - 0.02 * s, -0.3 - 0.04 * c, 0.97 - 0.04 * s))
    return _glide("run", 16, fn, {"speed": 345})


def m_accel():
    """Speeding up: crouched low over the front foot, nose a little down, the scarf whipping."""
    def fn(s, c, s2):
        return pose(CRUISE, board=(0, 0, 0.008 * s2), brot=(0.0, -5.5 + 1.0 * s, 1.5 * c), bpiv=(0.2, 0, 0),
                    body=add(CRUISE["body"], (0.07 + 0.012 * s, -0.01, -0.085 - 0.014 * s2)), hips=(-52, 17 + 2 * c, 0), spine=(5, 8, 0),
                    chest=(9, 6 + 1.5 * s, 0), neck=(14, -12, 0), head=(26, -14, 0),
                    handL=(0.42 + 0.02 * s, 0.1, 0.9 + 0.015 * c), aimL=(0.95, 0.05, -0.3), elbowL=(-0.3, 0.6, -0.7),
                    handR=(-0.34, -0.2 - 0.03 * c, 1.08 + 0.035 * s), aimR=(-0.7, -0.4, 0.35), elbowR=(-0.6, -0.6, -0.4),
                    wind=(-11.5, 0, 0))
    return _glide("accel", 16, fn)


def m_brake():
    """Braking: she leans back on her rear foot while the board shoots ahead under her, the nose comes up 18 degrees and
    the tail digs in; the scarf whips forward."""
    def fn(s, c, s2):
        return pose(CRUISE, board=(0.15, 0, -0.055 + 0.008 * s2), brot=(0.0, 18.0 + 1.5 * s, 2.0 * c), bpiv=(-0.5, 0, 0), ride=0.75,
                    body=add(CRUISE["body"], (-0.1, 0.0, -0.02 + 0.01 * s2)), hips=(-55, -6, 0), spine=(5, -4, 0), chest=(9, -4, 0),
                    neck=(14, 4, 0), head=(26, 6, 0),
                    handL=(0.34, 0.3, 1.12 + 0.02 * s), aimL=(0.8, 0.4, 0.2), elbowL=(-0.3, 0.6, -0.7),
                    handR=(-0.2, -0.46, 1.1 - 0.02 * s), aimR=(-0.2, -0.9, 0.2), elbowR=(-0.5, -0.5, -0.7),
                    wind=(7.5, 0, 1.2))
    return _glide("brake", 16, fn, fx=["wake_tail"])


def m_bank(left):
    """Carving a turn: the board rolled 22 degrees into it, her body leaning in, the outside arm out for balance. To her
    left she carves on her heels (her back to the inside), to her right on her toes."""
    def fn(s, c, s2):
        if left:
            return pose(CRUISE, board=(0, 0, 0.01 * s2), brot=(6.0, 1.0 * s, 22.0 + 1.5 * c), ride=0.8,
                        body=add(CRUISE["body"], (0.0, 0.05, -0.05 - 0.012 * s2)), hips=(-55, 14, 0), spine=(5, 6, 0), chest=(9, 4, 0),
                        neck=(11, -6, 0), head=(22, -8, -6),
                        handL=(0.3, 0.0, 1.0 + 0.015 * s), aimL=(0.8, -0.3, -0.5), elbowL=(-0.3, 0.6, -0.7),
                        handR=(-0.24, -0.5, 1.16 - 0.015 * s), aimR=(-0.2, -0.95, 0.1), elbowR=(-0.5, -0.4, -0.8),
                        wind=(-6.5, -4.5, 0))
        return pose(CRUISE, board=(0, 0, 0.01 * s2), brot=(-6.0, 1.0 * s, -22.0 - 1.5 * c), ride=0.8,
                    body=add(CRUISE["body"], (0.0, -0.06, -0.045 - 0.012 * s2)), hips=(-58, 12, 0), spine=(5, 6, 0), chest=(9, 5, 0),
                    neck=(17, -6, 0), head=(30, -8, 6),
                    handL=(0.34, -0.08, 0.88 + 0.015 * s), aimL=(0.75, -0.45, -0.5), elbowL=(-0.3, 0.6, -0.7),
                    handR=(-0.38, -0.12, 1.22 - 0.015 * s), aimR=(-0.85, 0.2, 0.5), elbowR=(-0.6, -0.6, -0.4),
                    wind=(-6.5, 4.5, 0))
    return _glide("bank_l" if left else "bank_r", 16, fn)


def m_drift(left):
    """A hard carve / reversal: the board rolled 32 degrees and yawed 30 into the turn, her body very low, the inside
    hand skimming the ground."""
    def fn(s, c, s2):
        if left:
            return pose(CRUISE, board=(0, 0, 0.02 + 0.008 * s2), brot=(30.0 + 2.0 * s, 2.0, 32.0 + 1.5 * c), ride=0.75,
                        body=add(CRUISE["body"], (-0.02, 0.1, -0.17 - 0.01 * s2)), hips=(-50, -4, 0), spine=(5, -8, 0), chest=(12, -10, 0),
                        neck=(4, 4, 0), head=(12, 6, -8), kneeL=(1.0, 0.45, 0.0), kneeR=(1.0, 0.1, 0.0),
                        handL=(0.2, 0.52, 0.5), aimL=(0.5, 0.8, -0.3), elbowL=(-0.3, 0.6, 0.5),
                        handR=(-0.2, -0.5, 1.2 + 0.02 * s), aimR=(-0.3, -0.9, 0.3), elbowR=(-0.5, -0.4, -0.8),
                        wind=(-5.0, -6.5, 0))
        return pose(CRUISE, board=(0, 0, 0.02 + 0.008 * s2), brot=(-30.0 - 2.0 * s, 2.0, -32.0 - 1.5 * c), ride=0.75,
                    body=add(CRUISE["body"], (0.0, -0.1, -0.16 - 0.01 * s2)), hips=(-60, 26, 0), spine=(5, 10, 0), chest=(9, 8, 0),
                    neck=(26, -16, 0), head=(36, -18, 6),
                    handR=(-0.05, -0.62, 0.52), aimR=(0.3, -0.8, -0.5), elbowR=(-0.5, -0.5, 0.5),
                    handL=(0.36, 0.3, 1.2 + 0.02 * s), aimL=(0.8, 0.5, 0.3), elbowL=(-0.3, 0.6, -0.7),
                    wind=(-5.0, 6.5, 0))
    return _glide("drift_l" if left else "drift_r", 16, fn, fx=["rail_l" if left else "rail_r"])


# Riding attacks: (the pistol that fires, the aim in degrees to her left, where her chest turns to, the reach of the
# firing hand). The legs and the board stay in the cruise pose; from the hips up she twists and aims.
RIDE_SHOTS = [("R", 0.0, 12.0, 0.44), ("L", 0.0, -46.0, 0.5), ("R", -45.0, -22.0, 0.47), ("R", -90.0, -52.0, 0.5),
              ("R", -135.0, -96.0, 0.5), ("L", 180.0, 48.0, 0.47), ("L", 135.0, 34.0, 0.5), ("L", 90.0, 6.0, 0.5),
              ("L", 45.0, -30.0, 0.5)]
CHEST_FACE = CRUISE["hips"][0] + CRUISE["spine"][0] + CRUISE["chest"][0]        # where her chest faces while she cruises


def _swing(a, b, t, s):
    """mix(a, b, t) with hand `s` swung around her chest (not straight through it) on its way."""
    p = mix(a, b, t)
    (ax, ay, az), (bx, by, bz) = a["hand" + s], b["hand" + s]
    a0, a1 = math.atan2(ay - CM.y, ax - CM.x), math.atan2(by - CM.y, bx - CM.x)
    d = (a1 - a0 + math.pi) % (2 * math.pi) - math.pi
    if s == "L" and d < -2.4:           # the left hand goes around her left side, the right hand around her right
        d += 2 * math.pi
    if s == "R" and d > 2.4:
        d -= 2 * math.pi
    r = math.hypot(ax - CM.x, ay - CM.y) * (1 - t) + math.hypot(bx - CM.x, by - CM.y) * t
    ang = a0 + d * t
    return pose(p, **{"hand" + s: (CM.x + r * math.cos(ang), CM.y + r * math.sin(ang), az + (bz - az) * t)})


def m_attack(k):
    """One shot from the board. k as in the contract: 0 ahead (right pistol), 1 ahead (left), 2 / 3 / 4 = 45 / 90 / 135
    degrees to her right (right pistol), 5 straight behind (left pistol, looking back over her left shoulder), 6 / 7 / 8 =
    135 / 90 / 45 degrees to her left (left pistol)."""
    s, deg, face, reach = RIDE_SHOTS[k]
    o, sg = ("L", -1.0) if s == "R" else ("R", 1.0)             # the other hand; the side of the firing hand
    r = CRUISE
    d = face - CHEST_FACE
    look = max(-85.0, min(85.0, deg - face))
    aim = pose(r, hips=(r["hips"][0] + 0.4 * d, r["hips"][1], 0), spine=(r["spine"][0] + 0.25 * d, r["spine"][1], 0),
               chest=(r["chest"][0] + 0.35 * d, r["chest"][1], 0), neck=(0.38 * look, -4, 0), head=(0.62 * look, -5, 0),
               **aimed(s, deg, reach), **{
                   "elbow" + s: _rz(face, (-0.2, 0.7 * sg, -0.7)),
                   "hand" + o: add(_rz(face, (-0.12, -0.32 * sg, 0.0)), (CM.x, CM.y, CM.z - 0.24)),
                   "aim" + o: _rz(face, (0.15, -0.5 * sg, -0.85)), "elbow" + o: _rz(face, (-0.5, -0.6 * sg, -0.5))})
    a = math.radians(deg)
    rec = kick(pose(aim, body=add(aim["body"], (-0.015 * math.cos(a), -0.015 * math.sin(a), 0.004)), chest=add(aim["chest"], (4 * sg, -2, 0))), s)
    hold = pose(aim, **aimed(s, deg, reach - 0.03, 0.01, 5.0))
    keys = [(0, _swing(r, aim, 0.3, s)), (1, _swing(r, aim, 0.82, s)), (2, aim, 0), (3, rec, 0), (4.5, hold, 0.6), (6, _swing(r, hold, 0.4, s)),
            (7, r, 0)]
    return Clip("mounted:attack" if k == 0 else f"mounted:attack#{k}", 8, 20, keys, hit=2, fire=s, pre=r, extra={"while_moving": True},
                fx={2: ["spray_" + s], 3: ["mist_" + s]})


def m_cast_q():
    """Toxocyst Overdrive on the board: both pistols twirl overhead and snap out to her sides; the bulbs flare."""
    r = CRUISE
    back = _rz(CHEST_FACE, (-1.0, 0.0, 0.15))
    up = pose(r, body=add(r["body"], (0, 0, 0.03)), chest=(9, -3, 0), head=(26, -12, 0),
              handL=(0.12, 0.15, 1.56), aimL=(0.1, 0.1, 0.99), gupL=back, elbowL=(0.6, 0.6, 0.0), spinL=260,
              handR=(-0.12, -0.15, 1.56), aimR=(-0.1, -0.1, 0.99), gupR=back, elbowR=(-0.6, -0.6, 0.0), spinR=260)
    up2 = pose(up, body=add(r["body"], (0, 0, 0.045)), handL=(0.12, 0.15, 1.58), handR=(-0.12, -0.15, 1.58), spinL=520, spinR=520)
    ol, orr = _rz(CHEST_FACE + 90, (1.0, 0.0, 0.0)), _rz(CHEST_FACE - 90, (1.0, 0.0, 0.0))        # out along her shoulders
    snap = pose(r, body=add(r["body"], (0, 0, -0.03)), chest=(9, 6, 0), head=(26, -8, 0),
                handL=(CM.x + 0.5 * ol[0], CM.y + 0.5 * ol[1], CM.z + 0.02), aimL=(ol[0], ol[1], 0.36), elbowL=(-0.3, 0.3, -0.9), spinL=720,
                handR=(CM.x + 0.5 * orr[0], CM.y + 0.5 * orr[1], CM.z + 0.02), aimR=(orr[0], orr[1], 0.36), elbowR=(-0.3, -0.3, -0.9), spinR=720)
    pulse = pose(snap, body=add(r["body"], (0, 0, -0.015)), handL=add(snap["handL"], (0, 0, 0.05)), aimL=(ol[0], ol[1], 0.7),
                 handR=add(snap["handR"], (0, 0, 0.05)), aimR=(orr[0], orr[1], 0.7))
    end = pose(r, spinL=720, spinR=720)
    keys = [(0, r), (1, up), (2, up2), (3, snap, 0), (4, pulse, 0), (5.5, snap, 0.5), (7.5, mix(snap, end, 0.6)), (9, end, 0)]
    return Clip("mounted:cast_q", 10, 24, keys, hit=3, pre=r, extra={"while_moving": True}, fx={3: ["flare"], 4: ["flare"], 5: ["flarefade"]})


def m_cast_w():
    """The landing after she jumped onto Merulina: her knees take it up, the board dips and comes back, she settles
    into the riding idle."""
    land = pose(LAND, footL=PAD_FOOT_L, footR=PAD_FOOT_R)
    sink = pose(land, body=add(LAND["body"], (0, 0, -0.035)), board=(0, 0, -0.065), brot=(0, -1.0, 1.5), wind=(0, 0, 0.5))
    idle = m_idle_pose()
    over = mix(land, idle, 0.8, body=add(idle["body"], (0, 0, 0.02)), board=(0, 0, 0.02), brot=(0, 1.5, -1.0), wind=(0, 0, -0.5))
    keys = [(0, land), (1, sink, 0.5), (3.2, over), (5, idle, 0)]
    pre = pose(land, pinL=0.0, pinR=0.0, ride=0.0, body=add(LAND["body"], (0, 0, 0.18)), footL=add(PAD_FOOT_L, (0, 0, 0.13)),
               footR=add(PAD_FOOT_R, (0, 0, 0.11)), wind=(0, 0, 3.0))
    return Clip("mounted:cast_w", 6, 24, keys, pre=pre, extra={"while_moving": True}, fx={0: ["splash_board"], 1: ["splashfade_board"]})


def m_cast_e():
    """Sea Snares on the board: a bubble swells above the left pistol, raised over her head, and is let go with a flick."""
    r = CRUISE
    back = _rz(CHEST_FACE, (-1.0, 0.0, 0.1))
    up = pose(r, body=add(r["body"], (0, 0, 0.02)), chest=(13, -2, 0), head=(26, -14, 0),
              handL=(0.16, 0.16, 1.5), aimL=(0.06, 0.04, 1.0), gupL=back, elbowL=(0.6, 0.5, -0.3),
              handR=(-0.3, -0.36, 0.92), aimR=(-0.2, -0.6, -0.78))
    swell = pose(up, body=add(r["body"], (0, 0, 0.005)), handL=(0.16, 0.16, 1.47))
    swell2 = pose(up, body=add(r["body"], (0, 0, -0.01)), handL=(0.16, 0.16, 1.45))
    flick = pose(up, body=add(r["body"], (0, 0, 0.05)), chest=(13, -6, 0), handL=(0.17, 0.17, 1.6), shL=(14, 0), wind=(-8.0, 0, 2.0))
    over = pose(flick, body=add(r["body"], (0, 0, 0.035)), handL=(0.17, 0.17, 1.57), aimL=(0.2, 0.1, 0.97))
    keys = [(0, r), (1, up), (2, swell), (3, swell2, 0), (4, flick, 0), (5, over, 0.4), (7, over, 0), (9, mix(over, r, 0.6)), (11, r, 0)]
    return Clip("mounted:cast_e", 12, 24, keys, hit=4, fire="L", pre=r, extra={"while_moving": True},
                fx={1: ["bubble_1"], 2: ["bubble_2"], 3: ["bubble_3"], 4: ["pop_L"], 5: ["mist_L"]})


def m_cast_r():
    """Riptide on the board: she dips, then thrusts the right pistol skyward and fires."""
    r = CRUISE
    back = _rz(CHEST_FACE, (-1.0, 0.0, 0.0))
    coil = pose(r, body=add(r["body"], (0, 0, -0.06)), hips=(-55, 12, 0), handR=(-0.24, -0.3, 0.84), aimR=(-0.3, -0.4, -0.86),
                handL=(0.3, 0.1, 0.9), aimL=(0.8, 0.0, -0.6))
    rise = pose(r, body=add(r["body"], (0, 0, 0.0)), handR=(-0.2, -0.3, 1.2), aimR=(-0.3, -0.3, 0.9), gupR=add(back, (0, 0, 0.5)),
                elbowR=(-0.6, -0.6, -0.4), handL=(0.32, 0.28, 0.98), aimL=(0.8, 0.5, -0.2), wind=(-8.0, 0, 1.0))
    shot = pose(r, body=add(r["body"], (0, 0, 0.05)), hips=(-55, 2, 0), chest=(5, -5, 0), neck=(14, -10, 0), head=(26, -16, 0),
                handR=(-0.11, -0.14, 1.6), aimR=(0.0, 0.0, 1.0), gupR=back, elbowR=(-0.7, -0.5, 0.2), shR=(14, 0),
                handL=(0.3, 0.36, 1.04), aimL=(0.7, 0.6, 0.25), elbowL=(-0.3, 0.6, -0.7), wind=(-8.0, 0, 2.0))
    rec = pose(shot, body=add(r["body"], (0, 0, 0.02)), handR=(-0.12, -0.15, 1.52), aimR=(0.22, 0.2, 0.95), chest=(5, -2, 0))
    hold = pose(rec, handR=(-0.11, -0.14, 1.56), aimR=(0.06, 0.05, 1.0))
    keys = [(0, r), (2, coil, 0.5), (4, rise), (6, shot, 0), (7, rec, 0), (9, hold, 0.4), (11.5, mix(hold, r, 0.65)), (13, r, 0)]
    return Clip("mounted:cast_r", 14, 24, keys, hit=6, pre=r, extra={"while_moving": True},
                fx={6: ["spray_R", "fountain_R"], 7: ["mist_R", "fountainfade_R"]})


def m_death():
    """She is hit on the board: Merulina shatters under her, she is thrown backward off the pieces and lands on her back."""
    r = CRUISE
    ahead = 0.3                 # she comes to lie this much further forward than on foot: her scarf trails behind her
    lying = pose(death().keys[4][1], move=(ahead, 0, 0.035))
    jolt = pose(r, board=(0, 0, -0.04), brot=(0, 8, -10), body=add(r["body"], (-0.03, 0, 0.04)), spine=(5, -8, 0), chest=(9, -12, 0),
                head=(26, -16, 0), handL=(0.2, 0.36, 1.26), aimL=(0.5, 0.5, 0.7), handR=(-0.24, -0.44, 1.24), aimR=(-0.4, -0.6, 0.7))
    thrown = pose(jolt, ride=0.0, pinL=0.0, pinR=0.0, rot=(0, -28, 0), pivot=(0, 0, 0.9), body=(-0.06, 0.0, 0.34), hips=(-40, -10, 0),
                  footL=(0.26, 0.04, 0.52), toeL=-30, footR=(-0.22, -0.04, 0.5), toeR=-30, fyawL=-20, fyawR=-50,
                  handL=(0.1, 0.5, 1.3), handR=(-0.2, -0.52, 1.28), wind=(-4.0, 0, -2.0))
    tumble = mix(thrown, lying, 0.5, rot=(0, -62, 0), pivot=(0, 0, 0.9), move=(-0.1 + ahead * 0.5, 0, 0.1), body=(-0.04, 0.0, 0.2),
                 footL=(0.2, 0.08, 0.4), footR=(-0.1, -0.08, 0.36), wind=(-2.0, 0, 2.0))
    drop = pose(lying, rot=(0, -84, 0), move=(ahead, 0, 0.17), footL=(0.03, 0.15, ANKLE + 0.1), footR=(0.06, -0.12, 0.2), wind=(0, 0, 3.0))
    bounce = pose(lying, rot=(0, -80, 0), move=(ahead, 0, 0.055))
    keys = [(0, r), (1, jolt, 0), (3, thrown), (5, tumble), (7, drop), (9, lying, 0), (10, bounce, 0), (12, lying, 0), (19, lying, 0)]
    return Clip("mounted:death", 20, 14, keys, pre=r, shatter=1.3, drop=1.9, fx={2: ["burst"], 3: ["burstfade"]})


def m_recall():
    """Recalling on the board: Merulina turns slowly on the spot, once around per loop, while water circles them."""
    a = pose(m_idle_pose(), handL=(0.26, 0.26, 0.94), aimL=(0.6, 0.5, -0.6), handR=(-0.22, -0.36, 0.92), aimR=(-0.3, -0.6, -0.74))
    b = pose(a, board=(0, 0, 0.03), body=add(a["body"], (0, 0, -0.012)), handL=(0.26, 0.26, 0.955), handR=(-0.22, -0.36, 0.905))
    c = Clip("mounted:recall", 16, 8, [(0, a), (8, b)], loop=True, fx={f: ["orbit"] for f in range(16)})
    c.turn = 360.0 / 16         # degrees per frame the board (and she with it) turns: bake() adds it to the pose's yaw
    return c


# ----------------------------------------------------- optional reactions (both forms) ---
# A form inherits every on-foot clip it does not replace, so each of these has a riding version: without one she
# would be drawn standing on the ground while she rides.

def hurt():
    """Flinch from a big hit while idle."""
    b = STAND
    hit = pose(b, body=(-0.08, 0.012, -0.05), spine=(-3, -6, 1), chest=(-3, -14, -4), head=(0, -14, 8), shL=(7, 0), shR=(7, 0),
               handR=(0.06, -0.31, 0.92), aimR=(0.5, -0.5, -0.7), handL=(0.0, 0.31, 0.92), aimL=(0.5, 0.5, -0.7), wind=(2.0, 0, 0))
    ease = pose(hit, body=(-0.06, 0.012, -0.045), wind=(0, 0, 0))
    return Clip("hurt", 8, 20, [(0, b), (1, hit, 0), (3, ease), (7, b, 0)])


def stun():
    """Dazed: she slumps and sways, pistols hanging. Frames 4.. loop."""
    b = STAND
    slump = pose(b, body=(-0.02, 0.0, -0.1), hips=(4, 6, 0), spine=(0, 8, 0), chest=(0, 10, 0), neck=(0, 10, 0), head=(-4, 16, 0),
                 handR=(0.12, -0.24, 0.7), aimR=(0.4, -0.2, -0.9), handL=(0.02, 0.24, 0.72), aimL=(0.2, 0.2, -0.96), elbowL=(-0.8, 0.5, 0))
    a = pose(slump, chest=(0, 10, 4), head=(-4, 16, 10), body=(-0.02, 0.025, -0.1))
    c = pose(slump, chest=(0, 10, -4), head=(-4, 16, -10), body=(-0.02, -0.025, -0.105))
    return Clip("stun", 14, 10, [(0, b), (3, slump, 0.5), (4, a), (9, c), (14, a)], extra={"loop_from": 4, "loop": True})


def fidget():
    """Now and then while idle: she twirls the right pistol, then blows the last drops off its nozzle."""
    b = STAND
    lift = pose(b, chest=(-8, 0, 2), head=(-10, 4, 2), handR=(0.2, -0.26, 1.02), aimR=(0.9, -0.1, 0.3), elbowR=(-0.4, -0.8, -0.5))
    spin1 = pose(lift, spinR=360, handR=(0.21, -0.26, 1.04))
    spin2 = pose(lift, spinR=720, handR=(0.2, -0.26, 1.02))
    blow = pose(lift, spinR=720, handR=(0.17, -0.13, 1.2), aimR=(0.25, 0.25, 0.94), gupR=(-0.9, 0.3, 0.3), elbowR=(-0.2, -1, -0.5),
                head=(-14, 2, 0), chest=(-10, -2, 2))
    end = pose(b, spinR=720)
    keys = [(0, b), (3, lift), (7, spin1), (11, spin2, 0.5), (14, blow), (16, blow, 0), (19, end, 0)]
    return Clip("fidget", 20, 15, keys, fx={15: ["mist_R"]})


def m_hurt():
    """Flinch on the board: she is knocked back in her stance, Merulina rocks under her."""
    r = m_idle_pose()
    hit = pose(r, board=(0, 0, -0.03), brot=(0, 4, -7), body=add(r["body"], (-0.03, 0.0, -0.03)), spine=(5, -8, 0), chest=(9, -12, -4),
               head=(26, -14, 6), shL=(7, 0), shR=(7, 0), handL=(0.3, 0.3, 1.08), aimL=(0.7, 0.5, 0.2),
               handR=(-0.26, -0.42, 1.06), aimR=(-0.3, -0.8, 0.2), wind=(2.0, 0, 0))
    ease = pose(hit, board=(0, 0, 0.01), brot=(0, -2, 4), wind=(0, 0, 0))
    return Clip("mounted:hurt", 8, 20, [(0, r), (1, hit, 0), (3, ease), (7, r, 0)])


def m_stun():
    """Dazed on the board: slumped over her knees while Merulina wobbles. Frames 4.. loop."""
    r = m_idle_pose()
    slump = pose(r, body=add(r["body"], (0.0, 0.0, -0.05)), hips=(-52, 8, 0), spine=(5, 8, 0), chest=(9, 10, 0), neck=(8, 10, 0), head=(14, 16, 0),
                 handL=(0.26, 0.2, 0.74), aimL=(0.5, 0.2, -0.85), handR=(-0.2, -0.3, 0.72), aimR=(-0.2, -0.4, -0.9))
    a = pose(slump, brot=(3, 0, 5), chest=(9, 10, 4), head=(14, 16, 10), body=add(slump["body"], (0, 0.02, 0)))
    c = pose(slump, brot=(-3, 0, -5), chest=(9, 10, -4), head=(14, 16, -10), body=add(slump["body"], (0, -0.02, 0)))
    return Clip("mounted:stun", 14, 10, [(0, r), (3, slump, 0.5), (4, a), (9, c), (14, a)], extra={"loop_from": 4, "loop": True})


def m_fidget():
    """Now and then while she hovers: she pops Merulina's nose up, lets it drop back and twirls the right pistol."""
    r = m_idle_pose()
    pop = pose(r, board=(0, 0, 0.03), brot=(0, 12, 0), bpiv=(-0.45, 0, 0), ride=0.8, body=add(r["body"], (-0.06, 0, 0.0)),
               handR=(-0.2, -0.36, 1.1), aimR=(-0.2, -0.7, 0.5), spinR=200, handL=(0.3, 0.28, 1.02), aimL=(0.8, 0.4, 0.0))
    back = pose(r, board=(0, 0, -0.03), brot=(0, -3, 0), bpiv=(-0.45, 0, 0), body=add(r["body"], (0.02, 0, -0.04)), spinR=540,
                handR=(-0.22, -0.34, 1.0), aimR=(-0.2, -0.7, 0.2))
    settle = pose(r, board=(0, 0, 0.015), spinR=720)
    return Clip("mounted:fidget", 18, 15, [(0, r), (4, pop), (8, back), (12, settle), (17, pose(r, spinR=720), 0)])


def foot_clips():
    return [idle(), run(), attack(0), attack(1), cast_q(), cast_w(), cast_e(), cast_r(), dismount(), board_break(), death(), spawn(), recall(),
            hurt(), stun(), fidget()]


def mounted_clips():
    return [m_idle(), m_run(), m_accel(), m_brake(), m_bank(True), m_bank(False), m_drift(True), m_drift(False),
            *[m_attack(k) for k in range(9)], m_cast_q(), m_cast_w(), m_cast_e(), m_cast_r(), m_death(), m_recall(),
            m_hurt(), m_stun(), m_fidget()]


def all_clips():
    return foot_clips() + mounted_clips()
