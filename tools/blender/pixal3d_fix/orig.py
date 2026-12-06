"""Fumi from the Pixal3D model as it came, with its own shape and painted texture (the look the user
liked), changed only where the concept asks: the hanging lump and the scan's low bun pressed onto the
back of the skull, and the round bun of build.py (passed by the user) set on the crown with its red
band and flower. The arms and legs are split off for the walk as in build.py (their groups taken from
label2.py's labels by the nearest face). Writes <out>/fumi.glb for tools/chibi3d_preview.gd and HD views.

  blender -b --factory-startup --python orig.py -- <raw.glb> <work dir with faces.npz, labels.npz> <out>
"""
import bpy, bmesh, sys, os, math
import numpy as np
from mathutils import Vector, Matrix
from mathutils.kdtree import KDTree

a = sys.argv[sys.argv.index("--") + 1:]
src, work, out = a[0], os.path.abspath(a[1]), os.path.abspath(a[2])
os.makedirs(out, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ob = next(o for o in bpy.context.scene.objects if o.type == "MESH")
bpy.context.view_layer.objects.active = ob; ob.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = ob.data
# the same frame as dump.py (height 2.385, feet on z = 0, centred), so label2.py's places hold
co = np.array([v.co[:] for v in me.vertices])
mn, mx = co.min(0), co.max(0)
s = 2.385 / (mx[2] - mn[2])
c = Vector(((mn[0] + mx[0]) / 2, (mn[1] + mx[1]) / 2, mn[2]))
me.transform(Matrix.Scale(s, 4) @ Matrix.Translation(-c))
# the scan comes in pieces cut along its texture seams, their edge vertices a hair apart: welded first
# (the UVs stay per corner), or the decimation pulls the pieces apart into dark cracks
bm = bmesh.new(); bm.from_mesh(me)
nb0 = sum(1 for e in bm.edges if e.is_boundary)
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.002)
print("open edges", nb0, "->", sum(1 for e in bm.edges if e.is_boundary))
bm.to_mesh(me); bm.free(); me.update()
d = ob.modifiers.new("dec", "DECIMATE"); d.ratio = 0.25
bpy.ops.object.modifier_apply(modifier="dec")
print("faces", len(me.polygons))

# the hanging lump and the scan's low bun pressed onto the skull (prep.py's ellipsoid and rule)
SKULL_C = Vector((0.0, -0.107, 1.752)); SKULL_R = Vector((0.438, 0.456, 0.389))
OLD_BUN = Vector((0.0, 0.43, 2.135))
pressed = 0
for v in me.vertices:
    p = v.co
    lump = abs(p.x) < 0.3 and 1.35 < p.z < 2.05 and p.y > 0.2
    if not (lump or (p - OLD_BUN).length < 0.36):
        continue
    q = Vector(((p.x - SKULL_C.x) / SKULL_R.x, (p.y - SKULL_C.y) / SKULL_R.y, (p.z - SKULL_C.z) / SKULL_R.z))
    if q.length > 1.0:
        q = q / q.length
        v.co = Vector((SKULL_C.x + q.x * SKULL_R.x, SKULL_C.y + q.y * SKULL_R.y, SKULL_C.z + q.z * SKULL_R.z))
        pressed += 1
print("pressed onto the skull", pressed)

# the walk's groups (label2.py: 1 / 2 the arms, 3 / 4 the feet) by the nearest labelled face
fz = np.load(os.path.join(work, "faces.npz")); cent = fz["cent"]
G = np.load(os.path.join(work, "labels.npz"))["G"]
kd = KDTree(len(cent))
for i, cc in enumerate(cent):
    kd.insert(cc, i)
kd.balance()
grp = np.zeros(len(me.polygons), np.int32)
for poly in me.polygons:
    _, i, _ = kd.find(poly.center)
    grp[poly.index] = max(0, int(G[i]))
ga = me.attributes.new("grp", "INT", "FACE"); ga.data.foreach_set("value", grp)

# the hair's own colour, read off the texture on the crown, for the new bun
mat = me.materials[0]
img = None
for n in mat.node_tree.nodes:
    if n.type == "BSDF_PRINCIPLED" and n.inputs["Base Color"].links:
        img = n.inputs["Base Color"].links[0].from_node.image
W, H = img.size
px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
uv = me.uv_layers.active.data
samples = []
for poly in me.polygons:
    cc = poly.center
    if cc.z > 1.95 and abs(cc.x) < 0.25 and -0.3 < cc.y < 0.0 and poly.normal.z > 0.7:
        for li in poly.loop_indices:
            u = uv[li].uv
            samples.append(px[min(H - 1, int(u.y * H)), min(W - 1, int(u.x * W)), :3])
hair = np.median(np.array(samples), 0)
print("hair colour (texture values)", np.round(hair, 3), "from", len(samples))
# Image.pixels holds an sRGB picture's values as stored (not made linear): made linear for the material
hair_lin = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in hair]

def flat(name, rgb_lin):
    m = bpy.data.materials.new(name)
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb_lin, 1.0)
    b.inputs["Roughness"].default_value = 0.6; b.inputs["Metallic"].default_value = 0.0
    return m
def lin(c):
    c = c / 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
m_hair = flat("hair", hair_lin)
m_ink = flat("ink", [lin(48), lin(26), lin(32)])
m_band = flat("band", [lin(218), lin(52), lin(56)])
m_white = flat("white", [1.0, 1.0, 1.0])
m_cap = flat("cap", [lin(150), lin(96), lin(150)])
me.materials.append(m_cap)
cap_i = len(me.materials) - 1

def split(group, name):
    bm = bmesh.new(); bm.from_mesh(ob.data)
    gk = bm.faces.layers.int["grp"]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[gk] != group], context="FACES")
    res = bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
    for f in res["faces"]:
        f.material_index = cap_i
    m2 = bpy.data.meshes.new(name); bm.to_mesh(m2); bm.free()
    for mt in ob.data.materials:
        m2.materials.append(mt)
    o2 = bpy.data.objects.new(name, m2); bpy.context.collection.objects.link(o2)
    return o2
body = split(0, "body"); arm_l = split(1, "arm_L_mesh"); arm_r = split(2, "arm_R_mesh")
leg_l = split(3, "leg_L"); leg_r = split(4, "leg_R")
bpy.data.objects.remove(ob)

def ellipsoid(name, center, radii, m, rot=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=16, radius=1.0)
    for v in bm.verts:
        p = Vector((v.co.x * radii[0], v.co.y * radii[1], v.co.z * radii[2]))
        if rot: p = rot @ p
        v.co = p + Vector(center)
    for f in bm.faces: f.smooth = True
    m2 = bpy.data.meshes.new(name); bm.to_mesh(m2); bm.free()
    m2.materials.append(m)
    o2 = bpy.data.objects.new(name, m2); bpy.context.collection.objects.link(o2)
    return o2
# the bun as build.py makes it (the shape the user passed)
BUN_C = Vector((0.0, 0.2, 2.1)); BUN_R = (0.245, 0.235, 0.225)
bun_a = Vector((0.0, math.sin(math.radians(25)), math.cos(math.radians(25))))
bun_rot = bun_a.to_track_quat("Z", "Y").to_matrix()
bun = ellipsoid("bun", BUN_C, BUN_R, m_hair, bun_rot); bun.parent = body
INK_W = 0.02
bun_ink = ellipsoid("bun_ink", BUN_C, tuple(r + INK_W for r in BUN_R), m_ink, bun_rot); bun_ink.parent = body
# the band, measured off the concept: at the bun's foot where it meets the head, high at the front and
# dropping steeply to the back (its three-quarter view), a deep smile from behind (its back view: the
# middle some 35-48 px below the ends over a 62 px half-width); a ring tilted 40 degrees back (the bun
# itself leans 25; level or at the bun's lean it read crooked), a flat ribbon wrapped on the bun
TILT = math.radians(40)
band_n = Vector((0.0, math.sin(TILT), math.cos(TILT)))
band_c = BUN_C - band_n * 0.1       # moved up the bun below until the band clears the head's hair
e1 = Vector((1.0, 0.0, 0.0)); e2 = band_n.cross(e1).normalized()     # e2 points to the front, up
inv = bun_rot.transposed()
def on_bun(ang):
    d = e1 * math.cos(ang) + e2 * math.sin(ang)
    lo, hi = 0.0, 0.6
    for _ in range(40):
        r = (lo + hi) / 2
        p = inv @ (band_c + d * r - BUN_C)
        if (p.x / BUN_R[0]) ** 2 + (p.y / BUN_R[1]) ** 2 + (p.z / BUN_R[2]) ** 2 > 1: hi = r
        else: lo = r
    return band_c + d * lo, d
from mathutils.bvhtree import BVHTree
_head_bvh = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
def _under_hair(pt):
    loc, nor, _, _ = _head_bvh.find_nearest(pt)
    return loc is not None and (pt - loc).dot(nor) < 0
for drop in [0.1 - 0.005 * i for i in range(15)]:
    band_c = BUN_C - band_n * drop
    # only the back half counts: the front of the ring runs into the crown, as the concept's does
    hidden = sum(_under_hair(on_bun(2 * math.pi * i / 64)[0] + on_bun(2 * math.pi * i / 64)[1] * 0.022)
                 for i in range(64) if math.sin(2 * math.pi * i / 64) < -0.2)
    print("  drop", round(drop, 3), "back points under the hair", hidden)
    if hidden == 0:
        break
print("band at", round(drop, 3), "below the bun's centre;", hidden, "back points under the hair")
N_SEG, N_SEC = 64, 10
HALF_W, HALF_H = 0.03, 0.05       # the concept's band is a broad ribbon (thin, it broke into dashes at 96 x 128)
bm = bmesh.new(); rings = []
for i in range(N_SEG):
    ang = 2 * math.pi * i / N_SEG
    p, d = on_bun(ang)
    ring_v = [bm.verts.new(p + d * (INK_W + HALF_W * math.cos(2 * math.pi * k / N_SEC)) + band_n * (HALF_H * math.sin(2 * math.pi * k / N_SEC)))
              for k in range(N_SEC)]
    rings.append(ring_v)
for i in range(N_SEG):
    r0, r1 = rings[i], rings[(i + 1) % N_SEG]
    for k in range(N_SEC):
        f = bm.faces.new((r0[k], r1[k], r1[(k + 1) % N_SEC], r0[(k + 1) % N_SEC])); f.smooth = True
bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
bm_me = bpy.data.meshes.new("bun_band"); bm.to_mesh(bm_me); bm.free()
bm_me.materials.append(m_band)
ring = bpy.data.objects.new("bun_band", bm_me); bpy.context.collection.objects.link(ring); ring.parent = body
# the flower on the band at her left (+x), facing out from it; pushed out along that until no petal
# point is inside the head's hair or the bun (it sank into the hair before)
from mathutils.bvhtree import BVHTree
dg = bpy.context.evaluated_depsgraph_get()
head_bvh = BVHTree.FromObject(body, dg)
FL = 1.3          # the flower's size: the user found it a little small (petals 7 cm, 16 cm across them)
fang = math.radians(-20)
fp, fd = on_bun(fang)
# the flower faces between the band's outward line and the head's own outward normal there, so it sits
# on the round where bun and head meet rather than standing square off the bun into the hair
_l, _hn, _, _ = head_bvh.find_nearest(fp)
f_norm = (fd + _hn).normalized() if _l is not None else fd
f_rot = f_norm.to_track_quat("Z", "Y").to_matrix()
def in_bun(pt, margin=0.008):
    q = inv @ (pt - BUN_C)
    return (q.x / (BUN_R[0] + margin)) ** 2 + (q.y / (BUN_R[1] + margin)) ** 2 + (q.z / (BUN_R[2] + margin)) ** 2 < 1
# the flower is moved out along the band's outward line until no part of it (each petal's rim and back,
# sampled every 30 degrees) is in the bun; bent petals against the bun came out crumpled. Where it still
# meets the head's hair below, the petals are bent over it after
push = 0.0
while push < 0.2:
    fc = fp + fd * (INK_W + HALF_W) + f_norm * (0.012 + push)
    pts = []
    for k in range(5):
        ang = 2 * math.pi * k / 5 + 0.3
        cpt = fc + f_rot @ Vector((math.cos(ang) * 0.062 * FL, math.sin(ang) * 0.062 * FL, 0))
        for j in range(12):
            b_ = 2 * math.pi * j / 12
            for zz in (-0.024 * FL, 0.0):
                pts.append(cpt + f_rot @ Vector((math.cos(b_) * 0.054 * FL, math.sin(b_) * 0.054 * FL, zz)))
        pts.append(cpt + f_rot @ Vector((0, 0, -0.024 * FL)))
    # and the flower's middle (its heart and every petal's root) clear of the head's hair too
    core = [fc + f_rot @ Vector((math.cos(2 * math.pi * k / 5 + 0.3) * 0.03 * FL, math.sin(2 * math.pi * k / 5 + 0.3) * 0.03 * FL, zz))
            for k in range(5) for zz in (-0.024 * FL, 0.0)]
    _hb = head_bvh
    if not any(in_bun(pt, 0.01) for pt in core) and not any(
            (lambda r: r[0] is not None and (pt - r[0]).dot(r[1]) < 0.01)(_hb.find_nearest(pt)) for pt in core):
        break
    push += 0.005
print("flower pushed out", round(push, 3))
side_dir = fd
for k in range(5):
    ang = 2 * math.pi * k / 5 + 0.3
    off = f_rot @ Vector((math.cos(ang) * 0.062 * FL, math.sin(ang) * 0.062 * FL, 0))
    pet = ellipsoid("petal", fc + off, (0.054 * FL, 0.054 * FL, 0.024 * FL), m_band, f_rot); pet.parent = body
heart = ellipsoid("heart", fc + side_dir * 0.016 * FL, (0.026 * FL, 0.026 * FL, 0.014 * FL), m_white, f_rot); heart.parent = body
# where a petal still meets the head's hair below (or the bun beside it), it is tipped out over the head's round, turning
# about its root by the flower's heart like a petal opening, in 2-degree steps until none of it is in
# the hair (pressed onto the lumpy hair vertex by vertex, the petals came out ruffled)
fn = f_rot.col[2].normalized()
def _in_hair(pt, margin=0.0):
    loc, nor, _, _ = head_bvh.find_nearest(pt)
    return loc is not None and (pt - loc).dot(nor) < margin
tipped = []
for o_ in [o for o in body.children if o.name.startswith("petal")]:
    vs = o_.data.vertices
    base = [v.co.copy() for v in vs]
    mid = sum(base, Vector()) / len(base)
    radial = (mid - fc) - fn * (mid - fc).dot(fn); radial.normalize()
    hinge = fc + radial * 0.02 * FL
    axis = fn.cross(radial).normalized()         # turning about it by +a lifts the petal's tip along fn
    a_ = 0
    while a_ <= 50:
        R_ = Matrix.Rotation(math.radians(-a_), 3, axis)
        pts = [hinge + R_ @ (p - hinge) for p in base]
        if not any(_in_hair(p, 0.004) or in_bun(p, 0.004) for p in pts):
            break
        a_ += 2
    if a_ > 0:
        if (hinge + Matrix.Rotation(math.radians(-10), 3, axis) @ (mid - hinge) - mid).dot(fn) < 0:
            axis = -axis                         # the sign that lifts it
            a_ = 0
            while a_ <= 50:
                R_ = Matrix.Rotation(math.radians(-a_), 3, axis)
                pts = [hinge + R_ @ (p - hinge) for p in base]
                if not any(_in_hair(p, 0.004) or in_bun(p, 0.004) for p in pts):
                    break
                a_ += 2
        for v, p in zip(vs, pts):
            v.co = p
        o_.data.update()
        tipped.append(a_)
print("petals tipped out (degrees)", tipped)
left = sum(1 for o_ in body.children if o_.name.startswith(("petal", "heart")) for v in o_.data.vertices if _in_hair(v.co) or in_bun(v.co, 0.0))
print("flower vertices inside the hair or the bun", left)
upper = bpy.data.objects.new("upper", None); bpy.context.collection.objects.link(upper)
body.parent = upper
for mesh_ob, nm, side in ((arm_l, "arm_L", 1), (arm_r, "arm_R", -1)):
    piv = bpy.data.objects.new(nm, None); bpy.context.collection.objects.link(piv)
    piv.location = (side * 0.24, -0.28, 1.12)
    piv.parent = upper
    mesh_ob.data.transform(Matrix.Translation(-piv.location))
    mesh_ob.parent = piv
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=os.path.join(out, "fumi.glb"), export_format="GLB", export_yup=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "fumi_orig.blend"))

bun_ink.hide_render = True
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x, scene.render.resolution_y = 720, 900
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w"); scene.world = w
w.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.6
suns = []
for energy, direction in [(2.0, (0.5, 0.65, -0.6)), (0.55, (-0.7, 0.3, -0.3))]:
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = energy
    bpy.context.collection.objects.link(sun)
    suns.append((sun, Vector(direction).normalized()))
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = 2.8
bpy.context.collection.objects.link(cam); scene.camera = cam
target = Vector((0, 0, 1.22))
for name, yw in [("front", 0), ("three_quarter", 40), ("side", 90), ("back", 180)]:
    yv, p = math.radians(yw), math.radians(8)
    cam.location = target + Vector((math.sin(yv) * math.cos(p), -math.cos(yv) * math.cos(p), math.sin(p))) * 10
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    for sun, dvec in suns:
        sun.rotation_euler = dvec.to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(out, "hd_%s.png" % name)
    bpy.ops.render.render(write_still=True)
print("done")
