"""A held pole (or rod) against the figure, measured on each pole picture itself (2026-12-12, after Mio's ferry
pole ran through her head and then behind it). Over the rows of the head (from the figure's top down 42% of its
height) along the pole's line, fitted through its wood: the wood must show in every row (not hidden behind the
head), and between the pole's outline and the head there must be a gap of background (at least 1 pixel) on the
side toward the head. Prints per picture the rows hidden, the rows touching and the smallest gap; OK only when
none is hidden or touching (above the grip: the hand and sleeve on the pole are left out). Usage: pole_clear.py <dir with front/back/pole/{0,1}.png>"""
import sys
import numpy as np
from PIL import Image
R = sys.argv[1]
bad = 0
for side in ('front', 'back'):
    for fr in (0, 1):
        p = np.asarray(Image.open(f'{R}/{side}/pole/{fr}.png').convert('RGBA')).astype(int)
        r, g, b, al = p[..., 0], p[..., 1], p[..., 2], p[..., 3] > 0
        wood = al & (r > 130) & (r < 200) & (g > 95) & (g < 160) & (b > 40) & (b < 110)
        wy, wx = np.nonzero(wood)
        k, c0 = np.polyfit(wy, wx, 1)
        fy = np.nonzero((al & ~wood).any(1))[0]
        # the figure's top: the first row with 6+ opaque pixels that are not the pole's
        cnt = (al & ~wood).sum(1)
        top = int(np.nonzero(cnt >= 6)[0][0]); bot = int(fy.max()); H = bot - top
        mid = np.nonzero(al[top + H // 4])[0].mean()       # the head's middle column
        hidden = touch = 0; gap = 99
        # the grip: the first row with the hand's skin on the pole's far side from the head (the fist wraps
        # it); the rows from 3 above it down are the hand and sleeve on the pole, not the head (from behind,
        # Mio's grip sits at her ear's height: the sleeve meeting the pole read as touching the head)
        skin = al & (r > 200) & (g > 120) & (b > 100) & (r - b > 40)
        end = top + int(0.42 * H)
        for y in range(top, end):
            x = int(round(k * y + c0)); away = -1 if mid > x else 1
            xs = [x + away * d for d in range(1, 5) if 0 <= x + away * d < p.shape[1]]
            if any(skin[y, xx] for xx in xs):
                end = min(end, y - 3); break
        for y in range(top, end):
            if y < wy.min() or y > wy.max():
                continue
            x = int(round(k * y + c0))
            if not wood[y, max(0, x - 1):x + 2].any():
                hidden += 1
                continue
            step = 1 if mid > x else -1
            xx = x
            while 0 <= xx < p.shape[1] and (wood[y, xx] or (al[y, xx] and p[y, xx, :3].max() < 70 and
                                                             (wood[y, xx - step] if 0 <= xx - step < p.shape[1] else False))):
                xx += step                                   # past the wood and its outline
            g0 = 0
            while 0 <= xx < p.shape[1] and not al[y, xx]:
                g0 += 1; xx += step
            if 0 <= xx < p.shape[1] and abs(xx - mid) < abs(x - mid) + 40:
                gap = min(gap, g0)
                if g0 == 0: touch += 1
        print(f'{side} pole/{fr}: head rows hidden {hidden}, touching {touch}, smallest gap {gap} px')
        bad += hidden > 0 or touch > 0
print('FAIL' if bad else 'OK', bad)
