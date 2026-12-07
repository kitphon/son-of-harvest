# 3D chibi villagers: what we learned making Fumi

Fumi is the first villager whose sprites come from a 3D model instead of a drawing. This file holds
what worked and what the user rejected, so the next villager can be made the same way and match her.
Read it before starting another character in this style. The work log has the details of each step
(WORKLOG.md, the entries of 2026-12-07 headed "Fumi ...").

## The pipeline at a glance

1. **Design picture.** The character's concept sheet (build/concepts/villagers/<id>.png: front,
   three-quarter, back) and the front view alone (build/concepts/villagers/views/<id>_front.png).
2. **Image to 3D: the user's step.** The user runs Pixal3D / TRELLIS.2 on their own ComfyUI from the
   front picture. That model is **not** on the agents' allowed list (Qwen-Image-Edit-2509, SD 1.5,
   M_Pixel), so an agent never runs it. Using it is the user's decision. Its output goes in
   build/<id>_trellis/raw.glb (git-ignored).
3. **Fix in Blender.** `tools/blender/pixal3d_fix/orig.py` (headless Blender 5.3):
   `"/c/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python tools/blender/pixal3d_fix/orig.py -- build/fumi_trellis/raw.glb build/fumi_fix build/fumi_orig`.
   It needs label2.py's labels (arms 1 / 2, feet 3 / 4) in the work folder.
4. **Render.** `tools/chibi3d_preview.gd` renders the sprites through the game's camera (with a window,
   so through tools/hidden_run.sh).
5. **Fix the eyes.** `tools/fumi_eyes_up.py` moves the irises up 1 px in the front pictures.
6. **Install.** Copy the files to art/sprites/villager/<id>/..., note them in art/sprites/PROVENANCE.json,
   and check them in game.

## Fixing the scan (orig.py): keep the scan's own look

- **Keep the model's own shape and painted texture.** Re-painting it in flat part colours and reshaping
  the hair failed every check: flat colour shows the scan's lumps, specks and seams. The user asked to go
  back to "the model as it came". Change only what the concept needs.
- **Weld the seams first.** The scan comes cut along its texture seams. Fumi had 128 910 open edges,
  welded to 150. Without that, decimation opens dark cracks.
- **Remake what the scan gets wrong as simple shapes.** For Fumi: the bun as a round ellipsoid on the
  crown, leaning back 25 degrees. A broad red band at its foot, tilted 40 degrees, high at the front and
  low at the back, measured off the concept's three-quarter and back views (level, it read crooked). A
  five-petal flower pushed out until no petal is inside the hair. Set an added part just outside the
  ink shell, or the game's outline breaks it into dashes.
- **Split the limbs for the walk.** Use label2.py's groups (arm_L / arm_R / leg_L / leg_R; an `upper`
  node for the bob).
- **Check likeness pixel by pixel, not by eye.** Line the render up with the concept on the eyes, then
  count the hair and skin pixels that differ. Fumi's model: 3.0 % (the re-painted try was 6-11 %). This
  is the user's rule (AGENTS.md).

## Rendering the sprites (chibi3d_preview.gd)

- Settings: orthographic camera, pitch 30, yaw 45 (data/camera.json lens "medium"), 96 x 128,
  `--ortho=2.55 --aim=1.26`. Two-tone light from the picture's upper left, a one-pixel ink outline
  (48, 26, 32).
- **Turn the model about the middle of its feet.** Turned about its origin, the back view stood 10 px
  higher than the front.
- Ways used: the front picture is the "down" way (18 degrees toward the camera), the back picture is the
  "left" way. The game flips them for right and up.
- **Move the renders down 1 px.** Fumi is then 121 px tall (Sayo 124, Tome 128), centred on x 48, her
  lowest foot pixel on row 126-127 like the drawn villagers.
- Command:
  `bash tools/hidden_run.sh --path . --script res://tools/chibi3d_preview.gd -- --glb=build/fumi_orig/fumi.glb --out=shots/orig --ortho=2.55 --aim=1.26`
  (add `--pose=bathe` or `--pose=towel`).
- **Make the walk bob exactly one screen pixel.** The face then lands on the same pixels one row up,
  and stays identical in every frame (0 px differ after the bob).

## Eyes

- **Move the irises up 1 px.** From the game's camera above, the scan's irises sit at the bottom of each
  eye and she seemed to look at the ground. 2 px squashed the right eye into its lid.
- **Edit the sprite pixels, not the texture.** Editing the texture caught the iris rim and hair texels,
  leaving a ghost ring and specks.
- **Run tools/fumi_eyes_up.py on every front picture you render.**
  - `--ref=<the installed idle>` matches the face up to 40 rows away.
  - `--find` finds the eyes at another size, as runs of touching white and iris pixels.
  - For another character, read its eye boxes off its own idle picture first (EYES at the top of the
    script).

## The bathe pose (sat in a tub): what the user settled on

Rendered by `--pose=bathe`. The user went back and forth on this; the current state is what they kept.

- **Head at its standing size.** "Smaller" meant the body. Shrinking the whole figure to 80/70/60 % was
  wrong.
- **Body at 0.8 of the first size** (BODY_SCALE). The shape is the one the user picked from a screenshot:
  - a neck (radius 0.11, its foot flaring 1.6 into the shoulders);
  - a flat sloping shoulder cap (half-width 0.42, half-height 0.2, set 0.38 under the chin), its round
    foot over the water;
  - a chest of two rounds (radius 0.15, 0.15 apart, 0.33 under the chin, 0.21 forward).
- **The body shapes the user rejected:**
  - one round dome straight under the chin: "a thick neck and big arms";
  - a straight cylinder body under the cap: "a bodybuilder";
  - a long slim neck: "a long-necked ghost".
- **Smooth skin, nothing that reads as muscles.**
  - Shade the skin with SKIN_SHADER, in tones read off her own face: a lit core (252, 213, 180), a warm
    shade, pinker toward the edges, a faint chin shadow.
  - Seams where shapes meet read as muscles. Bend the light of an added round toward the part beside it
    (`soften`: 0.6 on the neck, 0.3 on the chest). Find a stripe's source by rendering with one part
    hidden at a time.
- **Towel on the head**, not on the bun: in front of it, toward the forehead (z 0.34), tilted 16 degrees
  with the head.
- **Where she meets the water:**
  - no black: the outline in the rows over the surface turns water teal (3f7f7c);
  - the skin there leans toward the water (8cc6bf, 40 % at the water);
  - the shoulders' side outline fades to teal from under the chin;
  - only the body's dark pixels lean blue (52, 84, 120). The head is not in the water.
- **No water strip drawn under a bather.** The picture ends at the surface (row 120) and the bath's own
  water shows below. FigureArt._bathe does the same for every code-drawn bather now.
- On the sento's bath map a villager's key ends in `:towel`, so a bathe picture goes in twice:
  `bathe/0.png` and `bathe/0/towel.png`.

## Outfits other than the scanned one

- **Simple shapes on a scanned head do not match the scan.** The user's verdict on the towel body built
  from capsules: "not consistent with the clothed model". The scan's painted texture and soft lumpy
  forms cannot be faked with clean rounds.
- **Make another outfit the way the first one was made:**
  1. Edit the design picture with Qwen-Image-Edit-2509 (`tools/comfy_design_edit.py`: same face, hair and
     proportions, only the clothes changed). The user approves it.
  2. The user runs image-to-3D on it.
  3. Keep the approved head and graft the new body onto it in Blender, so the face never changes.
  4. Split the limbs again, and render.
- Small changes on top of a scan (a towel on the head, the bath's shoulders) can be simple shapes when
  they are shaded in the scan's own tones and checked up close.

## Checks before showing the user any picture

- **Facing sheet with the flips applied:** down faces lower left (front), right faces lower right (front
  flipped), left faces upper left (back), up faces upper right (back flipped).
- **Faces zoomed (8-14x) in every frame:** the same eyes, nose and mouth, nothing stray.
- **Foot line measured** (`getbbox()`): the same bottom row front and back, and the same as the
  character's other outfits.
- **Size against the other villagers:** head widths at rows 40-60 (Fumi 53 px, Genzo 56, Tome 59,
  Sayo 62).
- **In game:** for the bath,
  `--demo --map=sento_bath@start --day=2 --weather=sunny --time=19:50 --flags=married_<id>,spouse=<id>`;
  `--time=19:27` shows the walk there in a towel.
- **When the user says "like the picture":** shrink their screenshot back onto the sprite's pixels, line
  it up (the head rows should differ by 0 px), and count what differs per region.

## Rules that apply throughout

- **No windows on the user's screen.** Windowed renders go through tools/hidden_run.sh.
- **ComfyUI:** only queue our own jobs. Never touch the user's jobs, and never restart ComfyUI.
- **No downloads:** no models or programs.
- **Clean room:** the designs and every number here are ours.
