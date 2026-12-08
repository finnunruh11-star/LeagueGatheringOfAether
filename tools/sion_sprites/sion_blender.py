"""Renders Sion from his rigged, animated model (sion.glb) as 8-direction sprite frames (same camera and light
as G., Ava and Sir Bonk).

  blender -b --factory-startup --python tools/sion_sprites/sion_blender.py -- <sion.glb> <out dir> <sion|preview|probe> [name,name...]

`sion` renders the sheets listed in clips.py (or only the named ones) to <out dir>/sion/<clip>/d<dir>_f<frame>.png
(512 px) plus clip.json (frame count and speed); tools/sion_sprites/pack.py packs them into characters/sion.
`preview` renders 6 frames of each named clip facing down-right, and idle in all 8 directions, to <out dir>/preview.
`probe` prints, key by key, how high and fast the axe head and the faster fist move through the named model
animations (default: the attacks and spells) - where an attack lands, for the "hit" marks in clips.py.

The model's materials are unlit; here its texture is lit like the hand-built characters. The axe is split off the
mesh so it can be hidden where the model's own visibility events hide it (Death, Passive_*).
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SPRITE_LIB = True
_src = open(os.path.join(HERE, "..", "ava_sprites", "ava_blender.py"), encoding="utf-8").read()
exec(compile(_src, "ava_blender.py", "exec"))    # scene, camera, light and render helpers

import bpy  # noqa: E402

sys.path.insert(0, HERE)
from clips import CLIPS, clip  # noqa: E402

GLB = argv[0] if argv else os.path.join(HERE, "..", "..", "sion.glb")
OUT = argv[1] if len(argv) > 1 else os.path.join(os.environ.get("TEMP", "/tmp"), "sion_render")
WHAT = argv[2] if len(argv) > 2 else "preview"
ONLY = [a for a in argv[3].split(",") if a] if len(argv) > 3 else []

RES = 512
ORTHO["sion"] = 8.8      # meters across the frame (about G.'s pixels per meter): his raised axe reaches high above him
KEYS = 24.0              # the model's animations are keyed at 24 per second
PROBE = ["Attack1", "Attack2", "Attack3", "Spell1_Chrg", "Spell1_Hit1", "Spell1_Hit2", "Spell2_B", "Spell3",
         "Spell4_Hit", "Passive_Attack1", "Passive_Attack2"]

M = {}   # "arm": the armature, "body" / "axe": the two parts of the mesh


def load_model():
    bpy.ops.import_scene.gltf(filepath=os.path.abspath(GLB))
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    arm.rotation_mode = "XYZ"    # the importer leaves it on quaternions, which rotation_euler doesn't turn
    mesh = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent == arm)
    # The importer's bone display shape.
    for o in [o for o in bpy.data.objects if o.type == "MESH" and o.parent is None and not o.is_shadow_catcher]:
        bpy.data.objects.remove(o, do_unlink=True)
    ad = arm.animation_data
    for t in list(ad.nla_tracks):
        ad.nla_tracks.remove(t)
    tex = None
    for m in mesh.data.materials:
        for n in m.node_tree.nodes:
            if n.type == "TEX_IMAGE":
                tex = n.image
    # The painted texture is the base colour, with a little of it glowing so the shaded side keeps its detail.
    mat = bpy.data.materials.new("sion")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    img = nt.nodes.new("ShaderNodeTexImage")
    img.image = tex
    nt.links.new(img.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(img.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 0.22
    bsdf.inputs["Roughness"].default_value = 0.62
    bsdf.inputs["Specular IOR Level"].default_value = 0.35
    names = [m.name for m in mesh.data.materials]
    weapon = names.index("Weapon") if "Weapon" in names else -1
    for i in range(len(mesh.data.materials)):
        mesh.data.materials[i] = mat
    axe = None
    if weapon >= 0:
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = mesh
        mesh.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="DESELECT")
        bpy.ops.object.mode_set(mode="OBJECT")
        for p in mesh.data.polygons:
            p.select = p.material_index == weapon
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.separate(type="SELECTED")
        bpy.ops.object.mode_set(mode="OBJECT")
        axe = next(o for o in bpy.context.selected_objects if o != mesh)
    for o in [mesh, axe]:
        if o is not None:
            bpy.ops.object.select_all(action="DESELECT")
            bpy.context.view_layer.objects.active = o
            o.select_set(True)
            bpy.ops.object.shade_smooth()
    M.update({"arm": arm, "body": mesh, "axe": axe})


def pose(anim, t, y, axe):
    """The model `t` seconds into `anim`, facing `y` (the sprite helpers' yaw; the model faces -Y like theirs)."""
    arm = M["arm"]
    act = bpy.data.actions[anim]
    if arm.animation_data.action != act:
        arm.animation_data.action = act
    f = act.frame_range[0] + t * KEYS
    bpy.context.scene.frame_set(int(math.floor(f)), subframe=f - math.floor(f))
    arm.rotation_euler = (0.0, 0.0, y)
    if M["axe"] is not None:
        M["axe"].hide_render = not axe


def length(anim):
    act = bpy.data.actions[anim]
    return (act.frame_range[1] - act.frame_range[0]) / KEYS


def times(name):
    """The model times of a sheet's frames, and the speed its frames play at in the game."""
    c = clip(name)
    a = c["t0"]
    b = min(length(c["anim"]), c["t1"]) if c["t1"] is not None else length(c["anim"])
    n = c["frames"]
    steps = n if c["loop"] else max(n - 1, 1)
    ts = [a + (b - a) * f / steps for f in range(n)]
    return ts, steps / (b - a) * c["rate"]


def probe():
    arm = M["arm"]
    tip = "Buffbone_Glb_Weapon_1" if "Buffbone_Glb_Weapon_1" in arm.pose.bones else "Weapon"
    bones = [tip, "R_Hand", "L_Hand"]
    for anim in ONLY or PROBE:
        if anim not in bpy.data.actions:
            print("PROBE missing", anim)
            continue
        prev = None
        rows = []
        k = 0
        while k / KEYS <= length(anim) + 1e-6:
            t = k / KEYS
            pose(anim, t, 0.0, True)
            bpy.context.view_layer.update()
            p = [arm.matrix_world @ arm.pose.bones[n].head for n in bones]
            v = [(q - r).length * KEYS for q, r in zip(p, prev)] if prev is not None else [0.0] * 3
            rows.append("%4.2f z%5.2f v%4.1f h%4.1f" % (t, p[0].z, v[0], max(v[1], v[2])))
            prev = [q.copy() for q in p]
            k += 1
        print("PROBE", anim, "%.3fs" % length(anim), " | ".join(rows))


def render_clips():
    for name in CLIPS:
        if ONLY and name not in ONLY:
            continue
        c = clip(name)
        d_out = os.path.join(OUT, "sion", name)
        os.makedirs(d_out, exist_ok=True)
        ts, fps = times(name)
        for d in range(DIRS):
            for f, t in enumerate(ts):
                pose(c["anim"], t, yaw(d), c["axe"])
                render_to(os.path.join(d_out, "d%d_f%02d.png" % (d, f)))
        with open(os.path.join(d_out, "clip.json"), "w", encoding="utf-8") as fh:
            json.dump({"frames": len(ts), "fps": round(fps, 2)}, fh)
        print("RENDERED", name, len(ts), "frames x", DIRS, "at %.2f fps" % fps)


def preview():
    out = os.path.join(OUT, "preview")
    os.makedirs(out, exist_ok=True)
    c = clip("idle")
    for d in range(DIRS):
        pose(c["anim"], 0.0, yaw(d), True)
        render_to(os.path.join(out, "dirs_d%d.png" % d))
    for name in ONLY:
        c = clip(name)
        ts, _fps = times(name)
        n = len(ts)
        for f in sorted({round(i * (n - 1) / 5) for i in range(6)}):
            pose(c["anim"], ts[f], yaw(1), c["axe"])
            render_to(os.path.join(out, "%s_f%02d.png" % (name, f)))


def use_gpu():
    """Cycles on the graphics card when there is one (several times faster for ~3000 frames); CPU otherwise."""
    prefs = bpy.context.preferences.addons["cycles"].preferences
    for kind in ("OPTIX", "CUDA", "HIP", "METAL", "ONEAPI"):
        try:
            prefs.compute_device_type = kind
        except TypeError:
            continue
        prefs.get_devices()
        if any(d.type == kind for d in prefs.devices):
            for d in prefs.devices:
                d.use = d.type == kind
            bpy.context.scene.cycles.device = "GPU"
            bpy.context.scene.cycles.denoising_use_gpu = True
            return kind
    return "CPU"


def main():
    reset_scene("sion")
    print("DEVICE", use_gpu())
    bpy.ops.mesh.primitive_plane_add(size=30.0, location=(0, 0, 0))
    bpy.context.active_object.is_shadow_catcher = True
    load_model()
    if WHAT == "probe":
        probe()
    elif WHAT == "preview":
        preview()
    else:
        render_clips()


main()
