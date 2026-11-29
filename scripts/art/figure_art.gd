class_name FigureArt
extends RefCounted
## The farmer and the villagers as 24 x 32 pixel figures, our own designs in Japanese country
## clothes (HD-2D lite: chunky figures about 2.6 heads tall). Drawn in code part by part, back
## to front; every part's line is its material's own deep tone, so a near arm or leg reads against
## the body behind it. Placeholders until real art replaces the keys (PlaceholderArt "player:..."
## and "villager:...").
##
## Directions: the camera looks along a diagonal, so walking along a grid axis is a screen
## diagonal. "front" is turned three-quarters towards the lower left (Down), "back" three-quarters
## towards the upper left (Left); mirrored they serve Right and Up: four directions from two
## drawings. Seen from the front the figure's left side (screen right) is the near one; from the
## back its left side is on the screen's left.
##
## Light from the upper left: each part's right side is a shade darker, its upper left a little
## lighter. The figure's feet stand on the bottom row; the 3D view shows a sprite pixel as
## FarmWorld.FIGURE_PX world units.
##
## Every figure gets the refined pass: every material in three tones (shade, base, lit) by which
## side of its part a pixel is open to, the lines between parts in the material's own deep tone,
## a darker rim round the whole silhouette. (The old near-black outline pass is gone: no figure
## is drawn with it.) The farmer (draw with
## `farmer`) takes the numbers of data/farmer_art.json and adds jika-tabi with a split toe, a
## clasp and a pale rubber sole and a woven hip basket; the villagers and the farmer's child take
## data/villager_art.json, which also tones their own pieces (the kimono's tabi, the hat band,
## the hammer, a shoulder bag). Same rig, keys, size, poses and look options as the plain drawing.

const W := 24
const H := 32
const FOOT := 30          # the last row of the feet's fill
const EYE := Color("2a2a3a")
const ROD := Color("c8a85a")            # the farmer's bamboo rod
const ROD_NODE := Color("8a6a32")
const VILLAGER_ROD := Color("7a5a32")   # a villager's (darker, older) rod
const HAMMER_WOOD := Color("a07a4a")
const HAMMER_IRON := Color("5a5e66")
const BLADE := Color("c8ccd2")           # the bright edge of the farmer's hoe, sickle and axe
const CAN := Color("5f7f8c")             # the farmer's tin watering can
const CAN_DARK := Color("46606a")
const CAN_WATER := Color("bfe4f4")       # the water running from its spout
const SEED := Color("e6d49a")            # seeds in the hand on the scatter (swing_seeds)
const SEED_DARK := Color("b89a5a")
## The farmer's tool swings (FarmerAnim, Game.swing_pose): frame 0 the wind-up, frame 1 the blow,
## when the tool meets the cell (data/tool_fx.json swing; the cell changes and ToolFxRules starts
## the effect then). Seeds: 0 the hand back in the hip basket, 1 out in front scattering.
const SWING_TOOLS: Array[String] = ["hoe", "can", "sickle", "hammer", "axe", "seeds"]
const MORSEL := Color("f4ecd8")
const CUP := Color("d8c8a8")
const CUP_TEA := Color("7aa848")
const SWEAT := Color("9fd8f2")
const BASKET := Color("d9b45a")          # the farmer's straw hip basket (koshi-kago)
const LETTER := Color("f4f0e4")          # a letter in the post pose
const POLE := Color("b89a68")            # the ferry pole in the pole pose (the 3D boat's pole)

const ART_PATH := "res://data/farmer_art.json"
const VILLAGER_ART_PATH := "res://data/villager_art.json"

static var _art := {}
static var _in_tool := false   # drawing a swing's tool: count its pixels that fall off the picture
static var _tool_out := 0
static var _villager_art := {}
## The numbers of the figure being drawn (art() or villager_art()); empty between drawings.
static var _cur := {}
## The figure's materials while drawing: a stored pixel colour (_key) -> [tones (shade, base, lit,
## deep), the role of that colour (0 shade, 1 base, 2 lit, 3 deep), true for skin].
static var _mat := {}
## The part lines laid so far: pixel -> its colour (the ones still showing and open to the outside
## become the silhouette's rim at the end).
static var _lines := {}
static var _q: Image

## The views drawn only for the walking poses (draw_view): straight to the eye, straight away, in profile.
const TURNED_VIEWS: Array[String] = ["face", "away", "side"]

const STYLES: Array[String] =["bun", "short", "headband", "long", "straw_hat", "tenugui"]
const OUTFITS: Array[String] = ["kimono", "happi", "shirt_shorts", "noragi"]
const BUILDS_LIST: Array[String] = ["adult", "elder", "child"]

## Body plans: the head's centre and radii, the shoulder and hip rows, the torso's half widths
## from the body's middle column (12) and the head's lean. An elder stoops (the head a pixel
## forward and lower); a child is shorter, with a big head on a small body.
const BUILDS := {
	"adult": {"cx": 12.0, "cy": 9.0, "rx": 5.0, "ry": 5.2, "sh": 15, "hip": 23, "left": 4, "right": 3},
	"elder": {"cx": 11.0, "cy": 10.0, "rx": 5.0, "ry": 5.0, "sh": 16, "hip": 23, "left": 4, "right": 3},
	"child": {"cx": 12.0, "cy": 14.0, "rx": 4.6, "ry": 4.6, "sh": 19, "hip": 25, "left": 3, "right": 3},
	# The farmer's own toddler (Child): still smaller, the head nearly as wide as the shoulders.
	"toddler": {"cx": 12.0, "cy": 18.0, "rx": 4.4, "ry": 4.3, "sh": 23, "hip": 27, "left": 3, "right": 2},
}
## The farmer's child's bodies (Child, data/child.json figures): on hands and knees (draw_crawler),
## a toddler, a child.
const LITTLE_BUILDS: Array[String] = ["crawler", "toddler", "child"]
## The crawl, per frame: [near hand x, far hand x, near knee x, far knee x, body drop]; the
## hands and knees go forward (screen left, negative) in turn, the body dipping between.
const CRAWL := {
	"idle": [[0, 0, 0, 0, 0]],
	"walk": [[-1, 1, 1, -1, 0], [0, 0, 0, 0, 1], [1, -1, -1, 1, 0], [0, 0, 0, 0, 1]],
}

## The farmer's own look: an indigo noragi (work jacket) with a white collar band and a straw
## rope belt, slate monpe trousers, dark jika-tabi, a red tenugui tied round the head.
const FARMER_LOOK := {
	"outfit": "noragi", "hair_style": "tenugui", "build": "adult", "hair": "5a3a22", "skin": "f2c79b",
	"top": "3e64b4", "waist": "e8e2d0", "lower": "4a4e5a", "accent": "c8452c", "shoes": "34343e",
}

## Per pose, per frame: [body drop, near leg x shift, near leg lift, far leg x shift, far leg
## lift, near hand x shift, far hand x shift]. Negative x = the way the figure faces (left).
## Walk / run cycles go contact, pass, contact, pass: on contact the legs are spread with the
## opposite arm forward and the body a pixel lower; on a pass one foot is lifted under the body.
const POSES := {
	"idle": [[0, 0, 0, 0, 0, 0, 0]],
	"walk": [[1, -2, 0, 2, 0, 2, -2], [0, 0, 0, 0, 2, 0, 0], [1, 2, 0, -2, 0, -2, 2], [0, 0, 2, 0, 0, 0, 0]],
	"run": [[1, -3, 0, 3, 0, 3, -3], [0, 0, 0, 0, 3, 0, 0], [1, 3, 0, -3, 0, -3, 3], [0, 0, 3, 0, 0, 0, 0]],
	# Tired: slumped, the head hung forward; slow heavy breaths standing, short dragging steps.
	"tired_idle": [[1, 0, 0, 0, 0, 0, 0], [2, 0, 0, 0, 0, 0, 0]],
	"tired_walk": [[2, -1, 0, 1, 0, 1, -1], [1, 0, 0, 0, 1, 0, 0], [2, 1, 0, -1, 0, -1, 1], [1, 0, 1, 0, 0, 0, 0]],
	# Holding: both arms up beside the head steadying the item overhead; shorter, careful steps,
	# the load bobbing with the body.
	"hold_idle": [[0, 0, 0, 0, 0, 0, 0]],
	"hold_walk": [[1, -2, 0, 2, 0, 0, 0], [0, 0, 0, 0, 2, 0, 0], [1, 2, 0, -2, 0, 0, 0], [0, 0, 2, 0, 0, 0, 0]],
	# Cradling: the baby or the crawler held in both arms in front of the chest, the hands under
	# them (cradle_at); the same careful steps as holding.
	"cradle_idle": [[0, 0, 0, 0, 0, 0, 0]],
	"cradle_walk": [[1, -2, 0, 2, 0, 0, 0], [0, 0, 0, 0, 2, 0, 0], [1, 2, 0, -2, 0, 0, 0], [0, 0, 2, 0, 0, 0, 0]],
	# Fishing: both hands together in front on the rod butt; waiting the rod stands up still, on
	# a bite the farmer leans in and the tip jerks down.
	"fish_wait": [[0, 0, 0, 0, 0, 0, 0]],
	"fish_bite": [[1, -1, 0, 1, 0, 0, 0], [1, -1, 0, 1, 0, 0, 0]],
	# Eating / drinking: standing, the near hand up at the mouth (MOUTH); eating bites, then chews
	# with the hand lowered a little; drinking tips the cup up on the sip.
	"eat": [[0, 0, 0, 0, 0, 0, 0], [1, 0, 0, 0, 0, 0, 0]],
	"drink": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0]],
	# A villager's hammer (0 = raised over the shoulder, 1 = the blow, dipping into it) and rod.
	"work": [[0, 0, 0, 0, 0, 0, 0], [1, -1, 0, 1, 0, 0, 0]],
	# The farmer's tool swings: like the hammer's, raised (0) then the blow, dipping into it (1);
	# the can is held out in front (0), then tipped over the cells, leaning into it (1).
	"swing_hoe": [[0, 0, 0, 0, 0, 0, 0], [1, -1, 0, 1, 0, 0, 0]],
	"swing_sickle": [[0, 0, 0, 0, 0, 0, 0], [1, -1, 0, 1, 0, 0, 0]],
	"swing_hammer": [[0, 0, 0, 0, 0, 0, 0], [1, -1, 0, 1, 0, 0, 0]],
	"swing_axe": [[0, 0, 0, 0, 0, 0, 0], [1, -1, 0, 1, 0, 0, 0]],
	"swing_can": [[0, 0, 0, 0, 0, 0, 0], [1, -1, 0, 1, 0, 0, 0]],
	# Sowing: the near hand down in the hip basket for a pinch of seed (0), then flung out in front
	# at chest height with the seeds falling from it, a half step forward (1).
	"swing_seeds": [[0, 0, 0, 0, 0, 0, 0], [0, -1, 0, 1, 0, 0, 0]],
	"fish": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0]],
	# A villager putting a letter in at a door (Ren's round): the near hand up in front with the
	# letter (0), then pushed a pixel further as it slips in (1).
	"post": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0]],
	# A villager poling a boat (Mio's ferry): both hands on a long pole planted at the front
	# (screen left) down into the water, high on it (0), then pushing down on it, the body
	# dipping a pixel (1).
	"pole": [[0, 0, 0, 0, 0, 0, 0], [1, 0, 0, 0, 0, 0, 0]],
	# The goldfish scoop at the Lantern Night tub: crouched low over the water, knees apart, the
	# paper scoop held out in front just over it and the small bowl at the belly in the other
	# hand ("scoop"); just after a dip the scoop comes up to the bowl and the body rises a little
	# ("scoop_lift"). Colours: data/farmer_art.json `scoop`.
	"scoop": [[3, -1, 0, 1, 0, 0, 0]],
	"scoop_lift": [[2, -1, 0, 1, 0, 0, 0]],
	# Soaking at the footbath (Game.soak): sat on its edge, the thighs toward the eye as a lap
	# (_lap, from the front), the shins hanging down into the water, the hands at the knees; now
	# and then the near foot stirs the water (1).
	"soak": [[2, -3, 0, -1, 0, -1, -3], [2, -3, 1, -1, 0, -1, -3]],
	# On the way down onto the footbath's bench and up off it: bent at the knees, the hands going
	# to them (Game.still_pose while soak_amount < 0.6).
	"soak_down": [[1, -2, 0, 0, 0, 0, -2]],
	# Sat on the bench, the legs lifted over the rim on the way into the water (and back out): the
	# lap, the shins raised under it (Game.still_pose between sit_steps).
	"soak_swing": [[2, -3, 4, -1, 4, -1, -3]],
	# Half way: the legs coming up off the bench (and down again into the water).
	"soak_lift": [[2, -3, 2, -1, 2, -1, -3]],
	# In a bath up to the shoulders (data/baths.json, _bathe): only the head, the bare shoulders
	# and a folded towel on the head over the water, which is the picture's bottom; a slow breath
	# lifts them a pixel (1).
	"bathe": [[0, 0, 0, 0, 0, 0, 0], [0, 0, 0, 0, 0, 0, 0]],
}
## Per eat / drink frame: [hand offset from the mouth, what it holds: "bite" (a morsel at the
## lips), "chew" (the bitten rest), "cup" (upright at the lips), "tip" (tipped up)].
const MOUTH := {
	"eat": [[Vector2i(0, 1), "bite"], [Vector2i(1, 3), "chew"]],
	"drink": [[Vector2i(0, 2), "cup"], [Vector2i(0, 0), "tip"]],
}
## The farmer's rod tip per fishing frame (sprite pixels; the line starts here), and a villager's.
const ROD_TIPS := {"fish_wait": [Vector2i(1, 2)], "fish_bite": [Vector2i(0, 12), Vector2i(0, 10)]}
const VILLAGER_ROD_TIPS: Array[Vector2i] = [Vector2i(1, 4), Vector2i(1, 7)]


static func frames(pose: String) -> int:
	return POSES[pose].size()


static func row(pose: String, frame: int) -> Array:
	var rows: Array = POSES.get(pose, POSES.idle)
	return rows[frame % rows.size()]


static func rod_tip(pose: String, frame: int) -> Vector2i:
	var tips: Array = ROD_TIPS.get(pose, [Vector2i(1, 2)])
	return tips[frame % tips.size()]


## The body plan of a look ("build": adult / elder / child; unknown or missing: adult).
static func plan(look: Dictionary) -> Dictionary:
	return BUILDS.get(str(look.get("build", "adult")), BUILDS.adult)


## The top row of the head (hair included, a hat's crown not) for a look, standing.
static func head_top(look: Dictionary) -> int:
	var b := plan(look)
	return floori(b.cy - b.ry)


## Where the hands are on a frame: {"near": top-left of the near hand's 2 x 2, "far": the far's}.
static func hands(look: Dictionary, back: bool, pose: String, frame: int) -> Dictionary:
	var r := _rig(look, pose, frame)
	return _hands(r, back, pose, frame)


## The row the held item rests on (just above the raised hands) on a hold frame.
static func hold_row(pose: String, frame: int) -> int:
	return hands(FARMER_LOOK, false, pose, frame).near.y + 1


## Where a little one held in the arms (the cradle poses) sits on a frame: the column of the
## middle of their picture and the row just below it. From the front they sit against the chest
## on the near side, on the arm at the hip, the farmer's chin clear, the hands under them; from the back they go behind the farmer, raised to
## look over the near shoulder (the views draw them behind the figure then).
static func cradle_at(pose: String, frame: int, back := false, view := "") -> Vector2i:
	var r := _rig(FARMER_LOOK, pose, frame)
	match view:   # the turned views (draw_view): in front of the belly, behind over the left shoulder, before the chest in profile
		"face":
			return Vector2i(roundi(plan(FARMER_LOOK).cx), r.hip + 1)
		"away":
			return Vector2i(r.x0 - 1, r.sh + 4)
		"side":
			return Vector2i(r.bx - 4, r.hip + 1)
	if back:
		return Vector2i(r.x0 - 1, r.sh + 4)
	return Vector2i(r.x1 - 1, r.hip + 1)


## Where the mine lantern (7 x 11, its loop at x 3) hangs: from the near hand, swinging with it;
## with the arms up holding something or both hands on the rod, at the near hip instead.
static func lantern_at(pose: String, frame: int, back := false) -> Vector2i:
	var r := _rig(FARMER_LOOK, pose, frame)
	if pose.begins_with("hold") or ROD_TIPS.has(pose):
		return Vector2i(3 if back else 14, r.hip - 3)
	var h: Vector2i = _hands(r, back, pose, frame).near
	return Vector2i(h.x - 2, mini(h.y - 2, H - 11))   # held a little higher rather than in the ground


## The figure for a look, side, pose and frame. `farmer` adds the farmer's own pieces (the hip
## basket, sweat when tired, the bamboo rod); a villager's fish pose has their own rod and line.
static func draw(look: Dictionary, back: bool, pose: String, frame: int, farmer := false) -> Image:
	var img := _blank()
	var c := colors(look)
	_begin(c, look, farmer)
	var out := _bathe(img, c, look, back, frame) if pose == "bathe" else _draw(img, c, look, back, pose, frame, farmer)
	return _end(out)


## The figure in one of the eight-way views (FarmerAnim.view_of): "front" / "back" as draw;
## "face" (straight toward the eye), "away" (straight from behind) and "side" (in profile, walking
## to the screen's left; mirrored for the right) for the walking poses (FarmerAnim.TURNED_POSES).
static func draw_view(look: Dictionary, view: String, pose: String, frame: int, farmer := false) -> Image:
	if not view in TURNED_VIEWS or pose == "bathe":
		return draw(look, view == "back", pose, frame, farmer)
	var img := _blank()
	var c := colors(look)
	_begin(c, look, farmer)
	return _end(_draw_turned(img, c, look, view, pose, frame, farmer))


## Starts the refined pass for one figure: its numbers and its materials.
static func _begin(c: Dictionary, look: Dictionary, farmer: bool) -> void:
	_cur = art() if farmer else villager_art()
	_lines.clear()
	_materials(c, look, farmer)


## Ends it: the rim round the silhouette, the state cleared.
static func _end(img: Image) -> Image:
	_silhouette(img)
	_lines.clear()
	_cur = {}
	return img


static func _draw(img: Image, c: Dictionary, look: Dictionary, back: bool, pose: String, frame: int, farmer: bool) -> Image:
	var r := _rig(look, pose, frame)
	var p := row(pose, frame)
	var style := str(look.get("hair_style", "short"))
	var outfit := str(look.get("outfit", "happi"))
	var hd := _hands(r, back, pose, frame)
	var tired := pose.begins_with("tired")
	var hold := pose.begins_with("hold")
	var cradle := pose.begins_with("cradle")
	var rod := ROD_TIPS.has(pose) or pose == "fish"
	var poling := pose == "pole"
	var scoop := pose.begins_with("scoop")
	var mouth: Array = MOUTH[pose][frame % frames(pose)] if MOUTH.has(pose) else []
	var sleeve := "wide" if outfit == "kimono" else ("short" if outfit == "shirt_shorts" else ("bare" if outfit == "towel" else "narrow"))
	# Screen-left / -right shoulders (the top-left of each sleeve's first row).
	var sh_l := Vector2i(r.x0 - 3 if not back else r.x0 - 2, r.sh + 1)
	var sh_r := Vector2i(r.x1 - 1 if not back else r.x1 + 1, r.sh + 1)
	var near_sh := sh_l if back else sh_r
	var far_sh := sh_r if back else sh_l

	if style == "long" and not back:
		_long_hair_behind(img, r, c)
	# The far arm, behind the body (rod and work poses draw it after, both hands in front).
	if not rod and not poling and not scoop and not (cradle and not back):
		_arm(img, far_sh, hd.far, c, sleeve, hold)
	# Legs: far first, then near. From the front the far leg is on the left, from the back on the right.
	var far_x: int = (r.bx + 1 if back else r.bx - 3) + p[3]
	var near_x: int = (r.bx - 3 if back else r.bx + 1) + p[1]
	for leg in [[far_x, p[4]], [near_x, p[2]]] if not (pose == "soak" and back) else []:   # sat from behind: the legs are in front of him
		_leg(img, r, c, outfit, leg[0], leg[1])
	_torso(img, r, c, outfit, back, farmer)
	if pose in ["soak", "soak_lift", "soak_swing"] and not back:
		_lap(img, r, c, outfit)
	if style == "long" and back:
		_long_hair_down_back(img, r, c)
	if farmer and outfit != "towel":   # no hip basket over a bathing towel
		_basket(img, r, back)
	if look.has("bag"):   # a shoulder bag: the strap across the body, the bag at the far hip
		_bag(img, r, back, Color(str(look.bag)))
	if rod:   # both arms reach forward to the rod butt in front (screen left)
		var tip: Vector2i = rod_tip(pose, frame) if farmer else VILLAGER_ROD_TIPS[frame % 2]
		_arm(img, far_sh, hd.far, c, sleeve, false)
		_rod(img, hd.near + Vector2i(1, 1), tip, farmer)
		if not farmer:   # the line hangs from the tip
			for y in range(tip.y + 1, H - 1):
				_dot(img, tip.x, y, Color(0.92, 0.92, 0.86, 0.85))
	if poling:   # the pole from over the head down past the feet, both hands on it
		_pole(img, r, frame % 2 == 1)
		_arm(img, far_sh, hd.far, c, sleeve, false)
	if scoop:   # the far hand reaches round in front of the belly to hold the bowl
		_arm(img, far_sh, hd.far, c, sleeve, false)
	if cradle and not back:   # both hands in front under the little one
		_arm(img, far_sh, hd.far, c, sleeve, false)
	_head(img, r, c, style, back, tired)
	if hold:
		_arm(img, near_sh, hd.near, c, sleeve, true)
	elif not mouth.is_empty():
		var at: Vector2i = hd.near
		var what: String = mouth[1] if not back else ""
		_arm(img, near_sh, at, c, sleeve, false, what)
	elif scoop:
		_arm(img, near_sh, hd.near, c, sleeve, false)
		_bowl(img, hd.far)   # over the near arm, so it reads against the jacket
		_poi(img, hd.near, pose == "scoop_lift")
	elif pose == "post":
		_arm(img, near_sh, hd.near, c, sleeve, false)
		_letter(img, hd.near, frame % 2 == 1)
	elif pose == "work":
		_hammer(img, hd.near, frame % 2 == 0, back)
		_arm(img, near_sh, hd.near, c, sleeve, frame % 2 == 0)
	elif pose.begins_with("swing_"):
		var tool := pose.trim_prefix("swing_")
		var pinch := tool == "seeds" and frame % 2 == 0   # the pinch of seed over the fist, so over the sleeve too
		if not pinch:
			_tool(img, tool, hd.near, frame % 2 == 0, back)
		_arm(img, near_sh, hd.near, c, sleeve, frame % 2 == 0 and not tool in ["can", "seeds"])
		if pinch:
			_tool(img, tool, hd.near, true, back)
	else:
		_arm(img, near_sh, hd.near, c, sleeve, false)
	if tired and farmer:   # a drop of sweat by the brow: before the face, or behind the head
		var sx := roundi(r.cx) + (6 if back else -7)
		var sy := roundi(r.cy) - 3
		_dot(img, sx, sy, Color.WHITE)
		_r(img, sx, sy + 1, 1, 2, SWEAT)
	return img


## A walking pose in a turned view (draw_view). Straight on ("face", "away") the legs stand side
## by side, the stepping foot lower (nearer the eye) or lifted, the arms at the sides swinging a
## pixel up and down; in profile ("side") the legs and the near arm swing along the way walked,
## the far arm behind the body. The head (_head with the view), the torso and the farmer's basket
## as in the three-quarter pictures, the basket on the figure's left hip.
static func _draw_turned(img: Image, c: Dictionary, look: Dictionary, view: String, pose: String, frame: int, farmer: bool) -> Image:
	var r := _rig(look, pose, frame)
	if view != "side":
		r.cx = float(plan(look).cx)   # no lean sideways straight on (only forward, by the drop)
	var p := row(pose, frame)
	var style := str(look.get("hair_style", "short"))
	var outfit := str(look.get("outfit", "happi"))
	var tired := pose.begins_with("tired")
	var hold := pose.begins_with("hold")
	var sleeve := "wide" if outfit == "kimono" else ("short" if outfit == "shirt_shorts" else ("bare" if outfit == "towel" else "narrow"))
	var away := view == "away"
	var hd := turned_hands(r, view, pose, frame)
	var bx: int = r.bx
	# Eating or drinking: what the hand at the mouth holds (none seen from behind).
	var what := ""
	if MOUTH.has(pose) and not away:
		what = str(MOUTH[pose][frame % frames(pose)][1])
	if view == "side":
		if style == "long":
			_long_hair_behind(img, r, c)
		_arm(img, Vector2i(bx - 2, r.sh + 1), hd.far, c, sleeve, hold)   # the far arm, behind the body
		for leg in [[bx - 2 + int(p[3]), int(p[4])], [bx - 2 + int(p[1]), int(p[2])]]:
			_leg(img, r, c, outfit, leg[0], leg[1])
		_torso(img, r, c, outfit, false, farmer)
		if farmer and outfit != "towel":   # the basket at the near (left) hip, toward the back
			_basket_at(img, bx, r.hip - 3)
		if look.has("bag"):
			_bag(img, r, false, Color(str(look.bag)))
		_head(img, r, c, style, false, tired, "side")
		_arm(img, Vector2i(bx - 2, r.sh + 1), hd.near, c, sleeve, hold, what)
	else:
		if style == "long" and not away:   # long hair down behind both shoulders
			_long_hair_behind(img, r, c)
			var hair := _blank()
			var icx := roundi(r.cx)
			_r(hair, icx - 6, roundi(r.cy), 4, r.sh + 5 - roundi(r.cy), c.h)
			_stamp(img, hair)
		# Side by side: the screen-left leg and the screen-right one; a step puts one foot a pixel
		# lower (nearer the eye) and lifts the other.
		var step := _turned_step(p, away)
		for leg in [[bx - 3, int(step[0])], [bx, int(step[1])]]:
			_leg_straight(img, r, c, outfit, leg[0], leg[1])
		_torso(img, r, c, outfit, away, farmer)
		if style == "long" and away:
			_long_hair_down_back(img, r, c)
		if farmer and outfit != "towel":   # on the figure's left hip: the screen's right from the front, left from behind
			_basket(img, r, away)
		if look.has("bag"):
			_bag(img, r, away, Color(str(look.bag)))
		_head(img, r, c, style, away, tired, view)
		_arm(img, Vector2i(r.x0 - 3, r.sh + 1), hd.left, c, sleeve, hold)
		_arm(img, Vector2i(r.x1 - 1, r.sh + 1), hd.right, c, sleeve, hold, what)
	if tired and farmer and view != "away":   # a drop of sweat by the brow
		var sx := roundi(r.cx) + (-7 if view == "side" else 5)
		var sy := roundi(r.cy) - 3
		_dot(img, sx, sy, Color.WHITE)
		_r(img, sx, sy + 1, 1, 2, SWEAT)
	return img


## The feet straight on, from a pose row: [screen-left leg, screen-right leg], each a lift (px
## up; -1: a pixel lower, that foot put forward toward the eye). The figure's left leg (the pose's
## "near") is on the screen's right from the front, on its left from behind.
static func _turned_step(p: Array, away: bool) -> Array:
	var near := int(p[2])
	var far := int(p[4])
	if int(p[1]) != 0:   # a contact frame: the near foot forward (p[1] < 0) or back
		var nearer := (int(p[1]) < 0) != away   # nearer the eye
		near = -1 if nearer else 1
		far = 1 if nearer else -1
	return [near, far] if away else [far, near]


## One leg straight on: trousers, shorts or a robe's foot, 3 px wide; the shoe as wide, its sole
## and a split toe down the middle. `lift` px up, or -1: a pixel lower (forward).
static func _leg_straight(dst: Image, r: Dictionary, c: Dictionary, outfit: String, x: int, lift: int) -> void:
	var L := _blank()
	var bottom := mini(FOOT - lift, H - 1)
	if outfit == "kimono":
		_r(L, x, bottom - 1, 3, 1, Color("f0ece0"))
		_r(L, x, bottom, 3, 1, c.k)
		_stamp(dst, L)
		return
	var top: int = r.hip - 1
	var bare := outfit in ["shirt_shorts", "towel"]
	var shin: Color = c.s if bare else c.l
	var shin_dark: Color = c.S if bare else c.L
	_r(L, x, top, 3, bottom - top - 1, shin)
	_r(L, x + 2, top, 1, bottom - top - 1, shin_dark)
	if outfit == "noragi":   # monpe gathered at the ankle into the tabi, its clasp, the rubber sole
		_r(L, x, bottom - 3, 3, 1, shin_dark)
		_r(L, x, bottom - 2, 3, 2, c.k)
		_dot(L, x + 1, bottom - 1, c.K)   # the split toe
		_dot(L, x + 2, bottom - 2, c["k+"])
		_r(L, x, bottom, 3, 1, c.k.lerp(Color(str(_cur.sole)), float(_cur.sole_mix)))
	else:
		_r(L, x, bottom - 1, 3, 2, c.k)
		_dot(L, x + 2, bottom, c.K)
	_stamp(dst, L)


## The hands in a turned view: {"left", "right"} straight on (the screen's sides), {"near",
## "far"} in profile. Hanging at the hips, swung a pixel up / down straight on and along the way
## walked in profile; up beside the head carrying something.
static func turned_hands(r: Dictionary, view: String, pose: String, frame: int) -> Dictionary:
	var p := row(pose, frame)
	var down: int = r.hip - 1 + (1 if r.tired else 0)
	var top := floori(r.cy - r.ry)
	var bx: int = r.bx
	var icx := roundi(r.cx)
	var icy := floori(r.cy)
	var m: Vector2i = MOUTH[pose][frame % frames(pose)][0] if MOUTH.has(pose) else Vector2i.ZERO
	if view == "side":
		if pose.begins_with("hold"):   # both up over the head, the near one in front
			return {"near": Vector2i(bx - 1, top - 1), "far": Vector2i(bx + 2, top - 1)}   # over the back of the head, clear of the face
		if pose.begins_with("cradle"):   # both forward under the little one before the chest
			return {"near": Vector2i(bx - 7, r.hip + 1), "far": Vector2i(bx - 3, r.hip + 1)}
		if MOUTH.has(pose):   # the near hand up before the face, the far one hanging
			return {"near": Vector2i(floori(r.cx - r.rx), icy + 3) + m, "far": Vector2i(bx - 1, down - 1)}
		return {"near": Vector2i(bx - 2 + int(p[5]), down), "far": Vector2i(bx - 1 + int(p[6]), down - 1)}
	if pose.begins_with("hold"):
		return {"left": Vector2i(r.x0 - 3, top - 1), "right": Vector2i(r.x1 + 1, top - 1)}
	if pose.begins_with("cradle"):   # in front: both under the little one; from behind, bent in at the sides
		if view == "away":
			return {"left": Vector2i(r.x0 - 1, r.hip - 4), "right": Vector2i(r.x1, r.hip - 4)}
		return {"left": Vector2i(r.x0, r.hip + 1), "right": Vector2i(r.x1 - 1, r.hip + 1)}
	if MOUTH.has(pose):   # the figure's left hand at the mouth (the screen's right from the front; behind, at the left cheek)
		if view == "away":
			return {"left": Vector2i(icx - 6, icy + 3) + m, "right": Vector2i(r.x1 + 1, down)}
		return {"left": Vector2i(r.x0 - 3, down), "right": Vector2i(icx - 2, icy + 3) + m}
	# The near hand (the figure's left: the screen's right from the front) swings forward when
	# p[5] < 0: a pixel lower nearer the eye, a pixel higher away from it.
	var swing := 0
	if int(p[5]) != 0:
		swing = 1 if (int(p[5]) < 0) != (view == "away") else -1
	var near_dy := swing
	return {"left": Vector2i(r.x0 - 3, down - near_dy), "right": Vector2i(r.x1 + 1, down + near_dy)} if view == "face" \
		else {"left": Vector2i(r.x0 - 3, down + near_dy), "right": Vector2i(r.x1 + 1, down - near_dy)}


## Where the mine lantern hangs in a turned view: from the screen-right hand straight on, the
## near hand in profile (as lantern_at).
static func turned_lantern_at(pose: String, frame: int, view: String) -> Vector2i:
	var r := _rig(FARMER_LOOK, pose, frame)
	if pose.begins_with("hold"):
		return Vector2i(14, r.hip - 3)
	var hd := turned_hands(r, view, pose, frame)
	var h: Vector2i = hd.near if view == "side" else hd.right
	return Vector2i(h.x - 2, mini(h.y - 2, H - 11))


## The hip basket with its top-left at `x`, `y` (seen from the side: at the hip toward the back).
static func _basket_at(dst: Image, x: int, y: int) -> void:
	var L := _blank()
	var tn := tones(BASKET)
	_r(L, x, y, 4, 4, BASKET)
	_r(L, x, y, 4, 1, tn[2])
	for j in range(1, 4):
		for i in 4:
			if (i + j) % 2 == 0:
				_dot(L, x + i, y + j, tn[0])
	_r(L, x + 1, y - 2, 2, 1, tn[3])
	_stamp(dst, L)


## In a bath up to the shoulders (pose "bathe"): the head and the bare shoulders, low in the
## picture, the water across its bottom rows (BATH_WATER, its lit ripple on top) so the figure
## reads as sat in it; a folded white towel on the crown. Nothing below the shoulders is drawn:
## everyone bathes in a wrap in this valley (data/baths.json). A hat stays out of the water.
const BATH_WATER := Color("6fb0aa")
const BATH_RIPPLE := Color("a9dcd4")
const TOWEL := Color("f2f0ea")
const TOWEL_FOLD := Color("c9c6bc")


static func _bathe(img: Image, c: Dictionary, look: Dictionary, back: bool, frame: int) -> Image:
	var r := _rig(look, "idle", 0)
	var style := str(look.get("hair_style", "short"))
	if style == "straw_hat":
		style = "short"
	var surface := FOOT - 1   # the ripple's row; the water fills the row under it
	var shift: int = surface - (int(r.sh) + 3) + frame % 2   # the shoulders three rows over the water; a breath lifts them
	r.cy = float(r.cy) + shift
	r.sh = int(r.sh) + shift
	r.hip = int(r.hip) + shift
	var x0: int = int(r.x0) - 2
	var x1: int = int(r.x1) + 2
	for y in range(int(r.sh), surface):   # the shoulders, rounded at the top corners, shaded down the right
		var inset := 1 if y == int(r.sh) else 0
		_r(img, x0 + inset, y, x1 - x0 - inset * 2, 1, c.s)
		_dot(img, x1 - 1 - inset, y, c.S)
	_dot(img, roundi(r.cx) - 2, int(r.sh) + 1, c.S)   # the collarbone's shadow under the chin
	_dot(img, roundi(r.cx) + 1, int(r.sh) + 1, c.S)
	if style == "long":   # the hair behind the head from the front, down the back from behind
		if back:
			_long_hair_down_back(img, r, c)
		else:
			_long_hair_behind(img, r, c)
	_head(img, r, c, style, back, false)
	# The towel folded flat on the crown.
	var top := floori(float(r.cy) - float(r.ry)) - (2 if style == "bun" else 1)
	_r(img, roundi(r.cx) - 4, top - 1, 8, 2, TOWEL)
	_r(img, roundi(r.cx) - 4, top, 8, 1, TOWEL_FOLD)
	_dot(img, roundi(r.cx) + 3, top - 1, TOWEL_FOLD)
	# The water: its lit ripple, then the water to the bottom.
	_r(img, x0 - 2, surface, x1 - x0 + 4, 1, BATH_RIPPLE)
	_r(img, x0 - 3, surface + 1, x1 - x0 + 6, H - surface - 1, BATH_WATER)
	return img


## The farmer's child in `build` (LITTLE_BUILDS): the crawler on hands and knees, or standing
## as a toddler or a child in the ordinary rig. Poses idle and walk.
static func draw_little(build: String, look: Dictionary, back: bool, pose: String, frame: int) -> Image:
	if build == "crawler":
		return draw_crawler(look, back, pose, frame)
	var l := look.duplicate()
	l.build = build if BUILDS.has(build) else "toddler"
	return draw(l, back, pose if pose == "walk" else "idle", frame)


## A baby crawling on hands and knees, small beside the grown-ups (about 15 x 11 px: a third of
## the farmer's height), the big round head in front (screen left, the way the figure faces), the
## happi over the back, the rump up behind, the soles of the feet turned up. Seen from the back the
## head shows its hair. Hands and knees on the bottom rows like every figure's feet.
static func draw_crawler(look: Dictionary, back: bool, pose: String, frame: int) -> Image:
	var img := _blank()
	var c := colors(look)
	_begin(c, look, false)
	var rows: Array = CRAWL.get(pose, CRAWL.idle)
	var p: Array = rows[frame % rows.size()]
	var d: int = p[4]
	var g := FOOT
	# The far arm and leg, behind the body.
	var L := _blank()
	_limb(L, Vector2i(9, g - 5 + d), Vector2i(8 + p[1], g - 1), c.t, c.T)
	_r(L, 7 + p[1], g, 2, 1, c.S)            # the far hand, flat on the floor
	_limb(L, Vector2i(15, g - 4 + d), Vector2i(15 + p[3], g - 1), c.l, c.L)
	_r(L, 15 + p[3], g - 1, 4, 2, c.L)       # the shin along the floor
	_r(L, 19 + p[3], g - 2, 1, 2, c.S)       # the sole turned up
	_stamp(img, L)
	# The body: a round back in the happi, the sash, the rump up behind.
	L = _blank()
	var by := g - 4.5 + d
	_oval(L, 13.5, by, 4.2, 2.5, c.t)
	_oval(L, 16.0, by - 1.0, 2.0, 2.0, c.t)
	for y in range(g - 9 + d, g + d):   # the side away from the light
		for x in range(14, 19):
			if _inside(x, y) and L.get_pixel(x, y).a > 0.0 and (x + 0.5 - 13.5) + (y + 0.5 - by) > 3.0:
				_dot(L, x, y, c.T)
	_r(L, 10, g - 7 + d, 2, 1, c["t+"])
	_r(L, 13, g - 7 + d, 1, 5, c.W)          # the sash round the middle
	_r(L, 12, g - 7 + d, 1, 5, c.w)
	if back:   # the round crest (mon) on the back of the happi
		_r(L, 15, g - 7 + d, 2, 2, c.w)
	_stamp(img, L)
	# The near leg: the thigh down from the hip to the knee, the shin back along the floor.
	L = _blank()
	_limb(L, Vector2i(14, g - 3 + d), Vector2i(13 + p[2], g - 1), c.l, c.L)
	_r(L, 13 + p[2], g - 1, 4, 2, c.l)
	_r(L, 17 + p[2], g - 2, 1, 2, c.s)
	_stamp(img, L)
	# The head, big and forward, a little above the hands.
	var style := str(look.get("hair_style", "short"))
	_baby_head(img, 7.5, g - 7.0 + d, c, style if style in ["short", "bun"] else "short", back)
	# The near arm in front of the body, down to the hand on the floor.
	L = _blank()
	_limb(L, Vector2i(10, g - 4 + d), Vector2i(9 + p[0], g - 1), c.t, c.T)
	_r(L, 8 + p[0], g, 3, 1, c.s)
	_stamp(img, L)
	return _end(img)


## A crawler's round head (rx 3.2, ry 3.0) at (cx, cy): the hair on the crown and, from the front,
## the back of the head; a small face turned towards the lower left (dot eyes, a pink cheek), or
## from the back the hair all over but the near cheek. A short tuft or a small bun on top.
static func _baby_head(dst: Image, cx: float, cy: float, c: Dictionary, style: String, back: bool) -> void:
	var L := _blank()
	var rx := 3.2
	var ry := 3.0
	_oval(L, cx, cy, rx, ry, c.s)
	var icx := roundi(cx)
	var icy := floori(cy)
	var top := floori(cy - ry)
	for y in range(top, ceili(cy + ry) + 1):
		for x in range(floori(cx - rx), ceili(cx + rx) + 1):
			if not _inside(x, y) or L.get_pixel(x, y).a == 0.0:
				continue
			var fx := x + 0.5 - cx
			var fy := y + 0.5 - cy
			var hair := (not (fx < -1.5 and fy > -0.5)) if back else (fy < -1.4 or (fx > 1.8 and fy < 1.0))
			if hair:
				_dot(L, x, y, c["h+"] if fx + fy < -3.0 else (c.H if fx + fy > 2.0 else c.h))
	if not back:
		_dot(L, icx - 2, icy, c.e)
		_dot(L, icx, icy, c.e)
		_dot(L, icx - 1, icy + 1, c.s.lerp(Color("e87060"), 0.35))   # a round pink cheek
		_dot(L, icx + 1, icy + 1, c.S)                              # the ear
	else:
		_dot(L, icx - 3, icy + 1, c.S)                              # the near ear's edge
	if style == "bun":   # a little knot of hair on the crown
		_oval(L, cx + (0.0 if back else 1.0), top - 0.5, 1.6, 1.2, c.h)
	else:
		_dot(L, icx - 1, top - 1, c.h)
		_dot(L, icx + 1, top - 1, c.h)
	_stamp(dst, L)


## A short limb 2 px wide from `a` to `b` (a crawler's arm or thigh), its far side darker.
static func _limb(dst: Image, a: Vector2i, b: Vector2i, col: Color, dark: Color) -> void:
	var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
	for i in n + 1:
		var q := Vector2(a).lerp(Vector2(b), float(i) / maxi(n, 1)).round()
		_r(dst, int(q.x), int(q.y), 2, 1, col)
		_dot(dst, int(q.x) + 1, int(q.y), dark)


## The look's colours with their shades: e eye, h hair, s skin, t top, w waist (obi,
## sash, collar band), l lower (trousers, shorts), a accent (hat, headband, hairpin), k shoes;
## capitals are a shade darker, `<key>+` a little lighter.
static func colors(look: Dictionary) -> Dictionary:
	var pick := func(k: String, fallback: String) -> Color:
		return Color(str(look.get(k, fallback)))
	var c := {"e": EYE, "h": pick.call("hair", "2a2422"), "s": pick.call("skin", "f2c79b"),
		"a": pick.call("accent", "e0c070"), "t": pick.call("top", "6a7a8a"), "w": pick.call("waist", "c8a050"),
		"l": pick.call("lower", "3a3430"), "k": pick.call("shoes", "6b4423")}
	for k in ["h", "s", "a", "t", "w", "l", "k"]:
		c[k.to_upper()] = (c[k] as Color).darkened(0.25)
		c[k + "+"] = (c[k] as Color).lightened(0.18)
	return c


# --- the rig -------------------------------------------------------------------------------

## Rows and columns of a frame: the body plan moved by the frame's drop; running and tired
## figures hang the head forward.
static func _rig(look: Dictionary, pose: String, frame: int) -> Dictionary:
	var b := plan(look)
	var p := row(pose, frame)
	var d: int = p[0]
	var tired := pose.begins_with("tired")
	var lean := -1.0 if pose == "run" or tired or pose == "fish_bite" or pose.begins_with("scoop") else 0.0
	var bx := 12
	return {"bx": bx, "cx": float(b.cx) + lean, "cy": float(b.cy) + d + (1.0 if tired else 0.0),
		"rx": float(b.rx), "ry": float(b.ry), "sh": int(b.sh) + d, "hip": int(b.hip) + d,
		"x0": bx - int(b.left), "x1": bx + int(b.right), "tired": tired, "child": int(b.sh) > 17}


## The hands' top-left pixels. Hanging: at the hip, swung by the pose; tired a pixel lower.
static func _hands(r: Dictionary, back: bool, pose: String, frame: int) -> Dictionary:
	var p := row(pose, frame)
	var down: int = r.hip - 1 + (1 if r.tired else 0)
	var near := Vector2i((r.x0 - 2 if back else r.x1) + p[5], down)
	var far := Vector2i((r.x1 + 2 if back else r.x0 - 3) + p[6], down)
	var top := floori(r.cy - r.ry)
	if pose.begins_with("hold"):   # up beside the head, at its top
		near = Vector2i(r.x0 - 3 if back else r.x1 + 1, top - 1)
		far = Vector2i(r.x1 + 1 if back else r.x0 - 3, top - 1)
	elif pose.begins_with("cradle"):   # in front under the little one (from the back, bent in at the sides)
		near = Vector2i(r.x0 - 1, r.hip - 4) if back else Vector2i(r.x1 + 1, r.hip + 1)
		far = Vector2i(r.x1, r.hip - 4) if back else Vector2i(r.x0 + 1, r.hip + 1)
	elif ROD_TIPS.has(pose) or pose == "fish":   # together in front on the rod butt
		near = Vector2i(r.x0 - 1, r.hip - 4)
		far = Vector2i(r.x0 - 3, r.hip - 5)
	elif MOUTH.has(pose):   # the near hand at the mouth (from the back, at the cheek)
		var m: Vector2i = MOUTH[pose][frame % frames(pose)][0]
		var mouth := Vector2i(roundi(r.cx) - (6 if back else 4), roundi(r.cy) + 3)
		near = mouth + m
	elif pose == "pole":   # on the pole in front: the near hand high, the far one at the waist
		var pushed := frame % 2
		near = _on_pole(r, r.sh - 3 + 2 * pushed)
		far = _on_pole(r, r.hip - 3 + pushed)
	elif pose.begins_with("scoop"):   # the scoop out in front low over the water, the bowl at the belly
		var lift := pose == "scoop_lift"
		near = Vector2i(r.x0 - (1 if lift else 3), r.hip - 4)
		far = Vector2i(r.x1 + 2 if back else r.x0 + 1, r.hip - 3)   # from the back, out at the far side
	elif pose == "post":   # up in front at the chest (from the back, up at the shoulder, toward the door)
		near = Vector2i(r.x0 - 3 - frame % 2, r.sh + (-2 if back else 1) - frame % 2)
	elif pose == "swing_seeds":
		if frame % 2 == 0:   # down at the near hip, in the basket
			near = Vector2i(r.x0 - 3 if back else r.x1 + 1, r.hip - 3)
		else:   # out in front at the chest, letting go
			near = Vector2i(r.x0 - 4, r.sh + 2)
	elif pose == "swing_can":
		if frame % 2 == 0:   # held out in front at the waist
			near = Vector2i(r.x0 - 2, r.hip - 5)
		else:   # tipped, a little lower and further out
			near = Vector2i(r.x0 - 3, r.hip - 4)
	elif pose == "work" or pose.begins_with("swing_"):
		if frame % 2 == 0:   # raised over the near shoulder
			near = Vector2i(r.x0 - 3 if back else r.x1 + 2, r.sh - 4)
		else:   # the blow, out in front at the waist
			near = Vector2i(r.x0 - 3, r.hip - 4)
	return {"near": near, "far": far}


# --- parts ---------------------------------------------------------------------------------

## One leg (trousers, shorts or under a robe only the foot): 3 px wide from the hips to the
## ground, `lift` px shorter when the foot is off the ground; the shoe a toe longer forward.
static func _leg(dst: Image, r: Dictionary, c: Dictionary, outfit: String, x: int, lift: int) -> void:
	var L := _blank()
	var bottom := FOOT - lift
	if outfit == "kimono":   # short steps under the robe: white tabi and a zori show
		var y := FOOT - mini(lift, 1)
		_r(L, x, y - 1, 3, 1, Color("f0ece0"))
		_r(L, x - 1, y, 4, 1, c.k)
		_stamp(dst, L)
		return
	var top: int = r.hip - 1
	var shin: Color = c.s if outfit in ["shirt_shorts", "towel"] else c.l
	var shin_dark: Color = c.S if outfit in ["shirt_shorts", "towel"] else c.L
	if outfit == "noragi":   # the farmer's monpe tucked into jika-tabi
		_r(L, x, top, 3, bottom - top - 2, shin)
		_r(L, x + 2, top, 1, bottom - top - 2, shin_dark)
		_r(L, x, bottom - 3, 3, 1, shin_dark)          # gathered at the ankle
		_r(L, x, bottom - 2, 3, 1, c.k)                # the tabi's ankle
		_dot(L, x + 2, bottom - 2, c["k+"])            # its brass clasp (kohaze)
		_r(L, x - 1, bottom - 1, 4, 1, c.k)            # the foot, a toe longer forward
		_dot(L, x, bottom - 1, c.K)                    # the split between the big toe and the rest
		var sole: Color = c.k.lerp(Color(str(_cur.sole)), float(_cur.sole_mix))
		_r(L, x - 1, bottom, 4, 1, sole)               # the rubber sole
		_stamp(dst, L)
		return
	_r(L, x, top, 3, bottom - top - 1, shin)
	_r(L, x + 2, top, 1, bottom - top - 1, shin_dark)
	if outfit == "noragi":   # monpe gathered at the ankle
		_r(L, x, bottom - 3, 3, 1, shin_dark)
	_r(L, x - 1, bottom - 1, 4, 2, c.k)
	_r(L, x + 2, bottom - 1, 1, 1, c.K)
	_dot(L, x - 1, bottom, c.K)
	_stamp(dst, L)


## The lap of a figure sat down, seen from the front (the soak pose): the thighs coming toward the
## eye side by side below the waist, a darker row under the knees and a line between them, so the
## shins below read as hanging down from a seat, not as legs stood on.
static func _lap(dst: Image, r: Dictionary, c: Dictionary, outfit: String) -> void:
	var L := _blank()
	var top: int = r.hip
	var col: Color = c.get("s", c.get("l", c.k)) if outfit == "shirt_shorts" else c.get("l", c.k)
	var dark: Color = c.get("S", c.get("L", c.K)) if outfit == "shirt_shorts" else c.get("L", c.K)
	_r(L, r.bx - 6, top, 9, 2, col)   # the thighs forward the way the figure faces (screen left; the user saw them the other way)
	_r(L, r.bx - 6, top + 2, 9, 1, dark)
	_r(L, r.bx - 2, top, 1, 2, dark)
	_stamp(dst, L)


## The body's garment from the shoulders down.
static func _torso(dst: Image, r: Dictionary, c: Dictionary, outfit: String, back: bool, farmer: bool) -> void:
	var L := _blank()
	var x0: int = r.x0
	var x1: int = r.x1
	var sh: int = r.sh
	var hip: int = r.hip
	var bx: int = r.bx
	var w := x1 - x0 + 1
	var hem := hip + 1
	match outfit:
		"kimono":
			hem = FOOT - 2
		"shirt_shorts":
			hem = hip - 2
		"towel":   # a bathing towel wrapped from under the arms to the knees, the shoulders bare
			hem = hip + 3
			_r(L, x0 + 1, sh, w - 2, 1, c.s)
			_r(L, x0, sh + 1, w, 2, c.s)
			_r(L, x1 - 1, sh + 1, 2, 2, c.S)
			if not back:
				_r(L, bx - 1, sh - 1, 2, 1, c.S)   # the neck's shadow
			_r(L, x0, sh + 3, w, hem - sh - 2, c.t)
			_r(L, x1 - 1, sh + 3, 2, hem - sh - 2, c.T)   # the side away from the light
			_r(L, x0, sh + 3, w, 1, c["t+"])   # its rolled top edge
			if not back:   # the tucked corner on the chest, a fold down from it
				_dot(L, bx - 2, sh + 4, c.T)
				_dot(L, bx - 2, sh + 5, c.T)
				_dot(L, bx - 1, hem - 1, c.T)
			_r(L, x0, hem, w, 1, c.T)
			_stamp(dst, L)
			return
	_r(L, x0 + 1, sh, w - 2, 1, c.t)   # rounded shoulders
	_r(L, x0, sh + 1, w, hem - sh, c.t)
	_r(L, x1 - 1, sh + 1, 2, hem - sh, c.T)   # the side away from the light
	_r(L, x0, sh + 1, 1, 3, c["t+"])
	# The neck.
	if not back:
		_r(L, bx - 1, sh - 1, 2, 1, c.S)
	match outfit:
		"kimono":
			if back:   # the obi round the waist and its drum bow (otaiko) on the back
				_r(L, x0, hip - 4, w, 4, c.w)
				_r(L, x0, hip - 1, w, 1, c.W)
				_r(L, bx - 2, sh, 4, 1, c.T)   # the collar's back, standing off the nape
			else:
				_r(L, bx - 2, sh, 4, 1, Color("f4f0e6"))   # the white under-collar: a V
				_r(L, bx - 1, sh + 1, 2, 1, Color("f4f0e6"))
				_dot(L, bx - 3, sh + 1, c.T)
				_dot(L, bx + 1, sh + 2, c.T)
				_r(L, x0, hip - 4, w, 4, c.w)   # the obi, a cord across its middle
				_r(L, x0, hip - 1, w, 1, c.W)
				_r(L, x0, hip - 3, w, 1, c.a)
				for y in range(hip, hem + 1):   # the front panel's edge, left over right
					_dot(L, bx - 2 + (y - hip) / 3, y, c.T)
			_r(L, x0, hem, w, 1, c.T)
		"happi", "noragi":
			var band: Color = c.w
			if back:
				_r(L, bx - 2, sh, 4, 1, band)   # the collar band round the back of the neck
				if outfit == "happi":   # a round family crest (mon) between the shoulders
					_r(L, bx - 1, sh + 2, 2, 1, band)
					_r(L, bx - 2, sh + 3, 1, 2, band)
					_r(L, bx + 1, sh + 3, 1, 2, band)
					_r(L, bx - 1, sh + 5, 2, 1, band)
			else:   # the collar band from the neck down the front edge to the hem
				_r(L, bx - 3, sh, 2, 1, band)
				_r(L, bx + 1, sh, 1, 1, band)
				_r(L, bx - 1, sh, 2, 2, c.s if outfit == "happi" else Color("f4f0e6"))
				for y in range(sh + 1, hem + 1):
					_r(L, bx - 3 + mini((y - sh) / 2, 1), y, 2, 1, band)
				_r(L, bx - 2, sh + 1, 1, 1, band)
			if outfit == "noragi":   # kasuri flecks in the indigo, a straw rope belt
				for y in range(sh + 2, hem):
					for x in range(x0 + 1, x1 - 1):
						if (x * 3 + y * 5) % 11 == 0 and not (x >= bx - 3 and x <= bx - 1):
							_dot(L, x, y, c["t+"])
				for x in range(x0, x1 + 1):
					_dot(L, x, hip - 2, BASKET if x % 2 == 0 else BASKET.darkened(0.3))
			else:
				_r(L, x0, hip - 2, w, 1, c.W)   # the sash
			_r(L, x0, hem, w, 1, c.T)
		"shirt_shorts":
			if not back:
				_r(L, bx - 1, sh, 2, 1, c.s)   # a round neck
			_r(L, x0, hem, w, 1, c.T)
			var shorts_top := hem + 1
			_r(L, x0, shorts_top, w, hip + 2 - shorts_top, c.l)
			_r(L, x1 - 1, shorts_top, 2, hip + 2 - shorts_top, c.L)
			_dot(L, bx, hip + 1, c.L)   # between the legs
	_stamp(dst, L)
	if outfit == "kimono" and back:   # the obi's drum bow (otaiko) standing off the back
		var bow := _blank()
		_r(bow, bx - 3, hip - 6, 6, 6, c.w)
		_r(bow, bx - 3, hip - 6, 6, 1, c["w+"])
		_r(bow, bx + 1, hip - 5, 2, 5, c.W)
		_r(bow, bx - 3, hip - 4, 6, 1, c.a)   # the cord through it
		_stamp(dst, bow)


## A sleeve from shoulder `s` (top-left of its first row) to the hand at `hand` (a 2 x 2), the
## hand last so its fingers close over what it holds (`what`, see MOUTH). Raised (`up`), the
## sleeve runs from the shoulder up to just under the hand.
static func _arm(dst: Image, s: Vector2i, hand: Vector2i, c: Dictionary, sleeve: String, up: bool, what := "") -> void:
	var L := _blank()
	var wide := 4 if sleeve == "wide" else 3
	# The sleeve: a wide x 2 brush along the line from the shoulder to just short of the hand.
	var end := hand + Vector2i(0, 1 if up or hand.y < s.y else -1)
	var n := maxi(absi(end.x - s.x), absi(end.y - s.y))
	for i in n + 1:
		var q := Vector2(s).lerp(Vector2(end), float(i) / maxi(n, 1)).round()
		var col: Color = c.t
		var dark: Color = c.T
		if sleeve == "bare" or (sleeve == "short" and i > mini(1, n / 3)):   # a short sleeve, then the bare arm (bare all the way in a towel)
			col = c.s
			dark = c.S
		_r(L, int(q.x), int(q.y), wide, 2, col)
		_r(L, int(q.x) + wide - 1, int(q.y), 1, 2, dark)
	if sleeve == "wide" and not up and hand.y > s.y + 3:   # a kimono sleeve hangs below the arm
		var bx := roundi(lerpf(s.x, hand.x, 0.6)) + 1
		_r(L, bx, s.y + 3, 3, hand.y - s.y - 1, c.t)
		_r(L, bx + 2, s.y + 3, 1, hand.y - s.y - 1, c.T)
	match what:   # what the hand at the mouth holds, under the fingers
		"bite":
			_r(L, hand.x - 1, hand.y - 2, 2, 2, MORSEL)
		"chew":
			_r(L, hand.x - 1, hand.y - 1, 1, 1, MORSEL)
		"cup":
			_r(L, hand.x - 1, hand.y - 3, 3, 1, CUP_TEA)
			_r(L, hand.x - 1, hand.y - 2, 3, 3, CUP)
		"tip":
			_r(L, hand.x - 2, hand.y - 2, 4, 2, CUP)
			_dot(L, hand.x - 2, hand.y - 2, CUP_TEA)
	_r(L, hand.x, hand.y, 2, 2, c.s)
	_dot(L, hand.x + 1, hand.y + 1, c.S)
	_stamp(dst, L)


## The head: a skin oval, the hair by style over it, the face (from the front) or the back of the
## head with a sliver of cheek; hats and bands on top.
static func _head(dst: Image, r: Dictionary, c: Dictionary, style: String, back: bool, tired: bool, view := "") -> void:
	if view == "":
		view = "back" if back else "front"
	var L := _blank()
	var cx: float = r.cx
	var cy: float = r.cy
	var rx: float = r.rx
	var ry: float = r.ry
	var top := floori(cy - ry)
	var icx := roundi(cx)
	var icy := floori(cy)
	_oval(L, cx, cy, rx, ry, c.s)
	# Hair: the crown and, from the front, the back of the head (screen right); from the back all
	# but the near cheek and the nape.
	for y in range(top - 1, ceili(cy + ry) + 1):
		for x in range(floori(cx - rx) - 1, ceili(cx + rx) + 1):
			if not _inside(x, y) or L.get_pixel(x, y).a == 0.0:
				continue
			var fx := x + 0.5 - cx
			var fy := y + 0.5 - cy
			var hair := false
			match view:
				"back":
					hair = not (fx < -3.0 and fy > -0.5 and fy < 3.0) and not (absf(fx) < 1.6 and fy > 3.2)
				"away":   # straight from behind: all hair but the nape
					hair = not (absf(fx) < 1.6 and fy > 3.2)
				"face":   # straight from the front: the crown, a fringe and the temples
					hair = fy < -1.6 or (absf(fx) > 3.4 and fy < 1.6) or (fy < -0.6 and (x + y) % 2 == 0)
				"side":   # in profile to the left: the face's side open, the back of the head hair
					hair = fy < -1.8 or (fx > -0.2 and fy < 3.0 and not (fx > 0.2 and fx < 1.8 and fy > -0.4 and fy < 1.8))
				_:
					hair = fy < -1.6 or (fx > 1.5 and fy < 2.6) or (fy < -0.6 and (x + y) % 2 == 0 and fx < 1.5)
			if hair:
				_dot(L, x, y, c.h)
	# Hair shading: lighter up on the left, darker low on the right.
	for y in range(top, icy + 4):
		for x in range(floori(cx - rx), ceili(cx + rx)):
			if _inside(x, y) and _same(L.get_pixel(x, y), c.h):
				var fx := x + 0.5 - cx
				var fy := y + 0.5 - cy
				if fx + fy < -5.5:
					_dot(L, x, y, c["h+"])
				elif fx + fy > 3.0 or fx > 3.4:
					_dot(L, x, y, c.H)
	if view == "face":   # the face straight on: two eyes, the mouth under them, an ear each side
		for ex in [icx - 3, icx + 1]:
			if tired:
				_dot(L, ex, icy, c.S)
				_dot(L, ex, icy + 1, c.e)
			else:
				_r(L, ex, icy, 1, 2, c.e)
		_dot(L, icx - 4, icy + 2, c.s.lerp(Color("e87060"), 0.35))
		_dot(L, icx + 2, icy + 2, c.s.lerp(Color("e87060"), 0.35))
		_r(L, icx - 2, icy + 3, 2, 1, c.S)   # the mouth
		_dot(L, floori(cx - rx), icy + 1, c.S)   # the ears' edges
		_dot(L, ceili(cx + rx) - 1, icy + 1, c.S)
	elif view == "away":
		_dot(L, floori(cx - rx), icy + 1, c.S)   # both ears' edges
		_dot(L, ceili(cx + rx) - 1, icy + 1, c.S)
	elif view == "side":   # in profile to the left: one eye, the nose past the oval, the ear mid-head
		var ey := icy
		if tired:
			_dot(L, icx - 3, ey, c.S)
			_dot(L, icx - 3, ey + 1, c.e)
		else:
			_r(L, icx - 3, ey, 1, 2, c.e)
		_dot(L, floori(cx - rx) - 1, ey + 1, c.s)   # the nose
		_dot(L, icx - 2, ey + 2, c.s.lerp(Color("e87060"), 0.35))
		_dot(L, icx - 4, ey + 3, c.S)   # the mouth
		_dot(L, icx + 1, ey + 1, c.S)   # the ear
	elif not back:   # the face, turned towards the lower left
		var ey := icy
		for ex in [icx - 4, icx - 1]:
			if tired:   # heavy lids
				_dot(L, ex, ey, c.S)
				_dot(L, ex, ey + 1, c.e)
			else:
				_r(L, ex, ey, 1, 2, c.e)
		_dot(L, icx - 1, ey + 2, c.s.lerp(Color("e87060"), 0.35))   # a little colour in the cheek
		_dot(L, icx - 3, ey + 3, c.S)   # the mouth
		_dot(L, icx + 2, ey + 1, c.S)   # the ear
		_dot(L, icx + 2, ey, c.s)
	else:
		_dot(L, icx - 5, icy + 1, c.S)   # the near ear's edge
	back = view == "back" or view == "away"
	match style:
		"short":
			for x in [icx - 2, icx + 1, icx + 3]:
				_dot(L, x, top - 1, c.h)
		"bun", "long":
			_r(L, icx - 2, top - 1, 4, 1, c.h)
			if style == "bun":   # the knot on the crown, a hairpin through it
				var bxc := cx + (0.0 if view in ["face", "away"] else (0.5 if back else 2.0))
				_oval(L, bxc, top - 1.0, 2.4, 2.0, c.h)
				_dot(L, roundi(bxc) - 1, top - 2, c["h+"])
				_dot(L, roundi(bxc) + 2, top - 3, c.a)
				_dot(L, roundi(bxc) + 3, top - 4, c.a)
			elif view == "face":   # side locks framing the face both sides
				_r(L, floori(cx - rx), icy - 1, 1, 5, c.h)
				_r(L, ceili(cx + rx) - 1, icy - 1, 1, 5, c.h)
			elif view == "front":   # a side lock framing the face
				_r(L, floori(cx - rx), icy - 1, 1, 5, c.h)
				_dot(L, floori(cx - rx) + 1, icy - 1, c.h)
		"headband", "tenugui":
			var band: Color = c.a
			var rows := 2 if style == "tenugui" else 1
			for x in range(floori(cx - rx), ceili(cx + rx) + 1):
				for i in rows:
					if _inside(x, icy - 3 + i) and L.get_pixel(x, icy - 3 + i).a > 0.0:
						_dot(L, x, icy - 3 + i, band if (style == "headband" or (x + i) % 3 != 0) else c["a+"])
			_dot(L, icx - 1, top - 1, c.h)
			_dot(L, icx + 2, top - 1, c.h)
			if view == "away":   # the knot just right of the middle of the back of the head, the ends hanging off it
				_r(L, icx, icy - 4, 3, 1 + rows, band)
				_r(L, icx + 1, icy - 3 + rows, 1, 2, band)
				_dot(L, icx + 2, icy - 2 + rows, c.A)
			elif view == "face":   # the knot behind the head: only an end showing past it
				_dot(L, ceili(cx + rx), icy - 2 + rows, band)
				_dot(L, ceili(cx + rx), icy - 1 + rows, c.A)
			elif back:   # the knot round at the back right, its ends hanging off the head
				_r(L, icx + 2, icy - 4, 2, 2 + rows, band)
				_r(L, icx + 4, icy - 3 + rows, 1, 3, band)
				_r(L, icx + 5, icy - 2 + rows, 1, 2, c.A)
			else:   # the knot behind the head, the ends flying out
				_r(L, ceili(cx + rx), icy - 3, 2, rows, band)
				_r(L, ceili(cx + rx) + 1, icy - 3 + rows, 1, 2, c.A)
				_dot(L, ceili(cx + rx) + 2, icy - 2 + rows, band)
	_stamp(dst, L)
	if style == "straw_hat":
		_hat(dst, cx, top, c)


## A wide straw hat: a domed crown with a band, a brim wider than the shoulders.
static func _hat(dst: Image, cx: float, top: int, c: Dictionary) -> void:
	var L := _blank()
	var brim := top + 2
	_oval(L, cx, brim - 0.5, 3.6, 3.2, c.a)
	_r(L, 0, brim, W, 4, Color(0, 0, 0, 0))   # only the dome above the brim
	_r(L, roundi(cx) - 7, brim, 14, 2, c.a)
	_r(L, roundi(cx) - 7, brim + 1, 14, 1, c.A)
	_r(L, roundi(cx) - 3, brim - 1, 7, 1, Color("8e2c1c"))   # the band
	for x in range(roundi(cx) - 6, roundi(cx) + 7, 3):   # the weave
		_dot(L, x, brim, c["a+"])
	_dot(L, roundi(cx) - 2, brim - 3, c["a+"])
	_stamp(dst, L)


## Long hair hanging behind the shoulders (seen from the front, on the far side), tied low.
static func _long_hair_behind(dst: Image, r: Dictionary, c: Dictionary) -> void:
	var L := _blank()
	var icx := roundi(r.cx)
	_r(L, icx + 1, roundi(r.cy), 5, r.sh + 6 - roundi(r.cy), c.h)
	_r(L, icx + 4, roundi(r.cy) + 2, 2, r.sh + 4 - roundi(r.cy), c.H)
	_r(L, icx + 2, r.sh + 1, 3, 1, c.a)   # the tie
	_stamp(dst, L)


## Long hair down the back over the clothes, tied at the nape.
static func _long_hair_down_back(dst: Image, r: Dictionary, c: Dictionary) -> void:
	var L := _blank()
	var icx := roundi(r.cx)
	_r(L, icx - 2, roundi(r.cy) + 2, 5, r.sh + 6 - roundi(r.cy) - 2, c.h)
	_r(L, icx + 1, roundi(r.cy) + 2, 2, r.sh + 6 - roundi(r.cy) - 2, c.H)
	_r(L, icx - 1, r.sh + 6, 3, 1, c.h)
	_r(L, icx - 2, r.sh, 5, 1, c.a)   # the tie
	_stamp(dst, L)


## The farmer's straw hip basket (koshi-kago) at the near hip.
static func _basket(dst: Image, r: Dictionary, back: bool) -> void:
	var L := _blank()
	var x: int = r.x0 - 2 if back else r.x1 + 1
	var y: int = r.hip - 3
	# Woven: a lit rim, the weave in a checker of base and shade, a deep cord.
	var tn := tones(BASKET)
	_r(L, x, y, 4, 4, BASKET)
	_r(L, x, y, 4, 1, tn[2])
	for j in range(1, 4):
		for i in 4:
			if (i + j) % 2 == 0:
				_dot(L, x + i, y + j, tn[0])
	_r(L, x + 1, y - 2, 2, 1, tn[3])
	_dot(L, x + (3 if back else 0), y - 1, tn[3])
	_stamp(dst, L)


## A canvas shoulder bag (a mailbag): its strap from the near shoulder down across the body to
## the bag hanging at the far hip, a flap with a buckle. From the back the strap crosses the
## other way and the bag hangs on the screen's right.
static func _bag(dst: Image, r: Dictionary, back: bool, col: Color) -> void:
	var L := _blank()
	var strap := col.darkened(0.35)
	var x: int = r.x1 if back else r.x0 - 4
	var y: int = r.hip - 4
	var top := Vector2i(r.x0 + 1 if back else r.x1 - 1, r.sh)
	var foot := Vector2i(x + 2, y)
	var n := maxi(absi(foot.x - top.x), absi(foot.y - top.y))
	for i in n + 1:
		var p := Vector2(top).lerp(Vector2(foot), float(i) / n)
		_dot(L, roundi(p.x), roundi(p.y), strap)
	_r(L, x, y, 5, 4, col)
	_r(L, x, y + 3, 5, 1, col.darkened(0.2))
	_r(L, x, y, 5, 2, col.lightened(0.15))          # the flap
	_dot(L, x + 2, y + 1, Color("c8a050"))           # its buckle
	_stamp(dst, L)


## The ferry pole's x at row `y`: a straight line leaning from its top over the near shoulder
## in front (screen left) down to the water below the feet.
static func _pole_x(r: Dictionary, y: int) -> int:
	var top := Vector2(r.x0 - 1, 0)
	var foot := Vector2(r.x0 - 6, H - 1)
	return roundi(lerpf(top.x, foot.x, float(y) / float(H - 1)))


## A hand's top-left on the pole at row `y`.
static func _on_pole(r: Dictionary, y: int) -> Vector2i:
	return Vector2i(_pole_x(r, y) - 1, y)


## The ferry pole down the figure's front, from the top edge to the bottom; pushed, its top is
## lower by two pixels (driven into the river bed).
static func _pole(dst: Image, r: Dictionary, pushed: bool) -> void:
	for y in range(2 if pushed else 0, H):
		_dot(dst, _pole_x(r, y), y, POLE if y % 7 != 3 else POLE.darkened(0.3))


## The letter in the post pose, held at `hand` (the hand's top-left): a pale envelope above
## the fingers, or only its end once `slipped` in at the door.
static func _letter(dst: Image, hand: Vector2i, slipped: bool) -> void:
	var w := 2 if slipped else 4
	_r(dst, hand.x - (1 if slipped else 2), hand.y - 2, w, 2, LETTER)
	_r(dst, hand.x - (1 if slipped else 2), hand.y - 1, w, 1, LETTER.darkened(0.15))


## A bamboo rod from the hands (`butt`) up to its tip, a node every few px (the farmer's), or a
## villager's plain darker pole.
static func _rod(dst: Image, butt: Vector2i, tip: Vector2i, farmer: bool) -> void:
	var col := ROD if farmer else VILLAGER_ROD
	var n := maxi(absi(tip.x - butt.x), absi(tip.y - butt.y))
	for i in n + 1:
		var q := Vector2(butt).lerp(Vector2(tip), float(i) / maxi(n, 1)).round()
		_dot(dst, int(q.x), int(q.y), col)
	if farmer:
		for t in [0.3, 0.6]:
			var q := Vector2(butt).lerp(Vector2(tip), t).round()
			_dot(dst, int(q.x), int(q.y), ROD_NODE)


## The scoop pose's colours (data/farmer_art.json `scoop`).
static func _scoop_col(k: String) -> Color:
	return Color(str(art().get("scoop", {}).get(k, "ffffff")))


## The paper scoop (poi) in the near hand at `hand`: a short handle out in front, then the ring
## seen nearly edge-on at a slant with the pale paper in it, held just over the water; `lifted`
## after a dip it is tipped up towards the bowl, a drop falling from it.
static func _poi(dst: Image, hand: Vector2i, lifted: bool) -> void:
	var L := _blank()
	var ring := _scoop_col("ring")
	var paper := _scoop_col("paper")
	if lifted:   # tipped up beside the bowl: the ring stands more upright, above the hand
		_r(L, hand.x - 1, hand.y - 1, 1, 1, ring)
		_r(L, hand.x - 4, hand.y - 5, 4, 1, ring)
		_r(L, hand.x - 4, hand.y - 2, 4, 1, ring)
		_r(L, hand.x - 5, hand.y - 4, 1, 2, ring)
		_r(L, hand.x, hand.y - 4, 1, 2, ring)
		_r(L, hand.x - 4, hand.y - 4, 4, 2, paper)
		_dot(L, hand.x - 3, hand.y - 4, _scoop_col("fish"))
	else:   # out flat over the water: handle, then a wide flat ring
		_r(L, hand.x - 2, hand.y + 1, 2, 1, ring)
		_r(L, hand.x - 7, hand.y + 1, 5, 1, ring)
		_r(L, hand.x - 8, hand.y + 2, 1, 1, ring)
		_r(L, hand.x - 7, hand.y + 3, 5, 1, ring)
		_r(L, hand.x - 3, hand.y + 2, 1, 1, ring)
		_r(L, hand.x - 7, hand.y + 2, 4, 1, paper)
	_stamp(dst, L)
	if lifted:   # a drop of water falling from the paper
		_dot(dst, hand.x - 3, hand.y, _scoop_col("water"))


## The small bowl of fish scooped, held at `hand` (the far hand's top-left): a white bowl with a
## coloured band, the water and a goldfish in it, the fingers under it.
static func _bowl(dst: Image, hand: Vector2i) -> void:
	var L := _blank()
	var bowl := _scoop_col("bowl")
	_r(L, hand.x - 2, hand.y - 3, 7, 1, _scoop_col("water"))
	_r(L, hand.x, hand.y - 3, 2, 1, _scoop_col("fish"))
	_r(L, hand.x - 2, hand.y - 2, 7, 1, bowl)
	_r(L, hand.x - 2, hand.y - 1, 7, 1, _scoop_col("band"))
	_r(L, hand.x - 1, hand.y, 5, 1, bowl)
	_dot(L, hand.x + 3, hand.y, bowl.darkened(0.2))
	_stamp(dst, L)


## A carpenter's hammer in the near hand: raised up past the head, or brought down in front.
static func _hammer(dst: Image, hand: Vector2i, raised: bool, back: bool) -> void:
	var L := _blank()
	if raised:   # the handle up from the fist, the iron head across its top
		var x := hand.x + (0 if back else 1)
		_r(L, x, hand.y - 6, 1, 6, HAMMER_WOOD)
		_r(L, x - 2, hand.y - 8, 5, 2, HAMMER_IRON)
		_dot(L, x - 2, hand.y - 8, HAMMER_IRON.lightened(0.25))
	else:   # the blow: the handle out in front, the head turned down on the work
		_r(L, hand.x - 3, hand.y + 1, 3, 1, HAMMER_WOOD)
		_r(L, hand.x - 5, hand.y - 1, 2, 4, HAMMER_IRON)
		_dot(L, hand.x - 5, hand.y - 1, HAMMER_IRON.lightened(0.25))
	_stamp(dst, L)


## One of the farmer's tools in the near hand on a swing frame: raised (the wind-up) or brought
## down on the cell in front (the blow). The hammer is the carpenter's; the can tips instead.
static func _tool(dst: Image, tool: String, hand: Vector2i, raised: bool, back: bool) -> void:
	_in_tool = true
	_tool_art(dst, tool, hand, raised, back)
	_in_tool = false


## How many of the tool's pixels fall off the 24 x 32 picture on that swing frame (none should).
static func tool_clipped(tool: String, back: bool, frame: int, look: Dictionary = FARMER_LOOK) -> int:
	_tool_out = 0
	draw(look, back, "swing_" + tool, frame, true)
	return _tool_out


static func _tool_art(dst: Image, tool: String, hand: Vector2i, raised: bool, back: bool) -> void:
	if tool == "hammer":
		_hammer(dst, hand, raised, back)
		return
	var L := _blank()
	var x := hand.x + (0 if back else 1)
	match tool:
		"hoe":
			if raised:   # a long handle up from the fist, the blade bent forward at its top
				_r(L, x, hand.y - 8, 1, 9, HAMMER_WOOD)
				_r(L, x - 3, hand.y - 9, 4, 1, HAMMER_IRON)
				_r(L, x - 3, hand.y - 8, 1, 2, BLADE)
			else:   # the handle down and out in front, the blade bitten into the ground (inside the picture's edge)
				for i in 4:
					_dot(L, hand.x - i, hand.y + 1 + i / 2, HAMMER_WOOD)
				_r(L, hand.x - 5, hand.y + 2, 2, 3, HAMMER_IRON)
				_r(L, hand.x - 5, hand.y + 5, 2, 1, BLADE)
		"axe":
			if raised:   # the haft up, the wedge head at its top, the edge forward
				_r(L, x, hand.y - 7, 1, 7, HAMMER_WOOD)
				_r(L, x - 2, hand.y - 8, 4, 3, HAMMER_IRON)
				_r(L, x - 3, hand.y - 8, 1, 3, BLADE)
			else:   # the haft out in front, the head turned down, its edge at the bottom
				_r(L, hand.x - 2, hand.y + 1, 2, 1, HAMMER_WOOD)
				_r(L, hand.x - 5, hand.y - 1, 3, 3, HAMMER_IRON)
				_r(L, hand.x - 5, hand.y + 2, 3, 1, BLADE)
		"sickle":
			if raised:   # a short grip, the curved blade over it
				_r(L, x, hand.y - 3, 1, 3, HAMMER_WOOD)
				for d in [Vector2i(0, -4), Vector2i(-1, -5), Vector2i(-2, -5), Vector2i(-3, -4), Vector2i(-3, -3)]:
					_dot(L, x + d.x, hand.y + d.y, BLADE)
			else:   # swept low in front, the hook of the blade at the grass
				_r(L, hand.x - 2, hand.y + 1, 2, 1, HAMMER_WOOD)
				for d in [Vector2i(-3, 1), Vector2i(-3, 0), Vector2i(-4, -1), Vector2i(-5, 0), Vector2i(-5, 1)]:
					_dot(L, hand.x + d.x, hand.y + d.y, BLADE)
		"seeds":   # loose single pixels straight on the figure: a part's outline would make them a chain
			if raised:   # a pinch of seed showing over the fist
				_seed_bit(dst, hand.x, hand.y - 2)
			else:   # let go: a few seeds falling under the open hand, spreading as they fall
				for d in [Vector2i(0, 3), Vector2i(-2, 6), Vector2i(1, 7), Vector2i(-1, 10)]:
					_seed_bit(dst, hand.x + d.x, hand.y + d.y)
		"can":
			_r(L, hand.x - 4, hand.y - 1, 4, 3, CAN)
			_r(L, hand.x - 4, hand.y + 1, 4, 1, CAN_DARK)
			_dot(L, hand.x - 2, hand.y - 2, CAN_DARK)   # the handle's top
			if raised:   # the spout up and forward
				_dot(L, hand.x - 5, hand.y - 1, CAN_DARK)
				_dot(L, hand.x - 6, hand.y - 2, CAN_DARK)
			else:   # tipped: the spout down at the picture's edge, the water running
				_dot(L, hand.x - 5, hand.y + 1, CAN_DARK)
				_dot(L, hand.x - 5, hand.y + 2, CAN_DARK)
				_dot(L, hand.x - 5, hand.y + 4, CAN_WATER)
				_dot(L, hand.x - 5, hand.y + 6, CAN_WATER)
	_stamp(dst, L)


# --- painting helpers -----------------------------------------------------------------------

## One seed of the sowing as a 2 x 2 bit: pale on its top row, a shade darker along the bottom edge.
static func _seed_bit(dst: Image, x: int, y: int) -> void:
	_dot(dst, x, y, SEED)
	_dot(dst, x + 1, y, SEED)
	_dot(dst, x, y + 1, SEED_DARK)
	_dot(dst, x + 1, y + 1, SEED_DARK)


static func _blank() -> Image:
	var img := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img


static func _inside(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < W and y < H


static func _r(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	var rect := Rect2i(x, y, w, h).intersection(Rect2i(0, 0, W, H))
	if _in_tool:
		_tool_out += w * h - rect.get_area()
	if rect.has_area():
		img.fill_rect(rect, c)


static func _dot(img: Image, x: int, y: int, c: Color) -> void:
	if _inside(x, y):
		img.set_pixel(x, y, c)
	elif _in_tool:
		_tool_out += 1


## Filled ellipse, tested at pixel centres.
static func _oval(img: Image, cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for y in range(floori(cy - ry), ceili(cy + ry) + 1):
		for x in range(floori(cx - rx), ceili(cx + rx) + 1):
			var dx := (x + 0.5 - cx) / rx
			var dy := (y + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				_dot(img, x, y, c)


# --- the refined pass ------------------------------------------------------------------------

## The farmer's numbers (data/farmer_art.json).
static func art() -> Dictionary:
	if _art.is_empty():
		_art = JSON.parse_string(FileAccess.get_file_as_string(ART_PATH))
	return _art


## The villagers' and the child's numbers (data/villager_art.json).
static func villager_art() -> Dictionary:
	if _villager_art.is_empty():
		_villager_art = JSON.parse_string(FileAccess.get_file_as_string(VILLAGER_ART_PATH))
	return _villager_art


## The shade, base, lit and deep tones of a material colour (`skin`: a warmer shade) by the
## numbers `a` (default: the figure being drawn, else the farmer's).
static func tones(col: Color, skin := false, a: Dictionary = {}) -> Array:
	if a.is_empty():
		a = _cur if not _cur.is_empty() else art()
	var t: Dictionary = a.tone
	var mix: float = t.tint_mix
	var tint := Color(str(a.skin_shade_tint if skin else t.shade_tint))
	return [col.darkened(t.shade).lerp(tint, mix), col, col.lightened(t.lit).lerp(Color(t.lit_tint), mix),
		col.darkened(a.deep).lerp(tint, mix)]


## The colour as an RGBA8 picture stores it, as a key.
static func _key(col: Color) -> String:
	if _q == null:
		_q = Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	_q.set_pixel(0, 0, col)
	return _q.get_pixel(0, 0).to_html()


## The look's materials for the refined pass: each base colour, its plain darker and lighter
## shades (colors(): `K`, `k+`) and its own tones, all pointing at the material's tones. The
## farmer adds the straw of the belt and basket; a villager the pieces in villager_art.json's
## `materials` and the look's shoulder bag, each with the plain shades it is drawn in.
static func _materials(c: Dictionary, look: Dictionary, farmer: bool) -> void:
	_mat.clear()
	var add := func(base: Color, tn: Array, extra: Array, skin := false) -> void:
		for role in 4:
			_mat[_key(tn[role])] = [tn, role, skin]
		for e in extra:   # [colour, role]
			if not _mat.has(_key(e[0])):
				_mat[_key(e[0])] = [tn, e[1], skin]
		_mat[_key(base)] = [tn, 1, skin]
	for k in ["h", "s", "a", "t", "w", "l", "k"]:
		add.call(c[k], tones(c[k], k == "s"), [[c[k.to_upper()], 0], [c[k + "+"], 2]], k == "s")
	if farmer:
		add.call(BASKET, tones(BASKET), [[BASKET.darkened(0.3), 0], [BASKET.lightened(0.2), 2], [BASKET.darkened(0.4), 3]])
	else:
		var own: Array = _cur.get("materials", []).map(func(h): return Color(str(h)))
		if look.has("bag"):
			own.append(Color(str(look.bag)))
		for col: Color in own:
			add.call(col, tones(col), [[col.darkened(0.2), 0], [col.darkened(0.25), 0], [col.darkened(0.15), 0],
				[col.lightened(0.15), 2], [col.lightened(0.25), 2], [col.darkened(0.35), 3]])
	var collar := Color(str(_cur.collar))
	add.call(collar, tones(collar), [])


## A part laid the refined way: its material pixels toned by the side they are open to (the
## upper left lit, the lower right shade, both or neither the base), its plain shades put on the
## material's own tones; then a line round it in the deep tone of the pixel it borders.
## Lays part `layer` over `dst` this way (every part of every figure goes through here).
static func _stamp(dst: Image, layer: Image) -> void:
	var used := layer.get_used_rect()
	if not used.has_area():
		return
	var toned := layer.duplicate() as Image
	for y in range(used.position.y, used.end.y):
		for x in range(used.position.x, used.end.x):
			var col := layer.get_pixel(x, y)
			if col.a == 0.0:
				continue
			var m: Variant = _mat.get(_key(col))
			if m == null:
				continue
			var tn: Array = m[0]
			var role: int = m[1]
			if role == 1:
				var lit := not _solid(layer, x - 1, y) or not _solid(layer, x, y - 1)
				# Skin is shaded by its side only: a shade along the chin read as a beard.
				var shade := not _solid(layer, x + 1, y) or (not _solid(layer, x, y + 1) and not bool(m[2]))
				role = 2 if lit and not shade else (0 if shade and not lit else 1)
			toned.set_pixel(x, y, tn[role])
	var g := used.grow(1).intersection(Rect2i(0, 0, W, H))
	for y in range(g.position.y, g.end.y):
		for x in range(g.position.x, g.end.x):
			if _solid(toned, x, y):
				continue
			var next := Color(0, 0, 0, 0)
			for d in [Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 1)]:
				if _solid(toned, x + d.x, y + d.y):
					next = toned.get_pixel(x + d.x, y + d.y)
					break
			if next.a == 0.0:
				continue
			var m: Variant = _mat.get(_key(next))
			var line: Color = (m[0] as Array)[3] if m != null else next.darkened(0.6)
			line.a = 1.0
			dst.set_pixel(x, y, line)
			_lines[Vector2i(x, y)] = dst.get_pixel(x, y)
	dst.blend_rect(toned, used, used.position)


## The rim: every part line still showing on the figure's outer edge is pulled darker, so the
## silhouette reads against any ground; lines between parts keep their material's deep tone.
static func _silhouette(img: Image) -> void:
	var rim := Color(str(_cur.rim))
	var mix: float = _cur.rim_mix
	for p: Vector2i in _lines:
		var col := img.get_pixelv(p)
		if not _same(col, _lines[p]) or col.a < 1.0:
			continue
		var open := false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			open = open or not _solid(img, p.x + d.x, p.y + d.y)
		if open:
			img.set_pixelv(p, col.lerp(rim, mix))


static func _same(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.01


static func _solid(img: Image, x: int, y: int) -> bool:
	return _inside(x, y) and img.get_pixel(x, y).a > 0.0
