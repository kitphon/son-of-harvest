"""A 3D villager's renders (tools/chibi3d_preview.gd) made into its sprites: each way moved down to the
villagers' foot line, and the scan's lone paint flecks on the skin cleared (docs/CHIBI3D.md).

  python -I tools/villager3d_px.py <renders dir> <out dir> [--front-down=N] [--back-down=N] [--face-rows=A-B] [--keep] [--specks] [--tidy-feet=ROW] [--pink-off-sole=ROW] [--smile=A-B] [--eyes=A-B] [--obi-blue=A-B,RRGGBB,PEAK] [--hair-dots=A-B] [--back-brown=A-B] [--obi-gaps=A-B] [--fill-key] [--brow-off=A-B] [--eye-rims=A-B] [--eye-shine=A-B[,X0-X1[,DARK]]] [--hem-jags=A-B] [--mouth-smile=A-B[,RRGGBB]] [--mouth-from=DIR,A-B] [--mouth-between=DIR,A-B] [--mouth-dot=DIR,A-B[,X0-X1]] [--hair-teal=A-B] [--cheek-bumps=A-B] [--frames=N] [--act] [--dry]

Writes <out>/front/{idle/0,walk/0-3}.png from the "down" way and <out>/back/... from the "left" way.

A fleck is a skin pixel a little darker than the light skin round it: at least three of its four
neighbours are light skin (red 250 or more, green 175 or more, red 50 over blue: not white cloth) and it is 8-40 darker than their mean in
red. The mouth and the eyes are far darker than that (red under 220), so they are left alone. Fumi's
freckles were drawn in her design; a villager whose design has freckles must not be cleaned (--keep).
"""
import os
import sys
from PIL import Image

POSES = [("idle", "idle/0")] + [("walk%d" % i, "walk/%d" % i) for i in range(4)]


def light(p):
    return p[3] > 0 and p[0] >= 250 and p[1] >= 175 and p[0] - p[2] >= 50     # warm: not the white cloth


def flecks(img, rows):
    """The pixels to clear and the colour each takes, in the face's rows only (a hand's shading pixel
    reads the same way and is left)."""
    w, h = img.size
    px = img.load()
    out = []
    for y in range(max(1, rows[0]), min(h - 1, rows[1])):
        for x in range(1, w - 1):
            p = px[x, y]
            if p[3] == 0 or light(p) or p[0] < 220:
                continue
            nb = [px[x + dx, y + dy] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            ls = [q for q in nb if light(q)]
            if len(ls) < 3:
                continue
            mean = tuple(sum(q[i] for q in ls) // len(ls) for i in range(3))
            if 8 <= mean[0] - p[0] <= 40 or (mean[0] - p[0] < 8 and mean[1] - p[1] >= 25):
                out.append((x, y, mean + (255,)))
    return out


def specks(img, top):
    """Lone near-black pixels below the face (row `top` down) with four light neighbours: a pinhole the
    walk opened between two layers of a scan (Sayo's apron by her sleeve); and a lone coloured dot with four
    white neighbours. Each takes its neighbours' mean."""
    w, h = img.size
    px = img.load()
    out = []
    for y in range(max(1, top), h - 1):
        for x in range(1, w - 1):
            p = px[x, y]
            if p[3] == 0:
                continue
            nb = [px[x + dx, y + dy] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            dark = max(p[:3]) < 60 and all(q[3] > 0 and max(q[:3]) >= 150 for q in nb)
            # a lone coloured dot on white cloth (the apron, the tabi), Sayo's eight-frame walk
            dot = min(p[:3]) < 200 and all(q[3] > 0 and min(q[:3]) >= 225 for q in nb)
            if dark or dot:
                out.append((x, y, tuple(sum(q[i] for q in nb) // 4 for i in range(3)) + (255,)))
    return out


def hair_dots(img, a, b):
    """Lone light pixels in dark hair, rows a..b of a back picture (the user: a brown dot in the middle of
    Shino's hair from behind, a speck of scalp or skin texture through the scan's hair): a pixel at least
    60 brighter than each of its four neighbours, which are all dark (below 80), takes their mean. Back
    pictures only: in front the eyes' highlights are just such dots."""
    w, h = img.size
    px = img.load()
    out = []
    for y in range(max(1, a), min(h - 1, b + 1)):
        for x in range(1, w - 1):
            p = px[x, y]
            if p[3] == 0:
                continue
            nb = [px[x + dx, y + dy] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            if all(q[3] > 0 and max(q[:3]) < 80 and max(p[:3]) - max(q[:3]) >= 60 for q in nb):
                out.append((x, y, tuple(sum(q[i] for q in nb) // 4 for i in range(3)) + (255,)))
    return out


def cheek_bumps(img, a, b):
    """Bumps on the face's left edge, rows a..b of a front picture (Haru's braid scan left a nub of
    cheek one pixel out at eye level, the user): a run of one or two rows whose first opaque column lies
    left of both the row above the run and the row below is drawn in to the nearer of them, its outline
    pixel moved in with it. Returns the rows changed."""
    w, h = img.size
    px = img.load()

    def first(y):
        return next((x for x in range(w) if px[x, y][3] >= 128), None)

    fx = {y: first(y) for y in range(max(0, a - 1), min(h, b + 2))}
    done = []
    y = a
    while y <= b:
        for run in (1, 2):
            up, dn = fx.get(y - 1), fx.get(y + run)
            ys = range(y, y + run)
            if up is None or dn is None or any(fx.get(r) is None for r in ys):
                continue
            to = min(up, dn)
            if all(fx[r] < to for r in ys) and to - min(fx[r] for r in ys) <= 2:
                for r in ys:
                    x0 = fx[r]
                    ink = px[x0, r]
                    for x in range(x0, to):
                        px[x, r] = (0, 0, 0, 0)
                    px[to, r] = ink
                    fx[r] = to
                    done.append(r)
                y += run - 1
                break
        y += 1
    return done


def hair_teal(img, a, b):
    """Grey-green in the hair, rows a..b of a back picture (Haru's arms-down scan painted her hair tie a
    dark teal that shows as streaks down the back of her head; her design has none): a pixel greener than
    it is red and at least as blue as red, darker than 0xb0, takes the mean of the nearest pixels on its row
    that are not, within four each way. Returns the pixels changed."""
    w, h = img.size
    px = img.load()

    def teal(q):
        return q[3] > 0 and q[:3] != INK and q[1] > q[0] + 8 and q[2] >= q[0] and max(q[:3]) < 0xb0

    out = []
    for y in range(max(0, a), min(h, b + 1)):
        for x in range(w):
            if not teal(px[x, y]):
                continue
            got = []
            for d in (-1, 1):
                for k in range(1, 5):
                    xx = x + d * k
                    if 0 <= xx < w and px[xx, y][3] > 0 and px[xx, y][:3] != INK and not teal(px[xx, y]):
                        got.append(px[xx, y])
                        break
            if got:
                out.append((x, y, tuple(sum(q[i] for q in got) // len(got) for i in range(3)) + (255,)))
    for x, y, c in out:
        px[x, y] = c
    return out


def back_brown(img, a, b):
    """Brown in rows a..b of a back picture (the user: a brown loop on Shino's back above the obi, a cord
    knot the image-to-3D model made up; her design shows the front only): a pixel at least as red as it is
    green and blue (the cloth is navy, far bluer) and darker than 150 (skin is lighter) takes the mean of the nearest cloth pixels left
    and right of it on its row."""
    w, h = img.size
    px = img.load()

    def brown(p):
        # brown, and the loop's grey-brown rim (r about b, never navy's blue well over red)
        return p[3] > 0 and p[:3] != INK and p[0] < 150 and p[0] >= p[1] and p[0] + 2 >= p[2]

    out = []
    for y in range(max(0, a), min(h, b + 1)):
        for x in range(w):
            if not brown(px[x, y]):
                continue
            side = []
            for step in (-1, 1):
                i = x + step
                while 0 <= i < w and (brown(px[i, y]) or px[i, y][:3] == INK) and px[i, y][3] > 0:
                    i += step
                if 0 <= i < w and px[i, y][3] > 0:
                    side.append(px[i, y])
            if side:
                out.append((x, y, tuple(sum(q[k] for q in side) // len(side) for k in range(3)) + (255,)))
    return out


def obi_gaps(img, a, b):
    """A short run (up to four) of navy in the obi, rows a..b of a back picture, with the obi's blue right
    beside it on both sides: the foot of Shino's cord loop, painted out to navy on the model (--knot),
    notched the obi's top edge. Each takes the mean of the two blues beside the run (the cord's grey is not
    navy, so it stays)."""
    w, h = img.size
    px = img.load()

    def blue(p):
        return p[3] > 0 and p[2] >= 0x60 and p[2] > p[0] * 2.5 and p[2] > p[1] * 1.3

    def navy(p):
        return p[3] > 0 and p[2] < 0x90 and p[2] > p[0] * 2

    out = []
    for y in range(max(0, a), min(h, b + 1)):
        for x in range(1, w - 1):
            # a lone speck of another colour with the obi's blue all round it (the loop's root)
            if not blue(px[x, y]) and all(blue(px[x + dx, y + dy]) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                nb = [px[x + dx, y + dy] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
                out.append((x, y, tuple(sum(q[k] for q in nb) // 4 for k in range(3)) + (255,)))
        x = 1
        while x < w - 1:
            if navy(px[x, y]) and blue(px[x - 1, y]):
                e = x
                while e < w and navy(px[e, y]):
                    e += 1
                if e < w and e - x <= 4 and blue(px[e, y]):
                    l, r = px[x - 1, y], px[e, y]
                    c = tuple((l[k] + r[k]) // 2 for k in range(3)) + (255,)
                    out += [(i, y, c) for i in range(x, e)]
                x = e
            x += 1
    return out


def brow_off(img, a, b):
    """The grey mark over the far eye, rows a..b of a front picture (the user: Shino's grey specks above her
    right eye, a brow or strand of the scan's painted face, six pixels): greys a touch green and blue
    (g and b over r) between 0x30 and 0x70 take the skin round them, from the edge in. Returns the pixels."""
    w, h = img.size
    px = img.load()

    def mark(p):
        return (p[3] > 0 and max(p[:3]) - min(p[:3]) < 0x18 and 0x30 <= p[0] < 0x70
                and p[1] >= p[0] + 3 and p[2] >= p[0] + 3)

    def skin(p):
        return p[3] > 0 and p[0] > 0xc8 and p[0] > p[2] + 0x18

    todo = {(x, y) for y in range(max(1, a), min(h - 1, b + 1)) for x in range(1, w - 1) if mark(px[x, y])}
    out = []
    while todo:
        done = {}
        for x, y in todo:
            nb = [px[x + dx, y + dy] for dx in (-1, 0, 1) for dy in (-1, 0, 1)
                  if (dx or dy) and (x + dx, y + dy) not in todo and skin(px[x + dx, y + dy])]
            if len(nb) >= 2:
                done[(x, y)] = tuple(sum(q[k] for q in nb) // len(nb) for k in range(3)) + (255,)
        if not done:
            break
        for (x, y), c in done.items():
            px[x, y] = c
            out.append((x, y))
        todo -= set(done)
    return out


def eye_rims(img, a, b):
    """The white and grey rim on each eye's outer side, rows a..b of a front picture (the user: Shino's
    eyes' outer white and grey edge taken off): the two eyes are the near-black blobs there, the left one's
    outer side its left, the right one's its right; on each row the white or grey run from the black out
    to the skin takes the skin's colour just past it. Returns the pixels."""
    w, h = img.size
    px = img.load()

    def black(p):
        # the eyes' black is warm (red over blue); the hair's dark is cool
        return p[3] > 0 and p[:3] != INK and max(p[:3]) < 0x20 and p[0] >= p[2]

    def rim(p):
        return p[3] > 0 and p[:3] != INK and max(p[:3]) - min(p[:3]) < 0x20 and p[0] >= 0x30

    def skin(p):
        return p[3] > 0 and p[0] > 0xc8 and p[0] > p[2] + 0x18

    rows = range(max(0, a), min(h, b + 1))
    pts = [(x, y) for y in rows for x in range(w) if black(px[x, y])]
    if not pts:
        return []
    # the two eyes: split at the widest gap in the black's columns
    cols = sorted({x for x, _ in pts})
    gap = max(range(1, len(cols)), key=lambda i: cols[i] - cols[i - 1])
    mid = (cols[gap - 1] + cols[gap]) / 2
    out = []
    for y in rows:
        left = [x for x, yy in pts if yy == y and x < mid]
        right = [x for x, yy in pts if yy == y and x > mid]
        for xs, step in ((left, -1), (right, 1)):
            if not xs:
                continue
            x = (min(xs) if step < 0 else max(xs)) + step
            run = []
            while 0 <= x < w and rim(px[x, y]):
                run.append(x)
                x += step
            if run and 0 <= x < w and skin(px[x, y]):
                c = px[x, y]
                out += [(i, y, c) for i in run]
    for x, y, c in out:
        px[x, y] = c
    return [(x, y) for x, y, _ in out]


def eye_shine(img, a, b, colour=(248, 246, 244, 255), xs=None, dark=0x20):
    """A catch-light in each eye, rows a..b of a front picture (the user: a sparkle in Shino's eyes, one or
    two pixels): the eyes are the warm near-black blobs there (the hair's dark is cool); in each, the
    top-left-most black pixel with black above, left and below it (so the light sits inside the black, a
    pixel in from its upper left edge, the light being from the upper left) and the one under it are lit.
    `dark`: how dark the eye's black is (Fumi's irises are a dark brown up to 0x2f). Returns the pixels."""
    w, h = img.size
    px = img.load()

    def black(x, y):
        p = px[x, y]
        return p[3] > 0 and p[:3] != INK and max(p[:3]) < dark and p[0] >= p[2]

    rows = range(max(1, a), min(h - 2, b + 1))
    # xs: the columns the eyes are in (Haru's face edge and hair have warm dark pixels in the eyes' rows)
    span = range(max(1, xs[0]), min(w - 1, xs[1] + 1)) if xs else range(1, w - 1)
    pts = [(x, y) for y in rows for x in span if black(x, y)]
    if not pts:
        return []
    cols = sorted({x for x, _ in pts})
    gap = max(range(1, len(cols)), key=lambda i: cols[i] - cols[i - 1])
    mid = (cols[gap - 1] + cols[gap]) / 2
    out = []
    for side in (lambda x: x < mid, lambda x: x > mid):
        eye = [(x, y) for x, y in pts if side(x)]
        if not eye:
            continue
        x0 = min(x for x, _ in eye); y0 = min(y for _, y in eye)
        inner = [(x, y) for x, y in eye if black(x - 1, y) and black(x, y - 1) and black(x, y + 1)
                 and black(x, y + 2)]
        if not inner:
            continue
        x, y = min(inner, key=lambda q: (q[0] - x0) + (q[1] - y0))
        out += [(x, y), (x, y + 1)]
    for x, y in out:
        px[x, y] = colour
    return out


def hem_jags(img, a, b):
    """Bumps one or two rows long on the figure's outline, rows a..b (the user: pixels sticking out of the
    edge of Shino's hem in the walk): on each side, a run of rows whose outer edge stands out past the rows
    just above and below it is cut back to the further of those two, its new edge in ink. Returns the
    rows trimmed."""
    w, h = img.size
    px = img.load()
    out = []
    for side in (1, -1):
        def edge(y):
            xs = [x for x in range(w) if px[x, y][3] > 0]
            return (max(xs) if side > 0 else min(xs)) if xs else None
        y = a
        while y <= b:
            e = edge(y)
            if e is None:
                y += 1
                continue
            for n in (1, 2):
                above, below = edge(y - 1), edge(y + n)
                run = [edge(y + k) for k in range(n)]
                if above is None or below is None or None in run:
                    continue
                lim = max(above, below) if side > 0 else min(above, below)
                if all((r - lim) * side >= 1 for r in run):
                    for k in range(n):
                        yy = y + k
                        x = run[k]
                        while (x - lim) * side > 0:
                            px[x, yy] = (0, 0, 0, 0)
                            x -= side
                        px[lim, yy] = INK + (255,)
                        out.append((side, yy))
                    break
            y += 1
    return out


def mouth_smile(img, a, b, colour=None):
    """A smile from the mouth's two dark dots, rows a..b of a front picture (the user: Shino smiling more;
    her design's mouth a small dark curve): the dots are the near-black pixels with skin round them below the
    eyes (the eyes' black has black beside it); the upper-left one is the anchor and the mouth becomes a
    level two-pixel line (1, 1), (2, 1) from it (corners up smiled too much), in the dots' colour softened
    toward the skin above, the old dots taken back to skin first. Returns the pixels."""
    w, h = img.size
    px = img.load()

    def dark(p):
        return p[3] > 0 and p[:3] != INK and max(p[:3]) < 0x30

    def skin(p):
        return p[3] > 0 and p[0] > 0xc8 and p[0] > p[2] + 0x18

    dots = [(x, y) for y in range(max(1, a), min(h - 1, b + 1)) for x in range(1, w - 1)
            if dark(px[x, y]) and sum(skin(px[x + dx, y + dy]) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))) >= 3]
    if not dots:
        return []
    x0, y0 = min(dots, key=lambda q: (q[1], q[0]))
    ink = px[x0, y0] if colour is None else colour
    for x, y in dots:
        nb = [px[x + dx, y + dy] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)) if skin(px[x + dx, y + dy])]
        px[x, y] = tuple(sum(q[k] for q in nb) // len(nb) for k in range(3)) + (255,)
    # a small closed mouth (the user, three times: the curve smiled too much, then still, then still): only
    # the two-pixel line, a little lighter than the dots' dark, no corners turned up
    out = []
    for dx, dy, t in ((1, 1, 0.3 if colour is None else 0.0), (2, 1, 0.3 if colour is None else 0.0)):
        x, y = x0 + dx, y0 + dy
        sk = px[x, y - 1]
        px[x, y] = tuple(int(ink[k] * (1 - t) + sk[k] * t) for k in range(3)) + (255,)
        out.append((x, y))
    return out


def mouth_dots(img, a, b, colour=(0xd0, 0x65, 0x62, 255)):
    """The mouth's two dark corner dots kept where they are and drawn in a rosy colour, rows a..b of a
    front picture (the user: Fumi's line mouth lost her smile; her two dots read as a closed smile, so
    they stay, only in Sayo's rosy d06562 like the others' mouths): the first pair as mouth_line finds
    them. Returns the pixels."""
    w, h = img.size
    px = img.load()

    def dark(p):
        return p[3] > 0 and p[:3] != INK and max(p[:3]) < 0x48

    def skin(p):
        return p[3] > 0 and p[0] > 0xc8 and p[0] > p[2] + 0x18

    nbs = ((1, 0), (-1, 0), (0, 1), (0, -1))
    dots = [(x, y) for y in range(max(1, a), min(h - 1, b + 1)) for x in range(1, w - 1)
            if dark(px[x, y]) and sum(skin(px[x + dx, y + dy]) for dx, dy in nbs) >= 3]
    for i, (x1, y1) in enumerate(dots):
        for x2, y2 in dots[i + 1:]:
            if y2 == y1 and 3 <= x2 - x1 <= 7:
                px[x1, y1] = colour
                px[x2, y2] = colour
                return [(x1, y1), (x2, y2)]
    return []


def mouth_line(img, a, b, colour=(0xd0, 0x65, 0x62, 255)):
    """A small rosy mouth from the mouth's two dark corner dots, rows a..b of a front picture (the user:
    Fumi's mouth like the others', a two-pixel line in Sayo's rosy colour as Shino's and Haru's): the dots
    are the near-black pixels with skin on three sides or more, the first pair 3 to 7 columns apart on one
    row; both go back to the skin round them and a level two-pixel line goes under their middle on their
    row, over skin only. Returns the pixels."""
    w, h = img.size
    px = img.load()

    def dark(p):
        return p[3] > 0 and p[:3] != INK and max(p[:3]) < 0x48

    def skin(p):
        return p[3] > 0 and p[0] > 0xc8 and p[0] > p[2] + 0x18

    nbs = ((1, 0), (-1, 0), (0, 1), (0, -1))
    dots = [(x, y) for y in range(max(1, a), min(h - 1, b + 1)) for x in range(1, w - 1)
            if dark(px[x, y]) and sum(skin(px[x + dx, y + dy]) for dx, dy in nbs) >= 3]
    for i, (x1, y1) in enumerate(dots):
        for x2, y2 in dots[i + 1:]:
            if y2 == y1 and 3 <= x2 - x1 <= 7:
                for x, y in ((x1, y1), (x2, y2)):
                    nb = [px[x + dx, y + dy] for dx, dy in nbs if skin(px[x + dx, y + dy])]
                    px[x, y] = tuple(sum(q[k] for q in nb) // len(nb) for k in range(3)) + (255,)
                cx = (x1 + x2) // 2
                out = []
                for x in (cx, cx + 1):
                    if skin(px[x, y1]):
                        px[x, y1] = colour
                        out.append((x, y1))
                return out
    return []


def mouth_from(img, other, a, b):
    """The mouth taken back from another render of the same frame, rows a..b of a front picture: the
    --ss=4 render's block vote drops a one-pixel mouth (Haru's rosy two pixels went), so the one-sample
    render's mouth pixels (red well over green, darker than skin) are copied where this picture has skin
    there. Returns the pixels."""
    px = img.load()
    op = other.load()
    w, h = img.size
    out = []
    for y in range(max(0, a), min(h, b + 1)):
        for x in range(w):
            q, p = op[x, y], px[x, y]
            if (q[3] > 0 and q[0] - q[1] >= 0x40 and q[0] < 0xd8 and p[3] > 0 and p[0] > 0xd8
                    and p[0] > p[2] + 0x18):
                px[x, y] = q
                out.append((x, y))
    return out


def mouth_dot(img, other, a, b, xs=None, colour=(0xd0, 0x65, 0x62, 255)):
    """A small mouth where another render of the same frame has the mouth as one dark dot, rows a..b
    (columns xs) of a front picture (Mio's scan: one near-black pixel three rows under the nose in the
    one-sample render, the --ss=4 vote drops it): the darkest pixel there with skin on three sides or more
    sets the place, a level two-pixel line on its row toward its darker neighbour, in `colour` (Sayo's
    rosy one, as the others'), over skin only. Returns the pixels."""
    px = img.load()
    op = other.load()
    w, h = img.size

    def skin(p):
        return p[3] > 0 and p[0] > 0xc8 and p[0] > p[2] + 0x18

    span = range(max(1, xs[0]), min(w - 1, xs[1] + 1)) if xs else range(1, w - 1)
    best = None
    for y in range(max(1, a), min(h - 1, b + 1)):
        for x in span:
            q = op[x, y]
            if q[3] == 0 or q[:3] == INK or max(q[:3]) >= 0x60:
                continue
            if sum(skin(op[x + dx, y + dy]) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))) < 3:
                continue
            if best is None or max(q[:3]) < best[0]:
                best = (max(q[:3]), x, y)
    if best is None:
        return []
    _, x, y = best
    x0 = x - 1 if sum(op[x - 1, y][:3]) < sum(op[x + 1, y][:3]) else x
    out = []
    for xx in (x0, x0 + 1):
        if skin(px[xx, y]):
            px[xx, y] = colour
            out.append((xx, y))
    return out


def mouth_between(img, other, a, b, colour=(0xd0, 0x65, 0x62, 255)):
    """A small mouth where another render of the same frame has the mouth's two corner dots, rows a..b of
    a front picture (Haru's braid scan turned to face lower left: its mouth a pair of rosy dots five apart
    in the one-sample render, the --ss=4 vote drops both): the first pair of such dots (red well over
    green, darker than skin) 3 to 7 columns apart and at most a row apart sets the place, a level two-pixel
    line under their middle on the lower dot's row, in `colour` (Sayo's rosy one), over skin only.
    Returns the pixels."""
    px = img.load()
    op = other.load()
    w, h = img.size
    dots = [(x, y) for y in range(max(0, a), min(h, b + 1)) for x in range(w)
            if op[x, y][3] > 0 and op[x, y][0] - op[x, y][1] >= 0x40 and op[x, y][0] < 0xd8]
    for i, (x1, y1) in enumerate(dots):
        for x2, y2 in dots[i + 1:]:
            if 3 <= abs(x2 - x1) <= 7 and abs(y2 - y1) <= 1:
                cx = (x1 + x2) // 2
                y = max(y1, y2)
                out = []
                for x in (cx, cx + 1):
                    p = px[x, y]
                    if p[3] > 0 and p[0] > 0xd8 and p[0] > p[2] + 0x18:
                        px[x, y] = colour
                        out.append((x, y))
                return out
    return []


def fill_key(img):
    """Magenta (red and blue well over green) is a key painted on the model where something was taken off
    (chibi3d_preview.gd --patch): each such pixel takes the mean of its cloth neighbours (eight ways: navy,
    not the obi's blue, the hair's grey or the ink), from the edge in, until none is left, so the hole takes
    the cloth's colours round it. Returns how many."""
    w, h = img.size
    px = img.load()

    def key(p):
        return p[3] > 0 and p[0] > 0x50 and p[2] > 0x50 and p[1] * 2 < min(p[0], p[2])

    def cloth(p):
        return p[3] > 0 and p[:3] != INK and p[2] < 0x70 and p[2] > p[0] * 2 and p[2] > p[1] * 1.4

    todo = {(x, y) for y in range(h) for x in range(w) if key(px[x, y])}
    # the cut's rim facing away, near black, at the key's edge: filled with it
    todo |= {(x, y) for y in range(1, h - 1) for x in range(1, w - 1) if px[x, y][3] > 0 and px[x, y][:3] != INK
             and max(px[x, y][:3]) < 0x38
             and sum((x + dx, y + dy) in todo for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))) >= 2}
    n = len(todo)
    while todo:
        done = {}
        for x, y in todo:
            nb = [px[x + dx, y + dy] for dx in (-1, 0, 1) for dy in (-1, 0, 1) if (dx or dy)
                  and 0 <= x + dx < w and 0 <= y + dy < h and (x + dx, y + dy) not in todo
                  and cloth(px[x + dx, y + dy])]
            if len(nb) >= 2:
                done[(x, y)] = tuple(sum(q[k] for q in nb) // len(nb) for k in range(3)) + (255,)
        if not done:
            break
        for (x, y), c in done.items():
            px[x, y] = c
        todo -= set(done)
    return n


INK = (48, 26, 32)


def tidy_feet(img, top):
    """Ragged bits round the feet, from row `top` down (the user: stray pixels behind Sayo's sandals in
    the walk): a run of one or two colour pixels (empty or ink both sides) with nothing under it is a spur's tip,
    cleared, and again until none is left; then any ink no longer touching a colour pixel (eight ways)
    goes, and any colour pixel left next to the clear gets its ink back. Returns the pixels changed."""
    w, h = img.size
    px = img.load()
    ink = lambda p: p[3] > 0 and p[:3] == INK
    col = lambda p: p[3] > 0 and p[:3] != INK
    changed = set()
    while True:
        cut = []
        for y in range(top, h):
            x = 0
            while x < w:
                if not col(px[x, y]):
                    x += 1
                    continue
                x1 = x
                while x1 < w and col(px[x1, y]):
                    x1 += 1
                # a run of one or two with no colour under it: a spur's tip
                if x1 - x <= 2 and not any(y + 1 < h and col(px[i, y + 1]) for i in range(x, x1)):
                    cut += [(i, y) for i in range(x, x1)]
                x = x1
        if not cut:
            break
        for x, y in cut:
            px[x, y] = (0, 0, 0, 0)
            changed.add((x, y))
    for y in range(top, h):
        for x in range(w):
            if ink(px[x, y]) and not any(col(px[x + dx, y + dy]) for dx in (-1, 0, 1) for dy in (-1, 0, 1)
                                         if 0 <= x + dx < w and 0 <= y + dy < h):
                px[x, y] = (0, 0, 0, 0)
                changed.add((x, y))
    for y in range(top, h):
        for x in range(w):
            if px[x, y][3] == 0 and any(col(px[x + dx, y + dy]) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
                                        if 0 <= x + dx < w and 0 <= y + dy < h):
                px[x, y] = INK + (255,)
                changed.add((x, y))
    return sorted(changed)


def pink_off_sole(img, top):
    """Pink pixels touching the sole's brown, from row `top` down (Fumi's: the user, the thong's pink
    showing through into the shoes): each takes the tabi's white, the mean of the white pixels round the
    feet; the pink band over the foot stays. Pink: red 170 or more, 60 over green, 40 over blue. The
    sole: not the ink, every channel under 130. Returns the pixels changed."""
    w, h = img.size
    px = img.load()
    pink = lambda p: p[3] and p[0] >= 170 and p[0] - p[1] >= 60 and p[0] - p[2] >= 40
    sole = lambda p: p[3] and p[:3] != INK and max(p[:3]) < 130
    whites = [px[x, y] for y in range(top, h) for x in range(w) if px[x, y][3] and min(px[x, y][:3]) >= 200]
    if not whites:
        return []
    white = tuple(sum(q[i] for q in whites) // len(whites) for i in range(3)) + (255,)
    out = [(x, y) for y in range(top, h) for x in range(w) if pink(px[x, y]) and any(
        sole(px[x + dx, y + dy]) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))
        if 0 <= x + dx < w and 0 <= y + dy < h)]
    for x, y in out:
        px[x, y] = white
    return out


def feet_majority(img, top):
    """Lone pixels on flat-painted feet, from row `top` down (Haru's --sandal: the scan's lumpy faces lit
    two-tone and the body's bits of the feet left single sock or shade pixels in the toes, the user: a
    mess): a pixel no 4-neighbour shares its colour with takes its neighbours' most common colour (the
    ink and the clear left alone), twice over. Returns the pixels changed."""
    w, h = img.size
    px = img.load()
    out = []
    for _ in range(2):
        ch = []
        for y in range(top, h - 1):
            for x in range(1, w - 1):
                p = px[x, y]
                if p[3] == 0 or p[:3] == INK:
                    continue
                nb = [px[x + dx, y + dy] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
                if any(q == p for q in nb):
                    continue
                cols = [q for q in nb if q[3] and q[:3] != INK]
                if len(cols) < 2:
                    continue
                best = max(cols, key=cols.count)
                if cols.count(best) >= 2:
                    ch.append((x, y, best))
        for x, y, c in ch:
            px[x, y] = c
        out += [(x, y) for x, y, _ in ch]
    return out


def islands(img, most=12):
    """Small bits standing apart from the figure (8-way, at most `most` pixels): a scrap of a sleeve's
    inside left behind when the arm turns in (Haru's --arms-in). Cleared. Returns the pixels cleared."""
    w, h = img.size
    px = img.load()
    seen = set()
    out = []
    for y in range(h):
        for x in range(w):
            if px[x, y][3] == 0 or (x, y) in seen:
                continue
            comp, todo = [], [(x, y)]
            seen.add((x, y))
            while todo:
                a, b = todo.pop()
                comp.append((a, b))
                for dx in (-1, 0, 1):
                    for dy in (-1, 0, 1):
                        q = (a + dx, b + dy)
                        if 0 <= q[0] < w and 0 <= q[1] < h and q not in seen and px[q][3]:
                            seen.add(q)
                            todo.append(q)
            if len(comp) <= most:
                out += comp
    for q in out:
        px[q] = (0, 0, 0, 0)
    # a scrap joined to the figure only by the ink round it: a few colour pixels with nothing but ink
    # and clear round them, then the ink left touching no colour
    col = lambda q: px[q][3] and px[q][:3] != INK
    seen = set()
    for y in range(h):
        for x in range(w):
            if not col((x, y)) or (x, y) in seen:
                continue
            comp, todo = [], [(x, y)]
            seen.add((x, y))
            while todo:
                a, b = todo.pop()
                comp.append((a, b))
                for dx in (-1, 0, 1):
                    for dy in (-1, 0, 1):
                        q = (a + dx, b + dy)
                        if 0 <= q[0] < w and 0 <= q[1] < h and q not in seen and col(q):
                            seen.add(q)
                            todo.append(q)
            if len(comp) <= 3:
                for q in comp:
                    px[q] = (0, 0, 0, 0)
                out += comp
    for y in range(h):
        for x in range(w):
            if px[x, y][3] and px[x, y][:3] == INK and not any(
                    0 <= x + dx < w and 0 <= y + dy < h and col((x + dx, y + dy))
                    for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
                px[x, y] = (0, 0, 0, 0)
                out.append((x, y))
    return out


def blue_in_skin(img, top):
    """Blue pixels inside a hand from row `top` down (Shino's dyed fingertips, the user: take the blue off
    her hands): a pixel bluer than red with three or four skin neighbours (four ways) takes their mean,
    again until none is left. Returns the pixels changed."""
    w, h = img.size
    px = img.load()
    skin = lambda p: p[3] and p[0] >= 200 and p[0] - p[2] >= 30
    out = []
    while True:
        ch = []
        for y in range(top, h - 1):
            for x in range(1, w - 1):
                p = px[x, y]
                if not p[3] or p[:3] == INK or p[2] <= p[0]:
                    continue
                nb = [px[x + dx, y + dy] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))]
                sk = [q for q in nb if skin(q)]
                if len(sk) >= 3:
                    ch.append((x, y, tuple(sum(q[i] for q in sk) // len(sk) for i in range(3)) + (255,)))
        if not ch:
            return out
        for x, y, c in ch:
            px[x, y] = c
        out += [(x, y) for x, y, _ in ch]


def smile(img, top, bottom):
    """A mouth that came out as two dark dots three apart with skin between (Shino's arms-down scan: read
    as a nose, the user's design has a small smile): the two skin pixels under the gap take the dots'
    colour, a smile's curve. Rows `top` to `bottom`. Returns the pixels changed."""
    px = img.load()
    skin = lambda p: p[3] and p[0] >= 200 and p[0] - p[2] >= 30
    dark = lambda p: p[3] and max(p[:3]) < 0x50
    out = []
    for y in range(top, bottom):
        for x in range(1, img.size[0] - 4):
            if dark(px[x, y]) and dark(px[x + 3, y]) and all(skin(px[x + i, y]) for i in (1, 2))                     and all(skin(px[x + i, y + 1]) for i in (0, 1, 2, 3)):
                c = tuple((px[x, y][i] + px[x + 3, y][i]) // 2 for i in range(3)) + (255,)
                sk = px[x + 1, y]
                soft = tuple((2 * sk[i] + c[i]) // 3 for i in range(3)) + (255,)
                px[x, y] = soft
                px[x + 3, y] = soft
                for i in (1, 2):
                    px[x + i, y + 1] = c
                    out.append((x + i, y + 1))
    return out


def obi_blue(img, top, bottom, target, peak):
    """A sash that came out teal (Shino's arms-down scan: her design's obi is a clear blue): pixels in
    rows `top` to `bottom` with green well over red (0x28) and blue over green take `target`, scaled by
    their blue over `peak` (the brightest sash pixel's blue), so its shading stays. Returns the count."""
    px = img.load()
    n = 0
    for y in range(top, min(bottom, img.size[1])):
        for x in range(img.size[0]):
            p = px[x, y]
            if p[3] and p[2] > p[1] and p[1] - p[0] >= 0x28:
                f = min(1.0, p[2] / peak)
                px[x, y] = tuple(min(255, int(c * f)) for c in target) + (255,)
                n += 1
    return n


EYE = ["..KKKKK.",
       ".KDDDDDK",
       "KDDDDWWD",
       "DDDDDWWD",
       "DDDDDDDD",
       "DDDDDDDD",
       "DLDDDDDD",
       "DDLDDDDD",
       ".DDDDDD."]
EYE_COL = {"K": (0x14, 0x0c, 0x10), "D": (0x2e, 0x1c, 0x20), "W": (0xff, 0xff, 0xff), "L": (0x8a, 0x62, 0x5e)}


def eyes(img, top, bottom):
    """The scanned eyes taken out and two drawn ones put in their place (Shino's design looks inward,
    the whites on the outer sides: the user found the eyes lopsided, 2026-12-09): the two largest dark
    blobs in rows `top` to `bottom` are the eyes; their dark, white and grey pixels (and the whites
    beside them) take the skin round them, then EYE is drawn centred on each, the same in both, the
    highlight on the same side. Returns the eyes' centres."""
    px = img.load()
    w, h = img.size
    dark = lambda p: p[3] and max(p[:3]) < 0x40
    skin = lambda p: p[3] and p[0] >= 200 and p[0] - p[2] >= 30
    seen, blobs = set(), []
    for y in range(top, bottom):
        for x in range(w):
            if (x, y) in seen or not dark(px[x, y]):
                continue
            st, comp = [(x, y)], []
            seen.add((x, y))
            while st:
                cx, cy = st.pop()
                comp.append((cx, cy))
                for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                    if top <= ny < bottom and 0 <= nx < w and (nx, ny) not in seen and dark(px[nx, ny]):
                        seen.add((nx, ny))
                        st.append((nx, ny))
            # an eye has skin (or its white) round most of it; the hair's dark lies against more hair
            cs = set(comp)
            ring = {(cx + dx, cy + dy) for cx, cy in comp for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))} - cs
            ring = [q for q in ring if 0 <= q[0] < w and 0 <= q[1] < h]
            light = sum(1 for q in ring if px[q][3] and max(px[q][:3]) >= 0x60)
            if 12 <= len(comp) <= 90 and ring and light >= 0.6 * len(ring):
                blobs.append(comp)
    blobs = sorted(blobs, key=len, reverse=True)[:2]
    boxes = []
    for comp in blobs:
        x0, x1 = min(c[0] for c in comp), max(c[0] for c in comp)
        y0, y1 = min(c[1] for c in comp), max(c[1] for c in comp)
        boxes.append((comp, x0, x1, y0, y1))
    # both drawn at one height (the scan's two eyes sat a pixel or two apart: lopsided)
    ey = (sum(b[3] + b[4] + 1 for b in boxes) // 2 // max(1, len(boxes))) if boxes else 0
    out = []
    for comp, x0, x1, y0, y1 in boxes:
        bx0, bx1, by0, by1 = x0 - 4, x1 + 4, y0 - 4, y1 + 2
        sk = [px[x, y] for y in range(by0, by1 + 1) for x in range(bx0, bx1 + 1)
              if 0 <= x < w and 0 <= y < h and skin(px[x, y])]
        if not sk:
            continue
        mean = tuple(sum(q[i] for q in sk) // len(sk) for i in range(3)) + (255,)
        inside = lambda x, y: bx0 <= x <= bx1 and by0 <= y <= by1 and 0 <= x < w and 0 <= y < h
        # the eye, its white and lid, the brow's grey: every pale or grey pixel in the box, and every
        # dark patch in it that does not run out of the box (the hair does)
        for y in range(by0 - 3, by1 + 1):
            for x in range(bx0, bx1 + 1):
                if 0 <= x < w and 0 <= y < h:
                    q = px[x, y]
                    if q[3] and not skin(q) and not dark(q) and (y >= by0 or abs(q[0] - q[2]) < 0x28):
                        px[x, y] = mean
        done = set()
        for y in range(by0, by1 + 1):
            for x in range(bx0, bx1 + 1):
                if not inside(x, y) or (x, y) in done or not dark(px[x, y]):
                    continue
                st, cc, edge = [(x, y)], [], False
                done.add((x, y))
                while st:
                    cx, cy = st.pop()
                    cc.append((cx, cy))
                    for nx, ny in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                        if not inside(nx, ny):
                            if 0 <= nx < w and 0 <= ny < h and dark(px[nx, ny]):
                                edge = True
                            continue
                        if (nx, ny) not in done and dark(px[nx, ny]):
                            done.add((nx, ny))
                            st.append((nx, ny))
                if not edge:
                    for q in cc:
                        px[q] = mean
        cx = (x0 + x1 + 1) // 2
        ox, oy = cx - len(EYE[0]) // 2, ey - len(EYE) // 2
        for j, row in enumerate(EYE):
            for i, ch in enumerate(row):
                if ch in EYE_COL:
                    px[ox + i, oy + j] = EYE_COL[ch] + (255,)
        out.append((cx, ey))
    return out


MOUTH = ["S..S",
         ".DD."]


def mouth(img, top, bottom, left, right):
    """The scan's mouth (a few dark pixels, uneven) taken out between columns `left` and `right`, rows
    `top` to `bottom`, and MOUTH drawn at their middle: a small smile, the same in every frame. D is
    the darkest of them, S half-way between it and the skin. Returns where it went."""
    px = img.load()
    skin = lambda p: p[3] and p[0] >= 200 and p[0] - p[2] >= 30
    pts = [(x, y) for y in range(top, bottom) for x in range(left, right)
           if px[x, y][3] and max(px[x, y][:3]) < 0x50]
    if not pts:
        return None
    sk = [px[x, y] for y in range(top, bottom) for x in range(left, right) if skin(px[x, y])]
    mean = tuple(sum(q[i] for q in sk) // len(sk) for i in range(3)) + (255,)
    d = min((px[q] for q in pts), key=lambda c: sum(c[:3]))
    for q in pts:
        px[q] = mean
    cx = round(sum(q[0] for q in pts) / len(pts))
    cy = min(q[1] for q in pts)
    col = {"D": d, "S": tuple((2 * mean[i] + d[i]) // 3 for i in range(3)) + (255,)}
    for j, row in enumerate(MOUTH):
        for i, ch in enumerate(row):
            if ch in col:
                px[cx - 2 + i, cy + j] = col[ch]
    return (cx, cy)


def main(argv):
    src, dst = argv[0], argv[1]
    down = {"front": 0, "back": 0}
    dry = "--dry" in argv
    keep = "--keep" in argv
    rows = (0, 72)
    for a in argv[2:]:
        if a.startswith("--front-down="):
            down["front"] = int(a.split("=")[1])
        elif a.startswith("--back-down="):
            down["back"] = int(a.split("=")[1])
        elif a.startswith("--face-rows="):
            rows = tuple(int(v) for v in a.split("=")[1].split("-"))
    n = next((int(a.split("=")[1]) for a in argv if a.startswith("--frames=")), 4)
    poses = [("idle", "idle/0")] + [("walk%d" % i, "walk/%d" % i) for i in range(n)]
    if "--act" in argv:   # chibi3d_preview.gd --pose=act: the fishing, work and pole frames instead
        poses = [("fish0", "fish/0"), ("fish1", "fish/1"), ("work0", "work/0"), ("work1", "work/1"), ("pole0", "pole/0"), ("pole1", "pole/1")]
    for way, render in (("front", "down"), ("back", "left")):
        for pose, path in poses:
            im = Image.open(os.path.join(src, "%s_%s.png" % (render, pose))).convert("RGBA")
            d = down[way]
            o = Image.new("RGBA", im.size, (0, 0, 0, 0))
            o.paste(im.crop((0, 0, im.width, im.height - d)), (0, d))
            for a in argv:
                if a.startswith("--brow-off=") and way == "front":
                    ra, rb = (int(v) for v in a.split("=")[1].split("-"))
                    print("  brow off", brow_off(o, ra, rb))
            for a in argv:
                if a.startswith("--eye-rims=") and way == "front":
                    ra, rb = (int(v) for v in a.split("=")[1].split("-"))
                    print("  eye rims", eye_rims(o, ra, rb))
            for a in argv:
                if a.startswith("--eye-shine=") and way == "front":
                    # --eye-shine=A-B[,X0-X1[,DARK]]: the eyes' rows, their columns when other dark is near,
                    # and how dark the eye's black is (hex, default 20)
                    v = a.split("=")[1].split(",")
                    ra, rb = (int(u) for u in v[0].split("-"))
                    xs = tuple(int(u) for u in v[1].split("-")) if len(v) > 1 else None
                    dk = int(v[2], 16) if len(v) > 2 else 0x20
                    print("  eye shine", eye_shine(o, ra, rb, xs=xs, dark=dk))
            for a in argv:
                if a.startswith("--cheek-bumps=") and way == "front":
                    ra, rb = (int(v) for v in a.split("=")[1].split("-"))
                    print("  cheek bumps", cheek_bumps(o, ra, rb))
            for a in argv:
                if a.startswith("--mouth-smile=") and way == "front":
                    # --mouth-smile=A-B[,RRGGBB]: the colour the mouth is drawn in (the user: rosy like Sayo's)
                    v = a.split("=")[1].split(",")
                    ra, rb = (int(u) for u in v[0].split("-"))
                    col = tuple(int(v[1][i:i + 2], 16) for i in (0, 2, 4)) + (255,) if len(v) > 1 else None
                    print("  mouth smile", mouth_smile(o, ra, rb, col))
            for a in argv:
                if a.startswith("--mouth-from=") and way == "front":
                    # --mouth-from=<renders dir>,A-B: the same frame's render to take the mouth from
                    v = a.split("=")[1].split(",")
                    ra, rb = (int(u) for u in v[1].split("-"))
                    other = Image.open(os.path.join(v[0], "%s_%s.png" % (render, pose))).convert("RGBA")
                    oo = Image.new("RGBA", other.size, (0, 0, 0, 0))
                    oo.paste(other.crop((0, 0, other.width, other.height - d)), (0, d))
                    print("  mouth from", mouth_from(o, oo, ra, rb))
            for a in argv:
                if a.startswith("--mouth-dot=") and way == "front":
                    # --mouth-dot=<renders dir>,A-B[,X0-X1]: the one-sample render whose dark dot places the mouth
                    v = a.split("=")[1].split(",")
                    ra, rb = (int(u) for u in v[1].split("-"))
                    xs = tuple(int(u) for u in v[2].split("-")) if len(v) > 2 else None
                    other = Image.open(os.path.join(v[0], "%s_%s.png" % (render, pose))).convert("RGBA")
                    oo = Image.new("RGBA", other.size, (0, 0, 0, 0))
                    oo.paste(other.crop((0, 0, other.width, other.height - d)), (0, d))
                    print("  mouth dot", mouth_dot(o, oo, ra, rb, xs))
            for a in argv:
                if a.startswith("--mouth-between=") and way == "front":
                    # --mouth-between=<renders dir>,A-B: the one-sample render whose corner dots place the mouth
                    v = a.split("=")[1].split(",")
                    ra, rb = (int(u) for u in v[1].split("-"))
                    other = Image.open(os.path.join(v[0], "%s_%s.png" % (render, pose))).convert("RGBA")
                    oo = Image.new("RGBA", other.size, (0, 0, 0, 0))
                    oo.paste(other.crop((0, 0, other.width, other.height - d)), (0, d))
                    print("  mouth between", mouth_between(o, oo, ra, rb))
            for a in argv:
                if a.startswith("--hair-teal=") and way == "back":
                    ra, rb = (int(v) for v in a.split("=")[1].split("-"))
                    print("  hair teal", len(hair_teal(o, ra, rb)))
            if "--fill-key" in argv:
                print("  key filled", fill_key(o))
            fl = [] if keep else flecks(o, rows)
            if "--specks" in argv:
                fl += specks(o, rows[1])
            for a in argv:
                if a.startswith("--hair-dots=") and way == "back":
                    ha, hb = (int(v) for v in a.split("=")[1].split("-"))
                    hd = hair_dots(o, ha, hb)
                    print("  hair dots", hd)
                    fl += hd
                if a.startswith("--obi-gaps=") and way == "back":
                    ga, gb = (int(v) for v in a.split("=")[1].split("-"))
                    fl += obi_gaps(o, ga, gb)
                if a.startswith("--back-brown=") and way == "back":
                    ba, bb = (int(v) for v in a.split("=")[1].split("-"))
                    fl += back_brown(o, ba, bb)
            for a in argv:
                if a.startswith("--tidy-feet="):
                    t = tidy_feet(o, int(a.split("=")[1]))
                    print("  tidied", len(t), t[:10])
            for a in argv:
                if a.startswith("--pink-off-sole="):
                    print("  pink off the sole", len(pink_off_sole(o, int(a.split("=")[1]))))
            for a in argv:
                if a.startswith("--feet-majority="):
                    print("  feet majority", len(feet_majority(o, int(a.split("=")[1]))))
            for a in argv:
                if a.startswith("--blue-in-skin="):
                    print("  blue in skin", len(blue_in_skin(o, int(a.split("=")[1]))))
            if "--islands" in argv:
                print("  islands", len(islands(o)))
            for x, y, c in fl:
                o.putpixel((x, y), c)
            for a in argv:
                if a.startswith("--obi-blue="):
                    v = a.split("=")[1].split(",")
                    t, b = (int(u) for u in v[0].split("-"))
                    print("  obi blue", obi_blue(o, t, b, tuple(int(v[1][i:i + 2], 16) for i in (0, 2, 4)), int(v[2], 16)))
            for a in argv:
                if a.startswith("--eyes=") and way == "front":
                    t, b = (int(u) for u in a.split("=")[1].split("-"))
                    ec = eyes(o, t, b)
                    print("  eyes", ec)
                    if len(ec) == 2:
                        l, r = sorted(c[0] for c in ec)
                        print("  mouth", mouth(o, ec[0][1] + 4, ec[0][1] + 11, l + 3, r - 2))
            for a in argv:
                if a.startswith("--smile=") and way == "front":
                    t, b = (int(v) for v in a.split("=")[1].split("-"))
                    print("  smile", smile(o, t, b))
            for a in argv:
                if a.startswith("--hem-jags="):
                    ja, jb = (int(v) for v in a.split("=")[1].split("-"))
                    print("  hem jags", hem_jags(o, ja, jb))
            print("%s %s: down %d, %d flecks %s" % (way, path, d, len(fl), [(x, y) for x, y, _ in fl][:12]))
            if not dry:
                p = os.path.join(dst, way, path + ".png")
                os.makedirs(os.path.dirname(p), exist_ok=True)
                o.save(p)


if __name__ == "__main__":
    main(sys.argv[1:])
