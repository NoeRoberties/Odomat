"""Odomat - 3D Player robot, VOXEL version built from the 2D pixel-art sprites.

Same skeleton, modules and animations as build_player_3d.py; only the geometry differs.

Run:
    blender -b --factory-startup --python art-sources/player-3d/build_player_voxel.py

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
GLB = os.path.join(REPO, "godot-project", "odomat", "Assets", "Player", "3D", "player_voxel.glb")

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


# =========================================================================== VOXEL GEOMETRY
# The robot is rebuilt from the 2D sprites (Assets/Player/*.png): one voxel = one sprite
# pixel (VOX metres). Head and torso are revolved from the front sprite rows (each row's
# width gives an elliptic slice), the legs are extruded from the leg sprite, the arms are
# simple voxelised capsules in the sprite palette. Seen from the front at the 2D scale the
# model matches the sprite, and it stays pixel art from every angle.
VOX = 0.034
SPRITE_DIR = os.path.join(REPO, "godot-project", "odomat", "Assets", "Player")

WHITE_C = (255, 255, 255)
LGREY_C = (205, 205, 205)
DGREY_C = (107, 107, 107)
MAG_C = (211, 39, 200)
DMAG_C = (169, 0, 158)
BROWN_C = (123, 78, 19)
PLUM_C = (92, 22, 70)
STEEL_C = (60, 92, 112)
METAL_C = (52, 44, 64)
BLADE_C = (255, 110, 235)


def load_sprite(rel, cell, size=64):
    img = bpy.data.images.load(os.path.join(SPRITE_DIR, rel))
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]  # top row first
    cx, cy = cell
    c = px[cy * size:(cy + 1) * size, cx * size:(cx + 1) * size]
    out = {}
    for y in range(size):
        for x in range(size):
            if c[y, x, 3] > 0.5:
                out[(x, y)] = tuple(int(round(v * 255)) for v in c[y, x, :3])
    return out


# module -> {(ix, iy, iz): (rgb, glow, bone)}
VOXELS = {}


def put(module, key, rgb, bone, glow=False, keep=False):
    d = VOXELS.setdefault(module, {})
    if keep and key in d:
        return
    d[key] = (rgb, glow, bone)


def iz_of_row(Y):
    return 57 - Y  # sprite row 57 (bottom of the boots) is the first voxel layer


def centre(i):
    return (i + 0.5) * VOX


# ---- head + torso, revolved from the chest_head sprite (cell 0,0: facing the camera)
chest = load_sprite("chest_head.png", (0, 0))
rows = {}
for (x, y), c in chest.items():
    rows.setdefault(y, []).append(x)
ys = sorted(rows)
top = ys[0]
for Y in ys:
    r = Y - top  # row inside the sprite (0 = top of the dome)
    xs = rows[Y]
    half = max(1, round((max(xs) - min(xs) + 1) / 2))
    if r <= 13:
        part, bone, kd = "head", "head", 0.88
    elif r <= 33:
        part, bone, kd = "body", "spine", 0.78
    else:
        part, bone, kd = "pelvis", "hips", 0.8
    if r == 33:
        half += 1  # the grey skirt sticks out a bit
    dhalf = max(1.0, half * kd)
    iz = iz_of_row(Y)
    for k in range(-half, half):
        for m in range(-int(math.ceil(dhalf)), int(math.ceil(dhalf))):
            if ((k + 0.5) / half) ** 2 + ((m + 0.5) / dhalf) ** 2 > 1.0:
                continue
            front = m < -dhalf * 0.35
            back = m > dhalf * 0.35
            if part == "head":
                if r <= 7:
                    col = WHITE_C
                elif r == 8:
                    col = LGREY_C
                elif r == 9:
                    col = DMAG_C
                elif r <= 12:
                    col = DMAG_C if back else MAG_C
                    if front and r in (10, 11) and k in (-3, 2):
                        col = WHITE_C  # eyes
                else:
                    col = WHITE_C
            elif part == "body":
                col = LGREY_C if r == 33 else WHITE_C
                # the "M" emblem, taken pixel for pixel from the sprite, on the front face
                if front and 24 <= r <= 30:
                    src = chest.get((k + 10 + 22, Y))  # sprite columns 22..41, centre between 31 and 32
                    if src is not None and src[0] > 190 and src[1] < 80:
                        col = MAG_C
            else:
                col = DGREY_C
            put("ChestHead", (k, m, iz), col, bone)

# ---- legs, extruded from the leg sprite (cell 0,0); the screen-left leg is the pattern
legs = load_sprite("Legs/legs_default.png", (0, 0))
lx = [x for (x, y) in legs if x < 30]
lx0, lx1 = min(lx), max(lx)
lrows = {}
for (x, y), c in legs.items():
    if lx0 <= x <= lx1:
        lrows.setdefault(y, []).append(x)
pcx = (lx0 + lx1 + 1) / 2.0  # pattern centre (between two columns)
for side, sx in (("L", 1), ("R", -1)):
    for Y, xs in lrows.items():
        z = centre(iz_of_row(Y))
        if Y < 41:
            continue  # hidden under the pelvis
        bone = f"thigh.{side}" if z > 0.45 else (f"shin.{side}" if z > 0.13 else f"foot.{side}")
        w = max(xs) - min(xs) + 1
        dh = max(2, round(w * 0.45))
        boot = z <= 0.13
        wpat = lx1 - lx0 + 1
        for x in xs:
            col = legs[(x, Y)]
            j = x - lx0
            # legs centred on the thigh bones (x = +-0.17 m = +-5 voxels), mirrored
            ix = 5 - wpat // 2 + j if sx > 0 else -(5 - wpat // 2 + j) - 1
            for m in range(-dh - (4 if boot else 0), dh):
                put("Legs", (ix, m, iz_of_row(Y)), col, bone)

# ---- arms: voxelised capsules on the same grid
S0, E0, W0, H0 = Vector((0.47, 0, 1.12)), Vector((0.53, 0, 0.88)), Vector((0.55, -0.03, 0.62)), Vector((0.55, -0.03, 0.5))
S0v, E0v, W0v = S0, E0, W0  # same joints as the smooth model's skeleton


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length, t


def voxelise(module, bone, test, bounds, keep=False):
    (x0, y0, z0), (x1, y1, z1) = bounds
    for ix in range(int(math.floor(x0 / VOX)) - 1, int(math.ceil(x1 / VOX)) + 1):
        for iy in range(int(math.floor(y0 / VOX)) - 1, int(math.ceil(y1 / VOX)) + 1):
            for iz in range(int(math.floor(z0 / VOX)) - 1, int(math.ceil(z1 / VOX)) + 1):
                p = Vector((centre(ix), centre(iy), centre(iz)))
                res = test(p)
                if res:
                    put(module, (ix, iy, iz), res[0], bone, glow=res[1] if len(res) > 1 else False, keep=keep)


def capsule(a, b, r, col_fn):
    def t(p):
        d, s = seg_dist(p, a, b)
        return col_fn(p, s) if d <= r else None
    lo = Vector((min(a.x, b.x) - r, min(a.y, b.y) - r, min(a.z, b.z) - r))
    hi = Vector((max(a.x, b.x) + r, max(a.y, b.y) + r, max(a.z, b.z) + r))
    return t, (tuple(lo), tuple(hi))


def ball(c, r, col_fn):
    return capsule(c, c + Vector((0, 0, 1e-4)), r, col_fn)


def flat(col, glow=False):
    return lambda p, s: (col, glow)


def arm(side, sx, mod, hand=True):
    S, E, W = mirror(S0v, sx), mirror(E0v, sx), mirror(W0v, sx)
    # pauldron: dome over the shoulder, magenta trim at its lower edge
    pc = S + Vector((0.02 * sx, 0, 0.03))

    def pauldron(p):
        q = p - pc
        if q.z < -0.03:
            return None
        if (q.x / 0.15) ** 2 + (q.y / 0.14) ** 2 + (q.z / 0.12) ** 2 > 1.0:
            return None
        return (MAG_C, False) if q.z < 0.0 else (WHITE_C, False)
    voxelise(mod, f"upperarm.{side}", pauldron, (tuple(pc - Vector((0.16,) * 3)), tuple(pc + Vector((0.16,) * 3))))
    t, b = ball(S, 0.09, flat(DGREY_C))
    voxelise(mod, f"upperarm.{side}", t, b, keep=True)
    t, b = capsule(S, E, 0.05, flat(LGREY_C))
    voxelise(mod, f"upperarm.{side}", t, b, keep=True)
    t, b = ball(E, 0.065, flat(DGREY_C))
    voxelise(mod, f"forearm.{side}", t, b, keep=True)
    t, b = capsule(E + (W - E) * 0.12, W, 0.085,
                   lambda p, s: ((MAG_C if 0.42 < s < 0.58 else WHITE_C), False))
    voxelise(mod, f"forearm.{side}", t, b, keep=True)
    if hand:
        t, b = ball(W + Vector((0, 0, -0.04)), 0.06, flat(DGREY_C))
        voxelise(mod, f"hand.{side}", t, b, keep=True)
        for dx in (-0.04, 0.0, 0.04):
            t, b = capsule(W + Vector((dx * sx, -0.02, -0.06)), W + Vector((dx * 1.2 * sx, -0.06, -0.18)), 0.022, flat(LGREY_C))
            voxelise(mod, f"hand.{side}", t, b, keep=True)


arm("L", 1, "LeftArm_Default")
arm("R", -1, "RightArm_Default")

# right arm with the energy sword (blade forward along -Y, like the smooth model)
mod = "RightArm_Sword"
arm("R", -1, mod, hand=False)
W = mirror(W0v, -1)
gz = W.z - 0.055
t, b = ball(W + Vector((0, 0, -0.05)), 0.07, flat(LGREY_C))
voxelise(mod, "hand.R", t, b, keep=True)
t, b = capsule(Vector((W.x, 0.08, gz)), Vector((W.x, -0.12, gz)), 0.026, flat(DGREY_C))
voxelise(mod, "hand.R", t, b, keep=True)
t, b = ball(Vector((W.x, 0.095, gz)), 0.036, flat(MAG_C))
voxelise(mod, "hand.R", t, b, keep=True)


def guard(p):
    q = p - Vector((W.x, -0.13, gz))
    return (MAG_C, False) if abs(q.x) < 0.035 and abs(q.y) < 0.025 and abs(q.z) < 0.09 else None
voxelise(mod, "hand.R", guard, ((W.x - 0.05, -0.16, gz - 0.1), (W.x + 0.05, -0.1, gz + 0.1)), keep=True)


def blade(p):
    q = p - Vector((W.x, -0.15, gz))
    L = 1.0
    t_ = -q.y / L
    if t_ < 0.0 or t_ > 1.0:
        return None
    hz = 0.05 * (1.0 - t_) + 0.017  # tapers to a 1-voxel tip
    if abs(q.x) <= 0.017 and abs(q.z) <= hz:
        return ((255, 235, 252) if abs(q.z) < 0.02 else BLADE_C, True)
    return None
voxelise(mod, "hand.R", blade, ((W.x - 0.03, -1.2, gz - 0.08), (W.x + 0.03, -0.1, gz + 0.08)), keep=True)

# left arm cannon (revolver style, voxel version of the smooth model)
mod = "LeftArm_Cannon"
arm("L", 1, mod, hand=False)
E, W = E0v.copy(), W0v.copy()
d = (W - E).normalized()
up_ = (Vector((0, -1, 0)) - d * d.dot(Vector((0, -1, 0)))).normalized()


def gun(p):
    q = p - E
    s = q.dot(d)
    rad = (q - d * s).length
    if 0.0 <= s < 0.17 and rad <= 0.1:
        return (MAG_C if 0.07 < s < 0.11 else PLUM_C, False)
    if 0.17 <= s < 0.3 and rad <= 0.095:
        ang = math.atan2((q - d * s).dot(up_.cross(d)), (q - d * s).dot(up_))
        groove = rad > 0.06 and abs(math.sin(ang * 3)) < 0.35
        return (METAL_C if groove else STEEL_C, False)
    if 0.3 <= s < 0.34 and rad <= 0.085:
        return (MAG_C, True)
    if 0.34 <= s < 0.6 and rad <= 0.065:
        return (METAL_C if rad < 0.05 else LGREY_C, False)
    if 0.6 <= s < 0.64 and rad <= 0.06:
        return ((20, 16, 28) if rad < 0.03 else PLUM_C, False)
    return None
lo = E - Vector((0.15, 0.25, 0.75))
hi = E + Vector((0.15, 0.15, 0.15))
voxelise(mod, "forearm.L", gun, (tuple(lo), tuple(hi)), keep=True)

# ---- materials (vertex colour driven) and meshes: one object per (module, bone)
def vox_mat(name, glow):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    ca = nt.nodes.new("ShaderNodeVertexColor")
    ca.layer_name = "Col"
    nt.links.new(ca.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.6
    if glow:
        nt.links.new(ca.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = 2.0
    m["base"] = (1, 1, 1)
    m["emit"] = 2.0 if glow else 0.0
    return m


VOXMAT = vox_mat("Voxel", False)
VOXGLOW = vox_mat("VoxelGlow", True)

NB = [((1, 0, 0), 0), ((-1, 0, 0), 0), ((0, 1, 0), 1), ((0, -1, 0), 1), ((0, 0, 1), 2), ((0, 0, -1), 2)]


def face_quad(ix, iy, iz, n):
    c = Vector((centre(ix), centre(iy), centre(iz)))
    h = VOX / 2
    nx, ny, nz = n
    nvec = Vector(n)
    # two tangent axes
    t1 = Vector((0, 1, 0)) if nx else Vector((1, 0, 0))
    t2 = nvec.cross(t1)
    fc = c + nvec * h
    return [fc - t1 * h - t2 * h, fc + t1 * h - t2 * h, fc + t1 * h + t2 * h, fc - t1 * h + t2 * h]


def srgb_to_lin(c):
    c = c / 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


for module, vox in VOXELS.items():
    by_bone = {}
    for key, (rgb, glow, bone) in vox.items():
        by_bone.setdefault(bone, []).append((key, rgb, glow))
    for bone, items in by_bone.items():
        bm = bmesh.new()
        col_layer = bm.loops.layers.color.new("Col")
        for (ix, iy, iz), rgb, glow in items:
            for n, _ in NB:
                if (ix + n[0], iy + n[1], iz + n[2]) in vox:
                    continue
                vs = [bm.verts.new(p) for p in face_quad(ix, iy, iz, n)]
                f = bm.faces.new(vs)
                f.normal_update()
                if f.normal.dot(Vector(n)) < 0:
                    f.normal_flip()
                f.material_index = 1 if glow else 0
                lin = tuple(srgb_to_lin(v) for v in rgb) + (1.0,)
                for loop in f.loops:
                    loop[col_layer] = lin
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=VOX * 0.01)
        name = f"{module}_{bone}"
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(name, me)
        scene.collection.objects.link(o)
        me.materials.append(VOXMAT)
        me.materials.append(VOXGLOW)
        o["bone"] = bone
        o["module"] = module
    print("voxels", module, len(vox))


# =========================================================================== bake parts into module meshes
meshes = [o for o in scene.objects if o.type == "MESH"]
for o in scene.objects:
    o.select_set(o in meshes)
bpy.context.view_layer.objects.active = meshes[0]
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


bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "player_voxel.blend"))
print("ODOMAT_PLAYER_VOXEL_DONE")
