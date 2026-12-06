"""Fumi as a 3D chibi, modelled in Blender by script (the user's choice, 2026-12-03), after her concept
picture build/concepts/villagers/fumi.png (our own AI design). Every shape is made here: lathed
profiles for the kimono, the obi and the sleeves, a reshaped sphere for the head with full cheeks, a hair
cap cut at the hairline and thickened, locks of bangs, the bun, a pinched bow; all smoothed with
subdivision. The face is modelled too (glossy eyes with highlights, brows, blush, a small smile).

Run headless (no window):
  "C:/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python tools/blender/fumi_model.py -- --out=build/fumi3d [--hd]
Writes <out>/fumi.glb (Y up, facing +Z, nodes: leg_L, leg_R, upper / body, arm_L, arm_R, head) and
<out>/kimono.png; with --hd also <out>/hd_front.png, hd_three_quarter.png, hd_back.png rendered smooth.
Units: 1 = one map cell; feet on z = 0 (Blender is Z up and faces -Y; the glTF export turns that into
Y up facing +Z).
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = next((a[6:] for a in ARGS if a.startswith("--out=")), "build/fumi3d")
HD = "--hd" in ARGS
os.makedirs(OUT, exist_ok=True)

SKIN = (252, 214, 192)
HAIR = (78, 50, 44)
KIMONO = (184, 128, 186)
FLOWER = (240, 200, 228)
COLLAR = (250, 246, 240)
OBI = (236, 200, 120)
CORD = (218, 52, 56)
APRON = (244, 228, 194)
TABI = (250, 248, 244)
SOLE = (112, 70, 52)
EYE = (40, 26, 30)
IRIS = (62, 34, 30)
EYE_PHI = 0.46
WHITE = (255, 255, 255)
BLUSH = (250, 168, 168)
MOUTH = (80, 34, 36)
BUD = (255, 232, 140)

HEAD_C = Vector((0.0, 0.0, 1.38))
HAIR_S = 1.19                          # the hair's shell over the head: full and soft, as in the concept          # the head's middle
BODY_TOP = 0.95


def lin(c):
    """sRGB 0-255 to linear 0-1."""
    out = []
    for v in c:
        v = v / 255.0
        out.append(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4)
    return out


_mats = {}


def mat(name, rgb, tex=None, rough=0.55):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    try:
        m.use_nodes = True
    except AttributeError:
        pass
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (*lin(rgb), 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    if tex is not None:
        node = nt.nodes.new("ShaderNodeTexImage")
        node.image = tex
        node.interpolation = "Closest"
        nt.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
    if name == "skin":
        for key in ("Subsurface Weight", "Subsurface"):
            if key in bsdf.inputs:
                bsdf.inputs[key].default_value = 0.15
                break
    _mats[name] = m
    return m


def obj_from_bm(name, bm, material, subdiv=2, smooth=True, origin=(0, 0, 0)):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    me.materials.append(material)
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    if subdiv:
        mod = ob.modifiers.new("subdiv", "SUBSURF")
        mod.levels = subdiv
        mod.render_levels = subdiv
    if origin != (0, 0, 0):
        o = Vector(origin)
        me.transform(Matrix.Translation(-o))
        ob.location = o
    return ob


def ellipsoid(name, center, radii, material, basis=None, shape=None, subdiv=1, segs=(32, 16)):
    """A UV sphere scaled to radii, optionally reshaped point by point (shape(local) -> local), turned
    by basis (columns = local x, y, z) and placed at center."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs[0], v_segments=segs[1], radius=1.0)
    for v in bm.verts:
        p = Vector((v.co.x * radii[0], v.co.y * radii[1], v.co.z * radii[2]))
        if shape is not None:
            p = shape(p)
        if basis is not None:
            p = basis @ p
        v.co = p + Vector(center)
    return obj_from_bm(name, bm, material, subdiv)


def lathe(name, profile, material, segs=48, y_scale=1.0, v_of=None, deform=None, subdiv=1):
    """A surface of revolution about the Z axis from (radius, z) points; a radius of 0 closes it with a
    pole. UVs: u round from the back (the front, -Y, at 0.5), v = v_of(z)."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    rings = []
    for r, z in profile:
        if r <= 1e-6:
            rings.append([bm.verts.new((0.0, 0.0, z))])
            continue
        ring = []
        for j in range(segs):
            a = -math.pi + 2.0 * math.pi * j / segs
            p = Vector((r * math.sin(a), -r * math.cos(a) * y_scale, z))
            if deform is not None:
                p = deform(p)
            ring.append(bm.verts.new(p))
        rings.append(ring)

    def u_of(j):
        return j / segs

    for i in range(len(rings) - 1):
        a, b = rings[i], rings[i + 1]
        for j in range(segs):
            j1 = (j + 1) % segs
            if len(a) == 1:
                vs = [a[0], b[j1], b[j]]
                us = [(j + 0.5) / segs, u_of(j + 1), u_of(j)]
            elif len(b) == 1:
                vs = [a[j], a[j1], b[0]]
                us = [u_of(j), u_of(j + 1), (j + 0.5) / segs]
            else:
                vs = [a[j], a[j1], b[j1], b[j]]
                us = [u_of(j), u_of(j + 1), u_of(j + 1), u_of(j)]
            try:
                f = bm.faces.new(vs)
            except ValueError:
                continue
            for loop, u in zip(f.loops, us):
                loop[uv].uv = (u, v_of(loop.vert.co.z) if v_of else 0.0)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return obj_from_bm(name, bm, material, subdiv)


def tube(name, points, radius, material, segs=8, subdiv=1):
    """A thin round tube along a polyline, closed at both ends."""
    bm = bmesh.new()
    rings = []
    pts = [Vector(p) for p in points]
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        n = t.orthogonal().normalized()
        b = t.cross(n)
        rings.append([bm.verts.new(p + (n * math.cos(2 * math.pi * k / segs) + b * math.sin(2 * math.pi * k / segs)) * radius)
                      for k in range(segs)])
    for i in range(len(rings) - 1):
        for k in range(segs):
            bm.faces.new([rings[i][k], rings[i][(k + 1) % segs], rings[i + 1][(k + 1) % segs], rings[i + 1][k]])
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return obj_from_bm(name, bm, material, subdiv)


def ribbon(name, path, widths, thick, material, segs=10, subdiv=1):
    """A flattened, tapering tube along path (points, each with its surface normal): wide along the
    surface, thin off it; a lock of hair."""
    bm = bmesh.new()
    rings = []
    for i, (p, n) in enumerate(path):
        t = (path[min(i + 1, len(path) - 1)][0] - path[max(i - 1, 0)][0]).normalized()
        side = t.cross(n).normalized()
        up = side.cross(t).normalized()
        w, h = widths[i], thick * (0.4 + 0.6 * widths[i] / max(widths))
        rings.append([bm.verts.new(p + side * math.cos(2 * math.pi * k / segs) * w + up * math.sin(2 * math.pi * k / segs) * h)
                      for k in range(segs)])
    for i in range(len(rings) - 1):
        for k in range(segs):
            bm.faces.new([rings[i][k], rings[i][(k + 1) % segs], rings[i + 1][(k + 1) % segs], rings[i + 1][k]])
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return obj_from_bm(name, bm, material, subdiv)


def smooth01(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def join(name, objs, origin=None):
    for o in objs:
        for m in o.modifiers:
            pass
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    for o in objs:
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    if origin is not None:
        cursor = bpy.context.scene.cursor
        cursor.location = origin
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    return ob


# ---- the kimono's cloth ----

def kimono_texture(collar=True, sy=1.0):
    """512 x 512: the kimono purple with pale five-petal flowers and, at the top front, the white
    collar's V (the body's lathe maps z 0.95 to v 0 and z 0.15 to v 1; u round, the front at 0.5)."""
    w = h = 512
    srgb = lambda c: [v / 255.0 for v in c]     # a byte image holds sRGB values
    img = np.zeros((h, w, 4), np.float32)
    img[:, :] = [*srgb(KIMONO), 1.0]
    rng = np.random.default_rng(7)
    yy, xx = np.mgrid[0:h, 0:w]
    petal = np.array([*srgb(FLOWER), 1.0])
    middle = np.array([*srgb(tuple(int(a * 0.6 + b * 0.4) for a, b in zip(KIMONO, FLOWER))), 1.0])
    placed = []
    while len(placed) < 15:
        cx, cy = rng.integers(0, w), rng.integers(40, h - 20)
        if any((cx - px) ** 2 + ((cy - py) * sy) ** 2 < 95 ** 2 for px, py in placed):
            continue
        placed.append((cx, cy))
        for k in range(5):
            a = 2 * math.pi * k / 5 - math.pi / 2
            px, py = cx + math.cos(a) * 15, cy + math.sin(a) * 15 / sy
            dx = (xx - px + w / 2) % w - w / 2
            img[(dx ** 2 + ((yy - py) * sy) ** 2) <= 13 ** 2] = petal
        dx = (xx - cx + w / 2) % w - w / 2
        img[(dx ** 2 + ((yy - cy) * sy) ** 2) <= 7 ** 2] = middle
    # the collar: the lapels crossing in a V at the front, each edged with a white band, the neck's skin
    # inside the V's top
    for y in range(0, 78 if collar else 0):
        half = (1.0 - y / 78.0) * 60
        img[y, int(w / 2 - half - 13):int(w / 2 + half + 13)] = [*srgb(COLLAR), 1.0]
        if half > 1:
            img[y, int(w / 2 - half):int(w / 2 + half)] = [*srgb(SKIN), 1.0]
    name = "kimono" if collar else "sleeve"
    im = bpy.data.images.new(name, w, h, alpha=True)
    im.pixels = img[::-1].ravel()          # Blender's rows run bottom up
    im.filepath_raw = os.path.abspath(os.path.join(OUT, name + ".png"))
    im.file_format = "PNG"
    im.save()
    return im


# ---- the head ----

def head_point(d):
    """The head's surface in the unit direction d from its middle: a broad, slightly squared head with
    a flatter crown, full low cheeks and a soft narrower chin."""
    x, y, z = d.x, d.y, d.z
    # squarer: push the in-between directions out (a superellipse feel round the sides)
    sq = 1.0 + 0.035 * (abs(x) * abs(z) * 4.0) + 0.03 * (abs(x) * abs(y) * 4.0)
    p = Vector((x * 0.5, y * 0.47, z * 0.43)) * sq * 1.06
    if z > 0.35:
        p.z -= 0.05 * (z - 0.35)                       # a flatter crown
    if z < -0.45:
        k = (-z - 0.45) / 0.55
        p.x *= 1.0 - 0.12 * k                           # a softer, narrower chin
        p.y *= 1.0 - 0.06 * k
    # the cheeks: full and low at the front
    for side in (-1, 1):
        c = Vector((side * 0.52, -0.72, -0.45)).normalized()
        w = max(0.0, d.dot(c))
        p += d * 0.075 * smooth01(0.78, 1.0, w)
    return p


def head_dir(phi, v):
    """The unit direction phi radians round from the front (-Y; + toward her left, +X) and v down from
    the crown (0) to the chin (1)."""
    th = v * math.pi
    return Vector((math.sin(th) * math.sin(phi), -math.sin(th) * math.cos(phi), math.cos(th)))


def on_head(phi, v, lift=0.0):
    d = head_dir(phi, v)
    p = head_point(d)
    eps = 0.01
    n = (head_point(head_dir(phi + eps, v)) - head_point(head_dir(phi - eps, v))).cross(
        head_point(head_dir(phi, v + eps)) - head_point(head_dir(phi, v - eps))).normalized()
    if n.dot(d) < 0:
        n = -n
    return HEAD_C + p + n * lift, n


def frame(n, up=Vector((0, 0, 1)), roll=0.0):
    """A basis whose z is the normal n, y as near world up as it can be, turned roll degrees about n."""
    x = up.cross(n)
    if x.length < 1e-4:
        x = Vector((1, 0, 0))
    x.normalize()
    y = n.cross(x).normalized()
    r = math.radians(roll)
    x, y = x * math.cos(r) + y * math.sin(r), -x * math.sin(r) + y * math.cos(r)
    return Matrix((x, y, n)).transposed()


def bangs(phi):
    """The bangs' lower edge: swept down to her right (-phi), as in the concept: high at the part over
    her left eye, low over her right brow, a soft wave between."""
    base = 0.29 + 0.125 * smooth01(-0.9, 0.85, -phi)
    tips = 0.0
    for g in (PART - a for a in GROOVES):           # where the grooves reach the edge
        tips -= 0.03 * max(0.0, 1.0 - abs(phi - g) / 0.16) ** 2
    return base + tips


def fringe(phi, v):
    """How far the hair's shell swells out over the forehead: the bangs' soft mass, fullest just above
    their edge and on the swept side, nothing round the back."""
    front = max(0.0, 1.0 - abs(phi) / 1.15)
    edge = bangs(phi) if abs(phi) < 0.95 else 0.35
    t = max(0.0, min(1.0, v / edge))
    swell = 0.1 * front ** 0.7 * math.sin(math.pi * t ** 1.6) * (0.8 + 0.2 * smooth01(0.9, -0.6, phi))
    return swell - locks(phi, v)


GROOVES = ()   # how far each crease between the locks sweeps from the part
PART = 0.42          # the part, over her left eye (+phi): the bangs sweep from it down to her right


def locks(phi, v):
    """How deep the creases between the bangs' locks cut in: the part from the crown down to the
    forehead, and three grooves curving from it down across the forehead to her right, so the bangs
    read as chunky swept locks, as in the concept, not one smooth bowl."""
    cut = 0.0
    # the part: a narrow furrow along PART from the crown down to the bangs' edge
    if abs(phi - PART) < 0.1 and v < bangs(PART) + 0.02:
        w = 1.0 - abs(phi - PART) / 0.1
        cut = max(cut, 0.025 * w * w * smooth01(0.04, 0.16, v))
    if abs(phi) > 1.2:
        return cut
    # the grooves: each starts at the part and sweeps further to her right as it goes down
    edge = bangs(phi)
    t = max(0.0, min(1.0, v / edge))
    for a in GROOVES:
        g = PART - a * smooth01(0.1, 1.0, t) ** 1.2
        d = abs(phi - g)
        if d < 0.15 and t > 0.3:
            w = 0.5 + 0.5 * math.cos(math.pi * d / 0.15)
            cut = max(cut, 0.032 * w * smooth01(0.3, 0.75, t))
    return cut


def hairline(phi):
    """v of the hair's edge round the head: the bangs over the forehead, side locks down in front of the
    ears to the cheek, up over the ears, down to the nape behind."""
    s = abs(phi)
    edge = bangs(math.copysign(0.95, phi))
    if s < 0.95:
        return bangs(phi)
    if s < 1.25:
        return edge + (0.64 - edge) * smooth01(0.95, 1.2, s)
    if s < 1.75:
        return 0.64 + (0.46 - 0.64) * smooth01(1.25, 1.45, s)
    return 0.47 + (0.78 - 0.47) * smooth01(1.75, 2.1, s)


def build_head():
    parts = []
    skin = mat("skin", SKIN)
    hair = mat("hair", HAIR, rough=0.45)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=48, v_segments=32, radius=1.0)
    for v in bm.verts:
        v.co = HEAD_C + head_point(v.co.normalized())
    parts.append(obj_from_bm("skull", bm, skin, 2))
    # the neck
    parts.append(lathe("neck", [(0.0, 0.9), (0.085, 0.9), (0.08, 1.1), (0.0, 1.1)], skin, segs=16))
    # ears
    for side in (-1, 1):
        p, n = on_head(side * math.pi / 2 - side * 0.08, 0.6, 0.13)
        parts.append(ellipsoid("ear", p, (0.115, 0.145, 0.075), skin, frame(n)))
    # the eyes, drawn as the concept does: a round white with a tall dark-brown iris toward the nose,
    # matte, a dark lid line arching over the top and down the outer side, set wide apart
    iris = mat("iris", IRIS, rough=0.6)
    white = mat("white", WHITE, rough=0.6)
    lid = mat("lid", EYE)
    for side in (-1, 1):
        p, n = on_head(side * EYE_PHI, 0.56, -0.008)
        b = frame(n)
        parts.append(ellipsoid("white", p, (0.112, 0.122, 0.03), white, b))
        parts.append(ellipsoid("iris", p + b @ Vector((-side * 0.03, -0.006, 0.014)), (0.074, 0.104, 0.024), iris, b))
        parts.append(ellipsoid("glint", p + b @ Vector((-side * 0.05, 0.04, 0.032)), (0.014, 0.014, 0.006), white, b))
        arc = []
        for i in range(13):
            a = math.radians(-18 + 158 * i / 12)
            arc.append(p + b @ Vector((side * math.cos(a) * 0.108, math.sin(a) * 0.117 + 0.002, 0.008)))
        parts.append(tube("lid", arc, 0.015, lid))
        # the brow: a short thick dash, high on the forehead
        q, m = on_head(side * (EYE_PHI + 0.02), 0.42, 0.014)
        bb = frame(m)
        parts.append(tube("brow", [q + bb @ Vector((-0.045, -0.005, 0)), q + bb @ Vector((0, 0.004, 0)), q + bb @ Vector((0.045, -0.005, 0))], 0.028, mat("brow", HAIR)))
        # blush: soft, in rings from the skin's tone to the full pink, low and out on the cheek
        for k, (rx, ry, lift) in enumerate([(0.135, 0.1, -0.017), (0.1, 0.075, -0.013), (0.066, 0.05, -0.009)]):
            f = 0.3 + 0.3 * k
            tone = tuple(int(sc + (bc - sc) * f) for sc, bc in zip(SKIN, BLUSH))
            q, m = on_head(side * (EYE_PHI + 0.12), 0.675, lift)
            parts.append(ellipsoid("blush", q, (rx, ry, 0.02), mat("blush%d" % k, tone), frame(m)))
    # a small round pink nose
    q, m = on_head(0.0, 0.625, -0.004)
    parts.append(ellipsoid("nose", q, (0.032, 0.026, 0.016), mat("nose", BLUSH), frame(m)))
    # a small smile
    pts = []
    for i in range(9):
        t = -1 + 2 * i / 8
        q, _ = on_head(t * 0.15, 0.68 + 0.03 * (1 - t * t), 0.003)
        pts.append(q)
    parts.append(tube("mouth", pts, 0.012, mat("mouth", MOUTH)))
    # the hair cap: a grid over the head from the crown down to the hairline itself, so its edge follows
    # the line smoothly, a little bigger than the head, thickened inward into a heavy rounded rim
    bm = bmesh.new()
    cols, rows = 224, 40
    top = bm.verts.new(HEAD_C + Vector((0, 0.01, 0.01)) + head_point(Vector((0, 0, 1))) * HAIR_S)
    grid = []
    for i in range(1, rows + 1):
        row = []
        for j in range(cols):
            phi = -math.pi + 2 * math.pi * j / cols
            v = hairline(phi) * i / rows
            d = head_dir(phi, v)
            row.append(bm.verts.new(HEAD_C + Vector((0, 0.01, 0.01)) + head_point(d) * HAIR_S + d * fringe(phi, v)))
        grid.append(row)
    for j in range(cols):
        bm.faces.new([top, grid[0][(j + 1) % cols], grid[0][j]])
    for i in range(rows - 1):
        for j in range(cols):
            j1 = (j + 1) % cols
            bm.faces.new([grid[i][j], grid[i][j1], grid[i + 1][j1], grid[i + 1][j]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    capo = obj_from_bm("cap", bm, hair, 0)
    sol = capo.modifiers.new("thick", "SOLIDIFY")
    sol.thickness = 0.1
    sol.offset = -1.0
    sub = capo.modifiers.new("subdiv", "SUBSURF")
    sub.levels = sub.render_levels = 2
    parts.append(capo)
    # fuller hair at the temples
    for side in (-1, 1):
        parts.append(ellipsoid("temple", HEAD_C + Vector((side * 0.5, 0.05, 0.12)), (0.15, 0.28, 0.24), hair))
        # the side hair falling in front of the ears to the cheeks
        parts.append(ellipsoid("side", HEAD_C + Vector((side * 0.5, -0.12, -0.05)), (0.09, 0.13, 0.23), hair, Matrix.Rotation(math.radians(side * 8), 3, "Y")))
    # the bun at the back of the crown, its red band at the base, the flower on her left side
    bun = HEAD_C + Vector((0.0, 0.33, 0.46))     # on the crown, a little back, clear of the full hair as in the concept
    parts.append(ellipsoid("bun", bun, (0.24, 0.2, 0.175), hair))
    to_head = (HEAD_C - bun).normalized()
    ring = []
    rb = frame(-to_head)
    for i in range(33):
        a = 2 * math.pi * i / 32
        ring.append(bun + to_head * 0.07 + rb @ Vector((math.cos(a) * 0.168, math.sin(a) * 0.168, 0)) * 1.12)
    parts.append(tube("band", ring, 0.048, mat("cord", CORD)))
    fl = bun + Vector((0.18, -0.02, -0.08))
    fb = frame(Vector((0.85, -0.45, 0.3)).normalized())
    for k in range(5):
        a = 2 * math.pi * k / 5
        parts.append(ellipsoid("petal", fl + fb @ Vector((math.cos(a) * 0.075, math.sin(a) * 0.075, 0)), (0.06, 0.06, 0.032), mat("cord", CORD), fb))
    parts.append(ellipsoid("bud", fl + fb @ Vector((0, 0, 0.02)), (0.028, 0.028, 0.02), mat("bud", BUD), fb))
    return join("head", parts, origin=HEAD_C)


# ---- the body ----

def body_radius(z):
    prof = BODY_PROFILE
    for (r0, z0), (r1, z1) in zip(prof, prof[1:]):
        if z0 <= z <= z1 and z1 > z0:
            return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
    return prof[-1][0]


BODY_PROFILE = [(0.33, 0.14), (0.325, 0.3), (0.31, 0.45), (0.295, 0.6), (0.278, 0.75), (0.26, 0.84), (0.21, 0.91)]
DEPTH = 0.86


def build_body(kimono):
    parts = []
    v_of = lambda z: 1.0 - (BODY_TOP - z) / 0.8      # Blender counts v from the image's bottom row
    prof = [(0.0, 0.14), (0.295, 0.14), (0.325, 0.155)] + BODY_PROFILE[1:] + [(0.12, 0.945), (0.0, 0.95)]
    parts.append(lathe("kimono", prof, kimono, segs=64, y_scale=DEPTH, v_of=v_of))
    obi = mat("obi", OBI)
    parts.append(lathe("obi", [(0.292, 0.59), (0.31, 0.6), (0.314, 0.665), (0.305, 0.74), (0.285, 0.75)], obi, segs=64, y_scale=DEPTH))
    ring = []
    for i in range(65):
        a = 2 * math.pi * i / 64
        ring.append((math.sin(a) * 0.316, -math.cos(a) * 0.316 * DEPTH, 0.632))
    parts.append(tube("cord", ring, 0.013, mat("cord", CORD), segs=6))
    # the apron: a curved panel on the skirt's front, gathered under the obi
    bm = bmesh.new()
    rows, cols = 12, 18
    grid = []
    for i in range(rows + 1):
        z = 0.24 + (0.6 - 0.24) * i / rows
        r = body_radius(z) + 0.014
        row = []
        for j in range(cols + 1):
            a = -0.92 + 1.84 * j / cols
            row.append(bm.verts.new((math.sin(a) * r, -math.cos(a) * r * DEPTH, z)))
        grid.append(row)
    for i in range(rows):
        for j in range(cols):
            bm.faces.new([grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]])
    ap = obj_from_bm("apron", bm, mat("apron", APRON), 0)
    s = ap.modifiers.new("thick", "SOLIDIFY")
    s.thickness = 0.014
    sub = ap.modifiers.new("subdiv", "SUBSURF")
    sub.levels = sub.render_levels = 2
    parts.append(ap)
    # the bow at the back: two lobes pinched into a knot, two short tails
    back = body_radius(0.68) * DEPTH
    for side in (-1, 1):
        def pinch(p, side=side, r=(0.2, 0.12, 0.165)):
            u = Vector((p.x / r[0], p.y / r[1], p.z / r[2]))
            m = (u.x ** 4 + u.y ** 4 + u.z ** 4) ** 0.25        # the sphere pushed out toward a rounded box
            p = p / max(m, 1e-6) * 0.97
            k = 0.4 + 0.6 * smooth01(-0.16, 0.03, p.x * side)
            return Vector((p.x, p.y * k * 0.75, p.z * k))
        c = Vector((side * 0.18, back + 0.075, 0.69))
        parts.append(ellipsoid("lobe", c, (0.2, 0.12, 0.165), obi, Matrix.Rotation(math.radians(side * -8), 3, "Y"), pinch))
        parts.append(ellipsoid("tail", Vector((side * 0.06, back + 0.03, 0.56)), (0.05, 0.03, 0.105), obi,
                               Matrix.Rotation(math.radians(side * 14), 3, "Y")))
    parts.append(ellipsoid("knot", Vector((0, back + 0.12, 0.68)), (0.06, 0.05, 0.075), mat("obi_knot", tuple(int(c * 0.93) for c in OBI))))
    return join("body", parts, origin=Vector((0, 0, 0)))


def build_arm(side, kimono):
    shoulder = Vector((side * 0.235, 0.0, 0.875))
    def drop(p):
        if p.y > 0.0 and p.z < shoulder.z - 0.2:
            p = p.copy()
            p.z -= 0.07 * min(1.0, p.y / 0.13) * smooth01(shoulder.z - 0.2, shoulder.z - 0.36, p.z)
        return p
    prof = [(0.0, 0.0), (0.075, 0.0), (0.1, -0.07), (0.14, -0.18), (0.17, -0.3), (0.18, -0.4), (0.16, -0.45), (0.0, -0.455)]
    prof = [(r, shoulder.z + z) for r, z in prof]
    sleeve = lathe("sleeve", prof, kimono, segs=32, y_scale=0.9, v_of=lambda z: 1.0 - (BODY_TOP - z) / 0.8,
                   deform=lambda p: drop(p + Vector((shoulder.x, 0, 0))))
    hand = ellipsoid("hand", shoulder + Vector((0.0, -0.07, -0.44)), (0.072, 0.066, 0.076), mat("skin", SKIN))
    thumb = ellipsoid("thumb", shoulder + Vector((-side * 0.045, -0.115, -0.415)), (0.03, 0.03, 0.04), mat("skin", SKIN))
    ob = join("arm_L" if side > 0 else "arm_R", [sleeve, hand, thumb], origin=shoulder)
    ob.rotation_euler = (0.0, math.radians(-side * 22), 0.0)
    return ob


def build_leg(side):
    hip = Vector((side * 0.085, 0.0, 0.0))
    sole = ellipsoid("sole", hip + Vector((0, -0.035, 0.02)), (0.08, 0.13, 0.024), mat("sole", SOLE), shape=lambda p: Vector((p.x, p.y, max(p.z, -0.012))))
    foot = ellipsoid("tabi", hip + Vector((0, -0.04, 0.065)), (0.066, 0.105, 0.056), mat("tabi", TABI))
    ankle = lathe("ankle", [(0.0, 0.05), (0.05, 0.05), (0.048, 0.28), (0.0, 0.28)], mat("tabi", TABI), segs=16)
    ankle.location = hip
    strap = tube("strap", [hip + Vector((-0.07, -0.02, 0.05)), hip + Vector((-0.045, -0.085, 0.108)), hip + Vector((0, -0.118, 0.098)),
                           hip + Vector((0.045, -0.085, 0.108)), hip + Vector((0.07, -0.02, 0.05))], 0.015, mat("cord", CORD))
    return join("leg_L" if side > 0 else "leg_R", [sole, foot, ankle, strap], origin=hip)


BODY_MAP = [(0.0, 0.0), (0.14, 0.14), (0.24, 0.34), (0.59, 0.84), (0.75, 1.06), (0.95, 1.38)]
BODY_WIDE = 1.12
SLEEVE_STRETCH = 1.25


def body_z(z):
    """The old short body's height z on the stretched one."""
    for (a, b), (c, d) in zip(BODY_MAP, BODY_MAP[1:]):
        if z <= c:
            return b + (d - b) * (z - a) / (c - a)
    a, b = BODY_MAP[-2]
    c, d = BODY_MAP[-1]
    return d + (d - b) / (c - a) * (z - c)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kimono = mat("kimono", KIMONO, kimono_texture(sy=1.65))
    legs = [build_leg(1), build_leg(-1)]
    upper = bpy.data.objects.new("upper", None)
    bpy.context.collection.objects.link(upper)
    body = build_body(kimono)
    sleeve = mat("sleeve", KIMONO, kimono_texture(False, sy=SLEEVE_STRETCH))
    arms = [build_arm(1, sleeve), build_arm(-1, sleeve)]
    head = build_head()
    # the concept's figure: the body below the chin about 1.7 heads tall, so the parts built short are
    # stretched upward here (the obi high under the chest, the apron to the shins, the hem over the ankles)
    for v in body.data.vertices:
        v.co = Vector((v.co.x * BODY_WIDE, v.co.y * BODY_WIDE, body_z(v.co.z)))
    for arm in arms:
        arm.data.transform(Matrix.Diagonal((1.0, 1.0, SLEEVE_STRETCH, 1.0)))
        arm.data.transform(Matrix.Diagonal((BODY_WIDE, BODY_WIDE, 1.0, 1.0)))
        arm.location = Vector((arm.location.x * BODY_WIDE, arm.location.y, body_z(arm.location.z)))
    head.location.z += body_z(BODY_TOP) - BODY_TOP - 0.06      # the chin a little into the collar
    for o in [body, head] + arms:
        o.parent = upper
    path = os.path.abspath(os.path.join(OUT, "fumi.glb"))
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True, export_yup=True)
    print("fumi_model: wrote", path)
    if HD:
        render_hd()


def render_hd():
    scene = bpy.context.scene
    for engine in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "BLENDER_WORKBENCH"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            continue
    scene.render.resolution_x = 720
    scene.render.resolution_y = 900
    scene.render.film_transparent = True             # laid on a warm white afterwards
    scene.view_settings.view_transform = "Standard"     # the colours as picked, not AgX's greyed ones
    world = bpy.data.worlds.new("w")
    scene.world = world
    try:
        world.use_nodes = True
    except AttributeError:
        pass
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (*lin((255, 246, 242)), 1)
    bg.inputs["Strength"].default_value = 0.6
    for energy, direction, colour in [(2.0, (0.5, 0.65, -0.6), (255, 240, 225)), (0.55, (-0.7, 0.3, -0.3), (225, 232, 255))]:
        sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        sun.data.energy = energy
        sun.data.angle = math.radians(25)
        sun.data.color = lin(colour)
        sun.rotation_euler = Vector(direction).normalized().to_track_quat("-Z", "Y").to_euler()
        bpy.context.collection.objects.link(sun)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 2.8
    bpy.context.collection.objects.link(cam)
    scene.camera = cam
    target = Vector((0, 0, 1.22))
    print("fumi_model: hd engine", scene.render.engine)
    for name, yaw, pitch in [("front", 0, 8), ("three_quarter", 40, 8), ("back", 180, 8), ("game_down", 27, 30)]:
        y, p = math.radians(yaw), math.radians(pitch)
        d = Vector((math.sin(y) * math.cos(p), -math.cos(y) * math.cos(p), math.sin(p)))
        cam.location = target + d * 10
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.abspath(os.path.join(OUT, "hd_%s.png" % name))
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(scene.render.filepath)
        px = np.array(img.pixels[:], np.float32).reshape(-1, 4)
        a = px[:, 3:4]
        px[:, :3] = px[:, :3] * a + np.array(lin((252, 247, 244)), np.float32) * (1 - a)
        px[:, 3] = 1.0
        img.pixels = px.ravel()
        img.save()
    print("fumi_model: hd pictures in", OUT)


main()
