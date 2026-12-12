"""Mio's jacket in the given pictures toned to the standing frame's (the fishing model's jacket rendered ~17%
darker: the user's consistency rule, 2026-12-12). Jacket pixels: blue over red and green, g < 0.62 b (not the
trousers' grey-blue), above row 100; each channel scaled by idle's median over the picture's median."""
import sys
import numpy as np
from PIL import Image
ref = sys.argv[1]
def jacket(a):
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    m = (a[..., 3] > 0) & (b > r + 20) & (b > g + 20) & (b > 45) & (g < 0.62 * b)
    m[100:] = False
    return m
R = np.asarray(Image.open(ref).convert('RGBA')).astype(float)
rm = jacket(R); rm[:60] = False
want = np.median(R[rm][:, :3], 0)
for f in sys.argv[2:]:
    a = np.asarray(Image.open(f).convert('RGBA')).astype(float)
    m = jacket(a); mm = m.copy(); mm[:60] = False
    k = want / np.median(a[mm][:, :3], 0)
    a[m, :3] = np.clip(a[m, :3] * k, 0, 255)
    Image.fromarray(a.round().astype(np.uint8)).save(f)
    print(f, 'scaled', k.round(3), int(m.sum()))
