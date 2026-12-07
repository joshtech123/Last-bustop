import bpy, math, sys, json
from mathutils import Vector

def load(path):
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    bpy.ops.import_scene.gltf(filepath=path)
    for o in list(bpy.data.objects):
        if o.name.startswith("Icosphere"): bpy.data.objects.remove(o)

def look(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat('-Z','Y').to_euler()

def area(name, loc, power, size, color, target=(0,0,1.1)):
    l = bpy.data.lights.new(name,'AREA'); l.energy=power; l.size=size; l.color=color
    o = bpy.data.objects.new(name,l); bpy.context.scene.collection.objects.link(o); o.location=loc; look(o,target); return o

def stage():
    sc = bpy.context.scene
    sc.render.engine='CYCLES'; sc.cycles.use_denoising=True
    sc.view_settings.view_transform='AgX'
    w = bpy.data.worlds.new("w"); sc.world=w; w.use_nodes=True
    bg = w.node_tree.nodes["Background"]; bg.inputs[0].default_value=(0.18,0.18,0.19,1); bg.inputs[1].default_value=1.0
    area("key",(-1.8,-2.4,2.8),120,1.2,(1.0,0.93,0.84))
    area("fill",(2.4,-1.8,1.4),35,2.0,(0.82,0.88,1.0))
    area("rim",(1.2,2.2,2.6),110,0.8,(1.0,0.86,0.7))
    bpy.ops.mesh.primitive_plane_add(size=30)
    floor = bpy.context.object; floor.name="studio_floor"
    m = bpy.data.materials.new("floor"); m.use_nodes=True
    b = m.node_tree.nodes["Principled BSDF"]; b.inputs["Base Color"].default_value=(0.12,0.115,0.11,1); b.inputs["Roughness"].default_value=0.9
    floor.data.materials.append(m)
    cam = bpy.data.cameras.new("cam"); co=bpy.data.objects.new("cam",cam); sc.collection.objects.link(co); sc.camera=co
    return co

def shot(co, path, loc, target, lens, w=720, h=1280, samples=48):
    sc = bpy.context.scene
    co.location=loc; look(co,target); co.data.lens=lens
    sc.render.resolution_x=w; sc.render.resolution_y=h; sc.cycles.samples=samples
    sc.render.filepath=path
    bpy.ops.render.render(write_still=True)
