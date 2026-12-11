"""Odomat - 3D desert map with relief, built from the 2D assets in Assets/Map.

Run:
    blender -b --factory-startup --python art-sources/map-3d/build_map_3d.py

Outputs:
    godot-project/odomat/Assets/Map/3D/desert_map.glb    (terrain + props + markers)
    godot-project/odomat/Assets/Map/3D/textures/*.png     (iso tiles from the 2D sheets, unwarped to squares)
    art-sources/map-3d/desert_map.blend
    art-sources/map-3d/map_overview.png

Layout (Blender: +X east, +Y north, +Z up; Godot: +X east, -Z north, +Y up):
    centre      ruined paved plaza (spawn, training dummies, broken pillars, bones)
    north-west  plateau with the old man's lab (round cave room, rug, workbench, desk,
                bookshelf, furnace, operating table), reached by a ramp from the plaza
    east        two-tier mesa, ramps on the south / south-west, chest on the top tier
    north       ravine (crack tiles) crossed by a rope bridge, ruins on the far side
    south-west  swamp basin with shallow water, islands, reeds, lily pads, a boardwalk
    south-east  rocky dunes with cacti and boulders
    borders     cliffs (low on the south side so the camera is never blocked)

Godot conventions used by Scripts/Test/map_3d_test.gd:
    The terrain carries zone weights in its vertex colours, used by
    godot-project/odomat/Assets/Map/3D/terrain_toon.gdshader.
    "NC_*" objects get no collision. Terrain, LabWall, Bridge and Boardwalk get trimesh
    collision, every other mesh a convex one. Empties: Spawn, Dummy_*, Light_*, ChestLid.
"""
import math
import os
import random

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
GODOT = os.path.join(REPO, "godot-project", "odomat")
SRC = os.path.join(GODOT, "Assets", "Map")
OUT_DIR = os.path.join(GODOT, "Assets", "Map", "3D")
TEX_DIR = os.path.join(OUT_DIR, "textures")
GLB = os.path.join(OUT_DIR, "desert_map.glb")
os.makedirs(TEX_DIR, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
random.seed(7)


# =========================================================================== textures (iso tile -> square)
def load_px(path):
    img = bpy.data.images.load(path)
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[::-1]  # top row first
    bpy.data.images.remove(img)
    return px


def save_px(px, name):
    h, w = px.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=True)
    img.pixels.foreach_set(px[::-1].ravel())
    path = os.path.join(TEX_DIR, name + ".png")
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return img


def unwarp(px, corners, size):
    """Sample the quad top/right/bottom/left (iso diamond) into a size[0] x size[1] square."""
    t, r, b, l = (np.array(c, dtype=np.float32) for c in corners)
    w, h = size
    u = (np.arange(w) + 0.5) / w
    v = (np.arange(h) + 0.5) / h
    U, V = np.meshgrid(u, v)
    # bilinear patch: (0,0)=top (1,0)=right (1,1)=bottom (0,1)=left
    P = (t * ((1 - U) * (1 - V))[..., None] + r * (U * (1 - V))[..., None]
         + b * (U * V)[..., None] + l * ((1 - U) * V)[..., None])
    xs = np.clip(P[..., 0].astype(int), 0, px.shape[1] - 1)
    ys = np.clip(P[..., 1].astype(int), 0, px.shape[0] - 1)
    out = px[ys, xs].copy()
    return out


def tile(px, row, col, n=48):
    x0, y0 = col * 96, row * 48
    corners = [(x0 + 48, y0 + 0.5), (x0 + 95.5, y0 + 23.5), (x0 + 48, y0 + 46.5), (x0 + 0.5, y0 + 23.5)]
    out = unwarp(px, corners, (n, n))
    out[..., 3] = 1.0
    return out


desert = load_px(os.path.join(SRC, "Desert", "spritesheet_desert.png"))
swamp = load_px(os.path.join(SRC, "Desert", "spritesheet_swamp.png"))
lab_sheet = load_px(os.path.join(SRC, "Lab_OldMan", "Labo_vieuxfoue.png"))

TEX = {
    "ground": save_px(tile(desert, 0, 0), "ground"),
    "pavement": save_px(tile(desert, 0, 1), "pavement"),
    "pavement_worn": save_px(tile(desert, 1, 2), "pavement_worn"),
    "wood": save_px(tile(swamp, 0, 0), "wood"),
    "water": save_px(tile(swamp, 1, 0), "water"),
}
# the lab rug, drawn in iso in the 2D sheet: corners measured on the image
TEX["rug"] = save_px(unwarp(lab_sheet, [(899, 305), (1182, 459), (991, 587), (711, 419)], (296, 210)), "rug")


# =========================================================================== materials
def srgb(c):
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


def make_mat(name, color=(0.5, 0.5, 0.5), rough=0.85, emit=0.0, tex=None, alpha=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes.get("Principled BSDF")
    lin = srgb(color)
    b.inputs["Base Color"].default_value = (*lin, 1.0)
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*lin, 1.0)
        b.inputs["Emission Strength"].default_value = emit
    if tex is not None:
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = TEX[tex]
        tn.interpolation = "Closest"
        nt.links.new(tn.outputs["Color"], b.inputs["Base Color"])
        if alpha:
            nt.links.new(tn.outputs["Alpha"], b.inputs["Alpha"])
            if hasattr(m, "blend_method"):
                m.blend_method = "CLIP"
    m.diffuse_color = (*lin, 1.0)
    return m


M = {
    # terrain: Godot replaces this with Shaders/terrain_toon.gdshader (vertex-colour blend)
    "Terrain": make_mat("Terrain", tex="ground"),
    "Water": make_mat("Water", tex="water", rough=0.1),
    "Wood": make_mat("Wood", tex="wood"),
    "Rug": make_mat("Rug", tex="rug", alpha=True),
    # props
    "Cactus": make_mat("Cactus", (0.34, 0.52, 0.27)),
    "CactusDark": make_mat("CactusDark", (0.21, 0.35, 0.18)),
    "Flower": make_mat("Flower", (0.93, 0.47, 0.62)),
    "Rock": make_mat("Rock", (0.43, 0.44, 0.46)),
    "RockDark": make_mat("RockDark", (0.29, 0.29, 0.32)),
    "Reed": make_mat("Reed", (0.47, 0.5, 0.27)),
    "ReedTip": make_mat("ReedTip", (0.86, 0.52, 0.5)),
    "Lily": make_mat("Lily", (0.26, 0.52, 0.27)),
    "Branch": make_mat("Branch", (0.42, 0.31, 0.2)),
    "Bone": make_mat("Bone", (0.86, 0.83, 0.73)),
    "Stone": make_mat("Stone", (0.36, 0.36, 0.4)),
    "StoneLight": make_mat("StoneLight", (0.48, 0.48, 0.52)),
    "Plank": make_mat("Plank", (0.47, 0.3, 0.15)),
    "PlankDark": make_mat("PlankDark", (0.3, 0.18, 0.08)),
    "Rope": make_mat("Rope", (0.66, 0.55, 0.35)),
    "LabWall": make_mat("LabWall", (0.42, 0.29, 0.05)),
    "LabSpot": make_mat("LabSpot", (0.56, 0.45, 0.3)),
    "LabSpot2": make_mat("LabSpot2", (0.66, 0.5, 0.24)),
    "Void": make_mat("Void", (0.02, 0.01, 0.02)),
    "BenchWood": make_mat("BenchWood", (0.62, 0.45, 0.19)),
    "BenchDark": make_mat("BenchDark", (0.36, 0.25, 0.1)),
    "ShelfWood": make_mat("ShelfWood", (0.42, 0.16, 0.08)),
    "Metal": make_mat("Metal", (0.5, 0.51, 0.56), rough=0.4),
    "MetalDark": make_mat("MetalDark", (0.2, 0.2, 0.24), rough=0.4),
    "Tile": make_mat("Tile", (0.82, 0.82, 0.85)),
    "CartRed": make_mat("CartRed", (0.62, 0.12, 0.1)),
    "Screen": make_mat("Screen", (0.15, 0.75, 0.25), emit=2.0),
    "Lamp": make_mat("Lamp", (1.0, 0.85, 0.3), emit=3.0),
    "Fire": make_mat("Fire", (1.0, 0.48, 0.1), emit=6.0),
    "Furnace": make_mat("Furnace", (0.47, 0.49, 0.52)),
    "FurnaceDark": make_mat("FurnaceDark", (0.3, 0.31, 0.34)),
    "Paper": make_mat("Paper", (0.9, 0.86, 0.72)),
    "BookRed": make_mat("BookRed", (0.65, 0.15, 0.12)),
    "BookBlue": make_mat("BookBlue", (0.2, 0.35, 0.65)),
    "BookGreen": make_mat("BookGreen", (0.2, 0.55, 0.3)),
    "Potion": make_mat("Potion", (0.25, 0.8, 0.9), emit=1.5),
    "PotionPink": make_mat("PotionPink", (0.95, 0.3, 0.7), emit=1.5),
    "ChestBlue": make_mat("ChestBlue", (0.56, 0.66, 0.95)),
    "ChestDark": make_mat("ChestDark", (0.16, 0.22, 0.48)),
    "ChestTrim": make_mat("ChestTrim", (0.52, 0.13, 0.1)),
}


# =========================================================================== mesh builder
class MB:
    """Accumulates primitives (each with its own material) into one mesh."""

    def __init__(self):
        self.bm = bmesh.new()
        self.mats = []

    def _add(self, fn, mat, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
        tmp = bmesh.new()
        fn(tmp)
        if isinstance(scale, (int, float)):
            scale = (scale, scale, scale)
        bmesh.ops.transform(tmp, matrix=Matrix.LocRotScale(Vector(loc), Euler(rot), Vector(scale)), verts=tmp.verts)
        if mat not in self.mats:
            self.mats.append(mat)
        idx = self.mats.index(mat)
        for f in tmp.faces:
            f.material_index = idx
        me = bpy.data.meshes.new("_tmp")
        tmp.to_mesh(me)
        tmp.free()
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)

    def box(self, mat, size, loc=(0, 0, 0), rot=(0, 0, 0)):
        self._add(lambda b: bmesh.ops.create_cube(b, size=1.0), mat, loc, rot, size)

    def cyl(self, mat, r1, r2, h, loc=(0, 0, 0), rot=(0, 0, 0), segs=10, scale=(1, 1, 1)):
        def fn(b):
            bmesh.ops.create_cone(b, cap_ends=True, segments=segs, radius1=r1, radius2=r2, depth=h)
        self._add(fn, mat, loc, rot, scale)

    def tube(self, mat, p1, p2, r1, r2=None, segs=8):
        p1, p2 = Vector(p1), Vector(p2)
        d = p2 - p1
        q = d.to_track_quat("Z", "Y")
        self.cyl(mat, r1, r2 if r2 is not None else r1, d.length, loc=(p1 + p2) / 2, rot=q.to_euler(), segs=segs)

    def sphere(self, mat, r, loc=(0, 0, 0), scale=(1, 1, 1), segs=10, rings=6, rot=(0, 0, 0)):
        def fn(b):
            bmesh.ops.create_uvsphere(b, u_segments=segs, v_segments=rings, radius=r)
        self._add(fn, mat, loc, rot, scale)

    def rock(self, mat, r, loc=(0, 0, 0), scale=(1, 1, 1), seed=0.0, rot=(0, 0, 0)):
        def fn(b):
            bmesh.ops.create_icosphere(b, subdivisions=1, radius=r)
            for v in b.verts:
                v.co *= 1.0 + 0.28 * noise.noise(v.co * 2.3 + Vector((seed, seed * 1.7, 3.1)))
        self._add(fn, mat, loc, rot, scale)

    def build(self, name, smooth=False):
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        for p in me.polygons:
            p.use_smooth = smooth
        return me


def place(name, mesh, loc, rot_z=0.0, scale=1.0):
    o = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = (0, 0, rot_z)
    o.scale = (scale, scale, scale) if isinstance(scale, (int, float)) else scale
    return o


def marker(name, loc):
    e = bpy.data.objects.new(name, None)
    e.empty_display_size = 0.5
    scene.collection.objects.link(e)
    e.location = loc
    return e


# =========================================================================== height field
HALF = 50.0
RES = 140
BORDER = 38.0


def sstep(e0, e1, x):
    t = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def n2(x, y, f, s):
    return noise.noise(Vector((x * f, y * f, s)))


def dist(p, q):
    return math.hypot(p[0] - q[0], p[1] - q[1])


def seg_dist(p, a, b):
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    L2 = dx * dx + dy * dy
    t = max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - ay) * dy) / L2))
    return math.hypot(p[0] - ax - t * dx, p[1] - ay - t * dy), t


def poly_dist(p, pts):
    best, best_s, acc = 1e9, 0.0, 0.0
    lengths = [dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1)]
    total = sum(lengths)
    for i in range(len(pts) - 1):
        d, t = seg_dist(p, pts[i], pts[i + 1])
        if d < best:
            best, best_s = d, (acc + t * lengths[i]) / total
        acc += lengths[i]
    return best, best_s


PLAZA, PLAZA_HALF, PLAZA_Z = (0.0, -2.0), 9.0, 0.25
LAB_PLAT, PLAT_R, LAB_Z = (-22.0, 20.0), 14.0, 1.6
LAB, LAB_R, WALL_R = (-22.0, 23.0), 7.0, 7.9
MESA, MESA_R, MESA_Z = (24.0, 12.0), 12.0, 2.0
TOP, TOP_R, TOP_Z = (27.5, 16.5), 6.0, 4.0
SWAMP, SWAMP_R, SWAMP_FLOOR, WATER_Z = (-22.0, -20.0), 15.0, -1.1, -0.75
ISLANDS = [((-19.0, -17.0), 3.6), ((-27.5, -25.0), 3.2), ((-14.5, -27.0), 2.4)]
RAVINE = [(2.0, 46.0), (4.0, 31.0), (0.0, 22.0), (4.0, 13.0)]
RAV_W, RAV_D = 2.6, 2.2
DUNES = (24.0, -22.0)
RAMPS = [  # (start, z0, end, z1, half width)
    ((-9.0, 6.0), PLAZA_Z, (-13.4, 11.0), LAB_Z, 2.0),
    ((20.0, -4.5), 0.05, (20.0, 1.5), MESA_Z, 1.8),
    ((20.5, 8.0), MESA_Z, (24.0, 12.5), TOP_Z, 1.6),
]
PATHS = [
    [(-8.0, -10.0), (-10.5, -12.0), (-12.8, -13.2)],          # plaza -> boardwalk
    [(9.0, -4.0), (15.0, -5.0), (20.0, -5.5)],                # plaza -> mesa ramp
    [(-3.0, 7.0), (-4.0, 16.0), (-3.5, 24.5)],                # plaza -> bridge (west end)
    [(7.5, 28.5), (13.0, 30.5), (18.0, 31.0)],                # bridge (east end) -> ruins
]
BOARDWALK = [(-12.8, -13.2), (-19.0, -17.0), (-27.5, -25.0), (-33.5, -30.5)]
RUINS = (20.0, 31.5)


def H(x, y):
    h = 0.22 * n2(x, y, 0.07, 1.3) + 0.1 * n2(x, y, 0.23, 4.1)
    # rolling rocky dunes (south-east)
    wd = 1.0 - sstep(9.0, 17.0, dist((x, y), DUNES))
    h += wd * (0.7 + 0.9 * n2(x, y, 0.11, 7.7))
    # ruins plaza
    cd = max(abs(x - PLAZA[0]), abs(y - PLAZA[1]))
    h = lerp(h, PLAZA_Z, 1.0 - sstep(PLAZA_HALF - 0.6, PLAZA_HALF + 1.4, cd))
    # lab plateau + flat lab floor
    d = dist((x, y), LAB_PLAT) + 0.9 * n2(x, y, 0.18, 9.0)
    h = lerp(h, LAB_Z + 0.08 * n2(x, y, 0.3, 2.0), 1.0 - sstep(PLAT_R - 0.6, PLAT_R + 0.6, d))
    h = lerp(h, LAB_Z, 1.0 - sstep(WALL_R + 0.2, WALL_R + 1.2, dist((x, y), LAB)))
    # mesa, two tiers
    d = dist((x, y), MESA) + 1.2 * n2(x, y, 0.15, 5.0)
    h = lerp(h, MESA_Z + 0.12 * n2(x, y, 0.3, 6.0), 1.0 - sstep(MESA_R - 0.5, MESA_R + 0.5, d))
    d = dist((x, y), TOP) + 0.7 * n2(x, y, 0.2, 8.0)
    h = lerp(h, TOP_Z, 1.0 - sstep(TOP_R - 0.45, TOP_R + 0.45, d))
    # swamp basin with islands
    d = dist((x, y), SWAMP) + 2.0 * n2(x, y, 0.12, 3.0)
    w = 1.0 - sstep(SWAMP_R - 5.0, SWAMP_R, d)
    if w > 0.0:
        h = lerp(h, SWAMP_FLOOR + 0.18 * n2(x, y, 0.3, 5.0), w)
        for c, r in ISLANDS:
            h = max(h, lerp(SWAMP_FLOOR, -0.4, 1.0 - sstep(r * 0.35, r, dist((x, y), c))))
    # ravine (shallow at its south end so you can walk in and out)
    d, s = poly_dist((x, y), RAVINE)
    depth = RAV_D * sstep(0.0, 0.25, 1.0 - s)
    h -= depth * (1.0 - sstep(RAV_W - 0.7, RAV_W + 0.7, d + 0.35 * n2(x, y, 0.4, 2.2)))
    # ramps
    for a, z0, b, z1, hw in RAMPS:
        dd, t = seg_dist((x, y), a, b)
        L = dist(a, b)
        # extend past the top a little so it merges into the plateau
        along = ((x - a[0]) * (b[0] - a[0]) + (y - a[1]) * (b[1] - a[1])) / L
        if -0.5 < along < L + 1.5:
            rz = lerp(z0, z1, max(0.0, min(1.0, along / L)))
            wl = 1.0 - sstep(hw, hw + 0.7, dd)
            if rz > h:
                h = lerp(h, rz, wl)
    # border cliffs (low on the south side: the camera looks from the south)
    rn = sstep(BORDER - 0.5, BORDER + 2.0, y)
    re = sstep(BORDER - 0.5, BORDER + 2.0, x)
    rw = sstep(BORDER - 0.5, BORDER + 2.0, -x)
    rs = sstep(BORDER - 0.5, BORDER + 2.0, -y)
    h += max(max(rn, re, rw) * (6.0 + 1.5 * n2(x, y, 0.1, 11.0)), rs * 1.2)
    return h


def path_weight(x, y):
    w = 0.0
    for pts in PATHS:
        d, _ = poly_dist((x, y), pts)
        w = max(w, 1.0 - sstep(0.7, 1.25, d + 0.25 * n2(x, y, 0.5, 13.0)))
    return w


def terrain_weights(x, y, h):
    """Per-vertex blend weights for the Godot terrain shader (vertex colour RGBA).
    R = pavement, G = swamp mud, B = ravine floor, A = lab floor. Cliffs come from the slope."""
    cd = max(abs(x - PLAZA[0]), abs(y - PLAZA[1]))
    pav = max(1.0 - sstep(PLAZA_HALF - 1.0, PLAZA_HALF - 0.2, cd),
              1.0 - sstep(3.8, 5.0, dist((x, y), RUINS) + 0.8 * n2(x, y, 0.4, 3.3)),
              path_weight(x, y))
    mud = sstep(-0.45, -0.7, h) if dist((x, y), SWAMP) < SWAMP_R + 3.0 else 0.0
    d, s = poly_dist((x, y), RAVINE)
    crack = (1.0 - sstep(RAV_W - 0.3, RAV_W + 0.5, d)) * (1.0 - sstep(0.88, 0.97, s))
    lab = (1.0 - sstep(LAB_R + 0.05, LAB_R + 0.45, dist((x, y), LAB))) if h > LAB_Z - 0.3 else 0.0
    return (pav, mud, crack, lab)


# =========================================================================== terrain mesh
def build_terrain():
    bm = bmesh.new()
    col = bm.verts.layers.float_color.new("Weights")
    step = 2 * HALF / RES
    grid = []
    for j in range(RES + 1):
        row = []
        for i in range(RES + 1):
            x, y = -HALF + i * step, -HALF + j * step
            h = H(x, y)
            v = bm.verts.new((x, y, h))
            v[col] = terrain_weights(x, y, h)
            row.append(v)
        grid.append(row)
    uv = bm.loops.layers.uv.new()
    for j in range(RES):
        for i in range(RES):
            f = bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
            for loop in f.loops:
                loop[uv].uv = (loop.vert.co.x / 2.0, loop.vert.co.y / 2.0)
    me = bpy.data.meshes.new("Terrain")
    bm.to_mesh(me)
    bm.free()
    me.color_attributes.active_color = me.color_attributes["Weights"]
    me.color_attributes.render_color_index = 0
    me.materials.append(M["Terrain"])
    for p in me.polygons:
        p.use_smooth = True
    o = bpy.data.objects.new("Terrain", me)
    scene.collection.objects.link(o)
    return o


build_terrain()


def water():
    bm = bmesh.new()
    segs = 48
    verts = []
    for k in range(segs):
        a = 2 * math.pi * k / segs
        r = SWAMP_R + 3.0
        verts.append(bm.verts.new((SWAMP[0] + math.cos(a) * r, SWAMP[1] + math.sin(a) * r, WATER_Z)))
    f = bm.faces.new(verts)
    uv = bm.loops.layers.uv.new()
    for loop in f.loops:
        loop[uv].uv = (loop.vert.co.x / 2.0, loop.vert.co.y / 2.0)
    me = bpy.data.meshes.new("Water")
    bm.to_mesh(me)
    bm.free()
    me.materials.append(M["Water"])
    o = bpy.data.objects.new("NC_Water", me)
    scene.collection.objects.link(o)


water()


# =========================================================================== prop meshes (shared, instanced)
def mesh_cactus():
    b = MB()
    b.cyl(M["Cactus"], 0.26, 0.22, 2.0, loc=(0, 0, 1.0), segs=10)
    b.sphere(M["Cactus"], 0.22, loc=(0, 0, 2.0), segs=10, rings=5)
    for sx, hgt, up in ((1, 0.9, 0.7), (-1, 1.25, 0.55)):
        b.tube(M["Cactus"], (0, 0, hgt), (sx * 0.55, 0, hgt), 0.13, segs=8)
        b.tube(M["Cactus"], (sx * 0.55, 0, hgt - 0.05), (sx * 0.55, 0, hgt + up), 0.13, segs=8)
        b.sphere(M["Cactus"], 0.13, loc=(sx * 0.55, 0, hgt + up), segs=8, rings=4)
    for k in range(5):  # darker ribs
        a = 2 * math.pi * k / 5
        b.box(M["CactusDark"], (0.04, 0.04, 1.7), loc=(math.cos(a) * 0.24, math.sin(a) * 0.24, 1.0), rot=(0, 0, a))
    b.sphere(M["Flower"], 0.09, loc=(0, 0, 2.2), segs=6, rings=4)
    return b.build("Cactus", smooth=True)


def mesh_barrel():
    b = MB()
    b.sphere(M["CactusDark"], 0.45, loc=(0, 0, 0.32), scale=(1, 1, 0.8), segs=12, rings=7)
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.4
        b.sphere(M["Flower"], 0.07, loc=(math.cos(a) * 0.18, math.sin(a) * 0.18, 0.66), segs=6, rings=4)
    return b.build("BarrelCactus", smooth=True)


def mesh_boulder(seed):
    b = MB()
    b.rock(M["Rock"], 0.8, loc=(0, 0, 0.35), scale=(1.2, 1.0, 0.75), seed=seed)
    b.rock(M["RockDark"], 0.45, loc=(0.75, 0.3, 0.15), scale=(1, 1, 0.7), seed=seed + 4)
    return b.build(f"Boulder{int(seed)}")


def mesh_pebbles():
    b = MB()
    for k in range(4):
        a = k * 1.9
        b.rock(M["Rock" if k % 2 else "RockDark"], 0.16 + 0.05 * k, loc=(math.cos(a) * 0.4, math.sin(a) * 0.4, 0.05), scale=(1, 1, 0.6), seed=k)
    return b.build("Pebbles")


def mesh_reeds():
    b = MB()
    for k in range(9):
        a = k * 2.4
        r = 0.08 + 0.05 * (k % 3)
        hgt = 0.9 + 0.35 * ((k * 7) % 4) / 3
        base = Vector((math.cos(a) * r, math.sin(a) * r, -0.1))
        top = base + Vector((math.cos(a) * 0.15, math.sin(a) * 0.15, hgt))
        b.tube(M["Reed"], base, top, 0.025, 0.012, segs=5)
        b.cyl(M["ReedTip"], 0.045, 0.03, 0.2, loc=top, rot=(0, 0, 0), segs=6)
    return b.build("Reeds")


def mesh_lily(flower):
    bm_ = MB()
    def fn(b):
        bmesh.ops.create_circle(b, cap_ends=True, segments=12, radius=0.38)
        # notch
        b.verts.ensure_lookup_table()
        for v in b.verts[:2]:
            v.co *= 0.4
    bm_._add(fn, M["Lily"])
    if flower:
        for k in range(6):
            a = 2 * math.pi * k / 6
            bm_.box(M["Flower"], (0.16, 0.06, 0.04), loc=(math.cos(a) * 0.07, math.sin(a) * 0.07, 0.04), rot=(0, 0.5, a))
    return bm_.build("LilyFlower" if flower else "Lily")


def mesh_branch():
    b = MB()
    b.tube(M["Branch"], (-1.1, 0, 0.1), (1.1, 0.1, 0.12), 0.12, 0.08, segs=7)
    b.tube(M["Branch"], (0.2, 0.05, 0.12), (0.7, 0.55, 0.35), 0.05, 0.02, segs=5)
    b.tube(M["Branch"], (-0.5, 0, 0.12), (-0.8, -0.5, 0.3), 0.05, 0.02, segs=5)
    for k in range(3):
        b.tube(M["Reed"], (0.6 + k * 0.12, -0.2, 0), (0.7 + k * 0.15, -0.3, 0.55), 0.02, 0.01, segs=4)
    return b.build("Branch")


def mesh_bones():
    b = MB()
    b.tube(M["Bone"], (-0.9, 0, 0.08), (0.9, 0, 0.08), 0.05, segs=6)  # spine
    for k in range(6):  # ribs
        x = -0.5 + k * 0.2
        for s in (1, -1):
            b.tube(M["Bone"], (x, 0, 0.1), (x + 0.05, s * 0.35, 0.3), 0.03, segs=5)
            b.tube(M["Bone"], (x + 0.05, s * 0.35, 0.3), (x + 0.08, s * 0.45, 0.04), 0.03, segs=5)
    b.sphere(M["Bone"], 0.22, loc=(1.1, 0.05, 0.18), scale=(1.25, 0.9, 0.8), segs=8, rings=5)
    b.sphere(M["Void"], 0.05, loc=(1.32, 0.12, 0.24), segs=6, rings=4)
    b.sphere(M["Void"], 0.05, loc=(1.32, -0.04, 0.24), segs=6, rings=4)
    return b.build("Bones", smooth=True)


def mesh_pillar(height, broken):
    b = MB()
    b.box(M["StoneLight"], (1.1, 1.1, 0.25), loc=(0, 0, 0.12))
    b.cyl(M["Stone"], 0.38, 0.34, height, loc=(0, 0, 0.25 + height / 2), segs=10)
    if broken:
        b.rock(M["Stone"], 0.36, loc=(0.05, 0, 0.25 + height), scale=(1, 1, 0.45), seed=height)
    else:
        b.box(M["StoneLight"], (0.95, 0.95, 0.22), loc=(0, 0, 0.36 + height))
    return b.build(f"Pillar{int(height * 10)}{'b' if broken else ''}")


def mesh_fallen_column():
    b = MB()
    for k in range(3):
        b.cyl(M["Stone"], 0.36, 0.36, 1.0, loc=(k * 1.05 - 1.05, 0.06 * k, 0.36), rot=(0, math.pi / 2, 0.08 * k), segs=10)
    return b.build("FallenColumn")


def mesh_chest_base():
    b = MB()
    b.box(M["ChestBlue"], (1.0, 0.66, 0.5), loc=(0, 0, 0.25))
    b.box(M["ChestDark"], (1.03, 0.69, 0.06), loc=(0, 0, 0.47))
    for sx in (-0.42, 0.42):
        b.box(M["ChestTrim"], (0.08, 0.7, 0.52), loc=(sx, 0, 0.26))
    b.box(M["ChestDark"], (0.14, 0.04, 0.16), loc=(0, -0.35, 0.36))
    return b.build("ChestBase")


def mesh_chest_lid():
    # origin = hinge (back top edge); lid extends towards -Y (front)
    b = MB()
    b.cyl(M["ChestBlue"], 0.33, 0.33, 1.0, loc=(0, -0.33, 0.0), rot=(0, math.pi / 2, 0), segs=12, scale=(1, 1, 1))
    b.box(M["ChestTrim"], (0.08, 0.7, 0.36), loc=(-0.42, -0.33, 0.12))
    b.box(M["ChestTrim"], (0.08, 0.7, 0.36), loc=(0.42, -0.33, 0.12))
    b.box(M["ChestDark"], (0.12, 0.05, 0.12), loc=(0, -0.67, -0.02))
    me = b.build("ChestLid")
    # keep only the upper half of the cylinder (lid shape)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, -0.04), plane_no=(0, 0, 1), clear_inner=True)
    bm.to_mesh(me)
    bm.free()
    return me


MESH = {
    "cactus": mesh_cactus(),
    "barrel": mesh_barrel(),
    "boulders": [mesh_boulder(s) for s in (1, 2, 3)],
    "pebbles": mesh_pebbles(),
    "reeds": mesh_reeds(),
    "lily": mesh_lily(False),
    "lily_f": mesh_lily(True),
    "branch": mesh_branch(),
    "bones": mesh_bones(),
}


# =========================================================================== scatter
def region_ok(x, y, kind):
    """Where a prop of this kind may go."""
    if max(abs(x), abs(y)) > BORDER - 1.5:
        return False
    if dist((x, y), LAB_PLAT) < PLAT_R + 1.5 and kind != "boulder":
        return False
    if dist((x, y), LAB_PLAT) < PLAT_R + 1.0 and dist((x, y), LAB) < WALL_R + 1.5:
        return False
    if max(abs(x - PLAZA[0]), abs(y - PLAZA[1])) < PLAZA_HALF + 1.0:
        return False
    for a, _, b, _, hw in RAMPS:
        if seg_dist((x, y), a, b)[0] < hw + 1.8:
            return False
    for pts in PATHS + [BOARDWALK]:
        if poly_dist((x, y), pts)[0] < 2.0:
            return False
    if poly_dist((x, y), RAVINE)[0] < RAV_W + 1.5:
        return False
    if dist((x, y), RUINS) < 5.0:
        return False
    h = H(x, y)
    sw = dist((x, y), SWAMP)
    if kind in ("cactus", "barrel", "bones"):
        return sw > SWAMP_R + 1.5 and h > -0.2
    if kind == "reeds":
        return -1.0 < h < -0.35 and sw < SWAMP_R + 1
    if kind == "lily":
        return h < -0.85 and sw < SWAMP_R
    return True


def slope_ok(x, y, tol=0.45):
    return abs(H(x + 0.6, y) - H(x - 0.6, y)) < tol and abs(H(x, y + 0.6) - H(x, y - 0.6)) < tol


def scatter(kind, count, maker, area=None, tries=3000, zoff=0.0, scale=(0.8, 1.25)):
    placed = 0
    pts = []
    for _ in range(tries):
        if placed >= count:
            break
        if area:
            c, r = area
            a = random.uniform(0, 2 * math.pi)
            rr = r * math.sqrt(random.random())
            x, y = c[0] + math.cos(a) * rr, c[1] + math.sin(a) * rr
        else:
            x, y = random.uniform(-BORDER, BORDER), random.uniform(-BORDER, BORDER)
        if not region_ok(x, y, kind) or not slope_ok(x, y):
            continue
        if any(dist((x, y), p) < 2.2 for p in pts):
            continue
        z = (WATER_Z + 0.01) if kind == "lily" else H(x, y) + zoff
        mesh = maker()
        place(f"{'NC_' if kind in ('reeds', 'lily', 'pebbles', 'bones', 'branch') else ''}{kind.capitalize()}_{placed}",
              mesh, (x, y, z), random.uniform(0, 2 * math.pi), random.uniform(*scale))
        pts.append((x, y))
        placed += 1


scatter("cactus", 22, lambda: MESH["cactus"])
scatter("cactus", 6, lambda: MESH["cactus"], area=(DUNES, 12))
scatter("barrel", 16, lambda: MESH["barrel"])
scatter("boulder", 26, lambda: random.choice(MESH["boulders"]), zoff=-0.1, scale=(0.7, 1.6))
scatter("boulder", 8, lambda: random.choice(MESH["boulders"]), area=(DUNES, 13), zoff=-0.1, scale=(1.0, 2.0))
scatter("pebbles", 30, lambda: MESH["pebbles"])
scatter("bones", 5, lambda: MESH["bones"])
scatter("reeds", 36, lambda: MESH["reeds"], area=(SWAMP, SWAMP_R + 1))
scatter("lily", 28, lambda: random.choice([MESH["lily"], MESH["lily"], MESH["lily_f"]]), area=(SWAMP, SWAMP_R))
scatter("branch", 4, lambda: MESH["branch"], area=(SWAMP, SWAMP_R + 2))
scatter("boulder", 6, lambda: random.choice(MESH["boulders"]), area=(SWAMP, SWAMP_R), zoff=-0.2)
# a few boulders on top of the mesa, around the chest
for k, (dx, dy) in enumerate(((-3.0, 2.0), (2.5, -3.2), (-6.5, -4.0), (5.0, -7.5))):
    x, y = MESA[0] + dx, MESA[1] + dy
    place(f"Boulder_mesa_{k}", MESH["boulders"][k % 3], (x, y, H(x, y) - 0.1), k * 1.3, 1.2)


# =========================================================================== plaza ruins
for k in range(10):
    a = 2 * math.pi * k / 10 + 0.2
    x, y = PLAZA[0] + math.cos(a) * 7.0, PLAZA[1] + math.sin(a) * 7.0
    if 3.6 < a < 4.4:  # gap facing the spawn side... keep the south-west open too
        continue
    hgt = (2.6, 1.2, 2.2, 0.7, 2.6, 1.6, 2.4, 0.9, 1.9, 2.6)[k]
    broken = hgt < 2.5
    place(f"Pillar_{k}", mesh_pillar(hgt, broken), (x, y, PLAZA_Z), a)
place("FallenColumn_0", mesh_fallen_column(), (PLAZA[0] + 4.2, PLAZA[1] - 4.8, PLAZA_Z), 0.6)
place("NC_Bones_plaza", MESH["bones"], (PLAZA[0] - 3.5, PLAZA[1] + 3.0, PLAZA_Z), 2.4)

# ruins beyond the ravine
for k in range(6):
    a = 2 * math.pi * k / 6
    x, y = RUINS[0] + math.cos(a) * 3.6, RUINS[1] + math.sin(a) * 3.6
    hgt = (2.4, 1.0, 1.8, 0.6, 2.6, 1.3)[k]
    place(f"Pillar_ruins_{k}", mesh_pillar(hgt, hgt < 2.5), (x, y, H(x, y) - 0.05), a)
place("FallenColumn_ruins", mesh_fallen_column(), (RUINS[0] - 0.5, RUINS[1] - 0.4, H(*RUINS)), 2.0)


# =========================================================================== bridge over the ravine
def build_bridge():
    a, b = Vector((*RAVINE[1], 0)), Vector((*RAVINE[2], 0))
    mid = (a + b) / 2
    d = (b - a).normalized()
    n = Vector((d.y, -d.x, 0))
    L = 10.0
    p1, p2 = mid - n * L / 2, mid + n * L / 2
    z = max(H(p1.x, p1.y), H(p2.x, p2.y)) + 0.1
    ang = math.atan2(n.y, n.x)
    bb = MB()
    planks = 22
    for k in range(planks):
        t = (k + 0.5) / planks
        p = p1.lerp(p2, t)
        sag = -0.25 * math.sin(math.pi * t)
        bb.box(M["Plank"] if k % 3 else M["PlankDark"], (L / planks * 0.88, 1.7, 0.1), loc=(p.x, p.y, z + sag), rot=(0, 0, ang))
    for t in (0.0, 1.0):
        p = p1.lerp(p2, t)
        for s in (-1, 1):
            q = p + d * 0.95 * s
            bb.cyl(M["PlankDark"], 0.09, 0.08, 1.4, loc=(q.x, q.y, z + 0.4), segs=6)
    for s in (-1, 1):  # sagging ropes
        prev = None
        for k in range(11):
            t = k / 10
            p = p1.lerp(p2, t) + d * 0.95 * s
            cur = Vector((p.x, p.y, z + 1.0 - 0.3 * math.sin(math.pi * t)))
            if prev is not None:
                bb.tube(M["Rope"], prev, cur, 0.03, segs=4)
            prev = cur
    o = bpy.data.objects.new("Bridge", bb.build("Bridge"))
    scene.collection.objects.link(o)
    return p1, p2


BRIDGE_ENDS = build_bridge()


def build_boardwalk():
    bb = MB()
    count = 0
    for i in range(len(BOARDWALK) - 1):
        a, b = Vector((*BOARDWALK[i], 0)), Vector((*BOARDWALK[i + 1], 0))
        d = (b - a)
        L = d.length
        d.normalize()
        ang = math.atan2(d.y, d.x)
        nplanks = int(L / 0.42)
        for k in range(nplanks):
            p = a + d * (k + 0.5) * L / nplanks
            g = H(p.x, p.y)
            if g > -0.25:
                continue  # on dry land: no planks needed
            z = max(g + 0.06, WATER_Z + 0.2)
            bb.box(M["Wood"] if k % 4 else M["PlankDark"], (0.36, 1.6, 0.08), loc=(p.x, p.y, z), rot=(0, 0, ang))
            if k % 5 == 0 and g < WATER_Z:
                side = Vector((-d.y, d.x, 0))
                for s in (-0.85, 0.85):
                    q = p + side * s
                    bb.cyl(M["PlankDark"], 0.07, 0.07, z - g + 0.35, loc=(q.x, q.y, (z + g) / 2 + 0.17), segs=6)
            count += 1
    o = bpy.data.objects.new("Boardwalk", bb.build("Boardwalk"))
    scene.collection.objects.link(o)


build_boardwalk()


# =========================================================================== the old man's lab
def build_lab():
    cx, cy, z = LAB[0], LAB[1], LAB_Z
    wall = MB()
    segs = 56
    gap_c, gap_w = math.radians(-45), math.radians(17)  # entrance towards the ramp
    door_a = math.radians(150)
    for k in range(segs):
        a = 2 * math.pi * (k + 0.5) / segs
        da = (a - gap_c + math.pi) % (2 * math.pi) - math.pi
        if abs(da) < gap_w:
            continue
        back = math.sin(a) > -0.05
        hgt = 3.2 + 0.3 * n2(math.cos(a) * 5, math.sin(a) * 5, 0.8, 4.0) if back else 0.75
        r = (LAB_R + WALL_R) / 2
        arc = 2 * math.pi * r / segs * 1.12
        wall.box(M["LabWall"], (WALL_R - LAB_R, arc, hgt), loc=(cx + math.cos(a) * r, cy + math.sin(a) * r, z + hgt / 2 - 0.1), rot=(0, 0, a))
        if back and abs(a - door_a) > 0.3:  # light rock spots embedded in the inner face, like the 2D art
            for j in range(2):
                sh = 0.6 + j * 1.3 + 0.3 * math.sin(k * 3.1 + j)
                sa = a + 0.05 * math.sin(k + j)
                sr = LAB_R + 0.02
                wall.sphere(M["LabSpot" if (k + j) % 3 else "LabSpot2"], 0.28 + 0.12 * ((k * 5 + j) % 3) / 2,
                            loc=(cx + math.cos(sa) * sr, cy + math.sin(sa) * sr, z + sh),
                            scale=(0.35, 1.0, 0.8 + 0.3 * (j % 2)), rot=(0, 0, sa), segs=8, rings=5)
    # dark doorway (back-left, as in the drawing)
    dr = LAB_R - 0.02
    wall.box(M["Void"], (0.1, 1.4, 2.1), loc=(cx + math.cos(door_a) * dr, cy + math.sin(door_a) * dr, z + 1.05), rot=(0, 0, door_a))
    wall.box(M["LabSpot"], (0.3, 1.8, 0.3), loc=(cx + math.cos(door_a) * (dr - 0.05), cy + math.sin(door_a) * (dr - 0.05), z + 2.2), rot=(0, 0, door_a))
    o = bpy.data.objects.new("LabWall", wall.build("LabWall"))
    scene.collection.objects.link(o)

    def at(angle_deg, r):
        a = math.radians(angle_deg)
        return cx + math.cos(a) * r, cy + math.sin(a) * r, a

    # rug (centre)
    rb = MB()
    def rug(b):
        bmesh.ops.create_grid(b, x_segments=1, y_segments=1, size=0.5)
    rb._add(rug, M["Rug"], scale=(4.2, 3.0, 1))
    me = rb.build("Rug")
    uvl = me.uv_layers.new()
    for li, loop in enumerate(me.loops):
        co = me.vertices[loop.vertex_index].co
        uvl.data[li].uv = (co.x / 4.2 + 0.5, 0.5 - co.y / 3.0)
    place("NC_Rug", me, (cx + 0.3, cy - 0.8, z + 0.02), math.radians(-12))

    # workbench against the back wall (north)
    x, y, a = at(90, 5.7)
    b = MB()
    b.box(M["BenchWood"], (3.4, 1.0, 0.12), loc=(0, 0, 0.9))
    b.box(M["BenchDark"], (3.4, 0.12, 1.5), loc=(0, 0.48, 1.65))
    for sx in (-1.55, 1.55):
        for sy in (-0.4, 0.4):
            b.box(M["BenchDark"], (0.1, 0.1, 0.9), loc=(sx, sy, 0.45))
    for k in range(6):  # tools on the board
        b.box(M["Metal"], (0.06, 0.04, 0.45), loc=(-1.4 + k * 0.18, 0.4, 1.8), rot=(0, 0.2 * (k % 2), 0))
    b.box(M["MetalDark"], (0.6, 0.3, 0.3), loc=(0.6, 0.38, 1.85))
    b.box(M["MetalDark"], (0.6, 0.3, 0.3), loc=(1.3, 0.38, 1.85))
    b.cyl(M["Metal"], 0.15, 0.15, 0.05, loc=(0.2, 0.42, 2.1), rot=(math.pi / 2, 0, 0), segs=10)
    b.box(M["Paper"], (0.4, 0.3, 0.01), loc=(-1.1, -0.1, 0.97))
    b.tube(M["Metal"], (-0.4, -0.1, 1.0), (0.4, 0.1, 1.0), 0.05, segs=6)  # a robot arm on the bench
    b.sphere(M["Metal"], 0.12, loc=(0.45, 0.1, 1.02), segs=8, rings=5)
    b.box(M["CartRed"], (0.12, 0.08, 0.04), loc=(0.0, -0.2, 0.98))
    place("Workbench", b.build("Workbench"), (x, y, z), a - math.pi / 2)

    # small desk with potions and books
    x, y, a = at(52, 5.5)
    b = MB()
    b.box(M["BenchWood"], (1.4, 0.8, 0.08), loc=(0, 0, 0.8))
    for sx in (-0.62, 0.62):
        for sy in (-0.32, 0.32):
            b.box(M["BenchDark"], (0.07, 0.07, 0.8), loc=(sx, sy, 0.4))
    for k, mat in enumerate(("Potion", "PotionPink", "Potion")):
        b.cyl(M[mat], 0.06, 0.04, 0.22, loc=(-0.5 + k * 0.13, 0.1, 0.95), segs=8)
    b.box(M["BookRed"], (0.3, 0.22, 0.08), loc=(0.0, -0.1, 0.88))
    b.box(M["Paper"], (0.32, 0.24, 0.02), loc=(0.0, -0.1, 0.93))
    b.box(M["MetalDark"], (0.35, 0.3, 0.25), loc=(0.42, 0.12, 0.97))
    b.tube(M["MetalDark"], (-0.62, 0.3, 0.84), (-0.62, 0.3, 2.0), 0.015, segs=4)
    place("Desk", b.build("Desk"), (x, y, z), a - math.pi / 2)

    # bookshelf
    x, y, a = at(18, 5.6)
    b = MB()
    b.box(M["ShelfWood"], (1.5, 0.5, 0.06), loc=(0, 0, 1.6))
    b.box(M["ShelfWood"], (1.5, 0.08, 1.6), loc=(0, 0.22, 0.8))
    for sx in (-0.72, 0.72):
        b.box(M["ShelfWood"], (0.06, 0.5, 1.6), loc=(sx, 0, 0.8))
    for sh in (0.05, 0.55, 1.05):
        b.box(M["ShelfWood"], (1.45, 0.48, 0.05), loc=(0, 0, sh))
        for k in range(7):
            mat = ("BookRed", "BookBlue", "BookGreen", "Paper")[(k + int(sh * 10)) % 4]
            if (k + int(sh * 3)) % 5 == 4:
                continue
            b.box(M[mat], (0.12, 0.32, 0.36 + 0.06 * (k % 3)), loc=(-0.55 + k * 0.17, 0, sh + 0.2 + 0.03 * (k % 3)))
    b.cyl(M["Potion"], 0.08, 0.06, 0.25, loc=(0.45, -0.05, 1.18), segs=8)
    place("Bookshelf", b.build("Bookshelf"), (x, y, z), a - math.pi / 2)

    # stone furnace with a fire (back-left)
    x, y, a = at(128, 5.6)
    b = MB()
    b.cyl(M["Furnace"], 0.9, 0.55, 1.6, loc=(0, 0, 0.8), segs=10)
    b.cyl(M["FurnaceDark"], 0.42, 0.3, 1.8, loc=(0, 0.05, 2.4), segs=8)
    for k in range(14):  # cobbles
        ang = k * 2.3
        hh = 0.25 + (k * 0.37) % 2.8
        rr = 0.9 - 0.2 * min(hh, 1.6) if hh < 1.6 else 0.4
        b.rock(M["FurnaceDark" if k % 2 else "Furnace"], 0.18, loc=(math.cos(ang) * rr, math.sin(ang) * rr, hh), scale=(1, 1, 0.7), seed=k)
    b.box(M["Void"], (0.7, 0.4, 0.6), loc=(0, -0.72, 0.42))
    b.sphere(M["Fire"], 0.24, loc=(0, -0.72, 0.3), scale=(1.2, 0.8, 1.0), segs=8, rings=5)
    place("Furnace", b.build("Furnace"), (x, y, z), a - math.pi / 2)
    fx, fy, _ = at(128, 4.6)
    marker("Light_Furnace", (fx, fy, z + 0.8))

    # operating table with lamp and robotic arm (front-left)
    x, y, a = at(205, 3.9)
    b = MB()
    b.box(M["MetalDark"], (2.4, 1.0, 0.1), loc=(0, 0, 0.85))
    for k in range(4):
        for j in range(2):
            b.box(M["Tile"], (0.55, 0.45, 0.04), loc=(-0.85 + k * 0.57, -0.23 + j * 0.47, 0.92))
    for sx in (-1.05, 1.05):
        b.box(M["MetalDark"], (0.1, 0.8, 0.85), loc=(sx, 0, 0.42))
    b.box(M["CartRed"], (0.55, 0.5, 0.75), loc=(-1.6, 0, 0.42))
    b.box(M["Screen"], (0.3, 0.02, 0.2), loc=(-1.6, -0.26, 0.65))
    b.tube(M["MetalDark"], (1.0, 0.45, 0.9), (0.5, 0.4, 2.0), 0.04, segs=6)   # lamp arm
    b.tube(M["MetalDark"], (0.5, 0.4, 2.0), (0.1, 0.1, 1.8), 0.04, segs=6)
    b.cyl(M["Lamp"], 0.12, 0.25, 0.2, loc=(0.1, 0.1, 1.72), segs=10)
    b.tube(M["Metal"], (-0.9, 0.45, 0.9), (-0.6, 0.5, 1.9), 0.06, segs=6)    # robotic claw
    b.tube(M["Metal"], (-0.6, 0.5, 1.9), (-0.2, 0.2, 1.5), 0.05, segs=6)
    b.box(M["CartRed"], (0.15, 0.15, 0.15), loc=(-0.2, 0.2, 1.45))
    place("OperatingTable", b.build("OperatingTable"), (x, y, z), a + math.pi / 2)
    lx, ly, _ = at(205, 3.9)
    marker("Light_Lamp", (lx, ly, z + 1.5))
    marker("Light_Lab", (cx, cy, z + 3.5))


build_lab()


# =========================================================================== chest on top of the mesa + markers
CHEST = (TOP[0] + 0.5, TOP[1] + 0.8)
cz = H(*CHEST)
place("Chest", mesh_chest_base(), (CHEST[0], CHEST[1], cz), 0.0)
lid = place("ChestLid", mesh_chest_lid(), (CHEST[0], CHEST[1] + 0.33, cz + 0.5), 0.0)

marker("Spawn", (PLAZA[0], PLAZA[1] - 4.5, PLAZA_Z))
DUMMIES = [
    (PLAZA[0] + 3.0, PLAZA[1] + 1.5), (PLAZA[0] - 3.0, PLAZA[1] + 1.5), (PLAZA[0], PLAZA[1] + 4.0),
    (MESA[0] - 2.0, MESA[1] - 5.0), (TOP[0] - 2.0, TOP[1] - 1.0),
    (-19.0, -17.0), (DUNES[0] - 2.0, DUNES[1] + 3.0), (DUNES[0] + 4.0, DUNES[1] - 2.0),
    (RUINS[0], RUINS[1]), (3.5, 16.5),
]
for i, (x, y) in enumerate(DUMMIES):
    marker(f"Dummy_{i}", (x, y, H(x, y)))


# =========================================================================== export
bpy.ops.export_scene.gltf(
    filepath=GLB,
    export_format="GLB",
    use_selection=False,
    export_apply=True,
    export_animations=False,
    export_lights=False,
    export_cameras=False,
    export_vertex_color="ACTIVE",
)
print("GLB exported:", GLB)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "desert_map.blend"))


# =========================================================================== overview render
world = bpy.data.worlds.new("World")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.04, 0.08, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.2
sun_d = bpy.data.lights.new("Sun", "SUN")
sun_d.energy = 3.5
sun = bpy.data.objects.new("Sun", sun_d)
scene.collection.objects.link(sun)
sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
scene.collection.objects.link(cam)
scene.camera = cam
cam.data.type = "ORTHO"
cam.data.ortho_scale = 92
cam.location = (0, -62, 62)
cam.rotation_euler = (Vector((0, 0, 0)) - Vector(cam.location)).to_track_quat("-Z", "Y").to_euler()
scene.render.engine = "BLENDER_EEVEE"
scene.eevee.taa_render_samples = 16
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x, scene.render.resolution_y = 1600, 1200
scene.render.filepath = os.path.join(HERE, "map_overview.png")
bpy.ops.render.render(write_still=True)
print("overview rendered")
