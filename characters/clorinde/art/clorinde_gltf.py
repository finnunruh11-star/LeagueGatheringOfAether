"""Exports Clorinde as a rigged, animated glTF model for the game's live 3D rendering (run with --models).

    blender -b -P clorinde_gltf.py -- <character_dir> [subdiv]

Writes into <character_dir>:
  model.glb   three meshes - Body, Pistol (in her hand) and Holster (the one on her hip) -, the armature and
              one animation per clip of clorinde_clips.py, named like the clip's sprite sheet (idle, run,
              attack_slash, idle_vigil ...), one key per frame at 30 keys a second. The meshes have no
              materials: the game shades them itself from what every face carries in its corners (bake_looks)
  model.json  how the game shows it: the camera the sprites were rendered with, where her feet are in the
              frame, that she turns freely ("facing": "screen"), and per clip its frame count and the frames on
              which the pistol is drawn

The game finds model.json by its name; nothing has to be added to character.json.
The model and its clips are the ones the sprite sheets are rendered from (clorinde_model, clorinde_anim,
clorinde_clips). Effects that are drawn into the sprites (sword trails, flashes, the ground shadow) are not
part of the model. `subdiv` (0 or 1, default 0) keeps or drops the smoothing subdivision.
"""
import json
import os
import sys

import bpy

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import clorinde_anim as A  # noqa: E402
import clorinde_clips as C  # noqa: E402
import clorinde_model as model  # noqa: E402
import clorinde_render as render  # noqa: E402

KEYS_PER_SECOND = 30


def sheet_name(clip_name):
    """The clip's sprite sheet without its extension (see clorinde_sheets): the animation's name in the model."""
    return clip_name.replace("@", "_").replace("#", "_")


# What the game's shader (ModelView.SHADE) reads from a face's corners, in place of a material for each colour.
# A mesh with one material is skinned and drawn in one go, which is most of what a live model costs.
#   colour "Col"  the face's colour as it is in the palette (as on screen, not in linear light)
#   UV "Look"     (how strongly it catches the rim light, how strongly the highlight)
#   UV "Kind"     (0 shaded / 1 glowing / 2 outline, how strongly it glows)
GLOW_STRENGTH = 3.0


def look_of(material):
    """(colour, look, kind) of a material of clorinde_model."""
    if material == "Outline":
        return model.OUTLINE_COLOR, (0.0, 0.0), (2.0, 0.0)
    if material in model.GLOW:
        return model.GLOW[material], (0.0, 0.0), (1.0, GLOW_STRENGTH)
    rgb, rim, spec = model.PALETTE[material]
    return rgb, (rim, spec), (0.0, 0.0)


def bake_looks(ob):
    """Writes every face's material into its corners (as listed above) and leaves the mesh one plain material."""
    me = ob.data
    looks = [look_of(s.material.name) for s in ob.material_slots]
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    look = me.uv_layers.new(name="Look", do_init=False)
    kind = me.uv_layers.new(name="Kind", do_init=False)
    n = len(me.loops)
    cols, uv1, uv2 = [0.0] * (n * 4), [0.0] * (n * 2), [0.0] * (n * 2)
    for p in me.polygons:
        rgb, (rim, spec), (k, strength) = looks[p.material_index]
        for li in p.loop_indices:
            cols[li * 4:li * 4 + 4] = (rgb[0] / 255.0, rgb[1] / 255.0, rgb[2] / 255.0, 1.0)
            uv1[li * 2:li * 2 + 2] = (rim, 1.0 - spec)          # glTF counts V from the top: 1 - v comes out as v
            uv2[li * 2:li * 2 + 2] = (k, 1.0 - strength)
    col.data.foreach_set("color", cols)
    look.data.foreach_set("uv", uv1)
    kind.data.foreach_set("uv", uv2)
    me.color_attributes.active_color = col
    me.color_attributes.render_color_index = me.color_attributes.find("Col")
    me.polygons.foreach_set("material_index", [0] * len(me.polygons))
    me.materials.clear()
    plain = bpy.data.materials.get("Model") or bpy.data.materials.new("Model")
    me.materials.append(plain)
    me.update()


def merged(objs, name, rig):
    """One skinned mesh out of many parts. The model is built from some hundred small objects, which is fine for
    rendering sheets but slow to draw live: every object is skinned and drawn on its own. Parts that hang on a
    bone become vertices that follow that bone alone."""
    copies = []
    for o in objs:
        for m in o.modifiers:
            if m.type == "ARMATURE":
                m.show_viewport = False         # the copy is taken in the rest pose, before the bones move it
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    for o in objs:
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        me.transform(o.matrix_world)
        if o.matrix_world.determinant() < 0.0:
            me.flip_normals()
        c = bpy.data.objects.new(o.name + ".copy", me)
        model.COLLECTION.objects.link(c)
        if o.parent_type == "BONE":
            c.vertex_groups.new(name=o.parent_bone).add(range(len(me.vertices)), 1.0, "REPLACE")
        else:
            for g in o.vertex_groups:
                c.vertex_groups.new(name=g.name)
        copies.append(c)
    for o in objs:
        bpy.data.objects.remove(o)
    with bpy.context.temp_override(active_object=copies[0], object=copies[0], selected_objects=copies, selected_editable_objects=copies):
        bpy.ops.object.join()
    ob = copies[0]
    ob.name = ob.data.name = name
    ob.modifiers.new("Armature", "ARMATURE").object = rig
    ob.parent = rig
    return ob


def bake_action(rig, R, clip, weapons):
    """One action with a key on every bone for every frame of the clip (cloth and all, as it is rendered)."""
    frames = render.bake(R, clip, weapons)
    action = bpy.data.actions.new(sheet_name(clip.name))
    rig.animation_data.action = action
    shown = list(frames) + ([frames[0]] if clip.loop else [])       # a loop closes on its first frame
    for f, fr in enumerate(shown):
        for name, m in fr["basis"].items():
            pb = rig.pose.bones[name]
            pb.matrix_basis = m
            pb.keyframe_insert("location", frame=f)
            pb.keyframe_insert("rotation_quaternion", frame=f)
            pb.keyframe_insert("scale", frame=f)
    for fc in action.fcurves:
        for kp in fc.keyframe_points:
            kp.interpolation = "LINEAR"
    rig.animation_data.action = None
    track = rig.animation_data.nla_tracks.new()
    track.name = action.name
    track.strips.new(action.name, 0, action)
    track.mute = True
    return {"frames": clip.frames, "fps": clip.fps, "loop": bool(clip.loop),
            "pistol": [int(bool(fr["pistol"])) for fr in frames],
            "hidden": [int(fr.get("form") is not None) for fr in frames]}


def main(char_dir, subdiv):
    sc, cam, rig, parts, weapons = render.build()
    sc.render.fps = KEYS_PER_SECOND
    special = {id(o) for o in weapons["pistol"] + weapons["holster"]}
    weapons["body"] = [o for o in model.COLLECTION.objects if o.type == "MESH" and id(o) not in special]
    anchor = render.anchor_px(sc, cam)
    R = A.RigData(rig)
    rig.animation_data_create()
    clips = {}
    for clip in C.all_clips():
        clips[sheet_name(clip.name)] = bake_action(rig, R, clip, weapons)
        print(f"CLIP {clip.name}: {clip.frames} frames", flush=True)
    for pb in rig.pose.bones:       # leave the rig in its rest pose
        pb.matrix_basis.identity()
    rig.rotation_euler = (0, 0, 0)
    for o in model.COLLECTION.objects:
        o.hide_render = False
        if not subdiv:
            for m in o.modifiers:
                if m.type == "SUBSURF":
                    m.levels = m.render_levels = 0
    meshes = {"Body": weapons["body"], "Pistol": weapons["pistol"], "Holster": weapons["holster"]}
    for name in meshes:
        meshes[name] = merged(meshes[name], name, rig)
        bake_looks(meshes[name])
    bpy.ops.object.select_all(action="DESELECT")
    for o in model.COLLECTION.objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    out = os.path.join(char_dir, "model.glb")
    bpy.ops.export_scene.gltf(
        filepath=out, export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
        export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True,
        export_optimize_animation_size=False, export_anim_single_armature=True, export_skins=True,
        export_def_bones=False, export_materials="EXPORT", export_cameras=False, export_lights=False,
        export_extras=False, export_frame_range=False, export_vertex_color="ACTIVE", export_texcoords=True)
    info = {
        "file": "model.glb",
        "keys_per_second": KEYS_PER_SECOND,
        "frame": render.FRAME_PX,                 # the sprites' frame, in pixels, and what it shows:
        "ortho": round(render.ORTHO, 4),          # its width in meters
        "tilt": render.CAM_TILT,                  # the camera's angle from straight down, in degrees
        "target": round(render.CAM_TARGET.z, 3),  # the height the camera looks at
        "anchor": list(anchor),                   # the pixel of the feet
        "facing": "screen",                       # she turns freely and looks where she is seen to aim (MODDING.md)
        "pistol": ["Pistol"],                     # the meshes shown while the pistol is drawn ...
        "holster": ["Holster"],                   # ... and while it is not
        "clips": clips,
    }
    with open(os.path.join(char_dir, "model.json"), "w") as fh:
        json.dump(info, fh, indent=1)
    tris = sum(len(o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.loop_triangles) or 0 for o in model.COLLECTION.objects if o.type == "MESH")
    print(f"MODEL {out}: {os.path.getsize(out) // 1024} KB, {len(clips)} animations, about {tris} triangles", flush=True)


if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    main(argv[0], int(argv[1]) if len(argv) > 1 else 0)
