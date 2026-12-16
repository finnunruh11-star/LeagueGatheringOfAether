"""Bake the supplied fish rig into Fih's directional sprites with Blender.

blender -b -t 4 --python tools/fih_sprites/render.py -- animated_low_poly_fish.glb characters/fih
"""

import math
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

import bpy
from mathutils import Euler, Matrix, Vector
import numpy as np


WIDTH, HEIGHT = 128, 112
CLIPS = {"swim": 12, "attack": 7, "cast": 8, "projectile": 12}


def setup(source):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = 24
    bpy.ops.import_scene.gltf(filepath=str(source))
    root = next(o for o in bpy.context.selected_objects if o.parent is None)
    mesh = next(o for o in bpy.context.selected_objects if o.type == "MESH")
    action = bpy.data.actions["ArmatureAction"]

    mat = mesh.data.materials[0]
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    tex = next(n for n in nodes if n.type == "TEX_IMAGE")
    bw = nodes.new("ShaderNodeRGBToBW")
    tint = nodes.new("ShaderNodeValToRGB")
    tint.color_ramp.elements[0].color = (0.008, 0.045, 0.19, 1)
    tint.color_ramp.elements[1].color = (0.48, 0.98, 1, 1)
    tint.color_ramp.elements.new(0.42).color = (0.025, 0.49, 0.68, 1)
    links.new(tex.outputs["Color"], bw.inputs[0])
    links.new(bw.outputs[0], tint.inputs[0])
    links.new(tint.outputs[0], bsdf.inputs["Base Color"])
    links.new(tint.outputs[0], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 0.38
    bsdf.inputs["Roughness"].default_value = 0.35

    camera = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
    scene.collection.objects.link(camera)
    scene.camera = camera
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = 3.05
    camera.location = (0, -7, 5.5)
    aim(camera, (0, 0, 0.53))

    for name, pos, energy, color in (
        ("Key", (-3, -4, 6), 620, (0.72, 0.94, 1.0)),
        ("Rim", (1, 3, 4), 780, (0.32, 0.63, 1.0)),
    ):
        data = bpy.data.lights.new(name, "AREA")
        data.energy, data.size, data.color = energy, 4, color
        lamp = bpy.data.objects.new(name, data)
        scene.collection.objects.link(lamp)
        lamp.location = pos
        aim(lamp, (0, 0, 0.5))

    scene.render.engine = "CYCLES"
    scene.cycles.samples = 8
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.render.resolution_x, scene.render.resolution_y = WIDTH, HEIGHT
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    return scene, camera, root, root.matrix_world.copy(), action


def aim(obj, at):
    obj.rotation_euler = (Vector(at) - obj.location).to_track_quat("-Z", "Y").to_euler()


def pose(scene, root, rest, action, clip, row, frame):
    steps = CLIPS[clip] if clip in ("swim", "projectile") else CLIPS[clip] - 1
    t = frame / steps
    phase = t if steps == CLIPS[clip] else (t * 0.44 + 0.12)
    f = action.frame_range[0] + phase * (action.frame_range[1] - action.frame_range[0])
    scene.frame_set(int(f), subframe=f % 1.0)
    heading = math.pi / 2 - row * math.tau / 8
    pitch = 0.0
    lift = 0.6 + 0.065 * math.sin(t * math.tau)
    travel = 0.0
    if clip == "attack":
        travel = math.sin(math.pi * t) * (0.48 * t - 0.15)
        pitch = 0.22 * math.sin(t * math.tau)
    elif clip == "cast":
        lift += math.sin(t * math.pi) * 0.28
        pitch = 0.29 * math.sin(t * math.tau)
    turn = Euler((pitch, 0, heading)).to_matrix().to_4x4()
    lift_and_travel = Matrix.Translation((math.sin(heading) * travel, -math.cos(heading) * travel, lift))
    root.matrix_world = lift_and_travel @ turn @ rest


def bake(scene, camera, root, rest, action, out):
    out.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(prefix="fih-bake-") as temp:
        scene.render.filepath = str(Path(temp) / "frame.png")
        for clip, frames in CLIPS.items():
            rows = 1 if clip == "projectile" else 8
            if clip == "projectile":
                camera.location = (0, -8, 3.1)
                aim(camera, (0, 0, 0.59))
            atlas = np.zeros((HEIGHT * rows, WIDTH * frames, 4), dtype=np.float32)
            for row in range(rows):
                for frame in range(frames):
                    pose(scene, root, rest, action, clip, row, frame)
                    bpy.ops.render.render(write_still=True)
                    shot = bpy.data.images.load(scene.render.filepath, check_existing=False)
                    pixels = np.empty(WIDTH * HEIGHT * 4, dtype=np.float32)
                    shot.pixels.foreach_get(pixels)
                    y = (rows - row - 1) * HEIGHT
                    x = frame * WIDTH
                    atlas[y:y + HEIGHT, x:x + WIDTH, :] = pixels.reshape(HEIGHT, WIDTH, 4)
                    bpy.data.images.remove(shot)
            sheet = bpy.data.images.new(clip, width=WIDTH * frames, height=HEIGHT * rows, alpha=True)
            sheet.pixels.foreach_set(atlas.ravel())
            sheet.filepath_raw = str(out / (clip + ".png"))
            sheet.file_format = "PNG"
            sheet.save()
            bpy.data.images.remove(sheet)

        scene.render.resolution_x = scene.render.resolution_y = 192
        camera.location = (0, -8, 3.8)
        camera.data.ortho_scale = 2.45
        aim(camera, (0, 0, 0.6))
        pose(scene, root, rest, action, "swim", 0, 2)
        scene.render.filepath = str(out / "portrait.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    src, dst = (Path(p).resolve() for p in sys.argv[sys.argv.index("--") + 1:])
    bake(*setup(src), dst)
