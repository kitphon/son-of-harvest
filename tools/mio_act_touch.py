"""Touch-ups on Mio's front action pictures (fish / work / pole), after tools/mio_face.py and the 2-row shift.

  python -I tools/mio_act_touch.py <pictures dir> [pictures, e.g. pole/0 pole/1] [--dry]

Two fixes the 3D render leaves (the user, 2026-12-11, a circled fishing picture):
- hair: the tips of her long hair over her left shoulder (x >= HAIR_X, rows HAIR_ROWS) carry specks of
  the jacket's navy and ink pixels between the strands; inside that patch every pixel is made the hair's
  colour and only its outer edge (touching a clear pixel) the ink.
- sleeve: with the far arm raised forward, the sleeve's dark inside shows as near-black pixels, a hole
  (the sleeve looked chipped). Only those pixels change, to a deep navy (SHADE, "shade 1": still the
  shadow inside the sleeve, no longer a hole); everything else is the render as it is, the user's pick
  over a flat navy patch over the hole and the skin (odd), a modelled sleeve (worse), the hole filled with
  the sleeve's colour above it and a lighter navy (2, 20, 52).
The ferry pole pictures get the hair step only (their arm is modelled, its sleeve whole), at their own
place: PLACES gives each picture's hair x and rows and whether its sleeve is touched.
- notch (the pole pictures): with the arm held out, the body's side under it shows a notch where the
  standing arm was cut off the scan, a skin pixel and a gap in the outline at the obi's top corner (it was
  under the hanging arm before). NOTCH's pixels take the jacket's navy, so the side runs straight down in
  one diagonal of ink; only pixels that are skin, ink or clear change.
- side (the pole pictures): her side under the held-out arm, from the armpit to the hem, one straight
  line at x SIDE_X (the user: the side under the sleeve still wrong; the scan's armpit stood out at x 33,
  pinched in to 37 at the obi and out again to 35): in rows SIDE_ROWS the body's run is cut or filled to
  start at SIDE_X with the ink, the jacket's navy inside it.
- obi (the pole pictures): the scan's obi stops short of her right side (that side was under the hanging
  arm), so the yellow band seemed to go into the jacket (the user); it is carried on out to the ink, its top
  and bottom edges going on along the slope of its own first columns (it curves up round her side; carried
  out flat it read as a straight block, the user), each row in its own colour; there the side steps in
  OBI_IN pixels, the band pressing the cloth in (the user: by physics), and below it the gathered cloth
  swells out in a round curve to the hem, BLOUSE pixels at most (the user: it curves, by physics); the
  sleeve's underside by the armpit cut back to a straight inked line (armpit: it hung down in a lump).
"""
import math
import sys
from pathlib import Path

from PIL import Image

HAIR = (10, 7, 9)
INK = (48, 26, 32)
SHADE = (1, 12, 30)
# each picture: (hair x from, hair rows, sleeve touched)
PLACES = {
    "fish/0": (70, (62, 71), True), "fish/1": (70, (62, 71), True),
    "work/0": (70, (62, 71), True), "work/1": (70, (62, 71), True),
    "pole/0": (68, (63, 69), False), "pole/1": (68, (63, 69), False),
}
SLEEVE_X = (26, 38)
SLEEVE_ROWS = (63, 72)


NAVY = (2, 25, 58)
NOTCH = [(36, 74), (37, 74), (38, 74), (37, 75), (38, 75)]


def notch(img):
    px = img.load()
    changed = 0
    for p in NOTCH:
        r, g, b, a = px[p]
        if a == 0 or (r, g, b) == INK or (r > 150 and r > b + 40):
            px[p] = NAVY + (255,)
            changed += 1
    return changed


SIDE_X = 36
SIDE_ROWS = (67, 93)


def side(img):
    px = img.load()
    changed = 0
    for y in range(SIDE_ROWS[0], SIDE_ROWS[1] + 1):
        l = 48
        while l > 0 and px[l - 1, y][3]:
            l -= 1
        if l == SIDE_X or l < SIDE_X - 6:   # l far out: the sleeve hangs joined to the side in this row
            continue
        for x in range(min(l, SIDE_X), max(l, SIDE_X) + 1):
            want = (0, 0, 0, 0) if x < SIDE_X else (INK + (255,) if x == SIDE_X else NAVY + (255,))
            if px[x, y] != want:
                px[x, y] = want
                changed += 1
    # the armpit corner the cut opened: an edge pixel there (next to a clear one) takes the ink
    for y in range(SIDE_ROWS[0] - 6, SIDE_ROWS[0] + 4):
        for x in range(SIDE_X - 6, SIDE_X + 1):
            c = px[x, y]
            if c[3] and c[:3] != INK and not (c[0] > 150 and c[0] > c[2] + 40) and \
                    any(px[x + dx, y + dy][3] == 0 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = INK + (255,)
                changed += 1
    return changed


OBI_NEAR = 41   # the band's first column from the side at or left of this one
OBI_FIT = 5     # its first columns, for the slope of its top and bottom edges
OBI_IN = 1      # how far the side steps in at the band
BLOUSE = 2      # how far the cloth below the band swells out past the side line


def is_obi(c):
    return c[3] > 0 and c[0] > 110 and c[0] > c[2] + 50


def obi(img):
    px = img.load()
    changed = 0
    # the band's top and bottom row in each of its own first columns from the side
    cols = {}
    for x in range(SIDE_X + 1, SIDE_X + 16):
        rows = [y for y in range(SIDE_ROWS[0] - 6, SIDE_ROWS[0] + 16) if is_obi(px[x, y])]
        if rows:
            cols[x] = (min(rows), max(rows))
    if not cols:
        return 0
    first = min(cols)
    if first > OBI_NEAR:
        return 0
    fit = [x for x in sorted(cols) if x < first + OBI_FIT]
    # its edges carried on along their own slope (the band curves up round her side, the user: not flat)
    def line(k):
        xs = fit
        ys = [cols[x][k] for x in xs]
        n = len(xs)
        mx, my = sum(xs) / n, sum(ys) / n
        sxx = sum((x - mx) ** 2 for x in xs) or 1.0
        slope = sum((x - mx) * (y - my) for x, y in zip(xs, ys)) / sxx
        return lambda x: my + slope * (x - mx)
    top, bottom = line(0), line(1)
    for x in range(SIDE_X + 1, first):
        y0, y1 = max(round(top(x)), SIDE_ROWS[0] - 1), round(bottom(x))   # not above the armpit
        for y in range(y0, y1 + 1):
            src = next((px[xx, y] for xx in range(x + 1, x + 12) if is_obi(px[xx, y])), None)
            if src is None:   # this row of the band starts further in: its colour from the first column
                src = px[first, max(cols[first][0], min(y, cols[first][1]))]
            if px[x, y] != src:
                px[x, y] = src
                changed += 1
    # the obi cinches her in: where it reaches the side, the side line steps in OBI_IN pixels, the jacket
    # above and below standing out over it (the user: by physics the wrapped band presses in)
    band = []
    for y in range(SIDE_ROWS[0] - 1, SIDE_ROWS[0] + 16):
        if is_obi(px[SIDE_X + 1, y]) and px[SIDE_X, y][:3] == INK:
            band.append(y)
            for x in range(SIDE_X, SIDE_X + OBI_IN):
                px[x, y] = (0, 0, 0, 0)
            px[SIDE_X + OBI_IN, y] = INK + (255,)
            changed += OBI_IN + 1
    # below the band the cloth it gathers puffs out: the side swells out in a round curve from the band's
    # foot to the hem, BLOUSE pixels at most (the user: the cloth under a tied band curves, by physics)
    if band:
        top, hem = band[-1] + 1, SIDE_ROWS[1]
        for y in range(top, hem + 1):
            t = (y - top + 0.5) / (hem - top + 1)
            want = round(SIDE_X + OBI_IN * (1.0 - t) - BLOUSE * math.sin(math.pi * t ** 0.6))   # fullest near the band
            l = 48
            while l > 0 and px[l - 1, y][3]:
                l -= 1
            if want >= l:
                continue
            fill = px[l + 1, y]
            for x in range(want + 1, l + 1):
                px[x, y] = fill
            px[want, y] = INK + (255,)
            changed += l - want + 1
    return changed


PIT_SPAN = 14   # columns from the side out along the sleeve's underside
PIT_RAISE = 2   # how far the underside is lifted at the armpit


def armpit(img):
    """The sleeve's underside near the armpit hung down in a lump (the user, a circle round it): its edge is
    cut back to one straight line from PIT_SPAN columns out up to PIT_RAISE rows higher at the side, inked."""
    px = img.load()

    def bottom(x):   # the sleeve's lowest row in column x, from its top at row 60 down to the first gap
        y = 60
        while y < 90 and px[x, y + 1][3]:
            y += 1
        return y

    x0, x1 = SIDE_X - PIT_SPAN, SIDE_X - 1
    y0, y1 = bottom(x0), bottom(x1) - PIT_RAISE
    changed = 0
    for x in range(x0 + 1, SIDE_X + 1):
        edge = round(y0 + (y1 - y0) * (x - x0) / (x1 - x0)) if x <= x1 else y1
        if x == SIDE_X:   # the side's ink runs up to the new armpit
            y = y1
            while y < SIDE_ROWS[1] and px[x, y][3] and px[x + 1, y][:3] != INK:
                if px[x, y][:3] != INK:
                    px[x, y] = INK + (255,)
                    changed += 1
                y += 1
            continue
        y = bottom(x)
        while y > edge:
            px[x, y] = (0, 0, 0, 0)
            changed += 1
            y -= 1
        if px[x, edge][:3] != INK:
            px[x, edge] = INK + (255,)
            changed += 1
    return changed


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


def sleeve(img):
    px = img.load()
    changed = 0
    for y in range(SLEEVE_ROWS[0], SLEEVE_ROWS[1] + 1):
        for x in range(SLEEVE_X[0], SLEEVE_X[1]):
            if is_hole(px[x, y]) and px[x, y][:3] != SHADE:
                px[x, y] = SHADE + (255,)
                changed += 1
    return changed


def main(argv):
    root = Path(argv[0])
    dry = "--dry" in argv
    only = [a for a in argv[1:] if not a.startswith("--")]
    for p, (hair_x, hair_rows, touch_sleeve) in PLACES.items():
        if only and p not in only:
            continue
        f = root / "front" / (p + ".png")
        img = Image.open(f).convert("RGBA")
        n_hair = hair_tips(img, hair_x, hair_rows)
        n_sleeve = sleeve(img) if touch_sleeve else 0
        n_notch = notch(img) if p.startswith("pole/") else 0
        n_side = side(img) if p.startswith("pole/") else 0
        n_obi = obi(img) if p.startswith("pole/") else 0
        n_obi += armpit(img) if p.startswith("pole/") else 0
        print(f"{p}: hair {n_hair}, sleeve {n_sleeve}, notch {n_notch}, side {n_side}, obi {n_obi}")
        if not dry:
            img.save(f)


if __name__ == "__main__":
    main(sys.argv[1:])
