"""The legs, feet and hands of a raw Pixal3D scan measured before anything is done with it (the user,
2026-12-10: after Mio's legs and feet were patched pixel by pixel again and again, a new scan is checked
first, so a bad one is thrown away, not fixed later). The scan is put in scan.py's frame (scaled to the
height, feet on z = 0) and turned to face -y by its obi (graft.py's way), then:

  straight  each leg's middle line (slices every 0.04 from the sole to the hip): its largest bend off the
            straight line through it (a bow or kink) and its lean from upright
  even      the two legs' widths slice by slice, the two feet's width and length, the two cuffs' heights
  apart     the gap between the legs at every slice (none: merged legs)
  shin      the bare shin's middle under each cuff against the cuff's middle (a leg out of the cloth's edge)
  hands     how far each hand hangs below its sleeve (a hand under the sleeve's edge reads as cut off:
            from the game's camera above, 0.14 still left Mio's right hand a stub under her sleeve)

    blender -b --factory-startup --python legcheck3d.py -- <raw.glb> [height] [hip]

One line a measure and PASS / FAIL with the limit; a last line "verdict PASS" or "verdict FAIL (n)".
One screen pixel of the 96 x 128 picture is about 0.02 here (ortho 2.55 over 128 rows).
"""
import bpy, sys, math
import numpy as np
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
SRC = a[0]
HEIGHT = float(a[1]) if len(a) > 1 else 2.60
HIP = float(a[2]) if len(a) > 2 else 0.62
LIM = dict(bend=0.025, lean=6.0, width=0.035, foot_w=0.03, foot_l=0.04, cuff=0.04, gap=0.02, shin=0.035, hand=0.16)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
obs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in obs:
    o.select_set(True)
bpy.context.view_layer.objects.active = obs[0]
if len(obs) > 1:
    bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = ob.data


def colours():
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


co = np.array([v.co[:] for v in me.vertices])
mn, mx = co.min(0), co.max(0)
s = HEIGHT / (mx[2] - mn[2])
me.transform(Matrix.Scale(s, 4) @ Matrix.Translation(-Vector(((mn[0] + mx[0]) / 2, (mn[1] + mx[1]) / 2, mn[2]))))
me.update()
col = colours()
cent = np.array([p.center[:] for p in me.polygons])
nrm = np.array([p.normal[:] for p in me.polygons])
area = np.array([p.area for p in me.polygons])
yellow = (col[:, 0] > 0.45) & (col[:, 1] > 0.3) & (col[:, 2] < 0.25) & (col[:, 0] > col[:, 2] + 0.3) & (nrm[:, 1] < -0.3)
n = (nrm[yellow] * area[yellow, None]).sum(0)
turn = math.atan2(n[0], -n[1])
me.transform(Matrix.Rotation(-turn, 4, "Z"))
me.update()
cent = np.array([p.center[:] for p in me.polygons])
# the middle line between the legs: the obi's centre after the turn
mid = float((cent[yellow, 0] * area[yellow]).sum() / area[yellow].sum())
cent[:, 0] -= mid
skin = (col[:, 0] > 0.5) & (col[:, 0] > col[:, 2] + 0.15)
cloth = (col[:, 2] > col[:, 0] + 0.03) & (col.max(1) < 0.6)
fails = []


def say(name, value, limit, ok, unit=""):
    print("%-30s %8.3f%s  limit %s  %s" % (name, value, unit, limit, "PASS" if ok else "FAIL"))
    if not ok:
        fails.append(name)


print("turned %.1f deg, middle x %.3f" % (math.degrees(turn), mid))
zs = np.arange(0.06, HIP, 0.04)
line = {}
for side, sg in (("L", 1.0), ("R", -1.0)):
    pts = []
    for z in zs:
        m = (np.abs(cent[:, 2] - z) < 0.02) & (cent[:, 0] * sg > 0.0) & (np.abs(cent[:, 0]) < 0.45)
        if m.sum() < 6:
            continue
        xs = cent[m, 0]
        pts.append((z, (xs.min() + xs.max()) / 2, xs.max() - xs.min(), np.abs(xs).min()))
    line[side] = np.array(pts)
for side in "LR":
    p = line[side]
    z, x = p[:, 0], p[:, 1]
    k, c = np.polyfit(z, x, 1)
    bend = float(np.abs(x - (k * z + c)).max())
    say("leg %s bend (off its line)" % side, bend, LIM["bend"], bend <= LIM["bend"])
    lean = abs(math.degrees(math.atan(k)))
    say("leg %s lean" % side, lean, LIM["lean"], lean <= LIM["lean"], " deg")
common = sorted(set(np.round(line["L"][:, 0], 3)) & set(np.round(line["R"][:, 0], 3)))
wl = {round(r[0], 3): r[2] for r in line["L"]}
wr = {round(r[0], 3): r[2] for r in line["R"]}
dw = max(abs(wl[z] - wr[z]) for z in common)
say("legs' width difference", dw, LIM["width"], dw <= LIM["width"])
# the gap: under the crotch (below 0.45), at each slice the space between the two legs' inner edges
gaps = []
for z in zs[zs < 0.45]:
    m = np.abs(cent[:, 2] - z) < 0.02
    lx = cent[m & (cent[:, 0] > 0), 0]
    rx = cent[m & (cent[:, 0] < 0), 0]
    if len(lx) and len(rx):
        gaps.append(lx.min() - rx.max())
gap = min(gaps)
say("gap between the legs (min)", gap, "> %.2f" % LIM["gap"], gap > LIM["gap"])
# the feet: under the lowest 0.1, per side
for what, i, lim in (("feet's width difference", 0, LIM["foot_w"]), ("feet's length difference", 1, LIM["foot_l"])):
    d = []
    for sg in (1.0, -1.0):
        m = (cent[:, 2] < 0.1) & (cent[:, 0] * sg > 0.0)
        d.append(np.ptp(cent[m, i]))
    say(what, abs(d[0] - d[1]), lim, abs(d[0] - d[1]) <= lim)
# the cuffs: the lowest cloth below the hip per side; the shin under it
cuffs, shins = [], []
for sg in (1.0, -1.0):
    m = cloth & (cent[:, 2] < HIP) & (cent[:, 2] > 0.15) & (cent[:, 0] * sg > 0.02)   # above the sandals (dark soles read as cloth)
    cz = float(np.percentile(cent[m, 2], 2))
    ring = m & (cent[:, 2] < cz + 0.05)
    cx = float((cent[ring, 0].min() + cent[ring, 0].max()) / 2)
    cy = float((cent[ring, 1].min() + cent[ring, 1].max()) / 2)
    sh = skin & (cent[:, 2] < cz) & (cent[:, 2] > cz - 0.12) & (cent[:, 0] * sg > 0.0)
    if sh.sum() < 4:
        print("no bare shin under the %s cuff (cuff at %.3f)" % ("L" if sg > 0 else "R", cz))
        shins.append(0.0)
    else:
        shins.append(math.hypot(float(cent[sh, 0].mean()) - cx, float(cent[sh, 1].mean()) - cy))
    cuffs.append(cz)
print("cuffs at %.3f %.3f" % tuple(cuffs))
say("cuffs' height difference", abs(cuffs[0] - cuffs[1]), LIM["cuff"], abs(cuffs[0] - cuffs[1]) <= LIM["cuff"])
for side, d in zip("LR", shins):
    say("shin %s off its cuff's middle" % side, d, LIM["shin"], d <= LIM["shin"])
# the hands: skin out at the sides between the hip and the shoulders, against the sleeve over them
for side, sg in (("L", 1.0), ("R", -1.0)):
    hm = skin & (cent[:, 0] * sg > 0.22) & (cent[:, 2] > 0.4) & (cent[:, 2] < 1.4)
    if hm.sum() < 6:
        say("hand %s found" % side, 0, "found", False)
        continue
    hx = float(np.median(cent[hm, 0]))
    sm = cloth & (np.abs(cent[:, 0] - hx) < 0.06) & (cent[:, 2] > 0.4) & (cent[:, 2] < 1.4)
    sleeve = float(np.percentile(cent[sm, 2], 2)) if sm.sum() > 4 else float("nan")
    hand = float(np.percentile(cent[hm, 2], 2))
    say("hand %s below its sleeve" % side, sleeve - hand, ">= %.2f" % LIM["hand"], sleeve - hand >= LIM["hand"])
print("verdict %s" % ("PASS" if not fails else "FAIL (%d: %s)" % (len(fails), ", ".join(fails))))
