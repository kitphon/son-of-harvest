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
shift = legs_mid(model) - legs_mid(pose)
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
bm = bmesh.new()
bm.from_mesh(new.data)
drop = []
for f in bm.faces:
    c = f.calc_center_median()
    keep = c.x * side > X_CUT and Z_LO < c.z < Z_HI
    if keep and POLE:
        d = ((c.x - POLE[0]) ** 2 + (c.y - POLE[1]) ** 2) ** 0.5
        if d < POLE[2] and not (HAND[0] <= c.z <= HAND[1]):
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
