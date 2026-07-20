"""Render the production WebP views from generated Near cafe GLBs.

Run after generate_near_cafe_assets.py:
  blender --background --python tools/blender/export_near_cafe_sprites.py
"""

from pathlib import Path
import argparse
import math
import sys
import bpy


ROOT = Path(__file__).resolve().parents[2]
MODEL_DIR = ROOT / "assets" / "cafe_3d" / "models"
SPRITE_DIR = ROOT / "assets" / "cafe_3d" / "sprites"
SPRITE_DIR.mkdir(parents=True, exist_ok=True)

VIEWS = {
    "front_left": -45,
    "front_right": -135,
    "back_right": 135,
    "back_left": 45,
}

FOOD_ASSETS = {
    "ember_caramel_pudding",
    "stardust_canele",
    "glimmer_basque",
    "wasteland_apple_pie",
}

PERSPECTIVE_ASSETS = {
    "cafe_dining_room_interior",
    "cafe_table_focus",
}


def clear_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)


def scene_bounds(meshes):
    points = [
        obj.matrix_world @ mathutils.Vector(corner)
        for obj in meshes
        for corner in obj.bound_box
    ]
    min_x = min(p.x for p in points)
    max_x = max(p.x for p in points)
    min_y = min(p.y for p in points)
    max_y = max(p.y for p in points)
    min_z = min(p.z for p in points)
    max_z = max(p.z for p in points)
    return min_x, max_x, min_y, max_y, min_z, max_z


def configure_render(
    meshes,
    *,
    is_room_shell=False,
    is_food=False,
    is_perspective=False,
):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    high_resolution = is_room_shell or is_food or is_perspective
    scene.render.resolution_x = 512 if high_resolution else 256
    scene.render.resolution_y = 768 if is_perspective else (512 if high_resolution else 256)
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = not is_perspective
    scene.render.image_settings.file_format = "WEBP"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.quality = 76
    scene.render.resolution_percentage = 100
    scene.world.color = (0.026, 0.020, 0.014)
    scene.view_settings.look = "AgX - Medium High Contrast"

    bounds = scene_bounds(meshes)
    center = (
        (bounds[0] + bounds[1]) / 2,
        (bounds[2] + bounds[3]) / 2,
        (bounds[4] + bounds[5]) / 2,
    )
    extent = max(bounds[1] - bounds[0], bounds[3] - bounds[2], bounds[5] - bounds[4])

    camera_data = bpy.data.cameras.new("sprite_camera")
    camera = bpy.data.objects.new("sprite_camera", camera_data)
    scene.collection.objects.link(camera)
    camera.data.type = "PERSP" if is_perspective else "ORTHO"
    if is_perspective:
        camera.data.lens = 42
    else:
        camera.data.ortho_scale = max(1.6, extent * (1.22 if is_room_shell else 1.12))
    scene.camera = camera

    key_data = bpy.data.lights.new("warm_key", type="AREA")
    key_data.energy = 950 if is_perspective else 180
    key_data.color = (1.0, 0.72, 0.46)
    key_data.shape = "DISK"
    key_data.size = 5.0 if is_perspective else 2.0
    key = bpy.data.objects.new("warm_key", key_data)
    scene.collection.objects.link(key)
    key.location = (0, -2.0, 4.35) if is_perspective else (3.5, -4.0, 6.0)

    fill_data = bpy.data.lights.new("cool_fill", type="AREA")
    fill_data.energy = 420 if is_perspective else 70
    fill_data.color = (0.34, 0.70, 0.72)
    fill = bpy.data.objects.new("cool_fill", fill_data)
    scene.collection.objects.link(fill)
    fill.location = (-3.0, 2.0, 3.5) if is_perspective else (-4.0, 2.0, 3.5)

    rim_data = bpy.data.lights.new("cyan_rim", type="AREA")
    rim_data.energy = 480 if is_perspective else 110
    rim_data.color = (0.22, 0.68, 0.72)
    rim = bpy.data.objects.new("cyan_rim", rim_data)
    scene.collection.objects.link(rim)
    rim.location = (3.0, 5.0, 4.0) if is_perspective else (4.5, 5.0, 5.5)
    return camera, center, extent


def point_camera(camera, center, azimuth_degrees, extent):
    azimuth = math.radians(azimuth_degrees)
    distance = max(4.0, extent * 4.0)
    camera.location = (
        center[0] + math.cos(azimuth) * distance,
        center[1] + math.sin(azimuth) * distance,
        center[2] + distance * 0.72,
    )
    direction = mathutils.Vector(center) - camera.location
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def point_perspective_camera(camera, asset_name):
    if asset_name == "cafe_table_focus":
        camera.location = (0, -2.05, 1.68)
        target = mathutils.Vector((0, 0.55, 0.68))
        camera.data.lens = 42
    else:
        camera.location = (0, -7.8, 3.05)
        target = mathutils.Vector((0, 2.75, 0.86))
        camera.data.lens = 38
    direction = target - camera.location
    camera.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


import mathutils

rendered_count = 0
arguments = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
parser = argparse.ArgumentParser()
parser.add_argument("--asset")
options = parser.parse_args(arguments)
model_paths = sorted(MODEL_DIR.glob("*.glb"))
if options.asset:
    model_paths = [
        path for path in model_paths if path.stem == options.asset
    ]

for model_path in model_paths:
    clear_scene()
    bpy.ops.import_scene.gltf(filepath=str(model_path))
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    polygons = sum(len(obj.data.polygons) for obj in meshes)
    materials = {
        slot.material.name
        for obj in meshes
        for slot in obj.material_slots
        if slot.material is not None
    }
    is_room_shell = model_path.stem == "cafe_room_shell"
    is_food = model_path.stem in FOOD_ASSETS
    is_perspective = model_path.stem in PERSPECTIVE_ASSETS
    camera, center, extent = configure_render(
        meshes,
        is_room_shell=is_room_shell,
        is_food=is_food,
        is_perspective=is_perspective,
    )
    sprite_sizes = []
    if is_perspective:
        views = {"front": 0}
    elif is_food:
        views = {"front_left": VIEWS["front_left"]}
    else:
        views = {"front_left": VIEWS["front_left"]} if is_room_shell else VIEWS
    for view_name, azimuth in views.items():
        if is_perspective:
            point_perspective_camera(camera, model_path.stem)
        else:
            point_camera(camera, center, azimuth, extent)
        output = SPRITE_DIR / f"{model_path.stem}_{view_name}.webp"
        bpy.context.scene.render.filepath = str(output)
        bpy.ops.render.render(write_still=True)
        sprite_sizes.append(output.stat().st_size)
        rendered_count += 1
    print(
        f"{model_path.name}: {polygons} polygons, {len(materials)} materials, "
        f"{model_path.stat().st_size / 1024:.1f} KB GLB, "
        f"{max(sprite_sizes) / 1024:.1f} KB max WebP"
    )

print(f"Rendered {rendered_count} WebP sprites in {SPRITE_DIR}")
