"""Turns the CC0 base GLB into CHR player 01: hair, original print shirt, materials, idle and walk.
Usage: python build_character.py <base.glb> <out_dir>"""
import sys, math, random
import bpy, bmesh
import numpy as np
from mathutils import Vector, Quaternion, Matrix

base, out = sys.argv[1], sys.argv[2]
random.seed(7); rng = np.random.default_rng(7)

for o in list(bpy.data.objects): bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=base)
for o in list(bpy.data.objects):
    if o.name.startswith("Icosphere"): bpy.data.objects.remove(o)
bpy.context.view_layer.update()

arm = bpy.data.objects["body"]
meshes = [o for o in bpy.data.objects if o.type == "MESH"]
names = {"Mesh_0": "body", "clothes-male_casualsuit04": "outfit", "clothes-shoes04": "shoes",
         "eyes-high-poly": "eyes", "eyebrows-eyebrow001": "eyebrows", "eyelashes-eyelashes01": "lashes",
         "teeth-teeth_base": "teeth", "tongue-tongue01": "tongue"}
arm.name = "chr_player01_rig"

# Facial morphs are dropped for this review build (they stay available in the base file).
for o in meshes:
    if o.data.shape_keys: o.shape_key_clear()

# Put everything in world space, centred, feet on the ground.
worlds = {o: o.matrix_world.copy() for o in [arm] + meshes}
for o, mw in worlds.items():
    o.parent = None; o.matrix_world = mw
bpy.context.view_layer.update()
shoes = next(o for o in meshes if names[o.name] == "shoes")
ground = min((shoes.matrix_world @ v.co).z for v in shoes.data.vertices)
hips = arm.matrix_world @ arm.data.bones["mixamorig:Hips"].head_local
shift = Matrix.Translation((-hips.x, -hips.y, -ground))
for o in [arm] + meshes:
    o.data.transform(shift @ o.matrix_world); o.matrix_world = Matrix.Identity(4)
for o in meshes:
    o.name = o.data.name = "chr_player01_" + names[o.name]
    o.parent = arm
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.join_triangles(bm, faces=bm.faces, angle_face_threshold=0.7, angle_shape_threshold=0.7,
                             cmp_uvs=True, cmp_materials=True)
    bm.to_mesh(o.data); bm.free()
bpy.context.view_layer.update()
ob = {n: bpy.data.objects["chr_player01_" + n] for n in names.values()}

def decimate(o, ratio):
    mod = o.modifiers.new("dec", "DECIMATE"); mod.ratio = ratio
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)
    bpy.ops.object.modifier_apply(modifier=mod.name)
decimate(ob["teeth"], 0.15)
decimate(ob["shoes"], 0.6)

# ---------- texture helpers ----------
def tex_node(o):
    return next(n for n in o.data.materials[0].node_tree.nodes
                if n.type == "TEX_IMAGE" and any(l.to_socket.name == "Base Color" or l.to_node.type in ("MIX", "MIX_RGB")
                                                 for l in n.outputs[0].links))
def pixels(img):
    w, h = img.size; a = np.empty(w * h * 4, np.float32); img.pixels.foreach_get(a); return a.reshape(h, w, 4)
def new_image(name, arr):
    h, w = arr.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    img.pixels.foreach_set(np.clip(arr, 0, 1).astype(np.float32).ravel())
    img.file_format = "JPEG"; img.filepath_raw = f"{out}/{name}.jpg"; img.save()
    img.source = "FILE"; img.reload(); img.pack()
    return img

def raster(mesh, size, face_values):
    """Rasterise per-corner values into UV space. face_values(poly) -> list or None."""
    w, h = size; res = np.full((h, w), np.nan, np.float32)
    uv = mesh.uv_layers.active.data
    for p in mesh.polygons:
        vals = face_values(p)
        if vals is None: continue
        pts = [(uv[i].uv.x * w, uv[i].uv.y * h) for i in p.loop_indices]
        for k in range(1, len(pts) - 1):
            (x0, y0), (x1, y1), (x2, y2) = pts[0], pts[k], pts[k + 1]
            d = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
            if abs(d) < 1e-9: continue
            xa, xb = max(int(min(x0, x1, x2)) - 1, 0), min(int(max(x0, x1, x2)) + 2, w)
            ya, yb = max(int(min(y0, y1, y2)) - 1, 0), min(int(max(y0, y1, y2)) + 2, h)
            if xa >= xb or ya >= yb: continue
            X, Y = np.meshgrid(np.arange(xa, xb) + .5, np.arange(ya, yb) + .5)
            a = ((y1 - y2) * (X - x2) + (x2 - x1) * (Y - y2)) / d
            b = ((y2 - y0) * (X - x2) + (x0 - x2) * (Y - y2)) / d
            c = 1 - a - b
            m = (a >= -0.03) & (b >= -0.03) & (c >= -0.03)
            val = a * vals[0] + b * vals[k] + c * vals[k + 1]
            res[ya:yb, xa:xb][m] = val[m]
    return res

def noise(h, w, cell):
    small = rng.random((h // cell + 2, w // cell + 2)).astype(np.float32)
    ys = np.arange(h) / cell; xs = np.arange(w) / cell
    yi = ys.astype(int); xi = xs.astype(int); fy = (ys - yi)[:, None]; fx = (xs - xi)[None, :]
    a = small[yi][:, xi]; b = small[yi][:, xi + 1]; c = small[yi + 1][:, xi]; d = small[yi + 1][:, xi + 1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy

# ---------- low-cut hair, painted on the scalp ----------
body, eyes = ob["body"], ob["eyes"]
eye = sum((v.co for v in eyes.data.vertices), Vector()) / len(eyes.data.vertices)
head_group = body.vertex_groups["mixamorig:Head"].index
head_verts = {v.index for v in body.data.vertices if any(g.group == head_group and g.weight > 0.4 for g in v.groups)}
ys = [body.data.vertices[i].co.y for i in head_verts if body.data.vertices[i].co.z > eye.z]
centre_y = (min(ys) + max(ys)) / 2
ANGLES = [0, 35, 55, 75, 90, 105, 125, 150, 180]
LINE = [.070, .066, .050, .022, .030, .026, -.012, -.040, -.050]  # metres above eye height
def above_hairline(co):
    theta = math.degrees(math.atan2(abs(co.x), -(co.y - centre_y)))
    return co.z - (eye.z + float(np.interp(theta, ANGLES, LINE)))

node = tex_node(body); skin = pixels(node.image); H, W = skin.shape[:2]
field = raster(body.data, (W, H), lambda p: [above_hairline(body.data.vertices[i].co) for i in p.vertices]
               if all(i in head_verts for i in p.vertices) else None)
jitter = (noise(H, W, 3) - 0.5) * 0.006 + (noise(H, W, 11) - 0.5) * 0.004
mask = np.clip((np.nan_to_num(field, nan=-1.0) + jitter + 0.002) / 0.006, 0, 1)
curls = noise(H, W, 3) * 0.6 + noise(H, W, 7) * 0.4
hair_rgb = np.array([0.045, 0.035, 0.030], np.float32) * (0.45 + 1.5 * curls[..., None] ** 2)
density = (mask * np.clip(0.8 + 0.35 * noise(H, W, 2), 0, 1))[..., None]
skin[..., :3] = skin[..., :3] * (1 - density) + hair_rgb * density
node.image = new_image("chr_player01_skin", skin)
for v in body.data.vertices:  # a few millimetres of volume
    if v.index in head_verts:
        t = min(max(above_hairline(v.co) / 0.02, 0), 1)
        v.co += v.normal * 0.004 * t

# ---------- original wax-print shirt and darker denim ----------
outfit = ob["outfit"]
bm = bmesh.new(); bm.from_mesh(outfit.data); bm.verts.ensure_lookup_table()
seen, comps = set(), []
for v in bm.verts:
    if v.index in seen: continue
    stack, comp = [v], []; seen.add(v.index)
    while stack:
        a = stack.pop(); comp.append(a)
        for e in a.link_edges:
            b = e.other_vert(a)
            if b.index not in seen: seen.add(b.index); stack.append(b)
    comps.append((sum(x.co.z for x in comp) / len(comp), {x.index for x in comp}))
bm.free()
comps.sort(key=lambda c: c[0]); trousers, shirt = comps[0][1], set().union(*[c[1] for c in comps[1:]])

node = tex_node(outfit); cloth = pixels(node.image)
from PIL import Image as _I
cloth = np.asarray(_I.fromarray((np.clip(cloth,0,1)*255).astype(np.uint8)).resize((2048,2048), _I.BICUBIC), np.float32)/255.0
H, W = cloth.shape[:2]
def region(verts):
    m = raster(outfit.data, (W, H), lambda p: [1.0] * len(p.vertices) if p.vertices[0] in verts else None)
    m = ~np.isnan(m)
    for _ in range(4):  # pad the UV edges
        m = m | np.roll(m, 1, 0) | np.roll(m, -1, 0) | np.roll(m, 1, 1) | np.roll(m, -1, 1)
    return m

def wax_print(h, w, tile):
    Y, X = np.mgrid[0:h, 0:w].astype(np.float32)
    Y += (noise(h, w, 24) - .5) * 5; X += (noise(h, w, 24) - .5) * 5
    indigo = np.array([.045, .085, .22]); mustard = np.array([.82, .55, .08])
    brick = np.array([.55, .13, .07]); cream = np.array([.88, .82, .66]); green = np.array([.04, .30, .24])
    img = np.empty((h, w, 3), np.float32); img[:] = indigo
    for ox, oy in ((0.0, 0.0), (0.5, 0.5)):
        u = ((X / tile + ox) % 1) - .5; v = ((Y / tile + oy) % 1) - .5
        r = np.hypot(u, v); a = np.arctan2(v, u)
        petal = r < 0.27 + 0.07 * np.cos(8 * a)
        img[petal] = mustard
        img[r < 0.22] = indigo; img[(r < 0.18) & (r > 0.12)] = cream
        img[r < 0.09] = brick; img[r < 0.035] = mustard
        img[(r > 0.34) & (r < 0.37) & (np.cos(16 * a) > 0)] = cream
    u = ((X / tile + .5) % 1) - .5; v = ((Y / tile) % 1) - .5
    leaf = (np.abs(u) * 2.6 + np.abs(v)) < 0.22
    img[leaf] = green; img[(np.abs(u) < .006) & (np.abs(v) < .17)] = cream
    crackle = np.abs(noise(h, w, 18) - .5) < .012
    img[crackle] = img[crackle] * .55 + cream * .45
    return img * (0.9 + 0.2 * noise(h, w, 2)[..., None])

lum = cloth[..., :3] @ np.array([.299, .587, .114], np.float32)
m = region(trousers)
denim = (lum[..., None] * 0.55 + 0.05) * np.array([.42, .55, .86], np.float32)
cloth[..., :3][m] = denim[m]
m = region(shirt)
cloth[..., :3][m] = wax_print(H, W, W // 6)[m]
node.image = new_image("chr_player01_outfit", cloth)

# ---------- materials: plain glTF-compatible PBR ----------
def tune(o, rough, tint=None):
    mat = o.data.materials[0]; mat.name = o.name + "_mat"
    b = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    for s, val in (("Roughness", rough), ("Metallic", 0.0)):
        for l in list(b.inputs[s].links): mat.node_tree.links.remove(l)
        b.inputs[s].default_value = val
    if "Specular IOR Level" in b.inputs: b.inputs["Specular IOR Level"].default_value = 0.35
tune(body, 0.52); tune(outfit, 0.86); tune(ob["shoes"], 0.5); tune(eyes, 0.12)

# ---------- animation ----------
for pb in arm.pose.bones: pb.rotation_mode = "QUATERNION"
rest = {b.name: b.matrix_local.to_quaternion() for b in arm.data.bones}
def P(n): return arm.pose.bones["mixamorig:" + n]
def local(name, axis, deg):
    r = rest["mixamorig:" + name]
    return r.inverted() @ Quaternion(Vector(axis), math.radians(deg)) @ r
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
def set_rot(name, *turns):
    q = Quaternion()
    for axis, deg in turns: q = local(name, axis, deg) @ q
    P(name).rotation_quaternion = q

def relax_angle(side):
    b = arm.data.bones[f"mixamorig:{side}Arm"]
    d = b.tail_local - b.head_local
    return (78 - math.degrees(math.atan2(-d.z, abs(d.x))))
down = relax_angle("Left")

def base_pose(arm_swing=0.0, elbow=14.0):
    for side, s in (("Left", 1), ("Right", -1)):
        set_rot(side + "Arm", (Y, s * down), (X, s * arm_swing))
        set_rot(side + "ForeArm", (Z, -s * elbow))
        set_rot(side + "Hand", (Y, s * 6))
        for f in ("Index", "Middle", "Ring", "Pinky"):
            for i in (1, 2, 3): set_rot(f"{side}Hand{f}{i}", (Y, s * 11))

def hips_offset(x=0.0, z=0.0):
    P("Hips").location = rest["mixamorig:Hips"].inverted() @ Vector((x, 0, z))

def key(frame):
    for pb in arm.pose.bones:
        pb.keyframe_insert("rotation_quaternion", frame=frame)
    P("Hips").keyframe_insert("location", frame=frame)

def clear():
    for pb in arm.pose.bones: pb.rotation_quaternion = Quaternion(); pb.location = Vector()

def low_point():
    dg = bpy.context.evaluated_depsgraph_get(); dg.update()
    ev = ob["shoes"].evaluated_get(dg); me = ev.to_mesh()
    co = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get("co", co)
    z = co.reshape(-1, 3)[:, 2].min(); ev.to_mesh_clear(); return float(z)
clear(); bpy.context.view_layer.update(); REST_LOW = low_point()
def ground(extra=0.0):
    cur = P("Hips").location.copy(); z = REST_LOW - low_point() + extra
    hips_offset(x=0.0, z=0.0)  # reset then re-add x lateral below
    return z

def make(name, frames, pose):
    clear()
    act = bpy.data.actions.new(name); act.use_fake_user = True
    arm.animation_data_create(); arm.animation_data.action = act
    for f in range(frames + 1):
        clear(); pose((f % frames) / frames)
        lat = (rest["mixamorig:Hips"] @ P("Hips").location).x
        hips_offset(x=lat, z=0.0)
        d = REST_LOW - low_point()
        hips_offset(x=lat, z=d); key(f + 1)
    return act

def idle(t):
    a = 2 * math.pi * t
    base_pose(arm_swing=1.0 * math.sin(a))
    set_rot("Spine1", (X, 0.9 * math.sin(2 * a)))
    set_rot("Spine2", (X, 0.7 * math.sin(2 * a)))
    set_rot("Hips", (Y, 1.0 * math.sin(a)))
    set_rot("Spine", (Y, -1.0 * math.sin(a)))
    set_rot("Head", (Z, 5 * math.sin(a)), (X, 1.2 * math.sin(2 * a + 1)))
    for side, s in (("Left", 1), ("Right", -1)):
        set_rot(side + "UpLeg", (Y, -1.0 * math.sin(a)))
    hips_offset(x=0.008 * math.sin(a), z=-0.002 * (1 - math.cos(2 * a)))

def walk(t):
    a = 2 * math.pi * t
    base_pose(elbow=18)
    for side, s, ph in (("Left", 1, 0.0), ("Right", -1, math.pi)):
        p = a + ph
        thigh = -24 * math.cos(p) - 3                      # negative swings forward
        knee = 6 + 52 * max(0.0, -math.sin(p)) ** 1.5 + 12 * max(0.0, math.cos(p)) ** 6
        set_rot(side + "UpLeg", (X, thigh))
        set_rot(side + "Leg", (X, knee))
        set_rot(side + "Foot", (X, -(thigh + knee) * 0.55 - 8 * max(0.0, math.cos(p)) ** 4))
        set_rot(side + "Arm", (Y, s * down), (X, 17 * math.cos(p)))
        set_rot(side + "ForeArm", (Z, -s * (18 + 12 * max(0.0, -math.cos(p)))))
    set_rot("Hips", (Z, -4 * math.cos(a)))
    set_rot("Spine1", (Z, 5 * math.cos(a)), (X, 2))
    set_rot("Neck", (Z, -1.5 * math.cos(a)))
    hips_offset(z=0.018 * math.cos(2 * a + math.pi) - 0.022)

acts = [make("idle", 90, idle), make("walk", 32, walk)]
arm.animation_data.action = None
for act in acts:
    tr = arm.animation_data.nla_tracks.new(); tr.name = act.name
    tr.strips.new(act.name, 1, act); tr.mute = True
clear()
bpy.context.scene.render.fps = 30

for img in bpy.data.images:
    if img.users and not img.packed_file and img.source != "VIEWER": img.pack()
bpy.ops.outliner.orphans_purge(do_recursive=True)
bpy.ops.wm.save_as_mainfile(filepath=f"{out}/chr_player01.blend", compress=True)
for tr in arm.animation_data.nla_tracks: tr.mute = False
bpy.ops.export_scene.gltf(filepath=f"{out}/chr_player01.glb", export_format="GLB",
    export_animation_mode="NLA_TRACKS", export_image_format="AUTO", export_yup=True)
tris = sum(len(p.vertices) - 2 for o in ob.values() for p in o.data.polygons)
zs = [v.co.z for o in ob.values() for v in o.data.vertices]
print("RESULT triangles", tris, "height %.2f" % max(zs), "bones", len(arm.data.bones))
