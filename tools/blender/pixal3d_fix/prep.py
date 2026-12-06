"""Stage 3a: the Pixal3D Fumi's shape made ready for its painted texture. Opens dec.blend (dump.py),
drops the faces label2.py marks (the hanging lump, the scan's bun), smooths the scan's bumps, lifts the
bangs' edge, smooths the lumps round the eyes, unwraps it, and bakes each texel's place on the mesh as
it was before any of that moved it (the place label2.py's labels and tex.py's shapes are measured in).
Writes stage_a.blend and texpos.npy (H x W x 3, NaN where no face) for tex.py."""
import bpy, bmesh, sys, os, math, mathutils
import mathutils.kdtree
from mathutils import Vector
import numpy as np
a = sys.argv[sys.argv.index("--")+1:]
work = os.path.abspath(a[0])
TEX = 2048
OFF = 5.0      # added to the baked places so an empty texel (0) is told apart
bpy.ops.wm.open_mainfile(filepath=os.path.join(work, "dec.blend"))
lab = np.load(os.path.join(work, "labels.npz")); L, G = lab["L"], lab["G"]
ob = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
me = ob.data
me.materials.clear()
while me.uv_layers:
    me.uv_layers.remove(me.uv_layers[0])
bpy.context.view_layer.objects.active = ob; ob.select_set(True)
fl = me.attributes.new("lab", "INT", "FACE"); fl.data.foreach_set("value", L.astype(np.int32))
gl = me.attributes.new("grp", "INT", "FACE"); gl.data.foreach_set("value", G.astype(np.int32))
co = np.array([v.co[:] for v in me.vertices], np.float32)
orig = me.attributes.new("orig", "FLOAT_COLOR", "POINT")
orig.data.foreach_set("color", np.hstack([co + OFF, np.ones((len(co), 1), np.float32)]).ravel())
# the lump of hair hanging down the back of the head and the scan's bun (low on the back; build.py makes
# a new one on the crown) pressed onto the skull: an ellipsoid fitted to the back of the scan's head
# (least squares over its hair round them, label2.py's frame), every vertex of theirs outside it moved
# in along the line to its centre
SKULL_C = Vector((0.0, -0.107, 1.752)); SKULL_R = Vector((0.438, 0.456, 0.389))
OLD_BUN = Vector((0.0, 0.43, 2.135))
pressed = 0
for v in me.vertices:
    c = v.co
    lump = abs(c.x) < 0.3 and 1.35 < c.z < 2.05 and c.y > 0.2
    if not (lump or (c - OLD_BUN).length < 0.36):
        continue
    q = Vector(((c.x - SKULL_C.x) / SKULL_R.x, (c.y - SKULL_C.y) / SKULL_R.y, (c.z - SKULL_C.z) / SKULL_R.z))
    if q.length > 1.0:
        q = q / q.length
        v.co = Vector((SKULL_C.x + q.x * SKULL_R.x, SKULL_C.y + q.y * SKULL_R.y, SKULL_C.z + q.z * SKULL_R.z))
        pressed += 1
print("pressed onto the skull", pressed)
# the scan is a hollow shell with two walls, the outer facing out and an inner one facing in; the inner
# wall pokes through once the shape is smoothed, so it goes: a face whose every ray (eight, round its
# normal, from just off it) hits the model again looks onto the hollow, not the world
from mathutils import Vector
from mathutils.bvhtree import BVHTree
bvh = BVHTree.FromObject(ob, bpy.context.evaluated_depsgraph_get())
rng = np.random.default_rng(3)
dirs = rng.normal(size=(8, 3)); dirs /= np.linalg.norm(dirs, axis=1, keepdims=True)
gv = np.zeros(len(me.polygons), np.int32); me.attributes["grp"].data.foreach_get("value", gv)
inner = 0
for p in me.polygons:
    n = p.normal
    start = p.center + n * 0.003
    seen = False
    for dv in dirs:
        dv = Vector(dv)
        if dv.dot(n) < 0:
            dv = -dv
        dv = (dv + n).normalized()
        if bvh.ray_cast(start, dv, 10.0)[0] is None:
            seen = True
            break
    if not seen:
        gv[p.index] = -1; inner += 1
me.attributes["grp"].data.foreach_set("value", gv)
print("inner wall faces", inner, "of", len(me.polygons))
bm = bmesh.new(); bm.from_mesh(me)
gk = bm.faces.layers.int["grp"]
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[gk] == -1], context="FACES")
# the scan comes as pieces cut along its texture seams (its seam vertices a hair apart, so 78 000 open
# edges): welded, or smoothing pulls the pieces apart into see-through cracks
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.004)
# and the small holes left (cracks the eye sees through as black flecks) closed
filled = bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=16)["faces"]
bmesh.ops.triangulate(bm, faces=filled)
print("open edges after the weld", sum(1 for e in bm.edges if e.is_boundary), "holes closed", len(filled))
bm.to_mesh(me); bm.free()
bpy.context.view_layer.objects.active = ob; ob.select_set(True)
# the scan's small bumps smoothed off, so the two flat tones do not freckle
sm = ob.modifiers.new("smooth", "SMOOTH"); sm.factor = 0.5; sm.iterations = 6
bpy.ops.object.modifier_apply(modifier="smooth")
def s01(a, b, t):
    t = min(1.0, max(0.0, (t - a) / (b - a))); return t * t * (3 - 2 * t)
def s01v(a, b, t):
    t = np.clip((np.asarray(t) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)
# the bangs' lower edge lifted: the game's camera looks down 30 degrees, and the scan's bangs, low and
# jutting, covered the top of the eyes; the forehead under them stretches up with them
for v in me.vertices:
    c = v.co
    if c.y < -0.42 and abs(c.x) < 0.44 and 1.56 < c.z < 1.86:
        k = s01(1.86, 1.66, c.z) if c.z > 1.66 else s01(1.56, 1.62, c.z)
        c.z += 0.05 * k
# the face below the bangs smoothed hard: the scan sculpted eye sockets and eyeballs as lumps, and the
# painted eyes sit on a smooth face
vg = ob.vertex_groups.new(name="face")
for v in me.vertices:
    c = v.co
    top = s01(1.72, 1.66, c.z) * s01(-0.70, -0.665, c.y) if c.z > 1.6 else 1.0
    w = s01(-0.3, -0.45, c.y) * s01(1.28, 1.36, c.z) * top * s01(0.4, 0.3, abs(c.x))
    if w > 0:
        vg.add([v.index], w, "REPLACE")
sm = ob.modifiers.new("face", "SMOOTH"); sm.factor = 1.0; sm.iterations = 30; sm.vertex_group = "face"
bpy.ops.object.modifier_apply(modifier="face")
# the bangs as in the concept: the one swept lock, the forehead open beneath it (the scan had a level
# fringe right across under the lock), and the side hair framing the face down past the temples on both sides. The face's front is fitted as a smooth surface (its depth y over u = x - FACE_CX and z,
# least squares on the face between the eyes' level and the old fringe) and every vertex of the hair in
# front of it below the lock's new edge (BANG_EDGE, z over u, read off the concept's front view at its
# eyes' scale, along the scan's own lock) is laid back onto it, eased over its last centimetre
FACE_CX = 0.02
BANG_EDGE = ([-0.56, -0.52, -0.5, -0.47, -0.445, -0.435, -0.42, -0.4, -0.38, -0.36, -0.34, -0.32, -0.3, -0.28, -0.26, -0.24, -0.22, -0.2, -0.18, -0.16, -0.14, -0.12, -0.1, -0.08, -0.06, -0.04, -0.02, 0.0, 0.02, 0.04, 0.06, 0.08, 0.1, 0.12, 0.14, 0.16, 0.18, 0.2, 0.246, 0.28, 0.313, 0.347, 0.38, 0.389, 0.396, 0.41, 0.42, 0.434, 0.445, 0.46], [1.6, 1.59, 1.58, 1.57, 1.565, 1.565, 1.5699, 1.5844, 1.5972, 1.6084, 1.6181, 1.6265, 1.6337, 1.64, 1.6454, 1.6501, 1.6542, 1.6579, 1.6615, 1.6649, 1.6684, 1.6721, 1.6762, 1.6808, 1.6861, 1.6922, 1.6993, 1.7075, 1.717, 1.728, 1.7406, 1.7549, 1.7711, 1.7893, 1.8098, 1.8326, 1.8579, 1.8859, 1.831, 1.774, 1.716, 1.658, 1.589, 1.55, 1.53, 1.52, 1.52, 1.52, 1.52, 1.52])
vco = np.array([v.co[:] for v in me.vertices]); vn = np.array([v.normal[:] for v in me.vertices])
fu = vco[:, 0] - FACE_CX
sk = (vco[:, 2] > 1.36) & (vco[:, 2] < 1.6) & (np.abs(fu) < 0.3) & (vn[:, 1] < -0.5) & (vco[:, 1] < -0.4)
def face_terms(uu, zz):
    return np.c_[np.ones(len(uu)), uu ** 2, zz - 1.5, (zz - 1.5) ** 2, uu]
coef, *_ = np.linalg.lstsq(face_terms(fu[sk], vco[sk, 2]), vco[sk, 1], rcond=None)
np.save(os.path.join(work, "face_fit.npy"), coef)
face_y = face_terms(fu, vco[:, 2]) @ coef
edge = np.interp(fu, *BANG_EDGE)
below = edge - vco[:, 2]                                   # how far under the lock's edge
laid = (vco[:, 1] < face_y - 0.004) & (np.abs(fu) < 0.46) & (vco[:, 2] > 1.5) & (below > 0) & (vco[:, 1] < -0.2)
w = np.clip(below / 0.012, 0, 1)
w = w * w * (3 - 2 * w)
newy = np.where(laid, vco[:, 1] + (face_y - vco[:, 1]) * w, vco[:, 1])
for v, yy in zip(me.vertices, newy):
    v.co.y = yy
print("bangs reshaped: vertices laid onto the forehead", int(laid.sum()))
# the lock's front rebuilt as one smooth, thick shape (the scan's fringe under it was lumpy, and where
# the new edge runs lower than the scan's lock the hair lay flat on the forehead and read as a smear):
# how far each vertex stands in front of the face surface is replaced, over the lock's front, by a
# smooth fit of the upper lock's own stand-off (u and z, second order) times a rounded lip that rises
# from the face at the lock's edge over 4 cm, so the colour's edge (the same BANG_EDGE) and the
# shape's edge are one clean line
# the scan is coarse there after the decimation (a few hundred vertices over the whole lock), too few for
# a smooth lip: the front of the head is cut finer first (each edge in three)
bm = bmesh.new(); bm.from_mesh(me)
def _front(co):
    return abs(co.x - FACE_CX) < 0.52 and 1.32 < co.z < 2.0 and co.y < -0.1
es = [e for e in bm.edges if _front(e.verts[0].co) and _front(e.verts[1].co)]
bmesh.ops.subdivide_edges(bm, edges=es, cuts=2, use_grid_fill=True)
bmesh.ops.triangulate(bm, faces=bm.faces[:])
bm.to_mesh(me); bm.free(); me.update()
print("lock cut finer", len(es), "edges")
vco = np.array([v.co[:] for v in me.vertices]); vn = np.array([v.normal[:] for v in me.vertices])
fu = vco[:, 0] - FACE_CX
edge = np.interp(fu, *BANG_EDGE)
face_y = face_terms(fu, vco[:, 2]) @ coef
d = vco[:, 2] - edge
# the lock's outer skin laid on one smooth dome: an ellipsoid fitted to the hair's outer surface (the
# front-most vertex of each direction from the skull's centre, over the crown, the sides and the upper
# lock; not the face, the ears or the lock's lumpy lower band), so the lock is part of the same smooth
# head of hair as in the concept, meeting the crown without a crease; at its edge it rolls down onto
# the face in a round lip over 5 cm. Each vertex moves along its ray from the dome's centre, never
# folding; the vertices under the outer skin are kept inside it
SC = np.array(SKULL_C[:])
rel = vco - SC; rad = np.linalg.norm(rel, axis=1); dirn = rel / rad[:, None]
az = np.floor((np.arctan2(dirn[:, 0], -dirn[:, 1]) + np.pi) / 0.03).astype(np.int64)
el = np.floor((np.arcsin(np.clip(dirn[:, 2], -1, 1)) + np.pi / 2) / 0.03).astype(np.int64)
key = az * 1000 + el
order = np.argsort(key); ks = key[order]
first = np.r_[True, ks[1:] != ks[:-1]]
gid = np.cumsum(first) - 1
maxr = np.maximum.reduceat(rad[order], np.where(first)[0])
outer = np.zeros(len(vco), bool); outer[order] = rad[order] > maxr[gid] - 0.02
fitm = outer & (vco[:, 2] > 1.62) & ~((vco[:, 1] < -0.35) & (d < 0.1)) & ~((np.abs(fu) > 0.38) & (vco[:, 2] < 1.72))
X = vco[fitm]
A = np.c_[X[:, 0] ** 2, X[:, 1] ** 2, X[:, 2] ** 2, X[:, 0], X[:, 1], X[:, 2]]
q, *_ = np.linalg.lstsq(A, np.ones(len(X)), rcond=None)
EC = -q[3:] / (2 * q[:3]); k = 1 + (q[3:] ** 2 / (4 * q[:3])).sum(); ER = np.sqrt(k / q[:3])
print("lock dome centre", np.round(EC, 3), "radii", np.round(ER, 3))
rel = vco - EC; t_e = 1 / np.sqrt(((rel / ER) ** 2).sum(1))
on_dome = EC + rel * t_e[:, None]
on_face = np.c_[vco[:, 0], face_y, vco[:, 2]]
t = np.clip(d / 0.05, 0, 1); lip = np.sqrt(1 - (1 - t) ** 2)
target = on_face + (on_dome - on_face) * lip[:, None]
ear = np.zeros(len(vco), bool)
earw = s01v(0.30, 0.38, np.abs(vco[:, 0])) * s01v(1.66, 1.60, vco[:, 2]) * s01v(-0.32, -0.26, vco[:, 1])   # the ears themselves (y -0.25..-0.09, z 1.34..1.58)
zone = (d > -0.03) & (np.abs(fu) < 0.56) & (vco[:, 1] < SC[1]) & (vco[:, 2] < EC[2] + 0.8 * ER[2]) & ~ear
# the outer skin here: near the outermost of its direction, or facing outward (the walls of the scan's
# crease along the top of the lock and its pits); the lock's underside faces in and is pushed in
vnn = np.array([v.normal[:] for v in me.vertices])
outer = outer | ((rad > maxr[gid[np.argsort(order)]] - 0.06) & ((vnn * dirn).sum(1) > 0.2))
blend = s01v(0.56, 0.48, np.abs(fu)) * s01v(SC[1], SC[1] - 0.15, vco[:, 1])
blend = np.where(zone, blend * (1 - earw), 0.0)
new = vco.copy()
o = outer & (blend > 0)
new[o] = vco[o] + (target[o] - vco[o]) * blend[o, None]
# the rest pushed in under the new skin, along the same rays
i = ~outer & (blend > 0)
rt = np.linalg.norm(target - EC, axis=1); ri = np.linalg.norm(vco - EC, axis=1)
deep = i & (ri > rt - 0.012)
new[deep] = EC + (vco[deep] - EC) * ((rt[deep] - 0.012) / ri[deep])[:, None]
for v, c in zip(me.vertices, new):
    v.co = Vector(c)
print("lock rebuilt", int(o.sum()), "outer moved,", int(deep.sum()), "pushed in")
# the scan's open seams under its old fringe (hidden by it before) now lie open on the forehead and the
# lock's lip, and show the inside of the head as dark specks: every hole at the front of the head closed
bm = bmesh.new(); bm.from_mesh(me)
def _fr(co):
    return co.z > 1.28                 # the whole head (its sides showed the inside through seams too)
be = [e for e in bm.edges if e.is_boundary and (_fr(e.verts[0].co) or _fr(e.verts[1].co))]
nb0 = len(be)
# a seam is two open edges side by side: welded first (1.2 cm), then what is left filled
bv = list({v for e in be for v in e.verts})
bmesh.ops.remove_doubles(bm, verts=bv, dist=0.012)
be = [e for e in bm.edges if e.is_boundary]
fill = bmesh.ops.holes_fill(bm, edges=be, sides=400)["faces"]
bmesh.ops.triangulate(bm, faces=fill)
left = sum(1 for e in bm.edges if e.is_boundary and _fr(e.verts[0].co))
bm.to_mesh(me); bm.free(); me.update()
print("front holes: open edges", nb0, "filled", len(fill), "left open", left)
# the lock itself smoothed hard into one clay-smooth sweep (the scan's front hair is lumpy, with a rough
# fringe under the lock); its edge rounds softly onto the forehead
vg = ob.vertex_groups.new(name="lock")
for v, f_u, e in zip(me.vertices, fu, edge):
    c = v.co
    if c.y < -0.2 and c.z > e - 0.04 and c.z < 2.02 and abs(f_u) < 0.5:
        w = s01(2.02, 1.92, c.z) * s01(0.5, 0.42, abs(f_u))
        if w > 0:
            vg.add([v.index], w, "REPLACE")
sm = ob.modifiers.new("lock", "SMOOTH"); sm.factor = 1.0; sm.iterations = 40; sm.vertex_group = "lock"
bpy.ops.object.modifier_apply(modifier="lock")
# the temples and the sides of the head round the ears smoothed too (the scan's fringe left crumbs and
# a ragged lip there); the ears themselves kept as they are
vg2 = ob.vertex_groups.new(name="temple")
for v in me.vertices:
    c = v.co; ax = abs(c.x - FACE_CX)
    if 0.28 < ax < 0.6 and 1.38 < c.z < 1.85 and c.y < 0.0:
        w = s01(0.28, 0.36, ax) * s01(1.38, 1.44, c.z) * s01(1.85, 1.78, c.z) * s01(0.0, -0.06, c.y)
        ear_k = s01(0.38, 0.44, abs(c.x)) * s01(1.64, 1.58, c.z) * s01(-0.33, -0.27, c.y)
        w *= 1 - ear_k
        if w > 0:
            vg2.add([v.index], w, "REPLACE")
sm = ob.modifiers.new("temple", "SMOOTH"); sm.factor = 1.0; sm.iterations = 30; sm.vertex_group = "temple"
bpy.ops.object.modifier_apply(modifier="temple")
for p in me.polygons:
    p.use_smooth = True
# unwrap on a copy smoothed hard (the same faces and loops; on the scan's own little bumps smart UV
# project cut thousands of tiny islands), then the copy's UVs given to the real shape
me.uv_layers.new(name="UVMap")
tmp = ob.copy(); tmp.data = me.copy(); bpy.context.collection.objects.link(tmp)
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active = tmp; tmp.select_set(True)
sm = tmp.modifiers.new("soft", "SMOOTH"); sm.factor = 1.0; sm.iterations = 80
bpy.ops.object.modifier_apply(modifier="soft")
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(70), island_margin=0.004)
bpy.ops.object.mode_set(mode="OBJECT")
uvs = np.zeros(len(tmp.data.loops) * 2, np.float32)
tmp.data.uv_layers.active.data.foreach_get("uv", uvs)
me.uv_layers.active.data.foreach_set("uv", uvs)
bpy.data.objects.remove(tmp)
bpy.context.view_layer.objects.active = ob; ob.select_set(True)
from bpy_extras import mesh_utils
print("uv islands", len(mesh_utils.mesh_linked_uv_islands(me)))
# bake the original places
img = bpy.data.images.new("texpos", TEX, TEX, alpha=True, float_buffer=True)
img.pixels.foreach_set(np.zeros(TEX * TEX * 4, np.float32))
mat = bpy.data.materials.new("bakepos"); mat.use_nodes = True
nt = mat.node_tree; nt.nodes.clear()
at = nt.nodes.new("ShaderNodeAttribute"); at.attribute_name = "orig"; at.attribute_type = "GEOMETRY"
em = nt.nodes.new("ShaderNodeEmission"); outn = nt.nodes.new("ShaderNodeOutputMaterial")
nt.links.new(at.outputs["Color"], em.inputs["Color"]); nt.links.new(em.outputs["Emission"], outn.inputs["Surface"])
tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = img; nt.nodes.active = tn
me.materials.append(mat)
scene = bpy.context.scene
scene.render.engine = "CYCLES"; scene.cycles.samples = 1
scene.render.bake.margin = 6
bpy.ops.object.bake(type="EMIT")
px = np.array(img.pixels[:], np.float32).reshape(TEX, TEX, 4)
pos = px[..., :3] - OFF
pos[px[..., :3].sum(-1) < 1.0] = np.nan
np.save(os.path.join(work, "texpos.npy"), pos[::-1].astype(np.float32))   # row 0 = the image's top
# and each texel's surface normal (the scan's own face normals are unreliable: it is two shells, the
# inner one wound inward)
img.pixels.foreach_set(np.zeros(TEX * TEX * 4, np.float32))
geo = nt.nodes.new("ShaderNodeNewGeometry")
add = nt.nodes.new("ShaderNodeVectorMath"); add.operation = "ADD"; add.inputs[1].default_value = (2.0, 2.0, 2.0)
nt.links.new(geo.outputs["Normal"], add.inputs[0]); nt.links.new(add.outputs["Vector"], em.inputs["Color"])
bpy.ops.object.bake(type="EMIT")
px = np.array(img.pixels[:], np.float32).reshape(TEX, TEX, 4)
nrm = px[..., :3] - 2.0
nrm /= np.maximum(np.linalg.norm(nrm, axis=-1, keepdims=True), 1e-6)
np.save(os.path.join(work, "texnor.npy"), nrm[::-1].astype(np.float32))
# and its place now (the face's painted features go where the smoothed face is, not where the scan
# had the lump the smoothing slid away)
img.pixels.foreach_set(np.zeros(TEX * TEX * 4, np.float32))
add2 = nt.nodes.new("ShaderNodeVectorMath"); add2.operation = "ADD"; add2.inputs[1].default_value = (OFF, OFF, OFF)
nt.links.new(geo.outputs["Position"], add2.inputs[0]); nt.links.new(add2.outputs["Vector"], em.inputs["Color"])
bpy.ops.object.bake(type="EMIT")
px = np.array(img.pixels[:], np.float32).reshape(TEX, TEX, 4)
np.save(os.path.join(work, "texcur.npy"), (px[..., :3] - OFF)[::-1].astype(np.float32))
me.materials.clear()
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(work, "stage_a.blend"))
print("baked", int(np.isfinite(pos[..., 0]).sum()), "texels")
