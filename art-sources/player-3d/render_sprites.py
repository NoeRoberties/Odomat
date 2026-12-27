"""Odomat - batch-render an animated 3D character into pixel-art sprite sequences/sheets.

PART 2 of the 3D -> 2D sprite pipeline (Dead Cells style). Blender 4.2+ / 5.x, EEVEE.

    blender -b art-sources/player-3d/player_pixel.blend --python art-sources/player-3d/render_sprites.py

Optional command-line overrides (after "--"):
    -- --actions idle-loop,attack_sword --angles 0,90 --variants sword --out D:/sprites

For every VARIANT x ACTION x DIRECTION it writes, per frame, two synchronised RGBA PNGs:
    OUTPUT_DIR/<variant>/<action>/angle_<deg>/diffuse_0000.png   flat colour, hard alpha
    OUTPUT_DIR/<variant>/<action>/angle_<deg>/normal_0000.png    camera-space normal map
and, if PACK_SHEETS, one horizontal sheet per pass next to them (diffuse_sheet.png ...).

Pixel exactness: the render IS the sprite (RES_X x RES_Y at 100 %), 1 sample, 0.01 px box
filter, Standard view transform, transparent film, alpha thresholded -> no half-transparent
edge pixel, no colour shift. The camera never moves: the character is rotated around Z for
the directions, so every action/angle shares the same pixel grid and pivot.

Normal map convention: camera space, R = +X (right), G = +Y (up, OpenGL/Godot), B = towards
the viewer; set FLIP_GREEN for DirectX-style engines.
"""
import math
import os
import sys
import bpy
import numpy as np
from mathutils import Euler, Vector

# =========================================================================== settings
RES_X, RES_Y = 128, 128            # final sprite size in pixels
ORTHO_SCALE = None                 # world units covered by the frame width; None = auto-fit
CAMERA_ANGLE_DEG = 0.0             # camera elevation: 0 = pure side/front view, 30 = 2:1 iso-like
DIRECTION_ANGLES = [90]            # character Z rotations (deg). 90 = faces screen-right.
                                   # 4 dirs: [0, 90, 180, 270]   8 dirs: range(0, 360, 45)
ROOT_OBJECT_NAME = "PlayerRig"     # object rotated for the directions (armature / root empty)
OUTPUT_DIR = "//sprites"           # "//" = next to the .blend
ACTIONS = None                     # None = every action; or ["idle-loop", "attack_sword", ...]
VARIANTS = {                       # module collections shown for each variant (see adapt script)
    "cannon_sword": ["MOD_Body", "MOD_LeftArm_Cannon", "MOD_RightArm_Sword"],
    "cannon_default": ["MOD_Body", "MOD_LeftArm_Cannon", "MOD_RightArm_Default"],
    "default_sword": ["MOD_Body", "MOD_LeftArm_Default", "MOD_RightArm_Sword"],
    "default_default": ["MOD_Body", "MOD_LeftArm_Default", "MOD_RightArm_Default"],
}
FRAME_STEP = 1                     # render every Nth frame (2 if the actions are not stepped)
PACK_SHEETS = True                 # also assemble one horizontal strip per pass
FLIP_GREEN = False                 # DirectX normal maps (Y down)
ALPHA_THRESHOLD = 0.5              # alpha is forced to 0/1 around this value
PADDING_PX = 4                     # free pixels kept around the character by the auto-fit
ATLAS_DIR = None                   # if set: one atlas per variant/action/pass (rows = directions,
                                   # columns = frames) + sprites.json, ready for a game engine


# =========================================================================== CLI overrides
def _cli():
    global ACTIONS, DIRECTION_ANGLES, OUTPUT_DIR, VARIANTS, RES_X, RES_Y
    global CAMERA_ANGLE_DEG, FRAME_STEP, ATLAS_DIR, PACK_SHEETS
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    it = iter(argv)
    for a in it:
        v = next(it, "")
        if a == "--actions":
            ACTIONS = v.split(",")
        elif a == "--angles":
            DIRECTION_ANGLES = [float(x) for x in v.split(",")]
        elif a == "--out":
            OUTPUT_DIR = v
        elif a == "--variants":
            VARIANTS = {k: VARIANTS[k] for k in v.split(",")}
        elif a == "--res":
            RES_X = RES_Y = int(v)
        elif a == "--elevation":
            CAMERA_ANGLE_DEG = float(v)
        elif a == "--step":
            FRAME_STEP = int(v)
        elif a == "--atlas-dir":
            ATLAS_DIR = v
        elif a == "--no-sheets":
            PACK_SHEETS = v != "0"


# =========================================================================== render settings
def setup_render(scene):
    r = scene.render
    r.engine = "BLENDER_EEVEE" if "BLENDER_EEVEE" in {e.identifier for e in
               bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items} else "BLENDER_EEVEE_NEXT"
    r.resolution_x, r.resolution_y, r.resolution_percentage = RES_X, RES_Y, 100
    r.pixel_aspect_x = r.pixel_aspect_y = 1.0
    r.film_transparent = True
    r.filter_size = 0.01                       # ~box filter, no edge blending
    r.use_motion_blur = False
    r.image_settings.file_format = "PNG"
    r.image_settings.color_mode = "RGBA"
    ee = scene.eevee
    ee.taa_render_samples = 1                  # one sample: no anti-aliasing
    for prop in ("use_bloom", "use_gtao", "use_ssr", "use_motion_blur", "use_shadows",
                 "use_raytracing", "use_volumetric_shadows"):
        if hasattr(ee, prop):
            setattr(ee, prop, False)
    vs = scene.view_settings
    vs.view_transform = "Standard"             # no Filmic/AgX wash-out
    vs.look = "None"
    vs.exposure, vs.gamma = 0.0, 1.0
    scene.display_settings.display_device = "sRGB"
    scene.sequencer_colorspace_settings.name = "sRGB"
    vl = scene.view_layers[0]
    vl.use_pass_combined = True
    vl.use_pass_normal = True
    vl.use_pass_z = False


# =========================================================================== camera
def character_bounds(scene, meshes, actions):
    """World bounding box + horizontal radius around the root, over every action frame."""
    radius = 0.0
    lo = Vector((1e9,) * 3)
    hi = Vector((-1e9,) * 3)
    dg = bpy.context.evaluated_depsgraph_get()
    rig = bpy.data.objects[ROOT_OBJECT_NAME]
    pivot = rig.matrix_world.translation
    for act in actions:
        set_action(rig, act)
        f0, f1 = (int(x) for x in act.frame_range)
        for f in range(f0, f1 + 1, max(1, (f1 - f0) // 6)):
            scene.frame_set(f)
            for o in meshes:
                ev = o.evaluated_get(dg)
                me = ev.to_mesh()
                mw = ev.matrix_world
                for v in me.vertices:
                    p = mw @ v.co
                    lo = Vector(map(min, lo, p))
                    hi = Vector(map(max, hi, p))
                    radius = max(radius, math.hypot(p.x - pivot.x, p.y - pivot.y))
                ev.to_mesh_clear()
    return lo, hi, radius


def setup_camera(scene, lo, hi, radius):
    cam = bpy.data.objects.get("SpriteCam")
    if cam is None:
        cam = bpy.data.objects.new("SpriteCam", bpy.data.cameras.new("SpriteCam"))
        scene.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    root = bpy.data.objects[ROOT_OBJECT_NAME].matrix_world.translation
    # pivot: the root on the ground, centred on the bounding box height
    centre = Vector((root.x, root.y, (lo.z + hi.z) / 2))
    e = math.radians(CAMERA_ANGLE_DEG)
    if ORTHO_SCALE:
        scale = ORTHO_SCALE
    else:
        # the character turns around Z, so the horizontal extent is its bounding circle
        height = (hi.z - lo.z) * math.cos(e) + 2 * radius * math.sin(e)
        aspect = RES_X / RES_Y
        scale = max(2 * radius, height * aspect) * RES_X / max(1, RES_X - 2 * PADDING_PX)
    cam.data.ortho_scale = scale
    cam.data.sensor_fit = "HORIZONTAL"
    cam.data.clip_start, cam.data.clip_end = 0.01, 100.0
    # looks along +Y (at the character's front, which faces -Y), tilted down by the elevation
    cam.rotation_mode = "XYZ"
    cam.rotation_euler = Euler((math.pi / 2 - e, 0.0, 0.0))
    fwd = cam.rotation_euler.to_matrix() @ Vector((0, 0, -1))
    # snap the pivot onto a pixel centre so frames never jitter by half a pixel
    px = scale / RES_X
    right = cam.rotation_euler.to_matrix() @ Vector((1, 0, 0))
    up = cam.rotation_euler.to_matrix() @ Vector((0, 1, 0))
    off_r = (RES_X % 2) * px / 2
    off_u = (RES_Y % 2) * px / 2
    cam.location = centre - fwd * 20.0 + right * off_r + up * off_u
    scene.camera = cam
    print(f"camera: ortho_scale={scale:.3f} ({px * 100:.2f} cm/px), elevation={CAMERA_ANGLE_DEG}")
    cam["pivot_height"] = centre.z - root.z      # height of the image centre above the root
    return cam


# =========================================================================== compositor
def setup_compositor(scene, cam):
    ng = bpy.data.node_groups.new("SpritePasses", "CompositorNodeTree")
    if hasattr(scene, "compositing_node_group"):        # Blender 5.x
        scene.compositing_node_group = ng
    else:                                                # Blender 4.x
        scene.use_nodes = True
        ng = scene.node_tree
        ng.nodes.clear()
    N, L = ng.nodes, ng.links

    def node(t, x, y, **kw):
        n = N.new(t)
        n.location = (x, y)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    rl = node("CompositorNodeRLayers", -900, 0)

    # hard alpha: 1 where alpha > threshold, else 0
    hard = node("ShaderNodeMath", -650, -250, operation="GREATER_THAN")
    L.new(rl.outputs["Alpha"], hard.inputs[0])
    hard.inputs[1].default_value = ALPHA_THRESHOLD

    # diffuse: combined colour with the hard alpha
    dsep = node("CompositorNodeSeparateColor", -650, 200)
    dcomb = node("CompositorNodeCombineColor", -400, 200)
    L.new(rl.outputs["Image"], dsep.inputs[0])
    for c in ("Red", "Green", "Blue"):
        L.new(dsep.outputs[c], dcomb.inputs[c])
    L.new(hard.outputs[0], dcomb.inputs["Alpha"])

    # normal: world space -> camera space -> [0, 1], masked by the hard alpha
    rot = node("ShaderNodeVectorRotate", -650, -20, rotation_type="EULER_XYZ", invert=True)
    L.new(rl.outputs["Normal"], rot.inputs["Vector"])
    rot.inputs["Rotation"].default_value = cam.rotation_euler
    remap = node("ShaderNodeVectorMath", -450, -20, operation="MULTIPLY_ADD")
    L.new(rot.outputs[0], remap.inputs[0])
    remap.inputs[1].default_value = (0.5, -0.5 if FLIP_GREEN else 0.5, 0.5)
    remap.inputs[2].default_value = (0.5, 0.5, 0.5)
    nsep = node("ShaderNodeSeparateXYZ", -250, -20)
    L.new(remap.outputs[0], nsep.inputs[0])
    ncomb = node("CompositorNodeCombineColor", -50, -20)
    for a, c in zip("XYZ", ("Red", "Green", "Blue")):
        L.new(nsep.outputs[a], ncomb.inputs[c])
    L.new(hard.outputs[0], ncomb.inputs["Alpha"])
    # an 8-bit PNG is always written through the sRGB curve: pre-apply the inverse curve so
    # the stored bytes are exactly n * 0.5 + 0.5 (a normal map is data, not a colour)
    ncs = node("CompositorNodeConvertColorSpace", 150, -20)
    ncs.from_color_space = "sRGB"
    ncs.to_color_space = _linear_space()
    L.new(ncomb.outputs[0], ncs.inputs[0])

    out = node("CompositorNodeOutputFile", 200, 100)
    fmt = out.format
    if hasattr(fmt, "media_type"):                      # Blender 5.x: pick "image" first
        fmt.media_type = "IMAGE"
    fmt.file_format = "PNG"
    fmt.color_mode = "RGBA"
    fmt.color_depth = "8"
    if hasattr(out, "file_output_items"):               # Blender 5.x
        out.file_output_items.clear()
        di = out.file_output_items.new("RGBA", "diffuse_####")
        ni = out.file_output_items.new("RGBA", "normal_####")
        # the normal map is data: write it raw, never through the view transform
        ni.override_node_format = True
        ni.save_as_render = False
        if hasattr(ni.format, "media_type"):
            ni.format.media_type = "IMAGE"
        ni.format.file_format = "PNG"
        ni.format.color_mode = "RGBA"
        L.new(dcomb.outputs[0], out.inputs["diffuse_####"])
        L.new(ncs.outputs[0], out.inputs["normal_####"])
    else:                                                # Blender 4.x
        out.file_slots.clear()
        out.file_slots.new("diffuse_")
        out.file_slots.new("normal_")
        out.file_slots["normal_"].use_node_format = False
        out.file_slots["normal_"].save_as_render = False
        L.new(dcomb.outputs[0], out.inputs[0])
        L.new(ncs.outputs[0], out.inputs[1])
    return out


def _linear_space():
    """Name of the scene-linear colour space in this Blender's OCIO config."""
    names = {e.identifier for e in bpy.types.ColorManagedInputColorspaceSettings
             .bl_rna.properties["name"].enum_items}
    for n in ("Linear Rec.709", "Linear", "Linear CIE-XYZ D65"):
        if n in names:
            return n
    return "Linear Rec.709"


def set_output_dir(out_node, folder):
    os.makedirs(folder, exist_ok=True)
    if hasattr(out_node, "directory"):                  # Blender 5.x
        out_node.directory = folder + os.sep
        out_node.file_name = ""
    else:
        out_node.base_path = folder + os.sep


# =========================================================================== animation / modules
def set_action(rig, act):
    ad = rig.animation_data or rig.animation_data_create()
    for t in ad.nla_tracks:                              # NLA strips would blend in: mute them
        t.mute = True
    ad.action = act
    if hasattr(ad, "action_slot") and len(act.slots):
        ad.action_slot = act.slots[0]


def show_variant(collections):
    keep = set(collections)
    for col in bpy.data.collections:
        if col.name.startswith("MOD_"):
            on = col.name in keep
            col.hide_render = not on
            for o in col.objects:
                o.hide_render = not on


def _strip(folder, prefix, frames):
    """Frames <prefix>0000.png ... side by side, as a float array (bottom row first)."""
    imgs = []
    for f in frames:
        p = os.path.join(folder, f"{prefix}{f:04d}.png")
        if not os.path.exists(p):
            imgs.append(np.zeros((RES_Y, RES_X, 4), dtype=np.float32))
            continue
        im = bpy.data.images.load(p)
        im.colorspace_settings.name = "Non-Color"
        imgs.append(np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], 4))
        bpy.data.images.remove(im)
    return np.concatenate(imgs, axis=1)


def _save(arr, path):
    h, w = arr.shape[:2]
    out = bpy.data.images.new(os.path.basename(path), w, h, alpha=True)
    out.colorspace_settings.name = "Non-Color"           # bytes are written back unchanged
    out.pixels.foreach_set(arr.ravel())
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)


def pack_sheet(folder, prefix, frames):
    """Assemble <prefix>0000.png ... into one horizontal strip <prefix>sheet.png."""
    _save(_strip(folder, prefix, frames), os.path.join(folder, prefix + "sheet.png"))


def pack_atlas(folders, prefix, frames, path):
    """One row per direction (first direction on top), one column per frame."""
    rows = [_strip(f, prefix, frames) for f in folders]
    os.makedirs(os.path.dirname(path), exist_ok=True)
    _save(np.concatenate(rows[::-1], axis=0), path)       # pixel rows are stored bottom-up


# =========================================================================== main
def main():
    _cli()
    scene = bpy.context.scene
    rig = bpy.data.objects.get(ROOT_OBJECT_NAME)
    if rig is None:
        raise SystemExit(f"root object '{ROOT_OBJECT_NAME}' not found")
    for o in scene.objects:                              # only the character is rendered
        if o.type in {"MESH", "CURVE", "LIGHT"} and o.parent != rig and \
                not any(c.name.startswith("MOD_") for c in o.users_collection):
            o.hide_render = True
    actions = [a for a in bpy.data.actions if ACTIONS is None or a.name in ACTIONS]
    if not actions:
        raise SystemExit("no action to render")
    setup_render(scene)

    meshes = [o for o in scene.objects if o.type == "MESH" and not o.hide_render]
    base_rot = rig.rotation_euler.copy()
    rig.rotation_mode = "XYZ"
    # auto-fit once on every variant together, so all sheets share one scale and pivot
    show_variant(sorted({c for v in VARIANTS.values() for c in v}))
    lo, hi, radius = character_bounds(scene, [o for o in meshes if not o.hide_render], actions)
    cam = setup_camera(scene, lo, hi, radius)
    out = setup_compositor(scene, cam)
    root_dir = bpy.path.abspath(OUTPUT_DIR)

    total = 0
    manifest = {
        "cell": [RES_X, RES_Y], "pixel_size": cam.data.ortho_scale / RES_X,
        "pivot_height": cam["pivot_height"], "elevation": CAMERA_ANGLE_DEG,
        "angles": list(DIRECTION_ANGLES), "fps": scene.render.fps / scene.render.fps_base,
        "frame_step": FRAME_STEP, "variants": {k: v for k, v in VARIANTS.items()}, "actions": {},
    }
    for vname, cols in VARIANTS.items():
        show_variant(cols)
        for act in actions:
            set_action(rig, act)
            f0, f1 = (int(x) for x in act.frame_range)
            frames = list(range(f0, f1 + 1, FRAME_STEP))
            manifest["actions"][act.name] = {"frames": len(frames), "first": f0, "last": f1}
            folders = []
            for ang in DIRECTION_ANGLES:
                rig.rotation_euler = Euler((base_rot.x, base_rot.y, base_rot.z + math.radians(ang)))
                folder = os.path.join(root_dir, vname, act.name, f"angle_{int(ang)}")
                folders.append(folder)
                set_output_dir(out, folder)
                for f in frames:
                    scene.frame_set(f)
                    bpy.ops.render.render(write_still=False)   # the File Output node saves
                    total += 1
                if PACK_SHEETS:
                    pack_sheet(folder, "diffuse_", frames)
                    pack_sheet(folder, "normal_", frames)
                print(f"  {vname}/{act.name}/angle_{int(ang)}: {len(frames)} frames")
            if ATLAS_DIR:
                adir = bpy.path.abspath(ATLAS_DIR)
                for pas in ("diffuse", "normal"):
                    pack_atlas(folders, pas + "_", frames,
                               os.path.join(adir, vname, f"{act.name}_{pas}.png"))
    if ATLAS_DIR:
        import json
        with open(os.path.join(bpy.path.abspath(ATLAS_DIR), "sprites.json"), "w") as fh:
            json.dump(manifest, fh, indent=1)
    rig.rotation_euler = base_rot
    print("SPRITES_DONE", total, "frames ->", root_dir)


main()
