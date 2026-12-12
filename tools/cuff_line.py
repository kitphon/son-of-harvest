"""Each trouser cuff's lower edge one clean line over the bare shin, following the hem's own curve (the user's rule, 2026-12-10, and
their picture of Mio's tl4 sprites, 2026-12-12: trouser pixels hanging into the skin of her legs).

For every shin (bare skin below row 104, one connected piece per leg), the columns it fills in its top rows
are its span. In each of them and three columns either side the cuff's own lower edge is read (the end of
the cloth run from above); a column off its neighbours by more than a row gets the edge carried on from the
good columns either side, so the hem keeps its curve (the user's rule, 2026-12-12: a fix follows the shape
around it, never a straight row). Below the edge, cloth pixels in the span take the skin's colour from beside
them (left, right, then below); at or above it, skin pixels under cloth take the cloth's colour beside them.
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


def trouser(q):
    # the trousers' own grey-blue and its shades (green over 0.6 of blue); a jacket-like navy below the cuff
    # (green under that, 2d345e) is a stray line between the hem and the skin, not the hem
    return cloth(q) and q[1] > 0.6 * q[2]


def net(q):
    # the fishing net's pale beige strings (Mio's work pose), held over the trousers
    return q[3] and q[0] > 170 and q[1] > 150 and q[2] > 120 and q[0] - q[2] < 70 and q[0] - q[1] < 30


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


def run_bottom(p, x, top):
    """The cuff's own lower edge in column x: the last row of the cloth run met going down from row 96 (a
    cloth pixel after skin below it is a stray, not the cuff)."""
    y, last = 96, None
    while y < min(128, top + 9):
        if trouser(p[x, y]):
            last = y
        elif net(p[x, y]):
            pass   # the net held in front of the trousers: look on through its strings
        elif last is not None:
            break
        y += 1
    return last


def curve(low):
    """The edge each column should have: a column off the median of its neighbours (two each side) by more
    than a row is a fault; its edge is carried on from the good columns either side (straight between the
    nearest good one on each side, or on along the two nearest good ones' slope at an end), so the hem keeps
    the bend it has around the fault (the user's rule, 2026-12-12: never a flat row cut across a curve)."""
    xs = sorted(low)
    good = {}
    for x in xs:
        nb = [low[c] for c in range(x - 2, x + 3) if c != x and c in low]
        if not nb:
            good[x] = low[x]
            continue
        nb.sort()
        med = nb[len(nb) // 2] if len(nb) % 2 else (nb[len(nb) // 2 - 1] + nb[len(nb) // 2]) / 2.0
        # a lone column: above both its neighbours or below both (a one-column notch or tooth)
        lone = (x - 1 in low and x + 1 in low and
                ((low[x] < low[x - 1] and low[x] < low[x + 1]) or (low[x] > low[x - 1] and low[x] > low[x + 1])))
        if abs(low[x] - med) <= 1 and not lone:
            good[x] = low[x]
    if len(good) < 2:
        return dict(low)
    gx = sorted(good)
    out = {}
    for x in xs:
        if x in good:
            out[x] = good[x]
            continue
        left = [g for g in gx if g < x]
        right = [g for g in gx if g > x]
        if left and right:
            l, r = left[-1], right[0]
            out[x] = int(round(good[l] + (good[r] - good[l]) * (x - l) / float(r - l)))
        else:
            two = (left[-2:] if left else right[:2])
            if len(two) < 2:
                out[x] = good[two[0]]
            else:
                g0, g1 = two
                out[x] = int(round(good[g1] + (good[g1] - good[g0]) * (x - g1) / float(g1 - g0)))
    return out


def monotone(vals):
    """The hem over a shin with no tooth hanging into the leg and no notch up into the cloth: the sequence
    closest to vals (fewest pixels moved) that only goes down, or only up, across the shin; the hem's slope
    is kept, a dip or a bump of any width taken out (the user, 2026-12-12: blue pixels left on her leg)."""
    best = None
    for sign in (1, -1):
        lv = range(min(vals) - 1, max(vals) + 2)
        cost = {v: abs(vals[0] - v) for v in lv}
        back = []
        for a in vals[1:]:
            new, arg = {}, {}
            for v in lv:
                ok = [u for u in lv if (u <= v if sign > 0 else u >= v)]
                u = min(ok, key=lambda u: (cost[u], abs(u - v)))
                new[v], arg[v] = cost[u] + abs(a - v), u
            back.append(arg)
            cost = new
        v = min(lv, key=lambda v: (cost[v], abs(v - vals[-1])))
        total = cost[v]
        seq = [v]
        for arg in reversed(back):
            v = arg[v]
            seq.append(v)
        seq.reverse()
        if best is None or total < best[0]:
            best = (total, seq)
    return best[1]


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
        # a shin starts right under its cuff (not a foot's toes lower down)
        if sum(1 for x in span if any(cloth(p[x, y]) for y in range(top - 3, top))) * 2 < len(span):
            continue
        # the hem read over the shin and three columns either side where the cuff goes on (its curve)
        low = {}
        for x in range(span[0] - 3, span[-1] + 4):
            if 0 <= x < 96:
                r = run_bottom(p, x, top)
                # past the shin only a cuff that ends by the shin's top (not the other leg's trousers going on
                # down beside it: the hem's curve is this leg's own)
                if r is not None and r >= top - 6 and (x in span or r <= top + 1):
                    low[x] = r
        if len(low) < 2:
            continue
        edge = curve(low)
        # only the columns where the cuff meets the skin (not where the leg's outline runs between them)
        cols = [x for x in span if x in edge and x in low and low[x] + 1 < 128
                and tuple(p[x, low[x] + 1][:3]) != INK]
        if len(cols) >= 2:
            for x, v in zip(cols, monotone([edge[x] for x in cols])):
                edge[x] = v
        for x in span:
            if x not in edge:
                continue
            e = edge[x]
            for y in range(e + 1, min(128, e + 9)):
                if cloth(p[x, y]):
                    c = near(p, x, y, skin, ((-1, 0), (1, 0), (-2, 0), (2, 0), (0, 1), (0, 2), (-1, 1), (1, 1)))
                    if c:
                        p[x, y] = c
                        moved.append((x, y, "skin"))
            for y in range(e, e - 7, -1):
                q = p[x, y]
                if (skin(q) or (cloth(q) and not trouser(q))) and any(trouser(p[x, yy]) for yy in range(y - 6, y)):
                    c = near(p, x, y, trouser, ((-1, 0), (1, 0), (0, -1), (-2, 0), (2, 0), (-1, -1), (1, -1)))
                    if c:
                        p[x, y] = c
                        moved.append((x, y, "cloth"))
            r = run_bottom(p, x, top)
            if r is not None:
                worst = max(worst, abs(r - e))
    # the jacket-like navy left against the skin below the cuffs (outside a shin's span): the skin beside it
    for y in range(104, 128):
        for x in range(1, 95):
            q = p[x, y]
            if cloth(q) and not trouser(q) and any(skin(p[x + a, y + b]) for a, b in ((1, 0), (-1, 0), (0, 1))):
                c = near(p, x, y, skin, ((-1, 0), (1, 0), (0, 1), (-2, 0), (2, 0)))
                if c:
                    p[x, y] = c
                    moved.append((x, y, "navy"))
    return moved, worst


def faults(p):
    """What the rule forbids, left after the fix: a cloth pixel below skin in its column, a skin pixel
    with cloth on both sides in its row (below row 104), lilac or pale pinks, the dark navy line against the
    skin, and a cuff edge over a shin that dips or bumps (cloth hanging into the leg, any width)."""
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
            if (skin(p[x, y]) and cloth(p[x - 1, y]) and cloth(p[x + 1, y])) or lilac(p[x, y]) or (
                    cloth(p[x, y]) and not trouser(p[x, y]) and any(skin(p[x + a, y + b]) for a, b in
                                                                       ((1, 0), (-1, 0), (0, 1), (0, -1)))):
                bad.append((x, y))
    # a hem hanging into the leg: over each shin, the cuff's lower edge must only go down or only go up
    # (a tooth of cloth with skin either side in its rows, of any width, or a notch, is a fault)
    for comp in shins(p):
        top = min(y for _, y in comp)
        span = sorted({x for x, y in comp if y <= top + 3})
        if any(net(p[x, y]) for x in span for y in range(top - 8, top)):
            continue   # behind the net its strings and their ink break the cuff's run: judged by eye there
        cols = [(x, run_bottom(p, x, top)) for x in span]
        cols = [(x, r) for x, r in cols if r is not None and r + 1 < 128 and tuple(p[x, r + 1][:3]) != INK]
        vals = [r for _, r in cols]
        if len(vals) >= 2 and monotone(vals) != vals:
            bad += [(x, r) for (x, r), v in zip(cols, monotone(vals)) if v != r]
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
