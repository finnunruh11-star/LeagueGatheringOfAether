"""Pose solver, Merulina, secondary motion and effects for Yareli's sprite animations (runs inside Blender).

A pose is a dict of high-level parameters (see NEUTRAL). Clips are lists of key poses at frame times; every
frame is interpolated (Hermite), solved into armature-space bone matrices, then the scarf tails, the hair lock,
the cape and the sash tail are simulated (Verlet springs, wind, flutter, body collisions).

How a pose is solved (solve()):
  1. Merulina: the board's control bone is placed by `board` (offset), `brot` (yaw, pitch, roll) about `bpiv`; its
     attachment bones (foot_l_pad, foot_r_pad, nose, tail, core) follow it.
  2. body: FK spine from the pelvis, analytic two-bone IK for the arms; a pistol points along `aim` with its bulb
     toward `gup`. Hand positions are rig space, carried along by the translation of the middle of the chest.
  3. `rot`/`pivot`/`move` turn and move the whole body, and `ride` lets it take on the board's motion (1 = she
     banks, pitches, yaws and bobs as one with the board).
  4. legs: two-bone IK from the hips where they ended up to the ankles. A free foot (`pinL`/`pinR` = 0) goes to
     `footL`/`footR` in rig space; a pinned foot (1) stands on its pad of the board, wherever the board is, with
     `padL`/`padR` as an offset in the board's own frame - so she stays planted when it banks, pitches or yaws.
Angles are degrees. Rig space: +X forward, +Y left, +Z up, meters.

This file is not run by itself: yareli_render.py bakes the clips of yareli_clips.py with it (`blender -b -P
yareli_render.py -- clips <out_dir> <clip names>`, see the header there for the whole pipeline).
"""
import math

import bpy
from mathutils import Matrix, Quaternion, Vector

import yareli_model as model

V = Vector
D2R = math.pi / 180.0
ANKLE = model.ANKLE

NEUTRAL = {
    "body": (0.0, 0.0, 0.0),            # pelvis offset
    "hips": (0.0, 0.0, 0.0),            # (twist: + turns left, lean: + forward, side: + leans left), about each bone's head
    "spine": (0.0, 0.0, 0.0),
    "chest": (0.0, 0.0, 0.0),
    "neck": (0.0, 0.0, 0.0),
    "head": (0.0, 0.0, 0.0),
    "shL": (0.0, 0.0), "shR": (0.0, 0.0),           # shoulder (lift, forward)
    "footL": (0.0, 0.09, ANKLE), "footR": (0.0, -0.09, ANKLE),   # ankle positions (rig space) of a free foot
    "toeL": 0.0, "toeR": 0.0,                       # foot pitch, + = toes up
    "fyawL": 0.0, "fyawR": 0.0,                     # foot yaw, + = toes turn left (relative to the board for a pinned foot)
    "kneeL": (1.0, 0.15, 0.0), "kneeR": (1.0, -0.15, 0.0),
    "handR": (0.02, -0.21, 0.74), "aimR": (1.0, 0.0, 0.0), "gupR": (0.0, 0.0, 1.0), "elbowR": (-0.7, -0.5, -0.3), "spinR": 0.0,
    "handL": (0.02, 0.21, 0.74), "aimL": (1.0, 0.0, 0.0), "gupL": (0.0, 0.0, 1.0), "elbowL": (-0.7, 0.5, -0.3), "spinL": 0.0,
    "rot": (0.0, 0.0, 0.0),             # whole-body rotation (x, y, z) about `pivot`, then `move`
    "pivot": (0.0, 0.0, 0.0),
    "move": (0.0, 0.0, 0.0),
    "wind": (0.0, 0.0, 0.0),            # air velocity for the cloth (m/s), e.g. backwards while running
    # Merulina
    "board": (0.0, 0.0, 0.0),           # offset of the board from its rest place (hovering level under her)
    "brot": (0.0, 0.0, 0.0),            # (yaw: + turns left, pitch: + nose up, roll: + left rail down)
    "bpiv": (0.0, 0.0, 0.0),            # the point that rotation turns about, from the middle of the board
    "bvis": 0.0,                        # 0 = no board, 1 = the board; in between a body of water in its shape (forming / dissolving)
    "ride": 0.0,                        # how much of the board's motion her body takes on
    "pinL": 0.0, "pinR": 0.0,           # 1 = the foot is pinned to its pad on the board
    "padL": (0.0, 0.0, 0.0), "padR": (0.0, 0.0, 0.0),       # offset of a pinned ankle from its place above the pad (board space)
}


def pose(base=None, **kw):
    p = dict(NEUTRAL if base is None else base)
    for k, v in kw.items():
        if k not in NEUTRAL:
            raise KeyError(k)
        p[k] = v
    return p


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


# ----------------------------------------------------------------------------- rig data ---

class RigData:
    """Rest data of both armatures (her rig and Merulina's), by bone name."""

    def __init__(self, mdl):
        self.rig, self.brig = mdl.rig, mdl.brig
        self.order, self.owner, self.rest, self.irest, self.parent, self.length = [], {}, {}, {}, {}, {}
        for ob in (mdl.rig, mdl.brig):
            for b in ob.data.bones:
                self.order.append(b.name)
                self.owner[b.name] = ob
                self.rest[b.name] = b.matrix_local.copy()
                self.irest[b.name] = b.matrix_local.inverted()
                self.parent[b.name] = b.parent.name if b.parent else None
                self.length[b.name] = b.length
        self.chains = {name: (model.chain_points(name), parent, model.chain_bones(name)) for name, (_, parent) in model.CHAINS.items()}
        self.board_bones = list(model.BOARD_BONES)
        self.shard_bones = [name for name, _, _, _ in model.shard_ranges()]
        self.pad = {"L": V(model.BOARD_BONES["foot_l_pad"][0]), "R": V(model.BOARD_BONES["foot_r_pad"][0])}
        ft = model.BONES["foot.L"]
        self.foot_pitch = math.atan2(ft[1][2] - ft[0][2], ft[1][0] - ft[0][0])
        self.holster = {s: model.holster_matrix(s) for s in "LR"}
        self.twirl = {s: model.gun_point(s, model.TWIRL_AT) for s in "LR"}


def rot3(tw, ln, sd):
    return (Matrix.Rotation(tw * D2R, 4, "Z") @ Matrix.Rotation(ln * D2R, 4, "Y") @ Matrix.Rotation(-sd * D2R, 4, "X"))


def basis(head, y, zh):
    y = y.normalized()
    z = zh - y * zh.dot(y)
    if z.length < 1e-6:
        z = V((0, 0, 1)) - y * y.z if abs(y.z) < 0.9 else V((1, 0, 0)) - y * y.x
    z.normalize()
    x = y.cross(z)
    return Matrix(((x.x, y.x, z.x, head.x), (x.y, y.y, z.y, head.y), (x.z, y.z, z.z, head.z), (0, 0, 0, 1)))


def two_bone(a, target, l1, l2, pole):
    d = target - a
    dist = min(max(d.length, abs(l1 - l2) + 1e-4), (l1 + l2) * 0.9995)
    dn = d.normalized()
    x = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
    h = math.sqrt(max(l1 * l1 - x * x, 0.0))
    n = pole - dn * pole.dot(dn)
    if n.length < 1e-6:
        n = V((0, 0, -1)) - dn * dn.z
    n.normalize()
    elbow = a + dn * x + n * h
    end = a + dn * dist
    return elbow, end, n


def board_matrix(p):
    """Where the pose puts Merulina: the transform from her rest place."""
    yaw, pitch, roll = p["brot"]
    c = V(model.BOARD_BONES["board"][0]) + V(p["bpiv"])
    return (Matrix.Translation(V(p["board"]) + c) @ Matrix.Rotation(yaw * D2R, 4, "Z") @ Matrix.Rotation(-pitch * D2R, 4, "Y")
            @ Matrix.Rotation(-roll * D2R, 4, "X") @ Matrix.Translation(-c))


BODY_BONES = ["hips", "spine", "chest", "neck", "head"] + [f"{b}.{s}" for s in "LR" for b in ("shoulder", "upper_arm", "forearm", "hand")]


def solve(R, p):
    """Pose dict -> {bone: armature-space matrix} for both rigs. Chains are rigid here (see Sim); the pistols are
    in the hands (see gun_matrix for the holsters)."""
    M = {}
    rest, irest = R.rest, R.irest
    # 1. Merulina and her attachment points
    Db = board_matrix(p)
    for b in R.board_bones + R.shard_bones:
        M[b] = Db @ rest[b]

    # 2. the body in its own frame
    def fk(bone, R3, pre=None):
        par = R.parent[bone]
        head = rest[bone].translation
        local = Matrix.Translation(head) @ R3 @ Matrix.Translation(-head) @ rest[bone]
        m = (M[par] @ irest[par] @ local) if par else local
        M[bone] = (pre @ m) if pre is not None else m

    M["root"] = rest["root"].copy()
    fk("hips", rot3(*p["hips"]), Matrix.Translation(V(p["body"])))
    for b in ("spine", "chest", "neck", "head"):
        fk(b, rot3(*p[b]))
    for s, sg in (("L", 1), ("R", -1)):
        lift, fwd = p["sh" + s]
        fk(f"shoulder.{s}", Matrix.Rotation(-sg * fwd * D2R, 4, "Z") @ Matrix.Rotation(sg * lift * D2R, 4, "X"))
    # hands: rig-space targets carried along by the translation (not the rotation) of the middle of the chest
    sp = Matrix.Translation((M["chest"] @ irest["chest"] @ model.CHEST_MID) - model.CHEST_MID)
    for s, sg in (("L", 1), ("R", -1)):
        ua, fa, hb = f"upper_arm.{s}", f"forearm.{s}", f"hand.{s}"
        S = (M[f"shoulder.{s}"] @ irest[f"shoulder.{s}"] @ rest[ua]).translation
        G = sp @ V(p["hand" + s])
        A = V(p["aim" + s]).normalized()
        U = V(p["gup" + s])
        F = -(U - A * U.dot(A))                         # the grip points away from the pistol's top
        if F.length < 1e-3:
            F = (G - S) - A * (G - S).dot(A)
            if F.length < 1e-3:
                F = V((0, 0, -1)) - A * A.z
        F.normalize()
        W = G - F * (R.length[hb] * 0.45)
        E, Wr, n = two_bone(S, W, R.length[ua], R.length[fa], V(p["elbow" + s]))
        M[ua] = basis(S, E - S, n)
        M[fa] = basis(E, Wr - E, n)
        M[hb] = basis(Wr, F, A)

    # 3. the whole body turned / moved, and carried by the board
    g = Matrix.Translation(V(p["move"])) @ Matrix.Translation(V(p["pivot"])) @ rot3(p["rot"][2], p["rot"][1], -p["rot"][0]) \
        @ Matrix.Translation(-V(p["pivot"]))
    ride = min(max(p["ride"], 0.0), 1.0)
    G4 = ((Db if ride >= 1.0 else Matrix.Identity(4).lerp(Db, ride)) @ g) if ride > 0.0 else g
    if G4 != Matrix.Identity(4):
        for k in BODY_BONES:
            M[k] = G4 @ M[k]

    # 4. legs, from the hips where they are now to the feet (free, or pinned to the board's pads)
    dh = M["hips"] @ irest["hips"]
    qg, qb = g.to_quaternion(), Db.to_quaternion()
    for s, sg in (("L", 1), ("R", -1)):
        th, sh, ft = f"thigh.{s}", f"shin.{s}", f"foot.{s}"
        H = (dh @ rest[th]).translation
        pin = min(max(p["pin" + s], 0.0), 1.0)
        An = g @ V(p["foot" + s])
        Q = qg
        if pin > 0.0:
            An = An.lerp(Db @ (R.pad[s] + V(p["pad" + s]) + V((0, 0, ANKLE))), pin)
            Q = qg.slerp(qb, pin)
        yaw = p["fyaw" + s] * D2R
        knee = (dh.to_3x3() @ V(p["knee" + s])) + (Q @ V((math.cos(yaw), math.sin(yaw), 0))) * 0.5
        K, An, n = two_bone(H, An, R.length[th], R.length[sh], knee)
        M[th] = basis(H, K - H, n)
        M[sh] = basis(K, An - K, n)
        pitch = R.foot_pitch + p["toe" + s] * D2R
        M[ft] = basis(An, Q @ V((math.cos(pitch) * math.cos(yaw), math.cos(pitch) * math.sin(yaw), math.sin(pitch))), Q @ V((0, 0, 1)))

    # 5. pistols in the hands (a twirl spins them around the trigger guard)
    for s in "LR":
        M[f"gun.{s}"] = gun_matrix(R, M, p, s, "hand")
    # chains follow their parent rigidly (the simulation replaces them)
    for name, (pts, parent, bones) in R.chains.items():
        d = M[parent] @ irest[parent]
        for b in bones:
            M[b] = d @ rest[b]
    return M


def gun_matrix(R, M, p, s, where):
    """Armature-space matrix of pistol `s` in the hand (with the pose's twirl) or in its thigh holster."""
    gun = f"gun.{s}"
    if where == "holster":
        return M[f"thigh.{s}"] @ R.irest[f"thigh.{s}"] @ R.holster[s] @ R.rest[gun]
    d = M[f"hand.{s}"] @ R.irest[f"hand.{s}"]
    spin = p["spin" + s]
    if spin:
        c = R.twirl[s]
        d = d @ Matrix.Translation(c) @ Matrix.Rotation(spin * D2R, 4, "Y") @ Matrix.Translation(-c)
    return d @ R.rest[gun]


def to_basis(R, M):
    out = {}
    for b in R.order:
        par = R.parent[b]
        if par:
            out[b] = R.irest[b] @ R.rest[par] @ M[par].inverted() @ M[b]
        else:
            out[b] = R.irest[b] @ M[b]
    return out


def bone_point(R, M, bone, rest_point):
    return M[bone] @ R.irest[bone] @ V(rest_point)


def bone_dir(R, M, bone, rest_dir):
    return ((M[bone] @ R.irest[bone]).to_3x3() @ V(rest_dir)).normalized()


# ------------------------------------------------------------------------ interpolation ---

def _lerp(a, b, t):
    if isinstance(a, tuple):
        return tuple(x + (y - x) * t for x, y in zip(a, b))
    return a + (b - a) * t


def _vec(op, *xs):
    if isinstance(xs[0], tuple):
        return tuple(op(*c) for c in zip(*xs))
    return op(*xs)


def sample(keys, t, loop_len=None):
    """keys: [(time, pose dict, tension)] sorted. Hermite interpolation of every parameter."""
    n = len(keys)
    if loop_len:
        t = t % loop_len
        ext = [(keys[-1][0] - loop_len, keys[-1][1], keys[-1][2])] + list(keys) + [(keys[0][0] + loop_len, keys[0][1], keys[0][2]),
                                                                                  (keys[1 % n][0] + loop_len, keys[1 % n][1], keys[1 % n][2])]
    else:
        if t <= keys[0][0]:
            return dict(keys[0][1])
        if t >= keys[-1][0]:
            return dict(keys[-1][1])
        ext = [keys[0]] + list(keys) + [keys[-1]]
    for i in range(1, len(ext) - 2):
        if ext[i][0] <= t < ext[i + 1][0] or (i == len(ext) - 3):
            break
    (t0, a, e0), (t1, b, e1) = ext[i], ext[i + 1]
    (tp, pa, _), (tn, nb, _) = ext[i - 1], ext[i + 2]
    h = max(t1 - t0, 1e-6)
    u = min(max((t - t0) / h, 0.0), 1.0)
    h00, h10, h01, h11 = 2 * u ** 3 - 3 * u ** 2 + 1, u ** 3 - 2 * u ** 2 + u, -2 * u ** 3 + 3 * u ** 2, u ** 3 - u ** 2
    out = {}
    for k in a:
        va, vb, vp, vn = a[k], b[k], pa[k], nb[k]
        m0 = _vec(lambda x, y: (y - x) / max(t1 - tp, 1e-6) * h * e0, vp, vb) if t1 - tp > 1e-6 else _vec(lambda x: 0.0, va)
        m1 = _vec(lambda x, y: (y - x) / max(tn - t0, 1e-6) * h * e1, va, vn) if tn - t0 > 1e-6 else _vec(lambda x: 0.0, va)
        out[k] = _vec(lambda A, B, C, Dd: h00 * A + h10 * C + h01 * B + h11 * Dd, va, vb, m0, m1)
    return out


# --------------------------------------------------------------------------- simulation ---

CHAIN_SETTINGS = {  # spring to the shape it has at rest (1/s^2), damping (1/s), drag (1/s), collision margin, colliders, flutter
    "scarf": (3.0, 3.3, 3.4, 0.03, ("torso", "headball", "thigh.L", "thigh.R", "upper_arm.L", "upper_arm.R"), 1.0),
    "lock": (140.0, 12.0, 1.5, 0.022, ("torso", "headball", "upper_arm.R"), 0.25),
    "cape": (60.0, 4.0, 2.6, 0.04, ("torso", "upper_arm.L"), 0.3),
    "sash": (50.0, 4.5, 2.2, 0.03, ("thigh.R", "torso"), 0.5),
}
CAPSULE_R = {"thigh.L": 0.085, "thigh.R": 0.085, "shin.L": 0.06, "shin.R": 0.06, "upper_arm.L": 0.05, "upper_arm.R": 0.05}
FLUTTER = 1.1               # how hard the wind shakes the cloth (a wave that runs down each chain)
FLUTTER_FRAMES = 6.0        # frames per flutter cycle: loops of 12 frames repeat seamlessly
PUSH_LOSS = 0.85            # part of the speed a collision gives a cloth point that is lost again


class Sim:
    def __init__(self, R):
        self.R = R
        self.state = {}

    def _targets(self, M, name):
        pts, parent, _ = self.R.chains[name]
        d = M[parent] @ self.R.irest[parent]
        return [d @ q for q in pts]

    def colliders(self, M):
        R = self.R
        out = {}
        for b, r in CAPSULE_R.items():
            h = M[b].translation
            out[b] = (h, h + M[b].col[1].xyz * R.length[b], r)
        hips = M["hips"].translation
        chest_t = M["chest"].translation + M["chest"].col[1].xyz * R.length["chest"]
        out["torso"] = (hips + V((0, 0, 0.02)), chest_t - V((0, 0, 0.03)), 0.122)
        hc = M["head"] @ R.irest["head"] @ model.head_xf(model.HEAD_C)
        out["headball"] = (hc, hc, 0.152)
        return out

    def step(self, M, dt, wind, t=0.0):
        """One step of `dt` seconds toward the pose `M`; `t` = clip time in frames (the flutter's phase)."""
        caps = self.colliders(M)
        wv = V(wind)
        ws = wv.length
        if ws > 0.5:
            wd = wv / ws
            lat = wd.cross(V((0, 0, 1)))
            lat = lat.normalized() if lat.length > 1e-3 else V((0, 1, 0))
            up = lat.cross(wd)
        for ci, name in enumerate(self.R.chains):
            key = "scarf" if name.startswith("scarf") else name
            k_s, k_d, k_drag, margin, cols, k_fl = CHAIN_SETTINGS[key]
            tg = self._targets(M, name)
            if name not in self.state:
                self.state[name] = ([q.copy() for q in tg], [q.copy() for q in tg])
            cur, prev = self.state[name]
            keep = math.exp(-k_d * dt)
            new = [tg[0].copy()]
            n = len(cur)
            for i in range(1, n):
                v = (cur[i] - prev[i]) / dt
                acc = V((0, 0, -9.8)) * 0.6 + (wv - v) * k_drag + (tg[i] - cur[i]) * k_s
                if ws > 0.5 and k_fl:
                    ph = 2 * math.pi * (t / FLUTTER_FRAMES - 0.21 * i) + 2.4 * ci
                    acc += (lat * math.sin(ph) + up * (0.4 * math.sin(ph + 1.3))) * (ws * k_fl * FLUTTER * i / (n - 1))
                new.append(cur[i] + (cur[i] - prev[i]) * keep + acc * dt * dt)
            pts = self.R.chains[name][0]
            push = [V((0, 0, 0)) for _ in new]              # how far the body pushed each point out of itself
            for _ in range(2):
                for i in range(1, len(new)):
                    ln = (pts[i] - pts[i - 1]).length
                    for c in cols:
                        a, b, r = caps[c]
                        ab = b - a
                        u = 0.0 if ab.length_squared < 1e-9 else max(0.0, min(1.0, (new[i] - a).dot(ab) / ab.length_squared))
                        cpt = a + ab * u
                        dv = new[i] - cpt
                        rr = r + margin
                        if dv.length < rr:
                            out = cpt + (dv.normalized() if dv.length > 1e-6 else V((-1, 0, 0))) * rr
                            push[i] += out - new[i]
                            new[i] = out
                    if new[i].z < 0.025:
                        new[i].z = 0.025                    # the ground
                    d = new[i] - new[i - 1]
                    new[i] = new[i - 1] + d.normalized() * ln
            # a limb that sweeps through the cloth carries it along but does not fling it: most of the speed a
            # push would give the point is taken out again
            self.state[name] = (new, [cur[i] + push[i] * PUSH_LOSS for i in range(len(cur))])

    def apply(self, M):
        """Put the simulated chains into M: every bone is turned from where the rigid chain has it to where its
        segment points now, by the shortest rotation (no twist is added, however far a ribbon swings)."""
        for name, (pts, parent, bones) in self.R.chains.items():
            cur = self.state[name][0]
            for i, b in enumerate(bones):
                m = M[b]
                q = m.col[1].xyz.normalized().rotation_difference((cur[i + 1] - cur[i]).normalized())
                M[b] = Matrix.Translation(cur[i]) @ (q.to_matrix() @ m.to_3x3()).to_4x4()


class Body:
    """A free rigid piece (a dropped pistol, a shard of the board): thrown, spinning, falling, bouncing, at rest.
    `flat` = the local axis that ends up vertical when it lies on the ground."""

    def __init__(self, m, vel, spin, floor=0.03, flat=None, gravity=9.8):
        self.pos = m.translation.copy()
        self.q = m.to_quaternion()
        self.scale = m.to_scale()
        self.v = V(vel)
        self.w = V(spin)                # axis * radians per second
        self.floor, self.flat, self.g = floor, flat, gravity
        self.landed = False

    def step(self, dt):
        if self.landed and self.v.length < 0.05 and self.w.length < 0.2:
            self.v, self.w = V((0, 0, 0)), V((0, 0, 0))
        else:
            self.v.z -= self.g * dt
            self.pos = self.pos + self.v * dt
            if self.w.length > 1e-6:
                self.q = Quaternion(self.w.normalized(), self.w.length * dt) @ self.q
            if self.pos.z < self.floor:
                self.pos.z = self.floor
                self.landed = True
                self.v = V((self.v.x * 0.55, self.v.y * 0.55, -self.v.z * 0.28 if self.v.z < -0.7 else 0.0))
                self.w = self.w * 0.4
        if self.landed and self.flat is not None:           # settle onto its side
            ax = self.q @ V(self.flat)
            tgt = V((0, 0, 1 if ax.z >= 0 else -1))
            fix = ax.rotation_difference(tgt)
            self.q = Quaternion().slerp(fix, min(1.0, 14.0 * dt)) @ self.q

    def matrix(self, scale=1.0):
        m = Matrix.Translation(self.pos) @ self.q.to_matrix().to_4x4()
        s = self.scale * scale
        return m @ Matrix.Diagonal((s.x, s.y, s.z, 1.0))


# ------------------------------------------------------------------------------- effects ---

def _fx_material(name, rgb, strength, fade, alpha=1.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    try:
        m.surface_render_method = "BLENDED"
    except AttributeError:
        m.blend_method = "BLEND"
    nt = m.node_tree
    nt.nodes.clear()
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs[0].default_value = model.srgb(*rgb)
    em.inputs[1].default_value = strength
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    if fade:      # alpha from the UV: u = 0 solid .. 1 gone
        uv = nt.nodes.new("ShaderNodeTexCoord")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(uv.outputs["UV"], sep.inputs[0])
        inv = nt.nodes.new("ShaderNodeMath")
        inv.operation = "SUBTRACT"
        inv.inputs[0].default_value = 1.0
        nt.links.new(sep.outputs[0], inv.inputs[1])
        mul = nt.nodes.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        mul.inputs[1].default_value = alpha
        nt.links.new(inv.outputs[0], mul.inputs[0])
        nt.links.new(mul.outputs[0], mix.inputs[0])
    else:
        mix.inputs[0].default_value = alpha
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs[0])
    return m


def fx_object(parent, name, verts, faces, material, uvs=None, smooth=False):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    if uvs:
        layer = me.uv_layers.new(name="UVMap")
        for poly in me.polygons:
            for li in poly.loop_indices:
                layer.data[li].uv = uvs[me.loops[li].vertex_index]
    if smooth:
        for poly in me.polygons:
            poly.use_smooth = True
    me.materials.append(material)
    ob = bpy.data.objects.new(name, me)
    model.COLLECTION.objects.link(ob)
    ob.parent = parent
    ob.visible_shadow = False
    return ob


def star_geo(center, axis, radius, points=8, inner=0.35, twist=0.0):
    """A flat star across `axis` (points * 2 corners; inner near 1 makes it a disc)."""
    axis = V(axis).normalized()
    side = axis.cross(V((0, 0, 1)))
    if side.length < 1e-4:
        side = axis.cross(V((0, 1, 0)))
    side.normalize()
    up = side.cross(axis)
    verts = [V(center)]
    for k in range(points * 2):
        a = math.pi * k / points + twist
        r = radius if k % 2 == 0 else radius * inner
        verts.append(V(center) + (side * math.cos(a) + up * math.sin(a)) * r)
    faces = [(0, 1 + k, 1 + (k + 1) % (points * 2)) for k in range(points * 2)]
    return verts, faces


def ring_geo(center, r0, r1, n=28, z=0.0, squash=1.0):
    """A flat ring on the ground (between radii r0 and r1) -> verts, faces, uvs (u = 0 inside .. 1 outside)."""
    verts, faces, uvs = [], [], []
    for k in range(n):
        a = 2 * math.pi * k / n
        d = V((math.cos(a), math.sin(a) * squash, 0))
        verts += [V(center) + d * r0 + V((0, 0, z)), V(center) + d * r1 + V((0, 0, z))]
        uvs += [(0.0, 0.0), (1.0, 0.0)]
    for k in range(n):
        a, b = 2 * k, 2 * ((k + 1) % n)
        faces.append((a, b, b + 1, a + 1))
    return verts, faces, uvs


def drop_geo(center, radius, vel=None, stretch=0.0):
    """A water drop: a small ball, pulled out along its velocity."""
    v, f = model.ellipsoid((0, 0, 0), (radius, radius, radius * (1.0 + stretch)), 8, 5)
    d = V(vel).normalized() if vel is not None and V(vel).length > 1e-6 else V((0, 0, 1))
    m = model.frame_of(center, d, V((1, 0, 0)))
    return [m @ p for p in v], f
