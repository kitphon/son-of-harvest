"""A villager's Pixal3D scan made ready for tools/chibi3d_preview.gd, kept as it came (its own shape and
painted texture: what the user liked in Fumi's, docs/CHIBI3D.md), for any villager after Fumi:

- set to a height (feet on z = 0, centred), the texture seams welded, decimated;
- the walk's parts split off by place and colour, not by a labelling of their own (Fumi's orig.py used
  label2.py's): the arms (the sleeves with the hands) are the faces out past the body's own width at
  their height, between the sleeves' foot and the shoulder; the feet are the faces under the hem;
- `upper` (the bob), arm_L / arm_R pivots at the shoulders, leg_L / leg_R, the cut holes capped.

  blender -b --factory-startup --python scan.py -- <raw.glb> <out dir> <id> [height]

Writes <out>/<id>.glb, <out>/_parts.png (the parts in flat colours, front and side) and HD views.
The height is in the model's units, where Fumi's 2.385 is 121 px in the sprite (her bun included).
"""
import bpy, bmesh, sys, os, math
import numpy as np
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
src, out, ident = a[0], os.path.abspath(a[1]), a[2]
HEIGHT = float(a[3]) if len(a) > 3 else 2.385
os.makedirs(out, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ob = next(o for o in bpy.context.scene.objects if o.type == "MESH")
bpy.context.view_layer.objects.active = ob; ob.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = ob.data
co = np.array([v.co[:] for v in me.vertices])
mn, mx = co.min(0), co.max(0)
me.transform(Matrix.Scale(HEIGHT / (mx[2] - mn[2]), 4) @ Matrix.Translation(-Vector(((mn[0] + mx[0]) / 2, (mn[1] + mx[1]) / 2, mn[2]))))
bm = bmesh.new(); bm.from_mesh(me)
nb0 = sum(1 for e in bm.edges if e.is_boundary)
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.002)
print("open edges", nb0, "->", sum(1 for e in bm.edges if e.is_boundary))
bm.to_mesh(me); bm.free(); me.update()
d = ob.modifiers.new("dec", "DECIMATE"); d.ratio = 0.25
bpy.ops.object.modifier_apply(modifier="dec")
print("faces", len(me.polygons))


def loose(bm):
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.delete(bm, geom=[e for e in bm.edges if not e.link_faces], context="EDGES")


co = np.array([v.co[:] for v in me.vertices])
# the scan turned back about the vertical: Pixal3D's figure can come out turned a little from its
# picture's (Sayo's about 25 degrees toward her right, so the game's "down" picture looked straight at
# the viewer); YAW degrees about z, positive turning her to her left, picked by eye against Fumi's
YAW = float(os.environ.get("YAW", "0"))
if YAW:
    me.transform(Matrix.Rotation(math.radians(YAW), 4, "Z"))
    co = np.array([v.co[:] for v in me.vertices])
    print("turned by", YAW)
# centred on the body itself (the slice of its lower clothes, z 0.3-0.6), not on the whole box: a flower
# or hairpin on one side moved the middle off the body, and the feet and arms split unevenly
m = (co[:, 2] > 0.3) & (co[:, 2] < 0.6)
mid = Vector((float(co[m, 0].min() + co[m, 0].max()) / 2, float(co[m, 1].min() + co[m, 1].max()) / 2, 0.0))
me.transform(Matrix.Translation(-mid))
print("centred on the body by", tuple(round(v, 3) for v in mid))
co = np.array([v.co[:] for v in me.vertices])
cent = np.array([p.center[:] for p in me.polygons])
# the width profile: the half-width of the faces near the middle line (|y - the body's middle| small),
# slice by slice; the body's own width is the narrowest the figure gets in its middle part
def half_widths(c, step=0.02):
    out_ = {}
    for z in np.arange(0.0, HEIGHT, step):
        m = (c[:, 2] >= z) & (c[:, 2] < z + step)
        if m.sum() > 5:
            out_[round(z, 2)] = (np.abs(c[m, 0]).max(), m.sum())
    return out_
prof = half_widths(cent)
for z in sorted(prof):
    if round(z * 50) % 5 == 0:
        print("z %.2f half-width %.3f" % (z, prof[z][0]))
# the arms: the sleeves stand out from the body's sides. A face is an arm's when there is empty space
# between it and the body at its height: looked for along x, row by row, as a gap in the faces' x
ARM_TOP = float(os.environ.get("ARM_TOP", "0"))     # set by hand after a first look, if needed
ARM_BOT = float(os.environ.get("ARM_BOT", "0"))
BODY_HALF = float(os.environ.get("BODY_HALF", "0"))
FEET_TOP = float(os.environ.get("FEET_TOP", "0"))
# each face's texture colour (stored sRGB values), for the hair and the clothes
mat = me.materials[0]
img = None
for n in mat.node_tree.nodes:
    if n.type == "BSDF_PRINCIPLED" and n.inputs["Base Color"].links:
        img = n.inputs["Base Color"].links[0].from_node.image
W, H = img.size
px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
uvd = me.uv_layers.active.data
col = np.zeros((len(cent), 3))
for poly in me.polygons:
    u = sum((uvd[li].uv for li in poly.loop_indices), Vector((0, 0))) / poly.loop_total
    col[poly.index] = px[min(H - 1, max(0, int(u.y * H))), min(W - 1, max(0, int(u.x * W))), :3]
dark = col.max(1) < 0.25                                  # hair
CLOTH = os.environ.get("HEM_COLOUR", "")                  # the hem's colour, r,g,b in 0..1 (the kimono's)
grp = np.zeros(len(cent), np.int32)
if ARM_TOP > 0 and BODY_HALF > 0:
    # the sleeves and the hands, out past the body's sides, never the hair hanging beside them
    m = (cent[:, 2] > ARM_BOT) & (cent[:, 2] < ARM_TOP) & (np.abs(cent[:, 0]) > BODY_HALF) & ~dark
    grp[m & (cent[:, 0] > 0)] = 1
    grp[m & (cent[:, 0] < 0)] = 2
if FEET_TOP > 0:
    m = cent[:, 2] < FEET_TOP
    if CLOTH:
        # the kimono's own hem stays on the body (moved with a foot it showed as specks: Fumi's towel)
        c = np.array([float(v) for v in CLOTH.split(",")])
        m &= np.linalg.norm(col - c, axis=1) > 0.22
    fx = float(np.median(cent[m, 0])) if m.any() else 0.0    # between the feet
    grp[m & (cent[:, 0] > fx)] = 3
    grp[m & (cent[:, 0] <= fx)] = 4
print("parts", np.bincount(grp, minlength=5).tolist())
ga = me.attributes.new("grp", "INT", "FACE"); ga.data.foreach_set("value", grp)
cap = bpy.data.materials.new("cap")
# the caps over the cut holes show where an arm swings off the body: in the clothes' own colour (a
# test mauve showed as pale streaks down the sleeves); HEM_COLOUR is stored sRGB, made linear here
_cc = [float(v) for v in os.environ.get("HEM_COLOUR", "0.6,0.35,0.45").split(",")]
_cc = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in _cc]
cap.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*_cc, 1.0)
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
    m2 = bpy.data.meshes.new(name); bm.to_mesh(m2); bm.free()
    for mt in ob.data.materials:
        m2.materials.append(mt)
    o2 = bpy.data.objects.new(name, m2); bpy.context.collection.objects.link(o2)
    return o2
body = split(0, "body"); arm_l = split(1, "arm_L_mesh"); arm_r = split(2, "arm_R_mesh")
leg_l = split(3, "leg_L"); leg_r = split(4, "leg_R")
bpy.data.objects.remove(ob)
upper = bpy.data.objects.new("upper", None); bpy.context.collection.objects.link(upper)
body.parent = upper
for mesh_ob, nm in ((arm_l, "arm_L"), (arm_r, "arm_R")):
    piv = bpy.data.objects.new(nm, None); bpy.context.collection.objects.link(piv)
    ac = np.array([v.co[:] for v in mesh_ob.data.vertices]) if len(mesh_ob.data.vertices) else np.zeros((1, 3))
    # the pivot at the shoulder: the arm's inner top (next to the body), at its middle front to back
    top = ac[ac[:, 2] > ac[:, 2].max() - 0.08]
    inner = top[np.argsort(np.abs(top[:, 0]))[: max(1, len(top) // 4)]]
    piv.location = (float(inner[:, 0].mean()), float(ac[:, 1].mean()), float(ac[:, 2].max() - 0.04))
    print(nm, "pivot", tuple(round(v, 3) for v in piv.location))
    piv.parent = upper
    mesh_ob.data.transform(Matrix.Translation(-piv.location))
    mesh_ob.parent = piv
bpy.context.view_layer.update()
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=os.path.join(out, ident + ".glb"), export_format="GLB", export_yup=True)

# the parts in flat colours, front and side, to check the split
cols = {"body": (0.8, 0.8, 0.8), "arm_L_mesh": (0.9, 0.2, 0.2), "arm_R_mesh": (0.2, 0.3, 0.9),
        "leg_L": (0.9, 0.8, 0.1), "leg_R": (0.1, 0.8, 0.3)}
for o in bpy.context.scene.objects:
    if o.type == "MESH":
        m = bpy.data.materials.new("flat_" + o.name)
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*cols.get(o.name, (0.5, 0.5, 0.5)), 1)
        o["flat"] = m.name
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
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = HEIGHT + 0.25
bpy.context.collection.objects.link(cam); scene.camera = cam
t = Vector((0, 0, HEIGHT / 2))
def shoot(name, yw):
    yv = math.radians(yw)
    cam.location = t + Vector((math.sin(yv), -math.cos(yv), 0.1)) * 10
    cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)
for name, yw in [("hd_front", 0), ("hd_tq", 40), ("hd_side", 90), ("hd_back", 180)]:
    shoot(name, yw)
saved = {}
for o in bpy.context.scene.objects:
    if o.type == "MESH":
        saved[o.name] = [s.material for s in o.material_slots]
        for s in o.material_slots:
            s.material = bpy.data.materials[o["flat"]]
shoot("parts_front", 0); shoot("parts_side", 90)
print("done")
