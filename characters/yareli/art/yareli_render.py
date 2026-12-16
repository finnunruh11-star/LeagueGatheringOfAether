r"""Scene setup (camera, light, ground shadow) and sprite rendering for Yareli.

    blender -b -P yareli_render.py -- preview <out_dir> [scale]   rest pose: 8 directions on foot (dirN.png) and standing
                                                                  on Merulina (rideN.png), close-ups, the board alone
    blender -b -P yareli_render.py -- clips <out_dir> <all|name,name> [directions] [samples]
                                                                  render clips to <out_dir>/<clip>/<dir>_<frame>.png
    blender -b -P yareli_render.py -- sockets <out_dir>           no rendering: <out_dir>/sockets_raw.json (see below)
    blender -b -P yareli_render.py -- portrait <out_dir>/portrait_raw.png
    blender -b -P yareli_render.py -- aim                         no rendering: prints where the attack clips aim
then `python yareli_sheets.py <out_dir> <character_dir>` packs the sheets, sockets.json, sprite.json and the portrait.
<out_dir> is a scratch folder such as .yareli_art\r in the repo root. Blender 4.5, always with -b.

The whole pipeline from the repo root (PowerShell, $b = "C:\Program Files\Blender Foundation\Blender 4.5\blender.exe"):
    & $b -b -P characters\yareli\art\yareli_render.py -- clips .yareli_art\r all
    & $b -b -P characters\yareli\art\yareli_render.py -- sockets .yareli_art\r
    & $b -b -P characters\yareli\art\yareli_render.py -- portrait .yareli_art\r\portrait_raw.png
    python characters\yareli\art\yareli_sheets.py .yareli_art\r characters\yareli
    & $godot --headless --path . res://tests/yareli_art.tscn        (the game's check of the result)
`clips ... all` is 42 clips x 8 directions, about 4000 frames at 0.3 s each. Two or three processes at once (e.g. one
with "foot", one with "mounted") finish in half the time; more than that only share the one graphics card.

`clips` takes clip names or animation families: on-foot clips are named like in the game ("idle", "attack",
"attack#1"), riding clips have the form's prefix ("mounted:idle", "mounted:attack#3"). A family is the name
before "#" ("mounted:attack" renders all nine riding attacks) and "mounted" alone means every riding clip, "foot"
every on-foot clip. <out_dir>/manifest.json remembers every clip rendered into that folder so far (re-rendered
ones are replaced) and lists all clips that exist ("all"); the packer only touches the animations it finds there.
[directions] (e.g. 0,2,5) is for quick looks while posing; the packer needs all 8. Several Blender processes can
render different clips into the same folder at once (the manifest is locked while it is written). Effect seeds
do not depend on the process (no hash()), so a re-render gives the same frames.

`sockets` bakes every clip (a few seconds) and writes where the game anchors its effects, for every clip,
direction and frame: SOCKET_NAMES = muzzle (the pistol that fires in an attack clip, else the right one), muzzle_l,
muzzle_r, chest, head (top), bubble (0.25 m out of the left muzzle), board (middle of the deck), board_nose,
board_tail. On foot the three board points are the ground between her feet; while the board forms, dissolves or
has just broken they blend between the two. A pistol that is holstered or was dropped has its muzzle sockets
where they would be in the hand. Each point is turned like the rig is for that direction and projected
by the render camera: x, y = pixels from her feet point (the manifest's "anchor"; +x right, +y down), z = pixels
toward the camera from the depth of the anchor, one decimal. Run it again whenever yareli_clips.py changes; the
packer refuses socket data that does not belong to the rendered frames. `sockets` also updates the marks (fps,
hit, extra keys) of the clips already rendered into <out_dir>, as long as their poses are unchanged.

The model is in yareli_model.py, the pose solver / cloth / board in yareli_anim.py, the clips in yareli_clips.py.
"""
import json
import math
import os
import random
import sys
import time
import zlib

import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import yareli_anim as A  # noqa: E402
import yareli_model as model  # noqa: E402

FRAME_PX = 320
ORTHO = FRAME_PX / 74.667       # 74.667 px per meter; sheets are shown at scale 1.0
CAM_TARGET = Vector((0, 0, 0.85))
CAM_TILT = 48.0          # degrees from straight down (about 42 degrees above the ground)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE_NEXT"
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = FRAME_PX
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    sc.render.fps = 30
    try:
        sc.eevee.taa_render_samples = 16
        sc.eevee.shadow_pool_size = "32"        # one small sun shadow on the ground: the default 512 MB pool costs half the render time
    except (AttributeError, TypeError):
        pass
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.45, 0.5, 0.55, 1)
    bg.inputs[1].default_value = 0.6
    sc.world = world
    return sc


def setup_camera(sc):
    cam = bpy.data.cameras.new("Cam")
    cam.type = "ORTHO"
    cam.ortho_scale = ORTHO
    ob = bpy.data.objects.new("Cam", cam)
    sc.collection.objects.link(ob)
    t = math.radians(CAM_TILT)
    d = 10.0
    ob.location = CAM_TARGET + Vector((0, -math.sin(t) * d, math.cos(t) * d))
    ob.rotation_euler = (t, 0, 0)
    sc.camera = ob
    # key light for the toon shading (no cast shadows), from the front left
    key = bpy.data.lights.new("Key", "SUN")
    key.energy = 3.0
    key.use_shadow = False
    ko = bpy.data.objects.new("Key", key)
    sc.collection.objects.link(ko)
    ko.rotation_euler = (math.radians(28), 0, math.radians(-35))
    # shadow light, only seen by the ground: from behind on the right, so the shadow falls down-left like the other champions'
    sun = bpy.data.lights.new("ShadowSun", "SUN")
    sun.energy = 3.0
    sun.angle = math.radians(4)
    so = bpy.data.objects.new("ShadowSun", sun)
    sc.collection.objects.link(so)
    so.rotation_euler = (math.radians(-18), 0, math.radians(-40))
    return ob


def setup_ground(sc):
    me = bpy.data.meshes.new("Ground")
    s = 3.0
    me.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
    ob = bpy.data.objects.new("Ground", me)
    sc.collection.objects.link(ob)
    m = bpy.data.materials.new("ShadowCatcher")
    m.use_nodes = True
    try:
        m.surface_render_method = "BLENDED"
    except AttributeError:
        m.blend_method = "BLEND"
    nt = m.node_tree
    nt.nodes.clear()
    dif = nt.nodes.new("ShaderNodeBsdfDiffuse")
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    bw = nt.nodes.new("ShaderNodeRGBToBW")
    ramp = nt.nodes.new("ShaderNodeMapRange")       # lit ground -> 0 (transparent), shadowed -> 1
    ramp.inputs[1].default_value = 0.75
    ramp.inputs[2].default_value = 0.35
    ramp.inputs[3].default_value = 0.0
    ramp.inputs[4].default_value = 0.36
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs[0].default_value = (0.01, 0.02, 0.04, 1)
    mix = nt.nodes.new("ShaderNodeMixShader")
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    lk = nt.links
    lk.new(dif.outputs[0], s2r.inputs[0])
    lk.new(s2r.outputs[0], bw.inputs[0])
    lk.new(bw.outputs[0], ramp.inputs[0])
    lk.new(ramp.outputs[0], mix.inputs[0])
    lk.new(tr.outputs[0], mix.inputs[1])
    lk.new(em.outputs[0], mix.inputs[2])
    lk.new(mix.outputs[0], out.inputs[0])
    me.materials.append(m)
    return ob


def build():
    """The scene with the model in it -> (scene, camera, model.Model)."""
    sc = reset_scene()
    cam = setup_camera(sc)
    setup_ground(sc)
    mdl = model.build_all()
    ground = bpy.data.collections.new("GroundOnly")
    sc.collection.children.link(ground)
    g = bpy.data.objects["Ground"]
    for c in list(g.users_collection):
        c.objects.unlink(g)
    ground.objects.link(g)
    bpy.data.objects["Key"].light_linking.receiver_collection = model.COLLECTION
    bpy.data.objects["ShadowSun"].light_linking.receiver_collection = ground
    freeze()
    return sc, cam, mdl


def freeze():
    """Bake the modifiers (smoothing, outline shell) of every rigid part into its mesh: only the skinned parts are
    left to be evaluated per frame, which makes a frame render about a third faster."""
    dg = bpy.context.evaluated_depsgraph_get()
    for o in model.COLLECTION.objects:
        if o.type != "MESH" or not o.modifiers or any(m.type == "ARMATURE" for m in o.modifiers):
            continue
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        old = o.data
        o.modifiers.clear()
        o.data = me
        bpy.data.meshes.remove(old)


def anchor_px(sc, cam):
    """Pixel of the world origin (the ground under her) in the frame."""
    from bpy_extras.object_utils import world_to_camera_view
    co = world_to_camera_view(sc, cam, Vector((0, 0, 0)))
    return round(co.x * FRAME_PX, 1), round((1 - co.y) * FRAME_PX, 1)


def render_to(sc, path):
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def set_direction(mdl, d):
    """Row d of the sheet: 0 faces screen-right, then clockwise (1 = down-right, 2 = down ...)."""
    mdl.root.rotation_euler = (0, 0, math.radians(-45 * d))


def show_board(mdl, on, shards=False):
    for o in mdl.board:
        o.hide_render = not on
    for o in mdl.shards:
        o.hide_render = not shards


def preview(out_dir, scale=1.0):
    sc, cam, mdl = build()
    sc.render.resolution_x = sc.render.resolution_y = int(FRAME_PX * scale)
    os.makedirs(out_dir, exist_ok=True)
    show_board(mdl, False)
    print("ANCHOR", anchor_px(sc, cam))
    for d in range(8):
        set_direction(mdl, d)
        render_to(sc, os.path.join(out_dir, f"dir{d}.png"))
    # standing on Merulina (rest pose lifted onto the deck)
    show_board(mdl, True)
    mdl.rig.location = (0, 0, model.deck_z(0.0))
    for d in range(8):
        set_direction(mdl, d)
        render_to(sc, os.path.join(out_dir, f"ride{d}.png"))
    for o in mdl.parts + mdl.guns["L"] + mdl.guns["R"]:
        o.hide_render = True
    for d in (0, 1, 3, 6):
        set_direction(mdl, d)
        render_to(sc, os.path.join(out_dir, f"board{d}.png"))
    for o in mdl.parts + mdl.guns["L"] + mdl.guns["R"]:
        o.hide_render = False
    show_board(mdl, False)
    mdl.rig.location = (0, 0, 0)
    sc.render.resolution_x = sc.render.resolution_y = 480
    cam.data.ortho_scale = 0.8
    cam.location += Vector((0, 0, 1.47)) - CAM_TARGET
    for d in (1, 2, 3, 6):
        set_direction(mdl, d)
        render_to(sc, os.path.join(out_dir, f"face{d}.png"))
    set_direction(mdl, 2)
    cam.rotation_euler = (math.radians(80), 0, 0)
    cam.location = Vector((0, -10 * math.sin(math.radians(80)), 1.47 + 10 * math.cos(math.radians(80))))
    render_to(sc, os.path.join(out_dir, "face_front.png"))
    cam.data.ortho_scale = 2.0
    cam.location = Vector((0, -10 * math.sin(math.radians(80)), 0.85 + 10 * math.cos(math.radians(80))))
    for d in (1, 2, 5, 6):
        set_direction(mdl, d)
        render_to(sc, os.path.join(out_dir, f"body{d}.png"))


# ------------------------------------------------------------------------- baking clips ---

SUB = 8                 # simulation substeps per frame
SETTLE = 1.5            # seconds the cloth hangs / streams in the pose a clip starts from before its first frame
BVIS_SOLID = 0.8        # pose "bvis" from here on: the board itself is drawn; below it the water it forms from / dissolves into
SHARD_LIFE = (5.0, 4.0)     # frames the shards of a broken board fly and lie around, then frames they take to melt away
MUZZLE = {s: model.gun_point(s, model.MUZZLE_AT) for s in "LR"}        # rest-pose points on the pistols
BULB = {s: model.gun_point(s, model.BULB_AT) for s in "LR"}
HEAD_TOP = model.head_xf(model.CAP_C + Vector((0, 0, model.CAP_R[2])))


def family(name):
    return name.split("#")[0]


def clip_dir(name):
    return name.replace(":", "__").replace("#", "_v_")


def _rnd(*key):
    return random.Random(zlib.crc32(repr(key).encode()))


def bake(R, clip):
    """Per frame: {"basis": pose bases of every bone, "M": armature-space matrices, "p": the pose, "f": frame,
    "gun": {"L"/"R": "hand" / "holster" / "free"}, "board": "none" / "water" / "solid" / "shards", "bvis", "sock_k":
    how much the board sockets belong to the board (1) or to the ground between her feet (0), "fx": effect names}.
    The cloth first settles in the pose the clip starts from (Clip.pre, e.g. streaming behind her on the board, so an
    action that cuts into the glide starts with the scarf where the glide has it; else the first key)."""
    sim = A.Sim(R)
    loop_len = clip.frames if clip.loop else None
    dt = 1.0 / (clip.fps * SUB)
    settle = int(SETTLE / dt)

    def at(t):
        p = A.sample(clip.keys, t, loop_len)
        if clip.turn:               # the board turns on the spot at a steady rate (the riding recall)
            p["brot"] = (p["brot"][0] + clip.turn * t, p["brot"][1], p["brot"][2])
        return A.solve(R, p), p
    if clip.pre is not None:
        # settle the cloth in the previous pose, then snap into the first key over two frames so it whips along
        M = A.solve(R, clip.pre)
        for k in range(settle):
            sim.step(M, dt, clip.pre["wind"], (k - settle) / SUB)
        p0 = A.sample(clip.keys, 0.0)
        n = SUB * 2
        for k in range(n):
            u = (k + 1) / n
            u = u * u * (3 - 2 * u)
            pp = {key: A._lerp(clip.pre[key], p0[key], u) for key in p0}
            sim.step(A.solve(R, pp), dt, pp["wind"], 0.0)
        M, p = at(0.0)
    else:
        M, p = at(0.0)
        for k in range(settle):
            sim.step(M, dt, p["wind"], (k - settle) / SUB)
    bodies = {}                 # pieces that fly free: dropped pistols, shards of the board
    broke = None                # the time the board shattered
    out = []
    # a loop is run through twice before its frames are taken, in one go (time keeps counting up, the poses repeat):
    # the cloth is then in the swing it keeps, and the last frame leads into the first one
    warm = 2 * clip.frames if clip.loop else 0
    T = 0.0
    for f in range(-warm, clip.frames):
        if f > -warm:
            for _ in range(SUB):
                T += 1.0 / SUB
                last = M
                M, p = at(T)
                sim.step(M, dt, p["wind"], T)
                if clip.drop is not None and "gun.L" not in bodies and T >= clip.drop - 1e-6:
                    for s, side in (("L", 1.0), ("R", -1.0)):
                        g = f"gun.{s}"
                        rnd = _rnd(clip.name, g)
                        v = (M[g].translation - last[g].translation) / dt * 0.5
                        if v.length > 1.3:                  # (a hand that is flung about does not hurl the pistol away)
                            v *= 1.3 / v.length
                        v += Vector((rnd.uniform(-0.2, 0.3), side * rnd.uniform(0.3, 0.7), rnd.uniform(0.5, 1.0)))
                        spin = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.5, 0.5))).normalized() * rnd.uniform(5, 9)
                        bodies[g] = A.Body(M[g], v, spin, floor=0.05, flat=(1, 0, 0))
                if clip.shatter is not None and broke is None and T >= clip.shatter - 1e-6:
                    broke = T
                    mid = A.bone_point(R, M, "board", model.DECK_MID)
                    vb = (M["board"].translation - last["board"].translation) / dt * 0.4
                    rnd = _rnd(clip.name, "shards")
                    for name in R.shard_bones:
                        d = M[name].translation - mid
                        d.z = 0.0
                        d = d.normalized() if d.length > 1e-3 else Vector((1, 0, 0))
                        v = vb + d * rnd.uniform(1.0, 2.4) + Vector((rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), rnd.uniform(1.4, 2.9)))
                        spin = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))).normalized() * rnd.uniform(4, 10)
                        bodies[name] = A.Body(M[name], v, spin, floor=0.035, flat=(0, 0, 1))
                for b in bodies.values():
                    b.step(dt)
        if f < 0:
            continue
        sim.apply(M)
        gun = {}
        for s in "LR":
            g = f"gun.{s}"
            if g in bodies:
                M[g], gun[s] = bodies[g].matrix(), "free"
            elif clip.gun_at(s, f) == "holster":
                M[g], gun[s] = A.gun_matrix(R, M, p, s, "holster"), "holster"
            else:
                gun[s] = "hand"
        bv = min(max(p["bvis"], 0.0), 1.0)
        if broke is not None:
            age = T - broke
            melt = min(max((age - SHARD_LIFE[0]) / SHARD_LIFE[1], 0.0), 1.0)
            for name in R.shard_bones:
                M[name] = bodies[name].matrix(1.0 - melt)
            board, sock_k = ("shards" if melt < 1.0 else "none"), max(0.0, 1.0 - age / 4.0)
        else:
            board = "solid" if bv >= BVIS_SOLID else ("water" if bv > 0.02 else "none")
            sock_k = bv
        out.append({"basis": A.to_basis(R, M), "M": {k: m.copy() for k, m in M.items()}, "p": p, "f": f, "gun": gun, "board": board,
                    "bvis": bv, "sock_k": sock_k, "fx": clip.fx.get(f, [])})
    return out


def apply_frame(mdl, R, fr):
    for name, m in fr["basis"].items():
        R.owner[name].pose.bones[name].matrix_basis = m
    show_board(mdl, fr["board"] == "solid", fr["board"] == "shards")


# ------------------------------------------------------------------------------ effects ---

FX_MATS = {}


def fx_mats():
    """Effect materials (emission, alpha blended). Emission is clipped per channel when it is shown, so a strength
    well above 1 turns any color white."""
    if not FX_MATS:
        FX_MATS.update({
            "water": A._fx_material("fx_water", model.CYAN, 1.1, False, 0.62),
            "water_soft": A._fx_material("fx_water_soft", model.CYAN, 1.1, False, 0.34),
            "water_deep": A._fx_material("fx_water_deep", (46, 168, 204), 1.0, False, 0.7),
            "foam": A._fx_material("fx_foam", model.FOAM, 1.5, False, 0.85),
            "foam_soft": A._fx_material("fx_foam_soft", model.FOAM, 1.4, False, 0.42),
            "glint": A._fx_material("fx_glint", (255, 255, 255), 3.0, False, 1.0),
            "ring": A._fx_material("fx_ring", model.CYAN, 1.2, True, 0.6),
            "ring_foam": A._fx_material("fx_ring_foam", model.FOAM, 1.5, True, 0.75),
        })
    return FX_MATS


def build_fx(mdl, R, clip, fr):
    """The effects of one frame, as objects in rig space: the water Merulina forms from / dissolves into (whenever the
    pose's "bvis" is between 0 and BVIS_SOLID), and the named ones of the clip (Clip.fx)."""
    mats = fx_mats()
    M = fr["M"]
    objs = []
    rnd = _rnd(clip.name, fr["f"])

    def add(name, geo, mat, uvs=None, smooth=True):
        objs.append(A.fx_object(mdl.root, name, geo[0], geo[1], mats[mat], uvs, smooth))

    tilt = math.radians(CAM_TILT)
    cam = (mdl.root.matrix_world.to_3x3().inverted() @ Vector((0, -math.sin(tilt), math.cos(tilt)))).normalized()   # toward the camera
    Db = M["board"] @ R.irest["board"]
    feet = (M["foot.L"].translation + M["foot.R"].translation) / 2
    ground = Vector((feet.x, feet.y, 0.0))

    def gun(s):
        bone = f"gun.{s}" if fr["gun"][s] == "hand" else f"hand.{s}"
        return A.bone_point(R, M, bone, MUZZLE[s]), A.bone_dir(R, M, bone, (1, 0, 0)), A.bone_point(R, M, bone, BULB[s])

    def drops(pts, mat="water", size=0.03):
        for q, r, v in pts:
            add("Drop", A.drop_geo(q, size * r, v, 0.9 if v is not None else 0.0), mat)

    if fr["board"] == "water":
        # the body of water: a round blob that stretches and flattens into the board's shape as bvis rises
        u = fr["bvis"] / BVIS_SOLID
        e = u * u * (3 - 2 * u)
        sx = 0.36 + 0.64 * e
        xs = [0.94 * math.sin(math.pi * (0.5 - k / 20)) for k in range(21)]          # closer together toward the round ends
        pts = [Db @ Vector((x * sx, 0, model.HOVER + model.rocker(x) * e)) for x in xs]
        rads = []
        for x in xs:
            ball = math.sqrt(max(1.0 - (x / 0.94) ** 2, 0.0))                         # the blob: an ellipsoid
            wob = 1.0 + 0.12 * math.sin(9.0 * x + 2.1 * fr["f"])                      # its surface ripples
            rads.append((max(((1 - e) * 0.3 * ball + e * model.half_width(x)) * wob, 0.003),
                         max(((1 - e) * 0.17 * ball + e * 1.25 * model.half_thick(x)) * (2.0 - wob), 0.003)))
        nrm = (Db.to_3x3() @ Vector((0, 0, 1))).normalized()
        add("WaterBoard", model.tube(pts, rads, segs=16, up=nrm), "water_deep")
        add("WaterShine", model.tube([q + nrm * 0.012 for q in pts[3:-3]], [(r[0] * 0.55, r[1] * 0.6) for r in rads[3:-3]], segs=12, up=nrm), "foam_soft")
        # drops gathering from a ring on the ground (or falling back to it), a ripple under the board
        mid = Db @ Vector((0, 0, model.HOVER))
        for k in range(12):
            a = 2 * math.pi * (k + 0.37 * (k % 3)) / 12
            far = Vector((mid.x + math.cos(a) * 0.95, mid.y + math.sin(a) * 0.62, 0.04))
            near = Db @ Vector((math.cos(a) * 0.62 * sx, math.sin(a) * 0.2, model.HOVER + 0.02))
            w = min(max(u * 1.25 - 0.22 * ((k * 5) % 4) / 3, 0.0), 1.0)
            if 0.03 < w < 0.97:
                q = far.lerp(near, w) + Vector((0, 0, 0.22 * math.sin(math.pi * w)))
                drops([(q, 0.7 + 0.5 * ((k * 3) % 4) / 3, (near - far) + Vector((0, 0, 0.6 * math.cos(math.pi * w))))], "water")
        v, f, uv = A.ring_geo(Vector((mid.x, mid.y, 0.0)), 0.25 + 0.55 * (1 - e), 0.42 + 0.6 * (1 - e), 30, 0.012, 0.66)
        add("Ripple", (v, f), "ring", uv, False)

    for name in fr["fx"]:
        kind, _, arg = name.partition("_")
        if kind == "spray":             # the shot: a spurt of water and a glint at the muzzle (the game draws the projectile)
            mz, aim, _ = gun(arg)
            add("Glint", A.star_geo(mz + aim * 0.03 + cam * 0.06, cam, 0.11, 4, 0.2), "glint", smooth=False)
            add("GlintGlow", A.star_geo(mz + aim * 0.03 + cam * 0.05, cam, 0.075, 10, 0.9), "foam", smooth=False)
            drops([(mz + aim * (0.07 + 0.075 * k) + Vector((rnd.uniform(-.02, .02), rnd.uniform(-.02, .02), rnd.uniform(-.015, .025))),
                    1.0 - 0.18 * k, aim) for k in range(3)], "water")
        elif kind == "mist":            # a frame later: the last drops, further out and falling
            mz, aim, _ = gun(arg)
            drops([(mz + aim * (0.12 + 0.1 * k) + Vector((rnd.uniform(-.03, .03), rnd.uniform(-.03, .03), -0.02 * k)),
                    0.62 - 0.12 * k, aim + Vector((0, 0, -0.5))) for k in range(3)], "water_soft")
        elif kind in ("flare", "flarefade"):        # Overdrive: the bulbs of both pistols flare up
            big = kind == "flare"
            for s in "LR":
                _, _, bulb = gun(s)
                add("Flare", A.star_geo(bulb + cam * 0.1, cam, 0.2 if big else 0.11, 4, 0.16), "glint", smooth=False)
                add("FlareGlow", A.star_geo(bulb + cam * 0.09, cam, 0.105 if big else 0.07, 12, 0.9), "foam" if big else "foam_soft", smooth=False)
                if big:
                    add("Flare8", A.star_geo(bulb + cam * 0.08, cam, 0.13, 8, 0.45, twist=math.pi / 8), "water", smooth=False)
        elif kind == "bubble":          # Sea Snares: the bubble swelling at the left muzzle (the game's bubble takes over on the hit)
            mz, aim, _ = gun("L")
            r = (0.05, 0.095, 0.14)[int(arg) - 1]
            c = mz + aim * (0.03 + r)
            add("Bubble", model.ellipsoid(c, (r, r, r), 14, 8), "water_soft")
            add("BubbleCore", model.ellipsoid(c, (r * 0.72, r * 0.72, r * 0.72), 12, 6), "water_soft")
            add("BubbleShine", model.ellipsoid(c + cam * (r * 0.6) + Vector((0, 0, r * 0.45)), (r * 0.3, r * 0.3, r * 0.2), 8, 4), "foam")
        elif kind == "pop":             # the bubble leaves: a few drops shaken off the muzzle
            mz, aim, _ = gun(arg)
            add("Glint", A.star_geo(mz + aim * 0.05 + cam * 0.06, cam, 0.08, 4, 0.25), "glint", smooth=False)
            drops([(mz + aim * 0.06 + Vector((rnd.uniform(-.07, .07), rnd.uniform(-.07, .07), rnd.uniform(-.05, .07))), 0.6, None) for _ in range(4)])
        elif kind in ("fountain", "fountainfade"):  # Riptide: the shot into the sky, a column of water off the muzzle
            mz, aim, _ = gun(arg)
            far = kind == "fountainfade"
            for k in range(5):
                q = mz + aim * ((0.22 if far else 0.08) + 0.11 * k) + Vector((rnd.uniform(-.03, .03), rnd.uniform(-.03, .03), 0)) * (2.5 if far else 1)
                drops([(q, (1.25 - 0.18 * k) * (0.7 if far else 1.0), aim)], "water_soft" if far else "water", 0.04)
            if not far:
                add("FountainGlint", A.star_geo(mz + aim * 0.05 + cam * 0.08, cam, 0.15, 4, 0.18), "glint", smooth=False)
        elif kind in ("splash", "splashfade"):      # water thrown up around the board (landing on it) or her feet
            late = kind == "splashfade"
            if arg == "board":
                c0 = Db @ Vector((0, 0, model.HOVER))
                c, rx, ry, z = Vector((c0.x, c0.y, 0.0)), 0.95, 0.4, model.HOVER
            else:
                c, rx, ry, z = ground, 0.42, 0.42, 0.06
            v, f, uv = A.ring_geo(c, (0.5 if late else 0.25) * rx, (0.95 if late else 0.6) * rx, 30, 0.012, ry / rx if arg == "board" else 0.8)
            add("SplashRing", (v, f), "ring_foam" if not late else "ring", uv, False)
            for k in range(11):
                a = 2 * math.pi * (k + rnd.uniform(-0.3, 0.3)) / 11
                out = Vector((math.cos(a) * rx, math.sin(a) * ry, 0))
                h = rnd.uniform(0.1, 0.3) if not late else rnd.uniform(0.02, 0.2)
                q = c + out * (1.05 if not late else 1.35) + Vector((0, 0, z * (0.9 if not late else 0.5) + h))
                drops([(q, rnd.uniform(0.6, 1.1) * (0.75 if late else 1.0), out * 0.6 + Vector((0, 0, 1.0 if not late else -1.0)))],
                      "water_soft" if late else "water")
        elif kind in ("burst", "burstfade"):        # Merulina breaks: a flash at her middle, water flung everywhere
            late = kind == "burstfade"
            c = Db @ Vector(model.DECK_MID)
            if not late:
                add("BurstFlash", A.star_geo(c + cam * 0.4, cam, 0.5, 6, 0.2), "glint", smooth=False)
                add("BurstGlow", A.star_geo(c + cam * 0.38, cam, 0.3, 14, 0.9), "foam", smooth=False)
            for k in range(16):
                a = 2 * math.pi * (k + rnd.uniform(-0.3, 0.3)) / 16
                d = Vector((math.cos(a), math.sin(a) * 0.7, rnd.uniform(0.1, 0.9)))
                drops([(c + d * (rnd.uniform(0.3, 0.8) * (1.6 if late else 1.0)), rnd.uniform(0.7, 1.3) * (0.7 if late else 1.0), d)],
                      "water_soft" if late else "water", 0.034)
            v, f, uv = A.ring_geo(Vector((c.x, c.y, 0.0)), 0.5 if late else 0.2, 1.0 if late else 0.6, 30, 0.012, 0.6)
            add("BurstRing", (v, f), "ring", uv, False)
        elif kind == "geyser":          # spawn: a dome of water she kneels in, bursting open into a ring of spray
            k = int(arg)
            c = ground
            if k <= 1:
                rr, hh = (0.52, 1.36) if k == 0 else (0.58, 1.44)
                v, f = model.ellipsoid(c, (rr, rr, hh), 18, 10)
                add("Dome", (v, [q for q in f if all(v[i].z >= c.z - 1e-6 for i in q)]), "water")
                v, f = model.ellipsoid(c, (rr * 0.8, rr * 0.8, hh * 0.86), 16, 10)
                add("DomeCore", (v, [q for q in f if all(v[i].z >= c.z - 1e-6 for i in q)]), "foam_soft")
            if 1 <= k <= 5:
                e = (k - 1) / 4.0
                v, f, uv = A.ring_geo(c, 0.3 + 0.55 * e, 0.6 + 0.6 * e, 32, 0.012, 0.8)
                add("GeyserRing", (v, f), "ring_foam" if k < 4 else "ring", uv, False)
            if k >= 2:
                e = (k - 2) / 4.0
                for i in range(18):
                    a = 2 * math.pi * (i + rnd.uniform(-0.3, 0.3)) / 18
                    out = Vector((math.cos(a), math.sin(a), 0))
                    speed, up0 = 0.5 + 0.25 * ((i * 7) % 5) / 4, 1.1 + 0.5 * ((i * 3) % 4) / 3
                    q = c + out * (0.35 + speed * e * 1.3) + Vector((0, 0, max(0.03, 0.55 + up0 * e * 1.4 - 2.6 * e * e)))
                    if 0.55 + up0 * e * 1.4 - 2.6 * e * e > 0.0:
                        drops([(q, (1.3 - 0.6 * e) * (0.7 + 0.5 * ((i * 5) % 3) / 2), out * speed + Vector((0, 0, up0 - 3.7 * e)))],
                              "water" if k < 5 else "water_soft", 0.036)
        elif kind == "orbit":           # recall: three streams of water circling her (or her and the board)
            wide = fr["bvis"] >= BVIS_SOLID
            c = Vector((0, 0, 0.0)) if wide else ground
            for k in range(3):
                a0 = 2 * math.pi * (fr["f"] / clip.frames + k / 3.0)
                rr = (1.02 if wide else 0.6) * (1.0 - 0.06 * k)
                zz = (0.34, 0.74, 1.14)[k] if wide else (0.22, 0.58, 0.94)[k]
                pts = [c + Vector((math.cos(a0 - 1.25 * u) * rr, math.sin(a0 - 1.25 * u) * rr, zz + 0.07 * math.sin(a0 * 2 + 3 * u))) for u in
                       [i / 11 for i in range(12)]]
                add("Stream", model.tube(pts, [0.03 * (1 - i / 11) ** 0.8 + 0.004 for i in range(12)], segs=6), "water")
                add("StreamHead", A.drop_geo(pts[0], 0.042, pts[0] - pts[1], 0.4), "foam")
            v, f, uv = A.ring_geo(c, (0.9 if wide else 0.5), (1.12 if wide else 0.68), 32, 0.012, 1.0)
            add("OrbitRing", (v, f), "ring", uv, False)
        elif kind == "wake":            # braking: spray where the tail digs in
            t = M["tail"].translation
            back = (Db.to_3x3() @ Vector((-1, 0, 0))).normalized()
            for k in range(7):
                side = Vector((0, rnd.uniform(-0.3, 0.3), 0))
                d = back * rnd.uniform(-0.2, 0.25) + side + Vector((0, 0, rnd.uniform(0.05, 0.4)))
                drops([(Vector((t.x, t.y, 0.03)) + d, rnd.uniform(0.6, 1.2), d + Vector((0, 0, 0.5)))], "water" if k % 2 else "water_soft")
            v, f, uv = A.ring_geo(Vector((t.x, t.y, 0.0)), 0.12, 0.36, 20, 0.012, 0.8)
            add("WakeRing", (v, f), "ring", uv, False)
        elif kind == "rail":            # drifting: spray along the rail that cuts the ground, and off her skimming hand
            sg = 1.0 if arg == "l" else -1.0
            for k in range(8):
                x = -0.7 + 1.25 * k / 7 + rnd.uniform(-0.05, 0.05)
                q = Db @ Vector((x, sg * (model.half_width(x) + 0.03), model.HOVER))
                d = (Db.to_3x3() @ Vector((-0.5, sg * 1.0, 0))).normalized()
                q = Vector((q.x, q.y, max(q.z - 0.05, 0.03))) + d * rnd.uniform(0.02, 0.22) + Vector((0, 0, rnd.uniform(0.02, 0.22)))
                drops([(q, rnd.uniform(0.6, 1.15), d + Vector((0, 0, 0.8)))], "water" if k % 2 else "water_soft")
            h = M["hand.L" if arg == "l" else "hand.R"].translation
            drops([(Vector((h.x, h.y, max(h.z - 0.12, 0.03))) + Vector((rnd.uniform(-0.2, -0.02), rnd.uniform(-0.06, 0.06), rnd.uniform(0.0, 0.12))),
                    rnd.uniform(0.5, 0.9), Vector((-1, 0, 0.6))) for _ in range(4)], "water")
    return objs


def clear_fx(objs):
    for o in objs:
        me = o.data
        bpy.data.objects.remove(o)
        bpy.data.meshes.remove(me)


# ------------------------------------------------------------------------------ sockets ---

SOCKET_NAMES = ("muzzle", "muzzle_l", "muzzle_r", "chest", "head", "bubble", "board", "board_nose", "board_tail")
BUBBLE_OUT = 0.25           # meters from the left muzzle along its barrel to where the Sea Snare bubble forms


def socket_points(R, clip, fr):
    """Armature-space points of SOCKET_NAMES in one baked frame."""
    M = fr["M"]
    muz, aim = {}, {}
    for s in "LR":      # a pistol that is holstered or was dropped: where its muzzle would be in the hand
        bone = f"gun.{s}" if fr["gun"][s] == "hand" else f"hand.{s}"
        muz[s], aim[s] = A.bone_point(R, M, bone, MUZZLE[s]), A.bone_dir(R, M, bone, (1, 0, 0))
    feet = (M["foot.L"].translation + M["foot.R"].translation) / 2
    feet.z = 0.0
    k = fr["sock_k"]
    board = [feet.lerp(q, k) for q in (A.bone_point(R, M, "board", model.DECK_MID), M["nose"].translation, M["tail"].translation)]
    return [muz[clip.fire], muz["L"], muz["R"], A.bone_point(R, M, "chest", model.CHEST_MID), A.bone_point(R, M, "head", HEAD_TOP),
            muz["L"] + aim["L"] * BUBBLE_OUT] + board


def _num(v):
    v = round(v, 1)
    return int(v) if v == int(v) else v


class Projector:
    """Armature-space point -> [x, y, z] in pixels of the rendered frame relative to the anchor (the ground under her,
    as anchor_px): +x right, +y down, z = toward the camera from the depth of the anchor. The model is turned like
    set_direction does."""

    def __init__(self, sc, cam, mdl):
        from bpy_extras.object_utils import world_to_camera_view
        self.w2c, self.sc, self.cam = world_to_camera_view, sc, cam
        bpy.context.view_layer.update()
        self.ax, self.ay = anchor_px(sc, cam)
        self.z0 = world_to_camera_view(sc, cam, Vector((0, 0, 0))).z
        self.k = FRAME_PX / ORTHO
        self.dirs = []
        for d in range(8):
            set_direction(mdl, d)
            bpy.context.view_layer.update()
            self.dirs.append(mdl.root.matrix_world.copy())
        set_direction(mdl, 0)
        bpy.context.view_layer.update()

    def __call__(self, d, p):
        co = self.w2c(self.sc, self.cam, self.dirs[d] @ p)
        return [_num(co.x * FRAME_PX - self.ax), _num((1 - co.y) * FRAME_PX - self.ay), _num((self.z0 - co.z) * self.k)]


def clip_sockets(R, proj, clip, frames=None):
    """Socket data of one clip: {"frames", "d": [per direction: x, y, z of every socket of every frame]}."""
    frames = frames or bake(R, clip)
    pts = [socket_points(R, clip, fr) for fr in frames]
    return {"frames": clip.frames, "d": [[v for f in pts for p in f for v in proj(d, p)] for d in range(8)]}


def sockets_crc(entry):
    """Fingerprint of a clip's poses (its socket points): the manifest keeps the one of the rendered frames, so the
    packer can tell socket data that was baked from other poses."""
    return zlib.crc32(json.dumps(entry["d"], separators=(",", ":")).encode())


def marks(clip):
    return {"fps": clip.fps, "loop": clip.loop, "hit": clip.hit, "land": clip.land, "extra": clip.extra, "form": clip.form}


def refresh_marks(out_dir, clips, crcs):
    """The marks (fps, hit, land, extra: while_moving, speed ...) of the rendered clips in <out_dir>/manifest.json,
    without rendering: a clip whose poses are still the ones of its frames gets the marks it has now, so a change of
    marks only needs `sockets` and the packer. A clip whose poses changed since it was rendered is reported."""
    path = os.path.join(out_dir, "manifest.json")
    if not os.path.exists(path):
        return
    with open(path) as fh:
        man = json.load(fh)
    by_name = {c.name: c for c in clips}
    changed, stale = [], []
    for e in man.get("clips", []):
        clip = by_name.get(e["name"])
        if clip is None or "sockets_crc" not in e:
            continue
        if e["sockets_crc"] != crcs[clip.name] or e["frames"] != clip.frames:
            stale.append(clip.name)
            continue
        new = marks(clip)
        if any(e.get(k) != v for k, v in new.items()):
            e.update(new)
            changed.append(clip.name)
    if changed:
        with open(path + ".tmp", "w") as fh:
            json.dump(man, fh, indent=1)
        os.replace(path + ".tmp", path)
        print("MARKS updated in manifest.json: " + ", ".join(changed), flush=True)
    if stale:
        print("NOTE: the frames in this folder are from other poses, render again: " + ", ".join(stale), flush=True)


def sockets(out_dir):
    """Bake every clip (no rendering) and write <out_dir>/sockets_raw.json, keyed by clip name; also brings the marks
    of the clips rendered into <out_dir> up to date (refresh_marks)."""
    import yareli_clips as C
    sc, cam, mdl = build()
    R = A.RigData(mdl)
    proj = Projector(sc, cam, mdl)
    t0 = time.time()
    lines = []
    crcs = {}
    clips = C.all_clips()
    for clip in clips:
        entry = clip_sockets(R, proj, clip)
        crcs[clip.name] = sockets_crc(entry)
        lines.append(json.dumps(clip.name) + ":" + json.dumps(entry, separators=(",", ":")))
        print(f"SOCKETS {clip.name}: {clip.frames} frames", flush=True)
    head = json.dumps({"version": 1, "names": list(SOCKET_NAMES), "anchor": [proj.ax, proj.ay], "frame": FRAME_PX}, separators=(",", ":"))
    text = head[:-1] + ',"clips":{\n' + ",\n".join(lines) + "\n}}\n"
    json.loads(text)
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, "sockets_raw.json")
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    print(f"WROTE {path}: {len(lines)} clips, {len(text) // 1024} KB in {time.time() - t0:.1f}s", flush=True)
    refresh_marks(out_dir, clips, crcs)


def wanted(clip, names):
    """Whether `names` (clip names, families, "foot", "mounted"; empty = all) selects the clip."""
    return not names or clip.name in names or family(clip.name) in names or ("mounted" if clip.form else "foot") in names


def render_clips(names, out_dir, dirs=range(8), samples=16):
    import yareli_clips as C
    sc, cam, mdl = build()
    try:
        sc.eevee.taa_render_samples = samples
    except AttributeError:
        pass
    R = A.RigData(mdl)
    proj = Projector(sc, cam, mdl)
    every = C.all_clips()
    clips = [c for c in every if wanted(c, names)]
    head = {"anchor": anchor_px(sc, cam), "frame": FRAME_PX, "px_per_m": FRAME_PX / ORTHO}
    current = [c.name for c in every]
    os.makedirs(out_dir, exist_ok=True)
    dirs = list(dirs)
    for clip in clips:
        t0 = time.time()
        frames = bake(R, clip)
        cdir = os.path.join(out_dir, clip_dir(clip.name))
        os.makedirs(cdir, exist_ok=True)
        for d in dirs:
            set_direction(mdl, d)
            render_frames(sc, mdl, R, clip, frames, os.path.join(cdir, f"{d}_##"))
        entry = {"name": clip.name, "dir": os.path.basename(cdir), "frames": clip.frames, **marks(clip),
                 "sockets_crc": sockets_crc(clip_sockets(R, proj, clip, frames))}
        write_manifest(out_dir, head, entry, current)       # after every clip: an interrupted render keeps what it finished
        print(f"CLIP {clip.name}: {clip.frames} frames x {len(dirs)} dirs in {time.time() - t0:.1f}s", flush=True)


def render_frames(sc, mdl, R, clip, frames, path):
    """Render the baked frames as one animation (`path` ends in "##", the frame number): Blender keeps the scene
    between its frames, which is much faster than one still render per frame. A handler poses the rigs and shows
    each frame's effects (all built up front, for the direction the model is turned to)."""
    fx = [build_fx(mdl, R, clip, fr) for fr in frames]
    for objs in fx:
        for o in objs:
            o.hide_render = True
    shown = []

    def pose_frame(scene, *_):
        f = min(max(scene.frame_current, 0), len(frames) - 1)
        apply_frame(mdl, R, frames[f])
        for o in shown:
            o.hide_render = True
        shown[:] = fx[f]
        for o in shown:
            o.hide_render = False

    sc.frame_start, sc.frame_end = 0, len(frames) - 1
    sc.render.filepath = path
    bpy.app.handlers.frame_change_pre.append(pose_frame)
    try:
        bpy.ops.render.render(animation=True)
    finally:
        bpy.app.handlers.frame_change_pre.remove(pose_frame)
        for objs in fx:
            clear_fx(objs)


def write_manifest(out_dir, head, entry, current):
    """Put one rendered clip into <out_dir>/manifest.json. A lock file keeps several render processes that share the
    folder (each with its own clips) from losing each other's entries."""
    path = os.path.join(out_dir, "manifest.json")
    lock = path + ".lock"
    fd = None
    for _ in range(400):
        try:
            fd = os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
            break
        except FileExistsError:
            time.sleep(0.05)            # (a lock left behind by a killed process is ignored after 20 s)
    try:
        old = {}
        if os.path.exists(path):
            with open(path) as fh:
                old = {c["name"]: c for c in json.load(fh).get("clips", [])}
        old[entry["name"]] = entry
        manifest = dict(head)
        manifest["clips"] = [old[n] for n in current if n in old]       # in clip order; clips that no longer exist are dropped
        manifest["all"] = current       # every clip there is: the packer drops animations that are not in here
        with open(path + ".tmp", "w") as fh:
            json.dump(manifest, fh, indent=1)
        os.replace(path + ".tmp", path)
    finally:
        if fd is not None:
            os.close(fd)
        if os.path.exists(lock):
            os.remove(lock)


def portrait(out_png):
    """HD bust for the lobby / HUD portrait (transparent; the packer puts it on its background): a cheerful
    three-quarter view, the right pistol raised beside her cheek, goggles and scarf in full view."""
    import yareli_clips as C
    sc, cam, mdl = build()
    sc.render.resolution_x = sc.render.resolution_y = 384
    sc.eevee.taa_render_samples = 32
    bpy.data.objects["Ground"].hide_render = True
    show_board(mdl, False)
    R = A.RigData(mdl)
    p = A.pose(C.STAND, body=(0, 0, 0), hips=(6, 0, 0), spine=(-2, -2, -2), chest=(-4, -3, -4), neck=(-4, 2, 3), head=(-12, 3, 7),
               shL=(12, 0), handL=(0.12, 0.38, 1.3), aimL=(0.12, 0.22, 0.97), gupL=(0.85, -0.5, 0.1), elbowL=(-0.3, 1, -0.5),
               handR=(0.06, -0.25, 0.84), aimR=(0.5, -0.3, -0.8), wind=(-2.2, -3.4, 0.9))
    sim = A.Sim(R)
    M = A.solve(R, p)
    for k in range(260):
        sim.step(M, 1 / 160, p["wind"], k / 20.0)
    sim.apply(M)
    for name, m in A.to_basis(R, M).items():
        R.owner[name].pose.bones[name].matrix_basis = m
    mdl.root.rotation_euler = (0, 0, math.radians(-58))
    t = math.radians(78)
    target = Vector((0.075, 0, 1.415))
    cam.rotation_euler = (t, 0, 0)
    cam.location = target + Vector((0, -10 * math.sin(t), 10 * math.cos(t)))
    cam.data.ortho_scale = 0.78
    render_to(sc, out_png)


def aim_report():
    """Where the attack clips aim in their hit frame: the barrel and the chest -> muzzle line in rig space, and that
    line as it is drawn in sheet row 0 (pixels, clockwise positive, the camera's vertical foreshortening undone:
    "flat" divides the screen's y by cos(tilt), "true" uses the depth of the two sockets as well)."""
    import yareli_clips as C
    sc, cam, mdl = build()
    R = A.RigData(mdl)
    proj = Projector(sc, cam, mdl)
    tilt = math.radians(CAM_TILT)
    want = {"attack": 0, "attack#1": 0, "mounted:attack": 0, "mounted:attack#1": 0, "mounted:attack#2": 45, "mounted:attack#3": 90,
            "mounted:attack#4": 135, "mounted:attack#5": 180, "mounted:attack#6": -135, "mounted:attack#7": -90, "mounted:attack#8": -45}
    print("AIM clip               pistol want | barrel(rig cw) pitch | chest->muzzle(rig cw) | row0 flat  true | error")
    worst = 0.0
    for clip in C.all_clips():
        if clip.name not in want:
            continue
        fr = bake(R, clip)[clip.hit]
        pts = socket_points(R, clip, fr)
        muz, chest = pts[0], pts[3]
        barrel = A.bone_dir(R, fr["M"], f"gun.{clip.fire}", (1, 0, 0))
        m, c = proj(0, muz), proj(0, chest)
        dx, dy, dz = m[0] - c[0], m[1] - c[1], m[2] - c[2]
        flat = math.degrees(math.atan2(dy / math.cos(tilt), dx))
        true = math.degrees(math.atan2(dz * math.sin(tilt) + dy * math.cos(tilt), dx))
        b_cw = -math.degrees(math.atan2(barrel.y, barrel.x))
        l_cw = -math.degrees(math.atan2(muz.y - chest.y, muz.x - chest.x))
        err = max(abs((v - want[clip.name] + 180) % 360 - 180) for v in (b_cw, l_cw, flat, true))
        worst = max(worst, err)
        print(f"AIM {clip.name:<18} {clip.fire}  {want[clip.name]:>5} | {b_cw:>8.1f} {math.degrees(math.asin(max(-1, min(1, barrel.z)))):>9.1f} |"
              f" {l_cw:>12.1f}          | {flat:>7.1f} {true:>6.1f} | {err:.1f}   (muzzle {math.hypot(dx, dy):.0f} px from the chest)")
    print(f"AIM worst error {worst:.1f} degrees")


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if len(argv) > 1:
        argv[1] = os.path.abspath(argv[1])          # Blender resolves a relative output path against the drive, not the cwd
    if argv and argv[0] == "preview":
        preview(argv[1], float(argv[2]) if len(argv) > 2 else 1.0)
    elif argv and argv[0] == "portrait":
        portrait(argv[1])
    elif argv and argv[0] == "aim":
        aim_report()
    elif argv and argv[0] == "sockets":
        sockets(argv[1])
    elif argv and argv[0] == "clips":
        # clips <out_dir> <name,name|all> [dirs e.g. 0,2,5] [samples]
        names = [] if argv[2] == "all" else argv[2].split(",")
        dirs = [int(x) for x in argv[3].split(",")] if len(argv) > 3 else range(8)
        samples = int(argv[4]) if len(argv) > 4 else 16
        render_clips(names, argv[1], dirs, samples)
