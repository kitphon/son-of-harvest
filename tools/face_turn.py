"""How far a villager's down picture turns the face off the viewer, measured, not judged (docs/CHIBI3D.md:
the down picture should turn 27 degrees; the user's rule, 2026-12-10).

    python -I tools/face_turn.py <dir of chibi3d_preview.gd renders> [--rows=a-b]

Reads down_idle.png, front_idle.png and right_idle.png (chibi3d_preview.gd WAYS: down 18, front 45,
right 72 degrees), takes each eye's centre (the iris's dark pixels lying inside the skin, not the hair or
the outline), and fits sep = s cos(e + way) to the three spacings: the face's own turn off the viewer in
the down picture is then |e + 18|. Prints the fit and the turn.
"""
import math, sys
import numpy as np
from PIL import Image


def eyes(path, rows):
    a = np.asarray(Image.open(path).convert("RGBA")).astype(int)
    rgb, al = a[..., :3], a[..., 3]
    skin = (al > 0) & (rgb[..., 0] > 170) & (rgb[..., 0] > rgb[..., 2] + 25) & (rgb[..., 1] > 120)
    # the iris: dark and not bluish (the hair beside it is a bluish black and joins it otherwise)
    dark = (al > 0) & (rgb.max(-1) < 70) & (rgb[..., 2] <= rgb[..., 0] + 2)
    H, W = dark.shape
    seen = np.zeros_like(dark)
    found = []
    for y in range(rows[0], rows[1]):
        for x in range(W):
            if dark[y, x] and not seen[y, x]:
                st = [(y, x)]; seen[y, x] = True; pts = []
                while st:
                    cy, cx = st.pop(); pts.append((cy, cx))
                    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        ny, nx = cy + dy, cx + dx
                        if 0 <= ny < H and 0 <= nx < W and dark[ny, nx] and not seen[ny, nx] and rows[0] <= ny < rows[1]:
                            seen[ny, nx] = True; st.append((ny, nx))
                ys, xs = np.array(pts).T
                if not (3 <= len(pts) <= 40):
                    continue
                # an eye: skin below it and on at least one side, within 3 px
                y0, y1, x0, x1 = ys.min(), ys.max(), xs.min(), xs.max()
                below = skin[min(H - 1, y1 + 1):min(H, y1 + 4), x0:x1 + 1].any()
                side = skin[y0:y1 + 1, max(0, x0 - 3):x0].any() or skin[y0:y1 + 1, x1 + 1:x1 + 4].any()
                if below and side:
                    found.append((len(pts), xs.mean(), ys.mean()))
    found.sort(reverse=True)
    two = sorted(found[:2], key=lambda t: t[1])
    if len(two) < 2:
        return None
    return two[1][1] - two[0][1], two


def main(argv):
    d = argv[0]
    rows = (25, 60)
    for a in argv[1:]:
        if a.startswith("--rows="):
            rows = tuple(int(v) for v in a[7:].split("-"))
    ways = {"down": 18.0, "front": 45.0, "right": 72.0}
    seps = {}
    for w in ways:
        r = eyes(f"{d}/{w}_idle.png", rows)
        if r is None:
            print(w, "eyes not found"); return 1
        seps[w] = r[0]
        print(f"{w:6s} spacing {r[0]:.2f}  eyes at", [(round(t[1], 1), round(t[2], 1)) for t in r[1]])
    best = None
    for e10 in range(-900, 900):
        e = e10 / 10.0
        c = [math.cos(math.radians(e + ways[w])) for w in ways]
        v = [seps[w] for w in ways]
        s = sum(ci * vi for ci, vi in zip(c, v)) / max(1e-9, sum(ci * ci for ci in c))
        err = sum((s * ci - vi) ** 2 for ci, vi in zip(c, v))
        if best is None or err < best[0]:
            best = (err, e, s)
    err, e, s = best
    print(f"fit: e {e:.1f} deg, s {s:.2f}, residual {err:.3f}; the down picture turns the face {abs(e + 18):.1f} deg off the viewer (want 27)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
