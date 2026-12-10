"""Measure a villager's legs and feet in every front and back picture (the user's rule, 2026-12-10: pictures
true to a human body, measured, not judged by eye; AGENTS.md). For trousers over bare legs (Mio's):

  through   skin pixels with trouser colour on both sides in their row, on top and bottom, or skin running
            straight down (no ink between) into trouser colour within six rows: skin through the cloth;
  notch     the cuff's edge over the skin: a run one or two columns wide above or below both neighbours;
  feet      each foot below the cuff a piece joined side by side: its width and, when the two stand
            apart, their difference (overlapping in the 3/4 view they are one piece);
  ankles    the skin runs' widths in the three rows under the cuff (two more allowed from behind:
            the heel and the foot's top show there);
  nub       a pixel hanging alone under a sole's outline;
  shin      the bare skin straight under the cuff's edge, in rows (a trouser leg left behind by the step);
  skin run  the widest skin run below the hips (two shins run together);
  strays    opaque pixels with no opaque neighbour side by side (a speck off the figure).

    python -I tools/leg_check.py <pictures dir> [--limits=ankle,feet_diff,shin_rows,skin_run]

Prints a line a picture and FAIL where a limit is passed; exits 1 if any did.
"""
import os
import sys

from PIL import Image

POSES = ["idle/0"] + ["walk/%d" % i for i in range(8)]


def kind(p):
    r, g, b, a = p
    if a == 0:
        return "."
    if r > 0xb0 and r > b + 0x30:
        return "s"   # skin
    if b > r + 0x10 and b > 0x40:
        return "d"   # trousers (and the top's navy)
    if max(r, g, b) < 0x70 and r >= b:
        return "o"   # ink, sole, strap
    return "?"


def runs(row, want):
    out, x = [], 0
    while x < len(row):
        if row[x] in want:
            s = x
            while x < len(row) and row[x] in want:
                x += 1
            out.append((s, x - 1))
        else:
            x += 1
    return out


def check(path, lim):
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    k = [[kind(im.getpixel((x, y))) for x in range(w)] for y in range(h)]
    bad = []
    # skin through the cloth
    through = [(x, y) for y in range(95, h - 1) for x in range(1, w - 1) if k[y][x] == "s" and (
        (k[y][x - 1] == "d" and k[y][x + 1] == "d") or (k[y - 1][x] == "d" and k[y + 1][x] == "d"))]
    # skin pushed up into the cloth: skin running straight down (skin only, no ink) into trouser colour
    # within six rows
    for y in range(95, h - 1):
        for x in range(w):
            if k[y][x] == "s":
                for yy in range(y + 1, min(h, y + 7)):
                    if k[yy][x] != "s":
                        if k[yy][x] == "d" and (x, y) not in through:
                            through.append((x, y))
                        break
    if through:
        bad.append("through %d %s" % (len(through), through[:4]))
    # the cuff's edge over the skin, per column; a notch: a run one or two columns wide above or below
    # both its neighbours
    edge = {}
    for x in range(w):
        for y in range(h - 2, 94, -1):
            if k[y][x] == "d" and k[y + 1][x] == "s":
                edge[x] = y
                break
    notch = []
    for x in sorted(edge):
        for n in (1, 2):
            l, r = x - 1, x + n
            if l in edge and r in edge and all(c in edge and edge[c] == edge[x] for c in range(x, x + n)):
                if edge[x] < min(edge[l], edge[r]) or edge[x] > max(edge[l], edge[r]):
                    notch.append(x)
    if notch:
        bad.append("cuff notch at x %s" % notch[:6])
    # the cuff: the lowest row with trouser colour; below it the ankles, then the sandals
    cuff = max(y for y in range(h) for x in range(w) if k[y][x] == "d")
    bottom = max(y for y in range(h) for x in range(w) if k[y][x] != ".")
    # each foot: a piece joined side by side below the cuff; its ankle the skin in its top four rows
    seen, pieces = set(), []
    for y in range(cuff + 1, bottom + 1):
        for x in range(w):
            if k[y][x] != "." and (x, y) not in seen:
                st, comp = [(x, y)], []
                seen.add((x, y))
                while st:
                    a, b = st.pop()
                    comp.append((a, b))
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        q = (a + dx, b + dy)
                        if cuff < q[1] <= bottom and 0 <= q[0] < w and q not in seen and k[q[1]][q[0]] != ".":
                            seen.add(q)
                            st.append(q)
                if len(comp) > 12:
                    pieces.append(comp)
    feet = []
    for comp in pieces:
        # its widest row (the bbox took in an ankle set off from the sole)
        rows = {}
        for a, b in comp:
            rows.setdefault(b, []).append(a)
        feet.append(max(max(v) - min(v) + 1 for v in rows.values()))
    # the ankles: the skin runs in the three rows under the cuff (feet overlapping in the 3/4 view are one
    # piece, so measured by rows, not pieces)
    ankles = [r[1] - r[0] + 1 for y in range(cuff + 1, min(bottom, cuff + 4)) for r in runs(k[y], "s")]
    # from behind and above the heel and the foot's top beyond the ankle show under the cuff too
    if ankles and max(ankles) > lim[0] + (2 if "back" in path.replace("\\", "/").split("/") else 0):
        bad.append("ankle %d px" % max(ankles))
    if len(feet) == 2 and abs(feet[0] - feet[1]) > lim[1]:
        bad.append("feet %d/%d" % tuple(feet))
    # the bare shin's length under each cuff (the trouser leg left behind by the step showed a stick of
    # shin, the user); and any skin run below the hips wider than a foot: two shins run together
    shin = 0
    for x, y in edge.items():
        n = 0
        while y + 1 + n < h and k[y + 1 + n][x] == "s":
            n += 1
        shin = max(shin, n)
    if shin > lim[2]:
        bad.append("shin %d rows" % shin)
    wide = max((r[1] - r[0] + 1 for y in range(95, h) for r in runs(k[y], "s")), default=0)
    # from behind the heel shows wider than a shin, as at the ankles (Mio's wider step: an 11 px heel)
    if wide > lim[3] + (2 if "back" in path.replace("\\", "/").split("/") else 0):
        bad.append("skin run %d px" % wide)
    nub = [(x, y) for y in range(110, h) for x in range(1, w - 1) if k[y][x] != "." and k[y][x - 1] == "."
           and k[y][x + 1] == "." and (y == h - 1 or k[y + 1][x] == ".")]
    if nub:
        bad.append("nub under %s" % nub[:4])
    strays = [(x, y) for y in range(1, h - 1) for x in range(1, w - 1) if k[y][x] != "." and all(
        k[y + b][x + a] == "." for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)))]
    if strays:
        bad.append("strays %s" % strays[:4])
    line = "shin %d, skin run %d, ankles max %s, feet %s, cuff %d, bottom %d" % (shin, wide, max(ankles or [0]), feet, cuff, bottom)
    return line, bad


def main(argv):
    root = argv[0]
    lim = [9, 2, 10, 10]
    for a in argv[1:]:
        if a.startswith("--limits="):
            lim = [int(v) for v in a[9:].split(",")]
    poses = POSES
    if "--act" in argv:   # the fishing, work and pole frames (chibi3d_preview.gd --pose=act)
        poses = ["fish/0", "fish/1", "work/0", "work/1", "pole/0", "pole/1"]
    failed = False
    for way in ("front", "back"):
        for pose in poses:
            line, bad = check(os.path.join(root, way, pose + ".png"), lim)
            print("%-5s %-6s %s%s" % (way, pose, line, ("  FAIL " + "; ".join(bad)) if bad else ""))
            failed |= bool(bad)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
