# Art pipeline: drawn pictures in place of the code's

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
- **The same size as the code's picture.** The figures are 24 x 32: the game measures their
  feet, hands, the held item and the rod tip on that grid. A file of another size is left out,
  with a warning in the log, and the code's picture is kept.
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
- `manifest.json`: every key with its files, size, scale, where the finished PNG goes
  (`override`) and a prompt stub (who, view, pose, frame).

`<name>` is the key with `:` made `_`. `build/` is git-ignored.

Views: `front` three-quarter front facing lower left, `back` three-quarter back facing upper
left, `face` straight at the viewer, `away` straight away, `side` in profile facing left.
Pictures facing right are the left ones mirrored by the game; there are no files for them.

## 3. ComfyUI (next, once it is installed)

Planned, not built yet:
- A workflow: a checkpoint and a pixel-art LoRA, ControlNet fed the `_line` or `_mask`
  picture so the pose, proportions and feet match the game's, IPAdapter fed one approved
  picture of the character so every frame wears the same face and clothes, prompts from
  `manifest.json`, the output named by the key.
- A clean-up step back to the game's size: down to 24 x 32 on the pixel grid, the colours
  snapped to a palette, the ground made transparent, a dark outline, the feet on the code's
  rows. Then into `art/sprites/` by `manifest.json`'s `override`.

The models and ComfyUI itself are the user's to install; agents do not download them. Check each
model's licence for a commercial game. Steam asks a game to say if it uses AI-made content.
The clean-room rule holds: no other game's pictures or names in a prompt or a reference.
