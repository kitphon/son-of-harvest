class_name FlatLight
extends RefCounted
## The world's light on the flat view's pictures (the farmer, villagers, animals, the dog, the
## field's crops and plants, items lying or flying, forage and story props), by the 3D view's own
## rules (SpriteLight, data/light.json "sprites"); nothing here has numbers of its own but the
## night tint's floor ("sprites" → "lift" → "flat_floor"):
##  - by day the sun's share (SpriteLight.sun_tint of Game.sun_light): golden in the morning and
##    evening, plain at noon, at night, indoors, down the mine and under cloud.
##  - at night the warm lift of the lit windows, shoji doors, stone lanterns and festival lights
##    near the picture (SpriteLight.spots_of the map's NightView spots, SpriteLight.lift_at at the
##    picture's middle, the same height the 3D sprite's middle stands at). The 3D view adds
##    `warm` x lift x the picture's own colour over the tinted picture; here the picture is drawn
##    with a modulate that does the same under the CanvasModulate: own x sun x (1 + warm x lift /
##    tint), so after the tint it is own x sun x tint + own x sun x warm x lift. A modulate only
##    touches the picture's own pixels, so whatever stands in front keeps its own.
## The flat view has no buildings in the way of a light (no Occluders), as its pools.
## main_2d sets the light each game minute (`update`); the views draw with `at` / `at_mid`, and
## the ones in GROUP are redrawn when it changes. The marks over the world (the charge pips, the
## bite's "!", a note puff, the mine lantern) keep their pictures.
## The figures (the farmer, villagers, animals and the dog) take the 3D view's HD-2D touches too
## (`dress`, FIGURE_SHADER): the night lift by the side facing the light, through the picture's
## normal map (SpriteNormals, data/light.json sprites.normals), and the rim of a figure lit from
## behind by the low sun or a night light (SpriteLight.rim_at, sprites.rim). The flat view looks
## at the figures as the 3D camera does (they face the viewer, the south; north is up the
## screen and away), so a light's way on the screen is the 3D one at the medium lens' pitch
## (`screen_dir`), and "behind" is north of the figure (EYE). The modulate stays the plain lift
## above; the shader only takes the far side's share back and adds the rim.
## The 3D scripts it reads (SpriteLight, FarmWorld, AnimalLayer) name the Game autoload, so they
## are loaded when first used: the views that use this can be compiled before the autoloads.

const T := 16
const GROUP := "flat_lit"   # CanvasItems whose pictures take the light (redrawn when it changes)

## The figures' light in the flat view (`dress`): the night lift's share by the side the
## picture's normal map turns to the light (as NightLights' FIELD_SHADER) and the rim on the
## outline toward a light behind (as RIM_SHADER), over the plain modulate the item already has
## (sun x (1 + warm x lift / tint)): `add` is that modulate's lift part, taken back as the
## pixel turns away; `rim_rgb` the rim's light over the night tint, so after it it is the
## light's colour x strength.
const FIGURE_SHADER := """
shader_type canvas_item;

uniform sampler2D normals : filter_nearest;
uniform vec3 add = vec3(0.0);
uniform vec2 dir = vec2(0.0);
uniform float side = 0.0;
uniform float most = 2.0;
uniform vec3 rim_rgb = vec3(0.0);
uniform vec2 rim_dir = vec2(0.0);
uniform float outline = 0.2;
uniform float inner = 1.0;
uniform float focus = 1.0;
uniform float own = 0.5;

void fragment() {
	vec4 t = texture(TEXTURE, UV);
	vec3 rgb = COLOR.rgb;
	float mirror = dFdx(UV.x) < 0.0 ? -1.0 : 1.0;
	if (side > 0.0 && dot(add, add) > 0.0) {
		vec3 n = texture(normals, UV).rgb * 2.0 - 1.0;
		n.x *= mirror;
		float lz = sqrt(max(0.0, 1.0 - dot(dir, dir)));
		float here = dot(n, vec3(dir, lz)) * 0.5 + 0.5;
		float f = clamp(mix(1.0, here / max(lz * 0.5 + 0.5, 0.25), side), 0.0, most);
		rgb += t.rgb * add * (f - 1.0);
	}
	if (dot(rim_rgb, rim_rgb) > 0.0 && t.a >= 0.5) {
		bool aimed = length(rim_dir) > 0.05;
		vec2 ld = aimed ? normalize(rim_dir) : vec2(0.0);
		float toward = 0.0;
		float any = 0.0;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.785398;
			vec2 d = vec2(cos(a), sin(a));
			vec2 step1 = vec2(d.x * mirror, -d.y) * TEXTURE_PIXEL_SIZE;
			vec2 uv1 = UV + step1;
			vec2 uv2 = UV + step1 * 2.0;
			bool in1 = uv1.x >= 0.0 && uv1.y >= 0.0 && uv1.x <= 1.0 && uv1.y <= 1.0;
			bool in2 = uv2.x >= 0.0 && uv2.y >= 0.0 && uv2.x <= 1.0 && uv2.y <= 1.0;
			float open1 = in1 ? 1.0 - step(0.5, texture(TEXTURE, uv1).a) : 1.0;
			float open2 = in2 ? 1.0 - step(0.5, texture(TEXTURE, uv2).a) : 1.0;
			float k = open1 > 0.5 ? outline : open2 * inner;
			any = max(any, k);
			float face = aimed ? max(dot(d, ld), 0.0) : 1.0;
			toward = max(toward, k * face * face);
		}
		rgb += rim_rgb * mix(vec3(1.0), t.rgb, own) * mix(any, toward, focus);
	}
	COLOR = vec4(rgb, COLOR.a);
}
"""
## Which way the flat view's figures face: the viewer, the south.
const EYE := Vector3(0, 0, 1)
## The medium lens' pitch (data/camera.json, 30 degrees): how far up the screen a light's height
## and its way north reach, as the 3D camera's up vector sees them.
const UP_COS := 0.866
const UP_SIN := 0.5

static var _shader: Shader
## The sun's part of the rim now (SpriteLight.sun_part; empty indoors, at night, under cloud).
static var sun_rim: Dictionary = {}

## The light now (white and none until main_2d sets it).
static var sun := Color.WHITE        # SpriteLight.sun_tint now
static var spots: Array = []         # SpriteLight.spots_of the map's lights burning now
static var tint := Color.WHITE       # the night tint (the flat view's CanvasModulate)
static var rules: Dictionary = {}    # data/light.json "sprites"
static var _sl: GDScript             # SpriteLight, loaded when first used


## Shows figure picture `tex` on the flat view's `s`, its top left at `offset` from the spot in
## 24 x 32 pixels: a 48 x 64 drawn one at half scale, the same size on screen
## (PlaceholderArt.figure_density).
static func set_figure(s: Sprite2D, tex: Texture2D, offset: Vector2) -> void:
	var d := PlaceholderArt.figure_density(tex)
	s.texture = tex
	s.scale = Vector2.ONE / d
	s.offset = offset * d


static func _sprite_light() -> GDScript:
	if _sl == null:
		_sl = load("res://scripts/world3d/sprite_light.gd")
	return _sl


## The 3D view's world units a picture pixel, by kind (`mid`): a figure (farmer, villager), the
## field (crops, items, forage, story props) and the animals.
static func figure_px() -> float:
	return load("res://scripts/world3d/farm_world.gd").FIGURE_PX


static func field_px() -> float:
	return load("res://scripts/world3d/farm_world.gd").PX


static func animal_px() -> float:
	return load("res://scripts/world3d/animal_layer.gd").ANIMAL_PX


## The 3D point a picture's light is measured at: its feet in the flat view's pixels (x east,
## y south), up half its height, `height` picture pixels at the 3D view's `px` world units a
## pixel (FarmWorld.FIGURE_PX for a figure, FarmWorld.PX for the field, AnimalLayer.ANIMAL_PX).
static func mid(feet: Vector2, height: float, px: float) -> Vector3:
	return Vector3(feet.x / T, height * px / 2.0, feet.y / T)


## The modulate of a picture under the sun's share `sun_c` and a night lift `k` (SpriteLight.lift_at)
## by `r` ("sprites"), drawn under the night tint `tint_c`: sun x (1 + warm x k / tint) per
## channel (the tint at least lift.flat_floor, as NightView's shader divides it).
static func color_for(sun_c: Color, k: float, r: Dictionary, tint_c: Color) -> Color:
	if k <= 0.0:
		return Color(sun_c.r, sun_c.g, sun_c.b)
	var lr: Dictionary = r.get("lift", {})
	var warm := Color(str(lr.get("color", "ffa050")))
	var low := float(lr.get("flat_floor", 0.05))
	var f := func(s: float, w: float, t: float) -> float: return s * (1.0 + w * k / maxf(t, low))
	return Color(f.call(sun_c.r, warm.r, tint_c.r), f.call(sun_c.g, warm.g, tint_c.g), f.call(sun_c.b, warm.b, tint_c.b))


## The lit spots of a flat map's NightView `night` (its windows and lanterns, lit `glow`, and its
## festival lights, standing out `dark`), as SpriteLight.spots_of makes them for the 3D view.
static func spots_from(night: Object, glow: float, dark: float, r: Dictionary) -> Array[Dictionary]:
	if night == null:
		return []
	return _sprite_light().spots_of([night], [{"glows": night.festival_lights}], glow, dark, r)


## Sets the light now; true when it changed (the views in GROUP are then redrawn).
static func update(sun_c: Color, spots_now: Array, tint_c: Color, r: Dictionary) -> bool:
	var s := Color(sun_c.r, sun_c.g, sun_c.b)
	var changed := not s.is_equal_approx(sun) or not tint_c.is_equal_approx(tint) or spots_now != spots or r != rules
	sun = s
	spots = spots_now
	tint = tint_c
	rules = r
	return changed


## The modulate of a picture whose middle is at `at` (map units, y up) in the light now.
static func at_mid(at: Vector3) -> Color:
	if spots.is_empty():
		return sun
	var k: float = _sprite_light().lift_at(at, spots, rules)
	return color_for(sun, k if k > 0.01 else 0.0, rules, tint)


## at_mid for a picture with its feet at `feet` (flat pixels), `height` pixels tall at `px` (mid).
static func at(feet: Vector2, height: float, px: float) -> Color:
	return at_mid(mid(feet, height, px))


## A light's way `dir` (world: x east, y up, z south) on the flat view's screen, x right and y
## up, as the 3D view's NightLights.screen_dir at the medium lens: the height and the way north
## both up the screen; its length kept (at most 1).
static func screen_dir(dir: Vector3) -> Vector2:
	return Vector2(dir.x, dir.y * UP_COS - dir.z * UP_SIN).limit_length(1.0)


## The HD-2D part of a figure's light whose feet are at `feet` (flat pixels), `height` pixels tall
## at `px` world units a pixel: {add (the plain modulate's lift part), dir (the lights' way on
## the screen), rim (the rim's light over the tint), rim_dir}; all zero with nothing lit.
static func figure_light(feet: Vector2, height: float, px: float) -> Dictionary:
	var out := {"add": Color(0, 0, 0), "dir": Vector2.ZERO, "rim": Color(0, 0, 0), "rim_dir": Vector2.ZERO}
	var m := mid(feet, height, px)
	var sl := _sprite_light()
	if not spots.is_empty():
		var l: Dictionary = sl.light_at(m, spots, rules)
		if float(l.k) > 0.01:
			var c := color_for(sun, float(l.k), rules, tint)
			out.add = Color(c.r - sun.r, c.g - sun.g, c.b - sun.b)
			out.dir = screen_dir(l.dir)
	if not spots.is_empty() or not sun_rim.is_empty():
		var r: Dictionary = sl.rim_at(m, spots, sun_rim, rules, null, EYE)
		if float(r.k) > 0.01:
			var lr: Dictionary = rules.get("lift", {})
			var rr: Dictionary = rules.get("rim", {})
			var lamp := Color(str(rr.get("lamp_color", lr.get("color", "ffa050"))))
			var sc: Color = sun_rim.get("color", lamp)
			var c := sc.lerp(lamp, float(r.lamp)) * float(r.k)
			var low := float(lr.get("flat_floor", 0.05))
			out.rim = Color(c.r / maxf(tint.r, low), c.g / maxf(tint.g, low), c.b / maxf(tint.b, low))
			out.rim_dir = screen_dir(r.dir)
	return out


## Dresses figure `item` (drawing picture `tex`, its feet at `feet` in flat pixels, `height`
## pixels tall at `px`) in its HD-2D light (FIGURE_SHADER, `figure_light`); its modulate stays
## the plain light (`at`).
static func dress(item: CanvasItem, tex: Texture2D, feet: Vector2, height: float, px: float) -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = FIGURE_SHADER
	var mat := item.material as ShaderMaterial
	if mat == null or mat.shader != _shader:
		mat = ShaderMaterial.new()
		mat.shader = _shader
		item.material = mat
	var f := figure_light(feet, height, px)
	var nr := SpriteNormals.rules_of({"sprites": rules})
	var rr: Dictionary = rules.get("rim", {})
	var lit := not (f.add as Color).is_equal_approx(Color(0, 0, 0))
	mat.set_shader_parameter("normals", SpriteNormals.of(tex) if lit else null)
	mat.set_shader_parameter("add", Vector3(f.add.r, f.add.g, f.add.b))
	mat.set_shader_parameter("dir", f.dir)
	mat.set_shader_parameter("side", float(nr.get("side", 0.0)))
	mat.set_shader_parameter("most", float(nr.get("most", 2.0)))
	mat.set_shader_parameter("rim_rgb", Vector3(f.rim.r, f.rim.g, f.rim.b))
	mat.set_shader_parameter("rim_dir", f.rim_dir)
	mat.set_shader_parameter("outline", float(rr.get("outline", 0.2)))
	mat.set_shader_parameter("inner", float(rr.get("inner", 1.0)))
	mat.set_shader_parameter("focus", float(rr.get("focus", 1.0)))
	mat.set_shader_parameter("own", float(rr.get("own", 0.5)))


## Back to plain light (a test, a view without main_2d).
static func reset() -> void:
	sun_rim = {}
	update(Color.WHITE, [], Color.WHITE, {})
