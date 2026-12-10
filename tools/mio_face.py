"""Mio's face redrawn in her front pictures (the user, 2026-12-10: Mio lacked cuteness and read as a boy;
start with the eyes, the brows and the mouth): bigger, rounder eyes, mostly dark with a brown lower part,
a catch-light and a lash flick; a thin brown brow in place of the scan's thick black bar; a small smile.

The face is drawn once, in the idle picture's places, and moved onto each frame by where that frame's
near catch-light is (villager3d_px --eye-shine put it there: the frames' faces differ only by a shift).
What is taken out first goes back to the skin of its row (the nearest kept pixels left and right).

    python -I tools/mio_face.py <in dir> <out dir> [--shine2] [--mouth=u|dots|line] [--ref=<picture>]

<in dir> and <out dir> hold front/idle/0.png and front/walk/0-7.png; the back pictures are copied.
"""
import os
import shutil
import sys

from PIL import Image

SHINE = (248, 246, 244, 255)
BLACK = (0, 0, 0, 255)
BROWN = (0x4a, 0x2a, 0x1e, 255)
WHITE = (0xe0, 0xe2, 0xe3, 255)
BROW = (0x5a, 0x3a, 0x30, 255)
ROSY = (0xd0, 0x65, 0x62, 255)
ANCHOR = (34, 44)   # the idle picture's near catch-light (its upper pixel)

# taken out first (idle places): the old eyes, their whites and lashes, the brow, the mouth
CLEAR = ([(x, y) for x in range(31, 37) for y in range(42, 49)]
         + [(x, y) for x in range(45, 54) for y in range(43, 52)]
         + [(x, y) for x in range(45, 50) for y in (41, 42)]
         + [(40, 53), (41, 53)])


def eye(rows, lower):
    """A dark oval from {row: (x0, x1)}; its last `lower` rows brown."""
    out = []
    ys = sorted(rows)
    for i, y in enumerate(ys):
        x0, x1 = rows[y]
        for x in range(x0, x1 + 1):
            out.append((x, y, BROWN if i >= len(ys) - lower else BLACK))
    return out


def face(shine2, mouth):
    px = []
    # the near eye (her right, at the face's edge): 4 wide, 7 tall, a lash at its outer top corner
    px += eye({42: (33, 34), 43: (32, 35), 44: (32, 35), 45: (32, 35), 46: (32, 35), 47: (32, 35),
               48: (33, 34)}, 2)
    px += [(31, 42, BLACK)] + [(31, y, WHITE) for y in (44, 45, 46)]
    px += [(33, 43, SHINE), (33, 44, SHINE)]
    # the far eye: 5 wide, 7 tall, a white sliver on its outer side, a lash out past it
    px += eye({44: (47, 49), 45: (46, 50), 46: (46, 50), 47: (46, 50), 48: (46, 50), 49: (46, 50),
               50: (47, 49)}, 2)
    px += [(50, 44, BLACK), (51, 44, BLACK)] + [(51, y, WHITE) for y in (46, 47, 48)]
    px += [(47, 45, SHINE), (47, 46, SHINE)]
    if shine2:
        px += [(35, 47, SHINE), (49, 49, SHINE)]
    # a thin brown brow over the far eye
    px += [(x, 41, BROW) for x in range(46, 50)]
    # the mouth
    if mouth == "u":
        px += [(39, 53, ROSY), (40, 54, ROSY), (41, 54, ROSY), (42, 53, ROSY)]
    elif mouth == "dots":
        px += [(39, 53, ROSY), (42, 53, ROSY)]
    else:
        px += [(40, 53, ROSY), (41, 53, ROSY)]
    return px


def anchor(img):
    """The frame's near catch-light: the first SHINE pixel left of x 42 in rows 40-50."""
    p = img.load()
    for y in range(40, 51):
        for x in range(28, 42):
            if p[x, y] == SHINE:
                return x, y
    raise SystemExit("no catch-light found")


def eyes(img):
    """The eyes' dark pixels (and the whites' light ones) in the face's rows, as a set."""
    p = img.load()
    return {(x, y) for y in range(34, 60) for x in range(22, 66)
            if p[x, y][3] and (max(p[x, y][:3]) < 0x50 or min(p[x, y][:3]) > 0xd0) and p[x, y][:3] != SHINE}


def matched(img, ref):
    """The shift (dx, dy) that best lays the reference's eyes (the idle picture the face was drawn on,
    before the face) on this frame's: the most dark and white pixels in common, the eyes only (the box
    round them in the reference, rows 40-52, columns 28-56)."""
    a = {q for q in eyes(ref) if 28 <= q[0] <= 56 and 40 <= q[1] <= 52}
    b = eyes(img)
    best = max(((len({(x + dx, y + dy) for x, y in a} & b), -abs(dx) - abs(dy), dx, dy)
                for dx in range(-6, 7) for dy in range(-6, 7)))
    return best[2], best[3]


def redraw(img, shine2, mouth, ref=None):
    if ref is not None:
        dx, dy = matched(img, ref)
    else:
        ax, ay = anchor(img)
        dx, dy = ax - ANCHOR[0], ay - ANCHOR[1]
    p = img.load()
    gone = {(x + dx, y + dy) for x, y in CLEAR}
    for x, y in sorted(gone):
        left = next((p[xx, y] for xx in range(x - 1, x - 12, -1) if (xx, y) not in gone), None)
        right = next((p[xx, y] for xx in range(x + 1, x + 12) if (xx, y) not in gone), None)
        ks = [c for c in (left, right) if c and c[3] > 0 and c[0] > 0xc8 and c[0] > c[2] + 0x18]
        if ks:
            p[x, y] = tuple(sum(c[i] for c in ks) // len(ks) for i in range(3)) + (255,)
    drawn = set()
    for x, y, c in face(shine2, mouth):
        p[x + dx, y + dy] = c
        drawn.add((x + dx, y + dy))
    # a lone dark pixel left on the skin (an old eye's edge where the scan's eyes sat a little apart
    # from the drawn ones: Mio at another YAW): the skin round it
    def sk(q):
        return q[3] and q[0] > 0xb0 and q[0] > q[2] + 0x18
    for y in range(36 + dy, 56 + dy):
        for x in range(28 + dx, 62 + dx):
            q = p[x, y]
            if (x, y) in drawn or not q[3] or max(q[:3]) >= 0x60:
                continue
            ns = [p[x + a, y + b] for a, b in ((1, 0), (-1, 0), (0, 1), (0, -1))]
            ks = [n for n in ns if sk(n)]
            if len(ks) >= 3:
                p[x, y] = tuple(sum(n[i] for n in ks) // len(ks) for i in range(3)) + (255,)
    return dx, dy


def main(argv):
    src, dst = argv[0], argv[1]
    shine2 = "--shine2" in argv
    mouth = next((a.split("=")[1] for a in argv if a.startswith("--mouth=")), "u")
    # --ref=<picture>: placed by the eyes themselves against that picture (the idle front the face was
    # drawn on, before it), not by the catch-light (another body under the same head: the light landed a
    # pixel off the eyes and the old eyes' edges showed)
    rp = next((a.split("=", 1)[1] for a in argv if a.startswith("--ref=")), None)
    ref = Image.open(rp).convert("RGBA") if rp else None
    poses = ["idle/0"] + ["walk/%d" % i for i in range(8)]
    if "--act" in argv:   # the fishing, work and pole frames (chibi3d_preview.gd --pose=act)
        poses = [path for _, path in [("fish0", "fish/0"), ("fish1", "fish/1"), ("work0", "work/0"), ("work1", "work/1"), ("pole0", "pole/0"), ("pole1", "pole/1")]]
    for pose in poses:
        im = Image.open(os.path.join(src, "front", pose + ".png")).convert("RGBA")
        print(pose, redraw(im, shine2, mouth, ref))
        os.makedirs(os.path.dirname(os.path.join(dst, "front", pose + ".png")), exist_ok=True)
        im.save(os.path.join(dst, "front", pose + ".png"))
    if os.path.abspath(src) != os.path.abspath(dst):
        shutil.copytree(os.path.join(src, "back"), os.path.join(dst, "back"), dirs_exist_ok=True)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
