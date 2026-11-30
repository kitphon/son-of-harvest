class_name SpriteLight
extends RefCounted
## The light of the world on the pixel sprites of the 3D view (the farmer, villagers, animals,
## the dog, the field's objects and the crop clusters). The sprites stay unshaded, so their
## pixels stay as drawn, crisp and evenly lit; two cheap, steady touches tie them to the light
## round them instead (data/light.json "sprites"):
##  - by day a share of the sun's colour by the clock (Game.sun_light): `sun_tint` is the sun's
##    colour over the plain noon sun (`ref`, the measured SUN_COLOR), so noon, the night, rooms,
##    mine floors and clouded days (all the plain colour) are white and leave the picture as it
##    was, and the golden morning and evening take `share` of the sun's warmth (blue and green
##    held back, never brightened, so nothing washes out). Main3D sets it each game minute on
##    every sprite in GROUP (their modulate's colour; its alpha stays the occluders' and the
##    note puffs') and on the CropClusters (their `sun` uniform); a sprite made later takes `now`.
##  - at night a warm lift from the nearby lit windows, shoji doors, stone lanterns and festival
##    lights (`lift_at`, the same spots as NightLamps): NightLights adds `warm` times the lift to
##    each figure near one (NightLights.figure_lifts) in proportion to its own colour (its
##    picture's pixels), only where the picture shows that figure's own pixel, so a villager by a
##    lit window reads warm, one in the dark stays blue, and a fence in front keeps its pixels.
##    The field's crops, cluster plants, items and objects take it too (`field_lifts`).
## No sun-and-shadow on the sprites: the only cheap scene query is Occluders' boxes, which hold
## the houses but not the trees, the fences or a hip roof's real outline, so a sprite would
## darken where the ground shows no shadow (WORKLOG 2026-11-07 "Sprites take the world's light").
## The one touch of the sun's direction on them: a rim of light when the low sun stands behind a
## figure (`rim_at`, NightLights' FigureRim), only a thin line, dropped past a house or tree's box.

const GROUP := "sun_sprites"

## The sun's share on the sprites now (Main3D sets it each game minute; white until then).
static var now := Color.WHITE
static var sun_share := Color.WHITE   # the sun's share alone, without DayLight's daylight (apply)


## The rules, data/light.json "sprites" (Game.light_data() in the game; tests pass their own).
static func rules_of(light: Dictionary) -> Dictionary:
	return light.get("sprites", {})


## The colour a sprite is multiplied by for a sun of colour `sun` by `rules`: each channel the
## sun's over the plain sun's (`ref`), at most 1, `share` of the way from white.
static func sun_tint(sun: Color, rules: Dictionary) -> Color:
	var ref := Color(str(rules.get("ref", "ffedcc")))
	var share := clampf(float(rules.get("share", 0.5)), 0.0, 1.0)
	var f := func(s: float, r: float) -> float: return lerpf(1.0, clampf(s / maxf(r, 0.01), 0.0, 1.0), share)
	return Color(f.call(sun.r, ref.r), f.call(sun.g, ref.g), f.call(sun.b, ref.b))


## Makes `s` take the sun's share (FarmWorld.make_sprite does it for every sprite).
static func lit(s: SpriteBase3D) -> void:
	s.add_to_group(GROUP)
	_paint(s, now)


## Keeps `s` as drawn: a mark over the world (the charge pips, the bite's "!", a note puff) or
## something that gives light (the mine lantern).
static func unlit(s: SpriteBase3D) -> void:
	s.remove_from_group(GROUP)
	_paint(s, Color.WHITE)


## Sets the sun's share `c` on every sprite in GROUP and every CropClusters of `tree`.
static func apply(tree: SceneTree, c: Color) -> void:
	var d := DayLight.color   # the clock's daylight in the scene (DayLight; white on the screen tint)
	sun_share = Color(c.r, c.g, c.b, 1.0)
	now = Color(c.r * d.r, c.g * d.g, c.b * d.b, 1.0)
	for n in tree.get_nodes_in_group(GROUP):
		if n is SpriteBase3D:
			_paint(n, now)
		elif n is CropClusters:
			n.set_sun(now)


static func _paint(s: SpriteBase3D, c: Color) -> void:
	s.modulate = Color(c.r, c.g, c.b, s.modulate.a)


## The lights a figure can take at night: {pos, energy, normal} (normal zero round a lantern or a
## festival light; a window's lit side otherwise) from the lit windows and stone lanterns of
## `worlds` (FarmWorlds, lit `glow`) and the festival lights of `fests` (standing out `dark`), by
## `rules` ("sprites" → "lift"). A window's light sits `out` cells in front of its pane.
static func spots_of(worlds: Array, fests: Array, glow: float, dark: float, rules: Dictionary) -> Array[Dictionary]:
	var lr: Dictionary = rules.get("lift", {})
	var out: Array[Dictionary] = []
	if glow > 0.0:
		var out_w := float(lr.get("out", 0.3))
		for w in worlds:
			for win in w.windows:
				out.append({"pos": win.pos + win.normal * out_w, "energy": float(lr.get("window", 1.0)) * glow,
					"normal": win.normal, "own": win.pos})
			for l in w.lamps:
				out.append({"pos": l.pos, "energy": float(lr.get("lamp", 1.0)) * glow, "normal": Vector3.ZERO, "own": l.pos})
	if dark > 0.05:
		for f in fests:
			for g in f.glows:
				var k := float(lr.get("line", 0.6)) if str(g.get("pool", "round")) == "line" else 1.0
				out.append({"pos": g.pos, "energy": float(lr.get("festival", 0.8)) * dark * k, "normal": Vector3.ZERO, "own": g.pos})
	return out


## How much warm light a figure whose middle is at `at` takes from `spots` (spots_of), 0 ..
## "lift" → max: each spot within `range` cells gives its energy times (1 - distance / range)²,
## a window only to its lit side; `occ` (Occluders, or null) drops a spot a solid building stands
## between (a building faded see-through lets through its fade).
static func lift_at(at: Vector3, spots: Array, rules: Dictionary, occ: Occluders = null, toward_eye := Vector3.ZERO) -> float:
	return float(light_at(at, spots, rules, occ, toward_eye).k)


## `lift_at`'s lift `k` and where it comes from: `dir`, the lights' directions from `at` (unit
## vectors) summed by the same weights over their sum, so it is a unit vector toward one light
## and shorter when lights round the figure pull different ways (0 with none). The figures'
## normal maps turn it into a lit side (SpriteNormals, NightLights' FIELD_SHADER).
static func light_at(at: Vector3, spots: Array, rules: Dictionary, occ: Occluders = null, toward_eye := Vector3.ZERO) -> Dictionary:
	var lr: Dictionary = rules.get("lift", {})
	var reach := maxf(float(lr.get("range", 2.4)), 0.01)
	var back := clampf(float(lr.get("backlit", 1.0)), 0.0, 1.0)
	var eye := Vector3(toward_eye.x, 0.0, toward_eye.z).normalized()
	var k := 0.0
	var dir := Vector3.ZERO
	for s in spots:
		var d := at.distance_to(s.pos)
		if d >= reach:
			continue
		var n: Vector3 = s.normal
		if n != Vector3.ZERO and (at - s.own).dot(n) <= 0.0:
			continue   # behind the window's wall
		var seen := 1.0 if occ == null else NightLights.light_reaches(at, s.own, occ)
		var f := 1.0 - d / reach
		var e := float(s.energy) * f * f * seen * facing(at, s.pos, eye, back)
		k += e
		var to: Vector3 = s.pos - at
		if to.length() > 0.01:
			dir += to.normalized() * e
	if k > 0.0:
		dir /= k
	return {"k": minf(k, float(lr.get("max", 0.6))), "dir": dir}


## How much of a light at `light` lands on the side of a picture at `at` the eye sees (a
## billboard always shows the camera its face): all of it with the light on the eye's side of it,
## `back` with the light straight behind it (a rim of light only; the playtest of 2026-11-30: the
## farmer between the temple's lit door and the camera glowed as if lit from the front), in
## between by the angle on the ground. `eye` (flat, unit; zero: no telling) points toward the eye.
static func facing(at: Vector3, light: Vector3, eye: Vector3, back: float) -> float:
	var to := Vector3(light.x - at.x, 0.0, light.z - at.z)
	if eye == Vector3.ZERO or to.length() < 0.05:
		return 1.0
	return lerpf(back, 1.0, (to.normalized().dot(eye) + 1.0) * 0.5)


## How far behind a picture at the eye's side a light shining from direction `to` (toward the
## light, any length; only its ground part counts) stands, 0 (beside it or on the eye's side) .. 1
## (straight behind), by `rr` ("sprites" → "rim"): nothing up to `from`, all of it at 1. `eye`
## (flat, unit; zero: no telling, 0) points toward the eye.
static func behind(to: Vector3, eye: Vector3, rr: Dictionary) -> float:
	var flat := Vector3(to.x, 0.0, to.z)
	if eye == Vector3.ZERO or flat.length() < 0.05:
		return 0.0
	var from := clampf(float(rr.get("from", 0.2)), 0.0, 0.95)
	return clampf((-flat.normalized().dot(eye) - from) / (1.0 - from), 0.0, 1.0)


## The sun's share of the rim (before its shade): `sun` of rr times how strong its shadows are
## (`shadow`, Game.sun_shadow: none at night, under cloud or indoors) times how low it stands:
## all of it at `low`[0] degrees above the ground or lower, none from `low`[1] up (a high sun
## behind a figure lights its top, not its outline).
static func sun_rim(elevation: float, shadow: float, rr: Dictionary) -> float:
	var low: Array = rr.get("low", [12.0, 40.0])
	var lo := float(low[0])
	var hi := maxf(float(low[1]), lo + 0.01)
	return float(rr.get("sun", 0.0)) * clampf(shadow, 0.0, 1.0) * clampf((hi - elevation) / (hi - lo), 0.0, 1.0)


## The sun's part of the rim for a sun pose `s` (Game.sun_light) with shadows `shadow` strong
## (Game.sun_shadow; 0 indoors) by `rules` ("sprites"): {to (toward the sun), k (sun_rim), color},
## or empty when it gives none (at night, under cloud, high, indoors). Both views use it.
static func sun_part(s: Dictionary, shadow: float, rules: Dictionary) -> Dictionary:
	var k := sun_rim(float(s.elevation), shadow, rules.get("rim", {}))
	if k <= 0.0:
		return {}
	return {"to": -Game.sun_direction(s), "k": k, "color": s.color}


## Whether the sun from direction `to` (toward it, unit) reaches a figure whose middle is at `at`
## past `occ`'s things (houses, the coop and barn, trees, the torii; their boxes, whatever their
## fade: a tree faded for the eye still shades): 0 under one or behind one, else 1.
static func sun_reaches(at: Vector3, to: Vector3, occ: Occluders) -> float:
	if occ == null:
		return 1.0
	var far := at + to.normalized() * 40.0
	for i in occ.count():
		var box := occ.box_of(i)
		if box.has_point(at) or box.intersects_segment(at, far) != null:
			return 0.0
	return 1.0


## The rim of light round a figure lit from behind (the HD-2D look: a low sun or a lantern behind
## a figure outlines it in light; data/light.json "sprites" → "rim"): `k` how strong, `dir` where
## from (world; the screen direction picks which edges take it) and `lamp` the lamps' share of it
## (0 the sun's colour .. 1 the lamps'). `sun` is {to (toward the sun, unit), k (sun_rim)} or
## empty; `spots` the night's lights (spots_of), each within `range` cells giving its energy times
## (1 - distance / range)² times how far behind the figure it stands (`behind`), a window only to
## its lit side, a building between dropping it (as light_at), times `lamp`.
static func rim_at(at: Vector3, spots: Array, sun: Dictionary, rules: Dictionary, occ: Occluders = null, toward_eye := Vector3.ZERO) -> Dictionary:
	var rr: Dictionary = rules.get("rim", {})
	var lr: Dictionary = rules.get("lift", {})
	var eye := Vector3(toward_eye.x, 0.0, toward_eye.z).normalized()
	var ks := 0.0
	var dir := Vector3.ZERO
	if not sun.is_empty() and float(sun.k) > 0.0:
		var to: Vector3 = (sun.to as Vector3).normalized()
		ks = float(sun.k) * behind(to, eye, rr)
		if ks > 0.0:
			ks *= sun_reaches(at, to, occ)
		dir += to * ks
	var kl := 0.0
	var reach := maxf(float(lr.get("range", 2.4)), 0.01)
	var lamp := float(rr.get("lamp", 0.0))
	if lamp > 0.0:
		for s in spots:
			var d := at.distance_to(s.pos)
			if d >= reach:
				continue
			var n: Vector3 = s.normal
			if n != Vector3.ZERO and (at - s.own).dot(n) <= 0.0:
				continue
			var to: Vector3 = s.pos - at
			var b := behind(to, eye, rr)
			if b <= 0.0:
				continue
			var seen := 1.0 if occ == null else NightLights.light_reaches(at, s.own, occ)
			var f := 1.0 - d / reach
			var e := float(s.energy) * f * f * seen * b * lamp
			kl += e
			if to.length() > 0.01:
				dir += to.normalized() * e
	var k := ks + kl
	if k > 0.0:
		dir /= k
	return {"k": minf(k, float(rr.get("max", 0.8))), "dir": dir, "lamp": kl / k if k > 0.0 else 0.0}


## Whether `s` is a figure (NightLights.FIGURES: the farmer, villagers, animals) or part of one
## (a held item, a note puff): those take the figures' own lift, not the field's.
static func in_figure(s: Node) -> bool:
	var n := s
	while n != null:
		if n.is_in_group(NightLights.FIGURES):
			return true
		n = n.get_parent()
	return false


## Where a field sprite's light is measured: the middle of its picture (its item rect, y up).
static func middle(s: SpriteBase3D) -> Vector3:
	return s.global_position + Vector3.UP * s.get_item_rect().get_center().y * s.pixel_size


## The field's share of the night lift, by the same rule as the figures' (`lift_at`): every lit
## sprite of `sprites` (GROUP: crops, items lying on the ground, forage, eggs, story props) that
## is shown and not a figure or part of one, and every plant of the CropClusters in `clusters`,
## each measured at the middle of its picture. Only the ones that take some (over 0.01) are
## listed: {sprite, at (its position then), mid, k} or {crops, plant (its CropClusters.planted
## entry), tex, root, mid, k}. A plant its cell's snow may fold away (a hold, snow lying) takes
## none. NightLights works this out once a game minute (or when the field changes), not per frame.
static func field_lifts(sprites: Array, clusters: Array, spots: Array, rules: Dictionary, occ: Occluders = null, toward_eye := Vector3.ZERO) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if spots.is_empty():
		return out
	for s in sprites:
		if not (s is Sprite3D) or s.texture == null or not s.is_visible_in_tree() or in_figure(s):
			continue
		var mid := middle(s)
		var k := lift_at(mid, spots, rules, occ, toward_eye)
		if k > 0.01:
			out.append({"sprite": s, "at": s.global_position, "mid": mid, "k": k})
	for cc in clusters:
		if not (cc is CropClusters) or not cc.is_visible_in_tree():
			continue
		for p in cc.planted:
			if float(p.hold) > 0.0 and cc.snow_cover() > 0.0:
				continue
			var tex := PlaceholderArt.tex(p.tex)
			var root: Vector3 = cc.global_transform * (p.pos as Vector3)
			var mid := root + Vector3.UP * (tex.get_height() * FarmWorld.PX * float(p.size) / 2.0)
			var k := lift_at(mid, spots, rules, occ, toward_eye)
			if k > 0.01:
				out.append({"crops": cc, "plant": p, "tex": tex, "root": root, "mid": mid, "k": k})
	return out
