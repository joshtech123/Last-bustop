import sys, math
import bpy
from mathutils import Vector
sys.path.insert(0, "/tmp/claude-0/char/build")
import studio
out = sys.argv[1]
bpy.ops.wm.open_mainfile(filepath=f"{out}/chr_player01.blend")
cam = studio.stage()
arm = bpy.data.objects["chr_player01_rig"]
import os; os.makedirs(f"{out}/r", exist_ok=True)
which = sys.argv[2].split(",")
V = {"01_front": ((0,-4.3,0.98),(0,0,0.94),70),
     "02_side": ((4.3,0,0.98),(0,0,0.94),70),
     "03_back": ((0,4.3,0.98),(0,0,0.94),70),
     "04a_face": ((0.28,-1.05,1.71),(0,-0.02,1.67),85),
     "04b_clothing": ((-0.45,-1.7,1.3),(0,0,1.18),80),
     "05_hero": ((-1.5,-3.6,1.15),(0,0,0.94),70)}
for n in which:
    if n not in V: continue
    p,t,l = V[n]
    # keep the studio lights relative to the camera side
    rot = math.atan2(p[0], -p[1]) if n in ("02_side","03_back") else 0
    lights = [o for o in bpy.data.objects if o.type=="LIGHT"]
    saved = [(o, o.matrix_world.copy()) for o in lights]
    from mathutils import Matrix
    for o,m in saved: o.matrix_world = Matrix.Rotation(rot,4,"Z") @ m
    bpy.context.view_layer.update()
    studio.shot(cam, f"{out}/r/{n}.png", Vector(p), Vector(t), l, w=900, h=1600 if n[0:2]!="04" else 1200, samples=64)
    for o,m in saved: o.matrix_world = m
