"""Tip a grafted head forward about the chin, for the back pictures (Mio, 2026-12-11).

From the game's camera behind her the gap from the bottom of her skull to her shoulders read as a long
neck (the user, twice): about 6 px more than the chin to the collar in front. Widening the hair at the nape
left a flap off her shoulders and a smooth hair shape behind the neck a scarf-like lump (both tried and
dropped). Tipping the head
forward about a point at the chin lowers the back of the skull onto the shoulders and hardly moves the
chin, as a head bent a little to the work in front of her.

  blender -b --factory-startup --python head_tilt.py -- <model.glb> <out.glb>
  env: TILT (degrees forward, 8), PIVOT=y,z (the chin; -0.25,1.50; +y is her back), MAT (Material_0),
       PARTS (bun,bun_band: whole objects turned with it)
"""
import bpy, sys, os, math
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index("--") + 1:]
src, out = args[0], args[1]
TILT = float(os.environ.get("TILT", "8"))
py, pz = (float(v) for v in os.environ.get("PIVOT", "-0.25,1.50").split(","))
MAT = os.environ.get("MAT", "Material_0")
PARTS = os.environ.get("PARTS", "bun,bun_band").split(",")

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
pivot = Vector((0.0, py, pz))
# forward: the back of the head (+y) goes down, a turn the other way about +x (a plus 8 lifted it, the
# head's top 3 px higher)
turn = Matrix.Translation(pivot) @ Matrix.Rotation(math.radians(-TILT), 4, "X") @ Matrix.Translation(-pivot)


def move(ob, keep):
    mw = ob.matrix_world
    inv = mw.inverted()
    n = 0
    for v in ob.data.vertices:
        if keep(v.index):
            v.co = inv @ (turn @ (mw @ v.co))
            n += 1
    ob.data.update()
    return n


body = bpy.data.objects["body"]
mi = [i for i, m in enumerate(body.data.materials) if m.name == MAT][0]
head = set()
for p in body.data.polygons:
    if p.material_index == mi:
        head.update(p.vertices)
print("tilt: head", move(body, lambda i: i in head), "vertices")
for name in PARTS:
    if name in bpy.data.objects:
        print("tilt:", name, move(bpy.data.objects[name], lambda i: True))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=False)
