"""Stray edge pixels taken off Mio's front pictures, at the user's circles (2026-12-10). Nothing is redrawn:

  jacket   a one-pixel bump on the top's right edge (rows 86-99), one to four rows long: pulled in, the
           picture's own ink closing the edge;
  cuff     a trouser pixel hanging below the right leg's cuff into the skin (skin left, right and below):
           it takes the skin either side;
  hem      (front and back) the cuffs' edges over the skin made clean: skin poking up into the cloth
           takes the cloth's colour, a notch one or two columns wide filled to its neighbours' level,
           each cuff's edge kept within a row of its lowest point;
  nubs     (front and back) a lone pixel hanging under a sole's outline, taken off;
  band     (front and back, before hem) every cuff's rolled band four rows deep in every column and frame.
           (the user's rule, 2026-12-10: no skin through the clothes).

Her sandals are not patched here: they are modelled in 3D (chibi3d_preview --feet-model), as Haru's and
Shino's, after the scan's feet, patched pixel by pixel, still read as a mess beside theirs (the user).

    python -I tools/mio_edges.py <in dir> <out dir> [--only=jacket,cuff,band,hem,nubs,obi,polearm] [--act]
"""
import os
import sys

from PIL import Image

INK = (0x30, 0x1a, 0x20, 255)
CLEAR = (0, 0, 0, 0)


def op(p, x, y):
    return 0 <= x < 96 and 0 <= y < 128 and p[x, y][3] > 0


def skin(q):
    return q[3] > 0 and q[0] > 0xb0 and q[0] > q[2] + 0x30


def denim(q):
    return q[3] > 0 and q[2] > 0x40 and q[2] > q[0] + 0x10


def right_edge(p, y):
    """The last opaque column of row y, or None."""
    return next((x for x in range(95, -1, -1) if op(p, x, y)), None)


def jacket(p):
    e = {y: right_edge(p, y) for y in range(86, 100) if right_edge(p, y) is not None}
    ys, i, done = sorted(e), 1, []
    while i < len(ys) - 1:
        y, a = ys[i], e[ys[i - 1]]
        if e[y] == a + 1:
            j = i
            while j < len(ys) and e[ys[j]] == e[y]:
                j += 1
            if j < len(ys) and j - i <= 4 and e[ys[j]] == a:
                for k in range(i, j):
                    yy = ys[k]
                    p[e[yy], yy] = CLEAR
                    p[e[yy] - 1, yy] = INK
                    done.append((e[yy], yy))
                i = j
                continue
        i += 1
    return done


def cuff(p):
    done = []
    for y in range(100, 122):
        for x in range(48, 95):
            if (denim(p[x, y]) and denim(p[x, y - 1]) and skin(p[x - 1, y]) and skin(p[x + 1, y])
                    and skin(p[x, y + 1])):
                l, r = p[x - 1, y], p[x + 1, y]
                p[x, y] = tuple((l[i] + r[i]) // 2 for i in range(3)) + (255,)
                done.append((x, y))
    return done


def ink(q):
    return q[3] > 0 and max(q[:3]) < 0x50


def poked(p, x, y):
    """Skin at (x, y) running straight down (skin only, no ink) into trouser colour within six rows: the
    leg pushed up into the cloth (the user's picture of her cuffs). Returns the cloth pixel's row, or None."""
    for yy in range(y + 1, min(128, y + 7)):
        q = p[x, yy]
        if denim(q):
            return yy
        if not skin(q):
            return None
    return None


def edges(p):
    """For each column the cuff's edge over the skin: the last cloth row with skin straight under it."""
    e = {}
    for x in range(96):
        for y in range(124, 94, -1):
            if denim(p[x, y]) and skin(p[x, y + 1]):
                e[x] = y
                break
    return e


def hem(p):
    """The cuffs' edges over the skin made clean (the user's rule, 2026-12-10: no skin through the
    clothes): skin poking up into the cloth takes the cloth's colour under it, then a notch one or two
    columns wide in the edge (skin up into it, or cloth hanging below it, against both neighbours) is
    filled to the neighbours' level."""
    done = []
    for _ in range(4):
        n = len(done)
        for y in range(124, 94, -1):
            for x in range(1, 95):
                if skin(p[x, y]):
                    yy = poked(p, x, y)
                    if yy is not None:
                        for r in range(y, yy):
                            p[x, r] = p[x, yy]
                        done.append((x, y))
        for y in range(95, 126):         # a lone skin pixel between cloth either side: the cloth's
            for x in range(1, 95):
                if skin(p[x, y]) and denim(p[x - 1, y]) and denim(p[x + 1, y]):
                    p[x, y] = p[x - 1, y]
                    done.append((x, y))
        e = edges(p)
        for x in sorted(e):
            for w in (1, 2):
                l, r = x - 1, x + w
                if l not in e or r not in e or any(c not in e or e[c] != e[x] for c in range(x, x + w)):
                    continue
                lo, hi = min(e[l], e[r]), max(e[l], e[r])
                if e[x] < lo:      # skin notched up into the cloth: the cloth down to the neighbours
                    for c in range(x, x + w):
                        for rr in range(e[c] + 1, lo + 1):
                            p[c, rr] = p[c, e[c]]
                        done.append((c, e[c]))
                elif e[x] > hi:    # cloth hanging into the skin: the skin up to the neighbours
                    for c in range(x, x + w):
                        for rr in range(hi + 1, e[c] + 1):
                            p[c, rr] = p[c, e[c] + 1]
                        done.append((c, e[c]))
        # each cuff's edge no more than a row above its lowest point: the shin showing up the trouser's
        # side above the hem read as skin through the cloth (front walk 4); a cuff is a run of columns,
        # split where the edge steps more than two rows (the other leg's cuff, lower or higher)
        e = edges(p)
        xs, run = sorted(e), []
        for i, x in enumerate(xs + [None]):
            if run and (x is None or x != run[-1] + 1 or abs(e[x] - e[run[-1]]) > 2):
                low = max(e[c] for c in run)
                for c in run:
                    for rr in range(e[c] + 1, low):
                        if skin(p[c, rr]):
                            p[c, rr] = p[c, e[c]]
                            done.append((c, rr))
                run = []
            if x is not None:
                run.append(x)
        if len(done) == n:
            break
    return done


def light(q):
    """The rolled cuff's light band (the trousers' lit blue)."""
    return denim(q) and q[2] > 0x78


BAND = 4


def band(p):
    """Every cuff's rolled band BAND rows deep, in every column and every frame (the user: in the walk the
    cuffs' bottom looked a row short; the band ran three rows in some columns and frames and four in
    others). The band's top is its first light row above the skin (a column with none takes its
    neighbours'); short columns get the cloth's bottom colour down into the skin, long ones the skin up."""
    done, tops = [], {}
    for x in range(1, 95):
        for y in range(96, 126):
            if skin(p[x, y]) and denim(p[x, y - 1]):
                ls = [yy for yy in range(y - 8, y) if light(p[x, yy])]
                tops[x] = (y, min(ls) if ls else None)
                break
    for x, (y, top) in sorted(tops.items()):
        if top is None:
            near = [tops[c][1] for c in (x - 1, x + 1) if c in tops and tops[c][1] is not None]
            if not near:
                continue
            top = min(near)
        want = top + BAND
        bottom = p[x, y - 1]
        if want > y:
            for yy in range(y, want):
                if skin(p[x, yy]):
                    p[x, yy] = bottom
                    done.append((x, yy))
        elif want < y:
            under = p[x, y]
            for yy in range(want, y):
                p[x, yy] = under
                done.append((x, yy))
    return done


def nubs(p):
    """A pixel or two hanging under a sole's outline (clear either side and under, opaque over): off."""
    done = []
    for y in range(127, 110, -1):
        for x in range(1, 95):
            if (p[x, y][3] and not p[x - 1, y][3] and not p[x + 1, y][3]
                    and (y == 127 or not p[x, y + 1][3]) and p[x, y - 1][3]):
                p[x, y] = CLEAR
                done.append((x, y))
    return done


def obi(p):
    """(front and back) the obi's dark brown fold pixels (a sandal's brown, r 90-110, g 50-65) with three or
    more of the obi's golds round them take the golds' mean: on the tl4 model (2026-12-11) they read as
    brown specks in the obi, stray colours (the user's rule)."""
    def gold(q):
        return q[3] and q[0] > 140 and q[0] > q[2] + 100 and q[1] > 90
    done = []
    for _ in range(2):
        for y in range(60, 96):
            for x in range(1, 95):
                q = p[x, y]
                if not q[3] or gold(q) or not (q[0] > q[2] + 40 and q[0] < 140):
                    continue
                g = [p[x + a, y + b] for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1))
                     if gold(p[x + a, y + b])]
                if len(g) >= 3:
                    p[x, y] = tuple(sum(c[i] for c in g) // len(g) for i in range(3)) + (255,)
                    done.append((x, y))
                    continue
                # a brown speck in the jacket (five or more of the jacket's navy round it): the navy's mean
                if y < 64:   # the face above: its eyes' dark is not the jacket
                    continue
                nv = [p[x + a, y + b] for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1))
                      if p[x + a, y + b][3] and p[x + a, y + b][2] > p[x + a, y + b][0] + 15]
                if len(nv) >= 5:
                    p[x, y] = tuple(sum(c[i] for c in nv) // len(nv) for i in range(3)) + (255,)
                    done.append((x, y))
    return done


def navy(q):
    return q[3] and q[2] > q[0] + 15 and not (q[0] > 150 and q[0] > q[2])


def polearm(p):
    """(the pole frames, front, Mio's tl4 model, 2026-12-11) her right arm held out to the pole:
    a scrap of the sleeve's hanging hem below the fist, cut off from the sleeve by the forearm, taken off
    with its outline (a speck off the figure), and the sleeve's grey inside at its opening (a warm grey
    or mauve, its colour's spread under a quarter of its brightest) made the sleeve's dark inside navy."""
    done = []
    seen = set()
    comps = []
    for y in range(128):
        for x in range(96):
            if (x, y) in seen or not navy(p[x, y]):
                continue
            st, comp = [(x, y)], []
            seen.add((x, y))
            while st:
                cx, cy = st.pop()
                comp.append((cx, cy))
                for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = cx + a, cy + b
                    if 0 <= nx < 96 and 0 <= ny < 128 and (nx, ny) not in seen and navy(p[nx, ny]):
                        seen.add((nx, ny))
                        st.append((nx, ny))
            comps.append(comp)
    comps.sort(key=len, reverse=True)
    for comp in comps[1:]:
        if len(comp) < 40 and min(x for x, _ in comp) < 30:
            for x, y in comp:
                p[x, y] = CLEAR
                done.append((x, y))
    # the outline left round nothing: ink with no opaque non-ink pixel beside it
    for _ in range(2):
        for y in range(1, 127):
            for x in range(1, 95):
                if p[x, y][3] and p[x, y][:3] == INK[:3] and not any(
                        p[x + a, y + b][3] and p[x + a, y + b][:3] != INK[:3] for a, b in ROUND8):
                    p[x, y] = CLEAR
    for y in range(63, 90):   # below the face (its eyes' whites are a grey too)
        for x in range(0, 44):
            q = p[x, y]
            mx, mn = max(q[:3]), min(q[:3])
            if q[3] and q[:3] != INK[:3] and mx > 140 and (mx - mn) < 0.25 * mx and q[0] >= q[2]:
                p[x, y] = (0x2d, 0x34, 0x5a, 255)
                done.append((x, y))
    return done


ROUND8 = ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1))


def main(argv):
    src, dst = argv[0], argv[1]
    # --only=hem,nubs: just those steps (model 14's body, 2026-12-10: its legs came out clean but for a
    # notch or a hanging pixel in four frames; the jacket, cuff and band steps were for model 1's)
    only = next((a[7:].split(",") for a in argv if a.startswith("--only=")), None)
    on = lambda k: only is None or k in only
    poses = ["idle/0"] + ["walk/%d" % i for i in range(8)]
    if "--act" in argv:   # the fishing, work and pole frames
        poses = ["%s/%d" % (k, i) for k in ("fish", "work", "pole") for i in (0, 1)]
    for pose in poses:
        im = Image.open(os.path.join(src, "front", pose + ".png")).convert("RGBA")
        p = im.load()
        print(pose, "jacket", jacket(p) if on("jacket") else "-", "cuff", cuff(p) if on("cuff") else "-",
              "band", len(band(p)) if on("band") else "-", "hem", len(hem(p)) if on("hem") else "-",
              "nubs", nubs(p) if on("nubs") else "-", "obi", len(obi(p)) if on("obi") else "-",
              "polearm", len(polearm(p)) if on("polearm") and pose.startswith("pole") else "-")
        out = os.path.join(dst, "front", pose + ".png")
        os.makedirs(os.path.dirname(out), exist_ok=True)
        im.save(out)
        im = Image.open(os.path.join(src, "back", pose + ".png")).convert("RGBA")
        q = im.load()
        print(pose, "back band", len(band(q)) if on("band") else "-", "hem", len(hem(q)) if on("hem") else "-",
              "nubs", nubs(q) if on("nubs") else "-", "obi", len(obi(q)) if on("obi") else "-")
        out = os.path.join(dst, "back", pose + ".png")
        os.makedirs(os.path.dirname(out), exist_ok=True)
        im.save(out)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
