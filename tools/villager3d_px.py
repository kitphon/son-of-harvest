"""A 3D villager's renders (tools/chibi3d_preview.gd) made into its sprites: each way moved down to the
villagers' foot line, and the scan's lone paint flecks on the skin cleared (docs/CHIBI3D.md).

  python -I tools/villager3d_px.py <renders dir> <out dir> [--front-down=N] [--back-down=N] [--face-rows=A-B] [--keep] [--specks] [--tidy-feet=ROW] [--pink-off-sole=ROW] [--frames=N] [--dry]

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
            print("%s %s: down %d, %d flecks %s" % (way, path, d, len(fl), [(x, y) for x, y, _ in fl][:12]))
            if not dry:
                p = os.path.join(dst, way, path + ".png")
                os.makedirs(os.path.dirname(p), exist_ok=True)
                o.save(p)


if __name__ == "__main__":
    main(sys.argv[1:])
