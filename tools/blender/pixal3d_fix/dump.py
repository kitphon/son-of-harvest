"""Stage 1: the normalised, decimated Pixal3D mesh and each face's texture colour, dumped for labelling."""
import bpy, sys, math, os
import numpy as np
from mathutils import Vector, Matrix
a = sys.argv[sys.argv.index("--")+1:]
src, out = a[0], a[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ob = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
bpy.context.view_layer.objects.active = ob; ob.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = ob.data
co = np.array([v.co[:] for v in me.vertices])
mn, mx = co.min(0), co.max(0)
s = 2.385 / (mx[2]-mn[2])
c = Vector(((mn[0]+mx[0])/2, (mn[1]+mx[1])/2, mn[2]))
me.transform(Matrix.Scale(s, 4) @ Matrix.Translation(-c))
d = ob.modifiers.new("dec", "DECIMATE"); d.ratio = 0.25
bpy.ops.object.modifier_apply(modifier="dec")
img = next(i for i in bpy.data.images if i.size[0] > 0 and "base" in i.name.lower()) if any("base" in i.name.lower() for i in bpy.data.images) else None
mat = me.materials[0]
for n in mat.node_tree.nodes:
    if n.type == 'BSDF_PRINCIPLED':
        img = n.inputs['Base Color'].links[0].from_node.image
W, H = img.size
px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
uv = me.uv_layers.active.data
nf = len(me.polygons)
cent = np.zeros((nf, 3)); nor = np.zeros((nf, 3)); col = np.zeros((nf, 3)); area = np.zeros(nf)
vidx = np.zeros((nf, 3), dtype=np.int64)
for p in me.polygons:
    cent[p.index] = p.center; nor[p.index] = p.normal; area[p.index] = p.area
    vidx[p.index] = list(p.vertices)[:3]
    acc = np.zeros(3)
    ls = list(p.loop_indices)
    uvs = [uv[l].uv for l in ls]
    cu = sum((u.x for u in uvs)) / len(uvs); cv = sum((u.y for u in uvs)) / len(uvs)
    pts = [(cu, cv)] + [((u.x*2+cu)/3, (u.y*2+cv)/3) for u in uvs]
    for (x, y) in pts:
        acc += px[min(H-1, max(0, int(y*H))), min(W-1, max(0, int(x*W))), :3]
    col[p.index] = acc / len(pts)
verts = np.array([v.co[:] for v in me.vertices])
np.savez(os.path.join(out, "faces.npz"), cent=cent, nor=nor, col=col, area=area, vidx=vidx, verts=verts)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "dec.blend"))
print("faces", nf, "verts", len(verts), "img", img.name, W, H, img.colorspace_settings.name)
