"""Shared helpers for the Odomat 3D enemy generators (beetle, worm, boss).

Each enemy is built from simple rigid parts (one bone per part), joined into a single
skinned mesh, animated with world-axis Euler poses and exported as a GLB with one NLA
track per animation. Godot loops the animations whose name ends in "-loop".
"""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

REPO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
GLB_DIR = os.path.join(REPO, "godot-project", "odomat", "Assets", "Enemy", "3D")

parts = []


def reset():
    parts.clear()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 24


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


# =========================================================================== shapes
def to_obj(name, bm, mat, bone, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = smooth
    o["bone"] = bone
    parts.append(o)
    return o


def _place(bm, center, d):
    d = Vector(d)
    up = "X" if abs(d.normalized().y) > 0.9 else "Y"
    m = Matrix.Translation(Vector(center)) @ d.to_track_quat("Z", up).to_matrix().to_4x4()
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)


def ellipsoid(name, c, r, mat, bone, segs=14, rot=None, deform=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=max(6, segs // 2), radius=1.0)
    m = Euler([math.radians(a) for a in rot]).to_matrix() if rot else Matrix.Identity(3)
    for v in bm.verts:
        co = deform(v.co.copy()) if deform else v.co
        v.co = m @ Vector((co.x * r[0], co.y * r[1], co.z * r[2])) + Vector(c)
    return to_obj(name, bm, mat, bone)


def tube(name, p1, p2, r1, r2, mat, bone, segs=10, smooth=True):
    p1, p2 = Vector(p1), Vector(p2)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r1, radius2=r2, depth=(p2 - p1).length)
    _place(bm, (p1 + p2) / 2, p2 - p1)
    return to_obj(name, bm, mat, bone, smooth)


def segment(name, p1, p2, r, mat, bone, squash=1.0):
    """Ellipsoid spanning p1-p2 (r across, squash scales the second axis)."""
    p1, p2 = Vector(p1), Vector(p2)
    d = p2 - p1
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=7, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * r, v.co.y * r * squash, v.co.z * d.length * 0.62))
    _place(bm, (p1 + p2) / 2, d)
    return to_obj(name, bm, mat, bone)


def box(name, c, size, mat, bone, rot=None, bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges) + list(bm.verts), offset=bevel, segments=2, affect="EDGES")
    m = Euler([math.radians(a) for a in rot]).to_matrix().to_4x4() if rot else Matrix.Identity(4)
    bmesh.ops.transform(bm, matrix=Matrix.Translation(Vector(c)) @ m, verts=bm.verts)
    return to_obj(name, bm, mat, bone, smooth=False)


def cone(name, base, tip, r, mat, bone, segs=6):
    return tube(name, base, tip, r, 0.0, mat, bone, segs=segs, smooth=False)


# =========================================================================== rig
def build_rig(name, bones):
    """bones: [(name, head, tail, parent)]. Joins every part into one skinned mesh."""
    for o in parts:
        vg = o.vertex_groups.new(name=o["bone"])
        vg.add(range(len(o.data.vertices)), 1.0, "REPLACE")
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    mesh = bpy.context.active_object
    mesh.name = mesh.data.name = name
    arm = bpy.data.armatures.new(name + "Rig")
    rig = bpy.data.objects.new(name + "Rig", arm)
    bpy.context.scene.collection.objects.link(rig)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for bn, h, t, parent in bones:
        eb = arm.edit_bones.new(bn)
        eb.head, eb.tail = h, t
        eb.roll = 0
        if parent:
            eb.parent = arm.edit_bones[parent]
            eb.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    mesh.parent = rig
    mesh.modifiers.new("Armature", "ARMATURE").object = rig
    return rig, mesh


def bake(rig, anims):
    """anims: {name: {frame: {bone: rot_deg | (rot_deg, loc)}}}; rotations are world-axis Euler."""
    arm = rig.data
    R3 = {b.name: b.matrix_local.to_3x3() for b in arm.bones}
    names = [b.name for b in arm.bones]
    rig.animation_data_create()
    actions = {}
    for aname, frames in anims.items():
        act = bpy.data.actions.new(aname)
        act.use_fake_user = True
        rig.animation_data.action = act
        for f in sorted(frames):
            spec = frames[f]
            for bn in names:
                v = spec.get(bn, (0, 0, 0))
                rot, loc = (v if isinstance(v[0], (tuple, list)) else (v, (0, 0, 0)))
                pb = rig.pose.bones[bn]
                pb.rotation_mode = "QUATERNION"
                Rw = Euler([math.radians(a) for a in rot], "XYZ").to_matrix()
                pb.rotation_quaternion = (R3[bn].inverted() @ Rw @ R3[bn]).to_quaternion()
                pb.location = R3[bn].inverted() @ Vector(loc)
                pb.keyframe_insert("rotation_quaternion", frame=f - 1, group=bn)
                pb.keyframe_insert("location", frame=f - 1, group=bn)
        actions[aname] = act
        track = rig.animation_data.nla_tracks.new()
        track.name = aname
        strip = track.strips.new(aname, min(frames) - 1, act)
        if hasattr(strip, "action_slot") and len(getattr(act, "slots", [])):
            strip.action_slot = act.slots[0]
        rig.animation_data.action = None
        for pb in rig.pose.bones:
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.location = (0, 0, 0)
    return actions


def export(rig, mesh, glb_name, blend_path):
    os.makedirs(GLB_DIR, exist_ok=True)
    path = os.path.join(GLB_DIR, glb_name)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    mesh.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_animations=True, export_animation_mode="NLA_TRACKS", export_skins=True)
    print("GLB exported:", path)
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)


# =========================================================================== preview renders (cel look)
def _sock(node, name, out=False):
    coll = node.outputs if out else node.inputs
    return next(s for s in coll if s.name == name and s.type == "RGBA")


def _toonify(m, light_dir):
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
    dot.inputs[1].default_value = light_dir
    nt.links.new(geo.outputs["Normal"], dot.inputs[0])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.interpolation = "CONSTANT"
    cr.elements[0].color = (0.42, 0.36, 0.62, 1)
    cr.elements[1].position = 0.08
    cr.elements[1].color = (0.74, 0.7, 0.88, 1)
    cr.elements.new(0.42).color = (1, 1, 1, 1)
    cr.elements.new(0.93).color = (1.3, 1.3, 1.3, 1)
    nt.links.new(dot.outputs["Value"], ramp.inputs["Fac"])
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs[0].default_value = 1.0
    nt.links.new(ramp.outputs["Color"], _sock(mul, "A"))
    _sock(mul, "B").default_value = (*base, 1)
    nt.links.new(_sock(mul, "Result", out=True), em.inputs["Color"])


def renders(rig, mesh, actions, out_dir, prefix, hero_pose, tiles, cam_dist=1.0, target=(0, 0, 0.6), outline=0.014):
    """hero_pose: (anim, frame); tiles: [(anim, frame)]. Writes <prefix>_hero.png and <prefix>_animations.png."""
    scene = bpy.context.scene
    light_dir = -Vector((1.2, 1.8, -2.6)).normalized()
    for m in list(bpy.data.materials):
        if "base" in m:
            _toonify(m, light_dir)
    ol = bpy.data.materials.new("Outline")
    ol.use_nodes = True
    ol.node_tree.nodes.clear()
    o = ol.node_tree.nodes.new("ShaderNodeOutputMaterial")
    e = ol.node_tree.nodes.new("ShaderNodeEmission")
    e.inputs["Color"].default_value = (0.01, 0.0, 0.02, 1)
    ol.node_tree.links.new(e.outputs[0], o.inputs["Surface"])
    ol.use_backface_culling = True
    mesh.data.materials.append(ol)
    s = mesh.modifiers.new("Outline", "SOLIDIFY")
    s.thickness = outline
    s.offset = 1.0
    s.use_flip_normals = True
    s.material_offset = len(mesh.data.materials) - 1
    bpy.ops.mesh.primitive_plane_add(size=60)
    gm = bpy.data.materials.new("Ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.05, 0.045, 0.07, 1)
    bpy.context.active_object.data.materials.append(gm)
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

    def shoot(path, loc, res):
        cam.data.lens = 55
        cam.location = Vector(loc) * cam_dist
        cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.resolution_x = scene.render.resolution_y = res
        scene.render.filepath = path
        bpy.ops.render.render(write_still=True)
        return path

    tmp = os.path.join(out_dir, "_tiles")
    os.makedirs(tmp, exist_ok=True)
    pose_at(*hero_pose)
    shoot(os.path.join(out_dir, f"{prefix}_hero.png"), (-3.4, -4.2, 2.6), 1080)
    paths = []
    for i, (an, f) in enumerate(tiles):
        pose_at(an, f)
        paths.append(shoot(os.path.join(tmp, f"t{i}.png"), (-3.6, -3.4, 2.4), 540))
    imgs = [bpy.data.images.load(p) for p in paths]
    w, h = imgs[0].size
    arr = [np.array(i.pixels[:], dtype=np.float32).reshape(h, w, 4) for i in imgs]
    full = np.concatenate(arr, axis=1)
    out = bpy.data.images.new("sheet", full.shape[1], full.shape[0], alpha=True)
    out.pixels.foreach_set(full.ravel())
    out.filepath_raw = os.path.join(out_dir, f"{prefix}_animations.png")
    out.file_format = "PNG"
    out.save()
    for p in os.listdir(tmp):
        os.remove(os.path.join(tmp, p))
    os.rmdir(tmp)
    print("renders done")
