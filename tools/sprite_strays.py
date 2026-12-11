"""Stray colours in a figure's picture (the user's rule, 2026-12-11; AGENTS.md "No stray colours").

Every pixel is put in a part by its colour (skin, jacket, trousers, hair, obi, sandal, wood / net, the ink
outline). A pixel is a stray when its own part has at most one of its eight neighbours while another part
has six or more: it takes that part's colour from those neighbours. Only below FACE_BELOW: the head (the
face, the eyes' lights, the hairpin) is left alone.

The ink inside the figure (an ink pixel with no ground among its eight neighbours) is handled by --inner:
  fill  every inner ink pixel between two different parts or two cloth parts takes the colour of the part
        beside it (the line between the trouser legs, the arm and the jacket gone), below FACE_BELOW;
        lines inside the skin (the fingers), against a sandal, the wood or the net, and a hand's lower edge (skin above or
        below a row of three or more ink), the trouser cuffs' edge over the shins (below CUFFS, by the skin) are kept
  keep  the inner lines stay; only bits of ink cut off from any line (no ink among the eight neighbours)
        or a dead end poking one pixel into a part take the part's colour; lines inside the skin are kept
Writes nothing with --dry; --log=<file> lists every change as path x y part.

    python -I tools/sprite_strays.py <pictures dir> --inner=fill|keep [--dry] [--log=file] [--cloth-ratio=k]
"""
import glob
import os
import sys

from PIL import Image

INK = (0x30, 0x1a, 0x20)
FACE_BELOW = 70
CUFFS = 104
# --cloth-ratio=k: jacket and trousers told apart by green against blue (Mio's tl4 pictures, 2026-12-11:
# the jacket a purplish navy, green 0.52-0.58 of blue in light and shade, the trousers a grey-blue, 0.65-0.77,
# their cuffs' highlights too; the old rule by red and green put both in the trousers)
CLOTH_SPLIT = None
ROUND = ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1))


def part(c):
    r, g, b, a = c
    if a == 0:
        return "ground"
    if (r, g, b) == INK:
        return "ink"
    if r > 150 and r > g + 40 and g > 100 and b > 90:
        return "skin"
    if r > 120 and b < 80 and r > g + 30:
        return "obi"
    if r > 150 or (r > 100 and g > 90):
        return "wood"
    if 55 < r <= 150 and r > b + 15 and r >= g:
        return "sandal"
    if max(r, g, b) < 40 and b < r + 30:
        return "hair"
    if CLOTH_SPLIT is not None and b > r + 15:
        return "trousers" if g > CLOTH_SPLIT * b else "jacket"
    if b > r + 15 and g >= 40 and r < 100:
        return "trousers"
    if b > r + 15:
        return "jacket"
    return "hair"


def neighbours(px, w, h, x, y):
    return [(x + dx, y + dy) for dx, dy in ROUND if 0 <= x + dx < w and 0 <= y + dy < h]


def mean(px, pts):
    return tuple(sum(px[p][i] for p in pts) // len(pts) for i in range(3)) + (255,)


def strays(img):
    px = img.load()
    w, h = img.size
    parts = {(x, y): part(px[x, y]) for y in range(h) for x in range(w)}
    out = []
    for y in range(FACE_BELOW, h - 1):
        for x in range(1, w - 1):
            me = parts[x, y]
            if me in ("ground", "ink"):
                continue
            nb = neighbours(px, w, h, x, y)
            if me == "wood" or any(parts[p] == "wood" for p in nb):
                continue
            same = sum(parts[p] == me for p in nb)
            for other in ("skin", "jacket", "trousers", "hair", "obi", "sandal"):
                if {me, other} == {"hair", "jacket"}:
                    continue
                pts = [p for p in nb if parts[p] == other]
                if other != me and same <= 1 and len(pts) >= 6:
                    out.append((x, y, other, mean(px, pts)))
                    break
    for x, y, other, col in out:
        px[x, y] = col
    return [(x, y, o) for x, y, o, _ in out]


def run(parts, x, y):
    l = x
    while parts.get((l - 1, y)) == "ink":
        l -= 1
    r = x
    while parts.get((r + 1, y)) == "ink":
        r += 1
    return r - l + 1


def inner_ink(img, mode):
    px = img.load()
    w, h = img.size
    parts = {(x, y): part(px[x, y]) for y in range(h) for x in range(w)}
    out = []
    for y in range(FACE_BELOW, h - 1):
        for x in range(1, w - 1):
            if parts[x, y] != "ink":
                continue
            nb = neighbours(px, w, h, x, y)
            kinds = [parts[p] for p in nb]
            if "ground" in kinds:
                continue
            body = [k for k in kinds if k != "ink"]
            if not body or any(k in ("sandal", "wood") for k in body):
                continue
            if set(body) == {"skin"}:
                continue
            if mode == "fill":
                if y >= CUFFS and "skin" in body:
                    continue
                if "skin" in (parts[x, y - 1], parts[x, y + 1]) and run(parts, x, y) >= 3:
                    continue
                cloth = [k for k in body if k in ("jacket", "trousers")]
                pick = max(set(cloth or body), key=(cloth or body).count)
            else:
                inks = kinds.count("ink")
                side = [parts[x + dx, y + dy] for dx, dy in ROUND[:4] if parts[x + dx, y + dy] == "ink"]
                if inks > 1 or (inks == 1 and len(side) == 0):
                    continue
                pick = max(set(body), key=body.count)
            pts = [p for p in nb if parts[p] == pick]
            out.append((x, y, pick, mean(px, pts)))
    for x, y, pick, col in out:
        px[x, y] = col
    return [(x, y, p) for x, y, p, _ in out]


def main(argv):
    global CLOTH_SPLIT
    root = argv[0]
    cs = next((a.split("=", 1)[1] for a in argv if a.startswith("--cloth-ratio=")), None)
    CLOTH_SPLIT = float(cs) if cs else None
    mode = next((a.split("=", 1)[1] for a in argv if a.startswith("--inner=")), "keep")
    log = next((a.split("=", 1)[1] for a in argv if a.startswith("--log=")), None)
    lines = []
    for path in sorted(glob.glob(os.path.join(root, "**", "*.png"), recursive=True)):
        img = Image.open(path).convert("RGBA")
        a = inner_ink(img, mode)
        b = strays(img)
        name = os.path.relpath(path, root).replace("\\", "/")
        print(name, "inner", len(a), "strays", len(b))
        lines += [f"{name} {x} {y} {p} {k}" for k, ch in (("inner", a), ("stray", b)) for x, y, p in ch]
        if "--dry" not in argv:
            img.save(path)
    if log:
        open(log, "w", encoding="utf-8").write("\n".join(lines) + "\n")


if __name__ == "__main__":
    main(sys.argv[1:])
