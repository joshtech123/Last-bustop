import sys, bpy
from mathutils import Vector
sys.path.insert(0, "/tmp/claude-0/char/build")
import studio
out = sys.argv[1]
bpy.ops.wm.open_mainfile(filepath=f"{out}/chr_player01.blend")
arm = bpy.data.objects["chr_player01_rig"]
sc = bpy.context.scene
# wireframe via emission override
cam = studio.stage()
sc.cycles.samples = 16
m = bpy.data.materials.new("wire"); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
w = nt.nodes.new("ShaderNodeWireframe"); w.use_pixel_size = True; w.inputs[0].default_value = 1.0
e = nt.nodes.new("ShaderNodeEmission"); e.inputs[0].default_value=(0.85,0.9,1,1)
mix = nt.nodes.new("ShaderNodeMixShader"); bl = nt.nodes.new("ShaderNodeBsdfTransparent"); o = nt.nodes.new("ShaderNodeOutputMaterial")
nt.links.new(w.outputs[0], mix.inputs[0]); nt.links.new(bl.outputs[0], mix.inputs[1]); nt.links.new(e.outputs[0], mix.inputs[2]); nt.links.new(mix.outputs[0], o.inputs[0])
bpy.context.view_layer.material_override = m
for ob in bpy.data.objects:
    if ob.type == "LIGHT" or ob.name == "studio_floor": ob.hide_render = True
sc.world.node_tree.nodes["Background"].inputs[0].default_value=(0.015,0.017,0.022,1)
cam.location = Vector((0,-4.3,0.98)); studio.look(cam, (0,0,0.94)); cam.data.lens = 70
sc.render.resolution_x, sc.render.resolution_y = 1200, 2133
sc.render.filepath = f"{out}/r/06_wireframe.png"; bpy.ops.render.render(write_still=True)
cam.location = Vector((0.5,-1.2,1.72)); studio.look(cam, (0,0,1.66)); cam.data.lens = 85
sc.render.resolution_x, sc.render.resolution_y = 1200, 1600
sc.render.filepath = f"{out}/r/06b_wireframe_head.png"; bpy.ops.render.render(write_still=True)
bpy.context.view_layer.material_override = None
for ob in bpy.data.objects:
    if ob.type == "LIGHT" or ob.name == "studio_floor": ob.hide_render = False
sc.world.node_tree.nodes["Background"].inputs[0].default_value=(0.18,0.18,0.19,1)
# poses with Cycles
sc.render.engine = "CYCLES"; sc.cycles.use_denoising = True
for o in bpy.data.objects:
    if o.name == "studio_floor": o.hide_render = False
for tr in arm.animation_data.nla_tracks: tr.mute = True
ad = arm.animation_data
for name, frames in (("walk", [1, 5, 9, 13, 17, 21, 25, 29]), ("idle", [1, 23, 45, 67])):
    ad.action = bpy.data.actions[name]
    for f in frames:
        sc.frame_set(f)
        studio.shot(cam, f"{out}/r/p_{name}_{f:02d}.png", Vector((4.0,-3.0,0.95)) if False else Vector((3.4,-3.4,0.98)), Vector((0,0,0.92)), 70, w=450, h=800, samples=24)
