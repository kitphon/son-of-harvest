"""Touch-ups on Mio's front action pictures (fish / work), after tools/mio_face.py and the 2-row shift.

  python -I tools/mio_act_touch.py <pictures dir> [--dry]

A fix the 3D render leaves (the user, 2026-12-11, a circled fishing picture):
- hair: the tips of her long hair over her left shoulder (x >= HAIR_X, rows HAIR_ROWS) carry specks of
  the jacket's navy and ink pixels between the strands; inside that patch every pixel is made the hair's
  colour and only its outer edge (touching a clear pixel) the ink.
The sleeve the user circled at the same time (chipped where the raised arm opened it) is modelled in 3D
instead: chibi3d_preview.gd --act-sleeve (a pixel patch over it looked odd, the user).
"""
import sys
from pathlib import Path

from PIL import Image

HAIR = (10, 7, 9)
INK = (48, 26, 32)
HAIR_X = 70
HAIR_ROWS = (62, 71)


def hair_tips(img):
    px = img.load()
    w, h = img.size
    changed = 0
    for y in range(HAIR_ROWS[0], HAIR_ROWS[1] + 1):
        for x in range(HAIR_X, w):
            if px[x, y][3] == 0:
                continue
            edge = any(px[x + dx, y + dy][3] == 0 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                       if 0 <= x + dx < w and 0 <= y + dy < h)
            want = INK if edge else HAIR
            if px[x, y][:3] != want:
                px[x, y] = want + (255,)
                changed += 1
    return changed


def main(argv):
    root = Path(argv[0])
    dry = "--dry" in argv
    for p in ["fish/0", "fish/1", "work/0", "work/1"]:
        f = root / "front" / (p + ".png")
        img = Image.open(f).convert("RGBA")
        n_hair = hair_tips(img)
        print(f"{p}: hair {n_hair}")
        if not dry:
            img.save(f)


if __name__ == "__main__":
    main(sys.argv[1:])
