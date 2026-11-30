class_name DayLight
extends RefCounted
## The clock's daylight in the 3D scene itself (data/light.json "mode": "lit"; the user,
## 2026-11-30, from the art plan's limits). The day / night colour (data/light.json "sky") used to
## multiply the whole finished picture from a screen overlay (Main3D's tint), so nothing could be
## lit brighter than the night's blue: a lamp beside a white wall could not lift it past that cap.
## Lit, the colour goes into the light instead: the sun and the ambient light are times it
## (Main3D), and everything drawn unshaded is times it too, so the dark comes from the scene and
## the real lamps (NightLamps) add on top of it uncapped. The screen tint keeps only the weather
## and a wood's shade. The unshaded things take it three ways:
## - the pixel sprites and the crop clusters through SpriteLight (their modulate / `sun`);
## - the hand-written unshaded shaders through the global shader parameter `day_light`
##   (project.godot [shader_globals]): ALBEDO times day_light.rgb;
## - plain unshaded StandardMaterial3Ds (flat timber, the puffs, petals, chips) through `track`:
##   their albedo colour is kept as a base and set to base x the daylight.
## What gives off light (lantern paper, embers, flames: FarmProps.Parts.glow) is left out, so it
## glows at night as it should. Rooms and mine floors keep their own light colour on the screen
## tint and the daylight stays white there; the flat view keeps its CanvasModulate (no 3D lights).

const PARAM := "day_light"

static var color := Color.WHITE
static var _tracked: Array = []   # [WeakRef to a BaseMaterial3D, its base albedo]


## Keeps unshaded material `m` at its albedo times the daylight from now on; returns it.
static func track(m: BaseMaterial3D) -> BaseMaterial3D:
	_tracked.append([weakref(m), m.albedo_color])
	m.albedo_color = _times(m.albedo_color, color)
	return m


## Sets the daylight (white: none): the global shader parameter and every tracked material.
static func set_color(c: Color) -> void:
	c = Color(c.r, c.g, c.b, 1.0)
	if c == color:
		return
	color = c
	RenderingServer.global_shader_parameter_set(PARAM, c)
	var keep: Array = []
	for t in _tracked:
		var m: BaseMaterial3D = (t[0] as WeakRef).get_ref()
		if m != null:
			m.albedo_color = _times(t[1], c)
			keep.append(t)
	_tracked = keep


## How many tracked materials are alive (tests).
static func tracked() -> int:
	return _tracked.filter(func(t): return (t[0] as WeakRef).get_ref() != null).size()


static func _times(base: Color, c: Color) -> Color:
	return Color(base.r * c.r, base.g * c.g, base.b * c.b, base.a)


## Is the daylight in the scene (data/light.json "mode" "lit"), not on the screen tint?
static func lit(rules: Dictionary) -> bool:
	return str(rules.get("mode", "tint")) == "lit"
