# Art pipeline: drawn pictures in place of the code's

A villager made from a 3D model instead of drawn (Fumi, 2026-12-07): docs/CHIBI3D.md.

Every picture in the game is drawn by code today (`scripts/art/placeholder_art.gd` and the
`*_art.gd` files it calls). This is the way in for real art, hand-drawn or made with an image
generator (ComfyUI), one picture at a time. Started 2026-12-01 at the user's word.

## 1. Where a picture goes (ArtOverride)

Each picture has a key, the name the code asks for: `player:front:walk:1`,
`villager:tome:back:idle:0`, `animal:cow:idle:0:dl`, `item:turnip`, ...

A PNG at `art/sprites/` + the key with each `:` made a `/` + `.png` takes that picture's
place (`ArtOverride.path_of`):

| key | file |
|---|---|
| `player:front:walk:1` | `art/sprites/player/front/walk/1.png` |
| `villager:tome:back:idle:0` | `art/sprites/villager/tome/back/idle/0.png` |
| `player:front:idle:0` in the bathing towel | `art/sprites/player/front/idle/0@towel.png` |

Rules:
- **The figures are drawn at 96 x 128** (the user, 2026-12-01; `PlaceholderArt.FIGURE_DENSITY`
  4), four times the code's 24 x 32 each way, and shown at the same size in the world: the 3D
  view divides the sprite's pixel size (`FarmWorld.set_figure`), the flat view its scale
  (`FlatLight.set_figure`). The game draws at the screen's resolution (stretch mode
  `canvas_items`), where a 24 x 32 pixel is about 5 screen pixels at 1440 x 810 and 7 at
  1920 x 1080, so 96 x 128 shows its detail in both views. 48 x 64 (FIGURE_DENSITIES) and 24 x 32
  files work too. The game still measures the feet, hands, held item and rod tip on the 24 x 32
  grid (FigureArt), so draw on the code's pose scaled up.
- **Everything else the same size as the code's picture.** A file of another size is left out,
  with a warning in the log, and the code's picture is kept. Mixed sizes inside one walk cycle
  work but look uneven; draw a set at one size.
- **Transparent round the figure**, the feet at the same rows as the code's picture.
- **A key with no file keeps the code's picture**, so art can come in a piece at a time and the
  game always runs.
- **The farmer's look:** a file without `@...` is the default look's. Another look chosen on a
  new game has its own signature (`FarmerLooks.cache_key`), `1@<signature>.png`.
- **The light comes for free:** the normal map for the HD-2D light, the rim when backlit and the
  night lift are worked out from any picture (SpriteNormals). An artist's own normal map can be
  given later (a texture's meta `normal_map`).
- **No import step while working:** a file dropped in is read straight from the folder on the
  next run. Godot imports it for an export (`--import`, which the export does anyway).

## 2. Reference pictures (tools/art_refs.gd)

```
Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tools/art_refs.gd -- --out=build/art_refs
```

For every figure picture (the farmer's 193: each pose in the views it is drawn in; each
villager's idle and walk, front and back; `--villager-poses` adds their work poses; `--who=player,tome`
some figures only), scaled up 16 times (24 x 32 -> 384 x 512; `--scale=N`):

- `<name>_color.png`: the picture as drawn, transparent round it: img2img, IPAdapter.
- `<name>_line.png`: black lines on white, the outline and the drawn part lines: ControlNet lineart.
- `<name>_mask.png`: the figure white on black: a mask, ControlNet's silhouette.
- `sheet_<who>.png`: each figure's pictures in rows, one row a pose, its views side by side.
- `manifest.json`: every key with its files, the code's size (`size`, 24 x 32), the size to draw
  it at (`art_size`, 96 x 128), scale, where the finished PNG goes (`override`) and a prompt stub
  (who, view, pose, frame). The references are always the code's pictures, a drawn file or not
  (`PlaceholderArt.code_image`).

`<name>` is the key with `:` made `_`. `build/` is git-ignored.

Views: `front` three-quarter front facing lower left, `back` three-quarter back facing upper
left, `face` straight at the viewer, `away` straight away, `side` in profile facing left.
Pictures facing right are the left ones mirrored by the game; there are no files for them.

## 3. ComfyUI (tools/comfy_batch.py)

The user's ComfyUI is the portable one at `D:\gen-ai\ComfyUI_windows_portable` (0.44, an
RTX 4060 Ti with 8 GB). It already had Qwen-Image-Edit-2509 (fp8), its text encoder and VAE and
the 4-step Lightning LoRA, so the first workflow uses those (Qwen-Image-Edit is Apache 2.0):

```
python -I tools/comfy_batch.py --keys player:front:idle:0 --ref-smooth
python -I tools/comfy_batch.py --who player --pose walk --view front --ref-smooth
```

With ComfyUI running (`--server`, default http://127.0.0.1:8188), for each picture of
`build/art_refs/manifest.json` picked by `--keys` / `--who` / `--pose` / `--view`:
1. the reference laid on white, scaled up (`--ref-scale`, 32; `--ref-smooth` smoothly instead of
   by blocks) and uploaded;
2. `tools/comfy/qwen_pixel_edit.json` run (the user's own Qwen edit settings: CFGNorm 1, AuraFlow
   shift 3, 4 steps, cfg 1, euler / simple), the prompt plus the manifest's stub, `--design` as
   the second image (an approved picture of the character, for the same face and clothes);
3. the output kept in `build/art_gen/raw/`;
4. cleaned back to the game's picture: the ground made transparent, down to the manifest's
   `art_size`, 96 x 128 (`--small`: 24 x 32), by blocks (each block's middle colour), the colours cut
   to `--colours` (64 at 96 x 128, 32 at 48 x 64, 20 at 24 x 32); a model's own pixel grid coarser
   than the target is fitted from the full picture, not read a block a pixel, moved to lie over the code's picture scaled up
   (the feet on its rows), into `build/art_gen/sprites/`;
   The clean-up (2026-12-01, after the chibi farmer trials): the ground is only the
   ground-coloured pixels joined to the border (a white radish crest or the whites of the eyes
   shut inside the outline stay the figure's), the border taken 8 px in and the outer 8 px always
   ground (2026-12-02: about one picture in ten came with a thin dark frame drawn round it, and the
   white inside it was kept as a box); a picture drawn on a pixel grid of its own (found
   from where its colour edges fall, fractional: ~16-18 px a block on 768 x 1024) is read a pixel a
   block, each block's most common colour, and stood on the code's feet as it is (`grid_of`,
   `sample_grid`, `place`); otherwise the figure is cut out and brought down by blocks to the
   code's figure's height, feet on its lowest row (`fit`; `--no-fit` the old whole-frame way);
   with `--ground magenta` the pose picture's backdrop is magenta, the prompt asks for it, and
   the ground is keyed out wherever it lies, between the legs too (`key_mask`, below); last,
   specks apart from the figure are cleared (`despeckle`);
5. `build/art_gen/review.png`: the code's picture beside the new one.
`--install` copies the cleaned pictures into `art/sprites/` for the game; nothing goes there
without it, and it notes how each was made (engine, models, seed, prompt, design picture, date)
in `art/sprites/PROVENANCE.json` for checking the licences picture by picture. `--clean-only`
re-runs the clean-up on the raw pictures. `--mirror` flips the cleaned pictures left to right (the
villagers' back views turned to the upper right, below). `--wait` is how long to wait for a picture (3 h: the user's own
ComfyUI jobs may be ahead in the queue).

### The chibi set (2026-12-02)
The farmer's idle and walk in all five views (25) and the 17 villagers' idle and walk front and
back (170), from design C and the villagers' approved chibi sheets (each cut into front, side and
back figures), Qwen-Image-Edit-2509, about 60-90 s a picture.
- **A magenta ground (`--ground magenta`).** On white the cut-out kept the white between the legs
  and under the arms (shut in by the figure, it can't be told from a white sleeve). The design
  picture is drawn on magenta and the prompt asks for it; every pixel near magenta is ground
  wherever it lies (`key_mask`), and deep or pale magenta grown out from it (a shadow at the feet).
  A purple or pink kimono has far more green than any magenta, so it stays.
- **The model doesn't always draw the ground asked for.** About one picture in three came on
  white, cream or a pale pink. `drew_ground` reads a ring 8 px in: a pinker magenta (green under
  130) is keyed on its own colour (tolerance 50), anything else is flood-filled from the border
  as on white. A pale pink ground is too near Tome's pale purple to key.
- **Specks and shadows.** `despeckle` clears groups apart from the figure smaller than 12 px or 3%
  of the biggest; `feet_clear` drops magenta-tinted pixels in the figure's lowest rows (a shadow the
  model drew anyway). A checkerboard ground (the model's picture of "transparent") is not cleaned:
  growing the ground through pale pixels also ate Genzo's headband and Ren's face. Those pictures
  were made again with another seed.
- **Back views: the model turns them.** Asked for a back toward the upper left (the unflipped
  back, FarmerAnim.is_mirrored), it drew most as a three-quarter back toward one side, a cheek
  showing. Two tries a villager: the plain prompt (seed 31) and a composite design picture, the
  finished front sprite beside the back concept (`*_backpix.png`, seed 31). The plain one won
  for 13; the composite one for Kaede, Ren, Hachiro and Masa (it drew faces for the rest). A skin
  measure for "which way" counts hands and necks, so the turn was judged by eye: Fumi, Kota, Masa,
  Mio, Nana, Ren, Shige, Shino and Yae turned to the upper right and are installed flipped
  (`--mirror`). A second look, on sheets of every way each figure faces in the game (the view and
  flip of FarmerAnim.view_of / flips), found five more: Fumi's and Kiku's fronts faced the lower
  right, Genzo's and Ichiro's backs the upper right, and Masa's back idle and walk 0 the other way
  from her walk 1-3; those were flipped too. Genzo's plain backs kept the soft 3D shading of his back concept (a
  render, not pixel art); they were made again from the composite design (seed 47). Some fronts face the lower right too: look at every
  view, not only the backs. Two frames came out wrong after three seeds and stand in from a frame of their
  own (Tome's back walk 2 is her walk 0, Masa's back idle her walk 0; PROVENANCE.json notes
  `copied_from`). The farmer's backs face the upper left as made.
- **Right pictures of their own (2026-12-03).** The game draws two pictures a pose, front and back,
  and flips them for the right and up facings, so a thing held in one hand changes hands. A
  villager may have `front_r` / `back_r` pictures too (art/sprites/villager/<id>/front_r/<pose>/<n>.png,
  turned that way); facing right or up the game shows them unflipped (Villagers.sprite_key,
  flips_of; with none, the left picture flipped as before, and the code's `_r` picture is its left
  one mirrored). Hachiro had all four for his long-handled mallet, but keeping one hand-held thing
  right through every facing did not come out (the model turned the face back, pixel edits tore the
  kimono), so at the user's word he carries nothing: a Qwen edit took the mallet off pictures mirrored
  whole (build/art_refs_hachiro_strip), and he has front and back only again. Lesson: a figure that
  turns has a better chance without a one-hand prop in its design. The other villagers' carried
  things went the same way (2026-12-03): a removal edit of each installed picture padded to 120 x 160
  (the model draws a little larger; the crop back keeps the feet). Name the clothes to keep in the
  prompt: left alone the model took aprons, a braid and a sash bow for held things too.
- **Fronts: good** once keyed on magenta: the face, clothes and the thing carried hold from frame
  to frame, the legs move, no white between them.
- **Poses other than standing and walking do not come through** (an earlier white-ground try): the
  bathing pose came out a whole standing figure, the cradle poses with no baby, a swing's raised
  and lowered frames nearly the same. The design picture outweighs the pose picture. Those keep
  the code's pictures until a pose gets a design picture of its own, so a figure changes look when
  it works, fishes or carries (the user's choice, "fix walks first").

What the first trial showed (2026-12-01, the farmer's front idle, about 70-110 s a picture):
- **Fed the 24 x 32 picture by blocks, the model copies it back** (the eyes and the belt a little
  different); cleaned to 24 x 32 it is the code's picture, a little worse.
- **Fed it smoothed (`--ref-smooth`) with a prompt for a detailed sprite, it redraws it**: a
  cleaner style on a grid of about 48 x 64, a tied rope belt, the basket clearer, the pose and the
  colours kept. Shrunk to 24 x 32 most of that is lost again.
So at the game's 24 x 32 the generator adds little; it pays at a bigger figure. The user chose
48 x 64 the same day (section 1): the smoothed Qwen redraw cleaned to 48 x 64 keeps its rope belt,
the open collar and the basket's weave in the 3D view.

### SD 1.5 with M_Pixel (`--engine sd15`)

```
python -I tools/comfy_batch.py --engine sd15 --keys player:front:idle:0 --seed 3 --denoise 0.5 --prompt "pixel, pixel art, game sprite, full body, one young man, brown spiky hair, red headband, blue jacket over white shirt, rope belt, dark trousers, small backpack, standing, simple white background, dark outline, flat shading, "
```

`tools/comfy/sd15_pixel_img2img.json`: Stable Diffusion 1.5 (`v1-5-pruned-emaonly.safetensors`
from Comfy-Org/stable-diffusion-v1-5-archive, CreativeML OpenRAIL-M; its SHA-256 6ce01616...fa2fa
checked against the Hugging Face page) with the M_Pixel LoRA (`pixel_f2.safetensors`, Civitai
44960: selling generated images allowed, no credit needed) at `--lora-weight` 0.5, CLIP skip 2, the
trigger word `pixel`; img2img from the reference at 24x (576 x 768), `--denoise` of it redrawn
(0.55), 28 steps dpmpp_2m karras, cfg 7. `--negative` keeps out what it likes to add (a hat, a
moustache, a white sticker outline).

What the trial showed (2026-12-01, the farmer's front idle, about 6 s a picture against Qwen's 70-110):
- **Feed it by blocks, not smoothed.** Smoothed, it draws a soft picture (0.45) or redraws freely
  with a pale halo round the figure and a hat and moustache of its own (0.6). By blocks it stays on
  the game's 24 x 32 grid and redraws inside it, so the clean-up loses almost nothing.
- **A prompt that describes the character holds it**: the headband, the jacket and the belt stay;
  at 0.5 it is the code's picture shaded a little differently, at 0.6 the colours drift (the hair
  redder, the jacket a darker blue), different for each seed.
- So at 24 x 32 it is a quick variations tool: ideas for shading and colour in seconds, not finished
  frames. Each frame of a walk drawn separately would drift apart; a set of frames needs one design
  held fixed (the same seed and prompt, a low denoise) or redrawing by hand from the best one.
- Not tried yet: ControlNet lineart fed `_line` (no ControlNet model is installed), and M_Pixel on
  the anime base it was trained on (AOM3A1B; check that model's licence first).

The models are the user's to install; agents do not download them. Check each model's licence
for a commercial game (Civitai's permission list: "Image" means generated images may be sold).
Steam asks a game to say if it uses AI-made content. The clean-room rule holds: no other game's
pictures or names in a prompt or a reference.
