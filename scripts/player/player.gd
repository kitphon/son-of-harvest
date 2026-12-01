class_name Player
extends Node2D
## The farmer: walks (8 ways, faces 4), runs with Shift, uses the tool / interacts
## with the cell in front. Holding the use button charges a charging tool (standing still);
## letting go swings it. Drawn with the same FigureArt pictures as the 3D view (24 x 32, feet 2 px
## below the spot like the villagers' in VillagerView), picked by FarmerAnim.

## kind = "tool" or "interact"; from the farmer's cell towards `facing`, `charge` steps.
signal action(kind: String, origin: Vector2i, facing: Vector2i, charge: int)

const T := 16
const WALK_SPEED := 60.0
const RUN_SPEED := 100.0
const FEET := Vector2(5, 3)    # half size of the box that collides

var farm: FarmGrid
var facing := Vector2i.DOWN
## The way walked, eight ways (FarmerAnim.view_of): a grid diagonal while both move keys are held
## (or the stick within 22.5 degrees of one), else `facing`. Only the picture follows it; tools
## and E act on `facing`'s cell. Back to `facing` once a pose that has no turned picture plays.
var heading := Vector2i.DOWN
const DIAGONAL := 0.414   # tan 22.5 degrees: the smaller axis over the larger for a diagonal
var moving := false     # a direction is held (also when walking into a wall)
var running := false
var charging := false   # the use button is held with a charging tool
var charge := 0         # charge steps reached so far
var _charge_time := 0.0
var _charge_tool := ""
var _after_menu := false   # keys held from a menu do nothing until let go
## Pushing into a villager who will not give way (a dead end, a narrow lane: playtest 2026-11-13):
## after PASS_AFTER seconds of it the farmer slips past villagers until clear of them all.
const PASS_AFTER := 0.35
var _pushed_for := 0.0
var passing := false
var anim := FarmerAnim.new()   # which picture: pose and frame by what the farmer does
var figure: Sprite2D           # the farmer's picture (FigureArt via PlaceholderArt)
var held_behind: Sprite2D      # a little one in the arms seen from the back: behind the figure
## The world's light on the farmer (FlatLight; main_2d sets it with the figure's self_modulate):
## what the farmer carries takes it too, the marks over the head do not.
var light := Color.WHITE
const FIGURE_TOP := 2 - PlaceholderArt.FIGURE_SIZE.y   # the picture's top row, from the spot (feet 2 px below)
const FIGURE_OFFSET := Vector2(-PlaceholderArt.FIGURE_SIZE.x / 2, FIGURE_TOP)   # the picture's top left, from the spot


func _exit_tree() -> void:
	if charging:
		Game.charge_tool = ""


func _ready() -> void:
	Game.changed.connect(queue_redraw)   # picking up / putting down while standing still
	# The contact shadow under the feet is drawn by the map view's FigureLayer (its Shadows), on the
	# ground under every figure; the farmer sorts with the other figures by the spot (the feet 2 px below).
	held_behind = Sprite2D.new()
	held_behind.show_behind_parent = true   # before the figure: under it
	held_behind.name = "HeldBehind"
	held_behind.centered = false
	held_behind.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	held_behind.visible = false
	add_child(held_behind)
	figure = Sprite2D.new()
	figure.show_behind_parent = true   # the target box, lantern, carried item and fishing marks draw over it
	figure.name = "Figure"
	figure.centered = false
	figure.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	FlatLight.set_figure(figure, PlaceholderArt.tex(anim.key(facing)), FIGURE_OFFSET)
	add_child(figure)


## The picture follows what the farmer does (walking, running, tired, eating, fishing, carrying,
## scooping goldfish);
## redrawn each frame as the pose steps.
func _process(delta: float) -> void:
	anim.still = Game.soaking() and bool(Game.soak_cfg.get("still", false))
	anim.step(delta, moving, running, Game.body_state() != "fine", Game.holding(), Game.fishing.state, Game.still_pose(), Game.scoop_pose(), Game.swing_pose(), Game.swing_frame(), Game.cradling())
	if not anim.pose in FarmerAnim.TURNED_POSES or (FarmerAnim.diagonal(heading) and not (facing.x != 0 and facing.x == heading.x or facing.y != 0 and facing.y == heading.y)):
		heading = facing   # a tool, a meal, a seat...: the four-way picture again; or turned some other way meanwhile
	FlatLight.set_figure(figure, PlaceholderArt.tex(anim.key(facing, heading)), FIGURE_OFFSET)
	figure.flip_h = FarmerAnim.flips(facing, heading, anim.pose)
	figure.position = soak_offset()
	var view := FarmerAnim.view_of(facing, heading, anim.pose)
	var back := FarmerAnim.view_back(view)
	held_behind.visible = Game.cradling() and back
	if held_behind.visible:
		var pic := PlaceholderArt.tex(Game.held_key())
		var at := PlaceholderArt.cradle_at(anim.pose, anim.frame(), true, view)
		var k := Game.held_density()   # the dog's picture at its own density
		held_behind.texture = pic
		held_behind.scale = Vector2.ONE / k
		held_behind.position = Vector2(_px(at.x) - pic.get_width() / 2.0 / k, FIGURE_TOP + at.y - pic.get_height() / k)
		held_behind.self_modulate = light
	queue_redraw()


## Screen x offset of a picture pixel column `x` (its left edge) from the spot, mirrored with the figure.
func _px(x: float) -> float:
	return (x - PlaceholderArt.FIGURE_SIZE.x / 2.0) * (-1.0 if figure.flip_h else 1.0)


func _physics_process(delta: float) -> void:
	# A menu is open: stand still, and opening it drops a charge (as walking away would).
	if Game.paused():
		if charging:
			cancel_charge()
		moving = false
		running = false
		_after_menu = true
		return
	if _after_menu:
		# The Enter / Space that closed the menu must not swing the tool too.
		if Input.is_action_pressed("use_tool") or Input.is_action_pressed("interact"):
			return
		_after_menu = false
		# Pressed and let go between two ticks, it still reads just pressed here: it is the press
		# that closed the box, so it must not talk again (the text box opened right back up).
		if Input.is_action_just_pressed("use_tool") or Input.is_action_just_pressed("interact"):
			return
	if Game.demo_charge != "" and not charging and not Game.swinging():
		FarmActions.demo_charge(self)   # `--charge=<tool>`: held down from the start
	if charging:
		_charge_step(delta)
		return
	FarmActions.demo_tick(self, delta)   # `--swing=<tool>`: the next swing in place
	if Game.swinging():
		# A tool swing plays (Game.swing_pose): stand still until the blow is done.
		moving = false
		running = false
		queue_redraw()
		return
	if Game.eating() or Game.soaking():
		# Eating or drinking (Game.eat_pose), or soaking at the footbath: stay still, no tool; at the
		# footbath E stands up again (Game.stop_soak).
		moving = false
		running = false
		queue_redraw()
		if Game.soaking():
			if Game.soak_at != Vector2i(-1, -1):   # onto the seat, facing the tub: a step over in the first half of sitting down
				var seat := (Vector2(Game.soak_at) + Vector2(0.5, 0.5)) * T
				var step := clampf(Game.soak_t / maxf(float(Game.soak_cfg.get("step_until", 0.3)), 0.01), 0.0, 1.0) if Game.soak_phase == "down" else 1.0
				position = Game.soak_from.lerp(seat, smoothstep(0.0, 1.0, step)) if Game.soak_from != Vector2.ZERO else seat
				facing = Game.soak_look()   # in a bath they turn to face the room once in the water
			if Game.can_wade():   # in a pool to move about in (Kajika-yu): the move keys, slower than walking (data/baths.json `wade`)
				var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
				if Game.demo_walk_left > 0.0:   # `--walk=<dir>` while sat in the pool: wading that way
					Game.demo_walk_left -= delta
					dir = Game.demo_walk
				if dir != Vector2.ZERO:
					Game.wade_by(dir * WALK_SPEED * float(Game.soak_cfg.get("wade", 0.5)) * delta / T)
					facing = Game.soak_look()
			if Input.is_action_just_pressed("interact") and Game.soak_phase != "up":
				Game.stop_soak()
				if Game.soak_phase == "up" and bool(Game.soak_cfg.get("splash", true)):
					Sfx.play("soak_out")
		return
	if Game.fishing.active():
		# The line is out: stand still; either button reels in.
		moving = false
		running = false
		queue_redraw()
		if Input.is_action_just_pressed("use_tool") or Input.is_action_just_pressed("interact"):
			action.emit("tool", cell_of(position), facing, 0)
		return
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if Game.demo_walk_left > 0.0:   # `--walk=<dir>`: that key held
		Game.demo_walk_left -= delta
		dir = Game.demo_walk
	moving = dir != Vector2.ZERO
	running = moving and Input.is_action_pressed("run") != Game.always_run and Game.can_run()
	if moving:
		if absf(dir.x) > absf(dir.y):
			facing = Vector2i(int(signf(dir.x)), 0)
		else:
			facing = Vector2i(0, int(signf(dir.y)))
		var small := minf(absf(dir.x), absf(dir.y))
		heading = Vector2i(int(signf(dir.x)), int(signf(dir.y))) if small > DIAGONAL * maxf(absf(dir.x), absf(dir.y)) else facing
		var speed := (RUN_SPEED if running else WALK_SPEED) * Game.speed_factor()
		var step := dir * speed * delta
		var moved_x := _try_move(Vector2(step.x, 0))   # one axis at a time, so walls slide
		var moved_y := _try_move(Vector2(0, step.y))
		_push_villager(dir, step, delta)
		if passing:
			_step_aside(dir, delta)
		Game.maps.pos = position
		Game.maps.facing = facing
		var cell := cell_of(position)
		Sfx.walk(step.length(), farm if Game.maps.on_farm() else null, cell, Game.maps.step_at(cell))
		queue_redraw()
		# Walking into a door (or off the map at an exit) goes through it.
		var pushed := not moved_x if facing.x != 0 else not moved_y
		# Blocked feet stop up to one step short of the edge (running: 1.7 px), so look a step ahead.
		var ahead := cell_of(position + Vector2(facing) * (FEET + Vector2.ONE * (1.0 + step.length())))
		if pushed and not Game.maps.door_at(ahead).is_empty():
			action.emit("enter", ahead - facing, facing, 0)
			return
		# Straight into a corner or a villager: slide round it when the way is clear a little to the side.
		if pushed and not passing and minf(absf(dir.x), absf(dir.y)) < 0.25 * maxf(absf(dir.x), absf(dir.y)):
			_slide(Vector2(facing) * speed * delta)
	else:
		_pushed_for = 0.0
	_end_pass()
	if Input.is_action_just_pressed("use_tool"):
		# Hands full (an item overhead): the button sets it down, nothing charges.
		if not begin_charge():
			action.emit("tool", cell_of(position), facing, 0)
	if Input.is_action_just_pressed("interact"):
		action.emit("interact", cell_of(position), facing, 0)


## Starts a charge with the tool in hand (the button went down); false when it charges nothing
## (a tool without charge steps, or hands full: then the button sets the item down).
func begin_charge() -> bool:
	if Game.max_charge(Game.current_tool()) <= 0 or Game.holding():
		return false
	charging = true
	charge = 0
	_charge_time = 0.0
	_charge_tool = Game.current_tool()
	Game.charge_tool = _charge_tool   # the wind-up pose while the button is held (Game.swing_pose)
	moving = false
	running = false
	queue_redraw()
	return true


## Held: the charge goes up every charge step. Let go: the swing. Switching tools drops it.
## `--charge=<tool>` (Game.demo_charge) counts as held for good.
func _charge_step(delta: float) -> void:
	if Game.current_tool() != _charge_tool:
		cancel_charge()
	elif Input.is_action_pressed("use_tool") or Game.demo_charge != "":
		_charge_time += delta
		var c := Game.charge_after(_charge_tool, _charge_time)
		if c != charge:
			charge = c
			queue_redraw()
	else:
		var c := charge
		cancel_charge()
		action.emit("tool", cell_of(position), facing, c)


func cancel_charge() -> void:
	charging = false
	Game.charge_tool = ""
	charge = 0
	_charge_time = 0.0
	queue_redraw()


## The cells the tool in hand would work on now (the charge's area while charging).
func area_preview() -> Array[Vector2i]:
	var tool := Game.current_tool()
	if Game.max_charge(tool) == 0:
		return [target_cell()]
	var rows: Array = Game.charge_rule(tool, charge).area
	if Game.maps.mine_floor != null:
		return Game.maps.mine_floor.area_cells(cell_of(position), facing, rows)
	if Game.in_greenhouse():   # the beds: their own grid, at the map's plots corner
		var corner := Game.maps.current().plots.position
		var out: Array[Vector2i] = []
		for c in Game.greenhouse.area_cells(cell_of(position) - corner, facing, rows):
			out.append(c + corner)
		return out
	return farm.area_cells(cell_of(position), facing, rows)


static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / T), floori(p.y / T))


func target_cell() -> Vector2i:
	return cell_of(position) + facing


## Moves by `d` unless a corner of the feet would end on a solid cell or the step goes into
## a villager; false when blocked. A solid cell the feet already stand on does not block (a
## crate set down or a villager's spot that came over the feet must never trap the farmer).
func _try_move(d: Vector2) -> bool:
	var np := position + d
	if not _free(position, np):
		return false
	position = np
	return true


const CORNERS: Array[Vector2] = [Vector2(-FEET.x, -FEET.y), Vector2(FEET.x, -FEET.y),
		Vector2(-FEET.x, FEET.y), Vector2(FEET.x, FEET.y)]
## How far to the side (pixels) the farmer slides round what blocks a straight walk: a wall's
## corner (half a cell), a villager (past block_reach, 0.7 cells).
const SLIDE_WALL := 8
const SLIDE_VILLAGER := 12


## Held towards a villager in the way (`dir` the stick, `step` this frame's move): counts the time
## pushed; past PASS_AFTER the farmer is `passing`. Walking freely or away resets it.
func _push_villager(dir: Vector2, step: Vector2, delta: float) -> void:
	var to := position + dir.normalized() * maxf(step.length(), 1.0)
	if not passing and Game.villager_in_way(position, to):
		_pushed_for += delta
		if _pushed_for >= PASS_AFTER:
			passing = true
	else:
		_pushed_for = 0.0


## Clear of every villager and not still headed into one (a pass begins a little short of block_reach,
## where the push stopped the feet): they stop the feet again. Game hears it (the give-way step).
func _end_pass() -> void:
	if passing and not Game.villager_near(position) and not Game.villager_in_way(position, position + Vector2(facing) * float(T) * 0.5):
		passing = false
	Game.farmer_passing = passing


## Slipping past a villager (`dir` the stick): the farmer steps across the way, away from the
## villager (who steps the other way: Villagers.give_way), until their feet are `apart` cells
## across it, walls allowing, so the two figures pass side by side, not through each other.
func _step_aside(dir: Vector2, delta: float) -> void:
	var v := Game.villager_nearest(position)
	var r := Villagers.give_rules()
	var me := position / float(T)
	if v == Vector2.INF or me.distance_to(v) > r.reach:
		return
	var perp := Vector2(-dir.y, dir.x).normalized()
	var lat := (me - v).dot(perp)
	if absf(lat) >= r.apart:
		return
	var away := signf(lat) if absf(lat) > 0.01 else -1.0
	_try_move(perp * away * minf(r.farmer_speed * delta, r.apart - absf(lat)) * T)


## May the feet go from `from` to `to`? Villagers do not stop them while `passing`.
func _free(from: Vector2, to: Vector2) -> bool:
	if not passing and Game.villager_in_way(from, to):
		return false
	var under := {}
	for corner in CORNERS:
		under[cell_of(from + corner)] = true
	for corner in CORNERS:
		var c := cell_of(to + corner)
		if not under.has(c) and Game.maps.is_solid(c, farm):
			return false
	# A bridge's railing (MapData.rails): the feet box may not cross one it is not already over.
	var box := Rect2(-FEET, FEET * 2.0)
	if Game.maps.rail_blocks(Rect2((from + box.position) / T, box.size / T), Rect2((to + box.position) / T, box.size / T)):
		return false
	return true


## Blocked walking straight by `d`: when the way is clear up to a few pixels to one side, step
## that way (at most as far as `d`), so a gap a little off the feet or a villager in the path is
## walked round instead of stuck on. The nearer side wins. True when the farmer moved.
func _slide(d: Vector2) -> bool:
	var side := Vector2(absf(signf(d.y)), absf(signf(d.x)))   # across the walk
	var reach := SLIDE_VILLAGER if Game.villager_in_way(position, position + d) else SLIDE_WALL
	for k in range(1, reach + 1):
		for sgn in [1.0, -1.0]:
			var at: Vector2 = position + side * sgn * k
			if _free(position, at) and _free(at, at + d):
				return _try_move(side * sgn * minf(d.length(), k))
	return false


## Where the figure is drawn from the farmer's spot (pixels): on the footbath's bench toward the tub
## he went to (Game.soak_facing, Game.soak_seat), in a bath out in its water, else at the spot.
func soak_offset() -> Vector2:
	if not Game.soaking():
		return Vector2.ZERO
	return ((Vector2(Game.soak_facing) * Game.soak_seat(FarmerAnim.is_back(Game.soak_facing)) + Game.wade) * T).round()   # moved about in the water too


## The water over the sitting farmer's feet at the footbath (flat view): a band of the spring's
## water across the bottom of the figure, with a lighter ripple line on top.
const SOAK_WATER := Color("8cc4bc")
const SOAK_RIPPLE := Color("b4ddd6")
const SOAK_DEPTH := 3   # pixels of the legs under the water: the feet and the shins


func _draw() -> void:
	if Game.feet_in() and not FarmerAnim.is_back(facing):   # the feet in the water (from behind they are in front of him, out of sight)
		var at := soak_offset() + Vector2(-6, 2 - SOAK_DEPTH)
		draw_rect(Rect2(at, Vector2(12, SOAK_DEPTH)), SOAK_WATER)
		draw_rect(Rect2(at, Vector2(12, 1)), SOAK_RIPPLE)
	# Target cell outline (on the farm, down the mine); while charging, every cell of the charge's area and the pips.
	for tc in (area_preview() if charging else [target_cell()]) if Game.maps.on_farm() or Game.maps.mine_floor != null or Game.in_greenhouse() else []:
		draw_rect(Rect2(Vector2(tc * T) - position, Vector2(T, T)), Color(1, 1, 1, 0.6), false, 1.0)
	if charging:
		var pips := PlaceholderArt.tex(PlaceholderArt.charge_key(charge, Game.max_charge(_charge_tool)))
		draw_texture(pips, Vector2(-pips.get_width() / 2.0, FIGURE_TOP + FigureArt.head_top(FigureArt.FARMER_LOOK) - 2 - pips.get_height()))
	if Game.maps.mine_floor != null:   # the lantern in hand down the mine, on the side away from the facing
		var lamp := PlaceholderArt.tex("mine:lantern")
		var at := PlaceholderArt.lantern_at(anim.pose, anim.frame(), FarmerAnim.is_back(facing), FarmerAnim.view_of(facing, heading, anim.pose))
		var lx := _px(at.x + 3.5)   # the loop's column
		draw_texture(lamp, Vector2(lx - 3.5, FIGURE_TOP + at.y))
	if Game.fishing.active():   # rod, line and bobber; a "!" over the head on a bite
		var bob := Vector2(Game.fishing.spot * T) + Vector2(8, 8) - position
		var bite := Game.fishing.state == "bite"
		var rt := PlaceholderArt.rod_tip(anim.pose, anim.frame())
		var tip := Vector2(_px(rt.x + 0.5), FIGURE_TOP + rt.y + 0.5)   # the rod itself is in the picture
		draw_line(tip, bob, Color(1, 1, 1, 0.7), 1.0)
		draw_circle(bob + Vector2(0, 1.5 if bite else sin(Game.fishing.time * 3.0)), 2.0, Color("d8402a"))
		if bite:
			var mark := PlaceholderArt.tex("fish_fx:alert")
			draw_texture(mark, Vector2(-mark.get_width() / 2.0, FIGURE_TOP + FigureArt.head_top(FigureArt.FARMER_LOOK) - 2 - mark.get_height()))
	var view := FarmerAnim.view_of(facing, heading, anim.pose)
	if Game.cradling() and not FarmerAnim.view_back(view):   # the little one against the chest, over the hands
		var pic := PlaceholderArt.tex(Game.held_key())
		var at := PlaceholderArt.cradle_at(anim.pose, anim.frame(), false, view)
		var size := pic.get_size() / Game.held_density()   # the dog's picture at its own density
		draw_texture_rect(pic, Rect2(Vector2(_px(at.x) - size.x / 2.0, FIGURE_TOP + at.y - size.y), size), false, light)
	elif Game.holding() and not Game.cradling():   # carried overhead, resting on the raised hands of the picture
		var item := PlaceholderArt.tex(Game.held_key())
		var row := PlaceholderArt.hold_row(anim.pose, anim.frame())
		draw_texture(item, Vector2(-item.get_width() / 2.0, FIGURE_TOP + row - item.get_height()), light)
