"""Fumi's eyes looking up a little (the user, 2026-12-07): in the 3D model's renders her irises sit at
the bottom of each eye with the white above, and from the game's camera above she seemed to look at the
ground. In each front picture (art/sprites/villager/fumi/front/...) each iris is moved up UP pixels
inside its eye: an eye pixel takes the iris from the pixel UP rows below it, and an iris pixel with no
iris below it turns to the eye's white. Only the eye's white and iris pixels change: the lid lines, the
skin and the outline stay. The eyes' boxes are read off the idle picture (tools/chibi3d_preview.gd
--ortho=2.55 --aim=1.26, moved down 1 px); the walk frames' face is found by matching it to the idle's.

  python -I tools/fumi_eyes_up.py [--up=1] <front picture> ...   (edits the pictures in place)
  python -I tools/fumi_eyes_up.py --ref=<front idle as rendered> <bathe picture>   (the bathe pose: the
    face found 35 rows lower; --ref names the idle picture the boxes are read off, not itself edited)
  python -I tools/fumi_eyes_up.py --find <picture>   (a picture at another size: each eye found as a
    run of white and iris pixels together)
"""
import sys
from PIL import Image

# (x0, y0, x1, y1) inclusive, in the idle picture: the white and iris of each eye, lids outside
EYES = [(30, 57, 36, 63), (47, 61, 53, 66)]
FACE = (26, 50, 60, 70)        # the area matched to find a walk frame's face against the idle's


def lum(p):
    return (p[0] + p[1] + p[2]) / 3


def sat(p):
    return max(p[:3]) - min(p[:3])


def is_iris(p):
    return p[3] > 0 and lum(p) < 25


def is_white(p):
    return p[3] > 0 and lum(p) > 100 and sat(p) < 25


def face_offset(img, ref):
    """Where the face stands against the idle picture's: (columns, rows, pixels differing). The walk's
    bob moves it up, the softer walk's sway (tools/chibi3d_preview.gd --gait) a pixel across, the bathe
    pose sinks it 35 rows."""
    best = None
    for dy in range(-2, 41):
        for dx in (-2, -1, 0, 1, 2):
            diff = 0
            for y in range(FACE[1], FACE[3]):
                for x in range(FACE[0], FACE[2]):
                    if img.getpixel((x + dx, y + dy)) != ref.getpixel((x, y)):
                        diff += 1
            if best is None or diff < best[0]:
                best = (diff, dx, dy)
    return best[1], best[2], best[0]


def find_eyes(img):
    """The eyes' boxes in a picture of another size (the bathe pose, drawn smaller): each a run of
    touching white and iris pixels holding both (the towel is white but has no iris beside it)."""
    w, h = img.size
    seen = set()
    boxes = []
    for y in range(h):
        for x in range(w):
            p = img.getpixel((x, y))
            if (x, y) in seen or not (is_white(p) or is_iris(p)):
                continue
            todo, part = [(x, y)], []
            seen.add((x, y))
            while todo:
                q = todo.pop()
                part.append(q)
                for d in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    n = (q[0] + d[0], q[1] + d[1])
                    if 0 <= n[0] < w and 0 <= n[1] < h and n not in seen:
                        c = img.getpixel(n)
                        if is_white(c) or is_iris(c):
                            seen.add(n)
                            todo.append(n)
            whites = sum(1 for q in part if is_white(img.getpixel(q)))
            irises = len(part) - whites
            xs = [q[0] for q in part]; ys = [q[1] for q in part]
            small = max(xs) - min(xs) < 12 and max(ys) - min(ys) < 12   # not the towel against the hair
            if whites >= 3 and irises >= 6 and small:
                boxes.append((min(xs), min(ys), max(xs), max(ys)))
    return sorted(boxes)


def eyes_up(img, dy, up, boxes=EYES, dx=0):
    src = img.copy()
    changed = 0
    for x0, y0, x1, y1 in boxes:
        y0 += dy; y1 += dy; x0 += dx; x1 += dx
        box = [(x, y) for y in range(y0, y1 + 1) for x in range(x0, x1 + 1)]
        eye = {q for q in box if is_iris(src.getpixel(q)) or is_white(src.getpixel(q))}
        whites = sorted((src.getpixel(q) for q in eye if is_white(src.getpixel(q))), key=lum)
        white = whites[len(whites) * 3 // 4]       # a well-lit white of this eye
        for (x, y) in eye:
            below = (x, y + up)
            if below in eye and is_iris(src.getpixel(below)):
                new = src.getpixel(below)
            elif is_iris(src.getpixel((x, y))):
                new = white
            else:
                continue
            if new != src.getpixel((x, y)):
                img.putpixel((x, y), new)
                changed += 1
    return changed


def main():
    up = 1
    paths = []
    ref_path = None
    find = False
    for a in sys.argv[1:]:
        if a.startswith("--up="):
            up = int(a[5:])
        elif a == "--find":
            find = True
        elif a.startswith("--ref="):
            ref_path = a[6:]
        else:
            paths.append(a)
    if find:
        for p in paths:
            img = Image.open(p).convert("RGBA")
            boxes = find_eyes(img)
            n = eyes_up(img, 0, up, boxes)
            img.save(p)
            print("%s: eyes found at %s, %d eye pixels changed" % (p, boxes, n))
        return
    ref = Image.open(ref_path or next(p for p in paths if "idle" in p)).convert("RGBA")
    for p in paths:
        img = Image.open(p).convert("RGBA")
        dx, dy, miss = face_offset(img, ref)
        n = eyes_up(img, dy, up, dx=dx)
        img.save(p)
        print("%s: face %+d columns %+d rows (%d px differ from the idle's), %d eye pixels changed" % (p, dx, dy, miss, n))


if __name__ == "__main__":
    main()
