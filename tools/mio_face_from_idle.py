"""Mio's head (the face in front, the hair from behind) in posed frames taken from her standing frame (the same head model, lined up on the head
before this): the head's pixels above the collar, column by column, copied from front/idle/0.png, so the eyes,
brows, mouth and cheeks are the standing picture's own (the face drawn again on the pole frames had a stray
highlight over one eye and a harsher brow, 2026-12-12). A column's copy stops at the standing frame's collar; nothing within 3 px of a held pole is touched.
From behind, only rows above --rows (default all) are copied (the arm reaching to the pole lies below; the
jacket tone had lifted bluish hair strands into light specks). Run after pole_redraw.py and mio_jacket_tone.py.
Usage: mio_face_from_idle.py <sprite dir> [--side=back] [--rows=N] [--collar-from=N] <pose/frame> ..."""
import sys
import numpy as np
from PIL import Image
R = sys.argv[1]
opts = {k[2:]: v for k, _, v in (a.partition('=') for a in sys.argv[2:] if a.startswith('--'))}
SIDE = opts.get('side', 'front')
ROWS = int(opts.get('rows', 72 if SIDE == 'front' else 999))   # the side locks end by row 72 in front
FROM = int(opts.get('collar-from', 35 if SIDE == 'front' else 52))   # from behind the light-blue hair tie (rows 46-50) is no collar
idle = np.asarray(Image.open(f'{R}/{SIDE}/idle/0.png').convert('RGBA')).astype(int)


def jacket_top(a, x):
    """The collar's top in column x: the first of 3 jacket rows running down (a lone bluish hair strand is not
    it; jacket_tone.py lifts some strands into the jacket's range)."""
    col = a[:, x]
    navy = (col[:, 3] > 0) & (col[:, 2] > col[:, 0] + 20) & (col[:, 2] > 85)
    for y in range(FROM, a.shape[0] - 2):
        if navy[y] and navy[y + 1] and navy[y + 2]:
            return y
    return a.shape[0]


for pf in [a for a in sys.argv[2:] if not a.startswith('--')]:
    p = f'{R}/{SIDE}/{pf}.png'
    a = np.asarray(Image.open(p).convert('RGBA')).astype(int).copy()
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    # the pole as pole_redraw.py draws it: its two wood colours exactly (skin and eye shades fall in a looser range)
    wood = (a[..., 3] > 0) & (((r == 0xb0) & (g == 0x89) & (b == 0x4e)) | ((r == 0x9f) & (g == 0x73) & (b == 0x48)))
    # the pole's own line (its biggest wood piece, fitted), not every wood-coloured pixel (eye and skin shades)
    from scipy import ndimage
    lab, k = ndimage.label(wood, structure=np.ones((3, 3)))
    big = np.argmax(ndimage.sum(wood, lab, range(1, k + 1))) + 1
    wy, wx = np.nonzero(lab == big)
    kk, c0 = np.polyfit(wy, wx, 1)
    yy, xx = np.mgrid[:a.shape[0], :a.shape[1]]
    near = np.abs(xx - (kk * yy + c0)) <= 4
    n = 0
    for x in range(22, 78):
        stop = min(jacket_top(idle, x), ROWS)
        for y in range(stop):
            if near[y, x] or (idle[y, x] == a[y, x]).all():
                continue
            # below the face, the standing frame's empty ground never goes over the pose's own pixels (in a
            # column with no collar the copy ran on down and wiped the arm reaching out to the pole)
            if y >= 50 and (idle[y, x, 3] == 0) != (a[y, x, 3] == 0):   # nor the standing arm onto empty ground
                continue
            a[y, x] = idle[y, x]; n += 1
    Image.fromarray(a.astype(np.uint8)).save(p)
    print(p, 'face pixels from idle', n)
