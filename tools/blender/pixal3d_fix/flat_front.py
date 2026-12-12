# Flat (unlit) front of a glb at the HD front camera (NORM=1 frames a raw scan to height H first).
# Flat (unlit) front render of a glb at the HD front camera: each material's base colour texture as emission.
import bpy, sys, math, os
from mathutils import Vector
a = sys.argv[sys.argv.index("--") + 1:]
glb, outp, H = a[0], a[1], float(a[2]) if len(a) > 2 else 2.60
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.abspath(glb))
# a raw scan: framed like scan.py's first step (height H, feet on z = 0, the box's middle at x, y = 0)
if os.environ.get("NORM"):
    import numpy as np
    obs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    pts = np.array([(o.matrix_world @ v.co)[:] for o in obs for v in o.data.vertices])
    mn, mx = pts.min(0), pts.max(0); k = H / (mx[2] - mn[2])
    roots = [o for o in bpy.context.scene.objects if o.parent is None]
    from mathutils import Matrix
    M = Matrix.Scale(k, 4) @ Matrix.Translation(Vector((-(mn[0]+mx[0])/2, -(mn[1]+mx[1])/2, -mn[2])))
    for o in roots: o.matrix_world = M @ o.matrix_world
sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
sc.render.resolution_x, sc.render.resolution_y = 1200, 1520
sc.render.film_transparent = True
sc.view_settings.view_transform = "Standard"
sc.render.filter_size = 0.0
for m in bpy.data.materials:
    if not m.use_nodes: continue
    nt = m.node_tree
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    out = next((n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"), None)
    if not bsdf or not out: continue
    em = nt.nodes.new("ShaderNodeEmission")
    src = bsdf.inputs["Base Color"]
    if src.is_linked:
        nt.links.new(src.links[0].from_socket, em.inputs["Color"])
    else:
        em.inputs["Color"].default_value = src.default_value
    nt.links.new(em.outputs[0], out.inputs["Surface"])
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = H + 0.25
sc.collection.objects.link(cam); sc.camera = cam
t = Vector((0, 0, H / 2))
cam.location = t + Vector((0, -1, 0.1)) * 10
cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
sc.render.filepath = os.path.abspath(outp)
bpy.ops.render.render(write_still=True)
