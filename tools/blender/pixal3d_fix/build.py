"""Stage 3c: the Pixal3D Fumi put together. Opens stage_a.blend (prep.py), dresses it in the texture
tex.py painted, splits the arms and feet off for the
walk (arm_L / arm_R about the shoulders, leg_L / leg_R), adds the obi's bow at the back, exports fumi.glb
for tools/chibi3d_preview.gd and renders HD views."""
import bpy, bmesh, sys, os, math
import numpy as np
from mathutils import Vector, Matrix
a = sys.argv[sys.argv.index("--")+1:]
work, out = os.path.abspath(a[0]), os.path.abspath(a[1])
os.makedirs(out, exist_ok=True)
NAMES = ["hair", "skin", "kimono", "flower", "apron", "obi", "cord", "collar", "tabi", "sole", "strap",
         "eye", "iris", "white", "blush", "mouth", "band", "flower_c", "knot", "ink"]
RGB = {"hair": (78, 50, 44), "skin": (252, 214, 192), "kimono": (184, 128, 186), "flower": (240, 200, 228),
       "apron": (244, 228, 194), "obi": (236, 200, 120), "cord": (218, 52, 56), "collar": (250, 246, 240),
       "tabi": (250, 248, 244), "sole": (112, 70, 52), "strap": (218, 52, 56), "eye": (40, 26, 30),
       "iris": (62, 34, 30), "white": (255, 255, 255), "blush": (250, 168, 168), "mouth": (80, 34, 36),
       "band": (218, 52, 56), "knot": (214, 172, 92), "flower_c": (226, 160, 204), "ink": (48, 26, 32)}
def srgb_to_lin(c):
    c = c / 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
# the shape from prep.py (lump and scan bun gone, smoothed, bangs lifted, unwrapped); its one material
# the texture tex.py painted, and after it a flat material per part for the caps split() makes
bpy.ops.wm.open_mainfile(filepath=os.path.join(work, "stage_a.blend"))
mats = {}
for nme in NAMES:
    m = bpy.data.materials.new(nme)
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*[srgb_to_lin(c) for c in RGB[nme]], 1.0)
    bsdf.inputs["Roughness"].default_value = 0.6
    bsdf.inputs["Metallic"].default_value = 0.0
    mats[nme] = m
tex_mat = bpy.data.materials.new("fumi")
bsdf = tex_mat.node_tree.nodes["Principled BSDF"]
bsdf.inputs["Roughness"].default_value = 0.6; bsdf.inputs["Metallic"].default_value = 0.0
tn = tex_mat.node_tree.nodes.new("ShaderNodeTexImage")
tn.image = bpy.data.images.load(os.path.join(work, "fumi_tex.png"))
tn.interpolation = "Closest"
tex_mat.node_tree.links.new(tn.outputs["Color"], bsdf.inputs["Base Color"])
ob = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
me = ob.data
me.materials.clear()
me.materials.append(tex_mat)
for nme in NAMES:
    me.materials.append(mats[nme])
me.polygons.foreach_set("material_index", np.zeros(len(me.polygons), np.int32))
bpy.context.view_layer.objects.active = ob; ob.select_set(True)
def _s01(a, b, t):
    t = min(1.0, max(0.0, (t - a) / (b - a))); return t * t * (3 - 2 * t)

def split(group, name):
    """The faces of a group as their own object, its holes (and the body's) closed with flat caps."""
    bm = bmesh.new(); bm.from_mesh(ob.data)
    gk = bm.faces.layers.int["grp"]
    lk = bm.faces.layers.int["lab"]
    keep = [f for f in bm.faces if f[gk] == group]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[gk] != group], context="FACES")
    edges = [e for e in bm.edges if e.is_boundary]
    res = bmesh.ops.holes_fill(bm, edges=edges, sides=0)
    for f in res["faces"]:
        # a cap takes the part most of the faces round its rim have
        votes = [lf[lk] for e in f.edges for lf in e.link_faces if lf is not f and lf not in res["faces"]]
        f.material_index = 1 + (max(set(votes), key=votes.count) if votes else NAMES.index("kimono"))
        f.smooth = True
    m2 = bpy.data.meshes.new(name); bm.to_mesh(m2); bm.free()
    for mt in ob.data.materials: m2.materials.append(mt)
    o2 = bpy.data.objects.new(name, m2); bpy.context.collection.objects.link(o2)
    return o2
body = split(0, "body"); arm_l = split(1, "arm_L_mesh"); arm_r = split(2, "arm_R_mesh")
leg_l = split(3, "leg_L"); leg_r = split(4, "leg_R")
bpy.data.objects.remove(ob)
co = np.array([v.co[:] for v in body.data.vertices])
band = (np.abs(co[:, 0]) < 0.1) & (co[:, 2] > 0.8) & (co[:, 2] < 0.92)
back = co[band, 1].max()
print("back of the obi", back)

def ellipsoid(name, center, radii, mname, rot=None, shape=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=16, radius=1.0)
    for v in bm.verts:
        p = Vector((v.co.x * radii[0], v.co.y * radii[1], v.co.z * radii[2]))
        if shape: p = shape(p)
        if rot: p = rot @ p
        v.co = p + Vector(center)
    for f in bm.faces: f.smooth = True
    m2 = bpy.data.meshes.new(name); bm.to_mesh(m2); bm.free()
    m2.materials.append(mats[mname])
    o2 = bpy.data.objects.new(name, m2); bpy.context.collection.objects.link(o2)
    return o2
def smooth01(a, b, t):
    t = min(1.0, max(0.0, (t - a) / (b - a))); return t * t * (3 - 2 * t)
bow = []
R = (0.175, 0.1, 0.14)
for side in (-1, 1):
    def pinch(p, side=side):
        u = Vector((p.x / R[0], p.y / R[1], p.z / R[2]))
        m = (u.x ** 4 + u.y ** 4 + u.z ** 4) ** 0.25
        p = p / max(m, 1e-6) * 0.97
        k = 0.4 + 0.6 * smooth01(-0.12, 0.03, p.x * side)
        return Vector((p.x, p.y * k * 0.75, p.z * k))
    bow.append(ellipsoid("lobe", (side * 0.165, back + 0.1, 0.875), R, "obi", Matrix.Rotation(math.radians(side * -8), 3, "Y"), pinch))
    bow.append(ellipsoid("tail", (side * 0.06, back + 0.07, 0.74), (0.045, 0.028, 0.09), "obi", Matrix.Rotation(math.radians(side * 14), 3, "Y")))
bow.append(ellipsoid("knot", (0, back + 0.14, 0.87), (0.055, 0.045, 0.07), "knot"))
for b in bow:
    b.parent = body
# the bun, after the concept (the scan's own, low on the back of the head, went in label2.py): a round
# bun half sunk into the back of the crown, peeking a third of its height over the head from the front,
# a red band round its foot and a red five-petal flower with a pale heart on her left side of the band
HEAD_C = Vector((0.0, -0.24, 1.68))
BUN_C = Vector((0.0, 0.2, 2.1)); BUN_R = (0.245, 0.235, 0.225)
# its axis leans back 25 degrees from upright, as the band's tilt in the concept's back view shows
bun_a = Vector((0.0, math.sin(math.radians(25)), math.cos(math.radians(25))))
bun_rot = bun_a.to_track_quat("Z", "Y").to_matrix()
bun = ellipsoid("bun", BUN_C, BUN_R, "hair", bun_rot); bun.parent = body
INK_W = 0.02      # about one pixel of the 96 x 128 picture (2.75 units over 128 rows)
bun_ink = ellipsoid("bun_ink", BUN_C, tuple(r + INK_W for r in BUN_R), "ink", bun_rot); bun_ink.parent = body
# the band hugs the bun (no wider than it), so the bun hides its far half and it reads as an arc
band_s = -0.1
band_r = BUN_R[0] * math.sqrt(1 - (band_s / BUN_R[2]) ** 2)
bpy.ops.mesh.primitive_torus_add(major_radius=band_r, minor_radius=0.026, major_segments=48, minor_segments=8,
                                 location=BUN_C + bun_a * band_s, rotation=bun_a.to_track_quat("Z", "Y").to_euler())
ring = bpy.context.active_object; ring.name = "bun_band"
ring.data.materials.append(mats["band"])
for p in ring.data.polygons: p.use_smooth = True
ring.parent = body
# the flower: on the band at her left (+x), a little toward the front
fwd = Vector((0, -1, 0)); fwd = (fwd - bun_a * fwd.dot(bun_a)).normalized()
side_dir = (Vector((1, 0, 0)) * math.cos(math.radians(25)) + fwd * math.sin(math.radians(25))).normalized()
fc = BUN_C + bun_a * band_s + side_dir * (band_r + 0.035)
f_rot = side_dir.to_track_quat("Z", "Y").to_matrix()
for k in range(5):
    ang = 2 * math.pi * k / 5 + 0.3
    off = f_rot @ Vector((math.cos(ang) * 0.062, math.sin(ang) * 0.062, 0))
    pet = ellipsoid("petal", fc + off, (0.054, 0.054, 0.024), "band", f_rot); pet.parent = body
heart = ellipsoid("heart", fc + side_dir * 0.016, (0.026, 0.026, 0.014), "white", f_rot); heart.parent = body
upper = bpy.data.objects.new("upper", None); bpy.context.collection.objects.link(upper)
body.parent = upper
for mesh_ob, nm, side in ((arm_l, "arm_L", 1), (arm_r, "arm_R", -1)):
    piv = bpy.data.objects.new(nm, None); bpy.context.collection.objects.link(piv)
    piv.location = (side * 0.24, -0.28, 1.12)
    piv.parent = upper
    mesh_ob.data.transform(Matrix.Translation(-piv.location))
    mesh_ob.parent = piv
for o in bpy.context.scene.objects:
    if o.type == "MESH":
        for p in o.data.polygons: p.use_smooth = True
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=os.path.join(out, "fumi.glb"), export_format="GLB", export_yup=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "fumi_fix.blend"))
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x, scene.render.resolution_y = 720, 900
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w"); scene.world = w
w.use_nodes = True
w.node_tree.nodes.get("Background").inputs["Strength"].default_value = 1.0
# the lights turn with the camera, so every view is lit from its own upper left front
suns = []
for energy, direction in [(2.6, (0.5, 0.65, -0.6)), (0.8, (-0.7, 0.3, -0.3))]:
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = energy
    sun.data.use_shadow = False     # the jutting bangs threw the whole face into shade
    bpy.context.collection.objects.link(sun)
    suns.append((sun, Vector(direction).normalized()))
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = 2.8
bpy.context.collection.objects.link(cam); scene.camera = cam
target = Vector((0, 0, 1.22))
for name, yw, pt in [("front", 0, 8), ("three_quarter", 40, 8), ("back", 180, 8), ("side", 90, 8)]:
    yv, p = math.radians(yw), math.radians(pt)
    cam.location = target + Vector((math.sin(yv)*math.cos(p), -math.cos(yv)*math.cos(p), math.sin(p))) * 10
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    for sun, dvec in suns:
        sun.rotation_euler = (Matrix.Rotation(yv, 3, "Z") @ dvec).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(out, "hd_%s.png" % name)
    bpy.ops.render.render(write_still=True)
print("done")
