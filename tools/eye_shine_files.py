"""Catch-lights put into finished front pictures in place (the user: a sparkle in Fumi's and Sayo's eyes
too, as Shino's and Haru's), with villager3d_px.eye_shine. For figures whose pictures were made before
that step or by other steps (Fumi's eyes moved up by fumi_eyes_up.py, her towel and bathe sets).

  python -I tools/eye_shine_files.py --rows=A-B --cols=X0-X1 [--dark=HEX] [--dry] <png> ...

Each picture gets two pixels in each eye. Run it once on a picture: a second run would light two more.
"""
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import villager3d_px as V  # noqa: E402


def main(argv):
    rows = cols = None
    dark = 0x20
    dry = False
    files = []
    for a in argv:
        if a.startswith("--rows="):
            rows = tuple(int(v) for v in a.split("=")[1].split("-"))
        elif a.startswith("--cols="):
            cols = tuple(int(v) for v in a.split("=")[1].split("-"))
        elif a.startswith("--dark="):
            dark = int(a.split("=")[1], 16)
        elif a == "--dry":
            dry = True
        else:
            files.append(a)
    if not rows or not files:
        print(__doc__)
        return 1
    for f in files:
        im = Image.open(f).convert("RGBA")
        got = V.eye_shine(im, rows[0], rows[1], xs=cols, dark=dark)
        print(f, got)
        if not dry and got:
            im.save(f)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
