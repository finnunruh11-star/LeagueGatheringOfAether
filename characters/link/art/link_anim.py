"""Pose solver and secondary motion for Link's sprite animations (runs inside Blender).

A pose is a dict of high-level parameters (see NEUTRAL). Clips are lists of key poses at frame
times; every frame is interpolated (Hermite), solved into armature-space bone matrices (FK spine,
analytic two-bone IK for arms and legs, fists oriented by where the held item points, prop sockets),
then the cap, the tunic skirt and the side locks are simulated (Verlet springs with collisions).
Angles are degrees. Rig space: +X forward, +Y left, +Z up, meters.

Hands: `handL` / `handR` is where the fist closes (rig space, carried along by the chest's
translation), `aimL` / `aimR` where the held item points (the Master Sword's blade for the left
hand), `rollL` / `rollR` turns the fist about that axis, `elbowL` / `elbowR` is the elbow pole.
The Hylian Shield sits on the right forearm; `shieldN` is the direction its face should look
(projected so the shield stays parallel to the forearm) and `shieldU` its up direction.
"""
import math

from mathutils import Matrix, Vector

import link_model as model

V = Vector
D2R = math.pi / 180.0

NEUTRAL = {
    "body": (0.0, 0.0, 0.0),            # pelvis offset
    "hips": (0.0, 0.0, 0.0),            # (twist: + turns left, lean: + forward, side: + leans left), about each bone's head
    "spine": (0.0, 0.0, 0.0),
    "chest": (0.0, 0.0, 0.0),
    "neck": (0.0, 0.0, 0.0),
    "head": (0.0, 0.0, 0.0),
    "shL": (0.0, 0.0), "shR": (0.0, 0.0),           # shoulder (lift, forward)
    "footL": (0.0, 0.095, 0.08), "footR": (0.0, -0.095, 0.08),     # ankle positions (rig space)
    "toeL": 0.0, "toeR": 0.0,                       # foot pitch, + = toes up
    "fyawL": 0.0, "fyawR": 0.0,                     # foot yaw, + = toes turn left
    "kneeL": (1.0, 0.15, 0.0), "kneeR": (1.0, -0.15, 0.0),
    "handL": (0.02, 0.23, 0.80), "aimL": (1.0, 0.0, 0.0), "rollL": 0.0, "elbowL": (-0.7, 0.5, -0.3),
    "handR": (0.02, -0.23, 0.80), "aimR": (1.0, 0.0, 0.0), "rollR": 0.0, "elbowR": (-0.7, -0.5, -0.3),
    "shieldN": (0.0, -1.0, 0.0), "shieldU": (0.0, 0.0, 1.0),
    "swordw": 0.0,                      # 0 = sword in the left fist, 1 = placed freely (dropped / thrown)
    "swordP": (0.0, 0.0, 0.0), "swordA": (1.0, 0.0, 0.0), "swordU": (0.0, 0.0, 1.0),
    "swordback": 0.0,                   # 1 = sheathed on his back (blends from the fist)
    "shieldback": 0.0,                  # 1 = slung on his back (blends from the forearm)
    "items": 1.0,                       # scale of the gadget in the right fist (materializing / dissolving)
    "arrows": 1.0,                      # scale of the nocked Light Arrow
    "nockw": 1.0,                       # bow string: 0 = drawn by the left hand, 1 = relaxed
    "blink": 0.0,                       # 1 = eyes closed
    "mouth": 0.0,                       # 1 = open (shout)
    "rot": (0.0, 0.0, 0.0),             # whole-character rotation (x, y, z) about `pivot`, then `move`
    "pivot": (0.0, 0.0, 0.0),
    "move": (0.0, 0.0, 0.0),
    "wind": (0.0, 0.0, 0.0),            # air velocity for the cloth (m/s), e.g. backwards while running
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


def mix(a, b, t, **kw):
    """Pose between a and b (t = 0..1), then overrides."""
    p = {k: _lerp(a[k], b[k], t) for k in a}
    return pose(p, **kw)


def norm(v):
    v = V(v).normalized()
    return (v.x, v.y, v.z)


# ----------------------------------------------------------------------------- rig data ---

class RigData:
    def __init__(self, rig):
        self.rig = rig
        bones = rig.data.bones
        self.order = [b.name for b in bones]
        self.rest = {b.name: b.matrix_local.copy() for b in bones}
        self.irest = {k: m.inverted() for k, m in self.rest.items()}
        self.parent = {b.name: (b.parent.name if b.parent else None) for b in bones}
        self.length = {b.name: b.length for b in bones}
        self.chains = {}
        for name in model.CHAINS:
            self.chains[name] = (model.chain_points(name), model.CHAINS[name][1], model.chain_bones(name))
        h0, h1 = bones["foot.L"].head_local, bones["foot.L"].tail_local
        self.foot_pitch = math.atan2(h1.z - h0.z, h1.x - h0.x)
        self.grip = {s: self.length[f"hand.{s}"] * model.GRIP for s in ("L", "R")}
        self.bow_mid = model.grip_point("R") + V((0, 0, model.BOW_STRING_BACK))
        self.warn = []                  # limbs whose IK target was out of reach (checked by the bake)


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


def blend_matrix(a, b, t):
    la, ra, sa = a.decompose()
    lb, rb, sb = b.decompose()
    return Matrix.LocRotScale(la.lerp(lb, t), ra.slerp(rb, t), sa.lerp(sb, t))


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


def grip_world(R, M, s):
    m = M[f"hand.{s}"]
    return m.translation + m.col[1].xyz.normalized() * R.grip[s]


def solve(R, p):
    """Pose dict -> {bone: armature-space matrix}. Chains are rigid here (see Sim)."""
    M = {}
    rest, irest = R.rest, R.irest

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
    dhips = M["hips"] @ irest["hips"]
    # hands: rig-space targets carried along by the chest's translation (not its rotation)
    sp = Matrix.Translation(M["chest"].translation - rest["chest"].translation)
    for s in ("L", "R"):
        ua, fa, hb = f"upper_arm.{s}", f"forearm.{s}", f"hand.{s}"
        S = (M[f"shoulder.{s}"] @ irest[f"shoulder.{s}"] @ rest[ua]).translation
        G = sp @ V(p["hand" + s])
        A = V(p["aim" + s]).normalized()
        F = (G - S) - A * (G - S).dot(A)
        # as the arm lines up with the held item the fist turns knuckles-down (continuous, perpendicular to the aim)
        dn = V((0, 0, -1)) + A * A.z
        if dn.length < 1e-4:
            dn = V((1, 0, 0)) - A * A.x
        F = F + dn.normalized() * max(0.0, 0.08 - F.length)
        F.normalize()
        if p["roll" + s]:
            F = Matrix.Rotation(p["roll" + s] * D2R, 3, A) @ F
        W = G - F * R.grip[s]
        pole = V(p["elbow" + s])
        E, Wr, n = two_bone(S, W, R.length[ua], R.length[fa], pole)
        if (Wr - W).length > 0.02:
            R.warn.append(f"hand.{s}+{(Wr - W).length * 100:.0f}cm")
        M[ua] = basis(S, E - S, n)
        M[fa] = basis(E, Wr - E, n)
        M[hb] = basis(Wr, F, A)
    # legs
    for s in ("L", "R"):
        th, sh, ft = f"thigh.{s}", f"shin.{s}", f"foot.{s}"
        H = (M["hips"] @ irest["hips"] @ rest[th]).translation
        An = V(p["foot" + s])
        yaw = p["fyaw" + s] * D2R
        knee = (dhips.to_3x3() @ V(p["knee" + s])) + V((math.cos(yaw), math.sin(yaw), 0)) * 0.5
        K, Ak, n = two_bone(H, An, R.length[th], R.length[sh], knee)
        if (Ak - An).length > 0.015:
            R.warn.append(f"foot.{s}+{(Ak - An).length * 100:.0f}cm")
        M[th] = basis(H, K - H, n)
        M[sh] = basis(K, Ak - K, n)
        pitch = R.foot_pitch + p["toe" + s] * D2R
        M[ft] = basis(Ak, V((math.cos(pitch) * math.cos(yaw), math.cos(pitch) * math.sin(yaw), math.sin(pitch))), V((0, 0, 1)))
    # prop sockets
    chest_d = M["chest"] @ irest["chest"]
    M["sword"] = M["hand.L"] @ irest["hand.L"] @ rest["sword"]
    if p["swordback"] > 1e-4:
        g, dd, e = model.sword_stowed()
        M["sword"] = blend_matrix(M["sword"], chest_d @ basis(g, dd, e), min(p["swordback"], 1.0))
    M["item.R"] = M["hand.R"] @ irest["hand.R"] @ rest["item.R"]
    if abs(p["items"] - 1.0) > 1e-4:
        k = max(p["items"], 0.01)
        M["item.R"] = M["item.R"] @ Matrix.Diagonal((k, k, k, 1.0))
    gl, gr = grip_world(R, M, "L"), grip_world(R, M, "R")
    M["arrow"] = basis(gl, gr - gl, V((0, 0, 1)))
    if abs(p["arrows"] - 1.0) > 1e-4:
        k = max(p["arrows"], 0.01)
        M["arrow"] = M["arrow"] @ Matrix.Diagonal((k, k, k, 1.0))
    relaxed = M["item.R"] @ irest["item.R"] @ R.bow_mid
    nk = rest["nock"].copy()
    nk.translation = gl.lerp(relaxed, min(max(p["nockw"], 0.0), 1.0))
    M["nock"] = nk
    fa = M["forearm.R"]
    d = fa.col[1].xyz.normalized()
    E = fa.translation
    mid = E + d * (R.length["forearm.R"] * 0.55)
    N = V(p["shieldN"])
    N = N - d * N.dot(d)
    if N.length < 1e-4:
        N = fa.col[2].xyz
    N.normalize()
    U = V(p["shieldU"])
    U = U - N * U.dot(N)
    if U.length < 1e-4:
        U = -d
    M["shield"] = basis(mid + N * model.SHIELD_OUT, U, N)
    if p["shieldback"] > 1e-4:
        c, u, nn = model.shield_stowed()
        M["shield"] = blend_matrix(M["shield"], chest_d @ basis(c, u, nn), min(p["shieldback"], 1.0))
    hm = M["head"] @ irest["head"]
    M["eyes"] = hm @ rest["eyes"] @ Matrix.Diagonal((1.0, 1.0, max(0.08, 1.0 - p["blink"]), 1.0))
    mo = p["mouth"]
    M["mouth"] = hm @ rest["mouth"] @ Matrix.Diagonal((1.0 + 0.25 * mo, 1.0, 1.0 + 2.8 * mo, 1.0))
    # chains follow their parent rigidly (the simulation replaces them)
    for name, (pts, parent, bones) in R.chains.items():
        dm = M[parent] @ irest[parent]
        for b in bones:
            M[b] = dm @ rest[b]
    g = Matrix.Translation(V(p["move"])) @ Matrix.Translation(V(p["pivot"])) @ rot3(p["rot"][2], p["rot"][1], -p["rot"][0]) \
        @ Matrix.Translation(-V(p["pivot"]))
    if g != Matrix.Identity(4):
        for k in M:
            M[k] = g @ M[k]
    if p["swordw"] > 1e-4:
        # a dropped sword lies where it fell (rig space), whatever the body does
        free = basis(V(p["swordP"]), V(p["swordA"]), V(p["swordU"]))
        M["sword"] = blend_matrix(M["sword"], free, min(p["swordw"], 1.0))
    return M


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


def fk_deltas(p):
    """Rig-space delta transforms of the FK bones (hips .. head, shoulders) for pose p, as in solve()
    but without the rig (link_clips uses it to aim an arm from its real shoulder). Excludes rot/move."""
    B = model.BONES

    def local(bone, R3):
        h = V(B[bone][0])
        return Matrix.Translation(h) @ R3 @ Matrix.Translation(-h)
    D = {"hips": Matrix.Translation(V(p["body"])) @ local("hips", rot3(*p["hips"]))}
    for b, par in (("spine", "hips"), ("chest", "spine"), ("neck", "chest"), ("head", "neck")):
        D[b] = D[par] @ local(b, rot3(*p[b]))
    for s, sg in (("L", 1), ("R", -1)):
        lift, fwd = p["sh" + s]
        D["shoulder." + s] = D["chest"] @ local("shoulder." + s, Matrix.Rotation(-sg * fwd * D2R, 4, "Z") @ Matrix.Rotation(sg * lift * D2R, 4, "X"))
    return D


def shoulder_joint(p, side):
    """Rig-space shoulder joint (head of the upper arm) of pose p."""
    return fk_deltas(p)["shoulder." + side] @ V(model.BONES["upper_arm." + side][0])


def hand_carry(p):
    """The chest's translation that carries the hand targets (see solve)."""
    h = V(model.BONES["chest"][0])
    return fk_deltas(p)["chest"] @ h - h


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
    """keys: [(time, pose dict, tension)] sorted. Hermite (Catmull-Rom) interpolation of every
    parameter; tension 0 makes a key a hold (zero tangent), 1 is a smooth pass-through."""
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

CHAIN_SETTINGS = {  # stiffness (1/s), damping (1/s), drag (1/s), collision margin, gravity scale, colliders
    "cap": (5.0, 3.2, 2.2, 0.02, 0.9, ("torso", "headball", "scabbard", "shoulder.L", "shoulder.R")),
    "skirt": (15.0, 5.5, 2.4, 0.018, 0.6, ("thigh.L", "thigh.R", "torso")),
    "hair": (32.0, 6.0, 1.4, 0.006, 0.5, ("headball",)),
}
# spring parts (CONTRACT §5.4, link_model.CHAINS): a damped spring pulls each point toward where the rigid
# part would be (frame-rate independent): natural frequency (Hz), damping ratio, gravity scale, air drag
# (1/s), collision margin, colliders, max swing (deg, the straps stop it). Lag + overshoot, settled in ~0.3 s.
SPRING_SETTINGS = {
    "scab": (5.0, 0.5, 0.2, 0.0, 0.03, ("torso", "thigh.L"), 8.0),
    "sling": (4.5, 0.5, 0.2, 0.0, 0.03, ("torso",), 10.0),
    "pouch": (2.8, 0.3, 0.8, 0.0, 0.012, ("thigh.L",), 30.0),
    "slate": (3.2, 0.3, 0.5, 0.0, 0.012, ("thigh.R",), 22.0),
    "strap": (3.0, 0.3, 0.7, 1.2, 0.01, ("thigh.L", "thigh.R"), 45.0),
}
# gear that rides on a spring part when stowed: (spring chain, socket, pose weight)
STOWED = (("scab", "sword", "swordback"), ("sling", "shield", "shieldback"))
CAPSULE_R = {"thigh.L": 0.062, "thigh.R": 0.062}


def chain_kind(name):
    return name.split("_")[0] if name.startswith(("skirt", "hair")) else name


class Sim:
    def __init__(self, R):
        self.R = R
        self.state = {}
        self.tprev = {}                 # spring parts: previous targets (target velocity)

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
        out["torso"] = (hips + M["hips"].col[1].xyz * 0.02, chest_t - M["chest"].col[1].xyz * 0.03, 0.115)
        hc = M["head"] @ R.irest["head"] @ model.head_xf(model.HC)
        out["headball"] = (hc, hc, 0.128)
        dc = M["chest"] @ R.irest["chest"]
        out["scabbard"] = (dc @ model.SCAB_TOP, dc @ model.SCAB_END, 0.03)
        for s in ("L", "R"):
            h = M[f"upper_arm.{s}"].translation
            out[f"shoulder.{s}"] = (h, h, 0.07)
        return out

    def step(self, M, dt, wind):
        caps = self.colliders(M)
        for name in self.R.chains:
            kind = chain_kind(name)
            tg = self._targets(M, name)
            if name not in self.state:
                self.state[name] = ([q.copy() for q in tg], [q.copy() for q in tg])
                self.tprev[name] = [q.copy() for q in tg]
            cur, prev = self.state[name]
            new = [tg[0].copy()]
            if kind in SPRING_SETTINGS:
                f, zeta, grav, k_drag, margin, cols, amax = SPRING_SETTINGS[kind]
                w = 2 * math.pi * f
                tp = self.tprev[name]
                for i in range(1, len(cur)):
                    v = (cur[i] - prev[i]) / dt
                    vt = (tg[i] - tp[i]) / dt
                    acc = (tg[i] - cur[i]) * (w * w) + (vt - v) * (2 * zeta * w) + V((0, 0, -9.8)) * grav + (V(wind) - v) * k_drag
                    new.append(cur[i] + (v + acc * dt) * dt)
                for i in range(1, len(new)):        # the straps stop the swing at amax from the rigid direction
                    d, t = new[i] - new[i - 1], tg[i] - tg[i - 1]
                    if d.length > 1e-9 and d.angle(t, 0.0) > amax * D2R:
                        ax = t.cross(d)
                        if ax.length > 1e-9:
                            new[i] = new[i - 1] + (Matrix.Rotation(amax * D2R, 3, ax.normalized()) @ t.normalized()) * d.length
                self.tprev[name] = [q.copy() for q in tg]
            else:
                k_s, k_d, k_drag, margin, grav, cols = CHAIN_SETTINGS[kind]
                ks = 1 - math.exp(-k_s * dt)
                keep = math.exp(-k_d * dt)
                for i in range(1, len(cur)):
                    v = (cur[i] - prev[i]) / dt
                    acc = V((0, 0, -9.8)) * grav + (V(wind) - v) * k_drag
                    q = cur[i] + (cur[i] - prev[i]) * keep + acc * dt * dt
                    q = q + (tg[i] - q) * ks
                    new.append(q)
            pts = self.R.chains[name][0]
            for _ in range(2):
                for i in range(1, len(new)):
                    Lseg = (pts[i] - pts[i - 1]).length
                    for c in cols:
                        a, b, r = caps[c]
                        ab = b - a
                        t = 0.0 if ab.length_squared < 1e-9 else max(0.0, min(1.0, (new[i] - a).dot(ab) / ab.length_squared))
                        cpt = a + ab * t
                        dv = new[i] - cpt
                        rr = r + margin
                        if dv.length < rr:
                            new[i] = cpt + (dv.normalized() if dv.length > 1e-6 else V((-1, 0, 0))) * rr
                    d = new[i] - new[i - 1]
                    new[i] = new[i - 1] + d.normalized() * Lseg
            self.state[name] = (new, cur)

    def apply(self, M, p=None, settle=0.0):
        """Simulated chains into M; gear stowed on a spring part (p's swordback / shieldback) rides along.
        settle (0..1) eases the spring parts back to rest (the end of one-shots, so the next clip starts seamlessly)."""
        rigid = {}
        for name, (pts, parent, bones) in self.R.chains.items():
            cur = self.state[name][0]
            rigid[name] = M[bones[0]].copy()
            spring = chain_kind(name) in SPRING_SETTINGS
            for i, b in enumerate(bones):
                m = basis(cur[i], cur[i + 1] - cur[i], M[b].col[2].xyz)
                M[b] = blend_matrix(m, M[b], settle) if spring and settle > 0 else m
        if p is None:
            return
        for name, sock, key in STOWED:
            w = min(p[key], 1.0)
            if w > 1e-4 and name in rigid:
                D = M[self.R.chains[name][2][0]] @ rigid[name].inverted()
                M[sock] = blend_matrix(M[sock], D @ M[sock], w)
