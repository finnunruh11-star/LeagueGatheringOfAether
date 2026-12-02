"""Link's ability icons and portrait, rendered from the real model and props.

    blender -b --factory-startup -P link_icons.py -- render <out_dir>
            renders <out_dir>/<icon>.png (256 px, transparent) and <out_dir>/portrait_raw.png
    python link_icons.py pack <out_dir> <character_dir>
            composites them over dark rounded squares -> <character_dir>/icons/*.png (128 px) and portrait.png

Icons (CONTRACT.md section 7): passive, q1, q2, q3, w, w_bash, e_bomb, e_detonate, e_boomerang, e_hookshot,
e_cryonis, e_stasis, e_fairy, r. One big subject per icon, bright on dark, readable at 48 px.
"""
import json
import math
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

RAW = 256
SIZE = 128
# icon: (background tint (r, g, b), glow tint)
STYLE = {
    "passive": ((40, 120, 140), (120, 230, 255)),
    "q1": ((40, 96, 130), (150, 230, 255)),
    "q2": ((44, 90, 126), (190, 236, 255)),
    "q3": ((60, 100, 70), (255, 220, 120)),
    "w": ((44, 70, 130), (140, 180, 255)),
    "w_bash": ((50, 66, 120), (170, 200, 255)),
    "e_bomb": ((30, 70, 110), (90, 200, 255)),
    "e_detonate": ((40, 70, 120), (140, 220, 255)),
    "e_boomerang": ((90, 66, 40), (255, 200, 130)),
    "e_hookshot": ((70, 74, 90), (200, 210, 235)),
    "e_cryonis": ((40, 96, 130), (180, 240, 255)),
    "e_stasis": ((100, 80, 30), (255, 210, 90)),
    "e_fairy": ((110, 50, 100), (255, 160, 230)),
    "r": ((110, 86, 30), (255, 226, 140)),
}


# =============================================================================== Blender side ===

def _imports():
    global bpy, V, Matrix, model, LR, A, C, P
    import bpy  # noqa: F401
    from mathutils import Matrix, Vector as V  # noqa: F401
    import link_anim as A  # noqa: F401
    import link_clips as C  # noqa: F401
    import link_model as model  # noqa: F401
    import link_props as P  # noqa: F401
    import link_render as LR  # noqa: F401
    P._blender_imports()


def look(cam, target, direction, dist=10.0, roll=0.0):
    """Point the camera at `target` from `direction` (camera position = target + direction * dist)."""
    d = V(direction).normalized()
    cam.location = V(target) + d * dist
    q = (-d).to_track_quat("-Z", "Y")
    cam.rotation_euler = (q.to_matrix().to_4x4() @ Matrix.Rotation(math.radians(roll), 4, "Z")).to_euler()


def scene(px=RAW):
    sc = LR.reset_scene()
    cam = LR.setup_camera(sc)
    bpy.data.objects["ShadowSun"].hide_render = True
    sc.render.resolution_x = sc.render.resolution_y = px
    sc.eevee.taa_render_samples = 32
    rim = bpy.data.lights.new("Rim", "SUN")
    rim.energy = 2.2
    rim.use_shadow = False
    ro = bpy.data.objects.new("Rim", rim)
    sc.collection.objects.link(ro)
    ro.rotation_euler = (math.radians(-55), 0, math.radians(160))
    model.COLLECTION = bpy.data.collections.new("Icon")
    sc.collection.children.link(model.COLLECTION)
    return sc, cam


def arc_strip(c, a0, a1, r0, r1, axis_u, axis_v, n=32, taper=True, z=None):
    """A flat band around c from angle a0 to a1 (radians) between radii r0 and r1, in the (u, v) plane."""
    verts, faces = [], []
    for k in range(n + 1):
        t = k / n
        a = a0 + (a1 - a0) * t
        w = (math.sin(math.pi * t) ** 0.7) if taper else 1.0
        d = axis_u * math.cos(a) + axis_v * math.sin(a)
        rr0 = r1 - (r1 - r0) * w
        verts += [c + d * rr0 + (z or V((0, 0, 0))), c + d * r1 + (z or V((0, 0, 0)))]
    for k in range(n):
        faces.append((2 * k, 2 * k + 2, 2 * k + 3, 2 * k + 1))
    return verts, faces


def star(c, u, v, r_out, r_in, points, rot=0.0):
    verts = [c]
    for k in range(points * 2):
        a = math.pi * k / points + rot
        r = r_out if k % 2 == 0 else r_in
        verts.append(c + (u * math.cos(a) + v * math.sin(a)) * r)
    faces = [(0, 1 + k, 1 + (k + 1) % (points * 2)) for k in range(points * 2)]
    return verts, faces


def render(sc, cam, out, name, ortho):
    cam.data.ortho_scale = ortho
    LR.render_to(sc, os.path.join(out, name + ".png"))


def icon_sword(out, name, arcs):
    """The Master Sword on a diagonal; `arcs`: list of (a0, a1, material) slash arcs behind it."""
    sc, cam = scene()
    X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
    fwd = (X + Z).normalized()
    g = -fwd * 0.36
    model.build_sword(g, fwd, (X - Z).normalized(), "IconSword")
    for i, (a0, a1, mat, r0, r1) in enumerate(arcs):
        v, f = arc_strip(V((0, 0.06 + 0.02 * i, 0)), math.radians(a0), math.radians(a1), r0, r1, X, Z, n=40)
        P.flat(f"Arc{i}", v, f, bpy.data.materials.get(mat) or model.mat(mat))
    look(cam, V((0.0, 0, 0.0)), -Y)
    render(sc, cam, out, name, 1.05)


def icon_q3(out):
    """Spin Attack: Link mid-spin from above with a full ring of light around him."""
    sc, cam, rig, parts, props = LR.build()
    bpy.data.objects["ShadowSun"].hide_render = True
    bpy.data.objects["Ground"].hide_render = True
    sc.render.resolution_x = sc.render.resolution_y = RAW
    sc.eevee.taa_render_samples = 32
    R = A.RigData(rig)
    LR.settle_pose(R, rig, A.pose(C.SPIN_EXT, rot=(0, 0, -30), wind=(0, 3, 0)))
    model.COLLECTION = bpy.data.collections["Link"]
    X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
    v, f = arc_strip(V((0, 0, 0.95)), 0.0, math.radians(300), 0.74, 0.86, X, Y, n=60)
    P.flat("SpinRing", v, f, P.halo_material("spin_ring", (255, 224, 130), 1.6, 0.9))
    v, f = arc_strip(V((0, 0, 0.96)), math.radians(20), math.radians(280), 0.8, 0.84, X, Y, n=60)
    P.flat("SpinRingCore", v, f, model.glow_material("spin_core", (255, 250, 230), 2.5))
    rig.rotation_euler = (0, 0, math.radians(-60))
    t = math.radians(62)
    look(cam, V((0, 0, 0.8)), V((0, -math.sin(t), math.cos(t))))
    render(sc, cam, out, "q3", 2.25)


def icon_shield(out, name, bash):
    sc, cam = scene()
    X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
    if bash:
        n = V((0.55, -1, 0.05)).normalized()
        model.build_shield(V((0.04, 0, 0)), n, Z, "IconShield")
        mat = P.halo_material("bash_lines", (200, 220, 255), 1.4, 0.85)
        for i, (z, ln) in enumerate(((0.16, 0.34), (0.0, 0.46), (-0.16, 0.3))):
            x0 = -0.3
            P.flat(f"Speed{i}", [V((x0, 0.1, z - 0.012)), V((x0 - ln, 0.1, z - 0.004)), V((x0 - ln, 0.1, z + 0.004)), V((x0, 0.1, z + 0.012))],
                   [(0, 1, 2, 3)], mat)
        look(cam, V((-0.1, 0, -0.03)), -Y)
        render(sc, cam, out, name, 0.95)
    else:
        model.build_shield(V((0, 0, 0)), -Y, Z, "IconShield")
        look(cam, V((0, 0, -0.045)), -Y)
        render(sc, cam, out, name, 0.72)


def icon_bomb(out, name, burst):
    sc, cam = scene()
    X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
    c = V((0, 0, 0))
    objs = model.build_bomb(c, "IconBomb", r=0.2)
    view = V((0, -1, 0.55)).normalized()
    u = X
    v = view.cross(X).normalized() * -1
    if burst:
        P.flat("Burst", *star(c + view * -0.06, u, v, 0.42, 0.2, 9, 0.2), P.halo_material("burst", (150, 230, 255), 1.6, 0.9))
        P.flat("BurstCore", *star(c + view * -0.05, u, v, 0.3, 0.14, 9, 0.55), model.glow_material("burst_core", (236, 252, 255), 2.5))
        for o in objs:
            o.scale = (0.85, 0.85, 0.85)
    look(cam, c, view)
    render(sc, cam, out, name, 0.62 if not burst else 0.9)


def icon_boomerang(out):
    sc, cam = scene()
    a = V((math.cos(math.radians(-52.5)), math.sin(math.radians(-52.5)), 0))
    L1 = 0.2 * 1.5
    e = V((0.12, 0, 0))
    model.build_boomerang(e - a * L1, a, V((0, 0, -1)), "IconBoomerang", size=1.5)
    for o in model.COLLECTION.objects:
        o.matrix_world = Matrix.Rotation(math.radians(40), 4, "Z") @ o.matrix_world
    look(cam, V((-0.02, 0.0, 0)), V((0, -0.35, 1)))
    render(sc, cam, out, "e_boomerang", 0.62)


def icon_hookshot(out):
    sc, cam = scene()
    X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
    k = 1.6
    launcher, claw = model.build_hookshot(V((-0.22, 0, -0.1)), X, Z, "IconHook")
    # the claw shot out on its chain
    for o in claw:
        o.matrix_world = Matrix.Translation(X * 0.26 + Z * 0.08) @ o.matrix_world
    start = V((-0.22, 0, -0.1)) + X * 0.12
    end = V((-0.22, 0, -0.1)) + X * (0.115 + 0.26) + Z * 0.08
    n = 7
    for i in range(n):
        c = start.lerp(end, (i + 0.5) / n)
        d = (end - start).normalized()
        ring = model.ring_pts(c, 1.0, d * 0.03, (Y if i % 2 else d.cross(Y).normalized()) * 0.016, 12)
        model.make_obj(f"Link{i}", model.tube(ring, 0.006, segs=5, caps=False), "metal", subdiv=0, outline=0.004)
    sc_all = Matrix.Scale(k, 4)
    for o in model.COLLECTION.objects:
        o.matrix_world = sc_all @ o.matrix_world
    look(cam, V((-0.08, 0, -0.02)) * k, V((-0.15, -1, 0.35)))
    render(sc, cam, out, "e_hookshot", 1.12)


def icon_cryonis(out):
    sc, cam = scene()
    p = P.build_pillar()
    side, h = P.pillar_dims()
    t = math.radians(30)
    look(cam, V((0, 0, h * 0.5)), V((-0.25, -math.cos(t), math.sin(t) + 0.2)))
    render(sc, cam, out, "e_cryonis", 2.2)


def icon_stasis(out):
    sc, cam = scene()
    X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
    objs = model.build_slate(V((0, 0, 0)), -Y, X, "IconSlate")
    for o in objs:
        o.matrix_world = Matrix.Scale(1.9, 4) @ o.matrix_world
    gold = model.glow_material("stasis_gold", (255, 200, 70), 2.0)
    for o in objs:
        for i, m in enumerate(o.data.materials):
            if m and m.name in ("glow_blue",):
                o.data.materials[i] = gold
    ring_mat = P.halo_material("stasis_ring", (255, 210, 90), 1.5, 0.9)
    for i, a in enumerate(range(0, 360, 90)):
        a0 = math.radians(a + 12)
        v, f = arc_strip(V((0, 0.02, 0)), a0, a0 + math.radians(66), 0.27, 0.31, X, Z, n=16, taper=False)
        P.flat(f"Bracket{i}", v, f, ring_mat)
    look(cam, V((0, 0, 0)), -Y)
    render(sc, cam, out, "e_stasis", 0.72)


def icon_detonate(out):
    icon_bomb(out, "e_detonate", True)


def icon_fairy(out):
    sc, cam = scene()
    X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
    glass, cork = model.build_bottle(V((0, 0, -0.02)), Z, "IconBottle")
    for o in glass + cork:
        o.matrix_world = Matrix.Scale(2.2, 4) @ o.matrix_world
    c = V((0.0, -0.12, 0.04))
    model.make_obj("FairyGlow", model.ellipsoid(c, (0.07, 0.07, 0.07), 12, 8), "glow_pink", subdiv=0, outline=0.0)
    model.make_obj("FairyCore", model.ellipsoid(c + V((0, -0.03, 0)), (0.04, 0.04, 0.04), 10, 6), "glow_pink_core", subdiv=0, outline=0.0)
    wing = P.halo_material("icon_wing", (255, 214, 244), 1.4, 0.8)
    for sg in (1, -1):
        for up, (ln, wd, ang) in ((1, (0.15, 0.07, 30)), (0, (0.1, 0.05, -25))):
            v, f = P.ellipse_plate(V((0, 0, 0)), ln, wd)
            o = P.flat(f"Wing{sg}{up}", v, f, wing)
            a = math.radians(ang)
            d = (X * sg * math.cos(a) + Z * math.sin(a)).normalized()
            m = Matrix((d, Z.cross(d) if abs(d.z) < 0.9 else X, -Y)).transposed().to_4x4()
            o.matrix_world = Matrix.Translation(c + d * 0.04 - Y * 0.01) @ m
    look(cam, V((0, 0, 0.04)), V((0.1, -1, 0.25)))
    render(sc, cam, out, "e_fairy", 0.78)


def icon_bow(out):
    sc, cam = scene()
    X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))
    g = V((0.12, 0, 0))
    bow, top, bot = model.build_bow(g, X, Z, "IconBow")
    bright = model.glow_material("icon_bow_gold", (255, 206, 90), 2.0)
    hot = model.glow_material("icon_bow_hot", (255, 244, 200), 2.6)
    for o in bow:
        for i, m in enumerate(o.data.materials):
            if m and m.name == "glow_gold":
                o.data.materials[i] = bright
    rot = Matrix.Rotation(math.radians(-45), 4, "Y")
    nock = g - X * 0.42
    string = model.make_obj("IconString", model.tube([top, nock, bot], 0.009, segs=5, caps=False), "glow_gold_hot", subdiv=0, outline=0.0)
    shaft = model.make_obj("IconArrow", model.tube([nock - X * 0.02, g + X * 0.3], 0.014, segs=6), "glow_gold_hot", subdiv=0, outline=0.0)
    head = model.make_obj("IconArrowHead", model.tube([g + X * 0.3, g + X * 0.44], [0.045, 0.003], segs=6, tip=True), "glow_gold_hot",
                          subdiv=0, outline=0.0)
    for o in (string, shaft, head):
        o.data.materials[0] = hot
    for o in bow + [string, shaft, head]:
        o.matrix_world = rot @ o.matrix_world
    look(cam, V((-0.02, 0, 0.0)), -Y)
    render(sc, cam, out, "r", 1.22)


def portrait(out):
    """Bust, 3/4 view, sword raised past his cheek, for the lobby/HUD portrait (transparent)."""
    sc, cam, rig, parts, props = LR.build()
    sc.render.resolution_x = sc.render.resolution_y = 384
    sc.eevee.taa_render_samples = 32
    bpy.data.objects["Ground"].hide_render = True
    bpy.data.objects["ShadowSun"].hide_render = True
    R = A.RigData(rig)
    p = A.pose(C.STANCE, handL=(0.18, 0.2, 1.48), aimL=C.az(20, 80), elbowL=(-0.2, 1, -0.6), head=(-14, -4, 4), neck=(-8, -2, 0),
               chest=(4, 0, 0), handR=(0.22, -0.1, 1.08), wind=(0, 1.5, 0))
    LR.settle_pose(R, rig, p)
    rig.rotation_euler = (0, 0, math.radians(-55))
    t = math.radians(76)
    target = V((0.02, 0, 1.53))
    cam.rotation_euler = (t, 0, 0)
    cam.location = target + V((0, -10 * math.sin(t), 10 * math.cos(t)))
    cam.data.ortho_scale = 0.86
    LR.render_to(sc, os.path.join(out, "portrait_raw.png"))


def render_all(out, only=None):
    _imports()
    os.makedirs(out, exist_ok=True)
    jobs = [
        ("passive", lambda: icon_sword(out, "passive", [])),
        ("q1", lambda: icon_sword(out, "q1", [(200, 345, "glow_cyan", 0.34, 0.44)])),
        ("q2", lambda: icon_sword(out, "q2", [(-20, 160, "glow_cyan", 0.36, 0.46), (-40, 120, "glow_cyan_core", 0.25, 0.31)])),
        ("q3", lambda: icon_q3(out)),
        ("w", lambda: icon_shield(out, "w", False)),
        ("w_bash", lambda: icon_shield(out, "w_bash", True)),
        ("e_bomb", lambda: icon_bomb(out, "e_bomb", False)),
        ("e_detonate", lambda: icon_detonate(out)),
        ("e_boomerang", lambda: icon_boomerang(out)),
        ("e_hookshot", lambda: icon_hookshot(out)),
        ("e_cryonis", lambda: icon_cryonis(out)),
        ("e_stasis", lambda: icon_stasis(out)),
        ("e_fairy", lambda: icon_fairy(out)),
        ("r", lambda: icon_bow(out)),
        ("portrait", lambda: portrait(out)),
    ]
    for name, fn in jobs:
        if not only or name in only:
            fn()
    print("ICONS done", flush=True)


# ================================================================================ Pillow side ===

def rounded_mask(n, r):
    from PIL import Image, ImageDraw
    m = Image.new("L", (n, n), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, n - 1, n - 1), r, fill=255)
    return m


def background(n, tint):
    from PIL import Image
    bg = Image.new("RGBA", (n, n))
    px = bg.load()
    for y in range(n):
        for x in range(n):
            d = min(((x - n * 0.5) ** 2 + (y - n * 0.45) ** 2) ** 0.5 / (n * 0.72), 1.0)
            k = 0.62 * (1 - d) ** 1.4
            px[x, y] = (int(14 + tint[0] * k), int(16 + tint[1] * k), int(20 + tint[2] * k), 255)
    return bg


def compose(raw, tint, glow, n):
    from PIL import Image, ImageChops, ImageDraw, ImageFilter
    im = Image.open(raw).convert("RGBA").resize((n, n), Image.LANCZOS)
    bg = background(n, tint)
    a = im.getchannel("A")
    halo = a.filter(ImageFilter.GaussianBlur(n * 0.05)).point(lambda v: min(255, int(v * 1.4)))
    glow_layer = Image.new("RGBA", (n, n), glow + (0,))
    glow_layer.putalpha(halo.point(lambda v: int(v * 0.75)))
    bg.alpha_composite(glow_layer)
    # dark outline around the subject so it pops off the glow
    edge = a.filter(ImageFilter.MaxFilter(3))
    ol = Image.new("RGBA", (n, n), (8, 10, 14, 0))
    ol.putalpha(ImageChops.subtract(edge, a).point(lambda v: int(v * 0.8)))
    bg.alpha_composite(ol)
    bg.alpha_composite(im)
    # inner border
    d = ImageDraw.Draw(bg)
    d.rounded_rectangle((1, 1, n - 2, n - 2), int(n * 0.15), outline=(255, 255, 255, 46), width=max(1, n // 64))
    out = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    out.paste(bg, (0, 0), rounded_mask(n, int(n * 0.16)))
    return out


def pack(render_dir, char_dir):
    from PIL import Image
    icons_dir = os.path.join(char_dir, "icons")
    os.makedirs(icons_dir, exist_ok=True)
    big = 256
    for name, (tint, glow) in STYLE.items():
        raw = os.path.join(render_dir, name + ".png")
        if not os.path.exists(raw):
            print("missing", name)
            continue
        im = compose(raw, tint, glow, big).resize((SIZE, SIZE), Image.LANCZOS)
        im.save(os.path.join(icons_dir, name + ".png"), optimize=True)
        print("icon", name)
    raw = os.path.join(render_dir, "portrait_raw.png")
    if os.path.exists(raw):
        make_portrait(raw, os.path.join(char_dir, "portrait.png"))


def make_portrait(raw, out, size=SIZE):
    """Bust render over a dark green radial gradient (like Clorinde's, in Link's colors)."""
    from PIL import Image
    im = Image.open(raw).convert("RGBA")
    n = im.width
    bg = Image.new("RGBA", (n, n))
    px = bg.load()
    for y in range(n):
        for x in range(n):
            d = min(((x - n * 0.5) ** 2 + (y - n * 0.42) ** 2) ** 0.5 / (n * 0.7), 1.0)
            px[x, y] = (int(52 - 40 * d), int(110 - 86 * d), int(64 - 50 * d), 255)
    bg.alpha_composite(im)
    bg.resize((size, size), Image.LANCZOS).save(out, optimize=True)
    print("portrait ->", out)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
    if argv and argv[0] == "render":
        render_all(argv[1], argv[2].split(",") if len(argv) > 2 else None)
    elif argv and argv[0] == "pack":
        pack(argv[1], argv[2])
    else:
        print(__doc__)
