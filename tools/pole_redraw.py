"""A held pole redrawn as one straight clean line (the renderer's pole came out with a wobbly edge and kinks,
2026-12-12): the pole's pixels (its wood and the outline touching it) cleared, a line fitted through the wood's
middle row by row (least squares), and drawn again 2 px of wood (light, shaded edge) with a 1 px outline either
side; the hand's skin and the figure stay on top. Only where the pole lies off the figure (pole_clear.py)."""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage
LIGHT, SHADE, INK = (0xb0, 0x89, 0x4e), (0x9f, 0x73, 0x48), (0x30, 0x1a, 0x20)
for f in sys.argv[1:]:
    a = np.asarray(Image.open(f).convert('RGBA')).astype(int).copy()
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3] > 0
    wood = al & (r > 130) & (r < 200) & (g > 95) & (g < 160) & (b > 40) & (b < 110)
    skin = al & (r > 190) & (g > 130) & (b > 100) & (r > b + 15) & ~wood
    ink = al & (a[..., :3].max(2) < 70)
    lab, n = ndimage.label(wood, structure=np.ones((3, 3)))
    big = np.argmax(ndimage.sum(wood, lab, range(1, n + 1))) + 1
    # every wood piece on the pole's line (above and below the hand)
    ys, xs = np.nonzero(lab == big)
    k, c = np.polyfit(ys, xs, 1)
    on = np.zeros_like(wood)
    for i in range(1, n + 1):
        yy, xx = np.nonzero(lab == i)
        if np.median(np.abs(xx - (k * yy + c))) < 2.5: on |= lab == i
    ys, xs = np.nonzero(on)
    k, c = np.polyfit(ys, xs, 1)
    y0, y1 = ys.min(), ys.max()
    # clear: the wood and outline pixels next to it, off the figure's skin
    clear = (on | (ndimage.binary_dilation(on, structure=np.ones((3, 3))) & ink)) & ~skin
    keep_fig = al & ~clear
    a[clear] = 0
    # draw back
    for y in range(y0, y1 + 1):
        x = k * y + c; xl = int(np.floor(x - 0.5))
        for xx, col in ((xl - 1, INK), (xl, LIGHT), (xl + 1, SHADE), (xl + 2, INK)):
            if 0 <= xx < a.shape[1] and not keep_fig[y, xx]:
                a[y, xx] = col + (255,)
    for yy, yr in ((y0 - 1, y0), (y1 + 1, y1)):   # caps, under each end's own columns
        xl = int(np.floor(k * yr + c - 0.5))
        for xx in (xl, xl + 1):
            if 0 <= yy < a.shape[0] and 0 <= xx < a.shape[1] and not keep_fig[yy, xx]: a[yy, xx] = INK + (255,)
    # crumbs left of the old pole: pieces of 6 pixels or fewer cut off from the figure and the new pole
    al2 = a[..., 3] > 0
    lab2, n2 = ndimage.label(al2, structure=np.ones((3, 3)))
    for i in range(1, n2 + 1):
        m = lab2 == i
        if m.sum() <= 6: a[m] = 0
    print(f, 'pole x = %.3f y + %.1f, rows %d-%d' % (k, c, y0, y1))
    Image.fromarray(a.astype(np.uint8)).save(f)
