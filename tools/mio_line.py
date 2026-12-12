"""The fishing line one clean light pixel wide (Mio's fish frames, 2026-12-12): villager3d_px outlines every
part, so the thin line came out as a light stroke between two ink strokes, a second stick beside the rod.
An ink pixel that touches the line and nothing of the figure but the line, other ink or the clear background
is cleared.

    python -I tools/mio_line.py <pictures dir>     (fish/*.png under front/ and back/, in place)
"""
import glob
import os
import sys

from PIL import Image


RUN = 8


def line(q):
    return q[3] and min(q[:3]) > 175 and max(q[:3]) - min(q[:3]) < 40


def ink(q):
    return q[3] and max(q[:3]) < 70


def main(root):
    for path in sorted(glob.glob(os.path.join(root, "*", "fish", "*.png"))):
        im = Image.open(path).convert("RGBA")
        p = im.load()
        w, h = im.size
        # the line's own pixels: pale runs at least RUN rows long in a column (the hanging line; an eye's whites
        # or a catch-light are a few pixels: clearing round those holed her face)
        on = set()
        for x in range(w):
            y = 0
            while y < h:
                if line(p[x, y]):
                    y0 = y
                    while y < h and line(p[x, y]):
                        y += 1
                    if y - y0 >= RUN:
                        on.update((x, yy) for yy in range(y0, y))
                else:
                    y += 1
        clear = []
        for y in range(h):
            for x in range(w):
                if not ink(p[x, y]):
                    continue
                nbs = [(x + a, y + b) for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1))
                       if 0 <= x + a < w and 0 <= y + b < h]
                if any(q in on for q in nbs) and all(q in on or ink(p[q]) or not p[q][3] for q in nbs):
                    clear.append((x, y))
        for x, y in clear:
            p[x, y] = (0, 0, 0, 0)
        im.save(path)
        print(os.path.relpath(path, root), "ink cleared", len(clear))


if __name__ == "__main__":
    main(sys.argv[1])
