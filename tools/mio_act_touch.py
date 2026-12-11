"""Touch-ups on Mio's front action pictures (fish / work / pole), after tools/mio_face.py and the 2-row shift.

  python -I tools/mio_act_touch.py <pictures dir> [--dry]

Two fixes the 3D render leaves (the user, 2026-12-11, a circled fishing picture):
- hair: the tips of her long hair over her left shoulder (x >= the picture's hair x, its hair rows) carry specks of
  the jacket's navy and ink pixels between the strands; inside that patch every pixel is made the hair's
  colour and only its outer edge (touching a clear pixel) the ink.
- sleeve: with the far arm raised forward, the sleeve's dark inside shows as near-black pixels, a hole
  (the sleeve looked chipped). Only those pixels change, to a deep navy (SHADE, "shade 1": still the
  shadow inside the sleeve, no longer a hole); everything else is the render as it is, the user's pick
  over a flat navy patch over the hole and the skin (odd), a modelled sleeve (worse), the hole filled with
  the sleeve's colour above it and a lighter navy (2, 20, 52).
- skin: a lone navy pixel inside the bare arm (skin on every side) takes the skin's colour round it.
The pole pictures (the user: the same for the ferry pole) have their hair and raised sleeve elsewhere:
PLACES gives each picture's hair x and rows and its sleeve rows.
"""
import sys
from pathlib import Path

from PIL import Image

HAIR = (10, 7, 9)
INK = (48, 26, 32)
SHADE = (1, 12, 30)
SLEEVE_X = (26, 38)
# each picture: (hair x from, hair rows, sleeve rows)
PLACES = {
    "fish/0": (70, (62, 71), (63, 72)), "fish/1": (70, (62, 71), (63, 72)),
    "work/0": (70, (62, 71), (63, 72)), "work/1": (70, (62, 71), (63, 72)),
    "pole/0": (68, (63, 69), (58, 72)), "pole/1": (68, (63, 69), (58, 72)),
}


def is_hole(c):
    r, g, b, a = c
    return a > 0 and max(r, g, b) < 45 and b > r + 6 and (r, g, b) != INK


def hair_tips(img, hair_x, rows):
    px = img.load()
    w, h = img.size
    changed = 0
    for y in range(rows[0], rows[1] + 1):
        for x in range(hair_x, w):
            if px[x, y][3] == 0:
                continue
            edge = any(px[x + dx, y + dy][3] == 0 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                       if 0 <= x + dx < w and 0 <= y + dy < h)
            want = INK if edge else HAIR
            if px[x, y][:3] != want:
                px[x, y] = want + (255,)
                changed += 1
    return changed


def sleeve(img, rows):
    px = img.load()
    changed = 0
    for y in range(rows[0], rows[1] + 1):
        for x in range(SLEEVE_X[0], SLEEVE_X[1]):
            if is_hole(px[x, y]) and px[x, y][:3] != SHADE:
                px[x, y] = SHADE + (255,)
                changed += 1
    return changed


def is_skin(c):
    r, g, b, a = c
    return a > 0 and r > 180 and r > b + 40


def skin_specks(img):
    px = img.load()
    w, h = img.size
    changed = 0
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            c = px[x, y]
            if c[3] and c[2] > c[0] + 30:
                ring = [px[x + dx, y + dy] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
                if all(is_skin(n) for n in ring):
                    px[x, y] = tuple(sum(n[k] for n in ring) // 4 for k in range(3)) + (255,)
                    changed += 1
    return changed


def main(argv):
    root = Path(argv[0])
    dry = "--dry" in argv
    for p, (hair_x, hair_rows, sleeve_rows) in PLACES.items():
        f = root / "front" / (p + ".png")
        img = Image.open(f).convert("RGBA")
        n_hair = hair_tips(img, hair_x, hair_rows)
        n_sleeve = sleeve(img, sleeve_rows)
        n_skin = skin_specks(img)
        print(f"{p}: hair {n_hair}, sleeve {n_sleeve}, skin {n_skin}")
        if not dry:
            img.save(f)


if __name__ == "__main__":
    main(sys.argv[1:])
