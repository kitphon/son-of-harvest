"""One arm of a villager's model taken from another scan of the same villager in another pose (Mio's ferry
pole, 2026-12-11: her right arm held out to the pole, modelled by Pixal3D from a design of that pose, so the
sleeve hangs as cloth does; turning the standing arm out tore the sleeve at the shoulder; the user chose a
new model over that).

    blender -b --factory-startup --python arm_swap.py -- <model.glb> <pose model.glb> <out.glb> <arm>

Both are scan.py outputs built on the same head (graft.py lines every body up on the head scan); the pose
model is moved so the legs meet (scan.py's centring is pulled aside by a held pole), then POLE and the
cuts are in the model's frame. From the pose model every face out past X_CUT on the arm's side (the shoulder; X_CUT,
default 0.27 from the middle) between Z_LO (the obi's top, default 0.95) and Z_HI (the chin's cut, 1.47) is kept, whatever part scan.py
put it in, less the held thing's faces: a POLE=x,y,r cylinder (scan.py's frame, z up) except within its
HAND=zlo,zhi band where the fist closes round it. Those faces take the place of the model's <arm>_mesh,
under the same pivot (<arm>), so the renderer turns the new arm as it turned the old one.
"""
import bpy, bmesh, sys, os
from mathutils import Vector

a = sys.argv[sys.argv.index("--") + 1:]
src, pose_src, out, arm = a[0], a[1], os.path.abspath(a[2]), a[3]
X_CUT = float(os.environ.get("X_CUT", "0.27"))
Z_LO = float(os.environ.get("Z_LO", "0.95"))
Z_HI = float(os.environ.get("Z_HI", "1.47"))   # the head's cut (graft.py): the head stays the model's
POLE = [float(v) for v in os.environ.get("POLE", "").split(",")] if os.environ.get("POLE") else None
HAND = [float(v) for v in os.environ.get("HAND", "0,0").split(",")]
# FRONT=y,xmid: also keep the faces in front of the body (y below FRONT's y, her front being -y) on the arm's
# side of xmid: forearms brought forward to the middle (Mio's fishing, 2026-12-12: both hands on the rod in
# front of her belly), which X_CUT alone would leave with the body
FRONT = [float(v) for v in os.environ.get("FRONT", "").split(",")] if os.environ.get("FRONT") else None
# ROD=x0,y0,z0,x1,y1,z1,r: a held rod drawn in the pose design, cut away within r of that line (the renderer
# puts its own rod through the fists), except inside the HAND band where the fists close round it
ROD = [float(v) for v in os.environ.get("ROD", "").split(",")] if os.environ.get("ROD") else None
# HELD=1: the held thing found by its texture colour and cut away (the pose design's brown rod or green bamboo
# pole, its line), wherever it runs: a face whose colour is a saturated brown darker than skin, a bamboo green,
# or the grey of a fishing line out in front past HELD_Y
HELD = os.environ.get("HELD", "") == "1"
HELD_Y = float(os.environ.get("HELD_Y", "-0.62"))
MAXY = float(os.environ.get("MAXY", "9"))   # faces further back than this (the hair down her back) left out
side = -1.0 if arm.endswith("_R") else 1.0
bpy.ops.wm.read_factory_settings(use_empty=True)


def load(path):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.context.scene.objects if o not in before]


model = load(src)
pivot = next(o for o in model if o.name == arm)
old = next(o for o in model if o.name == arm + "_mesh")
pose = load(pose_src)
meshes = [o for o in pose if o.type == "MESH"]
others = [o.name for o in pose if o.type != "MESH"]
for o in pose:   # keep the world places, drop the hierarchy
    m = o.matrix_world.copy()
    o.parent = None
    o.matrix_world = m
# scan.py centres each model on its body's slice z 0.3-0.6, which the held pole pulls aside in the pose
# model (and graft.py lines the body up on that slice too: the pose body stands 0.2 off its head): line
# the two up on the legs (scan.py's leg parts: the pole is not in them), where the arm meets the body
def legs_mid(obs):
    pts = [o.matrix_world @ v.co for o in obs if o.type == "MESH" and o.name.startswith("leg_") for v in o.data.vertices]
    return sum(pts, Vector()) / len(pts)
# ALIGN=zlo,zhi,xmin,xmax: line the two up on the trouser legs' slice between zlo and zhi instead, with only
# the pose model's points between xmin and xmax (its held pole stood in scan.py's leg parts: Mio's new pole
# model, 2026-12-12)
ALIGN = [float(v) for v in os.environ.get("ALIGN", "").split(",")] if os.environ.get("ALIGN") else None


def slice_mid(obs, lim):
    pts = [o.matrix_world @ v.co for o in obs if o.type == "MESH" for v in o.data.vertices]
    pts = [p for p in pts if ALIGN[0] < p.z < ALIGN[1] and (lim is None or lim[0] < p.x < lim[1])]
    xs = sorted(p.x for p in pts)
    ys = sorted(p.y for p in pts)
    return Vector(((xs[0] + xs[-1]) / 2, (ys[0] + ys[-1]) / 2, 0))


shift = (slice_mid(model, None) - slice_mid(pose, ALIGN[2:4])) if ALIGN else (legs_mid(model) - legs_mid(pose))
shift.z = 0.0
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.join()
new = bpy.context.view_layer.objects.active
new.location += shift
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
for n in others:   # the pose model's empties (pivots)
    if n in bpy.data.objects:
        bpy.data.objects.remove(bpy.data.objects[n])

print("pose model moved by", tuple(round(v, 3) for v in shift))
import numpy as np
_imgs = {}
for _i, _m in enumerate(new.data.materials):
    for n in (_m.node_tree.nodes if _m and _m.use_nodes else []):
        if n.type == "BSDF_PRINCIPLED" and n.inputs["Base Color"].links:
            _im = n.inputs["Base Color"].links[0].from_node.image
            _imgs[_i] = np.array(_im.pixels[:], dtype=np.float32).reshape(_im.size[1], _im.size[0], 4)


def held_colour(f, uvl):
    im = _imgs.get(f.material_index)
    if im is None:
        return False
    u = sum(l[uvl].uv.x for l in f.loops) / len(f.loops)
    v = sum(l[uvl].uv.y for l in f.loops) / len(f.loops)
    h, w = im.shape[:2]
    r, g, b = im[min(h - 1, max(0, int(v % 1.0 * h))), min(w - 1, max(0, int(u % 1.0 * w))), :3]
    mx, mn = max(r, g, b), min(r, g, b)
    sat = (mx - mn) / mx if mx > 0 else 0
    brown = r > g > b and sat > 0.45 and mx < 0.62 and mx > 0.08
    green = g > r * 1.05 and g > b * 1.2 and mx > 0.12
    hair = mx < 0.1 and b <= r * 1.4   # the pose model's dark hair (a side lock down over the shoulder), not navy
    return brown or green or hair


bm = bmesh.new()
bm.from_mesh(new.data)
uvl = bm.loops.layers.uv.active
drop = []
for f in bm.faces:
    c = f.calc_center_median()
    keep = c.x * side > X_CUT and Z_LO < c.z < Z_HI
    if FRONT and not keep:
        keep = c.y < FRONT[0] and (c.x - FRONT[1]) * side > 0 and Z_LO < c.z < Z_HI
    if keep and ROD:
        a, b = Vector(ROD[0:3]), Vector(ROD[3:6])
        t = max(0.0, min(1.0, (c - a).dot(b - a) / (b - a).length_squared))
        if (c - (a + (b - a) * t)).length < ROD[6] and not (HAND[0] <= c.z <= HAND[1]):
            keep = False
    if keep and POLE:
        d = ((c.x - POLE[0]) ** 2 + (c.y - POLE[1]) ** 2) ** 0.5
        if d < POLE[2] and not (HAND[0] <= c.z <= HAND[1]):
            keep = False
    if keep and c.y > MAXY:
        keep = False
    if keep and HELD and (held_colour(f, uvl) or c.y < HELD_Y):
        keep = False
    if not keep:
        drop.append(f)
bmesh.ops.delete(bm, geom=drop, context="FACES")
bm.to_mesh(new.data)
bm.free()
print("kept faces", len(new.data.polygons))

mats = list(old.data.materials)
bpy.data.objects.remove(old)
new.name = arm + "_mesh"
w = new.matrix_world.copy()
new.parent = pivot
new.matrix_world = w
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=False)
print("wrote", out)
