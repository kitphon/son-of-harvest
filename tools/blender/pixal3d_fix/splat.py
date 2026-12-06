"""Front / back / side splats of face colours (or labels) for checking."""
import sys, numpy as np
from PIL import Image
def splat(cent, nor, col, view, size=(360, 460), scale=180):
    W, H = size
    if view == "front": x, y, depth, vis = cent[:,0], cent[:,2], cent[:,1], nor[:,1] < 0.1
    elif view == "back": x, y, depth, vis = -cent[:,0], cent[:,2], -cent[:,1], nor[:,1] > -0.1
    elif view == "left": x, y, depth, vis = cent[:,1], cent[:,2], cent[:,0], nor[:,0] < 0.1
    else: x, y, depth, vis = -cent[:,1], cent[:,2], -cent[:,0], nor[:,0] > -0.1
    img = np.full((H, W, 3), 255, np.uint8); zb = np.full((H, W), 1e9)
    px = (W/2 + x*scale).astype(int); py = (H - 10 - y*scale).astype(int)
    order = np.argsort(-depth)
    for i in order:
        for dx in (0, 1):
            for dy in (0, 1):
                u, v = px[i]+dx, py[i]+dy
                if 0 <= u < W and 0 <= v < H and depth[i] < zb[v, u]:
                    zb[v, u] = depth[i]; img[v, u] = col[i]
    return img
if __name__ == "__main__":
    d = np.load(sys.argv[1]); col = np.clip(d["col"]*255, 0, 255).astype(np.uint8)
    ims = [splat(d["cent"], d["nor"], col, v) for v in ("front", "left", "back")]
    Image.fromarray(np.hstack(ims)).save(sys.argv[2])
