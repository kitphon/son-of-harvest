"""Stage 3b: Fumi's texture painted texel by texel, so every edge between two colours is a clean curve
on the surface rather than the scan's triangle edges. Each texel's place on the mesh (texpos.npy from
prep.py, in the labels' own frame) takes the part most of the faces round it have (label2.py's labels
before the flowers and face, weighted by distance), and on top of that the shapes drawn exactly: the
apron's panel, the obi's bands, the five-petal flowers, the eyes, brows, blush and mouth.
Writes fumi_tex.png."""
import sys, os, numpy as np
from scipy.spatial import cKDTree
from scipy import ndimage
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from label2 import NAMES, I, HEAD_Z, FACE_CX, torso_w, ell
BANG_EDGE = ([-0.56, -0.52, -0.5, -0.47, -0.445, -0.435, -0.42, -0.4, -0.38, -0.36, -0.34, -0.32, -0.3, -0.28, -0.26, -0.24, -0.22, -0.2, -0.18, -0.16, -0.14, -0.12, -0.1, -0.08, -0.06, -0.04, -0.02, 0.0, 0.02, 0.04, 0.06, 0.08, 0.1, 0.12, 0.14, 0.16, 0.18, 0.2, 0.246, 0.28, 0.313, 0.347, 0.38, 0.389, 0.396, 0.41, 0.42, 0.434, 0.445, 0.46], [1.6, 1.59, 1.58, 1.57, 1.565, 1.565, 1.5699, 1.5844, 1.5972, 1.6084, 1.6181, 1.6265, 1.6337, 1.64, 1.6454, 1.6501, 1.6542, 1.6579, 1.6615, 1.6649, 1.6684, 1.6721, 1.6762, 1.6808, 1.6861, 1.6922, 1.6993, 1.7075, 1.717, 1.728, 1.7406, 1.7549, 1.7711, 1.7893, 1.8098, 1.8326, 1.8579, 1.8859, 1.831, 1.774, 1.716, 1.658, 1.589, 1.55, 1.53, 1.52, 1.52, 1.52, 1.52, 1.52])  # prep.py's

RGB = {"hair": (78, 50, 44), "skin": (252, 214, 192), "kimono": (184, 128, 186), "flower": (240, 200, 228),
       "apron": (244, 228, 194), "obi": (236, 200, 120), "cord": (218, 52, 56), "collar": (250, 246, 240),
       "tabi": (250, 248, 244), "sole": (112, 70, 52), "strap": (218, 52, 56), "eye": (40, 26, 30),
       "iris": (62, 34, 30), "white": (255, 255, 255), "blush": (250, 168, 168), "mouth": (80, 34, 36),
       "band": (218, 52, 56), "flower_c": (226, 160, 204)}

def field(P, Nt, cent, nor, lab, k=48, chunk=200000):
    """The part most of the nearby faces have, each weighted by a Gaussian of its distance (sigma by
    height: the feet's small parts finer than the head's and the cloth's)."""
    tree = cKDTree(cent)
    out = np.empty(len(P), np.int32)
    for s in range(0, len(P), chunk):
        p = P[s:s + chunk]
        d, idx = tree.query(p, k)
        sig = np.where(p[:, 2] < 0.12, 0.008, np.where(p[:, 2] > HEAD_Z, 0.035, 0.018))[:, None]
        # the scan's inner shell (wound the other way) has no say
        w = np.exp(-(d / sig) ** 2) * (np.einsum("ij,ikj->ik", Nt[s:s + chunk], nor[idx]) > 0.2)
        votes = np.zeros((len(p), len(NAMES)))
        np.add.at(votes, (np.repeat(np.arange(len(p)), k), lab[idx].ravel()), w.ravel())
        out[s:s + chunk] = votes.argmax(1)
    return out

def main(work):
    d = np.load(os.path.join(work, "faces.npz")); cent, nor = d["cent"], d["nor"]
    lb = np.load(os.path.join(work, "labels.npz"))["Lb"]
    pos = np.load(os.path.join(work, "texpos.npy"))
    Hh, Ww = pos.shape[:2]
    ok = np.isfinite(pos[..., 0])
    P = pos[ok].astype(np.float64)
    x, y, z = P.T
    N = np.load(os.path.join(work, "texnor.npy"))[ok].astype(np.float64)
    L = field(P, N, cent, nor, lb)
    head = z > HEAD_Z
    body = ~head
    arm = body & (np.abs(x) > torso_w(z)) & (z > 0.42) & (z < 1.25)
    feet = z < 0.12
    # skin on the body only at the hands and the neck
    L[body & ~feet & (L == I["skin"]) & ~((arm & (z < 0.66)) | (z > 1.1))] = I["kimono"]
    # the apron: one clean panel on the front, and nowhere else
    box = body & ~arm & (z > 0.34) & (z < 0.785) & (np.abs(x) < 0.255) & (N[:, 1] < -0.3) & (y < -0.35)
    L[body & ~box & (L == I["apron"])] = I["kimono"]
    L[box] = I["apron"]
    obi = body & ~arm & (z > 0.775) & (z < 0.935)
    L[obi] = I["obi"]
    L[obi & (z > 0.852) & (z < 0.893)] = I["cord"]
    # the flowers, from the same spots label2.py picks
    rng = np.random.default_rng(7)
    cloth = np.where((cent[:, 2] <= HEAD_Z) & (lb == I["kimono"]) & (cent[:, 2] > 0.14))[0]
    centres = []
    ptree = cKDTree(P)
    for i in rng.permutation(cloth):
        if all(np.linalg.norm(cent[i] - c) > 0.3 for c in centres[-400:]):
            centres.append(cent[i]); cn = nor[i]
            t1 = np.cross(cn, [0, 0, 1.0]); t1 = t1 / (np.linalg.norm(t1) + 1e-9); t2 = np.cross(cn, t1)
            near = np.array(ptree.query_ball_point(cent[i], 0.13), dtype=np.int64)
            ang0 = rng.uniform(0, 1.3); R = rng.uniform(0.08, 0.092)
            if len(near) == 0:
                continue
            near = near[(L[near] == I["kimono"]) & (N[near] @ cn > 0.5)]
            rel = P[near] - cent[i]
            u1, u2 = rel @ t1, rel @ t2
            rr = np.hypot(u1, u2); aa = np.arctan2(u2, u1) + ang0
            L[near[rr < R * (0.76 + 0.24 * np.cos(5 * aa))]] = I["flower"]
            L[near[rr < R * 0.24]] = I["flower_c"]
    print("flowers", len(centres))
    # the face, on the smoothed face as it is now
    C = np.load(os.path.join(work, "texcur.npy"))[ok].astype(np.float64)
    cx, cy, cz = C.T
    # the face's oval (the hair round it curves down past the temples, not a box's straight sides)
    oval = ell(cx - FACE_CX, cz, 0.0, 1.42, 0.37, 0.31) <= 1
    front = head & (N[:, 1] < -0.3) & (cy < -0.42) & oval
    # the lock's lower edge (z over u), prep.py's BANG_EDGE: the skin rules below stay under it
    edge = np.interp(cx - FACE_CX, *BANG_EDGE)
    # round the face, above the eyes' level, it is hair up to the oval's clean edge (the scan's own
    # hairline there was ragged and smudged hair onto the face); the ears stay as they are
    ear = (np.abs(cx) > 0.36) & (cy > -0.4) & (cy < 0.2) & (cz < 1.72)
    L[head & ~oval & ~ear & (cy < -0.15) & (cz > 1.45) & (L == I["skin"])] = I["hair"]
    # the forehead under the lifted bangs is skin (the scan's shadow there read as hair)
    # (and any of its specks of hair lower on the face); the bangs jut further forward and stay hair
    L[front & (cz < edge - 0.005) & ((cz < 1.6) | ((cz < 1.70) & (cy > -0.668))) & (L == I["hair"])] = I["skin"]
    # the forehead under the bangs told from the bangs by shape, not by the scan's colours: the face's
    # front fitted as a smooth surface (depth y over u and z, least squares on the skin between the eyes'
    # level and the bangs), carried up under the bangs; a texel lying on it (within 3 cm) and not facing
    # down is forehead skin, one standing out in front of it or facing down is the bangs
    fu = cx - FACE_CX
    sk = head & (cz > 1.36) & (cz < 1.6) & (np.abs(fu) < 0.3) & (N[:, 1] < -0.5) & (cy < -0.4)
    A = lambda uu, zz: np.c_[np.ones(len(uu)), uu ** 2, zz - 1.5, (zz - 1.5) ** 2, uu]
    coef = np.load(os.path.join(work, "face_fit.npy"))      # prep.py's, which the bangs were laid onto
    off = cy - A(fu, cz) @ coef
    brow = head & (cz > 1.36) & (cz < 1.95) & (np.abs(fu) < 0.5) & ((cy < -0.2) | ((np.abs(fu) > 0.3) & (np.abs(fu) < 0.44) & (cy < -0.1) & (N[:, 1] < -0.2))) & np.isin(L, [I["hair"], I["skin"]])
    # the forehead under the lock is bare skin whatever the scan's labels said (its brows and specks)
    L[head & (np.abs(fu) < 0.46) & (cy < -0.25) & (cz >= 1.6) & (cz < edge + 0.003)] = I["skin"]
    # prep.py rebuilt the lock's front so its shape rises from the face exactly at this edge: the
    # colour follows the same line (no hair painted on the forehead under it)
    L[brow & (cz < edge + 0.003)] = I["skin"]
    L[brow & (cz >= edge + 0.003)] = I["hair"]
    # the hairline round the face smoothed: each hair or skin texel there takes what most of the texels
    # about it (within some 3 cm, a thinned-out sample of them) are, twice; specks and ragged runs go
    zone = head & (cy < -0.1) & (cz > 1.42) & (cz < 1.85) & ~ear & np.isin(L, [I["hair"], I["skin"]])
    zi = np.where(zone)[0]
    for _ in range(2):
        ref = zi[::12]
        tree = cKDTree(C[ref])
        _, nb = tree.query(C[zi], 64)
        hair_share = (L[ref][nb] == I["hair"]).mean(1)
        L[zi] = np.where(hair_share > 0.5, I["hair"], I["skin"])
    # every texel of the face's front takes the painted face, whatever its part or normal said (bits of
    # the scan's sculpted eyeballs poke through the smoothed face there)
    fz = head & (cy < -0.4) & (np.abs(cx - FACE_CX) < 0.34) & (cz < np.minimum(1.62, edge - 0.005)) & (cz > 1.3)
    L[fz & (L != I["skin"])] = I["skin"]
    # the last specks round the face's sides and in front of the ears (left by the scan's labels where
    # the rules above do not reach): a texel of hair or skin that three quarters of its close
    # neighbours (some 1.5 cm) disagree with takes theirs, twice; clean runs and the ears stay
    zs = head & (cy < -0.1) & (cz > 1.3) & (cz < 1.9) & np.isin(L, [I["hair"], I["skin"]]) & ~fz
    zi = np.where(zs)[0]
    for _ in range(2):
        ref = zi[::4]
        tree = cKDTree(C[ref])
        _, nb = tree.query(C[zi], 24)
        share = (L[ref][nb] == I["hair"]).mean(1)
        cur = L[zi]
        L[zi] = np.where(share > 0.75, I["hair"], np.where(share < 0.25, I["skin"], cur))
    # the lock's edge over the forehead put back exactly on its line after those filters (they frayed it)
    lk = brow & np.isin(L, [I["hair"], I["skin"]])
    L[lk & (cz < edge + 0.003)] = I["skin"]
    L[lk & (cz >= edge + 0.003)] = I["hair"]
    # the ears are skin all over (the scan smeared its hair colour over them): an ear is what stands out
    # sideways past the skull (the ellipsoid prep.py presses the head onto) by more than 3 cm, behind
    # the face and between the jaw and the temple; eased out over the last centimetre so the ear's root
    # meets the hair in a clean curve
    # the ears and the hair round them, as in the concept's side view: the ear is skin all over (the scan
    # smeared hair across it), a lock of hair comes down in front of it, and behind and above it is hair.
    # The ear is told by shape: on each side, the outermost x over (y, z) is mapped at 5 mm, and the ear
    # is what stands more than 3 cm out past that map opened by 9 cm (the head's side without anything
    # as narrow as an ear); its front edge places the lock before it
    ears = np.zeros(len(C), bool)
    for sd in (-1, 1):
        sx = cx * sd
        reg = head & (sx > 0.2) & (cz > 1.2) & (cz < 1.9) & (cy > -0.7) & (cy < 0.4)
        iy = ((cy - (-0.7)) / 0.005).astype(int); iz = ((cz - 1.2) / 0.005).astype(int)
        M = np.full((141, 221), 0.0)
        np.maximum.at(M, (iz[reg], iy[reg]), sx[reg])
        base = ndimage.grey_opening(M, size=(19, 19))
        out = sx - base[np.clip(iz, 0, 140), np.clip(iy, 0, 220)]
        ear = reg & (out > 0.03) & (cz > 1.28) & (cz < 1.68) & (cy > -0.27) & (cy < 0.02)
        if ear.sum() == 0:
            continue
        # the ear's outline in (y, z): the cells it stands out over, holes filled, grown by a cell; every
        # texel over it standing clear of the head's side (its rim and back too) is the ear
        E2 = np.zeros_like(M, bool); E2[iz[ear], iy[ear]] = True
        E2 = ndimage.binary_dilation(ndimage.binary_fill_holes(ndimage.binary_closing(E2, iterations=2)), iterations=1)
        lab_, nl = ndimage.label(E2)
        if nl > 1:                       # only the ear itself: the biggest piece of the outline
            sizes = ndimage.sum(E2, lab_, range(1, nl + 1)); E2 = lab_ == (np.argmax(sizes) + 1)
        on = E2[np.clip(iz, 0, 140), np.clip(iy, 0, 220)]
        ear &= on
        # (its front rim faces forward, toward the face, and stands less far out: taken by its facing)
        whole = reg & on & (sx > 0.36) & ((out > 0.01) | (N[:, 1] < -0.3))
        y0, y1 = np.percentile(cy[ear], [1, 99]); z0, z1 = np.percentile(cz[ear], [1, 99])
        ears |= ear | whole
        # the hair round the ear: the side from the lock in front of the ear back, between the ear's foot
        # and the crown, is hair (not the ear, not the face's front)
        side_hair = reg & (sx > 0.3) & (cz < 1.8) & ~(ear | whole) & ~(on & (sx > 0.36)) & (
            (cy > y1 - 0.01) | ((cz > z1 - 0.01) & (cy > y0 - 0.02)) | ((cy > y0 - 0.1) & (cy < y0 + 0.01) & (sx > 0.42) & (cz > 1.44)))
        L[side_hair & (L == I["skin"])] = I["hair"]
        # the temple in front of and above the ear split by one level line at the ear's top (the scan's
        # hairline there was ragged): hair above it, skin below, as in the concept's front view
        temple = reg & (sx > 0.36) & (cy > y0 - 0.14) & (cy < y0 + 0.02) & (cz < 1.75) & ~(ear | whole) & np.isin(L, [I["hair"], I["skin"]])
        L[temple & (cz >= z1)] = I["hair"]
        L[temple & (cz < z1)] = I["skin"]
        print("ear", sd, "y", np.round([y0, y1], 3), "z", np.round([z0, z1], 3))
    # the ear mask itself cleaned: a texel is ear only if most of its close neighbours are (stray texels
    # of the head's side just behind the ear stood a hair out and came out as skin specks in the hair)
    ei = np.where(head & (np.abs(cx) > 0.28) & (cz > 1.2) & (cz < 1.85))[0]
    tr = cKDTree(C[ei]); _, nb = tr.query(C[ei], 32)
    for _ in range(2):
        ears[ei] = ears[ei][nb].mean(1) > 0.5
    print("ear texels", int(ears.sum()))
    L[ears & (L == I["hair"])] = I["skin"]
    # specks left round the ears (hair in skin, skin in hair) taken by their close neighbours, twice
    zs2 = head & (np.abs(cx) > 0.28) & (cy > -0.3) & (cz > 1.2) & (cz < 1.85) & ~ears & np.isin(L, [I["hair"], I["skin"]])
    zi2 = np.where(zs2)[0]
    # first the corners of the hair round the ears rounded (some 3 cm), then the specks
    for _ in range(2):
        ref = zi2[::12]; tree = cKDTree(C[ref]); _, nb = tree.query(C[zi2], 64)
        L[zi2] = np.where((L[ref][nb] == I["hair"]).mean(1) > 0.5, I["hair"], I["skin"])
    for _ in range(2):
        ref = zi2[::4]; tree = cKDTree(C[ref]); _, nb = tree.query(C[zi2], 24)
        share = (L[ref][nb] == I["hair"]).mean(1)
        L[zi2] = np.where(share > 0.7, I["hair"], np.where(share < 0.3, I["skin"], L[zi2]))
    x, z = cx, cz
    u = x - FACE_CX
    # the blush first, so the eyes are drawn over it and it never covers them
    for side in (-1, 1):
        L[fz & (ell(u, z, side * 0.3, 1.375, 0.062, 0.034) <= 1)] = I["blush"]
    for side in (-1, 1):
        cu, cv = side * 0.19, 1.475
        ew = fz & (ell(u, z, cu, cv, 0.094, 0.112) <= 1)
        L[ew] = I["white"]
        L[ew & (ell(u, z, cu, cv - 0.005, 0.083, 0.102) <= 1)] = I["iris"]
        L[ew & (ell(u, z, cu, cv - 0.012, 0.052, 0.065) <= 1)] = I["eye"]
        L[ew & (z > cv + 0.04) & (ell(u, z, cu, cv, 0.094, 0.112) > 0.62)] = I["eye"]
        L[fz & (ell(u, z, cu - side * 0.03, cv + 0.035, 0.029, 0.029) <= 1)] = I["white"]
        L[fz & (ell(u, z, cu + side * 0.028, cv - 0.045, 0.014, 0.014) <= 1)] = I["white"]
        # the brows as in the concept: a short rounded dash above each eye (u 0.14-0.20, z 1.67-1.71,
        # read off its front view); the one on her right lies under the lock's tip
        bw = head & (cy < -0.4) & (cz < edge - 0.006)
        L[bw & (ell(u, z, side * 0.169, 1.684, 0.029, 0.017) <= 1)] = I["hair"]
    L[fz & (np.abs(u) < 0.052) & (np.abs(z - (1.383 + 14 * u ** 2)) < 0.012)] = I["mouth"]
    pal = np.array([RGB.get(n, (255, 0, 255)) for n in NAMES], np.uint8)
    img = np.zeros((Hh, Ww, 3), np.uint8)
    img[ok] = pal[L]
    # the empty texels take their nearest painted one, so no seam samples black
    _, (iy, ix) = ndimage.distance_transform_edt(~ok, return_indices=True)
    img = img[iy, ix]
    Image.fromarray(img).save(os.path.join(work, "fumi_tex.png"))
    for k, n in enumerate(NAMES):
        print(n, int((L == k).sum()))

if __name__ == "__main__":
    main(os.path.abspath(sys.argv[1]))
