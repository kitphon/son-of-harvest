"""One villager's head on another scan's body (Mio, 2026-12-10: model 1's face and hair kept, a new Pixal3D
body under it for straight legs; the user). Both raw Pixal3D scans of the same design:

    blender -b --factory-startup --python graft.py -- <head raw.glb> <body raw.glb> <out.glb> [height]

The head scan is put in scan.py's own frame (scaled to the height, feet on z = 0, its box's middle at x, y
= 0), so every setting tuned on it (CUT, ADD_BUN, FACE_SLIM, YAW, the height) still lands where it did.
The body scan is turned to face the way the head scan's body faces (the obi's mean normal), scaled so its
obi stands at the head scan's obi height, and moved so the slice scan.py centres on (z 0.3-0.6) has the
same middle, its chin at the head scan's. Then the head scan's faces above 0.02 under the chin (NECK to
set it, NECK_UP to raise it) are kept and the body's
below it, overlapping by OVER (0.02) so no gap opens at the collar. Both textures are kept, one material
each (scan.py reads every face's colour from its own material).
"""
import bpy, bmesh, sys, os, math
import numpy as np
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
head_src, body_src, out = a[0], a[1], os.path.abspath(a[2])
HEIGHT = float(a[3]) if len(a) > 3 else 2.385
OVER = float(os.environ.get("OVER", "0.02"))
bpy.ops.wm.read_factory_settings(use_empty=True)


def load(path, name):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.context.scene.objects if o not in before and o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in new:
        o.select_set(True)
    bpy.context.view_layer.objects.active = new[0]
    if len(new) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    ob.name = name
    return ob


def colours(ob):
    """Each face's texture colour (stored sRGB), from its own material's image."""
    me = ob.data
    imgs = {}
    for i, mt in enumerate(me.materials):
        for n in mt.node_tree.nodes:
            if n.type == "BSDF_PRINCIPLED" and n.inputs["Base Color"].links:
                im = n.inputs["Base Color"].links[0].from_node.image
                imgs[i] = (np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], 4), im.size)
    uvd = me.uv_layers.active.data
    col = np.zeros((len(me.polygons), 3))
    for p in me.polygons:
        px, (W, H) = imgs[p.material_index]
        u = sum((uvd[li].uv for li in p.loop_indices), Vector((0, 0))) / p.loop_total
        col[p.index] = px[min(H - 1, max(0, int(u.y * H))), min(W - 1, max(0, int(u.x * W))), :3]
    return col


def frame(ob, scale_to=None):
    """scan.py's first step: scaled to HEIGHT (or by scale_to), feet on z = 0, the box's middle at x, y = 0."""
    co = np.array([v.co[:] for v in ob.data.vertices])
    mn, mx = co.min(0), co.max(0)
    s = scale_to if scale_to else HEIGHT / (mx[2] - mn[2])
    ob.data.transform(Matrix.Scale(s, 4) @ Matrix.Translation(-Vector(((mn[0] + mx[0]) / 2, (mn[1] + mx[1]) / 2, mn[2]))))
    ob.data.update()


def obi(ob):
    """The obi's faces (yellow): their centroid and mean normal."""
    col = colours(ob)
    m = (col[:, 0] > 0.45) & (col[:, 1] > 0.3) & (col[:, 2] < 0.25) & (col[:, 0] > col[:, 2] + 0.3)
    cent = np.array([p.center[:] for p in ob.data.polygons])
    nrm = np.array([p.normal[:] for p in ob.data.polygons])
    area = np.array([p.area for p in ob.data.polygons])
    # the front of the obi only (not its back under the hair): normals toward -y, the camera's side
    m &= nrm[:, 1] < -0.3
    # OBI_ZMAX: only below this height (a yellow hair tie up on the head was taken for the obi: Mio's fishing
    # body, 2026-12-12, scaled to 0.73)
    m &= cent[:, 2] < float(os.environ.get("OBI_ZMAX", "9"))
    # OBI_XMAX: only this near the middle line (a golden bamboo pole held at the side read as obi)
    m &= np.abs(cent[:, 0] - np.median(cent[:, 0])) < float(os.environ.get("OBI_XMAX", "9"))
    c = (cent[m] * area[m, None]).sum(0) / area[m].sum()
    n = (nrm[m] * area[m, None]).sum(0)
    return c, math.atan2(n[0], -n[1]), int(m.sum())


def chin(ob, cx, oz):
    """The chin's bottom: the lowest skin faces facing the camera near the middle line above the obi
    (2nd percentile)."""
    col = colours(ob)
    cent = np.array([p.center[:] for p in ob.data.polygons])
    nrm = np.array([p.normal[:] for p in ob.data.polygons])
    m = (col[:, 0] > 0.5) & (col[:, 0] > col[:, 2] + 0.15) & (np.abs(cent[:, 0] - cx) < 0.1) & (nrm[:, 1] < -0.3)
    # CHIN_FROM: how far above the obi the chin is looked for (a fist held in front of the chest was taken
    # for the chin: Mio's pole body, 2026-12-12, scaled 1.27 and cut at the obi)
    m &= (cent[:, 2] > oz + float(os.environ.get("CHIN_FROM", "0.2"))) & (cent[:, 2] < oz + 0.9)
    return float(np.percentile(cent[m, 2], 2))


def slice_mid(ob):
    co = np.array([v.co[:] for v in ob.data.vertices])
    m = (co[:, 2] > 0.3) & (co[:, 2] < 0.6)
    # SLICE_XMIN: leave out what lies further left (a pole held at her right side in the legs' slice moved
    # the body 0.25 back under the head: Mio's pole body, 2026-12-12)
    m &= co[:, 0] > float(os.environ.get("SLICE_XMIN", "-9"))
    return Vector(((co[m, 0].min() + co[m, 0].max()) / 2, (co[m, 1].min() + co[m, 1].max()) / 2, 0.0))


head = load(head_src, "head_scan")
body = load(body_src, "body_scan")
frame(head)
frame(body)
hc, ha, hn = obi(head)
bc, ba, bn = obi(body)
print("obi head", tuple(round(v, 3) for v in hc), round(math.degrees(ha), 1), hn, "body", tuple(round(v, 3) for v in bc), round(math.degrees(ba), 1), bn)
# the body turned to face as the head scan's body faces
body.data.transform(Matrix.Rotation(ha - ba, 4, "Z"))
body.data.update()
bc, ba, bn = obi(body)
# scaled about the floor so its chin is at the head scan's (by the obi first, so the collar is
# looked for at about the right height; the obi alone left model 2's shorter torso with its chin under
# the cut, a ring of skin round the neck)
s = hc[2] / bc[2]
body.data.transform(Matrix.Scale(s, 4))
body.data.update()
# the chin, not the collar: the lapels rise up the neck's sides past the chin (model 1's collar top 1.55,
# its chin 1.49), so a cut at the collar ran through the jaw
hk, bk = chin(head, hc[0], hc[2]), chin(body, bc[0] * s, hc[2])
s2 = hk / bk
if os.environ.get("BY_OBI"):
    # BY_OBI=1: scaled by the obi's height alone (a posed body's hands in front of the chest fool the chin
    # search; the obi does not move with the arms: Mio's fishing and pole bodies, 2026-12-12)
    s2 = 1.0
body.data.transform(Matrix.Scale(s2, 4))
body.data.update()
d = slice_mid(head) - slice_mid(body)
body.data.transform(Matrix.Translation(d))
body.data.update()
# SHEAR_Y=k[,z0]: the body above z0 (0.6) moved toward the front by k per unit up, so its back lines up
# under the head scan's (Mio's pole body leaned back from the hips: its back 0.06 behind at the obi and 0.1
# at the chest, the standing head left forward of it read as a hunch, the user 2026-12-12)
if os.environ.get("SHEAR_Y"):
    _k, _z0 = (list(map(float, os.environ["SHEAR_Y"].split(","))) + [0.6])[:2]
    for v in body.data.vertices:
        if v.co.z > _z0:
            v.co.y -= _k * (v.co.z - _z0)
    body.data.update()
NECK = float(os.environ.get("NECK", "0")) or hk - 0.02 + float(os.environ.get("NECK_UP", "0"))
print("chin head %.3f body %.3f; body turned %.1f, scaled %.3f, moved (%.3f, %.3f); cut at %.3f"
      % (hk, bk, math.degrees(ha - ba), s * s2, d.x, d.y, NECK))


def keep(ob, test):
    bm = bmesh.new(); bm.from_mesh(ob.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not test(f.calc_center_median().z)], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(ob.data); bm.free(); ob.data.update()


keep(head, lambda z: z > NECK - OVER / 2)
keep(body, lambda z: z < NECK + OVER / 2)
bpy.ops.object.select_all(action="DESELECT")
head.select_set(True); body.select_set(True)
bpy.context.view_layer.objects.active = head
bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
co = np.array([v.co[:] for v in ob.data.vertices])
print("grafted: z %.3f..%.3f, %d faces, %d materials" % (co[:, 2].min(), co[:, 2].max(), len(ob.data.polygons), len(ob.data.materials)))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True)
print("wrote", out)
