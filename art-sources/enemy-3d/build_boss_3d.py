"""Odomat - 3D Charger Boss, the mechanical cat of Assets/Enemy/Boss/boss_cat.png.

    blender -b --factory-startup --python art-sources/enemy-3d/build_boss_3d.py

-> godot-project/odomat/Assets/Enemy/3D/boss.glb
Faces -Y (Godot +Z). ~3.4 m long, tail tip at ~3.3 m. Animations: idle-loop, walk-loop,
telegraph-loop (crouched, about to charge), charge-loop (gallop), stunned-loop, shoot,
roar, hurt, death
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rig_common as rc  # noqa: E402
from mathutils import Vector  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
rc.reset()

TEAL = rc.make_mat("Boss_Teal", (0.2, 0.45, 0.58), rough=0.3)
DARK = rc.make_mat("Boss_Dark", (0.07, 0.15, 0.22), rough=0.4)
LIGHT = rc.make_mat("Boss_Light", (0.5, 0.78, 0.88), rough=0.3)
CYAN = rc.make_mat("Boss_Cyan", (0.3, 0.95, 1.0), emit=3.0)
RED = rc.make_mat("Boss_Red", (1.0, 0.12, 0.1), emit=3.0)
TOOTH = rc.make_mat("Boss_Tooth", (0.92, 0.95, 0.95), rough=0.3)

# ---------------------------------------------------------------- torso
rc.ellipsoid("chest", (0, -0.6, 1.25), (0.48, 0.72, 0.46), TEAL, "chest", segs=18)
rc.ellipsoid("chest_under", (0, -0.62, 1.02), (0.4, 0.6, 0.28), DARK, "chest", segs=14)
for i in range(4):  # exposed ribs
    y = -0.95 + i * 0.22
    for sx in (1, -1):
        rc.tube(f"rib{i}{sx}", (0.12 * sx, y, 1.62), (0.5 * sx, y + 0.05, 1.08), 0.045, 0.03, LIGHT, "chest", segs=6)
rc.ellipsoid("waist", (0, 0.12, 1.2), (0.3, 0.42, 0.28), DARK, "hips", segs=12)
rc.ellipsoid("hips", (0, 0.62, 1.2), (0.42, 0.48, 0.38), TEAL, "hips", segs=16)
for i in range(7):  # dorsal plates
    y = -1.0 + i * 0.3
    b = "chest" if y < 0.0 else "hips"
    z = 1.72 if y < 0 else 1.6
    rc.box(f"plate{i}", (0, y, z - abs(y + 0.3) * 0.08), (0.24, 0.2, 0.08), LIGHT, b, rot=(-12, 0, 0), bevel=0.02)
    rc.cone(f"ridge{i}", (0, y, z), (0, y + 0.12, z + 0.16), 0.06, DARK, b)
rc.ellipsoid("core", (0, -0.98, 1.22), (0.16, 0.08, 0.16), CYAN, "chest", segs=10)

# ---------------------------------------------------------------- head
HB = Vector((0, -1.3, 1.5))
rc.tube("neck", (0, -1.0, 1.45), HB, 0.2, 0.17, DARK, "neck", segs=10)
rc.ellipsoid("skull", HB + Vector((0, -0.28, 0.06)), (0.32, 0.38, 0.26), TEAL, "head", segs=16)
rc.box("snout", HB + Vector((0, -0.66, -0.02)), (0.36, 0.34, 0.2), LIGHT, "head", bevel=0.05)
rc.box("brow", HB + Vector((0, -0.42, 0.22)), (0.5, 0.2, 0.08), DARK, "head", rot=(10, 0, 0), bevel=0.02)
for sx in (1, -1):
    rc.ellipsoid(f"eye{sx}", HB + Vector((0.2 * sx, -0.5, 0.12)), (0.06, 0.05, 0.04), RED, "head", segs=8)
    rc.cone(f"ear{sx}", HB + Vector((0.2 * sx, -0.14, 0.24)), HB + Vector((0.3 * sx, 0.02, 0.55)), 0.09, TEAL, "head")
    # long whisker antennae with glowing tips
    rc.tube(f"antenna{sx}", HB + Vector((0.12 * sx, -0.2, 0.3)), HB + Vector((0.45 * sx, 0.5, 1.3)), 0.02, 0.012, DARK, "head", segs=6)
    rc.ellipsoid(f"antenna_tip{sx}", HB + Vector((0.45 * sx, 0.5, 1.3)), (0.05, 0.05, 0.05), CYAN, "head", segs=8)
for i in range(6):
    x = -0.15 + i * 0.06
    rc.cone(f"fang{i}", HB + Vector((x, -0.8, -0.1)), HB + Vector((x, -0.82, -0.24 if i in (0, 5) else -0.17)), 0.026, TOOTH, "head")
J0 = HB + Vector((0, -0.2, -0.14))
rc.box("jaw", HB + Vector((0, -0.58, -0.2)), (0.3, 0.42, 0.1), DARK, "jaw", bevel=0.03)
for i in range(5):
    x = -0.12 + i * 0.06
    rc.cone(f"tooth{i}", HB + Vector((x, -0.76, -0.16)), HB + Vector((x, -0.77, -0.06)), 0.022, TOOTH, "jaw")

# ---------------------------------------------------------------- tail (6 segments + glowing tip)
TP = [Vector(p) for p in ((0, 1.02, 1.32), (0, 1.38, 1.62), (0, 1.62, 2.0), (0, 1.72, 2.42), (0, 1.62, 2.82), (0, 1.36, 3.1), (0, 1.02, 3.2))]
for k in range(6):
    r = 0.12 - 0.012 * k
    rc.segment(f"tail{k + 1}", TP[k], TP[k + 1], r, TEAL if k % 2 == 0 else DARK, f"tail{k + 1}")
    rc.ellipsoid(f"tail_ring{k + 1}", TP[k + 1], (r * 1.1, r * 1.1, r * 0.6), LIGHT, f"tail{k + 1}", segs=10)
rc.ellipsoid("tail_orb", TP[6] + Vector((0, -0.08, 0)), (0.16, 0.16, 0.16), CYAN, "tail6", segs=14)
for a in range(3):
    ang = a / 3 * math.tau
    rc.cone(f"tail_prong{a}", TP[6], TP[6] + Vector((math.cos(ang) * 0.22, -0.12, math.sin(ang) * 0.22)), 0.03, LIGHT, "tail6")

# ---------------------------------------------------------------- legs
LEG = {}
for side, sx in (("L", 1), ("R", -1)):
    S, E, W, T = (Vector((0.44 * sx, -0.82, 1.18)), Vector((0.5 * sx, -0.95, 0.66)),
                  Vector((0.5 * sx, -0.92, 0.16)), Vector((0.5 * sx, -1.12, 0.06)))
    LEG[("front", side)] = (S, E, W, T)
    rc.ellipsoid(f"shoulder{side}", S, (0.2, 0.26, 0.24), TEAL, f"farm.{side}", segs=12)
    rc.tube(f"farm{side}", S, E, 0.14, 0.11, LIGHT, f"farm.{side}", segs=10)
    rc.ellipsoid(f"felbow{side}", E, (0.12, 0.12, 0.12), DARK, f"farm.{side}", segs=10)
    rc.tube(f"fore{side}", E, W, 0.11, 0.09, TEAL, f"fore.{side}", segs=10)
    rc.box(f"fpaw{side}", (W + T) / 2 + Vector((0, 0, -0.02)), (0.24, 0.32, 0.12), DARK, f"fpaw.{side}", bevel=0.04)
    for c in (-1, 0, 1):
        rc.cone(f"fclaw{side}{c}", T + Vector((0.07 * c, 0.02, 0.0)), T + Vector((0.07 * c, -0.14, -0.06)), 0.03, TOOTH, f"fpaw.{side}")
    H, K, Hk, P = (Vector((0.42 * sx, 0.72, 1.12)), Vector((0.47 * sx, 0.45, 0.66)),
                   Vector((0.47 * sx, 0.8, 0.28)), Vector((0.47 * sx, 0.62, 0.06)))
    LEG[("back", side)] = (H, K, Hk, P)
    rc.ellipsoid(f"haunch{side}", H + Vector((0, 0, -0.08)), (0.22, 0.32, 0.3), TEAL, f"thigh.{side}", segs=12)
    rc.tube(f"thigh{side}", H, K, 0.15, 0.11, LIGHT, f"thigh.{side}", segs=10)
    rc.ellipsoid(f"knee{side}", K, (0.11, 0.11, 0.11), DARK, f"thigh.{side}", segs=10)
    rc.tube(f"shin{side}", K, Hk, 0.1, 0.08, TEAL, f"shin.{side}", segs=10)
    rc.tube(f"hock{side}", Hk, P + Vector((0, 0.08, 0.04)), 0.08, 0.07, DARK, f"bpaw.{side}", segs=8)
    rc.box(f"bpaw{side}", P + Vector((0, -0.06, 0)), (0.22, 0.3, 0.11), DARK, f"bpaw.{side}", bevel=0.04)

BONES = [("root", (0, 0, 0), (0, -0.4, 0), None),
         ("hips", (0, 0.5, 1.2), (0, -0.1, 1.2), "root"),
         ("chest", (0, -0.1, 1.25), (0, -0.95, 1.3), "hips"),
         ("neck", (0, -0.95, 1.42), tuple(HB), "chest"),
         ("head", tuple(HB), tuple(HB + Vector((0, -0.5, 0))), "neck"),
         ("jaw", tuple(J0), tuple(J0 + Vector((0, -0.45, 0))), "head")]
for k in range(6):
    BONES.append((f"tail{k + 1}", tuple(TP[k]), tuple(TP[k + 1]), "hips" if k == 0 else f"tail{k}"))
for side in "LR":
    S, E, W, T = LEG[("front", side)]
    BONES += [(f"farm.{side}", tuple(S), tuple(E), "chest"), (f"fore.{side}", tuple(E), tuple(W), f"farm.{side}"),
              (f"fpaw.{side}", tuple(W), tuple(T), f"fore.{side}")]
    H, K, Hk, P = LEG[("back", side)]
    BONES += [(f"thigh.{side}", tuple(H), tuple(K), "hips"), (f"shin.{side}", tuple(K), tuple(Hk), f"thigh.{side}"),
              (f"bpaw.{side}", tuple(Hk), tuple(P), f"shin.{side}")]
rig, mesh = rc.build_rig("Boss", BONES)


# ---------------------------------------------------------------- animation
# X+: a downward leg swings backward / an upward bone tips forward. Locations are world metres.
def legs(fl, fr, bl, br, lift_f=(0, 0), lift_b=(0, 0)):
    """swing angles (deg, + = backward) per leg, optional knee bend for the lifted legs."""
    p = {"farm.L": (fl, 0, 0), "farm.R": (fr, 0, 0), "thigh.L": (bl, 0, 0), "thigh.R": (br, 0, 0)}
    p["fore.L"], p["fore.R"] = (-lift_f[0], 0, 0), (-lift_f[1], 0, 0)
    p["shin.L"], p["shin.R"] = (lift_b[0], 0, 0), (lift_b[1], 0, 0)
    return p


def tail(*xs, z=0.0):
    return {f"tail{k + 1}": (x, 0, z) for k, x in enumerate(xs)}


def pose(*ds, **kw):
    out = {}
    for d in ds:
        out.update(d)
    out.update(kw)
    return out


REST = legs(0, 0, 0, 0)
A = {}
A["idle-loop"] = {1: pose(REST, tail(0, 0, 0, 0, 0, 0, z=4)),
                  25: pose(REST, tail(4, 4, -4, -4, -4, -6, z=-4), chest=((-2, 0, 0), (0, 0, 0.02)), head=(4, 0, 0), jaw=(-6, 0, 0)),
                  49: pose(REST, tail(0, 0, 0, 0, 0, 0, z=4))}
A["walk-loop"] = {1: pose(legs(-20, 18, 18, -20), tail(0, 0, 0, 0, 0, 0, z=6)),
                  7: pose(legs(0, 0, 0, 0, lift_f=(0, 40), lift_b=(40, 0)), hips=((0, 0, 0), (0, 0, 0.04))),
                  13: pose(legs(18, -20, -20, 18), tail(0, 0, 0, 0, 0, 0, z=-6)),
                  19: pose(legs(0, 0, 0, 0, lift_f=(40, 0), lift_b=(0, 40)), hips=((0, 0, 0), (0, 0, 0.04))),
                  25: pose(legs(-20, 18, 18, -20), tail(0, 0, 0, 0, 0, 0, z=6))}
crouch = pose(legs(-25, -25, 25, 25, lift_f=(20, 20), lift_b=(35, 35)), tail(-10, -10, -10, -8, -6, -10),
              hips=((0, 0, 0), (0, 0, -0.28)), chest=((10, 0, 0), (0, 0, 0)), head=(-14, 0, 0), jaw=(-25, 0, 0))
A["telegraph-loop"] = {1: crouch, 2: pose(crouch, hips=((0, 0, 3), (0.02, 0, -0.28))), 3: pose(crouch, hips=((0, 0, -3), (-0.02, 0, -0.28))),
                       4: pose(crouch, hips=((0, 0, 3), (0.02, 0, -0.28))), 5: crouch}
stretch = dict(chest=((6, 0, 0), (0, 0, 0)), head=(-10, 0, 0), jaw=(-15, 0, 0))
A["charge-loop"] = {1: pose(legs(-55, -45, 45, 55), tail(-20, -25, -25, -20, -10, -10), hips=((0, 0, 0), (0, 0, 0.1)), **stretch),
                    4: pose(legs(0, 0, 0, 0, lift_f=(60, 60), lift_b=(50, 50)), tail(-18, -22, -22, -18, -10, -10), hips=((-6, 0, 0), (0, 0, -0.06)), **stretch),
                    7: pose(legs(40, 50, -45, -35), tail(-22, -26, -26, -20, -10, -10), hips=((0, 0, 0), (0, 0, 0.12)), **stretch),
                    10: pose(legs(0, 0, 0, 0, lift_f=(30, 30), lift_b=(70, 70)), tail(-18, -22, -22, -18, -10, -10), hips=((6, 0, 0), (0, 0, 0.0)), **stretch),
                    13: pose(legs(-55, -45, 45, 55), tail(-20, -25, -25, -20, -10, -10), hips=((0, 0, 0), (0, 0, 0.1)), **stretch)}
slump = pose(legs(-10, -10, 25, 25, lift_f=(25, 25), lift_b=(45, 45)), tail(20, 15, 15, 10, 10, 10),
             hips=((0, 0, 0), (0, 0, -0.42)), chest=((14, 0, 0), (0, 0, -0.1)), head=(25, 0, 0), jaw=(-30, 0, 0))
A["stunned-loop"] = {1: pose(slump, head=(25, 0, 14)), 13: pose(slump, head=(25, 0, -14)), 25: pose(slump, head=(25, 0, 14))}
aim = pose(REST, tail(-15, -20, -15, -5, 10, 20), chest=((-6, 0, 0), (0, 0, 0.04)), head=(-6, 0, 0), jaw=(-20, 0, 0))
fire = pose(REST, tail(10, 15, 20, 25, 25, 30), chest=((4, 0, 0), (0, -0.05, 0)), head=(6, 0, 0), jaw=(-35, 0, 0))
A["shoot"] = {1: pose(REST), 5: aim, 8: fire, 12: fire, 18: pose(REST)}
roar = pose(legs(-15, -15, 10, 10), tail(-20, -25, -25, -20, -10, -10), chest=((-22, 0, 0), (0, 0, 0.12)),
            head=(-30, 0, 0), jaw=(-50, 0, 0), neck=(-10, 0, 0))
A["roar"] = {1: pose(REST), 8: roar, 10: pose(roar, head=(-30, 0, 6)), 12: pose(roar, head=(-30, 0, -6)),
             14: pose(roar, head=(-30, 0, 6)), 16: pose(roar, head=(-30, 0, -6)), 20: roar, 30: pose(REST)}
A["hurt"] = {1: pose(REST), 3: pose(REST, chest=((-14, 0, 0), (0, 0.15, 0.06)), head=(-20, 0, 8), jaw=(-30, 0, 0),
                                       **tail(-15, -10, -5, 0, 0, 0)), 10: pose(REST)}
A["death"] = {1: pose(REST), 5: A["hurt"][3],
              18: pose(slump, hips=((0, 30, 0), (0, 0, -0.5))),
              32: pose(legs(-30, -40, 20, 30, lift_f=(20, 10), lift_b=(10, 20)), tail(10, 5, 0, -10, -10, -10),
                       hips=((0, 75, 0), (0, 0, -0.62)), chest=((0, 10, 0), (0, 0, 0)), head=(10, 20, 0), jaw=(-40, 0, 0)),
              40: pose(legs(-30, -40, 20, 30, lift_f=(20, 10), lift_b=(10, 20)), tail(10, 5, 0, -10, -10, -10),
                       hips=((0, 78, 0), (0, 0, -0.64)), chest=((0, 10, 0), (0, 0, 0)), head=(10, 20, 0), jaw=(-40, 0, 0))}
actions = rc.bake(rig, A)
rc.export(rig, mesh, "boss.glb", os.path.join(HERE, "boss.blend"))
rc.renders(rig, mesh, actions, HERE, "boss", ("idle-loop", 1),
           [("telegraph-loop", 1), ("charge-loop", 4), ("stunned-loop", 1), ("death", 40)],
           cam_dist=1.75, target=(0, -0.1, 1.2), outline=0.02)
