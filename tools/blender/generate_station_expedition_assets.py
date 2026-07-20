"""Generate the 2.5D station expedition scene used by Near.

Run from the project root:
  /Applications/Blender.app/Contents/MacOS/Blender --background \
    --python tools/blender/generate_station_expedition_assets.py

The script deliberately uses procedural geometry and materials only. This keeps
the shipped assets small and makes every production image reproducible without
third-party textures.
"""

from __future__ import annotations

import math
import random
from pathlib import Path

import bpy
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[2]
OUTPUT_DIR = ROOT / "assets" / "station_expedition"
OUTPUT_DIR.mkdir(parents=True, exist_ok=True)


def reset_scene() -> None:
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for data_group in (
        bpy.data.meshes,
        bpy.data.curves,
        bpy.data.materials,
        bpy.data.cameras,
        bpy.data.lights,
    ):
        for block in list(data_group):
            if block.users == 0:
                data_group.remove(block)


def material(
    name: str,
    color: tuple[float, float, float, float],
    *,
    metallic: float = 0.0,
    roughness: float = 0.55,
    emission: tuple[float, float, float, float] | None = None,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = color
    mat.use_nodes = True
    principled = mat.node_tree.nodes.get("Principled BSDF")
    principled.inputs["Base Color"].default_value = color
    principled.inputs["Metallic"].default_value = metallic
    principled.inputs["Roughness"].default_value = roughness
    principled.inputs["Alpha"].default_value = color[3]
    if emission is not None:
        principled.inputs["Emission Color"].default_value = emission
        principled.inputs["Emission Strength"].default_value = emission_strength
    return mat


def add_noise_detail(
    mat: bpy.types.Material,
    dark: tuple[float, float, float, float],
    light: tuple[float, float, float, float],
    *,
    scale: float,
    detail: float,
    bump_strength: float,
) -> None:
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    principled = nodes.get("Principled BSDF")
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = scale
    noise.inputs["Detail"].default_value = detail
    noise.inputs["Roughness"].default_value = 0.72
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = dark
    ramp.color_ramp.elements[1].color = light
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = bump_strength
    bump.inputs["Distance"].default_value = 0.2
    links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], principled.inputs["Base Color"])
    links.new(noise.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], principled.inputs["Normal"])


def add_box(
    name: str,
    location: tuple[float, float, float],
    scale: tuple[float, float, float],
    mat: bpy.types.Material,
    *,
    bevel: float = 0.08,
    rotation: tuple[float, float, float] = (0.0, 0.0, 0.0),
) -> bpy.types.Object:
    bpy.ops.mesh.primitive_cube_add(location=location, rotation=rotation)
    obj = bpy.context.object
    obj.name = name
    obj.scale = (scale[0] / 2, scale[1] / 2, scale[2] / 2)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    if bevel > 0:
        modifier = obj.modifiers.new("Worn edges", "BEVEL")
        modifier.width = bevel
        modifier.segments = 2
    return obj


def add_cylinder(
    name: str,
    location: tuple[float, float, float],
    radius: float,
    depth: float,
    mat: bpy.types.Material,
    *,
    vertices: int = 20,
    rotation: tuple[float, float, float] = (0.0, 0.0, 0.0),
) -> bpy.types.Object:
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices,
        radius=radius,
        depth=depth,
        location=location,
        rotation=rotation,
    )
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(mat)
    bevel = obj.modifiers.new("Soft metal edges", "BEVEL")
    bevel.width = min(radius * 0.07, 0.08)
    bevel.segments = 2
    return obj


def add_uv_sphere(
    name: str,
    location: tuple[float, float, float],
    scale: tuple[float, float, float],
    mat: bpy.types.Material,
    *,
    segments: int = 24,
    rings: int = 12,
) -> bpy.types.Object:
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=segments,
        ring_count=rings,
        location=location,
    )
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(mat)
    return obj


def add_curve(
    name: str,
    points: list[tuple[float, float, float]],
    bevel_depth: float,
    mat: bpy.types.Material,
) -> bpy.types.Object:
    curve_data = bpy.data.curves.new(name, type="CURVE")
    curve_data.dimensions = "3D"
    curve_data.bevel_depth = bevel_depth
    curve_data.bevel_resolution = 3
    spline = curve_data.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for bezier_point, coordinate in zip(spline.bezier_points, points):
        bezier_point.co = coordinate
        bezier_point.handle_left_type = "AUTO"
        bezier_point.handle_right_type = "AUTO"
    obj = bpy.data.objects.new(name, curve_data)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def point_camera(camera: bpy.types.Object, target: tuple[float, float, float]) -> None:
    camera.rotation_euler = (Vector(target) - camera.location).to_track_quat(
        "-Z", "Y"
    ).to_euler()


def add_camera(
    location: tuple[float, float, float],
    target: tuple[float, float, float],
    *,
    lens: float = 48.0,
    ortho_scale: float | None = None,
) -> bpy.types.Object:
    bpy.ops.object.camera_add(location=location)
    camera = bpy.context.object
    camera.data.lens = lens
    if ortho_scale is not None:
        camera.data.type = "ORTHO"
        camera.data.ortho_scale = ortho_scale
    point_camera(camera, target)
    bpy.context.scene.camera = camera
    return camera


def add_area_light(
    name: str,
    location: tuple[float, float, float],
    energy: float,
    color: tuple[float, float, float],
    size: float,
    target: tuple[float, float, float],
) -> None:
    bpy.ops.object.light_add(type="AREA", location=location)
    light = bpy.context.object
    light.name = name
    light.data.energy = energy
    light.data.color = color
    light.data.shape = "DISK"
    light.data.size = size
    point_camera(light, target)


def add_point_light(
    name: str,
    location: tuple[float, float, float],
    energy: float,
    color: tuple[float, float, float],
    radius: float,
) -> None:
    bpy.ops.object.light_add(type="POINT", location=location)
    light = bpy.context.object
    light.name = name
    light.data.energy = energy
    light.data.color = color
    light.data.shadow_soft_size = radius


def configure_render(
    filename: str,
    width: int,
    height: int,
    *,
    transparent: bool,
    quality: int = 78,
) -> None:
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "WEBP"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.quality = quality
    scene.render.film_transparent = transparent
    scene.render.filepath = str(OUTPUT_DIR / filename)
    scene.render.image_settings.color_depth = "8"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.world.use_nodes = True
    world_background = scene.world.node_tree.nodes.get("Background")
    world_background.inputs["Color"].default_value = (0.002, 0.004, 0.012, 1)
    world_background.inputs["Strength"].default_value = 0.16


def render_wasteland_panorama() -> None:
    reset_scene()
    random.seed(7319)

    sand = material("Iron-rich dust", (0.19, 0.105, 0.055, 1), roughness=0.95)
    sand_light = material("Wind-cut dune", (0.29, 0.17, 0.085, 1), roughness=0.9)
    basalt = material("Basalt", (0.045, 0.048, 0.047, 1), roughness=0.88)
    rust = material("Oxidized wreckage", (0.16, 0.075, 0.035, 1), metallic=0.45, roughness=0.82)
    dead_metal = material("Dead alloy", (0.075, 0.078, 0.073, 1), metallic=0.62, roughness=0.73)
    ember = material(
        "Distant refuge light",
        (0.85, 0.36, 0.08, 1),
        roughness=0.35,
        emission=(1.0, 0.22, 0.035, 1),
        emission_strength=4.0,
    )
    star_cool = material(
        "Cold distant stars",
        (0.5, 0.7, 1.0, 1),
        roughness=0.2,
        emission=(0.28, 0.58, 1.0, 1),
        emission_strength=8.0,
    )
    star_warm = material(
        "Warm distant stars",
        (1.0, 0.68, 0.34, 1),
        roughness=0.2,
        emission=(1.0, 0.38, 0.08, 1),
        emission_strength=6.0,
    )
    add_noise_detail(
        sand,
        (0.07, 0.025, 0.012, 1),
        (0.33, 0.13, 0.045, 1),
        scale=5.5,
        detail=7.0,
        bump_strength=0.5,
    )
    add_noise_detail(
        sand_light,
        (0.16, 0.055, 0.018, 1),
        (0.48, 0.21, 0.065, 1),
        scale=7.5,
        detail=5.0,
        bump_strength=0.38,
    )
    add_noise_detail(
        basalt,
        (0.012, 0.015, 0.018, 1),
        (0.10, 0.085, 0.07, 1),
        scale=3.2,
        detail=6.0,
        bump_strength=0.42,
    )
    add_noise_detail(
        rust,
        (0.035, 0.018, 0.012, 1),
        (0.31, 0.095, 0.025, 1),
        scale=4.5,
        detail=8.0,
        bump_strength=0.55,
    )

    # Dense terrain geometry and smooth normals prevent the low-poly/cartoon look.
    grid = 76
    width = 58.0
    depth = 64.0
    vertices = []
    faces = []
    for row in range(grid + 1):
        y = -8.0 + depth * row / grid
        for column in range(grid + 1):
            x = -width / 2 + width * column / grid
            ridge = 0.34 * math.sin(x * 0.25 + y * 0.12)
            ripple = 0.16 * math.sin(x * 0.8 - y * 0.34)
            noise = random.uniform(-0.08, 0.08)
            z = ridge + ripple + noise - 2.0
            vertices.append((x, y, z))
    for row in range(grid):
        for column in range(grid):
            a = row * (grid + 1) + column
            faces.append((a, a + 1, a + grid + 2, a + grid + 1))
    mesh = bpy.data.meshes.new("Wasteland terrain mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    terrain = bpy.data.objects.new("Endless eroded ground", mesh)
    bpy.context.collection.objects.link(terrain)
    terrain.data.materials.append(sand)
    for polygon in terrain.data.polygons:
        polygon.use_smooth = True

    for index in range(15):
        x = random.uniform(-25, 25)
        y = random.uniform(3, 48)
        z = random.uniform(-1.6, -0.9)
        dune = add_uv_sphere(
            f"Layered dune {index}",
            (x, y, z),
            (random.uniform(2.8, 7.0), random.uniform(1.5, 4.2), random.uniform(0.35, 0.9)),
            sand_light if index % 3 == 0 else sand,
            segments=20,
            rings=10,
        )
        dune.rotation_euler[2] = random.uniform(-0.5, 0.5)

    for index in range(13):
        x = random.choice((-1, 1)) * random.uniform(8.5, 26.0)
        y = random.uniform(8.0, 45.0)
        base = random.uniform(2.4, 6.8)
        height = random.uniform(5.5, 14.0)
        bpy.ops.mesh.primitive_cone_add(
            vertices=random.randint(20, 28),
            radius1=base,
            radius2=random.uniform(0.2, 1.4),
            depth=height,
            location=(x, y, -1.6 + height / 2),
            rotation=(random.uniform(-0.08, 0.08), random.uniform(-0.12, 0.12), random.uniform(0, 1)),
        )
        rock = bpy.context.object
        rock.name = f"Distant black ridge {index}"
        rock.data.materials.append(basalt)
        for polygon in rock.data.polygons:
            polygon.use_smooth = True

    for index in range(18):
        side = -1 if index % 2 == 0 else 1
        x = side * random.uniform(9.0, 27.0)
        y = random.uniform(1.0, 31.0)
        height = random.uniform(1.2, 6.0)
        add_box(
            f"Buried ruin {index}",
            (x, y, -1.4 + height / 2),
            (random.uniform(0.5, 2.0), random.uniform(0.5, 1.8), height),
            rust if index % 3 else dead_metal,
            bevel=0.04,
            rotation=(0.0, random.uniform(-0.18, 0.18), random.uniform(-0.15, 0.15)),
        )
        if index % 4 == 0:
            add_box(
                f"Ruin cross beam {index}",
                (x + side * 0.8, y, -0.4 + height),
                (2.4, 0.32, 0.3),
                dead_metal,
                bevel=0.03,
                rotation=(0.0, random.uniform(-0.2, 0.2), random.uniform(-0.3, 0.3)),
            )

    for side in (-1, 1):
        for track_index in range(2):
            start_x = side * (1.05 + track_index * 0.24)
            add_curve(
                f"Rover ground track {side} {track_index}",
                [
                    (start_x * 2.0, -4.0, -1.38),
                    (start_x * 1.45, 4.0, -1.32),
                    (start_x * 0.95, 14.0, -1.26),
                    (start_x * 0.48, 28.0, -1.18),
                ],
                0.055,
                basalt,
            )

    for index in range(34):
        x = random.uniform(-19, 19)
        y = random.uniform(-1, 32)
        bpy.ops.mesh.primitive_ico_sphere_add(
            subdivisions=1,
            radius=random.uniform(0.12, 0.48),
            location=(x, y, random.uniform(-1.45, -1.16)),
        )
        debris = bpy.context.object
        debris.name = f"Ground scale debris {index}"
        debris.scale = (
            random.uniform(0.7, 1.6),
            random.uniform(0.6, 1.4),
            random.uniform(0.45, 0.9),
        )
        debris.data.materials.append(rust if index % 5 == 0 else basalt)

    for index in range(5):
        x = -19 + index * 9.5
        y = 36 + random.uniform(-2, 3)
        height = random.uniform(5.5, 9.5)
        add_cylinder(
            f"Far signal tower {index}",
            (x, y, -1.2 + height / 2),
            0.38,
            height,
            dead_metal,
            vertices=10,
        )
        add_point_light(
            f"Far warm pulse {index}",
            (x, y - 0.3, -0.7 + height),
            65.0,
            (1.0, 0.22, 0.035),
            1.2,
        )
        add_uv_sphere(
            f"Far lamp {index}",
            (x, y - 0.2, -0.7 + height),
            (0.18, 0.18, 0.18),
            ember,
            segments=12,
            rings=6,
        )

    for index in range(130):
        x = random.uniform(-28, 28)
        y = random.uniform(-3, 45)
        z = random.uniform(-0.3, 12.5)
        size = random.uniform(0.006, 0.026) * (1.0 + y / 90)
        add_uv_sphere(
            f"Suspended stardust {index}",
            (x, y, z),
            (size * 1.8, size, size),
            ember if index % 29 == 0 else sand_light,
            segments=8,
            rings=4,
        )

    # A stretched procedural noise field creates a Milky Way band with dark
    # dust lanes rather than a flat field of oversized dots.
    galaxy = bpy.data.materials.new("Procedural Milky Way")
    galaxy.use_nodes = True
    galaxy_nodes = galaxy.node_tree.nodes
    galaxy_links = galaxy.node_tree.links
    galaxy_nodes.clear()
    galaxy_output = galaxy_nodes.new("ShaderNodeOutputMaterial")
    galaxy_emission = galaxy_nodes.new("ShaderNodeEmission")
    galaxy_emission.inputs["Strength"].default_value = 0.72
    galaxy_texcoord = galaxy_nodes.new("ShaderNodeTexCoord")
    galaxy_mapping = galaxy_nodes.new("ShaderNodeMapping")
    galaxy_mapping.inputs["Rotation"].default_value[2] = math.radians(-18)
    galaxy_mapping.inputs["Scale"].default_value = (0.72, 5.8, 1.0)
    galaxy_clouds = galaxy_nodes.new("ShaderNodeTexNoise")
    galaxy_clouds.inputs["Scale"].default_value = 2.1
    galaxy_clouds.inputs["Detail"].default_value = 9.0
    galaxy_clouds.inputs["Roughness"].default_value = 0.72
    galaxy_clouds.inputs["Distortion"].default_value = 0.55
    galaxy_ramp = galaxy_nodes.new("ShaderNodeValToRGB")
    galaxy_ramp.color_ramp.elements.remove(galaxy_ramp.color_ramp.elements[1])
    galaxy_ramp.color_ramp.elements[0].position = 0.23
    galaxy_ramp.color_ramp.elements[0].color = (0.001, 0.003, 0.012, 1)
    for position, color in (
        (0.40, (0.012, 0.018, 0.055, 1)),
        (0.52, (0.055, 0.035, 0.12, 1)),
        (0.66, (0.16, 0.13, 0.24, 1)),
        (0.79, (0.44, 0.38, 0.46, 1)),
        (0.91, (0.72, 0.66, 0.58, 1)),
    ):
        element = galaxy_ramp.color_ramp.elements.new(position)
        element.color = color
    galaxy_links.new(galaxy_texcoord.outputs["Generated"], galaxy_mapping.inputs["Vector"])
    galaxy_links.new(galaxy_mapping.outputs["Vector"], galaxy_clouds.inputs["Vector"])
    galaxy_links.new(galaxy_clouds.outputs["Fac"], galaxy_ramp.inputs["Fac"])
    galaxy_links.new(galaxy_ramp.outputs["Color"], galaxy_emission.inputs["Color"])
    galaxy_links.new(galaxy_emission.outputs["Emission"], galaxy_output.inputs["Surface"])
    bpy.ops.mesh.primitive_plane_add(
        size=2,
        location=(0, 59, 11),
        rotation=(math.pi / 2, 0, 0),
    )
    galaxy_plane = bpy.context.object
    galaxy_plane.name = "Milky Way dust-lane backdrop"
    galaxy_plane.scale = (39, 19, 1)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    galaxy_plane.data.materials.append(galaxy)

    # A real horizon separates the dense near-ground storm from the deep sky.
    for index in range(520):
        x = random.uniform(-35, 35)
        y = random.uniform(51, 57)
        z = random.uniform(4.0, 24.0)
        size = random.uniform(0.008, 0.026)
        if index % 67 == 0:
            size *= 2.4
        add_uv_sphere(
            f"Deep sky star {index}",
            (x, y, z),
            (size, size, size),
            star_warm if index % 9 == 0 else star_cool,
            segments=8,
            rings=4,
        )

    for index in range(9):
        add_uv_sphere(
            f"Low dust bank {index}",
            (-24 + index * 6.0, 31 + (index % 3), 0.6 + (index % 2) * 0.5),
            (5.8, 2.2, 0.75 + (index % 3) * 0.18),
            sand_light,
            segments=20,
            rings=10,
        )

    add_area_light(
        "Dying sun",
        (22, 8, 17),
        3400,
        (1.0, 0.42, 0.12),
        10,
        (0, 18, 0),
    )
    add_area_light(
        "Cold storm bounce",
        (-16, 4, 10),
        1150,
        (0.18, 0.42, 0.45),
        13,
        (0, 16, 1),
    )
    camera = add_camera((0, -13, 4.7), (0, 18, 1.5), lens=42)
    camera.data.dof.use_dof = True
    camera.data.dof.focus_distance = 28
    camera.data.dof.aperture_fstop = 6.0
    configure_render("wasteland_panorama.webp", 2048, 1024, transparent=False, quality=82)
    bpy.context.scene.view_settings.look = "AgX - Medium Low Contrast"
    bpy.context.scene.view_settings.exposure = 1.15
    bpy.ops.render.render(write_still=True)


def render_station_beacon() -> None:
    reset_scene()
    iron = material("Shelter black iron", (0.032, 0.04, 0.041, 1), metallic=0.76, roughness=0.6)
    edge = material("Worn bronze edges", (0.22, 0.085, 0.025, 1), metallic=0.73, roughness=0.5)
    concrete = material("Dusty foundation", (0.12, 0.105, 0.085, 1), roughness=0.96)
    glass = material("Core pressure glass", (0.025, 0.11, 0.12, 0.42), metallic=0.08, roughness=0.08)
    insulation = material("Heat shield ceramic", (0.16, 0.17, 0.16, 1), metallic=0.12, roughness=0.76)
    cyan = material(
        "Living core cyan",
        (0.07, 0.54, 0.52, 1),
        roughness=0.22,
        emission=(0.03, 0.9, 0.82, 1),
        emission_strength=6.5,
    )
    amber = material(
        "Refuge amber",
        (0.82, 0.27, 0.045, 1),
        roughness=0.3,
        emission=(1.0, 0.16, 0.025, 1),
        emission_strength=5.0,
    )
    add_noise_detail(iron, (0.008, 0.012, 0.014, 1), (0.085, 0.075, 0.058, 1), scale=6.5, detail=8.0, bump_strength=0.42)
    add_noise_detail(edge, (0.055, 0.018, 0.006, 1), (0.38, 0.13, 0.025, 1), scale=5.0, detail=9.0, bump_strength=0.48)
    add_noise_detail(concrete, (0.045, 0.04, 0.035, 1), (0.24, 0.18, 0.12, 1), scale=8.0, detail=7.0, bump_strength=0.6)

    add_cylinder("Buried octagonal foundation", (0, 0, 0.2), 4.6, 0.4, concrete, vertices=12)
    add_cylinder("Subterranean shelter collar", (0, 0, 0.85), 3.5, 1.35, iron, vertices=20)
    add_cylinder("Lower service deck", (0, 0, 1.65), 3.85, 0.32, edge, vertices=24)
    add_cylinder("Tall armored habitation shaft", (0, 0, 3.85), 2.75, 4.2, iron, vertices=24)
    add_cylinder("Lower pressure ring", (0, 0, 2.0), 3.02, 0.25, edge, vertices=28)
    add_cylinder("Upper pressure ring", (0, 0, 5.75), 3.08, 0.3, edge, vertices=28)

    for index in range(12):
        angle = index * math.tau / 12
        add_box(
            f"Armor rib {index}",
            (math.cos(angle) * 2.68, math.sin(angle) * 2.68, 3.82),
            (0.24, 0.36, 3.45),
            edge if index % 2 else iron,
            bevel=0.04,
            rotation=(0, 0, angle),
        )

    # Side annexes, pressure doors and visible machinery establish human scale.
    for side in (-1, 1):
        add_box(f"Habitation annex {side}", (side * 3.15, -0.2, 2.25), (1.55, 2.45, 2.5), iron, bevel=0.18)
        add_box(f"Annex armored shutter {side}", (side * 3.18, -1.47, 2.3), (1.0, 0.15, 1.25), insulation, bevel=0.05)
        add_cylinder(f"Vertical coolant main {side}", (side * 2.98, 0.8, 4.05), 0.16, 4.8, edge, vertices=16)
        for vent in range(3):
            add_box(
                f"Heat vent {side} {vent}",
                (side * 2.76, -2.64, 2.7 + vent * 0.78),
                (0.72, 0.12, 0.36),
                insulation,
                bevel=0.03,
            )

    add_box("Main pressure door", (-0.82, -2.7, 2.75), (1.35, 0.18, 2.15), edge, bevel=0.14)
    add_box("Door inset", (-0.82, -2.82, 2.75), (0.83, 0.09, 1.48), iron, bevel=0.09)
    add_point_light("Door amber spill", (-0.82, -3.0, 3.15), 190, (1.0, 0.16, 0.025), 1.8)

    # An elevated maintenance deck makes the beacon read as monumental architecture.
    add_cylinder("Core maintenance deck", (0, 0, 6.25), 3.7, 0.36, iron, vertices=32)
    bpy.ops.mesh.primitive_torus_add(major_radius=3.35, minor_radius=0.07, major_segments=40, minor_segments=8, location=(0, 0, 6.92))
    bpy.context.object.name = "Maintenance guard rail"
    bpy.context.object.data.materials.append(edge)
    for index in range(16):
        angle = index * math.tau / 16
        add_cylinder(
            f"Guard rail post {index}",
            (math.cos(angle) * 3.35, math.sin(angle) * 3.35, 6.6),
            0.045,
            0.65,
            edge,
            vertices=10,
        )

    add_cylinder("Monumental glass core chamber", (0, 0, 8.65), 2.18, 3.65, glass, vertices=40)
    add_cylinder("Core chamber floor", (0, 0, 6.9), 2.52, 0.28, edge, vertices=32)
    add_cylinder("Core chamber crown", (0, 0, 10.42), 2.62, 0.34, iron, vertices=32)
    for index in range(12):
        angle = index * math.tau / 12
        add_box(
            f"Core chamber mullion {index}",
            (math.cos(angle) * 2.14, math.sin(angle) * 2.14, 8.66),
            (0.12, 0.16, 3.22),
            edge,
            bevel=0.025,
            rotation=(0, 0, angle),
        )

    add_uv_sphere("Contained beacon core", (0, -0.15, 8.65), (1.25, 1.25, 1.25), cyan, segments=48, rings=24)
    for rotation in ((math.pi / 2, 0, 0), (0, math.pi / 2, 0)):
        bpy.ops.mesh.primitive_torus_add(
            major_radius=1.43,
            minor_radius=0.055,
            major_segments=40,
            minor_segments=8,
            location=(0, -0.15, 8.65),
            rotation=rotation,
        )
        bpy.context.object.data.materials.append(amber)
    add_point_light("Core cyan spill", (0, -1.5, 8.65), 720, (0.02, 0.75, 0.7), 3.4)

    add_cylinder("Overhanging armored roof", (0, 0, 10.72), 3.25, 0.38, iron, vertices=32)
    bpy.ops.mesh.primitive_cone_add(vertices=32, radius1=2.75, radius2=0.82, depth=0.85, location=(0, 0, 11.32))
    bpy.context.object.data.materials.append(edge)
    add_cylinder("Long range antenna mast", (0.42, 0.1, 12.75), 0.095, 3.0, edge, vertices=12)
    for index, height in enumerate((11.9, 12.55, 13.2, 13.85)):
        add_box(
            f"Antenna vane {index}",
            (0.72, 0.1, height),
            (1.0 - index * 0.13, 0.08, 0.1),
            iron,
            bevel=0.02,
        )

    add_curve("Grounded power conduit", [(3.1, 0.5, 1.0), (4.2, 0.7, 0.55), (5.8, 1.3, 0.22)], 0.1, edge)
    add_curve("Signal feeder cable", [(-2.5, 0.9, 5.2), (-4.0, 1.2, 3.1), (-5.5, 1.7, 0.3)], 0.065, iron)

    for index in range(18):
        angle = index * math.tau / 18 + 0.2
        radius = 4.8 + (index % 4) * 0.42
        bpy.ops.mesh.primitive_ico_sphere_add(
            subdivisions=2,
            radius=0.18 + (index % 5) * 0.09,
            location=(math.cos(angle) * radius, math.sin(angle) * radius, 0.18),
        )
        bpy.context.object.scale.z = 0.52
        bpy.context.object.data.materials.append(concrete if index % 2 else iron)

    add_area_light("Amber key", (-8, -12, 15), 1700, (1.0, 0.31, 0.07), 7.5, (0, 0, 6.2))
    add_area_light("Cyan rim", (8, 3, 13), 1350, (0.04, 0.5, 0.53), 6.5, (0, 0, 7.0))
    camera = add_camera((13.5, -21.5, 11.5), (0, 0, 6.25), lens=64)
    camera.data.dof.use_dof = True
    camera.data.dof.focus_distance = 25.8
    camera.data.dof.aperture_fstop = 8.5
    configure_render("station_beacon.webp", 720, 1100, transparent=True, quality=86)
    bpy.context.scene.view_settings.exposure = 0.7
    bpy.ops.render.render(write_still=True)


def render_cockpit_overlay() -> None:
    reset_scene()
    black_alloy = material("Rover black alloy", (0.025, 0.031, 0.033, 1), metallic=0.78, roughness=0.48)
    worn_edge = material("Rover worn edge", (0.16, 0.12, 0.075, 1), metallic=0.78, roughness=0.6)
    rubber = material("Seal rubber", (0.012, 0.015, 0.016, 1), roughness=0.92)
    cyan = material(
        "Quiet cyan display",
        (0.025, 0.38, 0.4, 1),
        roughness=0.2,
        emission=(0.02, 0.7, 0.72, 1),
        emission_strength=3.0,
    )
    amber = material(
        "Quiet amber display",
        (0.55, 0.22, 0.045, 1),
        roughness=0.25,
        emission=(1.0, 0.21, 0.03, 1),
        emission_strength=2.6,
    )

    add_camera((0, -24, 0), (0, 0, 0), ortho_scale=19.2)

    add_box("Left pressure frame", (-4.65, 0, 0.1), (1.25, 1.1, 13.9), black_alloy, bevel=0.22, rotation=(0, -0.1, -0.09))
    add_box("Right pressure frame", (4.65, 0, 0.1), (1.25, 1.1, 13.9), black_alloy, bevel=0.22, rotation=(0, 0.1, 0.09))
    add_box("Left inner seal", (-3.95, -0.25, 0.2), (0.26, 0.4, 12.5), rubber, bevel=0.08, rotation=(0, -0.1, -0.07))
    add_box("Right inner seal", (3.95, -0.25, 0.2), (0.26, 0.4, 12.5), rubber, bevel=0.08, rotation=(0, 0.1, 0.07))
    add_curve("Upper panoramic arch", [(-4.4, 0, 6.7), (-2.6, 0, 7.75), (0, 0, 8.1), (2.6, 0, 7.75), (4.4, 0, 6.7)], 0.52, black_alloy)
    add_curve("Upper bronze wear line", [(-4.1, -0.35, 6.55), (-2.4, -0.35, 7.45), (0, -0.35, 7.72), (2.4, -0.35, 7.45), (4.1, -0.35, 6.55)], 0.075, worn_edge)

    add_box("Lower panoramic sill", (0, 0.05, -5.4), (8.8, 1.55, 1.15), black_alloy, bevel=0.24)
    add_box("Main navigation console", (0, -0.1, -7.2), (8.7, 3.0, 2.65), black_alloy, bevel=0.35, rotation=(0.11, 0, 0))
    add_box("Console worn lip", (0, -0.82, -5.96), (7.9, 0.35, 0.25), worn_edge, bevel=0.06)

    add_box("Central telemetry", (0, -1.72, -6.75), (3.4, 0.14, 0.82), cyan, bevel=0.12)
    for index in range(5):
        x = -1.32 + index * 0.66
        add_box(f"Telemetry division {index}", (x, -1.82, -6.72), (0.06, 0.05, 0.55), black_alloy, bevel=0.01)

    for side in (-1, 1):
        add_box(
            f"Side control slab {side}",
            (side * 3.15, -1.45, -6.9),
            (1.7, 0.16, 1.05),
            worn_edge,
            bevel=0.16,
            rotation=(0, 0, side * 0.04),
        )
        for index in range(3):
            add_cylinder(
                f"Status lamp {side} {index}",
                (side * (2.7 + index * 0.34), -1.62, -6.82),
                0.11,
                0.08,
                amber if index == 0 else cyan,
                vertices=16,
                rotation=(math.pi / 2, 0, 0),
            )
        add_box(
            f"Side brace {side}",
            (side * 4.1, -0.2, -4.45),
            (0.55, 0.8, 2.8),
            black_alloy,
            bevel=0.14,
            rotation=(0, 0, side * 0.16),
        )

    for side in (-1, 1):
        for index in range(4):
            z = -3.7 + index * 2.65
            add_cylinder(
                f"Frame bolt {side} {index}",
                (side * 4.12, -0.7, z),
                0.115,
                0.09,
                worn_edge,
                vertices=12,
                rotation=(math.pi / 2, 0, 0),
            )

    add_box("Roof sensor housing", (0, -0.05, 7.25), (2.2, 0.85, 0.65), black_alloy, bevel=0.14)
    add_cylinder("Roof lens", (0, -0.58, 7.22), 0.27, 0.12, cyan, vertices=20, rotation=(math.pi / 2, 0, 0))

    add_area_light("Warm cabin practical", (-5, -8, 7), 850, (1.0, 0.27, 0.07), 5, (0, 0, 0))
    add_area_light("Cold instrument bounce", (4, -7, -2), 700, (0.04, 0.55, 0.58), 4, (0, 0, -2))
    configure_render("rover_cockpit_overlay.webp", 1080, 1920, transparent=True, quality=82)
    bpy.ops.render.render(write_still=True)


render_wasteland_panorama()
render_station_beacon()
render_cockpit_overlay()

for output in sorted(OUTPUT_DIR.glob("*.webp")):
    print(f"{output.name}: {output.stat().st_size / 1024:.1f} KiB")
