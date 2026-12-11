"""Odomat - 3D Beetle (rhino beetle from Assets/Enemy/Mobs/Beetle/beetle.png).

    blender -b --factory-startup --python art-sources/enemy-3d/build_beetle_3d.py

-> godot-project/odomat/Assets/Enemy/3D/beetle.glb
Faces -Y (Godot +Z). ~1.5 m long. Animations: idle-loop, walk-loop, alert-loop, rush-loop,
dizzy-loop, hurt, death
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rig_common as rc  # noqa: E402
from mathutils import Vector  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
rc.reset()

SHELL = rc.make_mat("Beetle_Shell", (0.36, 0.13, 0.36), rough=0.25)
SHELL_HI = rc.make_mat("Beetle_ShellHi", (0.62, 0.36, 0.62), rough=0.25)
DARK = rc.make_mat("Beetle_Dark", (0.15, 0.05, 0.16), rough=0.4)
LEG = rc.make_mat("Beetle_Leg", (0.24, 0.09, 0.25), rough=0.4)
GLOW = rc.make_mat("Beetle_Glow", (0.35, 1.0, 0.3), emit=2.5)
EYE = rc.make_mat("Beetle_Eye", (1.0, 0.95, 0.95), emit=1.2)

# ---------------------------------------------------------------- body (thorax + abdomen under the wing cases)
rc.ellipsoid("abdomen", (0, 0.18, 0.5), (0.4, 0.52, 0.27), DARK, "body", segs=18)
rc.ellipsoid("thorax", (0, -0.36, 0.54), (0.36, 0.26, 0.25), SHELL, "body", segs=18)
rc.ellipsoid("thorax_hi", (0.08, -0.42, 0.7), (0.16, 0.1, 0.06), SHELL_HI, "body", segs=10)
rc.ellipsoid("belly", (0, 0.0, 0.36), (0.34, 0.6, 0.12), DARK, "body")
# wing cases: one bone each, they open when the beetle rushes
for side, sx in (("L", 1), ("R", -1)):
    b = f"elytron.{side}"
    rc.ellipsoid(f"elytron{side}", (0.17 * sx, 0.18, 0.6), (0.22, 0.58, 0.27), SHELL, b, segs=18)
    rc.ellipsoid(f"elytron_hi{side}", (0.2 * sx, 0.02, 0.84), (0.07, 0.3, 0.04), SHELL_HI, b, segs=10)
    rc.ellipsoid(f"elytron_dot{side}", (0.22 * sx, 0.38, 0.78), (0.05, 0.05, 0.03), GLOW, b, segs=8)
    # membrane wing folded under the case
    rc.ellipsoid(f"wing{side}", (0.16 * sx, 0.3, 0.55), (0.14, 0.5, 0.02), rc.make_mat(f"Beetle_Wing{side}", (0.55, 0.85, 0.75), emit=0.4), b, segs=10)

# ---------------------------------------------------------------- head + horn
rc.ellipsoid("head", (0, -0.66, 0.46), (0.24, 0.17, 0.17), SHELL, "head", segs=14)
rc.tube("horn", (0, -0.72, 0.52), (0, -1.0, 0.86), 0.09, 0.03, SHELL, "head", segs=10)
rc.tube("horn_tip", (0, -1.0, 0.86), (0, -0.95, 1.02), 0.03, 0.005, SHELL_HI, "head", segs=8)
rc.tube("horn_small", (0, -0.5, 0.74), (0, -0.66, 0.9), 0.06, 0.012, SHELL, "body", segs=8)
for sx in (1, -1):
    rc.ellipsoid(f"eye{sx}", (0.17 * sx, -0.74, 0.5), (0.05, 0.05, 0.05), EYE, "head", segs=8)
    rc.tube(f"antenna{sx}", (0.12 * sx, -0.78, 0.44), (0.3 * sx, -0.92, 0.5), 0.012, 0.012, DARK, "head", segs=6)
    rc.ellipsoid(f"antenna_club{sx}", (0.31 * sx, -0.93, 0.5), (0.035, 0.035, 0.035), DARK, "head", segs=6)
    rc.tube(f"mandible{sx}", (0.08 * sx, -0.78, 0.36), (0.03 * sx, -0.9, 0.34), 0.03, 0.008, DARK, "head", segs=6)

# ---------------------------------------------------------------- legs
LEGS = {}
for side, sx in (("L", 1), ("R", -1)):
    for i, a in enumerate((-35, 5, 40)):
        A = Vector((0.26 * sx, -0.28 + i * 0.25, 0.4))
        d = Vector((math.cos(math.radians(a)) * sx, math.sin(math.radians(a)), 0))
        K = A + d * 0.32 + Vector((0, 0, 0.12))
        F = A + d * 0.58 + Vector((0, 0, -0.4))
        LEGS[(side, i)] = (A, K, F)
        rc.tube(f"femur{i}{side}", A, K, 0.055, 0.045, LEG, f"leg{i}a.{side}", segs=8)
        rc.ellipsoid(f"knee{i}{side}", K, (0.055, 0.055, 0.055), DARK, f"leg{i}a.{side}", segs=8)
        rc.tube(f"tibia{i}{side}", K, F, 0.045, 0.02, LEG, f"leg{i}b.{side}", segs=8)
        rc.ellipsoid(f"claw{i}{side}", F + Vector((0, 0, 0.02)), (0.035, 0.035, 0.035), GLOW, f"leg{i}b.{side}", segs=6)

BONES = [("root", (0, 0, 0), (0, -0.3, 0), None), ("body", (0, 0.2, 0.45), (0, -0.4, 0.45), "root"),
         ("head", (0, -0.55, 0.48), (0, -0.85, 0.5), "body")]
for side, sx in (("L", 1), ("R", -1)):
    BONES.append((f"elytron.{side}", (0.06 * sx, -0.25, 0.75), (0.06 * sx, 0.6, 0.75), "body"))
    for i in range(3):
        A, K, F = LEGS[(side, i)]
        BONES += [(f"leg{i}a.{side}", tuple(A), tuple(K), "body"), (f"leg{i}b.{side}", tuple(K), tuple(F), f"leg{i}a.{side}")]
rig, mesh = rc.build_rig("Beetle", BONES)

# ---------------------------------------------------------------- animation
# X+: lowers forward parts / raises the back; left legs: Z- swings forward, Y- lifts (right legs mirrored)
TRIPOD_A = {("L", 0), ("R", 1), ("L", 2)}


def legs(sw_a, lf_a, sw_b, lf_b, curl=0.0):
    p = {}
    for side in "LR":
        s = 1 if side == "L" else -1
        for i in range(3):
            sw, lf = (sw_a, lf_a) if (side, i) in TRIPOD_A else (sw_b, lf_b)
            p[f"leg{i}a.{side}"] = (0, -lf * s, -sw * s)
            p[f"leg{i}b.{side}"] = (0, (lf * 0.5 + curl) * s, 0)
    return p


def wings(open_deg, flap=0.0):
    # elytra swing up and out around their front edge
    return {"elytron.L": (-open_deg, -flap, 0), "elytron.R": (-open_deg, flap, 0)}


def pose(*ds, **kw):
    out = {}
    for d in ds:
        out.update(d)
    out.update(kw)
    return out


REST = legs(0, 0, 0, 0)
A = {}
A["idle-loop"] = {1: pose(REST), 13: pose(REST, head=(4, 0, 4), body=((0, 0, 0), (0, 0, -0.015))), 25: pose(REST),
                  37: pose(REST, head=(4, 0, -4), body=((0, 0, 0), (0, 0, -0.015))), 49: pose(REST)}
A["walk-loop"] = {1: pose(legs(-18, 0, 18, 0), body=((0, 0, 3), (0, 0, 0))),
                  4: pose(legs(0, 20, 0, 0), body=((0, 0, 0), (0, 0, 0.02))),
                  7: pose(legs(18, 0, -18, 0), body=((0, 0, -3), (0, 0, 0))),
                  10: pose(legs(0, 0, 0, 20), body=((0, 0, 0), (0, 0, 0.02))),
                  13: pose(legs(-18, 0, 18, 0), body=((0, 0, 3), (0, 0, 0)))}
rear = pose(legs(0, 0, 0, 0, curl=-10), body=((-16, 0, 0), (0, 0.06, 0.08)), head=(-12, 0, 0))
A["alert-loop"] = {1: rear, 2: pose(rear, body=((-16, 0, 4), (0.02, 0.06, 0.08))), 3: pose(rear, body=((-16, 0, -4), (-0.02, 0.06, 0.08))),
                   4: pose(rear, body=((-16, 0, 4), (0.02, 0.06, 0.08))), 5: rear}
charge = dict(body=((10, 0, 0), (0, 0, 0.05)), head=(12, 0, 0))
A["rush-loop"] = {1: pose(legs(-30, 0, 30, 0), wings(55, 10), **charge),
                  3: pose(legs(0, 30, 0, 0), wings(62, -10), **charge),
                  5: pose(legs(30, 0, -30, 0), wings(55, 10), **charge),
                  7: pose(legs(0, 0, 0, 30), wings(62, -10), **charge),
                  9: pose(legs(-30, 0, 30, 0), wings(55, 10), **charge)}
dizzy = pose(legs(0, 10, 0, 10, curl=20), wings(12), body=((0, 0, 0), (0, 0, -0.08)), head=(18, 0, 0))
A["dizzy-loop"] = {1: pose(dizzy, body=((0, 8, 6), (0, 0, -0.08))), 13: pose(dizzy, body=((0, -8, -6), (0, 0, -0.08))),
                   25: pose(dizzy, body=((0, 8, 6), (0, 0, -0.08)))}
A["hurt"] = {1: pose(REST), 3: pose(legs(0, 18, 0, 18), wings(20), body=((-14, 0, 0), (0, 0.1, 0.05)), head=(-15, 0, 0)), 10: pose(REST)}
A["death"] = {1: pose(REST), 5: A["hurt"][3],
              14: pose(legs(0, -30, 0, -30, curl=60), body=((0, 120, 0), (0, 0, 0.2))),
              24: pose(legs(0, -40, 0, -40, curl=80), body=((0, 180, 0), (0, 0, 0.03)), head=(-20, 0, 0)),
              30: pose(legs(0, -36, 0, -36, curl=70), body=((0, 180, 0), (0, 0, 0.03)), head=(-20, 0, 0))}
actions = rc.bake(rig, A)
rc.export(rig, mesh, "beetle.glb", os.path.join(HERE, "beetle.blend"))
rc.renders(rig, mesh, actions, HERE, "beetle", ("idle-loop", 1),
           [("alert-loop", 1), ("rush-loop", 3), ("dizzy-loop", 1), ("death", 30)], cam_dist=0.8, target=(0, -0.2, 0.5))
