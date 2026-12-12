"""Where a held pole (or rod) is drawn over the figure: compares each pole frame with the standing frame and
counts the pole's pixels lying on the figure's own pixels, by part: head (above the shoulders), body, legs;
only the gripping hand may be crossed. Usage: pole_clear.py <dir with front/back/{idle,pole}>"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage
R = sys.argv[1]
bad = 0
for side in ('front', 'back'):
    idle = np.asarray(Image.open(f'{R}/{side}/idle/0.png').convert('RGBA')).astype(int)
    fig = idle[..., 3] > 0
    ys = np.nonzero(fig.any(1))[0]; top, bot = ys.min(), ys.max(); H = bot - top
    for fr in (0, 1):
        p = np.asarray(Image.open(f'{R}/{side}/pole/{fr}.png').convert('RGBA')).astype(int)
        r, g, b = p[..., 0], p[..., 1], p[..., 2]
        pole = (p[..., 3] > 0) & (r > 130) & (r < 200) & (g > 95) & (g < 160) & (b > 40) & (b < 110)
        pole = ndimage.binary_dilation(pole) & (np.abs(p - idle).sum(2) > 30)   # with its outline
        over = pole & fig
        parts = {'head': over[:top + int(0.45 * H)].sum(), 'body': over[top + int(0.45 * H):top + int(0.75 * H)].sum(),
                 'legs': over[top + int(0.75 * H):].sum()}
        # the gap between the pole and the head: the fewest columns between them on any row of the head
        hy = range(top, top + int(0.45 * H)); gap = 99
        for y in hy:
            px = np.nonzero(pole[y] & ~fig[y])[0]; fx = np.nonzero(fig[y])[0]
            if len(px) and len(fx):
                gap = min(gap, int(np.min(np.abs(px[:, None] - fx[None, :]))) - 1)
        print(f'{side} pole/{fr}: over head {parts["head"]}, body {parts["body"]}, legs {parts["legs"]}; gap to the head {gap} px')
        bad += parts['head'] > 0 or gap < 1
print('FAIL' if bad else 'OK', bad)
