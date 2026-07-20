"""Generate Near cafe low-poly GLB assets with Blender.

Run:
  blender --background --python tools/blender/generate_near_cafe_assets.py
"""

from pathlib import Path
import argparse
import math
import sys
import bpy


ROOT = Path(__file__).resolve().parents[2]
MODEL_DIR = ROOT / "assets" / "cafe_3d" / "models"
MODEL_DIR.mkdir(parents=True, exist_ok=True)

PALETTE = {
    "wood": (0.040, 0.018, 0.009, 1.0),
    "wood_light": (0.100, 0.048, 0.018, 1.0),
    "metal": (0.022, 0.030, 0.030, 1.0),
    "rust": (0.085, 0.022, 0.009, 1.0),
    "bronze": (0.120, 0.065, 0.015, 1.0),
    "ceramic": (0.300, 0.260, 0.190, 1.0),
    "cream": (0.440, 0.230, 0.060, 1.0),
    "glass": (0.025, 0.130, 0.130, 0.38),
    "glow": (0.015, 0.360, 0.390, 0.75),
    "custard": (0.620, 0.255, 0.035, 1.0),
    "caramel": (0.260, 0.038, 0.008, 1.0),
    "canele_dark": (0.150, 0.018, 0.004, 1.0),
    "cheese": (0.720, 0.330, 0.070, 1.0),
    "apple": (0.480, 0.035, 0.010, 1.0),
    "pastry": (0.420, 0.135, 0.020, 1.0),
    "berry": (0.420, 0.008, 0.025, 1.0),
    "porcelain": (0.720, 0.560, 0.360, 1.0),
    "porcelain_rim": (0.180, 0.075, 0.018, 1.0),
    "custard_light": (0.920, 0.430, 0.065, 1.0),
    "caramel_gloss": (0.480, 0.055, 0.004, 1.0),
    "caramel_light": (0.760, 0.190, 0.012, 1.0),
    "mint": (0.025, 0.260, 0.030, 1.0),
    "canele_shell": (0.115, 0.006, 0.002, 1.0),
    "canele_ridge": (0.340, 0.030, 0.003, 1.0),
    "crumb": (0.780, 0.390, 0.075, 1.0),
    "cheese_inside": (0.880, 0.555, 0.180, 1.0),
    "basque_crust": (0.145, 0.015, 0.002, 1.0),
    "burnt_patch": (0.030, 0.002, 0.001, 1.0),
    "cream_sauce": (0.900, 0.720, 0.420, 1.0),
    "apple_gold": (0.650, 0.180, 0.018, 1.0),
    "apple_red": (0.520, 0.018, 0.004, 1.0),
    "pastry_gold": (0.720, 0.280, 0.040, 1.0),
    "pastry_light": (0.920, 0.500, 0.110, 1.0),
    "cinnamon": (0.180, 0.025, 0.003, 1.0),
}

FOOD_ASSETS = {
    "ember_caramel_pudding",
    "stardust_canele",
    "glimmer_basque",
    "wasteland_apple_pie",
}


def reset_scene():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for data_blocks in (
        bpy.data.meshes,
        bpy.data.curves,
        bpy.data.cameras,
        bpy.data.lights,
    ):
        for block in list(data_blocks):
            data_blocks.remove(block)


def material(name):
    mat = bpy.data.materials.get(f"near_{name}")
    if mat is None:
        mat = bpy.data.materials.new(f"near_{name}")
        color = PALETTE[name]
        metallic = 0.45 if name in {"metal", "rust", "bronze"} else 0.0
        mat.diffuse_color = color
        mat.metallic = metallic
        glossy = {
            "porcelain": 0.24,
            "caramel_gloss": 0.16,
            "caramel_light": 0.22,
            "canele_shell": 0.24,
            "apple_gold": 0.26,
            "apple_red": 0.24,
            "berry": 0.22,
        }
        roughness = glossy.get(name, 0.62)
        mat.roughness = roughness
        mat.use_nodes = True
        principled = mat.node_tree.nodes.get("Principled BSDF")
        if principled is not None:
            principled.inputs["Base Color"].default_value = color
            principled.inputs["Metallic"].default_value = metallic
            principled.inputs["Roughness"].default_value = roughness
            principled.inputs["Alpha"].default_value = color[3]
            if "Coat Weight" in principled.inputs and name in glossy:
                principled.inputs["Coat Weight"].default_value = 0.34
    return mat


def cube(name, location, scale, mat_name, bevel=0.04):
    bpy.ops.mesh.primitive_cube_add(location=location)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        modifier = obj.modifiers.new("small_bevel", "BEVEL")
        modifier.width = bevel
        modifier.segments = 1
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=modifier.name)
    obj.data.materials.append(material(mat_name))
    return obj


def cylinder(name, location, radius, depth, mat_name, vertices=12):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices,
        radius=radius,
        depth=depth,
        location=location,
    )
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(material(mat_name))
    return obj


def cone(name, location, radius_bottom, radius_top, depth, mat_name, vertices=24):
    bpy.ops.mesh.primitive_cone_add(
        vertices=vertices,
        radius1=radius_bottom,
        radius2=radius_top,
        depth=depth,
        location=location,
    )
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(material(mat_name))
    return obj


def torus(name, location, major_radius, minor_radius, mat_name):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major_radius,
        minor_radius=minor_radius,
        major_segments=12,
        minor_segments=6,
        location=location,
    )
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(material(mat_name))
    return obj


def sphere(name, location, scale, mat_name, segments=12, rings=6):
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=segments,
        ring_count=rings,
        location=location,
    )
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material(mat_name))
    return obj


def wedge(name, location, scale, mat_name):
    x, y, z = scale
    vertices = [
        (0, -y, -z),
        (-x, y, -z),
        (x, y, -z),
        (0, -y, z),
        (-x, y, z),
        (x, y, z),
    ]
    faces = [
        (0, 2, 1),
        (3, 4, 5),
        (0, 1, 4, 3),
        (0, 3, 5, 2),
        (1, 2, 5, 4),
    ]
    mesh = bpy.data.meshes.new(f"{name}_mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    obj.data.materials.append(material(mat_name))
    bevel = obj.modifiers.new("soft_edges", "BEVEL")
    bevel.width = 0.025
    bevel.segments = 2
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=bevel.name)
    return obj


def fluted_canele(name, location, scale=1.0):
    segments = 48
    rings = [
        (0.00, 0.245),
        (0.05, 0.275),
        (0.24, 0.255),
        (0.47, 0.225),
        (0.55, 0.190),
    ]
    vertices = []
    for z, base_radius in rings:
        for index in range(segments):
            angle = math.tau * index / segments
            flute = 1.0 + 0.075 * math.cos(angle * 12)
            radius = base_radius * flute * scale
            vertices.append(
                (
                    location[0] + math.cos(angle) * radius,
                    location[1] + math.sin(angle) * radius,
                    location[2] + z * scale,
                )
            )
    faces = []
    for ring_index in range(len(rings) - 1):
        start = ring_index * segments
        next_start = (ring_index + 1) * segments
        for index in range(segments):
            next_index = (index + 1) % segments
            faces.append(
                (
                    start + index,
                    start + next_index,
                    next_start + next_index,
                    next_start + index,
                )
            )
    faces.append(tuple(range(segments - 1, -1, -1)))
    top_start = (len(rings) - 1) * segments
    faces.append(tuple(top_start + index for index in range(segments)))
    mesh = bpy.data.meshes.new(f"{name}_mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(material("canele_shell"))
    return obj


def join_meshes(asset_name):
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in meshes:
        obj.hide_set(False)
        obj.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    joined = bpy.context.object
    joined.name = asset_name
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return joined


def export_asset(asset_name, builder):
    reset_scene()
    builder()
    if asset_name in FOOD_ASSETS:
        flat_tokens = (
            "slice",
            "burnt_top",
            "bottom_crust",
            "apple_filling",
            "top_crust",
            "woven_pastry",
            "visible_apple_chunk",
        )
        for obj in bpy.context.scene.objects:
            if obj.type == "MESH" and not any(
                token in obj.name for token in flat_tokens
            ):
                for polygon in obj.data.polygons:
                    polygon.use_smooth = True
    joined = join_meshes(asset_name)
    bpy.ops.object.select_all(action="DESELECT")
    joined.select_set(True)
    bpy.context.view_layer.objects.active = joined
    output = MODEL_DIR / f"{asset_name}.glb"
    bpy.ops.export_scene.gltf(
        filepath=str(output),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_materials="EXPORT",
        export_cameras=False,
        export_lights=False,
    )
    if output.stat().st_size > 1024 * 1024:
        raise RuntimeError(f"{output.name} exceeds 1 MB")


def build_two_person_table():
    cube("top", (0, 0, 0.82), (1.15, 0.72, 0.10), "wood_light", 0.06)
    for x in (-0.88, 0.88):
        for y in (-0.48, 0.48):
            cube("leg", (x, y, 0.40), (0.10, 0.10, 0.40), "metal", 0.02)
    cube("brace", (0, 0, 0.32), (0.78, 0.07, 0.07), "rust", 0.02)


def build_wasteland_chair():
    cube("seat", (0, 0, 0.48), (0.48, 0.46, 0.08), "wood", 0.05)
    cube("back", (0, 0.39, 1.04), (0.48, 0.07, 0.52), "metal", 0.04)
    for x in (-0.36, 0.36):
        for y in (-0.34, 0.34):
            cube("leg", (x, y, 0.23), (0.06, 0.06, 0.25), "rust", 0.01)


def build_coffee_cup():
    cylinder("cup", (0, 0, 0.30), 0.32, 0.55, "ceramic", 16)
    cylinder("coffee", (0, 0, 0.59), 0.27, 0.025, "wood", 16)
    handle = torus("handle", (0.37, 0, 0.34), 0.19, 0.045, "ceramic")
    handle.rotation_euler[0] = 1.5708
    bpy.context.view_layer.objects.active = handle
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    cylinder("saucer", (0, 0, 0.03), 0.46, 0.06, "ceramic", 16)


def build_dessert_plate():
    cylinder("plate", (0, 0, 0.04), 0.54, 0.08, "ceramic", 16)
    cylinder("dessert", (0, 0, 0.24), 0.30, 0.34, "cream", 12)
    cube("caramel", (0, 0, 0.43), (0.28, 0.28, 0.025), "wood_light", 0.02)


def build_ember_caramel_pudding():
    cylinder("plate", (0, 0, 0.045), 0.62, 0.09, "porcelain", 32)
    torus("plate_rim", (0, 0, 0.10), 0.50, 0.018, "porcelain_rim")
    cone(
        "silky_custard",
        (0, 0, 0.31),
        0.31,
        0.27,
        0.45,
        "custard_light",
        32,
    )
    cylinder("caramel_cap", (0, 0, 0.55), 0.275, 0.045, "caramel_gloss", 32)
    for x, y, sx, sy in (
        (-0.29, -0.05, 0.22, 0.12),
        (0.27, 0.05, 0.20, 0.11),
        (0.06, -0.30, 0.25, 0.10),
    ):
        sphere("caramel_pool", (x, y, 0.125), (sx, sy, 0.018), "caramel_light")
    for x, y, length in ((0.25, -0.08, 0.15), (-0.17, -0.23, 0.11)):
        sphere(
            "caramel_drip",
            (x, y, 0.42),
            (0.035, 0.025, length),
            "caramel_gloss",
        )
    sphere("berry", (0.10, -0.03, 0.61), (0.075, 0.075, 0.060), "berry")
    leaf = sphere("mint_leaf", (-0.03, 0.04, 0.60), (0.11, 0.045, 0.018), "mint")
    leaf.rotation_euler[2] = -0.45


def build_stardust_canele():
    cylinder("plate", (0, 0, 0.045), 0.64, 0.09, "porcelain", 32)
    torus("plate_rim", (0, 0, 0.10), 0.52, 0.018, "porcelain_rim")
    fluted_canele("whole_canele", (-0.22, 0.08, 0.10), 0.96)
    fluted_canele("cut_canele_shell", (0.22, -0.08, 0.10), 0.90)
    crumb_face = cylinder(
        "custard_crumb_face",
        (0.22, -0.285, 0.34),
        0.185,
        0.035,
        "crumb",
        32,
    )
    crumb_face.rotation_euler[0] = math.pi / 2
    bpy.context.view_layer.objects.active = crumb_face
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    for x, z, radius in ((0.17, 0.29, 0.025), (0.25, 0.39, 0.020), (0.30, 0.31, 0.018)):
        sphere("crumb_air_pocket", (x, -0.307, z), (radius, 0.012, radius), "caramel")
    for x, y in ((-0.35, -0.25), (0.42, 0.23), (0.03, 0.42)):
        sphere("sugar_glint", (x, y, 0.125), (0.018, 0.018, 0.012), "caramel_light")


def build_glimmer_basque():
    cylinder("plate", (0, 0, 0.045), 0.66, 0.09, "porcelain", 32)
    torus("plate_rim", (0, 0, 0.10), 0.54, 0.018, "porcelain_rim")
    wedge("creamy_cheese_slice", (0, 0.02, 0.31), (0.45, 0.46, 0.19), "cheese_inside")
    wedge("burnt_top", (0, 0.02, 0.515), (0.46, 0.47, 0.025), "basque_crust")
    for x, y, sx, sy in (
        (-0.18, 0.18, 0.16, 0.09),
        (0.17, 0.24, 0.13, 0.08),
        (0.02, -0.18, 0.11, 0.06),
    ):
        sphere("burnt_mottle", (x, y, 0.55), (sx, sy, 0.012), "burnt_patch")
    for x, z, size in ((-0.19, 0.34, 0.020), (0.06, 0.27, 0.016), (0.22, 0.39, 0.013)):
        sphere("cheese_air_pocket", (x, -0.425, z), (size, 0.012, size), "cream_sauce")
    for x, y, scale in ((0.34, -0.28, 0.075), (0.45, -0.20, 0.06), (0.39, -0.09, 0.05)):
        sphere("berry_compote", (x, y, 0.16), (scale, scale, scale * 0.72), "berry")
    sphere("compote_sauce", (0.39, -0.20, 0.13), (0.18, 0.12, 0.018), "caramel_gloss")


def build_wasteland_apple_pie():
    cylinder("plate", (0, 0, 0.045), 0.68, 0.09, "porcelain", 32)
    torus("plate_rim", (0, 0, 0.10), 0.56, 0.018, "porcelain_rim")
    wedge("bottom_crust", (0, 0.02, 0.20), (0.49, 0.48, 0.09), "pastry_gold")
    wedge("apple_filling", (0, 0.015, 0.34), (0.43, 0.42, 0.11), "apple_gold")
    wedge("top_crust", (0, 0.02, 0.475), (0.46, 0.45, 0.025), "pastry_light")
    for x, z, material_name, sx in (
        (-0.25, 0.31, "apple_red", 0.12),
        (-0.07, 0.36, "apple_gold", 0.14),
        (0.10, 0.30, "apple_red", 0.13),
        (0.26, 0.38, "apple_gold", 0.11),
    ):
        cube(
            "visible_apple_chunk",
            (x, -0.43, z),
            (sx, 0.035, 0.055),
            material_name,
            0.025,
        )
    for x, y, length, rotation in (
        (-0.17, 0.05, 0.34, -0.62),
        (0.05, 0.08, 0.39, -0.62),
        (0.22, 0.15, 0.30, -0.62),
        (-0.18, 0.16, 0.31, 0.62),
        (0.02, 0.06, 0.39, 0.62),
        (0.19, -0.08, 0.31, 0.62),
    ):
        strip = cube(
            "woven_pastry",
            (x, y, 0.525),
            (length, 0.030, 0.025),
            "pastry_gold",
            0.018,
        )
        strip.rotation_euler[2] = rotation
    for x, y in ((-0.35, -0.20), (0.34, 0.16), (0.12, 0.38), (-0.08, -0.29)):
        sphere("cinnamon_crumb", (x, y, 0.56), (0.018, 0.018, 0.010), "cinnamon")


def build_dining_table_set():
    cube("table_top", (0, 0, 0.82), (1.38, 0.76, 0.10), "wood_light", 0.08)
    cube("table_inlay", (0, 0, 0.93), (1.10, 0.53, 0.018), "bronze", 0.03)
    for x in (-1.08, 1.08):
        for y in (-0.54, 0.54):
            cube("table_leg", (x, y, 0.40), (0.10, 0.10, 0.40), "metal", 0.02)
    for y, rotation in ((-1.25, 0), (1.25, 3.14159)):
        seat = cube("chair_seat", (0, y, 0.48), (0.50, 0.42, 0.08), "wood", 0.05)
        seat.rotation_euler[2] = rotation
        back_y = y + (0.38 if y > 0 else -0.38)
        back = cube("chair_back", (0, back_y, 1.01), (0.50, 0.07, 0.48), "metal", 0.04)
        back.rotation_euler[2] = rotation
        for x in (-0.38, 0.38):
            for leg_y in (y - 0.30, y + 0.30):
                cube("chair_leg", (x, leg_y, 0.24), (0.055, 0.055, 0.24), "rust", 0.01)
    cylinder("lamp_base", (0, 0, 0.98), 0.18, 0.08, "bronze", 12)
    cylinder("lamp_glow", (0, 0, 1.16), 0.13, 0.30, "glow", 12)
    torus("lamp_guard", (0, 0, 1.16), 0.17, 0.025, "bronze")


def build_cafe_room_shell():
    # Stone floor and two worn shelter walls.
    cube("floor", (0, 0, -0.16), (5.2, 6.8, 0.16), "metal", 0.02)
    for x in (-4.2, -2.8, -1.4, 0, 1.4, 2.8, 4.2):
        cube("floor_plank", (x, 0, 0.015), (0.62, 6.4, 0.018), "wood", 0.01)
    cube("back_wall", (0, 6.55, 2.6), (5.2, 0.18, 2.6), "rust", 0.04)
    cube("left_wall", (-5.02, 0.8, 2.6), (0.18, 5.8, 2.6), "metal", 0.04)
    for z in (0.8, 1.8, 2.8, 3.8):
        cube("wall_band", (0, 6.34, z), (5.0, 0.04, 0.035), "bronze", 0.01)
    # Counter and old-world storage along the rear wall.
    cube("counter", (1.0, 5.10, 0.72), (3.75, 0.72, 0.72), "wood_light", 0.08)
    cube("counter_top", (1.0, 4.96, 1.48), (3.95, 0.88, 0.09), "bronze", 0.04)
    cube("rear_shelf", (1.0, 6.12, 2.80), (3.65, 0.18, 0.08), "wood", 0.03)
    for x in (-1.9, -0.7, 0.5, 1.7, 2.9, 4.0):
        cylinder("storage_tin", (x, 5.98, 3.10), 0.18, 0.45, "metal", 10)
    # Dessert display case.
    cube("display_base", (-3.55, 4.95, 0.45), (0.95, 0.68, 0.45), "wood", 0.05)
    cube("display_glass", (-3.55, 4.95, 1.18), (0.90, 0.62, 0.28), "glass", 0.03)
    for x in (-3.95, -3.55, -3.15):
        cylinder("display_dessert", (x, 4.78, 1.08), 0.13, 0.20, "cream", 10)
    # Warm ceiling lamps and cyan shelter beacons.
    for x in (-2.3, 0.4, 3.1):
        cylinder("lamp_wire", (x, 4.0, 4.50), 0.025, 1.1, "metal", 8)
        cylinder("lamp_shade", (x, 4.0, 3.85), 0.42, 0.28, "bronze", 12)
        sphere("lamp_bulb", (x, 4.0, 3.62), (0.15, 0.15, 0.18), "cream")
    for x in (-4.65, 4.65):
        cylinder("beacon", (x, 6.15, 2.35), 0.11, 1.35, "glow", 10)
    # Broken beams provide depth without high polygon cost.
    for x in (-4.3, 4.3):
        beam = cube("beam", (x, 1.0, 3.85), (0.14, 4.8, 0.14), "rust", 0.02)
        beam.rotation_euler[2] = 0.03 if x < 0 else -0.03


def build_interior_room(*, focused=False):
    cube("interior_floor", (0, 0, -0.10), (4.6, 7.6, 0.10), "wood", 0.02)
    for x in (-3.8, -2.5, -1.2, 0.1, 1.4, 2.7, 4.0):
        cube("floor_board", (x, 0, 0.015), (0.58, 7.45, 0.018), "wood_light", 0.01)
    cube("rear_wall", (0, 7.55, 2.55), (4.6, 0.16, 2.55), "rust", 0.04)
    cube("left_wall", (-4.48, 0, 2.55), (0.16, 7.55, 2.55), "metal", 0.04)
    cube("right_wall", (4.48, 0, 2.55), (0.16, 7.55, 2.55), "metal", 0.04)
    cube("ceiling", (0, 0, 5.08), (4.6, 7.6, 0.12), "metal", 0.025)
    for z in (1.1, 2.2, 3.3, 4.4):
        cube("rear_wall_trim", (0, 7.34, z), (4.35, 0.035, 0.025), "bronze", 0.01)
    cube("counter", (0, 6.55, 0.70), (3.65, 0.70, 0.70), "wood_light", 0.07)
    cube("counter_top", (0, 6.38, 1.45), (3.85, 0.82, 0.08), "bronze", 0.035)
    cube("rear_shelf", (0, 7.22, 2.75), (3.50, 0.12, 0.07), "wood", 0.025)
    for x in (-2.7, -1.6, -0.5, 0.6, 1.7, 2.8):
        cylinder("storage_tin", (x, 7.10, 3.03), 0.15, 0.42, "metal", 12)
    for x in (-2.8, 0, 2.8):
        cylinder("lamp_wire", (x, 3.2, 4.72), 0.022, 0.85, "metal", 8)
        cylinder("lamp_shade", (x, 3.2, 4.25), 0.38, 0.24, "bronze", 16)
        sphere("lamp_bulb", (x, 3.2, 4.08), (0.12, 0.12, 0.15), "cream")
    if focused:
        build_interior_table(0, 0.45, include_near_chair=False)
    else:
        for x, y in ((-1.85, 0.35), (1.85, 0.35), (-1.85, 3.35), (1.85, 3.35)):
            build_interior_table(x, y, include_near_chair=True)


def build_interior_table(x, y, *, include_near_chair):
    cube("table_top", (x, y, 0.83), (1.05, 0.64, 0.09), "wood_light", 0.055)
    cube("table_inlay", (x, y, 0.93), (0.84, 0.44, 0.015), "bronze", 0.025)
    for leg_x in (-0.82, 0.82):
        for leg_y in (-0.46, 0.46):
            cube("table_leg", (x + leg_x, y + leg_y, 0.40), (0.075, 0.075, 0.39), "metal", 0.018)
    chair_positions = [(y + 1.08, 1)]
    if include_near_chair:
        chair_positions.append((y - 1.08, -1))
    for chair_y, direction in chair_positions:
        cube("chair_seat", (x, chair_y, 0.47), (0.43, 0.38, 0.07), "wood", 0.04)
        back_y = chair_y + 0.32 * direction
        cube("chair_back", (x, back_y, 0.98), (0.43, 0.055, 0.46), "metal", 0.035)
        for leg_x in (-0.32, 0.32):
            for offset_y in (-0.26, 0.26):
                cube("chair_leg", (x + leg_x, chair_y + offset_y, 0.22), (0.045, 0.045, 0.22), "rust", 0.01)


def build_cafe_dining_room_interior():
    build_interior_room(focused=False)


def build_cafe_table_focus():
    build_interior_room(focused=True)


def build_hanging_lamp():
    cylinder("wire", (0, 0, 1.35), 0.035, 1.2, "metal", 8)
    cylinder("shade", (0, 0, 0.62), 0.48, 0.30, "bronze", 12)
    cylinder("bulb", (0, 0, 0.39), 0.16, 0.28, "cream", 12)


def build_table_lamp():
    cylinder("base", (0, 0, 0.08), 0.32, 0.16, "bronze", 12)
    cylinder("stem", (0, 0, 0.42), 0.05, 0.58, "metal", 8)
    cylinder("shade", (0, 0, 0.82), 0.34, 0.34, "bronze", 12)


def build_counter_decor():
    cube("crate", (0, 0, 0.38), (0.72, 0.46, 0.38), "wood", 0.04)
    for x in (-0.42, 0, 0.42):
        cylinder("tin", (x, 0, 0.94), 0.16, 0.42, "metal", 10)
    cube("sign", (0, -0.38, 0.48), (0.48, 0.04, 0.20), "bronze", 0.02)


def build_hologram_base():
    cylinder("base", (0, 0, 0.10), 0.52, 0.20, "metal", 16)
    cylinder("ring", (0, 0, 0.24), 0.40, 0.07, "glow", 16)
    cylinder("projector", (0, 0, 0.34), 0.16, 0.18, "bronze", 12)


def build_guardian_perch():
    cylinder("base", (0, 0, 0.08), 0.42, 0.16, "rust", 12)
    cube("post", (0, 0, 0.62), (0.09, 0.09, 0.52), "metal", 0.02)
    cylinder("perch", (0, 0, 1.06), 0.09, 1.1, "wood_light", 10)
    bpy.context.object.rotation_euler[1] = 1.5708


def build_dessert_case():
    cube("base", (0, 0, 0.12), (1.10, 0.54, 0.12), "wood", 0.04)
    cube("back", (0, 0.48, 0.82), (1.08, 0.05, 0.58), "metal", 0.02)
    cube("top", (0, 0, 1.40), (1.10, 0.54, 0.08), "bronze", 0.03)
    for z in (0.52, 0.94):
        cube("shelf", (0, 0, z), (1.02, 0.46, 0.035), "metal", 0.01)
    for x in (-1.03, 1.03):
        cube("frame", (x, -0.48, 0.82), (0.05, 0.05, 0.58), "bronze", 0.01)


ASSETS = {
    "ember_caramel_pudding": build_ember_caramel_pudding,
    "stardust_canele": build_stardust_canele,
    "glimmer_basque": build_glimmer_basque,
    "wasteland_apple_pie": build_wasteland_apple_pie,
    "cafe_dining_room_interior": build_cafe_dining_room_interior,
    "cafe_table_focus": build_cafe_table_focus,
}


arguments = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
parser = argparse.ArgumentParser()
parser.add_argument("--asset", choices=sorted(ASSETS))
options = parser.parse_args(arguments)
selected_assets = (
    {options.asset: ASSETS[options.asset]} if options.asset else ASSETS
)

for name, build in selected_assets.items():
    export_asset(name, build)

print(f"Generated {len(selected_assets)} GLB files in {MODEL_DIR}")
