"""Link's gadget props: rendered in Blender, packed into WebP sheets + props.json (characters/link/props/).

    blender -b --factory-startup -P link_props.py -- render <out_dir>
            renders every prop frame to <out_dir>/<prop>/<frame>.png and <out_dir>/props_manifest.json
    python link_props.py pack <out_dir> <character_dir>
            crops (union alpha box + 2 px), packs one WebP per prop and writes <character_dir>/props/props.json

Same camera tilt, toon materials and pixels per metre as the character (link_render.PX_PER_M), single
direction. No ground shadow is baked (the engine draws its own). Anchors (see CONTRACT.md section 6):
standing props (bomb, pillar_*) = the ground point under their centre; flying props (boomerang, beam,
light_arrow, shard, fairy, chain) = their centre; hook_head = where the chain attaches. Flying props face
screen-right; the boomerang is seen from straight above (the engine spins it).

The Cryonis pillar's footprint is 110 x 110 world units (= px at scale 1); its top face is TOP_PX above
the footprint centre. props.json also gives "top": the top face centre in the frame (Link stands there).
"""
import json
import math
import os
import random
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

PAD = 2
PILLAR_FOOT_PX = 110.0      # footprint side in world units
TOP_PX = 95.0               # screen height of the top face centre above the footprint centre (LinkPillar.HEIGHT)

# name: (frames, fps, anchor kind, camera: "game" | "top")
PROPS = {
    "bomb": (8, 12, "ground", "game"),
    "boomerang": (1, 12, "centroid", "top"),
    "hook_head": (1, 12, "point", "game"),
    "chain": (1, 12, "bbox", "game"),
    "pillar_rise": (6, 24, "ground", "game"),
    "pillar": (8, 8, "ground", "game"),
    "pillar_break": (10, 24, "ground", "game"),
    "shard": (1, 12, "bbox", "game"),
    "fairy": (8, 16, "point", "game"),
    "beam": (1, 12, "bbox", "game"),
    "light_arrow": (1, 12, "point", "game"),
}


# =============================================================================== Blender side ===

def _blender_imports():
    global bpy, V, Matrix, model, LR
    import bpy  # noqa: F401
    from mathutils import Matrix, Vector as V  # noqa: F401
    import link_model as model  # noqa: F401
    import link_render as LR  # noqa: F401


def halo_material(name, rgb, strength, alpha):
    """Emissive and semi-transparent (glow halos, streaks)."""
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
    mix.inputs[0].default_value = alpha
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(tr.outputs[0], mix.inputs[1])
    nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs[0])
    return m


def flat(name, verts, faces, material):
    """A mesh with a given material object (no outline, no subdivision)."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.validate()
    me.materials.append(material)
    ob = bpy.data.objects.new(name, me)
    model.COLLECTION.objects.link(ob)
    return ob


def setup(frame_px):
    sc = LR.reset_scene()
    cam = LR.setup_camera(sc)
    bpy.data.objects["ShadowSun"].hide_render = True       # it only lights the ground in the character renders
    sc.render.resolution_x = sc.render.resolution_y = frame_px
    cam.data.ortho_scale = frame_px / LR.PX_PER_M
    model.COLLECTION = bpy.data.collections.new("Props")
    sc.collection.children.link(model.COLLECTION)
    return sc, cam


def aim_camera(cam, target, top=False):
    """Game camera (48 deg tilt) or straight down, looking at `target`."""
    if top:
        cam.rotation_euler = (0, 0, 0)
        cam.location = V(target) + V((0, 0, 10))
    else:
        t = math.radians(LR.CAM_TILT)
        cam.rotation_euler = (t, 0, 0)
        cam.location = V(target) + V((0, -math.sin(t) * 10, math.cos(t) * 10))


def project(sc, cam, p, frame_px):
    from bpy_extras.object_utils import world_to_camera_view
    co = world_to_camera_view(sc, cam, V(p))
    return round(co.x * frame_px, 2), round((1 - co.y) * frame_px, 2)


def cam_axes():
    """Screen right, screen up and toward-camera directions of the game camera (world)."""
    t = math.radians(LR.CAM_TILT)
    return V((1, 0, 0)), V((0, math.cos(t), math.sin(t))), V((0, -math.sin(t), math.cos(t)))


def clear():
    for o in list(model.COLLECTION.objects):
        me = o.data
        bpy.data.objects.remove(o)
        if me is not None and me.users == 0:
            bpy.data.meshes.remove(me)


# --------------------------------------------------------------------------------- props ---

def make_bomb():
    r = 0.2
    objs = model.build_bomb(V((0, 0, r)), "GroundBomb", r=r)
    # the glowing lines get their own material so their strength can pulse
    pulse = model.glow_material("glow_bomb_pulse", model.GLOW["glow_blue"][0], 3.0)
    for o in objs:
        if o.data.materials and o.data.materials[0].name == "glow_blue":
            o.data.materials[0] = pulse
    return objs, pulse


def render_bomb(sc, cam, out, n):
    objs, pulse = make_bomb()
    aim_camera(cam, (0, 0, 0.2))
    node = pulse.node_tree.nodes["Emission"]
    for f in range(n):
        k = 0.5 + 0.5 * math.cos(2 * math.pi * f / n)       # bright at frame 0
        node.inputs[1].default_value = 1.6 + 3.0 * k
        LR.render_to(sc, os.path.join(out, f"{f:02d}.png"))
    return {"anchor3d": (0, 0, 0)}


def render_boomerang(sc, cam, out, n):
    a = V((math.cos(math.radians(-52.5)), math.sin(math.radians(-52.5)), 0))     # tip of arm 1 -> elbow
    L1 = 0.2 * 1.4
    e = V((0.1, 0, 0))
    model.build_boomerang(e - a * L1, a, V((0, 0, -1)), "FlyBoomerang", size=1.4)
    aim_camera(cam, (0, 0, 0), top=True)
    LR.render_to(sc, os.path.join(out, "00.png"))
    return {}


def render_hook_head(sc, cam, out, n):
    k = 2.0
    X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
    head = V((0.0, 0, 0))
    hub_r = 0.026 * k
    model.make_obj("HookHub", model.ellipsoid(head, (hub_r, hub_r, hub_r), 12, 8), "metal", subdiv=0, outline=0.006)
    model.make_obj("HookCollar", model.tube([head - X * (hub_r * 1.6), head - X * (hub_r * 0.4)], [hub_r * 0.55, hub_r * 0.75], segs=12),
                   "dark_metal", subdiv=0, outline=0.006)
    for i in range(3):
        ang = 2 * math.pi * i / 3 + math.pi / 2
        d = Z * math.cos(ang) + Y * math.sin(ang)
        cl = [head, head + X * 0.03 * k + d * 0.034 * k, head + X * 0.075 * k + d * 0.03 * k, head + X * 0.095 * k + d * 0.006 * k]
        model.make_obj(f"HookClaw{i}", model.tube(cl, [0.009 * k, 0.008 * k, 0.006 * k, 0.003 * k], segs=6, tip=True), "metal", subdiv=0,
                       outline=0.005)
    aim_camera(cam, head)
    LR.render_to(sc, os.path.join(out, "00.png"))
    return {"anchor3d": tuple(head - X * (hub_r * 1.6))}


def render_chain(sc, cam, out, n):
    # one oval link along +X, tilted so its hole shows from the game camera
    c = V((0, 0, 0))
    length, width, wire = 0.2, 0.11, 0.021
    pts = []
    for i in range(33):
        t = 2 * math.pi * i / 32
        pts.append(V((math.cos(t) * length / 2, math.sin(t) * width / 2, 0)))
    tilt = Matrix.Rotation(math.radians(-25), 3, "X")
    pts = [c + tilt @ p for p in pts]
    model.make_obj("ChainLink", model.tube(pts, wire, segs=8, caps=False), "metal", subdiv=0, outline=0.006)
    aim_camera(cam, c)
    LR.render_to(sc, os.path.join(out, "00.png"))
    return {}


def render_shard(sc, cam, out, n):
    X = V((1, 0, 0))
    c = V((0, 0, 0))
    L = 0.4
    ring = 6
    rads = [0.0, 0.05, 0.055, 0.045, 0.0]
    xs = [-L * 0.5, -L * 0.3, 0.05, L * 0.3, L * 0.5]
    verts, faces = [], []
    for i, (x, r) in enumerate(zip(xs, rads)):
        if r == 0.0:
            verts.append(c + X * x)
        else:
            for k in range(ring):
                a = 2 * math.pi * k / ring + 0.3
                jitter = 1.0 + 0.12 * math.sin(3.1 * k + i)
                verts.append(c + X * x + V((0, math.cos(a), math.sin(a))) * r * jitter)
    # faces: tail point (0), ring1 (1..6), ring2 (7..12), ring3 (13..18), tip (19)
    for k in range(ring):
        k2 = (k + 1) % ring
        faces.append((0, 1 + k2, 1 + k))
        for r0 in (1, 7):
            faces.append((r0 + k, r0 + k2, r0 + ring + k2, r0 + ring + k))
        faces.append((13 + k, 13 + k2, 19))
    model.make_obj("Shard", (verts, faces), "ice", smooth=False, subdiv=0, outline=0.007, outline_rgb=(24, 52, 96))
    hl = [c + X * (-L * 0.28) + V((0, -0.01, 0.045)), c + X * (L * 0.38) + V((0, -0.005, 0.02))]
    model.make_obj("ShardGlint", model.tube(hl, 0.008, segs=6), "glow_ice", subdiv=0, outline=0.0)
    aim_camera(cam, c)
    LR.render_to(sc, os.path.join(out, "00.png"))
    return {}


def render_fairy(sc, cam, out, n):
    R_, U_, T_ = cam_axes()
    c = V((0, 0, 0))
    body = model.make_obj("FairyBody", model.ellipsoid(c, (0.042, 0.042, 0.048), 12, 8), "glow_pink", subdiv=0, outline=0.0)
    core = model.make_obj("FairyCore", model.ellipsoid(c + T_ * 0.03, (0.024, 0.024, 0.028), 10, 6), "glow_pink_core", subdiv=0, outline=0.0)
    halo = flat("FairyHalo", *ring_disc(c - T_ * 0.02, R_, U_, 0.075, 20), halo_material("fairy_halo", (255, 160, 220), 1.6, 0.35))
    wing_mat = halo_material("fairy_wing", (255, 214, 244), 1.4, 0.75)
    wings = []
    for side in (1, -1):
        for upper, (ln, wd, base_ang) in ((True, (0.11, 0.05, 28)), (False, (0.075, 0.035, -22))):
            v, f = ellipse_plate(V((0, 0, 0)), ln, wd)
            w = flat(f"Wing{side}{upper}", v, f, wing_mat)
            wings.append((w, side, upper, base_ang))
    aim_camera(cam, c)
    for fr in range(n):
        flap = math.sin(2 * math.pi * fr / n)
        bob = 0.012 * math.sin(2 * math.pi * fr / n + 1.2)
        for o in (body, core, halo):
            o.location = U_ * bob
        for w, side, upper, base in wings:
            ang = math.radians(base + (35 if upper else 25) * flap)
            spread = math.radians(10 + 50 * (0.5 + 0.5 * flap))                 # wings swing toward / away from the camera
            # wing frame: points along screen-side, tilted up/down by `ang`, opened by `spread` toward the viewer
            d = (R_ * side * math.cos(ang) + U_ * math.sin(ang))
            d = (d * math.cos(spread) - T_ * math.sin(spread) * 0.6).normalized()
            n_ = d.cross(U_ if abs(d.dot(U_)) < 0.9 else R_).normalized()
            m = Matrix((d, n_.cross(d), n_)).transposed().to_4x4()
            w.matrix_world = Matrix.Translation(U_ * bob + d * 0.012) @ m
        LR.render_to(sc, os.path.join(out, f"{fr:02d}.png"))
    return {"anchor3d": (0, 0, 0)}


def ellipse_plate(c, ln, wd, segs=14):
    """A flat leaf in its local XY plane from c along +X (length ln, width wd)."""
    verts = [V(c)]
    for k in range(segs + 1):
        t = math.pi * k / segs
        x = ln * (1 - math.cos(t)) / 2
        y = wd * math.sin(t) * (0.6 + 0.4 * (1 - k / segs))
        verts.append(V((c.x + x, c.y + y, c.z)))
    for k in range(segs, -1, -1):
        t = math.pi * k / segs
        x = ln * (1 - math.cos(t)) / 2
        y = -wd * 0.45 * math.sin(t)
        verts.append(V((c.x + x, c.y + y, c.z)))
    n = len(verts)
    faces = [(0, i, i + 1) for i in range(1, n - 1)]
    return verts, faces


def ring_disc(c, a, b, r, segs):
    verts = [c] + [c + (a * math.cos(2 * math.pi * k / segs) + b * math.sin(2 * math.pi * k / segs)) * r for k in range(segs)]
    faces = [(0, 1 + k, 1 + (k + 1) % segs) for k in range(segs)]
    return verts, faces


def crescent(c, R_, U_, T_, radius, span, width, off=0.0, z=0.0):
    """Crescent in the camera plane, convex toward screen-right: outer arc of `radius` around the
    circle centre c - R*0.55*radius, thickest (`width`) in the middle, pointed ends."""
    cc = c - R_ * (0.55 * radius) + T_ * z
    verts, faces = [], []
    n = 24
    for k in range(n + 1):
        u = -1 + 2 * k / n
        a = math.radians(span) * u
        d = R_ * math.cos(a) + U_ * math.sin(a)
        w = width * (1 - u * u) ** 0.8
        verts += [cc + d * (radius + off), cc + d * (radius + off - w)]
    for k in range(n):
        faces.append((2 * k, 2 * k + 2, 2 * k + 3, 2 * k + 1))
    return verts, faces


def render_beam(sc, cam, out, n):
    R_, U_, T_ = cam_axes()
    c = V((0, 0, 0))
    r = 0.4
    flat("BeamHalo", *crescent(c, R_, U_, T_, r, 70, 0.2, off=0.05, z=-0.02), halo_material("beam_halo", (110, 220, 255), 1.0, 0.35))
    flat("BeamBody", *crescent(c, R_, U_, T_, r, 64, 0.11), model.mat("glow_cyan"))
    flat("BeamCore", *crescent(c, R_, U_, T_, r - 0.015, 56, 0.045, z=0.01), model.mat("glow_cyan_core"))
    aim_camera(cam, c)
    LR.render_to(sc, os.path.join(out, "00.png"))
    return {}


def render_light_arrow(sc, cam, out, n):
    R_, U_, T_ = cam_axes()
    c = V((0, 0, 0))
    px = 1.0 / LR.PX_PER_M
    tip = c + R_ * (26 * px)
    head_l, head_w = 16 * px, 7 * px
    shaft_l = 58 * px
    tail_l = 40 * px
    gold = model.glow_material("arrow_gold", (255, 210, 110), 1.3)
    white = model.glow_material("arrow_white", (255, 250, 230), 2.5)
    streak = halo_material("arrow_streak", (255, 224, 140), 1.2, 0.45)
    halo = halo_material("arrow_halo", (255, 220, 120), 1.0, 0.25)
    hb = tip - R_ * head_l
    flat("ArrowHead", [tip, hb + U_ * head_w, hb - R_ * (3 * px), hb - U_ * head_w], [(0, 1, 2, 3)], gold)
    flat("ArrowHeadCore", [tip - R_ * (2 * px), hb + U_ * (head_w * 0.45) + T_ * 0.001, hb + T_ * 0.001, hb - U_ * (head_w * 0.45) + T_ * 0.001],
         [(0, 1, 2, 3)], white)
    s0 = hb
    s1 = hb - R_ * shaft_l
    w = 2.2 * px
    flat("ArrowShaft", [s0 + U_ * w, s1 + U_ * w * 0.7, s1 - U_ * w * 0.7, s0 - U_ * w], [(0, 1, 2, 3)], white)
    flat("ArrowShaftGlow", [s0 + U_ * w * 2.6, s1 + U_ * w * 1.6, s1 - U_ * w * 1.6, s0 - U_ * w * 2.6], [(0, 1, 2, 3)], gold)
    for k, sgn in enumerate((1, -1)):
        f0 = s1 + R_ * (10 * px)
        flat(f"ArrowFletch{k}", [f0, s1 - R_ * (4 * px) + U_ * (sgn * 7 * px), s1 - R_ * (6 * px) + U_ * (sgn * 2 * px)], [(0, 1, 2)], gold)
    t0 = s1
    t1 = s1 - R_ * tail_l
    flat("ArrowStreak", [t0 + U_ * (4 * px), t1, t0 - U_ * (4 * px)], [(0, 1, 2)], streak)
    flat("ArrowHalo", [tip + R_ * (6 * px), hb + U_ * (head_w * 2.2) - T_ * 0.01, t1 - T_ * 0.01, hb - U_ * (head_w * 2.2) - T_ * 0.01],
         [(0, 1, 2, 3)], halo)
    aim_camera(cam, c)
    LR.render_to(sc, os.path.join(out, "00.png"))
    return {"anchor3d": tuple(c)}


# ------------------------------------------------------------------------------- pillar ---

def pillar_dims():
    side = PILLAR_FOOT_PX / LR.PX_PER_M                     # m
    h = TOP_PX / (math.sin(math.radians(LR.CAM_TILT)) * LR.PX_PER_M)
    return side, h


PILLAR_HALF = 0.97          # body half size, as a fraction of the footprint half
PILLAR_TAPER = 0.95         # top ring scale


def front_y(z, off=0.004):
    """y of a point just in front of the pillar's (tapered) front face at height z."""
    side, h = pillar_dims()
    a = side / 2 * PILLAR_HALF
    return -(a * (1 - (1 - PILLAR_TAPER) * min(max(z / h, 0.0), 1.0))) - off


def octagon(half, cham):
    """Chamfered square outline (counter-clockwise), half size `half`, chamfer `cham`."""
    a, b = half, half - cham
    return [(a, -b), (a, b), (b, a), (-b, a), (-a, b), (-a, -b), (-b, -a), (b, -a)]


def block(name, outline, z0, z1, top_scale=1.0, mat_name="ice", jitter=None, outline_rgb=(24, 52, 96), bevel=0.0):
    """Vertical prism from z0 to z1 over a 2D outline; the top ring can be scaled (taper) and inset by
    `bevel` with an extra ring (a bevelled top edge)."""
    rings = [(z0, 1.0, 0.0), (z1 - bevel, top_scale, 0.0)]
    if bevel:
        rings.append((z1, top_scale * (1 - bevel * 1.2), 0.0))
    verts, faces = [], []
    n = len(outline)
    for i, (z, s, _) in enumerate(rings):
        for k, (x, y) in enumerate(outline):
            j = jitter(i, k) if jitter else (0.0, 0.0, 0.0)
            verts.append(V((x * s + j[0], y * s + j[1], z + j[2])))
    for i in range(len(rings) - 1):
        for k in range(n):
            k2 = (k + 1) % n
            faces.append((i * n + k, i * n + k2, (i + 1) * n + k2, (i + 1) * n + k))
    top = (len(rings) - 1) * n
    faces.append(tuple(range(top, top + n)))
    faces.append(tuple(range(n - 1, -1, -1)))
    return model.make_obj(name, (verts, faces), mat_name, smooth=False, subdiv=0, outline=0.012, outline_rgb=outline_rgb)


def build_pillar(seed=7):
    """The Cryonis pillar at rest: a chamfered block of ice with a flat top, crystals at the base, glinting
    cracks. Returns {"main": [objs], "spikes": [objs], "glints": [objs]}."""
    rnd = random.Random(seed)
    side, h = pillar_dims()
    half = side / 2
    out = {"main": [], "spikes": [], "glints": []}
    ol = octagon(half * PILLAR_HALF, half * 0.28)
    out["main"].append(block("PillarBody", ol, 0.0, h, top_scale=PILLAR_TAPER, bevel=0.06,
                             jitter=lambda i, k: (0.0, 0.0, 0.0) if i else (rnd.uniform(-0.01, 0.01), rnd.uniform(-0.01, 0.01), 0.0)))
    # a darker inner facet band on the front
    fv = [(-half * 0.5, h * 0.12), (half * 0.15, h * 0.2), (half * 0.35, h * 0.78), (-half * 0.3, h * 0.86)]
    fv = [V((x, front_y(z, 0.003), z)) for x, z in fv]
    out["main"].append(flat("PillarFacet", fv, [(0, 1, 2, 3)], model.mat("ice_deep")))
    # glinting cracks and the top rim highlight
    cracks = [[(-0.42, 0.18), (-0.3, 0.42), (-0.36, 0.66)], [(0.25, 0.1), (0.34, 0.36), (0.22, 0.52), (0.3, 0.7)], [(-0.05, 0.55), (0.06, 0.82)]]
    for i, cr in enumerate(cracks):
        pts = [V((x * half, front_y(z * h, 0.006), z * h)) for x, z in cr]
        out["glints"].append(model.make_obj(f"PillarCrack{i}", model.tube(pts, (0.006, 0.003), segs=4, up=V((0, -1, 0))), "glow_ice", subdiv=0,
                                            outline=0.0))
    ts = PILLAR_TAPER * (1 - 0.06 * 1.2)
    rim = [V((x * ts, y * ts, h + 0.002)) for x, y in ol]
    rim.append(rim[0].copy())
    out["glints"].append(model.make_obj("PillarRim", model.tube(rim, (0.008, 0.004), segs=4, caps=False), "glow_ice", subdiv=0, outline=0.0))
    # crystals jutting out at the base
    for i in range(9):
        a = 2 * math.pi * i / 9 + rnd.uniform(-0.2, 0.2)
        d = V((math.cos(a), math.sin(a), 0))
        r0 = half * (0.85 + rnd.uniform(0, 0.15))
        base = d * r0
        ln = rnd.uniform(0.22, 0.42)
        tipp = base + d * ln * 0.55 + V((0, 0, ln))
        w = rnd.uniform(0.06, 0.1)
        out["spikes"].append(model.make_obj(f"PillarSpike{i}", model.tube([base + V((0, 0, -0.02)), base.lerp(tipp, 0.5), tipp], [w, w * 0.7, 0.004],
                                                                          segs=5, tip=True), "ice" if i % 3 else "ice_deep", smooth=False,
                                            subdiv=0, outline=0.01, outline_rgb=(24, 52, 96)))
    return out


def set_rise(objs, k, sq=1.0):
    """Scale everything from the ground: k = height fraction, sq = horizontal squash."""
    for o in objs:
        o.matrix_world = Matrix.Diagonal((sq, sq, max(k, 0.001), 1.0))


def render_pillar(sc, cam, out, n):
    p = build_pillar()
    side, h = pillar_dims()
    aim_camera(cam, (0, 0, h * 0.5))
    allobjs = p["main"] + p["spikes"] + p["glints"]
    shimmer_mat = halo_material("pillar_shimmer", (240, 252, 255), 2.0, 0.55)
    half = side / 2
    band = None
    for f in range(n):
        if band is not None:
            bpy.data.objects.remove(band)
            band = None
        u = f / 4.0                                  # the glint crosses the front faces on frames 0..4
        if u <= 1.0:
            x = -half * 1.1 + 2.2 * half * u
            w = 0.07
            vb = [(x - w, h * 0.05), (x + w * 0.4, h * 0.05), (x + w * 0.4 + 0.25, h * 0.95), (x - w + 0.25, h * 0.95)]
            vb = [V((max(min(qx, half * 0.72), -half * 0.72), front_y(qz, 0.005), qz)) for qx, qz in vb]
            band = flat("Shimmer", vb, [(0, 1, 2, 3)], shimmer_mat)
        for o in p["glints"]:
            o.hide_render = False
        LR.render_to(sc, os.path.join(out, f"{f:02d}.png"))
    return {"anchor3d": (0, 0, 0), "top3d": (0, 0, h), "objs": allobjs}


def render_pillar_rise(sc, cam, out, n):
    p = build_pillar()
    side, h = pillar_dims()
    aim_camera(cam, (0, 0, h * 0.5))
    curve = [(0.14, 1.12), (0.5, 0.96), (0.86, 0.95), (1.07, 0.96), (0.985, 1.01), (1.0, 1.0)]      # (height, squash) per frame
    for f in range(n):
        k, sq = curve[min(f, len(curve) - 1)]
        set_rise(p["main"] + p["glints"], k, sq)
        sk = min(1.0, 0.55 + f * 0.25)
        for o in p["spikes"]:
            o.matrix_world = Matrix.Diagonal((sq, sq, sk * (1.25 if f == 0 else 1.0), 1.0))
        for o in p["glints"]:
            o.hide_render = f < 3
        LR.render_to(sc, os.path.join(out, f"{f:02d}.png"))
    return {"anchor3d": (0, 0, 0), "top3d": (0, 0, h)}


def render_pillar_break(sc, cam, out, n, fps=24):
    side, h = pillar_dims()
    half = side / 2
    rnd = random.Random(11)
    aim_camera(cam, (0, 0, h * 0.5))
    # frame 0: the cracked pillar (bright cracks); then 3 x 4 chunks fly apart
    whole = build_pillar()
    extra = []
    for i in range(5):
        a = rnd.uniform(-0.8, 0.8)
        z = rnd.uniform(0.05, 0.3) * h
        pts = [V((a * half, front_y(z, 0.007), z))]
        for _ in range(3):
            q = pts[-1] + V((rnd.uniform(-0.12, 0.12), 0, rnd.uniform(0.15, 0.3)))
            qz = min(q.z, h * 0.98)
            pts.append(V((max(min(q.x, half * 0.7), -half * 0.7), front_y(qz, 0.007), qz)))
        extra.append(model.make_obj(f"BreakCrack{i}", model.tube(pts, (0.009, 0.004), segs=4, up=V((0, -1, 0))), "glow_ice", subdiv=0, outline=0.0))
    LR.render_to(sc, os.path.join(out, "00.png"))
    for o in whole["main"] + whole["spikes"] + whole["glints"] + extra:
        o.hide_render = True
    chunks = []
    cols, rows = 2, 3
    for r in range(rows):
        for cx in range(cols):
            for cy in range(cols):
                x0 = -half + side * cx / cols
                y0 = -half + side * cy / cols
                z0 = h * r / rows
                sx, sy, sz = side / cols, side / cols, h / rows
                c = V((x0 + sx / 2, y0 + sy / 2, z0 + sz / 2))
                hw = V((sx / 2, sy / 2, sz / 2)) * 0.92
                vs = []
                for dz in (-1, 1):
                    for dy in (-1, 1):
                        for dx in (-1, 1):
                            vs.append(V((dx * hw.x * rnd.uniform(0.75, 1.05), dy * hw.y * rnd.uniform(0.75, 1.05), dz * hw.z * rnd.uniform(0.7, 1.0))))
                fs = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
                o = model.make_obj(f"Chunk{r}{cx}{cy}", (vs, fs), "ice" if (r + cx + cy) % 3 else "ice_deep", smooth=False, subdiv=0, outline=0.01,
                                   outline_rgb=(24, 52, 96))
                out_dir = V((c.x, c.y, 0)).normalized() if V((c.x, c.y, 0)).length > 1e-4 else V((1, 0, 0))
                vel = out_dir * rnd.uniform(1.6, 3.0) + V((0, 0, rnd.uniform(1.2, 3.2) + 0.8 * r))
                spin_axis = V((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))).normalized()
                chunks.append((o, c, vel, spin_axis, rnd.uniform(8, 16)))
    shards = []
    for i in range(10):
        a = rnd.uniform(0, 2 * math.pi)
        d = V((math.cos(a), math.sin(a), 0))
        c = d * rnd.uniform(0.1, half) + V((0, 0, rnd.uniform(0.2, h * 0.9)))
        ln = rnd.uniform(0.08, 0.16)
        o = model.make_obj(f"Shardlet{i}", model.tube([V((0, 0, -ln / 2)), V((0, 0, ln / 2))], [0.03, 0.003], segs=4, tip=True), "ice",
                           smooth=False, subdiv=0, outline=0.006, outline_rgb=(24, 52, 96))
        vel = d * rnd.uniform(2.5, 4.5) + V((0, 0, rnd.uniform(1.5, 4.0)))
        shards.append((o, c, vel, V((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 1)).normalized(), rnd.uniform(10, 25)))
    g = 9.8
    T = (n - 1) / fps
    for f in range(1, n):
        t = (f - 0.4) / fps
        fade = 1.0 - max(0.0, (t / T - 0.55) / 0.45) ** 1.5
        for o, c, vel, ax, w in chunks + shards:
            p = c + vel * t + V((0, 0, -0.5 * g * t * t))
            lo = 0.08
            if p.z < lo:
                p.z = lo + (lo - p.z) * 0.2
            rot = Matrix.Rotation(w * t, 4, ax)
            s = max(fade, 0.02)
            o.matrix_world = Matrix.Translation(p) @ rot @ Matrix.Scale(s, 4)
            o.hide_render = fade <= 0.03
        LR.render_to(sc, os.path.join(out, f"{f:02d}.png"))
    return {"anchor3d": (0, 0, 0), "top3d": (0, 0, h)}


RENDERERS = {
    "bomb": (render_bomb, 256), "boomerang": (render_boomerang, 160), "hook_head": (render_hook_head, 160), "chain": (render_chain, 96),
    "pillar_rise": (render_pillar_rise, 448), "pillar": (render_pillar, 448), "pillar_break": (render_pillar_break, 640),
    "shard": (render_shard, 128), "fairy": (render_fairy, 96), "beam": (render_beam, 192), "light_arrow": (render_light_arrow, 256),
}


def render_all(out_dir, names=None):
    _blender_imports()
    man = {"props": {}}
    for name, (fn, frame_px) in RENDERERS.items():
        if names and name not in names:
            continue
        sc, cam = setup(frame_px)
        sc.eevee.taa_render_samples = 32
        d = os.path.join(out_dir, name)
        os.makedirs(d, exist_ok=True)
        for f in os.listdir(d):
            os.remove(os.path.join(d, f))
        frames, fps, kind, _ = PROPS[name]
        info = fn(sc, cam, d, frames) or {}
        entry = {"frames": frames, "fps": fps, "kind": kind, "frame": frame_px}
        if "anchor3d" in info:
            entry["anchor"] = project(sc, cam, info["anchor3d"], frame_px)
        if "top3d" in info:
            entry["top"] = project(sc, cam, info["top3d"], frame_px)
        man["props"][name] = entry
        print(f"PROP {name}: {frames} frames", flush=True)
    path = os.path.join(out_dir, "props_manifest.json")
    old = {}
    if os.path.exists(path):
        with open(path) as fh:
            old = json.load(fh).get("props", {})
    old.update(man["props"])
    with open(path, "w") as fh:
        json.dump({"props": old}, fh, indent=1)


# ================================================================================ Pillow side ===

def pack(render_dir, char_dir):
    from PIL import Image
    with open(os.path.join(render_dir, "props_manifest.json")) as fh:
        man = json.load(fh)["props"]
    out_dir = os.path.join(char_dir, "props")
    os.makedirs(out_dir, exist_ok=True)
    table = {}
    for name in PROPS:
        if name not in man:
            print("missing", name)
            continue
        e = man[name]
        n = e["frames"]
        ims = [Image.open(os.path.join(render_dir, name, f"{f:02d}.png")).convert("RGBA") for f in range(n)]
        box = None
        for im in ims:
            b = im.getchannel("A").point(lambda v: 255 if v > 6 else 0).getbbox()
            if b:
                box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
        x0, y0 = max(box[0] - PAD, 0), max(box[1] - PAD, 0)
        x1, y1 = min(box[2] + PAD, ims[0].width), min(box[3] + PAD, ims[0].height)
        w, h = x1 - x0, y1 - y0
        sheet = Image.new("RGBA", (w * n, h), (0, 0, 0, 0))
        for f, im in enumerate(ims):
            sheet.paste(im.crop((x0, y0, x1, y1)), (f * w, 0))
        kind = e["kind"]
        if kind in ("ground", "point"):
            ax, ay = e["anchor"][0] - x0, e["anchor"][1] - y0
        elif kind == "centroid":
            a = ims[0].getchannel("A").crop((x0, y0, x1, y1))
            sx = sy = tot = 0
            px = a.load()
            for yy in range(h):
                for xx in range(w):
                    v = px[xx, yy]
                    if v:
                        sx += xx * v
                        sy += yy * v
                        tot += v
            ax, ay = sx / tot, sy / tot
        else:
            ax, ay = w / 2, h / 2
        file = name + ".webp"
        sheet.save(os.path.join(out_dir, file), "WEBP", quality=82, alpha_quality=75, method=6)
        p = {"sheet": "props/" + file, "frame_width": w, "frame_height": h, "frames": n, "fps": e["fps"], "anchor": [round(ax, 1), round(ay, 1)]}
        if "top" in e:
            p["top"] = [round(e["top"][0] - x0, 1), round(e["top"][1] - y0, 1)]
        table[name] = p
        print(f"{name}: {w}x{h} x {n} -> {file} ({os.path.getsize(os.path.join(out_dir, file)) // 1024} KB) anchor {p['anchor']}")
    lines = ["{"]
    items = list(table.items())
    for i, (k, v) in enumerate(items):
        lines.append(f' "{k}": ' + json.dumps(v) + ("," if i < len(items) - 1 else ""))
    lines.append("}")
    text = "\n".join(lines) + "\n"
    json.loads(text)
    with open(os.path.join(out_dir, "props.json"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    print("props.json:", len(table), "props")


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    if argv and argv[0] == "render":
        render_all(argv[1], argv[2].split(",") if len(argv) > 2 else None)
    elif argv and argv[0] == "pack":
        pack(argv[1], argv[2])
    else:
        print(__doc__)
