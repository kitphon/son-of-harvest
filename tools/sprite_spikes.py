"""One-pixel spikes taken off a figure's outline (Mio, 2026-12-11, the user: a sharp pixel on her left arm).

A spike is an opaque pixel with only one opaque pixel beside it (left, right, up, down): the render's ink
outline stepping one pixel out past the shape at an ear's corner, a sleeve's corner, the arm, a hair tip, a
sandal's edge. It is cleared, and the pixel it hung from takes the ink if it was not ink already, so the
outline stays closed. Repeated until none is left. Held wood (the rod and the pole: ROD) keeps its pointed
ends.

    python -I tools/sprite_spikes.py <pictures dir> [--dry]
"""
import glob
import os
import sys

from PIL import Image

INK = (0x30, 0x1a, 0x20)
ROD = (176, 138, 78)
SIDES = ((1, 0), (-1, 0), (0, 1), (0, -1))


def near_rod(c):
    return c[3] > 0 and all(abs(c[i] - ROD[i]) < 24 for i in range(3))


def spikes(img):
    px = img.load()
    w, h = img.size
    done = []
    while True:
        found = []
        for y in range(1, h - 1):
            for x in range(1, w - 1):
                if px[x, y][3] == 0:
                    continue
                on = [(x + dx, y + dy) for dx, dy in SIDES if px[x + dx, y + dy][3] > 0]
                if len(on) == 1 and not near_rod(px[on[0]]) and not near_rod(px[x, y]):
                    found.append(((x, y), on[0]))
        if not found:
            return done
        for p, q in found:
            if px[p][3] == 0:
                continue
            px[p] = (0, 0, 0, 0)
            if px[q][3] and px[q][:3] != INK:
                px[q] = INK + (255,)
            done.append(p)


def main(argv):
    root = argv[0]
    dry = "--dry" in argv
    for path in sorted(glob.glob(os.path.join(root, "**", "*.png"), recursive=True)):
        img = Image.open(path).convert("RGBA")
        out = spikes(img)
        if out:
            print(os.path.relpath(path, root).replace("\\", "/"), len(out), out)
            if not dry:
                img.save(path)


if __name__ == "__main__":
    main(sys.argv[1:])
