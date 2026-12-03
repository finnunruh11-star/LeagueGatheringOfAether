"""Link's 3D model and rig, built entirely from code (run inside Blender 4.5).

Link faces +X (left = +Y, up = +Z), 1 unit = 1 m, about 1.65 m tall without the cap (the head
group is modeled at realistic size and scaled up around the neck so the face reads at sprite size).
Every part is a generated mesh: rigid parts are parented to bones, cloth-like parts (tunic, skirt,
cap, side locks) are skinned with weights computed here. Limbs are posed by the analytic IK in
link_anim.py, so the rig has no constraints.

Classic-look Link, an original procedural recreation: green tunic and long green cap, cream
undershirt and leggings, brown belt / gauntlets / knee boots, blond hair with side locks framing the
face, long pointed ears, big blue eyes. He is LEFT-handed: the Master Sword is in his left hand,
the Hylian Shield on his right forearm, the Sheikah Slate clipped to his right hip and the empty
scabbard on his back (hilt end over the right shoulder).

Bones follow Clorinde's names plus the simulated chains cap.*, skirt_f/b/l/r.*, hair_l/r.* and
the prop sockets sword (left hand), shield (right forearm), item.R (right hand), arrow, eyes, mouth.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

V = Vector


# --------------------------------------------------------------------------- colors ---

def srgb(r, g, b):
    return tuple(((c / 255.0 + 0.055) / 1.055) ** 2.4 if c / 255.0 > 0.04045 else c / 255.0 / 12.92 for c in (r, g, b)) + (1.0,)


PALETTE = {  # name: (color, rim light, specular)
    "skin": ((252, 220, 190), 0.25, 0.0),
    "skin_ear": ((250, 204, 178), 0.3, 0.0),
    "blush": ((246, 170, 150), 0.2, 0.0),
    "hair": ((250, 206, 92), 0.45, 0.4),
    "eye": ((44, 128, 236), 0.0, 0.0),
    "pupil": ((18, 36, 96), 0.0, 0.0),
    "eye_white": ((250, 250, 255), 0.0, 0.0),
    "line": ((92, 54, 30), 0.0, 0.0),
    "mouth": ((140, 50, 50), 0.0, 0.0),
    "tunic": ((64, 156, 72), 0.5, 0.06),
    "tunic_dark": ((34, 98, 50), 0.4, 0.05),
    "cap": ((82, 174, 86), 0.5, 0.06),
    "cream": ((240, 230, 200), 0.3, 0.0),
    "leather": ((130, 82, 44), 0.35, 0.2),
    "leather_dark": ((86, 52, 30), 0.35, 0.2),
    "glove": ((150, 98, 56), 0.35, 0.12),
    "boot": ((116, 72, 40), 0.4, 0.25),
    "gold": ((238, 196, 96), 0.5, 0.9),
    "blade": ((222, 230, 246), 0.6, 1.0),
    "metal": ((178, 184, 200), 0.55, 0.9),
    "dark_metal": ((84, 88, 104), 0.5, 0.8),
    "hilt": ((98, 86, 204), 0.45, 0.45),
    "grip": ((80, 54, 144), 0.35, 0.2),
    "gem": ((252, 214, 64), 0.4, 0.9),
    "shield": ((42, 78, 176), 0.5, 0.35),
    "shield_red": ((208, 40, 46), 0.4, 0.25),
    "scabbard": ((46, 66, 150), 0.45, 0.35),
    "slate": ((54, 58, 72), 0.45, 0.5),
    "wood": ((184, 122, 66), 0.4, 0.15),
    "red_gem": ((226, 40, 52), 0.4, 0.9),
    "bomb": ((42, 54, 80), 0.45, 0.45),
    "glass": ((204, 236, 246), 0.7, 0.9),
    "cork": ((168, 126, 82), 0.3, 0.0),
    "ocarina": ((58, 112, 226), 0.5, 0.7),
    "ice": ((176, 226, 248), 0.75, 1.0),
    "ice_deep": ((104, 176, 226), 0.6, 0.8),
    "fairy_wing": ((255, 214, 240), 0.6, 0.3),
}
GLOW = {  # emissive: (color, strength)
    "glow_blue": ((80, 204, 255), 3.0),
    "glow_screen": ((120, 196, 255), 1.6),
    "glow_edge": ((214, 236, 255), 1.15),
    "glow_gold": ((255, 200, 84), 1.35),
    "glow_gold_hot": ((255, 236, 170), 1.8),
    "glow_pink": ((255, 150, 220), 3.0),
    "glow_pink_core": ((255, 236, 248), 3.0),
    "glow_cyan": ((150, 236, 255), 2.2),
    "glow_cyan_core": ((236, 252, 255), 3.0),
    "glow_ice": ((214, 246, 255), 1.6),
    "glint": ((255, 252, 236), 1.5),        # the shield's parry glint: crisp, medium strength
}
OUTLINE_COLOR = (22, 26, 20)
SHADOW_TINT = (146, 140, 190)       # shadows are a cool blue-violet version of the base color
RIM_TINT = (236, 240, 255)


# ------------------------------------------------------------------------- materials ---

def _mix(n, kind="MIX"):
    m = n.new("ShaderNodeMix")
    m.data_type = "RGBA"
    m.blend_type = kind
    return m


def _toon_group():
    ng = bpy.data.node_groups.get("LinkToon")
    if ng:
        return ng
    ng = bpy.data.node_groups.new("LinkToon", "ShaderNodeTree")
    ng.interface.new_socket("Color", in_out="INPUT", socket_type="NodeSocketColor")
    ng.interface.new_socket("Rim", in_out="INPUT", socket_type="NodeSocketFloat")
    ng.interface.new_socket("Spec", in_out="INPUT", socket_type="NodeSocketFloat")
    ng.interface.new_socket("Shader", in_out="OUTPUT", socket_type="NodeSocketShader")
    n, lk = ng.nodes, ng.links
    gi, go = n.new("NodeGroupInput"), n.new("NodeGroupOutput")
    # diffuse light -> 3 soft bands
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
    add.inputs[7].default_value = (0.75, 0.75, 0.8, 1)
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
    m.diffuse_color = srgb(*rgb)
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
    m.diffuse_color = srgb(*rgb)
    return m


def outline_material(rgb=None):
    name = "Outline" if rgb is None else f"Outline_{rgb[0]}_{rgb[1]}_{rgb[2]}"
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = glow_material(name, OUTLINE_COLOR if rgb is None else rgb, 1.0)
    m.use_backface_culling = True
    return m


def mat(name):
    if name in GLOW:
        rgb, strength = GLOW[name]
        return glow_material(name, rgb, strength)
    rgb, rim, spec = PALETTE[name]
    return toon_material(name, rgb, rim, spec)


# -------------------------------------------------------------------------- geometry ---

def _frame(t, up):
    side = up.cross(t)
    if side.length < 1e-5:
        side = V((1, 0, 0)).cross(t) if abs(t.x) < 0.9 else V((0, 1, 0)).cross(t)
    side.normalize()
    return side, t.cross(side).normalized()


def tube(pts, rads, segs=14, up=V((0, 0, 1)), caps=True, arc=None, tip=False):
    """Vertices/faces of a lofted tube along `pts`. rads: a number (round, constant), a tuple
    (r_side, r_up) (elliptical, constant) or a list with one number / tuple per point.
    arc = (a0, a1) in degrees makes an open sheet (0 deg = side axis, 90 = up axis).
    tip=True closes the last ring with a point instead of a flat cap."""
    if isinstance(rads, (int, float)) or (isinstance(rads, tuple) and len(rads) == 2 and all(isinstance(x, (int, float)) for x in rads)):
        rads = [rads] * len(pts)
    verts, faces = [], []
    n = len(pts)
    ring = segs if arc is None else segs + 1
    for i in range(n):
        t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        side, nrm = _frame(t, up)
        r = rads[i] if isinstance(rads[i], (tuple, list)) else (rads[i], rads[i])
        for k in range(ring):
            a = (2 * math.pi * k / segs) if arc is None else math.radians(arc[0] + (arc[1] - arc[0]) * k / segs)
            verts.append(pts[i] + side * math.cos(a) * r[0] + nrm * math.sin(a) * r[1])
    for i in range(n - 1):
        for k in range(segs):
            k2 = (k + 1) % ring if arc is None else k + 1
            faces.append((i * ring + k, i * ring + k2, (i + 1) * ring + k2, (i + 1) * ring + k))
    if arc is None and (caps or tip):
        ends = []
        if caps:
            ends.append((0, -1))
        if caps or tip:
            ends.append((n - 1, 1))
        for i, sgn in ends:
            c = len(verts)
            if sgn > 0 and tip:
                d = (pts[-1] - pts[-2]).normalized()
                r = rads[-1] if isinstance(rads[-1], (tuple, list)) else (rads[-1], rads[-1])
                verts.append(pts[i] + d * max(r) * 1.5)
            else:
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


def ring_pts(center, radius, axis_a, axis_b, n=16, closed=True):
    m = n + 1 if closed else n
    return [center + (axis_a * math.cos(2 * math.pi * k / n) + axis_b * math.sin(2 * math.pi * k / n)) * radius for k in range(m)]


def prism(outline, origin, ax_s, ax_u, ax_n, depth, zfun=None):
    """A flat plate from a 2D outline [(s, u)] (any simple polygon) in the frame (ax_s, ax_u), front
    face at height zfun(s, u) along ax_n (default 0), back face `depth` behind."""
    n = len(outline)
    verts = []
    for s, u in outline:
        z = zfun(s, u) if zfun else 0.0
        verts.append(origin + ax_s * s + ax_u * u + ax_n * z)
    for s, u in outline:
        z = zfun(s, u) if zfun else 0.0
        verts.append(origin + ax_s * s + ax_u * u + ax_n * (z - depth))
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    for k in range(n):
        k2 = (k + 1) % n
        faces.append((k2, k, n + k, n + k2))
    return verts, faces


def dome_plate(outline, origin, ax_s, ax_u, ax_n, depth, bulge, rings=5):
    """Like prism, but the front face bulges by `bulge` toward ax_n (outline star-shaped around 0,0)."""
    n = len(outline)
    verts = []
    for j in range(rings):
        k = 1.0 - j / rings
        h = bulge * (1 - k * k)
        for s, u in outline:
            verts.append(origin + ax_s * (s * k) + ax_u * (u * k) + ax_n * h)
    c = len(verts)
    verts.append(origin + ax_n * bulge)
    faces = []
    for j in range(rings - 1):
        for k in range(n):
            k2 = (k + 1) % n
            faces.append((j * n + k, j * n + k2, (j + 1) * n + k2, (j + 1) * n + k))
    last = (rings - 1) * n
    for k in range(n):
        faces.append((last + k, last + (k + 1) % n, c))
    b0 = len(verts)
    for s, u in outline:
        verts.append(origin + ax_s * s + ax_u * u - ax_n * depth)
    faces.append(tuple(range(b0 + n - 1, b0 - 1, -1)))
    for k in range(n):
        k2 = (k + 1) % n
        faces.append((k2, k, b0 + k, b0 + k2))
    return verts, faces


def rounded_rect(w, h, r, n=4):
    """Outline of a rounded rectangle centered at 0 (counter-clockwise)."""
    out = []
    for cx, cy, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        for k in range(n + 1):
            a = math.radians(a0 + 90 * k / n)
            out.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return out


def qbez(p0, c, p1, n=8, include_end=False):
    out = []
    for k in range(n + (1 if include_end else 0)):
        t = k / n
        out.append(tuple((1 - t) ** 2 * a + 2 * (1 - t) * t * b + t * t * d for a, b, d in zip(p0, c, p1)))
    return out


COLLECTION = None
XFORM = None            # optional point transform applied to everything built (used for the head group)

# Stylized proportions: the head group (head, hair, ears, cap) is modeled at realistic size and
# scaled up around the neck so the face reads at sprite size.
HEAD_SCALE = 1.3
HEAD_PIVOT = V((0.0, 0.0, 1.40))
HC = V((0.008, 0.0, 1.512))         # head center, unscaled


def head_xf(p):
    return HEAD_PIVOT + (V(p) - HEAD_PIVOT) * HEAD_SCALE


def make_obj(name, geo, material, smooth=True, subdiv=1, outline=0.010, lining=None, thick=0.0, shadow=True, outline_rgb=None):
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
    ob.data.materials.append(mat(material))
    if lining:
        ob.data.materials.append(mat(lining))
    ob.data.materials.append(outline_material(outline_rgb))
    if subdiv:
        m = ob.modifiers.new("Subdiv", "SUBSURF")
        m.levels = m.render_levels = subdiv
    if thick:
        m = ob.modifiers.new("Thick", "SOLIDIFY")
        m.thickness = thick
        m.offset = -1.0
        m.use_rim = True
        if lining:
            m.material_offset = 1
    if outline and material not in GLOW:
        m = ob.modifiers.new("Outline", "SOLIDIFY")
        m.thickness = outline
        m.offset = 1.0
        m.use_flip_normals = True
        m.use_rim = False
        m.material_offset = len(ob.data.materials) - 1
        m.material_offset_rim = len(ob.data.materials) - 1
    ob.visible_shadow = shadow
    return ob


# ------------------------------------------------------------------------------ rig ---

L, R = 1, -1
# name: (head, tail, parent, roll axis: the bone's Z axis points this way at rest)
BONES = {
    "root": ((0, 0, 0), (0, 0, 0.2), None, (1, 0, 0)),
    "hips": ((0, 0, 0.90), (0, 0, 0.99), "root", (1, 0, 0)),
    "spine": ((0, 0, 0.99), (0, 0, 1.13), "hips", (1, 0, 0)),
    "chest": ((0, 0, 1.13), (0, 0, 1.32), "spine", (1, 0, 0)),
    "neck": ((0, 0, 1.33), (0, 0, 1.40), "chest", (1, 0, 0)),
    "head": ((0, 0, 1.40), (0, 0, 1.62), "neck", (1, 0, 0)),
}
for _s, _sg in (("L", L), ("R", R)):
    BONES.update({
        f"shoulder.{_s}": ((0, 0.03 * _sg, 1.305), (0, 0.152 * _sg, 1.31), "chest", (0, 0, 1)),
        f"upper_arm.{_s}": ((0, 0.162 * _sg, 1.297), (-0.01, 0.18 * _sg, 1.047), f"shoulder.{_s}", (-1, 0, 0)),
        f"forearm.{_s}": ((-0.01, 0.18 * _sg, 1.047), (0.0, 0.19 * _sg, 0.817), f"upper_arm.{_s}", (-1, 0, 0)),
        f"hand.{_s}": ((0.0, 0.19 * _sg, 0.817), (0.0, 0.192 * _sg, 0.732), f"forearm.{_s}", (1, 0, 0)),
        f"thigh.{_s}": ((0, 0.085 * _sg, 0.88), (0.012, 0.09 * _sg, 0.48), "hips", (1, 0, 0)),
        f"shin.{_s}": ((0.012, 0.09 * _sg, 0.48), (0, 0.095 * _sg, 0.08), f"thigh.{_s}", (1, 0, 0)),
        f"foot.{_s}": ((0, 0.095 * _sg, 0.08), (0.13, 0.095 * _sg, 0.02), f"shin.{_s}", (0, 0, 1)),
    })

GRIP = 0.45             # where along the hand bone the fist closes


def grip_point(side):
    h0, h1, _, _ = BONES[f"hand.{side}"]
    return V(h0).lerp(V(h1), GRIP)


SHIELD_OUT = 0.072      # shield center: this far out from the forearm axis


def _shield_rest_center():
    e, w = V(BONES["forearm.R"][0]), V(BONES["forearm.R"][1])
    return e.lerp(w, 0.55) + V((0, -SHIELD_OUT, 0))


EYE_Z = 1.503           # unscaled eye height
MOUTH_Z = 1.447
# prop sockets and face bones: name -> (head, tail, parent, roll axis). Sockets carry the props:
# their Y axis is where the prop points (blade, item), Z the fist direction (or the shield's face).
SOCKETS = {
    "sword": (tuple(grip_point("L")), tuple(grip_point("L") + V((0.12, 0, 0))), "hand.L", (0, 0, -1)),
    "item.R": (tuple(grip_point("R")), tuple(grip_point("R") + V((0.12, 0, 0))), "hand.R", (0, 0, -1)),
    "shield": (tuple(_shield_rest_center()), tuple(_shield_rest_center() + V((0, 0, 0.12))), "forearm.R", (0, -1, 0)),
    "arrow": (tuple(grip_point("L")), tuple(grip_point("L") + V((0, -0.12, 0))), "hand.L", (0, 0, 1)),
    "nock": (tuple(grip_point("L")), tuple(grip_point("L") + V((0, 0, 0.06))), "root", (1, 0, 0)),
    "eyes": (tuple(head_xf((HC.x + 0.07, 0, EYE_Z))), tuple(head_xf((HC.x + 0.1, 0, EYE_Z))), "head", (0, 0, 1)),
    "mouth": (tuple(head_xf((HC.x + 0.07, 0, MOUTH_Z))), tuple(head_xf((HC.x + 0.095, 0, MOUTH_Z))), "head", (0, 0, 1)),
}
GADGET_SCALE = 1.4      # held gadgets are drawn bigger than life so they read at sprite size
BOW_STRING_BACK = 0.17  # the relaxed string runs this far behind the bow's grip (toward the archer)

# secondary motion chains (simulated): name -> (joint points, parent bone). Head chains are in
# unscaled head coordinates (head_xf is applied).
_CAP = [(-0.055, 0.0, 0.108), (-0.105, 0.0, 0.096), (-0.148, 0.0, 0.056), (-0.168, 0.0, -0.002), (-0.172, 0.0, -0.068),
        (-0.162, 0.0, -0.14)]
CHAINS = {
    "cap": ([tuple(HC + V(p)) for p in _CAP], "head"),
    "hair_l": ([(0.052, 0.077, 1.566), (0.07, 0.09, 1.50), (0.066, 0.088, 1.442)], "head"),
    "hair_r": ([(0.052, -0.077, 1.566), (0.07, -0.09, 1.50), (0.066, -0.088, 1.442)], "head"),
    "skirt_f": ([(0.092, 0.0, 0.975), (0.124, 0.0, 0.81), (0.143, 0.0, 0.645)], "hips"),
    "skirt_b": ([(-0.092, 0.0, 0.975), (-0.128, 0.0, 0.81), (-0.152, 0.0, 0.632)], "hips"),
    "skirt_l": ([(0.0, 0.128, 0.975), (0.0, 0.166, 0.81), (0.0, 0.19, 0.645)], "hips"),
    "skirt_r": ([(0.0, -0.128, 0.975), (0.0, -0.166, 0.81), (0.0, -0.19, 0.645)], "hips"),
}


def chain_points(name):
    pts, parent = CHAINS[name]
    if parent == "head":
        return [head_xf(p) for p in pts]
    return [V(p) for p in pts]


def chain_bones(name):
    return [f"{name}.{i}" for i in range(len(CHAINS[name][0]) - 1)]


def build_rig():
    arm = bpy.data.armatures.new("LinkRig")
    ob = bpy.data.objects.new("Rig", arm)
    COLLECTION.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.edit_bones
    for name, (h, t, parent, roll_axis) in list(BONES.items()) + list(SOCKETS.items()):
        b = eb.new(name)
        b.head, b.tail = V(h), V(t)
        b.align_roll(V(roll_axis))
        if parent:
            b.parent = eb[parent]
        if name in SOCKETS:
            b.use_deform = name in ("eyes", "mouth")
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
    arm.display_type = "STICK"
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


def skin_fixed(ob, rig, weights):
    """weights(p) -> {bone: w} per vertex (explicit skinning)."""
    groups = {}
    for v in ob.data.vertices:
        for b, w in weights(v.co).items():
            if w <= 0:
                continue
            if b not in groups:
                groups[b] = ob.vertex_groups.new(name=b)
            groups[b].add([v.index], w, "REPLACE")
    m = ob.modifiers.new("Armature", "ARMATURE")
    m.object = rig
    ob.modifiers.move(len(ob.modifiers) - 1, 0)
    ob.parent = rig


# ---------------------------------------------------------------------------- model ---

TORSO_RINGS = [  # z, x offset, half width (y), half depth (x)
    (0.84, -0.006, 0.124, 0.089), (0.92, -0.008, 0.131, 0.093), (0.985, 0.0, 0.118, 0.084), (1.06, 0.004, 0.123, 0.087),
    (1.15, 0.01, 0.136, 0.094), (1.23, 0.012, 0.145, 0.095), (1.29, 0.004, 0.149, 0.088), (1.325, -0.004, 0.118, 0.074),
    (1.35, -0.004, 0.07, 0.056), (1.365, 0.0, 0.045, 0.043)]


def torso_surface(z):
    """(x offset, half width, half depth) of the torso at height z."""
    rs = TORSO_RINGS
    if z <= rs[0][0]:
        return rs[0][1:]
    for a, b in zip(rs, rs[1:]):
        if a[0] <= z <= b[0]:
            t = (z - a[0]) / (b[0] - a[0])
            return tuple(x + (y - x) * t for x, y in zip(a[1:], b[1:]))
    return rs[-1][1:]


def on_torso(p, off=0.0):
    """Push a point radially (in its horizontal plane) onto the torso surface + off."""
    x0, w, d = torso_surface(p.z)
    dx, dy = p.x - x0, p.y
    a = math.atan2(dy / w, dx / d)
    return V((x0 + math.cos(a) * (d + off), math.sin(a) * (w + off), p.z))


def build_model(rig):
    global XFORM
    parts = []

    def P(*a, **k):
        o = make_obj(*a, **k)
        parts.append(o)
        return o

    # ---- torso (tunic), skinned to the spine
    pts = [V((x, 0, z)) for z, x, _, _ in TORSO_RINGS]
    torso = P("Tunic", tube(pts, [(w, d) for _, _, w, d in TORSO_RINGS], segs=18, up=V((1, 0, 0))), "tunic")
    skin(torso, rig, ["hips", "spine", "chest", "neck"])
    collar = P("Collar", tube([V((-0.004, 0, 1.335)), V((0.0, 0, 1.385))], [(0.054, 0.05), (0.05, 0.047)], segs=16, up=V((1, 0, 0)),
                              caps=False), "cream", thick=0.006, outline=0.006)
    skin(collar, rig, ["chest", "neck"])
    neckline = P("Neckline", tube(ring_pts(V((-0.003, 0, 1.343)), 1.0, V((0.062, 0, 0)), V((0, 0.07, 0)), 18), 0.008, segs=6, caps=False),
                 "tunic_dark", subdiv=0, outline=0.004)
    skin(neckline, rig, ["chest", "neck"])

    # ---- belt with a round buckle, pouch; the strap of the scabbard across the chest
    belt = P("Belt", tube([V((0.0, 0, 1.0)), V((0.0, 0, 0.948))], [(0.126, 0.09), (0.134, 0.097)], segs=18, up=V((1, 0, 0)), caps=False),
             "leather", outline=0.006, thick=0.006)
    skin(belt, rig, ["hips", "spine"])
    bk = V((0.1, 0.0, 0.974))
    buckle = P("Buckle", tube([bk, bk + V((0.012, 0, 0))], 0.034, segs=18, up=V((0, 0, 1))), "gold", subdiv=0, outline=0.005)
    buckle_in = P("BuckleIn", tube([bk + V((0.006, 0, 0)), bk + V((0.0145, 0, 0))], 0.017, segs=12, up=V((0, 0, 1))), "leather_dark",
                  subdiv=0, outline=0.0)
    pouch = P("Pouch", ellipsoid((-0.07, 0.098, 0.952), (0.03, 0.04, 0.036), 10, 6,
                                 lambda p, d: V((p.x, p.y, max(p.z, 0.952 - 0.026)))), "leather", outline=0.006)
    flap = P("PouchFlap", ellipsoid((-0.078, 0.1, 0.975), (0.032, 0.043, 0.013), 10, 5), "leather_dark", subdiv=0, outline=0.004)
    for o in (buckle, buckle_in):
        attach(o, rig, "hips")
    for o in (pouch, flap):
        attach(o, rig, "pouch.0")
    # the belt's strap end hangs from under the buckle (spring part)
    sp = chain_points("strap")
    pts = bezier(sp, 3)
    n = len(pts) - 1
    belt_end = P("BeltEnd", tube(pts, [(0.0135 - 0.002 * k / n, 0.0042) for k in range(n + 1)], segs=6, up=V((1, 0, 0))), "leather",
                 subdiv=0, outline=0.004)
    skin(belt_end, rig, ["hips"] + chain_bones("strap"), sharp=4,
         bias=lambda b, p: (8.0 if p.z > sp[0].z - 0.008 else 0.05) if b == "hips" else 1.0)
    # strap: a band around the torso in a tilted plane through the right shoulder and the left hip
    sc = V((0.0, 0.0, 1.14))
    u2 = V((0.0, -0.24, 0.35)).normalized()
    strap_pts = []
    for k in range(33):
        a = 2 * math.pi * k / 32
        q = sc + V((math.cos(a) * 0.1, 0, 0)) + u2 * math.sin(a) * 0.215
        strap_pts.append(on_torso(q, 0.007))
    strap = P("Strap", tube(strap_pts, (0.022, 0.005), segs=6, up=V((0, 0, 1)), caps=False), "leather_dark", subdiv=0, outline=0.004)
    skin(strap, rig, ["spine", "chest", "shoulder.R"])

    # ---- skirt of the tunic, simulated (lining inside), dark hem
    sk_rings = [(0.985, 0.124, 0.089, 0.0), (0.905, 0.152, 0.11, 0.0), (0.78, 0.17, 0.128, -0.003), (0.645, 0.19, 0.147, -0.006)]
    verts, faces = [], []
    ns = 28
    for i, (z, w, d, x0) in enumerate(sk_rings):
        for k in range(ns):
            a = 2 * math.pi * k / ns
            back = max(0.0, -math.cos(a))
            verts.append(V((x0 + math.cos(a) * d, math.sin(a) * w, z - 0.012 * back * (i / 3))))
    for i in range(len(sk_rings) - 1):
        for k in range(ns):
            faces.append((i * ns + k, i * ns + (k + 1) % ns, (i + 1) * ns + (k + 1) % ns, (i + 1) * ns + k))
    skirt = P("Skirt", (verts, faces), "tunic", lining="tunic_dark", thick=0.008)
    sk_chains = ["skirt_f", "skirt_b", "skirt_l", "skirt_r"]
    skirt_bones = ["hips"] + [b for c in sk_chains for b in chain_bones(c)]

    def skirt_bias(b, p):
        return (4.0 if p.z > 0.95 else 0.3) if b == "hips" else 1.0
    skin(skirt, rig, skirt_bones, sharp=3, bias=skirt_bias)
    hem = [verts[(len(sk_rings) - 1) * ns + k] for k in range(ns)] + [verts[(len(sk_rings) - 1) * ns]]
    hem_o = P("SkirtHem", tube(hem, (0.012, 0.009), segs=6, caps=False), "tunic_dark", subdiv=0, outline=0.004)
    skin(hem_o, rig, skirt_bones, sharp=3, bias=skirt_bias)

    # ---- the Sheikah Slate clipped to the right hip
    slate_hip = build_slate(V((0.005, -0.175, 0.878)), V((0, -1, -0.25)), V((1, 0, 0)), "SlateHip")
    scale_about(slate_hip, V((0.005, -0.175, 0.878)), 1.15)
    for o in slate_hip:
        attach(o, rig, "slate.0")
    clip = P("SlateClip", tube([V((0.005, -0.14, 0.95)), V((0.005, -0.17, 0.915))], (0.014, 0.004), segs=6, up=V((0, -1, 0))), "leather_dark",
             subdiv=0, outline=0.003)
    attach(clip, rig, "hips")

    # ---- scabbard on the back: hilt end over the right shoulder, tip at the left hip
    scab = build_scabbard()
    for o in scab:
        attach(o, rig, "scab.0")
    parts += scab

    # ---- neck and head
    neck = P("Neck", tube([V((0.0, 0, 1.33)), V((0.006, 0, 1.46))], [0.041, 0.038], segs=12), "skin")
    attach(neck, rig, "neck")
    XFORM = head_xf
    hc = HC

    def head_shape(p, d):
        q = p.copy()
        if d.z < 0:                                             # narrower jaw, small pointed chin
            t = -d.z
            q.y = hc.y + (q.y - hc.y) * (1 - 0.3 * t)
            q.x += 0.012 * t * max(d.x, 0)
        if d.x > 0.3 and d.z < 0.25:                            # flatter face
            q.x -= 0.008 * d.x
        return q
    head = P("Head", ellipsoid(hc, (0.092, 0.083, 0.104), 20, 14, head_shape), "skin")
    attach(head, rig, "head")
    face_eyes, face_head = [], []
    for sg in (L, R):                                            # big blue eyes, highlights, lashes, brows, blush
        y = 0.035 * sg
        ez = EYE_Z
        face_eyes += [
            P(f"EyeWhite{sg}", ellipsoid((hc.x + 0.074, y, ez), (0.0105, 0.0205, 0.027), 10, 6), "eye_white", subdiv=0, outline=0.0),
            P(f"Iris{sg}", ellipsoid((hc.x + 0.0805, y + 0.002 * sg, ez - 0.002), (0.0065, 0.0142, 0.021), 10, 6), "eye", subdiv=0, outline=0.0),
            P(f"Pupil{sg}", ellipsoid((hc.x + 0.0852, y + 0.0025 * sg, ez - 0.003), (0.003, 0.006, 0.009), 8, 5), "pupil", subdiv=0, outline=0.0),
            P(f"EyeHi{sg}", ellipsoid((hc.x + 0.0872, y - 0.004 * sg, ez + 0.006), (0.002, 0.0055, 0.0058), 6, 4), "eye_white", subdiv=0,
              outline=0.0),
            P(f"Lash{sg}", tube([V((hc.x + 0.077, y - 0.022 * sg, ez + 0.017)), V((hc.x + 0.084, y, ez + 0.026)),
                                 V((hc.x + 0.076, y + 0.024 * sg, ez + 0.015))], [0.0042, 0.005, 0.0032], segs=6), "line", subdiv=0, outline=0.0),
        ]
        face_head += [
            P(f"Brow{sg}", tube([V((hc.x + 0.08, y - 0.016 * sg, ez + 0.044)), V((hc.x + 0.08, y + 0.017 * sg, ez + 0.047))], [0.0028, 0.0022],
                                segs=6), "line", subdiv=0, outline=0.0),
            P(f"Blush{sg}", ellipsoid((hc.x + 0.072, y * 1.3, ez - 0.03), (0.004, 0.013, 0.006), 8, 4), "blush", subdiv=0, outline=0.0),
        ]
    for o in face_eyes:
        attach(o, rig, "eyes")
    for o in face_head:
        attach(o, rig, "head")
    mouth = P("Mouth", ellipsoid((hc.x + 0.083, 0.0, MOUTH_Z), (0.004, 0.0095, 0.0024), 10, 5), "mouth", subdiv=0, outline=0.0)
    attach(mouth, rig, "mouth")
    nose = P("Nose", ellipsoid((hc.x + 0.088, 0.0, 1.478), (0.006, 0.006, 0.008), 8, 5), "skin", subdiv=0, outline=0.0)
    attach(nose, rig, "head")

    # ---- long pointed ears: broad leaves sweeping back and a little up
    for sg in (L, R):
        base = V((hc.x - 0.014, 0.076 * sg, 1.505))
        pts = bezier([base, base + V((-0.02, 0.032 * sg, 0.005)), base + V((-0.05, 0.064 * sg, 0.013)), base + V((-0.082, 0.09 * sg, 0.022))], 4)
        n = len(pts) - 1
        rad = [(0.011 * (1 - 0.6 * k / n), 0.027 * (1 - (k / n) ** 1.3) + 0.0015) for k in range(n + 1)]
        ear = P(f"Ear{sg}", tube(pts, rad, segs=10, up=V((0.35, 0, 1)), tip=True), "skin", outline=0.008)
        inner = P(f"EarIn{sg}", tube([p + V((0.006, 0.002 * sg, -0.002)) for p in pts[1:-4]], [(0.004, r[1] * 0.5) for r in rad[1:-4]], segs=8,
                                     up=V((0.35, 0, 1))), "skin_ear", subdiv=0, outline=0.0)
        for o in (ear, inner):
            attach(o, rig, "head")

    # ---- hair: base under the cap, center-parted bangs, side locks (simulated), nape
    def hcap_shape(p, d):
        return p
    hv, hf = ellipsoid(hc + V((-0.006, 0, 0.006)), (0.099, 0.09, 0.11), 22, 14, hcap_shape)
    keep = [f for f in hf if not (sum(hv[i].x for i in f) / 4 > hc.x + 0.025 and sum(hv[i].z for i in f) / 4 < hc.z + 0.075)
            and not (sum(hv[i].z for i in f) / 4 < hc.z - 0.07)]
    hcap = P("HairBase", (hv, keep), "hair", thick=0.01)
    attach(hcap, rig, "head")
    for i, y in enumerate((-0.068, -0.044, -0.017, 0.013, 0.04, 0.066)):
        ln = (0.004, 0.01, 0.0, 0.005, 0.012, 0.002)[i]
        out = 1.14 if abs(y) > 0.05 else 1.06
        pts = bezier([V((hc.x + 0.045, y * 0.9, 1.598)), V((hc.x + 0.074, y, 1.606)), V((hc.x + 0.09, y * 1.05, 1.585 - ln * 0.4)),
                      V((hc.x + 0.091, y * out, 1.566 - ln))], 4)
        n = len(pts) - 1
        rad = [(0.019 - 0.014 * k / n, 0.0075 - 0.0042 * k / n) for k in range(n + 1)]
        o = P(f"Bang{i}", tube(pts, rad, segs=8, up=V((1, 0, 0))), "hair", outline=0.006)
        attach(o, rig, "head")
    side_parts = []
    for sg, nm in ((L, "hair_l"), (R, "hair_r")):
        cp = [V(p) for p in CHAINS[nm][0]]
        pts = bezier([cp[0] + V((-0.012, -0.004 * sg, 0.03))] + cp, 4)
        n = len(pts) - 1
        rad = [(0.021 - 0.014 * (k / n) ** 1.2, 0.009 - 0.004 * k / n) for k in range(n + 1)]
        o = P(f"SideLock{sg}", tube(pts, rad, segs=8, up=V((0, sg, 0))), "hair", outline=0.006)
        side_parts.append((o, nm))
    for k, (y, ln) in enumerate(((-0.05, 0.05), (-0.017, 0.064), (0.017, 0.06), (0.05, 0.048))):
        pts = bezier([V((hc.x - 0.07, y, 1.52)), V((hc.x - 0.092, y * 1.05, 1.47)), V((hc.x - 0.088, y * 1.1, 1.465 - ln * 0.5))], 3)
        n = len(pts) - 1
        o = P(f"Nape{k}", tube(pts, [(0.024 - 0.018 * j / n, 0.011 - 0.006 * j / n) for j in range(n + 1)], segs=8, up=V((-1, 0, 0))),
              "hair", outline=0.006)
        attach(o, rig, "head")

    # ---- the long cap: one lofted cone from the hairline to the tip, skinned to the cap chain
    cap_path = [hc + V(p) for p in ((-0.024, 0, 0.046), (-0.05, 0, 0.094))] + [V(p) for p in CHAINS["cap"][0]]
    cap_r = [(0.106, 0.097), (0.094, 0.09), (0.07, 0.07), (0.054, 0.054), (0.04, 0.04), (0.029, 0.029), (0.018, 0.018), (0.006, 0.006)]
    pts = bezier(cap_path, 3)
    rr = []
    for k in range(len(pts)):
        t = k / 3
        i = min(int(t), len(cap_r) - 2)
        f = t - i
        rr.append(tuple(a + (b - a) * f for a, b in zip(cap_r[i], cap_r[i + 1])))
    cap = P("Cap", tube(pts, rr, segs=20, up=V((0, 1, 0)), caps=False, tip=True), "cap", lining="tunic_dark", thick=0.008)
    XFORM = None
    cap_bones = ["head"] + chain_bones("cap")
    chain0 = head_xf(CHAINS["cap"][0][0])

    def cap_bias(b, p):
        if b == "head":
            return 60.0 if (p - chain0).dot(V((-1, 0, 0.3))) < 0.0 else 0.2
        return 1.0
    skin(cap, rig, cap_bones, sharp=3, bias=cap_bias)
    for o, nm in side_parts:
        skin(o, rig, ["head"] + chain_bones(nm), sharp=5,
             bias=lambda b, p, nm=nm: (8.0 if p.z > head_xf((0, 0, 1.56)).z else 0.1) if b == "head" else 1.0)

    # ---- arms: short green sleeves over cream undershirt, brown gauntlets and gloves
    for sg in (L, R):
        s = "L" if sg == L else "R"
        sh, el = bone_world(rig, f"upper_arm.{s}")
        _, wr = bone_world(rig, f"forearm.{s}")
        under = P(f"UpperArm{s}", tube([sh + V((0, 0, 0.02)), sh.lerp(el, 0.5), el], [0.046, 0.042, 0.039], segs=12), "cream")
        sleeve = P(f"Sleeve{s}", tube([sh + V((0, 0, 0.035)), sh.lerp(el, 0.3), sh.lerp(el, 0.58)], [0.058, 0.057, 0.058], segs=14,
                                      caps=False), "tunic", lining="tunic_dark", thick=0.008)
        hem_c = sh.lerp(el, 0.58)
        d = (el - sh).normalized()
        a1 = d.cross(V((1, 0, 0))).normalized()
        a2 = d.cross(a1).normalized()
        shem = P(f"SleeveHem{s}", tube(ring_pts(hem_c, 0.06, a1, a2, 16), 0.0075, segs=6, caps=False), "tunic_dark", subdiv=0, outline=0.004)
        for o in (under, sleeve, shem):
            attach(o, rig, f"upper_arm.{s}")
        pad = P(f"Shoulder{s}", ellipsoid((-0.004, 0.157 * sg, 1.302), (0.064, 0.062, 0.052), 14, 8,
                                          lambda p, d: p if d.z > -0.3 else V((p.x, p.y, 1.302 - 0.052 * 0.3))), "tunic")
        attach(pad, rig, f"shoulder.{s}")
        elbow = P(f"Elbow{s}", ellipsoid(el, (0.04, 0.04, 0.04), 12, 8), "cream")
        fore = P(f"Forearm{s}", tube([el, el.lerp(wr, 0.5)], [0.039, 0.037], segs=12), "cream")
        gaunt = P(f"Gauntlet{s}", tube([el.lerp(wr, 0.32), el.lerp(wr, 0.7), wr + V((0, 0, 0.012))], [0.047, 0.043, 0.04], segs=14), "glove")
        cuff = P(f"GauntletCuff{s}", tube([el.lerp(wr, 0.26), el.lerp(wr, 0.4)], [0.056, 0.05], segs=14, caps=False), "leather",
                 thick=0.007, outline=0.006)
        for o in (elbow, fore, gaunt, cuff):
            attach(o, rig, f"forearm.{s}")
        h0, h1 = bone_world(rig, f"hand.{s}")
        fist = P(f"Hand{s}", ellipsoid(h0.lerp(h1, 0.45), (0.038, 0.03, 0.047), 12, 8), "glove", outline=0.007)
        thumb = P(f"Thumb{s}", tube([h0 + V((0.024, -0.012 * sg, -0.014)), h0 + V((0.043, -0.005 * sg, -0.048))], [0.0135, 0.0105], segs=8),
                  "glove", outline=0.005)
        for o in (fist, thumb):
            attach(o, rig, f"hand.{s}")

    # ---- legs: cream leggings, knee-high brown boots with a folded cuff
    for sg in (L, R):
        s = "L" if sg == L else "R"
        hp, kn = bone_world(rig, f"thigh.{s}")
        _, an = bone_world(rig, f"shin.{s}")
        th = P(f"Thigh{s}", tube([hp + V((0, 0, 0.03)), hp.lerp(kn, 0.5), kn], [0.066, 0.058, 0.048], segs=14), "cream")
        attach(th, rig, f"thigh.{s}")
        knee = P(f"Knee{s}", ellipsoid(kn, (0.05, 0.048, 0.05), 12, 8), "cream")
        boot = P(f"Boot{s}", tube([kn + V((0.004, 0, -0.03)), kn.lerp(an, 0.45), an], [(0.054, 0.052), 0.045, 0.04], segs=14), "boot")
        bcuff = P(f"BootCuff{s}", tube([kn + V((0.004, 0, -0.058)), kn + V((0.004, 0, -0.008))], [0.057, 0.064], segs=14, caps=False),
                  "leather", thick=0.008, outline=0.006)
        for o in (knee, boot, bcuff):
            attach(o, rig, f"shin.{s}")
        foot = P(f"Foot{s}", tube([an + V((-0.035, 0, -0.028)), an + V((0.03, 0, -0.043)), an + V((0.135, 0, -0.06))],
                                  [(0.041, 0.048), (0.043, 0.034), (0.028, 0.017)], segs=12), "boot")
        sole = P(f"Sole{s}", tube([an + V((-0.058, 0, -0.066)), an + V((0.148, 0, -0.066))], [(0.04, 0.012), (0.026, 0.01)], segs=10,
                                  up=V((0, 0, 1))), "leather_dark", subdiv=0, outline=0.004)
        for o in (foot, sole):
            attach(o, rig, f"foot.{s}")

    return parts


# ---------------------------------------------------------------------------- props ---

SWORD_LEN = 0.82        # grip point to the tip of the blade
BLADE_W = 0.026         # half width of the blade


def build_sword(g, fwd, wid, prefix):
    """Master Sword with its grip at g, blade along `fwd`, edges along `wid`.
    Winged blue-violet crossguard with a yellow gem, violet grip, long silver blade."""
    fwd, wid = fwd.normalized(), wid.normalized()
    flat = fwd.cross(wid).normalized()
    objs = []

    def S(*a, **k):
        o = make_obj(*a, **k)
        objs.append(o)
        return o
    S(prefix + "Grip", tube([g - fwd * 0.075, g + fwd * 0.055], [0.0165, 0.0155], segs=8, up=wid), "grip", outline=0.005)
    for k in range(4):
        c = g - fwd * (0.06 - 0.035 * k)
        S(prefix + f"Wrap{k}", tube([c, c + fwd * 0.008], 0.0185, segs=8, up=wid), "hilt", subdiv=0, outline=0.0)
    S(prefix + "Pommel", ellipsoid(g - fwd * 0.092, (0.024, 0.024, 0.024), 10, 6,
                                   lambda p, d: p), "hilt", outline=0.005)
    pg = g - fwd * 0.092
    S(prefix + "PommelGem", ellipsoid(pg + flat * 0.0, (0.012, 0.012, 0.012), 8, 5), "gem", subdiv=0, outline=0.0)
    gc = g + fwd * 0.07
    # crossguard: central block with the gem, wings sweeping out and toward the tip
    S(prefix + "Guard", tube([gc - fwd * 0.012, gc + fwd * 0.02], [(0.034, 0.016), (0.03, 0.014)], segs=8, up=flat), "hilt", outline=0.005)
    for sg in (1, -1):
        wpts = bezier([gc + wid * 0.02 * sg, gc + wid * 0.06 * sg - fwd * 0.004, gc + wid * 0.098 * sg + fwd * 0.03,
                       gc + wid * 0.112 * sg + fwd * 0.07], 4)
        n = len(wpts) - 1
        S(prefix + f"Wing{sg}", tube(wpts, [(0.018 * (1 - 0.75 * k / n) + 0.003, 0.0105 * (1 - 0.5 * k / n)) for k in range(n + 1)], segs=8,
                                     up=flat, tip=True), "hilt", outline=0.005)
    for sg in (1, -1):
        S(prefix + f"Gem{sg}", ellipsoid(gc + fwd * 0.004 + flat * 0.014 * sg, (0.011, 0.011, 0.011), 8, 5,
                                         lambda p, d: p), "gem", subdiv=0, outline=0.003)
    b0 = gc + fwd * 0.02
    bl = SWORD_LEN - 0.09
    blade_pts = [b0, b0 + fwd * 0.1, b0 + fwd * (bl * 0.6), b0 + fwd * (bl * 0.86), b0 + fwd * (bl * 0.93), g + fwd * SWORD_LEN]
    blade_r = [(BLADE_W, 0.0075), (BLADE_W * 0.98, 0.007), (BLADE_W * 0.9, 0.0065), (BLADE_W * 0.82, 0.006), (BLADE_W * 0.62, 0.005),
               (0.0015, 0.0012)]
    S(prefix + "Blade", tube(blade_pts, [(r[1], r[0]) for r in blade_r], segs=4, up=wid), "blade", subdiv=0, outline=0.0045)
    # faint glint along the ridge on both flats
    for sg in (1, -1):
        rp = [b0 + fwd * 0.03 + flat * 0.0072 * sg, b0 + fwd * 0.6 + flat * 0.0062 * sg]
        S(prefix + f"Glint{sg}", tube(rp, (0.0035, 0.0012), segs=4, up=flat), "glow_edge", subdiv=0, outline=0.0)
    return objs


SHIELD_H, SHIELD_W = 0.56, 0.44


def shield_outline():
    """Heater shield outline (s across, u up), counter-clockwise, centered on the strap point."""
    w = SHIELD_W / 2
    top, side_low, bottom = 0.235, 0.03, -0.325
    out = [(w - 2 * w * k / 6, top + 0.03 * (1 - ((w - 2 * w * k / 6) / w) ** 2)) for k in range(7)]   # arched top, right to left
    out += [(-w, (top + side_low) / 2)]
    out += qbez((-w, side_low), (-w * 0.98, bottom * 0.68), (0.0, bottom), 8)
    out += qbez((0.0, bottom), (w * 0.98, bottom * 0.68), (w, side_low), 8)
    out += [(w, (top + side_low) / 2)]
    return out


def outline_scale(ol, s, u):
    """k such that (s, u) = k * (the outline point in that direction); the outline is star-shaped around 0."""
    r = math.hypot(s, u)
    if r < 1e-9:
        return 0.0
    dx, dy = s / r, u / r
    best = None
    for (ax, ay), (bx, by) in zip(ol, ol[1:] + ol[:1]):
        ex, ey = bx - ax, by - ay
        den = dx * ey - dy * ex
        if abs(den) < 1e-12:
            continue
        t = (ax * ey - ay * ex) / den          # distance along the ray
        v = (ax * dy - ay * dx) / den          # position along the edge
        if t > 0 and -1e-9 <= v <= 1 + 1e-9:
            best = t if best is None else min(best, t)
    return r / best if best else 1.0


def build_shield(c, n, u, prefix):
    """Hylian Shield centered at c, face normal n, up u: blue face, silver rim, red bird crest and a
    silver triangle emblem above it."""
    n, u = n.normalized(), u.normalized()
    s = u.cross(n).normalized()           # screen-right when the face looks at you
    objs = []

    def S(*a, **k):
        o = make_obj(*a, **k)
        objs.append(o)
        return o
    ol = shield_outline()
    bulge = 0.035
    S(prefix + "Face", dome_plate(ol, c, s, u, n, 0.022, bulge, 5), "shield", subdiv=0, outline=0.008)
    rim = [c + s * p[0] + u * p[1] + n * 0.004 for p in ol] + [c + s * ol[0][0] + u * ol[0][1] + n * 0.004]
    S(prefix + "Rim", tube(rim, (0.016, 0.016), segs=6, up=n, caps=False), "metal", subdiv=0, outline=0.004)

    def zf(a, b):
        k = outline_scale(ol, a, b)
        return bulge * max(0.0, 1 - k * k) + 0.004
    bird = [(0.0, 0.07), (0.016, 0.058), (0.02, 0.035), (0.052, 0.062), (0.1, 0.1), (0.15, 0.112), (0.128, 0.07), (0.15, 0.052),
            (0.11, 0.025), (0.128, -0.004), (0.074, -0.012), (0.03, -0.035), (0.024, -0.11), (0.056, -0.17), (0.018, -0.15), (0.0, -0.185)]
    bird = bird + [(-a, b) for a, b in reversed(bird[1:-1])]
    S(prefix + "Bird", prism(bird, c, s, u, n, 0.006, zf), "shield_red", smooth=False, subdiv=0, outline=0.003)
    tri = 0.05
    tc = (0.0, 0.135)
    for k, (dx, dy) in enumerate(((0.0, tri * 0.866), (-tri / 2, 0.0), (tri / 2, 0.0))):
        a = (tc[0] + dx, tc[1] + dy - tri * 0.3)
        poly = [(a[0], a[1] + tri * 0.866), (a[0] - tri / 2, a[1]), (a[0] + tri / 2, a[1])]
        poly = [poly[0], poly[1], poly[2]]
        S(prefix + f"Tri{k}", prism(poly, c, s, u, n, 0.006, zf), "metal", smooth=False, subdiv=0, outline=0.0025)
    # straps on the back
    S(prefix + "Strap", tube([c - n * 0.024 - s * 0.12, c - n * 0.04, c - n * 0.024 + s * 0.12], (0.02, 0.006), segs=6, up=n),
      "leather_dark", subdiv=0, outline=0.003)
    return objs


GLINT_STEPS = 6         # positions of the parry glint sweeping across the shield face (groups glint0 .. glint5)


def build_shield_glint(c, n, u, prefix):
    """The Perfect Parry glint: per sweep position a crisp diagonal light streak (and a thin trailing one) lying
    on the shield's domed face, clipped to its outline. Returns [[objects] per position]."""
    n, u = n.normalized(), u.normalized()
    s = u.cross(n).normalized()
    ol = [(a * 0.96, b * 0.96) for a, b in shield_outline()]
    bulge = 0.035
    dv = V((0.62, 0.78, 0.0)).normalized()          # the streaks run up-left to down-right, the sweep goes up-right
    lv = V((-dv.y, dv.x, 0.0))

    def chord(off):
        """Where the line {p . dv = off} crosses the outline: (p0, p1) in (s, u)."""
        hits = []
        for (ax, ay), (bx, by) in zip(ol, ol[1:] + ol[:1]):
            da, db = ax * dv.x + ay * dv.y - off, bx * dv.x + by * dv.y - off
            if (da <= 0 < db) or (db <= 0 < da):
                t = da / (da - db)
                hits.append(V((ax + (bx - ax) * t, ay + (by - ay) * t, 0.0)))
        if len(hits) < 2:
            return None
        hits.sort(key=lambda p: p.dot(lv))
        return hits[0], hits[-1]

    def lift(p):
        k = outline_scale(ol, p.x, p.y)
        return c + s * p.x + u * p.y + n * (bulge * max(0.0, 1 - k * k) + 0.009)

    def streak(off, w):
        a, b = chord(off - w / 2), chord(off + w / 2)
        if not a or not b:
            return None
        K = 10
        verts = [lift(a[0].lerp(a[1], k / K)) for k in range(K + 1)] + [lift(b[0].lerp(b[1], k / K)) for k in range(K + 1)]
        faces = [(k, k + 1, K + 2 + k, K + 1 + k) for k in range(K)]
        return verts, faces
    proj = [x * dv.x + y * dv.y for x, y in ol]
    lo, hi = min(proj), max(proj)
    out = []
    for i in range(GLINT_STEPS):
        off = lo + (hi - lo) * (0.12 + 0.8 * i / (GLINT_STEPS - 1))
        objs = []
        for j, (o, w) in enumerate(((off, 0.05), (off - 0.045, 0.014))):
            g = streak(o, w)
            if g:
                objs.append(make_obj(f"{prefix}Glint{i}_{j}", g, "glint", smooth=False, subdiv=0, outline=0.0, shadow=False))
        out.append(objs)
    return out


def build_slate(c, n, wdir, prefix):
    """Sheikah Slate: dark rounded tablet, glowing eye glyph on the back (n side), a faint screen on the front."""
    n, wdir = n.normalized(), wdir.normalized()
    u = n.cross(wdir).normalized()
    objs = []

    def S(*a, **k):
        o = make_obj(*a, **k)
        objs.append(o)
        return o
    rr = rounded_rect(0.155, 0.104, 0.022, 3)
    S(prefix + "Body", prism(rr, c + n * 0.009, wdir, u, n, 0.018), "slate", smooth=False, subdiv=0, outline=0.004)
    S(prefix + "Screen", prism(rounded_rect(0.118, 0.074, 0.01, 2), c - n * 0.0096, wdir, u, -n, 0.0012), "glow_screen", smooth=False,
      subdiv=0, outline=0.0)
    # eye glyph: almond outline, iris, tear drop, three lashes
    g = c + n * 0.0098
    alm = []
    for k in range(17):
        t = math.pi * k / 16
        alm.append(g + wdir * (math.cos(t) * 0.038) + u * (math.sin(t) * 0.017 + 0.004))
    for k in range(1, 16):
        t = math.pi + math.pi * k / 16
        alm.append(g + wdir * (math.cos(t) * 0.038) + u * (math.sin(t) * 0.012 + 0.004))
    alm.append(alm[0])
    S(prefix + "Glyph", tube(alm, (0.0035, 0.0012), segs=4, up=n, caps=False), "glow_blue", subdiv=0, outline=0.0)
    S(prefix + "GlyphIris", tube([g + u * 0.004, g + u * 0.004 + n * 0.0015], 0.0085, segs=12, up=u), "glow_blue", subdiv=0, outline=0.0)
    tear = [(0.0, -0.012), (0.006, -0.02), (0.004, -0.03), (0.0, -0.034), (-0.004, -0.03), (-0.006, -0.02)]
    S(prefix + "GlyphTear", prism(tear, g, wdir, u, n, 0.0012), "glow_blue", smooth=False, subdiv=0, outline=0.0)
    for k in (-1, 0, 1):
        a = g + wdir * (0.014 * k) + u * 0.026
        S(prefix + f"GlyphLash{k}", tube([a, a + u * 0.01 + wdir * 0.004 * k], (0.0025, 0.0012), segs=4, up=n), "glow_blue", subdiv=0,
          outline=0.0)
    return objs


SCAB_TOP = V((-0.118, -0.128, 1.405))
SCAB_END = V((-0.165, 0.15, 0.70))


def sword_stowed():
    """(grip, blade direction, edge direction) of the sheathed sword in rest chest space: the hilt
    sticks out of the scabbard's throat over the right shoulder."""
    d = (SCAB_END - SCAB_TOP).normalized()
    return SCAB_TOP - d * 0.095, d, d.cross(V((1, 0, 0))).normalized()


def shield_stowed():
    """(center, up, face normal) of the shield slung on the back (rest chest space), over the scabbard."""
    return V((-0.215, 0.0, 1.1)), V((0.0, 0.0, 1.0)), V((-1.0, 0.0, 0.1)).normalized()


# spring parts (CONTRACT §5.4): rigid gear hanging from a pivot, simulated as short springy chains
# (link_anim.SPRING_SETTINGS). The scabbard swings from its throat at the right shoulder (the
# sheathed sword rides along), the shield slung on the back from its top strap, the pouch from the
# belt, the Slate from its hip clip; the belt's strap end hangs from the buckle (two segments).
_SC, _SU, _ = shield_stowed()
CHAINS.update({
    "scab": ([tuple(SCAB_TOP), tuple(SCAB_END)], "chest"),
    "sling": ([tuple(_SC + _SU * 0.22), tuple(_SC - _SU * 0.3)], "chest"),
    "pouch": ([(-0.076, 0.1, 0.99), (-0.07, 0.099, 0.915)], "hips"),
    "slate": ([(0.005, -0.158, 0.948), (0.005, -0.19, 0.815)], "hips"),
    "strap": ([(0.114, 0.032, 0.956), (0.124, 0.037, 0.89), (0.133, 0.041, 0.828)], "hips"),
})


def build_scabbard():
    objs = []

    def S(*a, **k):
        o = make_obj(*a, **k)
        objs.append(o)
        return o
    d = (SCAB_END - SCAB_TOP).normalized()
    pts = [SCAB_TOP + d * 0.035, SCAB_TOP.lerp(SCAB_END, 0.5), SCAB_END - d * 0.03]
    S("Scabbard", tube(pts, [(0.036, 0.019), (0.034, 0.018), (0.026, 0.015)], segs=10, up=V((1, 0, 0))), "scabbard")
    S("ScabThroat", tube([SCAB_TOP - d * 0.005, SCAB_TOP + d * 0.06], [(0.042, 0.024), (0.04, 0.023)], segs=10, up=V((1, 0, 0))), "gold",
      outline=0.006)
    S("ScabChape", tube([SCAB_END - d * 0.07, SCAB_END + d * 0.005], [(0.03, 0.017), (0.012, 0.01)], segs=10, up=V((1, 0, 0)), tip=True),
      "gold", outline=0.006)
    for t in (0.33, 0.62):
        c = SCAB_TOP.lerp(SCAB_END, t)
        S(f"ScabBand{t}", tube([c - d * 0.012, c + d * 0.012], [(0.038, 0.021)] * 2, segs=10, up=V((1, 0, 0))), "gold", subdiv=0, outline=0.004)
    return objs


def build_bomb(c, prefix, r=0.105):
    objs = []

    def S(*a, **k):
        o = make_obj(*a, **k)
        objs.append(o)
        return o
    S(prefix + "Ball", ellipsoid(c, (r, r, r), 18, 12), "bomb", outline=0.007)
    up = V((0, 0, 1))
    for k, (a1, a2) in enumerate(((V((1, 0, 0)), V((0, 1, 0))), (V((1, 0, 0)), up), (V((0, 1, 0)), up))):
        S(prefix + f"Line{k}", tube(ring_pts(c, r * 1.012, a1, a2, 28), 0.0055, segs=5, caps=False), "glow_blue", subdiv=0, outline=0.0)
    S(prefix + "Cap", tube([c + up * (r * 0.93), c + up * (r * 1.07)], [r * 0.33, r * 0.28], segs=12), "dark_metal", subdiv=0, outline=0.004)
    S(prefix + "Glow", ellipsoid(c + up * (r * 1.075), (r * 0.16, r * 0.16, r * 0.05), 10, 5), "glow_blue", subdiv=0, outline=0.0)
    return objs


def build_boomerang(g, a, n, prefix, size=1.0):
    """Classic wooden boomerang held by the tip of one arm at g: that arm runs along `a` to the elbow,
    the other arm leaves the elbow at about 105 degrees; it lies in the plane normal to `n`. Red gem
    on the elbow."""
    a, n = a.normalized(), n.normalized()
    side = n.cross(a).normalized()
    objs = []

    def S(*args, **k):
        o = make_obj(*args, **k)
        objs.append(o)
        return o
    L1 = 0.2 * size
    e = g + a * L1
    d2 = (a * math.cos(math.radians(75)) + side * math.sin(math.radians(75))).normalized()   # 105 deg between the arms
    for k, (p0, p1) in enumerate(((g, e), (e, e + d2 * L1))):
        mid = p0.lerp(p1, 0.5) + (side if k == 0 else -a) * 0.012 * size
        pts = bezier([p0, mid, p1], 4)
        nn = len(pts) - 1
        S(prefix + f"Arm{k}", tube(pts, [((0.028 + 0.008 * math.sin(math.pi * j / nn)) * size, 0.009 * size) for j in range(nn + 1)], segs=8,
                                   up=n), "wood", outline=0.005)
    S(prefix + "Elbow", ellipsoid(e, (0.034 * size, 0.034 * size, 0.034 * size), 10, 6,
                                  lambda p, d: e + (p - e) - n * (p - e).dot(n) * 0.7), "wood", outline=0.005)
    for sg in (1, -1):
        S(prefix + f"Gem{sg}", ellipsoid(e + n * 0.012 * size * sg, (0.012 * size, 0.012 * size, 0.012 * size), 8, 5), "red_gem", subdiv=0,
          outline=0.003)
    return objs


def build_hookshot(g, fwd, up, prefix):
    """Arm-mounted hookshot strapped over the back of the fist: barrel along fwd (the fist direction)
    with a three-claw head in front and a chain drum on top. Returns (launcher, claw head)."""
    fwd, up = fwd.normalized(), up.normalized()
    side = up.cross(fwd).normalized()
    objs, claw = [], []

    def S(*a, **k):
        o = make_obj(*a, **k)
        objs.append(o)
        return o
    S(prefix + "Barrel", tube([g - fwd * 0.13, g + fwd * 0.1], [0.03, 0.027], segs=12, up=up), "dark_metal", outline=0.005)
    S(prefix + "Drum", tube([g - fwd * 0.07 + up * 0.03 - side * 0.04, g - fwd * 0.07 + up * 0.03 + side * 0.04], 0.042, segs=14, up=up), "metal",
      outline=0.005)
    S(prefix + "DrumHub", tube([g - fwd * 0.07 + up * 0.03 - side * 0.046, g - fwd * 0.07 + up * 0.03 + side * 0.046], 0.016, segs=10, up=up),
      "gold", subdiv=0, outline=0.003)
    for k, t in enumerate((-0.1, 0.02)):
        c = g + fwd * t - up * 0.035
        S(prefix + f"Strap{k}", tube(ring_pts(c, 0.05, up, side, 12), 0.008, segs=5, caps=False), "leather_dark", subdiv=0, outline=0.003)
    head = g + fwd * 0.115
    claw.append(make_obj(prefix + "Hub", ellipsoid(head, (0.026, 0.026, 0.026), 10, 6), "metal", subdiv=0, outline=0.004))
    for k in range(3):
        a = 2 * math.pi * k / 3
        d = up * math.cos(a) + side * math.sin(a)
        cl = [head, head + fwd * 0.03 + d * 0.034, head + fwd * 0.075 + d * 0.03, head + fwd * 0.095 + d * 0.006]
        claw.append(make_obj(prefix + f"Claw{k}", tube(cl, [0.009, 0.008, 0.006, 0.003], segs=6, tip=True), "metal", subdiv=0, outline=0.003))
    return objs, claw


def build_bottle(g, fwd, prefix):
    """Glass bottle held around its body; the neck points along fwd. Returns (bottle, cork)."""
    fwd = fwd.normalized()
    prof = [(-0.07, 0.006), (-0.068, 0.036), (-0.04, 0.045), (0.02, 0.045), (0.05, 0.032), (0.068, 0.017), (0.1, 0.016)]
    pts = [g + fwd * x for x, _ in prof]
    glass = [make_obj(prefix + "Glass", tube(pts, [r for _, r in prof], segs=14, up=V((0, 0, 1))), "glass", outline=0.004)]
    glass.append(make_obj(prefix + "Shine", tube([g + fwd * -0.03 + V((0, 0, 1)).cross(fwd).normalized() * 0.043, g + fwd * 0.03
                                                  + V((0, 0, 1)).cross(fwd).normalized() * 0.043], 0.006, segs=6), "eye_white", subdiv=0,
                          outline=0.0))
    cork = [make_obj(prefix + "Cork", tube([g + fwd * 0.095, g + fwd * 0.128], [0.0145, 0.017], segs=10), "cork", subdiv=0, outline=0.004)]
    return glass, cork

def build_ocarina(c, fwd, up, prefix):
    """Blue ocarina: a rounded sweet-potato body, mouthpiece along fwd, a silver triangle on top."""
    fwd, up = fwd.normalized(), up.normalized()
    side = up.cross(fwd).normalized()
    objs = []

    def S(*a, **k):
        o = make_obj(*a, **k)
        objs.append(o)
        return o
    M3 = Matrix((fwd, side, up)).transposed()
    v, f = ellipsoid(V((0, 0, 0)), (0.062, 0.044, 0.032), 14, 8)
    v = [c + M3 @ p for p in v]
    S(prefix + "Body", (v, f), "ocarina", outline=0.005)
    S(prefix + "Mouth", tube([c + fwd * 0.045, c + fwd * 0.088], [(0.013, 0.01), (0.011, 0.008)], segs=8, up=up), "metal", subdiv=0,
      outline=0.004)
    S(prefix + "Mark", prism([(0.014, 0.0), (-0.009, 0.012), (-0.009, -0.012)], c + up * 0.031, fwd, side, up, 0.003), "metal", smooth=False,
      subdiv=0, outline=0.0)
    return objs


BOW_HALF = 0.6          # grip to tip of each limb, along the bow


def build_bow(g, fwd, up, prefix):
    """Bow of Light held at g: limbs along +-up, the tips bent back toward the archer (-fwd), golden
    glow with fins on its back. Returns (objs, top tip, bottom tip)."""
    fwd, up = fwd.normalized(), up.normalized()
    side = up.cross(fwd).normalized()
    objs = []

    def S(*a, **k):
        o = make_obj(*a, **k)
        objs.append(o)
        return o
    tips = []
    for sg in (1, -1):
        lp = bezier([g, g + up * 0.2 * sg - fwd * 0.02, g + up * 0.42 * sg - fwd * 0.075, g + up * BOW_HALF * sg - fwd * 0.17,
                     g + up * (BOW_HALF + 0.05) * sg - fwd * 0.16], 4)
        n = len(lp) - 1
        S(prefix + f"Limb{sg}", tube(lp, [(0.024 * (1 - 0.55 * k / n), 0.032 * (1 - 0.55 * k / n)) for k in range(n + 1)], segs=8, up=fwd,
                                    tip=True), "glow_gold", subdiv=0, outline=0.0)
        tips.append(g + up * BOW_HALF * sg - fwd * 0.17)
        S(prefix + f"Fin{sg}", tube([g + up * 0.08 * sg + fwd * 0.01, g + up * 0.2 * sg + fwd * 0.11, g + up * 0.32 * sg + fwd * 0.03],
                                    [0.018, 0.014, 0.005], segs=6, up=side, tip=True), "glow_gold_hot", subdiv=0, outline=0.0)
    S(prefix + "Grip", tube([g - up * 0.07, g + up * 0.07], 0.026, segs=10), "glow_gold_hot", subdiv=0, outline=0.0)
    return objs, tips[0], tips[1]


def scale_about(objs, center, k):
    """Scale freshly built objects (identity transforms) about a point."""
    m = Matrix.Translation(center) @ Matrix.Scale(k, 4) @ Matrix.Translation(-center)
    for o in objs:
        o.matrix_world = m @ o.matrix_world


def build_props(rig):
    """Every held/worn prop, rigid on its socket. Returns {group name: [objects]} (visibility groups).
    Fist frame at rest (both hands hang at the sides): the aim A (item/sword socket Y) is +X, the fist
    direction F (wrist to knuckles, socket Z) is -Z; the back of the right hand faces -Y."""
    out = {}
    gL, gR = grip_point("L"), grip_point("R")
    X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
    # Master Sword in the left fist: blade along the aim, edges along the fist direction
    out["sword"] = build_sword(gL, X, -Z, "Sword")
    for o in out["sword"]:
        attach(o, rig, "sword")
    # Hylian Shield on the right forearm (rest: hanging at his side, face out)
    c = V(SOCKETS["shield"][0])
    out["shield"] = build_shield(c, -Y, Z, "Shield")
    for o in out["shield"]:
        attach(o, rig, "shield")
    for i, objs in enumerate(build_shield_glint(c, -Y, Z, "Shield")):
        out[f"glint{i}"] = objs
        for o in objs:
            attach(o, rig, "shield")
    # gadgets in the right fist, drawn GADGET_SCALE times bigger around the grip
    out["slate"] = build_slate(gR + X * 0.045, -Z, X, "SlateHand")            # glyph faces where the knuckles point
    out["bomb"] = build_bomb(gR - Z * 0.1, "BombHand", r=0.125)                # cupped in the fingers
    out["boomerang"] = build_boomerang(gR - X * 0.03, X, Z, "BoomerangHand")  # held by one tip, elbow along the aim
    out["hookshot"], out["hookclaw"] = build_hookshot(gR + Z * 0.035 - Y * 0.05, -Z, -Y, "Hookshot")   # over the back of the fist
    out["bottle"], out["cork"] = build_bottle(gR, X, "Bottle")
    out["ocarina"] = build_ocarina(gR + X * 0.045 - Y * 0.02, X, -Z, "Ocarina")
    for k in ("slate", "bomb", "boomerang", "hookshot", "hookclaw", "bottle", "cork", "ocarina"):
        scale_about(out[k], gR, GADGET_SCALE)
    # functional points of the gadgets (sockets.json `item_tip`), rest space: Slate / bomb / boomerang /
    # ocarina centre, hookshot claw head, bottle mouth (the cork)
    for k, grp in (("slate", "slate"), ("bomb", "bomb"), ("boomerang", "boomerang"), ("hookshot", "hookclaw"), ("bottle", "cork"),
                   ("ocarina", "ocarina")):
        PROP_POINTS[k] = _bbox_center(out[grp])
    bow, top, bot = build_bow(gR, -Z, X, "Bow")                                # grip along the aim, back of the bow toward the knuckles
    out["bow"] = bow
    for k in ("slate", "bomb", "boomerang", "hookshot", "hookclaw", "bottle", "cork", "ocarina", "bow"):
        for o in out[k]:
            attach(o, rig, "item.R")
    # bow string: tips on the bow (right hand), middle on the "nock" socket (the drawing left hand, or
    # the relaxed string line when the arrow is loosed)
    sv = [top, gL, bot]
    verts, faces = tube(sv, 0.0045, segs=5, caps=False)
    string = make_obj("BowString", (verts, faces), "glow_gold_hot", subdiv=0, outline=0.0)

    def sw(p):
        i = min(range(3), key=lambda j: (sv[j] - p).length)
        return {"nock": 1.0} if i == 1 else {"item.R": 1.0}
    skin_fixed(string, rig, sw)
    out["bow"].append(string)
    # arrow of light, nocked: along the arrow socket (left fist toward the bow hand)
    adir = (gR - gL).normalized()
    arrow = [make_obj("ArrowShaft", tube([gL - adir * 0.03, gL + adir * 0.74], 0.0075, segs=6), "glow_gold_hot", subdiv=0, outline=0.0)]
    tipc = gL + adir * 0.74
    arrow.append(make_obj("ArrowHead", tube([tipc, tipc + adir * 0.07], [0.024, 0.003], segs=6, tip=True), "glow_gold_hot", subdiv=0,
                          outline=0.0))
    PROP_POINTS["arrow_tip"] = tipc + adir * 0.07
    for o in arrow:
        attach(o, rig, "arrow")
    out["arrow"] = arrow
    return out

# visibility groups shown by default (everything else in build_props is hidden until a clip shows it)
DEFAULT_SHOWN = ("sword", "shield", "slate_hip")

# ------------------------------------------------------------------------- sockets ---
# Points exported to ../sockets.json (CONTRACT §7), as (bone, rest-space point): the bake moves them
# with the bone like the attached meshes (link_anim.bone_point).
SWORD_BASE = 0.09       # grip point to the base of the blade, just above the crossguard (see build_sword)
PROP_POINTS = {}        # gadget group -> functional point, arrow_tip (rest space, filled by build_props)
ITEM_TIP_ORDER = ("hookshot", "slate", "bomb", "boomerang", "bottle", "ocarina")     # first shown one is `item_tip`


def _bbox_center(objs):
    pts = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    return V(tuple((min(p[i] for p in pts) + max(p[i] for p in pts)) / 2 for i in range(3)))


def socket_points():
    gL, gR = grip_point("L"), grip_point("R")
    c = _shield_rest_center()
    return {
        "sword_tip": ("sword", gL + V((SWORD_LEN, 0, 0))),
        "sword_base": ("sword", gL + V((SWORD_BASE, 0, 0))),
        "hand_sword": ("hand.L", gL),
        "hand_item": ("hand.R", gR),
        "shield": ("shield", c + V((0.0, -0.035, -0.03))),     # face centre: the dome's apex, a little below the strap point
        "arrow_tip": ("arrow", PROP_POINTS["arrow_tip"]),
        "head": ("head", head_xf(HC)),
        "chest": ("chest", V((0.1, 0.0, 1.21))),               # sternum, on the tunic's front
    }


def build_all():
    global COLLECTION
    COLLECTION = bpy.data.collections.new("Link")
    bpy.context.scene.collection.children.link(COLLECTION)
    rig = build_rig()
    parts = build_model(rig)
    props = build_props(rig)
    props["slate_hip"] = [o for o in COLLECTION.objects if o.name.startswith("SlateHip")]
    props["body"] = [o for o in parts]
    return rig, parts, props
