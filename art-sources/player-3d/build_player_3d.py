"""Odomat - 3D Player robot (model + skeleton + animations).

Run:
    blender -b --factory-startup --python art-sources/player-3d/build_player_3d.py

Outputs:
    godot-project/odomat/Assets/Player/3D/player.glb   (Godot model, skinned, 6 animations)
    art-sources/player-3d/player.blend                 (editable Blender scene)
    art-sources/player-3d/player_hero.png              (cel-shaded preview)
    art-sources/player-3d/player_turnaround.png
    art-sources/player-3d/player_animations.png

Modules (one skinned mesh each, all on the same skeleton, toggle visibility in Godot):
    Legs, ChestHead, LeftArm_Default, LeftArm_Cannon, RightArm_Default, RightArm_Sword

Animations (Godot loops the ones ending in "-loop" and strips the suffix):
    idle-loop, walk-loop, attack_sword, shoot, hurt, death
"""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
GLB = os.path.join(REPO, "godot-project", "odomat", "Assets", "Player", "3D", "player.glb")
TMP = os.path.join(HERE, "_tiles")
os.makedirs(TMP, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 24


# =========================================================================== materials
def make_mat(name, color, rough=0.45, metal=0.0, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*color, 1.0)
        b.inputs["Emission Strength"].default_value = emit
    m.diffuse_color = (*color, 1.0)
    m["base"] = color
    m["emit"] = emit
    return m


WHITE = make_mat("Shell_White", (0.88, 0.88, 0.9), rough=0.3)
SHADE = make_mat("Shell_Grey", (0.42, 0.42, 0.47), rough=0.4)
JOINT = make_mat("Joint_Dark", (0.06, 0.055, 0.075), rough=0.45, metal=0.5)
METAL = make_mat("Gun_Metal", (0.11, 0.09, 0.15), rough=0.35, metal=0.7)
STEEL = make_mat("Gun_Steel", (0.09, 0.15, 0.2), rough=0.25, metal=0.8)
PLUM = make_mat("Gun_Plum", (0.16, 0.02, 0.11), rough=0.4)
MAGENTA = make_mat("Neon_Magenta", (0.8, 0.02, 0.62), rough=0.3, emit=1.5)
VISOR = make_mat("Visor", (0.72, 0.02, 0.6), rough=0.1, emit=1.0)
EYE = make_mat("Eyes", (1.0, 1.0, 1.0), emit=4.0)
SOLE = make_mat("Sole_Brown", (0.2, 0.07, 0.02), rough=0.8)
BLADE = make_mat("Sword_Blade", (1.0, 0.22, 0.85), rough=0.2, emit=5.0)


# =========================================================================== mesh helpers
def to_obj(name, bm, mat, bone, module, bevel=0.0, seg=2, angle=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    if bevel:
        b = o.modifiers.new("Bevel", "BEVEL")
        b.width = bevel
        b.segments = seg
        if angle is not None:
            b.limit_method = "ANGLE"
            b.angle_limit = math.radians(angle)
        else:
            b.limit_method = "NONE"
        w = o.modifiers.new("WNormal", "WEIGHTED_NORMAL")
        w.keep_sharp = True
    o["bone"] = bone
    o["module"] = module
    return o


def basis(d, up_hint=None):
    """Rotation matrix whose Z axis is d."""
    d = Vector(d).normalized()
    up = "X" if abs(d.y) > 0.9 else "Y"
    return d.to_track_quat("Z", up).to_matrix().to_4x4()


def ellipsoid(name, c, r, mat, bone, module, deform=None, segs=20):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=segs // 2, radius=1.0)
    for v in bm.verts:
        if deform:
            v.co = deform(v.co.copy())
        v.co = Vector((v.co.x * r[0], v.co.y * r[1], v.co.z * r[2])) + Vector(c)
    return to_obj(name, bm, mat, bone, module)


def rbox(name, c, size, rad, mat, bone, module, rot=None, axes=None, seg=2):
    """Rounded box. `rot`: Euler degrees, or `axes`: (x, y, z) column vectors."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if axes:
        m = Matrix((axes[0], axes[1], axes[2])).transposed().to_4x4()
    elif rot:
        m = Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
    else:
        m = Matrix.Identity(4)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(c)) @ m, verts=bm.verts)
    return to_obj(name, bm, mat, bone, module, bevel=rad, seg=seg)


def tube(name, p1, p2, r1, r2, mat, bone, module, segs=14, round_ends=True):
    p1, p2 = Vector(p1), Vector(p2)
    d = p2 - p1
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r1, radius2=r2, depth=d.length)
    bmesh.ops.transform(bm, matrix=Matrix.Translation((p1 + p2) / 2) @ basis(d), verts=bm.verts)
    bev = min(r1, r2, d.length / 2) * 0.45 if round_ends else 0
    return to_obj(name, bm, mat, bone, module, bevel=bev, angle=40)


def ring(name, c, axis, R, r, mat, bone, module, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=24, minor_segments=6)
    o = bpy.context.active_object
    o.name = name
    o.data.transform(Matrix.Diagonal((*scale, 1)))
    o.data.transform(Matrix.Translation(Vector(c)) @ basis(axis))
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = True
    o["bone"] = bone
    o["module"] = module
    return o


def mirror(v, sx):
    return Vector((v[0] * sx, v[1], v[2]))


# =========================================================================== LEGS
for side, sx in (("L", 1), ("R", -1)):
    x = 0.17 * sx
    ellipsoid(f"HipBall_{side}", (x, 0, 0.6), (0.075,) * 3, JOINT, f"thigh.{side}", "Legs")
    tube(f"Thigh_{side}", (x, 0, 0.6), (x, 0, 0.46), 0.075, 0.07, SHADE, f"thigh.{side}", "Legs")
    ellipsoid(f"Knee_{side}", (x, -0.005, 0.45), (0.07,) * 3, JOINT, f"shin.{side}", "Legs")
    rbox(f"KneePad_{side}", (x, -0.07, 0.43), (0.11, 0.05, 0.11), 0.025, WHITE, f"shin.{side}", "Legs")
    tube(f"Shin_{side}", (x, 0, 0.43), (x, 0, 0.17), 0.1, 0.125, WHITE, f"shin.{side}", "Legs")
    ring(f"ShinBand_{side}", (x, 0, 0.3), (0, 0, 1), 0.113, 0.016, SHADE, f"shin.{side}", "Legs")
    ring(f"AnkleCuff_{side}", (x, 0, 0.175), (0, 0, 1), 0.125, 0.022, SHADE, f"shin.{side}", "Legs")
    rbox(f"Boot_{side}", (x, -0.05, 0.095), (0.25, 0.38, 0.15), 0.06, WHITE, f"foot.{side}", "Legs")
    rbox(f"BootStripe_{side}", (x, -0.05, 0.06), (0.262, 0.392, 0.03), 0.012, SHADE, f"foot.{side}", "Legs")
    rbox(f"Sole_{side}", (x, -0.05, 0.02), (0.27, 0.4, 0.04), 0.015, SOLE, f"foot.{side}", "Legs")
ellipsoid("Pelvis", (0, 0, 0.64), (0.27, 0.2, 0.11), JOINT, "hips", "Legs")

# =========================================================================== CHEST + HEAD
M = "ChestHead"


def egg(co):
    return Vector((co.x * (1 + 0.1 * co.z), co.y * (1 + 0.05 * co.z), co.z))


ellipsoid("Torso", (0, 0, 0.98), (0.38, 0.3, 0.33), WHITE, "spine", M, deform=egg, segs=32)
ring("Skirt", (0, 0, 0.72), (0, 0, 1), 0.285, 0.045, SHADE, "spine", M, scale=(1, 0.8, 1))
rbox("ChestPlate", (0, -0.27, 1.0), (0.36, 0.12, 0.3), 0.05, WHITE, "spine", M)
ey = -0.335
for n, c, s, r in (
    ("Emb_Top", (0, ey, 1.11), (0.24, 0.02, 0.032), None),
    ("Emb_Bot", (0, ey, 0.89), (0.24, 0.02, 0.032), None),
    ("Emb_L", (-0.105, ey, 1.0), (0.032, 0.02, 0.25), None),
    ("Emb_R", (0.105, ey, 1.0), (0.032, 0.02, 0.25), None),
    ("Emb_D1", (-0.045, ey, 1.0), (0.028, 0.02, 0.22), (0, -24, 0)),
    ("Emb_D2", (0.045, ey, 1.0), (0.028, 0.02, 0.22), (0, 24, 0)),
):
    rbox(n, c, s, 0.006, MAGENTA, "spine", M, rot=r, seg=2)

# heat-sink backpack (ties in with the temperature mechanic)
rbox("Backpack", (0, 0.27, 1.02), (0.34, 0.14, 0.32), 0.05, SHADE, "spine", M)
for i, z in enumerate((0.94, 1.02, 1.1)):
    rbox(f"Fin{i}", (0, 0.345, z), (0.24, 0.03, 0.035), 0.01, JOINT, "spine", M)
for side, sx in (("L", 1), ("R", -1)):
    rbox(f"HeatLight_{side}", (0.145 * sx, 0.34, 1.02), (0.03, 0.025, 0.22), 0.01, MAGENTA, "spine", M)
    tube(f"Exhaust_{side}", (0.1 * sx, 0.29, 1.15), (0.1 * sx, 0.33, 1.25), 0.03, 0.03, JOINT, "spine", M)

tube("Neck", (0, 0, 1.2), (0, 0, 1.32), 0.1, 0.1, JOINT, "neck", M)

HC = Vector((0, 0, 1.56))
HR = (0.34, 0.31, 0.29)


def chin(co):
    if co.z < -0.55:
        co.z = -0.55 + (co.z + 0.55) * 0.5
    return co


ellipsoid("Helmet", HC, HR, WHITE, "head", M, deform=chin, segs=32)

# visor: a band cut out of a sphere that wraps 3/4 of the head
bm = bmesh.new()
bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=24, radius=1.0)
z0, z1 = (1.465 - HC.z) / HR[2], (1.595 - HC.z) / HR[2]
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < z0 or v.co.z > z1 or v.co.y > 0.5], context="VERTS")
for v in bm.verts:
    v.co = Vector((v.co.x * HR[0], v.co.y * HR[1], v.co.z * HR[2])) + HC
visor = to_obj("Visor", bm, VISOR, "head", M)
sol = visor.modifiers.new("Thick", "SOLIDIFY")
sol.thickness = 0.035
sol.offset = 1.0
bv = visor.modifiers.new("Bevel", "BEVEL")
bv.width = 0.012
bv.segments = 1
for side, sx in (("L", 1), ("R", -1)):
    rbox(f"Eye_{side}", (0.085 * sx, -0.343, 1.53), (0.045, 0.03, 0.075), 0.014, EYE, "head", M)
    tube(f"Ear_{side}", (0.31 * sx, 0.03, 1.53), (0.37 * sx, 0.03, 1.53), 0.085, 0.08, JOINT, "head", M)
    ring(f"EarLight_{side}", (0.372 * sx, 0.03, 1.53), (1, 0, 0), 0.05, 0.013, MAGENTA, "head", M)
ring("Brim", (0, 0, 1.615), (0, 0, 1), 0.334, 0.016, SHADE, "head", M, scale=(1, 0.91, 1))
rbox("Crest", (0, 0.0, 1.84), (0.06, 0.34, 0.05), 0.022, SHADE, "head", M)

# =========================================================================== ARMS
S0, E0, W0, H0 = Vector((0.47, 0, 1.12)), Vector((0.53, 0, 0.88)), Vector((0.55, -0.03, 0.62)), Vector((0.55, -0.03, 0.5))


def shoulder_and_upper(side, sx, mod):
    S, E = mirror(S0, sx), mirror(E0, sx)
    ellipsoid(f"{mod}_ShoulderBall", S, (0.11,) * 3, JOINT, f"upperarm.{side}", mod)

    def dome(co):
        if co.z < 0:
            co.z *= 0.35
        return co

    ellipsoid(f"{mod}_Pauldron", S + Vector((0.02 * sx, 0, 0.04)), (0.155, 0.15, 0.12), WHITE, f"upperarm.{side}", mod, deform=dome)
    ring(f"{mod}_PauldronTrim", S + Vector((0.02 * sx, 0, 0.035)), (0, 0, 1), 0.15, 0.014, MAGENTA, f"upperarm.{side}", mod, scale=(1, 0.97, 1))
    tube(f"{mod}_UpperArm", S, E, 0.055, 0.05, SHADE, f"upperarm.{side}", mod)
    ellipsoid(f"{mod}_Elbow", E, (0.068,) * 3, JOINT, f"forearm.{side}", mod)


def gauntlet(side, sx, mod):
    E, W = mirror(E0, sx), mirror(W0, sx)
    d = (W - E).normalized()
    tube(f"{mod}_Gauntlet", E + d * 0.03, W, 0.095, 0.085, WHITE, f"forearm.{side}", mod)
    ring(f"{mod}_GauntletBand", E + d * 0.17, d, 0.09, 0.014, MAGENTA, f"forearm.{side}", mod)


def claw(side, sx, mod):
    W = mirror(W0, sx)
    ellipsoid(f"{mod}_Palm", W + Vector((0, 0, -0.035)), (0.06, 0.065, 0.055), JOINT, f"hand.{side}", mod)
    for i, dx in enumerate((-0.04, 0.0, 0.04)):
        b = W + Vector((dx * sx, -0.03, -0.06))
        m = W + Vector((dx * 1.25 * sx, -0.07, -0.13))
        t = W + Vector((dx * 1.25 * sx, -0.05, -0.19))
        tube(f"{mod}_Finger{i}a", b, m, 0.022, 0.019, SHADE, f"hand.{side}", mod, segs=8)
        tube(f"{mod}_Finger{i}b", m, t, 0.019, 0.012, SHADE, f"hand.{side}", mod, segs=8)


for side, sx, mod in (("L", 1, "LeftArm_Default"), ("R", -1, "RightArm_Default")):
    shoulder_and_upper(side, sx, mod)
    gauntlet(side, sx, mod)
    claw(side, sx, mod)

# ---- right arm with energy sword
mod = "RightArm_Sword"
shoulder_and_upper("R", -1, mod)
gauntlet("R", -1, mod)
W = mirror(W0, -1)
ellipsoid(f"{mod}_Fist", W + Vector((0, 0, -0.05)), (0.07, 0.075, 0.065), SHADE, "hand.R", mod)
gz = W.z - 0.055
tube(f"{mod}_Hilt", (W.x, 0.08, gz), (W.x, -0.12, gz), 0.024, 0.024, JOINT, "hand.R", mod, segs=8)
ellipsoid(f"{mod}_Pommel", (W.x, 0.095, gz), (0.035,) * 3, MAGENTA, "hand.R", mod)
rbox(f"{mod}_Guard", (W.x, -0.125, gz), (0.05, 0.035, 0.17), 0.012, MAGENTA, "hand.R", mod)
bm = bmesh.new()
bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=4, radius1=1.0, radius2=0.0, depth=1.0)
bmesh.ops.translate(bm, vec=(0, 0, 0.5), verts=bm.verts)
bmesh.ops.scale(bm, vec=(0.018, 0.065, 1.0), verts=bm.verts)
bmesh.ops.transform(bm, matrix=Matrix.Translation((W.x, -0.14, gz)) @ Matrix.Rotation(math.radians(90), 4, "X"), verts=bm.verts)
to_obj(f"{mod}_Blade", bm, BLADE, "hand.R", mod)

# ---- left arm cannon (revolver styled, like the cannon illustration)
mod = "LeftArm_Cannon"
shoulder_and_upper("L", 1, mod)
E, W = E0.copy(), W0.copy()
d = (W - E).normalized()
u = (Vector((0, -1, 0)) - d * d.dot(Vector((0, -1, 0)))).normalized()  # "top" of the gun when aiming
w = u.cross(d)
AX = (w, u, d)


def a(t):
    return E + d * t


tube(f"{mod}_Sleeve", a(0.0), a(0.17), 0.1, 0.095, PLUM, "forearm.L", mod)
ring(f"{mod}_SleeveLight", a(0.09), d, 0.1, 0.012, MAGENTA, "forearm.L", mod)
tube(f"{mod}_Drum", a(0.16), a(0.3), 0.095, 0.095, STEEL, "forearm.L", mod)
for i in range(6):
    ang = i * math.tau / 6 + math.tau / 12
    off = (w * math.cos(ang) + u * math.sin(ang)) * 0.092
    tube(f"{mod}_Flute{i}", a(0.18) + off, a(0.28) + off, 0.016, 0.016, JOINT, "forearm.L", mod, segs=6)
tube(f"{mod}_FrontRing", a(0.3), a(0.33), 0.085, 0.085, MAGENTA, "forearm.L", mod)
rbox(f"{mod}_Barrel", a(0.475), (0.12, 0.12, 0.3), 0.025, METAL, "forearm.L", mod, axes=AX)
rbox(f"{mod}_Rib", a(0.475) + u * 0.065, (0.05, 0.02, 0.3), 0.008, SHADE, "forearm.L", mod, axes=AX)
tube(f"{mod}_Muzzle", a(0.6), a(0.635), 0.055, 0.055, PLUM, "forearm.L", mod)
tube(f"{mod}_Bore", a(0.62), a(0.64), 0.03, 0.03, JOINT, "forearm.L", mod, round_ends=False)
rbox(f"{mod}_Sight", a(0.6) + u * 0.08, (0.02, 0.035, 0.03), 0.006, MAGENTA, "forearm.L", mod, axes=AX)
rbox(f"{mod}_TopStrap", a(0.23) + u * 0.1, (0.06, 0.025, 0.2), 0.01, PLUM, "forearm.L", mod, axes=AX)
rbox(f"{mod}_Hammer", a(0.05) + u * 0.11, (0.04, 0.05, 0.05), 0.01, SHADE, "forearm.L", mod, axes=AX)
rbox(f"{mod}_Grip", a(0.24) - u * 0.1, (0.07, 0.05, 0.16), 0.02, PLUM, "forearm.L", mod, axes=AX)

# =========================================================================== bake parts into module meshes
meshes = [o for o in scene.objects if o.type == "MESH"]
for o in scene.objects:
    o.select_set(o in meshes)
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.convert(target="MESH")
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for o in meshes:
    vg = o.vertex_groups.new(name=o["bone"])
    vg.add(range(len(o.data.vertices)), 1.0, "REPLACE")

modules = {}
for o in meshes:
    modules.setdefault(o["module"], []).append(o)
module_objs = {}
for name, objs in modules.items():
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    j = bpy.context.active_object
    j.name = name
    j.data.name = name
    module_objs[name] = j

# =========================================================================== skeleton
BONES = [
    # name, head, tail, parent
    ("root", (0, 0, 0), (0, 0.3, 0), None),
    ("hips", (0, 0, 0.62), (0, 0, 0.8), "root"),
    ("spine", (0, 0, 0.8), (0, 0, 1.2), "hips"),
    ("neck", (0, 0, 1.2), (0, 0, 1.32), "spine"),
    ("head", (0, 0, 1.32), (0, 0, 1.85), "neck"),
]
for side, sx in (("L", 1), ("R", -1)):
    BONES += [
        (f"thigh.{side}", (0.17 * sx, 0, 0.62), (0.17 * sx, 0, 0.45), "hips"),
        (f"shin.{side}", (0.17 * sx, 0, 0.45), (0.17 * sx, 0, 0.12), f"thigh.{side}"),
        (f"foot.{side}", (0.17 * sx, 0, 0.12), (0.17 * sx, -0.2, 0.08), f"shin.{side}"),
        (f"upperarm.{side}", tuple(mirror(S0, sx)), tuple(mirror(E0, sx)), "spine"),
        (f"forearm.{side}", tuple(mirror(E0, sx)), tuple(mirror(W0, sx)), f"upperarm.{side}"),
        (f"hand.{side}", tuple(mirror(W0, sx)), tuple(mirror(H0, sx)), f"forearm.{side}"),
    ]

arm_data = bpy.data.armatures.new("PlayerRig")
rig = bpy.data.objects.new("PlayerRig", arm_data)
scene.collection.objects.link(rig)
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
for name, h, t, parent in BONES:
    eb = arm_data.edit_bones.new(name)
    eb.head, eb.tail = h, t
    eb.roll = 0
    if parent:
        eb.parent = arm_data.edit_bones[parent]
        eb.use_connect = False
bpy.ops.object.mode_set(mode="OBJECT")

for o in module_objs.values():
    o.parent = rig
    m = o.modifiers.new("Armature", "ARMATURE")
    m.object = rig

# =========================================================================== animation
# Rotations are given as world-axis Euler angles (degrees) relative to the rest pose:
#   X: + tilts an upward bone forward / a downward bone backward
#   Y: + moves a downward bone toward -X (character's right)
#   Z: + turns the -X side forward
R3 = {b.name: b.matrix_local.to_3x3() for b in arm_data.bones}


def local_rot(bone, deg):
    Rw = Euler([math.radians(a) for a in deg], "XYZ").to_matrix()
    m = R3[bone]
    return (m.inverted() @ Rw @ m).to_quaternion()


def local_loc(bone, v):
    return R3[bone].inverted() @ Vector(v)


BASE = {  # relaxed stance
    "upperarm.L": (0, -6, 0), "upperarm.R": (0, 6, 0),
    "forearm.L": (-20, 0, 0), "forearm.R": (-35, 0, 0),
    "hand.R": (55, 0, -20),
}


def stance(**over):
    d = dict(BASE)
    d.update(over)
    return d


ANIMS = {}

# ---- idle (breathing)
ANIMS["idle-loop"] = {
    1: stance(spine=(2, 0, 0)),
    25: stance(spine=(4, 0, 1), head=(-3, 0, -2), hips=((0, 0, 0), (0, 0, -0.012)),
               **{"upperarm.L": (2, -9, 0), "upperarm.R": (2, 9, 0), "forearm.L": (-25, 0, 0), "forearm.R": (-40, 0, 0)}),
    49: stance(spine=(2, 0, 0)),
}


# ---- walk
def walk_pose(s, phase):
    """s = +1: left leg forward contact; phase 'contact' or 'pass'."""
    L, R = ("L", "R") if s > 0 else ("R", "L")
    if phase == "contact":
        p = {f"thigh.{L}": (-28, 0, 0), f"shin.{L}": (8, 0, 0), f"foot.{L}": (-12, 0, 0),
             f"thigh.{R}": (22, 0, 0), f"shin.{R}": (18, 0, 0), f"foot.{R}": (14, 0, 0),
             "hips": ((0, 0, -7 * s), (0, 0, -0.03)), "spine": (6, 0, 9 * s), "head": (-3, 0, -3 * s),
             f"upperarm.{R}": (-28, 6 if R == "R" else -6, 0), f"upperarm.{L}": (22, -6 if L == "L" else 6, 0),
             "forearm.L": (-30, 0, 0), "forearm.R": (-45, 0, 0), "hand.R": (55, 0, -20)}
    else:
        p = {f"thigh.{L}": (2, 0, 0), f"shin.{L}": (4, 0, 0), f"foot.{L}": (0, 0, 0),
             f"thigh.{R}": (-22, 0, 0), f"shin.{R}": (55, 0, 0), f"foot.{R}": (-8, 0, 0),
             "hips": ((0, 0, 0), (0, 0, 0.015)), "spine": (6, 0, 0), "head": (-3, 0, 0),
             "upperarm.L": (0, -6, 0), "upperarm.R": (0, 6, 0),
             "forearm.L": (-25, 0, 0), "forearm.R": (-40, 0, 0), "hand.R": (55, 0, -20)}
    return p


ANIMS["walk-loop"] = {1: walk_pose(1, "contact"), 7: walk_pose(1, "pass"), 13: walk_pose(-1, "contact"),
                      19: walk_pose(-1, "pass"), 25: walk_pose(1, "contact")}

# ---- run (fast, leaning sprint)
def run_pose(s, phase):
    L, R = ("L", "R") if s > 0 else ("R", "L")
    carry = {"forearm.L": (-80, 0, 0), "forearm.R": (-80, 0, 0), "hand.R": (90, 0, -20)}
    if phase == "contact":
        p = {f"thigh.{L}": (-45, 0, 0), f"shin.{L}": (15, 0, 0), f"foot.{L}": (-15, 0, 0),
             f"thigh.{R}": (35, 0, 0), f"shin.{R}": (45, 0, 0), f"foot.{R}": (25, 0, 0),
             "hips": ((0, 0, -10 * s), (0, 0, -0.05)), "spine": (16, 0, 12 * s), "head": (-10, 0, -6 * s),
             f"upperarm.{R}": (-45, 8 if R == "R" else -8, 0), f"upperarm.{L}": (40, -8 if L == "L" else 8, 0)}
    else:
        p = {f"thigh.{L}": (5, 0, 0), f"shin.{L}": (10, 0, 0), f"foot.{L}": (0, 0, 0),
             f"thigh.{R}": (-30, 0, 0), f"shin.{R}": (95, 0, 0), f"foot.{R}": (-10, 0, 0),
             "hips": ((0, 0, 0), (0, 0, 0.03)), "spine": (16, 0, 0), "head": (-10, 0, 0),
             "upperarm.L": (0, -8, 0), "upperarm.R": (0, 8, 0)}
    p.update(carry)
    return p


ANIMS["run-loop"] = {1: run_pose(1, "contact"), 5: run_pose(1, "pass"), 9: run_pose(-1, "contact"),
                     13: run_pose(-1, "pass"), 17: run_pose(1, "contact")}

# ---- dash (crouch, launch, streamline)
launch = stance(spine=(38, 0, 0), head=(-30, 0, 0), hips=((0, 0, 0), (0, 0, -0.08)),
                **{"upperarm.L": (55, -25, 0), "upperarm.R": (55, 25, 0), "forearm.L": (-20, 0, 0),
                   "forearm.R": (-20, 0, 0), "hand.R": (100, 0, 0),
                   "thigh.L": (-60, 0, 0), "shin.L": (90, 0, 0), "foot.L": (-20, 0, 0),
                   "thigh.R": (45, 0, 0), "shin.R": (50, 0, 0), "foot.R": (30, 0, 0)})
ANIMS["dash"] = {
    1: stance(spine=(20, 0, 0), hips=((0, 0, 0), (0, 0, -0.06)),
              **{"thigh.L": (-20, 0, 0), "thigh.R": (-20, 0, 0), "shin.L": (35, 0, 0), "shin.R": (35, 0, 0)}),
    3: launch,
    8: {**launch, "spine": (34, 0, 0)},
    11: stance(spine=(10, 0, 0)),
}

# ---- sword combo: 1 diagonal slash, 2 backhand, 3 overhead slam
lunge_R = {"thigh.R": (-30, 0, 0), "shin.R": (20, 0, 0), "foot.R": (-8, 0, 0),
           "thigh.L": (20, 0, 0), "shin.L": (25, 0, 0), "foot.L": (5, 0, 0)}
ANIMS["attack_sword"] = {
    1: stance(),
    3: stance(spine=(-6, 0, -32), hips=((0, 0, -10), (0, 0, -0.01)), head=(4, 0, 20),
              **{"upperarm.R": (-150, -30, 0), "forearm.R": (-45, 0, 0), "hand.R": (60, 0, 0),
                 "thigh.L": (-15, 0, 0), "thigh.R": (10, 0, 0), "shin.R": (10, 0, 0)}),
    5: stance(spine=(14, 0, 30), hips=((0, 0, 12), (0, 0, -0.05)), head=(-6, 0, -20),
              **{"upperarm.R": (-70, 0, 38), "forearm.R": (-8, 0, 0), "hand.R": (75, 0, 0),
                 "upperarm.L": (25, -15, 0)}, **lunge_R),
    7: stance(spine=(16, 0, 38), hips=((0, 0, 14), (0, 0, -0.05)), head=(-6, 0, -24),
              **{"upperarm.R": (-35, 0, 60), "forearm.R": (-15, 0, 0), "hand.R": (60, 0, 0),
                 "upperarm.L": (25, -15, 0)}, **lunge_R),
    12: stance(),
}
lunge_L = {"thigh.L": (-30, 0, 0), "shin.L": (20, 0, 0), "foot.L": (-8, 0, 0),
           "thigh.R": (20, 0, 0), "shin.R": (25, 0, 0), "foot.R": (5, 0, 0)}
ANIMS["attack_sword_2"] = {
    1: stance(),
    3: stance(spine=(6, 0, 35), hips=((0, 0, 10), (0, 0, -0.02)), head=(0, 0, -15),
              **{"upperarm.R": (-60, 0, 75), "forearm.R": (-60, 0, 0), "hand.R": (70, 0, 0)}),
    5: stance(spine=(12, 0, -30), hips=((0, 0, -12), (0, 0, -0.05)), head=(-4, 0, 15),
              **{"upperarm.R": (-85, 0, -35), "forearm.R": (-5, 0, 0), "hand.R": (80, 0, 0),
                 "upperarm.L": (20, -20, 0)}, **lunge_L),
    7: stance(spine=(12, 0, -38), hips=((0, 0, -14), (0, 0, -0.05)), head=(-4, 0, 18),
              **{"upperarm.R": (-60, 0, -70), "forearm.R": (-10, 0, 0), "hand.R": (70, 0, 0),
                 "upperarm.L": (20, -20, 0)}, **lunge_L),
    12: stance(),
}
slam = stance(spine=(30, 0, 5), hips=((0, 0, 0), (0, 0, -0.12)), head=(-20, 0, 0),
              **{"upperarm.R": (-55, 0, 15), "forearm.R": (-5, 0, 0), "hand.R": (95, 0, 0),
                 "upperarm.L": (30, -25, 0), "forearm.L": (-40, 0, 0),
                 "thigh.R": (-45, 0, 0), "shin.R": (60, 0, 0), "foot.R": (-15, 0, 0),
                 "thigh.L": (25, 0, 0), "shin.L": (45, 0, 0), "foot.L": (10, 0, 0)})
ANIMS["attack_sword_3"] = {
    1: stance(),
    4: stance(spine=(-12, 0, -10), hips=((0, 0, 0), (0, 0, 0.03)), head=(10, 0, 0),
              **{"upperarm.R": (-175, 0, 15), "forearm.R": (-40, 0, 0), "hand.R": (40, 0, 0),
                 "upperarm.L": (-20, -30, 0), "thigh.L": (-20, 0, 0), "shin.L": (15, 0, 0)}),
    6: slam,
    10: slam,
    16: stance(),
}

# ---- cannon shot (starts aimed so it can be chained for rapid fire)
aim = {"upperarm.L": (-88, 0, -10), "forearm.L": (-2, 0, 0), "spine": (0, 0, -15), "head": (0, 0, 12)}
ANIMS["shoot"] = {
    1: stance(**aim),
    2: stance(**{**aim, "upperarm.L": (-98, 0, -10), "forearm.L": (-10, 0, 0), "spine": (-6, 0, -18),
                 "hips": ((0, 0, 0), (0, 0.03, 0))}),
    5: stance(**aim),
    8: stance(**aim),
    12: stance(),
}

# ---- hurt
ANIMS["hurt"] = {
    1: stance(),
    3: stance(spine=(-18, 0, 6), head=(-15, 0, 8), hips=((-4, 0, 0), (0, 0.06, -0.02)),
              **{"upperarm.L": (-20, -30, 0), "upperarm.R": (-20, 30, 0), "forearm.L": (-50, 0, 0), "forearm.R": (-60, 0, 0),
                 "thigh.L": (-10, 0, 0), "thigh.R": (-10, 0, 0), "shin.L": (15, 0, 0), "shin.R": (15, 0, 0)}),
    13: stance(),
}

# ---- death (stagger, kneel, fall forward)
kneel = {"thigh.L": (-70, 0, 0), "shin.L": (110, 0, 0), "foot.L": (-30, 0, 0),
         "thigh.R": (-70, 0, 0), "shin.R": (110, 0, 0), "foot.R": (-30, 0, 0)}
ANIMS["death"] = {
    1: stance(),
    5: ANIMS["hurt"][3],
    16: stance(hips=((10, 0, 0), (0, 0.05, -0.3)), spine=(25, 0, 0), head=(25, 0, 10),
               **{"upperarm.L": (5, -10, 0), "upperarm.R": (5, 10, 0), "forearm.L": (-5, 0, 0), "forearm.R": (-10, 0, 0)}, **kneel),
    28: stance(hips=((75, 0, 0), (0, -0.3, -0.42)), spine=(15, 0, 0), head=(-20, 0, 25),
               **{"upperarm.L": (-60, -40, 0), "upperarm.R": (-60, 40, 0), "forearm.L": (-30, 0, 0), "forearm.R": (-30, 0, 0)},
               **{"thigh.L": (-15, 0, 0), "shin.L": (30, 0, 0), "thigh.R": (-10, 0, 0), "shin.R": (20, 0, 0)}),
    32: stance(hips=((86, 0, 0), (0, -0.34, -0.47)), spine=(8, 0, 0), head=(-30, 0, 30),
               **{"upperarm.L": (-70, -45, 0), "upperarm.R": (-70, 45, 0), "forearm.L": (-20, 0, 0), "forearm.R": (-20, 0, 0)},
               **{"thigh.L": (-5, 0, 0), "shin.L": (15, 0, 0), "thigh.R": (-5, 0, 0), "shin.R": (10, 0, 0)}),
    40: stance(hips=((84, 0, 0), (0, -0.34, -0.47)), spine=(8, 0, 0), head=(-30, 0, 30),
               **{"upperarm.L": (-70, -45, 0), "upperarm.R": (-70, 45, 0), "forearm.L": (-20, 0, 0), "forearm.R": (-20, 0, 0)},
               **{"thigh.L": (-5, 0, 0), "shin.L": (15, 0, 0), "thigh.R": (-5, 0, 0), "shin.R": (10, 0, 0)}),
}

ALL_BONES = [b[0] for b in BONES]
rig.animation_data_create()
actions = {}
for aname, frames in ANIMS.items():
    act = bpy.data.actions.new(aname)
    act.use_fake_user = True
    rig.animation_data.action = act
    fs = sorted(frames)
    for f in fs:
        spec = frames[f]
        bones = ALL_BONES if f in (fs[0], fs[-1]) else spec.keys()
        for bn in bones:
            v = spec.get(bn, (0, 0, 0))
            rot, loc = (v if isinstance(v[0], tuple) else (v, (0, 0, 0)))
            pb = rig.pose.bones[bn]
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = local_rot(bn, rot)
            pb.location = local_loc(bn, loc)
            pb.keyframe_insert("rotation_quaternion", frame=f - 1, group=bn)
            pb.keyframe_insert("location", frame=f - 1, group=bn)
    actions[aname] = (act, fs[0], fs[-1])
    track = rig.animation_data.nla_tracks.new()
    track.name = aname
    strip = track.strips.new(aname, fs[0] - 1, act)
    if hasattr(strip, "action_slot") and len(getattr(act, "slots", [])):
        strip.action_slot = act.slots[0]
    rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)

# =========================================================================== export GLB
bpy.ops.object.select_all(action="DESELECT")
rig.select_set(True)
for o in module_objs.values():
    o.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=GLB,
    export_format="GLB",
    use_selection=True,
    export_apply=True,
    export_animations=True,
    export_animation_mode="NLA_TRACKS",
    export_skins=True,
)
print("GLB exported:", GLB)


# =========================================================================== cel-shaded preview renders
def sock(node, name, kind="RGBA", out=False):
    coll = node.outputs if out else node.inputs
    return next(s for s in coll if s.name == name and s.type == kind)


def toonify(m):
    base, emit = tuple(m["base"]), m["emit"]
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    if emit:
        em.inputs["Color"].default_value = (*base, 1)
        em.inputs["Strength"].default_value = 1.0 + emit * 0.2
        return
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    dot = nt.nodes.new("ShaderNodeVectorMath")
    dot.operation = "DOT_PRODUCT"
    dot.inputs[1].default_value = LIGHT_DIR
    nt.links.new(geo.outputs["Normal"], dot.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.interpolation = "CONSTANT"
    cr.elements[0].color = (0.42, 0.36, 0.62, 1)
    cr.elements[1].position = 0.08
    cr.elements[1].color = (0.74, 0.7, 0.88, 1)
    e = cr.elements.new(0.42)
    e.color = (1, 1, 1, 1)
    e = cr.elements.new(0.93)
    e.color = (1.25, 1.25, 1.25, 1)  # small highlight
    nt.links.new(dot.outputs["Value"], ramp.inputs["Fac"])
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs[0].default_value = 1.0
    nt.links.new(ramp.outputs["Color"], sock(mul, "A"))
    sock(mul, "B").default_value = (*base, 1)
    nt.links.new(sock(mul, "Result", out=True), em.inputs["Color"])


LIGHT_DIR = -Vector((1.2, 1.8, -2.6)).normalized()
for m in list(bpy.data.materials):
    if "base" in m and not m.name.startswith(("Floor", "Ground")):
        toonify(m)

OUTLINE = bpy.data.materials.new("Outline")
OUTLINE.use_nodes = True
OUTLINE.node_tree.nodes.clear()
_o = OUTLINE.node_tree.nodes.new("ShaderNodeOutputMaterial")
_e = OUTLINE.node_tree.nodes.new("ShaderNodeEmission")
_e.inputs["Color"].default_value = (0.01, 0.0, 0.02, 1)
OUTLINE.node_tree.links.new(_e.outputs[0], _o.inputs["Surface"])
OUTLINE.use_backface_culling = True
for o in module_objs.values():
    o.data.materials.append(OUTLINE)
    s = o.modifiers.new("Outline", "SOLIDIFY")
    s.thickness = 0.011
    s.offset = 1.0
    s.use_flip_normals = True
    s.material_offset = len(o.data.materials) - 1

floor_mat = make_mat("Floor", (0.16, 0.13, 0.22), rough=0.9)
bpy.ops.mesh.primitive_circle_add(vertices=96, radius=1.6, fill_type="NGON", location=(0, 0, 0.001))
pad = bpy.context.active_object
pad.data.materials.append(floor_mat)
bpy.ops.mesh.primitive_plane_add(size=40)
ground = bpy.context.active_object
gm = make_mat("Ground", (0.08, 0.065, 0.12), rough=0.9)
ground.data.materials.append(gm)

world = bpy.data.worlds.new("World")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.05, 0.04, 0.08, 1)
bg.inputs["Strength"].default_value = 0.6

sun_d = bpy.data.lights.new("Sun", "SUN")
sun_d.energy = 4.0
sun_d.angle = math.radians(2)
sun = bpy.data.objects.new("Sun", sun_d)
scene.collection.objects.link(sun)
sun.rotation_euler = Vector((1.2, 1.8, -2.6)).to_track_quat("-Z", "Y").to_euler()

cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "BLENDER_EEVEE"
scene.eevee.taa_render_samples = 64
scene.view_settings.view_transform = "Standard"
scene.render.film_transparent = False


def set_modules(visible):
    for n, o in module_objs.items():
        o.hide_render = n not in visible


def pose_at(aname, frame):
    for t in rig.animation_data.nla_tracks:
        t.mute = True
    act, _, _ = actions[aname]
    rig.animation_data.action = act
    if hasattr(rig.animation_data, "action_slot") and len(getattr(act, "slots", [])):
        rig.animation_data.action_slot = act.slots[0]
    scene.frame_set(frame - 1)


def shoot(path, loc, target=(0, 0, 0.9), lens=70, res=(1080, 1080)):
    cam.data.lens = lens
    cam.location = loc
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    return path


def stitch(paths, cols, out_path):
    imgs = [bpy.data.images.load(p) for p in paths]
    w, h = imgs[0].size
    arr = [np.array(i.pixels[:], dtype=np.float32).reshape(h, w, 4) for i in imgs]
    rows = [np.concatenate(arr[r * cols:(r + 1) * cols], axis=1) for r in range(len(arr) // cols)]
    full = np.concatenate(rows[::-1], axis=0)
    out = bpy.data.images.new("sheet", full.shape[1], full.shape[0], alpha=True)
    out.pixels.foreach_set(full.ravel())
    out.filepath_raw = out_path
    out.file_format = "PNG"
    out.save()


ARMED = {"Legs", "ChestHead", "LeftArm_Cannon", "RightArm_Sword"}
DEFAULT = {"Legs", "ChestHead", "LeftArm_Default", "RightArm_Default"}

set_modules(ARMED)
pose_at("idle-loop", 1)
shoot(os.path.join(HERE, "player_hero.png"), (-2.9, -4.3, 1.9), target=(0, 0, 0.88), lens=60)

tiles = []
for i, ang in enumerate((0, 90, 180, 35)):
    a_ = math.radians(ang)
    loc = (-math.sin(a_) * 5.5 if ang != 35 else math.sin(a_) * 5.5, -math.cos(a_) * 5.5, 1.3)
    set_modules(DEFAULT if ang == 35 else ARMED)
    tiles.append(shoot(os.path.join(TMP, f"turn{i}.png"), loc, target=(0, 0, 0.9), lens=60, res=(540, 810)))
stitch(tiles, 4, os.path.join(HERE, "player_turnaround.png"))

set_modules(ARMED)
tiles = []
for i, (an, f) in enumerate((("run-loop", 1), ("run-loop", 5), ("dash", 3), ("shoot", 2),
                             ("attack_sword", 5), ("attack_sword_2", 5), ("attack_sword_3", 4), ("attack_sword_3", 6))):
    pose_at(an, f)
    tiles.append(shoot(os.path.join(TMP, f"anim{i}.png"), (-3.6, -5.2, 2.0), target=(0, -0.15, 0.75), lens=55, res=(540, 540)))
stitch(tiles, 4, os.path.join(HERE, "player_animations.png"))

for p in os.listdir(TMP):
    os.remove(os.path.join(TMP, p))
os.rmdir(TMP)

rig.animation_data.action = None
for t in rig.animation_data.nla_tracks:
    t.mute = False
scene.frame_set(1)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "player.blend"))
print("ODOMAT_PLAYER_DONE")
