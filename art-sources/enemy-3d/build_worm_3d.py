"""Odomat - 3D Worm (from Assets/Enemy/Mobs/Worm/Worm.png).

    blender -b --factory-startup --python art-sources/enemy-3d/build_worm_3d.py

-> godot-project/odomat/Assets/Enemy/3D/worm.glb
Faces -Y (Godot +Z). ~2.9 m tall, the base goes below the ground (the game slides the model
up out of the ground to emerge). Animations: idle-loop, slam, getting_up, confused-loop,
hurt, death
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rig_common as rc  # noqa: E402
from mathutils import Vector  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
rc.reset()

BODY = rc.make_mat("Worm_Body", (0.36, 0.33, 0.66), rough=0.5)
BELLY = rc.make_mat("Worm_Belly", (0.5, 0.48, 0.8), rough=0.5)
ARMOR = rc.make_mat("Worm_Armor", (0.1, 0.12, 0.3), rough=0.3)
ARMOR_HI = rc.make_mat("Worm_ArmorHi", (0.22, 0.25, 0.5), rough=0.3)
GLOW = rc.make_mat("Worm_Glow", (0.35, 1.0, 0.55), emit=2.5)
TOOTH = rc.make_mat("Worm_Tooth", (0.9, 0.95, 0.9), rough=0.4)

ZS = [-0.5, 0.1, 0.6, 1.1, 1.55, 1.95, 2.3]
R = [0.36, 0.35, 0.33, 0.31, 0.29, 0.27, 0.26]
P = [Vector((0, 0, z)) for z in ZS]
for k in range(6):
    b = f"seg{k + 1}"
    rc.segment(f"seg{k + 1}", P[k], P[k + 1], R[k], BODY, b, squash=0.92)
    rc.ellipsoid(f"belly{k + 1}", (P[k] + P[k + 1]) / 2 + Vector((0, -R[k] * 0.45, 0)), (R[k] * 0.7, R[k] * 0.45, (ZS[k + 1] - ZS[k]) * 0.55), BELLY, b, segs=10)
    rc.ellipsoid(f"ring{k + 1}", P[k + 1], (R[k] * 1.05, R[k] * 1.0, 0.07), ARMOR, b, segs=14)
    # back plate + spikes (back is +Y)
    mid = (P[k] + P[k + 1]) / 2
    rc.ellipsoid(f"plate{k + 1}", mid + Vector((0, R[k] * 0.55, 0)), (R[k] * 0.8, R[k] * 0.5, (ZS[k + 1] - ZS[k]) * 0.5), ARMOR, b, segs=10)
    rc.cone(f"spike{k + 1}", mid + Vector((0, R[k] * 0.85, 0)), mid + Vector((0, R[k] + 0.32, 0.18)), 0.09, ARMOR_HI, b)
    for sx in (1, -1):
        rc.cone(f"sspike{k + 1}{sx}", mid + Vector((R[k] * 0.75 * sx, R[k] * 0.4, 0)), mid + Vector(((R[k] + 0.2) * sx, R[k] * 0.6, 0.14)), 0.06, ARMOR_HI, b)
    if k % 2 == 1:
        rc.ellipsoid(f"mark{k + 1}", mid + Vector((0.12, R[k] * 0.93, 0.05)), (0.05, 0.02, 0.04), GLOW, b, segs=6)

# head: armoured block with glowing lines, jaw underneath
H0 = Vector((0, 0, 2.3))
rc.ellipsoid("head", H0 + Vector((0, -0.06, 0.32)), (0.34, 0.36, 0.3), ARMOR, "head", segs=16)
rc.box("crest", H0 + Vector((0, 0.04, 0.53)), (0.48, 0.56, 0.14), ARMOR_HI, "head", rot=(-15, 0, 0), bevel=0.04)
rc.cone("horn", H0 + Vector((0, 0.18, 0.55)), H0 + Vector((0, 0.5, 0.95)), 0.1, ARMOR_HI, "head")
for sx in (1, -1):
    rc.ellipsoid(f"eye{sx}", H0 + Vector((0.17 * sx, -0.34, 0.4)), (0.06, 0.04, 0.045), GLOW, "head", segs=8)
    rc.box(f"line{sx}", H0 + Vector((0.27 * sx, -0.12, 0.34)), (0.03, 0.28, 0.03), GLOW, "head")
    rc.cone(f"cheek_spike{sx}", H0 + Vector((0.28 * sx, 0.0, 0.42)), H0 + Vector((0.55 * sx, 0.1, 0.6)), 0.06, ARMOR_HI, "head")
for i in range(5):
    x = -0.2 + i * 0.1
    rc.cone(f"tooth_up{i}", H0 + Vector((x, -0.36, 0.2)), H0 + Vector((x, -0.4, 0.08)), 0.03, TOOTH, "head")
J0 = H0 + Vector((0, 0.05, 0.14))
rc.ellipsoid("jaw", H0 + Vector((0, -0.16, 0.06)), (0.27, 0.26, 0.1), ARMOR, "jaw", segs=12)
for i in range(4):
    x = -0.15 + i * 0.1
    rc.cone(f"tooth_lo{i}", H0 + Vector((x, -0.36, 0.08)), H0 + Vector((x, -0.38, 0.18)), 0.028, TOOTH, "jaw")
rc.ellipsoid("drool", H0 + Vector((0.08, -0.4, -0.05)), (0.03, 0.03, 0.09), GLOW, "jaw", segs=6)
BONES = [("root", (0, 0, 0), (0, -0.3, 0), None)]
for k in range(6):
    BONES.append((f"seg{k + 1}", tuple(P[k]), tuple(P[k + 1]), "root" if k == 0 else f"seg{k}"))
BONES += [("head", tuple(H0), tuple(H0 + Vector((0, 0, 0.5))), "seg6"),
          ("jaw", tuple(J0), tuple(J0 + Vector((0, -0.3, 0))), "head")]
rig, mesh = rc.build_rig("Worm", BONES)


# ---------------------------------------------------------------- animation (X+: bends forward, toward -Y)
def bend(*xs, z=0.0, y=0.0, head=(0, 0, 0), jaw=0.0):
    p = {f"seg{k + 1}": (x, y, z) for k, x in enumerate(xs)}
    p["head"] = head
    p["jaw"] = (-jaw, 0, 0)
    return p


UP = bend(0, 0, 0, 0, 0, 0)
A = {}
A["idle-loop"] = {1: bend(0, 3, 4, 4, 3, 2, z=4, jaw=6), 13: bend(0, -2, -3, -3, -2, -2, y=4, jaw=14, head=(-6, 0, 0)),
                  25: bend(0, 3, 4, 4, 3, 2, z=-4, jaw=6), 37: bend(0, -2, -3, -3, -2, -2, y=-4, jaw=14, head=(-6, 0, 0)),
                  49: bend(0, 3, 4, 4, 3, 2, z=4, jaw=6)}
windup = bend(-6, -10, -14, -16, -16, -12, head=(-20, 0, 0), jaw=35)
smash = bend(12, 22, 30, 32, 30, 24, head=(10, 0, 0), jaw=8)
A["slam"] = {1: UP, 8: windup, 11: windup, 15: smash, 22: smash}
A["getting_up"] = {1: smash, 8: bend(6, 10, 14, 14, 10, 8, head=(6, 0, 0)), 16: UP}
dazed = bend(4, 6, 6, 6, 4, 4, head=(12, 0, 0), jaw=25)
A["confused-loop"] = {1: {**dazed, **bend(4, 6, 6, 6, 4, 4, z=8, y=6, head=(12, 0, 10), jaw=25)},
                      13: {**bend(4, 6, 6, 6, 4, 4, z=-8, y=-6, head=(12, 0, -10), jaw=20)},
                      25: {**bend(4, 6, 6, 6, 4, 4, z=8, y=6, head=(12, 0, 10), jaw=25)}}
A["hurt"] = {1: UP, 3: bend(-6, -10, -12, -12, -10, -8, head=(-25, 0, 0), jaw=40), 10: UP}
A["death"] = {1: UP, 4: A["hurt"][3], 16: bend(10, 16, 20, 20, 18, 12, y=20, head=(10, 0, 0), jaw=30),
              28: bend(14, 24, 26, 24, 20, 14, y=30, head=(20, 0, 0), jaw=40)}
actions = rc.bake(rig, A)
rc.export(rig, mesh, "worm.glb", os.path.join(HERE, "worm.blend"))
rc.renders(rig, mesh, actions, HERE, "worm", ("idle-loop", 1),
           [("slam", 9), ("slam", 15), ("confused-loop", 1), ("death", 28)], cam_dist=1.45, target=(0, 0, 1.3))
