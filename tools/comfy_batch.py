"""Make game art from the figures' reference pictures with a running ComfyUI (docs/ART_PIPELINE.md 3).

    python -I tools/comfy_batch.py --keys player:front:idle:0
    python -I tools/comfy_batch.py --who player --pose walk --view front
    python -I tools/comfy_batch.py --engine sd15 --keys player:front:idle:0 --denoise 0.5   (fed by blocks)
    python -I tools/comfy_batch.py --clean-only            (re-run the clean-up on what is in raw/)
    python -I tools/comfy_batch.py --clean-only --install --view back --mirror   (flipped, into the game)

Needs: tools/art_refs.gd run first (build/art_refs/manifest.json and the _color pictures), and
ComfyUI running (default http://127.0.0.1:8188) with the models named in --unet / --clip / --vae /
--lora. For each picture it:
  1. lays the reference (24 x 32 scaled up) on white and uploads it (POST /upload/image);
  2. runs the engine's workflow with the prompt plus the manifest's stub:
     `--engine qwen` (the default) tools/comfy/qwen_pixel_edit.json, Qwen-Image-Edit-2509 with the
     4-step Lightning LoRA, `--design` as the second image if given (an approved picture of the
     character, for the same face and clothes in every frame);
     `--engine sd15` tools/comfy/sd15_pixel_img2img.json, Stable Diffusion 1.5 with the M_Pixel
     LoRA (`--lora-weight`), img2img redrawing `--denoise` of the reference;
  3. saves ComfyUI's picture to build/art_gen/raw/<name>.png;
  4. cleans it back to a game picture (`clean`): the plain ground made transparent, down to the
     manifest's `art_size` (96 x 128, drawn finer at the same size in the world; `--small` the
     code's 24 x 32) by blocks (each block's middle colour), the colours cut to a palette
     (`--colours`: 20 at 24 x 32, 32 at 48 x 64, 64 at 96 x 128), the figure moved to lie where the code's picture
     lies scaled up (its feet on the same rows), into build/art_gen/sprites/<the override path>;
     `--ground magenta` lays the reference on magenta and keys it out everywhere, between the legs
     too (`key_mask`; a ground the model drew otherwise is read from the border: `drew_ground`);
  5. writes build/art_gen/review.png: the code's picture beside the new one for each key, 6x.
Nothing goes into the game until `--install` copies the cleaned pictures to art/sprites/ (the
game's ArtOverride path), after a look at review.png.
Standard library plus Pillow and numpy, as the project's other Python checks.
"""

import argparse
import json
import os
import random
import sys
import time
import urllib.parse
import urllib.request
import uuid

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORKFLOWS = {"qwen": os.path.join(ROOT, "tools", "comfy", "qwen_pixel_edit.json"),
             "sd15": os.path.join(ROOT, "tools", "comfy", "sd15_pixel_img2img.json")}
PROMPT = ("Redraw this character as a clean, high quality pixel art game sprite. Keep exactly the same pose, "
          "body proportions, facing direction, clothes and colours, the whole figure inside the frame. Crisp "
          "pixels, a limited palette, a dark outline, soft shading lit from the upper left, a plain white "
          "background, no text, no shadow on the ground. ")
# SD 1.5 reads tags; "pixel" is M_Pixel's trigger word.
PROMPT_SD = "pixel, pixel art, game sprite, full body, one person, standing, simple white background, dark outline, flat shading, "
NEGATIVE_SD = ("blurry, lowres, jpeg artifacts, gradient, photo, realistic, 3d, text, watermark, signature, "
               "extra limbs, extra arms, cropped, two people, shadow, background scenery")
# Each engine's own models and the height the reference goes up to (Qwen works on ~1 MP; SD 1.5 on
# 512-768 a side: 576 x 768).
ENGINES = {
    "qwen": {"prompt": PROMPT, "ref_height": 1024},
    "sd15": {"prompt": PROMPT_SD, "ref_height": 768, "ckpt": "v1-5-pruned-emaonly.safetensors",
             "lora": "pixel_f2.safetensors"},
}


# --- ComfyUI ---------------------------------------------------------------------------------

def _post(server, path, data, headers):
    req = urllib.request.Request(server + path, data=data, headers=headers)
    with urllib.request.urlopen(req, timeout=60) as r:
        return json.loads(r.read())


def upload(server, path, name):
    """Uploads the picture at `path` to ComfyUI's input folder as `name` (multipart form)."""
    boundary = uuid.uuid4().hex
    with open(path, "rb") as f:
        body = f.read()
    parts = (f"--{boundary}\r\nContent-Disposition: form-data; name=\"image\"; filename=\"{name}\"\r\n"
             f"Content-Type: image/png\r\n\r\n").encode() + body + \
            (f"\r\n--{boundary}\r\nContent-Disposition: form-data; name=\"overwrite\"\r\n\r\ntrue"
             f"\r\n--{boundary}--\r\n").encode()
    r = _post(server, "/upload/image", parts, {"Content-Type": f"multipart/form-data; boundary={boundary}"})
    return r["name"] if not r.get("subfolder") else r["subfolder"] + "/" + r["name"]


def workflow(fields, design, engine="qwen"):
    """The engine's API workflow with its {{...}} fields filled; without a design picture (Qwen)
    its node and the image2 inputs are dropped."""
    w = json.load(open(WORKFLOWS[engine], encoding="utf-8"))
    w.pop("_note", None)
    if engine == "qwen" and not design:
        w.pop("design")
        for n in ("pos", "neg"):
            w[n]["inputs"].pop("image2")

    def fill(v):
        if isinstance(v, str) and v.startswith("{{") and v.endswith("}}"):
            return fields[v[2:-2]]
        if isinstance(v, dict):
            return {k: fill(x) for k, x in v.items()}
        return v
    return {k: fill(n) for k, n in w.items()}


def run(server, graph, out_path, wait=900):
    """Queues `graph`, waits for it and saves its first output picture to `out_path`."""
    client = uuid.uuid4().hex
    r = _post(server, "/prompt", json.dumps({"prompt": graph, "client_id": client}).encode(),
              {"Content-Type": "application/json"})
    pid = r["prompt_id"]
    start = time.time()
    while time.time() - start < wait:
        time.sleep(2)
        with urllib.request.urlopen(f"{server}/history/{pid}", timeout=30) as h:
            hist = json.loads(h.read())
        if pid not in hist:
            continue
        entry = hist[pid]
        if entry.get("status", {}).get("status_str") == "error":
            raise RuntimeError("ComfyUI error: " + json.dumps(entry.get("status"))[:600])
        for node in entry.get("outputs", {}).values():
            for img in node.get("images", []):
                q = urllib.parse.urlencode({"filename": img["filename"], "subfolder": img["subfolder"], "type": img["type"]})
                with urllib.request.urlopen(f"{server}/view?{q}", timeout=60) as v, open(out_path, "wb") as f:
                    f.write(v.read())
                return time.time() - start
    raise TimeoutError(f"no picture after {wait} s")


# --- clean-up ----------------------------------------------------------------------------------

GROUNDS = {"white": (255, 255, 255), "magenta": (255, 0, 255)}


def key_mask(rgb, colour, tol=100.0):
    """Which pixels are the figure on a keyed ground (`--ground magenta`): every pixel further than
    `tol` from the ground's colour, wherever it lies, so a gap between the legs or under an arm is
    ground too, while every white part stays the figure's. No figure is drawn in magenta (Sayo's
    and Nana's pinks and Tome's purple are 150+ away)."""
    ground = np.linalg.norm(rgb.astype(float) - np.array(colour, float), axis=2) <= tol
    # a darker or paler magenta (a shadow at the feet the model drew anyway, the soft edge) is ground
    # where it joins the ground: grown out from it over magenta-hued pixels only, so a purple inside
    # the outline stays
    c = rgb.astype(int)
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    # deep magenta only (green far below both): a purple or pink kimono has much more green
    hued = (g * 3 < np.minimum(r, b)) & (np.minimum(r, b) > 60) & (np.abs(r - b) < 50)
    # and the pale magenta of a soft shadow under the feet (both red and blue near full)
    hued |= (r > 200) & (b > 200) & (g < np.minimum(r, b) - 60)
    while True:
        grown = ground.copy()
        grown[1:] |= ground[:-1]
        grown[:-1] |= ground[1:]
        grown[:, 1:] |= ground[:, :-1]
        grown[:, :-1] |= ground[:, 1:]
        grown &= hued | ground
        if (grown == ground).all():
            break
        ground = grown
    return feet_clear(rgb, ~ground)


def feet_clear(rgb, figure):
    """Drops a magenta-tinted shadow the model drew under the feet on a keyed ground: any
    magenta-ish pixel in the figure's lowest rows (only sandals and feet there, no purple or pink
    cloth)."""
    c = rgb.astype(int)
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    ys = np.nonzero(figure.any(1))[0]
    if len(ys):
        low = ys.max() - max(2, (ys.max() - ys.min()) // 14)
        tint = (r - g > 40) & (b - g > 40) & (np.abs(r - b) < 60)
        figure = figure.copy()
        figure[low:] &= ~tint[low:]
    return figure


def ring_colour(rgb, margin=8):
    """The middle colour of a ring `margin` pixels in from the edge: the ground the model drew."""
    ring = np.concatenate([rgb[margin, margin:-margin], rgb[-margin - 1, margin:-margin],
                           rgb[margin:-margin, margin], rgb[margin:-margin, -margin - 1]])
    return np.median(ring, axis=0)


def drew_ground(rgb, colour, tol=100.0, margin=8):
    """Whether the model drew the keyed ground asked for: most of a ring `margin` pixels in from the
    edge is within `tol` of `colour`. Sometimes it draws white, cream or a pale pink instead."""
    ring = np.concatenate([rgb[margin, margin:-margin], rgb[-margin - 1, margin:-margin],
                           rgb[margin:-margin, margin], rgb[margin:-margin, -margin - 1]]).astype(float)
    return bool((np.linalg.norm(ring - np.array(colour, float), axis=1) <= tol).mean() > 0.5)


def ground_mask(rgb, tol=40.0, margin=8):
    """Which pixels are the figure: all but the ground, the pixels within `tol` (0..255 per
    channel, as a distance) of the ground's colour (the middle colour of a ring `margin` pixels
    in from the edge) that join up with that ring. A white part inside the outline (a white radish
    crest, the whites of the eyes) is ground-coloured but shut in, so it stays the figure's. The
    outer `margin` pixels are always ground: the model sometimes draws a thin dark frame round
    the picture, and the ground inside it was kept as a white box."""
    m = margin
    border = np.concatenate([rgb[m], rgb[-1 - m], rgb[:, m], rgb[:, -1 - m]])
    ground = np.median(border, axis=0)
    like = np.linalg.norm(rgb.astype(float) - ground, axis=2) <= tol
    like[:m], like[-m:], like[:, :m], like[:, -m:] = True, True, True, True
    out = np.zeros_like(like)
    out[:m], out[-m:], out[:, :m], out[:, -m:] = True, True, True, True
    while True:   # grow over ground-coloured pixels from the border, four ways
        grown = out.copy()
        grown[1:] |= out[:-1]
        grown[:-1] |= out[1:]
        grown[:, 1:] |= out[:, :-1]
        grown[:, :-1] |= out[:, 1:]
        grown &= like
        if (grown == out).all():
            break
        out = grown
    return ~out


def to_blocks(rgb, mask, size):
    """Down to `size` (w, h) by blocks: a block is the figure where most of it is, its colour the
    middle (median) colour of its figure pixels."""
    w, h = size
    H, W = mask.shape
    out = np.zeros((h, w, 4), np.uint8)
    for y in range(h):
        for x in range(w):
            y0, y1 = y * H // h, (y + 1) * H // h
            x0, x1 = x * W // w, (x + 1) * W // w
            m = mask[y0:y1, x0:x1]
            if m.mean() >= 0.5:
                out[y, x, :3] = np.median(rgb[y0:y1, x0:x1][m], axis=0)
                out[y, x, 3] = 255
    return out


def palette(img, most=20, seed=1):
    """The opaque colours cut to at most `most` (k-means in RGB, a few rounds)."""
    px = img[img[..., 3] > 0][:, :3].astype(float)
    if len(px) == 0:
        return img
    uniq = np.unique(px, axis=0)
    if len(uniq) <= most:
        return img
    rng = np.random.default_rng(seed)
    centres = uniq[rng.choice(len(uniq), most, replace=False)]
    for _ in range(12):
        d = ((px[:, None, :] - centres[None]) ** 2).sum(2)
        lab = d.argmin(1)
        for k in range(most):
            if (lab == k).any():
                centres[k] = px[lab == k].mean(0)
    out = img.copy()
    sel = out[..., 3] > 0
    d = ((out[sel][:, :3].astype(float)[:, None, :] - centres[None]) ** 2).sum(2)
    out[sel, :3] = np.round(centres[d.argmin(1)]).astype(np.uint8)
    return out


def align(img, ref, reach=4):
    """`img` moved (whole pixels, at most `reach` each way) to lie over `ref`'s figure best (the
    most shared opaque pixels), so its feet stand where the code's picture's do."""
    a = img[..., 3] > 0
    b = ref[..., 3] > 0
    best, shift = -1, (0, 0)
    for dy in range(-reach, reach + 1):
        for dx in range(-reach, reach + 1):
            s = (np.roll(np.roll(a, dy, 0), dx, 1) & b).sum()
            if s > best:
                best, shift = s, (dy, dx)
    out = np.roll(np.roll(img, shift[0], 0), shift[1], 1)
    return out, shift


def fit(rgb, mask, ref_img):
    """The figure in `rgb` (its pixels `mask`) cut out and brought down by blocks to the code's
    figure's height (`ref_img`'s opaque rows: the top of the head to the feet), its feet on the
    code's lowest row and its middle over the code's middle, so a design of other proportions (a
    wide hat, a shorter body) still stands where the game measures the feet."""
    h, w = ref_img.shape[:2]
    ys, xs = np.nonzero(mask)
    if len(ys) == 0:
        return np.zeros((h, w, 4), np.uint8)
    y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
    ry, rx = np.nonzero(ref_img[..., 3] > 0)
    top, bottom = ry.min(), ry.max() + 1
    mid = (rx.min() + rx.max() + 1) / 2.0
    th = bottom - top
    tw = min(w, max(1, round((x1 - x0) * th / (y1 - y0))))
    part = to_blocks(rgb[y0:y1, x0:x1], mask[y0:y1, x0:x1], (tw, th))
    out = np.zeros((h, w, 4), np.uint8)
    left = int(round(min(max(mid - tw / 2.0, 0), w - tw)))
    out[top:bottom, left:left + tw] = part
    return out


def grid_of(rgb, lo=6.0, hi=40.0):
    """The pixel grid a generated pixel-art picture was drawn on: (block size, x phase, y phase) in
    the picture's pixels, fractional (a model's grid is rarely a whole number: ~18.4 px a block on a
    768 x 1024 picture), from where its colour edges fall: the block size whose lines catch the
    most edges for their number, the smallest of those within 15% of the best (a multiple of the
    block catches as many). None when no grid shows."""
    a = rgb.astype(int)
    ex = (np.abs(np.diff(a, axis=1)).sum(2) > 40).sum(0).astype(float)   # edges between column x and x+1
    ey = (np.abs(np.diff(a, axis=0)).sum(2) > 40).sum(1).astype(float)
    if ex.sum() == 0 or ey.sum() == 0:
        return None

    def near(hist):
        return hist + np.roll(hist, 1) + np.roll(hist, -1)   # an edge a pixel off the line counts

    nx, ny = near(ex), near(ey)

    def best_phase(n, mean, p):
        best = (0.0, 0.0)
        for o in np.arange(0.0, p, 0.5):
            idx = np.round(np.arange(o, len(n) - 1, p)).astype(int)
            s = n[idx].mean() / (mean * 3.0)
            if s > best[0]:
                best = (s, o)
        return best
    found = []
    for p in np.arange(lo, hi, 0.1):
        sx, ox = best_phase(nx, ex.mean(), p)
        sy, oy = best_phase(ny, ey.mean(), p)
        found.append((sx + sy, float(p), ox + 1.0, oy + 1.0))
    top = max(f[0] for f in found)
    if top < 3.0:
        return None
    for s, p, ox, oy in found:
        if s >= top * 0.85:
            # refine: the best size within 0.5 of the first good one
            close = [f for f in found if abs(f[1] - p) <= 0.5]
            return max(close)[1:]
    return None


def sample_grid(rgb, mask, grid):
    """`rgb` read one pixel a block at each block's middle (no mixing: the picture's own pixels);
    a block is the figure where its middle is."""
    p, ox, oy = grid
    xs = np.round(np.arange(ox % p + p / 2.0, rgb.shape[1] - 1, p)).astype(int)
    ys = np.round(np.arange(oy % p + p / 2.0, rgb.shape[0] - 1, p)).astype(int)
    out = np.zeros((len(ys), len(xs), 4), np.uint8)
    r = max(1, int(p * 0.3))   # the block's inner part, clear of the blurred edges between blocks
    for j, y in enumerate(ys):
        for i, x in enumerate(xs):
            m = mask[y - r:y + r + 1, x - r:x + r + 1]
            if m.mean() < 0.5:
                continue
            px = rgb[y - r:y + r + 1, x - r:x + r + 1][m] // 8   # near colours together
            keys, counts = np.unique(px, axis=0, return_counts=True)
            top = keys[counts.argmax()]
            pick = rgb[y - r:y + r + 1, x - r:x + r + 1][m][(px == top).all(1)]
            out[j, i, :3] = np.median(pick, axis=0)   # the block's most common colour, a dark eye or line kept whole
            out[j, i, 3] = 255
    return out


def place(small, ref_img):
    """The figure of `small` (already at the game's pixel size) put on a frame the size of `ref_img`
    as it is, no scaling: its feet on the code's figure's lowest row, its middle over the code's
    middle. Too big for the frame: brought down by blocks to fit (`fit`)."""
    h, w = ref_img.shape[:2]
    ys, xs = np.nonzero(small[..., 3] > 0)
    out = np.zeros((h, w, 4), np.uint8)
    if len(ys) == 0:
        return out
    part = small[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    ph, pw = part.shape[:2]
    ry, rx = np.nonzero(ref_img[..., 3] > 0)
    bottom = ry.max() + 1
    if ph > bottom or pw > w:
        return None
    mid = (rx.min() + rx.max() + 1) / 2.0
    left = int(round(min(max(mid - pw / 2.0, 0), w - pw)))
    region = out[bottom - ph:bottom, left:left + pw]
    region[part[..., 3] > 0] = part[part[..., 3] > 0]
    return out


def despeckle(img, least=12, share=0.03):
    """Clears the specks: groups of opaque pixels (eight ways joined) that stand apart from the
    figure and are smaller than `least` pixels or `share` of the biggest group (a dotted pattern or
    stray strokes the model drew on the ground now and then)."""
    alpha = img[..., 3] > 0
    seen = np.zeros_like(alpha)
    h, w = alpha.shape
    out = img.copy()
    groups = []
    for y0, x0 in zip(*np.nonzero(alpha)):
        if seen[y0, x0]:
            continue
        group, todo = [], [(y0, x0)]
        seen[y0, x0] = True
        while todo:
            y, x = todo.pop()
            group.append((y, x))
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < h and 0 <= nx < w and alpha[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        todo.append((ny, nx))
        groups.append(group)
    biggest = max((len(g) for g in groups), default=0)
    for group in groups:
        if len(group) < max(least, share * biggest):
            for y, x in group:
                out[y, x] = 0
    return out


def clean(raw_path, ref_img, colours=20, fitted=True, ground="white"):
    """ComfyUI's picture at `raw_path` back to the game's picture (the size of `ref_img`, an RGBA
    array of the code's picture). A pixel-art picture on a grid of its own (`grid_of`) is read a
    pixel a block, kept at that size and stood on the code's feet (`place`): the model's pixels as
    drawn. Otherwise fitted to the code's figure's height and feet (`fit`), or with `fitted` False
    the whole frame by blocks moved to lie over it best (`align`)."""
    rgb = np.asarray(Image.open(raw_path).convert("RGB"))
    mask = ground_mask(rgb) if ground == "white" else key_mask(rgb, GROUNDS[ground])
    if ground != "white" and not drew_ground(rgb, GROUNDS[ground]):
        own = ring_colour(rgb)
        r, g, b = (int(v) for v in own)
        if r - g > 60 and b - g > 60 and g < 130:
            mask = key_mask(rgb, own, 50.0)   # a pinker magenta than asked: keyed on its own colour
        else:
            # another ground (white, cream, a pale pink near a pale purple kimono): its own colour,
            # from the border in
            mask = feet_clear(rgb, ground_mask(rgb))
    h, w = ref_img.shape[:2]
    if fitted:
        grid = grid_of(rgb)
        ry = np.nonzero(ref_img[..., 3] > 0)[0]
        if grid is not None and (mask.any(1).sum() / grid[0]) >= 0.8 * (ry.max() + 1 - ry.min()):
            # the model's own pixels are as fine as the target's: read them as drawn; a coarser
            # grid than the target (a 96 x 128 frame) is fitted from the full picture instead
            put = place(sample_grid(rgb, mask, grid), ref_img)
            if put is not None:
                return despeckle(palette(put, colours))
        return despeckle(palette(fit(rgb, mask, ref_img), colours))
    small = to_blocks(rgb, mask, (w, h))
    small = palette(small, colours)
    small, _ = align(small, ref_img, 4 * max(1, h // 32))
    return small


# --- the batch ---------------------------------------------------------------------------------

def pick(manifest, args):
    out = []
    for p in manifest["pictures"]:
        if args.keys and p["key"] not in args.keys:
            continue
        if args.who and p["who"] not in args.who:
            continue
        if args.pose and p["pose"] not in args.pose:
            continue
        if args.view and p["view"] not in args.view:
            continue
        out.append(p)
    return out


PROVENANCE = os.path.join(ROOT, "art", "sprites", "PROVENANCE.json")


def record(installed):
    """Notes how each installed picture was made (engine, models, seed, prompt, design picture,
    date) in art/sprites/PROVENANCE.json, merged with what is there: the licences of a commercial
    game's AI-made art can be checked picture by picture (docs/ART_PIPELINE.md 3)."""
    known = {}
    if os.path.exists(PROVENANCE):
        known = json.load(open(PROVENANCE, encoding="utf-8"))
    known.setdefault("_note", "How each AI-made picture under art/sprites/ was made (tools/comfy_batch.py --install). "
                     "Qwen-Image-Edit-2509 and its Lightning LoRA: Apache 2.0. SD 1.5: CreativeML OpenRAIL-M; "
                     "M_Pixel (Civitai 44960): selling images allowed.")
    known.setdefault("pictures", {}).update(installed)
    with open(PROVENANCE, "w", encoding="utf-8") as f:
        json.dump(known, f, indent=1, sort_keys=True)


def review(rows, out_path, z=6):
    """The code's picture beside the new one, a row a key."""
    if not rows:
        return
    w, h = rows[0][1].shape[1], rows[0][1].shape[0]
    z = max(2, z * 32 // h)
    sheet = Image.new("RGBA", ((w * 2 + 3) * z, (h + 2) * z * len(rows)), (220, 220, 220, 255))
    for i, (old, new) in enumerate(rows):
        for j, a in enumerate((old, new)):
            im = Image.fromarray(a, "RGBA").resize((w * z, h * z), Image.NEAREST)
            sheet.alpha_composite(im, (j * (w + 1) * z + z // 2, (i * (h + 2) + 1) * z))
    sheet.save(out_path)


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--refs", default=os.path.join(ROOT, "build", "art_refs"))
    ap.add_argument("--out", default=os.path.join(ROOT, "build", "art_gen"))
    ap.add_argument("--server", default="http://127.0.0.1:8188")
    ap.add_argument("--keys", nargs="*", default=[])
    ap.add_argument("--who", nargs="*", default=[])
    ap.add_argument("--pose", nargs="*", default=[])
    ap.add_argument("--view", nargs="*", default=[])
    ap.add_argument("--design", default="", help="an approved picture of the character (image2)")
    ap.add_argument("--engine", choices=sorted(ENGINES), default="qwen")
    ap.add_argument("--prompt", default="", help="the prompt before the manifest's stub (default: the engine's)")
    ap.add_argument("--negative", default=NEGATIVE_SD, help="sd15: the negative prompt")
    ap.add_argument("--seed", type=int, default=-1)
    ap.add_argument("--colours", type=int, default=0, help="the palette's size (default 32 at 48 x 64, 20 at 24 x 32)")
    ap.add_argument("--small", action="store_true", help="clean to the code's 24 x 32, not the manifest's art_size (48 x 64)")
    ap.add_argument("--unet", default="qwen_image_edit_2509_fp8_e4m3fn.safetensors")
    ap.add_argument("--clip", default="qwen_2.5_vl_7b_fp8_scaled.safetensors")
    ap.add_argument("--vae", default="qwen_image_vae.safetensors")
    ap.add_argument("--lora", default="", help="default: qwen the Lightning LoRA, sd15 pixel_f2 (M_Pixel)")
    ap.add_argument("--ckpt", default="", help="sd15: the checkpoint (default v1-5-pruned-emaonly)")
    ap.add_argument("--lora-weight", type=float, default=0.5, help="sd15: M_Pixel's strength")
    ap.add_argument("--denoise", type=float, default=0.55, help="sd15: how much of the reference is redrawn")
    ap.add_argument("--ref-scale", type=int, default=0, help="the reference sent at this many times the code's picture (default: the engine's height, 32x for Qwen, 24x for SD)")
    ap.add_argument("--ref-smooth", action="store_true", help="scale the reference up smoothly, not by blocks, so the model redraws rather than copies its pixels")
    ap.add_argument("--clean-only", action="store_true")
    ap.add_argument("--ground", choices=sorted(GROUNDS), default="white", help="the reference's backdrop (say the same in the "
                    "prompt): magenta keys out every ground pixel, the gaps between the legs too, and keeps every white part")
    ap.add_argument("--wait", type=int, default=3 * 3600, help="seconds to wait for a picture (ComfyUI may be busy with other work first)")
    ap.add_argument("--no-fit", action="store_true", help="clean the whole frame by blocks, moved over the code's picture, instead of fitting the figure to its height and feet")
    ap.add_argument("--install", action="store_true", help="copy the cleaned pictures to art/sprites/")
    ap.add_argument("--mirror", action="store_true", help="flip the cleaned pictures left to right (the model drew a back view "
                    "turned the wrong way: a villager's back faces the upper left, FarmerAnim.is_mirrored)")
    args = ap.parse_args(argv)
    eng = ENGINES[args.engine]
    args.prompt = args.prompt or eng["prompt"]
    if args.engine == "sd15":
        args.lora = args.lora or eng["lora"]
        args.ckpt = args.ckpt or eng["ckpt"]
    else:
        args.lora = args.lora or "Qwen-Image-Edit-2509-Lightning-4steps-V1.0-bf16.safetensors"

    manifest = json.load(open(os.path.join(args.refs, "manifest.json"), encoding="utf-8"))
    chosen = pick(manifest, args)
    if not chosen:
        print("comfy_batch: no picture matches")
        return 1
    raw_dir = os.path.join(args.out, "raw")
    os.makedirs(raw_dir, exist_ok=True)
    design_name = ""
    if args.design and not args.clean_only and args.engine == "qwen":
        design_name = upload(args.server, args.design, "hs_design_" + os.path.basename(args.design))
    rows = []
    installed = {}
    for p in chosen:
        name = p["key"].replace(":", "_")
        color = Image.open(os.path.join(args.refs, p["files"]["color"])).convert("RGBA")
        small = color.resize((p["size"][0], p["size"][1]), Image.NEAREST)
        target = p["size"] if args.small else p.get("art_size", p["size"])
        ref_img = np.asarray(small.resize((target[0], target[1]), Image.NEAREST))   # the code's picture at the size drawn
        colours = args.colours or {1: 20, 2: 32}.get(target[1] // p["size"][1], 64)
        scale = args.ref_scale or max(1, eng["ref_height"] // p["size"][1])
        raw = os.path.join(raw_dir, name + ".png")
        if not args.clean_only:
            big = small.resize((p["size"][0] * scale, p["size"][1] * scale),
                               Image.BICUBIC if args.ref_smooth else Image.NEAREST)
            flat = Image.new("RGB", big.size, GROUNDS[args.ground])
            flat.paste(big, mask=big.split()[3])
            tmp = os.path.join(raw_dir, name + "_in.png")
            flat.save(tmp)
            up = upload(args.server, tmp, "hs_" + name + ".png")
            seed = args.seed if args.seed >= 0 else random.randrange(1 << 31)
            graph = workflow({"unet": args.unet, "lora": args.lora, "clip": args.clip, "vae": args.vae,
                              "ckpt": args.ckpt, "lora_weight": args.lora_weight, "denoise": args.denoise,
                              "negative": args.negative,
                              "ref_image": up, "design_image": design_name, "prompt": args.prompt + p["prompt"],
                              "seed": seed, "prefix": "harvest_son/" + name}, bool(design_name), args.engine)
            took = run(args.server, graph, raw, args.wait)
            print(f"{p['key']}: {took:.0f} s, seed {seed}")
            made = {"engine": args.engine, "seed": seed, "prompt": args.prompt + p["prompt"],
                    "design": os.path.basename(args.design) if design_name else "",
                    "date": time.strftime("%Y-%m-%d"), "ground": args.ground}
            made.update({"unet": args.unet, "clip": args.clip, "vae": args.vae, "lora": args.lora} if args.engine == "qwen"
                        else {"ckpt": args.ckpt, "lora": args.lora, "lora_weight": args.lora_weight, "denoise": args.denoise})
            with open(os.path.splitext(raw)[0] + ".json", "w", encoding="utf-8") as f:
                json.dump(made, f, indent=1)
        if not os.path.exists(raw):
            print(f"{p['key']}: no raw picture, left out")
            continue
        made_path = os.path.splitext(raw)[0] + ".json"
        ground = json.load(open(made_path, encoding="utf-8")).get("ground", "white") if os.path.exists(made_path) else args.ground
        new = clean(raw, ref_img, colours, not args.no_fit, ground)
        if args.mirror:
            new = np.ascontiguousarray(new[:, ::-1])
        dest = os.path.join(args.out, "sprites", p["override"].replace("art/sprites/", "", 1))
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        Image.fromarray(new, "RGBA").save(dest)
        rows.append((ref_img, new))
        if args.install:
            game = os.path.join(ROOT, p["override"])
            os.makedirs(os.path.dirname(game), exist_ok=True)
            Image.fromarray(new, "RGBA").save(game)
            made_path = os.path.splitext(raw)[0] + ".json"
            if os.path.exists(made_path):
                info = json.load(open(made_path, encoding="utf-8"))
                if args.mirror:
                    info["mirrored"] = True
                installed[p["override"].replace("art/sprites/", "", 1)] = info
    review(rows, os.path.join(args.out, "review.png"))
    if installed:
        record(installed)
    print(f"comfy_batch: {len(rows)} pictures in {args.out}" + (" and art/sprites/" if args.install else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
