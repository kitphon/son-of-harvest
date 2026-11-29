class_name FarmerAnim
extends RefCounted
## Picks the farmer's sprite frame from where they face, whether they move or run, and time.
## Front image for Down / Right, back for Up / Left; Right and Up are the mirror images.
## Eight directions (2026-11-29, the user): walking along a grid diagonal is straight up, down,
## left or right on screen (the camera looks along a diagonal), so a diagonal `heading` takes its
## own picture in the walking poses (TURNED_POSES): down-right faces the eye ("face"), up-left
## turns the back ("away"), down-left and up-right walk across in profile ("side", mirrored for
## up-right), and so do carrying a little one in the arms and eating or drinking. Every pose that
## works a cell (tools, fishing, the goldfish scoop, a seat) keeps the four cardinal pictures:
## its three-quarter view already turns toward that cell.

const WALK_FPS := 8.0     # 4 frames = 0.5 s per two steps; at 60 px/s a step is ~1 cell
const RUN_FPS := 12.0     # 0.33 s per two steps at 100 px/s
const TIRED_WALK_FPS := 6.0   # slower, dragging steps (the exhausted farmer is slower too)
const TIRED_IDLE_FPS := 1.5   # one slow breath in, one out
const EAT_FPS := 5.0     # bite, chew, bite...: 1.2 s of eating (foods.json pose) = three bites
const DRINK_FPS := 2.0   # cup at the lips, tipped up: one sip a second
const SOAK_FPS := 0.8   # sat at the footbath, the near foot stirring the water now and then

## The poses drawn in all eight directions; the rest only in the four of `facing`.
const TURNED_POSES: Array[String] = ["idle", "walk", "run", "tired_idle", "tired_walk", "hold_idle", "hold_walk", "cradle_idle", "cradle_walk", "eat", "drink"]

var pose := "idle"
var time := 0.0
var fast := false   # running: a hold walk steps at the run rate
var still := false   # held on the pose's first frame (a seat with no water: Kajika-yu's bench, data/baths.json `still`; its foot stirring the footbath's water read as the legs flickering, the user)
var _swing_frame := 0   # on a tool swing (pose swing_<tool>): the frame Game.swing_frame() says


## Advance by `delta` seconds. A new pose starts on its first step frame, so a key press
## shows a lifted foot at once. `tired` (Game.body_state() not "fine") swaps idle / walk for
## the tired poses; a tired farmer who can still run runs normally. `holding` (an item
## overhead) wins over both: hold_idle / hold_walk, the walk stepping faster when running;
## with `cradling` (Game.cradling(): the baby or the crawler in the arms) cradle_idle / cradle_walk.
## `fishing` (Fishing.state while the line is out: "wait" / "bite") wins over everything.
## `eating` (Game.eat_pose: "eat" / "drink") wins over the tired poses; the farmer stands.
## `scooping` (Game.scoop_pose(): "scoop" / "scoop_lift" at the goldfish tub) wins over all.
## `swing` (Game.swing_pose(): "swing_<tool>" while a tool swing plays, else "") wins over the
## rest; `swing_frame` (Game.swing_frame()) is its frame: 0 the wind-up, 1 the blow.
func step(delta: float, moving: bool, running: bool, tired := false, holding := false, fishing := "", eating := "", scooping := "", swing := "", swing_frame := 0, cradling := false) -> void:
	var p := "idle" if not moving else ("run" if running else "walk")
	_swing_frame = swing_frame
	if scooping != "":
		p = scooping
	elif swing != "":
		p = swing
	elif fishing != "" and fishing != "idle":
		p = "fish_" + fishing
	elif holding:
		p = ("cradle_" if cradling else "hold_") + ("walk" if moving else "idle")
	elif eating != "":
		p = eating
	elif tired and p != "run":
		p = "tired_" + p
	fast = running
	if p != pose:
		pose = p
		time = 1.0 / _fps() if moving else 0.0
	else:
		time += delta


func frame() -> int:
	if pose == "idle" or pose == "hold_idle" or pose == "cradle_idle" or pose == "fish_wait":
		return 0
	if pose.begins_with("swing_"):
		return _swing_frame
	if still:
		return 0
	return int(time * _fps()) % PlaceholderArt.farmer_frames(pose)


## The picture's key for `facing` (the grid way, where tools and E act) and `heading` (the way
## walked, eight ways; a diagonal one turns the walking poses: view_of).
func key(facing: Vector2i, heading := Vector2i.ZERO) -> String:
	return "player:%s:%s:%d" % [view_of(facing, heading, pose), pose, frame()]


## Which picture: "front" / "back" (three-quarters, the four grid ways) or, walking a grid
## diagonal in a TURNED pose, "face" (down-right, toward the eye), "away" (up-left) or "side"
## (down-left; up-right is its mirror).
static func view_of(facing: Vector2i, heading: Vector2i, p: String) -> String:
	if diagonal(heading) and p in TURNED_POSES:
		if heading == Vector2i(1, 1):
			return "face"
		if heading == Vector2i(-1, -1):
			return "away"
		return "side"
	return "back" if is_back(facing) else "front"


## Is the picture for `facing` / `heading` in pose `p` mirrored (flip_h)?
static func flips(facing: Vector2i, heading: Vector2i, p: String) -> bool:
	if diagonal(heading) and p in TURNED_POSES:
		return heading == Vector2i(1, -1)
	return is_mirrored(facing)


## Is the view seen from behind (the picture's far side toward the eye)?
static func view_back(view: String) -> bool:
	return view == "back" or view == "away"


static func diagonal(heading: Vector2i) -> bool:
	return heading.x != 0 and heading.y != 0


static func is_back(facing: Vector2i) -> bool:
	return facing == Vector2i.UP or facing == Vector2i.LEFT


static func is_mirrored(facing: Vector2i) -> bool:
	return facing == Vector2i.RIGHT or facing == Vector2i.UP


func _fps() -> float:
	match pose:
		"run":
			return RUN_FPS
		"hold_walk", "cradle_walk":
			return RUN_FPS if fast else WALK_FPS
		"tired_walk":
			return TIRED_WALK_FPS
		"tired_idle":
			return TIRED_IDLE_FPS
		"eat":
			return EAT_FPS
		"drink":
			return DRINK_FPS
		"soak", "bathe":
			return SOAK_FPS
	return WALK_FPS
