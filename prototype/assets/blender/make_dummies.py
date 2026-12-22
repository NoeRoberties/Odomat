"""Génère les mannequins dans une scène « Dummies », sans toucher aux autres scènes.

Dans Blender ouvert : onglet Scripting, ouvrir ce fichier, Run Script.
En ligne de commande : blender --background --python make_dummies.py

Produit dummies.blend ici et un .glb par mannequin dans ../models/.
L'avant du modèle est -Y dans Blender, soit +Z dans Godot (face à la caméra).
"""
import math
from pathlib import Path

import bpy

HERE = Path(__file__).resolve().parent
MODELS = HERE.parent / "models"


def material(name, color, roughness=0.8, metallic=0.0):
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    if mat.node_tree is None:
        mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return mat


def finish(name, mat, bevel=0.0):
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(mat)
    for polygon in obj.data.polygons:
        polygon.use_smooth = len(polygon.vertices) == 4
    if bevel:
        modifier = obj.modifiers.new("Bevel", "BEVEL")
        modifier.width = bevel
        modifier.segments = 3
    return obj


def cylinder(name, mat, radius, depth, location, rotation=(0, 0, 0), bevel=0.0):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=32, radius=radius, depth=depth, location=location, rotation=rotation)
    return finish(name, mat, bevel)


def open_scene():
    """Repart d'une scène « Dummies » vide."""
    scene = bpy.data.scenes.get("Dummies") or bpy.data.scenes.new("Dummies")
    bpy.context.window.scene = scene
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj, do_unlink=True)


def build(name, attacking, display_x):
    before = set(bpy.context.scene.objects)
    wood = material("Wood", (0.36, 0.2, 0.09))
    cloth = material("ClothAttack" if attacking else "Cloth", (0.6, 0.07, 0.05) if attacking else (0.62, 0.48, 0.28))
    band = material("BandAttack" if attacking else "Band", (0.12, 0.1, 0.1) if attacking else (0.2, 0.3, 0.5))
    metal = material("Metal", (0.5, 0.52, 0.56), 0.35, 0.8)

    cylinder("Base", wood, 0.45, 0.12, (0, 0, 0.06), bevel=0.03)
    cylinder("Post", wood, 0.07, 0.7, (0, 0, 0.42))
    cylinder("Torso", cloth, 0.3, 0.7, (0, 0, 1.0), bevel=0.1)
    cylinder("Belt", band, 0.315, 0.1, (0, 0, 0.88), bevel=0.02)
    cylinder("Arms", wood, 0.06, 1.3, (0, 0, 1.2), (0, math.pi / 2, 0), bevel=0.02)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.23, location=(0, 0, 1.57))
    finish("Head", cloth)
    # Cible sur le torse.
    facing = (math.pi / 2, 0, 0)
    cylinder("TargetOuter", band, 0.17, 0.04, (0, -0.3, 1.12), facing)
    cylinder("TargetInner", metal, 0.08, 0.05, (0, -0.31, 1.12), facing)
    if attacking:
        for side in (-1, 1):
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.17, location=(side * 0.7, 0, 1.2))
            finish("Mace", metal)

    parts = [obj for obj in bpy.context.scene.objects if obj not in before]
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(MODELS / f"{name}.glb"), use_selection=True,
        use_active_scene=True, export_apply=True)
    # Décalage après l'export, pour voir les mannequins côte à côte dans Blender.
    for obj in parts:
        obj.location.x += display_x


open_scene()
build("dummy", attacking=False, display_x=-1.0)
build("attacking_dummy", attacking=True, display_x=1.0)
bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "dummies.blend"), copy=True)
