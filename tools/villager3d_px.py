"""A 3D villager's renders (tools/chibi3d_preview.gd) made into its sprites: each way moved down to the
villagers' foot line, and the scan's lone paint flecks on the skin cleared (docs/CHIBI3D.md).

  python -I tools/villager3d_px.py <renders dir> <out dir> [--front-down=N] [--back-down=N] [--face-rows=A-B] [--keep] [--specks] [--tidy-feet=ROW] [--pink-off-sole=ROW] [--smile=A-B] [--eyes=A-B] [--obi-blue=A-B,RRGGBB,PEAK] [--frames=N] [--dry]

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
    for way, render in (("front", "down"), ("back", "left")):
        for pose, path in poses:
            im = Image.open(os.path.join(src, "%s_%s.png" % (render, pose))).convert("RGBA")
            d = down[way]
            o = Image.new("RGBA", im.size, (0, 0, 0, 0))
            o.paste(im.crop((0, 0, im.width, im.height - d)), (0, d))
            fl = [] if keep else flecks(o, rows)
            if "--specks" in argv:
                fl += specks(o, rows[1])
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
            print("%s %s: down %d, %d flecks %s" % (way, path, d, len(fl), [(x, y) for x, y, _ in fl][:12]))
            if not dry:
                p = os.path.join(dst, way, path + ".png")
                os.makedirs(os.path.dirname(p), exist_ok=True)
                o.save(p)


if __name__ == "__main__":
    main(sys.argv[1:])
