# Harvest Son — art direction and style roadmap

What the game should look like, what is already done towards it, and the steps left, so the
work can be picked up again later. ROADMAP.md → "Next up" points here; README → Camera,
Light and Farmhouse model hold the technical detail of what is built.

## The look we chose (2026-11-03)
- **Theme: Japanese countryside (satoyama).** The user prefers Japanese art over a Thai
  re-theme. Keep the village, names, food and festivals Japanese (ROADMAP → Mood and tone).
  Don't propose another theme.
- **Style: "HD-2D lite".** Pixel-art sprites (characters, crops, items) standing in a lit,
  stylized low-poly 3D world: real sun shadows, warm light and cool shade, a little depth from
  the lens. Bright and cozy, not realistic. The light and depth carry the mood more than detail.
- **Camera: the "medium" lens** (data/camera.json: fov 28°, pitch 30°, yaw 45°). It is our
  own lens, picked by the user from screenshots of three. "ps1" (the measured Back to Nature
  camera) and "wide" stay in the file to compare with `-- --lens=<id>`.
- **Who makes what.** Scenery and props: built in code by the agent (meshes with SurfaceTool,
  exportable as .glb). Character sprites: the part that most needs an artist's hand; the user
  or a hired artist, unless the user asks the agent to refine the placeholders.
- **Clean room as always.** Reference pictures may set a mood. Never copy a building, character,
  layout or texture from another game or film.

## Done
| Step | Commit | What |
|---|---|---|
| Light pass | 4dcda4b | Warm sun from the upper left, cool sky light, sun shadows on the lit ground, soft glow. Shadows fade at dusk / night and are off in rain and snow (`Game.sun_shadow()`, weather_fx.json "sun"). |
| Camera lenses | 0a87140 | `CameraLens` + data/camera.json; every lens frames the farmer's feet the same. |
| Lens choice | f7ab692 | The game uses "medium". |
| Modelled sample | 1b59453 | The farmhouse's thick thatched kayabuki roof (`Minka.roof`), textures `build:kaya` / `build:kaya_edge`, `tools/house_model.gd`, `models/farmhouse.glb`. |
| Coop and barn roofs | a60c0e1 | `Minka.gable` (thick gable roof: slopes, eave bands, verges, soffit, snow; optional kawara tile rolls) and `Minka.gable_wall`; the coop thatched (0.4 thick, about 37°), the barn kawara with rolls every 0.25 and a ridge stack with onigawara ends (about 29°); walls raised to the soffit; `build:kawara_edge`. The farmhouse's eave band faced inwards (culled) and now faces out. `house_model.gd --what=coop/barn`. |
| Village house roofs | 4395016 | Every `village_house` (town, Kaminoda, Minamino, Sakurazaka) has a `Minka.gable` kawara roof with tile rolls (pitch 0.5, about 27°), plaster gable ends, walls up to the soffit, and `Minka.ridge`: a ridge-tile stack and grey cap curving up over the last 0.8 to an onigawara at each end (the barn too). `house_model.gd --what=village`. |
| Village house variety | this commit | A `village_house` prop may set `roof` ("gable" / "hip"), `storeys` (1 / 2) and `wall` ("plaster" / "yakisugi" / "timber"); `LitSpots.village_style` reads them (unset: gable, 1, plaster). `Minka.hip`: a kawara hip roof (yosemune), one pitch all round so the hips run at 45°, eave band all round, soffit, snow, tile rolls on all four slopes stopped at the hips, a low tiled crest down each hip; `Minka.hip_ridge_ends` for its main ridge. Two storeys (zushi-nikai): a tiled pent roof (a `Minka.hip` whose top hides inside the upper floor) at the ground floor's eaves, the upper floor 0.3 in from the walls up to 2.9, the main roof on it, upstairs shoji (LitSpots, lit at night) between the pent roof and the main eave's shadow line. Walls: plaster over a board skirt; yakisugi (charred boards up to a plaster band under the eave); timber (earthen `build:tsuchi` between a post at every cell edge and a rail over the windows). The mix: Tome's house hip / timber, the smithy two storeys / yakisugi, the clinic hip, Kota's yakisugi, Sayo's store unchanged (its sign stands on the roof), the teahouse hip and two storeys, and the outer villages' houses one of each. `house_model.gd --what=village --style=roof:hip,storeys:2,wall:timber`. |
| Shrine pieces | 63b877f | `scripts/world3d/shrine.gd` (Shrine): the torii with tapered posts on black footings, a plaque, and the shimaki and black kasagi as beams sweeping up 0.16 to their ends; the hokora on a two-step stone base under a `Minka.gable` board roof with chigi and katsuogi, vermilion doors, a shimenawa with paper streamers; a six-sided Kasuga-style stone lantern turned with `Shrine.lathe` (flat facets), lit windows on the two faces the camera sees, corners turned up. Minka's mesh helpers (`quad`, `tri`, `beam`, `plain`, `add_mesh`) are public for this. `house_model.gd --what=shrine`. |
| Bin, chest, seed stand | a3f4619 | `scripts/world3d/farm_props.gd` (FarmProps), all lit: the bin a cedar box splayed a little wider at the top on runners, corner battens, a straw rope with a knot, hanging ends and a paper tag, a bevelled plank lid with battens; the chest a tansu with drawer fronts, iron pulls, corner plates wrapping onto the +x face, a side handle, a bevelled lid; the stand a `Minka.gable` board roof (front eave 1.45) on posts with tie beams, king posts, ridge beam and board, a counter, three turned burlap seed sacks with a neck cord and seeds showing, an honesty box with a coin slot, the noren (shorter, so the sacks show) and a price board (`build:stand_sign`). `FarmProps.block` = a tapered box with flat normals and world-unit UVs; `FarmProps.Parts` = one SurfaceTool per material. `house_model.gd --what=props`; `--map=farm@bin` in the game. |
| Interiors | b6f6098 | `scripts/world3d/room_walls.gd` (RoomWalls) builds every indoor "wall" cell as lit meshes: the back walls a timber frame (posts every other cell and at the inner corner standing 0.04 proud, board skirting under a rail, recessed plaster or, with `walls: "board"` (coop, barn), cedar boards, a nageshi beam at 1.28, a head beam), a shoji window in a dark frame with a plank sill every fourth cell of a plaster wall; the front walls a low board sill (0.27) on the room side of their cells with post stubs and stubs each side of the door; a step edge (agari-kamachi) where boards or tatami meet the earth and a flat shoe stone below the door's step. The floor picture darkens softly along the walls (`MapWorld._shade_corners`, more under the tall back walls), standing in for the ambient occlusion the renderer lacks. Lit, the back wall (sunward) and the left wall (in shade) now read apart. |
| Furniture | 0f662b2 | `scripts/world3d/room_props.gd` (RoomProps) builds all 22 kinds of room furniture (the farmhouse, homes, shops, clinic, smithy) from `FarmProps.block` and `Shrine.lathe` in lit materials, replacing MapWorld's boxes and cylinders (mostly unlit) and HomeProps (removed): a two-section tansu with drawer fronts, warabite pulls, corner plates and a sliding door; a turned chabudai with a teacup and pot; a kamado narrowing to its lip with an arched fire mouth, a flanged rice pot and logs; a mizuya with shoji lattice; a futon with a puffy quilt and collar; a counter with battens, a bell on a cushion and an account book; shelves of boxes and turned jars; tawara on their sides with rope bands; the forge's hood narrowing to the chimney and a box bellows; an anvil on a stump; tool racks (on the left wall when longer in z); an irori with a turned kettle and fish catch; the butsudan's doors swung open; a zig-zag byobu. Only light-givers stay unshaded (`RoomProps.GLOWS`: the andon's paper, embers, fire, a candle flame) via `Parts.glow`. `_placed` turns a part (append_from with a transform). |
| Animals | (this commit) | `AnimalArt`: hens, chicks, cows, calves, sheep (wool and shorn), lambs and the dog as 2x-density sprites with four facings and the old states; see section 4. |
| Wind by weather | (this commit) | `data/wind.json` (strength 0..1 per weather look: sunny 0.15, rain 0.5, snow 0.3, storm 1.0, blizzard 0.9; there is no cloudy weather in data/weather.json), read by `Game.wind_strength()` (`wind_for`) each morning and on a map change (`Main3D._show_weather`, sheltered = 0), pushed by `FarmWorld.set_wind` to the grass tufts' shader (`wind` uniform: the tips swing about 1 + 1.5 x wind times as far, the wave runs faster (grass 1.6 + 0.9 x wind a second), a slow gust swell and a flutter, a small lean downwind) and to the bamboo sway (`OutdoorProps.Sway.wind`: the same lean, speed and gusts on the CPU, since the bamboo is not a shader). Zero wind is the old motion. Not on the water, houses or fishing. Test: test_weather `_wind_by_weather`. (this commit) The same Sway (`OutdoorProps.SWAY`, "WindSway") also moves leaves and cloth, still at zero wind: leaves (`add_leaves`: the kadomatsu's five pine sprigs and plum twig, each its own piece, and a leafy side shoot on about one fence post in five, `OutdoorProps.fence_spray`) lean downwind (+x, as the grass) by 0.06 x wind and a wave of 0.08 x wind with gusts, about their base; cloth (`add_cloth`: the shop noren (`MapWorld._village_house`), the seed stand's noren, each festival stall's curtain piece, the race banner) hangs from its top edge, the hem blowing out from its face (0.35 + a flutter, never back into a wall; the banner, free on both faces, swings both ways) and streaming downwind by a shear (so the top stays on its rod), by the square root of the wind (cloth is light: a fair festival day still stirs it). `FarmWorld.set_wind` passes the wind on to FestivalProps (a world of its own). Posts, culms, tubs, rods, roofs and the stalls' valance stay still. Test: test_weather `_wind_on_leaves_and_cloth`. The tall crops (`CropClusters`: rice, corn and the vines on stakes) take the wind too: `CropClusters.set_wind` (from `FarmWorld.set_wind`) feeds a `wind` uniform to every picture's shader, the grass's swing, gust swell and flutter and a small lean downwind, none at wind 0. Test: test_weather `_wind_by_weather`. |
| Trees | 578b60c | `scripts/world3d/trees.gd` (Trees), all lit: `Trees.broadleaf` (persimmon, sakura, maple) a lathe trunk with limbs and a crown of six faceted lumps (seven-sided `_lump`s, the four round the middle darker, the top one lighter, each turned at random by the seed), leaves by season from `Trees.LEAVES` (the persimmon's fall red deep enough for its fruit to show), bare in winter with five limbs and twigs, persimmons hanging on the twig ends into the snow, petals under a cherry in bloom; `Trees.pine` a trunk and four tiers of low faceted cones, darker below, a `garden` pine (the village's) leaning with its tiers set off to alternate sides on short limbs, the wood's straight; snow on each tier's top (`Parts.SNOW`) where snow lies. Used by MapWorld (`pine`), CountryProps (`persimmon`, `sakura`, `maple`), FestivalProps (the cherries) and Surroundings: the wood past the edge is three pine shapes in MultiMeshes (`Parts.meshes()` / `Parts.material`), turned per cell, its snow driven by `set_snow` (it had none). |
| Grass tufts | (this commit) | `scripts/world3d/grass_tufts.gd` (GrassTufts): one MultiMesh of a five-blade tuft (one triangle a blade, both faces) on the grass cells: the farm's bare untilled ground (replanted when the field changes, skipped when no grass changed), outdoor maps' free grass with no prop, and the apron past the edge. Up to two a cell, 70% kept, nudged, turned, sized and shaded by a hash of the cell so they never move. The shader sways the tips (height share squared, phase by place) and lights them as the ground (normal up on both faces, the sun only at `SUN_SHARE`); the base 80% of the tip colour, the tip by season (fresh, deep, straw, dry). Each tuft carries its cell's snow hold and folds away where the ground under its root is white (SnowLayer's noise). |
| Rice and tall crops | (this commit) | `scripts/world3d/crop_clusters.gd` (CropClusters): rice and corn grown past the sprout (growth 2 and 3, looks "grain" and "stalk") stand as several small pixel plants a cell instead of one sprite: nine rice hills in three rows (young: six smaller ones in two rows, the ground showing between), three corn stalks, and the vine crops (cucumber, tomato, look "vine") as two stakes a cell with the vine's leaves up each and, when ripe, the fruit hanging (a firmer `stiff` 0.6 sway and parting than rice: a stake holds the vine). Each picture (`stalk:<id>:<growth>:<ripe|growing>:<variant>` in PlaceholderArt, three variants leaning the blades or setting the leaves another way, rimmed in a deep leaf shade instead of the black outline) is one MultiMesh of camera-facing quads (the shader billboards each instance at its own size, flips half, shades each a little, sways the tips); places, sizes, flips and variants by a hash of the cell. Ripe rice goes straw-stemmed with gold ears bowing. Unshaded like the crop sprites. The village paddies (Kaminoda) grow rice by season (`CropClusters.PADDY`): young in spring, tall and green in summer, ripe in fall; in winter the cut stubble stands in the same nine-hill layout, with a few grey-blue water patches between the rows (`CropClusters.plant_water`, data/paddy.json). Their plants carry the paddy's snow hold and fold away under white ground, and the water patches vanish where snow lies on them. The flat view draws the same plants (`scripts/world/crop_patches.gd`, CropPatches: CropClusters' own places, sizes, flips, shades and `stalk:` pictures, whole pixels, further back first; the tips sway by whole pixels with the wind, `CropPatches.sway_tip` = the shader's swing, vines 0.6, redrawn 8 times a second, data/wind.json "flat") in FarmView for the field's tall crops and in MapView for the Kaminoda paddies by season (the winter stubble too), left out where snow lies on a paddy (SnowLayer.lies). The winter water patches show there too (CropPatches.draw_water: the same CropClusters.water_spots_for places, a 12 x 5 pixel blob in data/paddy.json's water.color, water.glint and water.sky, under the stubble, winter only, left out under snow). Each shown patch has one or two pale light pixels (data/paddy.json water.shine) on its top row that drift sideways a pixel or two with the wind, the same wind as the rice (CropPatches.glint_dots; a storm runs them quicker than a sunny day, phase by place so the patches are not in step, none while snow lies; timing in data/wind.json "flat".glint, redrawn 4 times a second, MapView only in winter). The flat view's paddy ground under the rice is painted too, not a flat fill (CropPatches.paddy_ground; PlaceholderArt "paddy_mud" in winter: dark mud with a wet sheen, puddles and straw bits; "paddy_flood" in the other seasons: still water with a soft sky band and ripple lines; features wrap at the tile's edges with PlaceholderArt._wrap, so the tiles repeat; test_view2d `_paddy_tiles`). The 3D patches glint too (CropClusters.WATER_SHADER: one or two water.shine texels on the picture's second row, the rice's wind, phase by place on the GPU, quicker in rain and storm, none under snow; numbers in data/wind.json "3d".glint). The 3D view's ground under the rice is calm too, the same rule as the flat view's (MapWorld.ground_keys with MapView.paddy_cells_in and CropPatches.paddy_ground): paddy_mud in winter, paddy_flood in the other seasons, instead of the painted "paddy" tile with its tufts; a paddy tile with no rice keeps the painted tile (test_maps `_paddy_ground_3d`). |
| Drifting seasonal life | (this commit) | `scripts/drift_rules.gd` (DriftRules, numbers and colours in data/drift.json): cherry petals in spring, maple and persimmon leaves in fall (a few tiny pixel quads falling from near the map's cherry / maple / persimmon trees, `Trees` and the festival cherries included, and lightly over the rest of the map) and a handful of fireflies on clear summer nights (blinking over the water and the open grass). Outdoor maps only; thinner in rain, none in a storm or snow (fireflies need clear air); carried along data/wind.json's wind like the rice and the hearth smoke. The 3D view: `DriftLayer` (one unshaded billboard MultiMesh, tinted with the field) and `DriftGlow` (the fireflies, drawn over the night tint like the other lights); the flat view: `DriftView` (whole pixels, the fireflies added with their colour divided by the night tint, as NightView does). One pure rule set for both (test_drift). |
| Small birds | (this commit) | `scripts/bird_rules.gd` (BirdRules, numbers in data/birds.json) and `scripts/art/bird_art.gd` (BirdArt, keys `bird:<kind>:<pose>:<frame>[:r]` in PlaceholderArt): swallows darting low over spring and summer days, a flock of crows crossing at dusk in every season, a grey heron standing by a shore cell of water or paddy in the morning and lifting off, sparrows hopping and pecking in front of the village houses. Pictures drawn in code at the figures' pixel size (swallow 14 x 10, crow 18 x 12, heron 16 x 30 standing and 30 x 14 flying, sparrow about 10 x 7), two or three wing frames, three tones lit from the upper left and a deep-tone rim on the lower and right edges instead of a black outline; drawn facing left and mirrored for the other way. Outdoor maps only, none at night or in a storm, fewer in rain and snow; sparrows and the heron fly off when the farmer comes near. The 3D view: `BirdLayer` (unshaded camera-facing sprites, so the day / night tint lies on them); the flat view: `BirdView` (whole pixels) in two passes: birds on the ground in the map view's order (over the roofs and props, under the figures), birds in the air (its `Air` child, z_index data/birds.json flat.air_z) over the roofs, props and figures, under the weather and the night tint. Since 2026-11-12 villagers, the dog and the walking child startle them too (not the crawler), and every bird has a shadow (BirdRules.shadow_of): a soft dark blob under a bird on the ground (a 3D flat oval with a radial falloff, a two-step pixel oval in the flat view), and for a flier a faint one cast along the sun's direction (at most 3.5 cells off, fainter the higher), only while Game.sun_shadow() is on: none in rain, snow, at night, and none where it would fall on a roof or into a wall (the maps' village houses and shrine, the farm's house, coop, barn, silo and greenhouse: scene.blocked). The ground blob is as deep as the figures' own blobs (alpha 0.62, depth 0.65, a darker centre with a wide soft edge; sizes 0.6 to 1.1 cells) so it reads under the billboard (test_birds). Since 2026-11-12 the flat view sorts each bird on the ground in among the figures by its feet: a sparrow just in front of a villager, the farmer or the dog is drawn over their feet, one just behind is hidden by them (each bird its own small node in the figures' y-sorted FigureLayer, origin 2 px above its feet like theirs; the shadows stay under every figure). |
| Insects of the seasons | (this commit) | `scripts/insect_rules.gd` (InsectRules, numbers in data/insects.json) and `scripts/art/insect_art.gd` (InsectArt, keys `insect:<kind>:<pose>:<frame>[:r]` in PlaceholderArt): cabbage-white-like butterflies (white, or pale yellow for 4 in 10: 5 x 4 px, two wing frames, dark tips, lit from the upper left) wandering from point to point over the farm's planted crops, forage spots, garden beds and open grass on fair spring and early summer days (1-16 of summer), and red dragonflies (akatombo: a red body, dark eyes and a lit thorax, clear pale half-see-through wings that catch the light, 8 x 5 px, two wing frames and a resting pose with the wings flat) in swarms of four over the paddies, the water and open ground from late summer (17-28) through fall: they hover, dart and hover again, and now and then dart to a fence post, a drying rack's pole, a tall crop's top or a rice tip and rest there 5 to 8 s. None indoors, in the mine, at night, in rain, storm or snow, thinner in wind (data/wind.json); the farmer, villagers, the dog and the walking child make a butterfly veer and a resting dragonfly lift off, flee, hover away and come back. The 3D view: `InsectLayer` (unshaded camera-facing sprites, as the birds); the flat view: `InsectView`: fliers in its `Air` pass (z the birds' air_z), a resting dragonfly a node of its own in the y-sorted FigureLayer, sorted by the ground under it (test_insects). Shadows (data/insects.json `shadow`, the birds' helpers): a perched dragonfly's small soft blob on the ground under it (lifted by its height, the birds' core and edge), a flier's very faint sun-cast oval only while Game.sun_shadow() is on, none where it would fall on a building (the 3D blobs on GROUND_LAYER, the flat blobs in the ground pass). Perch heights are the posts' tops: fence 0.645 (OutdoorProps.FENCE_POST_H 0.64 and its cap), board fence 0.72, drying pole 1.4; the gate road has no fence perch. `--insects=dragonfly:perched` holds one resting on the perch nearest the farmer (add the perch's kind: `dragonfly:perched:rice`, `corn`, `tomato`, `cucumber`, `eggplant`, `paddy`, `fence`, `wood_fence`, `hasa`). Readable shadows (2026-11-13): a perched blob is 0.5 cells wide at alpha about 0.45 (never darker or larger than a sparrow's), and in sun it falls along the light up to 0.55 cells off its post so it shows beside it, not behind it; a flier's cast is alpha 0.13 (the birds' 0.16), just visible as a faint speck. Crop perches are measured, not guessed: the top of the tallest plant of CropClusters.spots_for (CropClusters.top_of x its size; the paddies' rice is the summer picture), the eggplant its sprite's top. |
| Crop perches and the persimmon cicadas | (this commit) | Crop perches measured where the legs touch: `CropClusters.top_of` takes the first opaque pixel of the picture middle column(s), so a dragonfly rests on the plant at its centre line (the cucumber and tomato perches are about 2 px lower than before; checked by eye in 3D on tomato and eggplant). Kiku persimmon (young and fruiting trees) holds cicadas on its trunk (`CicadaRules.add_scion`; `scion` and `scion_plane` in data/cicadas.json): the trunk sits on the sprite plane 0.2 cells toward the camera, so the cicadas stand in front of the picture and not behind it. The flat view draws those over the story props. |
| Field crops, refined | (this commit) | `scripts/art/crop_art.gd` (CropArt, palettes in `data/crop_art.json`), called from `PlaceholderArt._crop`: the single-sprite crops (turnip, onion, carrot, daikon, potato, eggplant, pumpkin: looks root, bush, ground) and every crop's seed and sprout are drawn part by part in three tones (shade, base, lit; a ball or leaf takes the lit tone on its upper-left side), with a deep leaf-shade rim (a little of the produce's colour once ripe) instead of the black outline, as the figures and the `stalk:` plants. Same keys, 16 x 16 size and anchor (foot on row 14, rim on the last row). Seed: a shaded soil mound with a pip in the crop's seed colour; sprout by kind (seed leaves, blades, a feathery frond, low round leaves); young and grown: leaves by kind (broad, thin blades, feathery fronds with leaflets, leaf masses, gourd leaves; the bush's leaf mass (potato, eggplant) at growth 2 and 3 is a fan of separate leaves, each lit on its upper-left side with a shade midrib, over a shaded underside, so the gaps read dark); ripe: the produce shows, distinct per crop (a turnip with its purple crown, an onion with a neck and papery seam, a carrot's ringed shoulder, a daikon's green-shouldered white root, tubers beside the potato bush, hanging eggplants with green caps, a three-lobed pumpkin with its stem), flowers on the grown potato, eggplant and pumpkin. The tall crops' (vine, stalk, grain) grown looks keep the old drawing: the clusters replace them. A refined placeholder, not final art: real hand art replaces the keys later. Test: test_farm `_crop_art`. |
| Painted roofs in the flat view | (this commit) | `scripts/art/roof_art.gd` (RoofArt; PlaceholderArt `roof:<kawara/thatch/kaya>:<gable/hip>:<storeys>:<w>:<h>`): the flat view's village houses, farmhouse, coop and barn are roofs seen from above at the old boxes' sizes, not plain boxes. Kawara (village houses, barn): grey-blue tile rolls 4 px wide (dark trough, lit crown) with a tile end every 4 px down each slope, a capped ridge, a dark eave lip with round tile ends under it on the south and east eaves; `hip` shows four slopes with capped hips, a gable two; `storeys: 2` a pent roof all round with the main roof standing in 5 px (LitSpots.UPPER_INSET) and its shadow on it. Thatch (coop, straw-gold) and kaya (farmhouse, grey-brown, moss flecks): strands down the slope, a lapped course every 7 px, a cut edge. Light from the upper left: north and west slopes lit, south and east shaded (RoofArt.SHADE). MapView picks the picture from the prop's `roof` / `storeys` (LitSpots.village_style); FarmView draws each of the house, coop and barn as one roof (FarmView.ROOFS, roof_rect) under their doors. Snow whitens them through the existing roof mask (SnowLayer.roof_mask_image); the hearth smoke, a later child, draws over them. test_view2d `_roofs`. |
| Figures lit by side | (this commit) | The HD-2D touch on the pixel figures at night (the user, 2026-11-30): every figure picture gets a normal map worked out from the picture itself (`scripts/art/sprite_normals.gd`, SpriteNormals: a rounded bevel in from the outline plus a little of each pixel's brightness; a texture with the meta `normal_map` keeps its own, so hand-drawn art can bring an artist's map), and the night lift (NightLights FigureLift) takes the lights' direction (SpriteLight.light_at, NightLights.screen_dir) through a half-Lambert factor: the side toward a lit window, lantern or festival light warm, the far side night blue. data/light.json sprites.normals. Not by day (no shadow query for sprites), not in the flat view. |
| Art pipeline, game side | (this commit) | The way in for real art (the user, 2026-12-01, toward ComfyUI-made or hand-drawn figures): a PNG at `art/sprites/<key as folders>.png` takes the place of that key's code-drawn picture at the same size (ArtOverride, wired into PlaceholderArt.tex / image; none, the code's), and `tools/art_refs.gd` writes every figure picture 16x as colour, line art and mask for ControlNet / img2img with a sheet per figure and manifest.json (prompt stubs, target paths). docs/ART_PIPELINE.md; the ComfyUI workflow waits for the user to install it. |
| Figures' HD-2D light, flat view | (this commit) | The flat view's farmer, villagers, animals and dog take the 3D view's steps 1 and 2 (the user, 2026-11-30): FlatLight.dress puts FIGURE_SHADER on each figure, which takes the night lift's share by the side the picture's normal map turns to the light (SpriteNormals) and adds the rim on the outline toward a light behind (SpriteLight.rim_at), over the plain modulate the figure already had (the field and items keep only that). The flat view's figures face the viewer (south), so "behind" is north of them and a light's way on the screen is the 3D camera's at the medium lens (FlatLight.screen_dir). The evening sun stands west, beside them in this view, so it gives no rim here, as in the geometry. No depth of field in the flat view: it has no depth, and a blur by screen rows would soften figures standing at the top of the screen. |
| Depth of field (tilt-shift) | (this commit) | The HD-2D step 3 (the user, 2026-11-30): the follow camera's depth of field (`scripts/world3d/depth_blur.gd`, DepthBlur; Godot's CameraAttributesPractical), measured from the farmer's own depth each frame, so the farmer and the ground round them stay crisp pixels while the land further back (the top of the screen, the far pines and fences, the Kajika-yu wood and hut behind the bather) and a little of the nearest strip soften, as a photograph of a model. A viewpoint takes a much lower amount (the mountains a hundred cells off smeared at the play view's), eased in with its tilt; none in rooms and the mine (a back wall a few cells behind would blur); the settings' "Depth blur" turns it off. The mist and steam already lay on the figures (Forward+'s fog volumes reach the unshaded sprites). data/camera.json depth. 3D only. |
| Figures rimmed when backlit | (this commit) | The HD-2D step 2 (the user, 2026-11-30): a figure with the low sun (by the clock's sun, under open sky, not past a house or tree: Occluders' boxes) or a lit window, lantern or festival light on its far side from the eye takes a thin rim of light on the side toward it (SpriteLight.rim_at, NightLights FigureRim and RIM_SHADER). Worked out from the picture alone, the pixel-art way: the texel inside the drawn outline on the lit side lights up, the dark outline itself only a little, so hand-drawn art gets it too. data/light.json sprites.rim. Mostly the late afternoon (the sun sinks to the back left); 3D only. |
| Sprite shadows | (this commit) | Real sun shadows for the farmer, villagers, animals, the dog and the field's object sprites (`scripts/world3d/sprite_shadow.gd`, `SpriteShadow`; data/light.json "sprite_shadows"). Tested: a Sprite3D billboard casts from a quad that turns with the camera, so its shadow was a thin smudge on whatever stood behind (the farmhouse deck) and would change with the lens; every `FarmWorld.make_sprite` now casts nothing. Instead each figure carries a shadows-only quad wearing its own picture (alpha-scissor cut, read from the sprite's texture, offset and flip at runtime, so any sprite size works), kept square to the sun's horizontal heading (`face_yaw`, fed by `Main3D._aim_sun`), so the sun's shadow map throws the real silhouette: long and to one side in the morning and evening, short at noon, in the same direction as the buildings' shadows. Compared at 7:00, 8:30, 12:00, 17:30, rain, 19:00, the barn yard and the farmhouse room: real won (the blob's direction never agreed with the roofs' shadows and said nothing about the hour). A faint contact blob stays under the feet (`blob_in_sun` 0.35 of it) and grows back to the whole blob as the sun shadows fade (dusk, night) and where there are none (rain, snow, rooms, the mine); the blob's size comes from the sprite's opaque width. Crops of the field get the caster only. `"mode": "blob"` (or `-- --sprite-shadows=blob`) brings back the old blob alone. |
| Sun by the clock | (this commit) | data/light.json "sun": keys of [minute, elevation, yaw, colour, energy], read by `Game.sun_light()` (`sun_at`, `sun_plain`, `sun_direction`) and put on the DirectionalLight3D by `Main3D._aim_sun` each game minute. A low orange sun from the lower left at 5:30, golden through the morning, high (60°) and plain at noon, golden from the upper left in the evening, so long shadows fall up-right in the morning and down-right in the evening and are short at noon. It eases back to the plain fixed sun (48°, -40°, SUN_COLOR) only after the dusk tint has put the shadows out, so the night is unchanged. Energy stays SUN_ENERGY (the ground's SUN_SHARE holds); clouded weather keeps the plain colour; rooms and mines keep the plain sun. |
| Rendered at the screen's resolution | (this commit) | The user, 2026-12-01, after the chibi farmer trials: a 96 x 128 picture made from the AI's showed the same detail as the AI's own picture at the same size on screen, but at 480 x 270 the farmer was only about 55 px tall. project.godot's stretch mode `viewport` -> `canvas_items`: the 480 x 270 layout scaled up whole (UI, HUD, flat view, window sizes), the 3D and every texture drawn at the window's pixels (1440 x 810 at 3x). Figures' drawn art is now 96 x 128 (FIGURE_DENSITY 4; 48 x 64 still taken). Checked by frames before and after: day, evening rim, night lift and pools, the mine, the flat view at night, Lantern Night, the pause menu, the text box, rain. The art itself is unchanged; the code's farmer looks as before, its edges and the 3D's sharper. |
| Figures drawn at 48 x 64 | (this commit) | The user, 2026-12-01: drawn figure art (ComfyUI or by hand) at 48 x 64, twice the code's 24 x 32 each way, shown at the same size in the world (PlaceholderArt.FIGURE_DENSITY, figure_density; FarmWorld.set_figure halves the 3D pixel size, FlatLight.set_figure halves the flat scale). Measured first: the 3D view shows a figure at about 1.9 screen pixels a 24 x 32 pixel, so 48 x 64 lands near one to one; the flat view draws one to one at 480 x 270, so there it shows at half. The code's pictures stay 24 x 32 and look as before; the hands, feet, held items and rod tips stay on the 24 x 32 grid. docs/ART_PIPELINE.md 1. |
| Figures | (this commit) | `scripts/art/figure_art.gd` (FigureArt): the farmer and every villager as 24 x 32 pixel figures in Japanese country clothes (noragi, kimono, happi; tenugui, hachimaki, straw hat), adult / elder / child builds from the look's `build`, an outline round each part, front and back three-quarter views mirrored for four directions; every pose kept (walk, run, tired, hold, fish, eat, drink, work, the villagers' rod). 3D sprites at `FarmWorld.FIGURE_PX` (0.04): about 1.17 units tall. Tests: test_villagers `_figures`. |
| Farmer art, refined | (this commit) | FigureArt's refined pass for the farmer (`draw(..., farmer = true)`; numbers in `data/farmer_art.json`): every material of the look (hair, skin, noragi, collar band, monpe, head cloth, jika-tabi, the straw belt and hip basket, the white under-collar) in three tones, shade / base / lit, picked per pixel by the side of its part it is open to (upper left lit, lower right shade; skin by its side only, so no beard along the chin); the lines between parts in that material's own deep tone instead of the black outline, and the lines left on the outer edge pulled darker towards `rim` so the silhouette reads on grass, soil and boards; jika-tabi with a split toe, a brass clasp and a pale rubber sole; a woven hip basket. Same rig, keys, 24 x 32 size, poses and look options. A refined placeholder, not final hand art. Test: test_farm `_farmer_art`. |
| Villager art, refined | (this commit) | The same refined pass for every villager (`draw(..., farmer = false)`) and the farmer's child as crawler, toddler and child (`draw_little`, `draw_crawler`), numbers in `data/villager_art.json`: the farmer's tones (so everyone stands in the same light), three per material by the side of its part a pixel is open to, the lines between parts in the material's deep tone, the outer lines pulled towards `rim` a little further than the farmer's (0.6 against 0.5) so the pale clothes (Kaede's and Yae's white happi, Tome's white hair) read on the village's gravel and snow. Their own pieces are materials too (`materials`: the kimono's white tabi, the straw hat's band, the hammer's wood and iron; and the look's shoulder bag), each with the plain shades they are drawn in mapped onto their tones; one-pixel strips (the tabi, the band) are open on both sides and keep the base tone. Jika-tabi and the hip basket stay the farmer's. The villagers' rod and line, the ferry pole and the letter are drawn straight on the figure as before. Same keys (`villager:<id>:<side>:<pose>:<frame>`, `child:figure:...`), 24 x 32, poses (idle, walk, work, fish, post, pole) and builds. The baby's cradle and carry pictures and the portraits are not FigureArt and are unchanged. Test: test_villagers `_villager_art`. |
| Dairy cows; nothing cut at the edge | (2026-11-19) | The user asked whether the cow was a water buffalo, and why her front was cut off. The black Japanese cattle with horns read as buffalo: the cow and calf are now black-and-white dairy cows (a white coat with black patches laid only on the coat, `QUADS.patches`, a black head, pink muzzle, white legs, no horns), fitting the farm's milk. The head and an ear reached past the picture's left edge and were cut flat; every animal picture now has `PAD` (6) art pixels of margin left, right and on top (`AnimalArt._canvas`; the drawing helpers add it). Test: test_animals (no picture touches those edges; the cow white with black patches and no horns). |
| Animal line weight | (2026-11-19) | The user found the animals' line unlike the people's: at twice the figures' pixel density their rim was half as thick and lighter (rim_mix 0.4). The rim is now `SCALE` art pixels wide (one figure pixel) and pulled to `rim` by 0.6 like the people's; the fine drawing inside is kept so faces stay clear (shrinking the animals to the figures' pixels was tried and lost the faces). Test: test_animals. |
| Animal art, refined | (this commit) | The farm animals (`scripts/art/animal_art.gd`, AnimalArt: hen, chick, cow, calf, sheep, shorn sheep, lamb, dog; numbers and colours in `data/animal_art.json`) in the figures' light: every material in three tones (shade / base / lit by FigureArt.tones with the villagers' tone numbers, lit from the upper left), a part's edge where it lies over another material in that part's deep tone (the head over the neck, the muzzle, the hen's wing and its scalloped feather edges, the wool's curls over the legs and face), and a rim round the silhouette in the deep tone of the material it touches pulled towards `rim` by 0.4 (less than the figures' 0.6: the animals' pixels are half the size, and the white hens and sheep keep a soft grey edge) instead of the near-black OUTLINE. Legs and hooves lit on the left column, shaded on the right; the far legs a step darker. The sick pose keeps its dull colours (toned from the dulled base). Same keys, sizes, poses, facings, SCALE, SHEAR and anchor. The dog held in the arms (`PlaceholderArt._beast`, 14 x 11) is toned the same way through `AnimalArt.refine_flat` (BabyArt.refine with these numbers). Test: test_animals `_animal_art_refined`. |
| Dish icons, set apart | (this commit) | The food icons (`PlaceholderArt._food_icon`, 14 x 14, toned by ItemArt) of one shape now differ by what is in them, not only by colour: each look in `data/foods.json` may add `top` (drawing steps toned like the rest), `marks` (steps kept in their colours), `bare` (the shape skipped, the top draws the whole thing) and `steam` (`PlaceholderArt.food_layers`). The bowl is seen a little more from above (its contents rows 3..6, the bowl narrowing to its foot) so the contents show: soba with chopsticks across the rim, tofu and wakame in miso, turnip and potato chunks, pumpkin wedges with green skin, a daikon round under miso, buri and daikon, mixed rice speckled, rice with bamboo shoots and a kinome leaf, chestnut rice, mushroom caps, zenzai with two mochi, shaved ice heaped with syrup, ochazuke's rice and plum. Plates: a heap of yakisoba with red ginger, rolled egg slices with their layers, tempura with leaf tips, warabi mochi cubes with a pick, yokan with chestnut. Round sweets: sakura mochi in its leaf, two-tier kagami mochi with its orange, a caramel pudding, three kinako mochi, a kusa mochi opened on its anko. Cups: a yuzu slice, a ginger dab, a painted leaf; the dobin pot with its sudachi and a matcha bowl with its whisk are drawn bare; the herb tonic a gourd. Green tea (a cup) gets a dark rim, a pale tea surface, a darker band on its body and a two-tone leaf on a stalk standing up out of the tea (chabashira); milk (a bottle) a kraft paper cap with a dark crimped rim and a red string tie over the neck, and a printed white band on its label. Same keys and size. Test: test_menu `_dish_details` (same-shape pairs differ in silhouette or in which neighbouring pixels share a colour). |
| Wet look in rain | (this commit) | In rain and storm the open air slowly goes wet over the first game hour (as the puddles grow) and dries over the next morning after (by 11:00): darker, a little more saturated and glossier, by surface (`WetRules`, numbers in `data/wet.json`: tilled soil darkest (0.6), paths, gravel and stone next, kawara tile dark and the glossiest, thatch and kaya hardly, grass least, plaster and wood a little). Never while any snow lies, never indoors, under the greenhouse glass or in the mine. 3D: the ground shader (SnowLayer.GROUND_SHADER: the map's ground and the land past its edge) takes a `wet` uniform and a one-pixel-a-cell `wet_mask` (red dark, green saturation gain, blue gloss), a sky sheen (`sheen`) and a glint toward the sun by the gloss; `WetLayer` sets it and wets the lit StandardMaterial3Ds of the props and buildings by their picture key or plain colour (a grey is stone) toward roughness 0.12 / specular 1.0 by the gloss, so wet kawara catches a soft sky reflection; no SSR (Compatibility). Flat view: the ground tiles, the painted roofs (RoofArt) and the stone and wood prop boxes drawn with a modulate that takes their mean colour to the same wet tone, whole pixels; pale drip glints on the bottom eave of the painted roofs from half wet. The farm's fodder silo (staves and hatch wood, cone kawara, grass pile grass) and greenhouse (frame wood; the glass only a shade darker and bluer, with a few pale rain glints on the flat view's panes) wet too, in the flat view by `flat.props` parts and in 3D by marking their flat-coloured materials (`WetRules.mark`, meta `wet_surface`). At wetness 0 every look is as before (frames pixel-identical). `--wet=1.0` forces it for a frame. Test: test_wet. |
| Outdoor props, bamboo | (this commit) | `scripts/world3d/outdoor_props.gd` (OutdoorProps), all lit, no boxes or cylinders. Bamboo: a clump is three or four culms (6-sided tubes bowed in two pieces, 2.2..2.9 high, tilting a little apart) with a node ring every 0.3 or so, five-leaf sprays on a twig at the upper nodes and a seven-leaf plume at each tip (long double-sided diamonds, drooping), colours by season (`OutdoorProps.BAMBOO`: fresh in spring with husked shoots at the foot, deep in summer, olive with fallen leaves in fall, dull in winter), snow skins on the upward leaves where snow lies (`Parts.SNOW`'s top shader, one material for the whole map). A clump is ONE mesh with colours on the vertices (`vertex_color_use_as_albedo`, so it still fades as one for the Occluders), built once per season / snow / look (8 looks picked by the cell) and shared; each cell turns it by its own yaw. `OutdoorProps.Sway` (a node in the world) leans each clump about its foot, two slow waves out of step, a phase by cell, 0.028 rad at most. Well: a ten-sided curb in three courses with a lighter rim and dark water, timber posts, a windlass with crank, rope and a hanging bucket, under a `Minka.gable` board roof. Jizo: a two-step block, a robed lathe body, a round head, a red cap, collar and bib. Woodpile: split logs (bark prisms with pale cut ends) in four rows under a plank lean-to sloping to the front, timber posts, snow on the roof. River rock: two faceted boulders (dark and wet low, lighter and sometimes mossy on top) in a ragged ring of foam, snow on the upward facets. |
| Breath in the cold | (this commit) | On cold mornings and evenings the figures outdoors (the farmer, the villagers and the child, the grown animals and the dog) breathe out small pale white wisps (a breath of up to 3 soft overlapping puffs, wider than tall in 3D; in the flat view each figure's puffs sort with it by its feet): winter all day, milder at midday; late fall and early spring only before 8:00; thinner in rain; none in a storm, indoors or in the mine. `BreathRules` (`data/breath.json`: each figure its own gap of 2..4 s, so none puff in step; the mouth by facing; a puff drifts on the wind and fades in about a second), `BreathLayer` (3D: soft unshaded quads on one MultiMesh) and `BreathView` (flat view: whole pixels, a node a figure in the FigureLayer). `--breath` / `--breath=strong` force it. Test: test_breath. |
| Tool-use effects | (this commit) | The farmer swings each tool (FigureArt `swing_<hoe/can/sickle/hammer/axe/seeds>`: raised 0.12 s, then the blow 0.22 s; the hoe's long handle and bent blade, the can tipped with water running, the sickle's hook, the axe's wedge, the carpenter's hammer; seeds: the hand down in the hip basket, then out at the chest with a few seeds falling as single pixels, no outline; every tool kept inside the 24 x 32 picture, `FigureArt.tool_clipped`; holding the button to charge shows the wind-up frame) and on the blow, when the cell changes and the tool sounds, a few short pixel bits fly (`scripts/tool_fx_rules.gd` ToolFxRules, numbers in `data/tool_fx.json`): soil clods and a little dust in the tilled tile's tones (wet: wet.json's tilled tone; snow: blue-grey snow bits c3d0df / aebdd0 and soil, a step darker than the lying snow so they read on white; none dust when wet), seeds (pale grain, 1-1.5 px) let go at the hand's height over each cell sown, the can's drops from the spout landing as eight-speck rings (no darkening of its own: the watered tile already is), light green grass bits (toward the farmer when the silo stands), pale wood chips, grey stone chips and a spark on a hard blow, down the mine stone or ice chips and an ore's or gem's glint in its own colour, a dust puff on a miss, a leaf puff on a harvest. 3D: `ToolFxLayer`, a self-freeing MultiMesh burst of unshaded billboard quads a swing (FarmWorld.PX a pixel, the sun's share, dimmed by the night and mine tint); flat: `ToolFxView`, whole-pixel bursts sorted with the figures by their cell's ground. |
| Icicles on the eaves | (this commit) | Winter icicles (tsurara) hang from the roofs' low eaves while snow lies on the roofs (from 15 cover), outdoors only (never in rooms, the mine or the greenhouse, whose glass roof has no eave). They grow over the winter (data/icicles.json `grow.curve`: about a third long on day 1, full by day 18, shorter again by the end), a little longer with more snow lying; on a sunny day they melt back to half round 13:30-16:00 and drip from 11:00 to 16:00, then freeze back by 21:00. They hang from the real eave lines: Minka's thatch, gable and hip roofs list each eave edge (`Minka.note_eave` → `FarmWorld.eaves`, kept through MeshCache), so the farmhouse, coop, barn, seed stand, the village houses and their pent roofs, the shrine and the well all carry them; the spacing (0.07-0.2 apart, 30 % gaps), lengths (a quarter to full, 15 % always full) and widths come from a hash of the eave's ends. 3D (`IcicleLayer`): thin six-sided cones on one MultiMesh, pale blue-white (`dbe9f4`) going bluer (`9fbcd6`) on the sides turning from the eye and see-through at the point, lit (the sun's highlight; the night lamps warm them), falling drops while they drip. Flat view (`IcicleView`): whole-pixel strips under the painted roofs' bottom eave, every one 2 px wide in its top row (a pale lit left pixel, a shaded `6f90b2` right one so they read on the snow below), up to 9 px long, never in front of a door. `--icicles` / `--icicles=long` force them. Test: test_icicles. In 3D each eave's icicles and drops fade with their own building when it turns see-through in front of the farmer (Occluders tag). |
| Carp streamers | (this commit) | Koinobori on a tall bamboo pole in the village in late spring (spring days 16-30, 6:00-18:00, down in rain and storm; `KoinoboriRules`, numbers and tones in `data/koinobori.json`), on a small stone socket in front of Kota's house that stays all year. Our own pixel drawings (`scripts/art/koi_art.gd`, KoiArt): a pinwheel on top (six open vanes, gold and red, a gilt hub, six frames turning), a five-colour fukinagashi streamer (blue, red, white, yellow, dark violet stripes) and three carp, black, red and blue, big to small down the pole, each a tube drawn along a bending spine from its pale mouth ring to a forked tail, three tones lit from the upper left (light, base, dark) with a paler belly, a few scale marks, an eye and a one-pixel dark outline. Each hangs by its mouth ring in three fills (limp and straight down and narrow, half filled and slanting with a curled tail, full and streaming downwind) and two tail frames: the wind of `data/wind.json` times a slow gust (wide in a breeze, none in a gale) picks the fill, a fuller carp flaps faster, the wheel turns faster. 3D: `KoinoboriProps`, billboard sprites hung on the pole's front at FarmWorld.PX × `scale_3d` (0.75) a pixel, the whole rig (pole about 1.5 eave heights, the black carp about half a wall) drawn smaller than the flat view's 1:1 so it sits with the village houses; flat: `KoinoboriView`, whole pixels at 1:1; the same pictures, 12 changes a second. `--demo --season=spring --map=town@koinobori --koinobori` (`=0` limp, `=0.8` streaming). |
| Wind chime under the eave | (this commit) | The farmhouse's furin (`scripts/furin_rules.gd`, FurinRules, numbers in `data/furin.json`) hangs from under the eave over the engawa, left of the door, in summer on the farm's open air (taken in during a storm or a blizzard). Its picture (`PlaceholderArt` "furin", 14 x 22 px, its own, not the keepsake icon): a clear glass bell lit from the upper left in three tones (pale light, the glass, a deep shade on the lower right), a red band and an indigo dot painted on it, a dark clapper and a cream paper strip under the rim. Drawn by `FurinLayer` (3D, a pivot at the hang point swung by the sway) and `FurinView` (flat, shifted sideways in whole pixels). Still in dead calm, further and quicker with the wind (data/wind.json) with a slow gust swell. |
| Drying persimmons under the eaves | (this commit) | Hoshigaki (`scripts/hoshigaki_rules.gd`, HoshigakiRules, numbers in `data/hoshigaki.json`): strings of peeled persimmons under the farmhouse's front eave and the front eave of some village houses, fall days 10-30 on dry days (taken in on rain, storm, snow). The picture (`HoshigakiArt`, `PlaceholderArt` "hoshigaki:<fruit>:<stage>:<big\|small>", our own): a twisted straw rope in two straw tones from a small loop, 6-10 persimmons hanging off it left and right in turn, each tied by its stalk (a dark knot on the rope) with its dried calyx on top, acorn-shaped ovals in three tones lit from the upper left. Four drying stages by the days hung: fresh bright orange 5 x 6 px, then darker and smaller to a deep red-brown 3 x 4 px with a pale sugar bloom; the flat view's strings use 3 x 4 .. 2 x 3 px fruit and at most 6 of them so they hang about a cell. 3D: `HoshigakiLayer` hangs each string from a pivot on the real eave line (FarmWorld.eaves), tucked 0.06 under the soffit, clear of the doors, 0.03 units a pixel, lit like the other sprites, swaying a few degrees with the wind, fading with its house when the house turns see-through. Flat: `HoshigakiView`, under the painted roofs' bottom eave, a pixel's swing. |

| Village after Arashiyama | (branch arashiyama-town) | data/maps/town.json rebuilt 2026-11-14 at 56 x 48 after the user's map of Arashiyama: a six-row river in from a western gorge with a long bridge to a park, the stone main street north, the big temple and its pond west of it, the bamboo path past the little shrine to Ogura pond, two small lines with stations. First built at 28 x 34 after the user's Arashiyama plan (the old map: tag `town-classic`): a north-south stone-paved main street (`stone` tile) down to a riverside walk and a wooden bridge, the temple court behind an ochre earthen wall with a tiled coping (`tsuiji`) and a roofed gate on the street (`temple_gate`), the garden pond, the little shrine's black-wood torii in the bamboo (`color: black`), the station's platform and canopy (`station`) and the line east (`rails`), shop fronts (a lattice under a tiled eave) on the street walls of the houses west of it (`street: east`). TempleProps (scripts/world3d/temple_props.gd), MapView._draw_temple. |
## How the pieces are made (keep to these)
- **Scale.** 1 cell = 1 world unit; textures are 16 px a unit, nearest filtering. Figures
  (FigureArt, 24 x 32) are drawn at `FarmWorld.FIGURE_PX` (0.04): the farmer is about 1.17
  units tall. Doors and eaves must clear the farmer (front eaves at 1.45
  or more).
- **Figures stand upright, in front of the walls behind them.** The farmer, villagers, animals and
  the dog are upright pictures turned to the camera about y and stretched for it
  (`FarmWorld.upright` / `stretch`). At the 45-degree view such a picture's side reaches diagonally
  into a wall, fence or prop just behind the feet; `FarmWorld.wall_pull` (data/camera.json
  "figure_pull") then draws the figure nearer the eye along its view ray: the same pixels, only the
  depth test changes, so the wall behind no longer cuts the hand or leg. What counts is the map's
  solid cells and the built world's real low geometry (`ReachMap`: a prop or a wall base drawn bigger than
  its cell, a post, a rail; eaves hang above a figure and are left out), and only what is behind the
  feet: cells in front of the feet still hide the figure. A pulled figure is never drawn nearer the eye
  than another whose feet are in front of it (`FarmWorld.cap_pulls`). A figure in the open keeps the sprite's own material. When the farmer
  slips past a villager in the way, she steps aside and he steps the other way
  (`Villagers.give_way`, data/villagers/_common.json "give_way"), so the two pass side by side
  instead of one figure walking through the other.
- **Meshes in code.** Build with SurfaceTool as in `scripts/world3d/minka.gd` (`roof` for a
  thatched hip roof, `hip` for a tiled one, `gable` for a gable roof, `FarmProps.block` for tapered boxes and bevelled lids, thatch or kawara with tile rolls, `ridge` for a tiled
  ridge with curled ends, `beam` for any beam along a curve; `Shrine.lathe` for round or
  many-sided things): flat normals
  per face, triangles turned to their normal with `Minka.tri` (Godot draws clockwise fronts), UVs
  in world units laid along the surface (u along an edge, v down a slope) so stripes and
  courses line up. Boxes (`FarmWorld._box`) are still fine for small parts. `RoomProps._cube` (a box on its bottom middle, optional bevel), `_front` (a thin panel on a +z face) and `_placed` (build round the origin, then turn and move it in) save repeating the rectangles.
- **Materials.** Lit `StandardMaterial3D` with a PlaceholderArt texture for surfaces the sun
  should shape (walls, roofs); `FarmWorld.flat_material` (unshaded) only for small dark or
  bright details. Every new texture is a PlaceholderArt key (`build:<name>`), drawn in code.
- **Snow.** Anything with a top that snow should cover gets a copy of its upper faces with
  `SnowLayer.top_material()` (added to `_snow_mats`, no shadow), like Minka's snow layer.
- **See-through.** Build a tall thing inside `occlude(...)` so it fades when it hides the
  farmer; keep its materials StandardMaterial3D (the occluder fades their alpha).
- **Checking.** `tools/house_model.gd` shows the farmhouse alone from four sides
  (`--what=coop` / `--what=barn` / `--what=village` / `--what=shrine` / `--what=props` / `--what=stalls` for those; add a `CENTERS` entry and a builder for more).
  Check that upright faces point outwards (test_maps `_walls_facing_in`): `Minka.tri` turns a face
  to the normal it is given, so a wrong normal makes a face that is culled from outside. Look at the game at 10:00,
  17:00, 20:00, rain and winter snow, and inside the see-through fade, before committing.
  Tests: geometry rules go in test_maps (see `_minka`).
- **Light numbers.** The ground's sun share (`SnowLayer.SUN_SHARE` 0.045) was measured so
  sunlit ground keeps its colours; if SUN_* / SKY_* in main_3d.gd change, measure it again
  (WORKLOG 2026-11-03 "Light pass" has the method).

## Limits to know
- **Renderer: Forward+ (Vulkan)** since 2026-11-30 (the user's word; project.godot
  rendering_method, the mobile one stays Compatibility). The look was tuned on Compatibility,
  which lights in sRGB space; Forward+ lights in linear space, so data/light.json "forward_plus"
  (`RendererLook`) brings it back outdoors: the sun and the lamps times about pi (its lambert
  term), a light colour adjustment (brightness 1.06, contrast 1.04, saturation 1.15), the mist's
  and steam's alpha at 0.6 (`veil`: a pale veil blended in linear space reads stronger); rooms
  and mine floors came out as they were and take none of it. New with it: SSAO, the soft
  shading where walls meet the ground, under the eaves, between houses and in the rooms'
  corners (`ssao`, everywhere); SSIL, the light bounced off what is near (`ssil`, everywhere,
  faint); volumetric fog for the mist and the hot spring's steam (`fog`: MistLayer's FogVolume
  over the map, its density a texture of the source cells times their amount now, lit by the
  scene's lights so a lantern glows in it; the sheets kept at half their alpha for the wisps; the
  environment's fog on only while the mist is out, and then the clear colour given in sRGB, as
  Forward+ reads it as linear with the fog on). Still none: SDFGI (the sprites are unshaded and
  the ground lights itself, so it would only change the look of the meshes, with leaks). `--rendering-method gl_compatibility` runs the old renderer for a comparison (the
  rules then do nothing).
- **Resolution.** Since 2026-12-01 (the user, for detailed figure art) the game draws at the
  screen's resolution: project.godot's stretch mode `canvas_items` keeps the 480 x 270 layout
  (the UI, the HUD, the flat view's camera, the window sizes of 2x / 3x / 4x) and scales it up
  whole, while the 3D view and every texture are drawn at the window's own pixels. The art keeps
  its pixel sizes (16 px a cell, the code's 24 x 32 figures) and its nearest-neighbour filter, so
  pixel art stays blocky and crisp; what changed is that edges, shadows, the light and drawn
  figures at 96 x 128 (PlaceholderArt.FIGURE_DENSITY) show finer than a 480 x 270 pixel. Before,
  detail under about 1/16 of a unit disappeared.
- **Day / night** is in the scene's own light in the 3D view since 2026-11-30 (data/light.json
  "mode": "lit", `DayLight`): the clock's colour ("sky") lights the scene through the sun and
  the ambient light, and every unshaded picture takes it too (the sprites and crop clusters
  through SpriteLight, the hand-written unshaded shaders through the global shader parameter
  `day_light`, plain unshaded materials through `DayLight.track`); what gives off light (lantern
  paper, embers) is left out. The screen tint keeps only the weather and a wood's shade. So the
  real lamps (`NightLamps`) light the walls, posts and trees near them past the night's blue
  (`lit_energy`, by the dark: `lit_dark`), the walls' painted washes are dropped (`pools.wall.lit_share`
  0), and by moonlight the night sun is stronger from its side with a weaker fill and casts
  faint shadows (`sun.moon`: Game.moon_share / moon_shadow / moon_energy). `"mode": "tint"` is
  the way back (the old multiply over the finished picture). Still drawn over the picture: the
  lit windows' panes and halos and the warm dithered pools on the ground (`NightLights`; the
  ground, the water and the grass are left out of the lamps), the festival glows, the figures'
  warm lift. Rooms, mine floors and the flat view (its CanvasModulate) are as before.

## Roadmap (in order; tick and add the commit as each lands)
### 1. Scenery to the farmhouse's bar
- [x] The coop and barn (`coop_props.gd`, `barn_props.gd`): gable roofs as meshes
      (`Minka.gable`), thatch on the coop, kawara with tile rolls on the barn. (a60c0e1)
- [x] Village houses (`map_world.gd _village_house`): kawara roofs as meshes with curved
      ridge ends (`Minka.ridge`) and real tile rows. (4395016)
- [x] Village house variety: per-house `roof` (gable / hip: `Minka.hip`), `storeys` (2: a
      low upper floor over a tiled pent roof, upstairs windows lit at night) and `wall`
      (plaster / yakisugi / timber) fields in data/maps. (this commit) The roof snow's patch
      holes are fixed: snow tops fill at cover / `SnowLayer.TOP_FULL` (0.5), so roofs, lids
      and caps are whole from half cover up and only thin in patches when little lies; the
      ground keeps its equalised patches.
- [x] Shrine pieces: torii with curved kasagi and real cross section, the hokora, stone
      lanterns (`shrine.gd`: `Shrine.torii`, `hokora`, `stone_lantern`). (63b877f)
- [x] The seed stand, chest and bin by the farmhouse (`farm_props.gd`: `FarmProps.bin`,
      `chest`, `stand`). (this commit)
- [x] Interiors (house, homes, shops, clinic): wall and floor meshes in the same manner
      (`room_walls.gd`: RoomWalls; `MapWorld._shade_corners`). (b6f6098)
- [x] Room furniture as lit meshes (`room_props.gd`: RoomProps, all 22 kinds). (0f662b2)
- [x] The coop's and barn's insides as lit meshes (`coop_props.gd`, `barn_props.gd`: the feed
      trough with battens and a rope, nests with a lathe-turned straw bowl, the incubator's
      woven basket and lantern, the tawara feed sack, the hen hatch with its ramp; the fodder
      trough with its slatted rack, stalls with capped posts and tether rings, hay as bulging
      bound bundles with a pitchfork, the barn gate with braced leaves). Same places and
      heights as before, so the eggs and the feed AnimalLayer lays on them still sit right
      (test_maps `_stable_props`). (this commit)
      The stalls' straw bedding is a mesh too (`BarnProps._bedding`, this commit): in each of the
      six spaces between the partitions a low tapered pad 0.03 high in three straw tones, two or
      three lumps up to 0.05 and nine loose stalks lying flat near its edges; nothing in a stall
      rises above 0.05, so the animals and the items they stand by sit as before (test_maps
      `_straw_bedding`). The floor tile stays the straw under it.
- [x] The outdoor small props: well, jizo, woodpile and river rock as lit meshes
      (`outdoor_props.gd`: OutdoorProps). (fb9b1d8) Since 2026-11-06 also Ichiro's charcoal kiln
      (a clay dome, a stone-framed mouth, thumbprints about 0.2 cell wide over it; the new kiln half built from courses of clay bricks, then finished) and the jizo's new red bibs.
- [x] The rest of the countryside props and the festival decorations as lit meshes: the rice
      drying rack (lashed poles, paired rails, straw sheaves in fall), the kitchen garden (a
      planked bed with ridges and rows of greens, cabbages and spring onions, bare in winter),
      the board fence (`field_props.gd`: FieldProps); mats with their lunch, the stalls (counter,
      posts, a cloth roof with a valance and a split curtain), the judges' table, lantern strings,
      the drum stage and its drum, the moon offering, pampas, the standing lantern, New Year
      bamboo, the bonfire, the mochi mortar and the race flag (`festival_meshes.gd`:
      FestivalMeshes). Same cells, heights and lights as the boxes (test_maps `_field_props`,
      `_festival_meshes`). (this commit) the stalls' curtains, the race banner and the noren take the wind ("Wind by weather").
- [x] The festival stalls' wares as lit meshes (`stall_wares.gd`: StallWares, one vertex-coloured
      mesh a stall, colours from the items' looks): dango skewers on a lacquered tray and two
      standing in a cup, sakura mochi in their leaves on a plate, a side-handled teapot and cups of
      green tea; yakisoba heaped on an iron griddle with a spatula, shaved ice in footed glasses
      with syrup and a little flag, marble soda bottles in a tub of water with ice; wind chimes on a
      stand (their paper strips blow in the wind with the curtain), round paper fans in a block;
      roast chestnuts in a pan on a clay brazier, sweet potatoes on hot stones (one broken open);
      clay rabbits on a red cloth, moon lanterns; a bowl of year-end soba (fishcake, prawn, onion)
      with chopsticks and a stack of bowls, yuzu tea with the fruit; daruma (one eye painted in),
      omamori charms on a rack and a tray. Hot food steams (`StallWares.Steam`: pale lit puffs
      rising 0.2 and fading). Same slots along the counter as the pictures (moved to its front
      half and a little left, clear of the corner lantern) and no taller than 0.28, so the game's
      camera sees them under the curtain, whose hem went up from 1.17 to 1.25. An item with no
      mesh keeps its picture. The lights are unchanged. `house_model.gd --what=stalls` shows
      each selling stall near, from the game's angle. Test: test_maps `_stall_wares`. (this commit)
      The flat view's stalls still show the item pictures.
      (this commit) Lantern Night's two stalls that sell nothing are no longer bare: a stall prop
      may carry `"display": "goldfish"` or `"masks"` (data/festivals.json, `Festivals.DISPLAYS`,
      refused on anything but a stall). `StallWares.display` builds a goldfish-scooping tub (a
      hooped wooden tub with a blue floor, a see-through water disc, four goldfish as small
      lit meshes of their own swimming round on circles of their own and wiggling as they go, a
      glass bowl of spare fish, three paper scoops on a tray, a little cloth sign) and a two-tier
      stand of masks (our own fox, demon, round-faced, rabbit and tanuki masks, tilted back to
      look up at the street). Same limits as the wares: one lit vertex-coloured mesh on the
      counter's front half, under 0.28 high, clear of the corner lantern. The flat view draws a
      matching `festival:display_<id>:1x1` picture on the counter (FestivalView.display_key).
      `house_model.gd --what=stalls` renders them too. Tests: test_maps `_stall_wares`,
      test_festivals (`_flat_art`, the data check).
      The flat view's stalls show their wares too (2026-11-07, this commit): each item with a 3D
      look (`StallWares.LOOKS`, the one list; `FestivalView.ware_key`) is drawn as its own 8 x 12
      pixel picture `festival:ware_<name>:1x1` (`PlaceholderArt._ware`: skewers, bowls, griddle,
      glass, chimes, fans, daruma, charms ...) along the counter, semi-transparent steam puffs
      over the hot ones (`StallWares.STEAMING`); an item with no look keeps its item picture.
      Test: test_festivals `_flat_art`.

### 2. Nature
- [x] Insects of the seasons (2026-11-12, this commit): butterflies in spring and early summer, red
      dragonflies in late summer and fall, both views (InsectRules, InsectArt, InsectLayer, InsectView,
      data/insects.json; see Done → Insects of the seasons). Test: test_insects.
- [x] Puddles in rain (2026-11-08, this commit): in rain and storm small puddles gather on the bare ground
      outdoors (the villages' path and gravel cells that are free of props, and the farm's doorsteps; not grass,
      tilled plots, water, buildings, indoors or the mine). Weather is one look a day, so they grow from nothing
      at 06:00 to full over the first game hour and, after a rainy day, dry out over two game hours of the next
      one (`Game.weather_yesterday`, not saved); none in snow looks or while any snow lies. One pure rule script
      (`PuddleRules`, numbers in data/puddles.json: places by a hash of the cell, each with its own start wetness
      and size, kept inside its cell) feeds both views: `PuddleLayer` (3D: one MultiMesh of flat lit quads just over
      the ground; the shader draws a wobbly ellipse in a dark wet tone with a darker rim and a soft sky
      reflection on the far side, and the water's own rain dimple style as rings) and `PuddleView` (flat: pixel
      ellipses with the same colours, rings redrawn 8 times a second only while it rains). The instances are
      rewritten only when the wetness moves a step of 1/50. Test: test_puddles.
- [x] Wet look in rain (2026-11-12, this commit): ground, paths, gravel, stone and roofs go darker, a little
      more saturated and glossier over the first hour of rain and dry over the next morning (tilled soil
      darkest, kawara glossiest, thatch little); never on snow or indoors; both views (WetRules, WetLayer,
      data/wet.json; see Done → Wet look in rain). Test: test_wet.
- [x] Trees: stylized round crowns (several lumps, lit and shaded) for broadleaf trees; pines
      with layered tiers; per season (blossom, green, red / gold, bare with snow). (578b60c)
      (this commit) Snow on bare branches: in winter on snowy outdoor maps, a thin lit sheet lies
      over the upper side of each limb and twig (`Trees.broadleaf(..., snow)`, `_branch_snow`),
      its amount driven by set_snow like the pads'; none without snow. Pines and the wood unchanged.
      The bamboo hill has six broadleaf trees now (data/maps/hill.json: three persimmons and three
      sakuras on free grass): red and gold in fall, bare with snow in winter.
      (this commit) Japanese maples (momiji): `Trees.broadleaf(..., "maple", ...)` with its own small
      layered crown (`_maple_crown`: a wide flat tier of five low lumps, a narrower tier of three, a
      cap), fresh green in spring, deep green in summer, vivid red with orange lumps
      (`MAPLE_FLAME`) in fall, bare with snow in winter (the shared bare form). Six on the hill, one each
      in Kaminoda and Sakurazaka (props `maple`; the flat view draws a red box like the other
      trees). The hill's trees were checked from the lookout (`--map=hill@top`): a maple stands
      in the left of the view, the rest are out of frame.
      (2026-11-17) The bamboo hill became Nishiki Hill, a cherry and maple viewing spot: about fifty
      cherries and fifty maples up the slope in place of the bamboo (a small stand left at the foot), the
      slope just below the lookout kept open for the view. The flat view draws the cherry as a picture
      too (`PlaceholderArt._sakura_tree`, `tree:sakura:<season>:<snow>`, MapView.sakura_key): a round
      cloud in the 3D cherry's colours, blossom spots and petals in spring, bare in winter like the maple.
      (2026-11-17, later) Grand, swaying crowns (`Trees.place_crowned`): the cherry and the maple in leaf
      or bloom are a trunk with limbs and a crown of separate sprays, each a mesh of vertex colours (every
      facet its own tone, lighter facing up) rocked by the world's Sway about its fork (`add_crown`: a
      stir even in a calm, more and quicker in a wind with a lean downwind, each spray on its own beat).
      The cherry is grand: seven limbs in a low wide ring and a higher one, a spray on each and a big one
      on top (about 1.45 round, 2.95 up), white-pink florets dotted over it and deeper buds hanging under
      in spring, light new leaves in summer, gold sprays among the orange-brown in fall, petals far round
      its foot. Six shapes a kind and season are built once and shared, each tree turned by its seed. The
      flat view's cherry is a 32 x 40 picture of the same crown. Bare trees and persimmons unchanged.
      (2026-11-17, later) Ginkgos (icho, prop `ginkgo`): a straight trunk with its leader running on up,
      an upright oval of sprays in tiers (four, three, two and one on top; about 0.95 round, 3.1 up), fresh
      yellow-green in spring, green in summer, bright gold in fall with paler and deeper gold dots and a gold
      carpet of fallen leaves round its foot, bare in winter; swaying like the others; the flat view's a
      24 x 44 picture. The cherry's fall leaves are redder (c4562e), so the hill reads red, orange and gold.
      The wood past Nishiki Hill's edges is cherries, maples and ginkgos among its pines (data/vista.json
      `apron_trees`: still, in MultiMeshes, never near enough to the map for a broad crown to hang over it).
      (2026-11-17, later) No cliff and no pines on Nishiki Hill: the rock wall along its top is grass under a
      band of trees two rows deep (small ones behind the lookout so the mountains show), its seven pines are
      cherries, maples and ginkgos, and the wood past its edges is all broadleaf (the kinds add to 100; a spot
      too near the map stays grass). Every tree there has a size (map prop `scale` 0.5-1.2, Trees.place_crowned
      and the bare form; the Sway keeps it), small, middling, big and a few grand ones mixed; the wood's
      trees are mixed sizes too. The flat view draws them all at one size.
      (2026-11-17, later) The maple as a real Japanese maple grows (Trees._maple_sprays): a short trunk
      splitting at 0.55 into three stems leaning out, each forking into two limbs running out nearly level,
      so the crown is a wide low umbrella (about 1.2 round, 2.1 up); its leaves lie in thin flat layers along
      the limbs (an outer pad near each tip, a higher one further in, gaps between where the limbs show),
      their edges ragged with small leaf clusters, a few hanging; one pad on top. Colours by place in the
      crown (_maple_tone): fall mostly crimson, orange (MAPLE_FLAME) and amber (MAPLE_AMBER) low and inside;
      spring fresh green with red-bronze new leaves (MAPLE_NEW); summer deep green, darker inside. The flat
      view's maple has the same stems, three tiers of thin layers and colours.
      (2026-11-17, later) Leaves and blossom you can see (FoliageArt): a 32 x 32 pixel tile a kind and season
      laid on the crowns' sprays at 16 texels a cell (box-mapped UVs in the spray's own space, so it sways
      with it; `Trees.leaf_material`, nearest filtering, no mipmaps: they blurred the leaves away), multiplied
      by the vertex colours. Leaf tiles are grey (five-pointed maple leaves, the cherry's pointed ovals, the
      ginkgo's fans, lit from the upper left with a vein, every 3 texels over darker gaps), so the colour
      stays the tree's; the cherry in bloom's tile is in colour over a pale blossom tint (Trees.BLOOM):
      five-petalled flowers with deep pink hearts, buds, deep pink gaps, a twig now and then. The flat
      view stamps the same tiles on its tree pictures' crowns (FoliageArt.stamp; the trunks left clean).
      (2026-11-18) Ragged leafy edges: round every lump of a crown a few crossed pairs of upright cards
      (Trees._leaf_cards, CARD 0.42) carry a cut-out tuft (FoliageArt.edge, 8 x 8: three leaves of the kind,
      or two cherry flowers and a bud), alpha scissor, both faces, lit as the lump there, in its colour; a
      mesh a spray swaying with it (Trees.leaf_edge_material). The crowns' outlines read as leaves and
      flowers, not facets. The Sway sets every other tree spray each frame (each 30 times a second).
- [x] Bamboo: segmented culms with node rings, leaf sprays, swaying, by season, snow on the
      leaves (`OutdoorProps.bamboo`). (this commit) The wind follows the weather (data/wind.json,
      see "Wind by weather" in the table): in a storm the clumps lean further, sway faster and
      gust; in rain a middle sway; at calm the old wave. (this commit) The New Year bamboo
      (`FestivalMeshes.kadomatsu`: straw-bound tub with cord bands and frayed straw, three
      culms of different heights with node rings and slanted cuts, a straw wrap with cord,
      pine sprigs, a plum twig, snow where it snows) and the farm's bamboo fence
      (`OutdoorProps.fence_post` / `fence_cane` / `fence_rail`, built by `FarmWorld._make_fence`:
      eight-sided posts and thin canes with node rings and cut tops, horizontal rails, cord
      ties, snow on the caps and the upper rail) are lit meshes now, same footprint and
      heights (test_maps `_bamboo_pieces`). (this commit) In the wind the kadomatsu's pine sprigs and plum twig lean a little and the fence has a leafy side shoot on about one post in five that does; the posts, culms and tub stay still ("Wind by weather").
- [x] Grass tufts on grass cells (MultiMesh, a small wind sway in the shader). (this commit)
      (this commit) They bend harder in a storm and a gust comes through now and then, from the
      same wind (`wind` uniform, "Wind by weather" in the table). (this commit) They part round
      the farmer: tips within about a cell of the feet bend straight away and a little down,
      fully close in and easing out by a smoothstep, springing back as the farmer walks on
      (`scripts/world3d/parting.gd`: Parting, its GLSL `part_push` in the shader, the `pushers`
      array uniform fed each frame by `FarmWorld.set_farmer` from `Main3D._process`; numbers in
      data/wind.json "part"). The tufts' height share moved from the vertex colour to the UV:
      under the Compatibility renderer the MultiMesh's COLOR read black in the vertex shader, so
      the tips had never swayed. (this commit) The villagers and the dog part them too: their
      sprites join the group `Parting.GROUP`, and `set_farmer` feeds the shader up to `part.max`
      (8) pushers, the farmer first and then the nearest to them; pushes add but never bend a
      tip past `bend`, so the farmer alone looks as before.
- [x] Rice and tall crops as clusters of pixel sprites (the paddies, the field in summer).
      (this commit) Cucumber and tomato vines on stakes join them (two stakes a cell, fruit when ripe).
      stay one sprite. (this commit) Winter paddies: the cut rice stands as stubble in the same
      nine-hill layout (`stalk:rice:0:stubble`, short straw stalks a pixel apart, no rim), and where
      the water still stands between the rows a few flat grey-blue patches lie on the ground
      (`patch:paddy_water`, CropClusters.plant_water). Both fold away or vanish under snow lying on
      them, by the paddy's hold and the crops' own snow rule. Numbers in data/paddy.json. The rice and corn part round the farmer as the grass does
      (Parting; bend 0.22 against the grass's 0.18), so the farmer's legs show between the
      hills when standing in rice.
- [x] Water: a gentle moving surface for the pond and river (`water_surface.gd`: WaterSurface,
      a transparent sheet over the water cells, glints and troughs drifting over the pixel grid,
      lit like the ground). (this commit)
      Ripple rings (`WaterSurface.ripple()`, a uniform array of eight in the sheet's shader, one pixel
      wide, stepping out a pixel at a time, two fade steps, lit like the ground): a strong ring as the
      bobber lands and as a fish bites (then every 0.4 s), a gentle ring every 1.7 s while it waits
      (`Main3D._ring_bobber`). (this commit)
      Rain dimples (this commit): in rain and storm the pond, the village water and the river show many
      small rings popping at random spots (a hash of the cell, a time slot and the clock in the same
      shader, no use of the bobber's eight slots; a dimple grows 0..3 px in its cell, two fade steps),
      more and quicker in a storm (`data/weather_fx.json` dimples: density, life per look; none in
      sun, snow, blizzard or indoors); `Game.dimple_style()`, `FarmWorld.set_rain`, `WaterView.set_rain`.
      Rings at the farmer's feet: the farmer still never walks into the ponds and the
      river (water cells are blocked), but in Kajika-yu's hot spring they wade: a ring spreads round
      them every `ring_every` cells (data/baths.json kajika), getting in and out and moving about,
      by hand or wading to an edge by themselves (`Game.waded`, both views' water sheets; test_baths).
      [x] Winter ice (this commit): in winter outdoors the pond, the village water and the river get
      thin ice along the shore (`WaterIce`, scripts/world3d/water_ice.gd, one piece of shader code
      pasted into both the 3D sheet and WaterView): 2..4 px in from the bank line, ragged (value noise
      every 4 px), pale blue-white with a one-pixel darker rim where it meets the open water, short
      diagonal cracks and frost specks, lit like the ground in 3D. With snow lying, 2 x 2 px flecks of
      snow on it (`snow` 0.85 x the cover, more near the shore). Each 3D quad carries the land round
      its cell (UV2.x, 8 bits); the flat view keeps it in its mask's red channel. The middle of every
      cell stays open (8 px from any side), so the bobber floats on water and fishing is untouched;
      glints, the bobber's rings and rain dimples are drawn on open water only. Numbers and colours in
      `data/snow_cover.json` "ice" (seasons, width, alphas, cracks, frost, snow, colours);
      `Game.ice_style()`, `FarmWorld.set_ice`, `WaterView.set_ice`; none in spring to fall or indoors.
      The ice grows over the winter (`ice.grow`: a day curve thin at the start, widest about day 22, receding
      to the end, +20% under snow cover, capped at 4.4 px; `WaterIce.grown_width`), in both views.
      Tests: test_maps `_water_ice` (and the scene: winter ices the farm pond, spring thaws it),
      test_view2d `_water` / `_check_water`.
      (this commit) Flat view: `WaterView` (scripts/world/water_view.gd), a Sprite2D over the water
      cells of FarmView (the pond) and MapView (the village pond, the river), under the objects. One
      pixel per map pixel, alpha on the water pixels only: a land side keeps its bank and foam line
      still (the sheet starts 3 px in, as in 3D). The shader is the 3D sheet's pattern on the pixel
      centres (glints and troughs drifting, the same speeds, thresholds and colours), with alphas
      0.3 / 0.2 instead of 0.5 / 0.32, since the flat view has no sun term to darken them. The
      constants are copied, not read from data. Ripple rings (this commit): `WaterView.ripple(pos,
      strong)` takes map pixels (a cell's centre is (cell + 0.5) x 16) and fills one of eight slots
      in the same shader loop as 3D (14 px a second, a strong ring 1.3 times that to 34 px, a gentle
      one to 22 px, one pixel wide, two fade steps, the same 0.6 / 0.3 alphas in `ring_color`). The
      bobber drives them from `main_2d.gd` `_ring_bobber`, the 3D timing: a strong ring as it lands
      and as a bite starts, then 0.4 s between strong ones in a bite, a gentle one every 1.7 s while
      it waits. Test: test_view2d `_water` (the sheet covers the water pixels only on the farm pond
      and the town's water, the shader uses TIME) and `_ripples` (a call fills a slot, the rings
      expire); test_maps keeps its snow checks off the sheet.
- [x] Footprints in lying snow (this commit): while `Game.snow_cover` is at least `min_cover` (30) out
      in the open, the farmer, every villager and the dog leave small pressed prints, left and right
      in turn (`side` 0.11 off the line, a step of 0.55 cells apart, turned along the walk), a cool
      blue-grey dent (`color` 5f76ab, alpha 0.95) lit like the ground. `Footprints` (scripts/footprints.gd)
      holds the rules both views share: walkers fed as {id: cell position} (the 3D view reuses
      the walker list `FarmWorld.set_farmer` collects for Parting: the farmer and Parting.GROUP; the flat
      view feeds the farmer, VillagerView.feet() and the dog), a ring of at most `cap` (160) prints, ages
      in game minutes and gone after `life` (90), four times as fast while snow falls (`snowing_rate`:
      fresh snowfall fills them), none on ground that holds under `min_hold` of the snow (tilled and
      wet soil, water), none across a jump (a door), none indoors or in the mine. Cleared on a map
      change (`Main3D._enter_map`, a new view in 2D) and on a new day. 3D: `FootprintLayer`
      (scripts/world3d/footprint_layer.gd), one MultiMesh of flat quads at y 0.025 with a shader that draws
      a pixel-stepped sole and the ground shader's light (`SnowLayer.SUN_SHARE`), no shadows;
      flat: `FootprintView` draws a toe block and a heel block. Numbers: data/footprints.json.
      Screenshot: `--demo --season=winter --map=town@shrine --snow=80 --footprints`
      (a trail already pressed). Tests: test_maps `_footprints`, test_view2d `_footprints`.
      Then (2026-11-07): prints read the snow noise: a print is made only where snow lies at that spot
      (`Footprints.ground_snow`, `SnowLayer.lies` / `noise_at`, the GDScript copy of the shader's snow_at),
      the 3D shader discards a print's pixels on bare or rim pixels (COLOR.r carries the ground's hold),
      the flat view skips a print the snow has thinned from; size 0.38 x 0.58, colour 506aa8 for the 480 x 270 picture.

### 3. Light and atmosphere
- [x] Night: real warm lights at lanterns, windows and the festival stalls, the tint lighter.
      Done so far (FEEDBACK item 6): a darker deep blue night with a smooth dusk / dawn in
      data/light.json, and the house windows and shoji doors glow warm (NightLights overlay).
      Then warm pools on the ground under windows and round the stone lanterns, the
      lanterns' fire boxes glowing, the glow kept off figures in front.
      Then real lights: NightLamps, at most 8 OmniLight3Ds without shadows at the lit windows,
      stone lanterns and festival lights nearest the view's middle (data/light.json "lamps"),
      their colour divided by the tint so they land warm; the ground, water and grass left to
      the drawn pools; the night blue a touch lighter (46529a); the festival's lights and
      stalls lighting the ground in both views (NightLights.festival_pools). (this commit)
      Pale plaster takes them too (this commit): the tint multiplies the picture after the
      lights, so nothing under it can be brighter than the tint (46529a) and near-white
      plaster had no room left for the lamps. NightLights now adds a warm wash
      (`wall_wash`, data/light.json "pools" → "wall") on the wall round every lit window and
      shoji door over the tint, like the pools, in its own pass after the copy; its shader
      keeps it to pale pixels (the copy's blue over the tint's blue between pale_from and
      pale_full), so plaster and paper take it and dark boards, posts, roofs and the ground
      (lit by the real lamps and the pools) do not; the pane itself is left out; figures in
      front are drawn back. The night sun, the tint, the ground and the day are unchanged.
      Earthen and yakisugi walls take them too (this commit): their red already sat at the
      tint's cap and the pale wash skipped them, so `NightLights.finish_wash` (data/light.json
      "pools" → "wall" → "finishes") adds their own: a soft warm glow on the timber look's
      earthen plaster (`earth`), a faint warm-grey sheen on the charred boards (`board`), so
      they stay dark wood. The pieces are cut to the material (LitSpots.wall_look: clear of
      the skirt, rails and beam, within the wall, round every front post) and its shader keeps
      them to warm, not pale pixels (red over the tint above green and blue), so roofs, posts,
      the ground, the plaster's result, figures and the day are unchanged.
      Sprites take the world's light (this commit): they stay unshaded (crisp, as drawn) but
      take a share (0.45) of the sun's colour by the clock, golden morning and evening, plain
      at noon, at night, in rooms, mines and under cloud, only ever holding green and blue back
      (SpriteLight, data/light.json "sprites"; the crop clusters too); and at night a figure
      near a lit window, door, stone lantern or festival light is drawn back over the tint with
      warm light added in proportion to its own colours (at first NightLights' last pass, "Warmth"), so
      it reads warm by the light and stays blue in the dark. Sun-and-shadow on the sprites was
      left out: Occluders' boxes are the only cheap query and hold the houses but not the trees
      or the roofs' outline, so it would not match the shadows on the ground.
      The field takes the same night lift (2026-11-07): crop sprites, the CropClusters plants,
      items lying on the ground, forage, eggs and the other unshaded field sprites near a light
      take warm light added in proportion to their own colours (at first in the Warmth pass,
      before the figures), by the same rule and numbers (`SpriteLight.field_lifts`, measured at the middle of each
      picture; worked out once a game minute or when the field changes, only projected per
      frame), their own pixels times the warm colour, so the pool under them is not counted
      twice. Since 2026-11-08 the field's lift has its own pass before the pools, from its own
      copy of the tinted picture: a pixel takes it only where that copy shows the picture's own
      texel as the 3D view draws it (within data/light.json sprites.lift.match), so a plant, a
      fence, a figure or rain in front of a lit plant keeps its own pixels; a cluster plant's
      quad follows its sway and parting (the plants sway on `CropClusters.clock`, and
      `CropClusters.tip_shift` is the shader's math in GDScript).
      The figures' lift keeps to their own pixels too (2026-11-08): the "Warmth" pass is gone;
      the farmer, villagers, animals and the dog (with what they hold, not the marks over them)
      take the same lift (same numbers, measured at the middle of their picture) in a layer of
      their own, "FigureLift", right after the field's and reading the same copy, so a figure
      behind a plant, a fence or a building corner takes it only where it shows and the
      occluder keeps its pixels. Its own allowance `bloom` (data/light.json sprites.lift.bloom
      0.024) lets the copy be that much brighter than the texel, as the 3D view's glow round a
      lit window lies on a figure standing by it (measured up to +0.041 red by Tome's window;
      without it 3-7 % of a farmer's pixels went unlifted). A lifted figure is drawn back over
      the glows from the copy, as the old pass did. A figure seen through a building faded
      see-through takes no lift there.
      The flat view takes the same light (this commit): `FlatLight` (scripts/world/flat_light.gd)
      gives the farmer (and what the farmer carries), the villagers (and what they hold), the
      animals, the dog, the eggs, the crops and the tall crops' and paddies' plants, items lying
      or in flight, forage and story props the sun's share by the clock and the warm night lift
      by SpriteLight's own rules (sun_tint, spots_of from the map's NightView spots, lift_at at
      the middle of the picture, as high as the 3D sprite's). Each picture is drawn with the
      modulate sun x (1 + warm x lift / tint), so under the CanvasModulate night tint it comes
      out as the 3D one, own x sun x tint + own x sun x warm x lift; a modulate touches only the
      picture's own pixels, so whole pixels stay crisp and whatever stands in front keeps its
      own. The only flat-only number is the tint's floor (data/light.json
      sprites.lift.flat_floor 0.05, as NightView's shader). The ground, fences, roofs, doors
      and the map's boxes stay as drawn (the 3D view's meshes); the marks (charge pips, the
      bite's "!", note puffs) and the mine lantern too. No buildings stop a light in the flat
      view (no Occluders there, as its pools).
      Stone lanterns wash the walls (2026-11-07): a lit lantern standing in front of a house
      wall (one with lit windows, `NightLights.lamp_walls`) adds the same kind of soft warm disc
      on it (`lamp_wash`, data/light.json "pools" → "wall" → "lamp"), centred on the point of
      the wall square to its fire box, smaller than a window's (`reach` 1.0 against 1.6) and
      weaker (the material's own strength and colour times `share` 0.6), fading linearly to
      nothing `out` 1.6 cells from the wall; plaster through the pale pass, earthen plaster and
      charred boards through the finish pass, cut to the wall's ends, the finish's bands and
      posts and round the panes; a building between the fire box and the wall drops it. Two
      lanterns now stand by village walls so it shows: by Tome's timber house and by the
      clinic's door.
      The festival decorations are lit meshes since
      FestivalMeshes / StallWares; only what gives light (lantern paper, flames) is unshaded.
- [x] Morning and evening sun colour and angle following the clock (data/light.json "sun",
      `Game.sun_light`, `Main3D._aim_sun`: low orange sun from the lower left at 5:30, golden
      morning, high plain noon, golden evening from the upper left, back to the plain night
      sun once the dusk tint has put the shadows out; rooms, mines and clouded days keep the
      plain colour). (this commit)
      The sky colour behind the land follows the clock outdoors too (this commit:
      data/light.json "background", `Game.sky_color`, `Game.sky_background`, applied by
      `Main3D._update_tint`): dawn purple to peach, the day blue 8fc6e8 at noon, golden at
      17:30, mauve at dusk, deep blue at night; greyer and darker under cloud. Rooms and mines
      keep their own background. The sky shows only over the rim near the north and west
      edges, above the mountain backdrop (below); in the middle of a map the land hides it. The sprites
      (unshaded) take a share of the sun's colour since "Sprites take the world's light".
- [x] Optional: a distant mountain backdrop and light haze far off. (this commit:
      data/backdrop.json, scripts/world3d/backdrop.gd, README → Camera) On the seven outdoor
      maps the land past the north and west edges stops at a 3-cell rim with a thinner wood;
      two ridge layers stand far out and below the ground's level, so the fixed medium lens
      (16° down at the frame's top) looks over the rim onto them from near those edges, the
      sky's colour above the peaks. Flat coloured by season, hazed with the sky by the clock
      (the far layer more), feet fading into it, snow caps in winter. Not in rooms or the mine.

- [x] Hearth smoke at meal times: thin pale smoke rising from the farmhouse's ridge and every
      village house's roof, 6:00-8:30 and 17:00-19:30 by the clock, fading in and out at each
      end; the puffs drift with the wind and a storm buries them (HearthSmoke,
      scripts/world3d/hearth_smoke.gd; numbers in data/smoke.json). Outdoor maps only, separate
      nodes (not in occlude or MeshCache). The flat view has it too (SmokeView, scripts/world/smoke_view.gd:
      pixel puffs climbing from the same vents seen from above; the timing, fade, storm rule, vents
      and a puff's path are SmokeRules, scripts/smoke_rules.gd, shared by both views).
      (this commit)
      2026-11-13: a 3D puff is a smooth sphere (data `sides` / `rings`), so a puff near the camera
      reads as soft smoke, not a faceted stone; and the smoke fades with its own house while the
      house is see-through in front of the farmer (down to `faded_keep`, 0.2 of its opacity, in
      step with the walls: SmokeRules.house_keep, Occluders.fade_at), so it never hangs whole over
      a roof that is barely there. The flat view has no see-through houses, so it is unchanged.
      2026-11-13: each smoke reads the fade of its own house only (an Occluders tag: FarmWorld.FARM_HOUSE,
      MapWorld.house_tag), so a tree or neighbour whose box covers its vent never fades it.

- [x] Seasonal drifting life: cherry petals in spring, maple / persimmon leaves in fall, fireflies on
      summer nights, outdoor maps only, in both views, on the same wind as the rice and smoke
      (DriftRules, DriftLayer / DriftGlow, DriftView; data/drift.json). (this commit)

- [x] Small birds: swallows by day in spring and summer, crows flying home at dusk, a heron by the
      water in the morning, sparrows by the houses (BirdRules, BirdArt, BirdLayer, BirdView;
      data/birds.json). (this commit)

- [x] Morning mist (asagiri): soft low sheets lying over the water (rivers, ponds, the farm's pond)
      and the rice paddies at dawn, thickest 5:00-6:30, thinning to nothing by 8:00; most in spring
      and fall, a little in summer, in winter over open water only; none in a storm, a blizzard or
      indoors, thin in rain and wind. No volumetric fog (Compatibility): in 3D flat horizontal quads
      in one MultiMesh (MistLayer) whose shader fades each from the middle out and breaks it into
      wisps with a slow world-locked noise, unshaded and never writing depth, drifting on the wind of
      data/wind.json; over the paddies they lie over the rice's tips by season. Coloured toward the
      dawn sky's hue (lavender before sunrise, peach at sunrise) under the day / night tint. The flat
      view draws each sheet as stepped ellipses (MistView). Rules in MistRules, numbers in
      data/mist.json. (this commit)

- [x] Breath in the cold (this commit): on cold mornings and evenings the figures outdoors breathe out small pale
      puffs from the mouth, on the side they face: the farmer, every villager and the walking child, the grown
      animals and the dog. Winter all day (milder at midday, stronger at dawn and after dusk), the last ten days of
      fall and the first seven of spring only before about 8:00; rain halves it, a storm or a blizzard hides it; none
      indoors, in the mine or under the greenhouse glass. Each figure has its own gap of 2..4 s (from its id, so no two
      puff in step), a puff rises a little, drifts on the wind and fades in about a second; the farmer puffs faster
      running or tired. Pure rules in BreathRules (data/breath.json), drawn by BreathLayer in 3D and BreathView in the
      flat view (whole pixels, sorted with the figures; 2026-11-12 limits closed). Test: test_breath.

### 4. Characters (needs the user's decision on who draws)
- [x] Larger, more detailed farmer and villager sprites, four or eight directions. (d2d8064:
      the user asked the agent to refine the code-drawn placeholders for now; real art later.
      `scripts/art/figure_art.gd` (FigureArt): 24 x 32 figures (were 16 x 24) about 2.6 heads
      tall, drawn part by part with an outline round each part, light from the upper left. Four
      directions from two drawings (front three-quarters to the lower left, back to the upper
      left, mirrored for Right / Up); eight would need diagonal facings, which the grid rules
      don't have. The farmer in an indigo noragi with kasuri flecks and a white collar band, a
      straw rope belt, slate monpe gathered at the ankle, jika-tabi, a red tenugui knotted
      behind and a straw hip basket. Villagers: kimono with obi, cord and drum bow, happi with
      a collar band and a crest on the back, shirt and shorts; hair bun with a pin, short, a
      hachimaki, long and tied, a wide straw hat; `build` in the look: elder (stooping a
      little: Tome, Kiku, Genzo) or child (shorter: Kota, Nana). 3D sprites at
      `FarmWorld.FIGURE_PX` 0.04, so the farmer stands about 1.17 units (was 1.08), a pixel
      about 1.5 screen pixels at the medium lens. Eight directions since 2026-11-29 (the user): walking a grid diagonal is straight down, up or across on screen, so the farmer's walking poses (FarmerAnim.TURNED_POSES: idle, walk, run, tired, hold; and, from a second pass the same day, carrying a little one in the arms and eating or drinking) have three more pictures, `FigureArt.draw_view` "face" (down-right, toward the eye: both eyes, the legs side by side, the stepping foot a pixel lower, the arms swinging a pixel up and down), "away" (up-left, from behind) and "side" (down-left in profile, mirrored for up-right); `Player.heading` (eight ways) picks them, `facing` (four) still says where tools and E act, and every pose that works a cell (tools, fishing, the goldfish scoop, a seat) keeps the four pictures, its three-quarter view already turned to that cell. Cradled straight on the little one sits before the belly on both hands, from behind up over the left shoulder, in profile before the chest (FigureArt.cradle_at's `view`); eating straight on the figure's left hand is at the mouth with the morsel or cup, from behind at the cheek, in profile before the face. Villagers walk the grid's ways and keep four. Keys `player:<front|back|face|away|side>:...`; `--walk=down+right`. Test: test_view2d `_figure`. Flat view: the farmer is the same FigureArt
      picture now (`Player`: a Sprite2D "Figure", feet 2 px below the spot like the villagers', FarmerAnim
      picking pose and frame: walk, run, tired, hold, fish, eat, drink); the carried item, the rod line,
      the lantern and the "!" are placed from the picture's rows. Test: test_view2d `_figure`.
      Since 2026-11-12 the flat view's standing figures sort by their feet, further south in
      front (`FigureLayer`, the map view's last child, y-sorted): the farmer (moved into each new
      view's layer), the villagers and the child (VillagerView), every animal and the dog (a node
      each in AnimalView, the eggs under them all) and the birds on the ground; each origin is 2 px
      above the picture's bottom row (FigureLayer.FOOT), the farmer's and villagers' spot. What the
      farmer carries, the lantern, the rod line and the "!" are the Player's own drawing, so they go
      with him; his contact shadow is drawn on the ground under every figure. The thrown item, the
      fliers' pass, the weather, the night tint and the HUD stay over them. Test: test_view2d
      `_figure_sort`.)
      The farmer's look is chosen on a new game (2026-11-08): hair style (tenugui, short, topknot,
      long and tied, hachimaki, straw hat), hair color, skin tone and clothes (noragi, collar band,
      monpe, head cloth and jika-tabi colours as one set), from data/farmer_looks.json through
      `FarmerLooks.figure_look`; the first choice of each part is `FigureArt.FARMER_LOOK`, so the
      default is pixel for pixel the old farmer. The body plan stays the adult one for every look
      (no gendered builds). PlaceholderArt keys stay `player:...`; the cache adds the look's
      signature for any look but the default (`FarmerLooks.cache_key`). Test: test_title `_looks`.
- [x] Animals in the same style. (36d42c6: `scripts/art/animal_art.gd` (AnimalArt) draws hens, chicks, Japanese Black cows and calves, cream-wool sheep, shorn sheep, lambs and the shiba-like dog at twice the farmer's pixel density (`AnimalArt.SCALE`; the layer sets `pixel_size = PX / SCALE`, so world sizes stay), in three tones lit from the upper left, with a warm dark rim. Keys `animal:<kind>:<pose>:<frame>[:<dl|dr|ul|ur>]`: four facings for the diagonal camera (front, back; right = left mirrored), the whole figure tilted a little so the near end stands lower; `AnimalArt.facing_of` turns a step into a facing. States kept: idle (head lift, ear flick), peck / graze, walk (diagonal leg pairs), sick (lying, dull, eyes shut), the dog sitting, wool or shorn, young. Only the dog held in the arms keeps its small old picture. Flat view: `AnimalView._draw_animal` draws them at half size. Test: test_animals `_animal_art`.)
- [x] Tool swings and their effects (2026-11-12, this commit): the farmer had no pose for a tool, so a
      swing only changed the cell. Now each tool has a two-frame swing (wind-up, blow; FigureArt
      `swing_<tool>`, FarmerAnim via `Game.swing_pose()`), the farmer stands still through it, and on
      the blow short pixel bits fly from the cells it met (see Done -> Tool-use effects). The cell's
      rule still resolves on the press, so the cell changes 0.12 s before the blow lands. Test:
      test_tool_fx; `--demo --swing=<tool>`.
      (2026-11-12, this commit) Now the cell, the mine's rock or soft spot and the tool's sound all
      land on the blow with the bits; seeds have a scatter pose; a held charge shows the wind-up;
      snow bits are blue-grey so they read on white; the blow frames' tool heads (hoe, axe, sickle
      tip, the can's spout and water) had been drawn past the picture's left edge and were lost in
      every facing, now they sit inside it. Facings checked in frames, both views (`--swing=<tool>:<up|down|left|right>`):
      the tool is always in the near hand and goes out on the facing side; in the flat view, down and
      up still point the tool sideways (the 3/4 pictures face down-left / up-right, as for walking).
      (2026-11-13, this commit) The seed bits are 2 px, pale cream and gold, so they read on the soil
      and the grass at 480 x 270 (were 1-1.5 px); the sowing's falling seeds and the pinch in the hand
      are 2 x 2 bits too, the pinch drawn over the sleeve (it was hidden under the arm). `--charge=<tool>`
      holds the wind-up for framing; checked in frames, both views.
- [x] Keep the blob shadows, or switch to real sprite shadows (test how billboards cast). (f261048: real shadows won; `SpriteShadow`, data/light.json "sprite_shadows", see the Done table)

### 5. Finish
- [x] UI pass in the same warm style (paper, wood) at the new look. (this commit: `scripts/ui/ui_style.gd` (UiStyle) is the one source of panels and ink colours; the frame art `ui:frame:paper|wood` is now a 32 x 32 nine-patch with a tiling 24 x 24 centre: washi speckle and long fibres, wood grain and plank seams; checked by test_menu `_shared_style`)
- [x] Trailer-ready screenshots: a set of fixed views to compare before and after each step. (this commit: data/showcase.json, tools/showcase.py, README → Showcase)

## How to continue
1. Read this file, then the top WORKLOG entries.
2. Take the first unticked item above; ask the user first if it says so.
3. Before changing anything, take "before" screenshots of the views it touches
   (`--write-movie`, AGENTS.md → Screenshot) to compare with afterwards.
4. Build it, check it in all the conditions listed above, add tests for its rules.
5. Tick it here with the commit hash, add the WORKLOG entry, commit.
