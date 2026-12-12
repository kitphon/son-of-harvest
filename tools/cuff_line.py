"""Each trouser cuff's lower edge one clean straight line over the bare shin (the user's rule, 2026-12-10, and
their picture of Mio's tl4 sprites, 2026-12-12: trouser pixels hanging into the skin of her legs).

For every shin (bare skin below row 104, one connected piece per leg), the columns it fills in its top rows
are its span. In each of them the cuff's lowest cloth pixel (blue over red) is read; the edge is their
median row. Below the edge, cloth pixels in the span take the skin's colour from beside them (left, right,
then below); at or above it, skin pixels under cloth in that column take the cloth's colour from beside them.
First, lilac and pale pinks along a cuff (the cloth's blue mixed into the skin) take the cloth's colour from
beside them in the row, else the skin's.
The ink outline is never changed.

    python -I tools/cuff_line.py <pictures dir> [--dry] [--check]   (--check: only count the faults)
"""
import glob
import os
import sys

from PIL import Image

INK = (0x30, 0x1a, 0x20)


def skin(q):
    # red well over green too: the net's beige (red only a little over green) is not skin
    # and green not under blue: a lilac pink at a cuff's corner (the cloth's blue mixed in) is not skin
    return q[3] and q[0] > 170 and q[0] > q[2] + 30 and q[1] > 110 and q[0] > q[1] + 30 and q[1] >= q[2] - 5


def lilac(q):
    # a lilac or a pale pink-white (blue up to green): Mio's cuffs left both over the shins
    return q[3] and q[0] > 170 and q[0] > q[2] + 30 and q[2] > q[1] - 8


def cloth(q):
    # the trousers (below row 104 every blue is theirs: their grey-blue and its dark navy shade)
    return q[3] and q[2] > q[0] + 15 and tuple(q[:3]) != INK


def shins(p):
    seen, out = set(), []
    for y in range(104, 126):
        for x in range(96):
            if (x, y) in seen or not skin(p[x, y]):
                continue
            st, comp = [(x, y)], []
            seen.add((x, y))
            floor = y + 5   # the shin's top rows only: lower, the two feet touch and run the legs together
            while st:
                cx, cy = st.pop()
                comp.append((cx, cy))
                for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = cx + a, cy + b
                    if 0 <= nx < 96 and 104 <= ny <= floor and (nx, ny) not in seen and skin(p[nx, ny]):
                        seen.add((nx, ny))
                        st.append((nx, ny))
            if len(comp) >= 8:
                out.append(comp)
    return out


def near(p, x, y, test, order):
    for a, b in order:
        q = p[x + a, y + b] if 0 <= x + a < 96 and 0 <= y + b < 128 else (0, 0, 0, 0)
        if test(q):
            return q
    return None


def fix(p):
    moved = []
    worst = 0
    # the lilac pinks along the cuffs (the cloth's blue mixed into the skin): the cloth's colour beside them,
    # else the skin's
    for y in range(100, 128):
        for x in range(1, 95):
            if lilac(p[x, y]):
                c = (near(p, x, y, cloth, ((-1, 0), (1, 0))) or near(p, x, y, skin, ((-1, 0), (1, 0), (0, 1), (-2, 0), (2, 0)))
                     or near(p, x, y, cloth, ((0, -1),)))
                if c:
                    p[x, y] = c
                    moved.append((x, y, "lilac"))
    for comp in shins(p):
        top = min(y for _, y in comp)
        span = sorted({x for x, y in comp if y <= top + 3})
        low = {}
        for x in span:
            ys = [y for y in range(96, min(128, top + 6)) if cloth(p[x, y])]
            if ys:
                low[x] = max(ys)
        # a shin starts right under its cuff (not a foot's toes lower down)
        if len(low) < 2 or sum(1 for x in span if any(cloth(p[x, y]) for y in range(top - 3, top))) * 2 < len(span):
            continue
        edge = sorted(low.values())[len(low) // 2]
        for x in span:
            for y in range(edge + 1, edge + 9):
                if cloth(p[x, y]):
                    c = near(p, x, y, skin, ((-1, 0), (1, 0), (-2, 0), (2, 0), (0, 1), (0, 2), (-1, 1), (1, 1)))
                    if c:
                        p[x, y] = c
                        moved.append((x, y, "skin"))
            if x in low:
                for y in range(edge, low[x] - 6, -1):
                    if skin(p[x, y]) and any(cloth(p[x, yy]) for yy in range(y - 6, y)):
                        c = near(p, x, y, cloth, ((-1, 0), (1, 0), (0, -1), (-2, 0), (2, 0), (-1, -1), (1, -1)))
                        if c:
                            p[x, y] = c
                            moved.append((x, y, "cloth"))
        # what is left: per column of the span, how far the cloth's lowest row is off the edge
        for x in span:
            ys = [y for y in range(96, min(128, top + 9)) if cloth(p[x, y])]
            if ys:
                worst = max(worst, abs(max(ys) - edge))
    return moved, worst


def faults(p):
    """What the rule forbids, left after the fix: a cloth pixel below skin in its column, a skin pixel
    with cloth on both sides in its row (below row 104), and lilac or pale pinks."""
    bad = []
    for x in range(96):
        seen = False
        for y in range(104, 128):
            if skin(p[x, y]):
                seen = True
            elif seen and cloth(p[x, y]):
                bad.append((x, y))
    for y in range(104, 128):
        for x in range(1, 95):
            if (skin(p[x, y]) and cloth(p[x - 1, y]) and cloth(p[x + 1, y])) or lilac(p[x, y]):
                bad.append((x, y))
    return bad


def main(argv):
    root = argv[0]
    tot = left = 0
    for path in sorted(glob.glob(os.path.join(root, "**", "*.png"), recursive=True)):
        im = Image.open(path).convert("RGBA")
        p = im.load()
        moved, worst = fix(p) if "--check" not in argv else ([], 0)
        bad = faults(p)
        tot += len(moved)
        left += len(bad)
        print(os.path.relpath(path, root).replace("\\", "/"), "moved", len(moved), "faults left", len(bad), bad[:4])
        if "--dry" not in argv and "--check" not in argv:
            im.save(path)
    print("total moved", tot, "faults left", left)


if __name__ == "__main__":
    main(sys.argv[1:])
