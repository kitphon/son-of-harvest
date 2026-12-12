"""Mio's pole frames: the tiny gaps left between the pole and her trousers (a few transparent pixels ringed by
outline, read as stray ink bits; 2026-12-12) filled: each enclosed transparent piece of 8 pixels or fewer and
the outline pixels around it take their neighbours' colour (the commonest non-outline neighbour)."""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage
for f in sys.argv[1:]:
    a = np.asarray(Image.open(f).convert('RGBA')).astype(int).copy()
    al = a[..., 3] > 0
    ink = al & (a[..., :3].max(2) < 70) & (a[..., 0] >= a[..., 2] - 10)
    lab, n = ndimage.label(~al)
    outside = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]])))
    todo = np.zeros_like(al)
    for i in range(1, n + 1):
        if i in outside: continue
        m = lab == i
        if m.sum() <= 8:
            todo |= m | (ndimage.binary_dilation(m, structure=np.ones((3, 3))) & ink)
    tot = int(todo.sum())
    for _ in range(8):
        ys, xs = np.nonzero(todo)
        if not len(ys): break
        for y, x in zip(ys, xs):
            nb = [tuple(a[y + dy, x + dx]) for dy in (-1, 0, 1) for dx in (-1, 0, 1)
                  if (dy or dx) and not todo[y + dy, x + dx] and a[y + dy, x + dx, 3] > 0 and not ink[y + dy, x + dx]]
            if len(nb) >= 2:
                a[y, x] = max(set(nb), key=nb.count); todo[y, x] = False
    print(f, 'filled', tot, 'left', int(todo.sum()))
    Image.fromarray(a.astype(np.uint8)).save(f)
