"""Touch-ups on Mio's front action pictures (fish / work), after tools/mio_face.py and the 2-row shift.

  python -I tools/mio_act_touch.py <pictures dir> [--dry]

Two fixes the 3D render leaves (the user, 2026-12-11, a circled fishing picture):
- hair: the tips of her long hair over her left shoulder (x >= HAIR_X, rows HAIR_ROWS) carry specks of
  the jacket's navy and ink pixels between the strands; inside that patch every pixel is made the hair's
  colour and only its outer edge (touching a clear pixel) the ink.
- sleeve: with the far arm raised forward, the sleeve's dark inside shows as a black hole and the upper
  arm's skin comes up inside the sleeve beside it (the sleeve looked chipped). Each column of the sleeve
  from the hole to the first navy pixel right of the skin is made sleeve navy down to the hole's lowest
  row, so the sleeve ends on one clean row and the arm starts below it.
"""
import sys
from pathlib import Path

from PIL import Image

HAIR = (10, 7, 9)
INK = (48, 26, 32)
NAVY = (3, 26, 60)
HAIR_X = 70
HAIR_ROWS = (62, 71)
SLEEVE_X = (26, 38)
SLEEVE_ROWS = (63, 72)


def is_hole(c):
    r, g, b, a = c
    return a > 0 and max(r, g, b) < 45 and b > r + 6 and (r, g, b) != INK


def is_skin(c):
    r, g, b, a = c
    return a > 0 and r > 180 and r > b + 40


def is_navy(c):
    r, g, b, a = c
    return a > 0 and b >= 50 and b > r + 30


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


def sleeve(img):
    px = img.load()
    holes = [(x, y) for y in range(SLEEVE_ROWS[0], SLEEVE_ROWS[1] + 1)
             for x in range(SLEEVE_X[0], SLEEVE_X[1]) if is_hole(px[x, y])]
    if not holes:
        return 0
    top = min(y for _, y in holes)
    hem = max(y for _, y in holes)
    x0 = min(x for x, _ in holes)
    changed = 0
    for y in range(top, hem + 1):
        seen = False   # stop at the first navy pixel after the hole or the skin, not at one before it
        for x in range(x0, SLEEVE_X[1]):
            c = px[x, y]
            if is_hole(c) or is_skin(c):
                px[x, y] = NAVY + (255,)
                changed += 1
                seen = True
            elif seen and is_navy(c):
                break
    # a lone dark speck left in the sleeve between navy pixels
    for y in range(top, hem + 1):
        for x in range(SLEEVE_X[0] + 1, SLEEVE_X[1] - 1):
            if is_hole(px[x, y]) and is_navy(px[x - 1, y]) and is_navy(px[x + 1, y]):
                px[x, y] = NAVY + (255,)
                changed += 1
    return changed


def main(argv):
    root = Path(argv[0])
    dry = "--dry" in argv
    for p in ["fish/0", "fish/1", "work/0", "work/1"]:
        f = root / "front" / (p + ".png")
        img = Image.open(f).convert("RGBA")
        n_hair = hair_tips(img)
        n_sleeve = sleeve(img)
        print(f"{p}: hair {n_hair}, sleeve {n_sleeve}")
        if not dry:
            img.save(f)


if __name__ == "__main__":
    main(sys.argv[1:])
