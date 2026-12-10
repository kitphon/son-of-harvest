class_name Villagers
extends RefCounted
## The village's people (data/villagers/<id>.json) and where they are. Each villager has a
## rule list: every morning the first rule whose conditions all hold (weekday, season,
## weather, day of the month, year, story flags, a festival, their own birthday) picks the
## day's plan, else `default`
## (DESIGN: villagers). The plan (DayPlan) says where they are at any minute, so the views ask
## `on_map` every frame and get everyone who should stand on that map right now; nothing is
## simulated off screen and nothing needs saving. Pure logic, the state comes in as Game's
## trigger_state, so tests run it headless. Format: README.md, Villagers.
## A talk turns a villager to the farmer and holds their plan for a moment; walking into the
## farmer holds it too (the bump). The time held is the villager's delay: their whole plan
## runs that much later, at most `delay_max` minutes, cleared at 12:00 and 18:00 (DESIGN).

const GameRules := preload("res://scripts/autoload/game.gd")   # SEASONS, WEEKDAYS
const DIR := "res://data/villagers/"
const COMMON := DIR + "_common.json"
const BATHS := "res://data/baths.json"   # the tubs' seat and water height (a {"bathe": minutes} step)
const RULE_KEYS: Array[String] = ["season", "weekday", "weather", "days", "year", "flags", "not_flags", "festival", "birthday"]
const FILE_KEYS: Array[String] = ["_note", "id", "name", "speed", "stride", "look", "rules", "default", "plans", "gifts", "birthday", "hearts"]
const REACTIONS: Array[String] = ["love", "like", "neutral", "dislike", "hate"]   # a gift's reaction, best first
const DELAY_RESETS: Array[int] = [720, 1080]   # 12:00 and 18:00 as day minutes

static var _people := {}       # id -> the file's data (only files that passed the check)
static var _common: Variant = null   # data/villagers/_common.json, read on first use
static var _baths: Variant = null    # data/baths.json, read on first use
static var _loaded := false
static var _today_key := ""
static var _today := {}        # id -> DayPlan for the day in _today_key
static var _turns := {}        # id -> {facing, from, until}: turned to the farmer for a talk
static var _delay := {}        # id -> [part of the day, minutes]: plan time lost to talks and bumps
## Villagers acting in the event playing now (EventPlayer sets it): id -> {map, pos, facing,
## moving, walked}. While one is in it, its day plan is set aside.
static var actors := {}
## Villagers stepping aside for the passing farmer (give_way): id -> {map, off (cells), side}.
static var _give := {}


## Every usable villager, id -> data. A broken file is left out with an error printed.
static func all() -> Dictionary:
	if not _loaded:
		_loaded = true
		for id in file_ids():
			var r := load_villager(id)
			if r[0] != "":
				push_error("Villager %s: %s" % [id, r[0]])
			else:
				_people[id] = r[1]
	return _people


## The villagers the farmer can become close to, id -> data: everyone but those with
## `"hearts": false` (the doctor), who have no birthday, heart events or place in the record.
static func friends() -> Dictionary:
	var out := {}
	for id in all():
		if all()[id].get("hearts", true):
			out[id] = all()[id]
	return out


## The ids of every villager file in data/villagers (files starting with _ are shared data).
static func file_ids() -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".json") and not f.begins_with("_"):
			out.append(f.get_basename())
	out.sort()
	return out


## [error, data] for data/villagers/<id>.json, every plan built once to check it.
static func load_villager(id: String) -> Array:
	var path := DIR + id + ".json"
	if not FileAccess.file_exists(path):
		return ["no file " + path, null]
	var v: Variant = _json(path)
	var err := check(v)
	if err == "" and v.id != id:
		err = "the file's id is " + str(v.id)
	return [err, v if err == "" else null]


## "" when `v` is a villager we can use, else what is wrong with it.
static func check(v: Variant) -> String:
	if not v is Dictionary:
		return "not an object"
	for k in v:
		if not k in FILE_KEYS:
			return "unknown key " + k
	if not v.get("id") is String or v.id == "" or not v.get("name") is String or v.name == "":
		return "needs an id and a name"
	if not v.get("look") is Dictionary:
		return "needs a look"
	if v.has("speed") and not ((v.speed is float or v.speed is int) and v.speed > 0):
		return "speed is cells per minute above 0"
	if v.has("stride") and not ((v.stride is float or v.stride is int) and v.stride > 0):
		return "stride is cells per walk frame above 0"
	var plans: Variant = v.get("plans")
	if not plans is Dictionary or plans.is_empty():
		return "needs plans"
	if not plans.has(v.get("default")):
		return "the default plan is not in plans"
	for name in plans:
		var r := DayPlan.build(plans[name], speed_of(v))
		if r[0] != "":
			return "plan %s: %s" % [name, r[0]]
	var gifts: Variant = v.get("gifts", {})
	if not gifts is Dictionary:
		return "gifts is {reaction: [items]}"
	for r in gifts:
		if not r in REACTIONS or r == "neutral" or not EventTriggers._names_ok(gifts[r], []):
			return "gifts %s needs a list of items (love, like, dislike or hate)" % r
	if v.has("birthday"):
		var b: Variant = v.birthday
		if not b is Dictionary or b.size() != 2 or not b.get("season") in GameRules.SEASONS 				or not EventRunner._whole(b.get("day"), 1, GameRules.DAYS_PER_SEASON):
			return "birthday needs {season, day}"
	if v.has("hearts") and not v.hearts is bool:
		return "hearts is true or false"
	if not v.get("rules", []) is Array:
		return "rules is a list"
	for i in v.get("rules", []).size():
		var rule: Variant = v.rules[i]
		if not rule is Dictionary or not rule.get("if") is Dictionary or not plans.has(rule.get("plan")):
			return "rule %d needs if {...} and a plan from plans" % i
		var err := check_conditions(rule.if)
		if err != "":
			return "rule %d: %s" % [i, err]
	return ""


static func check_conditions(c: Dictionary) -> String:
	for k in c:
		if not k in RULE_KEYS:
			return "unknown condition " + k
	if c.has("season") and not EventTriggers._names_ok(c.season, Array(GameRules.SEASONS)):
		return "bad season list"
	if c.has("weekday") and not EventTriggers._names_ok(c.weekday, Array(GameRules.WEEKDAYS)):
		return "bad weekday list"
	if c.has("weather") and not EventTriggers._names_ok(c.weather, Array(EventTriggers.WEATHERS)):
		return "bad weather list"
	for k in ["days", "year"]:
		if c.has(k) and not EventTriggers._range_ok(c[k]):
			return "%s needs [first, last]" % k
	for k in ["flags", "not_flags"]:
		if c.has(k) and not EventTriggers._names_ok(c[k], []):
			return "%s needs a list of names" % k
	if c.has("festival") and not EventTriggers._names_ok(c.festival, Festivals.all().keys()):
		return "festival needs a list of festival ids (data/festivals.json)"
	if c.has("birthday") and not c.birthday is bool:
		return "birthday is true or false"
	return ""


## Do all of a rule's conditions hold in `s` (Game.trigger_state)? Left-out ones always do.
## `birthday` is about the villager `id` whose rule it is (or `s.birthday` when given, as Talk does).
static func conditions_hold(c: Dictionary, s: Dictionary, id := "") -> bool:
	if c.has("season") and not s.season in c.season:
		return false
	if c.has("weekday") and not s.weekday in c.weekday:
		return false
	if c.has("weather") and not s.weather in c.weather:
		return false
	if c.has("days") and not EventTriggers._within(s.day, c.days):
		return false
	if c.has("year") and not EventTriggers._within(s.year, c.year):
		return false
	if c.has("festival") and not s.get("festival", "") in c.festival:
		return false
	if c.has("birthday") and c.birthday != bool(s.get("birthday", has_birthday(id, s.season, s.day))):
		return false
	for f in c.get("flags", []):
		if not EventRunner.is_set(s.flags, f):
			return false
	for f in c.get("not_flags", []):
		if EventRunner.is_set(s.flags, f):
			return false
	return true


## The name of the plan villager `v` follows on a day with state `s`: the first rule that holds.
static func pick_plan(v: Dictionary, s: Dictionary) -> String:
	for rule in v.get("rules", []):
		if conditions_hold(rule.if, s, v.get("id", "")):
			return rule.plan
	return v.default


static func common() -> Dictionary:
	if _common == null:
		_common = _json(COMMON) if FileAccess.file_exists(COMMON) else {}
	return _common


static func speed_of(v: Dictionary) -> float:
	return float(v.get("speed", common().get("walk_speed", 1.5)))


## Cells walked per walk frame (4 frames = two steps).
static func stride() -> float:
	return float(common().get("stride", 0.5))


## Villager `id`'s own stride (their file's "stride"), else the shared one: a figure whose feet
## reach less than the shared step slid along the ground (Mio's 3D walk, the user 2026-12-10).
static func stride_of(id: String) -> float:
	return float(all().get(id, {}).get("stride", stride()))


## Today's plans, id -> DayPlan, chosen for the day in `s` and kept until the day (or its
## weather or flags) changes.
static func today(s: Dictionary) -> Dictionary:
	var key := "%d/%s/%d/%s/%s" % [s.year, s.season, s.day, s.weather, str(s.flags)]
	if key != _today_key:
		_today_key = key
		_today = {}
		_turns = {}
		_delay = {}
		var people := all()
		for id in people:
			_today[id] = DayPlan.build(people[id].plans[pick_plan(people[id], s)], speed_of(people[id]))[1]
		var little := Child.plan(s)   # the crawler / toddler about the house, under the id child
		if little != null:
			_today[Child.ID] = little
	return _today


## Where villager `id` is at minute `t` of the game day (DayPlan.where at their plan minute,
## turned to the farmer while a talk holds them), {} for no such villager.
static func where(id: String, t: float, s: Dictionary) -> Dictionary:
	var plans := today(s)
	if not plans.has(id):
		return {}
	if actors.has(id):   # acting in an event: its place, not the plan's
		return actors[id].duplicate()
	var w: Dictionary = Companion.place(t) if Companion.has(id) else FerryRun.ride(plans[id].where(plan_minute(id, t)), str(s.get("season", "")))   # with the farmer to the bath (Companion); onto the ferry boat in a crossing
	w = bath_place(w)   # in the tub's water for a {"bathe": minutes} step
	if id == Child.ID:   # at the spouse's side while both are at home or out together; drawn in the child's colours
		var stage := str(s.flags.get(Child.STAGE, ""))
		var spouse := Marriage.spouse(s.flags)
		if spouse != "" and plans.has(spouse):
			w = Child.place(w, where(spouse, t, s), stage, t, spouse, Child.plan_name(s))
		w = Child.carried_place(w, t)   # in the farmer's arms (on no map) or where set down (BabyActions)
		w.stage = stage
		w.look = Child.colours(s.flags)
	var turn: Variant = _turns.get(id)
	if turn != null and w.get("companion", false):
		_turns.erase(id)   # the spouse walking with the farmer: no talk's hold (their plan never runs it out); Companion faces them to the farmer when close
		turn = null
	if turn != null and t >= turn.from:
		w.facing = turn.facing
		w.moving = false
		w.working = false   # puts the hammer down to talk
		w.fishing = false   # and reels the line in
		w.posting = false   # and holds the letter back
		w.poling = false    # and rests the pole
	var g: Variant = _give.get(id)
	if g != null and g.map == w.get("map", ""):
		w.pos = w.pos + g.off   # stepped aside for the passing farmer
	return w


## Moves villager place `w` (DayPlan.where) sat in a bath ({"bathe": minutes} before a soak prop
## with a `bath`, the sento's tub) into its water as the farmer sits there (data/baths.json): `seat`
## cells on toward the tub, turned to its `turn` (the room), `bath_lift` its water's height in 3D
## (the views raise the sprite by it), `seat_cell` the cell before the tub they got in from (no one
## else sits there: Game.soak). Getting in and out is eased along the bath's own `sit_path` as the
## farmer's is (over `villager_in` and `villager_out` minutes): in facing the tub, turning to the room
## at `turn_at`; out turned away from the tub, stepping out forwards, so no one jumps in or out of the
## water. `bath_pose` the pose (walk while stepping, bathe in the water). Anywhere else, or not
## bathing, `w` as it was.
static func bath_place(w: Dictionary) -> Dictionary:
	if not w.get("bathing", false):
		return w
	var map_id := str(w.get("map", ""))
	var cell := Vector2i(Vector2(w.pos).floor())
	var prop: Dictionary = MapManager.data(map_id).prop_at(cell + w.facing) if MapManager.has(map_id) else {}
	var cfg: Variant = baths().get(str(prop.get("bath", "")))
	if str(prop.get("use", "")) != "soak" or not cfg is Dictionary:
		return w
	var into := Vector2(w.facing)
	var bathed := float(w.get("bathed", 0.0))
	var left := float(w.get("bathe_len", 0.0)) - bathed
	var t_in := clampf(bathed / maxf(float(cfg.get("villager_in", 3.0)), 0.01), 0.0, 1.0)
	var t_out := clampf(left / maxf(float(cfg.get("villager_out", 2.5)), 0.01), 0.0, 1.0)
	var k := minf(t_in, t_out)
	var at := bath_path(cfg, k)
	w.seat_cell = cell
	w.pos = Vector2(w.pos) + into * at.seat
	w.bath_lift = at.lift
	w.bath_pose = at.pose
	var turned: Vector2i = MapData.FACINGS.get(str(cfg.get("turn", "")), w.facing)
	if t_out < 1.0:
		w.facing = turned if str(cfg.get("turn", "")) != "" else w.facing   # getting out: away from the tub
	elif t_in >= float(cfg.get("turn_at", 1.0)):
		w.facing = turned
	w.moving = at.pose == "walk" and k < 1.0
	w.walked = k * float(cfg.get("seat", 1.0))
	return w


## Where one getting into bath `cfg` is at `k` (0 standing before it .. 1 sat): {seat (cells toward
## the tub), lift (units up in 3D), pose}, eased between the keys of its sit_path (data/baths.json).
static func bath_path(cfg: Dictionary, k: float) -> Dictionary:
	var keys: Array = cfg.get("sit_path", [])
	if keys.is_empty():
		return {"seat": float(cfg.get("seat", 1.0)) * k, "lift": float(cfg.get("lift", 0.0)) * k, "pose": "bathe" if k >= 1.0 else "walk"}
	var i := 0
	while i < keys.size() - 1 and k >= float(keys[i + 1][0]):
		i += 1
	var a: Array = keys[i]
	if i >= keys.size() - 1:
		return {"seat": float(a[1]), "lift": float(a[2]), "pose": str(a[3])}
	var b: Array = keys[i + 1]
	var u := smoothstep(0.0, 1.0, (k - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001))
	return {"seat": lerpf(float(a[1]), float(b[1]), u), "lift": lerpf(float(a[2]), float(b[2]), u), "pose": str(a[3])}


## The villagers sat in the bath on map `map_id` now, {cell before the tub: id} (Game.soak keeps
## the farmer off a taken seat).
static func bath_seats(map_id: String, t: float, s: Dictionary) -> Dictionary:
	var out := {}
	for w in on_map(map_id, t, s):
		if w.has("seat_cell"):
			out[w.seat_cell] = w.id
	return out


static func baths() -> Dictionary:
	if _baths == null:
		_baths = _json(BATHS)
	return _baths if _baths is Dictionary else {}


## Everyone on map `map_id` at minute `t`: [{id, pos, facing, moving, walked}], by id.
static func on_map(map_id: String, t: float, s: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in today(s):
		var w := where(id, t, s)
		if w.map == map_id:
			w.id = id
			out.append(w)
	return out


## The minute of villager `id`'s plan at clock minute `t`: the clock less their delay; while
## a talk holds them the plan stands at the talk's minute. Call today() first.
static func plan_minute(id: String, t: float) -> float:
	var turn: Variant = _turns.get(id)
	if turn != null and t >= turn.until:
		_turns.erase(id)
		add_delay(id, turn.from, turn.until - turn.from)
		turn = null
	if turn != null and t >= turn.from:
		return turn.from - delay_of(id, turn.from)
	return t - delay_of(id, t)


## Villager `id` turns to face `facing` at minute `t` and stands for talk_turn_minutes
## (data/villagers/_common.json) after the talk; the time stood joins their delay.
static func turn(id: String, facing: Vector2i, t: float) -> void:
	_turns[id] = {"facing": facing, "from": t, "until": t + float(common().get("talk_turn_minutes", 2.0))}


## Minutes villager `id` is behind their plan at minute `t` (0 after a reset time passed).
static func delay_of(id: String, t: float) -> float:
	var d: Variant = _delay.get(id)
	return float(d[1]) if d != null and d[0] == _part_of_day(t) else 0.0


static func add_delay(id: String, t: float, minutes: float) -> void:
	var most := float(common().get("delay_max", 30.0))
	_delay[id] = [_part_of_day(t), minf(delay_of(id, t) + minutes, most)]


## Which stretch of the day `t` is in: delays are cleared at each DELAY_RESETS time.
static func _part_of_day(t: float) -> String:
	var part := 0
	for r in DELAY_RESETS:
		if t >= r:
			part += 1
	return "%s/%d" % [_today_key, part]


## Villagers on `map_id` walking into the farmer (feet at `farmer`, in cells) wait: `minutes`
## join their delay. Returns the ids held. Called every frame the clock runs (Game).
static func bump(map_id: String, t: float, minutes: float, farmer: Vector2, s: Dictionary) -> Array[String]:
	var held: Array[String] = []
	var reach := float(common().get("bump_reach", 0.9))
	for w in on_map(map_id, t, s):
		var to_farmer: Vector2 = farmer - w.pos
		if w.get("companion", false):
			continue   # walking with the farmer: never held up by them
		if w.moving and to_farmer.length() < reach and to_farmer.dot(Vector2(w.facing)) > 0.0:
			add_delay(w.id, t, minutes)
			held.append(w.id)
	return held


## Does a villager on `map_id` stand in the way of the farmer stepping from `from` to `to`
## (cells)? Only a step closer to someone inside block_reach is blocked, so the farmer can
## always step away.
static func blocks(map_id: String, t: float, s: Dictionary, from: Vector2, to: Vector2) -> bool:
	var reach := float(common().get("block_reach", 0.7))
	for w in on_map(map_id, t, s):
		if w.get("companion", false):
			continue   # the spouse walking with the farmer never blocks the way
		if to.distance_to(w.pos) < reach and to.distance_to(w.pos) < from.distance_to(w.pos):
			return true
	return false


## Does a villager on `map_id` stand within block_reach of `at` (cells)?
static func near(map_id: String, t: float, s: Dictionary, at: Vector2) -> bool:
	var reach := float(common().get("block_reach", 0.7))
	for w in on_map(map_id, t, s):
		if at.distance_to(w.pos) < reach and not w.get("companion", false):
			return true
	return false


## The nearest villager on `map_id` to `at` (cells): their feet, or Vector2.INF for none.
static func nearest(map_id: String, t: float, s: Dictionary, at: Vector2) -> Vector2:
	var best := Vector2.INF
	for w in on_map(map_id, t, s):
		if w.get("companion", false):
			continue
		if best == Vector2.INF or at.distance_to(w.pos) < at.distance_to(best):
			best = w.pos
	return best


## The give-way numbers (data/villagers/_common.json "give_way").
static func give_rules() -> Dictionary:
	var g: Dictionary = common().get("give_way", {})
	return {"reach": float(g.get("reach", 1.2)), "step": float(g.get("step", 0.35)),
		"speed": float(g.get("speed", 1.5)), "margin": float(g.get("margin", 0.2)),
		"apart": float(g.get("apart", 0.45)), "farmer_speed": float(g.get("farmer_speed", 2.0))}


## A villager the farmer slips past steps aside (playtest 2026-11-13: the passing farmer walked
## through the villager, their figures crossing). While `passing` (Player.passing), anyone on
## `map_id` within `reach` of the farmer's feet `farmer` (cells) eases `step` cells across the
## farmer's way `dir`, to the side they already stand on (the free one if that is blocked:
## `free` takes a cell; the feet keep `margin` off a solid cell), at `speed` cells a second;
## when the pass ends they ease back onto their plan's path. The farmer steps the other way
## (Player._step_aside), so the two feet stay `apart` across the way where the floor allows.
## `seconds`: this frame's time. Called every frame the clock runs (Game).
static func give_way(map_id: String, t: float, s: Dictionary, farmer: Vector2, dir: Vector2, passing: bool, seconds: float, free: Callable) -> void:
	var r := give_rules()
	var seen := {}
	for w in on_map(map_id, t, s):
		var id: String = w.id
		if w.get("companion", false):
			continue   # walking with the farmer: no stepping aside
		seen[id] = true
		var g: Dictionary = _give.get(id, {"map": map_id, "off": Vector2.ZERO, "side": 0.0})
		if g.map != map_id:
			g = {"map": map_id, "off": Vector2.ZERO, "side": 0.0}
		var base: Vector2 = w.pos - g.off
		var target := Vector2.ZERO
		if passing and dir != Vector2.ZERO and base.distance_to(farmer) < r.reach and not actors.has(id):
			var perp := Vector2(-dir.y, dir.x).normalized()
			if g.side == 0.0:
				var lat := (base - farmer).dot(perp)
				var first := 1.0 if lat >= 0.0 else -1.0
				for sd: float in [first, -first]:
					if _clear(base + perp * sd * r.step, perp * sd, r.margin, free):
						g.side = sd
						break
			if g.side != 0.0:
				target = perp * g.side * r.step
		else:
			g.side = 0.0
		g.off = (g.off as Vector2).move_toward(target, r.speed * seconds)
		if g.off == Vector2.ZERO and g.side == 0.0:
			_give.erase(id)
		else:
			_give[id] = g
	for id in _give.keys():
		if not seen.has(id):
			_give.erase(id)


## May feet stand at `at` (cells), `margin` clear of solid cells towards `way`?
static func _clear(at: Vector2, way: Vector2, margin: float, free: Callable) -> bool:
	if not free.is_valid():
		return true
	for p: Vector2 in [at, at + way * margin]:
		if not bool(free.call(Vector2i(floori(p.x), floori(p.y)))):
			return false
	return true


## How far villager `id` stands aside now (cells; zero when not giving way).
static func gave(id: String) -> Vector2:
	var g: Variant = _give.get(id)
	return g.off if g != null else Vector2.ZERO


## Clears every turn and delay (a new game, tests).
static func reset_day() -> void:
	_today_key = ""
	_give = {}
	_turns = {}
	_delay = {}


## Villager `id`'s reaction to being given `item` (gifts in their file): "love", "like",
## "dislike", "hate", or "neutral" for anything not listed. "fish:*" in a list means any fish.
static func reaction(id: String, item: String) -> String:
	var gifts: Dictionary = (Child.data().get("gifts", {}) if id == Child.ID else all().get(id, {}).get("gifts", {}))   # the little one's in data/child.json
	for r in REACTIONS:
		for want in gifts.get(r, []):
			if want == item or (want.ends_with(":*") and item.begins_with(want.trim_suffix("*"))):
				return r
	return "neutral"


## Is it villager `id`'s birthday (birthday in their file) on `day` of `season`?
static func has_birthday(id: String, season: String, day: int) -> bool:
	var b: Dictionary = all().get(id, {}).get("birthday", {})
	return b.get("season", "") == season and int(b.get("day", 0)) == day


## The villagers whose birthday is `day` of `season`, sorted.
static func birthdays_on(season: String, day: int) -> Array[String]:
	var out: Array[String] = []
	for id in all():
		if has_birthday(id, season, day):
			out.append(id)
	out.sort()
	return out


## Is villager `id` on map `map_id` now? The hook for "the shop is shut while its keeper is out".
static func is_on(id: String, map_id: String, t: float, s: Dictionary) -> bool:
	return where(id, t, s).get("map", "") == map_id


## The sprite key for a villager as on_map gives them (PlaceholderArt "villager:..."): walk
## frames go by the distance walked, so steps match the ground at any speed; work frames
## (hammer up, 0, and down, 1) by the minutes worked; fish frames (the rod tip up, 0, and
## dipped, 1) by the minutes the rod has been out; post frames (the letter held up to the
## door, 0, and slipped in, 1) by the minutes at the door; pole frames (planted high, 0, and
## pushed down, 1) by the minutes into the crossing.
static func sprite_key(w: Dictionary) -> String:
	if w.get("id", "") == Child.ID:   # the crawler / toddler (Child.figure_key)
		return Child.figure_key(w)
	var back := FarmerAnim.is_back(w.facing)
	var p := pose(w)
	var frame := 0
	if p == "walk":
		var n := walk_frames(str(w.id), in_towel(w))
		frame = int(w.walked / (stride_of(str(w.id)) * 4.0 / n)) % n
	elif p == "work":
		frame = work_frame(w.worked)
	elif p == "fish":
		frame = fish_frame(w.fished)
	elif p == "post":
		frame = post_frame(w.posted)
	elif p == "pole":
		frame = FerryRun.pole_frame(w.ferried)
	var key := "villager:%s:%s:%s:%d" % [w.id, "back" if back else "front", p, frame]
	if in_towel(w):
		key += ":towel"
	if FarmerAnim.is_mirrored(w.facing):
		# facing right or up: a drawn picture of its own turned that way, if there is one (something
		# held in one hand stays in that hand), else the left one flipped (flips_of)
		var own := key.replace(":back:", ":back_r:") if back else key.replace(":front:", ":front_r:")
		if _has_own(own):
			return own
	return key


## How many walk pictures a cycle villager `id` has: eight when a drawn file has the eighth (Sayo's from
## her 3D model: four read as jerky, the user 2026-12-07), else four. The cycle still covers two steps
## over the same ground (4 * stride cells), so eight pictures change twice as often.
static func walk_frames(id: String, towel := false) -> int:
	var key := "walk8:%s:%s" % [id, towel]
	if not _own.has(key):
		_own[key] = ArtOverride.has_file("villager:%s:front:walk:7%s" % [id, ":towel" if towel else ""])
	return 8 if _own[key] else 4


static var _own := {}   # sprite key -> whether a drawn file is there (ArtOverride.has_file, looked up once)


static func _has_own(key: String) -> bool:
	if not _own.has(key):
		_own[key] = ArtOverride.has_file(key)
	return _own[key]


## Whether the picture of `key` (sprite_key) is shown flipped for `facing`: right and up flip the
## left picture, unless the key is a right one of its own (`front_r` / `back_r`).
static func flips_of(key: String, facing: Vector2i) -> bool:
	return FarmerAnim.is_mirrored(facing) and not (":front_r:" in key or ":back_r:" in key)


## Forgets which right pictures are there (a test pointing ArtOverride.root elsewhere).
static func clear_own() -> void:
	_own.clear()


## Is villager `w` wrapped in a bathing towel (on a map where everyone is: the sento's bath, MapData
## `towel` "always")? Their pictures then come in the outfit "towel" (FarmerLooks.towel_look).
static func in_towel(w: Dictionary) -> bool:
	var map_id := str(w.get("map", ""))
	return MapManager.has(map_id) and MapManager.data(map_id).towel == "always"


## What villager `w` (as on_map gives them) is doing: walk, work, fish, post, bathe (sat in a
## tub up to the shoulders, FigureArt._bathe), pole (poling the ferry boat, FerryRun) or idle.
static func pose(w: Dictionary) -> String:
	if w.moving:
		return "walk"
	if w.has("seat_cell"):
		return str(w.get("bath_pose", "bathe"))
	if w.get("working", false):
		return "work"
	if w.get("fishing", false):
		return "fish"
	if w.get("poling", false):
		return "pole"
	return "post" if w.get("posting", false) else "idle"


## The post frame after `posted` minutes at a door: the letter held up to it (0) for
## post_hold_minutes (_common.json), then slipped in (1).
static func post_frame(posted: float) -> int:
	return 1 if posted >= float(common().get("post_hold_minutes", 1.0)) else 0


## The work frame after `worked` minutes at it: 0 = hammer raised, 1 = the blow
## (work_strokes_per_minute in _common.json; one blow per stroke).
static func work_frame(worked: float) -> int:
	return int(worked * float(common().get("work_strokes_per_minute", 2.0)) * 2.0) % 2


## The fish frame after `fished` minutes with the rod out: the tip bobs down (1) for one
## minute in every fish_bob_minutes (_common.json).
static func fish_frame(fished: float) -> int:
	var every := maxf(float(common().get("fish_bob_minutes", 6.0)), 1.0)
	return 1 if fmod(fished, every) >= every - 1.0 else 0


static func look(id: String) -> Dictionary:
	return all().get(id, {}).get("look", {})


static func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
