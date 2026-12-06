"""Labels every face of the decimated Pixal3D Fumi (faces.npz) into our palette's parts, by its texture
colour and its place, smoothed over its neighbours; and its group for the walk (body, arms, feet) or
deleted (the lump of hair hanging down the back). Writes labels.npz."""
import sys, numpy as np, colorsys
from scipy.spatial import cKDTree
NAMES = ["hair", "skin", "kimono", "flower", "apron", "obi", "cord", "collar", "tabi", "sole", "strap",
         "eye", "iris", "white", "blush", "mouth", "band", "flower_c"]
I = {n: i for i, n in enumerate(NAMES)}
HEAD_Z = 1.28
BUN_C = np.array([0.0, 0.43, 2.135]); HEAD_C = np.array([0.0, -0.24, 1.68])
FACE_CX = 0.02

def torso_w(z):
    return np.interp(z, [0.0, 0.9, 1.15, 1.3], [0.31, 0.31, 0.22, 0.22])

def r_all(c):
    return np.linalg.norm(c - BUN_C, axis=1)

dvec_all = (BUN_C - HEAD_C) / np.linalg.norm(BUN_C - HEAD_C)

def smooth(L, cent, mask, radius, passes, allowed=None):
    idx = np.where(mask)[0]
    t = cKDTree(cent[idx])
    for _ in range(passes):
        nb = t.query_ball_point(cent[idx], radius)
        new = L[idx].copy()
        for k, lst in enumerate(nb):
            vals = L[idx[lst]]
            new[k] = np.bincount(vals, minlength=len(NAMES)).argmax()
        L[idx] = new
    return L

def ell(u, v, cu, cv, a, b):
    return ((u - cu) / a) ** 2 + ((v - cv) / b) ** 2

def main(src, dst):
    d = np.load(src); cent, nor, col = d["cent"], d["nor"], d["col"]
    x, y, z = cent.T
    hsv = np.array([colorsys.rgb_to_hsv(*p) for p in col]); H, S, V = hsv.T
    n = len(x)
    L = np.full(n, I["kimono"])
    G = np.zeros(n, int)
    warm_light = ((H < 0.13) | (H > 0.97)) & (S > 0.12) & (S < 0.75) & (V > 0.6)
    head = z > HEAD_Z
    # -- the head: hair everywhere but the face, the ears and under the chin
    face_zone = (y < -0.2) & (z < 1.72)
    ear_zone = (np.abs(x) > 0.36) & (z < 1.72) & (y > -0.4) & (y < 0.2)
    L[head] = I["hair"]
    L[head & warm_light & (face_zone | ear_zone)] = I["skin"]
    L[head & (face_zone | ear_zone) & (V > 0.25) & ~warm_light & (S < 0.5) & (V > 0.8)] = I["skin"]
    # the eyes' dark texture inside the face is skin here: the decals below draw the face
    L[head & face_zone & (z < 1.62) & (np.abs(x - FACE_CX) < 0.33) & (V < 0.5)] = I["skin"]
    L = smooth(L, cent, head, 0.04, 3)
    # the lump of hair down the back of the head goes
    # (prep.py presses it, and the scan's bun, back onto the skull)

    # the band round the bun's foot
    dvec = (BUN_C - HEAD_C) / np.linalg.norm(BUN_C - HEAD_C)
    rel = cent - BUN_C; s = rel @ dvec; r = np.linalg.norm(rel, axis=1)
    # -- the body
    body = ~head
    arm = body & (np.abs(x) > torso_w(z)) & (z > 0.42) & (z < 1.25)
    L[body] = I["kimono"]
    L[body & warm_light & ((z > 1.1) | arm) & ~((H > 0.68) & (H < 0.97))] = I["skin"]
    collar = body & (z > 1.0) & (y < -0.25) & (S < 0.2) & (V > 0.8)
    L[collar] = I["collar"]
    apron = body & ~arm & (y < -0.3) & (z > 0.3) & (z < 0.8) & (S < 0.4) & (V > 0.7) & (H > 0.06) & (H < 0.22)
    L[apron] = I["apron"]
    L = smooth(L, cent, body & (z > 0.12), 0.025, 2)
    # the apron as one clean panel: the front faces inside its box
    box = body & ~arm & (z > 0.34) & (z < 0.785) & (np.abs(x) < 0.255) & (nor[:, 1] < -0.3) & (y < -0.35)
    L[box] = I["apron"]
    L[body & ~box & (L == I["apron"])] = I["kimono"]
    obi = body & ~arm & (z > 0.775) & (z < 0.935)
    L[obi] = I["obi"]
    L[obi & (z > 0.852) & (z < 0.893)] = I["cord"]
    # the hands: skin near the sleeves' ends
    feet = z < 0.12
    L[feet] = I["tabi"]
    L[feet & (((H > 0.93) | (H < 0.03)) & (S > 0.45) & (V > 0.4))] = I["strap"]
    L[feet & ((V < 0.35) | (z < 0.035))] = I["sole"]
    L = smooth(L, cent, feet & (z > 0.035), 0.015, 1)
    # the labels before the flowers and the face are painted on: tex.py's field
    Lb = L.copy()
    # the kimono's flowers: five-petal blossoms stamped over the cloth, spaced apart (the texture's own
    # were blotches); a petal's reach r < R (0.62 + 0.38 cos 5a) in the cloth's own plane
    rng = np.random.default_rng(7)
    cloth = np.where(body & (L == I["kimono"]) & (z > 0.14))[0]
    tree = cKDTree(cent)
    centres = []
    for i in rng.permutation(cloth):
        if all(np.linalg.norm(cent[i] - c) > 0.3 for c in centres[-400:]):
            centres.append(cent[i]); cn = nor[i]
            t1 = np.cross(cn, [0, 0, 1.0]); t1 = t1 / (np.linalg.norm(t1) + 1e-9); t2 = np.cross(cn, t1)
            near = np.array(tree.query_ball_point(cent[i], 0.13))
            near = near[(L[near] == I["kimono"]) & (nor[near] @ cn > 0.5)]
            rel = cent[near] - cent[i]
            u1, u2 = rel @ t1, rel @ t2
            rr = np.hypot(u1, u2); aa = np.arctan2(u2, u1) + rng.uniform(0, 1.3)
            R = rng.uniform(0.08, 0.092)
            L[near[rr < R * (0.76 + 0.24 * np.cos(5 * aa))]] = I["flower"]
            L[near[rr < R * 0.24]] = I["flower_c"]
    print("flowers", len(centres))
    # -- the face, drawn as decals on the front of the head (from the Pixal3D eyes' places)
    fz = head & (nor[:, 1] < -0.15) & (y < -0.4) & (L == I["skin"])
    u = x - FACE_CX
    for side in (-1, 1):
        cu, cv = side * 0.19, 1.475
        ew = fz & (ell(u, z, cu, cv, 0.094, 0.112) <= 1)
        L[ew] = I["white"]
        L[ew & (ell(u, z, cu, cv - 0.005, 0.083, 0.102) <= 1)] = I["iris"]
        L[ew & (ell(u, z, cu, cv - 0.012, 0.052, 0.065) <= 1)] = I["eye"]
        # the lid: the top of the eye in the dark tone
        L[ew & (z > cv + 0.04) & (ell(u, z, cu, cv, 0.094, 0.112) > 0.62)] = I["eye"]
        L[fz & (ell(u, z, cu - side * 0.03, cv + 0.035, 0.029, 0.029) <= 1)] = I["white"]
        L[fz & (ell(u, z, cu + side * 0.028, cv - 0.045, 0.014, 0.014) <= 1)] = I["white"]
        # the brow, short and soft
        L[fz & (ell(u, z, side * 0.165, 1.648, 0.038, 0.011) <= 1)] = I["hair"]
        L[fz & (ell(u, z, side * 0.29, 1.395, 0.06, 0.034) <= 1)] = I["blush"]
    sm = fz & (np.abs(u) < 0.052) & (np.abs(z - (1.383 + 14 * u ** 2)) < 0.012)
    L[sm] = I["mouth"]
    # -- the walk's groups
    G[(G == 0) & arm] = np.where(x[(G == 0) & arm] > 0, 1, 2)
    G[(G == 0) & feet] = np.where(x[(G == 0) & feet] > 0, 3, 4)
    np.savez(dst, L=L, G=G, Lb=Lb)
    for k, nme in enumerate(NAMES): print(nme, (L == k).sum())
    print("groups", np.bincount(G + 1))

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
