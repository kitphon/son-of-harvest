"""A raw image-to-3D model's views for the cross-check against its design (AGENTS.md: every Pixal3D model
is checked against the design picture before anything else). Flat colours (Workbench, flat light, the
texture's own colours), orthographic, the figure filling the frame: front, back, the side, three-quarter.

    blender -b --factory-startup --python tools/blender/pixal3d_fix/raw_views.py -- <model.glb> <out dir> [px]
"""
import bpy, sys, os, math
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
glb, out = os.path.abspath(a[0]), os.path.abspath(a[1])
px = int(a[2]) if len(a) > 2 else 1024
os.makedirs(out, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
lo = Vector((1e9, 1e9, 1e9)); hi = -lo
for o in objs:
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
mid = (lo + hi) / 2
size = max(hi - lo)
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "FLAT"
sc.display.shading.color_type = "TEXTURE"
sc.render.film_transparent = True
sc.render.resolution_x = int(px * 2 / 3); sc.render.resolution_y = px
cam = bpy.data.cameras.new("cam"); cam.type = "ORTHO"; cam.ortho_scale = size * 1.08
co = bpy.data.objects.new("cam", cam); sc.collection.objects.link(co); sc.camera = co
# glTF imports Y-up as Blender Z-up; the scan's front faces -Y
for name, yaw in (("front", 0), ("tq", -35), ("side", -90), ("back", 180)):
    r = math.radians(yaw)
    d = Vector((math.sin(r), -math.cos(r), 0))
    co.location = mid + d * size * 3
    co.rotation_euler = (math.radians(90), 0, r)
    sc.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)
print("views", out, "size", tuple(round(v, 3) for v in hi - lo))
