"""Scene setup (camera, light, ground shadow), sprite rendering and the .blend export for Link.

    blender -b --factory-startup -P link_render.py -- preview <out_dir>
            rest pose + stance in 8 directions, face close-ups
    blender -b --factory-startup -P link_render.py -- gadgets <out_dir>
            Link holding each gadget prop in a test pose (prop design review)
    blender -b --factory-startup -P link_render.py -- clips <out_dir> <all|name,name> [directions] [samples]
            render clips to <out_dir>/<clip>/<dir>_<frame>.png and update <out_dir>/manifest.json
    blender -b --factory-startup -P link_render.py -- blend <file.blend> [all|name,name]
            save the rigged model with every clip baked into a named Action
    blender -b --factory-startup -P link_render.py -- sockets <out.json> [all|name,name]
            bake only (no rendering): socket points of every frame/direction -> ../sockets.json (CONTRACT §7)
    blender -b --factory-startup -P link_render.py -- meta <out.json> [all|name,name]
            clip metadata (frames, fps, marks, extra) for `link_sheets.py marks` (no rendering)
then `python link_sheets.py <out_dir> ..` packs the sheets and writes ../sprite.json.

Same camera, ortho scale (74.667 px per meter), lighting and ground shadow as
characters/clorinde/art/clorinde_render.py, so every champion shares one scale and look.
The model is in link_model.py, the pose solver / cloth in link_anim.py and the clips in link_clips.py.
"""
import json
import math
import os
import sys
import time

import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import link_anim as A  # noqa: E402
import link_model as model  # noqa: E402

FRAME_PX = 384
PX_PER_M = 74.667 * 1.1         # Clorinde's 74.667 px per meter, x1.1 so Link reads ~120 px feet-to-cap; sheets shown at scale 1.0
ORTHO = FRAME_PX / PX_PER_M
CAM_TARGET = Vector((0, 0, 0.85))
CAM_TILT = 48.0          # degrees from straight down (about 42 degrees above the ground)
PILLAR_TOP = 0.67        # half size (m) of the ice pillar's top face: the ground shadow is clipped to it when perched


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
    sc.render.fps = 24
    try:
        sc.eevee.taa_render_samples = 16
    except AttributeError:
        pass
    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.45, 0.45, 0.55, 1)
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
    em.inputs[0].default_value = (0.02, 0.01, 0.04, 1)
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
    sc = reset_scene()
    cam = setup_camera(sc)
    setup_ground(sc)
    rig, parts, props = model.build_all()
    ground = bpy.data.collections.new("GroundOnly")
    sc.collection.children.link(ground)
    g = bpy.data.objects["Ground"]
    for c in list(g.users_collection):
        c.objects.unlink(g)
    ground.objects.link(g)
    bpy.data.objects["Key"].light_linking.receiver_collection = model.COLLECTION
    bpy.data.objects["ShadowSun"].light_linking.receiver_collection = ground
    show_props(props, model.DEFAULT_SHOWN)
    return sc, cam, rig, parts, props


def show_props(props, shown):
    for grp, objs in props.items():
        if grp == "body":
            continue
        for o in objs:
            o.hide_render = grp not in shown
            o.hide_viewport = grp not in shown


def anchor_px(sc, cam):
    """Pixel of the world origin (the character's feet) in the frame."""
    from bpy_extras.object_utils import world_to_camera_view
    co = world_to_camera_view(sc, cam, Vector((0, 0, 0)))
    return round(co.x * FRAME_PX, 1), round((1 - co.y) * FRAME_PX, 1)


def render_to(sc, path):
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def set_direction(rig, d):
    """Row d of the sheet: 0 faces screen-right, then clockwise (1 = down-right, 2 = down ...)."""
    rig.rotation_euler = (0, 0, math.radians(-45 * d))


def set_ground(mode):
    """The baked ground shadow: "ground" (everywhere), "pillar" (only on the ice pillar's top face, when he
    stands on it) or "none" (airborne: the engine draws its own shadow while it lifts the sprite)."""
    g = bpy.data.objects["Ground"]
    g.hide_render = mode == "none"
    k = PILLAR_TOP / 3.0 if mode == "pillar" else 1.0
    g.scale = (k, k, 1.0)


# ------------------------------------------------------------------------- baking clips ---

SUB = 8                 # simulation substeps per frame
SETTLE = 3              # one-shots: frames over which the spring parts ease back to rest at the end


def bake(R, clip):
    """Per frame: {"basis": pose bases, "M": armature-space matrices, "shown": visible prop groups,
    "ground": shadow mode, "f"}. Loops run three times so the cloth settles into the cycle; with
    loop_from the intro is recorded from the first pass and the loop part from the last one."""
    sim = A.Sim(R)
    dt = 1.0 / (clip.fps * SUB)

    def at(t):
        p = clip.pose_at(t)
        return A.solve(R, p), p
    if clip.pre is not None:
        # settle the cloth in the previous pose, then snap into the first key over two frames so it whips along
        M = A.solve(R, clip.pre)
        for _ in range(SUB * 10):
            sim.step(M, dt, clip.pre["wind"])
        p0 = clip.pose_at(0.0)
        n = SUB * 2
        for k in range(n):
            u = (k + 1) / n
            u = u * u * (3 - 2 * u)
            pp = {key: A._lerp(clip.pre[key], p0[key], u) for key in p0}
            sim.step(A.solve(R, pp), dt, pp["wind"])
    else:
        M, p = at(0.0)
        for _ in range(SUB * 12):
            sim.step(M, dt, p["wind"])
    lf = clip.loop_from
    span = clip.frames - lf
    total = (lf + 3 * span) if clip.loop else clip.frames
    out = {}
    warn = {}
    T = 0.0
    for gidx in range(total):
        if gidx > 0:
            for _ in range(SUB):
                T += 1.0 / SUB
                M, p = at(T)
                sim.step(M, dt, p["wind"])
        if gidx < lf:
            f = gidx
        elif gidx >= total - span:
            f = lf + (gidx - lf) % span
        else:
            continue
        R.warn.clear()
        M, p = at(float(gidx))
        if f in clip.over:
            p = A.pose(p, **clip.over[f])
            M = A.solve(R, p)
        if R.warn:
            warn[f] = sorted(set(R.warn))
        st = 0.0
        if not clip.loop and f > clip.frames - 1 - SETTLE:     # spring parts ease to rest at the end of one-shots
            u = (f - (clip.frames - 1 - SETTLE)) / SETTLE
            st = u * u * (3 - 2 * u)
        sim.apply(M, p, st)
        out[f] = {"basis": A.to_basis(R, M), "M": {k: m.copy() for k, m in M.items()}, "shown": clip.shown(f), "ground": clip.ground_at(f),
                  "f": f}
    if warn:
        print(f"IK WARNING {clip.name}: out of reach " + ", ".join(f"{f}:{'/'.join(v)}" for f, v in sorted(warn.items())), flush=True)
    return [out[f] for f in range(clip.frames)]


def apply_frame(rig, props, fr):
    for name, m in fr["basis"].items():
        rig.pose.bones[name].matrix_basis = m
    show_props(props, fr["shown"])
    set_ground(fr.get("ground", "ground"))


def select_clips(C, names):
    """Clips by name ("attack" = all its variants) or batch name (link_clips.BATCHES); [] = all.
    A leading "=" on the first name means exact names only (used by link_build.py)."""
    exact = bool(names) and names[0].startswith("=")
    if exact:
        names = [names[0][1:]] + list(names[1:])
        return [c for c in C.all_clips() if c.name in names]
    want = set()
    for n in names:
        want.update(C.BATCHES.get(n, [n]))
    return [c for c in C.all_clips() if not want or c.name in want or c.name.split("#")[0] in want]


def check(names):
    """Bake clips without rendering: catches errors and IK targets out of reach."""
    import link_clips as C
    sc, cam, rig, parts, props = build()
    R = A.RigData(rig)
    for clip in select_clips(C, names):
        t0 = time.time()
        frames = bake(R, clip)
        print(f"BAKED {clip.name}: {len(frames)} frames in {time.time() - t0:.2f}s", flush=True)


# ------------------------------------------------------------------------------ sockets ---

SOCKET_NAMES = ("sword_tip", "sword_base", "hand_sword", "hand_item", "item_tip", "shield", "bow", "head", "chest")
BLADE_SUB = 4           # blade samples per frame


def socket_points(R, M, shown, P):
    """Armature-space points of SOCKET_NAMES for one solved frame (CONTRACT §7). P = model.socket_points()."""
    def at(key):
        bone, q = P[key]
        return A.bone_point(R, M, bone, q)
    hand_item = at("hand_item")
    item = next((A.bone_point(R, M, "item.R", model.PROP_POINTS[g]) for g in model.ITEM_TIP_ORDER if g in shown), hand_item)
    bow = at("arrow_tip") if "arrow" in shown else hand_item       # the bow's grip is the right grip
    return [at("sword_tip"), at("sword_base"), at("hand_sword"), hand_item, item, at("shield"), bow, at("head"), at("chest")]


class Projector:
    """Armature-space point -> [x, y, z] sprite pixels relative to the anchor (the projected origin, as
    anchor_px): +x right, +y down, z = toward the camera. The rig turns per direction like set_direction."""

    def __init__(self, sc, cam, rig):
        from bpy_extras.object_utils import world_to_camera_view
        self.w2c, self.sc, self.cam = world_to_camera_view, sc, cam
        self.ax, self.ay = anchor_px(sc, cam)
        self.z0 = world_to_camera_view(sc, cam, Vector((0, 0, 0))).z
        self.k = FRAME_PX / ORTHO
        self.dirs = []
        for d in range(8):
            set_direction(rig, d)
            bpy.context.view_layer.update()
            self.dirs.append(rig.matrix_world.copy())
        set_direction(rig, 0)

    def __call__(self, d, p):
        co = self.w2c(self.sc, self.cam, self.dirs[d] @ p)
        return [round(co.x * FRAME_PX - self.ax), round((1 - co.y) * FRAME_PX - self.ay), round((self.z0 - co.z) * self.k)]


def clip_sockets(R, proj, clip, P):
    """sockets.json entry of one clip: every frame of the bake, plus the dense blade path if the clip has one."""
    frames = bake(R, clip)
    pts = [socket_points(R, fr["M"], fr["shown"], P) for fr in frames]
    # the Light Arrow leaves `bow` on the release (hit) frame: there it is the nocked arrow's tip of the frame before
    h, ib = clip.hit, SOCKET_NAMES.index("bow")
    if h is not None and 0 < h < clip.frames and "arrow" in frames[h - 1]["shown"] and "arrow" not in frames[h]["shown"] \
            and "bow" in frames[h]["shown"]:
        pts[h][ib] = pts[h - 1][ib]
    entry = {"frames": clip.frames, "d": [[v for f in pts for p in f for v in proj(d, p)] for d in range(8)]}
    if clip.blade:
        a, b = clip.blade
        tip, base = P["sword_tip"][1], P["sword_base"][1]
        samples = []
        for i in range((b - a) * BLADE_SUB + 1):
            t = a + i / BLADE_SUB
            p = clip.pose_at(t)
            if i % BLADE_SUB == 0 and round(t) in clip.over:        # whole frames exactly as baked
                p = A.pose(p, **clip.over[round(t)])
            M = A.solve(R, p)
            samples.append((A.bone_point(R, M, "sword", tip), A.bone_point(R, M, "sword", base)))
        entry["blade"] = {"sub": BLADE_SUB, "from": a, "to": b,
                          "d": [[v for q in samples for p in q for v in proj(d, p)] for d in range(8)]}
    return entry


def write_sockets(path, clips_out, order):
    """Merge into an existing file (partial rebuilds), contract order, one compact line per clip."""
    old = {}
    if os.path.exists(path):
        with open(path) as fh:
            old = json.load(fh).get("clips", {})
    old.update(clips_out)
    names = [n for n in order if n in old]
    head = json.dumps({"version": 1, "names": list(SOCKET_NAMES)})
    lines = [head[:-1] + ', "clips": {']
    for i, n in enumerate(names):
        lines.append(" " + json.dumps(n) + ": " + json.dumps(old[n], separators=(",", ":")) + ("," if i < len(names) - 1 else ""))
    lines.append("}}")
    text = "\n".join(lines) + "\n"
    json.loads(text)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write(text)
    return len(names), len(text)


def sockets(out_path, names):
    """Bake (no rendering) and write the socket file (CONTRACT §7) for the selected clips."""
    import link_clips as C
    sc, cam, rig, parts, props = build()
    R = A.RigData(rig)
    proj = Projector(sc, cam, rig)
    P = model.socket_points()
    out = {}
    t0 = time.time()
    for clip in select_clips(C, names):
        out[clip.name] = clip_sockets(R, proj, clip, P)
        print(f"SOCKETS {clip.name}: {clip.frames} frames" + (f", blade {clip.blade[0]}-{clip.blade[1]}" if clip.blade else ""), flush=True)
        for line in reach_report(clip, out[clip.name]):
            print(line, flush=True)
    n, size = write_sockets(out_path, out, [c.name for c in C.all_clips()])
    print(f"WROTE {out_path}: {n} clips, {size / 1024:.0f} KB in {time.time() - t0:.0f}s", flush=True)


# the engine's facing per sheet row (screen, y down) and the unit position in anchor coordinates
FACING = ((1, 0), (0.7071, 0.7071), (0, 1), (-0.7071, 0.7071), (-1, 0), (-0.7071, -0.7071), (0, -1), (0.7071, -0.7071))
UNIT = (0, -49)


def reach_report(clip, entry):
    """REACH: the hit frame's blade tip relative to the unit position, along the row's facing (the engine's
    measure); RING: the farthest tip from the unit position over the blade path (spins)."""
    N = len(SOCKET_NAMES)
    lines = []
    if clip.hit is not None and clip.blade:
        o = clip.hit * N * 3
        r = [round((entry["d"][d][o] - UNIT[0]) * FACING[d][0] + (entry["d"][d][o + 1] - UNIT[1]) * FACING[d][1]) for d in range(8)]
        lines.append(f"REACH {clip.name} f{clip.hit}: " + " ".join(f"d{d}:{v}" for d, v in enumerate(r)))
    if clip.blade:
        ring = []
        for d in range(8):
            b = entry["blade"]["d"][d]
            ring.append(round(max(math.hypot(b[i] - UNIT[0], b[i + 1] - UNIT[1]) for i in range(0, len(b), 6))))
        lines.append(f"RING {clip.name} f{clip.blade[0]}-{clip.blade[1]}: " + " ".join(f"d{d}:{v}" for d, v in enumerate(ring)))
    return lines


def meta(out_path, names):
    """Clip metadata as in the render manifest (frames, fps, marks, extra) without rendering, for
    `link_sheets.py marks` (updates the marks in sprite.json in place, no repack)."""
    import link_clips as C
    clips = [{"name": c.name, "frames": c.frames, "fps": c.fps, "loop": c.loop, "hit": c.hit, "land": c.land, "extra": c.extra,
              "stride": c.stride} for c in select_clips(C, names)]
    with open(out_path, "w") as fh:
        json.dump({"clips": clips}, fh, indent=1)
    print(f"WROTE {out_path}: {len(clips)} clips")


def render_clips(names, out_dir, dirs=range(8), samples=16):
    import link_clips as C
    sc, cam, rig, parts, props = build()
    try:
        sc.eevee.taa_render_samples = samples
    except AttributeError:
        pass
    R = A.RigData(rig)
    clips = select_clips(C, names)
    manifest = {"anchor": anchor_px(sc, cam), "frame": FRAME_PX, "px_per_m": FRAME_PX / ORTHO, "clips": []}
    for clip in clips:
        t0 = time.time()
        frames = bake(R, clip)
        cdir = os.path.join(out_dir, clip_dir(clip.name))
        os.makedirs(cdir, exist_ok=True)
        for d in dirs:
            set_direction(rig, d)
            for f, fr in enumerate(frames):
                apply_frame(rig, props, fr)
                render_to(sc, os.path.join(cdir, f"{d}_{f:02d}.png"))
        manifest["clips"].append({"name": clip.name, "dir": os.path.basename(cdir), "frames": clip.frames, "fps": clip.fps,
                                  "loop": clip.loop, "hit": clip.hit, "land": clip.land, "extra": clip.extra, "stride": clip.stride})
        print(f"CLIP {clip.name}: {clip.frames} frames x {len(list(dirs))} dirs in {time.time() - t0:.1f}s", flush=True)
    write_manifest(out_dir, manifest, [c.name for c in C.all_clips()])


def clip_dir(name):
    return name.replace("@", "_at_").replace("#", "_v")


def write_manifest(out_dir, manifest, current):
    """Merge into an existing manifest (parallel renders of different clips share one folder)."""
    path = os.path.join(out_dir, "manifest.json")
    lock = path + ".lock"
    for _ in range(200):
        try:
            fd = os.open(lock, os.O_CREAT | os.O_EXCL)
            os.close(fd)
            break
        except FileExistsError:
            time.sleep(0.1)
    try:
        old = {}
        if os.path.exists(path):
            with open(path) as fh:
                old = {c["name"]: c for c in json.load(fh).get("clips", [])}
        for c in manifest["clips"]:
            old[c["name"]] = c
        manifest["clips"] = [old[n] for n in current if n in old]      # contract order, drop clips that no longer exist
        with open(path, "w") as fh:
            json.dump(manifest, fh, indent=1)
    finally:
        if os.path.exists(lock):
            os.remove(lock)


# ------------------------------------------------------------------------------ previews ---

def settle_pose(R, rig, p, steps=240):
    sim = A.Sim(R)
    M = A.solve(R, p)
    for _ in range(steps):
        sim.step(M, 1 / 160, p["wind"])
    sim.apply(M, p)
    for name, m in A.to_basis(R, M).items():
        rig.pose.bones[name].matrix_basis = m


def gadgets(out_dir, dirs=(1, 3)):
    """Link holding each gadget prop in a simple test pose (prop design review)."""
    import link_clips as C
    sc, cam, rig, parts, props = build()
    R = A.RigData(rig)
    os.makedirs(out_dir, exist_ok=True)
    b = C.STANCE
    tests = [
        ("slate", A.pose(b, handR=(0.3, -0.06, 1.36), aimR=(0.0, 1.0, 0.0), elbowR=(-0.3, -1, -0.6), shieldN=A.norm((-0.2, -1, -0.5))),
         {"slate": 1, "slate_hip": 0}),
        ("bomb", A.pose(b, handR=(-0.02, -0.2, 1.56), aimR=(1.0, 0.0, 0.0), elbowR=(-0.2, -1, 0.2), shieldN=A.norm((-0.5, -1, 0.0))),
         {"bomb": 1}),
        ("boomerang", A.pose(b, handR=(0.08, -0.36, 1.08), aimR=A.norm((1.0, 0.2, 0.1)), elbowR=(-0.5, -1, -0.3),
                             shieldN=A.norm((0.0, -0.4, -1.0))), {"boomerang": 1}),
        ("hookshot", A.pose(b, handR=(0.48, -0.12, 1.24), aimR=(0.0, 0.0, 1.0), elbowR=(-0.3, -1, -0.4), shieldN=A.norm((0.0, -0.5, -1.0))),
         {"hookshot": 1}),
        ("bottle", A.pose(b, handR=(0.3, -0.06, 1.3), aimR=(0.0, 0.0, 1.0), elbowR=(-0.3, -1, -0.5), shieldN=A.norm((-0.2, -1, -0.3))),
         {"bottle": 1}),
        ("ocarina", A.pose(b, handR=(0.2, -0.04, 1.42), aimR=A.norm((-0.4, 1.0, 0.1)), elbowR=(-0.3, -1, -0.6),
                           handL=(0.2, 0.06, 1.38), aimL=(0.0, -1.0, 0.0), elbowL=(-0.3, 1, -0.6), swordback=1.0, shieldback=1.0),
         {"ocarina": 1}),
        ("bow", A.pose(b, chest=(-20, 2, 0), head=(14, -2, 0), handR=(0.52, -0.16, 1.3), aimR=(0.0, 0.0, 1.0), elbowR=(-0.2, -1, -0.3),
                       handL=(0.02, -0.06, 1.33), aimL=(1.0, 0.0, 0.0), elbowL=(-0.4, 1, 0.1), swordback=1.0, shieldback=1.0),
         {"bow": 1, "arrow": 1}),
    ]
    for name, p, change in tests:
        shown = set(model.DEFAULT_SHOWN)
        for g, v in change.items():
            (shown.add if v else shown.discard)(g)
        settle_pose(R, rig, p)
        show_props(props, shown)
        for d in dirs:
            set_direction(rig, d)
            render_to(sc, os.path.join(out_dir, f"g_{name}_{d}.png"))


def preview(out_dir):
    import link_clips as C
    sc, cam, rig, parts, props = build()
    os.makedirs(out_dir, exist_ok=True)
    for d in range(8):
        set_direction(rig, d)
        render_to(sc, os.path.join(out_dir, f"rest{d}.png"))
    R = A.RigData(rig)
    settle_pose(R, rig, C.STANCE)
    for d in range(8):
        set_direction(rig, d)
        render_to(sc, os.path.join(out_dir, f"stance{d}.png"))
    cam.data.ortho_scale = 0.8
    cam.location += Vector((0, 0, 1.56)) - CAM_TARGET
    for d in (1, 2, 3, 5, 6):
        set_direction(rig, d)
        render_to(sc, os.path.join(out_dir, f"face{d}.png"))
    print("ANCHOR", anchor_px(sc, cam))


# ----------------------------------------------------------------------------- .blend ---

def _fcurves(act):
    try:
        from bpy_extras import anim_utils
        cb = anim_utils.action_get_channelbag_for_slot(act, act.slots[0])
        return list(cb.fcurves)
    except Exception:
        return list(act.fcurves)


def save_blend(path, names):
    """The rigged, render-ready model with every clip baked (pose solver + cloth simulation) into a
    named Action. Prop visibility is keyed as custom properties on the rig (show_<group>) that drive
    the props' visibility, so scrubbing an Action shows the right gadgets."""
    import link_clips as C
    sc, cam, rig, parts, props = build()
    R = A.RigData(rig)
    groups = [g for g in props if g != "body"]
    for g in groups:
        rig[f"show_{g}"] = 1 if g in model.DEFAULT_SHOWN else 0
        for o in props[g]:
            for prop in ("hide_render", "hide_viewport"):
                fc = o.driver_add(prop)
                drv = fc.driver
                drv.type = "SCRIPTED"
                v = drv.variables.new()
                v.name = "v"
                v.type = "SINGLE_PROP"
                v.targets[0].id = rig
                v.targets[0].data_path = f'["show_{g}"]'
                drv.expression = "v < 0.5"
    rig.animation_data_create()
    clips = select_clips(C, names)
    first = None
    for clip in clips:
        frames = bake(R, clip)
        act = bpy.data.actions.new(clip.name)
        act.use_fake_user = True
        rig.animation_data.action = act
        for f, fr in enumerate(frames):
            for name, m in fr["basis"].items():
                pb = rig.pose.bones[name]
                pb.matrix_basis = m
                pb.keyframe_insert("location", frame=f, group=name)
                pb.keyframe_insert("rotation_quaternion", frame=f, group=name)
                if name in ("eyes", "mouth"):
                    pb.keyframe_insert("scale", frame=f, group=name)
            for g in groups:
                rig[f"show_{g}"] = 1 if g in fr["shown"] else 0
                rig.keyframe_insert(f'["show_{g}"]', frame=f, group="props")
        for fc in _fcurves(act):
            const = fc.data_path.startswith('["show_')
            for kp in fc.keyframe_points:
                kp.interpolation = "CONSTANT" if const else "LINEAR"
        act.use_frame_range = True
        act.frame_start, act.frame_end = 0, clip.frames - 1
        act.use_cyclic = bool(clip.loop)
        act["fps"] = clip.fps
        act["loop"] = int(bool(clip.loop))
        if clip.hit is not None:
            act["hit"] = clip.hit
        if clip.land is not None:
            act["land"] = clip.land
        for k, v in (clip.extra or {}).items():
            if isinstance(v, (int, float, str)):
                act[k] = v
        first = first or act
        print(f"ACTION {clip.name}: {clip.frames} frames", flush=True)
    rig.animation_data.action = first
    sc.frame_start, sc.frame_end = 0, int(first.frame_end) if first else 0
    sc.frame_set(0)
    sc.render.fps = clips[0].fps if clips else 24
    bpy.context.preferences.filepaths.save_version = 0         # no .blend1 backup next to the deliverable
    bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)
    print("SAVED", path)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    if argv and argv[0] == "preview":
        preview(argv[1])
    elif argv and argv[0] == "gadgets":
        gadgets(argv[1])
    elif argv and argv[0] == "check":
        check([] if len(argv) < 2 or argv[1] == "all" else argv[1].split(","))
    elif argv and argv[0] == "list":
        import link_clips as C
        for c in select_clips(C, [] if len(argv) < 2 or argv[1] == "all" else argv[1].split(",")):
            print("CLIPINFO", c.name, c.frames)
    elif argv and argv[0] == "clips":
        # clips <out_dir> <name,name|batch|all> [dirs e.g. 1,2,3] [samples]
        names = [] if argv[2] == "all" else argv[2].split(",")
        dirs = [int(x) for x in argv[3].split(",")] if len(argv) > 3 else range(8)
        samples = int(argv[4]) if len(argv) > 4 else 16
        render_clips(names, argv[1], dirs, samples)
    elif argv and argv[0] == "blend":
        names = [] if len(argv) < 3 or argv[2] == "all" else argv[2].split(",")
        save_blend(argv[1], names)
    elif argv and argv[0] == "sockets":
        # sockets <out.json> [name,name|batch|all]
        sockets(argv[1], [] if len(argv) < 3 or argv[2] == "all" else argv[2].split(","))
    elif argv and argv[0] == "meta":
        meta(argv[1], [] if len(argv) < 3 or argv[2] == "all" else argv[2].split(","))
