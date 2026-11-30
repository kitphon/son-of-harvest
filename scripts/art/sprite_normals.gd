class_name SpriteNormals
extends RefCounted
## Normal maps for the pixel pictures, so a light beside a figure lights the side that faces it
## (the HD-2D look: flat pixel art that still turns its shoulder to a lantern). Worked out from
## the picture alone, so any picture gets one: the code-drawn placeholders now and a hand-drawn
## PNG later. A picture that brings its own (a texture with the meta `normal_map`, e.g. an
## artist's or Laigter's `<name>_n.png` set by the loader) keeps that one.
##
## How (data/light.json "sprites" -> "normals"): every opaque pixel's height is a rounded bevel
## by its distance from the outline (a quarter circle `round` pixels wide, so the figure reads as
## a rounded body, flat in the middle and turned away at the edges), plus `detail` times its
## brightness (the drawn outlines and the shade tones sink a little, so the parts stand apart);
## the normal is the height's slope times `depth`. Stored as the usual RGB normal map: x right,
## y up (the picture's top), z toward the eye; transparent pixels face the eye.

const _CACHE_MAX := 1024
static var _cache := {}      # texture instance id -> [texture, normal texture]
static var _canvas := {}     # texture instance id -> [texture, CanvasTexture]


## The rules, data/light.json "sprites" -> "normals" (tests pass their own).
static func rules_of(light: Dictionary) -> Dictionary:
	return (light.get("sprites", {}) as Dictionary).get("normals", {})


static var _rules: Variant = null


## data/light.json's rules, read once (no Game here, so tools and tests can name this class).
static func rules() -> Dictionary:
	if _rules == null:
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/light.json"))
		_rules = rules_of(d) if d is Dictionary else {}
	return _rules


## The normal map of picture `tex` (cached by the texture; the meta `normal_map` wins).
static func of(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	if tex.has_meta("normal_map"):
		return tex.get_meta("normal_map")
	var id := tex.get_instance_id()
	var hit: Array = _cache.get(id, [])
	if not hit.is_empty() and is_same(hit[0], tex):
		return hit[1]
	if _cache.size() >= _CACHE_MAX:
		_cache.clear()
	var img := tex.get_image()
	if img == null:
		return null
	var n := ImageTexture.create_from_image(make(img, rules()))
	_cache[id] = [tex, n]
	return n


## `tex` with its normal map, for a 2D draw whose shader reads NORMAL_TEXTURE (NightLights' lift).
static func canvas(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var id := tex.get_instance_id()
	var hit: Array = _canvas.get(id, [])
	if not hit.is_empty() and is_same(hit[0], tex):
		return hit[1]
	if _canvas.size() >= _CACHE_MAX:
		_canvas.clear()
	var ct := CanvasTexture.new()
	ct.diffuse_texture = tex
	ct.normal_texture = of(tex)
	_canvas[id] = [tex, ct]
	return ct


## The normal map of picture `img` by `rules` (round, depth, detail).
static func make(img: Image, rules: Dictionary) -> Image:
	var src := img.duplicate() as Image
	if src.is_compressed():
		src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	var w := src.get_width()
	var h := src.get_height()
	var r := maxf(float(rules.get("round", 3.0)), 0.5)
	var depth := float(rules.get("depth", 2.0))
	var detail := float(rules.get("detail", 0.3))
	var dist := edge_distance(src, int(ceil(r)) + 1)
	var height := PackedFloat32Array()
	height.resize(w * h)
	for y in h:
		for x in w:
			var i := y * w + x
			if dist[i] <= 0:
				continue
			var t := clampf(float(dist[i]) / r, 0.0, 1.0)
			var c := src.get_pixel(x, y)
			height[i] = sqrt(1.0 - (1.0 - t) * (1.0 - t)) + detail * c.get_luminance()
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var i := y * w + x
			if dist[i] <= 0:
				out.set_pixel(x, y, Color(0.5, 0.5, 1.0, 1.0))
				continue
			var hx0 := height[i - 1] if x > 0 else 0.0
			var hx1 := height[i + 1] if x < w - 1 else 0.0
			var hy0 := height[i - w] if y > 0 else 0.0
			var hy1 := height[i + w] if y < h - 1 else 0.0
			var n := Vector3(-(hx1 - hx0) * 0.5 * depth, (hy1 - hy0) * 0.5 * depth, 1.0).normalized()
			out.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	return out


## Each pixel's distance in pixels (4-way steps, at most `cap`) to the nearest transparent pixel
## or the picture's edge: 0 for a transparent pixel, 1 on the outline.
static func edge_distance(img: Image, cap: int) -> PackedInt32Array:
	var w := img.get_width()
	var h := img.get_height()
	var d := PackedInt32Array()
	d.resize(w * h)
	for y in h:
		for x in w:
			d[y * w + x] = cap if img.get_pixel(x, y).a >= 0.5 else 0
	for y in h:   # forward pass
		for x in w:
			var i := y * w + x
			if d[i] == 0:
				continue
			var up := d[i - w] if y > 0 else 0
			var left := d[i - 1] if x > 0 else 0
			d[i] = mini(d[i], mini(up, left) + 1)
	for y in range(h - 1, -1, -1):   # backward pass
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			if d[i] == 0:
				continue
			var down := d[i + w] if y < h - 1 else 0
			var right := d[i + 1] if x < w - 1 else 0
			d[i] = mini(d[i], mini(down, right) + 1)
	return d


## How much warmer (over 1) or dimmer (under 1) a pixel with normal `n` is in a light from
## screen direction `l` (x right, y up; length under 1 when the lights round it are spread, so it
## leans toward the eye) by `side` (0: flat, as before; over 1 stronger), at most `most`: half-Lambert over a pixel facing the eye,
## so a flat picture lit from the front is as before. The same sum FIELD_SHADER does.
static func side_factor(n: Vector3, l: Vector2, side: float, most := 2.0) -> float:
	var lz := sqrt(maxf(0.0, 1.0 - l.length_squared()))
	var L := Vector3(l.x, l.y, lz)
	var here := n.dot(L) * 0.5 + 0.5
	var flat := lz * 0.5 + 0.5
	return clampf(lerpf(1.0, here / maxf(flat, 0.25), side), 0.0, most)
