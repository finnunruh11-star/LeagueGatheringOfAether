"""Yareli's 3D model and rigs, built entirely from code (run inside Blender 4.5).

The character faces +X (left = +Y, up = +Z), 1 unit = 1 m, about 1.63 m tall. Two armatures hang under one
root empty (the object that is turned for the 8 sheet directions):
  * "Rig"       her body: spine, neck/head, shoulders, arms, hands, legs, feet, one bone per pistol (`gun.R`,
                `gun.L`: in the hand, in the thigh holster or flying free) and the simulated chains (two scarf
                tails, the long hair lock, the half-cape, the sash tail);
  * "Merulina"  the hover-board: the control bone `board` (position, yaw, pitch, roll), the attachment points
                `foot_l_pad`, `foot_r_pad`, `nose`, `tail`, `core` (her feet are IK-pinned to the pads while she
                rides, see yareli_anim.py) and one bone per shard for when the board shatters.
Body parts are generated meshes: rigid parts are parented to bones, cloth-like parts (torso, cape, scarf, hair
lock) are skinned with weights computed here. Limbs are posed with an analytic IK in yareli_anim.py, so the rigs
have no constraints.

This is an original design made for this game (a cheerful tide-rider with diver goggles pushed up on a teal bob, a
long coral scarf, two bulb-topped water pistols and a shell-carved hover-board); it is built from primitives only
and is not based on, measured from or traced over any existing asset.

This file is not run by itself: yareli_render.py builds the model (build_all) for every render. To look at a change
here, `blender -b -P yareli_render.py -- preview <out_dir>` renders the rest pose from all sides (on foot, on the
board, close-ups); the header of yareli_render.py lists the whole pipeline.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

V = Vector


# --------------------------------------------------------------------------- colors ---

def srgb(r, g, b):
    return tuple(((c / 255.0 + 0.055) / 1.055) ** 2.4 if c / 255.0 > 0.04045 else c / 255.0 / 12.92 for c in (r, g, b)) + (1.0,)


# The contract's palette: water cyan #4fd6e8, foam #d9fbff, deep teal #1f7f96, navy #16304a, sea green #2fae9a,
# coral #ff6b5e, amber #ffc35a, warm light skin.
CYAN, FOAM, TEAL, NAVY, SEAGREEN, CORAL, AMBER = (79, 214, 232), (217, 251, 255), (31, 127, 150), (22, 48, 74), \
    (47, 174, 154), (255, 107, 94), (255, 195, 90)

PALETTE = {  # name: (color, rim light, specular)
    "skin": ((255, 224, 204), 0.25, 0.0),
    "blush": ((250, 176, 164), 0.2, 0.0),
    "hair": (TEAL, 0.6, 0.4),
    "hair_tip": ((66, 190, 210), 0.6, 0.4),
    "eye": ((58, 196, 226), 0.0, 0.0),
    "pupil": ((14, 52, 78), 0.0, 0.0),
    "eye_white": ((250, 253, 255), 0.0, 0.0),
    "brow": ((18, 70, 88), 0.0, 0.0),
    "suit": (NAVY, 0.7, 0.25),
    "panel": (FOAM, 0.3, 0.1),
    "cape": (SEAGREEN, 0.5, 0.1),
    "cape_in": ((24, 104, 118), 0.3, 0.05),
    "scarf": (CORAL, 0.45, 0.05),
    "scarf_dark": ((222, 78, 76), 0.4, 0.05),
    "sash": (AMBER, 0.4, 0.1),
    "pants": (TEAL, 0.5, 0.08),
    "boot": (NAVY, 0.7, 0.4),
    "glove": (NAVY, 0.6, 0.2),
    "strap": ((17, 36, 58), 0.5, 0.2),
    "trim": (CYAN, 0.4, 0.3),
    "foam": (FOAM, 0.3, 0.2),
    "amber": (AMBER, 0.5, 0.9),
    "gun": (FOAM, 0.4, 0.6),
    "shell": ((226, 250, 252), 0.35, 0.5),
    "hull": ((20, 86, 110), 0.6, 0.3),
    "rail": (TEAL, 0.6, 0.4),
    "rib": ((126, 208, 220), 0.2, 0.2),
    "foil": (SEAGREEN, 0.5, 0.4),
}
GLOW = {  # name: (color, strength). Emission is clipped per channel when shown, so strengths near 1 keep the hue.
    "lens": (AMBER, 1.12),
    "bulb": (CYAN, 1.25),
    "core": (CYAN, 1.3),
    "hot": (FOAM, 1.6),
}
OUTLINE_COLOR = (12, 26, 42)
SHADOW_TINT = (116, 136, 182)       # shadows are a cool blue version of the base color
RIM_TINT = (208, 246, 255)


# ------------------------------------------------------------------------- materials ---

def _mix(n, kind="MIX"):
    m = n.new("ShaderNodeMix")
    m.data_type = "RGBA"
    m.blend_type = kind
    return m


def _toon_group():
    ng = bpy.data.node_groups.get("Toon")
    if ng:
        return ng
    ng = bpy.data.node_groups.new("Toon", "ShaderNodeTree")
    ng.interface.new_socket("Color", in_out="INPUT", socket_type="NodeSocketColor")
    ng.interface.new_socket("Rim", in_out="INPUT", socket_type="NodeSocketFloat")
    ng.interface.new_socket("Spec", in_out="INPUT", socket_type="NodeSocketFloat")
    ng.interface.new_socket("Shader", in_out="OUTPUT", socket_type="NodeSocketShader")
    n, lk = ng.nodes, ng.links
    gi, go = n.new("NodeGroupInput"), n.new("NodeGroupOutput")
    # diffuse light -> soft bands
    dif = n.new("ShaderNodeBsdfDiffuse")
    s2r = n.new("ShaderNodeShaderToRGB")
    bw = n.new("ShaderNodeRGBToBW")
    ramp = n.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "EASE"
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.10, (0.0, 0.0, 0.0, 1)
    e[1].position, e[1].color = 0.22, (0.55, 0.55, 0.55, 1)
    e2 = e.new(0.36)
    e2.color = (1.0, 1.0, 1.0, 1)
    lk.new(dif.outputs[0], s2r.inputs[0])
    lk.new(s2r.outputs[0], bw.inputs[0])
    lk.new(bw.outputs[0], ramp.inputs[0])
    shadow = _mix(n, "MULTIPLY")
    shadow.inputs[0].default_value = 1.0
    shadow.inputs[7].default_value = srgb(*SHADOW_TINT)
    lk.new(gi.outputs["Color"], shadow.inputs[6])
    lit = _mix(n)
    lk.new(ramp.outputs[0], lit.inputs[0])
    lk.new(shadow.outputs[2], lit.inputs[6])
    lk.new(gi.outputs["Color"], lit.inputs[7])
    # rim light on the lit part of the silhouette
    lw = n.new("ShaderNodeLayerWeight")
    lw.inputs[0].default_value = 0.35
    rr = n.new("ShaderNodeMapRange")
    rr.inputs[1].default_value = 0.62
    rr.inputs[2].default_value = 0.78
    rim = n.new("ShaderNodeMath")
    rim.operation = "MULTIPLY"
    lk.new(lw.outputs["Facing"], rr.inputs[0])
    lk.new(rr.outputs[0], rim.inputs[0])
    lk.new(gi.outputs["Rim"], rim.inputs[1])
    rim_l = n.new("ShaderNodeMath")
    rim_l.operation = "MULTIPLY"
    lk.new(rim.outputs[0], rim_l.inputs[0])
    lk.new(ramp.outputs[0], rim_l.inputs[1])
    tint = _mix(n, "SCREEN")
    tint.inputs[7].default_value = srgb(*RIM_TINT)
    lk.new(rim_l.outputs[0], tint.inputs[0])
    lk.new(lit.outputs[2], tint.inputs[6])
    # specular highlight band
    gl = n.new("ShaderNodeBsdfGlossy")
    gl.inputs["Roughness"].default_value = 0.28
    s2r2 = n.new("ShaderNodeShaderToRGB")
    bw2 = n.new("ShaderNodeRGBToBW")
    sr = n.new("ShaderNodeMapRange")
    sr.inputs[1].default_value = 0.45
    sr.inputs[2].default_value = 0.6
    sp = n.new("ShaderNodeMath")
    sp.operation = "MULTIPLY"
    lk.new(gl.outputs[0], s2r2.inputs[0])
    lk.new(s2r2.outputs[0], bw2.inputs[0])
    lk.new(bw2.outputs[0], sr.inputs[0])
    lk.new(sr.outputs[0], sp.inputs[0])
    lk.new(gi.outputs["Spec"], sp.inputs[1])
    add = _mix(n, "ADD")
    add.inputs[7].default_value = (0.75, 0.8, 0.8, 1)
    lk.new(sp.outputs[0], add.inputs[0])
    lk.new(tint.outputs[2], add.inputs[6])
    em = n.new("ShaderNodeEmission")
    lk.new(add.outputs[2], em.inputs[0])
    lk.new(em.outputs[0], go.inputs[0])
    return ng


def toon_material(name, rgb, rim=0.4, spec=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    g = nt.nodes.new("ShaderNodeGroup")
    g.node_tree = _toon_group()
    g.inputs["Color"].default_value = srgb(*rgb)
    g.inputs["Rim"].default_value = rim
    g.inputs["Spec"].default_value = spec
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(g.outputs[0], out.inputs[0])
    return m


def glow_material(name, rgb, strength=3.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs[0].default_value = srgb(*rgb)
    em.inputs[1].default_value = strength
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs[0], out.inputs[0])
    return m


def outline_material():
    m = bpy.data.materials.get("Outline")
    if m:
        return m
    m = glow_material("Outline", OUTLINE_COLOR, 1.0)
    m.use_backface_culling = True
    return m


def mat(name):
    if name in GLOW:
        return glow_material(name, *GLOW[name])
    rgb, rim, spec = PALETTE[name]
    return toon_material(name, rgb, rim, spec)


# -------------------------------------------------------------------------- geometry ---

def _frame(t, up):
    side = up.cross(t)
    if side.length < 1e-5:
        side = V((1, 0, 0)).cross(t) if abs(t.x) < 0.9 else V((0, 1, 0)).cross(t)
    side.normalize()
    return side, t.cross(side).normalized()


def tube(pts, rads, segs=14, up=V((0, 0, 1)), caps=True, arc=None, closed=False):
    """Vertices/faces of a lofted tube along `pts`. rads[i] = (r_side, r_up) or a number (a single number = the
    same radius everywhere); the "up" radius lies along `up`, the "side" radius along up x tangent. arc = (a0, a1)
    in degrees makes an open sheet (0 deg = side axis, 90 = up axis). closed = the path is a loop."""
    if not isinstance(rads, (list, tuple)):
        rads = [rads] * len(pts)
    verts, faces = [], []
    n = len(pts)
    ring = segs if arc is None else segs + 1
    for i in range(n):
        if closed:
            t = (pts[(i + 1) % n] - pts[(i - 1) % n]).normalized()
        else:
            t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        side, nrm = _frame(t, up)
        r = rads[i] if isinstance(rads[i], (tuple, list)) else (rads[i], rads[i])
        for k in range(ring):
            a = (2 * math.pi * k / segs) if arc is None else math.radians(arc[0] + (arc[1] - arc[0]) * k / segs)
            verts.append(pts[i] + side * math.cos(a) * r[0] + nrm * math.sin(a) * r[1])
    for i in range(n if closed else n - 1):
        j = (i + 1) % n
        for k in range(segs):
            k2 = (k + 1) % ring if arc is None else k + 1
            faces.append((i * ring + k, i * ring + k2, j * ring + k2, j * ring + k))
    if caps and arc is None and not closed:
        for i, sgn in ((0, -1), (n - 1, 1)):
            c = len(verts)
            verts.append(pts[i].copy())
            for k in range(segs):
                a, b = i * ring + k, i * ring + (k + 1) % ring
                faces.append((a, b, c) if sgn > 0 else (b, a, c))
    return verts, faces


def ellipsoid(center, radii, segs=16, rings=10, deform=None):
    verts, faces = [], []
    for j in range(rings + 1):
        v = math.pi * j / rings
        for k in range(segs):
            u = 2 * math.pi * k / segs
            d = V((math.sin(v) * math.cos(u), math.sin(v) * math.sin(u), math.cos(v)))
            p = V((center[0] + d.x * radii[0], center[1] + d.y * radii[1], center[2] + d.z * radii[2]))
            if deform:
                p = deform(p, d)
            verts.append(p)
    for j in range(rings):
        for k in range(segs):
            a, b = j * segs + k, j * segs + (k + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    return verts, faces


def bezier(pts, n=12):
    """Points on a Catmull-Rom curve through control points."""
    out = []
    P = [pts[0]] + list(pts) + [pts[-1]]
    for i in range(1, len(P) - 2):
        for s in range(n):
            t = s / n
            p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    out.append(pts[-1].copy())
    return out


def ring(center, axis, radius, thick, segs=20, tsegs=6):
    """A torus around `center` in the plane across `axis`. radius = (r1, r2) for an ellipse."""
    axis = V(axis).normalized()
    a = axis.cross(V((0, 0, 1)))
    if a.length < 1e-4:
        a = V((1, 0, 0))
    a.normalize()
    b = axis.cross(a)
    r = radius if isinstance(radius, (tuple, list)) else (radius, radius)
    pts = [V(center) + a * math.cos(2 * math.pi * k / segs) * r[0] + b * math.sin(2 * math.pi * k / segs) * r[1] for k in range(segs)]
    return tube(pts, thick, segs=tsegs, up=axis, closed=True)


def moved(geo, m):
    """The geometry transformed by matrix `m`."""
    return [m @ v for v in geo[0]], geo[1]


def joined(*geos):
    verts, faces = [], []
    for v, f in geos:
        n = len(verts)
        verts += list(v)
        faces += [tuple(i + n for i in face) for face in f]
    return verts, faces


COLLECTION = None
XFORM = None            # optional point transform applied to everything built (used for the head group)

# Stylized proportions: the head group (head, hair, goggles) is modeled at realistic size and scaled up around
# the neck so the face and the goggles read at sprite size.
HEAD_SCALE = 1.36
HEAD_PIVOT = V((0.0, 0.0, 1.31))
HEAD_C = V((0.005, 0.0, 1.43))              # middle of the skull before that scale


def head_xf(p):
    return HEAD_PIVOT + (V(p) - HEAD_PIVOT) * HEAD_SCALE


def make_obj(name, geo, material, smooth=True, subdiv=1, outline=0.010, lining=None, thick=0.0, pick=None):
    """A mesh object. `material` is a palette name, or a list of them with pick(face center) -> index."""
    verts, faces = geo
    if XFORM:
        verts = [XFORM(v) for v in verts]
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.validate()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    COLLECTION.objects.link(ob)
    names = material if isinstance(material, (list, tuple)) else [material]
    for nm in names:
        ob.data.materials.append(mat(nm))
    if pick:
        for p in me.polygons:
            p.material_index = pick(p.center)
    if lining:
        ob.data.materials.append(mat(lining))
    ob.data.materials.append(outline_material())
    if subdiv:
        m = ob.modifiers.new("Subdiv", "SUBSURF")
        m.levels = m.render_levels = subdiv
    if thick:
        m = ob.modifiers.new("Thick", "SOLIDIFY")
        m.thickness = thick
        m.offset = -1.0
        m.use_rim = True
        if lining:
            m.material_offset = len(names)
    if outline and names[0] not in GLOW:
        m = ob.modifiers.new("Outline", "SOLIDIFY")
        m.thickness = outline
        m.offset = 1.0
        m.use_flip_normals = True
        m.use_rim = False
        m.material_offset = len(ob.data.materials) - 1
        m.material_offset_rim = len(ob.data.materials) - 1
    return ob


# ------------------------------------------------------------------------------ rig ---

L, R = 1, -1
# name: (head, tail, parent, roll axis: the bone's Z axis points this way at rest)
BONES = {
    "root": ((0, 0, 0), (0, 0, 0.2), None, (1, 0, 0)),
    "hips": ((0, 0, 0.85), (0, 0, 0.94), "root", (1, 0, 0)),
    "spine": ((0, 0, 0.94), (0, 0, 1.07), "hips", (1, 0, 0)),
    "chest": ((0, 0, 1.07), (0, 0, 1.24), "spine", (1, 0, 0)),
    "neck": ((0, 0, 1.25), (0, 0, 1.315), "chest", (1, 0, 0)),
    "head": ((0, 0, 1.315), (0, 0, 1.52), "neck", (1, 0, 0)),
}
for s, sg in (("L", L), ("R", R)):
    BONES.update({
        f"shoulder.{s}": ((0, 0.03 * sg, 1.222), (0, 0.14 * sg, 1.226), "chest", (0, 0, 1)),
        f"upper_arm.{s}": ((0, 0.15 * sg, 1.215), (-0.008, 0.168 * sg, 0.975), f"shoulder.{s}", (-1, 0, 0)),
        f"forearm.{s}": ((-0.008, 0.168 * sg, 0.975), (0.0, 0.178 * sg, 0.755), f"upper_arm.{s}", (-1, 0, 0)),
        f"hand.{s}": ((0.0, 0.178 * sg, 0.755), (0.0, 0.18 * sg, 0.67), f"forearm.{s}", (1, 0, 0)),
        f"thigh.{s}": ((0, 0.08 * sg, 0.835), (0.012, 0.086 * sg, 0.455), "hips", (1, 0, 0)),
        f"shin.{s}": ((0.012, 0.086 * sg, 0.455), (0, 0.09 * sg, 0.08), f"thigh.{s}", (1, 0, 0)),
        f"foot.{s}": ((0, 0.09 * sg, 0.08), (0.13, 0.09 * sg, 0.02), f"shin.{s}", (0, 0, 1)),
    })


def grip_point(s):
    """Middle of the fist (rest pose): where a pistol's grip sits."""
    h, t = V(BONES[f"hand.{s}"][0]), V(BONES[f"hand.{s}"][1])
    return h.lerp(t, 0.45)


# one bone per pistol: yareli_anim.py puts it in the hand, in the holster or lets it fall
for s in ("L", "R"):
    BONES[f"gun.{s}"] = (tuple(grip_point(s)), tuple(grip_point(s) + V((0.12, 0, 0))), "root", (0, 0, 1))

ANKLE = 0.08                # height of the ankle joint above the sole
CHEST_MID = V((0.0, 0.0, 1.155))        # the "chest" socket: the middle of the chest bone (rest pose)

_HZ = HEAD_C.z
# secondary motion chains (simulated): name -> (joint points, parent bone). "lock" is given before the head's scale.
CHAINS = {
    "scarf_a": ([(-0.088, 0.045, 1.262), (-0.165, 0.075, 1.14), (-0.212, 0.095, 0.998), (-0.24, 0.108, 0.852),
                 (-0.256, 0.116, 0.705), (-0.264, 0.12, 0.56)], "chest"),
    "scarf_b": ([(-0.088, -0.04, 1.258), (-0.158, -0.07, 1.145), (-0.2, -0.09, 1.012), (-0.226, -0.102, 0.876),
                 (-0.24, -0.108, 0.74)], "chest"),
    "lock": ([(0.052, -0.09, _HZ + 0.04), (0.07, -0.103, _HZ - 0.05), (0.075, -0.107, _HZ - 0.14), (0.073, -0.105, _HZ - 0.225),
              (0.068, -0.10, _HZ - 0.305)], "head"),
    "cape": ([(-0.012, 0.142, 1.262), (-0.07, 0.205, 1.12), (-0.11, 0.238, 0.98), (-0.135, 0.252, 0.85)], "chest"),
    "sash": ([(-0.03, -0.128, 0.925), (-0.06, -0.175, 0.80), (-0.075, -0.19, 0.67)], "hips"),
}


def chain_points(name):
    pts, parent = CHAINS[name]
    return [head_xf(p) if parent == "head" else V(p) for p in pts]


def chain_bones(name):
    return [f"{name}.{i}" for i in range(len(CHAINS[name][0]) - 1)]


def build_rig():
    arm = bpy.data.armatures.new("YareliRig")
    ob = bpy.data.objects.new("Rig", arm)
    COLLECTION.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.edit_bones
    for name, (h, t, parent, roll_axis) in BONES.items():
        b = eb.new(name)
        b.head, b.tail = V(h), V(t)
        b.align_roll(V(roll_axis))
        if parent:
            b.parent = eb[parent]
    for name, (_, parent) in CHAINS.items():
        pts = chain_points(name)
        prev = eb[parent]
        for i in range(len(pts) - 1):
            b = eb.new(f"{name}.{i}")
            b.head, b.tail = pts[i], pts[i + 1]
            d = (pts[i + 1] - pts[i]).normalized()
            b.align_roll(V((0, 0, 1)) if abs(d.z) < 0.7 else V((1, 0, 0)))
            b.parent = prev
            b.use_connect = i > 0
            prev = b
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in ob.pose.bones:
        pb.rotation_mode = "QUATERNION"
    return ob


def bone_world(rig, name):
    b = rig.data.bones[name]
    return b.head_local.copy(), b.tail_local.copy()


def attach(ob, rig, bone):
    """Rigid parenting that keeps the object where it was built (rest pose)."""
    mw = ob.matrix_world.copy()
    ob.parent = rig
    ob.parent_type = "BONE"
    ob.parent_bone = bone
    bpy.context.view_layer.update()
    ob.matrix_world = mw


def _seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (p - (a + ab * t)).length


def skin(ob, rig, bones, sharp=4.0, bias=None):
    """Weights from the distance to bone segments (inverse power falloff), normalized."""
    segs = {b: bone_world(rig, b) for b in bones}
    groups = {b: ob.vertex_groups.new(name=b) for b in bones}
    for v in ob.data.vertices:
        p = v.co
        ws = {}
        for b, (h, t) in segs.items():
            w = 1.0 / (_seg_dist(p, h, t) + 0.01) ** sharp
            if bias:
                w *= bias(b, p)
            ws[b] = w
        tot = sum(ws.values()) or 1.0
        for b, w in ws.items():
            if w / tot > 0.01:
                groups[b].add([v.index], w / tot, "REPLACE")
    m = ob.modifiers.new("Armature", "ARMATURE")
    m.object = rig
    ob.modifiers.move(len(ob.modifiers) - 1, 0)     # deform first, then subdivide / outline
    ob.parent = rig


def sheet(rings_, angle, segs=10):
    """An open sheet wrapped around the vertical axis: rings_ = [(z, x offset, half width y, half depth x, half
    angle in degrees)], centered on `angle` (90 = front, 270 = back, as tube() with up = +X)."""
    verts, faces = [], []
    for z, x, w, d, half in rings_:
        for k in range(segs + 1):
            a = math.radians(angle - half + 2 * half * k / segs)
            verts.append(V((x + math.sin(a) * d, -math.cos(a) * w, z)))
    for i in range(len(rings_) - 1):
        for k in range(segs):
            faces.append((i * (segs + 1) + k, i * (segs + 1) + k + 1, (i + 1) * (segs + 1) + k + 1, (i + 1) * (segs + 1) + k))
    return verts, faces


# ---------------------------------------------------------------------------- model ---

TORSO = [  # z, x offset, half width (y), half depth (x)
    (0.90, -0.004, 0.112, 0.082), (0.95, 0.0, 0.106, 0.077), (1.02, 0.004, 0.111, 0.081), (1.09, 0.012, 0.124, 0.093),
    (1.16, 0.010, 0.132, 0.090), (1.215, 0.0, 0.128, 0.078), (1.25, -0.004, 0.082, 0.058), (1.268, 0.0, 0.046, 0.042)]
TORSO_BONES = ["hips", "spine", "chest", "neck"]
CAP_C = HEAD_C + V((-0.008, 0.0, 0.01))             # the hair cap: an ellipsoid around the skull
CAP_R = (0.108, 0.098, 0.118)


def on_cap(theta, zrel, lift=0.0):
    """A point on the hair cap (before the head's scale) and the normal there: theta = degrees around the head
    (0 = front, 90 = her left), zrel = height above the cap's middle."""
    a, b, c = (r + 0.004 for r in CAP_R)
    s = math.sqrt(max(1.0 - (zrel / c) ** 2, 0.0))
    t = math.radians(theta)
    p = V((a * s * math.cos(t), b * s * math.sin(t), zrel))
    n = V((p.x / (a * a), p.y / (b * b), p.z / (c * c))).normalized()
    return CAP_C + p + n * lift, n


def frame_of(origin, z_axis, x_hint=V((0, 0, -1))):
    """Matrix with its Z axis along z_axis and its X axis as close to x_hint as possible."""
    z = V(z_axis).normalized()
    x = V(x_hint) - z * V(x_hint).dot(z)
    if x.length < 1e-5:
        x = V((1, 0, 0)) - z * z.x
    x.normalize()
    y = z.cross(x)
    return Matrix(((x.x, y.x, z.x, origin[0]), (x.y, y.y, z.y, origin[1]), (x.z, y.z, z.z, origin[2]), (0, 0, 0, 1)))


def build_model(rig):
    parts = []

    def P(*a, **k):
        o = make_obj(*a, **k)
        parts.append(o)
        return o

    def A(bone, *a, **k):
        o = P(*a, **k)
        attach(o, rig, bone)
        return o

    # ---- torso: sleeveless wetsuit top with a foam-white chest panel, skinned to the spine
    pts = [V((x, 0, z)) for z, x, _, _ in TORSO]
    torso = P("Torso", tube(pts, [(w, d) for _, _, w, d in TORSO], segs=18, up=V((1, 0, 0))), "suit")
    skin(torso, rig, TORSO_BONES)
    panel = P("ChestPanel", sheet([(1.0, 0.004, 0.116, 0.087, 18), (1.05, 0.008, 0.123, 0.093, 32), (1.10, 0.012, 0.132, 0.1, 44),
                                   (1.16, 0.010, 0.138, 0.096, 50), (1.205, 0.002, 0.134, 0.085, 48), (1.236, -0.002, 0.098, 0.068, 40)], 90),
              "panel", thick=0.006, outline=0.006)
    skin(panel, rig, TORSO_BONES)
    zline = [V((x + d + 0.008, 0, z)) for z, x, d in ((1.0, 0.004, 0.087), (1.05, 0.008, 0.093), (1.10, 0.012, 0.1), (1.16, 0.010, 0.096),
                                                      (1.205, 0.002, 0.085), (1.232, -0.002, 0.07))]
    zipper = P("Zipper", tube(bezier(zline, 3), 0.0055, segs=6), "trim", subdiv=0, outline=0.0)
    skin(zipper, rig, TORSO_BONES)
    A("chest", "ZipPull", ellipsoid(zline[-2] + V((0.006, 0, 0.012)), (0.009, 0.012, 0.016), 8, 5), "amber", subdiv=0, outline=0.004)
    A("hips", "Pelvis", tube([V((0.0, 0, 0.775)), V((-0.004, 0, 0.81)), V((-0.006, 0, 0.86)), V((-0.004, 0, 0.905)), V((0, 0, 0.935))],
                             [(0.09, 0.078), (0.12, 0.094), (0.127, 0.097), (0.116, 0.088), (0.106, 0.08)], segs=18, up=V((1, 0, 0))), "pants")

    # ---- wide sash with its knot on the right hip (the tail is simulated)
    sash = P("Sash", tube([V((-0.004, 0, 0.892)), V((-0.002, 0, 0.935)), V((0.0, 0, 0.978))], [(0.127, 0.096), (0.121, 0.091), (0.117, 0.088)],
                          segs=18, up=V((1, 0, 0)), caps=False), "sash", outline=0.007)
    skin(sash, rig, ["hips", "spine"])
    stripe = P("SashStripe", tube([V((-0.003, 0, 0.928)), V((-0.002, 0, 0.944))], [(0.1255, 0.0945), (0.124, 0.0935)], segs=18, up=V((1, 0, 0)),
                                  caps=False), "scarf", subdiv=0, outline=0.0)
    skin(stripe, rig, ["hips", "spine"])
    sp = chain_points("sash")
    A("hips", "SashKnot", ellipsoid(sp[0] + V((0.0, -0.004, 0.012)), (0.034, 0.03, 0.038), 10, 6), "sash", outline=0.006)
    pts = bezier([sp[0] + V((0.0, 0.01, 0.01))] + sp, 4)
    n = len(pts) - 1
    tail = P("SashTail", tube(pts, [(0.03 + 0.016 * k / n, 0.009) for k in range(n + 1)], segs=8, up=V((0, -1, 0))), "sash", outline=0.007)
    skin(tail, rig, ["hips"] + chain_bones("sash"), sharp=5)

    # ---- neck and head
    A("neck", "Neck", tube([V((0.0, 0, 1.24)), V((0.004, 0, 1.335))], [0.04, 0.037], segs=12), "skin")
    global XFORM
    XFORM = head_xf
    hc = HEAD_C

    def H(dx, dy, dz):
        return hc + V((dx, dy, dz))

    def head_shape(p, d):
        q = p.copy()
        if d.z < 0:                                             # narrower jaw, small chin
            t = -d.z
            q.y = hc.y + (q.y - hc.y) * (1 - 0.28 * t)
            q.x += 0.012 * t * max(d.x, 0)
        if d.x > 0.3 and d.z < 0.2:                             # flatter face
            q.x -= 0.008 * d.x
        return q
    A("head", "Head", ellipsoid(hc, (0.098, 0.088, 0.112), 20, 14, head_shape), "skin")
    for sg in (L, R):                                            # big bright eyes, lashes, raised brows, blush
        y = 0.037 * sg
        A("head", f"EyeWhite{sg}", ellipsoid(H(0.082, y, -0.008), (0.009, 0.023, 0.028), 10, 6), "eye_white", subdiv=0, outline=0.0)
        A("head", f"Iris{sg}", ellipsoid(H(0.088, y + 0.002 * sg, -0.011), (0.006, 0.0175, 0.0235), 10, 6), "eye", subdiv=0, outline=0.0)
        A("head", f"Pupil{sg}", ellipsoid(H(0.0925, y + 0.002 * sg, -0.013), (0.003, 0.0095, 0.014), 8, 5), "pupil", subdiv=0, outline=0.0)
        A("head", f"EyeHi{sg}", ellipsoid(H(0.0945, y - 0.006 * sg, 0.001), (0.002, 0.0065, 0.0065), 6, 4), "eye_white", subdiv=0, outline=0.0)
        A("head", f"Lash{sg}", tube([H(0.085, y - 0.025 * sg, 0.012), H(0.091, y, 0.021), H(0.084, y + 0.027 * sg, 0.011)],
                                    [0.004, 0.0048, 0.003], segs=6), "brow", subdiv=0, outline=0.0)
        A("head", f"Brow{sg}", tube([H(0.089, y - 0.017 * sg, 0.043), H(0.091, y + 0.002 * sg, 0.049), H(0.088, y + 0.019 * sg, 0.045)],
                                    [0.0025, 0.0027, 0.002], segs=6), "brow", subdiv=0, outline=0.0)
        A("head", f"Blush{sg}", ellipsoid(H(0.077, y * 1.3, -0.035), (0.004, 0.015, 0.007), 8, 4), "blush", subdiv=0, outline=0.0)
    A("head", "Mouth", tube([H(0.087, -0.015, -0.053), H(0.0905, -0.007, -0.059), H(0.0915, 0.0, -0.0605), H(0.0905, 0.007, -0.059),
                             H(0.087, 0.015, -0.053)], [0.002, 0.0024, 0.0026, 0.0024, 0.002], segs=6), "brow", subdiv=0, outline=0.0)

    # ---- hair: a short asymmetric bob (cap, swept fringe, short left side, longer right side, rounded back)
    def cap_shape(p, d):
        q = p.copy()
        if d.z < -0.1 and d.x < 0:
            q.z -= 0.03 * (-d.z)
        return q
    capv, capf = ellipsoid(CAP_C, CAP_R, 22, 14, cap_shape)
    keep = [f for f in capf if not (sum(capv[i].x for i in f) / 4 > hc.x + 0.03 and sum(capv[i].z for i in f) / 4 < hc.z + 0.055)]
    A("head", "HairCap", (capv, keep), "hair", thick=0.012)
    for i, y in enumerate((-0.08, -0.052, -0.022, 0.012, 0.043, 0.074)):      # fringe swept to her right, longest there
        ln = (0.03, 0.02, 0.012, 0.004, 0.0, 0.006)[i]
        sw = 1.28 if abs(y) > 0.03 else 1.15
        pts = bezier([H(0.025, y * 0.9 + 0.01, 0.12), H(0.089, y, 0.09), H(0.105, y * 1.08 - 0.004, 0.066 - ln * 0.5),
                      H(0.101, y * sw - 0.008, 0.052 - ln)], 4)
        rad = [(0.024 - 0.017 * k / (len(pts) - 1), 0.009 - 0.004 * k / (len(pts) - 1)) for k in range(len(pts))]
        A("head", f"Bang{i}", tube(pts, rad, segs=8, up=V((1, 0, 0))), "hair", outline=0.006)
    pts = bezier([H(0.04, 0.085, 0.085), H(0.068, 0.101, 0.0), H(0.064, 0.104, -0.05), H(0.05, 0.097, -0.085)], 5)
    A("head", "SideL", tube(pts, [(0.027 - 0.017 * k / (len(pts) - 1), 0.011) for k in range(len(pts))], segs=8, up=V((0, 1, 0))), "hair",
      outline=0.006)
    # the bob: a bell of hair around the back and the sides, longer on her right, with a wavy cyan-tipped hem
    brings = [(0.045, -0.008, 0.1, 0.11), (-0.02, -0.012, 0.107, 0.117), (-0.075, -0.014, 0.109, 0.119), (-0.115, -0.014, 0.104, 0.113),
              (-0.142, -0.012, 0.093, 0.1)]
    bsegs = 22
    bverts, bfaces = [], []
    for i, (dz, dx, w, d) in enumerate(brings):
        for k in range(bsegs + 1):
            a = math.radians(158 + 224 * k / bsegs)             # 270 = the back of the head
            low = i / (len(brings) - 1)
            z = dz - 0.035 * max(0.0, math.cos(a)) * low ** 1.5 - (0.012 * (k % 2) if i == len(brings) - 1 else 0.0)
            bverts.append(H(dx + math.sin(a) * d, -math.cos(a) * w, z))
    for i in range(len(brings) - 1):
        for k in range(bsegs):
            bfaces.append((i * (bsegs + 1) + k, i * (bsegs + 1) + k + 1, (i + 1) * (bsegs + 1) + k + 1, (i + 1) * (bsegs + 1) + k))
    A("head", "Bob", (bverts, bfaces), "hair", thick=0.014)
    hem = bverts[-(bsegs + 1):]
    A("head", "HairHem", tube(hem, [(0.009, 0.013)] * len(hem), segs=6, up=V((0, 0, 1))), "hair_tip", outline=0.005)
    # the long lock in front of her right ear (simulated), tied with an amber bead, cyan at the tip
    lp = [V(p) for p in CHAINS["lock"][0]]
    pts = bezier([lp[0] + V((-0.02, 0.012, 0.03))] + lp, 5)
    n = len(pts) - 1
    lock = P("Lock", tube(pts, [(0.03 - 0.016 * (k / n) ** 0.9, 0.019 - 0.009 * k / n) for k in range(n + 1)], segs=10, up=V((0, -1, 0))),
             "hair", outline=0.007)
    skin(lock, rig, ["head"] + chain_bones("lock"), sharp=5)
    tip = P("LockTip", tube(pts[-5:], [(0.0165 - 0.003 * k, 0.012 - 0.002 * k) for k in range(5)], segs=8, up=V((0, -1, 0))), "hair_tip", outline=0.0)
    skin(tip, rig, chain_bones("lock"), sharp=5)
    bead = P("LockBead", ellipsoid(pts[-6], (0.021, 0.021, 0.014), 10, 6), "amber", subdiv=0, outline=0.005)
    skin(bead, rig, chain_bones("lock"), sharp=5)

    # ---- diver goggles pushed up on the forehead: two big amber lenses in foam-white frames, a dark strap
    gog = []
    for sg in (L, R):
        c, nrm = on_cap(34 * sg, 0.079, 0.014)
        m = frame_of(c, nrm)
        gog.append(P(f"Lens{sg}", moved(ellipsoid((0, 0, 0), (0.033, 0.034, 0.012), 14, 8), m), "lens", subdiv=1, outline=0.0))
        gog.append(P(f"LensHi{sg}", moved(ellipsoid((-0.012, -0.012 * sg, 0.011), (0.009, 0.006, 0.003), 8, 4), m), "hot", subdiv=0, outline=0.0))
        gog.append(P(f"GoggleRim{sg}", moved(ring((0, 0, 0.001), (0, 0, 1), (0.037, 0.038), 0.0095, 18, 8), m), "foam", outline=0.006))
        gog.append(P(f"GoggleCup{sg}", moved(tube([V((0, 0, -0.011)), V((0, 0, 0.0))], [(0.04, 0.041), (0.039, 0.04)], segs=14, caps=False), m),
                     "strap", subdiv=0, outline=0.005))
    c, nrm = on_cap(0, 0.086, 0.014)
    gog.append(P("GoggleBridge", tube([c + V((0, -0.017, 0)), c + V((0.004, 0, 0.002)), c + V((0, 0.017, 0))], 0.0075, segs=8), "foam",
                 outline=0.005))
    strap = [on_cap(t, 0.079 * (1 + math.cos(math.radians(t))) / 2 + 0.012 * (1 - math.cos(math.radians(t))) / 2, 0.003) for t in range(46, 315, 8)]
    spts = [p for p, _ in strap]
    gog.append(P("GoggleStrap", tube(spts, [(0.0045, 0.013)] * len(spts), segs=6, up=V((0, 0, 1)), caps=False), "strap", outline=0.004))
    for o in gog:
        attach(o, rig, "head")
    XFORM = None

    # ---- long coral scarf: two chunky wraps around the neck, a knot at the back and two simulated tails
    wrap = [V((-0.006 + 0.082 * math.cos(t), 0.088 * math.sin(t), 1.262 - 0.01 * math.cos(t))) for t in [k * math.pi / 9 for k in range(18)]]
    w1 = P("ScarfWrap", tube(wrap, [(0.036, 0.04)] * len(wrap), segs=10, closed=True), "scarf")
    wrap2 = [V((-0.012 + 0.07 * math.cos(t + 0.3), 0.075 * math.sin(t + 0.3), 1.283 + 0.008 * math.sin(t))) for t in [k * math.pi / 9 for k in range(18)]]
    w2 = P("ScarfWrap2", tube(wrap2, [(0.028, 0.027)] * len(wrap2), segs=8, closed=True), "scarf_dark", outline=0.006)
    for o in (w1, w2):
        skin(o, rig, ["chest", "neck"], sharp=3, bias=lambda b, p: 2.0 if b == "chest" else 1.0)
    A("chest", "ScarfKnot", ellipsoid((-0.103, 0.004, 1.262), (0.04, 0.052, 0.04), 10, 6), "scarf", outline=0.007)
    for name, wide in (("scarf_a", 0.034), ("scarf_b", 0.031)):
        cp = chain_points(name)
        pts = bezier([cp[0] + V((0.035, 0, 0.012))] + cp, 4)
        n = len(pts) - 1
        rads = [(wide + 0.014 * (k / n), 0.011) for k in range(n + 1)]
        o = P("Tail_" + name, tube(pts, rads, segs=8, up=V((-1, 0, 0))), "scarf", outline=0.008)
        skin(o, rig, ["chest"] + chain_bones(name), sharp=5)
        band = P("TailBand_" + name, tube(pts[-6:-3], [(r[0] + 0.004, r[1] + 0.004) for r in rads[-6:-3]], segs=8, up=V((-1, 0, 0))), "foam",
                 subdiv=0, outline=0.0)
        skin(band, rig, chain_bones(name), sharp=5)

    # ---- short sea-green half-cape over the left shoulder (simulated), foam hem, amber clasp
    cp = chain_points("cape")
    cverts, cfaces = [], []
    cs = 14
    for i, c in enumerate(cp):
        wdt = 0.1 + 0.075 * i / (len(cp) - 1)
        for k in range(cs + 1):
            a = math.radians(-70 + 230 * k / cs)                         # wraps from front-left over to the back
            cverts.append(c + V((math.cos(a) * wdt * 0.9 + 0.02, math.sin(a) * wdt * 0.55 - 0.02, 0.0)))
    for i in range(len(cp) - 1):
        for k in range(cs):
            cfaces.append((i * (cs + 1) + k, i * (cs + 1) + k + 1, (i + 1) * (cs + 1) + k + 1, (i + 1) * (cs + 1) + k))
    cape = P("Cape", (cverts, cfaces), "cape", lining="cape_in", thick=0.01)

    def cape_bias(b, p):
        return (2.5 if p.z > 1.2 else 0.3) if b in ("chest", "shoulder.L") else 1.0
    skin(cape, rig, ["chest", "shoulder.L"] + chain_bones("cape"), sharp=3, bias=cape_bias)
    chem = [cverts[(len(cp) - 1) * (cs + 1) + k] for k in range(cs + 1)]
    o = P("CapeHem", tube(chem, 0.0095, segs=6, caps=False), "foam", subdiv=0, outline=0.004)
    skin(o, rig, chain_bones("cape"), sharp=3)
    A("chest", "CapeClasp", ellipsoid((0.092, 0.088, 1.222), (0.014, 0.026, 0.026), 10, 6), "amber", subdiv=0, outline=0.005)

    # ---- arms: bare, with fingerless gloves; a coral band on the right upper arm
    for sg in (L, R):
        s = "L" if sg == L else "R"
        sh, el = bone_world(rig, f"upper_arm.{s}")
        _, wr = bone_world(rig, f"forearm.{s}")
        A(f"upper_arm.{s}", f"Shoulder{s}", ellipsoid(sh, (0.046, 0.044, 0.046), 12, 8), "skin")
        A(f"upper_arm.{s}", f"UpperArm{s}", tube([sh + V((0, 0, 0.015)), sh.lerp(el, 0.5), el], [0.041, 0.037, 0.033], segs=12), "skin")
        A(f"forearm.{s}", f"Elbow{s}", ellipsoid(el, (0.034, 0.034, 0.034), 10, 6), "skin")
        A(f"forearm.{s}", f"Forearm{s}", tube([el, el.lerp(wr, 0.55), wr + V((0, 0, 0.02))], [0.033, 0.031, 0.027], segs=12), "skin")
        A(f"forearm.{s}", f"Cuff{s}", tube([el.lerp(wr, 0.6), wr + V((0, 0, 0.004))], [0.034, 0.038], segs=12, caps=False), "glove",
          thick=0.008, outline=0.006)
        A(f"forearm.{s}", f"CuffRim{s}", ring(el.lerp(wr, 0.6), wr - el, 0.035, 0.0075, 14), "trim", subdiv=0, outline=0.003)
        if sg == R:
            A("upper_arm.R", "ArmBand", ring(sh.lerp(el, 0.42), el - sh, 0.04, 0.011, 14), "scarf", subdiv=0, outline=0.004)
            A("upper_arm.R", "ArmBand2", ring(sh.lerp(el, 0.54), el - sh, 0.038, 0.006, 14), "trim", subdiv=0, outline=0.0)
        h0, h1 = bone_world(rig, f"hand.{s}")
        g = h0.lerp(h1, 0.45)
        A(f"hand.{s}", f"Hand{s}", ellipsoid(g, (0.037, 0.029, 0.046), 12, 8), "glove", outline=0.007)
        A(f"hand.{s}", f"Fingers{s}", ellipsoid(g + V((0.026, 0, -0.008)), (0.017, 0.026, 0.032), 10, 6), "skin", outline=0.004)
        A(f"hand.{s}", f"Thumb{s}", tube([h0 + V((0.025, -0.012 * sg, -0.015)), h0 + V((0.045, -0.005 * sg, -0.05))], [0.013, 0.01], segs=8),
          "skin", outline=0.004)

    # ---- legs: loose calf-length pants gathered under the knee, grip boots, thigh holsters hanging from the sash
    for sg in (L, R):
        s = "L" if sg == L else "R"
        hp, kn = bone_world(rig, f"thigh.{s}")
        _, an = bone_world(rig, f"shin.{s}")
        A(f"thigh.{s}", f"Thigh{s}", tube([hp + V((0, 0, 0.035)), hp.lerp(kn, 0.35), hp.lerp(kn, 0.75), kn + V((0, 0, 0.01))],
                                           [0.078, 0.089, 0.088, 0.078], segs=14), "pants")
        A(f"shin.{s}", f"Knee{s}", ellipsoid(kn, (0.077, 0.075, 0.075), 12, 8), "pants")
        A(f"shin.{s}", f"Calf{s}", tube([kn + V((0.002, 0, 0.02)), kn.lerp(an, 0.2), kn.lerp(an, 0.4), kn.lerp(an, 0.52)],
                                         [0.074, 0.084, 0.074, 0.05], segs=14), "pants")
        A(f"shin.{s}", f"PantCuff{s}", ring(kn.lerp(an, 0.52), an - kn, 0.05, 0.015, 14), "foam", outline=0.005)
        A(f"shin.{s}", f"Boot{s}", tube([kn.lerp(an, 0.5), kn.lerp(an, 0.75), an], [0.046, 0.043, 0.041], segs=12), "boot")
        A(f"shin.{s}", f"BootBand{s}", ring(kn.lerp(an, 0.72), an - kn, 0.045, 0.0075, 14), "trim", subdiv=0, outline=0.003)
        A(f"foot.{s}", f"Foot{s}", tube([an + V((-0.035, 0, -0.03)), an + V((0.03, 0, -0.045)), an + V((0.14, 0, -0.06))],
                                         [(0.04, 0.048), (0.042, 0.034), (0.031, 0.019)], segs=12), "boot")
        A(f"foot.{s}", f"Sole{s}", tube([an + V((-0.05, 0, -0.071)), an + V((0.05, 0, -0.072)), an + V((0.155, 0, -0.07))],
                                         [(0.036, 0.009), (0.041, 0.009), (0.027, 0.008)], segs=10), "trim", outline=0.005)
        # holster: a strap around the thigh, a hanger up to the sash, an open pouch for the barrel
        tc = hp.lerp(kn, 0.34)
        A(f"thigh.{s}", f"HolsterStrap{s}", ring(tc, kn - hp, 0.094, 0.0105, 16), "strap", subdiv=0, outline=0.004)
        A(f"thigh.{s}", f"HolsterHang{s}", tube([V((-0.02, 0.128 * sg, 0.9)), V((-0.02, 0.162 * sg, 0.8)), V((-0.016, 0.168 * sg, 0.72))],
                                                 [(0.012, 0.006)] * 3, segs=6, up=V((0, sg, 0))), "strap", subdiv=0, outline=0.004)
        hx = holster_matrix(s) @ Matrix.Translation(grip_point(s))
        A(f"thigh.{s}", f"Holster{s}", moved(tube([V((0.085, 0, 0.05)), V((0.16, 0, 0.05)), V((0.24, 0, 0.05))],
                                                   [(0.043, 0.048), (0.043, 0.048), (0.033, 0.037)], segs=10), hx), "strap", outline=0.006)
        A(f"thigh.{s}", f"HolsterStud{s}", moved(ellipsoid((0.15, 0.046 * sg, 0.05), (0.015, 0.008, 0.015), 8, 5), hx), "amber", subdiv=0,
          outline=0.003)
    return parts


PISTOL_SCALE = 1.35
HOLSTER_AT = {"L": V((-0.02, 0.172, 0.742)), "R": V((-0.02, -0.172, 0.742))}
HOLSTER_PITCH = 78.0        # degrees the holstered pistol is tipped muzzle-down (the grip points back, the bulb forward)


def holster_matrix(s):
    """Rest-pose transform that takes a pistol from the hand (see build_pistols) to its thigh holster."""
    return Matrix.Translation(HOLSTER_AT[s]) @ Matrix.Rotation(math.radians(HOLSTER_PITCH), 4, "Y") @ Matrix.Translation(-grip_point(s))


# pistol points relative to the grip point (the middle of the fist), before PISTOL_SCALE
MUZZLE_AT = V((0.156, 0.0, 0.037))
BULB_AT = V((0.046, 0.0, 0.094))
TWIRL_AT = V((0.045, 0.0, 0.012))           # the trigger guard: a twirling pistol spins around it


def build_pistols(rig):
    """The two tide pistols: a stubby rounded body, a glass water bulb on top (cyan glow), a ring nozzle. In the
    rest pose both point along +X out of the fists; each hangs on its own bone (gun.R / gun.L)."""
    out = {}
    for s in ("L", "R"):
        at = grip_point(s)
        objs = []

        def W(*a, **k):
            o = make_obj(*a, **k)
            objs.append(o)
            return o

        def p(x, y, z):
            return at + V((x, y, z))
        W(f"Gun{s}Body", tube([p(-0.04, 0, 0.037), p(-0.012, 0, 0.038), p(0.07, 0, 0.038), p(0.126, 0, 0.037)],
                              [(0.017, 0.02), (0.026, 0.03), (0.027, 0.03), (0.022, 0.024)], segs=10), "gun", outline=0.006)
        W(f"Gun{s}Ring", tube([p(0.116, 0, 0.037), p(0.152, 0, 0.037)], [0.027, 0.033], segs=12, caps=False), "amber", thick=0.008, outline=0.005)
        W(f"Gun{s}Jet", ellipsoid(p(0.146, 0, 0.037), (0.008, 0.021, 0.021), 10, 6), "bulb", subdiv=0)
        W(f"Gun{s}Collar", ring(p(0.046, 0, 0.066), (0, 0, 1), 0.023, 0.008, 12), "amber", subdiv=0, outline=0.004)
        W(f"Gun{s}Bulb", ellipsoid(p(*BULB_AT), (0.037, 0.035, 0.035), 14, 8), "bulb")
        W(f"Gun{s}BulbHi", ellipsoid(p(0.058, -0.012, 0.112), (0.011, 0.008, 0.008), 8, 4), "hot", subdiv=0)
        grip = bezier([p(0.03, 0, 0.02), p(0.0, 0, 0.0), p(-0.03, 0, -0.045), p(-0.046, 0, -0.08)], 4)
        n = len(grip) - 1
        W(f"Gun{s}Grip", tube(grip, [(0.015 + 0.004 * k / n, 0.017 + 0.004 * k / n) for k in range(n + 1)], segs=8, up=V((0, 1, 0))), "strap",
          outline=0.005)
        W(f"Gun{s}Cap", ellipsoid(p(-0.048, 0, -0.085), (0.021, 0.018, 0.014), 8, 5), "amber", subdiv=0, outline=0.004)
        W(f"Gun{s}Fin", tube([p(-0.028, 0, 0.058), p(-0.062, 0, 0.084)], [(0.016, 0.006), (0.005, 0.004)], segs=6, up=V((0, 1, 0))), "foil",
          subdiv=0, outline=0.004)
        big = Matrix.Translation(at) @ Matrix.Scale(PISTOL_SCALE, 4) @ Matrix.Translation(-at)      # oversized so it reads at sprite size
        for o in objs:
            o.matrix_world = big @ o.matrix_world
        for o in objs:
            attach(o, rig, f"gun.{s}")
        out[s] = objs
    return out


def gun_point(s, local):
    """Rest-pose position of a pistol point (MUZZLE_AT, BULB_AT, TWIRL_AT) of the pistol in hand `s`."""
    return grip_point(s) + V(local) * PISTOL_SCALE


# ------------------------------------------------------------------------- Merulina ---
# The hover-board: 1.9 m long, 0.55 m wide, pointed nose (+X), swallow tail, carved like a polished shell.

HOVER = 0.22                # height of the board's middle line above the ground at rest
PAD_L, PAD_R = (0.27, 0.0), (-0.30, 0.0)        # where her front (left) and rear (right) foot stand
CORE_X = 0.52


def half_width(x):
    if x >= -0.05:
        return 0.278 * max(0.0, 1.0 - (x + 0.05) ** 2)
    return 0.278 * (1.0 - 0.30 * ((-x - 0.05) / 0.9) ** 2)


def half_thick(x):
    return (0.012 + 0.022 * (1.0 - min(1.0, abs(x + 0.05) / 0.95) ** 2)) * min(1.0, half_width(x) / 0.05 + 0.15)


def rocker(x):
    return 0.085 * max(0.0, (x - 0.2) / 0.75) ** 2.2 + 0.02 * max(0.0, (-x - 0.5) / 0.45) ** 2


def mid_z(x):
    return HOVER + rocker(x)


def deck_z(x, y=0.0):
    w = max(half_width(x), 1e-4)
    return mid_z(x) + half_thick(x) * math.sqrt(max(0.0, 1.0 - (y / w) ** 2))


def _notch(x):
    """Inner edge of the swallow tail's two lobes."""
    return max(0.0, (-0.70 - x) * 0.56)


def _lobe(x):
    """(middle y, half width) of a tail lobe at x."""
    if x < -0.94:
        return 0.18, 0.012
    a, b = _notch(x), half_width(x)
    return (a + b) / 2, (b - a) / 2


HULL_X = [0.948, 0.93, 0.90, 0.86, 0.80, 0.72, 0.62, 0.50, 0.38, 0.25, 0.12, 0.0, -0.12, -0.25, -0.38, -0.50, -0.60, -0.68, -0.72]
LOBE_X = [-0.62, -0.70, -0.78, -0.86, -0.93, -0.968]
SHARD_CUTS = [0.948, 0.66, 0.40, 0.14, -0.10, -0.32, -0.52, -0.72]     # 7 pieces of the hull + the 2 tail lobes


def hull_geo(xs):
    pts = [V((x, 0, mid_z(x))) for x in xs]
    return tube(pts, [(max(half_width(x), 0.002), half_thick(x)) for x in xs], segs=16, up=V((0, 0, 1)))


def lobe_geo(sg):
    pts = [V((x, sg * _lobe(x)[0], mid_z(x))) for x in LOBE_X]
    return tube(pts, [(_lobe(x)[1], max(half_thick(x) * 0.9 * min(1.0, _lobe(x)[1] / 0.04), 0.006)) for x in LOBE_X], segs=12, up=V((0, 0, 1)))


def _two_tone(c):
    return 0 if c.z > mid_z(c.x) else 1


def shard_ranges():
    """[(name, middle point, kind, data)] of the pieces the board breaks into."""
    out = []
    for i in range(len(SHARD_CUTS) - 1):
        xa, xb = SHARD_CUTS[i], SHARD_CUTS[i + 1]
        xm = (xa + xb) / 2
        out.append((f"shard.{i}", V((xm, 0, mid_z(xm))), "hull", [xa + (xb - xa) * k / 4 for k in range(5)]))
    n = len(out)
    for j, sg in enumerate((L, R)):
        out.append((f"shard.{n + j}", V((-0.8, sg * 0.15, mid_z(-0.8))), "lobe", sg))
    return out


BOARD_BONES = {
    "board": ((0, 0, HOVER), (0.3, 0, HOVER), None),
    "foot_l_pad": ((PAD_L[0], PAD_L[1], deck_z(*PAD_L)), (PAD_L[0], PAD_L[1], deck_z(*PAD_L) + 0.06), "board"),
    "foot_r_pad": ((PAD_R[0], PAD_R[1], deck_z(*PAD_R)), (PAD_R[0], PAD_R[1], deck_z(*PAD_R) + 0.06), "board"),
    "nose": ((0.95, 0, mid_z(0.95)), (1.0, 0, mid_z(0.95)), "board"),
    "tail": ((-0.95, 0, mid_z(-0.95)), (-1.0, 0, mid_z(-0.95)), "board"),
    "core": ((CORE_X, 0, deck_z(CORE_X)), (CORE_X, 0, deck_z(CORE_X) + 0.06), "board"),
}
DECK_MID = V((0.0, 0.0, deck_z(0.0)))           # the "board" socket: the middle of the deck (rest pose)


def build_merulina():
    """The board's armature and meshes -> (armature object, {"board": [objects], "shards": [objects]})."""
    arm = bpy.data.armatures.new("MerulinaRig")
    brig = bpy.data.objects.new("Merulina", arm)
    COLLECTION.objects.link(brig)
    bpy.context.view_layer.objects.active = brig
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.edit_bones
    for name, (h, t, parent) in BOARD_BONES.items():
        b = eb.new(name)
        b.head, b.tail = V(h), V(t)
        b.align_roll(V((0, 0, 1)) if abs(t[2] - h[2]) < 0.01 else V((1, 0, 0)))
        if parent:
            b.parent = eb[parent]
    shards = shard_ranges()
    for name, c, _, _ in shards:
        b = eb.new(name)
        b.head, b.tail = c, c + V((0.1, 0, 0))
        b.align_roll(V((0, 0, 1)))
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in brig.pose.bones:
        pb.rotation_mode = "QUATERNION"
    objs = []

    def B(*a, **k):
        o = make_obj(*a, **k)
        objs.append(o)
        return o
    B("Hull", hull_geo(HULL_X), ["shell", "hull"], pick=_two_tone, outline=0.012)
    for sg in (L, R):
        B(f"Lobe{sg}", lobe_geo(sg), ["shell", "hull"], pick=_two_tone, outline=0.012)
    # rail: one loop around the whole outline, the swallow tail's notch included
    side = [(x, half_width(x)) for x in HULL_X[:-2]] + [(x, sum(_lobe(x))) for x in LOBE_X[1:-1]] + [(-0.975, 0.18)] \
        + [(x, _notch(x) if x < -0.71 else 0.0) for x in (-0.93, -0.86, -0.78)]
    loop = [V((x, y, mid_z(x))) for x, y in side] + [V((-0.712, 0.0, mid_z(-0.71)))] + [V((x, -y, mid_z(x))) for x, y in reversed(side)]
    B("Rail", tube(loop, 0.0135, segs=6, closed=True), "rail", outline=0.006)
    # shell carving: ribs fanning out over the deck from the tail to the nose
    for i, s in enumerate((-0.7, -0.36, 0.0, 0.36, 0.7)):
        xs = [0.86 - 1.46 * k / 15 for k in range(16)]
        pts = [V((x, s * half_width(x) * 0.97, deck_z(x, s * half_width(x) * 0.97) + 0.001)) for x in xs if not (abs(s) < 0.1 and abs(x - CORE_X) < 0.11)]
        if abs(s) < 0.1:                         # the middle rib stops at the tide core
            B("RibNose", tube([q for q in pts if q.x > CORE_X], 0.0065, segs=5), "rib", subdiv=0, outline=0.0)
            pts = [q for q in pts if q.x < CORE_X]
        B(f"Rib{i}", tube(pts, 0.0065, segs=5), "rib", subdiv=0, outline=0.0)
    # the tide core: a glowing dome in an amber ring, set into the deck ahead of her front foot
    cc = V((CORE_X, 0, deck_z(CORE_X)))
    B("CoreRing", ring(cc + V((0, 0, 0.002)), (0, 0, 1), 0.078, 0.014, 20), "amber", outline=0.005)
    B("Core", ellipsoid(cc + V((0, 0, 0.004)), (0.068, 0.068, 0.028), 14, 8), "core")
    B("CoreHot", ellipsoid(cc + V((0, 0, 0.022)), (0.03, 0.03, 0.012), 10, 5), "hot", subdiv=0)
    # grip pads under her feet
    for nm, (px, py), yaw in (("PadL", PAD_L, -35), ("PadR", PAD_R, -75)):
        m = Matrix.Translation(V((px, py, deck_z(px, py) + 0.001))) @ Matrix.Rotation(math.radians(yaw), 4, "Z")
        B(nm, moved(ellipsoid((0, 0, 0), (0.115, 0.078, 0.007), 14, 6), m), "hull", subdiv=0, outline=0.004)
    # side foils, the centre fin, the nose cap and two hover vents underneath
    for sg in (L, R):
        w0 = half_width(-0.30)
        B(f"Foil{sg}", tube([V((-0.28, sg * (w0 - 0.03), mid_z(-0.3) - 0.004)), V((-0.37, sg * (w0 + 0.06), mid_z(-0.3) - 0.03)),
                             V((-0.47, sg * (w0 + 0.13), mid_z(-0.3) - 0.062))], [(0.062, 0.009), (0.05, 0.008), (0.02, 0.006)], segs=8),
          "foil", outline=0.006)
    B("Fin", tube([V((-0.44, 0, mid_z(-0.5) - 0.015)), V((-0.53, 0, mid_z(-0.5) - 0.1)), V((-0.62, 0, mid_z(-0.5) - 0.17))],
                  [(0.009, 0.085), (0.008, 0.055), (0.005, 0.018)], segs=8, up=V((1, 0, 0))), "foil", outline=0.006)
    B("NoseCap", ellipsoid((0.925, 0, mid_z(0.925)), (0.034, 0.024, 0.016), 10, 6), "amber", outline=0.005)
    for x in (0.3, -0.34):
        B(f"Vent{x}", ellipsoid((x, 0, mid_z(x) - half_thick(x) - 0.002), (0.13, 0.075, 0.01), 12, 5), "bulb", subdiv=0)
    for o in objs:
        attach(o, brig, "board")
    pieces = []
    for name, c, kind, data in shards:
        o = make_obj("Piece_" + name, hull_geo(data) if kind == "hull" else lobe_geo(data), ["shell", "hull"], pick=_two_tone, outline=0.012)
        attach(o, brig, name)
        o.hide_render = True
        pieces.append(o)
    return brig, {"board": objs, "shards": pieces}


class Model:
    """What build_all() made: root (the empty that is turned for the sheet directions), rig, brig (Merulina),
    parts (her meshes), guns {"L"/"R": [objects]}, board / shards (Merulina's meshes, whole and in pieces)."""


def build_all():
    global COLLECTION
    COLLECTION = bpy.data.collections.new("Yareli")
    bpy.context.scene.collection.children.link(COLLECTION)
    m = Model()
    m.root = bpy.data.objects.new("YareliRoot", None)
    COLLECTION.objects.link(m.root)
    m.rig = build_rig()
    m.parts = build_model(m.rig)
    m.guns = build_pistols(m.rig)
    m.brig, b = build_merulina()
    m.board, m.shards = b["board"], b["shards"]
    m.rig.parent = m.root
    m.brig.parent = m.root
    return m
