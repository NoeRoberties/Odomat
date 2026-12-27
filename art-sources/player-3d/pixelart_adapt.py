"""Odomat - adapt an animated 3D character for low-resolution pixel-art sprite rendering.

PART 1 of the 3D -> 2D sprite pipeline (Dead Cells style). Run it on a COPY of the model:

    blender -b art-sources/player-3d/player.blend --python art-sources/player-3d/pixelart_adapt.py

It never overwrites the source file: the result is saved as OUTPUT_BLEND (default
player_pixel.blend next to the source). Then render it with render_sprites.py.

What it does (each step can be switched off in the settings below):
  1. Mesh cleanup        - drops micro-detail modifiers (bevel, subdivision...), merges
                           near-duplicate vertices, optional decimation, optional removal of
                           tiny loose islands (straps, rivets) that only cause pixel shimmer.
  2. Chunky proportions  - scales the readability parts (head, hands, feet, weapons) around
                           their bone, and pushes limbs away from the torso (bone + geometry)
                           so the silhouette never merges into a blob. Animations are kept:
                           only the rest geometry/bones move, keyframes are untouched.
  3. Modular separation  - puts every swappable part (arms, weapons...) in its own collection
                           (MOD_<name>) parented to the rig, so the render script can toggle it
                           or render it on its own layer.
  4. Flat materials      - replaces PBR shading by flat colour blocks (Emission, or stepped
                           toon bands), every Image Texture switched to Closest filtering.
  5. Snappy timing       - resamples every action on a fixed step ("on twos") and makes all
                           keys CONSTANT, so strikes snap pose-to-pose like 2D animation.
"""
import os
import bpy
import bmesh
from mathutils import Vector
from bpy_extras import anim_utils

# =========================================================================== settings
RIG_NAME = "PlayerRig"             # the armature driving the character
OUTPUT_BLEND = None                # None -> "<source>_pixel.blend" next to the source file

# 1. cleanup
DROP_MODIFIERS = {"BEVEL", "SUBSURF", "MULTIRES", "DISPLACE", "WEIGHTED_NORMAL"}
MERGE_DISTANCE = 0.002             # metres; 0 disables
DECIMATE_RATIO = 1.0               # < 1.0 adds a collapse decimation (e.g. 0.5)
MIN_ISLAND_SIZE = 0.0              # metres; loose parts smaller than this are deleted (0 = off)

# 2. proportions: bone -> scale factor applied to the geometry bound to that bone
SCALE_PARTS = {
    "head": 1.18,
    "hand.L": 1.3, "hand.R": 1.3,   # hands + whatever they hold (sword, cannon tip)
    "foot.L": 1.15, "foot.R": 1.15,
}
# bone -> offset (metres, armature space). The bone, its children and their geometry move.
PUSH_PARTS = {
    "upperarm.L": (0.05, 0.0, 0.0),
    "upperarm.R": (-0.05, 0.0, 0.0),
    "thigh.L": (0.02, 0.0, 0.0),
    "thigh.R": (-0.02, 0.0, 0.0),
}

# 3. modules: collection name -> object names (or name prefixes ending with "*")
MODULES = {
    "Body": ["ChestHead", "Legs"],
    "LeftArm_Default": ["LeftArm_Default"],
    "LeftArm_Cannon": ["LeftArm_Cannon"],
    "RightArm_Default": ["RightArm_Default"],
    "RightArm_Sword": ["RightArm_Sword"],
}

# 4. materials: "FLAT" = unlit colour (best with a normal map: the engine does the light),
#               "TOON" = lit, quantised to TOON_BANDS steps, "KEEP" = leave materials alone
MATERIAL_MODE = "FLAT"
TOON_BANDS = (0.35, 0.75, 1.0)     # brightness of each band, darkest first

# 5. animation
STEP_ANIMATION = True
STEP_FRAMES = 2                    # keep one pose every N frames (2 = "on twos")
STEP_SKIP = ()                     # action names to leave smooth (e.g. ("idle-loop",))


# =========================================================================== helpers
def rig_meshes(rig):
    return [o for o in bpy.data.objects if o.type == "MESH" and
            (o.parent == rig or any(m.type == "ARMATURE" and m.object == rig for m in o.modifiers))]


def verts_of_bones(obj, bones, min_w=0.5):
    """Indices of the vertices mostly weighted to any of `bones`."""
    idx = {obj.vertex_groups[b].index for b in bones if b in obj.vertex_groups}
    if not idx:
        return []
    out = []
    for v in obj.data.vertices:
        if any(g.group in idx and g.weight >= min_w for g in v.groups):
            out.append(v.index)
    return out


def descendants(bone):
    out = [bone.name]
    for c in bone.children:
        out += descendants(c)
    return out


# =========================================================================== 1. cleanup
def cleanup(meshes):
    for o in meshes:
        for m in list(o.modifiers):
            if m.type in DROP_MODIFIERS:
                o.modifiers.remove(m)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        if MERGE_DISTANCE > 0:
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=MERGE_DISTANCE)
        if MIN_ISLAND_SIZE > 0:
            seen = set()
            for f in bm.faces:
                if f in seen:
                    continue
                island, stack = [], [f]
                while stack:
                    g = stack.pop()
                    if g in seen:
                        continue
                    seen.add(g)
                    island.append(g)
                    for e in g.edges:
                        stack += [h for h in e.link_faces if h not in seen]
                co = [v.co for g in island for v in g.verts]
                size = max((max(c[i] for c in co) - min(c[i] for c in co)) for i in range(3))
                if size < MIN_ISLAND_SIZE:
                    bmesh.ops.delete(bm, geom=island, context="FACES")
        bm.to_mesh(o.data)
        bm.free()
        if DECIMATE_RATIO < 1.0:
            d = o.modifiers.new("PixelDecimate", "DECIMATE")
            d.ratio = DECIMATE_RATIO
            # keep the armature last so the decimation runs on the rest shape
            while o.modifiers[-1] != d and o.modifiers.find("PixelDecimate") > 0:
                bpy.context.view_layer.objects.active = o
                bpy.ops.object.modifier_move_up(modifier="PixelDecimate")
        print(f"cleanup {o.name}: {len(o.data.vertices)} verts")


# =========================================================================== 2. proportions
def exaggerate(rig, meshes):
    arm = rig.data
    # scale parts around their bone head (rest pose)
    for bname, k in SCALE_PARTS.items():
        b = arm.bones.get(bname)
        if b is None:
            print("  (no bone", bname, ")")
            continue
        for o in meshes:
            pivot = o.matrix_world.inverted() @ rig.matrix_world @ b.head_local
            for i in verts_of_bones(o, [bname]):
                v = o.data.vertices[i]
                v.co = pivot + (v.co - pivot) * k
    # push limbs: move vertices first (needs rest bone list), then the edit bones
    for bname, off in PUSH_PARTS.items():
        b = arm.bones.get(bname)
        if b is None:
            continue
        chain = descendants(b)
        for o in meshes:
            d = (o.matrix_world.inverted().to_3x3() @ rig.matrix_world.to_3x3()) @ Vector(off)
            for i in verts_of_bones(o, chain):
                o.data.vertices[i].co += d
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for bname, off in PUSH_PARTS.items():
        eb = arm.edit_bones.get(bname)
        if eb is None:
            continue
        eb.use_connect = False
        for n in descendants(arm.bones[bname]):
            e = arm.edit_bones[n]
            e.head += Vector(off)
            e.tail += Vector(off)
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in meshes:
        o.data.update()


# =========================================================================== 3. modules
def separate_modules(rig, meshes):
    root = bpy.data.collections.get("PixelModules") or bpy.data.collections.new("PixelModules")
    if root.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(root)
    for mod, names in MODULES.items():
        col = bpy.data.collections.get("MOD_" + mod) or bpy.data.collections.new("MOD_" + mod)
        if col.name not in root.children:
            root.children.link(col)
        for o in meshes:
            if any(o.name == n or (n.endswith("*") and o.name.startswith(n[:-1])) for n in names):
                for c in list(o.users_collection):
                    c.objects.unlink(o)
                col.objects.link(o)
                if o.parent != rig:
                    mw = o.matrix_world.copy()
                    o.parent = rig
                    o.matrix_world = mw
                o["module"] = mod
    print("modules:", {c.name: [o.name for o in c.objects] for c in root.children})


# =========================================================================== 4. materials
def _base_source(mat):
    """(output socket feeding the base colour or None, flat colour, emission strength)."""
    nt = mat.node_tree
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        return None, tuple(mat.diffuse_color), 0.0
    inp = bsdf.inputs["Base Color"]
    src = inp.links[0].from_socket if inp.is_linked else None
    emit = bsdf.inputs["Emission Strength"].default_value
    col = tuple(inp.default_value)
    if emit > 0 and not inp.is_linked:
        ec = bsdf.inputs["Emission Color"].default_value
        if sum(ec[:3]) > 0.05:
            col = tuple(ec)
    return src, col, emit


def flatten_materials():
    for mat in bpy.data.materials:
        if mat.node_tree is None:
            continue
        nt = mat.node_tree
        for n in nt.nodes:
            if n.type == "TEX_IMAGE":
                n.interpolation = "Closest"
        if MATERIAL_MODE == "KEEP":
            continue
        out = next((n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"), None)
        if out is None:
            continue
        src, col, emit = _base_source(mat)
        # colour feeding the shader: the original texture/attribute node, or a flat RGB
        if src is None:
            rgb = nt.nodes.new("ShaderNodeRGB")
            rgb.outputs[0].default_value = col
            src = rgb.outputs[0]
        em = nt.nodes.new("ShaderNodeEmission")
        em.location = (out.location.x - 220, out.location.y)
        if MATERIAL_MODE == "TOON" and emit <= 0:
            # light -> constant colour ramp bands -> x base colour
            diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
            s2r = nt.nodes.new("ShaderNodeShaderToRGB")
            ramp = nt.nodes.new("ShaderNodeValToRGB")
            ramp.color_ramp.interpolation = "CONSTANT"
            els = ramp.color_ramp.elements
            n = len(TOON_BANDS)
            while len(els) < n:
                els.new(0.5)
            for i, v in enumerate(TOON_BANDS):
                els[i].position = i / n
                els[i].color = (v, v, v, 1)
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            nt.links.new(diff.outputs[0], s2r.inputs[0])
            nt.links.new(s2r.outputs["Color"], ramp.inputs["Fac"])
            nt.links.new(src, mix.inputs[6])
            nt.links.new(ramp.outputs["Color"], mix.inputs[7])
            nt.links.new(mix.outputs[2], em.inputs["Color"])
        else:
            nt.links.new(src, em.inputs["Color"])
        em.inputs["Strength"].default_value = 1.0
        nt.links.new(em.outputs[0], out.inputs["Surface"])
        mat["pixel_flat"] = MATERIAL_MODE
    print("materials:", MATERIAL_MODE, len(bpy.data.materials))


# =========================================================================== 5. animation
def step_action(act, step):
    """Resample every curve of `act` every `step` frames with CONSTANT interpolation."""
    f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
    frames = list(range(f0, f1 + 1, step))
    if frames[-1] != f1:
        frames.append(f1)          # keep the last pose so loops/attacks end where they should
    for slot in act.slots:
        bag = anim_utils.action_get_channelbag_for_slot(act, slot)
        if bag is None:
            continue
        for fc in bag.fcurves:
            vals = [fc.evaluate(f) for f in frames]
            fc.keyframe_points.clear()
            fc.keyframe_points.add(len(frames))
            for kp, f, v in zip(fc.keyframe_points, frames, vals):
                kp.co = (f, v)
                kp.interpolation = "CONSTANT"
            fc.update()


def step_animations():
    for act in bpy.data.actions:
        if act.name in STEP_SKIP:
            continue
        step_action(act, STEP_FRAMES)
    print("animations stepped on", STEP_FRAMES, "frames")


# =========================================================================== main
def main():
    rig = bpy.data.objects.get(RIG_NAME)
    if rig is None:
        raise SystemExit(f"armature '{RIG_NAME}' not found")
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    meshes = rig_meshes(rig)
    cleanup(meshes)
    exaggerate(rig, meshes)
    separate_modules(rig, meshes)
    flatten_materials()
    if STEP_ANIMATION:
        step_animations()
    src = bpy.data.filepath
    out = OUTPUT_BLEND or (os.path.splitext(src)[0] + "_pixel.blend")
    if os.path.abspath(out) == os.path.abspath(src):
        raise SystemExit("refusing to overwrite the source .blend")
    bpy.ops.wm.save_as_mainfile(filepath=out, copy=True)
    print("PIXEL_ADAPT_DONE", out)


main()
