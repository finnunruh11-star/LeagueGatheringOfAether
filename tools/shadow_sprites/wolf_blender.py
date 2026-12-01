"""Renders the ghost wolf of XxTheRealShadowSniperKing2(FirstWasTaken)xX's E (The Lone Wolf) as side-view frame strips.

  blender -b --factory-startup --python tools/shadow_sprites/wolf_blender.py -- <out dir>
Writes <out dir>/wolf_howl/fNN.png (sits and howls at the blood moon) and <out dir>/wolf_run/fNN.png (a gallop loop).
tools/shadow_sprites/pack.py packs them into characters/shadowsniper/fx/wolf_howl.webp and wolf_run.webp (one row,
facing right; the game mirrors them). The wolf is a ghost: near-black, see-through, a crimson rim and burning red eyes.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SPRITE_LIB = True
_src = open(os.path.join(HERE, "..", "ava_sprites", "ava_blender.py"), encoding="utf-8").read()
exec(compile(_src, "ava_blender.py", "exec"))

import bpy  # noqa: E402

OUT = argv[0] if argv else os.path.join(os.environ.get("TEMP", "/tmp"), "shadow_render")
J.clear()
FX.clear()
ORTHO["wolf"] = 2.7
HOWL_N = 14
RUN_N = 10


def ghost_mat():
    m = bpy.data.materials.new("ghost")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    body = nt.nodes.new("ShaderNodeBsdfPrincipled")
    body.inputs["Base Color"].default_value = (0.008, 0.006, 0.01, 1)
    body.inputs["Roughness"].default_value = 0.45
    if "Coat Weight" in body.inputs:
        body.inputs["Coat Weight"].default_value = 0.4
    rim = nt.nodes.new("ShaderNodeEmission")
    rim.inputs["Color"].default_value = (1.0, 0.05, 0.1, 1)
    rim.inputs["Strength"].default_value = 3.5
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.22
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.55
    ramp.color_ramp.elements[1].position = 0.95
    nt.links.new(lw.outputs["Facing"], ramp.inputs["Fac"])
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(ramp.outputs["Color"], mix.inputs["Fac"])
    nt.links.new(body.outputs["BSDF"], mix.inputs[1])
    nt.links.new(rim.outputs["Emission"], mix.inputs[2])
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix2 = nt.nodes.new("ShaderNodeMixShader")
    mix2.inputs["Fac"].default_value = 1.0         # opaque here; the game draws it see-through
    nt.links.new(tr.outputs["BSDF"], mix2.inputs[1])
    nt.links.new(mix.outputs["Shader"], mix2.inputs[2])
    nt.links.new(mix2.outputs["Shader"], out.inputs["Surface"])
    return m


MB = []      # (anchor empty, metaball element, kind)


def blob(name, anchor, kind, size, offset=(0, 0, 0), rot=(0, 0, 0), stiff=2.0):
    """A metaball element that follows an anchor empty (all elements melt into one smooth body)."""
    e = empty(name, offset, anchor, rot=rot)
    el = FX["mb"].data.elements.new(type=kind)
    el.stiffness = stiff
    if kind == "ELLIPSOID":
        m = max(size)
        el.radius = m * 1.25
        el.size_x, el.size_y, el.size_z = size[0] / m, size[1] / m, size[2] / m
    else:
        el.radius = size[1] * 1.25
        el.size_x = size[0]
    MB.append((e, el))
    return e


def update_blobs():
    bpy.context.view_layer.update()
    inv = FX["mb"].matrix_world.inverted()
    for e, el in MB:
        mw = e.matrix_world
        el.co = inv @ mw.translation
        el.rotation = mw.to_quaternion()


def build_wolf():
    g = ghost_mat()
    eye = mat("w_eye", (1, 0.05, 0.08), 0, 0.3, emit=(1.0, 0.04, 0.08), strength=18.0)
    mouth = mat("w_mouth", (0.3, 0.0, 0.02), 0, 0.4, emit=(0.6, 0.0, 0.04), strength=1.5)
    fang = mat("w_fang", (0.8, 0.75, 0.7), 0, 0.3)
    mbd = bpy.data.metaballs.new("wolfmb")
    mbd.resolution = 0.04
    mbd.render_resolution = 0.018
    mbd.threshold = 0.6
    mbo = FX["mb"] = bpy.data.objects.new("wolfmb", mbd)
    bpy.context.scene.collection.objects.link(mbo)
    mbo.data.materials.append(g)
    root = J["root"] = empty("root")
    body = J["body"] = empty("body", (0, 0, 0.62), root)
    blob("b_torso", body, "ELLIPSOID", (0.34, 0.2, 0.21), (-0.02, 0, 0.0))
    blob("b_ribs", body, "ELLIPSOID", (0.25, 0.23, 0.28), (0.27, 0, 0.03))
    blob("b_haunch", body, "ELLIPSOID", (0.23, 0.2, 0.23), (-0.32, 0, 0.0))
    # Spiky fur along the back and the belly: far too edgy.
    for i in range(12):
        x = 0.45 - 0.085 * i
        part("cone", "spine%d" % i, (0.09, 0.07, 0.26 - 0.01 * i), (x, 0, 0.16 - 0.01 * i), body, g, rot=(0, -42, 0), r2=0.0, verts=6)
        for sy in (-1, 1):
            part("cone", "side%d_%d" % (i, sy), (0.07, 0.05, 0.12), (x, 0.15 * sy, 0.1), body, g, rot=(55 * sy, -50, 0), r2=0.0, verts=6)
    for i in range(5):
        part("cone", "belly%d" % i, (0.07, 0.05, 0.14), (0.25 - 0.13 * i, 0, -0.18), body, g, rot=(0, -150, 0), r2=0.0, verts=6)
    neck = J["neck"] = empty("neck", (0.42, 0, 0.14), body)
    blob("b_neck", neck, "CAPSULE", (0.14, 0.13, 0.13), (0.08, 0, 0.12), rot=(0, -55, 0))
    for i in range(9):
        a = -80 + 20 * i
        part("cone", "ruff%d" % i, (0.1, 0.07, 0.34), (0.02, 0.16 * math.sin(math.radians(a)), 0.08 + 0.14 * math.cos(math.radians(a))),
             neck, g, rot=(a, -105, 0), r2=0.0, verts=6)
    head = J["head"] = empty("head", (0.2, 0, 0.3), neck)
    blob("b_skull", head, "ELLIPSOID", (0.15, 0.13, 0.12), (0, 0, 0))
    blob("b_snout", head, "CAPSULE", (0.12, 0.07, 0.07), (0.2, 0, -0.04), stiff=2.5)
    jaw = J["jaw"] = empty("jaw", (0.06, 0, -0.08), head)
    blob("b_jaw", jaw, "CAPSULE", (0.1, 0.05, 0.05), (0.16, 0, -0.02), stiff=2.5)
    part("cube", "mouthin", (0.24, 0.08, 0.035), (0.18, 0, 0.02), jaw, mouth)
    for s in (-1, 1):
        part("cone", "fang%d" % s, (0.025, 0.025, 0.08), (0.36, 0.04 * s, -0.09), head, fang, rot=(180, 0, 0), r2=0.0, verts=6)
        part("cone", "ear%d" % s, (0.11, 0.06, 0.26), (-0.05, 0.08 * s, 0.19), head, g, rot=(-12 * s, -22, 0), r2=0.0, verts=6)
        part("sphere", "eye%d" % s, (0.065, 0.03, 0.035), (0.11, 0.1 * s, 0.05), head, eye, rot=(0, 0, 20 * s), verts=10)
        part("cone", "brow%d" % s, (0.06, 0.04, 0.12), (0.07, 0.1 * s, 0.1), head, g, rot=(0, 70, 0), r2=0.0, verts=6)
    for nm, x, y in (("FL", 0.32, 0.11), ("FR", 0.32, -0.11), ("BL", -0.36, 0.11), ("BR", -0.36, -0.11)):
        th = J["leg_" + nm] = empty("leg_" + nm, (x, y, -0.06), body)
        blob("b_thigh" + nm, th, "CAPSULE", (0.13, 0.105, 0.105), (0, 0, -0.14), rot=(0, 90, 0))
        kn = J["knee_" + nm] = empty("knee_" + nm, (0, 0, -0.3), th)
        blob("b_shin" + nm, kn, "CAPSULE", (0.12, 0.065, 0.065), (0, 0, -0.13), rot=(0, 90, 0), stiff=2.5)
        pw = J["paw_" + nm] = empty("paw_" + nm, (0, 0, -0.27), kn)
        blob("b_paw" + nm, pw, "ELLIPSOID", (0.08, 0.055, 0.04), (0.035, 0, -0.02), stiff=2.5)
        for c in range(3):
            part("cone", "claw%s%d" % (nm, c), (0.02, 0.02, 0.06), (0.1, (c - 1) * 0.03, -0.04), pw, fang, rot=(0, 110, 0), r2=0.0, verts=5)
    tail = J["tail0"] = empty("tail0", (-0.52, 0, 0.08), body)
    prev = tail
    for i in range(4):
        blob("b_tail%d" % i, prev, "CAPSULE", (0.1, 0.07 - 0.012 * i, 0.07), (0, 0, -0.1), rot=(0, 90, 0))
        for k in range(3):
            part("cone", "tfur%d_%d" % (i, k), (0.06, 0.04, 0.16 - 0.02 * i), (0, 0.04 * (k - 1), -0.06 - 0.05 * k), prev, g,
                 rot=(25 * (k - 1), 200, 0), r2=0.0, verts=6)
        if i < 3:
            j = J["tail%d" % (i + 1)] = empty("tail%d" % (i + 1), (0, 0, -0.2), prev)
            prev = j


WB = {"body": (0, 0, 0), "body_z": 0.62, "neck": (0, 0, 0), "head": (0, 0, 0), "jaw": (0, 0, 0),
      "tail0": (0, 110, 0), "tail1": (0, 15, 0), "tail2": (0, 10, 0), "tail3": (0, 10, 0)}
for _l in ("FL", "FR", "BL", "BR"):
    WB.update({"leg_" + _l: (0, 0, 0), "knee_" + _l: (0, 0, 0), "paw_" + _l: (0, 0, 0)})


def wpose(**kw):
    p = dict(WB)
    p.update(kw)
    return p


def apply_w(p):
    J["root"].rotation_euler = (0, 0, 0)
    J["body"].location = (0, 0, p["body_z"])
    for k, v in p.items():
        if k in J and isinstance(v, tuple):
            J[k].rotation_euler = tuple(R(a) for a in v)


def howl(t):
    # Sits back on its haunches, then raises its head to the moon and howls.
    sit = min(t / 0.35, 1.0)
    sit = sit * sit * (3 - 2 * sit)
    up = max(0.0, min((t - 0.3) / 0.45, 1.0))
    up = up * up * (3 - 2 * up)
    p = wpose(body=(0, -32 * sit, 0), body_z=0.62 - 0.12 * sit,
              leg_FL=(0, 32 * sit, 0), leg_FR=(0, 30 * sit, 0), knee_FL=(0, -4, 0), knee_FR=(0, -4, 0),
              leg_BL=(0, -50 * sit, 0), leg_BR=(0, -48 * sit, 0), knee_BL=(0, 120 * sit, 0), knee_BR=(0, 118 * sit, 0),
              paw_BL=(0, -70 * sit, 0), paw_BR=(0, -70 * sit, 0),
              neck=(0, -10 - 30 * up, 0), head=(0, -10 - 45 * up, 0), jaw=(0, 30 * up, 0),
              tail0=(0, 150, 0), tail1=(0, 20, 0), tail2=(0, 15 * math.sin(t * 9), 0))
    return p


def run(t):
    ph = t * TAU
    s, c = math.sin(ph), math.cos(ph)
    return wpose(body=(0, 5 * s, 0), body_z=0.62 + 0.06 * abs(c),
                 leg_FL=(0, -50 * s, 0), leg_FR=(0, -50 * math.sin(ph + 0.6), 0),
                 knee_FL=(0, 40 * max(0, c), 0), knee_FR=(0, 40 * max(0, math.cos(ph + 0.6)), 0),
                 leg_BL=(0, 55 * s, 0), leg_BR=(0, 55 * math.sin(ph + 0.6), 0),
                 knee_BL=(0, -60 * max(0, -c), 0), knee_BR=(0, -60 * max(0, -math.cos(ph + 0.6)), 0),
                 neck=(0, 15, 0), head=(0, 15 - 5 * s, 0), jaw=(0, 10, 0),
                 tail0=(0, 115 + 5 * s, 0), tail1=(0, 8, 0), tail2=(0, 6 * c, 0))


def wmain():
    s = reset_scene("wolf")
    s.camera.data.ortho_scale = ORTHO["wolf"]
    s.camera.location = (s.camera.location[0], s.camera.location[1], s.camera.location[2] + 0.7)
    s.render.resolution_x = s.render.resolution_y = 320
    build_wolf()
    for name, n, fn, loop in (("wolf_howl", HOWL_N, howl, False), ("wolf_run", RUN_N, run, True)):
        d = os.path.join(OUT, name)
        os.makedirs(d, exist_ok=True)
        for f in range(n):
            t = f / n if loop else f / (n - 1)
            apply_w(fn(t))
            update_blobs()
            render_to(os.path.join(d, "f%02d.png" % f))
        print("RENDERED", name, n)


wmain()
