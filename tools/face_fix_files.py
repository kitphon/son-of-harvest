"""Face fixes put into finished front pictures in place, for figures whose pictures were made before
these steps or by other steps (Fumi's eyes moved up by fumi_eyes_up.py, her towel and bathe sets; Sayo):

  --shine: a catch-light in each eye (villager3d_px.eye_shine; the user: a sparkle in Fumi's and Sayo's
           eyes too, as Shino's and Haru's)
  --mouth: the mouth's two dark corner dots made a small rosy two-pixel line (villager3d_px.mouth_line;
           the user: Fumi's mouth like the others')

  python -I tools/face_fix_files.py --shine --rows=A-B --cols=X0-X1 [--dark=HEX] [--dry] <png> ...
  python -I tools/face_fix_files.py --mouth --rows=A-B [--colour=RRGGBB] [--dry] <png> ...

Run each once on a picture: a second --shine would light two more pixels.
"""
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import villager3d_px as V  # noqa: E402


def main(argv):
    rows = cols = None
    dark = 0x20
    colour = (0xd0, 0x65, 0x62, 255)
    dry = "--dry" in argv
    mode = "mouth" if "--mouth" in argv else "shine" if "--shine" in argv else None
    files = []
    for a in argv:
        if a.startswith("--rows="):
            rows = tuple(int(v) for v in a.split("=")[1].split("-"))
        elif a.startswith("--cols="):
            cols = tuple(int(v) for v in a.split("=")[1].split("-"))
        elif a.startswith("--dark="):
            dark = int(a.split("=")[1], 16)
        elif a.startswith("--colour="):
            c = a.split("=")[1]
            colour = tuple(int(c[i:i + 2], 16) for i in (0, 2, 4)) + (255,)
        elif not a.startswith("--"):
            files.append(a)
    if not mode or not rows or not files:
        print(__doc__)
        return 1
    for f in files:
        im = Image.open(f).convert("RGBA")
        if mode == "shine":
            got = V.eye_shine(im, rows[0], rows[1], xs=cols, dark=dark)
        else:
            got = V.mouth_line(im, rows[0], rows[1], colour)
        print(f, got)
        if not dry and got:
            im.save(f)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
