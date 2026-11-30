class_name MistLayer
extends Node3D
## Morning mist lying low over an outdoor map's water and paddies in 3D (rules: MistRules,
## data/mist.json): soft flat sheets just above the ground in one MultiMesh, drifting slowly on
## the world's wind (FarmWorld.wind, the rice's and the hearth smoke's) and thinning with it.
## No volumetric fog (the Compatibility renderer has none): each sheet is a horizontal quad whose
## shader fades it from the middle out and breaks it into wisps with a slow world-locked noise,
## so overlapping sheets read as one bank. Unshaded and never writing depth, so the day / night
## tint lies over it as over the field and whatever stands in it stays whole behind it. Coloured
## by MistRules.color_now (the dawn sky's hue). Only outdoor maps build one.

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform vec4 day_light;   // DayLight: the daylight of the clock in the scene (white when off)
global uniform float veil;   // RendererLook: a pale veil's share of its alpha (Forward+ blends in linear space)

varying vec2 world_xz;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float fall = smoothstep(1.0, 0.15, length(p));
	vec2 q = world_xz * 0.9 + vec2(TIME * 0.035, TIME * 0.012);
	float wisp = 0.6 * noise(q) + 0.4 * noise(q * 2.3 + 7.1);
	ALBEDO = (COLOR.rgb) * day_light.rgb;
	ALPHA = COLOR.a * fall * (0.35 + 0.9 * wisp) * veil;
}
"""

static var _shader: Shader

var map: MapData
var farm: FarmGrid
var _t := 0.0
var _scene := {}
var _scene_key := ""
var _mm: MultiMesh
var _mmi: MultiMeshInstance3D
var _placed: Array[Vector3] = []   # where the sheets shown stand (for tests: a headless MultiMesh keeps no transforms)
var _water: Callable   # the sunk water cells (SunkenGround): the sheets over them lie as much lower
## Forward+ (RendererLook "fog"): the mist as real volumetric fog too, one FogVolume over the map
## whose density a texture of the source cells scales (each cell its kind's amount now), lit by
## the scene's lights (the sun, the moon, the night lamps glowing in it); the sheets stay, at
## `sheets` of their alpha, for the wisps' texture.
var fog: FogVolume
var _fog_rules := {}
var _fog_key := ""


func _init(m: MapData, f: FarmGrid = null) -> void:
	map = m
	farm = f
	name = "Mist"
	_water = SunkenGround.water_of(m, f)
	_t = float(m.w * 23 + m.h * 11) * 0.41
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	q.material = mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = q
	_mm.instance_count = int(MistRules.config().max)
	_mm.visible_instance_count = 0
	_mmi = MultiMeshInstance3D.new()
	_mmi.multimesh = _mm
	_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mmi.extra_cull_margin = 50.0
	add_child(_mmi)
	_fog_rules = RendererLook.fog_rules()
	if not _fog_rules.is_empty():
		fog = FogVolume.new()
		fog.name = "Fog"
		fog.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
		var bottom := float(_fog_rules.get("bottom", -0.6))
		var top := float(_fog_rules.get("top", 0.9))
		fog.size = Vector3(m.w, top - bottom, m.h)
		fog.position = Vector3(m.w / 2.0, (top + bottom) / 2.0, m.h / 2.0)
		var fm := FogMaterial.new()
		fm.density = 0.0
		fm.height_falloff = float(_fog_rules.get("height_falloff", 1.5))
		fm.edge_fade = float(_fog_rules.get("edge_fade", 0.1))
		fog.material = fm
		fog.visible = false
		add_child(fog)


func _ready() -> void:
	refresh()


func _process(delta: float) -> void:
	_t += delta
	refresh()


## Reads the clock, the weather and the wind, then lays the sheets.
func refresh() -> void:
	var game := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
	var world := get_parent() as FarmWorld
	var wind: float = world.wind if world != null else (float(game.wind_strength()) if game != null else 0.0)
	var amounts := MistRules.amounts_now(game, map, wind)
	_placed.clear()
	if amounts.is_empty():
		_mm.visible_instance_count = 0
		if fog != null:
			fog.visible = false
		return
	var key := "%s|%d|%d|%d" % [map.id, game.season, game.day, MistRules.rice_cells(farm).size()]
	if key != _scene_key:
		_scene_key = key
		_scene = MistRules.scene_of(map, farm)
	var shown := MistRules.sheets(_scene, amounts, _t, wind, game.season_name())
	shown = shown.slice(0, _mm.instance_count)
	var rgb := MistRules.color_now(game)
	var steam := MistRules.color_now(game, {}, "onsen")   # a hot spring's own
	_mm.visible_instance_count = shown.size()
	for i in shown.size():
		var s: Dictionary = shown[i]
		var size: Vector2 = s.size
		var b := Basis(Vector3.UP, -float(s.angle)) * Basis.from_scale(Vector3(size.x, 1.0, size.y))
		var pos: Vector3 = s.pos
		pos.y += SunkenGround.sink_at(Vector2(pos.x, pos.z), _water)   # over the sunk water, as low over it as over the land
		_mm.set_instance_transform(i, Transform3D(b, pos))
		_placed.append(pos)
		_mm.set_instance_color(i, Color(steam if str(s.kind) == "onsen" else rgb, float(s.alpha) * _sheet_share()))
	if fog != null:
		_lay_fog(amounts, rgb, steam)


## The sheets' share of their alpha: all of it, or the fog rules' `sheets` with the fog on.
func _sheet_share() -> float:
	return 1.0 if fog == null else float(_fog_rules.get("sheets", 1.0))


## The fog's density texture (a cell a texel: its kind's amount, 0 elsewhere), worked out again
## only when the amounts move a step (1/32) or the scene changes; its colour the mist's (white
## steam where only a hot spring steams).
func _lay_fog(amounts: Dictionary, rgb: Color, steam: Color) -> void:
	var fm := fog.material as FogMaterial
	var cells: Array = _scene.get("cells", [])
	var kinds: Array = _scene.get("kinds", [])
	var parts: Array[String] = [_scene_key]
	for k in amounts:
		parts.append("%s=%d" % [k, roundi(float(amounts[k]) * 32.0)])
	var key := "|".join(parts)
	if key != _fog_key:
		_fog_key = key
		var img := Image.create(map.w, map.h, false, Image.FORMAT_L8)
		var any := false
		for i in cells.size():
			var a := clampf(float(amounts.get(kinds[i], 0.0)), 0.0, 1.0)
			if a > 0.0:
				var c: Vector2 = cells[i]
				img.set_pixel(int(c.x), int(c.y), Color(a, a, a))
				any = true
		fog.visible = any
		if not any:
			return
		var tex := ImageTexture3D.new()
		tex.create(Image.FORMAT_L8, map.w, map.h, 2, false, [img, img])
		fm.density_texture = tex
	var only_steam := amounts.size() == 1 and amounts.has("onsen")
	fm.albedo = steam if only_steam else rgb
	fm.density = float(_fog_rules.get("density", 1.0))


## Where each sheet shown stands, in cells (x, height, z) (for tests).
func placed() -> Array[Vector3]:
	return _placed


## How many sheets are showing (for tests).
func shown_count() -> int:
	return _mm.visible_instance_count
