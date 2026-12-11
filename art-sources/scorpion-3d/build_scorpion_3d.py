"""Odomat - 3D Scorpion enemy (model + skeleton + animations), from Assets/Enemy/Mobs/Scorpion.

Run:
    blender -b --factory-startup --python art-sources/scorpion-3d/build_scorpion_3d.py

Outputs:
    godot-project/odomat/Assets/Enemy/3D/scorpion.glb   (skinned, 32 bones, 6 animations)
    art-sources/scorpion-3d/scorpion.blend
    art-sources/scorpion-3d/scorpion_hero.png
    art-sources/scorpion-3d/scorpion_animations.png

Faces -Y in Blender (= +Z in Godot, like the player). About 1.9 m long, stinger at 1.6 m.
Animations (Godot loops the ones ending in "-loop" and strips the suffix):
    idle-loop, walk-loop, aim-loop (tail cocked, trembling), shoot, hurt, death
"""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
GLB = os.path.join(REPO, "godot-project", "odomat", "Assets", "Enemy", "3D", "scorpion.glb")
os.makedirs(os.path.dirname(GLB), exist_ok=True)
TMP = os.path.join(HERE, "_tiles")
os.makedirs(TMP, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.fps = 24


# =========================================================================== materials (colours picked on the 2D sprite)
def srgb(c):
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def make_mat(name, color, rough=0.5, emit=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    lin = srgb(color)
    b.inputs["Base Color"].default_value = (*lin, 1.0)
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*lin, 1.0)
        b.inputs["Emission Strength"].default_value = emit
    m.diffuse_color = (*lin, 1.0)
    m["base"] = lin
    m["emit"] = emit
    return m


SHELL = make_mat("Scorpion_Shell", (0.3, 0.19, 0.07), rough=0.35)
SHELL_DARK = make_mat("Scorpion_ShellDark", (0.17, 0.1, 0.04), rough=0.4)
TAN = make_mat("Scorpion_Tan", (0.8, 0.6, 0.28), rough=0.5)
TAN_DARK = make_mat("Scorpion_TanDark", (0.56, 0.39, 0.16), rough=0.5)
GLOW = make_mat("Scorpion_Glow", (0.4, 1.0, 0.25), emit=2.5)
BARB = make_mat("Scorpion_Barb", (0.08, 0.05, 0.03), rough=0.3)


# =========================================================================== mesh helpers (one rigid part per bone)
parts = []


def to_obj(name, bm, mat, bone, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = smooth
    o["bone"] = bone
    parts.append(o)
    return o


def ellipsoid(name, c, r, mat, bone, segs=14, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=max(6, segs // 2), radius=1.0)
    m = Euler([math.radians(a) for a in rot]).to_matrix() if rot else Matrix.Identity(3)
    for v in bm.verts:
        v.co = m @ Vector((v.co.x * r[0], v.co.y * r[1], v.co.z * r[2])) + Vector(c)
    return to_obj(name, bm, mat, bone)


def tube(name, p1, p2, r1, r2, mat, bone, segs=10):
    p1, p2 = Vector(p1), Vector(p2)
    d = p2 - p1
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r1, radius2=r2, depth=d.length)
    up = "X" if abs(d.normalized().y) > 0.9 else "Y"
    m = Matrix.Translation((p1 + p2) / 2) @ d.to_track_quat("Z", up).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return to_obj(name, bm, mat, bone)


def segment(name, p1, p2, r, mat, bone, squash=1.0):
    """Capsule-ish ellipsoid spanning p1-p2."""
    p1, p2 = Vector(p1), Vector(p2)
    d = p2 - p1
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=7, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * r, v.co.y * r * squash, v.co.z * d.length * 0.62))
    up = "X" if abs(d.normalized().y) > 0.9 else "Y"
    m = Matrix.Translation((p1 + p2) / 2) @ d.to_track_quat("Z", up).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)
    return to_obj(name, bm, mat, bone)


# =========================================================================== body
ellipsoid("prosoma", (0, -0.38, 0.41), (0.3, 0.27, 0.13), SHELL, "body", segs=18)
ellipsoid("prosoma_rim", (0, -0.38, 0.37), (0.32, 0.29, 0.09), TAN_DARK, "body")
for sx in (1, -1):
    ellipsoid(f"eye{sx}", (0.075 * sx, -0.57, 0.48), (0.04, 0.04, 0.035), GLOW, "body", segs=8)
    ellipsoid(f"eye_c{sx}", (0.035 * sx, -0.46, 0.53), (0.028, 0.028, 0.025), GLOW, "body", segs=8)
    ellipsoid(f"chelicera{sx}", (0.07 * sx, -0.66, 0.36), (0.05, 0.08, 0.05), TAN, "body", segs=8)
for k in range(5):
    y = -0.15 + k * 0.15
    rx = 0.33 - 0.022 * k
    ellipsoid(f"plate{k}", (0, y, 0.42 - 0.01 * k), (rx, 0.1, 0.12), SHELL, "body", segs=16)
    ellipsoid(f"band{k}", (0, y + 0.03, 0.38), (rx + 0.02, 0.09, 0.09), TAN_DARK, "body", segs=12)
    if k in (1, 2, 3):
        for sx in (1, -1):
            ellipsoid(f"mark{k}{sx}", (0.11 * sx, y, 0.535 - 0.01 * k), (0.045, 0.03, 0.015), GLOW, "body", segs=8)
ellipsoid("belly", (0, 0.02, 0.33), (0.29, 0.55, 0.09), TAN_DARK, "body")

# =========================================================================== tail (5 segments + stinger)
P = [Vector(p) for p in ((0, 0.55, 0.42), (0, 0.8, 0.58), (0, 0.97, 0.86), (0, 0.98, 1.17), (0, 0.86, 1.44), (0, 0.62, 1.58))]
STING = Vector((0, 0.38, 1.52))
for k in range(5):
    r = 0.12 - 0.012 * k
    segment(f"tail{k + 1}", P[k], P[k + 1], r, SHELL, f"tail{k + 1}", squash=0.9)
    ellipsoid(f"tail_ring{k + 1}", P[k + 1] * 0.82 + P[k] * 0.18, (r * 0.92, r * 0.92, r * 0.5), TAN_DARK, f"tail{k + 1}", segs=10,
              rot=None)
mid = (P[5] + STING) / 2
segment("bulb", P[5], STING, 0.1, GLOW, "stinger")
tube("barb", STING + Vector((0, 0.03, 0.02)), Vector((0, 0.27, 1.3)), 0.045, 0.006, BARB, "stinger", segs=8)

# =========================================================================== pincers
CLAW = {}
for side, sx in (("L", 1), ("R", -1)):
    S = Vector((0.2 * sx, -0.5, 0.38))
    E = Vector((0.46 * sx, -0.7, 0.43))
    W = Vector((0.42 * sx, -0.98, 0.41))
    T = Vector((0.37 * sx, -1.32, 0.38))
    H = W + (T - W) * 0.48 + Vector((-0.06 * sx, 0, 0))
    F = T + Vector((-0.1 * sx, 0.02, 0))
    CLAW[side] = (S, E, W, T, H, F)
    tube(f"claw_upper_{side}", S, E, 0.06, 0.055, TAN_DARK, f"claw1.{side}")
    ellipsoid(f"claw_elbow_{side}", E, (0.07, 0.07, 0.07), TAN, f"claw1.{side}", segs=10)
    segment(f"claw_fore_{side}", E, W, 0.07, SHELL, f"claw2.{side}")
    ellipsoid(f"claw_wrist_{side}", W, (0.065, 0.065, 0.06), TAN, f"claw2.{side}", segs=10)
    ellipsoid(f"pincer_hand_{side}", W + (T - W) * 0.3, (0.13, 0.19, 0.11), SHELL, f"pincer.{side}", segs=14)
    ellipsoid(f"pincer_under_{side}", W + (T - W) * 0.3 + Vector((0, 0, -0.04)), (0.12, 0.16, 0.06), TAN_DARK, f"pincer.{side}", segs=10)
    tube(f"pincer_fixed_{side}", W + (T - W) * 0.5 + Vector((0.03 * sx, 0, 0)), T, 0.05, 0.012, TAN, f"pincer.{side}", segs=8)
    tube(f"pincer_finger_{side}", H, F, 0.042, 0.01, TAN, f"finger.{side}", segs=8)

# =========================================================================== legs (4 pairs)
LEG = {}
for side, sx in (("L", 1), ("R", -1)):
    for i, a in enumerate((-40, -14, 12, 36)):
        A = Vector((0.22 * sx, -0.24 + i * 0.17, 0.36))
        d = Vector((math.cos(math.radians(a)) * sx, math.sin(math.radians(a)), 0))
        K = A + d * 0.32 + Vector((0, 0, 0.2))
        Fo = A + d * 0.64 + Vector((0, 0, -0.36))
        LEG[(side, i)] = (A, K, Fo)
        tube(f"femur{i}{side}", A, K, 0.052, 0.045, TAN, f"leg{i}a.{side}", segs=8)
        ellipsoid(f"knee{i}{side}", K, (0.058, 0.058, 0.058), SHELL_DARK, f"leg{i}a.{side}", segs=8)
        tube(f"tibia{i}{side}", K, Fo, 0.044, 0.016, TAN, f"leg{i}b.{side}", segs=8)
        ellipsoid(f"claw_tip{i}{side}", Fo + Vector((0, 0, 0.02)), (0.02, 0.02, 0.03), SHELL_DARK, f"leg{i}b.{side}", segs=6)

# =========================================================================== skeleton
BONES = [("root", (0, 0, 0), (0, -0.3, 0), None), ("body", (0, 0.1, 0.4), (0, -0.4, 0.4), "root")]
for k in range(5):
    BONES.append((f"tail{k + 1}", tuple(P[k]), tuple(P[k + 1]), "body" if k == 0 else f"tail{k}"))
BONES.append(("stinger", tuple(P[5]), tuple(STING), "tail5"))
for side in "LR":
    S, E, W, T, H, F = CLAW[side]
    BONES += [(f"claw1.{side}", tuple(S), tuple(E), "body"), (f"claw2.{side}", tuple(E), tuple(W), f"claw1.{side}"),
              (f"pincer.{side}", tuple(W), tuple(T), f"claw2.{side}"), (f"finger.{side}", tuple(H), tuple(F), f"pincer.{side}")]
    for i in range(4):
        A, K, Fo = LEG[(side, i)]
        BONES += [(f"leg{i}a.{side}", tuple(A), tuple(K), "body"), (f"leg{i}b.{side}", tuple(K), tuple(Fo), f"leg{i}a.{side}")]

for o in parts:
    vg = o.vertex_groups.new(name=o["bone"])
    vg.add(range(len(o.data.vertices)), 1.0, "REPLACE")
bpy.ops.object.select_all(action="DESELECT")
for o in parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
mesh_obj = bpy.context.active_object
mesh_obj.name = mesh_obj.data.name = "Scorpion"

arm_data = bpy.data.armatures.new("ScorpionRig")
rig = bpy.data.objects.new("ScorpionRig", arm_data)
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
mesh_obj.parent = rig
mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
mod.object = rig

# =========================================================================== animation
# World-axis Euler degrees relative to the rest pose (the scorpion faces -Y):
#   X+: whips the tail forward, lowers forward-pointing parts (claws)
#   left legs: Z- swings forward, Y- lifts      right legs: Z+ forward, Y+ lifts
R3 = {b.name: b.matrix_local.to_3x3() for b in arm_data.bones}


def local_rot(bone, deg):
    Rw = Euler([math.radians(a) for a in deg], "XYZ").to_matrix()
    m = R3[bone]
    return (m.inverted() @ Rw @ m).to_quaternion()


def local_loc(bone, v):
    return R3[bone].inverted() @ Vector(v)


GROUP_A = {("L", 0), ("R", 1), ("L", 2), ("R", 3)}


def legs(sw_a, lf_a, sw_b, lf_b, curl=0.0):
    p = {}
    for side in "LR":
        s = 1 if side == "L" else -1
        for i in range(4):
            sw, lf = (sw_a, lf_a) if (side, i) in GROUP_A else (sw_b, lf_b)
            p[f"leg{i}a.{side}"] = (0, -lf * s, -sw * s)
            p[f"leg{i}b.{side}"] = (0, (lf * 0.5 + curl) * s, 0)
    return p


def fingers(open_deg):
    return {"finger.L": (0, 0, -open_deg), "finger.R": (0, 0, open_deg)}


def claws(raise_deg=0.0, spread=0.0, open_deg=8.0):
    p = {"claw1.L": (-raise_deg, 0, -spread), "claw1.R": (-raise_deg, 0, spread),
         "claw2.L": (raise_deg * 0.4, 0, 0), "claw2.R": (raise_deg * 0.4, 0, 0)}
    p.update(fingers(open_deg))
    return p


def tail(*xs, z=0.0):
    names = ["tail1", "tail2", "tail3", "tail4", "tail5", "stinger"]
    return {n: (x, 0, z) for n, x in zip(names, xs)}


def pose(*dicts, **extra):
    d = {}
    for x in dicts:
        d.update(x)
    d.update(extra)
    return d


REST = pose(claws(), legs(0, 0, 0, 0))
ANIMS = {}
ANIMS["idle-loop"] = {
    1: pose(REST),
    13: pose(claws(4, 2, 22), legs(0, 0, 0, 0), tail(2, 2, -2, -2, 0, 0, z=3), body=((0, 0, 0), (0, 0, -0.012))),
    25: pose(REST, tail(0, 0, 0, 0, 0, 0, z=0)),
    37: pose(claws(4, -2, 22), legs(0, 0, 0, 0), tail(2, 2, -2, -2, 0, 0, z=-3), body=((0, 0, 0), (0, 0, -0.012))),
    49: pose(REST),
}
step_body = {"body": ((0, 0, 3), (0, 0, 0.02))}
ANIMS["walk-loop"] = {
    1: pose(claws(6, 0, 10), legs(-16, 0, 16, 0), tail(0, 0, 0, 0, 0, 0, z=4), body=((0, 0, 3), (0, 0, 0))),
    4: pose(claws(8, 0, 10), legs(0, 18, 0, 0), body=((0, 0, 0), (0, 0, 0.02))),
    7: pose(claws(6, 0, 10), legs(16, 0, -16, 0), tail(0, 0, 0, 0, 0, 0, z=-4), body=((0, 0, -3), (0, 0, 0))),
    10: pose(claws(8, 0, 10), legs(0, 0, 0, 18), body=((0, 0, 0), (0, 0, 0.02))),
    13: pose(claws(6, 0, 10), legs(-16, 0, 16, 0), tail(0, 0, 0, 0, 0, 0, z=4), body=((0, 0, 3), (0, 0, 0))),
}
cocked = pose(claws(22, 10, 32), legs(0, 0, 0, 0), tail(-14, -12, -10, -8, -6, -14), body=((-6, 0, 0), (0, 0, 0.03)))
cocked_b = pose(claws(25, 12, 36), legs(0, 0, 0, 0), tail(-16, -13, -11, -9, -6, -18), body=((-7, 0, 0), (0, 0, 0.035)))
ANIMS["aim-loop"] = {1: cocked, 3: cocked_b, 5: cocked, 7: cocked_b, 9: cocked}
strike = pose(claws(10, 4, 20), legs(-6, 0, -6, 0), tail(20, 20, 16, 12, 10, 28), body=((8, 0, 0), (0, -0.08, -0.02)))
ANIMS["shoot"] = {1: cocked, 3: strike, 6: strike, 12: pose(REST)}
ANIMS["hurt"] = {
    1: pose(REST),
    3: pose(claws(-10, 25, 40), legs(0, 12, 0, 12), tail(-14, -8, -6, 0, 0, 0, z=6), body=((-15, 0, 0), (0, 0.12, 0.05))),
    10: pose(REST),
}
ANIMS["death"] = {
    1: pose(REST),
    5: ANIMS["hurt"][3],
    16: pose(claws(-12, 10, 45), legs(0, -25, 0, -25, curl=55), tail(-30, -15, -10, -5, -5, -10),
             body=((0, 18, 0), (0, 0, -0.2))),
    30: pose(claws(-16, 5, 50), legs(0, -35, 0, -35, curl=75), tail(-40, -20, -12, -8, -5, -10),
             body=((0, 22, 0), (0, 0, -0.26))),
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
        for bn in ALL_BONES:  # key every bone on every key: poses stay exact
            v = spec.get(bn, (0, 0, 0))
            rot, loc = (v if isinstance(v[0], tuple) else (v, (0, 0, 0)))
            pb = rig.pose.bones[bn]
            pb.rotation_mode = "QUATERNION"
            pb.rotation_quaternion = local_rot(bn, rot)
            pb.location = local_loc(bn, loc)
            pb.keyframe_insert("rotation_quaternion", frame=f - 1, group=bn)
            pb.keyframe_insert("location", frame=f - 1, group=bn)
    actions[aname] = act
    track = rig.animation_data.nla_tracks.new()
    track.name = aname
    strip = track.strips.new(aname, fs[0] - 1, act)
    if hasattr(strip, "action_slot") and len(getattr(act, "slots", [])):
        strip.action_slot = act.slots[0]
    rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)

# =========================================================================== export
bpy.ops.object.select_all(action="DESELECT")
rig.select_set(True)
mesh_obj.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=GLB, export_format="GLB", use_selection=True, export_apply=True,
    export_animations=True, export_animation_mode="NLA_TRACKS", export_skins=True,
)
print("GLB exported:", GLB)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "scorpion.blend"))


# =========================================================================== cel-shaded preview renders
def sock(node, name, kind="RGBA", out=False):
    coll = node.outputs if out else node.inputs
    return next(s for s in coll if s.name == name and s.type == kind)


LIGHT_DIR = -Vector((1.2, 1.8, -2.6)).normalized()


def toonify(m):
    base, emit = tuple(m["base"]), m["emit"]
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    if emit:
        em.inputs["Color"].default_value = (*base, 1)
        em.inputs["Strength"].default_value = 1.5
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
    e.color = (1.3, 1.3, 1.3, 1)
    nt.links.new(dot.outputs["Value"], ramp.inputs["Fac"])
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs[0].default_value = 1.0
    nt.links.new(ramp.outputs["Color"], sock(mul, "A"))
    sock(mul, "B").default_value = (*base, 1)
    nt.links.new(sock(mul, "Result", out=True), em.inputs["Color"])


for m in list(bpy.data.materials):
    if "base" in m:
        toonify(m)
OUTLINE = bpy.data.materials.new("Outline")
OUTLINE.use_nodes = True
OUTLINE.node_tree.nodes.clear()
_o = OUTLINE.node_tree.nodes.new("ShaderNodeOutputMaterial")
_e = OUTLINE.node_tree.nodes.new("ShaderNodeEmission")
_e.inputs["Color"].default_value = (0.01, 0.0, 0.02, 1)
OUTLINE.node_tree.links.new(_e.outputs[0], _o.inputs["Surface"])
OUTLINE.use_backface_culling = True
mesh_obj.data.materials.append(OUTLINE)
s = mesh_obj.modifiers.new("Outline", "SOLIDIFY")
s.thickness = 0.014
s.offset = 1.0
s.use_flip_normals = True
s.material_offset = len(mesh_obj.data.materials) - 1

bpy.ops.mesh.primitive_plane_add(size=40)
ground = bpy.context.active_object
gm = bpy.data.materials.new("Ground")
gm.use_nodes = True
gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.05, 0.045, 0.07, 1)
ground.data.materials.append(gm)
world = bpy.data.worlds.new("World")
scene.world = world
world.color = (0.05, 0.04, 0.08)
cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "BLENDER_EEVEE"
scene.eevee.taa_render_samples = 32
scene.view_settings.view_transform = "Standard"


def pose_at(aname, frame):
    for t in rig.animation_data.nla_tracks:
        t.mute = True
    act = actions[aname]
    rig.animation_data.action = act
    if hasattr(rig.animation_data, "action_slot") and len(getattr(act, "slots", [])):
        rig.animation_data.action_slot = act.slots[0]
    scene.frame_set(frame - 1)


def shoot(path, loc, target=(0, -0.1, 0.6), lens=55, res=(1080, 1080)):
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


pose_at("idle-loop", 1)
shoot(os.path.join(HERE, "scorpion_hero.png"), (-3.4, -4.2, 2.6))
tiles = []
for i, (an, f) in enumerate((("walk-loop", 4), ("aim-loop", 1), ("shoot", 3), ("death", 30))):
    pose_at(an, f)
    tiles.append(shoot(os.path.join(TMP, f"anim{i}.png"), (-3.6, -3.4, 2.4), res=(540, 540)))
stitch(tiles, 4, os.path.join(HERE, "scorpion_animations.png"))
for p in os.listdir(TMP):
    os.remove(os.path.join(TMP, p))
os.rmdir(TMP)
print("renders done")
