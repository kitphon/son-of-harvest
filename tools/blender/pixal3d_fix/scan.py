"""A villager's Pixal3D scan made ready for tools/chibi3d_preview.gd, kept as it came (its own shape and
painted texture: what the user liked in Fumi's, docs/CHIBI3D.md), for any villager after Fumi:

- set to a height (feet on z = 0, centred), the texture seams welded, decimated;
- the walk's parts split off by place and colour, not by a labelling of their own (Fumi's orig.py used
  label2.py's): the arms (the sleeves with the hands) are the faces out past the body's own width at
  their height, between the sleeves' foot and the shoulder; the feet are the faces under the hem;
- `upper` (the bob), arm_L / arm_R pivots at the shoulders, leg_L / leg_R, the cut holes capped.

  blender -b --factory-startup --python scan.py -- <raw.glb> <out dir> <id> [height]

Writes <out>/<id>.glb, <out>/_parts.png (the parts in flat colours, front and side) and HD views.
The height is in the model's units, where Fumi's 2.385 is 121 px in the sprite (her bun included).
"""
import bpy, bmesh, sys, os, math
import numpy as np
from mathutils import Vector, Matrix

a = sys.argv[sys.argv.index("--") + 1:]
src, out, ident = a[0], os.path.abspath(a[1]), a[2]
HEIGHT = float(a[3]) if len(a) > 3 else 2.385
os.makedirs(out, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
ob = next(o for o in bpy.context.scene.objects if o.type == "MESH")
bpy.context.view_layer.objects.active = ob; ob.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
me = ob.data
co = np.array([v.co[:] for v in me.vertices])
mn, mx = co.min(0), co.max(0)
me.transform(Matrix.Scale(HEIGHT / (mx[2] - mn[2]), 4) @ Matrix.Translation(-Vector(((mn[0] + mx[0]) / 2, (mn[1] + mx[1]) / 2, mn[2]))))
bm = bmesh.new(); bm.from_mesh(me)
nb0 = sum(1 for e in bm.edges if e.is_boundary)
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.002)
print("open edges", nb0, "->", sum(1 for e in bm.edges if e.is_boundary))
bm.to_mesh(me); bm.free(); me.update()
d = ob.modifiers.new("dec", "DECIMATE"); d.ratio = 0.25
bpy.ops.object.modifier_apply(modifier="dec")
print("faces", len(me.polygons))


def loose(bm):
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.delete(bm, geom=[e for e in bm.edges if not e.link_faces], context="EDGES")


co = np.array([v.co[:] for v in me.vertices])
# the scan turned back about the vertical: Pixal3D's figure can come out turned a little from its
# picture's (Sayo's about 25 degrees toward her right, so the game's "down" picture looked straight at
# the viewer); YAW degrees about z, positive turning her to her left, picked by eye against Fumi's
YAW = float(os.environ.get("YAW", "0"))
if YAW:
    me.transform(Matrix.Rotation(math.radians(YAW), 4, "Z"))
    co = np.array([v.co[:] for v in me.vertices])
    print("turned by", YAW)
# centred on the body itself (the slice of its lower clothes, z 0.3-0.6), not on the whole box: a flower
# or hairpin on one side moved the middle off the body, and the feet and arms split unevenly
m = (co[:, 2] > 0.3) & (co[:, 2] < 0.6)
mid = Vector((float(co[m, 0].min() + co[m, 0].max()) / 2, float(co[m, 1].min() + co[m, 1].max()) / 2, 0.0))
me.transform(Matrix.Translation(-mid))
print("centred on the body by", tuple(round(v, 3) for v in mid))
# HEAD_TILT=deg,neck_z: the head turned back (positive) about the neck, the turn eased in over the
# 0.12 below the neck so the collar does not tear (Shino's arms-down scan bowed her head: her fringe
# hid her eyes from the game's high camera)
if os.environ.get("HEAD_TILT"):
    _ht = [float(v) for v in os.environ["HEAD_TILT"].split(",")]
    _ang, _nz = math.radians(_ht[0]), _ht[1]
    _ny = float(np.mean([v.co.y for v in me.vertices if abs(v.co.z - _nz) < 0.03] or [0.0]))
    for v in me.vertices:
        w = min(1.0, max(0.0, (v.co.z - (_nz - 0.12)) / 0.12))
        if w <= 0.0:
            continue
        a = _ang * w
        y, z = v.co.y - _ny, v.co.z - _nz
        v.co.y = _ny + y * math.cos(a) + z * math.sin(a)
        v.co.z = _nz - y * math.sin(a) + z * math.cos(a)
    print("head tilted by", _ht[0])
# BUN=cx,cy,cz,r,hx,hy,hz,s[,dx,dy,dz]: a hair bun pulled in toward the head's middle (hx,hy,hz) by s
# (0..1, 1 keeps it) and moved by (dx,dy,dz): the vertices within r of the bun's middle fully, easing
# out to none at 1.5 r (Shino's arms-down scan grew a tall bun standing out behind: past the
# picture's top and its side, two heads from behind)
if os.environ.get("BUN"):
    _b = [float(v) for v in os.environ["BUN"].split(",")]
    _bc, _r, _hc, _s = Vector(_b[0:3]), _b[3], Vector(_b[4:7]), _b[7]
    _mv = Vector(_b[8:11]) if len(_b) >= 11 else Vector((0.0, 0.0, 0.0))
    for v in me.vertices:
        d = (v.co - _bc).length
        w = 1.0 if d <= _r else max(0.0, 1.0 - (d - _r) / (0.5 * _r))
        if w > 0.0:
            v.co = v.co.lerp(_hc + (v.co - _hc) * _s + _mv, w)
    print("bun pulled in by", _s)
# FACE_SLIM=zlo,zhi,s[,ymax]: the face narrowed toward the middle line below the eyes, nothing at zhi (the
# eyes) easing to s at zlo (the chin), only the front of the head (y < ymax, default 0.1) so the hair down
# the back keeps its width (Mio's scan: round full cheeks, her face read too fat and a boy's, the user)
if os.environ.get("FACE_SLIM"):
    _fs = [float(v) for v in os.environ["FACE_SLIM"].split(",")]
    _zlo, _zhi, _sl = _fs[0], _fs[1], _fs[2]
    _ym = _fs[3] if len(_fs) > 3 else 0.1
    for v in me.vertices:
        if _zlo - 0.06 < v.co.z < _zhi and v.co.y < _ym:
            t = min(1.0, max(0.0, (_zhi - v.co.z) / (_zhi - _zlo)))
            if v.co.z < _zlo:            # under the chin, eased back to none over 0.06 (the collar stays)
                t *= max(0.0, (v.co.z - (_zlo - 0.06)) / 0.06)
            v.co.x *= 1.0 - (1.0 - _sl) * t
    print("face slimmed to", _sl)
co = np.array([v.co[:] for v in me.vertices])
cent = np.array([p.center[:] for p in me.polygons])
# the width profile: the half-width of the faces near the middle line (|y - the body's middle| small),
# slice by slice; the body's own width is the narrowest the figure gets in its middle part
def half_widths(c, step=0.02):
    out_ = {}
    for z in np.arange(0.0, HEIGHT, step):
        m = (c[:, 2] >= z) & (c[:, 2] < z + step)
        if m.sum() > 5:
            out_[round(z, 2)] = (np.abs(c[m, 0]).max(), m.sum())
    return out_
prof = half_widths(cent)
for z in sorted(prof):
    if round(z * 50) % 5 == 0:
        print("z %.2f half-width %.3f" % (z, prof[z][0]))
# the arms: the sleeves stand out from the body's sides. A face is an arm's when there is empty space
# between it and the body at its height: looked for along x, row by row, as a gap in the faces' x
ARM_TOP = float(os.environ.get("ARM_TOP", "0"))     # set by hand after a first look, if needed
ARM_BOT = float(os.environ.get("ARM_BOT", "0"))
BODY_HALF = float(os.environ.get("BODY_HALF", "0"))
FEET_TOP = float(os.environ.get("FEET_TOP", "0"))
# each face's texture colour (stored sRGB values), for the hair and the clothes
mat = me.materials[0]
img = None
for n in mat.node_tree.nodes:
    if n.type == "BSDF_PRINCIPLED" and n.inputs["Base Color"].links:
        img = n.inputs["Base Color"].links[0].from_node.image
W, H = img.size
px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
uvd = me.uv_layers.active.data
# each face from its own material's image: a grafted scan (graft.py: one scan's head on another's body)
# carries two textures
_imgs = {}
for _i, _mt in enumerate(me.materials):
    for n in _mt.node_tree.nodes:
        if n.type == "BSDF_PRINCIPLED" and n.inputs["Base Color"].links:
            _im = n.inputs["Base Color"].links[0].from_node.image
            _imgs[_i] = px if _im == img else np.array(_im.pixels[:], dtype=np.float32).reshape(_im.size[1], _im.size[0], 4)
col = np.zeros((len(cent), 3))
for poly in me.polygons:
    u = sum((uvd[li].uv for li in poly.loop_indices), Vector((0, 0))) / poly.loop_total
    _px = _imgs.get(poly.material_index, px)
    _H, _W = _px.shape[:2]
    col[poly.index] = _px[min(_H - 1, max(0, int(u.y * _H))), min(_W - 1, max(0, int(u.x * _W))), :3]
dark = col.max(1) < 0.25                                  # hair
# the hair's colour (HAIR_GAIN r,g,b: each hair texel scaled by it, measured in the pixel pictures
# against the design; Sayo's scan painted it near black where the design's is a mid brown). Only the
# hair: the dark faces in one large joined stretch; the eyes, brows and eye lines are small dark
# islands in the skin and are left. Their UV triangles drawn into a mask, the dark texels in it scaled,
# written into a new image (an edited packed one kept its old bytes in the glTF export: Fumi's towel).
HAIR_GAIN = os.environ.get("HAIR_GAIN", "")
if HAIR_GAIN:
    gain_h = np.array([float(v) for v in HAIR_GAIN.split(",")])
    bmh = bmesh.new(); bmh.from_mesh(me); bmh.faces.ensure_lookup_table()
    # the hair's faces: its brown up to its sheen (a lighter brown; left out at a cut of 0.3, the sheen
    # kept its own colour as a lighter patch on the crown), red not under blue (not the navy obi)
    # HAIR_BLUE: how far blue may stand over red (Mio's tl4 scan painted her hair a bluish black, blue 0.05
    # over red); HAIR_ZMIN: hair only above this height then, so the navy jacket's shadows stay navy
    _hb = float(os.environ.get("HAIR_BLUE", "0.02"))
    darkh = (col.max(1) < 0.45) & (col[:, 0] >= col[:, 2] - _hb) & (col[:, 0] - col[:, 2] < 0.3)
    if os.environ.get("HAIR_ZMIN"):
        darkh &= cent[:, 2] > float(os.environ["HAIR_ZMIN"])
    seen = np.zeros(len(col), bool); comps = []
    for f0 in range(len(col)):
        if not darkh[f0] or seen[f0]:
            continue
        stack = [f0]; seen[f0] = True; comp = []
        while stack:
            i = stack.pop(); comp.append(i)
            for e in bmh.faces[i].edges:
                for f2 in e.link_faces:
                    j = f2.index
                    if darkh[j] and not seen[j]:
                        seen[j] = True; stack.append(j)
        comps.append(comp)
    comps.sort(key=len, reverse=True)
    total = int(darkh.sum())
    # the face: the skin faces on the head's front (its box across and up, and how far forward); a dark
    # stretch lying inside it is an eye, a brow or a lid line, every other one is hair (a size cut left
    # small hair pieces dark: a jagged seam over the crown, dots on the back)
    cz = cent[:, 2]
    skin_f = (col[:, 0] > 0.75) & (col[:, 0] - col[:, 2] > 0.15) & (col[:, 1] > 0.5) & (cz > HEIGHT * 0.5)
    sk = cent[skin_f]
    fy = np.percentile(sk[:, 1], 50)
    front_sk = sk[sk[:, 1] < fy]
    fx0, fx1 = np.percentile(front_sk[:, 0], [3, 97]); fz0, fz1 = np.percentile(front_sk[:, 2], [3, 97])
    def in_face(c_):
        m_ = cent[c_]
        mid = m_.mean(0)
        return fx0 < mid[0] < fx1 and fz0 < mid[2] < fz1 and mid[1] < fy and len(c_) < 0.05 * total
    # and above the knees: the sandals' dark soles are dark stretches too
    hair_c = [c for c in comps if not in_face(c) and cent[c][:, 2].mean() > HEIGHT * 0.3]
    eye_c = [c for c in comps if in_face(c)]
    hair_faces = [i for c in hair_c for i in c]
    eye_faces = [i for c in eye_c for i in c]
    print("hair: dark stretches", len(comps), "of", total, "faces;", len(eye_c), "in the face left (",
          sum(len(c) for c in eye_c), "faces), the rest", len(hair_faces), "faces tinted")
    mk = np.zeros((H, W), bool)                   # in Image.pixels' rows (from the bottom), like uv.y
    uvl = bmh.loops.layers.uv.active
    def fill(a_, b_, c_):
        x0, x1 = int(max(0, min(a_[0], b_[0], c_[0]) - 1)), int(min(W - 1, max(a_[0], b_[0], c_[0]) + 1))
        y0, y1 = int(max(0, min(a_[1], b_[1], c_[1]) - 1)), int(min(H - 1, max(a_[1], b_[1], c_[1]) + 1))
        if x1 < x0 or y1 < y0:
            return
        gy, gx = np.mgrid[y0:y1 + 1, x0:x1 + 1] + 0.5
        d = (b_[1] - c_[1]) * (a_[0] - c_[0]) + (c_[0] - b_[0]) * (a_[1] - c_[1])
        if abs(d) < 1e-9:
            return
        l1 = ((b_[1] - c_[1]) * (gx - c_[0]) + (c_[0] - b_[0]) * (gy - c_[1])) / d
        l2 = ((c_[1] - a_[1]) * (gx - c_[0]) + (a_[0] - c_[0]) * (gy - c_[1])) / d
        e = 0.5 / max(abs(d), 1.0) ** 0.5      # half a texel of slack at the edges
        inside = (l1 >= -e) & (l2 >= -e) & (1 - l1 - l2 >= -e)
        mk[y0:y1 + 1, x0:x1 + 1] |= inside
    for i in eye_faces:
        pts = [(l[uvl].uv.x * W, l[uvl].uv.y * H) for l in bmh.faces[i].loops]
        for k in range(1, len(pts) - 1):
            fill(pts[0], pts[k], pts[k + 1])
    eye_mk = mk.copy(); mk[:] = False
    for i in hair_faces:
        pts = [(l[uvl].uv.x * W, l[uvl].uv.y * H) for l in bmh.faces[i].loops]
        for k in range(1, len(pts) - 1):
            fill(pts[0], pts[k], pts[k + 1])
    bmh.free()
    # grown 2 texels (the seams' edge texels), never into the eyes' own
    def grow(m_):
        g = m_.copy()
        g[1:] |= m_[:-1]; g[:-1] |= m_[1:]; g[:, 1:] |= m_[:, :-1]; g[:, :-1] |= m_[:, 1:]
        return g
    eye_g = grow(grow(eye_mk))
    core = mk & ~eye_g
    mk = grow(grow(mk)) & ~eye_g
    t = px[..., :3]
    # inside the hair's own faces its highlights too (left out, they showed as light streaks once the
    # rest was one brown); in the grown seam band only the dark texels
    sel = (core & (t.max(-1) < 0.7)) | (mk & (t.max(-1) < 0.35))
    # one brown for all of it, the scan's own light and dark kept only in part (HAIR_EVEN, the power on
    # each texel's brightness against the hair's middle): scaled texel by texel, the scan's uneven
    # painting came out as blotches, some of them pink (the user)
    even = float(os.environ.get("HAIR_EVEN", "1"))
    if even < 1.0:
        lum_ = t[sel] @ np.array([0.3, 0.5, 0.2])
        mid_ = float(np.median(lum_))
        target = np.median(t[sel], 0) * gain_h
        t[sel] = np.clip(target[None, :] * (np.maximum(lum_, 1e-4) / mid_)[:, None] ** even, 0.0, 1.0)
        print("hair evened: one colour", np.round(target, 3), "brightness ** %.2f" % even)
    else:
        t[sel] = np.clip(t[sel] * gain_h, 0.0, 1.0)
    px[..., :3] = t
    toned = bpy.data.images.new(ident + "_tex", W, H, alpha=True)
    toned.colorspace_settings.name = img.colorspace_settings.name
    toned.pixels.foreach_set(px.ravel())
    toned.filepath_raw = os.path.join(out, ident + "_tex.png"); toned.file_format = "PNG"; toned.save()
    for n in mat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image == img:
            n.image = toned
    print("hair texels tinted", int(sel.sum()))
# NAVY_TONE=r,g,b (stored sRGB): the jacket's navy texels (blue well over green and red: b > 1.8 g and
# b > 3 r, so the grey-blue trousers, the bluish-black hair and the skin are left) turned to that colour at
# their median brightness, each texel's own light and dark kept. Mio's tl4 scan (2026-12-11) painted her
# jacket a bright royal blue where her design's is a purplish navy
if os.environ.get("NAVY_TONE"):
    _nt = np.array([float(v) for v in os.environ["NAVY_TONE"].split(",")])
    _t = px[..., :3]
    _sel = (_t[..., 2] > 1.8 * _t[..., 1]) & (_t[..., 2] > 3.0 * _t[..., 0]) & (_t[..., 2] > 0.04)
    _lum = _t[_sel] @ np.array([0.3, 0.5, 0.2])
    _mid = float(np.median(_lum)) if _sel.any() else 1.0
    print("navy texels", int(_sel.sum()), "median", np.round(np.median(_t[_sel], 0), 3) if _sel.any() else None)
    _t[_sel] = np.clip(_nt[None, :] * (np.maximum(_lum, 1e-4) / _mid)[:, None], 0.0, 1.0)
    px[..., :3] = _t
    _cur = None
    for n in mat.node_tree.nodes:
        if n.type == "TEX_IMAGE":
            _cur = n
    _ti = bpy.data.images.new(ident + "_navy", W, H, alpha=True)
    _ti.colorspace_settings.name = img.colorspace_settings.name
    _ti.pixels.foreach_set(px.ravel())
    _ti.filepath_raw = os.path.join(out, ident + "_navy.png"); _ti.file_format = "PNG"; _ti.save()
    for n in mat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image is not None and n.image.size[:] == img.size[:]:
            n.image = _ti
    # the faces' colours read from it after this
    for poly in me.polygons:
        u = sum((uvd[li].uv for li in poly.loop_indices), Vector((0, 0))) / poly.loop_total
        if poly.material_index in _imgs and _imgs[poly.material_index] is not px:
            continue
        col[poly.index] = px[min(H - 1, max(0, int(u.y * H))), min(W - 1, max(0, int(u.x * W))), :3]
CLOTH = os.environ.get("HEM_COLOUR", "")                  # the hem's colour, r,g,b in 0..1 (the kimono's)


def cloth_hue(c):
    """Faces in the clothes' own hue at any brightness (a shaded inside, a hem's dark underside): their
    colour off grey points the way the hem's does. Grey, white and black have no hue and never match."""
    ch = (col - col.mean(1, keepdims=True)) / (col.max(1, keepdims=True) + 1e-3)   # by brightness
    cc = c - c.mean()
    n = np.linalg.norm(ch, axis=1)
    return (n > 0.08) & ((ch @ cc) / (n * np.linalg.norm(cc) + 1e-9) > float(os.environ.get("CLOTH_COS", "0.9")))


grp = np.zeros(len(cent), np.int32)
if ARM_TOP > 0 and BODY_HALF > 0:
    # the sleeves and the hands, out past the body's sides, never the hair hanging beside them. A dark
    # face in the clothes' own hue is a sleeve's shaded inside, not hair: left on the body it showed as
    # a dark patch where the sleeve swung off it (Haru's green sleeves)
    hair_like = dark
    if CLOTH and os.environ.get("SLEEVE_INSIDE", "1") != "0":     # 0: Sayo's (her hair's brown is near her pink's hue)
        _c = np.array([float(v) for v in CLOTH.split(",")])
        _raw = (col @ _c) / (np.linalg.norm(col, axis=1) * np.linalg.norm(_c) + 1e-9) > 0.97
        hair_like = dark & ~(cloth_hue(_c) | _raw)
    m = (cent[:, 2] > ARM_BOT) & (cent[:, 2] < ARM_TOP) & (np.abs(cent[:, 0]) > BODY_HALF) & ~hair_like
    grp[m & (cent[:, 0] > 0)] = 1
    grp[m & (cent[:, 0] < 0)] = 2
if FEET_TOP > 0:
    m = cent[:, 2] < FEET_TOP
    # FEET_HEM=0: no clothes kept back on the body (trousers, not a kimono's hem: Mio's trouser legs stayed
    # still while her feet stepped, so her shins came through the cuffs, and the holes left at her sandals
    # were capped in the navy)
    if CLOTH and os.environ.get("FEET_HEM", "1") != "0":
        # the kimono's own hem stays on the body (moved with a foot it showed as specks: Fumi's towel),
        # its dark underside too (Haru's)
        c = np.array([float(v) for v in CLOTH.split(",")])
        # FEET_HUE_BRIGHT: only faces at least that bright count by hue (Sayo's dark red-brown sandals
        # are near her pink's hue; her shaded pink hem pieces went with the feet and showed in the walk)
        m &= (np.linalg.norm(col - c, axis=1) > 0.22) & ~(cloth_hue(c) & (col.max(1) >= float(os.environ.get("FEET_HUE_BRIGHT", "0"))))
    fx = float(np.median(cent[m, 0])) if m.any() else 0.0    # between the feet
    grp[m & (cent[:, 0] > fx)] = 3
    grp[m & (cent[:, 0] <= fx)] = 4
print("parts", np.bincount(grp, minlength=5).tolist())
ga = me.attributes.new("grp", "INT", "FACE"); ga.data.foreach_set("value", grp)
cap = bpy.data.materials.new("cap")
# the caps over the cut holes show where an arm swings off the body: in the clothes' own colour (a
# test mauve showed as pale streaks down the sleeves); HEM_COLOUR is stored sRGB, made linear here
_cc = [float(v) for v in os.environ.get("HEM_COLOUR", "0.6,0.35,0.45").split(",")]
_cc = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in _cc]
cap.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*_cc, 1.0)
me.materials.append(cap)
cap_i = len(me.materials) - 1
# FEET_CAP r,g,b (stored sRGB): the caps where the feet are cut off, on the feet and the body, in the
# feet's own colour when the cut runs through them (Haru's white socks: a green cap showed on them)
feet_i = cap_i
if os.environ.get("FEET_CAP"):
    fcap = bpy.data.materials.new("feet_cap")
    _fc = [float(v) for v in os.environ["FEET_CAP"].split(",")]
    _fc = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in _fc]
    fcap.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*_fc, 1.0)
    me.materials.append(fcap)
    feet_i = len(me.materials) - 1


def split(group, name):
    bm = bmesh.new(); bm.from_mesh(ob.data)
    gk = bm.faces.layers.int["grp"]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[gk] != group], context="FACES")
    loose(bm)
    res = bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
    for f in res["faces"]:
        f.material_index = feet_i if f.calc_center_median().z < FEET_TOP + 0.04 else cap_i
    m2 = bpy.data.meshes.new(name); bm.to_mesh(m2); bm.free()
    for mt in ob.data.materials:
        m2.materials.append(mt)
    o2 = bpy.data.objects.new(name, m2); bpy.context.collection.objects.link(o2)
    return o2
body = split(0, "body"); arm_l = split(1, "arm_L_mesh"); arm_r = split(2, "arm_R_mesh")
leg_l = split(3, "leg_L"); leg_r = split(4, "leg_R")
bpy.data.objects.remove(ob)
upper = bpy.data.objects.new("upper", None); bpy.context.collection.objects.link(upper)
body.parent = upper
for mesh_ob, nm in ((arm_l, "arm_L"), (arm_r, "arm_R")):
    piv = bpy.data.objects.new(nm, None); bpy.context.collection.objects.link(piv)
    ac = np.array([v.co[:] for v in mesh_ob.data.vertices]) if len(mesh_ob.data.vertices) else np.zeros((1, 3))
    # the pivot at the shoulder: the arm's inner top (next to the body), at its middle front to back
    top = ac[ac[:, 2] > ac[:, 2].max() - 0.08]
    inner = top[np.argsort(np.abs(top[:, 0]))[: max(1, len(top) // 4)]]
    piv.location = (float(inner[:, 0].mean()), float(ac[:, 1].mean()), float(ac[:, 2].max() - 0.04))
    print(nm, "pivot", tuple(round(v, 3) for v in piv.location))
    piv.parent = upper
    mesh_ob.data.transform(Matrix.Translation(-piv.location))
    mesh_ob.parent = piv
# CUT=xlo,xhi,ylo,yhi,zlo,zhi[;...]: the body's faces whose middles lie in a box cut away, a lump the
# image-to-3D model made up standing off the cloth (Shino's brown cord loop on her back above the obi, the
# user: cut it off rather than paint it over); boxes in the final model's place (+y her back)
if os.environ.get("CUT"):
    bmc = bmesh.new(); bmc.from_mesh(body.data)
    # CUT_LIGHT=1: only the faces in a box that are not the hair's dark (Mio's tl4 scan put a yellow clip
    # into the hair under her bun: the clip goes, the hair round it stays)
    _uvc = bmc.loops.layers.uv.active
    def _light(f):
        u = sum((l[_uvc].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
        _p = _imgs.get(f.material_index, px)
        _h, _w = _p.shape[:2]
        return _p[min(_h - 1, max(0, int(u.y * _h))), min(_w - 1, max(0, int(u.x * _w))), :3].max() >= 0.25
    _only_light = os.environ.get("CUT_LIGHT", "0") != "0"
    for box in os.environ["CUT"].split(";"):
        b6 = [float(v) for v in box.split(",")]
        gone = [f for f in bmc.faces if b6[0] < f.calc_center_median().x < b6[1]
                and b6[2] < f.calc_center_median().y < b6[3] and b6[4] < f.calc_center_median().z < b6[5]
                and (not _only_light or _light(f))]
        print("cut", len(gone), "faces in", box)
        bmesh.ops.delete(bmc, geom=gone, context="FACES")
    # CUT_STRAYS=ymin,zmin,maxfaces: the scraps a cut leaves standing alone (pieces of Mio's plume next to
    # the box): joined islands of at most maxfaces faces lying wholly behind ymin and above zmin
    if os.environ.get("CUT_STRAYS"):
        _ys, _zs, _nf = [float(v) for v in os.environ["CUT_STRAYS"].split(",")]
        seen = set(); strays = []
        for f0 in bmc.faces:
            if f0.index in seen:
                continue
            isl = []; stack = [f0]; seen.add(f0.index)
            while stack:
                f1 = stack.pop(); isl.append(f1)
                for e1 in f1.edges:
                    for f2 in e1.link_faces:
                        if f2.index not in seen:
                            seen.add(f2.index); stack.append(f2)
            if len(isl) <= _nf and all(f.calc_center_median().y > _ys and f.calc_center_median().z > _zs for f in isl):
                strays += isl
        print("cut", len(strays), "stray faces")
        bmesh.ops.delete(bmc, geom=strays, context="FACES")
    loose(bmc)
    bmc.to_mesh(body.data); bmc.free(); body.data.update()
# ADD_BUN=cx,cy,cz,rx,ry,rz[,lean]: a round bun in the hair's own colour (the median of the dark faces on
# the crown) set on the head, leaning back by lean degrees (Mio's scan tied her hair in a tall plume
# standing off the back of her head; her design has a round bun on the crown with the tail hanging down
# her back: the plume cut off with CUT, this bun in its place). BUN_BAND=r,g,b (stored sRGB): a band
# round the bun's foot, where it meets the head (her design's navy tie)
if os.environ.get("ADD_BUN"):
    _ab = [float(v) for v in os.environ["ADD_BUN"].split(",")]
    _crown = dark & (cent[:, 2] > HEIGHT - 0.45) & (cent[:, 1] < 0.1)
    _hair = np.median(col[_crown], 0) if _crown.any() else np.array([0.1, 0.07, 0.06])
    print("bun colour (texture values)", np.round(_hair, 3), "from", int(_crown.sum()))
    def _lin(v):
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    def _flat(name, rgb):
        m_ = bpy.data.materials.new(name)
        b_ = m_.node_tree.nodes["Principled BSDF"]
        b_.inputs["Base Color"].default_value = (*[_lin(float(v)) for v in rgb], 1.0)
        b_.inputs["Roughness"].default_value = 0.6
        return m_
    _lean = math.radians(_ab[6] if len(_ab) > 6 else 0.0)
    _rot = Matrix.Rotation(-_lean, 3, "X")          # the top tipped back (+y)
    def _ellipsoid(name, c_, r_, m_):
        bm_ = bmesh.new()
        bmesh.ops.create_uvsphere(bm_, u_segments=32, v_segments=16, radius=1.0)
        for v in bm_.verts:
            v.co = _rot @ Vector((v.co.x * r_[0], v.co.y * r_[1], v.co.z * r_[2])) + Vector(c_)
        for f in bm_.faces:
            f.smooth = True
        me_ = bpy.data.meshes.new(name); bm_.to_mesh(me_); bm_.free()
        me_.materials.append(m_)
        o_ = bpy.data.objects.new(name, me_); bpy.context.collection.objects.link(o_)
        o_.parent = body
        return o_
    _ellipsoid("bun", _ab[0:3], _ab[3:6], _flat("bun_hair", _hair))
    if os.environ.get("BUN_BAND"):
        _bc = [float(v) for v in os.environ["BUN_BAND"].split(",")]
        _foot = Vector(_ab[0:3]) + _rot @ Vector((0.0, 0.0, -_ab[5] * 0.62))
        _ellipsoid("bun_band", _foot, (_ab[3] * 0.86, _ab[4] * 0.86, _ab[5] * 0.16), _flat("bun_band", _bc))
    print("bun added at", _ab[0:3])
# ADD_TAIL=z,cy,hx,hy;...: a ponytail modelled as a tube down the back, an ellipse hx across and hy deep
# about (0, cy, z) at each key, from the top key to the tip, eased between keys (Catmull-Rom), both ends
# closed. Mio from one front view (2026-12-11): the front hides her tail, so no seed of the single-view
# scan made one; the keys are read off the turnaround views she was approved by (build/mio_mv/
# turnt6300_*: its length, width from behind and depth from the side, scaled by her height) and the scan's
# own back of the head. In the hair's colour (the median of the dark faces on the back of the head, or
# TAIL_COLOUR=r,g,b stored sRGB). TAIL_BAND=r,g,b,z,cy,hx,hy,h: a band round it (her navy tie), h tall
if os.environ.get("ADD_TAIL"):
    _keys = [[float(v) for v in k.split(",")] for k in os.environ["ADD_TAIL"].split(";")]
    _back = dark & (cent[:, 2] > HEIGHT - 0.95) & (cent[:, 2] < HEIGHT - 0.6) & (cent[:, 1] > 0.2)
    if os.environ.get("TAIL_COLOUR"):
        _thc = np.array([float(v) for v in os.environ["TAIL_COLOUR"].split(",")])
    else:
        _thc = np.median(col[_back], 0) if _back.any() else np.array([0.1, 0.07, 0.06])
    print("tail colour (texture values)", np.round(_thc, 3), "from", int(_back.sum()))
    def _lin2(v):
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    def _flat2(name, rgb):
        m_ = bpy.data.materials.new(name)
        b_ = m_.node_tree.nodes["Principled BSDF"]
        b_.inputs["Base Color"].default_value = (*[_lin2(float(v)) for v in rgb], 1.0)
        b_.inputs["Roughness"].default_value = 0.6
        return m_
    def _cr(p0, p1, p2, p3, t):
        return [0.5 * (2 * b + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (-a + 3 * b - 3 * c + d) * t ** 3)
                for a, b, c, d in zip(p0, p1, p2, p3)]
    _k = [_keys[0]] + _keys + [_keys[-1]]
    _rings = []
    for i in range(1, len(_k) - 2):
        for s in range(8):
            _rings.append(_cr(_k[i - 1], _k[i], _k[i + 1], _k[i + 2], s / 8))
    _rings.append(_keys[-1])
    _seg = 24
    bmt = bmesh.new()
    _vr = []
    for z_, cy_, hx_, hy_ in _rings:
        _vr.append([bmt.verts.new((hx_ * math.cos(2 * math.pi * j / _seg), cy_ + hy_ * math.sin(2 * math.pi * j / _seg), z_))
                    for j in range(_seg)])
    _uvt = bmt.loops.layers.uv.new("UVMap")
    for i_, (a_, b_) in enumerate(zip(_vr, _vr[1:])):
        for j in range(_seg):
            f_ = bmt.faces.new((a_[j], a_[(j + 1) % _seg], b_[(j + 1) % _seg], b_[j]))
            for l_, (uu, vv) in zip(f_.loops, ((j, i_), (j + 1, i_), (j + 1, i_ + 1), (j, i_ + 1))):
                l_[_uvt].uv = (uu / _seg, 1.0 - vv / (len(_vr) - 1))
    for ring_, z_ in ((_vr[0], _rings[0][0]), (_vr[-1], _rings[-1][0])):
        c_ = bmt.verts.new((0.0, sum(v.co.y for v in ring_) / _seg, z_))
        for j in range(_seg):
            bmt.faces.new((ring_[j], ring_[(j + 1) % _seg], c_))
    bmesh.ops.recalc_face_normals(bmt, faces=bmt.faces[:])
    for f in bmt.faces:
        f.smooth = True
    me_t = bpy.data.meshes.new("tail"); bmt.to_mesh(me_t); bmt.free()
    # strands: the hair's colour in stripes along the tail, a few lighter and darker (the scan's own hair
    # is painted with strands; a flat tail read as a cut-out), each stripe its own shade, fixed seed
    _rs = np.random.default_rng(7)
    _sw, _sh = 96, 8
    _shade = np.repeat(1.0 + _rs.uniform(-0.28, 0.28, _sw // 3), 3)
    _tex = np.ones((_sh, _sw, 4), np.float32)
    for c_ in range(3):
        _tex[:, :, c_] = np.clip(float(_thc[c_]) * _shade[None, :], 0, 1)   # stored sRGB, like the scan
    _im = bpy.data.images.new("tail_strands", _sw, _sh)
    _im.pixels = _tex.ravel().tolist()
    _im.pack()
    _mt = bpy.data.materials.new("tail_hair")
    _bs = _mt.node_tree.nodes["Principled BSDF"]
    _tn = _mt.node_tree.nodes.new("ShaderNodeTexImage"); _tn.image = _im; _tn.interpolation = "Linear"
    _mt.node_tree.links.new(_tn.outputs["Color"], _bs.inputs["Base Color"])
    _bs.inputs["Roughness"].default_value = 0.6
    me_t.materials.append(_mt)
    o_t = bpy.data.objects.new("tail", me_t); bpy.context.collection.objects.link(o_t)
    o_t.parent = body
    if os.environ.get("TAIL_BAND"):
        _tb = [float(v) for v in os.environ["TAIL_BAND"].split(",")]
        bmb = bmesh.new()
        bmesh.ops.create_cone(bmb, cap_ends=True, segments=_seg, radius1=1.0, radius2=1.0, depth=1.0)
        for v in bmb.verts:
            v.co = Vector((v.co.x * _tb[5], _tb[4] + v.co.y * _tb[6], _tb[3] + v.co.z * _tb[7]))
        for f in bmb.faces:
            f.smooth = True
        me_b = bpy.data.meshes.new("tail_band"); bmb.to_mesh(me_b); bmb.free()
        me_b.materials.append(_flat2("tail_band", _tb[0:3]))
        o_b = bpy.data.objects.new("tail_band", me_b); bpy.context.collection.objects.link(o_b)
        o_b.parent = body
    print("tail added,", len(_rings), "rings")
# HEAD_SCALE=s,neck_z[,cy]: the head (and the bun added on it) made s times bigger about the neck, eased in
# over the 0.1 below the neck so the collar and the hair down the back stay joined (Mio's scan: her head a
# third of her height where her design's is near two fifths; the eyes small, the user found her face a
# boy's). Done last, on the body's own mesh and the bun's
if os.environ.get("HEAD_SCALE"):
    _hs = [float(v) for v in os.environ["HEAD_SCALE"].split(",")]
    _s, _nz = _hs[0], _hs[1]
    _cy = _hs[2] if len(_hs) > 2 else 0.0
    _c = Vector((0.0, _cy, _nz))
    for o_ in [body] + [c for c in body.children if c.type == "MESH"]:
        for v in o_.data.vertices:
            w = min(1.0, max(0.0, (v.co.z - (_nz - 0.1)) / 0.1))
            if w > 0.0:
                v.co = _c + (v.co - _c) * (1.0 + (_s - 1.0) * w)
        o_.data.update()
    print("head scaled by", _s)
# BUN_DROP=cx,cy,cz,r_in,r_out,dy,dz: the scan's own bun moved by (dy, dz) as one piece: the body's
# vertices within r_in of its centre fully, fading to none at r_out (the skull under it), after HEAD_SCALE.
# Mio's tl4 scan (2026-12-11, the user: the head bigger, the bun lower): her bun stood 0.18 over the head
# where her design's stands 0.11, and with the head scaled up it ran off the top of the 128-row frame
if os.environ.get("BUN_DROP"):
    _bd = [float(v) for v in os.environ["BUN_DROP"].split(",")]
    _bc, _ri, _ro, _mv = Vector(_bd[0:3]), _bd[3], _bd[4], Vector((0.0, _bd[5], _bd[6]))
    _n = 0
    for v in body.data.vertices:
        d = (v.co - _bc).length
        if d < _ro:
            w = 1.0 if d <= _ri else 0.5 + 0.5 * math.cos(math.pi * (d - _ri) / (_ro - _ri))
            v.co = v.co + _mv * w
            _n += 1
    body.data.update()
    print("bun moved by", tuple(_bd[5:7]), "vertices", _n)
# FACE_SHAPE=ze,sp,cx,kx,b: the face less round (the user, 2026-12-11: Mio's tl4 face "too round"). Measured
# on a flat front render against her design, eyes lined up (build/mio_face/shape.py): the face 2.28 eye
# spacings wide where the design's is 2.09, and its chin 0.80 below the eye line where the design's is 0.89.
# On the front half of the head (y < 0.15, fading from -0.05), with ze the eye line's height and sp the eyes'
# spacing in model units: the cheeks' outer edges pushed in toward x = cx by kx (model units) from just above the eye line down past the
# chin, and the lower face, from the mouth down, let down by b (the neck under the chin taking it up)
if os.environ.get("FACE_SHAPE"):
    _ze, _sp, _cx, _kx, _b = [float(v) for v in os.environ["FACE_SHAPE"].split(",")]
    def _ss(e0, e1, x):
        u = min(1.0, max(0.0, (x - e0) / (e1 - e0)))
        return u * u * (3 - 2 * u)
    _n = 0
    for v in body.data.vertices:
        wy = 1.0 - _ss(-0.05, 0.15, v.co.y)
        if wy <= 0.0:
            continue
        t = (_ze - v.co.z) / _sp
        wz = _ss(-0.3, -0.05, t) * (1.0 - _ss(0.75, 1.1, t))
        s = _ss(0.40, 0.80, t) * (1.0 - _ss(0.80, 1.05, t)) if t < 1.05 else 0.0
        if wz > 0.0 or s > 0.0:
            # the cheeks' outer part only, pushed in by kx (model units) past 0.20 from the middle, eased in
            # from 0.20 to 0.36: the eyes (out to about 0.22) stay where they are
            dx = v.co.x - _cx
            v.co.x -= math.copysign(_kx * _ss(0.20, 0.36, abs(dx)) * wz * wy, dx)
            v.co.z -= _b * s * wy
            _n += 1
    body.data.update()
    print("face shaped", (_kx, _b), "vertices", _n)
# HAIR_FRAME=ze,sp,cx,r,g,b: the skin at the temples, past the design's side locks, painted the hair's colour
# (stored sRGB). Mio's design (2026-12-11): her fringe's side locks come down over the temples, so the face
# between the brows and the eyes' middles is 1.1-1.9 eye spacings wide; the tl4 scan's locks sit out at the
# sides and the skin there ran 2.2 wide, a round face (the user). EDGE: the design's half-width, eye spacings
# from the eyes' middle, by rows t (eye spacings below the eye line), measured by build/mio_face/shape.py
if os.environ.get("HAIR_FRAME"):
    _ze, _sp, _cx, _hr, _hg, _hb = [float(v) for v in os.environ["HAIR_FRAME"].split(",")]
    # her right (image left, -x) and her left (+x) apart: the fringe's parting leaves her left side more open
    EDGES = {-1: [(-0.5, 0.04), (-0.4, 0.31), (-0.3, 0.64), (-0.2, 0.74), (-0.1, 0.92), (0.0, 1.01), (0.1, 1.05)],
             1: [(-0.5, 0.31), (-0.4, 0.77), (-0.3, 0.86), (-0.2, 0.98), (-0.1, 1.01), (0.0, 1.04), (0.1, 1.04)]}
    def _edge(t, sgn):
        EDGE = EDGES[sgn]
        for (t0, e0), (t1, e1) in zip(EDGE, EDGE[1:]):
            if t0 <= t <= t1:
                return e0 + (e1 - e0) * (t - t0) / (t1 - t0)
        return None
    _bm = body.data.materials[0]
    _im = next(n.inputs["Base Color"].links[0].from_node.image for n in _bm.node_tree.nodes
               if n.type == "BSDF_PRINCIPLED" and n.inputs["Base Color"].links)
    _W, _H = _im.size
    _P = np.array(_im.pixels[:], dtype=np.float32).reshape(_H, _W, 4)
    _uv = body.data.uv_layers.active.data
    _rng = np.random.default_rng(11)
    _np_ = 0
    _V = body.data.vertices
    for poly in body.data.polygons:
        c = poly.center
        if c.y > -0.12:   # the face's front, not the ears
            continue
        # any corner past the line: the polygon is looked at texel by texel, each texel's own place
        # (its corners' places mixed by where it lies in the triangle) tested, so the line comes out smooth
        cos = [_V[vi].co for vi in poly.vertices]
        def past(x, z):
            t = (_ze - z) / _sp
            e = _edge(t, 1 if x > _cx else -1)
            return e is not None and abs(x - _cx) / _sp > e
        if not any(past(q.x, q.z) for q in cos):
            continue
        uvs = [_uv[li].uv for li in poly.loop_indices]
        hit = 0
        for k in range(1, len(uvs) - 1):
            tri = np.array([[uvs[0].x * _W, uvs[0].y * _H], [uvs[k].x * _W, uvs[k].y * _H], [uvs[k + 1].x * _W, uvs[k + 1].y * _H]])
            P3 = np.array([[cos[0].x, cos[0].z], [cos[k].x, cos[k].z], [cos[k + 1].x, cos[k + 1].z]])
            x0, y0 = np.floor(tri.min(0)).astype(int)
            x1, y1 = np.ceil(tri.max(0)).astype(int)
            xs, ys = np.meshgrid(np.arange(max(0, x0), min(_W, x1 + 1)), np.arange(max(0, y0), min(_H, y1 + 1)))
            px_, py_ = xs + 0.5, ys + 0.5
            den = (tri[1, 1] - tri[2, 1]) * (tri[0, 0] - tri[2, 0]) + (tri[2, 0] - tri[1, 0]) * (tri[0, 1] - tri[2, 1])
            if abs(den) < 1e-9:
                continue
            l0 = ((tri[1, 1] - tri[2, 1]) * (px_ - tri[2, 0]) + (tri[2, 0] - tri[1, 0]) * (py_ - tri[2, 1])) / den
            l1 = ((tri[2, 1] - tri[0, 1]) * (px_ - tri[2, 0]) + (tri[0, 0] - tri[2, 0]) * (py_ - tri[2, 1])) / den
            l2 = 1 - l0 - l1
            inside = (l0 >= 0) & (l1 >= 0) & (l2 >= 0)
            X = l0 * P3[0, 0] + l1 * P3[1, 0] + l2 * P3[2, 0]
            Z = l0 * P3[0, 1] + l1 * P3[1, 1] + l2 * P3[2, 1]
            T = (_ze - Z) / _sp
            E = np.full(T.shape, np.inf)
            for sgn in (-1, 1):
                ed = EDGES[sgn]
                e = np.interp(T, [q[0] for q in ed], [q[1] for q in ed], left=np.inf, right=np.inf)
                side = (X > _cx) if sgn > 0 else (X <= _cx)
                E = np.where(side, e, E)
            sel = inside & (np.abs(X - _cx) / _sp > E)
            yy, xx = ys[sel], xs[sel]
            if not len(yy):
                continue
            q = _P[yy, xx]
            sk = (q[:, 0] > 0.45) & (q[:, 0] > q[:, 2] + 0.08) & (q[:, 1] > 0.3)   # skin texels only
            yy, xx = yy[sk], xx[sk]
            n = len(yy)
            if n:
                f = 1.0 + _rng.normal(0, 0.06, n)
                _P[yy, xx, 0] = _hr * f; _P[yy, xx, 1] = _hg * f; _P[yy, xx, 2] = _hb * f; _P[yy, xx, 3] = 1.0
                hit += n
        _np_ += hit > 0
    _im.pixels.foreach_set(_P.ravel())
    _im.filepath_raw = os.path.join(out, ident + "_frame.png"); _im.file_format = "PNG"; _im.save()
    print("temples painted hair, faces", _np_)
bpy.context.view_layer.update()
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=os.path.join(out, ident + ".glb"), export_format="GLB", export_yup=True)

# the parts in flat colours, front and side, to check the split
cols = {"body": (0.8, 0.8, 0.8), "arm_L_mesh": (0.9, 0.2, 0.2), "arm_R_mesh": (0.2, 0.3, 0.9),
        "leg_L": (0.9, 0.8, 0.1), "leg_R": (0.1, 0.8, 0.3)}
for o in bpy.context.scene.objects:
    if o.type == "MESH":
        m = bpy.data.materials.new("flat_" + o.name)
        m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*cols.get(o.name, (0.5, 0.5, 0.5)), 1)
        o["flat"] = m.name
scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE"
scene.render.resolution_x, scene.render.resolution_y = 600, 760
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w"); scene.world = w
w.node_tree.nodes.get("Background").inputs["Strength"].default_value = 1.0
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sun.data.energy = 2.0
bpy.context.collection.objects.link(sun)
sun.rotation_euler = Vector((0.5, 0.65, -0.6)).to_track_quat("-Z", "Y").to_euler()
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); cam.data.type = "ORTHO"; cam.data.ortho_scale = HEIGHT + 0.25
bpy.context.collection.objects.link(cam); scene.camera = cam
t = Vector((0, 0, HEIGHT / 2))
def shoot(name, yw):
    yv = math.radians(yw)
    cam.location = t + Vector((math.sin(yv), -math.cos(yv), 0.1)) * 10
    cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)
for name, yw in [("hd_front", 0), ("hd_tq", 40), ("hd_side", 90), ("hd_back", 180)]:
    shoot(name, yw)
saved = {}
for o in bpy.context.scene.objects:
    if o.type == "MESH":
        saved[o.name] = [s.material for s in o.material_slots]
        for s in o.material_slots:
            s.material = bpy.data.materials[o["flat"]]
shoot("parts_front", 0); shoot("parts_side", 90)
print("done")
