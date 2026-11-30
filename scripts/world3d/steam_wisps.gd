class_name SteamWisps
extends Node3D
## Steam rising off a hot spring's open water in thin wisps (MistRules.wisp_spots / wisps,
## data/mist.json `onsen` `wisps`; 2026-11-28, the user asked for the pool to feel alive): soft
## upright quads in one MultiMesh, each facing the camera, its foot on the water, rising, swelling
## and fading, broken into strands by a slow curled noise in world space that climbs with them (four octaves, warped; 2026-11-30, the user found them harsh up close), fading softly where they meet the water, a rock or a bather (the depth behind them, `soft`) and near the eye (`near`). Over the
## mist's flat sheets that lie on the water (MistLayer). Unshaded and never writing depth, so the
## day / night tint lies over them and what stands in them stays whole; the steam's own colour
## (MistRules.color_now's `onsen`). Only maps with water of look `onsen` build one (MapWorld).

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform vec4 day_light;   // DayLight: the daylight of the clock in the scene (white when off)
global uniform float veil;   // RendererLook: a pale veil's share of its alpha (Forward+ blends in linear space)
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform float soft = 0.4;        // fades out this far in front of what is behind it (the water, a rock, a bather)
uniform vec2 near = vec2(0.6, 2.2);   // gone nearer the eye than near.x, whole from near.y
uniform vec2 edge = vec2(0.1, 0.85);  // the strands' soft edge in the noise

varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	mat2 turn = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		s += a * noise(p);
		p = turn * p * 2.03 + 1.7;
		a *= 0.5;
	}
	return s / 0.9375;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float up = 1.0 - UV.y;   // 0 at its foot on the water, 1 at its top
	float side = 1.0 - clamp(abs(p.x) * (1.15 - 0.45 * up), 0.0, 1.0);
	float body = side * side * (3.0 - 2.0 * side) * smoothstep(0.0, 0.2, up) * (1.0 - smoothstep(0.45, 1.0, up));
	vec2 q = vec2(world.x * 1.8 + world.z * 1.2 + p.x * 1.2, world.y * 1.6 - TIME * 0.45);
	vec2 warp = vec2(fbm(q + vec2(0.0, TIME * 0.1)), fbm(q + vec2(5.2, 1.3)));   // curls the strands like smoke
	float strand = fbm(q + 1.4 * warp);
	float a = body * smoothstep(edge.x, edge.y, strand);
	// Soft against what stands in it: no hard line where the quad meets the water or a rock.
	float d = texture(depth_tex, SCREEN_UV).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	d = d * 2.0 - 1.0;
#endif
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	float behind = -v.z / v.w;
	float here = -VERTEX.z;
	a *= clamp((behind - here) / soft, 0.0, 1.0) * smoothstep(near.x, near.y, here);
	ALBEDO = (COLOR.rgb) * day_light.rgb;
	ALPHA = COLOR.a * a * veil;
}
"""

static var _shader: Shader

var map: MapData
var water_y := 0.0           # the water's top the wisps rise from
var spots: Array[Vector2] = []
var _t := 0.0
var _mm: MultiMesh
var _shown: Array[Dictionary] = []


func _init(m: MapData, water_top: float) -> void:
	map = m
	water_y = water_top
	name = "SteamWisps"
	spots = MistRules.wisp_spots(PondShape.of(m, "onsen"))
	_t = float(m.w * 13 + m.h * 7) * 0.37
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	var cfg: Dictionary = MistRules.config().get("onsen", {}).get("wisps", {})
	var nr: Array = cfg.get("near", [0.6, 2.2])
	var ed: Array = cfg.get("edge", [0.1, 0.85])
	mat.set_shader_parameter("soft", float(cfg.get("soft", 0.4)))
	mat.set_shader_parameter("near", Vector2(float(nr[0]), float(nr[1])))
	mat.set_shader_parameter("edge", Vector2(float(ed[0]), float(ed[1])))
	q.material = mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = q
	_mm.instance_count = int((MistRules.config().get("onsen", {}).get("wisps", {}) as Dictionary).get("count", 0))
	_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 30.0
	add_child(mmi)


func _ready() -> void:
	refresh()


func _process(delta: float) -> void:
	_t += delta
	refresh()


## Reads the steam's thickness now and lays the wisps, each turned to the camera.
func refresh() -> void:
	var game := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
	var world := get_parent() as FarmWorld
	var wind: float = world.wind if world != null else 0.0
	var amount := float(MistRules.amounts_now(game, map, wind).get("onsen", 0.0))
	_shown = MistRules.wisps(spots, amount, _t, wind)
	_shown = _shown.slice(0, _mm.instance_count)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var right := Vector3.RIGHT
	var up := Vector3.UP
	var back := Vector3.BACK
	if cam != null:
		right = cam.global_basis.x
		up = cam.global_basis.y
		back = cam.global_basis.z
	var col := MistRules.color_now(game, {}, "onsen") if game != null else Color.WHITE
	_mm.visible_instance_count = _shown.size()
	for i in _shown.size():
		var s: Dictionary = _shown[i]
		var size: Vector2 = s.size
		var pos: Vector3 = s.pos
		var foot := Vector3(pos.x, water_y + pos.y, pos.z)
		_mm.set_instance_transform(i, Transform3D(Basis(right * size.x, up * size.y, back), foot + up * size.y * 0.5))
		_mm.set_instance_color(i, Color(col, float(s.alpha)))


## The wisps showing now (for tests): MistRules.wisps.
func shown() -> Array[Dictionary]:
	return _shown
