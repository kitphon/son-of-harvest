"""Navy specks taken out of the hair at Mio's nape in her back pictures (2026-12-11).

Her back pictures come from her model with the head tipped forward 8 degrees about the chin
(tools/blender/pixal3d_fix/head_tilt.py: the back of the skull set down on her shoulders, the user: her neck
read longer from behind than from the front). Along the join under the skull the jacket's navy showed
through the hair as single specks (the user's circles). A navy pixel there with at least five dark hair
pixels round it takes their average; the jacket at her shoulders' edges is left as it is.

    python -I tools/mio_back_touch.py <dir with back/<pose>/<n>.png> [<picture> ...]
"""
import glob
import os
import sys

from PIL import Image

ROWS = (54, 68)       # the join under the skull, in every frame's bob
COLS = (34, 67)
INK = (0x30, 0x1a, 0x20)


def navy(c):
    return c[3] > 0 and c[2] > c[0] + 25 and c[2] > 40


def dark(c):   # hair: dark, not navy, not the outline
    return c[3] > 0 and not navy(c) and sum(c[:3]) < 120 and c[:3] != INK


def specks(img):
    px = img.load()
    n = 0
    for _ in range(2):   # a pair of specks side by side: the second goes once the first is hair
        for y in range(ROWS[0], ROWS[1] + 1):
            for x in range(COLS[0], COLS[1] + 1):
                if not navy(px[x, y]):
                    continue
                round_ = [px[x + dx, y + dy] for dx in (-1, 0, 1) for dy in (-1, 0, 1) if dx or dy]
                hair = [c for c in round_ if dark(c)]
                if len(hair) >= 5:
                    px[x, y] = tuple(sum(c[i] for c in hair) // len(hair) for i in range(3)) + (255,)
                    n += 1
    return n


def main():
    root = sys.argv[1]
    names = sys.argv[2:] or sorted(os.path.relpath(p, os.path.join(root, "back")).replace("\\", "/")[:-4]
                                   for p in glob.glob(os.path.join(root, "back", "*", "*.png")))
    for name in names:
        path = os.path.join(root, "back", name + ".png")
        img = Image.open(path).convert("RGBA")
        print(f"back/{name}: specks {specks(img)}")
        img.save(path)


if __name__ == "__main__":
    main()
