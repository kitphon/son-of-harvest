class_name MapData
extends RefCounted
## One map from data/maps/<id>.json: its size, ground, solid cells, props (furniture,
## buildings), doors and spawn spots. Pure data and rules, no drawing (MapView / MapWorld
## draw it). The farm's file only adds doors and spawns: its ground and buildings are the
## FarmGrid's (`farm` is true).
##
## A door is a list of cells (solid ones, or cells just off the map edge for a walk-off exit).
## Walking into one, or using it, goes to `to` at `spawn` facing `facing`; a door without `to`
## only shows its `message` (a locked house). A door with `shop` (data/shops.json) is shut
## outside that shop's hours; one with `hours` ["H:MM", "H:MM"] (a villager's home) is open
## from the first time until the second and shows its `closed` message otherwise. One with
## `needs` (a story flag) stays shut until that flag is set and shows its `locked` message (the
## way up the gorge to Kajika-yu before the pool is built); Game.door_unlocked tells.

const FACINGS := {"up": Vector2i.UP, "down": Vector2i.DOWN, "left": Vector2i.LEFT, "right": Vector2i.RIGHT}

var id := ""
var name := ""
var w := 0
var h := 0
var farm := false          # ground, solids and objects come from FarmGrid
var indoor := false        # the clock stands still in here (DESIGN: time stops in buildings)
var clock := false         # indoors, yet the clock runs (the sento's maps: the bathers come and go in their time)
var towel := ""            # the bathing towel here (Game.in_towel): "always" (the sento's bath), "allowed" (its changing room), "" not
var sheltered := false     # under a roof of rock (the mine): no weather, but the clock runs
var cliff := ""            # "gorge": the rock_wall cells stand as one natural cliff in 3D (GorgeCliff), not a block a cell
## Under a wood's canopy (Kajika-yu): `sun` the sun's share of its light (0..1), `tint` the colour the
## whole picture is multiplied by (Game.shade_tint), `dapple` / `dapple_color` the leaf shadows
## (DappleRules). {} for open sky.
var shade: Dictionary = {}
var ambient := "outdoor"   # which ambient rules apply (data/sfx.json "places")
var light = null           # a fixed Color for the room, or null for the day / night light
var background := Color("8fc6e8")
var walls := "plaster"     # an indoor map's wall infill: "plaster", "board" or "glass" (RoomWalls)
## The part of the map that is a field of its own (the greenhouse's beds: Game.greenhouse, a
## FarmGrid of this size; its cell 0, 0 is the map cell `plots.position`). Empty on other maps.
var plots := Rect2i()
var tiles: Array[String] = []          # w * h ground kinds, row by row
var steps: Array[String] = []          # w * h footstep kinds ("" = by the ground)
var looks: Array[String] = []          # w * h a tile's own look ("" = the plain one; "jade": the temple pond's green water)
var _solid: Array[bool] = []
var props: Array[Dictionary] = []      # {kind, cell, size, use, ...the rest from the file}
var doors: Array[Dictionary] = []      # {cells: Array[Vector2i], to, spawn, facing, message, gate, shop, needs, locked, hours?, closed?}
var spawns: Dictionary = {}            # name -> [cell, facing]
var zones: Array[Dictionary] = []      # {id, name, rect: Rect2i}: named places on the map (PlaceName shows the name on entering)

## A bridge's deck (a `bridge` prop over the water, along y) lies flat DECK_TOP over the land, a
## short ease up from each bank, on legs standing in the sunk water, which runs on under it; its
## railings along its two long sides RAIL cells into it: the figures stand on the deck (deck_at)
## and the railings stop the feet (rails), so it is walked on and off only at its ends (2026-11-15;
## an arch high over the water was tried and the user chose the flat deck back).
const DECK_TOP := 0.2     # the boards' top (world units)
const DECK_RAMP := 0.5    # cells from a bank to the full height (eased)
const RAIL := 0.16        # the railing's strip along each side, cells (posts and rails at 0.02-0.12)


## [error, MapData]: the error is "" when the file's data is usable.
static func parse(d: Variant) -> Array:
	var m := MapData.new()
	var err := m._read(d)
	return [err, m if err == "" else null]


func _read(d: Variant) -> String:
	if not d is Dictionary:
		return "not an object"
	id = str(d.get("id", ""))
	name = str(d.get("name", id))
	var size = d.get("size")
	if id == "" or not size is Array or size.size() != 2 or int(size[0]) < 1 or int(size[1]) < 1:
		return "needs an id and a size"
	w = int(size[0])
	h = int(size[1])
	farm = bool(d.get("farm", false))
	indoor = bool(d.get("indoor", false))
	clock = bool(d.get("clock", false))
	towel = str(d.get("towel", ""))
	if not towel in ["", "allowed", "always"]:
		return "towel must be \"allowed\" or \"always\""
	sheltered = bool(d.get("sheltered", indoor))
	cliff = str(d.get("cliff", ""))
	if d.get("shade") is Dictionary:
		shade = d.shade
	if not cliff in ["", "gorge"]:
		return "cliff must be \"gorge\""
	ambient = str(d.get("ambient", "indoor" if indoor else "outdoor"))
	if d.has("light"):
		light = Color(str(d.light))
	if d.has("background"):
		background = Color(str(d.background))
	walls = str(d.get("walls", "plaster"))
	if not walls in ["plaster", "board", "glass"]:
		return "walls must be plaster, board or glass"
	for i in w * h:
		tiles.append("grass")
		steps.append("")
		looks.append("")
		_solid.append(false)
	if not farm:
		var err := _read_ground(d)
		if err != "":
			return err
	if d.has("plots"):
		var pc = _cell(d.plots.get("cell") if d.plots is Dictionary else null)
		var ps = _cell(d.plots.get("size") if d.plots is Dictionary else null)
		if pc == null or ps == null or ps.x < 1 or ps.y < 1 or not in_bounds(pc) or not in_bounds(pc + ps - Vector2i.ONE):
			return "the plots are off the map"
		plots = Rect2i(pc, ps)
	for p in d.get("props", []):
		var cell = _cell(p.get("cell"))
		var psize = _cell(p.get("size", [1, 1]))
		if cell == null or psize == null or psize.x < 1 or psize.y < 1 \
				or not in_bounds(cell) or not in_bounds(cell + psize - Vector2i.ONE):
			return "prop %s is off the map" % str(p.get("kind", "?"))
		var prop: Dictionary = p.duplicate()
		prop.cell = cell
		prop.size = psize
		# Props block their whole footprint unless they name the blocking cells (a torii's posts).
		var blocks: Array = p.get("blocks", []).duplicate()
		if not p.has("blocks") and bool(p.get("solid", true)):
			for y in psize.y:
				for x in psize.x:
					blocks.append([x, y])
		for b in blocks:
			var o = _cell(b)
			if o == null:
				return "prop %s has a broken block" % prop.kind
			_solid[(cell.y + o.y) * w + cell.x + o.x] = true
		props.append(prop)
	for door in d.get("doors", []):
		var cells: Array[Vector2i] = []
		for c in door.get("cells", []):
			var v = _cell(c)
			if v == null:
				return "a door has a broken cell"
			cells.append(v)
		if cells.is_empty():
			return "a door has no cells"
		var out := {"cells": cells, "to": str(door.get("to", "")), "message": str(door.get("message", "")),
			"gate": bool(door.get("gate", false)), "shop": str(door.get("shop", "")), "towel": bool(door.get("towel", false)), "dressed": bool(door.get("dressed", false)), "fee": str(door.get("fee", "")),
			"needs": str(door.get("needs", "")), "locked": str(door.get("locked", ""))}
		if out.needs != "" and out.locked == "":
			return "door to %s needs a locked message with its needs flag" % out.to
		if out.to != "":
			out.spawn = _cell(door.get("spawn"))
			out.facing = FACINGS.get(door.get("facing", "down"))
			if out.spawn == null or out.facing == null:
				return "door to %s needs a spawn cell and a facing" % out.to
		elif out.message == "":
			return "a door needs a target map or a message"
		if door.has("hours"):
			var hours = door.hours
			var open := DayPlan.minute_of(hours[0]) if hours is Array and hours.size() == 2 else -1
			var close := DayPlan.minute_of(hours[1]) if open >= 0 else -1
			if close <= open or str(door.get("closed", "")) == "":
				return "door to %s needs hours [\"H:MM\", \"H:MM\"] in order and a closed message" % out.to
			out.hours = [open, close]
			out.closed = str(door.closed)
		doors.append(out)
	for z in d.get("zones", []):
		var zc = _cell(z.get("cell")) if z is Dictionary else null
		var zs = _cell(z.get("size")) if z is Dictionary else null
		if zc == null or zs == null or zs.x < 1 or zs.y < 1 or not in_bounds(zc) or not in_bounds(zc + zs - Vector2i.ONE) 				or str(z.get("id", "")) == "" or str(z.get("name", "")) == "":
			return "a zone needs an id, a name and a cell and size on the map"
		zones.append({"id": str(z.id), "name": str(z.name), "rect": Rect2i(zc, zs)})
	var sp = d.get("spawns", {})
	if not sp is Dictionary or not sp.has("start"):
		return "needs a start spawn"
	for key in sp:
		var cell = _cell(sp[key][0]) if sp[key] is Array and sp[key].size() == 2 else null
		var face = FACINGS.get(sp[key][1]) if cell != null else null
		if cell == null or face == null or not in_bounds(cell):
			return "spawn %s is broken" % key
		spawns[key] = [cell, face]
	return ""


func _read_ground(d: Dictionary) -> String:
	var legend = d.get("legend")
	var rows = d.get("ground")
	if not legend is Dictionary or not rows is Array or rows.size() != h:
		return "needs a legend and %d ground rows" % h
	for y in h:
		var row := str(rows[y])
		if row.length() != w:
			return "ground row %d is not %d long" % [y, w]
		for x in w:
			var key: Variant = legend.get(row[x])
			if not key is Dictionary or not key.has("tile"):
				return "ground '%s' is not in the legend" % row[x]
			tiles[y * w + x] = str(key.tile)
			steps[y * w + x] = str(key.get("step", ""))
			looks[y * w + x] = str(key.get("look", ""))
			_solid[y * w + x] = bool(key.get("solid", false))
	return ""


static func _cell(v: Variant) -> Variant:
	if not v is Array or v.size() != 2:
		return null
	for n in v:
		if not (n is int or n is float) or n != floorf(n):
			return null
	return Vector2i(int(v[0]), int(v[1]))


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < w and c.y < h


## Walls, water, solid props and everything off the map (the farm asks FarmGrid instead).
func is_solid(c: Vector2i) -> bool:
	return not in_bounds(c) or _solid[c.y * w + c.x]


func tile(c: Vector2i) -> String:
	return tiles[c.y * w + c.x] if in_bounds(c) else ""


## The footstep sound kind on a cell, "" to let the ground decide (Sfx.ground).
## Cell `c`'s own look ("" for the tile's plain one), from the legend's `look`.
func look(c: Vector2i) -> String:
	return looks[c.y * w + c.x] if in_bounds(c) else ""


func step(c: Vector2i) -> String:
	return steps[c.y * w + c.x] if in_bounds(c) else ""


## Is `door` open at minute `t` of the game day (DayPlan.day_minute)? Doors without hours always are.
static func door_open(door: Dictionary, t: float) -> bool:
	return not door.has("hours") or (t >= door.hours[0] and t < door.hours[1])


func door_at(c: Vector2i) -> Dictionary:
	for door in doors:
		if c in door.cells:
			return door
	return {}


## Fence cells the farm leaves open for its gate doors.
func gate_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for door in doors:
		if door.gate:
			out.append_array(door.cells)
	return out


## The bridges' decks (Rect2 in cells).
func decks() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for p in props:
		if p.kind == "bridge":
			out.append(Rect2(Vector2(p.cell), Vector2(p.size)))
	return out


## The railings' strips (Rect2 in cells) the feet may not cross.
func rails() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for r in decks():
		out.append(Rect2(r.position, Vector2(RAIL, r.size.y)))
		out.append(Rect2(Vector2(r.end.x - RAIL, r.position.y), Vector2(RAIL, r.size.y)))
	return out


## How high the ground under `p` (cells) stands for a figure: the deck's height on a bridge
## (deck_height), on a landing stage's planks LANDING_TOP (eased up over LANDING_EASE from its
## shore end, reaching LANDING_BACK onto the shore behind them: Mio and then the farmer stood
## sunk in them, the user 2026-11-29), else 0.
func deck_at(p: Vector2) -> float:
	for r in decks():
		if r.has_point(p):
			return deck_height(r, p.y)
	for pr in props:
		if pr.kind == "landing":
			var down := str(pr.get("bank", "up")) == "down"   # its bank south of it (Kajika-yu's jetty)
			var r := landing_rect(Vector2i(pr.cell), Vector2i(pr.get("size", [1, 1])), str(pr.get("bank", "up")))
			if not down:   # its bank behind it from the eye: a figure stood just behind the planks is lifted with them (on a south bank the figure is in front: no lift)
				r = r.grow_side(SIDE_TOP, LANDING_BACK)
			if r.has_point(p):
				return LANDING_TOP * smoothstep(0.0, 1.0, ((r.end.y - p.y) if down else (p.y - r.position.y)) / LANDING_EASE)
	return 0.0


const LANDING_TOP := 0.2    # a landing stage's planks' top (OutdoorProps.landing: on posts 0.16, boards 0.04)
const LANDING_EASE := 0.2   # cells from its shore end over which a figure steps up onto it
## A figure standing this far back from the planks on the shore stands at their height too: the
## planks, nearer the eye and 0.2 up, hid the feet of one stood just behind them (the user saw
## the farmer sunk in them, 2026-11-29); the lift is hidden behind the planks.
const LANDING_BACK := 0.5


## A landing stage's planks (cells) for a prop at `cell` of `size`: out from the bank a little
## before its cell, the bank north of it (`bank` "up", the river's) or south ("down"; the prop's
## `bank`); OutdoorProps.landing lays the same.
static func landing_rect(cell: Vector2i, size: Vector2i, bank := "up") -> Rect2:
	if bank == "down":
		return Rect2(cell.x + 0.1, cell.y - 0.05, size.x - 0.2, size.y + 0.35)
	return Rect2(cell.x + 0.1, cell.y - 0.3, size.x - 0.2, size.y + 0.35)


## The deck of bridge `r` at `y` (cells along it): 0 at each end, eased up over DECK_RAMP cells to
## DECK_TOP, flat between (TempleProps.bridge builds its boards on it).
static func deck_height(r: Rect2, y: float) -> float:
	var a := clampf((y - r.position.y) / DECK_RAMP, 0.0, 1.0)
	var b := clampf((r.end.y - y) / DECK_RAMP, 0.0, 1.0)
	return DECK_TOP * smoothstep(0.0, 1.0, a) * smoothstep(0.0, 1.0, b)


## Does the feet box `to` (Rect2 in cells) cross a railing the box `from` does not already touch?
func rail_blocks(from: Rect2, to: Rect2) -> bool:
	for r in rails():
		if to.intersects(r) and not from.intersects(r):
			return true
	return false


## The named place (zone) cell `c` lies in, the first listed one holding it; {} for none.
func zone_at(c: Vector2i) -> Dictionary:
	for z in zones:
		if (z.rect as Rect2i).has_point(c):
			return z
	return {}


func prop_at(c: Vector2i) -> Dictionary:
	for p in props:
		if Rect2i(p.cell, p.size).has_point(c):
			return p
	return {}


const WALL_HALF := 0.2   # half a wall's (tsuiji) footing across, cells (TempleProps)

## Where wall piece `p` (a `tsuiji` prop, laid along the middle of its cells) begins and ends along
## its length (cells: x for a wall along x, else y), so the pieces close at the corners (the user,
## 2026-11-18: the temple wall's four corners stood apart). At each end:
## - another wall's cell just past it (a wall running across): it runs on to that wall's middle;
## - another wall's cell beside its end cell (that wall runs into this end): it stops flush with
##   that wall's outer face, the end cell's middle plus WALL_HALF;
## - else (a gate, a lane, the open): at its end cell's edge, as before.
func wall_span(p: Dictionary) -> Vector2:
	var r := Rect2i(p.cell, p.size)
	var along_x := r.size.x >= r.size.y
	var ax := Vector2i(1, 0) if along_x else Vector2i(0, 1)
	var across := Vector2i(0, 1) if along_x else Vector2i(1, 0)
	var wall_at := func(c: Vector2i) -> bool:
		if r.has_point(c):
			return false
		var q := prop_at(c)
		return str(q.get("kind", "")) == "tsuiji"
	var lo := float(r.position.x if along_x else r.position.y)
	var hi := float(r.end.x if along_x else r.end.y)
	var out := Vector2(lo, hi)
	for e in [[r.position, -1], [r.end - Vector2i.ONE, 1]]:
		var cell: Vector2i = e[0]
		var o: int = e[1]
		var mid := (lo if o < 0 else hi - 1.0) + 0.5
		var at: float
		if wall_at.call(cell + ax * o):
			at = mid + o
		elif wall_at.call(cell + across) or wall_at.call(cell - across):
			at = mid + WALL_HALF * o
		else:
			at = lo if o < 0 else hi
		if o < 0:
			out.x = at
		else:
			out.y = at
	return out
