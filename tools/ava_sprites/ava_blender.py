"""Renders Ava, Jürgen and the scarab as 8-direction sprite frames (same camera as Sir Bonk).

Run with Blender (no UI):
  blender -b --factory-startup --python tools/ava_sprites/ava_blender.py -- <out dir> <ava|jurgen|scarab|portrait|preview> [anim,anim...]
Frames go to <out dir>/<what>/<anim>/d<dir>_f<frame>.png (256 px, transparent). pack.py turns them into sheets.
Everything is built from primitives in code and posed per frame from smooth curves (no keyframes),
so loops close seamlessly and one-shots ease between key poses.
"""
import bpy
import math
import os
import sys

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else os.path.join(os.environ.get("TEMP", "/tmp"), "ava_render")
WHAT = argv[1] if len(argv) > 1 else "preview"
ONLY = [a for a in argv[2].split(",") if a] if len(argv) > 2 else []

RES = 256                 # rendered size; pack.py halves it (supersampling) to 128 like Sir Bonk's cells
ELEV = 50.0               # camera elevation in degrees (Sir Bonk's pack)
ORTHO = {"ava": 3.0, "jurgen": 2.0, "scarab": 0.9, "g": 3.8}
DIRS = 8
TAU = math.pi * 2.0
R = math.radians


# ------------------------------------------------------------------ math ---

def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def ease(t):
    t = clamp(t)
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def lerp_pose(a, b, t):
    out = {}
    for k in set(a) | set(b):
        va, vb = a.get(k, BASE.get(k)), b.get(k, BASE.get(k))
        if isinstance(va, tuple):
            out[k] = tuple(lerp(x, y, t) for x, y in zip(va, vb))
        else:
            out[k] = lerp(va, vb, t)
    return out


def keyed(t, keys):
    """keys: [(time, pose dict)], times ascending in 0..1. Eased between neighbours."""
    if t <= keys[0][0]:
        return dict(keys[0][1])
    for (t0, p0), (t1, p1) in zip(keys, keys[1:]):
        if t <= t1:
            return lerp_pose(p0, p1, ease((t - t0) / max(t1 - t0, 1e-6)))
    return dict(keys[-1][1])


def P(**kw):
    """A pose: BASE with some joints changed."""
    p = dict(BASE)
    p.update(kw)
    return p


# ------------------------------------------------------------------ scene ---

def reset_scene(what):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "CPU"
    s.cycles.samples = 24
    s.cycles.adaptive_threshold = 0.03
    s.cycles.denoising_prefilter = "FAST"
    s.cycles.use_adaptive_sampling = True
    s.cycles.use_denoising = True
    s.cycles.max_bounces = 4
    s.cycles.transparent_max_bounces = 4
    s.render.use_persistent_data = True
    s.render.film_transparent = True
    s.render.resolution_x = RES
    s.render.resolution_y = RES
    s.render.filter_size = 1.2
    s.render.image_settings.file_format = "PNG"
    s.render.image_settings.color_mode = "RGBA"
    s.view_settings.view_transform = "Standard"
    s.view_settings.look = "None"
    s.view_settings.exposure = 0.0
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    bg.inputs[0].default_value = (0.30, 0.30, 0.36, 1.0)
    bg.inputs[1].default_value = 0.6
    s.world = w

    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = ORTHO.get(what, 3.0)
    cam = bpy.data.objects.new("cam", cam_data)
    s.collection.objects.link(cam)
    d = 30.0
    cam.location = (0.0, -d * math.cos(R(ELEV)), d * math.sin(R(ELEV)))
    cam.rotation_euler = (R(90.0 - ELEV), 0.0, 0.0)
    cam_data.clip_end = 100.0
    s.camera = cam

    # Key light from the upper left of the screen: shadows fall to the lower right (as Sir Bonk's).
    key = bpy.data.objects.new("key", bpy.data.lights.new("key", "SUN"))
    key.data.energy = 3.0
    key.data.angle = R(14.0)
    key.rotation_euler = (R(18.0), R(-12.0), R(-35.0))
    s.collection.objects.link(key)
    fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "SUN"))
    fill.data.energy = 0.7
    fill.data.use_shadow = False
    fill.rotation_euler = (R(60.0), R(40.0), R(150.0))
    s.collection.objects.link(fill)
    rim = bpy.data.objects.new("rim", bpy.data.lights.new("rim", "SUN"))
    rim.data.energy = 1.1
    rim.data.use_shadow = False
    rim.data.color = (0.85, 0.75, 1.0)
    rim.rotation_euler = (R(-62.0), 0.0, 0.0)
    s.collection.objects.link(rim)

    if what in ("ava", "g"):
        bpy.ops.mesh.primitive_plane_add(size=30.0, location=(0, 0, 0))
        ground = bpy.context.active_object
        ground.is_shadow_catcher = True
    return s


_mats = {}


def mat(name, color, metal=0.0, rough=0.5, emit=None, strength=0.0, alpha=1.0, coat=0.0, sheen=0.0):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if sheen > 0.0 and "Sheen Weight" in b.inputs:
        b.inputs["Sheen Weight"].default_value = sheen
        b.inputs["Sheen Tint"].default_value = (0.8, 0.6, 1.0, 1.0)
    if coat > 0.0 and "Coat Weight" in b.inputs:
        b.inputs["Coat Weight"].default_value = coat
    if emit is not None:
        b.inputs["Emission Color"].default_value = (*emit, 1.0)
        b.inputs["Emission Strength"].default_value = strength
    if alpha < 1.0:
        b.inputs["Alpha"].default_value = alpha
    _mats[name] = m
    return m


def empty(name, loc=(0, 0, 0), parent=None, rot=(0, 0, 0)):
    o = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(o)
    o.parent = parent
    o.location = loc
    o.rotation_euler = tuple(R(a) for a in rot)
    o.empty_display_size = 0.05
    return o


def part(kind, name, size, loc=(0, 0, 0), parent=None, m=None, rot=(0, 0, 0), subd=0, r2=0.5, verts=24, bev=0.0):
    if kind == "cube":
        bpy.ops.mesh.primitive_cube_add(size=1.0)
    elif kind == "cyl":
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=0.5, depth=1.0)
    elif kind == "cone":
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=0.5, radius2=r2, depth=1.0)
    elif kind == "sphere":
        bpy.ops.mesh.primitive_uv_sphere_add(segments=verts, ring_count=max(verts // 2, 8), radius=0.5)
    elif kind == "torus":
        bpy.ops.mesh.primitive_torus_add(major_radius=0.5, minor_radius=r2, major_segments=verts, minor_segments=10)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    o.parent = parent
    o.location = loc
    o.rotation_euler = tuple(R(a) for a in rot)
    for poly in o.data.polygons:
        poly.use_smooth = True
    if subd:
        mod = o.modifiers.new("subd", "SUBSURF")
        mod.levels = subd
        mod.render_levels = subd
    if bev > 0.0:
        # Bevel in object space so thin plates keep their shape (subdivision would round them into blobs).
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        mod = o.modifiers.new("bevel", "BEVEL")
        mod.width = bev
        mod.segments = 3
        mod.limit_method = "ANGLE"
        o.modifiers.new("wn", "WEIGHTED_NORMAL")
    if m is not None:
        o.data.materials.append(m)
    return o


def poly(name, verts, faces, parent, m, loc=(0, 0, 0), solidify=0.0):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.parent = parent
    o.location = loc
    o.data.materials.append(m)
    for p in o.data.polygons:
        p.use_smooth = True
    if solidify > 0.0:
        mod = o.modifiers.new("solid", "SOLIDIFY")
        mod.thickness = solidify
    return o


# ------------------------------------------------------------------- Ava ---

J = {}          # joint name -> empty
FX = {}         # named objects driven by pose values (orbs, shield, sword, armor pieces)

BASE = {
    "hips": (0.0, 0.0, 0.0), "spine": (4.0, 0.0, 0.0), "chest": (2.0, 0.0, 0.0), "head": (6.0, 0.0, 0.0),
    "shoulder_L": (-18.0, -14.0, 0.0), "elbow_L": (-82.0, 0.0, 0.0), "wrist_L": (0.0, 0.0, 0.0),
    "shoulder_R": (-6.0, 12.0, 0.0), "elbow_R": (-22.0, 0.0, 0.0), "wrist_R": (0.0, 0.0, 0.0),
    "thigh_L": (-2.0, -4.0, 0.0), "knee_L": (5.0, 0.0, 0.0), "ankle_L": (-3.0, 0.0, 0.0),
    "thigh_R": (2.0, 4.0, 0.0), "knee_R": (5.0, 0.0, 0.0), "ankle_R": (-7.0, 0.0, 0.0),
    "cape1": (10.0, 0.0, 0.0), "cape2": (5.0, 0.0, 0.0), "cape3": (4.0, 0.0, 0.0),
    "hair": (20.0, 0.0, 0.0),
    "sh_loc": (0.36, -0.06, -0.26), "sh_rot": (0.0, -6.0, 70.0), "sword_rx": 0.0,
    "hips_z": 0.0, "hips_y": 0.0, "root_x": 0.0, "root_y": 0.0, "root_z": 0.0,
    "orb_R": 0.0, "orb_L": 0.0, "glow": 0.0, "shield_s": 1.0, "sword_s": 0.0, "burst": 0.0,
}


def build_ava():
    steel = mat("steel", (0.13, 0.13, 0.16), 0.75, 0.38)
    steel_lt = mat("steel_lt", (0.42, 0.42, 0.47), 0.8, 0.3)
    trim = mat("trim", (0.62, 0.45, 0.18), 0.85, 0.32)
    cloth = mat("cloth", (0.11, 0.02, 0.17), 0.0, 0.85, sheen=0.15)
    cloth_dk = mat("cloth_dk", (0.05, 0.04, 0.07), 0.0, 0.85)
    leather = mat("leather", (0.16, 0.10, 0.07), 0.0, 0.6)
    skin = mat("skin", (0.80, 0.62, 0.55), 0.0, 0.5)
    hair = mat("hair", (0.06, 0.03, 0.08), 0.0, 0.4, coat=0.25)
    glow = mat("glow", (0.45, 0.12, 0.9), 0.0, 0.4, emit=(0.42, 0.1, 1.0), strength=2.2)
    eye = mat("eye", (0.6, 1.0, 0.6), 0.0, 0.4, emit=(0.3, 1.0, 0.25), strength=3.0)
    crack = mat("crack", (0.5, 0.2, 0.9), 0.0, 0.4, emit=(0.5, 0.15, 1.0), strength=1.8)

    root = J["root"] = empty("root")
    hips = J["hips"] = empty("hips", (0, 0, 0.98), root)
    part("cube", "pelvis", (0.30, 0.20, 0.17), (0, 0, 0), hips, steel, subd=2)
    part("cyl", "belt", (0.34, 0.24, 0.06), (0, 0, 0.07), hips, leather, subd=1)
    part("sphere", "buckle", (0.07, 0.03, 0.06), (0, -0.12, 0.07), hips, trim)
    part("cone", "skirt", (0.40, 0.31, 0.36), (0, 0.01, -0.16), hips, cloth_dk, r2=0.66)
    FX["tasset_L"] = part("cube", "tasset_L", (0.14, 0.04, 0.26), (0.12, -0.13, -0.13), hips, steel, rot=(-8, 0, -10), bev=0.015)
    FX["tasset_R"] = part("cube", "tasset_R", (0.14, 0.04, 0.26), (-0.12, -0.13, -0.13), hips, steel, rot=(-8, 0, 10), bev=0.015)
    part("cube", "tabard", (0.16, 0.02, 0.46), (0, -0.165, -0.16), hips, cloth, rot=(-6, 0, 0), bev=0.008)
    part("cube", "tabard_trim", (0.04, 0.025, 0.42), (0, -0.178, -0.15), hips, trim, rot=(-6, 0, 0))

    spine = J["spine"] = empty("spine", (0, 0, 0.08), hips)
    part("cube", "abdomen", (0.27, 0.19, 0.18), (0, 0, 0.07), spine, cloth_dk, subd=2)
    chest = J["chest"] = empty("chest", (0, 0, 0.17), spine)
    part("cube", "breastplate", (0.38, 0.25, 0.30), (0, 0, 0.10), chest, steel, subd=2)
    part("cube", "gorget", (0.24, 0.18, 0.08), (0, 0, 0.25), chest, steel_lt, subd=2)
    FX["gem"] = part("sphere", "gem", (0.07, 0.04, 0.08), (0, -0.13, 0.12), chest, glow)
    FX["crack1"] = part("cube", "crack1", (0.015, 0.02, 0.2), (0.07, -0.122, 0.08), chest, crack, rot=(0, 15, 0))
    FX["crack2"] = part("cube", "crack2", (0.015, 0.02, 0.16), (-0.08, -0.122, 0.1), chest, crack, rot=(0, -25, 0))

    neck = empty("neck", (0, 0, 0.25), chest)
    part("cyl", "neckm", (0.09, 0.09, 0.1), (0, 0, 0.03), neck, skin)
    head = J["head"] = empty("head", (0, 0, 0.07), neck)
    head.scale = (1.15, 1.15, 1.15)
    part("sphere", "face", (0.19, 0.21, 0.24), (0, -0.005, 0.1), head, skin)
    part("sphere", "hair_cap", (0.225, 0.235, 0.2), (0, 0.025, 0.15), head, hair)
    part("sphere", "hair_back", (0.2, 0.16, 0.24), (0, 0.06, 0.06), head, hair)
    part("sphere", "hair_side_L", (0.06, 0.12, 0.2), (0.09, -0.02, 0.05), head, hair)
    part("sphere", "hair_side_R", (0.06, 0.12, 0.2), (-0.09, -0.02, 0.05), head, hair)
    part("cube", "fringe", (0.19, 0.05, 0.06), (0, -0.085, 0.19), head, hair, rot=(20, 0, 0), subd=2)
    part("torus", "circlet", (0.2, 0.22, 0.2), (0, 0, 0.16), head, trim, r2=0.06, verts=28)
    part("cone", "horn_L", (0.04, 0.04, 0.12), (0.075, -0.06, 0.25), head, steel, rot=(-25, -25, 0), r2=0.0, verts=12)
    part("cone", "horn_R", (0.04, 0.04, 0.12), (-0.075, -0.06, 0.25), head, steel, rot=(-25, 25, 0), r2=0.0, verts=12)
    part("sphere", "eye_L", (0.03, 0.02, 0.018), (0.045, -0.1, 0.1), head, eye, verts=12)
    part("sphere", "eye_R", (0.03, 0.02, 0.018), (-0.045, -0.1, 0.1), head, eye, verts=12)
    hp = J["hair"] = empty("hair_tail", (0, 0.1, 0.12), head)
    part("cone", "ponytail", (0.11, 0.08, 0.36), (0, 0, -0.17), hp, hair, r2=0.15)

    for side, sx in (("L", 1.0), ("R", -1.0)):
        sh = J["shoulder_" + side] = empty("shoulder_" + side, (0.2 * sx, 0, 0.17), chest)
        FX["pauldron_" + side] = part("sphere", "pauldron_" + side, (0.2, 0.22, 0.15), (0.03 * sx, 0, 0.03), sh, steel, subd=1)
        FX["pauldron_trim_" + side] = part("torus", "ptrim_" + side, (0.19, 0.21, 0.12), (0.03 * sx, 0, 0.0), sh, trim, r2=0.07)
        part("cyl", "upperarm_" + side, (0.1, 0.1, 0.27), (0, 0, -0.13), sh, cloth_dk)
        el = J["elbow_" + side] = empty("elbow_" + side, (0, 0, -0.27), sh)
        part("sphere", "elbowcap_" + side, (0.11, 0.11, 0.1), (0, 0, 0), el, steel)
        part("cone", "gauntlet_" + side, (0.105, 0.105, 0.24), (0, 0, -0.12), el, steel, r2=0.62)
        wr = J["wrist_" + side] = empty("wrist_" + side, (0, 0, -0.25), el)
        part("sphere", "hand_" + side, (0.09, 0.08, 0.1), (0, 0, -0.03), wr, steel_lt)
        th = J["thigh_" + side] = empty("thigh_" + side, (0.1 * sx, 0, -0.04), hips)
        part("cyl", "thighm_" + side, (0.14, 0.14, 0.44), (0, 0, -0.21), th, cloth_dk)
        kn = J["knee_" + side] = empty("knee_" + side, (0, 0, -0.44), th)
        part("sphere", "kneecap_" + side, (0.12, 0.12, 0.11), (0, -0.03, 0), kn, steel)
        part("cone", "greave_" + side, (0.13, 0.13, 0.42), (0, 0, -0.2), kn, steel, r2=0.75)
        an = J["ankle_" + side] = empty("ankle_" + side, (0, 0, -0.43), kn)
        part("cube", "boot_" + side, (0.12, 0.22, 0.09), (0, -0.04, -0.01), an, leather, subd=2)

    # Cape: three curved segments so it can sway and fly behind her.
    def cape_seg(name, parent, w0, w1, h):
        verts = []
        for z, w in ((0.0, w0), (-h, w1)):
            for k in range(5):
                u = k / 4.0 - 0.5
                verts.append((u * w, 0.06 * (1.0 - (2.0 * u) ** 2), z))
        faces = [(i, i + 1, i + 6, i + 5) for i in range(4)]
        return poly(name, verts, faces, parent, cloth, solidify=0.018)
    c1 = J["cape1"] = empty("cape1", (0, 0.13, 0.24), chest)
    cape_seg("capem1", c1, 0.36, 0.40, 0.36)
    c2 = J["cape2"] = empty("cape2", (0, 0, -0.36), c1)
    cape_seg("capem2", c2, 0.40, 0.44, 0.34)
    c3 = J["cape3"] = empty("cape3", (0, 0, -0.34), c2)
    cape_seg("capem3", c3, 0.44, 0.46, 0.26)
    part("cube", "capehem", (0.46, 0.03, 0.035), (0, 0.0, -0.26), c3, trim)

    # Greatshield, posed on its own relative to the chest ("sh_loc"/"sh_rot"): tall along z, face toward -y.
    sg = FX["shield"] = empty("shield", (0, 0, 0), chest)
    part("cube", "shield_rim", (0.64, 0.05, 1.04), (0, 0, 0), sg, trim, bev=0.03)
    part("cube", "shield_face", (0.56, 0.06, 0.96), (0, -0.008, 0), sg, steel, bev=0.025)
    part("cube", "shield_band", (0.07, 0.065, 0.9), (0, -0.012, 0), sg, steel_lt, bev=0.01)
    part("cyl", "shield_boss", (0.18, 0.18, 0.05), (0, -0.04, 0.07), sg, trim, rot=(90, 0, 0))
    FX["shield_eye"] = part("sphere", "shield_eye", (0.06, 0.05, 0.1), (0, -0.07, 0.07), sg, glow)
    part("cone", "shield_spike", (0.05, 0.05, 0.16), (0, 0, 0.58), sg, steel_lt, r2=0.0, verts=12)

    # The "WEAPON" sword in the right hand (shown only in that form): blade along -y.
    sw = FX["sword"] = empty("sword", (0, 0, -0.05), J["wrist_R"])
    part("cyl", "grip", (0.04, 0.04, 0.22), (0, 0.06, 0), sw, leather, rot=(90, 0, 0), verts=12)
    part("sphere", "pommel", (0.07, 0.07, 0.07), (0, 0.18, 0), sw, trim)
    part("cube", "guard", (0.05, 0.06, 0.32), (0, -0.06, 0), sw, steel_lt, subd=1)
    part("cube", "blade", (0.02, 1.05, 0.085), (0, -0.6, 0), sw, steel_lt)
    part("cube", "edge", (0.024, 1.0, 0.018), (0, -0.62, 0.04), sw, glow)
    part("cone", "tip", (0.02, 0.09, 0.085), (0, -1.16, 0), sw, steel_lt, rot=(90, 0, 0), r2=0.0, verts=4)

    FX["orb_R"] = part("sphere", "orb_R", (0.16, 0.16, 0.16), (0, 0, -0.1), J["wrist_R"], glow)
    FX["orb_L"] = part("sphere", "orb_L", (0.16, 0.16, 0.16), (0.2, 0, -0.1), J["wrist_L"], glow)
    FX["burst"] = part("torus", "burst", (1.0, 1.0, 1.0), (0, 0, 0.03), root, glow, r2=0.025, verts=48)

    for name in ["hips", "spine", "chest", "head"]:
        J[name].rotation_mode = "XYZ"


def apply_pose(p, yaw):
    root = J["root"]
    root.rotation_euler = (R(p["root_x"]), R(p["root_y"]), yaw)
    root.location = (0, 0, p["root_z"])
    J["hips"].location = (0, p["hips_y"], 0.98 + p["hips_z"])
    for k, v in p.items():
        if k in J and isinstance(v, tuple) and k not in ("root",) and not k.startswith("sh_"):
            J[k].rotation_euler = (R(v[0]), R(v[1]), R(v[2]))
    FX["shield"].location = p["sh_loc"]
    FX["shield"].rotation_euler = tuple(R(a) for a in p["sh_rot"])
    FX["shield"].scale = (max(p["shield_s"], 0.001),) * 3
    FX["sword"].rotation_euler = (R(p["sword_rx"]), 0, 0)
    FX["sword"].scale = (max(p["sword_s"], 0.001),) * 3
    for k in ("orb_R", "orb_L"):
        s = max(p[k], 0.001)
        FX[k].scale = (0.16 * s, 0.16 * s, 0.16 * s)
        FX[k].hide_render = p[k] < 0.02
    b = p["burst"]
    FX["burst"].hide_render = b < 0.02
    FX["burst"].scale = (0.2 + 1.3 * b, 0.2 + 1.3 * b, 1.0)
    weapon = p["sword_s"] > 0.5
    for k in ("tasset_L", "tasset_R", "pauldron_L", "pauldron_R", "pauldron_trim_L", "pauldron_trim_R"):
        FX[k].hide_render = weapon
    for k in ("crack1", "crack2"):
        FX[k].hide_render = not weapon and p["glow"] < 0.3
    FX["shield"].hide_render = p["shield_s"] < 0.02
    for c in FX["shield"].children:
        c.hide_render = p["shield_s"] < 0.02
    for c in FX["sword"].children:
        c.hide_render = p["sword_s"] < 0.02


# --------------------------------------------------------- Ava animations ---

def legs_cycle(p, amp, knee_amp, lean, bob, phase):
    s, c = math.sin(phase), math.cos(phase)
    out = {
        "thigh_L": (-amp * s - 4.0, -4.0, 0.0), "thigh_R": (amp * s - 4.0, 4.0, 0.0),
        "knee_L": (6.0 + knee_amp * max(0.0, c) ** 1.3, 0.0, 0.0),
        "knee_R": (6.0 + knee_amp * max(0.0, -c) ** 1.3, 0.0, 0.0),
        "hips": (0.0, 0.0, 7.0 * s), "spine": (lean, 0.0, 0.0), "chest": (2.0, 0.0, -6.0 * s),
        "hips_z": -bob * abs(s),
    }
    out["ankle_L"] = (-0.55 * (out["thigh_L"][0] + out["knee_L"][0]), 0.0, 0.0)
    out["ankle_R"] = (-0.55 * (out["thigh_R"][0] + out["knee_R"][0]), 0.0, 0.0)
    p.update(out)
    return p


def a_idle(t):
    ph = t * TAU
    s = math.sin(ph)
    return P(spine=(4.0 + 1.4 * s, 0, 0), chest=(2.0 + 0.8 * s, 0, 0), head=(6.0 - 1.0 * s, 0, 3.0 * math.sin(ph + 1.0)),
             hips_z=0.006 * s, shoulder_R=(-6.0 + 2.0 * math.sin(ph + 0.6), 12.0 + 1.5 * s, 0),
             shoulder_L=(-18.0 + 1.5 * s, -14.0, 0), cape1=(10.0 + 2.0 * s, 0, 1.5 * math.sin(ph + 2)),
             cape2=(5.0 + 2.0 * math.sin(ph - 0.7), 0, 0), cape3=(4.0 + 2.5 * math.sin(ph - 1.4), 0, 0),
             hair=(20.0 + 3.0 * math.sin(ph - 0.5), 0, 0), glow=0.25 + 0.15 * s)


def a_fidget(t):
    look = P(head=(10.0, 0, 32.0), chest=(2.0, 0, 8.0), shoulder_R=(-25.0, 18.0, 0), elbow_R=(-60.0, 0, 0))
    heft = P(head=(2.0, 0, -24.0), shoulder_L=(-55.0, -6.0, 0), elbow_L=(-70.0, 0, 0), sh_loc=(0.32, -0.22, -0.02),
             sh_rot=(0.0, -10.0, 42.0), chest=(0, 0, -10.0),
             hips_z=-0.03, knee_L=(14.0, 0, 0), knee_R=(14.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.22, look), (0.45, look), (0.7, heft), (1.0, P())])


def a_walk(t):
    ph = t * TAU
    p = legs_cycle(P(), 26.0, 38.0, 7.0, 0.035, ph)
    s = math.sin(ph)
    p.update(shoulder_R=(-8.0 - 22.0 * s, 12.0, 0), elbow_R=(-26.0 - 12.0 * max(0.0, -s), 0, 0),
             shoulder_L=(-18.0 + 6.0 * s, -14.0, 0), head=(6.0, 0, -4.0 * s),
             cape1=(16.0 + 4.0 * math.sin(2 * ph), 0, 3.0 * s), cape2=(8.0 + 5.0 * math.sin(2 * ph - 0.8), 0, 0),
             cape3=(6.0 + 6.0 * math.sin(2 * ph - 1.6), 0, 0), hair=(28.0 + 6.0 * math.sin(2 * ph - 0.5), 0, 0))
    return p


def a_run(t):
    ph = t * TAU
    p = legs_cycle(P(), 42.0, 78.0, 15.0, 0.06, ph)
    s = math.sin(ph)
    p.update(shoulder_R=(-10.0 - 40.0 * s, 16.0, 0), elbow_R=(-70.0, 0, 0), shoulder_L=(-30.0 + 8.0 * s, -12.0, 0),
             elbow_L=(-85.0, 0, 0), head=(-4.0, 0, -6.0 * s), hips_z=0.03 - 0.07 * abs(s),
             cape1=(42.0 + 6.0 * math.sin(2 * ph), 0, 4.0 * s), cape2=(14.0 + 8.0 * math.sin(2 * ph - 0.9), 0, 0),
             cape3=(10.0 + 10.0 * math.sin(2 * ph - 1.8), 0, 0), hair=(55.0 + 8.0 * math.sin(2 * ph - 0.5), 0, 0))
    return p


def a_attack(t):
    # Shield bash: pulls the greatshield back to her side, then rams it forward with a lunge.
    wind = P(shoulder_L=(-40.0, 30.0, 0), elbow_L=(-110.0, 0, 0), sh_loc=(0.26, -0.18, -0.1), sh_rot=(10.0, 0.0, 34.0),
             chest=(0, 0, 26.0), spine=(4.0, 0, 0), hips=(0, 0, 8.0), head=(4.0, 0, -6.0), thigh_R=(14.0, 8.0, 0), knee_R=(22.0, 0, 0),
             knee_L=(16.0, 0, 0), hips_z=-0.05, shoulder_R=(-10.0, 30.0, 0), elbow_R=(-60.0, 0, 0))
    hit = P(shoulder_L=(-86.0, 6.0, 0), elbow_L=(-18.0, 0, 0), sh_loc=(0.02, -0.66, -0.08), sh_rot=(-6.0, 0.0, -4.0),
            chest=(6.0, 0, -18.0), spine=(18.0, 0, 0), hips=(0, 0, -8.0), thigh_L=(-36.0, -8.0, 0), knee_L=(34.0, 0, 0),
            thigh_R=(22.0, 8.0, 0), knee_R=(14.0, 0, 0), hips_y=-0.1, hips_z=-0.08, glow=0.6, burst=0.12,
            shoulder_R=(20.0, 30.0, 0), elbow_R=(-40.0, 0, 0), cape1=(22.0, 0, 0))
    after = dict(hit)
    after.update(sh_loc=(0.04, -0.6, -0.1), burst=0.0)
    return keyed(t, [(0.0, P()), (0.34, wind), (0.47, hit), (0.52, after), (0.64, after), (1.0, P())])


def a_attack2(t):
    # Sweeping bash: the greatshield swings across in front of her, edge first.
    wind = P(shoulder_L=(-50.0, -10.0, -30.0), elbow_L=(-80.0, 0, 0), sh_loc=(0.46, -0.16, -0.06), sh_rot=(0.0, 10.0, 84.0),
             chest=(0, 0, 34.0), hips=(0, 0, 10.0), head=(2.0, 0, -10.0), knee_L=(18.0, 0, 0), knee_R=(14.0, 0, 0), hips_z=-0.04)
    hit = P(shoulder_L=(-80.0, 50.0, 0), elbow_L=(-14.0, 0, 0), sh_loc=(-0.28, -0.52, -0.06), sh_rot=(0.0, -8.0, -42.0),
            chest=(6.0, 0, -36.0), spine=(14.0, 0, 0), hips=(0, 0, -10.0), thigh_L=(-24.0, -6.0, 0), knee_L=(26.0, 0, 0),
            hips_y=-0.06, hips_z=-0.06, glow=0.6, burst=0.12, cape1=(18.0, 0, 0))
    after = dict(hit)
    after.update(sh_loc=(-0.32, -0.46, -0.08), burst=0.0)
    return keyed(t, [(0.0, P()), (0.34, wind), (0.47, hit), (0.52, after), (0.64, after), (1.0, P())])


def a_cast_q(t):
    up = P(shoulder_R=(-150.0, 18.0, 0), elbow_R=(-30.0, 0, 0), spine=(-6.0, 0, 0), head=(-14.0, 0, 0), orb_R=0.5, glow=0.6,
           chest=(0, 0, -6.0), cape1=(14.0, 0, 0))
    swirl = dict(up)
    swirl.update(orb_R=1.35, shoulder_R=(-165.0, 22.0, 0), glow=1.0)
    rel = P(shoulder_R=(-95.0, 8.0, 0), elbow_R=(-4.0, 0, 0), spine=(12.0, 0, 0), chest=(4.0, 0, 10.0), orb_R=0.0, glow=0.6,
            thigh_L=(-16.0, -4.0, 0), knee_L=(18.0, 0, 0), hips_y=-0.04)
    return keyed(t, [(0.0, P()), (0.3, up), (0.68, swirl), (0.74, rel), (0.85, rel), (1.0, P())])


BLOCK = P(shoulder_L=(-62.0, 30.0, 0), elbow_L=(-100.0, 0, 0), sh_loc=(0.06, -0.40, -0.14), sh_rot=(8.0, 0.0, 4.0),
          spine=(12.0, 0, -8.0), chest=(4.0, 0, -6.0),
          thigh_L=(-22.0, -8.0, 0), knee_L=(30.0, 0, 0), ankle_L=(-6.0, 0, 0), thigh_R=(14.0, 10.0, 0), knee_R=(24.0, 0, 0),
          ankle_R=(-20.0, 0, 0), hips_z=-0.08, shoulder_R=(-30.0, 16.0, 0), elbow_R=(-70.0, 0, 0), head=(4.0, 0, 0),
          cape1=(14.0, 0, 0))


def a_cast_w(t):
    return keyed(t, [(0.0, P()), (0.5, dict(BLOCK, glow=0.8, hips_z=-0.11)), (1.0, dict(BLOCK, glow=0.5))])


def a_guard(t):
    s = math.sin(t * TAU)
    p = dict(BLOCK)
    p.update(spine=(12.0 + 1.2 * s, 0, -8.0), hips_z=-0.08 + 0.006 * s, glow=0.5 + 0.2 * s,
             cape1=(14.0 + 2.0 * s, 0, 0), cape2=(6.0 + 2.0 * math.sin(t * TAU - 0.8), 0, 0))
    return p


def a_guard_walk(t):
    ph = t * TAU
    p = dict(BLOCK)
    s = math.sin(ph)
    p.update(thigh_L=(-22.0 - 14.0 * s, -8.0, 0), thigh_R=(14.0 + 14.0 * s, 10.0, 0),
             knee_L=(30.0 + 14.0 * max(0.0, math.cos(ph)), 0, 0), knee_R=(24.0 + 14.0 * max(0.0, -math.cos(ph)), 0, 0),
             hips_z=-0.08 - 0.02 * abs(s), glow=0.5)
    return p


def a_cast_e(t):
    wind = P(shoulder_R=(-70.0, -55.0, 0), elbow_R=(-40.0, 0, 0), chest=(0, 0, 28.0), spine=(6.0, 0, 0), orb_R=0.7,
             hips=(0, 0, 10.0), head=(2.0, 0, 18.0), knee_L=(14.0, 0, 0), knee_R=(14.0, 0, 0), hips_z=-0.04)
    hit = P(shoulder_R=(-85.0, 50.0, 0), elbow_R=(-6.0, 0, 0), chest=(6.0, 0, -26.0), spine=(12.0, 0, 0), orb_R=1.2,
            hips=(0, 0, -10.0), head=(4.0, 0, -12.0), thigh_L=(-18.0, -6.0, 0), knee_L=(22.0, 0, 0), hips_z=-0.05, glow=0.8)
    after = dict(hit)
    after.update(orb_R=0.0, shoulder_R=(-75.0, 60.0, 0))
    return keyed(t, [(0.0, P()), (0.25, wind), (0.4, hit), (0.46, after), (0.6, after), (1.0, P())])


def a_cast_r(t):
    crouch = P(spine=(28.0, 0, 0), chest=(8.0, 0, 0), head=(-8.0, 0, 0), thigh_L=(-45.0, -8.0, 0), knee_L=(70.0, 0, 0),
               ankle_L=(-25.0, 0, 0), thigh_R=(-10.0, 8.0, 0), knee_R=(60.0, 0, 0), ankle_R=(-40.0, 0, 0), hips_z=-0.25,
               shoulder_R=(-60.0, 20.0, 0), elbow_R=(-50.0, 0, 0), orb_R=0.6, glow=0.8, cape1=(4.0, 0, 0))
    slam = dict(crouch)
    slam.update(shoulder_R=(-35.0, 14.0, 0), elbow_R=(-4.0, 0, 0), spine=(40.0, 0, 0), orb_R=1.5, hips_z=-0.32, burst=0.15)
    burst = dict(slam)
    burst.update(orb_R=0.0, burst=1.0, glow=1.0)
    rise = P(glow=0.6, burst=0.0, spine=(-4.0, 0, 0), head=(-10.0, 0, 0), shoulder_R=(-120.0, 30.0, 0), elbow_R=(-20.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.3, crouch), (0.68, slam), (0.76, burst), (0.86, rise), (1.0, P())])


def a_hurt(t):
    hit = P(spine=(-16.0, 0, 6.0), head=(-22.0, 0, 10.0), shoulder_R=(-20.0, 40.0, 0), elbow_R=(-50.0, 0, 0), hips_y=0.05,
            shoulder_L=(-10.0, -24.0, 0), knee_L=(14.0, 0, 0), knee_R=(14.0, 0, 0), hips_z=-0.03, cape1=(2.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.18, hit), (0.35, hit), (1.0, P())])


def a_stun(t):
    if t < 0.4:
        sway = 0.0
    else:
        sway = math.sin((t - 0.4) / 0.6 * TAU)
    daze = P(spine=(16.0, 0, 6.0 * sway), head=(24.0, 0, 14.0 * sway), shoulder_R=(2.0, 8.0, 0), elbow_R=(-10.0, 0, 0),
             shoulder_L=(-4.0, -8.0, 0), elbow_L=(-45.0, 0, 0), sh_loc=(0.36, -0.02, -0.36), sh_rot=(0.0, -14.0, 80.0),
             hips=(0, 0, 5.0 * sway),
             knee_L=(16.0, 0, 0), knee_R=(12.0, 0, 0), hips_z=-0.03, hips_y=0.02 * sway)
    return keyed(t, [(0.0, P()), (0.4, daze), (1.0, daze)]) if t < 0.4 else daze


KNEEL = P(thigh_L=(-85.0, -6.0, 0), knee_L=(88.0, 0, 0), ankle_L=(-6.0, 0, 0), thigh_R=(12.0, 8.0, 0), knee_R=(112.0, 0, 0),
          ankle_R=(40.0, 0, 0), hips_z=-0.42, spine=(14.0, 0, 0), head=(26.0, 0, 0), shoulder_R=(-55.0, -30.0, 0),
          elbow_R=(-115.0, 0, 0), shoulder_L=(-30.0, -18.0, 0), elbow_L=(-70.0, 0, 0), cape1=(30.0, 0, 0), cape2=(40.0, 0, 0),
          cape3=(20.0, 0, 0), glow=0.7)


def a_recall(t):
    if t < 0.3:
        return keyed(t / 0.3, [(0.0, P()), (1.0, KNEEL)])
    s = math.sin((t - 0.3) / 0.7 * TAU)
    p = dict(KNEEL)
    p.update(glow=0.7 + 0.3 * s, orb_R=0.55 + 0.25 * s, spine=(14.0 + 2.0 * s, 0, 0), burst=0.35 + 0.15 * s)
    return p


def a_spawn(t):
    flourish = P(shoulder_L=(-70.0, -30.0, 0), elbow_L=(-80.0, 0, 0), sh_loc=(0.34, -0.22, 0.12), sh_rot=(0.0, -12.0, 48.0),
                 head=(-6.0, 0, 0), spine=(-4.0, 0, 0),
                 glow=0.9, shoulder_R=(-40.0, 40.0, 0), elbow_R=(-20.0, 0, 0))
    return keyed(t, [(0.0, dict(KNEEL, burst=1.0)), (0.15, dict(KNEEL, burst=0.4)), (0.55, flourish), (1.0, P())])


def a_death(t):
    buckle = P(thigh_L=(-30.0, -6.0, 0), knee_L=(70.0, 0, 0), thigh_R=(-20.0, 6.0, 0), knee_R=(80.0, 0, 0), hips_z=-0.32,
               spine=(30.0, 0, 0), head=(30.0, 0, 0), shoulder_R=(0.0, 20.0, 0), elbow_R=(-10.0, 0, 0),
               shoulder_L=(-10.0, -20.0, 0), elbow_L=(-30.0, 0, 0), cape1=(30.0, 0, 0))
    fall = dict(buckle)
    fall.update(root_y=84.0, root_z=0.12, spine=(10.0, 0, 0), head=(-10.0, 0, 20.0), knee_L=(40.0, 0, 0), knee_R=(50.0, 0, 0),
                hips_z=-0.5, shoulder_R=(-40.0, 70.0, 0), shoulder_L=(20.0, -60.0, 0), cape1=(60.0, 0, 0), cape2=(20.0, 0, 0))
    return keyed(t, [(0.0, P()), (0.3, buckle), (0.75, fall), (1.0, fall)])


# "WEAPON" form: the shield is gone, the sword is out, her armor sheds plates and glows.
WBASE = dict(sword_s=1.0, shield_s=0.0, glow=0.85, shoulder_R=(-30.0, 18.0, 0), elbow_R=(-50.0, 0, 0), sword_rx=40.0,
             shoulder_L=(-10.0, -16.0, 0), elbow_L=(-30.0, 0, 0), spine=(10.0, 0, 0), thigh_L=(-8.0, -8.0, 0),
             thigh_R=(8.0, 8.0, 0), knee_L=(12.0, 0, 0), knee_R=(12.0, 0, 0), hips_z=-0.03)


def W(**kw):
    p = P(**WBASE)
    p.update(kw)
    return p


def a_w_idle(t):
    s = math.sin(t * TAU)
    return W(spine=(10.0 + 1.5 * s, 0, 0), hips_z=-0.03 + 0.007 * s, glow=0.8 + 0.2 * s, sword_rx=40.0 + 3.0 * s,
             cape1=(12.0 + 2.5 * s, 0, 0), cape2=(6.0 + 2.5 * math.sin(t * TAU - 0.8), 0, 0))


def a_w_run(t):
    ph = t * TAU
    p = legs_cycle(W(), 46.0, 82.0, 20.0, 0.06, ph)
    s = math.sin(ph)
    p.update(shoulder_R=(22.0 + 10.0 * s, 24.0, 0), elbow_R=(-20.0, 0, 0), sword_rx=-35.0, shoulder_L=(-10.0 + 45.0 * s, -10.0, 0),
             elbow_L=(-70.0, 0, 0), head=(-6.0, 0, -6.0 * s), hips_z=0.03 - 0.07 * abs(s),
             cape1=(55.0 + 6.0 * math.sin(2 * ph), 0, 4.0 * s), cape2=(18.0 + 8.0 * math.sin(2 * ph - 0.9), 0, 0),
             cape3=(12.0 + 10.0 * math.sin(2 * ph - 1.8), 0, 0), hair=(65.0 + 8.0 * math.sin(2 * ph - 0.5), 0, 0))
    return p


def a_w_attack(t):
    # The empowered sword hit: a big overhead cut with a burst of light on impact.
    wind = W(shoulder_R=(-150.0, 35.0, 0), elbow_R=(-95.0, 0, 0), sword_rx=10.0, chest=(0, 0, -32.0), spine=(-4.0, 0, 0),
             hips=(0, 0, -8.0), thigh_R=(18.0, 10.0, 0), knee_R=(24.0, 0, 0), head=(0, 0, 14.0), glow=1.0, orb_L=0.5)
    hit = W(shoulder_R=(-45.0, -38.0, 0), elbow_R=(-8.0, 0, 0), sword_rx=50.0, chest=(8.0, 0, 30.0), spine=(20.0, 0, 0),
            hips=(0, 0, 10.0), thigh_L=(-32.0, -8.0, 0), knee_L=(34.0, 0, 0), thigh_R=(20.0, 8.0, 0), hips_y=-0.06,
            hips_z=-0.09, glow=1.0, burst=0.75)
    after = dict(hit)
    after.update(shoulder_R=(-25.0, -48.0, 0), burst=0.0)
    return keyed(t, [(0.0, W()), (0.28, wind), (0.4, hit), (0.48, dict(hit, burst=0.95)), (0.58, after), (1.0, W())])


def a_w_cast_w(t):
    # Recast: the sword turns back into the greatshield.
    mid = P(sword_s=0.5, shield_s=0.5, glow=1.0, burst=0.8, shoulder_R=(-50.0, 0.0, 0), elbow_R=(-80.0, 0, 0),
            shoulder_L=(-50.0, 0.0, 0), elbow_L=(-80.0, 0, 0), sword_rx=-60.0, spine=(6.0, 0, 0))
    return keyed(t, [(0.0, W()), (0.25, dict(mid, sword_s=1.0, shield_s=0.0)), (0.5, mid),
                     (0.75, dict(mid, sword_s=0.0, shield_s=1.0, burst=0.3)), (1.0, P())])


AVA_ANIMS = {
    # name: (frames, fn, loop)
    "idle": (15, a_idle, True), "fidget": (15, a_fidget, False), "walk": (15, a_walk, True), "run": (15, a_run, True),
    "attack": (15, a_attack, False), "attack2": (15, a_attack2, False), "cast_q": (15, a_cast_q, False),
    "cast_w": (13, a_cast_w, False), "guard": (15, a_guard, True), "guard_walk": (15, a_guard_walk, True),
    "cast_e": (15, a_cast_e, False), "cast_r": (15, a_cast_r, False), "hurt": (15, a_hurt, False),
    "stun": (12, a_stun, False), "recall": (15, a_recall, False), "spawn": (15, a_spawn, False),
    "death": (15, a_death, False), "w_idle": (15, a_w_idle, True), "w_run": (15, a_w_run, True),
    "w_attack": (15, a_w_attack, False), "w_cast_w": (15, a_w_cast_w, False),
}


# ---------------------------------------------------------------- Jürgen ---

def build_jurgen():
    fur = mat("fur", (0.08, 0.05, 0.10), 0.0, 0.9)
    fur_lt = mat("fur_lt", (0.22, 0.13, 0.25), 0.0, 0.85)
    wing = mat("wing", (0.035, 0.012, 0.045), 0.0, 0.55, emit=(0.25, 0.05, 0.3), strength=0.25)
    bone = mat("bone", (0.30, 0.22, 0.32), 0.0, 0.5)
    eye = mat("eye_b", (1.0, 0.4, 0.4), 0.0, 0.4, emit=(0.6, 1.0, 0.45), strength=14.0)
    fang = mat("fang", (0.95, 0.92, 0.85), 0.0, 0.4)
    root = J["root"] = empty("root")
    body = J["body"] = empty("body", (0, 0, 0.0), root)
    part("sphere", "torso", (0.26, 0.32, 0.3), (0, 0.02, 0), body, fur, subd=1)
    part("sphere", "belly", (0.2, 0.22, 0.22), (0, -0.04, -0.05), body, fur_lt)
    head = J["head"] = empty("head", (0, -0.17, 0.08), body)
    part("sphere", "skull", (0.22, 0.2, 0.19), (0, 0, 0), head, fur, subd=1)
    part("sphere", "snout", (0.1, 0.1, 0.08), (0, -0.1, -0.02), head, fur_lt)
    for sx in (1.0, -1.0):
        part("cone", "ear", (0.08, 0.05, 0.16), (0.06 * sx, 0.01, 0.13), head, fur, rot=(-10, -20 * sx, 0), r2=0.0, verts=12)
        part("sphere", "eyeb", (0.035, 0.025, 0.035), (0.05 * sx, -0.09, 0.03), head, eye, verts=12)
        part("cone", "fang", (0.015, 0.015, 0.04), (0.02 * sx, -0.14, -0.06), head, fang, rot=(180, 0, 0), r2=0.0, verts=8)
        part("cone", "foot", (0.04, 0.04, 0.08), (0.06 * sx, 0.12, -0.15), body, bone, r2=0.2, verts=8)
    for side, sx in (("L", 1.0), ("R", -1.0)):
        w1 = J["wing1_" + side] = empty("wing1_" + side, (0.1 * sx, 0.0, 0.05), body)
        # Inner membrane: shoulder -> wrist (0.34 out) -> body side.
        poly("membrane1_" + side, [(0, -0.06, 0), (0.34 * sx, -0.06, 0.02), (0.36 * sx, 0.16, 0), (0.05 * sx, 0.18, 0)],
             [(0, 1, 2, 3)], w1, wing, solidify=0.008)
        part("cyl", "arm1_" + side, (0.03, 0.03, 0.34), (0.17 * sx, -0.06, 0.01), w1, bone, rot=(0, 90, 0), verts=8)
        w2 = J["wing2_" + side] = empty("wing2_" + side, (0.34 * sx, -0.06, 0.02), w1)
        verts = [(0, 0, 0), (0.34 * sx, 0.02, 0), (0.3 * sx, 0.18, 0), (0.16 * sx, 0.24, 0), (0.02 * sx, 0.22, 0)]
        poly("membrane2_" + side, verts, [(0, 1, 2, 3, 4)], w2, wing, solidify=0.008)
        for fx, fy in ((0.34, 0.02), (0.3, 0.18), (0.16, 0.24)):
            ln = math.hypot(fx, fy)
            part("cyl", "finger", (0.018, 0.018, ln), (fx * sx / 2, fy / 2, 0.003), w2, bone,
                 rot=(0, 90, math.degrees(math.atan2(fy, fx * sx))), verts=6)


def jurgen_pose(t, mode):
    if mode == "fly":
        ph = t * TAU
        flap = math.sin(ph)
        J["body"].location = (0, 0, 0.05 + 0.05 * math.cos(ph))
        J["body"].rotation_euler = (R(8.0 - 6.0 * flap), 0, 0)
        J["head"].rotation_euler = (R(-6.0 + 4.0 * flap), 0, 0)
        for side, sx in (("L", 1.0), ("R", -1.0)):
            # A shallow flap around a spread pose: from above the wings stay readable in every direction.
            J["wing1_" + side].rotation_euler = (0, R(-sx * (2.0 + 26.0 * flap)), 0)
            J["wing2_" + side].rotation_euler = (0, R(-sx * (4.0 + 20.0 * math.sin(ph - 0.7))), R(sx * 6.0 * flap))
    else:   # perched on Ava's shoulder: wings folded, breathing, a little twitch
        ph = t * TAU
        s = math.sin(ph)
        J["body"].location = (0, 0, 0.0 + 0.01 * s)
        J["body"].rotation_euler = (R(-12.0 + 2.0 * s), 0, 0)
        J["head"].rotation_euler = (R(4.0 * s), 0, R(10.0 * math.sin(ph * 2)))
        for side, sx in (("L", 1.0), ("R", -1.0)):
            J["wing1_" + side].rotation_euler = (R(10.0), R(sx * 70.0), R(-sx * 55.0))
            J["wing2_" + side].rotation_euler = (0, R(sx * 150.0 + sx * 4.0 * s), 0)


# ---------------------------------------------------------------- scarab ---

def build_scarab():
    shell = mat("shell", (0.12, 0.32, 0.2), 0.9, 0.22, coat=0.6)
    shell2 = mat("shell2", (0.35, 0.12, 0.45), 0.9, 0.25, coat=0.6)
    legm = mat("leg", (0.05, 0.05, 0.06), 0.4, 0.4)
    glow = mat("sglow", (0.3, 0.6, 0.25), 0.0, 0.4, emit=(0.4, 1.0, 0.3), strength=2.0)
    wingm = mat("swing", (0.7, 0.9, 1.0), 0.0, 0.1, alpha=0.35)
    root = J["root"] = empty("root")
    body = J["body"] = empty("body", (0, 0, 0.1), root)
    part("sphere", "thorax", (0.16, 0.12, 0.09), (0, -0.08, 0.0), body, shell2, subd=1)
    part("sphere", "headb", (0.11, 0.08, 0.07), (0, -0.16, -0.01), body, legm)
    part("sphere", "underglow", (0.2, 0.26, 0.06), (0, 0.04, -0.04), body, glow)
    for side, sx in (("L", 1.0), ("R", -1.0)):
        e = J["ely_" + side] = empty("ely_" + side, (0.005 * sx, -0.03, 0.03), body)
        part("sphere", "elytron_" + side, (0.12, 0.3, 0.11), (0.055 * sx, 0.13, 0.0), e, shell, subd=1)
        wg = J["wingb_" + side] = empty("wingb_" + side, (0.03 * sx, 0.0, 0.03), body)
        poly("wingm_" + side, [(0, 0, 0), (0.12 * sx, 0.05, 0), (0.2 * sx, 0.28, 0), (0.06 * sx, 0.3, 0)], [(0, 1, 2, 3)], wg, wingm)
        part("cone", "mandible_" + side, (0.03, 0.03, 0.1), (0.035 * sx, -0.22, -0.01), body, legm, rot=(90, 0, sx * 20.0), r2=0.0, verts=8)
        for i, y in enumerate((-0.07, 0.02, 0.11)):
            lg = J["leg%d_%s" % (i, side)] = empty("leg%d_%s" % (i, side), (0.07 * sx, y, -0.03), body)
            part("cyl", "femur", (0.022, 0.022, 0.1), (0.045 * sx, 0, -0.01), lg, legm, rot=(0, sx * 75.0, 0), verts=6)
            part("cyl", "tibia", (0.018, 0.018, 0.11), (0.1 * sx, (i - 1) * 0.02, -0.06), lg, legm,
                 rot=((i - 1) * 25.0, sx * 25.0, 0), verts=6)


def scarab_pose(t, mode):
    ph = t * TAU
    if mode == "fly":
        J["body"].location = (0, 0, 0.0 + 0.02 * math.sin(ph * 2))
        J["body"].rotation_euler = (R(-12.0), 0, 0)
        for side, sx in (("L", 1.0), ("R", -1.0)):
            J["ely_" + side].rotation_euler = (R(-20.0), R(-sx * 35.0), 0)
            J["wingb_" + side].rotation_euler = (0, R(-sx * (5.0 + 45.0 * math.sin(ph * 2))), R(sx * 20.0))
            J["wingb_" + side].hide_render = False
            for c in J["wingb_" + side].children:
                c.hide_render = False
            for i in range(3):
                J["leg%d_%s" % (i, side)].rotation_euler = (R(20.0), R(sx * 35.0), 0)
    else:   # clinging: shell closed, legs scrabbling, mandibles working
        J["body"].location = (0, 0, 0.0)
        J["body"].rotation_euler = (R(2.0 * math.sin(ph * 2)), 0, R(4.0 * math.sin(ph)))
        for side, sx in (("L", 1.0), ("R", -1.0)):
            J["ely_" + side].rotation_euler = (0, 0, 0)
            for c in J["wingb_" + side].children:
                c.hide_render = True
            for i in range(3):
                J["leg%d_%s" % (i, side)].rotation_euler = (R(14.0 * math.sin(ph * 2 + i * 2.1 + (0 if sx > 0 else math.pi))), 0, 0)


# ---------------------------------------------------------------- render ---

def yaw(d):
    # Row 0 faces right, then clockwise on screen (down-right, down, ...). The models face -Y.
    return -d * TAU / DIRS + math.pi / 2.0


def render_to(path):
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def render_set(what, anims, pose_fn):
    base = os.path.join(OUT, what)
    for name, (n, fn, loop) in anims.items():
        if ONLY and name not in ONLY:
            continue
        d_out = os.path.join(base, name)
        os.makedirs(d_out, exist_ok=True)
        for d in range(DIRS):
            for f in range(n):
                t = f / n if loop else f / max(n - 1, 1)
                pose_fn(fn, t, yaw(d))
                render_to(os.path.join(d_out, "d%d_f%02d.png" % (d, f)))
        print("RENDERED", what, name, n, "frames x", DIRS)


def ava_pose_fn(fn, t, y):
    apply_pose(fn(t), y)


def main():
    if WHAT in ("ava", "preview", "portrait"):
        s = reset_scene("ava")
        build_ava()
        if WHAT == "preview":
            # A few poses from the front-right diagonal, for checking the look quickly.
            os.makedirs(os.path.join(OUT, "preview"), exist_ok=True)
            for name, t in (("idle", 0.0), ("walk", 0.25), ("attack", 0.47), ("cast_w", 1.0), ("w_attack", 0.4), ("w_run", 0.2),
                            ("cast_r", 0.76), ("death", 1.0)):
                for d in (1, 6):
                    apply_pose(AVA_ANIMS[name][1](t), yaw(d))
                    render_to(os.path.join(OUT, "preview", "%s_d%d.png" % (name, d)))
            return
        if WHAT == "portrait":
            cam = s.camera
            cam.data.type = "PERSP"
            cam.data.lens = 85.0
            cam.location = (-0.9, -3.4, 2.15)
            cam.rotation_euler = (R(80.0), 0, R(-15.0))
            s.render.resolution_x = s.render.resolution_y = 192
            for o in s.objects:
                if o.is_shadow_catcher:
                    o.hide_render = True
            apply_pose(a_idle(0.25), yaw(2) + R(25.0))
            os.makedirs(os.path.join(OUT, "ava"), exist_ok=True)
            render_to(os.path.join(OUT, "ava", "portrait.png"))
            return
        render_set("ava", AVA_ANIMS, ava_pose_fn)
    elif WHAT == "jurgen":
        reset_scene("jurgen")
        build_jurgen()
        anims = {"fly": (12, "fly", True), "perch": (10, "perch", True)}

        def pf(mode, t, y):
            J["root"].rotation_euler = (0, 0, y)
            jurgen_pose(t, mode)
        render_set("jurgen", anims, pf)
    elif WHAT == "scarab":
        reset_scene("scarab")
        build_scarab()
        anims = {"fly": (8, "fly", True), "cling": (8, "cling", True)}

        def pf(mode, t, y):
            J["root"].rotation_euler = (0, 0, y)
            scarab_pose(t, mode)
        render_set("scarab", anims, pf)
if __name__ == "__main__" and not globals().get("SPRITE_LIB"):
    main()