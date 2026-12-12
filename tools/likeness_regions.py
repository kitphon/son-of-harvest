"""Region-by-region likeness: design front vs a model's flat front, lined up on the eyes' centres.
Regions by colour: hair, skin (with the eyes' discs), jacket, obi, trousers, feet. Prints per region the
pixels each has that the other has not, and writes a diff picture (red ours only, blue design only)."""
import sys, numpy as np
from PIL import Image
from scipy import ndimage
REG = ["hair", "skin", "jacket", "obi", "trousers", "feet"]
def classify(a, kind):
    r, g, b, al = [a[..., i].astype(int) for i in range(4)]
    mx = np.maximum(np.maximum(r, g), b)
    out = np.full(r.shape, -1)
    fg = al > 0
    if kind == "design":
        fg &= ~((r > 232) & (g > 232) & (b > 232))
        fg &= ~((b > r + 8) & (mx > 200))           # the pale blue floor shadow
    skin = (r > 190) & (g > 130) & (b > 100) & (r > b + 15)
    obi = (r > 150) & (b < 100) & (g > 90) & (r > g)
    if kind == "design":
        hair = (mx < 125) & (r >= b - 12) & ~obi
        jacket = (b > r + 25) & (b - g > 35) & ~hair
        trousers = (b > r + 15) & (b - g <= 35) & (g > 60) & ~hair
    else:
        hair = (mx < 130) & (b - g < 50) & ~obi & ~skin & ~((b > r + 30) & (g > 40))
        jacket = (b > r + 25) & (b - g > 35) & ~hair
        trousers = (b > r + 15) & (b - g <= 35) & (g > 60) & ~hair & ~jacket
    feet = fg & ~(skin | obi | hair | jacket | trousers)
    for i, m in enumerate([hair, skin, jacket, obi, trousers, feet]):
        out[fg & m & (out < 0)] = i
    return out
def load(f, kind, eyes):
    a = np.asarray(Image.open(f).convert("RGBA"))
    lab = classify(a, kind)
    (lx, ly), (rx, ry) = eyes
    sp = rx - lx; cx, cy = (lx + rx) / 2, (ly + ry) / 2
    yy, xx = np.mgrid[:a.shape[0], :a.shape[1]]
    for ex, ey in eyes:   # the eyes are face
        lab[(np.hypot(xx - ex, yy - ey) < 0.3 * sp) & (lab >= 0)] = 1
    return lab, sp, cx, cy
def warp(lab, sp, cx, cy, S=80, W=8, H=12):
    out = np.full((H * S, W * S), -1)
    v, u = np.mgrid[:H * S, :W * S]
    X = (u / S - W / 2) * sp + cx; Y = (v / S - 2.5) * sp + cy
    ok = (X >= 0) & (X < lab.shape[1] - 1) & (Y >= 0) & (Y < lab.shape[0] - 1)
    out[ok] = lab[Y[ok].astype(int), X[ok].astype(int)]
    return out
de = [tuple(map(float, e.split(","))) for e in (sys.argv[5] if len(sys.argv) > 5 else "140,185;218,185").split(";")]
d = warp(*load(sys.argv[1], "design", de))
ey = [tuple(map(float, e.split(","))) for e in sys.argv[3].split(";")]
o = warp(*load(sys.argv[2], "model", ey))
tot = 0
for i, n in enumerate(REG):
    a, b = d == i, o == i
    print("%-9s design %6d ours %6d  ours only %6d  design only %6d  differ %5.1f%%" % (n, a.sum(), b.sum(), (b & ~a).sum(), (a & ~b).sum(), 100 * (a ^ b).sum() / max(1, a.sum())))
fgd, fgo = d >= 0, o >= 0
print("figure   differ %.1f%% (outline)" % (100 * (fgd ^ fgo).sum() / fgd.sum()))
print("all regions differ %.1f%% of the design's pixels" % (100 * ((d != o) & (fgd | fgo)).sum() / fgd.sum()))
col = np.array([(60, 40, 45), (250, 215, 190), (50, 60, 120), (235, 160, 30), (110, 140, 170), (120, 80, 60)])
def pic(L):
    p = np.full(L.shape + (3,), 255, np.uint8); p[L >= 0] = col[L[L >= 0]]; return p
diff = np.full(d.shape + (3,), 255, np.uint8); same = (d == o) & (d >= 0); diff[same] = (200, 200, 200)
diff[(o >= 0) & (d != o)] = (230, 40, 40); diff[(d >= 0) & (o < 0)] = (40, 80, 230)
Image.fromarray(np.concatenate([pic(d), pic(o), diff], 1)).save(sys.argv[4])
