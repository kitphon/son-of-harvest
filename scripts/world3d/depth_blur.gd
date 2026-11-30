class_name DepthBlur
extends RefCounted
## The HD-2D depth on the 3D view (the user, 2026-11-30, step 3 of the figures' HD-2D look): the
## ground round the farmer sharp, the land further back softening by its depth from the eye (the
## top of the screen, the far villagers and houses, the mountains at a viewpoint), and a little
## the nearest strip at the bottom, as a tilt-shift photograph of a model. Godot's depth of field
## (CameraAttributesPractical) on the follow camera, its distances measured from the farmer's own
## depth each frame, so a viewpoint's or a bath's camera keeps the farmer sharp too.
##
## data/camera.json "depth": `far` world units behind the farmer's depth the blur starts, over
## `far_fade` to its full `amount`; `near` units in front of it the near blur starts, over
## `near_fade` (no near blur without `near`); `view_amount` the amount at a viewpoint (VistaRules:
## the camera tilted up over the horizon, the mountains a hundred cells off, where the play
## view's amount blurred them to a smear), eased in with the view; `on` false turns it off. None in rooms and on mine
## floors (`inside`): a room's back wall stands a few cells behind the farmer and would blur.
## Not in the flat view.


## The rules, data/camera.json "depth" ({} when left out).
static func rules() -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/camera.json"))
	return (data as Dictionary).get("depth", {}) if data is Dictionary else {}


## The blur for a farmer `focus` world units deep from the eye by `rules`: {far_on, far, far_fade,
## near_on, near, near_fade, amount} (distances from the eye), `view` of the way into a viewpoint's
## amount. Off (both false) without rules, with `on` false, `inside` or a focus of 0 or less.
static func of(rules: Dictionary, focus: float, inside := false, view := 0.0) -> Dictionary:
	var off := {"far_on": false, "far": 0.0, "far_fade": 0.0, "near_on": false, "near": 0.0, "near_fade": 0.0, "amount": 0.0}
	if rules.is_empty() or not bool(rules.get("on", true)) or inside or focus <= 0.0:
		return off
	var out := off.duplicate()
	var amount := float(rules.get("amount", 0.1))
	out.amount = clampf(lerpf(amount, float(rules.get("view_amount", amount)), clampf(view, 0.0, 1.0)), 0.0, 1.0)
	if rules.has("far"):
		out.far_on = true
		out.far = focus + maxf(float(rules.far), 0.0)
		out.far_fade = maxf(float(rules.get("far_fade", 8.0)), 0.0)
	if rules.has("near"):
		var at := focus - maxf(float(rules.near), 0.0)
		if at > 0.05:
			out.near_on = true
			out.near = at
			out.near_fade = clampf(float(rules.get("near_fade", 3.0)), 0.0, at)
	return out


## Lays blur `d` (`of`) on the camera's attributes `attr`.
static func apply(attr: CameraAttributesPractical, d: Dictionary) -> void:
	attr.dof_blur_far_enabled = bool(d.far_on)
	attr.dof_blur_near_enabled = bool(d.near_on)
	if d.far_on:
		attr.dof_blur_far_distance = float(d.far)
		attr.dof_blur_far_transition = float(d.far_fade)
	if d.near_on:
		attr.dof_blur_near_distance = float(d.near)
		attr.dof_blur_near_transition = float(d.near_fade)
	attr.dof_blur_amount = float(d.amount)


## How deep the point `at` stands from camera `cam` (along its view, world units).
static func depth_of(cam: Camera3D, at: Vector3) -> float:
	return (at - cam.global_position).dot(-cam.global_basis.z)
