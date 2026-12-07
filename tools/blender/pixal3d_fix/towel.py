"""Fumi in a bath towel: the scan of her towel design (Pixal3D on build/concepts/villagers/views/
fumi_towel_front.png) under the head of her passed model (build/fumi_orig/fumi.glb: the scan's own head
with orig.py's bun, band and flower), so the face is the same pixels as in her kimono pictures.

- The towel scan is laid over the passed head by its head (the width across the ears, their height,
  the face's front), then its own head and every hair-dark face of it are cut away under the chin.
- Its body is stretched from the feet to the chin to the passed model's own height (head-matched, the
  scan's body came out shorter than her kimono one), so she stands as tall as in her other pictures.
- The arms (bare skin out to the side, under the shoulders) and the legs (under the towel's hem) are
  split off for the walk, as orig.py does: arm_L / arm_R pivots under `upper`, leg_L / leg_R.

  blender -b --factory-startup --python towel.py -- <towel raw.glb> <fumi_orig/fumi.glb> <out dir>
Writes <out>/fumi_towel.glb (for tools/chibi3d_preview.gd) and HD views.
"""
import bpy, bmesh, sys, os, math
import numpy as np
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
src, orig, out = a[0], a[1], os.path.abspath(a[2])
os.makedirs(out, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

# ---- the passed model: its head, bun, band and flower kept, the rest dropped ----
bpy.ops.import_scene.gltf(filepath=orig)
# the middle of its feet: the preview turns a model about it and puts it at the picture's middle, so the
# towel model's feet are given the same middle, or the head lands a part of a pixel off (scattered
# single pixels differ round the eyes and the hair's edge)
def feet_mid(obs):
    bpy.context.view_layer.update()
    c = np.concatenate([np.array([(o.matrix_world @ v.co)[:] for v in o.data.vertices]) for o in obs])
    return Vector((float(c[:, 0].min() + c[:, 0].max()) / 2, float(c[:, 1].min() + c[:, 1].max()) / 2, 0.0))
FEET_O = feet_mid([bpy.data.objects["leg_L"], bpy.data.objects["leg_R"]])
print("passed model's feet middle", tuple(round(v, 4) for v in FEET_O))
keep = {"body", "bun", "bun_band", "bun_ink", "heart"}
for o in list(bpy.context.scene.objects):
    if o.type == "MESH" and not (o.name in keep or o.name.startswith("petal")):
        bpy.data.objects.remove(o)
for o in list(bpy.context.scene.objects):
    if o.type == "EMPTY":
        bpy.data.objects.remove(o)
head = bpy.data.objects["body"]
head.name = "head"
for o in bpy.context.scene.objects:          # every kept part to world space, parented to the head again
    if o.type == "MESH":
        mw = o.matrix_world.copy(); o.parent = None; o.matrix_world = mw
        bpy.context.view_layer.objects.active = o
        o.data.transform(mw); o.matrix_world = Matrix.Identity(4)
for o in bpy.context.scene.objects:
    if o.type == "MESH" and o is not head:
        o.parent = head
ho = np.array([v.co[:] for v in head.data.vertices])

def loose(bm):
    """the vertices and edges a face cut left with no face (they threw the boxes and pivots off)"""
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.delete(bm, geom=[e for e in bm.edges if not e.link_faces], context="EDGES")


def head_marks(co):
    """the width across the ears (z 1.3-1.6 at the scan's frame), the height of the widest slice and
    the face's front (the least y over z 1.6-1.9)"""
    best = (0.0, 0.0)
    for z in np.arange(1.25, 1.65, 0.01):
        m = (co[:, 2] > z) & (co[:, 2] < z + 0.01)
        if m.sum() > 10:
            w = co[m, 0].max() - co[m, 0].min()
            if w > best[0]:
                best = (w, z + 0.005)
    m = (co[:, 2] > 1.6) & (co[:, 2] < 1.9)
    return best[0], best[1], co[m, 1].min()

# the chin: the lowest height where the face's front reaches forward past the neck (the head's y-front
# jumps there), read off the passed model
def chin_of(co):
    prev = None
    for z in np.arange(1.0, 1.4, 0.01):
        m = (co[:, 2] > z) & (co[:, 2] < z + 0.01)
        if m.sum() < 10:
            continue
        f = co[m, 1].min()
        if prev is not None and prev - f > 0.04:
            return z
        prev = f
    return 1.19
w_o, ez_o, fy_o = head_marks(ho)
CHIN = chin_of(ho)
print("passed head: ears %.3f at z %.3f, face front y %.3f, chin z %.3f" % (w_o, ez_o, fy_o, CHIN))
# the passed head below the chin dropped (its kimono collar and neck): the towel scan's neck takes over
# and the kimono's collar round the neck under the chin (purple, its blue over its green: not skin,
# not hair), which would show as a ragged ring over the towel scan's neck
def tex_of(o):
    for mt in o.data.materials:
        for n in mt.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED" and n.inputs["Base Color"].links:
                im = n.inputs["Base Color"].links[0].from_node.image
                return np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], 4), im.size
hpx, (hw, hh) = tex_of(head)
bm = bmesh.new(); bm.from_mesh(head.data)
huv = bm.loops.layers.uv.active
def hcol(f):
    u = sum((l[huv].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
    return hpx[min(hh - 1, max(0, int(u.y * hh))), min(hw - 1, max(0, int(u.x * hw))), :3]
drop = []
for f in bm.faces:
    z = f.calc_center_median().z
    if z < CHIN - 0.03:
        drop.append(f)
    elif z < CHIN + 0.12 and f.material_index == 0:
        c = hcol(f)
        if c[2] > c[1] + 0.03 and c.max() > 0.2:
            drop.append(f)
print("collar faces dropped under the chin", sum(1 for f in drop if f.calc_center_median().z >= CHIN - 0.03))
bmesh.ops.delete(bm, geom=drop, context="FACES")
loose(bm)
bm.to_mesh(head.data); bm.free()

# ---- the towel scan ----
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=src)
ob = next(o for o in bpy.data.objects if o not in before and o.type == "MESH")
for o in bpy.context.selected_objects:
    o.select_set(False)
bpy.context.view_layer.objects.active = ob; ob.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = ob.data
co = np.array([v.co[:] for v in me.vertices])
mn, mx = co.min(0), co.max(0)
s0 = 2.385 / (mx[2] - mn[2])
me.transform(Matrix.Scale(s0, 4) @ Matrix.Translation(-Vector(((mn[0] + mx[0]) / 2, (mn[1] + mx[1]) / 2, mn[2]))))
bm = bmesh.new(); bm.from_mesh(me)
nb0 = sum(1 for e in bm.edges if e.is_boundary)
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.002)
print("open edges", nb0, "->", sum(1 for e in bm.edges if e.is_boundary))
bm.to_mesh(me); bm.free(); me.update()
d = ob.modifiers.new("dec", "DECIMATE"); d.ratio = 0.2
bpy.ops.object.modifier_apply(modifier="dec")
co = np.array([v.co[:] for v in me.vertices])
w_s, ez_s, fy_s = head_marks(co)
s = w_o / w_s
print("towel head: ears %.3f at z %.3f, face front y %.3f -> scale %.3f" % (w_s, ez_s, fy_s, s))
# laid over the passed head
off = Vector((0.0, fy_o - s * fy_s, ez_o - s * ez_s))
me.transform(Matrix.Translation(off) @ Matrix.Scale(s, 4))
feet = off.z
print("towel feet after the head match at z %.3f" % feet)

# the texture, for the hair-dark faces
mat = me.materials[0]
img = None
for n in mat.node_tree.nodes:
    if n.type == "BSDF_PRINCIPLED" and n.inputs["Base Color"].links:
        img = n.inputs["Base Color"].links[0].from_node.image
W, H = img.size
px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
uv = me.uv_layers.active

bm = bmesh.new(); bm.from_mesh(me)
uvl = bm.loops.layers.uv.active
def colour(f):
    u = sum((l[uvl].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
    return px[min(H - 1, max(0, int(u.y * H))), min(W - 1, max(0, int(u.x * W))), :3]
cut = []
for f in bm.faces:
    c = f.calc_center_median()
    if c.z > CHIN + 0.02:
        cut.append(f)
    elif c.z > CHIN - 0.25 and colour(f).max() < 0.22:     # the hair down the nape
        cut.append(f)
bmesh.ops.delete(bm, geom=cut, context="FACES")
loose(bm)
# the body stretched from the feet to the chin: feet back on z = 0, the chin where it was
for v in bm.verts:
    if v.co.z < CHIN:
        v.co.z = (v.co.z - feet) * CHIN / (CHIN - feet)
print("body stretched by %.3f in height" % (CHIN / (CHIN - feet)))

# ---- the walk's groups: legs under the towel's hem, arms out to the side under the shoulders ----
def skin(c):
    return c[0] - c[2] > 0.08          # warm skin against the white towel
bmv = np.array([v.co[:] for v in bm.verts])
# the hem: the lowest height with white towel faces
white_z = [f.calc_center_median().z for f in bm.faces if not skin(colour(f)) and colour(f).min() > 0.55]
HEM = min(white_z) if white_z else 0.3
TOP = max(white_z) if white_z else 1.0
print("towel from z %.3f to %.3f" % (HEM, TOP))
# the arms: skin faces out past the towel's own width at their height, from its top down
def towel_half(z):
    m = [abs(f.calc_center_median().x) for f in bm.faces if abs(f.calc_center_median().z - z) < 0.02
         and not skin(colour(f)) and colour(f).min() > 0.55]
    return max(m) if m else 0.3
halves = {round(z, 2): towel_half(z) for z in np.arange(round(HEM, 2), TOP + 0.02, 0.02)}
def half_at(z):
    k = round(round(z / 0.02) * 0.02, 2)
    return halves.get(k, max(halves.values()))
grp = bm.faces.layers.int.new("grp")
SHOULDER = TOP + 0.02
for f in bm.faces:
    c = f.calc_center_median()
    g = 0
    if abs(c.x) < 0.3 and (c.z < HEM - 0.03 or (c.z < HEM + 0.04 and skin(colour(f)))):
        g = 3 if c.x > 0 else 4     # the towel's own hem left on the body (moved with a leg it showed as specks)
    elif HEM - 0.1 < c.z < SHOULDER and skin(colour(f)) and abs(c.x) > half_at(min(max(c.z, HEM), TOP)) - 0.01:
        g = 1 if c.x > 0 else 2
    f[grp] = g
# the arms' faces kept together: an arm face's neighbours that are skin and out past the torso joined
for _ in range(3):
    add = []
    for f in bm.faces:
        if f[grp] in (1, 2):
            for e in f.edges:
                for f2 in e.link_faces:
                    c2 = f2.calc_center_median()
                    if f2[grp] == 0 and skin(colour(f2)) and c2.z < SHOULDER and abs(c2.x) > 0.2:
                        add.append((f2, f[grp]))
    for f2, g in add:
        f2[grp] = g
# the body's skin brought to the face's tone: the scan painted it pinker. In the pixel pictures (the
# preview's light) the body's lit skin read (248, 168, 153) against the face's (248, 193, 161): each skin
# texel of the scan's texture is scaled by their ratio (matched texture to texture, the face's samples
# took in its blush and shadow and the body came out darker than the face)
gain = np.array([248 / 248, 193 / 168, 161 / 153])
bm.to_mesh(me); bm.free(); me.update()
t = px[..., :3]
mask = (t[..., 0] - t[..., 2] > 0.08) & (t[..., 0] > 0.35)
t[mask] = np.clip(t[mask] * gain, 0.0, 1.0)
px[..., :3] = t
# into a new image (the scan's own is packed, and written to it the glTF export kept its packed bytes)
toned = bpy.data.images.new("towel_tex", W, H, alpha=True)
toned.colorspace_settings.name = img.colorspace_settings.name
toned.pixels.foreach_set(px.ravel())
toned.filepath_raw = os.path.join(out, "towel_tex.png"); toned.file_format = "PNG"; toned.save()
for n in mat.node_tree.nodes:
    if n.type == "TEX_IMAGE" and n.image == img:
        n.image = toned
print("skin texels toned", int(mask.sum()))
cap = bpy.data.materials.new("cap")
cap.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.95, 0.66, 0.55, 1.0)
me.materials.append(cap)
cap_i = len(me.materials) - 1

def split(group, name):
    bm = bmesh.new(); bm.from_mesh(ob.data)
    gk = bm.faces.layers.int["grp"]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[gk] != group], context="FACES")
    loose(bm)
    res = bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
    for f in res["faces"]:
        f.material_index = cap_i
    print(name, "faces", len(bm.faces))
    m2 = bpy.data.meshes.new(name); bm.to_mesh(m2); bm.free()
    for mt in ob.data.materials:
        m2.materials.append(mt)
    o2 = bpy.data.objects.new(name, m2); bpy.context.collection.objects.link(o2)
    return o2
torso = split(0, "torso"); arm_l = split(1, "arm_L_mesh"); arm_r = split(2, "arm_R_mesh")
leg_l = split(3, "leg_L"); leg_r = split(4, "leg_R")
bpy.data.objects.remove(ob)

shift = FEET_O - feet_mid([leg_l, leg_r])
for o in (torso, arm_l, arm_r, leg_l, leg_r):
    o.data.transform(Matrix.Translation(shift))
print("towel body moved by", tuple(round(v, 4) for v in shift), "so its feet share the middle")
upper = bpy.data.objects.new("upper", None); bpy.context.collection.objects.link(upper)
head.parent = upper; torso.parent = upper
for mesh_ob, nm, side in ((arm_l, "arm_L", 1), (arm_r, "arm_R", -1)):
    ac = np.array([v.co[:] for v in mesh_ob.data.vertices])
    top = ac[ac[:, 2] > ac[:, 2].max() - 0.06]
    piv = bpy.data.objects.new(nm, None); bpy.context.collection.objects.link(piv)
    piv.location = (float(top[:, 0].mean()), float(top[:, 1].mean()), float(ac[:, 2].max() - 0.04))
    print(nm, "pivot", tuple(round(v, 3) for v in piv.location))
    piv.parent = upper
    mesh_ob.data.transform(Matrix.Translation(-piv.location))
    mesh_ob.location = (0, 0, 0)
    mesh_ob.parent = piv
bpy.context.view_layer.update()
co_all = np.concatenate([np.array([(o.matrix_world @ v.co)[:] for v in o.data.vertices])
                         for o in bpy.context.scene.objects if o.type == "MESH" and not o.name.startswith("bun_ink")])
print("model z %.3f..%.3f" % (co_all[:, 2].min(), co_all[:, 2].max()))
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=os.path.join(out, "fumi_towel.glb"), export_format="GLB", export_yup=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "fumi_towel.blend"))

# ---- HD views ----
bpy.data.objects["bun_ink"].hide_render = True
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x, scene.render.resolution_y = 600, 760
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w"); scene.world = w
w.node_tree.nodes.get("Background").inputs["Strength"].default_value = 1.0
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 2.0
bpy.context.collection.objects.link(sun)
sun.rotation_euler = Vector((0.5, 0.65, -0.6)).to_track_quat("-Z", "Y").to_euler()
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = 2.6
bpy.context.collection.objects.link(cam); scene.camera = cam
t = Vector((0, 0, 1.2))
for name, yw in [("front", 0), ("tq", 40), ("side", 90), ("back", 180)]:
    yv = math.radians(yw)
    cam.location = t + Vector((math.sin(yv), -math.cos(yv), 0.1)) * 10
    cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(out, "hd_%s.png" % name)
    bpy.ops.render.render(write_still=True)
print("done")
