"""Génère le robot dans une scène « Robot », sans toucher aux autres scènes.

Dans Blender ouvert : onglet Scripting, ouvrir ce fichier, Run Script.
En ligne de commande : blender --background --python make_robot.py

Produit robot.blend ici et cinq .glb dans ../models/ : le corps et les quatre
modules par défaut. L'avant est +Y dans Blender, soit -Z dans Godot.

Les cotes sont relevées en pixels sur la turnaround ramenée à 2576 px de large :
  x : écart à l'axe du robot, d : profondeur, positive vers l'avant,
  y : hauteur dans l'image (vers le bas).
Les pièces doubles sont décrites une fois, côté droit, puis symétrisées.

Principe : volumes simples -> découpes booléennes -> remaillage et lissage, ce qui
donne les bords doux des coques -> décimation, avec les normales du modèle dense.
"""
import math
from pathlib import Path

import bmesh
import bpy
import numpy as np
from mathutils import Vector

HERE = Path(__file__).resolve().parent
MODELS = HERE.parent / "models"

GROUND = 1283.0
SCALE = 1.7 / 1022.0  # le robot mesure 1,70 m
SEGMENTS = 96

# Points d'attache (x, d, y). À reporter dans player/robot/robot.tscn.
ARM = (182.0, -20.0, 662.0)
LEGS = (0.0, 0.0, 935.0)
CORE = (0.0, 138.0, 739.0)

# Pivots des articulations, utilisés par l'animation de marche dans Godot.
ELBOW = (227.0, -28.0, 772.0)
HIP = (95.0, 4.0, 942.0)
KNEE = (104.0, 0.0, 1073.0)
ANKLE = (113.0, -8.0, 1200.0)

mirror = 1  # 1 : côté droit, -1 : côté gauche


def to_world(x, d, y):
    return Vector((mirror * x * SCALE, d * SCALE, (GROUND - y) * SCALE))


def smoothstep(low, high, value):
    t = np.clip((value - low) / (high - low), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# --- Matériaux ---------------------------------------------------------------

def material(name, color, roughness=0.35, metallic=0.0, emission=None, strength=0.0):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    if mat.node_tree is None:
        mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Emission Color"].default_value = (*(emission or color), 1.0)
    bsdf.inputs["Emission Strength"].default_value = strength
    return mat


def load_materials():
    visor = material("RobotVisor", (0.1, 0.01, 0.17), 0.12, strength=1.0)
    tree = visor.node_tree
    for node in [n for n in tree.nodes if n.type == "TEX_IMAGE"]:
        tree.nodes.remove(node)
    texture = tree.nodes.new("ShaderNodeTexImage")
    texture.image = paint_visor()
    bsdf = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    tree.links.new(texture.outputs["Color"], bsdf.inputs["Emission Color"])
    return {
        "shell": material("RobotShell", (0.76, 0.76, 0.74), 0.32),
        "limb": material("RobotLimb", (0.5, 0.54, 0.59), 0.34),
        "joint": material("RobotJoint", (0.17, 0.17, 0.18), 0.45),
        "visor": visor,
        "ring": material("RobotRing", (0.6, 0.2, 0.62), 0.25, 0.4, (0.75, 0.1, 0.85), 0.05),
        "recess": material("RobotRecess", (0.06, 0.01, 0.1), 0.4, emission=(0.3, 0.0, 0.55), strength=0.7),
        "tooth": material("RobotTooth", (0.45, 0.35, 0.6), 0.3),
        "energy": material("RobotEnergy", (0.15, 0.0, 0.22), 0.3, emission=(0.7, 0.04, 1.0), strength=1.4),
        "energy_hot": material("RobotEnergyHot", (0.2, 0.02, 0.25), 0.3, emission=(0.95, 0.16, 1.0), strength=1.8),
    }


# --- Formes ------------------------------------------------------------------

def add_mesh(name, bm, mats, smooth=True):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for mat in mats:
        mesh.materials.append(mat)
    for polygon in mesh.polygons:
        polygon.use_smooth = smooth
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def bridge(bm, rings):
    """Relie des anneaux successifs et ferme les deux bouts."""
    for a, b in zip(rings, rings[1:]):
        for i in range(len(a)):
            j = (i + 1) % len(a)
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])


def interpolate(rings, y):
    """Interpolation lisse (Hermite) des profils entre deux cotes relevées."""
    last = len(rings) - 1
    i = next((k for k in range(last) if y <= rings[k + 1][0]), last - 1)
    a, b = rings[i], rings[i + 1]
    span = b[0] - a[0]
    t = (y - a[0]) / span

    def slope(k, c):
        lo, hi = rings[max(k - 1, 0)], rings[min(k + 1, last)]
        return (hi[c] - lo[c]) / (hi[0] - lo[0])

    return [(2 * t**3 - 3 * t**2 + 1) * a[c] + (t**3 - 2 * t**2 + t) * slope(i, c) * span
            + (3 * t**2 - 2 * t**3) * b[c] + (t**3 - t**2) * slope(i + 1, c) * span
            for c in range(1, 5)]


def loft(name, mat, rings, top=6.0, bottom=6.0, power=2.4, deform=None, grow=0.0):
    """Volume défini par des sections (y, x, d, demi-largeur, demi-profondeur).

    `top` / `bottom` : rayon d'arrondi des bouts. `power` : 2 = ellipse, plus = carré.
    `deform(x, d, y)` renvoie la hauteur corrigée. `grow` épaissit la section.
    """
    start, end = rings[0][0], rings[-1][0]
    heights = {start + (end - start) * k / 16 for k in range(17)}
    for k in range(8):
        rounding = 1 - math.cos(math.pi / 2 * k / 7)
        heights.add(start + top * rounding)
        heights.add(end - bottom * rounding)

    def inset(distance, radius):
        if distance >= radius:
            return 0.0
        return radius - math.sqrt(max(radius**2 - (radius - distance)**2, 0.0))

    bm = bmesh.new()
    vertex_rings = []
    previous = None
    for y in sorted(heights):
        if previous is not None and y - previous < 0.05:
            continue
        previous = y
        x, d, rx, ry = interpolate(rings, y)
        shrink = max(inset(y - start, top), inset(end - y, bottom)) - grow
        rx, ry = max(rx - shrink, 1.0), max(ry - shrink, 1.0)
        ring = []
        for s in range(SEGMENTS):
            angle = math.tau * s / SEGMENTS
            c, n = math.cos(angle), math.sin(angle)
            px = x + rx * math.copysign(abs(c) ** (2 / power), c)
            pd = d + ry * math.copysign(abs(n) ** (2 / power), n)
            ring.append(bm.verts.new(to_world(px, pd, deform(px, pd, y) if deform else y)))
        vertex_rings.append(ring)
    bridge(bm, vertex_rings)
    return add_mesh(name, bm, [mat] if mat else [])


def tube(name, mat, points):
    """Doigt ou manchon : chaîne lissée de sphères (x, d, y, rayon)."""
    centers = [Vector(p[:3]) for p in points]
    samples = []
    for i in range(len(points) - 1):
        before = centers[max(i - 1, 0)]
        after = centers[min(i + 2, len(points) - 1)]
        m0 = (centers[i + 1] - before) / (2 if i else 1)
        m1 = (after - centers[i]) / (2 if i + 2 < len(points) else 1)
        for k in range(6 + (i == len(points) - 2)):
            t = k / 6
            position = ((2 * t**3 - 3 * t**2 + 1) * centers[i] + (t**3 - 2 * t**2 + t) * m0
                        + (3 * t**2 - 2 * t**3) * centers[i + 1] + (t**3 - t**2) * m1)
            samples.append((position, points[i][3] * (1 - t) + points[i + 1][3] * t))
    tangents = [(samples[min(i + 1, len(samples) - 1)][0] - samples[max(i - 1, 0)][0]).normalized()
                for i in range(len(samples))]
    side = tangents[0].orthogonal().normalized()
    bm = bmesh.new()
    rings = []

    def add_ring(center, radius, tangent):
        nonlocal side
        side = (side - tangent * side.dot(tangent)).normalized()
        other = tangent.cross(side)
        rings.append([bm.verts.new(to_world(*(center + (side * math.cos(a) + other * math.sin(a)) * radius)))
                      for a in (math.tau * s / 20 for s in range(20))])

    caps = [math.pi / 2 * k / 6 for k in range(1, 6)]
    for angle in reversed(caps):
        add_ring(samples[0][0] - tangents[0] * samples[0][1] * math.sin(angle),
                 samples[0][1] * math.cos(angle), tangents[0])
    for (center, radius), tangent in zip(samples, tangents):
        add_ring(center, radius, tangent)
    for angle in caps:
        add_ring(samples[-1][0] + tangents[-1] * samples[-1][1] * math.sin(angle),
                 samples[-1][1] * math.cos(angle), tangents[-1])
    bridge(bm, rings)
    return add_mesh(name, bm, [mat] if mat else [])


def lathe(name, mats, center, profile, axis, segments=64):
    """Révolution d'un profil (rayon, avancée, n° de matériau) autour de X, D ou Y."""
    cx, cd, cy = center
    bm = bmesh.new()
    rings = []
    for radius, forward, _ in profile:
        ring = []
        for s in range(segments):
            u = math.cos(math.tau * s / segments) * radius
            v = math.sin(math.tau * s / segments) * radius
            offset = {"X": (forward, u, v), "D": (u, forward, v), "Y": (u, v, forward)}[axis]
            ring.append(bm.verts.new(to_world(cx + offset[0], cd + offset[1], cy + offset[2])))
        rings.append(ring)
    bridge(bm, rings)
    for index, face in enumerate(bm.faces):
        band = index // segments
        if index == len(bm.faces) - 2:
            band = 0
        elif index == len(bm.faces) - 1:
            band = len(profile) - 1
        face.material_index = profile[band][2]
    return add_mesh(name, bm, mats)


def barrel(name, mat, center, radius, half_length, grooves, roundness=0.8):
    """Articulation bombée d'axe X, avec des rainures."""
    profile = []
    steps = 16
    for k in range(steps + 1):
        f = -half_length + 2 * half_length * k / steps
        profile.append((f, radius * math.sqrt(max(1 - (f / half_length * roundness) ** 2, 0.0))))
    for groove in grooves:
        base = radius * math.sqrt(1 - (groove / half_length * roundness) ** 2)
        profile = [p for p in profile if abs(p[0] - groove) > 2.4]
        profile += [(groove - 2.0, base), (groove - 1.2, base - 4), (groove + 1.2, base - 4), (groove + 2.0, base)]
    profile.sort()
    return shade_by_angle(lathe(name, [mat], center, [(r, f, 0) for f, r in profile], "X", 48))


def prism(name, mat, center, outline, back, front, front_scale=1.0):
    """Extrusion en profondeur d'un contour (x, y), avec une face avant réduite."""
    cx, cy = center
    bm = bmesh.new()
    middle = front - (front - back) * 0.4
    rings = [[bm.verts.new(to_world(cx + x * k, d, cy + y * k)) for x, y in outline]
             for d, k in ((back, 1.0), (middle, 1.0), (front, front_scale))]
    bridge(bm, rings)
    return add_mesh(name, bm, [mat] if mat else [], smooth=False)


def shade_by_angle(obj, degrees=35.0):
    obj.data.set_sharp_from_angle(angle=math.radians(degrees))
    return obj


# --- Découpe et finition -----------------------------------------------------

def apply_modifiers(obj):
    """Fige les modificateurs sans dépendre de la sélection."""
    graph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(graph), depsgraph=graph)
    old = obj.data
    obj.modifiers.clear()
    obj.data = mesh
    bpy.data.meshes.remove(old)


def sculpt(obj, cuts=(), voxel=1.9, soften=8, faces=3000):
    """Retire `cuts` du volume, adoucit les bords, puis allège le maillage."""
    mat = obj.data.materials[0]
    for cut in cuts:
        modifier = obj.modifiers.new("Cut", "BOOLEAN")
        modifier.operation = "DIFFERENCE"
        modifier.solver = "EXACT"
        modifier.object = cut
    remesh = obj.modifiers.new("Remesh", "REMESH")
    remesh.mode = "VOXEL"
    remesh.voxel_size = voxel * SCALE
    remesh.use_smooth_shade = True
    smooth = obj.modifiers.new("Smooth", "SMOOTH")
    smooth.factor = 0.5
    smooth.iterations = soften
    apply_modifiers(obj)
    for cut in cuts:
        bpy.data.objects.remove(cut, do_unlink=True)

    dense = obj.copy()
    dense.data = obj.data.copy()
    bpy.context.scene.collection.objects.link(dense)
    # Decimate compte en triangles : deux par face du maillage dense.
    decimate = obj.modifiers.new("Decimate", "DECIMATE")
    decimate.ratio = min(1.0, faces / (2 * len(obj.data.polygons)))
    normals = obj.modifiers.new("Normals", "DATA_TRANSFER")
    normals.object = dense
    normals.use_loop_data = True
    normals.data_types_loops = {"CUSTOM_NORMAL"}
    normals.loop_mapping = "POLYINTERP_NEAREST"
    apply_modifiers(obj)
    bpy.data.objects.remove(dense, do_unlink=True)
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    return obj


# --- Tête --------------------------------------------------------------------

HEAD_D, HEAD_Y = 8.0, 424.0
VISOR_TOP, VISOR_BOTTOM = 370.0, 530.0


def visor_radius(y):
    """La visière est presque verticale : elle affleure le casque et la mâchoire."""
    offset = (y - HEAD_Y) / 90.0
    return 158.5 - 5.0 * offset * offset


def dome_edge(d):
    return 397.0 + 0.067 * (d - HEAD_D)


def jaw_edge(d):
    return 482.0 + 0.2 * (d - HEAD_D)


def jaw_bottom(d):
    return 560.0 + 0.24 * (d - HEAD_D)


def paint_visor(width=4096, height=768):
    """Peint l'émission de la visière : écran, yeux en matrice de points, bandeau arrière."""
    azimuth, y = np.meshgrid(
        (np.arange(width) + 0.5) / width * math.tau - math.pi,
        VISOR_BOTTOM + (np.arange(height) + 0.5) / height * (VISOR_TOP - VISOR_BOTTOM))
    x = visor_radius(y) * np.sin(azimuth)
    depth = visor_radius(y) * np.cos(azimuth)
    border = np.minimum(y - dome_edge(depth + HEAD_D), jaw_edge(depth + HEAD_D) - y)

    def blend(image, color, amount):
        return image + (np.array(color) - image) * amount[..., None]

    split = 17.0  # séparation écran / bandeau, en profondeur
    image = np.zeros((height, width, 3))
    image[:] = (0.1, 0.0, 0.17)
    # Écran avant, plus lumineux vers le bas et le centre.
    image = blend(image, (0.24, 0.005, 0.34),
                  smoothstep(380, 510, y) * smoothstep(40, 150, depth) * 0.9)
    # Bandeau arrière : cœur lumineux dans un cadre violet.
    back = smoothstep(split, split - 4, depth)
    image = blend(image, (0.3, 0.02, 0.42), back)
    image = blend(image, (0.8, 0.13, 0.95), back * smoothstep(4, 20, border) * smoothstep(split - 8, split - 30, depth))
    image = blend(image, (1.0, 0.3, 1.0), back * smoothstep(14, 36, border) * smoothstep(split - 20, split - 70, depth))
    # Liserés.
    image = blend(image, (0.65, 0.1, 0.85), np.exp(-((depth - split) / 1.6) ** 2) * 0.9)
    image = blend(image, (0.5, 0.05, 0.7), np.exp(-((border - 3.0) / 1.8) ** 2) * 0.6)

    cell, columns, rows = 3.7, 8, 15
    for side in (-1, 1):
        u = (x - side * 62.0) / cell + columns / 2
        v = (y - 455.0) / cell + rows / 2
        gap = np.hypot(np.maximum(np.abs(u - columns / 2) - columns / 2, 0),
                       np.maximum(np.abs(v - rows / 2) - rows / 2, 0)) * cell
        front = depth > 0
        image = blend(image, (0.6, 0.05, 0.8), np.exp(-(gap / 9.0) ** 1.3) * front * 0.4)
        column, row = np.floor(u), np.floor(v)
        margin = np.where(np.minimum(row, rows - 1 - row) == 0, 2,
                          np.where(np.minimum(row, rows - 1 - row) == 1, 1, 0))
        inside = ((row >= 0) & (row < rows) & (column >= margin) & (column < columns - margin) & front)
        image = blend(image, (0.72, 0.72, 0.75), inside * 1.0)
        dot = np.maximum(np.abs(u - column - 0.5), np.abs(v - row - 0.5))
        image = blend(image, (1.0, 1.0, 1.0), inside * smoothstep(0.46, 0.36, dot))

    srgb = np.where(image <= 0.0031308, image * 12.92, 1.055 * np.maximum(image, 1e-6) ** (1 / 2.4) - 0.055)
    pixels = np.ones((height, width, 4), dtype=np.float32)
    pixels[..., :3] = np.clip(srgb, 0, 1)
    old = bpy.data.images.get("RobotVisor")
    if old is not None:
        bpy.data.images.remove(old)
    result = bpy.data.images.new("RobotVisor", width, height)
    result.pixels.foreach_set(pixels.ravel())
    result.filepath_raw = str(Path(bpy.app.tempdir) / "robot_visor.png")
    result.file_format = "PNG"
    result.save()
    result.pack()
    return result


def build_visor(mat):
    """Bande dépliée en azimut / hauteur pour la texture."""
    bm = bmesh.new()
    layer = bm.loops.layers.uv.new("UVMap")
    columns, rows = 96, 20
    grid, heights = [], {}
    for r in range(rows + 1):
        line = []
        for c in range(columns + 1):
            azimuth = math.tau * c / columns - math.pi
            # Dépasse de peu sous le casque et dans la mâchoire.
            depth = HEAD_D + 158 * math.cos(azimuth)
            low, high = jaw_edge(depth) + 5, dome_edge(depth) - 5
            y = low + (high - low) * r / rows
            heights[r, c] = (VISOR_BOTTOM - y) / (VISOR_BOTTOM - VISOR_TOP)
            line.append(bm.verts.new(to_world(visor_radius(y) * math.sin(azimuth),
                                              HEAD_D + visor_radius(y) * math.cos(azimuth), y)))
        grid.append(line)
    for r in range(rows):
        for c in range(columns):
            corners = ((r, c), (r, c + 1), (r + 1, c + 1), (r + 1, c))
            face = bm.faces.new([grid[i][j] for i, j in corners])
            for loop, (i, j) in zip(face.loops, corners):
                loop[layer].uv = (j / columns, heights[i, j])
    obj = add_mesh("Visor", bm, [mat])
    if obj.data.polygons[0].normal.dot(obj.data.polygons[0].center - to_world(0, HEAD_D, HEAD_Y)) < 0:
        obj.data.flip_normals()
    return obj


def build_head(m):
    def ball(name, mats, radius, last):
        angles = [math.radians(0.3 + (last - 0.3) * k / 48) for k in range(49)]
        return lathe(name, mats, (0, HEAD_D, HEAD_Y),
                     [(radius * math.sin(a), -radius * math.cos(a), 0) for a in angles], "Y", 96)

    dome = ball("Dome", [m["shell"]], 163.0, 95)
    # Retire tout ce qui dépasse sous le bord incliné, puis creuse l'intérieur.
    below = loft("Below", None, [(0, 0, HEAD_D, 200, 200), (120, 0, HEAD_D, 200, 200)], 0.1, 0.1, 6.0,
                 lambda x, d, y: dome_edge(d) + y)
    hollow = ball("Hollow", [], 150.0, 100)
    jaw = loft("Jaw", m["shell"], [
        (0, 0, 8, 160, 160), (0.35, 0, 6, 155, 156), (0.7, 0, 1, 138, 142), (1, 0, -5, 113, 119)],
        0.02, 0.1, 2.1, lambda x, d, y: jaw_edge(d) + (jaw_bottom(d) - jaw_edge(d)) * y)
    throat = loft("Throat", None, [(0, 0, -5, 101, 106), (60, 0, -5, 101, 106)], 0.1, 0.1, 2.1,
                  lambda x, d, y: jaw_bottom(d) - 16 + y)
    return [
        sculpt(dome, [below, hollow], voxel=1.5, soften=10, faces=8000),
        sculpt(jaw, [throat], voxel=1.5, soften=10, faces=6000),
        build_visor(m["visor"]),
        # Fond de gorge et cou.
        loft("ThroatLiner", m["joint"], [(0, 0, -5, 103, 108), (6, 0, -5, 103, 108)], 1, 1, 2.1,
             lambda x, d, y: jaw_bottom(d) - 17 + y),
        shade_by_angle(lathe("Neck", [m["joint"]], (0, -6, 0), [
            (70, 520, 0), (70, 572, 0), (67, 574, 0), (67, 578, 0), (72, 580, 0), (72, 640, 0)], "Y")),
    ]


# --- Corps -------------------------------------------------------------------

def build_body(m):
    parts = build_head(m)
    torso = loft("Torso", m["shell"], [
        (570, 0, -14, 122, 92), (595, 0, -14, 138, 112), (640, 0, -5, 146, 133),
        (680, 0, 0, 151, 142), (740, 0, 3, 160, 144), (800, 0, 6, 153, 135),
        (860, 0, 6, 133, 117)], 20, 9, 3.0,
        # Le col s'incline vers l'avant et le bas descend légèrement.
        lambda x, d, y: (y + max(650 - y, 0) / 80 * 24 * min(max(d + 10, 0) / 95, 1)
                         + max(y - 760, 0) / 100 * 9 * d / 117))
    cuts = [
        loft("Collar", None, [(480, 0, -6, 83, 83), (628, 0, -6, 83, 83)], 1, 1, 2.0),
        lathe("CoreHole", [], (0, 0, CORE[2]), [(72, 118, 0), (72, 200, 0)], "D"),
        lathe("Socket", [], (0, -20, 665), [(75, 128, 0), (75, 220, 0)], "X"),
        lathe("Socket", [], (0, -20, 665), [(75, -128, 0), (75, -220, 0)], "X"),
    ]
    parts.append(sculpt(torso, cuts, voxel=1.7, soften=10, faces=12000))
    parts.append(shade_by_angle(lathe("CoreSeat", [m["joint"]], (0, 0, CORE[2]),
                                      [(71, 112, 0), (71, 124, 0)], "D")))
    parts.append(shade_by_angle(loft("Waist", m["joint"], [
        (845, 0, 5, 121, 104), (895, 0, 5, 121, 104)], 1, 1, 2.6), 60))
    parts.append(sculpt(loft("Pelvis", m["shell"], [
        (870, 0, 8, 135, 112), (897, 0, 7, 134, 109), (912, 0, 7, 124, 105), (940, 0, 9, 92, 95),
        (968, 0, 9, 61, 78), (990, 0, 6, 44, 58)], 6, 12, 2.5,
        lambda x, d, y: y + max(950 - y, 0) / 80 * 7 * d / 112), faces=4000))

    global mirror
    for mirror in (1, -1):
        parts.append(shade_by_angle(lathe("SocketRing", [m["joint"]], (0, -20, 665), [
            (74, 120, 0), (74, 139, 0), (71, 143, 0), (67, 143, 0), (64, 139, 0),
            (62, 133, 0), (50, 133, 0)], "X")))
        parts.append(shade_by_angle(barrel("Hip", m["joint"], (84, 4, 942), 66, 62, (22,), 0.99)))
    mirror = 1
    return parts


# --- Modules par défaut ------------------------------------------------------

def build_arm(m):
    shell, limb, joint = m["shell"], m["limb"], m["joint"]
    upper = loft("UpperArm", limb, [
        (606, 178, -20, 46, 58), (640, 180, -20, 50, 59), (672, 186, -21, 49, 57),
        (705, 200, -26, 44, 50), (740, 214, -30, 43, 46), (766, 222, -32, 45, 48)], 46, 4, 2.15,
        # Le bas est coupé perpendiculairement au bras.
        lambda x, d, y: y - max(y - 700, 0) / 66 * 0.33 * (x - 222))
    forearm = loft("Forearm", shell, [
        (775, 236, -25, 46, 53), (800, 240, -22, 51, 57), (840, 249, -14, 54, 59),
        (880, 256, 0, 52, 54), (903, 258, 6, 49, 50)], 5, 5, 2.5,
        lambda x, d, y: (y - max(835 - y, 0) / 60 * 0.35 * (x - 240)
                         - max(y - 850, 0) / 53 * 0.26 * (d - 6)))
    upper_parts = [
        sculpt(upper, [tube("Cut", None, [(214, -30, 757, 37), (240, -30, 830, 37)])], faces=3500),
        barrel("Elbow", joint, ELBOW, 39, 37, (-11, 11)),
    ]
    forearm_parts = [
        sculpt(forearm, [tube("Cut", None, [(222, -26, 730, 39), (238, -24, 775, 39)]),
                         tube("Cut", None, [(260, 8, 928, 42), (266, 10, 980, 42)])], faces=3500),
        loft("Wrist", joint, [(870, 260, 7, 34, 40), (925, 268, 14, 32, 40)], 2, 2, 2.2),
        sculpt(loft("Palm", shell, [
            (897, 268, 13, 31, 42), (922, 273, 17, 37, 50), (952, 275, 19, 36, 50),
            (973, 275, 20, 33, 48)], 7, 5, 2.8, lambda x, d, y: y - 0.2 * (d - 19)),
            voxel=1.5, faces=2500),
        tube("Thumb", shell, [(250, 46, 910, 14), (229, 62, 924, 15), (217, 70, 944, 14), (213, 72, 964, 12)]),
    ]
    for d, tip in ((52, 1006), (21, 1015), (-9, 1010)):
        forearm_parts.append(tube("Finger", shell, [
            (283, d, 962, 14.0), (285, d + 3, 984, 14.0), (276, d + 6, tip - 6, 13.0), (262, d + 8, tip + 4, 11.0)]))
    side = "Right" if mirror > 0 else "Left"
    return [(f"{side}UpperArm", None, upper_parts, to_world(*ARM)),
            (f"{side}Forearm", f"{side}UpperArm", forearm_parts, to_world(*ELBOW))]


HEXAGON = [(-38, 0), (-21, -33), (21, -33), (38, 0), (21, 33), (-21, 33)]


def build_leg(m):
    shell, limb, joint = m["shell"], m["limb"], m["joint"]

    def slanted(x, _d, y):
        # Le haut de la cuisse descend vers l'intérieur, le long du bassin.
        return y + min(max(1030 - y, 0) / 115, 1) * 0.62 * max(162 - x, 0)

    def lobed(x, d, y):
        # Le tibia descend sur les côtés et s'ouvre en arche devant et derrière.
        lobe = math.cos(math.pi / 2 * min(abs(d + 18) / 84, 1.0)) ** 2
        return y + max(y - 1130, 0) / 57 * 46 * lobe

    shin_rings = [(1078, 106, 3, 55, 62), (1105, 107, 0, 60, 69), (1140, 109, -7, 67, 75),
                  (1187, 112, -12, 71, 78)]

    def notch(growth):
        """Dégagement de la genouillère à l'avant et de l'articulation à l'arrière."""
        # Les pointes rejoignent la fente entre cuisse et tibia, de part et d'autre.
        front = [(x * growth, y * growth) for x, y in HEXAGON]
        front[0:1] = [(-46, 5), (-80, 5), (-80, -10), (-46, -10)]
        front[6:7] = [(46, -10), (80, -10), (80, 5), (46, 5)]
        back = [(-80, 4), (-80, -4), (-40, -4), (-30, -19), (30, -19), (40, -4), (80, -4),
                (80, 4), (40, 4), (30, 17), (-30, 17), (-40, 4)]
        return [prism("Cut", None, (117, 1079), front, 20, 130),
                prism("Cut", None, (104, 1073), back, -130, -24)]

    thigh = loft("Thigh", limb, [
        (915, 104, 9, 57, 66), (960, 101, 10, 62, 71), (1000, 100, 10, 62, 70),
        (1040, 103, 7, 60, 65), (1070, 104, 5, 57, 61)], 5, 5, 2.7, slanted)
    foot = loft("Foot", shell, [
        (1192, 117, 8, 62, 66), (1212, 119, 10, 70, 90), (1238, 121, 14, 77, 107),
        (1262, 123, 18, 80, 116), (1283, 123, 19, 80, 117)], 16, 5, 2.4)
    ankle_space = loft("Cut", None, shin_rings, 0.5, 0.5, 2.8, lambda x, d, y: lobed(x, d, y) + 7, grow=15)
    side = "Right" if mirror > 0 else "Left"
    return [
        (f"{side}Thigh", None,
         [sculpt(thigh, notch(1.16), voxel=1.1, soften=16, faces=5000)], to_world(*HIP)),
        (f"{side}KneeCap", f"{side}Thigh",
         [sculpt(prism("KneeCapShell", shell, (117, 1079), HEXAGON, 30, 83, 0.72),
                 voxel=1.2, soften=10, faces=1400)], to_world(*KNEE)),
        (f"{side}Shin", f"{side}Thigh",
         [sculpt(loft("ShinShell", shell, shin_rings, 5, 5, 2.8, lobed),
                 notch(1.16), voxel=1.1, soften=16, faces=5500),
          barrel("KneeJoint", joint, KNEE, 50, 50, (-13, 13))], to_world(*KNEE)),
        (f"{side}Foot", f"{side}Shin",
         [sculpt(foot, [ankle_space], voxel=1.3, soften=14, faces=5000),
          barrel("AnkleJoint", joint, ANKLE, 56, 58, (-15, 15))], to_world(*ANKLE)),
    ]


def build_legs(m):
    global mirror
    pieces = []
    for mirror in (1, -1):
        pieces += build_leg(m)
    mirror = 1
    return pieces


def build_core(m):
    mats = [m["ring"], m["recess"], m["energy"], m["energy_hot"]]
    center = (0, 0, CORE[2])
    parts = [
        shade_by_angle(lathe("CoreRing", mats, center, [
            (68, 118, 0), (68, 146, 0), (66.5, 150, 0), (59, 160, 0), (56, 161, 0),
            (52, 158, 0), (50, 153, 0), (49, 133, 1), (1, 133, 1)], "D")),
        shade_by_angle(lathe("EnergyBase", mats, center, [
            (38, 128, 2), (38, 137, 2), (36.5, 139, 1), (1, 139, 1)], "D")),
        lathe("EnergyRing", mats, center, [
            (34, 134, 3), (34, 143, 3), (32, 146, 3), (28, 146, 3), (26, 143, 3), (26, 134, 3)], "D"),
        lathe("EnergyHeart", mats, center, [
            (21, 134, 3), (21, 143, 3), (19, 147, 3), (14, 150, 3), (7, 152, 3), (1, 152.5, 3)], "D"),
    ]
    for index in range(10):
        angle = math.tau * index / 10
        c, s = math.cos(angle), math.sin(angle)
        outline = [(c * r - s * t, s * r + c * t) for r, t in ((39, -4), (50, -5), (50, 5), (39, 4))]
        parts.append(prism("Tooth", m["tooth"], (0, CORE[2]), outline, 128, 149))
    return parts


# --- Assemblage --------------------------------------------------------------

def open_scene():
    """Repart d'une scène « Robot » vide."""
    scene = bpy.data.scenes.get("Robot") or bpy.data.scenes.new("Robot")
    bpy.context.window.scene = scene
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    return scene


def merge(name, parts, pivot):
    """Fusionne des volumes en un objet dont l'origine est le pivot."""
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = obj.data.name = name
    for layer in obj.data.uv_layers:  # la fusion désactive l'UV de la visière
        obj.data.uv_layers.active = layer
        layer.active_render = True
    bpy.context.scene.cursor.location = pivot
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    return obj


def assemble(name, pieces, anchor):
    """Assemble des pièces (nom, parent, volumes, pivot) et exporte `name`.glb.

    Chaque pièce reste un nœud séparé : c'est ce qui permet de l'animer dans Godot.
    """
    root = bpy.data.objects.new(name, None)
    root.empty_display_size = 0.05
    bpy.context.scene.collection.objects.link(root)
    objects, pivots = {None: root}, {None: anchor}
    for piece, parent, parts, pivot in pieces:
        obj = merge(piece, parts, pivot)
        obj.parent = objects[parent]
        obj.location = pivot - pivots[parent]
        objects[piece], pivots[piece] = obj, pivot
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects.values():
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(MODELS / f"{name}.glb"), use_selection=True,
        use_active_scene=True, export_apply=True)
    root.location = anchor
    triangles = sum(len(p.vertices) - 2 for obj in objects.values() if obj.data for p in obj.data.polygons)
    x, y, z = anchor
    print(f"{name} : {triangles} triangles, attache Godot ({x:.3f}, {z:.3f}, {-y:.3f})")


def main():
    global mirror
    scene = open_scene()
    m = load_materials()
    origin = Vector((0, 0, 0))
    assemble("robot_body", [("Body", None, build_body(m), origin)], origin)
    assemble("robot_right_arm", build_arm(m), to_world(*ARM))
    mirror = -1
    assemble("robot_left_arm", build_arm(m), to_world(*ARM))
    mirror = 1
    assemble("robot_legs", build_legs(m), to_world(*LEGS))
    assemble("robot_core", [("Core", None, build_core(m), to_world(*CORE))], to_world(*CORE))
    bpy.data.libraries.write(str(HERE / "robot.blend"), {scene}, fake_user=True, compress=True)


main()
