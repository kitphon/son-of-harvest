# 3D chibi villagers: what we learned making Fumi

Fumi is the first villager whose sprites come from a 3D model instead of a drawing. This file holds
what worked and what the user rejected, so the next villager can be made the same way and match her.
Read it before starting another character in this style. The work log has the details of each step
(WORKLOG.md, the entries of 2026-12-07 headed "Fumi ...").

## The pipeline at a glance

1. **Design picture.** The character's concept sheet (build/concepts/villagers/<id>.png: front,
   three-quarter, back) and the front view alone (build/concepts/villagers/views/<id>_front.png).
2. **Image to 3D: the agent runs it.** Pixal3D / TRELLIS.2 is not on the general allowed list
   (Qwen-Image-Edit-2509, SD 1.5, M_Pixel), but the user chose it for these models, and the agent runs
   it on the user's ComfyUI itself (do not hand this step to the user):
   - upload the front picture (`comfy_batch.upload`, named `hs_<id>_..._front.png`);
   - open http://127.0.0.1:8188 in the app's built-in browser, load the user's saved workflow
     `workflows/The_frizzy1_image-to-3d-ultimate-12gb_v2.0.0.json` (fetched from `/api/userdata/`)
     with `app.loadGraphData`, the LoadImage node set to the picture and the texture size 2048;
   - `app.graphToPrompt()`, node 55's `filename_prefix` set to `3d/harvest_son/<name>`, and POST it to
     `/api/prompt` only when `/api/queue` is empty. The user's workflow file is never changed.
   - About 3-4 minutes on the 8 GB card. The .glb lands in ComfyUI's `output/3d/harvest_son/`; copy it
     to build/<id>_trellis/raw.glb (git-ignored).
3. **Fix in Blender.** `tools/blender/pixal3d_fix/orig.py` (headless Blender 5.3):
   `"/c/Blender Foundation/Blender 5.3/blender.exe" -b --factory-startup --python tools/blender/pixal3d_fix/orig.py -- build/fumi_trellis/raw.glb build/fumi_fix build/fumi_orig`.
   It needs label2.py's labels (arms 1 / 2, feet 3 / 4) in the work folder.
4. **Render.** `tools/chibi3d_preview.gd` renders the sprites through the game's camera (with a window,
   so through tools/hidden_run.sh).
5. **Fix the eyes.** `tools/fumi_eyes_up.py` moves the irises up 1 px in the front pictures.
6. **Install.** Copy the files to art/sprites/villager/<id>/..., note them in art/sprites/PROVENANCE.json,
   and check them in game.

## Any other villager: scan.py and villager3d_px.py (Sayo, the second)

- `tools/blender/pixal3d_fix/scan.py` fixes any villager's scan without labels of its own:
  ```
  YAW=-24 BODY_HALF=0.36 ARM_BOT=0.55 ARM_TOP=1.22 FEET_TOP=0.16 HEM_COLOUR=0.922,0.541,0.639 \
    blender -b --factory-startup --python tools/blender/pixal3d_fix/scan.py -- build/sayo_trellis/raw.glb build/sayo3d sayo 2.484
  ```
  - The last argument is the height: Fumi's 2.385 is 121 px. Size it to the drawn villager's own
    height (Sayo 124 px: 2.484).
  - Read BODY_HALF, ARM_BOT, ARM_TOP and FEET_TOP off its printed width profile and the HD views. Then
    check `parts_front.png` / `parts_side.png` (each part in its own colour).
  - The arms are the faces out past BODY_HALF that are not hair-dark. Long hair hangs beside the sleeves.
  - The feet are the faces under FEET_TOP that are not the hem's colour (HEM_COLOUR, stored sRGB). The
    caps over the cut holes take that colour too: a test colour showed as streaks in the walk.
  - Centre it on its body (z 0.3-0.6), not its whole box. A flower on one side moved the middle, and the
    feet and arms split unevenly.
- **Hair: keep the scan's own colour and shading (the user, 2026-12-07).** Sayo's pictures are back to
  the scan's colours as it came (commit 27a19d3). The flat recolour below lost the hair's layers: the
  front locks no longer read apart from the hair behind them. HAIR_GAIN / HAIR_EVEN and `--soft-*` are
  kept in the tools, unused, as a record of what was tried. A future tint must keep the scan's own light
  and dark between the locks.
- **Tried and undone: one smooth brown, lit as a round head (Sayo, three rounds with the user).**
  - **HAIR_GAIN=r,g,b and HAIR_EVEN=0.** Pixal3D painted Sayo's hair near black, unevenly, with a
    lighter sheen and dark seams between the strands. Every hair texel now takes one brown: the hair's
    median times the gain. Sayo: 2.44,3.04,3.56 gives (85, 52, 50) against the design's (88, 54, 52).
  - **Which faces are hair:** every stretch of brown faces up to 0.45 (red not under blue, so not the
    navy obi), above the knees (not the sandals' soles), and not inside the face's skin area (the eyes,
    brows and lids, which are left untouched). Leave out the sheen and it stays a lighter patch. The
    mask is drawn in UV space and grown 2 texels over the seams' dark texels, never into the eyes.
  - **What failed, in order:**
    1. Scaling each texel brought out blotches, some of them pink.
    2. Keeping part of the light and dark (0.35, then 0.1) kept the painted seam lines.
  - **The light:** `tools/chibi3d_preview.gd --soft-key=<the brown, stored sRGB> --soft=0.4
    --soft-head=1.85,0.6,0.65,0.6`. Texels of that brown are lit as a smooth round head (the normal runs
    from the head's middle out), shaded gradually. Under the game's hard two-tone light the scan's own
    normals left a patch of shade in the dent the flower sits in.
    - Smoothing the normals along the mesh, even 100 times, does not span that dent.
    - Averaging them within a radius reaches the shell's inner layers and turns to noise.
    - The face and the clothes keep the same light as Fumi's.
- **Turn the scan back if it faces wrong (YAW).** Pixal3D turned Sayo about 25 degrees. Her "down"
  picture then looked straight at the viewer, and her back showed too much face. Test angles beside
  Fumi's pictures. Level sleeves (their pivots' y equal) gave the angle: -24.
- **Move each way down to the foot line on its own**, with `python -I tools/villager3d_px.py shots/<id>3d
  build/<id>3d/px --front-down=N --back-down=M`. Sayo's front stood 3 px higher than her back, because of
  the sandals' long soles. Keep every walk frame inside row 127.
  - The same script clears the scan's lone paint flecks on the face's skin (one on Sayo's cheek). Use
    `--keep` for a design with freckles, like Fumi's.
- **Arms held in: `--arms-in=deg`** (tools/chibi3d_preview.gd) turns both arm pivots toward the body at
  the shoulder in every pose. Sayo's scan held them out too far (the user): 20 degrees, compared beside
  8, 14 and 26 (26 laid the sleeves over the apron). Her model is rebuilt with scan.py as of 27a19d3
  (`git show 27a19d3:tools/blender/pixal3d_fix/scan.py`), which without `--arms-in` gives her installed
  pictures back to the pixel; the later `cloth_hue` rule moves her red-brown sandals' faces, so don't
  rebuild her with the new one.
- **A softer walk: `--gait=hem,sway,hair,step,lift,arm`** (tools/chibi3d_preview.gd; the user: Sayo's walk
  looked odd). The old walk slid the feet 0.09 and swung the arms 18 degrees with the body still, so she
  seemed to glide on the ground. Sayo's: `--gait=0.08,1,0.05,0.07,0.025,9 --gait-y=0.15,0.45,1.12,1.24`:
  - the hem over each leg swings with it (the body mesh bent in the vertex shader below `gait-y`'s hip,
    0.45: from 0.95 it bent the apron and opened pinholes by it);
  - the sway onto the standing foot moves the whole body over the feet across the picture by whole pixels
    (1), so the face is the same picture, moved; bending the body for it opened dark specks between the
    body and the sleeves;
  - long dark hair below the neck swings a little after it (0.05);
  - steps 0.07, lift 0.025, arms 9 degrees. Longer steps (0.12-0.16) showed the feet's tops, which the
    scan painted in the kimono's pattern: `--feet-white=<hem colour>` paints that colour on the feet as
    the design's white tabi.
  - Sayo's steps then a little longer at the user's word: 0.10, lift 0.03.
  - **The sandals' colours (the user: the sandal's edge read pink, it should be brown):** the scan painted
    the feet in the kimono's pinks. `--sole=height,r,g,b` draws every foot below that height (0.09) in the
    sole's brown, `--feet-white` sorts the pinks over it: deep reds (red over green by 0.42) the thong in
    the design's red, the rest the tabi's white. `--tabi-top=0.13` paints the bits of the feet the scan
    joined to the hem's foot the same way.
  - `tools/villager3d_px.py --specks` clears lone near-black pinholes below the face.
  - **Eight walk frames (`--frames=8`, both tools; the user: four looked jerky).** At 3 cells a second
    four pictures changed only 6 times a second, each a big jump (the step, the 1 px sway, the bob at
    once). Eight change 12 times a second over the same two steps; the game picks eight for a villager
    whose files have `walk/7` (Villagers.walk_frames), four for the rest.
  - `--specks` also clears a lone coloured dot on white cloth (the apron, the tabi).
  - **The shader works in linear colour** (`source_color`): a colour written in it is linear, not sRGB.
    The thong was written as (0.9, 0.33, 0.4) and came out a light pink; the design's (237, 94, 111) is
    (0.85, 0.11, 0.16) linear. The feet's near-black (the thong's shadow) read as a dark stripe across a
    stepping foot (the user): painted as the tabi in shade. `--hem-inside=h` paints the body's near-black
    below h (the kimono's inside) in a shade of the hem.
  - **The thong drawn, not taken from the scan (`--thong=to,from,lift,dir`).** In the design's red the
    scan's thong was scattered red dots and read as a mess (the user, a before / after of every frame).
    Now the whole foot over the sole is the tabi's white and the straps are drawn on it as a red band
    across the foot, between `from` and `to` of its length from the heel (Sayo and Fumi: 0.62-0.85),
    above `lift` over the sole, in every frame the same. `dir` 1: the toes point +z in the model. A V drawn
    from the toe post back was lost under the hem (only the toes show); the band reads like the design's
    front view.
  - **In the end the user chose the first light pink back (`--thong-pink`)**: over the sole the feet's
    deep reds and their near-black in the light pink they first had (0.9, 0.33, 0.4 taken as linear),
    the rest the tabi's white; no dark stripe. Sayo and Fumi use it; `--thong` stays as an option.
  - **Fumi: no pink against the sole (villager3d_px.py `--pink-off-sole=104`)**: the pink pixels
    touching the sole's brown read as pink showing through her shoes (the user); they take the tabi's
    white, the pink band over the foot kept (the user: not the whole pattern white).
  - **Fumi and Haru the same (the user).** Fumi: `--frames=8 --gait=0.08,1,0.05,0.10,0.03,9
    --gait-y=0.15,0.45,1.12,1.24 --feet-white=0.6,0.4,0.7 --sole=0.09,0.33,0.2,0.18 --tabi-top=0.13`, then
    `villager3d_px.py --front-down=1 --back-down=1 --keep --frames=8 --specks --tidy-feet=112` and
    `tools/fumi_eyes_up.py --ref=<the front idle as made>` on the front pictures (it now finds the face
    moved across by the sway too). Her towel walk from build/fumi_towel/fumi_towel.glb the same with no
    hem swing (`--gait=0,1,0,...`); the game takes eight for the towel when `walk/7/towel.png` is there
    (Villagers.walk_frames(id, towel)). Haru: `--gait-y=0.24,0.6,1.12,1.24` (no apron; the hem from her
    socks), no feet paints (her design's straw sandals came out right). The long hair's lag spares a
    dark green (Haru's kimono's shade read as hair).
  - `--tidy-feet=ROW` cuts ragged spurs under the feet (a run of one or two colour pixels with nothing
    under it, again until none is left), drops the ink left touching nothing and inks the new edge (the
    user: stray pixels behind Sayo's sandals in the back walk; Sayo: 112).
  - Without `--gait` the old walk (Fumi's and Haru's pictures).
- **Haru, the third (2026-12-07).** The same steps with:
  ```
  YAW=-6 BODY_HALF=0.36 ARM_BOT=0.55 ARM_TOP=1.22 FEET_TOP=0.24 HEM_COLOUR=0.45,0.6,0.32 FEET_CAP=0.93,0.91,0.9     blender -b --factory-startup --python tools/blender/pixal3d_fix/scan.py -- build/haru_trellis/raw.glb build/haru3d haru 2.50
  ```
  - Paint out anything beside the figure in the design before the scan (a plant at Haru's right edge:
    build/haru3d/haru_front_clean.png).
  - YAW from the sleeves' pivots: their y 0.13 / 0.03 at 0, level at -6.
  - **A sleeve's shaded inside goes with the sleeve.** The hair test (dark faces stay on the body) also
    kept the sleeves' dark green insides on the body; in the walk they showed as a dark patch where the
    sleeve swung off. scan.py now leaves a dark face with the arm when it is in the clothes' own hue
    (`cloth_hue`: its colour off grey, by brightness, points the hem's way; or its raw colour lies along
    the hem's).
  - **Cut the feet through the socks, not at the hem.** Cut at 0.2, the body's cap showed green on the
    socks; at 0.3, the hem's dark underside went with the feet as a dark strip. At 0.24, with the caps
    there in the socks' white (`FEET_CAP`), no seam shows. The hem's dark underside also stays on the
    body by `cloth_hue`.
  - No foot shift: front and back both stood on row 125. Her face is the same in every frame (0 px).
  - **Her arms turned in 20 degrees (`--arms-in=20`, the user: held out too far)**, as Sayo's, picked from
    12 / 20 / 28. Turning them in left scraps of the sleeves' insides by the hands: `villager3d_px.py
    --islands` clears bits standing apart from the figure (up to 12 pixels) and colour scraps held only by
    the ink round them (up to 3), then the ink left touching nothing.
  - **Her feet modelled, not the scan's (`--feet-model`, the user: the feet a mess).** What was tried, in
    order, and turned down by the user:
    1. the scan's feet painted flat by their shape (`--sandal`, `--sandal-v`: sock, toes, strap, sole by
       height and place along the foot): still patchy, the strap not the design's V;
    2. the feet drawn in 2D over the render, first by rules on each foot's own pixels (`--foot-marks` gives
       the masks), then from a hand-made pixel picture of a foot: the strap read wrong, the shape boxy,
       and a picture drawn facing the viewer did not turn with her (the facing must come from 3D);
    3. modelled feet with the strap's ends in the air (a broken strap), then too thick, then over the
       sole's rim, then standing up the far edge of the foot by the hem (seen from her left, no strap may
       show on the far corner).
    Kept: in place of each scan foot (hidden; its box gives the size) an oval sole (0.045 high), a
    half-dome of sock over the heel and instep and the ankle up under the hem, a lower half-dome of bare
    toes at the front, and a strap 0.03 thick from the toe post: on the near side (+x) an arch down to
    the sole's top inside its rim, on the far side over the instep and into the sock. Built after the
    figure is centred on the scan's feet (built before, it moved the whole picture). The body's own bits
    of the feet below 0.24 that are not the hem's green are left out. The user: "acceptable".
- **Shino, the fourth (2026-12-08).** The same steps (build/shino3d/run.sh) with:
  - `YAW=12`: at 0 her left eye sat on the face's edge under the bangs and the front read one-eyed; 18
    and 24 looked straight at the viewer (wrong for down); 12 shows both eyes, facing lower left.
  - Height 2.36, not 2.50: her bun stood out of the picture's top (2.40 still cut it on row 0); her
    head is 53 px wide against Haru's 57. Feet on row 125: `--front-down=2 --back-down=1`.
  - `--arms-in=20` from the start. Only the sleeves' ends and the hands split off as the arms.
  - `--body-warm=0.3,1.0,<navy>`: the scan's skin-brown on the body under the sleeves showed by her hand
    as the arm swung; warm texels there take the kimono's navy.
  - The hands (the user: a mess, then: take the blue off them): `--hands-flat=<skin>,<skin>` paints the
    arms' skin and the design's indigo-dyed fingertips one skin colour (the face's, (250, 196, 177));
    `villager3d_px.py --blue-in-skin=80` turns the blue pixels left inside a hand (three or four skin
    neighbours) to skin.
  - Redone 2026-12-09 from the source picture (the user: take the blue off the hands in the design
    itself, then arms at her sides like someone standing normally, then Pixal3D again). Turning the
    old scan's arms in further at render time sank the sleeves into the body from about 35 degrees.
    - The design edited twice with Qwen-Image-Edit-2509 (tools/comfy_design_edit.py): the indigo off
      the fingers, then the arms hanging straight at her sides with a little gap from the body (the gap
      keeps the arms apart from the body in the scan). Pixal3D on that view (raw_armsdown.glb). A second
      run with other sampler seeds made a taller bun that would not fit and lost its shape when pulled
      in; the first was kept.
    - scan.py `BODY_HALF=0.29 ARM_BOT=0.45` (the arms now lie close to the body and reach lower),
      `YAW=30` (lower left), and two new steps: `HEAD_TILT=10,1.25` (the head turned back about the neck,
      eased in over the 0.12 below it: the fringe hid her eyes from the game's high camera) and
      `BUN=cx,cy,cz,r,hx,hy,hz,s,dx,dy,dz` (a bun shrunk about a point by s and moved: her round bun stood
      out behind, two heads from behind and past the picture's side; 0.7 about its own middle and moved
      up and forward onto the head kept it round).
    - Rendered `--arms-in=0 --aim=1.32` (the bun inside the top, the feet on row 126);
      `villager3d_px.py --back-down=-1` (a negative value lifts) and `--obi-blue=60-100,2672c8,93` (the
      scan's teal obi in the blue of the set before, shaded by each pixel's blue).
    - The eyes: the design's look inward (the whites on the outer sides), so the scan's read uneven to
      the user. Drawn eyes were tried (`--eyes`, with `--smile` / a drawn mouth): a big dark pair read as
      "dazed"; of four (the scan's, that pair, two with whites on one side) the user picked the scan's
      own. `--eyes` and `--smile` stay in the tool, unused.
    - Then (the user: the eye pixels look odd and messy) the cause found in the render: one sample a
      pixel at 96 x 128, nearest texel, so each eye pixel took whichever texel it hit, often a mixed one
      from the texture's soft eye edges (grey, lilac, brown), different every frame. Eyes rounded by
      pixel, drawn ones and a hand-cleaned pair were all turned down; a third Pixal3D run (other seeds)
      grew the same bun behind. `chibi3d_preview.gd --ss=4` renders four times larger and keeps each
      4 x 4 block's commonest colour (colours alike to 5 bits a channel counted together): the eyes come
      out crisp and steady, picked by the user over the new model. Its cost: the scan's thin mouth line
      mostly drops to a dot. Use `--ss=4` for the next villagers.
    - Her near hand came out navy (the user: blue hands): in the arms-down scan it stays with the body,
      not the arm, and `--body-warm` in the kimono's navy (needed for the arms-out scan) painted it. Now
      `--body-warm=0.3,0.8,<skin>`: the body's warm texels up to 0.8 in the hands' skin colour (up to 1.0
      it took the obi's brown cord too).
    - 2026-12-09, the rest of the user's fixes (the recipe in PROVENANCE.json):
      - Facing: at `YAW=30` her front picture faced lower right, so every facing in the game was wrong
        (the user). `YAW=8` faces lower left like Fumi's; the BUN point and move turned with it. Always
        put a new villager's facing sheet beside Fumi's before showing it.
      - Feet: the scan's were chipped and had navy hem bits between them. Modelled sandals
        (`--feet-model`) in her design's colours, new `--feet-colours=sock,toes,strap,sole` (bare feet:
        sock and toes both skin), `--hem-blue` (the body's navy below tabi_top kept as the hem; Haru's
        green was always kept), `--ankle=0.22` (higher, it showed through the hem as skin). Height
        2.30 and `--aim=1.25` so the sandals fit above row 128 and the bun below row 0.
      - A brown dot in her back hair (a speck of scalp): `villager3d_px.py --hair-dots=20-64`, back
        pictures only (in front the eyes' highlights are such dots).
      - A brown cord loop the model made up on her back above the obi. Painting it navy in the pixels
        left a flat patch (and the back of the obi, a short strip in the render, then looked flat: the
        user); a band of obi painted all round the body (`--obi-wrap`) was "worse". Kept: scan.py
        `CUT=xlo,xhi,ylo,yhi,zlo,zhi` cuts the lump off the mesh (+y is her back in scan.py's space; the
        cloth under it stays, no hole); the dark shadow painted under it is keyed magenta by
        `chibi3d_preview.gd --patch=box,1,0,1,lum` and filled from the navy cloth round it by
        `villager3d_px.py --fill-key`; `--obi-gaps=78-86` mends the obi's top edge where the loop's foot
        notched it. `--knot`, `--obi-wrap` and `--back-brown` (painting the loop out) stay in the tools,
        unused.
      - Eyes, at the 1-2 pixel level the user asked for: `--eye-shine=48-60` puts a two-pixel catch-light
        in each eye's black, a pixel in from its upper left. Taking the grey mark over the right eye off
        (`--brow-off`) and the eyes' outer white rims (`--eye-rims`) were undone by the user; both stay
        in the tool, unused.
      - The hem's one-pixel jags in the walk: `--hem-jags=94-112` cuts a bump one or two rows long back
        to the rows round it and inks the new edge.
      - Mouth: `--mouth-smile=57-63,d06562` turns the scan's two dots into a level two-pixel line in
        Sayo's rosy red. A four-pixel curve with the corners up smiled too much, and still did faded
        twice; the scan's near-black read out of place beside Sayo's and Haru's rosy mouths (the user).
- Measuring likeness against a scan:
  - Render flat colours with Workbench (light FLAT, colour TEXTURE). Find the design's view by
    sweeping yaw and pitch.
  - Scale by the figure's height. The eyes' spacing shrinks when the head is turned.
  - Find the design's background by flood fill from the corners; a colour test cut out its white apron.
  - Sayo, head only (hair and skin, the best view -15 degrees): 39.7 % differ. Most of it is the scan's
    turn against the design's camera and its fuller, darker hair. The scan is kept as it came, as Fumi's
    was.
- **Haru redone (2026-12-10, build/haru3d_new/run.sh).** Her first scan's arms stood out; the design was
  edited with the arms down (tools/comfy_design_edit.py) and scanned again, and that model read as a boy
  (the user): near-black hair in a high ponytail, the braid gone. **Cross-check every model against its
  design before anything else (AGENTS.md).** The cause was the input: from the front her braid hung
  behind her, so the image-to-3D run guessed the back. Editing the design to bring the braid forward over
  her shoulder fixed it; of two seeds the user picked the second (build/haru_trellis/raw_braid2.glb).
  - **YAW belongs to the model, not the villager.** +15 suited the arms-down scan; the braid scan turned
    by +15 faced lower right (the user). -12 looked like Fumi by eye but measured 38 degrees; -1 gives 25.
  - **Measure the face's turn, don't judge it.** The down picture should turn the face 27 degrees off the
    viewer (chibi3d_preview.gd WAYS: down 18, front 45, right 72). From the front, down and right renders
    take the eyes' centres (the iris's dark pixels, not the ink) and fit sep = s cos(e + way) to the three
    spacings: the down picture turns 27 - e. Measured 2026-12-10: Fumi 24, Sayo 29, Shino 31, Haru 38 at
    YAW -12 (re-turned to -1: 25). About +-3 degrees from a half pixel of spacing.
  - `HEAD_TILT=10,1.40`, height 2.42, and `BUN=` (in post-YAW space: for yaw t a point (x, y) lands on
    (x cos t - y sin t, x sin t + y cos t)) pulls the small knot at the back of her head in; turn its points
    with the YAW when the YAW changes (at -1: 0.0127,0.7249,2.0,0.19,0.0076,0.4353,2.0,0.35,-0.0028,-0.16,0).
  - Env vars for scan.py passed in a variable go through `env $EXTRA blender ...`; a bare `$EXTRA cmd`
    is read as the command and fails without a word, leaving the old model in place.
  - Rendered at `--ss=4` as Shino: crisp eyes, which here already look the way she faces (no pupil moves).
    `--front-down=1 --back-down=0` at YAW -1. Her mouth is two rosy corner dots in the one-sample render
    and the 4x vote drops them: `--mouth-between=<that render>,48-56` draws a two-pixel mouth in d06562
    under their middle (as Shino's).
  - villager3d_px.py `--hair-teal=0-60` (teal glints in the back hair to their row's neighbours),
    `--eye-shine=40-56,24-64` (the columns keep the catch-light off the hair's edge), `--cheek-bumps=36-52`
    (a one-pixel nub of cheek at eye level on the face's left edge drawn in, the user).
  - Left as scanned: her hair near-black where the design is brown, no obi bow at the back.
- **Catch-lights for Fumi and Sayo (2026-12-10, the user).** Their pictures came from older steps, so
  the light goes into the finished PNGs: `tools/face_fix_files.py --shine --rows=A-B --cols=X0-X1
  [--dark=HEX]` (villager3d_px.eye_shine, run once). Fumi's irises are dark brown: `--dark=30`; rows 54-70, cols 28-56,
  her bathe pictures rows 90-99, cols 26-52. Sayo: cols 31-59 and the rows from the eyes' top (46-58 on
  idle, walk 0 and 4, else 45-57): a row higher, her hair fills the gap between the eyes and the two eyes
  are not told apart.
- **Fumi's mouth in the others' colour (2026-12-10, the user).** Her scan's mouth is two dark dots three
  apart, which read as a closed smile. A two-pixel line in their place (`--mouth`, mouth_line) lost the
  smile (the user); kept: the dots where they are, drawn in d06562 (`tools/face_fix_files.py
  --mouth-dots --rows=62-72`, bathe 96-104; villager3d_px.mouth_dots), picked over a rosy U.
- **Mio, the fifth (2026-12-10, build/mio3d/run.sh).**
  - **Nothing held in the hands.** Her design holds a bamboo pole; a thing in one hand changes hands when
    the picture is flipped for facing right. The design was edited first (tools/comfy_design_edit.py): the
    pole out, the arms at her sides (views/mio_front_armsdown_1876863111.png).
  - **Hair hidden from the front comes out wrong, seed after seed.** Five Pixal3D runs (seeds +0 to
    +4004, build/mio_trellis/regen.py with `OFF` for the numbering) all tied her hair in a tall plume
    standing off the back of the head; the design has a round bun on the crown and the tail down her
    back. The user picked model 1 (face and hair best from the front and back) and the side view fixed:
    scan.py `CUT` (the plume, two boxes), `CUT_STRAYS=ymin,zmin,maxfaces` (the islands the cut leaves),
    `ADD_BUN=cx,cy,cz,rx,ry,rz,lean` (a round bun in the crown's median hair colour, leaning back) and
    `BUN_BAND=r,g,b` (its navy tie).
  - **Positions after scan.py do not scale with the height.** It centres the figure on the z 0.3-0.6
    slice in world units, so at another height the plume and the bun sit elsewhere: at 2.66 a box from
    2.42 cut a hole in the back of her head. Probe the `centred on the body by` line at the new height and
    map: p_H = (p + mid) * H / H0 - mid_H; a YAW turns them about z before the centring too.
  - **Face too fat and a boy's (the user):** `FACE_SLIM=zlo,zhi,s[,ymax]` narrows the front of the head
    from nothing at the eyes (1.86) to 0.84 at the chin (1.52). Shown beside it and turned down: the head
    1.12 bigger about the neck (`HEAD_SCALE=s,neck_z`, her head 0.33 of her height against the design's
    0.38; it needs `--ortho=2.72 --aim=1.33` to fit) and that with the arms in 15 degrees.
  - Height 2.60 (head 49 px wide at 2.66 put the bun on row 0 while walking); YAW 6: the down picture's
    face 26.5 degrees off the viewer. Feet on row 126 with no shift.
  - Her scan's mouth is one dark dot three rows under the nose in the one-sample render, which the 4x vote
    drops: villager3d_px.py `--mouth-dot=<1x renders>,A-B,X0-X1` draws the two-pixel d06562 mouth there.
    `--eye-shine=41-53,30-49`: the columns and rows keep the light off the hair beside her eyes.
  - Left as scanned: near-black hair (the design's is dark brown), a duller mustard obi.
  - **Her face redrawn (the user: lacking cuteness, still a boy's).** The scan's small eyes with whites to
    the side (a sidelong look), the thick black brow bar and the flat mouth were what read as a boy. Drawn
    over the front pictures by tools/mio_face.py: the face once in the idle picture's places, moved onto
    each frame by its near catch-light; the old marks filled from the skin either side in the row. Eyes
    4 x 7 and 5 x 7, dark with a brown lower third, a catch-light and a second small one (`--shine2`), a
    lash flick; a 1-pixel brown brow; two rosy smiling dots (`--mouth=dots`, picked over a U smile).
  - **Her legs and feet, redone from a new body (the user: crooked legs, "a devil's foot", skin through
    the cuffs, an arm cut off; patching the pixels made it worse: "gen again and keep the head").**
    - The design edited twice more: the legs straight and parallel (views/mio_front_legs_32259153.png),
      then the sleeves shorter with the wrists and hands clear and the arms a little off the body
      (views/mio_front_hands_1367329394.png). The wide sleeves hid her hands: from the game's camera
      above, a hand 0.14 under its sleeve still read as a stub.
    - **Check the raw model before anything else:** tools/blender/pixal3d_fix/legcheck3d.py measures
      the legs (bend off a straight line, lean, the two widths, the gap between them), the feet's sizes,
      the cuffs' heights, the bare shin against the cuff's middle and each hand's drop below its sleeve.
      Of eighteen Pixal3D runs (1-18) only model 14 passed; it gave the body.
    - **The head kept:** tools/blender/pixal3d_fix/graft.py puts model 1's head on model 14's body:
      the body turned to the head scan's obi, scaled and lined up by the chin, cut 0.02 under it, both
      textures kept (scan.py reads each face's colour from its own material). Model 1's CUT, ADD_BUN and
      FACE_SLIM still land where they did. YAW 9 (6 left the face at 23.7 degrees).
    - **Trousers are not a kimono hem:** scan.py kept every face in HEM_COLOUR's hue on the body below
      FEET_TOP (for a kimono's hem), so her trouser legs stood still while the feet stepped (the shins
      came through the cuffs) and the holes at her sandals were capped in navy. `FEET_HEM=0` turns it off.
    - **The walk:** chibi3d_preview.gd `--gait-side=0.04` with `--gait-y` from the cuff (0.24) has each
      trouser leg move fully with its foot, fading to nothing at the hip; at the default 0.22 the cuffs
      moved a fifth of the step and the shin showed as a stick.
    - **Her feet modelled** (`--feet-model`): the scan's black sandals turned into blobs of outline.
      `--foot-dims=w,l` (the scan's foot boxes held the whole shin), `--ankle-w`, `--heel-h` and
      `--heel-w` (a heel as wide as the ankle), `--foot-at` (the ankles under the cuffs' middles, read
      off the mesh's hem ring: the scan's foot boxes sat lopsided, so the shins came out of the cuffs'
      edges), `--no-strap-back` (from behind and above the strap's toe end showed past the narrow ankle
      as a brown stick between the legs). `--hand-drop` is there but unused (model 14's hands are clear).
    - **Measured, not looked at:** tools/leg_check.py over all 18 pictures (skin through the cloth, cuff
      notches, the bare shin's length, two shins run together, ankle and foot sizes, a pixel hanging under
      a sole); mio_edges.py `--only=hem,nubs` cleared the four frames' last notches and one pixel.
    - Left: the long hair down her back is model 14's, a darker mass than model 1's; the obi a browner
      mustard.
  - **Her arms longer** (the user: shorter than the others', 2026-12-11): her hands ended at row 90, the
    other villagers' at 96-99 (Sayo 96, Shino 99, Haru 99). `--arm-stretch=0.16,-0.38,0.06` moves each arm's
    mesh below 0.38 under the shoulder's pivot down 0.16, eased in over 0.06 (-0.32 to -0.38, the bare
    forearm, its thinnest part by the vertex count; first at -0.30 over 0.04 the ease began on the
    sleeve's bottom edge and smeared its grey-blue down the arm: the user saw the colours off): the bare forearm between the
    short sleeve and the hand longer, the sleeve and the hand as they were. Her hands now end at row 97.
    Every picture re-rendered (idle, walk, the action poses); the heads and feet pixel for pixel the same.
    One ink pixel put under the knuckle where the swinging hand met the trousers (walk 1-3 front); in the
    pole pose the free arm hangs nearer her side and the net hangs higher, off her feet.
  - **Her action poses** (the user: fishing and tool use not made yet): `chibi3d_preview.gd --pose=act`
    renders fish0/1, work0/1 and pole0/1 (Villagers.pose: the rod, her nets, the ferry pole), two frames
    each, front and back. The arms turn forward at the shoulders (ACT_ARMS; +z is her front, so a
    forward raise is a negative x turn; under about 60 degrees the camera, looking at her front, hardly
    shows it), the held thing is built and placed by the hands (each arm's lowest point): a bamboo rod
    out ahead and to her right with a line, a square of net hanging from both hands, the pole upright at
    her right side through her right hand (through the hands' middle it crossed her face). Brought
    forward, the arms uncovered the body's armpit cut, a grey-blue patch with dark marks from behind: a
    navy piece (JACKET, dark enough that its lit side matches the sleeve) covers it. Then
    `villager3d_px.py --act` and `mio_face.py --act` with the front moved 2 rows down only after the face
    (moved first, the old eyes showed under the new ones), `leg_check.py --act`.
  - **An arm from another model (the ferry pole, 2026-12-11).** Turning a standing arm far out at the
    shoulder bends it and tears the sleeve there (the user: "very messy"); a sleeve hanging under a raised
    arm has to be modelled. A design of the pose (the arm out holding the pole), Pixal3D, the head grafted
    as usual, then `tools/blender/pixal3d_fix/arm_swap.py` moves only that arm onto the approved model,
    lined up on the legs (a held pole pulls scan.py's centring aside), the scan's pole cut away;
    `--pole-arm` / `--pole-fist` render it, `--sleeve-rmin=-1 --sleeve-db=0` give its sleeve the jacket's
    navy. Her `stand` in the ferry moved to the stern's end so the pole goes into the water.
  - **Arms held out are modelled, never turned (2026-12-12, Mio's tl4 pictures).** The tl4 fish and pole frames
    went back to turning the standing arms and the user found the pole hand shapeless, the sleeve torn and the
    fishing wrong. Redone from a Pixal3D model of the pose design: `arm_swap.py` with `ALIGN` (line up on the
    trouser slice when a held pole sits in the leg parts) and `HELD=1` (the held thing cut by its colour). A
    two-hand grip in front of the body reads as a smudge at 96 x 128: the rod is held one-handed out to her
    side (`--fish-arm`, `--fish-dir`), its line one pixel (`tools/mio_line.py`).
  - **Her neck from behind (2026-12-11, the user: longer than from the front).** A grafted head's hair ends
    where graft.py cut it: from behind it hung as a strip narrower than the skull down to the body's collar,
    a neck. Pushing it out sideways stood a flap off her shoulders; a hair shape behind the neck read as a
    scarf. `tools/blender/pixal3d_fix/head_tilt.py` turns the head (and the bun) 8 degrees forward about the
    chin for the back pictures only (in front the face would bow): the skull sits on the shoulders, the
    head 2 px lower there. `tools/mio_back_touch.py` takes the jacket's navy specks along the join.
  - **The pole pictures' cloth by hand (tools/mio_act_touch.py).** Held out, the new arm uncovered the old
    armpit piece (hidden: `--pole-cap`) and the scan's flank: the side cut to one straight line, the obi
    carried round it along its own slope, the side a pixel in at the band and the jacket below it swelling
    out in a curve (cloth under a tied band, the user), the sleeve's underside straight to the armpit. From
    behind the arm is swung 35 degrees out (`--pole-arm`'s yaw).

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
  2. Run image-to-3D on it (step 2 above).
  3. Keep the approved head and graft the new body onto it in Blender, so the face never changes.
  4. Split the limbs again, and render.
- **How the graft is done (`tools/blender/pixal3d_fix/towel.py`, Fumi's towel body):**
  `blender -b --factory-startup --python tools/blender/pixal3d_fix/towel.py -- build/fumi_towel_trellis/raw.glb build/fumi_orig/fumi.glb build/fumi_towel`
  - Lay the new scan over the passed head by its head: the width across the ears gives the scale
    (Fumi 0.917), the ears' height and the face's front give the place.
  - Cut away the new scan's head over the chin and its hair-dark faces down the nape. Cut the passed
    model under the chin, and drop its old collar faces by colour (purple). Left in, they showed as a
    ragged ring round the neck.
  - Stretch the new body from the feet to the chin back to the passed model's height (Fumi 1.133).
    Head-matched, the scan's body came out shorter, and she must stand as tall as in her other pictures.
  - **Give the feet the same middle as the passed model's.** The preview turns the model about its
    feet and centres it on them. Even 3 mm off put the head a part of a pixel out: 115 px of the face
    and hair differed. Matched, the head is 0 px different from the kimono pictures.
  - Tone the scan's skin to the face, measured in the pixel pictures, not in the textures (the face's
    texels include its blush and shadow). Write it into a **new** image: the glTF export kept the packed
    original's bytes when the scan's own image was edited.
  - Legs: skin faces under the towel's hem only. When the hem's own bottom ring went with the legs, it
    showed as white specks in the walk.
  - After a bmesh face cut, delete the loose vertices, or the boxes and pivots come out wrong.
  - Render with no `--pose`, then shift down 1 px and fix the eyes as usual. Install the pictures as
    `<way>/<idle/0|walk/N>/towel.png`.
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
