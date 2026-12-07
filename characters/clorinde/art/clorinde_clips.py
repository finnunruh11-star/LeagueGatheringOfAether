"""Clorinde's animation clips: key poses per frame (see clorinde_anim.NEUTRAL for the parameters).

Hand positions are in rig space but carried along with the chest's translation, so a hand at
(0.4, 0.1, 1.2) stays in front of her while she bobs, crouches or lunges.
Every one-shot starts and ends on its stance (STAND with the sword, VREADY with the pistol drawn),
so cross-fades into idle are seamless. The exceptions are the Last Lightfall shots (`cast_r`), which
snap from one shot pose to the next and are closed by `cast_r_end`.

How the game plays a one-shot (see "Sprites" in characters/MODDING.md): the frames up to `hit` are
stretched over the ability's wind-up (with `extra={"strike": n}` the frames n..hit play at the clip's
fps and end exactly on the hit), `hit`..`land` are stretched over the dash the ability starts, the rest
plays at `fps`. The frame counts, fps and marks of the cast clips are what the abilities in
character.json are timed for:
    cast_q / cast_q@vigil     flashbang: the pistol is punched forward, the flash goes off on `hit`
    cast_w / cast_w@vigil     Surging Blade: rising cut, the crescent projectile leaves on `hit`
    cast_e                    draws the pistol, Night Vigil starts on `hit`
    cast_e_recast             Impale the Night: coil (0..hit), flight (hit..land), deep lunge
    cast_e_pact               the same lunge at full Bond of Life (crimson), then a flick of the blade
    cast_r, cast_r#1, #2      Last Lightfall: one blink-in shot each, restarted every blink (both stances)
    cast_r_end / @vigil       the landing after the last shot, back into the stance
    run_start, run_stop / @vigil   stance -> run frame 0, mid-stride -> stance
"""
import math

from clorinde_anim import add, pose

HOLSTER_GRIP = (-0.07, 0.205, 0.935)
HOLSTER_AIM = (-0.41, 0.11, -0.91)


class Clip:
    def __init__(self, name, frames, fps, keys, loop=False, hit=None, land=None, pistol=0, trail=(), fx=None, extra=None,
                 stride=0.0, pre=None):
        self.name, self.frames, self.fps, self.loop = name, frames, fps, loop
        self.pre = pre                  # pose the cloth starts from: it whips into the first key over a couple of frames
        self.keys = [(k[0], k[1], k[2] if len(k) > 2 else 1.0) for k in keys]
        self.hit, self.land = hit, land
        self.pistol = pistol if isinstance(pistol, list) else [(0, pistol)]     # [(from frame, 0/1)]
        self.trail = list(trail)                                                # [(t0, t1)] sword trail baked into the frames
        self.fx = fx or {}                                                      # {frame: [effect names]}
        # more keys for the animation's JSON entry, e.g. "strike", "afterimage", "trail": {"from", "to", "fade", "width"} (the
        # game draws the sword trail over those frames along the blade path that `clorinde_render.py -- sockets` records)
        # and "aim": [socket, socket] (the game turns the sprite so that this line points along the dash)
        self.extra = extra or {}
        self.stride = stride                                                    # meters per loop (run cycles)

    def pistol_at(self, f):
        v = 0
        for t, x in self.pistol:
            if f >= t:
                v = x
        return v

    def trail_at(self, t):
        return any(a <= t <= b for a, b in self.trail)


# ------------------------------------------------------------------------------ stances ---

STAND = pose(
    body=(-0.012, 0.014, -0.03),
    hips=(14, 2, -3), spine=(-3, 1, 1), chest=(5, 0, 2), neck=(-7, 0, 0), head=(-9, -3, 3),
    footL=(-0.07, 0.15, 0.085), fyawL=30, footR=(0.1, -0.085, 0.085), fyawR=-4,
    handR=(0.15, -0.27, 0.87), aimR=(0.62, -0.42, -0.66), elbowR=(-0.7, -0.6, -0.3),
    handL=(-0.07, 0.22, 0.99), aimL=(-0.2, 0.3, -0.93), elbowL=(-0.2, 1.0, 0.1), rollL=0.0,
)

VREADY = pose(
    STAND,
    body=(0.0, -0.01, -0.06),
    hips=(-10, 3, -2), spine=(-4, 2, 0), chest=(-10, 1, 0), neck=(8, 0, 0), head=(12, -2, 0),
    footL=(0.13, 0.12, 0.085), fyawL=6, footR=(-0.12, -0.14, 0.085), fyawR=-32,
    handL=(0.38, 0.13, 1.17), aimL=(1.0, -0.06, -0.08), elbowL=(-0.2, 0.8, -0.7),
    handR=(0.0, -0.3, 0.92), aimR=(0.45, -0.58, -0.68), elbowR=(-0.7, -0.6, -0.2),
)


def stance(vigil):
    return VREADY if vigil else STAND


def V_(name, vigil):
    return name + ("@vigil" if vigil else "")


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


# ---------------------------------------------------------------------------- idle/run ---

def idle():
    b = STAND
    k1 = pose(b, body=(-0.016, 0.016, -0.042), chest=(5, -2, 2), shL=(2.5, 0), shR=(2.5, 0), head=(-8, -1, 4),
              aimR=(0.66, -0.4, -0.63), handR=(0.155, -0.27, 0.865), handL=(-0.07, 0.22, 0.985))
    return Clip("idle", 20, 10, [(0, b), (10, k1)], loop=True)


def idle_vigil():
    b = VREADY
    k1 = pose(b, body=(0.0, -0.01, -0.072), chest=(-10, -1.5, 0), shL=(2, 0), shR=(2, 0), head=(12, -1, 1),
              handL=(0.375, 0.13, 1.155), aimL=(1.0, -0.06, -0.12))
    return Clip("idle@vigil", 16, 10, [(0, b), (8, k1)], loop=True, pistol=1, fx={3: ["spark_pistol"], 11: ["spark_pistol"]})


RUN_L = [  # left ankle (x, z, toe pitch) over the 12 frame cycle; the right foot is half a cycle later
    (0.42, 0.085, 10), (0.22, 0.085, 0), (0.02, 0.085, 0), (-0.18, 0.09, -4), (-0.38, 0.12, -28), (-0.48, 0.22, -48),
    (-0.44, 0.34, -55), (-0.26, 0.42, -35), (0.04, 0.39, -8), (0.31, 0.29, 8), (0.45, 0.18, 16), (0.47, 0.11, 14)]
RUN_Z = [-0.05, -0.08, -0.065, -0.035, -0.012, 0.0]


def run(vigil):
    keys = []
    for f in range(12):
        lx, lz, lt = RUN_L[f]
        rx, rz, rt = RUN_L[(f + 6) % 12]
        ph = 1.0 if f < 6 else -1.0                    # +1 while the left leg is in front
        import math
        c = math.cos(f / 12 * 2 * math.pi)             # +1 at frame 0 (left foot forward), -1 at frame 6
        p = pose(
            body=(0.02, 0.012 * c, RUN_Z[f % 6] - 0.01), hips=(-11 * c, 9, 2 * c), spine=(5 * c, 5, 0), chest=(15 * c, 6, -1 * c),
            neck=(-5 * c, -8, 0), head=(-4 * c, -9, 0),
            footL=(lx, 0.1, lz), toeL=lt, footR=(rx, -0.1, rz), toeR=rt, fyawL=4, fyawR=-4,
            kneeL=(1, 0.1, -0.2), kneeR=(1, -0.1, -0.2),
            wind=(-6.5, 0, 0))
        if vigil:
            p = pose(p, handL=(0.2 + 0.08 * -c, 0.22, 1.08 + 0.04 * -c), aimL=(1.0, 0.05, -0.35), elbowL=(-0.5, 0.7, -0.4))
        else:
            p = pose(p, handL=(0.02 - 0.24 * c, 0.24, 1.04 + 0.1 * -c), aimL=(0.3 - 0.6 * c, 0.1, -0.6 + 0.6 * -c),
                     elbowL=(-0.8, 0.5, -0.2))
        p = pose(p, handR=(-0.02 + 0.14 * c, -0.28, 0.98 + 0.03 * c), aimR=(-0.55, -0.35, -0.75), elbowR=(-0.8, -0.5, -0.2))
        keys.append((f, p))
    return Clip(V_("run", vigil), 12, 18, keys, loop=True, pistol=int(vigil), stride=0.2 * 12)


def run_start(vigil):
    """Stance -> run: the rear foot pushes off, she falls forward into the stride. Ends exactly on run frame 0."""
    b = stance(vigil)
    r0 = run(vigil).keys[0][1]                      # left foot reaching forward, right foot kicked up behind
    fl, fr = b["footL"], b["footR"]
    # per frame: (how far into the run pose, left ankle x / z / toe, right ankle x / z / toe, dip)
    plan = [(0.14, fl[0] + 0.02, 0.10, -14, fr[0] - 0.06, 0.085, -4, -0.035),
            (0.38, fl[0] + (0.44 - fl[0]) * 0.36, 0.17, -10, fr[0] + (-0.46 - fr[0]) * 0.36, 0.088, -12, -0.03),
            (0.62, fl[0] + (0.44 - fl[0]) * 0.70, 0.19, 6, fr[0] + (-0.46 - fr[0]) * 0.72, 0.12, -30, -0.012),
            (0.84, 0.445, 0.14, 15, -0.47, 0.22, -48, 0.0)]
    keys = [(0, b)]
    for f, (u, lx, lz, lt, rx, rz, rt, dip) in enumerate(plan, 1):
        p = mix(b, r0, u)
        keys.append((f, pose(p, body=add(p["body"], (0, 0, dip)), footL=(lx, p["footL"][1], lz), toeL=lt,
                             footR=(rx, p["footR"][1], rz), toeR=rt)))
    keys.append((5, r0))
    return Clip(V_("run_start", vigil), 6, 24, keys, pistol=int(vigil))


def run_stop(vigil):
    """Run -> stance: the front foot plants and skids, the torso rocks back, the coat swings on forward."""
    b = stance(vigil)
    r = run(vigil).keys[0 if vigil else 6][1]       # the stride that has the stance's front foot in front
    front, rear = ("L", "R") if vigil else ("R", "L")
    ff, fr = b["foot" + front], b["foot" + rear]
    rf, rr = r["foot" + front], r["foot" + rear]
    # per frame: (how far into the stance, front ankle part of the skid / toe, rear ankle part of its step / lift / toe,
    #             dip, torso lean, wind x)
    plan = [(1, 0.22, 0.22, 16, 0.30, 0.10, -42, -0.045, -6, 1.5),
            (2, 0.46, 0.55, 8, 0.68, 0.09, -22, -0.06, -9, 4.0),
            (3, 0.66, 0.80, 2, 0.93, 0.03, -8, -0.045, -6, 3.0),
            (4, 0.82, 0.94, 0, 1.0, 0.0, 0, -0.025, -3, 1.2),
            (5, 0.93, 1.0, 0, 1.0, 0.0, 0, -0.01, -1, 0.0)]
    keys = [(0, r)]
    for f, u, fu, ft, ru, lift, rt, dip, lean, wx in plan:
        p = mix(r, b, u)
        over = {"foot" + front: step(rf, ff, fu), "toe" + front: ft, "foot" + rear: step(rr, fr, ru, lift), "toe" + rear: rt}
        keys.append((f, pose(p, body=add(p["body"], (-0.02 * (1 - u), 0, dip)), spine=add(p["spine"], (0, lean * 0.4, 0)),
                             chest=add(p["chest"], (0, lean, 0)), neck=add(p["neck"], (0, -lean * 0.5, 0)), wind=(wx, 0, 0), **over)))
    keys.append((7, b, 0))
    return Clip(V_("run_stop", vigil), 8, 24, keys, pistol=int(vigil), pre=r)


# ----------------------------------------------------------------------------- attacks ---

def attack_thrust():
    b = STAND
    coil = pose(b, body=(-0.07, 0.0, -0.07), hips=(-6, 0, 0), spine=(-2, -2, 0), chest=(-12, -4, 0), neck=(8, 0, 0), head=(10, 0, 0),
                handR=(-0.06, -0.27, 1.12), aimR=(1, 0.06, 0.1), elbowR=(-1, -0.4, -0.2),
                handL=(-0.18, 0.3, 1.22), aimL=(-0.1, 0.3, 0.95), elbowL=(-0.3, 1, -0.2),
                footR=(0.12, -0.085, 0.12), toeR=12)
    coil2 = pose(coil, body=(-0.09, 0.0, -0.08), handR=(-0.1, -0.26, 1.13))
    hit = pose(b, body=(0.2, -0.02, -0.15), hips=(24, 10, 0), spine=(4, 4, 0), chest=(14, 4, 0), neck=(-16, -6, 0), head=(-16, -6, 0),
               footR=(0.56, -0.085, 0.085), toeR=8, fyawR=0, footL=(-0.24, 0.17, 0.085), fyawL=48,
               handR=(0.74, -0.07, 1.2), aimR=(1, 0.06, 0.02), elbowR=(-0.2, -1, -0.4),
               handL=(-0.4, 0.34, 1.3), aimL=(-0.4, 0.4, 0.8), elbowL=(-0.2, 1, -0.4), wind=(-3, 0, 0))
    over = pose(hit, body=(0.22, -0.02, -0.16), handR=(0.77, -0.07, 1.19))
    back = pose(hit, body=(0.1, -0.0, -0.1), hips=(14, 5, 0), handR=(0.45, -0.18, 1.05), aimR=(0.9, -0.1, -0.3),
                footR=(0.3, -0.085, 0.085), handL=(-0.2, 0.3, 1.1), wind=(0, 0, 0))
    return Clip("attack", 14, 20, [(0, b), (3, coil, 0.6), (5, coil2, 0), (6, hit), (7, over, 0.3), (9, back), (13, b, 0)],
                hit=6, extra={"strike": 5, "trail": {"from": 4, "to": 8, "fade": 0.12, "width": 0.6}})


def attack_slash():
    b = STAND
    wind_up = pose(b, body=(-0.04, 0.02, -0.06), hips=(-12, 0, 0), chest=(-20, -6, 4), neck=(10, 0, 0), head=(14, 0, 0),
                   handR=(-0.12, -0.3, 1.52), aimR=(-0.2, -0.35, 0.92), elbowR=(0, -1, 0.4),
                   handL=(0.22, 0.24, 1.2), aimL=(1, 0, 0.2), elbowL=(-0.3, 0.7, -0.6), footR=(0.12, -0.085, 0.11), toeR=10)
    wind_up2 = pose(wind_up, chest=(-24, -7, 5), handR=(-0.16, -0.28, 1.55))
    hit = pose(b, body=(0.12, -0.01, -0.11), hips=(16, 6, 0), spine=(4, 3, 0), chest=(20, 8, -4), neck=(-14, -4, 0), head=(-16, -4, 0),
               handR=(0.52, -0.1, 1.2), aimR=(0.75, 0.55, -0.35), elbowR=(-0.3, -1, -0.3),
               handL=(-0.25, 0.32, 1.15), aimL=(-0.3, 0.3, -0.9), elbowL=(-0.3, 1, 0),
               footR=(0.42, -0.1, 0.085), footL=(-0.12, 0.16, 0.085), fyawL=40)
    follow = pose(hit, chest=(30, 10, -4), handR=(0.34, 0.2, 0.96), aimR=(0.1, 0.85, -0.52), elbowR=(0.2, -1, -0.5))
    back = pose(follow, body=(0.05, 0.0, -0.07), hips=(10, 3, -2), chest=(12, 4, 0), handR=(0.32, -0.12, 0.92),
                aimR=(0.6, 0.0, -0.8))
    # between the wind-up and the hit the blade points the opposite way: a key halfway (over the top, pointing up and
    # forward) keeps the swing turning evenly, so the path the game draws its trail along is a round arc
    swing = mix(wind_up2, hit, 0.5, handR=(0.2, -0.2, 1.5), aimR=(0.67, 0.24, 0.7))
    return Clip("attack#slash", 14, 20, [(0, b), (3, wind_up, 0.6), (4, wind_up2, 0), (4.5, swing), (5, hit), (6, follow, 0.5), (9, back),
                                         (13, b, 0)],
                hit=5, extra={"strike": 4, "trail": {"from": 3, "to": 7, "fade": 0.14, "width": 0.7}})


def _aim(deg):
    """Pre-rotation aim that points at +X (the target) once the body is turned by `deg` (rot z)."""
    import math
    a = math.radians(deg)
    return (math.cos(a), -math.sin(a), 0.0)


# Night Vigil rapid fire, like the game: lean right and crouch slightly, lean left and crouch slightly,
# crouch without leaning, repeat. She holds each pose until the next shot (the game draws a violet
# afterimage of the previous pose), so continuous fire looks like she keeps shuffling around.
SHOT_SIDES = ["r", "l", "r"]        # which way the muzzle swoosh curls for each pose


def shot_poses():
    right = pose(VREADY, body=(0.0, -0.11, -0.11), hips=(-12, 4, -13), spine=(-2, 2, -7), chest=(-14, 2, -9), neck=(8, 0, 6), head=(12, -2, 10),
                 footL=(0.16, 0.15, 0.085), fyawL=8, footR=(-0.1, -0.34, 0.085), fyawR=-40, kneeR=(0.7, -0.7, 0),
                 handL=(0.5, 0.06, 1.2), aimL=(1, 0.02, 0), elbowL=(-0.2, 0.8, -0.7),
                 handR=(-0.12, -0.42, 0.92), aimR=(-0.2, -0.6, -0.77), elbowR=(-0.5, -1, -0.1), wind=(0, 1.5, 0))
    left = pose(VREADY, body=(0.0, 0.11, -0.11), hips=(-8, 4, 13), spine=(-2, 2, 7), chest=(-12, 2, 9), neck=(8, 0, -6), head=(12, -2, -10),
                footL=(0.12, 0.36, 0.085), fyawL=20, kneeL=(0.7, 0.7, 0), footR=(-0.14, -0.1, 0.085), fyawR=-30,
                handL=(0.5, 0.14, 1.24), aimL=(1, -0.04, 0), elbowL=(-0.2, 0.9, -0.5),
                handR=(-0.2, -0.22, 0.98), aimR=(-0.4, -0.3, -0.86), elbowR=(-0.7, -0.7, -0.1), wind=(0, -1.5, 0))
    center = pose(VREADY, body=(0.03, -0.01, -0.2), hips=(-10, 12, 0), spine=(0, 4, 0), chest=(-12, 6, 0), neck=(6, -6, 0), head=(10, -8, 0),
                  footL=(0.2, 0.17, 0.085), fyawL=10, footR=(-0.18, -0.19, 0.085), fyawR=-35, kneeL=(1, 0.5, 0), kneeR=(0.8, -0.6, 0),
                  handL=(0.52, 0.1, 1.12), aimL=(1, -0.02, 0.04), elbowL=(-0.2, 0.9, -0.5),
                  handR=(-0.16, -0.34, 0.92), aimR=(-0.3, -0.5, -0.8), elbowR=(-0.6, -1, 0))
    return [right, left, center]


def _recoil(sp):
    return pose(sp, handL=add(sp["handL"], (-0.05, 0, 0.08)), aimL=add(sp["aimL"], (0, 0, 0.45)), chest=add(sp["chest"], (0, -3, 0)),
                body=add(sp["body"], (-0.015, 0, 0.005)))


def _shot_fx(k):
    side = SHOT_SIDES[k]
    return {0: ["flash_in"], 1: ["star", "crescent_" + side], 2: ["muzzle_small", "crescent_fade_" + side, "spark_pistol"], 3: ["smoke"]}


def attack_vigil():
    poses = shot_poses()
    clips = []
    for k, sp in enumerate(poses):
        hold = pose(sp, body=add(sp["body"], (0, 0, 0.006)), aimL=add(sp["aimL"], (0, 0, 0.04)))
        # snap in, shoot, recoil, then hold the pose ~0.6s (the next shot usually comes first), then ease back
        keys = [(0, sp, 0), (1, sp, 0), (2, _recoil(sp), 0), (4, hold, 0.5), (9, hold, 0), (13, VREADY, 0)]
        name = "attack@vigil" if k == 0 else f"attack@vigil#{k}"
        # "land" ends the part the game squeezes into the attack's short recovery; the hold then plays at its own speed
        clips.append(Clip(name, 14, 12, keys, hit=1, land=3, pistol=1, pre=poses[k - 1], fx=_shot_fx(k), extra={"afterimage": "#b48cff"}))
    return clips


# ------------------------------------------------------------------- vigil transitions ---

def cast_e():
    """Draws the pistol with a twirl by the shoulder and snaps into the aim; Night Vigil starts on the hit frame."""
    b, e = STAND, VREADY
    fl0, fr0, fl1, fr1 = b["footL"], b["footR"], e["footL"], e["footR"]

    def legs(p, right, left, lift_r=0.0, lift_l=0.0):
        """The switch of the feet: the right one steps back first, then the left one steps forward into the aim."""
        return pose(p, footR=step(fr0, fr1, right, lift_r), fyawR=b["fyawR"] + (e["fyawR"] - b["fyawR"]) * right,
                    footL=step(fl0, fl1, left, lift_l), fyawL=b["fyawL"] + (e["fyawL"] - b["fyawL"]) * left)
    reach = pose(b, chest=(8, 2, 7), head=(0, 10, 6), handL=HOLSTER_GRIP, aimL=HOLSTER_AIM, elbowL=(-0.6, 1, 0.2), body=(-0.01, 0.02, -0.05))
    draw = legs(mix(b, e, 0.3, handL=(0.0, 0.27, 1.16), aimL=(0.5, 0.12, -0.72), elbowL=(-0.5, 1, -0.1), head=(4, 4, 4)), 0.5, 0.0, 0.05)
    up = legs(mix(b, e, 0.6, handL=(0.07, 0.28, 1.46), aimL=(0.25, 0.1, 0.96), elbowL=(0, 1, -0.4), head=(12, -6, 0),
                  body=(-0.004, 0.0, -0.045)), 1.0, 0.1, 0.0, 0.03)
    tw1 = legs(mix(b, e, 0.8, handL=(0.08, 0.28, 1.47), aimL=(-0.95, 0.25, 0.3), elbowL=(0, 1, -0.4), head=(13, -5, 0),
                   body=(0.0, -0.005, -0.05)), 1.0, 0.5, 0.0, 0.05)
    tw2 = legs(pose(e, handL=(0.19, 0.24, 1.4), aimL=(0.1, 0.15, -0.98), elbowL=(-0.1, 1, -0.5), head=(13, -4, 0),
                    body=(0.0, -0.01, -0.05)), 1.0, 0.9, 0.0, 0.03)
    snap = pose(e, handL=(0.45, 0.12, 1.22), aimL=(1, -0.04, 0.02), body=(0.025, -0.01, -0.085), chest=(-12, 3, 0), wind=(-1.5, 0, 0))
    settle = pose(e, handL=(0.40, 0.125, 1.21), aimL=(1, -0.05, 0.11), body=(0.005, -0.01, -0.07), chest=(-10, -1, 0))
    return Clip("cast_e", 12, 24, [(0, b), (1, reach, 0), (2, draw), (3, up), (4, tw1), (5, tw2), (6, snap, 0), (7, settle, 0.5), (11, e, 0)],
                hit=6, pistol=[(0, 0), (2, 1)], fx={6: ["spark_burst"], 7: ["spark_pistol"]})


def exit_vigil():
    b, e = VREADY, STAND
    up = pose(b, handL=(0.12, 0.27, 1.42), aimL=(0.1, 0.1, 1.0), elbowL=(0, 1, -0.4))
    tw = pose(up, aimL=(-0.7, 0.3, 0.4))
    hol = pose(e, chest=(8, 2, 7), head=(0, 8, 6), handL=HOLSTER_GRIP, aimL=HOLSTER_AIM, elbowL=(-0.6, 1, 0.2), body=(-0.01, 0.02, -0.05))
    return Clip("exit@vigil", 10, 18, [(0, b), (2, up), (3, tw), (5, hol, 0.3), (6, hol, 0), (9, e, 0)], pistol=[(0, 1), (6, 0)])


def lunge(pact=False):
    """Impale the Night: she coils with the blade level beside her ear (0..hit), flies through the enemies stretched out
    behind the point (hit..land, stretched over the dash) and lands in a deep lunge. The left foot stays the front foot
    from the Night Vigil stance to the landing. `pact`: the empowered lunge at full Bond of Life, in crimson, which ends
    with a flick of the blade (the two delayed cuts).
    From the hit frame to the landing the blade points exactly the same way (`point`): the game turns the sprite so that
    it lies along the dash (extra "aim": the two sockets that give the direction). The game also draws the streaks, the
    trail and the glow of the lance, so the frames only carry sparks on the blade, a glint and the cracks of lightning of
    the kick-off and the landing."""
    b = VREADY
    tint = "_crimson" if pact else ""
    point = (1, 0.02, 0.0)
    coil = pose(b, body=(-0.11, -0.03, -0.22), hips=(-24, 14, 0), spine=(-6, 6, 0), chest=(-22, 8, 0), neck=(20, -8, 0), head=(28, -10, 0),
                handR=(-0.07, -0.31, 1.61), aimR=(1, 0.03, -0.02), elbowR=(-1, -0.6, 0.15),
                handL=(0.36, 0.14, 1.02), aimL=(0.92, 0.0, -0.38), elbowL=(-0.2, 0.8, -0.7),
                footL=(0.16, 0.12, 0.085), fyawL=4, footR=(-0.2, -0.15, 0.085), fyawR=-30, kneeR=(1, -0.5, 0))
    coil0 = mix(b, coil, 0.7, handR=(-0.03, -0.31, 1.57), aimR=(1, 0.02, -0.05), elbowR=(-1, -0.6, 0.1))
    launch = pose(coil, body=(0.14, 0.0, -0.12), hips=(-10, 26, 0), spine=(-2, 8, 0), chest=(-6, 10, 0), neck=(6, -16, 0), head=(8, -18, 0),
                  handR=(0.24, -0.2, 1.43), aimR=point, elbowR=(-0.8, -0.8, -0.1),
                  handL=(0.1, 0.3, 1.0), aimL=(0.6, 0.3, -0.75), elbowL=(-0.2, 1, -0.4),
                  footL=(0.36, 0.12, 0.2), toeL=4, footR=(-0.22, -0.15, 0.1), toeR=-28, wind=(-6, 0, 0))
    fly = pose(launch, body=(-0.17, 0.0, -0.2), hips=(8, 40, 0), spine=(4, 12, 0), chest=(18, 10, 0), neck=(-10, -24, 0), head=(-14, -26, 0),
               handR=(0.8, -0.04, 1.2), aimR=point, elbowR=(-0.2, -1, -0.4),
               handL=(-0.34, 0.32, 1.02), aimL=(-0.9, 0.3, -0.3), elbowL=(0, 1, -0.3),
               footL=(0.12, 0.12, 0.32), toeL=-30, kneeL=(1, 0.1, 0.3), footR=(-0.88, -0.13, 0.57), toeR=-75, kneeR=(1, -0.1, -0.3),
               move=(0, 0, 0.04), wind=(-13, 0, 0))
    fly2 = pose(fly, body=(-0.16, 0.0, -0.215), handR=(0.81, -0.04, 1.195), footR=(-0.9, -0.13, 0.6), footL=(0.14, 0.12, 0.3),
                handL=(-0.36, 0.33, 1.04), move=(0, 0, 0.05))
    fly3 = pose(fly, body=(-0.17, 0.0, -0.205), footR=(-0.89, -0.13, 0.58), handL=(-0.35, 0.31, 1.0), move=(0, 0, 0.045))
    fly4 = pose(fly, body=(-0.14, 0.0, -0.2), hips=(8, 36, 0), footL=(0.3, 0.11, 0.2), toeL=6, kneeL=(1, 0.1, 0), footR=(-0.86, -0.13, 0.5),
                move=(0, 0, 0.03))
    # (the lunge is as deep as the 320 px cell allows: the shadow of the point must stay inside it in every direction)
    land = pose(b, body=(0.14, 0.0, -0.18), hips=(10, 22, 0), spine=(4, 6, 0), chest=(22, 8, 0), neck=(-12, -10, 0), head=(-16, -8, 0),
                handR=(0.8, -0.05, 1.22), aimR=point, elbowR=(-0.2, -1, -0.4),
                handL=(-0.38, 0.3, 1.16), aimL=(-1, 0.2, -0.2), elbowL=(0, 1, -0.3),
                footL=(0.48, 0.1, 0.085), fyawL=0, footR=(-0.41, -0.15, 0.15), toeR=-35, fyawR=-10, wind=(-8, 0, 0))
    over = pose(land, body=(0.17, 0.0, -0.19), handR=(0.83, -0.05, 1.215), wind=(-2, 0, 0))
    hold = pose(land, body=(0.11, 0.0, -0.165), handR=(0.75, -0.07, 1.185), aimR=(0.97, 0, -0.15), wind=(0, 0, 0))
    keys = [(0, coil0, 0), (1, coil, 0), (2, launch), (3, fly), (4, fly2), (5, fly3), (6, fly4), (7, land, 0)]
    fx = {1: ["blade_glint"], 2: ["launch_flash" + tint, "spark_blade" + tint], 7: ["electro_flash_small" + tint, "spark_blade" + tint]}
    for f in (3, 4, 5, 6):
        fx[f] = ["spark_blade" + tint]
    aim = ["sword_base", "sword_tip"]
    if pact:
        hold = pose(land, body=(0.15, 0.0, -0.185), wind=(0, 0, 0))
        ready = pose(hold, handR=(0.62, -0.02, 1.3), aimR=(0.9, 0.16, 0.36), chest=(26, 8, 0), body=(0.14, 0.0, -0.18))
        flick = pose(land, body=(0.07, 0.0, -0.12), hips=(2, 12, 0), spine=(0, 3, 0), chest=(-8, 2, 0), neck=(4, -4, 0), head=(6, -4, 0),
                     handR=(0.2, -0.43, 1.03), aimR=(0.45, -0.7, -0.55), elbowR=(-0.5, -1, 0.1),
                     handL=(-0.14, 0.4, 1.1), aimL=(-0.45, 0.85, -0.25), wind=(2, 0, 0))
        flick2 = pose(flick, body=(0.065, 0.0, -0.115), handR=(0.19, -0.44, 1.02), aimR=(0.43, -0.7, -0.57), wind=(0, 0, 0))
        back = mix(flick2, b, 0.55, footL=step(land["footL"], b["footL"], 0.5, 0.05), footR=step(land["footR"], b["footR"], 0.8, 0.02),
                   toeR=-8)
        keys += [(8, hold, 0), (9, ready, 0.6), (10, flick, 0), (11, flick2, 0), (13, flick2, 0), (15, back), (17, b, 0)]
        fx[10] = ["spark_blade" + tint]
        fx[11] = ["blade_glint"]
        return Clip("cast_e_pact", 18, 24, keys, hit=2, land=7, pistol=1, pre=b, fx=fx,
                    extra={"afterimage": "#ff8fb0", "trail": {"from": 6, "to": 12, "fade": 0.16, "width": 0.8}, "aim": aim})
    rise = mix(hold, b, 0.55, handR=(0.36, -0.24, 1.02), aimR=(0.75, -0.38, -0.45), footL=step(land["footL"], b["footL"], 0.45, 0.05),
               footR=step(land["footR"], b["footR"], 0.8, 0.02), toeR=-8)
    keys += [(8, over, 0.4), (9, hold, 0), (10, pose(hold, body=(0.105, 0.0, -0.16)), 0), (12, rise), (15, b, 0)]
    return Clip("cast_e_recast", 16, 24, keys, hit=2, land=7, pistol=1, pre=b, fx=fx,
                extra={"afterimage": "#c9a2ff", "trail": {"from": 6, "to": 9, "fade": 0.14, "width": 0.6}, "aim": aim})


# --------------------------------------------------------------------------- abilities ---

def cast_q(vigil):
    """Flashbang: the pistol is cocked beside her head while she turns side-on and ducks behind the brim of her hat, then
    punched straight forward with a stomp of the left foot; the flash goes off on the hit frame."""
    b = stance(vigil)
    hit = 3 if vigil else 4
    back, fwd = (-0.05, 0.1) if vigil else (-0.04, 0.15)                # pelvis x while cocked / punching
    stomp = (0.37, 0.12, 0.085) if vigil else (0.34, 0.13, 0.085)
    cocked = pose(b, body=(back, 0.0, -0.11), hips=(-22, 3, 0), spine=(-6, 1, 0), chest=(-26, 0, 0), neck=(12, 6, 0), head=(16, 12, 3),
                  handL=(0.1, 0.29, 1.5), aimL=(0.28, 0.0, 0.96), elbowL=(-0.2, 1, -0.7),
                  handR=(-0.1, -0.34, 0.9), aimR=(0.35, -0.62, -0.7), elbowR=(-0.7, -0.6, -0.2),
                  footL=step(b["footL"], stomp, 0.3, 0.07), toeL=-12, fyawL=8, fyawR=b["fyawR"] - 12)
    punch = pose(cocked, body=(fwd, -0.01, -0.13), hips=(-30, 7, 0), spine=(-6, 3, 0), chest=(-30, 5, 0), neck=(14, 4, 0), head=(18, 10, 4),
                 handL=(0.64, 0.06, 1.37), aimL=(1, -0.02, 0.0), elbowL=(-0.2, 0.6, -0.8),
                 handR=(-0.27, -0.3, 0.96), aimR=(-0.55, -0.6, -0.58), elbowR=(-0.8, -0.5, 0.1),
                 footL=stomp, toeL=0, fyawL=0, fyawR=b["fyawR"] - 22, toeR=-8, wind=(-2.5, 0, 0))
    recoil = pose(punch, body=(fwd - 0.03, -0.01, -0.12), chest=(-28, -1, 0), handL=(0.56, 0.07, 1.46), aimL=(0.9, -0.02, 0.44),
                  wind=(1.5, 0, 0))
    hold = pose(punch, body=(fwd - 0.02, -0.01, -0.12), chest=(-29, 3, 0), neck=(20, 2, 0), head=(30, 4, 0),
                handL=(0.61, 0.06, 1.385), aimL=(1, -0.02, 0.07), wind=(0, 0, 0))
    hold2 = pose(hold, body=(fwd - 0.02, -0.01, -0.115), handL=(0.605, 0.06, 1.38), aimL=(1, -0.02, 0.05))
    fx = {hit: ["flashbang"], hit + 1: ["flashbang_fade"], hit + 2: ["smoke"], hit + 3: ["smoke_rise"]}
    if vigil:
        up = mix(b, cocked, 0.55, handL=(0.26, 0.22, 1.36), aimL=(0.7, -0.02, 0.6))
        lower = mix(hold2, b, 0.55, footL=step(stomp, b["footL"], 0.5, 0.05), handL=(0.5, 0.1, 1.27), aimL=(1, -0.04, -0.18))
        keys = [(0, b), (1, up), (2, cocked, 0), (3, punch, 0), (4, recoil, 0), (5, hold, 0), (6, hold2, 0), (8, lower), (11, b, 0)]
        return Clip("cast_q@vigil", 12, 24, keys, hit=hit, pistol=1, fx=fx)
    reach = pose(b, chest=(8, 2, 7), handL=HOLSTER_GRIP, aimL=HOLSTER_AIM, elbowL=(-0.6, 1, 0.2), body=(-0.01, 0.02, -0.05))
    draw = mix(reach, cocked, 0.5, handL=(0.03, 0.27, 1.2), aimL=(0.72, 0.1, -0.45), elbowL=(-0.4, 1, -0.3), footL=b["footL"], toeL=-6)
    lower = mix(hold2, reach, 0.5, footL=step(stomp, b["footL"], 0.5, 0.06), handL=(0.3, 0.22, 1.14), aimL=(0.72, 0.1, -0.62),
                elbowL=(-0.4, 1, -0.3))
    keys = [(0, b), (1, reach, 0), (2, draw), (3, cocked, 0), (4, punch, 0), (5, recoil, 0), (6, hold, 0), (7, hold2, 0), (9, lower),
            (11, reach, 0.3), (12, reach, 0), (14, b, 0)]
    return Clip("cast_q", 15, 24, keys, hit=hit, pistol=[(0, 0), (2, 1), (12, 0)], fx=fx)


def cast_w(vigil):
    """Surging Blade: she coils the sword back to her left hip, then cuts up and across to the front right with a long
    step of the front foot. The game throws the crescent of lightning on the hit frame (it is not drawn here)."""
    b = stance(vigil)
    front, rear, sg = ("L", "R", 1) if vigil else ("R", "L", -1)
    ff, fr = b["foot" + front], b["foot" + rear]
    lifted = (ff[0] - 0.03, ff[1], 0.1)
    planted = (0.52 if vigil else 0.5, ff[1] + 0.015 * sg, 0.085)
    coil = pose(b, body=(-0.1 if vigil else -0.09, 0.04 * -sg, -0.15), hips=(30, 4, 0), spine=(8, 2, 0), chest=(34, 6, -4),
                neck=(-26, 0, 0), head=(-36, 4, 0),
                handR=(0.1, 0.23, 1.02), aimR=(-0.88, 0.38, -0.28), elbowR=(0.6, -0.6, -0.5),
                handL=(0.25, 0.25, 1.2), aimL=(0.95, 0.15, 0.25) if vigil else (0.8, 0.3, 0.5), elbowL=(-0.3, 0.8, -0.5),
                **{"foot" + front: lifted, "toe" + front: -14, "fyaw" + rear: b["fyaw" + rear] + 10})
    # on the way there the blade goes up in front of her and tips over to the left, clear of her legs and coat
    lift = mix(b, coil, 0.45, handR=(0.3, -0.06, 1.12), aimR=(0.78, 0.2, 0.5), elbowR=(-0.2, -1, -0.5))
    over = mix(b, coil, 0.8, handR=(0.21, 0.1, 1.1), aimR=(-0.1, 0.92, 0.26), elbowR=(0.3, -0.9, -0.5),
               handL=(0.1, 0.32, 0.93) if vigil else (0.02, 0.27, 1.0), aimL=(0.8, 0.25, -0.55) if vigil else (0.3, 0.3, -0.9))
    # halfway through the cut the blade points out to her left, as far from where it started as from where it lets go: the
    # swing turns evenly, so the path the game draws its trail along (4 samples per frame) is a round arc
    mid = pose(coil, body=(0.07, 0.0, -0.17), hips=(10, 8, 0), spine=(2, 4, 0), chest=(4, 6, 0), neck=(-6, -2, 0), head=(-8, -2, 0),
               handR=(0.3, 0.14, 1.04), aimR=(0.3, 0.9, -0.28), elbowR=(0.2, -1, -0.6),
               handL=(0.04, 0.37, 1.2), aimL=(0.6, 0.75, 0.3) if vigil else (0.5, 0.7, 0.3), elbowL=(-0.3, 1, -0.4),
               wind=(-2, 0, 0), **{"foot" + front: step(lifted, planted, 0.55, 0.05), "toe" + front: 6})
    # the cut lets go of the crescent with the blade pointing at the target, then swings on up: a blade that points up
    # reads the same from all 8 directions (one that ends up-and-sideways points straight at the camera in some)
    cut = pose(mid, body=(0.2 if vigil else 0.22, 0.02 * -sg, -0.14), hips=(-14, 10, 0), spine=(-4, 5, 0), chest=(-20, 4, 3),
               neck=(14, -4, 0), head=(20, -6, 0),
               handR=(0.41, -0.3, 1.38), aimR=(0.95, -0.14, 0.28), elbowR=(-0.3, -0.8, -0.5),
               handL=(-0.11, 0.46, 1.19), aimL=(0.1, 0.95, 0.3) if vigil else (-0.3, 0.8, -0.5), elbowL=(-0.3, 1, -0.3),
               wind=(-3, 0, 0), **{"foot" + front: planted, "toe" + front: 0, "toe" + rear: -18, "fyaw" + rear: b["fyaw" + rear] + 14})
    follow = pose(cut, body=(cut["body"][0] + 0.02, cut["body"][1], -0.13), chest=(-32, 2, 4), neck=(16, -4, 0), head=(26, -6, 0),
                  handR=(0.24, -0.42, 1.58), aimR=(0.24, -0.2, 0.95), wind=(-1, 0, 0))
    hold = pose(follow, body=(cut["body"][0] + 0.01, cut["body"][1], -0.125), handR=(0.25, -0.42, 1.55), aimR=(0.3, -0.2, 0.93),
                wind=(0, 0, 0))
    recover = mix(hold, b, 0.55, handR=(0.36, -0.34, 1.2), aimR=(0.86, -0.4, 0.1), **{"foot" + front: step(planted, ff, 0.5, 0.05)})
    keys = [(0, b), (2, lift), (3, over), (4, coil, 0), (5, mid), (6, cut), (7, follow, 0.5), (9, hold, 0), (12, recover), (15, b, 0)]
    return Clip(V_("cast_w", vigil), 16, 24, keys, hit=6, pistol=int(vigil),
                fx={5: ["spark_blade"], 6: ["spark_blade", "blade_flare", "blade_glint"], 7: ["spark_blade"]},
                extra={"strike": 4, "trail": {"from": 4, "to": 8, "fade": 0.2, "width": 0.85}})


def cast_r():
    """Last Lightfall: one blink-in shot. The ability teleports her around the target and restarts this clip on every
    blink (the variants take turns), so she flickers from pose to pose; usually only the first two frames are seen.
    The same clips are used with the sword and during Night Vigil; `cast_r_end` closes the volley."""
    clips = []
    poses = shot_poses()
    for k, sp in enumerate(poses):
        hold = pose(sp, body=add(sp["body"], (0, 0, 0.006)), aimL=add(sp["aimL"], (0, 0, 0.04)))
        side = SHOT_SIDES[k]
        fx = {0: ["blink_in", "star", "crescent_" + side], 1: ["muzzle_small", "crescent_fade_" + side, "spark_pistol"], 2: ["smoke"]}
        clips.append(Clip("cast_r" if k == 0 else f"cast_r#{k}", 5, 30, [(0, sp, 0), (1, _recoil(sp), 0), (3, hold, 0.5), (4, hold, 0)],
                          pistol=1, pre=poses[k - 1], fx=fx, extra={"afterimage": "#c9a2ff"}))
    return clips


def cast_r_end(vigil):
    """The last blink of Last Lightfall: she lands low and wide with the pistol still aimed, rises and goes back to her
    stance (holstering the pistol unless Night Vigil is on)."""
    b = stance(vigil)
    poses = shot_poses()
    wl, wr = (0.3, 0.22, 0.085), (-0.27, -0.26, 0.085)
    low = pose(poses[2], body=(0.02, -0.01, -0.28), hips=(-10, 14, 0), footL=wl, footR=wr, handL=(0.54, 0.1, 1.1), aimL=(1, -0.02, 0.03),
               handR=(-0.18, -0.38, 0.98), aimR=(-0.35, -0.68, -0.5))
    kick = pose(_recoil(low), body=(0.0, -0.01, -0.27))
    half = mix(low, VREADY, 0.5, footL=wl, footR=wr, handL=(0.47, 0.115, 1.16), aimL=(1, -0.04, 0.12))
    fx = {0: ["blink_in", "star"], 1: ["muzzle_small", "spark_pistol"], 2: ["smoke"], 3: ["smoke_rise"]}
    if vigil:
        up = pose(VREADY, body=(0.0, -0.01, -0.075), footL=step(wl, b["footL"], 1.0), footR=wr, handL=(0.4, 0.13, 1.19), aimL=(1, -0.05, 0.0))
        half = pose(half, footL=step(wl, b["footL"], 0.5, 0.05))
        near = pose(VREADY, footR=step(wr, b["footR"], 0.5, 0.04))
        keys = [(0, low, 0), (1, kick, 0), (3, half), (5, up, 0.5), (8, near), (11, b, 0)]
        return Clip("cast_r_end@vigil", 12, 24, keys, pistol=1, pre=poses[1], fx=fx, extra={"afterimage": "#c9a2ff"})
    up = pose(VREADY, body=(0.0, -0.01, -0.075), footL=wl, footR=wr, handL=(0.4, 0.13, 1.19), aimL=(1, -0.05, 0.0))
    hol = pose(STAND, chest=(8, 2, 7), handL=HOLSTER_GRIP, aimL=HOLSTER_AIM, elbowL=(-0.6, 1, 0.2), body=(-0.01, 0.02, -0.05))
    turn = mix(up, hol, 0.35, footR=step(wr, b["footR"], 0.55, 0.06), footL=wl, handL=(0.3, 0.2, 1.2), aimL=(0.85, 0.1, -0.3))
    lower = mix(up, hol, 0.75, footR=b["footR"], footL=step(wl, b["footL"], 0.5, 0.05), handL=(0.12, 0.27, 1.1), aimL=(0.45, 0.12, -0.8),
                elbowL=(-0.5, 1, -0.1))
    keys = [(0, low, 0), (1, kick, 0), (3, half), (5, up, 0.5), (7, turn), (9, lower), (11, hol, 0.3), (12, hol, 0), (15, b, 0)]
    return Clip("cast_r_end", 16, 24, keys, pistol=[(0, 1), (12, 0)], pre=poses[1], fx=fx, extra={"afterimage": "#c9a2ff"})


# ------------------------------------------------------------------------- reactions ---

def hurt(vigil):
    b = stance(vigil)
    hit = pose(b, body=(b["body"][0] - 0.08, b["body"][1], b["body"][2] - 0.02), spine=(0, -6, 0), chest=(b["chest"][0], -14, -5),
               head=(b["head"][0] + 6, -14, 8), shL=(6, 0), shR=(6, 0))
    if vigil:
        hit = pose(hit, handL=(0.3, 0.16, 1.24), aimL=(0.8, 0, 0.5))
    else:
        hit = pose(hit, handR=(0.12, -0.32, 1.02), aimR=(0.5, -0.5, -0.7), handL=(-0.1, 0.3, 1.08))
    return Clip(V_("hurt", vigil), 8, 20, [(0, b), (1, hit, 0), (3, pose(hit, body=(hit["body"][0] + 0.02, hit["body"][1], hit["body"][2]))), (7, b, 0)],
                pistol=int(vigil))


def stun():
    b = STAND
    slump = pose(b, body=(-0.02, 0.0, -0.12), hips=(4, 6, 0), spine=(0, 8, 0), chest=(0, 10, 0), neck=(0, 10, 0), head=(-4, 16, 0),
                 handR=(0.15, -0.26, 0.76), aimR=(0.4, -0.2, -0.9), handL=(0.0, 0.25, 0.82), aimL=(0, 0.2, -1), elbowL=(-0.8, 0.5, 0))
    a = pose(slump, chest=(0, 10, 4), head=(-4, 16, 10), body=(-0.02, 0.025, -0.12))
    c = pose(slump, chest=(0, 10, -4), head=(-4, 16, -10), body=(-0.02, -0.025, -0.125))
    return Clip("stun", 14, 10, [(0, b), (3, slump, 0.5), (4, a), (9, c), (14, a)], extra={"loop_from": 4})


def death():
    b = STAND
    hit = pose(b, body=(-0.1, 0.0, -0.05), spine=(0, -10, 0), chest=(5, -16, -6), head=(-4, -20, 10),
               handR=(0.05, -0.36, 1.08), aimR=(0.3, -0.6, -0.7), handL=(-0.1, 0.34, 1.12))
    buckle = pose(b, body=(-0.12, 0.0, -0.22), hips=(4, -6, 0), spine=(0, -8, 0), chest=(0, -10, -4), neck=(0, -6, 0), head=(-6, -14, 8),
                  footL=(-0.02, 0.15, 0.085), footR=(0.12, -0.1, 0.085), kneeL=(1, 0.3, 0), kneeR=(1, -0.3, 0),
                  handR=(0.1, -0.46, 1.0), aimR=(0.4, -0.7, -0.6), elbowR=(-0.3, -1, 0),
                  handL=(-0.05, 0.46, 1.04), aimL=(0, 0.5, -0.86), elbowL=(-0.3, 1, 0))
    tip = pose(buckle, rot=(0, -40, 0), pivot=(-0.12, 0, 0), body=(-0.08, 0.0, -0.12), head=(-8, -18, 8),
               handR=(0.0, -0.5, 1.2), aimR=(0.3, -0.9, 0.2), handL=(0.0, 0.5, 1.22), aimL=(0.2, 0.9, 0.2))
    lying = pose(b, rot=(0, -86, 0), pivot=(-0.14, 0, 0), move=(0, 0, 0.03), body=(0, 0, 0), hips=(0, 0, 0), spine=(0, 0, 0),
                 chest=(0, 0, 0), neck=(0, 0, 0), head=(28, -6, 0),
                 footL=(0.03, 0.16, 0.085), fyawL=20, footR=(0.06, -0.13, 0.13), fyawR=-10, kneeR=(1, -0.2, 0.3),
                 handR=(-0.2, -0.56, 1.22), aimR=(0.0, -0.8, -0.6), elbowR=(-0.2, -1, -0.6),
                 handL=(-0.2, 0.52, 1.34), aimL=(0.0, 0.9, -0.3), elbowL=(-0.2, 1, -0.6))
    bounce = pose(lying, rot=(0, -80, 0), move=(0, 0, 0.05))
    return Clip("death", 20, 14, [(0, b), (2, hit, 0), (5, buckle, 0.5), (8, tip), (11, lying, 0), (12, bounce, 0), (14, lying, 0),
                                  (19, lying, 0)])


def spawn():
    b = STAND
    kneel = pose(b, body=(-0.05, 0.0, -0.36), hips=(10, 10, 0), spine=(0, 6, 0), chest=(4, 10, 0), neck=(0, 10, 0), head=(-6, 22, 0),
                 footL=(0.26, 0.14, 0.085), fyawL=10, footR=(-0.36, -0.11, 0.1), toeR=-70, kneeR=(1, -0.1, -1),
                 handR=(0.32, -0.15, 0.76), aimR=(0.08, 0.0, -1), elbowR=(-0.4, -1, -0.2),
                 handL=(0.24, 0.18, 0.66), aimL=(0.5, 0.0, -0.86), elbowL=(-0.2, 1, 0.3))
    rise = pose(b, body=(-0.02, 0.0, -0.1), head=(-6, 4, 0), chest=(4, 2, 0), handR=(0.3, -0.18, 1.0), aimR=(0.2, 0, -1))
    salute = pose(b, body=(-0.01, 0.0, -0.035), hips=(8, 0, 0), chest=(6, -2, 0), head=(-6, -4, 0),
                  handR=(0.2, -0.06, 1.48), aimR=(0.12, 0.0, 1.0), elbowR=(0.2, -1, -0.4))
    sweep = pose(b, handR=(0.36, -0.36, 0.98), aimR=(0.55, -0.65, -0.52), chest=(-4, 0, 0))
    return Clip("spawn", 18, 15, [(0, kneel), (3, kneel, 0), (8, rise), (10, salute, 0), (12, salute, 0), (14, sweep), (17, b, 0)],
                trail=[(12.5, 15.0)], fx={10: ["glint"]})


def recall():
    rest = pose(STAND, body=(0.0, 0.0, -0.02), hips=(0, 0, 0), spine=(0, 2, 0), chest=(0, 2, 0), neck=(0, 6, 0), head=(0, 12, 0),
                footL=(0.0, 0.13, 0.085), fyawL=12, footR=(0.0, -0.13, 0.085), fyawR=-12,
                handR=(0.25, -0.035, 1.08), aimR=(0.06, 0.02, -1), elbowR=(-0.2, -1, -0.3),
                handL=(0.27, 0.035, 1.12), aimL=(0.2, -0.2, -0.96), elbowL=(-0.2, 1, -0.3))
    b2 = pose(rest, body=(0.0, 0.0, -0.03), chest=(0, 0.5, 0), head=(0, 13, 0), shL=(2, 0), shR=(2, 0))
    return Clip("recall", 16, 8, [(0, rest), (8, b2)], loop=True)


def fidget():
    b = STAND
    reach = pose(b, chest=(8, 2, 7), head=(0, 10, 6), handL=HOLSTER_GRIP, aimL=HOLSTER_AIM, elbowL=(-0.6, 1, 0.2), body=(-0.01, 0.02, -0.05))
    out = pose(b, handL=(0.14, 0.4, 1.16), aimL=(1, 0.2, 0), elbowL=(-0.3, 1, -0.4), head=(14, 6, 0), chest=(10, 0, 0))
    keys = [(0, b), (2, reach, 0.3), (3, reach, 0), (5, out)]
    spin = [(0, 0, -1), (-1, 0, 0), (0, 0, 1), (1, 0.2, 0)]
    for i in range(8):
        keys.append((6 + i, pose(out, aimL=spin[i % 4])))
    up = pose(out, handL=(0.12, 0.3, 1.42), aimL=(0.05, 0.05, 1), head=(16, -4, 0))
    keys += [(15, up, 0), (17, up, 0), (19, reach, 0.3), (20, reach, 0), (23, b, 0)]
    return Clip("fidget", 24, 15, keys, pistol=[(0, 0), (3, 1), (20, 0)], fx={16: ["smoke"]})


def all_clips():
    return [idle(), run(False), run_start(False), run_stop(False), attack_thrust(), attack_slash(),
            idle_vigil(), run(True), run_start(True), run_stop(True), *attack_vigil(),
            cast_e(), exit_vigil(), lunge(), lunge(pact=True), cast_q(False), cast_q(True), cast_w(False), cast_w(True),
            *cast_r(), cast_r_end(False), cast_r_end(True), hurt(False), hurt(True), stun(), death(), spawn(), recall(), fidget()]
