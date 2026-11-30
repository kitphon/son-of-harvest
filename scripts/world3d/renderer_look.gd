class_name RendererLook
extends RefCounted
## The 3D view on the Forward+ renderer (the user, 2026-11-30, from docs/ART_DIRECTION.md's limits:
## soft corner shading). The look was tuned on the Compatibility renderer, which lights in the
## picture's own (sRGB) space; Forward+ lights in linear space, where a directional light's lambert
## term is divided by pi and a lit colour comes out paler. data/light.json "forward_plus" brings the
## picture back to the tuned look and adds what only Forward+ has: `sun` / `ambient` / `lamps` scale
## the lights' energy, `adjust` [brightness, contrast, saturation] is the Environment's colour
## adjustment, `ssao` the ambient occlusion in the corners (intensity, radius, power, detail,
## light_affect), `veil` the mist's and steam's share of their alpha. On Compatibility (and in headless runs) none of it applies: of() is {}.

const KEY := "forward_plus"


## The rules for the renderer this run uses ({} unless Forward+).
static func of(light: Dictionary) -> Dictionary:
	if method() != "forward_plus":
		return {}
	return light.get(KEY, {})


## The rendering method of this run ("forward_plus", "gl_compatibility", "mobile" or "dummy").
static func method() -> String:
	return str(RenderingServer.get_current_rendering_method())


## A light's energy factor by its kind ("sun", "ambient", "lamps"): 1 without the rules, and 1
## `inside` (rooms and mine floors came out on Forward+ as they were: their own light colour on
## the screen tint and the plain sun hardly reaching in, measured 2026-11-30).
static func scale(rules: Dictionary, kind: String, inside := false) -> float:
	return 1.0 if inside else float(rules.get(kind, 1.0))


## Lays the colour adjustment (outdoors only, as `scale`) and the ambient occlusion (everywhere:
## the rooms' corners most of all) of `rules` on `env`; off without them.
static func apply_env(env: Environment, rules: Dictionary, inside := false) -> void:
	# A pale veil (the mist, the hot spring's steam) blended in linear space reads stronger over a
	# darker picture than the same alpha did in sRGB: `veil` of its alpha (global shader parameter).
	RenderingServer.global_shader_parameter_set("veil", float(rules.get("veil", 1.0)))
	var adj: Array = [] if inside else rules.get("adjust", [])
	env.adjustment_enabled = adj.size() == 3
	if env.adjustment_enabled:
		env.adjustment_brightness = float(adj[0])
		env.adjustment_contrast = float(adj[1])
		env.adjustment_saturation = float(adj[2])
	var ao: Dictionary = rules.get("ssao", {})
	env.ssao_enabled = not ao.is_empty()
	if env.ssao_enabled:
		env.ssao_intensity = float(ao.get("intensity", 2.0))
		env.ssao_radius = float(ao.get("radius", 1.0))
		env.ssao_power = float(ao.get("power", 1.5))
		env.ssao_detail = float(ao.get("detail", 0.5))
		env.ssao_light_affect = float(ao.get("light_affect", 0.0))
