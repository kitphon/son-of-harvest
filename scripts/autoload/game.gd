extends Node
## Global game state: clock, calendar, weather, money, stamina, tools, the inventory, food and story state.
## Rules follow the design doc; every number here is ours to tune.

signal minute_passed
signal day_started
signal changed                  # anything the HUD shows
signal message(text: String)
signal dialogue_requested(id: String, at: String)   # a TextBox opens it
signal event_requested(id: String)                  # an EventPlayer plays it
signal inventory_requested(mode: String)   # an InventoryScreen opens: "rucksack" or "storage"
signal settings_changed
signal input_device_changed(pad: bool)   # the last input came from the pad (true) or the keyboard / mouse (HUD key hints redraw)
signal map_changed(map_id: String)   # the views fade out, rebuild for Game.maps and fade in
signal map_entered(map_id: String)   # the farmer stands on the new map (after the fade); event triggers key on this
signal thrown(item: String, from: Vector2i, to: Vector2i, result: String)   # views draw the flight
signal shop_requested(id: String)    # a ShopScreen opens that shop (data/shops.json)
signal cooking_requested             # a CookingScreen opens (the kitchen corner, data/recipes.json)
signal ending_requested(record: Dictionary)   # an EndingScreen shows the village record (Ending.grade)
signal game_requested(festival: String, partner: String)   # a MochiScreen plays that festival's game (a mochi pounding)
signal race_changed(what: String)    # the fishing race: "start", "go", "fish", "time", "done" (RaceScreen plays the cues)
signal fishing_event(kind: String)   # "bite" / "escaped" while the line is out (FarmActions plays the cue)
signal tool_fx(burst: Dictionary)   # a tool's hit: what flies (ToolFxRules.burst), on the swing's hit frame (ToolFxLayer / ToolFxView)
signal forage_changed            # a wild spot was picked, or they grew back (ForageLayer / ForageView redraw)

const SECONDS_PER_MINUTE := 0.5
const PAD_DEADZONE := 0.5       # a stick or trigger counts as pad use from this far (below it is drift)
const DAYS_PER_SEASON := 30
const SEASONS: Array[String] = ["spring", "summer", "fall", "winter"]
const SEASON_NAMES := {"spring": "Spring", "summer": "Summer", "fall": "Fall", "winter": "Winter"}   # as shown
## Season and day as the village record says a wedding (a table can word each its own way: Thai puts the day first).
const SHORT_DATES := {"spring": "Spring %d", "summer": "Summer %d", "fall": "Fall %d", "winter": "Winter %d"}
## Spring 1 of year 1 is a Monday; the week runs on across seasons and years.
const WEEKDAYS: Array[String] = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"]
const PAYOUT_HOUR := 18
const PASS_OUT_HOUR := 2
const WATER_MAX := 40
const TOOLS: Array[String] = ["hoe", "can", "sickle", "hammer", "axe", "seeds", "food", "rod"]   # every tool id
const SEED_COST := 1            # stamina per seed bag; the other tools cost by charge (data/tools.json)

var year := 1
var season := 0
var day := 1
var hour := 6
var minute := 0
var weather_today := "sunny"
var weather_tomorrow := "sunny"
var weather_yesterday := ""     # the day before's weather ("" at the start of a run or a load; not saved): the puddles it left dry out (PuddleRules)
var snow_cover := 0             # snow lying on the ground, 0 (none) .. 100 (all white)
var flashes_enabled := true     # lightning flashes in storms; off for photosensitive players
var text_speed := 1.0           # the text box's speed from the settings (x letters per second; 0 = at once)
var demo_footprints := false      # `--footprints`: a few footprints already pressed in the snow (screenshots)
var always_run := false         # settings: the farmer runs unless the run key is held
var hud_visible := true         # settings: the HUD is drawn
var pad_active := false         # the last input came from a joypad (key hints show pad buttons); keyboard / mouse input clears it
var pad_device := -1            # the joypad the last pad input came from (-1 = none yet)
var pad_style_setting := "auto" # settings: how pad buttons are named: auto (by the pad), xbox, playstation
var joy_lookup := Callable()    # (device) -> [name, guid]; empty = ask Input (tests set it)
var key_hints := true           # settings: the HUD says what the buttons do (ActionHints)
var ui_scale := 1.0             # settings: how big the HUD, menus and text box are (UiScale fits it to the screen)
var max_fps := 0                # settings: the frame cap (0 = none), also Engine.max_fps
var clock_running := true      # off on the title screen
var dialogue_open := false      # a text box is up: the clock and the farmer wait (counts as paused)
var dialogue_mood := ""         # the portrait mood talk() passes to the next text box (an event's say step)
var event_running := false      # an event script plays: the clock waits, the script moves the farmer
var ending_open := false        # the village record is on screen (the ending event waits for it)
var game_partner := ""          # who turns the dough in the festival game going on now ("" for none)
var scooping := false           # the goldfish scoop (a game of kind scoop) is on screen now (ScoopScreen)
var scoop_lifted := false       # ...and the scoop is up out of the water just after a dip (ScoopScreen; the farmer's pose)
var race: FishingRace = null    # the festival's fishing race going on now (null for none; saved)
var settings: Settings          # the player's settings (user://settings.json), not saved with the run
var _pauses := 0                # open menus; while any is open time stands still

var money := 500
var bin_total := 0
var stamina := 100
var max_stamina := 100
var water := WATER_MAX
var tool_index := 0             # the tool slot in hand (inventory "tools")
var seed_index := 0
var food_index := 0             # the food in hand when the food slot is picked (data/foods.json order)
## Rucksack tool / item slots, the item hand and the storage chest (data/inventory.json).
var inventory: Inventory = Inventory.starting(TOOLS)
## What the farmer carries as item id -> count (seeds are "seeds:<crop>"). Setting it puts
## the counts in the bag (the rest in the chest); kept for callers from before slots.
var bag: Dictionary:
	get:
		return inventory.totals()
	set(value):
		inventory.set_carried(value)
var tool_levels: Dictionary = {}   # tool -> level 1..5 (charging tools in data/tools.json)
var flags: Dictionary = {}      # story flags set by dialogue (bool, whole number or word)
var tool_exp: Dictionary = {}      # tool -> experience from using it; levels up at data thresholds
var events_seen: Dictionary = {}   # event id -> true once it has played (once-only triggers)
var fatigue := 0                # 0..FATIGUE_MAX, rises with work and late nights; sleep and food lower it
var work_fatigue_half := false  # a food halves swing fatigue until the day ends
var eat_pose := ""   # "eat" / "drink" while the farmer eats or drinks (FarmerAnim pose), else ""
var swing := {}      # the farmer's tool swing playing: {tool, time, bursts, hit, land, map, floor} (start_swing), else {}
var charge_tool := "" # the tool the farmer holds the button down with to charge (Player), else "": its wind-up pose
var demo_swing := "" # `--swing=<tool>`: the farmer swings that tool in place on repeat (FarmActions.demo_swing)
var demo_swing_facing := Vector2i.ZERO   # `--swing=<tool>:<up|down|left|right>`: turned that way first (ZERO = as he stands)
const DEMO_FACINGS := {"up": Vector2i.UP, "down": Vector2i.DOWN, "left": Vector2i.LEFT, "right": Vector2i.RIGHT}
var demo_charge := ""   # `--charge=<tool>`: the farmer holds the button down with that tool from the start, never lets go (FarmActions.demo_charge)
var demo_charge_facing := Vector2i.ZERO   # `--charge=<tool>:<up|down|left|right>`: turned that way first (ZERO = as he stands)
var demo_walk := Vector2.ZERO   # `--walk=<up|down|left|right>[:seconds]`: the farmer walks that way as if the key were held (Player)
var farmer_passing := false   # the farmer slips past a villager now (Player.passing): they step aside (Villagers.give_way)
var demo_walk_left := 0.0       # seconds of that walk still to go (INF without a time)
var eat_left := 0.0  # seconds of that pose still to play (foods.json pose); not saved
var soaking_now := false   # the farmer sits at the footbath, the feet in the water, until E again (data/ashiyu.json, Game.soak); not saved
var soak_at := Vector2i(-1, -1)   # the seat he sits on (a cell before the tub, Game.soak_spots); not saved
var soak_facing := Vector2i.DOWN   # and the way he faces there, into the tub
var soak_phase := ""   # "down" sitting down, "sit" sat, "up" getting up (soak_amount eases between); "" not at the footbath
var soak_t := 0.0   # how far sat down, 0 standing .. 1 sat (stepped by soak_phase over data/ashiyu.json sit_seconds / stand_seconds)
var soak_from := Vector2.ZERO   # where the farmer stood (pixels) when he went to sit: he steps from there onto the seat
var soaked_today := false   # the day's first soak at the footbath given (its stamina and rest); saved, cleared each morning
var bathed_today := false   # the day's first bath given (the sento and the rotenburo share it: data/baths.json `day`); saved, cleared each morning
var bath_paid_today := false   # the sento's entry paid today (in and out free after; data/shops.json sento entry_fee); saved, cleared each morning
var in_towel := false   # wrapped in a bathing towel, the clothes in a basket (the sento's changing room: Game.change_clothes); not saved, off on leaving the bath's maps
var soak_reach := 0.0   # a pool's shore: how far out from the bank cell they sit (Game.shore_reach), 0 for the bath's `seat`; not saved
var soak_entry := 0.0   # and where the deep bed starts on the way there (Game.shore_entry): walked to, then waded in the bathing pose
var wade := Vector2.ZERO   # how far the bather has moved in the water from where they sat (cells; a bath with `wade`: Kajika-yu); not saved
var wade_facing := Vector2i.ZERO   # the way they last moved in the water (soak_look), ZERO before they move
var _wade_since := 0.0   # cells waded since the last ring (data/baths.json `ring_every`)
var wade_route: Array[Vector2] = []   # points (map cells) the bather wades along by themselves: on to a good seat after getting in, or to an edge to get out (Game.route_in_pool); not saved
var _route_out := false   # get up once at the route's end
var _wade_idle := 9.0   # seconds of game time since the bather last moved in the water: the wading sound plays while they keep moving
## The bather moving in the water stirred it at `at` (map cells): the views start a ring on the
## water there and the slosh plays (data/baths.json `ring_every` cells apart).
signal waded(at: Vector2)
var soak_cfg: Dictionary = {}   # the soak going on now: data/ashiyu.json, or a bath of data/baths.json (Game.soak_config); not saved
## The minutes the day's first bath still owes the clock (data/baths.json `minutes`): the clock runs at
## its own pace on the bath's maps (MapData `clock`) and while sat in any soak, so the bathers beside the
## farmer finish and get out as they would, and each minute that passes pays one; leaving the map runs
## on whatever is left at once (Game.soak_owed_paid), out of sight. Not saved.
var soak_owed := 0
## The item carried overhead in the holding hand ("" = hands free). It is the rucksack's
## hand slot (Inventory "hand"): what the rucksack menu takes in hand is held up the same way.
var held: String:
	get:
		return inventory.id_at("hand", 0)
	set(value):
		inventory.slots.hand[0] = {} if value == "" else {"id": value, "n": 1}
## The baby is in the farmer's arms (the hold pose; BabyActions). Not saved: a game saved while
## holding loads with the baby back in the cradle, and every map change and new day lays the
## baby back too (the baby never leaves the farmhouse).
var baby_held := false
var shipped: Dictionary = {}    # item id -> how many were ever shipped
var shop_jobs: Dictionary = {}  # shop id -> {tool, level, ready (day number), slot}: a tool left for an upgrade
var house_built: Array[String] = []   # house extensions done (data/shops.json builds; the maps follow)
var house_job: Dictionary = {}        # the one being built: {build, shop, ready (day number), late?}
var kitchen_tools: Array[String] = [] # cooking tools owned (data/recipes.json tools; bought at the store)
## The story flag set to the extension's id while its builder is at work on the farm (from the
## morning after the order until it is done; sync_build_flag). Day plans (data/villagers),
## talk picks and map props (the lumber by the farmhouse) read it like any flag.
const BUILD_FLAG := "house_work"
const FARM_FLAG := "farm_work"   # also set while the job builds onto a farm building (data/shops.json builds jobs with "farm")
const CLINIC_VISITS := "clinic_visits"   # flag: how many times a knock-out woke the farmer away from home
const WAKE_FLAG := "clinic_wake"         # flag: just woke up there (triggers_clinic.json plays the doctor's line)
const FREE_FLAG := "clinic_free"         # flag: and the doctor let the fee go
var fishing := Fishing.new()       # the line: cast, wait, bite (rules in data/fish.json)
var fish_caught: Dictionary = {}   # fish id -> how many were caught this game (once-only fish)
var mine_deepest := 0              # the deepest mine floor reached (saved)
var mine_landings: Array[int] = [] # the landing floors reached, shallowest first (saved; data/mine.json "landings")
var mine_news := ""                # said on arriving at a landing reached for the first time
var dialogue_made: Dictionary = {} # dialogue id -> lines built in code (the rope lift's choice), for the TextBox
var _mine_start := 0               # the floor the next trip down starts at (the rope lift), 0 = floor 1
var forage_picked: Dictionary = {}   # map id -> {cell: true}, the wild spots picked today (data/forage.json)
var scion_picked := 0                # persimmons picked from Kiku's grown tree today (data/scion.json pick)
## The farmer's look chosen on a new game (FarmerLooks; looks only, saved). Setting it sets
## FarmerLooks.current, which the farmer's pictures are drawn from.
var farmer_look: Dictionary = {}:
	set(v):
		farmer_look = FarmerLooks.normalize(v)
		FarmerLooks.current = farmer_look
var first_day: Dictionary = {"values": {}, "field": {}}   # {values, field} measured when the run began (the record's look back)
var year_pages: Dictionary = {}    # year -> the village record's page written that New Year (Ending.page_of)

## The data tables loaded in _ready (not saved). SaveGame.check gives a scratch Game these.
const DATA_TABLES := ["crops", "weather_chances", "weather_fx", "wind_rules", "tools_data", "snow_rules", "body",
	"food_data", "foods", "hold_rules", "fish_data", "mine_data"]
var crops: Dictionary = {}
var weather_chances: Dictionary = {}
var weather_fx: Dictionary = {}    # look per weather: tint, falling particles, lightning
var wind_rules: Dictionary = {}    # data/wind.json: how strong the wind blows per weather look
var light_rules: Dictionary = {}   # data/light.json: the day / night sky and lit windows
var tools_data: Dictionary = {}    # data/tools.json: charge steps per tool
var snow_rules: Dictionary = {}    # how snow builds up and melts (data/snow_cover.json)
var body: Dictionary = {}          # fatigue, tired states, oversleeping, collapse (data/body.json)
var food_data: Dictionary = {}     # data/foods.json: food and drink, the stand's food stock
var ashiyu: Dictionary = {}   # data/ashiyu.json: the village footbath's soak
var baths: Dictionary = {}    # data/baths.json: the baths one gets into up to the shoulders (the sento's tub)
var foods: Dictionary = {}         # food id -> {name, price, stamina, fatigue, ...}
var hold_rules: Dictionary = {}    # throw reach, flight, what the bin and the pond do (data/hold.json)
var fish_data: Dictionary = {}     # data/fish.json: bites, fish per place / season / hour / weather
var mine_data: Dictionary = {}     # data/mine.json: floors, finds per depth / season, mine items
var rng := RandomNumberGenerator.new()
var farm: FarmGrid
## The greenhouse's beds (data/maps/greenhouse.json plots): a FarmGrid of their own under glass
## (FarmGrid.sheltered), empty until Hachiro builds it; saved as `greenhouse`.
var greenhouse: FarmGrid
const GREENHOUSE_MAP := "greenhouse"
var maps := MapManager.new()       # the map the farmer is on and where (saved)
var animals := Animals.new()       # the coop, the barn and the dog (data/animals.json, saved)
var animal_news: Array[String] = []   # what happened to the animals overnight, told in the coop
var build_news := ""                  # the builder stays away today (a storm), told outside
var help_news := ""                   # what the spouse did this morning (Marriage.help), told outside
var child_help_news := ""             # what the child did this morning (Child.help), told after it
var affection := Affection.new()   # how much each villager likes the farmer (saved)
var goals := Goals.new()           # Tome's first-week list: which goals are done (data/goals.json, saved)
var goals_on := true               # the list is checked and shown (off for plain --demo runs; `--goals` turns it on)
var _goal_wait := 1.0              # seconds to the next look at the list
## Seconds of free screen since the last text box closed (INF: none yet). A goal's note waits for
## Goals.note_quiet() of it, so it never cuts in between two talks with a villager (playtest
## 2026-11-13: pressing E at Nana again, the note opened in the gap and E ran on to Tome's line).
var _since_box := INF
var _accum := 0.0
var _shown_state := "fine"      # the tired state last told to the player


## The language's translation leaves the TranslationServer before the scripts go (Lang.release).
func _exit_tree() -> void:
	Lang.release()


func _ready() -> void:
	rng.randomize()
	crops = _load_json("res://data/crops.json")
	weather_chances = _load_json("res://data/weather.json")
	weather_fx = _load_json("res://data/weather_fx.json")
	wind_rules = _load_json("res://data/wind.json")
	tools_data = _load_json("res://data/tools.json")
	snow_rules = _load_json("res://data/snow_cover.json")
	body = _load_json("res://data/body.json")
	ashiyu = _load_json("res://data/ashiyu.json")
	baths = _load_json("res://data/baths.json")
	soak_cfg = ashiyu
	set_food_data(_load_json("res://data/foods.json"))
	hold_rules = _load_json("res://data/hold.json")
	fish_data = _load_json("res://data/fish.json")
	mine_data = _load_json("res://data/mine.json")
	settings = Settings.make()
	var err := settings.read()
	if err != "":
		push_warning(err + "; using the default settings")
	_setup_input()
	apply_settings()
	new_game()


## A fresh run: every value back to the start and a newly laid-out farm, so nothing from an
## earlier game in the same session is left over. New run state belongs in this list too.
func new_game() -> void:
	ending_open = false
	baby_held = false
	crawler_back()
	game_partner = ""
	scooping = false
	scoop_lifted = false
	race = null
	year = 1
	season = 0
	day = 1
	hour = 6
	minute = 0
	weather_today = "sunny"
	weather_yesterday = ""
	money = START_MONEY
	bin_total = 0
	max_stamina = 100
	stamina = max_stamina
	fatigue = 0
	work_fatigue_half = false
	eat_pose = ""
	eat_left = 0.0
	soak_owed = 0
	Companion.clear()
	_stand_up_now()
	soaked_today = false
	bathed_today = false
	bath_paid_today = false
	swing = {}
	charge_tool = ""
	_shown_state = "fine"
	water = WATER_MAX
	snow_cover = 0
	tool_index = 0
	seed_index = 0
	food_index = 0
	_accum = 0.0
	farm = FarmGrid.new(crops)
	farm.prop_blocks = farm_prop_blocks   # the farm map's solid story props (the lumber)
	farm.generate(rng)
	greenhouse = new_greenhouse()
	inventory = Inventory.starting(TOOLS)
	reset_tool_levels()
	flags = {}
	events_seen = {}
	event_running = false
	maps = MapManager.new()   # on the farm, in front of the house door
	shipped = {}
	shop_jobs = {}
	house_built = []
	house_job = {}
	kitchen_tools = []
	MapManager.set_built(house_built)
	MapManager.set_flags(flags)   # props gated by story flags (the bell, the store's sign)
	animals = Animals.new()
	animals.start()
	animals.built.assign(house_built)
	animal_news = []
	build_news = ""
	help_news = ""
	child_help_news = ""
	fishing = Fishing.new(fish_data)
	fish_caught = {}
	forage_picked = {}
	scion_picked = 0
	affection = Affection.new()
	goals = Goals.new()
	goals_on = not "--demo" in OS.get_cmdline_user_args()
	_goal_wait = 1.0   # the first look a second in, once the views are up
	_since_box = INF
	Villagers.reset_day()
	Whistles.reset()
	mine_deepest = 0
	mine_landings = []
	mine_news = ""
	_mine_start = 0
	year_pages = {}
	farmer_look = {}   # the default look; the title's look step sets the chosen one after this
	first_day = {"values": ending_values(), "field": field_counts()}   # before --demo digs the field
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--season="):   # `-- --demo --season=winter --mine=3`: day 1 of that season
			var s := SEASONS.find(arg.trim_prefix("--season="))
			if s < 0:
				push_warning("No season " + arg)
			else:
				season = s
		elif arg.begins_with("--look="):   # `-- --demo --look=style:2,hair:1,skin:3,clothes:4`: the farmer in that look
			farmer_look = FarmerLooks.from_flag(arg.trim_prefix("--look="))
		elif arg.begins_with("--day="):   # `-- --demo --day=7 --map=river`: that day of the season (7: the first Sunday)
			day = clampi(arg.trim_prefix("--day=").to_int(), 1, DAYS_PER_SEASON)
	weather_tomorrow = roll_weather(_tomorrow_season())
	var lift_after := false   # `--child=crawler:held`
	var scion_ago := -1   # `--scion=`: Kiku's persimmon planted this many days ago
	var snow_flag := -1   # `--snow=N`, wherever it stands among the flags: `--weather=` leaves the snow alone then
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--festival="):   # `-- --demo --festival=lantern_night`: its day, hours and place
			Festivals.start_at(self, arg.trim_prefix("--festival="))
		if arg == "--demo":
			_demo_field()
		elif arg.begins_with("--map="):   # `-- --demo --map=town` (or town@shrine): start on that spawn
			var want := arg.trim_prefix("--map=").split("@")
			var m := MapManager.data(want[0]) if MapManager.has(want[0]) else null
			var spot: Variant = m.spawns.get(want[1] if want.size() > 1 else "start") if m != null else null
			if m != null and want.size() > 1 and "," in want[1]:   # town@19,29: that cell, facing down
				spot = [Vector2i(int(want[1].get_slice(",", 0)), int(want[1].get_slice(",", 1))), Vector2i.DOWN]
			if spot == null:
				push_warning("No map spawn " + arg.trim_prefix("--map="))
			else:
				maps.place(m.id, spot[0], spot[1])
		elif arg.begins_with("--weather="):   # e.g. `-- --demo --weather=storm` for screenshots
			weather_today = arg.trim_prefix("--weather=")
			if snow_flag < 0:
				snow_cover = next_snow_cover(0, weather_look(weather_today, season_name()), season_name(), snow_rules)
		elif arg == "--footprints":   # e.g. `-- --demo --season=winter --snow=80 --footprints`: a trail behind the farmer and another walker's
			demo_footprints = true
		elif arg.begins_with("--wet="):   # e.g. `-- --demo --map=town --wet=1.0`: the wet look forced, 0..1 (still none indoors or under snow)
			WetRules.forced = clampf(float(arg.trim_prefix("--wet=")), 0.0, 1.0)
		elif arg.begins_with("--snow="):   # e.g. `-- --demo --season=winter --map=town --snow=80`: snow lying, 0..100
			snow_flag = clampi(int(arg.trim_prefix("--snow=")), 0, 100)
			snow_cover = snow_flag
		elif arg.begins_with("--time="):   # e.g. `-- --demo --map=town --time=14:30` (villagers by their plans)
			var t := EventTriggers.clock(arg.trim_prefix("--time="))
			if t < 0 or t >= 24 * 60:
				push_warning("No clock time " + arg)
			else:
				hour = t / 60
				minute = t % 60
		elif arg == "--eat" or arg == "--eat=drink":   # `-- --demo --eat`: mid-bite (or mid-sip), the pose kept going
			start_eat_pose(arg == "--eat=drink")
			eat_left = 1000.0
		elif arg.begins_with("--swing="):   # `-- --demo --swing=hoe` (can, sickle, axe, hammer, seeds): swinging it in place on repeat; `--swing=hoe:up` (down, left, right) facing that way
			var sw := arg.trim_prefix("--swing=").split(":")
			demo_swing = sw[0]
			demo_swing_facing = DEMO_FACINGS.get(sw[1] if sw.size() > 1 else "", Vector2i.ZERO)
		elif arg.begins_with("--charge="):   # `-- --demo --charge=hoe` (water, sickle, axe, hammer): the button held down, the wind-up and the pips shown; `--charge=hoe:up` (down, left, right) facing that way
			var ch := arg.trim_prefix("--charge=").split(":")
			demo_charge = ch[0]
			demo_charge_facing = DEMO_FACINGS.get(ch[1] if ch.size() > 1 else "", Vector2i.ZERO)
		elif arg.begins_with("--walk="):   # `-- --demo --walk=up` (down, left, right, or two joined: `down+right`; `:1.5` seconds, else for good): the move key held
			var wk := arg.trim_prefix("--walk=").split(":")
			demo_walk = Vector2.ZERO
			for part in wk[0].split("+"):   # `up+left` etc.: a grid diagonal, both keys held (the eight-way pictures)
				demo_walk += Vector2(DEMO_FACINGS.get(part, Vector2i.ZERO))
			demo_walk = demo_walk.normalized()
			demo_walk_left = float(wk[1]) if wk.size() > 1 else INF
		elif arg == "--soak" or arg.begins_with("--soak="):   # `-- --demo --map=town --soak` (after --map): sat at the footbath's north seat, the feet in the water; `--soak=1` its south seat; `--soak=down` sitting down
			for p in maps.current().props:
				if str(p.get("use", "")) == "soak" and (str(soak_config(p).get("day", "")) == "none") == (arg == "--soak=bench"):   # `--soak=bench`: sat on Kajika-yu's bench
					var spots := soak_spots(p, maps.current())
					if str(p.get("seats", "")) == "shore":   # a pool's shore: the spot nearest the spawn first
						var here := Vector2i((maps.pos / 16.0).floor())
						spots.sort_custom(func(a, b): return Vector2(a[0] - here).length() < Vector2(b[0] - here).length())
					soak_cfg = soak_config(p)
					var k := clampi(int(arg.get_slice("=", 1)) if "=" in arg and arg.get_slice("=", 1).is_valid_int() else 0, 0, spots.size() - 1)
					if arg == "--soak=down":   # `--soak=down`: sits down at the north seat from the first frame (the transition)
						soak(spots[0][0], spots[0][1])
					else:
						soaking_now = true
						soak_phase = "sit"
						soak_t = 1.0
						soak_at = spots[k][0]
						soak_facing = spots[k][1]
						soak_reach = maxf(shore_reach(maps.current(), soak_at, soak_facing), 0.0) if str(p.get("seats", "")) == "shore" else 0.0
						soak_entry = shore_entry(maps.current(), soak_at, soak_facing) if soak_reach > 0.0 else 0.0
						if arg == "--soak=up":   # `--soak=up`: sat, and getting up from the first frame (the way out)
							soak_phase = "up"
					break
		elif arg.begins_with("--together="):   # `-- --demo --map=house --built=room --flags=married_shino,spouse=shino --time=17:30 --together=shino` (after --map): the spouse walking with the farmer to the bath (Companion)
			go_bath_together.call_deferred(arg.trim_prefix("--together="))
		elif arg == "--towel":   # `-- --demo --map=sento_changing@change --towel` (after --map): wrapped in a bathing towel
			in_towel = true
		elif arg == "--tired":   # e.g. `-- --demo --tired` to see the exhausted farmer
			fatigue = int(body.get("states", {}).get("exhausted", {}).get("fatigue", 80))
			_shown_state = body_state()
		elif arg.begins_with("--shop="):   # `-- --demo --shop=general` (or general@build): at the counter (ShopScreen opens it)
			var s := shop(arg.trim_prefix("--shop=").get_slice("@", 0))
			var m := MapManager.data(s.map) if s != null and MapManager.has(s.map) else null
			var stall: Dictionary = Festivals.stall_of(s.id)[1] if s != null else {}
			if not stall.is_empty():   # `--festival=blossom_day --shop=stall:blossom_day`: in front of the stall
				maps.place(m.id, Vector2i(int(stall.cell[0]), int(stall.cell[1]) + 1), Vector2i.UP)
			elif m == null or not m.spawns.has("counter"):
				push_warning("No shop counter for " + arg)
			else:
				maps.place(m.id, m.spawns.counter[0], m.spawns.counter[1])
		elif arg.begins_with("--built="):   # e.g. `-- --demo --map=house --built=kitchen,room`: extensions done
			for b in arg.trim_prefix("--built=").split(","):
				_finish_build({"build": b, "shop": _builder_shop(b), "ready": 0})
		elif arg.begins_with("--building="):   # e.g. `-- --demo --building=kitchen`: ordered yesterday, Hachiro at work
			var b := arg.trim_prefix("--building=")
			var sid := _builder_shop(b)
			if sid == "" or has_built(b):
				push_warning("No extension to build for " + arg)
			else:
				house_job = {"build": b, "shop": sid, "ready": day_number() + int(shop(sid).builds[b].days) - 1}
				sync_build_flag()
		elif arg.begins_with("--flags="):   # e.g. `-- --demo --flags=hachiro_bell,sayo_sign=new`: story flags set
			for f in arg.trim_prefix("--flags=").split(",", false):
				flags[f.get_slice("=", 0)] = f.get_slice("=", 1) if "=" in f else true
		elif arg.begins_with("--scion="):   # `-- --demo --flags=kiku_scion=door --scion=tree`: Kiku's persimmon planted that stage's first day ago (or `--scion=N` days ago)
			var what := arg.trim_prefix("--scion=")
			var ago := what.to_int() if what.is_valid_int() else Scion.from_days(what)
			if ago < 0:
				push_warning("No such stage for " + arg)
			scion_ago = ago
		elif arg.begins_with("--hearts="):   # e.g. `-- --demo --hearts=4 --talk=tome`: everyone at the start of band 4
			var bands: Array = Affection.rules().get("bands", [0])
			var b := clampi(arg.trim_prefix("--hearts=").to_int(), 0, bands.size() - 1)
			for id in Villagers.all():
				affection.points[id] = int(bands[b])
		elif arg == "--cook":   # `-- --demo --cook`: at the kitchen corner (CookingScreen opens it)
			if not has_built("kitchen"):
				_finish_build({"build": "kitchen", "shop": _builder_shop("kitchen"), "ready": 0})
			var m := MapManager.data("house")
			maps.place(m.id, m.spawns.kitchen[0], m.spawns.kitchen[1])
			if "--demo" in OS.get_cmdline_user_args():
				_demo_kitchen()
		elif arg.begins_with("--goals"):   # `-- --demo --goals` (or --goals=plant,hello: those done already): the list on
			goals_on = true
			for id in arg.trim_prefix("--goals").trim_prefix("=").split(",", false):
				if Goals.goal(id).is_empty():
					push_warning("No goal " + id)
				elif not goals.is_done(id):
					goals.done.append(id)
		elif arg == "--hens-out":   # e.g. `-- --demo --map=farm@coop --hens-out`: the hens in the yard
			animals.outside = true
		elif arg == "--carrying":   # e.g. `-- --demo --map=barn --carrying`: a carrying cow and ewe beside the plain ones
			for kind in ["cow", "sheep"]:
				if animals.add(kind):
					animals.list.back().carrying = true
					animals.list.back().carry_days = 3
					animals.list.back().prod_days = int(animals.gives(animals.list.back()).every)   # the ewe in full wool
			animals.changed.emit()
		elif arg == "--old":   # e.g. `-- --demo --map=barn --old`: every grown animal old ("Kome (old)", its age on E)
			for beast in animals.list:
				if animals.is_adult(beast):
					beast.age = maxi(int(beast.age), int(animals.kind_rule(beast.kind).get("old_days", beast.age)))
			animals.dog.age = maxi(int(animals.dog.age), int(animals.dog_rule().get("old_days", 0)))   # the dog too
			animals.changed.emit()
		elif arg.begins_with("--silo="):   # e.g. `-- --demo --built=silo --map=farm@silo --silo=30` (or =30:4): that much grass in the pile (and fodder), held to the caps
			var stores := arg.trim_prefix("--silo=").split(":")
			var rule := animals.silo_rule()
			animals.silo = {"grass": clampi(stores[0].to_int(), 0, int(rule.get("grass_cap", 0))),
				"fodder": clampi(stores[1].to_int() if stores.size() > 1 else 0, 0, int(rule.get("fodder_cap", 0)))}
			if not animals.silo_built():
				push_warning("--silo: no silo built (add --built=silo before it)")
			animals.changed.emit()
		elif arg == "--barn-out":   # e.g. `-- --demo --map=farm@barn --barn-out`: cows and sheep grazing
			animals.state.barn.out = true
		elif arg == "--pause=shipped":   # `-- --demo --pause=shipped`: a few items in the shipped page already
			shipped = {"turnip": 14, "potato": 6, "corn": 2, "egg": 9, "milk_good": 3, "fish:funa": 4, "mine:satetsu": 5, "wild:warabi": 7, "food:onigiri": 2}
		elif arg == "--pause=fishlog":   # `-- --demo --pause=fishlog`: a few catches in the log already
			fish_caught = {"funa": 12, "koi": 1, "ayu": 3, "yamame": 2, "ugui": 7, "moon_koi": 1}
		elif arg == "--cord":   # e.g. `-- --demo --map=barn --cord`: the musubi cord overhead, the barn's grown animals happy enough to take it, the farmer below the first
			held = animals.breed_item()
			for beast in animals.list:
				beast.happy = maxi(int(beast.happy), int(animals.breeding().get("happy_min", 0)))
			var cows := animals.in_home("barn")
			if maps.current().id == "barn" and not cows.is_empty():   # stand below the first one, facing her
				maps.place("barn", animals.spot(cows[0]) + Vector2i.DOWN, Vector2i.UP)
		elif arg == "--full":   # e.g. `-- --demo --built=coop_wing --map=coop --full`: the coop and the barn filled to their places
			while animals.add("chicken"):
				pass
			var kinds := ["cow", "sheep"]
			var k := 0
			while animals.add(kinds[k % 2]):
				k += 1
			animals.fill_feed_box()
			animals.fill_feed_box("barn")
		elif arg == "--dog-held":   # e.g. `-- --demo --dog-held` (add `--old` for the old dog): the dog in the farmer's arms
			animals.dog_lift()
		elif arg == "--hold":   # e.g. `-- --demo --hold`: a turnip overhead, a potato in front of the bin
			held = "turnip"
			farm.place_item(Vector2i(8, 4), "potato")
		elif arg.begins_with("--fishing"):   # `-- --demo --fishing` (or =wait, =river, =river:wait): the line in the farm pond (or the river), a fish biting
			var opts := arg.trim_prefix("--fishing").trim_prefix("=").split(":")
			if "river" in opts:
				var m := MapManager.data("river")
				maps.place(m.id, m.spawns.shore[0], m.spawns.shore[1])
				fishing.cast(m.id, m.spawns.shore[0] + m.spawns.shore[1])
			else:
				maps.place(MapManager.FARM, Vector2i(24, 3), Vector2i.RIGHT)
				fishing.cast(MapManager.FARM, Vector2i(25, 3))
			for i in inventory.size("tools"):
				if inventory.id_at("tools", i) == "rod":
					tool_index = i
			if not "wait" in opts:
				fishing.state = "bite"
				fishing.time = -60.0   # the bite waits for the screenshot
		elif arg.begins_with("--contest="):   # `-- --demo --festival=blossom_day --contest=potato`: at the judges' table with it
			var fid := festival_today()
			var c := Festivals.contest(fid)
			var what := arg.trim_prefix("--contest=").get_slice(":", 0)
			var g := Festivals.game(fid)
			if not g.is_empty() and what == g.id:   # `--festival=years_turn --contest=mochi`: at the mortar, the game on (`lantern_night --contest=scoop`: at the goldfish tub)
				# A fishing race starts below its flag facing the water to the right (`--contest=fishing`).
				maps.place(Festivals.get_festival(fid).map, Vector2i(int(g.cell[0]), int(g.cell[1]) + 1),
					Vector2i.RIGHT if g.kind == "fishing" else Vector2i.UP)
			elif c.is_empty():
				push_warning("No contest today for " + arg)
			else:
				held = what
				maps.place(Festivals.get_festival(fid).map, Vector2i(int(c.table[0]), int(c.table[1]) + 1), Vector2i.UP)
		elif arg.begins_with("--landings="):   # `-- --demo --map=mine@cave --landings=5,10 --lift`: those landings reached
			for d in arg.trim_prefix("--landings=").split(",", false):
				_reach_landing(d.to_int())
				mine_deepest = maxi(mine_deepest, d.to_int())
			mine_news = ""
		elif arg.begins_with("--mine="):   # `-- --demo --mine=5`: at the ladder of a fresh floor 5
			var m := MapManager.data(mine_map("floor_map"))
			maps.place(m.id, m.spawns.start[0], m.spawns.start[1])
			maps.mine_floor = new_mine_floor(maxi(arg.trim_prefix("--mine=").to_int(), 1))
		elif arg == "--baby" or arg == "--baby=held":   # `-- --demo --map=house --built=room --flags=married_sayo,spouse=sayo --baby`: born today, in the cradle (=held: in the arms)
			_demo_baby(arg == "--baby=held")
		elif arg.begins_with("--child="):   # `-- --demo --map=house --built=room --flags=married_sayo,spouse=sayo --child=toddler`: the little one at that stage (`--child=crawler:held`: the crawler in the arms)
			var what := arg.trim_prefix("--child=").split(":")
			_demo_child(what[0])
			lift_after = what.size() > 1 and what[1] == "held"
	Child.sync_stage(flags, day_number())   # `--flags=` may have set a birth
	if scion_ago >= 0:   # after every flag, `--season` and `--day`, so the age is the one asked for
		if not Scion.planted(flags):
			flags[Scion.FLAG] = "door"
		flags[Scion.day_flag()] = day_number() - scion_ago
	Scion.record(flags, day_number())   # `--flags=kiku_scion=door` alone: planted today
	if lift_after:   # after every flag, so `--time` and `--map` have put the crawler where the plan says
		_demo_lift_crawler()
	# `--map=mine_floor` alone: the first floor.
	if maps.id == mine_map("floor_map") and maps.mine_floor == null:
		maps.mine_floor = new_mine_floor(1)


## `--baby`: a child born today to the spouse of the `--flags` (Sayo when none is set), named
## their first name unless `--flags=child_name=...` named it; the farmer stands below the
## cradle in the second room facing it; `held`: the baby lifted out.
func _demo_baby(held_up: bool) -> void:
	if Marriage.spouse(flags) == "":
		flags["spouse"] = "sayo"
		flags["married_sayo"] = true
	var who := Marriage.spouse(flags)
	var list := Child.names(who) if not Child.names(who).is_empty() else Child.names("sayo")
	var name := Child.child_name(flags)
	if not name in list:
		name = str(list[0])
	Child.tell_news(flags, day_number())
	Child.give_birth(flags, day_number(), name)
	Child.sync_stage(flags, day_number())
	var p := cradle_prop("house")
	if p.is_empty():
		push_warning("--baby: no cradle without the second room (--built=room)")
		return
	maps.place("house", Vector2i(p.cell) + Vector2i.DOWN, Vector2i.UP)
	if held_up:
		lift_baby()


## `--child=crawler:held`: the farmer stands beside the crawler (below, else the first free
## side), facing them, and lifts them into the arms.
func _demo_lift_crawler() -> void:
	var w := Villagers.where(Child.ID, day_minutes(), trigger_state(Vector2i.ZERO))
	if w.is_empty() or not Child.liftable(str(flags.get(Child.STAGE, ""))) or not MapManager.has(str(w.get("map", ""))):
		push_warning("--child=<stage>:held: only a crawler in the house can be held (--built=room, a time they are up)")
		return
	var c := Vector2i(w.pos.floor())
	maps.place(str(w.map), c + Vector2i.DOWN, Vector2i.UP)
	for d in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
		maps.place(str(w.map), c + d, -d)
		if crawler_spot_free(c + d):
			break
	if not lift_crawler(c):
		push_warning("--child=crawler:held: the crawler could not be lifted")


## `--child=<crawler|toddler|child>`: a child born to the spouse of the `--flags` (Sayo when
## none is set) just as many days ago as that stage starts (data/child.json stages), named as
## `--baby` names them. A stage older than the calendar so far moves the year on (to year 2),
## so the birth day is a day of the game.
func _demo_child(stage: String) -> void:
	var from := -1
	for s in Child.data().get("stages", []):
		if str(s.get("id", "")) == stage:
			from = int(s.get("from", 0))
	if from < 0 or not stage in Child.FIGURE_STAGES:
		push_warning("--child: one of %s" % [Child.FIGURE_STAGES])
		return
	if Marriage.spouse(flags) == "":
		flags["spouse"] = "sayo"
		flags["married_sayo"] = true
	while day_number() < from:
		year += 1
	var list := Child.names(Marriage.spouse(flags)) if not Child.names(Marriage.spouse(flags)).is_empty() else Child.names("sayo")
	var name := Child.child_name(flags)
	if not name in list:
		name = str(list[0])
	Child.tell_news(flags, day_number() - from)
	Child.give_birth(flags, day_number() - from, name)
	Child.sync_stage(flags, day_number())


## The demo field's three crops per season (winter, with no field crops, shows spring's).
const DEMO_CROPS := {"spring": ["turnip", "potato", "cucumber"], "summer": ["tomato", "corn", "rice"],
	"fall": ["pumpkin", "rice", "daikon"], "winter": ["turnip", "potato", "cucumber"]}


## `-- --demo`: 10:00 with a few sown, growing and ripe plots by the house, for screenshots
## (`--season=fall` sows that season's crops; the third, ripe, is rice in summer and daikon in fall).
## The greenhouse's beds for `--demo` (seen with `--map=greenhouse`, any season): every bed hoed,
## each row two crops of different seasons, growing along the row to ripe at its end, every
## other bed watered.
func _demo_greenhouse() -> void:
	var rows := [["turnip", "cucumber"], ["tomato", "corn"], ["pumpkin", "eggplant"], ["daikon", "potato"]]
	for y in greenhouse.h:
		for x in greenhouse.w:
			var c := Vector2i(x, y)
			greenhouse.till(c)
			var d := greenhouse.cell(c)
			var half := greenhouse.w / 2
			d.crop = rows[y % rows.size()][int(x >= half)]
			d.stage = mini(x % half + 1, greenhouse.ripe_stage(d.crop))
			d.wet = (x + y) % 2 == 0
	greenhouse.cells_changed.emit()


## `--crops=tomato,eggplant[:stage]` (`-- --demo --crops=...`): the crops listed, in a row along the
## demo plot's top row (row 5, in equal runs), each grown to its stage (`ripe` when none is given).
## Placed straight on the cells, so a crop out of its season (eggplant is fall's) can still be framed.
static func demo_crops_of(args: PackedStringArray) -> Array:
	var out := []
	for arg in args:
		if arg.begins_with("--crops="):
			for item in arg.trim_prefix("--crops=").split(",", false):
				var parts := item.split(":")
				out.append([parts[0], parts[1] if parts.size() > 1 else "ripe"])
	return out


func _demo_crops() -> void:
	var want := demo_crops_of(OS.get_cmdline_user_args())
	if want.is_empty():
		return
	var n := want.size()
	for i in n:
		var id: String = want[i][0]
		if not crops.has(id):
			push_warning("No crop " + id + " for --crops")
			continue
		var first := 2 + i * 9 / n
		var last := 2 + (i + 1) * 9 / n - 1
		var ripe: int = farm.ripe_stage(id)
		var stage: int = ripe if want[i][1] == "ripe" else clampi(int(want[i][1]), 0, ripe)
		for x in range(first, last + 1):
			var d := farm.cell(Vector2i(x, 5))
			farm.till(Vector2i(x, 5))
			d.obj = FarmGrid.Obj.NONE
			d.crop = id
			d.stage = stage
			d.days = 0
			d.wet = x % 2 == 0


func _demo_field() -> void:
	hour = 10
	for y in range(5, 8):
		for x in range(2, 11):
			var c := Vector2i(x, y)
			farm.cell(c).obj = FarmGrid.Obj.NONE
			farm.till(c)
	var sown: Array = DEMO_CROPS[season_name()]
	for i in 3:
		farm.sow(Vector2i(3 + i * 3, 6), sown[i], crops[sown[i]].seasons[0])
	for y in range(5, 8):
		for x in range(2, 11):
			var d := farm.cell(Vector2i(x, y))
			d.stage = mini((x - 2) / 3 + 1, farm.ripe_stage(d.crop))
			d.wet = x % 2 == 0
	farm.cell(Vector2i(5, 8)).obj = FarmGrid.Obj.ROCK
	farm.cell(Vector2i(7, 8)).obj = FarmGrid.Obj.STUMP
	farm.cell(Vector2i(9, 8)).obj = FarmGrid.Obj.WEED
	add_item("food:onigiri", 2)
	add_item("food:green_tea", 1)
	_demo_crops()
	farm.cells_changed.emit()
	_demo_greenhouse()
	# Something to see in the rucksack and the chest (`-- --demo --rucksack`).
	inventory.add("turnip", 6)
	inventory.add("potato", 3)
	inventory.add("seeds:cucumber", 4)
	inventory.add("cucumber", 12, ["chest"])
	inventory.add("seeds:turnip", 5, ["chest"])
	# The coop with a chick, eggs in the nests and the feed box filled (`-- --demo --map=coop`).
	animals.add("chicken", true)
	animals.eggs.assign(["egg", "egg_good"])
	animals.fill_feed_box()
	# The barn with a cow ready to milk, a calf and a sheep in full wool (`-- --demo --map=barn`).
	for kind in ["cow", "sheep"]:
		animals.add(kind)
		animals.list.back().prod_days = int(animals.gives(animals.list.back()).every)
		animals.list.back().happy = 60
	animals.add("cow", true)
	animals.fill_feed_box("barn")
	animals.dog.affection = int(animals.dog_rule().get("follow_affection", 0))   # follows the farmer


## `-- --demo --cook`: eggs, a fish and vegetables to cook with (the chest when the rucksack is
## full), one recipe learned and one of its two tools (so the screen shows a tool missing).
func _demo_kitchen() -> void:
	for id in ["egg", "egg", "fish:funa", "carrot", "onion"]:
		inventory.add(id, 1, ["bag", "chest"])
	flags[Cooking.flag("turnip_stew")] = true
	if not "knife" in kitchen_tools:
		kitchen_tools.append("knife")


func _process(delta: float) -> void:
	_wade_idle += delta   # game time, so a Movie Maker run's slow frames hold it as play does
	if eating() and not paused():
		_eat_step(delta)
	if soak_phase != "" and not paused():
		_soak_step(delta)
	if Companion.id != "" and not paused():   # the spouse walking with the farmer to the bath and home
		Companion.track(maps.id, maps.pos / 16.0, day_minutes(), trigger_state(Vector2i.ZERO), soaking_now and soak_phase != "up")
		if Companion.say != "" and not dialogue_open:   # getting out with the farmer, home again
			var line := Companion.say
			Companion.say = ""
			talk(Talk.dialogue_id(Companion.id), line)
	FarmerLooks.towel = wearing_towel()   # the farmer's pictures in the towel (FarmerLooks.cache_key)
	if swinging() and not paused():
		swing_step(delta)
	if race != null and not paused():
		_race_step(delta)
	if fishing.active() and not paused():
		var chance := Fishing.bite_chance(fish_data, hour, weather_look(weather_today, season_name())) * rod_bite_factor()
		var ev := fishing.step(delta, chance, rng)
		if ev != "":
			fishing_event.emit(ev)
	if not paused():
		_since_box += delta
	# The list is looked at only while a view listens (the HUD), so a goal is never told to nobody.
	if goals_on and clock_running and not paused() and not message.get_connections().is_empty():
		_goal_wait -= delta
		if _goal_wait <= 0.0:
			_goal_wait = 0.25
			check_goals()
	if not ticking():
		return
	if not soaking_now:   # sat in a soak the farmer is in the water, not on the tiles before it: no one waits for them (the user saw bathers stand ten seconds by the tub)
		Villagers.bump(maps.id, day_minutes(), delta / SECONDS_PER_MINUTE, maps.pos / 16.0, trigger_state(Vector2i.ZERO))
	Villagers.give_way(maps.id, day_minutes(), trigger_state(Vector2i.ZERO), maps.pos / 16.0, Vector2(maps.facing),
		farmer_passing, delta, func(c: Vector2i) -> bool: return not maps.is_solid(c, farm))   # a villager steps aside for the farmer slipping past
	_accum += delta
	while _accum >= SECONDS_PER_MINUTE:
		_accum -= SECONDS_PER_MINUTE
		_tick_minute()


func _tick_minute() -> void:
	if soak_owed > 0:
		soak_owed -= 1   # one of the bath's minutes had
	minute += 1
	if minute == 60:
		minute = 0
		hour = (hour + 1) % 24
		animals.hour_passed(weather_today)
		if hour == PAYOUT_HOUR:
			pay_bin()
		elif hour == PASS_OUT_HOUR:
			pass_out()
		else:
			add_fatigue(int(body.get("awake_late", {}).get(str(hour), 0)))
	check_body()
	minute_passed.emit()
	changed.emit()


# --- pausing ----------------------------------------------------------------

## A menu opens: the clock stops and the farmer stands still until every menu is closed.
## Menus nest (a menu on top of another), so each open is one count and each close one less.
func pause() -> void:
	_pauses += 1


func unpause() -> void:
	_pauses = maxi(_pauses - 1, 0)


func paused() -> bool:
	return _pauses > 0 or dialogue_open or event_running


## Does time pass now (not on the title screen, no menu open, not inside a building)?
## Indoors only the clock stands (not on a map with `clock`, the sento's, nor while sat in a soak that
## owes minutes); the farmer still walks (paused() is for menus).
## The clock also holds through a fishing race, so all its bites come at the same hour.
func ticking() -> bool:
	return clock_running and not paused() and (not indoors() or maps.current().clock or soak_clock()) and race == null


## Does the clock run indoors now: sat in a bath that still owes minutes of its hour (soak_owed)?
func soak_clock() -> bool:
	return soaking_now and soak_phase == "sit" and soak_owed > 0


# --- maps -------------------------------------------------------------------

## DESIGN: time stops in every building, so talking and shopping never race the clock.
func indoors() -> bool:
	var m := maps.current()
	return m != null and m.indoor


## Under a roof (a building, the mine): no rain or snow falls here.
func sheltered() -> bool:
	var m := maps.current()
	return m != null and m.sheltered


## Moves the farmer to `map_id` at `cell` facing `face`; the views fade and rebuild, then
## call map_arrived(). An obstacle that grew on a farm arrival cell is pushed aside.
func go_to_map(map_id: String, cell: Vector2i, face: Vector2i) -> bool:
	if not MapManager.has(map_id) or MapManager.data(map_id) == null:
		return false
	# Down the mine: the cave mouth leads to floor 1 (or the rope lift's landing, mine_go_down),
	# a floor's hole to the next one, fresh each time.
	var depth := 0
	if map_id == mine_map("floor_map"):
		depth = maps.mine_floor.depth + 1 if maps.mine_floor != null else maxi(_mine_start, 1)
	_mine_start = 0
	finish_swing()   # a swing still in the air lands on the map it was swung on, before leaving it
	charge_tool = ""
	baby_held = false   # the baby stays in the farmhouse: back in the cradle (doors wait, BabyActions)
	crawler_back()   # the crawler too: back to the plan's place (doors wait while held)
	maps.place(map_id, cell, face)
	maps.mine_floor = new_mine_floor(depth) if depth > 0 else null
	fishing.stop()
	soak_owed_paid()   # the bath's hour is had all the same, out of sight
	_stand_up_now()   # up from the footbath
	if maps.current().towel == "always":   # the bath: only ever in a towel (a debug start too)
		in_towel = true
	elif maps.current().towel == "":   # out of the bath's maps: dressed
		in_towel = false
	if race != null:   # walked off in the middle: the race ends with the creel as it is
		_end_race()
	if maps.on_farm() and farm.in_bounds(cell) and farm.cell(cell).obj != FarmGrid.Obj.NONE:
		farm.cell(cell).obj = FarmGrid.Obj.NONE
		farm.cells_changed.emit()
	map_changed.emit(map_id)
	return true


## Through a door: to its map, or only its message when it leads nowhere yet. A shop's door
## stays shut outside its hours, a home's outside its `hours`, and says so.
func use_door(door: Dictionary) -> void:
	if door.get("to", "") == "":
		message.emit(door.message)
		return
	var s := shop(door.get("shop", ""))
	if s != null and _shop_shut(s):
		return
	var fee := shop(door.get("fee", ""))   # the sento's noren into its changing room: paid at the counter first
	if fee != null and (_shop_shut(fee) or not entry_paid(fee)):
		return
	if door.get("towel", false) and not in_towel:   # the bath's door: undressed first
		message.emit(str(baths.get("changing", {}).get("need_towel", "")))
		return
	if door.get("dressed", false) and in_towel:   # the lobby's: dressed first
		message.emit(str(baths.get("changing", {}).get("dress_first", "")))
		return
	if not door_unlocked(door):   # a way not yet made (the gorge path before Kajika-yu is built)
		message.emit(str(door.get("locked", "")))
		return
	if not MapData.door_open(door, day_minutes()):
		message.emit(door.closed)
		return
	# The cave mouth, once a landing is reached: the ladder or the rope lift (a text box asks).
	if door.to == mine_map("floor_map") and maps.id == mine_map("entrance_map") and not mine_landings.is_empty():
		ask_mine_lift()
		return
	go_to_map(door.to, door.spawn, door.facing)


## Is door `door` open by the story: no `needs` flag, or that flag set (MapData doors).
func door_unlocked(door: Dictionary) -> bool:
	var need := str(door.get("needs", ""))
	return need == "" or EventRunner.is_set(flags, need)


## The view finished the change: the farmer is on the map and can see it.
func map_arrived() -> void:
	map_entered.emit(maps.id)
	if maps.mine_floor != null:
		if maps.mine_floor.frozen:
			message.emit("Mine floor %d, %s" % [maps.mine_floor.depth, str(mine_data.get("winter", {}).get("name", "frozen"))])
		else:
			message.emit("Mine floor %d" % maps.mine_floor.depth)
		if mine_news != "":
			message.emit(mine_news)
			mine_news = ""
	# The night's animal news waits for the farmer to look in on them.
	if animals.home_on_map(maps.id) != "" and not animal_news.is_empty():
		message.emit(Lang.join(animal_news))
		animal_news.clear()
	if (build_news != "" or help_news != "" or child_help_news != "") and maps.id != MapManager.HOME:
		message.emit(Lang.join([help_news, child_help_news, build_news].filter(func(t): return t != "")))
		build_news = ""
		help_news = ""
		child_help_news = ""


## A new day starts at home: in the house, by the futon.
func go_home() -> void:
	go_to_spawn(MapManager.HOME, "home")


## To spawn `spawn` of map `map_id` (its `start` when it has no such spawn).
func go_to_spawn(map_id: String, spawn: String) -> void:
	var spawns: Dictionary = MapManager.data(map_id).spawns
	var spot: Array = spawns.get(spawn, spawns.start)
	go_to_map(map_id, spot[0], spot[1])


# --- settings ---------------------------------------------------------------

## Puts the settings into effect (on start and the moment one changes in the menu); views
## that draw something a setting changes listen to settings_changed. `-- --no-flashes`
## always wins over the file, and `-- --ui=<size>` over the UI size.
func apply_settings(args := OS.get_cmdline_user_args()) -> void:
	if settings == null:
		return
	flashes_enabled = bool(settings.value("flashes")) and not "--no-flashes" in args
	text_speed = float(settings.option_value("text_speed"))
	always_run = bool(settings.value("always_run"))
	hud_visible = bool(settings.value("hud")) and not "--no-hud" in args   # `--no-hud`: a screenshot run without it
	key_hints = bool(settings.value("hints"))
	pad_style_setting = str(settings.value("pad_style"))
	Controls.style_now = pad_style()
	ui_scale = float(settings.option_value("ui_scale"))
	for arg in args:   # `-- --ui=150%`: a UI size for this run (screenshots), not saved
		if arg.begins_with("--ui="):
			ui_scale = float(settings.spec.ui_scale.get("values", {}).get(arg.trim_prefix("--ui="), ui_scale))
	var lang := str(settings.value("language"))
	for arg in args:   # `-- --lang=th`: a language for this run (screenshots), not saved
		if arg.begins_with("--lang="):
			lang = arg.trim_prefix("--lang=")
	Lang.set_language(lang)
	max_fps = int(settings.option_value("fps"))
	Engine.max_fps = max_fps
	_apply_window(str(settings.value("display")), str(settings.option_value("window")))
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.value("vsync") else DisplayServer.VSYNC_DISABLED)
	settings_changed.emit()


const DISPLAY_MODES := {
	"fullscreen": DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
	"borderless": DisplayServer.WINDOW_MODE_FULLSCREEN,   # Godot's "full screen" is a borderless window
}


## Full screen, a borderless window over the screen, or a window sized as a whole multiple
## of the 480 x 270 picture (the biggest that fits on the screen, at least 1x).
func _apply_window(display: String, scale: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var base := Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	var hide := too_big_windows(settings.spec.get("window", {}).get("options", []), base, screen.size)
	if hide != settings.hidden.get("window", []):
		settings.hidden["window"] = hide
		scale = str(settings.option_value("window"))   # a saved size that no longer fits: the biggest that does
	if DISPLAY_MODES.has(display):
		if DisplayServer.window_get_mode() != DISPLAY_MODES[display]:
			DisplayServer.window_set_mode(DISPLAY_MODES[display])
		return
	var n := window_scale(scale.trim_suffix("x").to_int(), base, screen.size)
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var size := base * n
	if DisplayServer.window_get_size() == size:
		return
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)


## The window size options ("2x", "3x", ...) that don't fit on `screen`: the menu leaves them
## out. 1x always fits, so at least the smallest option stays.
static func too_big_windows(options: Array, base: Vector2i, screen: Vector2i) -> Array:
	var out := []
	for o in options:
		var n := str(o).trim_suffix("x").to_int()
		if n > 1 and window_scale(n, base, screen) < n and o != options[0]:
			out.append(o)
	return out


## The window scale to use: `wanted`, less while base x scale is bigger than the screen.
static func window_scale(wanted: int, base: Vector2i, screen: Vector2i) -> int:
	var n := maxi(wanted, 1)
	while n > 1 and (base.x * n > screen.x or base.y * n > screen.y):
		n -= 1
	return n


# --- calendar and weather ---------------------------------------------------

func season_name() -> String:
	return SEASONS[season]


func date_text() -> String:
	return "%s %d, Year %d" % [SEASON_NAMES[season_name()], day, year]


func time_text() -> String:
	return "%02d:%02d" % [hour, minute]


## The clock as a minute of the game day (6:00 = 360, 1:30 at night = 1530) with the part
## of the minute that has passed, so villagers (Villagers.on_map) walk smoothly between ticks.
func day_minutes() -> float:
	return DayPlan.day_minute(hour, minute) + _accum / SECONDS_PER_MINUTE


## Today's weekday ("mon" .. "sun").
func weekday() -> String:
	return WEEKDAYS[day_number() % WEEKDAYS.size()]


## Days since the first morning (0 on spring 1, year 1); shop jobs count in these.
func day_number() -> int:
	return ((year - 1) * SEASONS.size() + season) * DAYS_PER_SEASON + day - 1


## The date of a day number, as date_text() writes it.
func date_of(n: int) -> String:
	return "%s, Year %d" % [short_date_of(n), n / (DAYS_PER_SEASON * SEASONS.size()) + 1]


## A day number's season and day only ("Spring 14"), as the village record names a wedding.
func short_date_of(n: int) -> String:
	var d := posmod(n, DAYS_PER_SEASON) + 1
	var s := posmod(n / DAYS_PER_SEASON, SEASONS.size())
	return String(SHORT_DATES[SEASONS[s]]) % d


## Day / night light (data/light.json "sky"): minute of the day -> colour, linear in between,
## times the weather tint.
func light_color() -> Color:
	return sky_at(hour * 60 + minute, light_data().get("sky", [])) * Color(weather_style().get("tint", "ffffff"))


## The clock's daylight the 3D scene itself is lit by (DayLight): data/light.json "sky" now
## outdoors when "mode" is "lit", else white (all of light_color on the screen tint, as rooms and
## mine floors always are).
func day_light(inside := false) -> Color:
	if inside or not DayLight.lit(light_data()):
		return Color.WHITE
	return sky_at(hour * 60 + minute, light_data().get("sky", []))


## The outdoor sky behind the land now (data/light.json "background"): the clock's colour,
## greyed under cloud and darkened by the weather tint (sky_view).
func sky_color() -> Color:
	return sky_view(hour * 60 + minute, light_data().get("background", {}), weather_style())


## The 3D view's clear colour: the outdoor sky, or the room's / mine's own background indoors,
## where the sky never shows (its map data).
func sky_background(inside: bool, map_background: Color) -> Color:
	return map_background if inside else sky_color()


## The sky at minute `m` under a weather style (a weather_fx.json entry): the keys of `rules`
## (sky_at), greyed by how clouded the style is (1 - its "sun", times "cloud_grey"), then
## times its "tint".
static func sky_view(m: int, rules: Dictionary, style: Dictionary) -> Color:
	var c := sky_at(m, rules.get("keys", []))
	var cloud := (1.0 - clampf(float(style.get("sun", 1.0)), 0.0, 1.0)) * float(rules.get("cloud_grey", 0.0))
	var lum := c.get_luminance()
	c = c.lerp(Color(lum, lum, lum), cloud)
	return c * Color(str(style.get("tint", "ffffff")))


## data/light.json, read the first time it is needed (tests make a Game without _ready).
func light_data() -> Dictionary:
	if light_rules.is_empty():
		light_rules = _load_json("res://data/light.json")
	return light_rules


## The sky's colour at minute `m` of the day from [[minute, colour], ...] keys, linear in
## between (white with no keys).
static func sky_at(m: int, keys: Array) -> Color:
	for i in range(1, keys.size()):
		if m <= int(keys[i][0]):
			var a: Array = keys[i - 1]
			var b: Array = keys[i]
			var t := float(m - int(a[0])) / maxf(float(int(b[0]) - int(a[0])), 1.0)
			return Color(str(a[1])).lerp(Color(str(b[1])), clampf(t, 0.0, 1.0))
	return Color(str(keys[-1][1])) if not keys.is_empty() else Color.WHITE


## The sun outdoors now (data/light.json "sun"): {elevation, yaw (degrees, the light's
## rotation), color, energy}. Under a clouded sky (weather_fx.json "sun" below 1) its colour
## goes back to the plain one, so a rainy evening is not golden. Rooms and mine floors
## (`inside`) keep the plain fixed sun they always had.
func sun_light(inside := false) -> Dictionary:
	var rules: Dictionary = light_data().get("sun", {})
	var plain := sun_plain(rules)
	if inside:
		return plain
	var s := sun_at(hour * 60 + minute, rules.get("keys", []), plain)
	s.color = (plain.color as Color).lerp(s.color, clampf(float(weather_style().get("sun", 1.0)), 0.0, 1.0))
	return s


## The plain sun of rooms and mine floors, also the night's (data/light.json "sun" "plain":
## [elevation, yaw, colour, energy]).
static func sun_plain(rules: Dictionary) -> Dictionary:
	var p: Array = rules.get("plain", [48.0, -40.0, "ffedcc", 0.7])
	return {"elevation": float(p[0]), "yaw": float(p[1]), "color": Color(str(p[2])), "energy": float(p[3])}


## The sun at minute `m` of the day from [[minute, elevation, yaw, colour, energy], ...] keys,
## each linear in between (held past the ends); `plain` with no keys.
static func sun_at(m: int, keys: Array, plain := {}) -> Dictionary:
	if keys.is_empty():
		return plain.duplicate() if not plain.is_empty() else sun_plain({})
	var a: Array = keys[-1]
	var b: Array = keys[-1]
	var t := 0.0
	if m <= int(keys[0][0]):
		a = keys[0]
		b = keys[0]
	else:
		for i in range(1, keys.size()):
			if m <= int(keys[i][0]):
				a = keys[i - 1]
				b = keys[i]
				t = clampf(float(m - int(a[0])) / maxf(float(int(b[0]) - int(a[0])), 1.0), 0.0, 1.0)
				break
	return {
		"elevation": lerpf(float(a[1]), float(b[1]), t),
		"yaw": lerpf(float(a[2]), float(b[2]), t),
		"color": Color(str(a[3])).lerp(Color(str(b[3])), t),
		"energy": lerpf(float(a[4]), float(b[4]), t),
	}


## Which way a sun_light pose shines (unit vector, world space): the DirectionalLight3D's
## -Z turned by rotation (-elevation, yaw, 0).
static func sun_direction(s: Dictionary) -> Vector3:
	return Basis.from_euler(Vector3(deg_to_rad(-float(s.elevation)), deg_to_rad(float(s.yaw)), 0.0)) * Vector3.FORWARD


## How brightly lit house windows glow now, 0..1 (data/light.json "windows").
func window_light() -> float:
	return window_glow(light_color(), hour * 60 + minute, light_data().get("windows", {}))


## Window glow for the outdoor `light` at minute `m`: rises with the dark (1 - luminance from
## dark_from to dark_full), and only in the lit hours ([from, to) minutes).
static func window_glow(light: Color, m: int, rules: Dictionary) -> float:
	var lit := false
	for h in rules.get("hours", []):
		lit = lit or (m >= int(h[0]) and m < int(h[1]))
	if not lit:
		return 0.0
	var from := float(rules.get("dark_from", 0.25))
	var full := float(rules.get("dark_full", 0.6))
	return clampf((1.0 - light.get_luminance() - from) / maxf(full - from, 0.01), 0.0, 1.0)


## The current map's own shade under a wood's canopy (MapData.shade `tint`): what the views'
## day / night tint is multiplied by there (white elsewhere and down the mine).
func shade_tint() -> Color:
	var m := maps.current() if maps != null else null
	if m == null or maps.mine_floor != null or m.shade.is_empty():
		return Color.WHITE
	return Color(str(m.shade.get("tint", "ffffff")))


## The sun's share of its light on the current map (MapData.shade `sun`, 1 under open sky; up to
## 1.5 to lift a clearing the canopy's tint and dapples darken: Kajika-yu, the user wanted it brighter).
func shade_sun() -> float:
	var m := maps.current() if maps != null else null
	return clampf(float(m.shade.get("sun", 1.0)), 0.0, 1.5) if m != null else 1.0


## How strong the sun's shadows are outdoors, 0..1: full by day, fading out as the daylight
## dims (dusk, night) and gone under a clouded sky (data/weather_fx.json "sun", 1 if left out).
func sun_shadow() -> float:
	var day := clampf((light_color().get_luminance() - 0.6) / 0.35, 0.0, 1.0)
	return day * float(weather_style().get("sun", 1.0))


## How much of the night's moonlight there is outdoors, 0..1, with the daylight in the scene
## (DayLight.lit; on the screen tint the night sun stayed plain): none until the dusk has turned
## to night (the light's luminance under 0.45), all of it under 0.35; none under a clouded sky
## (the weather's sun, as for the sun's shadows) and none indoors.
func moon_share(inside := false) -> float:
	var rules := light_data()
	if inside or not DayLight.lit(rules):
		return 0.0
	var night := clampf((0.45 - light_color().get_luminance()) / 0.1, 0.0, 1.0)
	return night * clampf(float(weather_style().get("sun", 1.0)), 0.0, 1.0)


## How strong the moon's shadows are outdoors at night (data/light.json sun "moon" "shadow"
## times moon_share). The 3D view's sun throws them (Main3D); the birds' and insects' sun-cast
## shadows keep to sun_shadow.
func moon_shadow() -> float:
	return moon_share() * float(light_data().get("sun", {}).get("moon", {}).get("shadow", 0.0))


## The night sun's and the ambient light's energy factors by moonlight (data/light.json sun
## "moon" "sun" / "ambient", eased in by moon_share): a stronger light from the moon's side and a
## weaker fill, so the houses and trees are modelled by it, about as bright on the whole.
func moon_energy(inside := false) -> Vector2:
	var k := moon_share(inside)
	var m: Dictionary = light_data().get("sun", {}).get("moon", {})
	return Vector2(lerpf(1.0, float(m.get("sun", 1.0)), k), lerpf(1.0, float(m.get("ambient", 1.0)), k))


## Which look today's weather has: a storm in winter is a blizzard (snow, not rain).
static func weather_look(weather: String, season_id: String) -> String:
	return "blizzard" if weather == "storm" and season_id == "winter" else weather


func weather_style() -> Dictionary:
	return weather_fx.get(weather_look(weather_today, season_name()), {})


## The rain dimples on the water today (data/weather_fx.json "dimples": density, life), {} when
## it does not rain.
func dimple_style() -> Dictionary:
	return weather_style().get("dimples", {})


## Thin ice along the shore of the outdoor water today (data/snow_cover.json "ice"), {} when
## the season has none. Views leave it off indoors (sheltered).
func ice_style() -> Dictionary:
	return ice_for(season_name(), snow_rules, day, snow_cover)


## The ice style of season `season_id` under snow rules `rules` ({} when it has none).
## With `day` (1..30 of the season, 0 = the full mid-winter width) and the snow lying `cover`
## (0..100), the width is the one WaterIce.grown_width gives that day.
static func ice_for(season_id: String, rules: Dictionary, day_of_season := 0, cover := 0) -> Dictionary:
	var ice: Dictionary = rules.get("ice", {})
	if not season_id in (ice.get("seasons", []) as Array):
		return {}
	if day_of_season <= 0 or not ice.has("grow"):
		return ice
	var out := ice.duplicate(true)
	out["width"] = WaterIce.grown_width(ice, day_of_season, cover / 100.0)
	return out


## The wind today, 0 (dead calm) .. 1 (a gale): data/wind.json by today's look. Views push it
## to the grass tufts and the bamboo sway (FarmWorld.set_wind).
func wind_strength() -> float:
	return wind_for(weather_look(weather_today, season_name()), wind_rules)


## The strength of one look in a wind table (data/wind.json "strength"), 0 when it has none.
static func wind_for(look: String, rules: Dictionary) -> float:
	return clampf(float((rules.get("strength", {}) as Dictionary).get(look, 0.0)), 0.0, 1.0)


## Lightning for today's look ({} when there is none, or flashes are turned off).
func lightning_style() -> Dictionary:
	return weather_style().get("lightning", {}) if flashes_enabled else {}


## Snow on the ground the morning after: a snowfall adds to it (a blizzard covers everything),
## any other day melts some, a lot outside winter, and rain washes more away. So snow lies
## from the first snowfall through winter, thins over clear days and is gone on spring 1.
static func next_snow_cover(cover: int, look: String, season_id: String, rules: Dictionary) -> int:
	var fall := int(rules.get("fall", {}).get(look, 0))
	if fall > 0:
		return mini(cover + fall, 100)
	var melt := int(rules.get("melt_per_day", {}).get(season_id, 100))
	if look == "rain" or look == "storm":
		melt += int(rules.get("rain_melt", 0))
	return maxi(cover - melt, 0)


func _tomorrow_season() -> int:
	return season if day < DAYS_PER_SEASON else (season + 1) % 4


## Is tomorrow always fair (DESIGN): a festival, or a villager's birthday?
func fair_tomorrow() -> bool:
	var d := day % DAYS_PER_SEASON + 1
	return Festivals.tomorrow(season, day) != "" or not Villagers.birthdays_on(SEASONS[_tomorrow_season()], d).is_empty()


func roll_weather(season_idx: int) -> String:
	var r := rng.randf()
	var table: Dictionary = weather_chances.get(SEASONS[season_idx], {})
	for kind in table:
		r -= float(table[kind])
		if r < 0.0:
			return kind
	return "sunny"


## Sleep before midnight: full stamina. After midnight: three quarters. Fatigue goes down by
## the hours in bed, and a tired farmer or a very late bedtime wakes up later (sleep_rest,
## wake_hour).
func sleep() -> void:
	var late := hour < 6
	var wake := wake_hour(fatigue, hour)
	fatigue = maxi(fatigue - sleep_rest(hour, minute), 0)
	end_day()
	stamina = max_stamina * 3 / 4 if late else max_stamina
	hour = wake
	_shown_state = body_state()
	# Sleeping saves the game (the morning after), like writing in a diary.
	var err := SaveGame.write(self)
	var hello := "Good morning!" if wake == 6 else "You overslept until %d:00." % wake
	message.emit(Lang.join([hello, "Game saved." if err == "" else err]))
	changed.emit()


## Still awake at PASS_OUT_HOUR: wake at home, late, with half stamina.
func pass_out() -> void:
	knock_out("pass_out")


## Fatigue reached FATIGUE_MAX: carried home, the doctor's fee, half the next morning lost.
func collapse() -> void:
	knock_out("collapse")


## Shared by pass_out and collapse: the day ends with no rest; where the farmer wakes
## (`wake_map` / `wake_spawn`, else at home), the wake hour, fee, stamina and the fatigue
## change come from data/body.json. The first `free_visits` knock-outs of a kind with a fee
## cost nothing (counted in the flag CLINIC_VISITS); waking somewhere else sets WAKE_FLAG
## (and FREE_FLAG for a free one) for that map's trigger table (the doctor's line).
func knock_out(kind: String) -> void:
	var r: Dictionary = body.get(kind, {})
	var wake_map := String(r.get("wake_map", MapManager.HOME))
	if not MapManager.has(wake_map):
		wake_map = MapManager.HOME
	end_day(wake_map, String(r.get("wake_spawn", "home")))
	hour = int(r.get("wake", 6))
	var visits := int(flags.get(CLINIC_VISITS, 0))
	var free := int(r.get("fee", 0)) > 0 and visits < int(r.get("free_visits", 0))
	var fee := 0 if free else mini(int(r.get("fee", 0)), money)
	money -= fee
	if wake_map != MapManager.HOME:
		flags[CLINIC_VISITS] = visits + 1
		flags[WAKE_FLAG] = true
		flags[FREE_FLAG] = free
	stamina = max_stamina * int(r.get("stamina_pct", 50)) / 100
	fatigue = clampi(fatigue + int(r.get("fatigue_change", 0)), 0, FATIGUE_MAX)
	_shown_state = body_state()
	var text := String(r.get("free_message" if free else "message", r.get("message", "You passed out...")))
	message.emit(text % fee if "%d" in text else text)
	changed.emit()


## Ends the day and starts the next one; the farmer wakes on map `wake_map` at its spawn
## `wake_spawn` (at home by the futon unless a knock-out says otherwise).
func end_day(wake_map := MapManager.HOME, wake_spawn := "home") -> void:
	finish_swing()   # a swing in the air (a collapse mid-swing) lands on the day it was swung
	baby_held = false   # asleep in the cradle by morning
	crawler_back()   # and the crawler in bed
	pay_bin()
	affection.day_end(day_number(), rng)   # before the date moves: who was left alone today
	day += 1
	if day > DAYS_PER_SEASON:
		day = 1
		season = (season + 1) % 4
		if season == 0:
			year += 1
			flags["record_due"] = true   # Tome brings this New Year's page (triggers_house.json)
	work_fatigue_half = false
	soaked_today = false   # the footbath gives its rest again tomorrow
	bathed_today = false   # and the baths theirs
	in_towel = false
	bath_paid_today = false   # the sento's ticket is for the day
	soak_owed = 0
	Companion.clear()   # the spouse home for the night
	_stand_up_now()   # and the farmer is up in his bed
	_count_build_day()   # before the date moves: did the builder work today?
	animal_news.append_array(animals.day_end(weather_today, rng))
	fishing.stop()
	weather_yesterday = weather_today
	weather_today = weather_tomorrow
	weather_tomorrow = roll_weather(_tomorrow_season())
	if fair_tomorrow():
		weather_tomorrow = "sunny"   # DESIGN: a festival day and a villager's birthday are always fair
	snow_cover = next_snow_cover(snow_cover, weather_look(weather_today, season_name()), season_name(), snow_rules)
	farm.day_end(season_name(), weather_today, rng)
	beds().day_end(season_name(), weather_today, rng)   # under glass: no season, no weather, no dice
	forage_picked = {}   # DESIGN: a picked wild spot grows again after one night
	scion_picked = 0     # and so do the persimmons on Kiku's tree
	forage_changed.emit()
	hour = 6
	minute = 0
	_accum = 0.0
	if Shop.job_ready(house_job, day_number()):
		_finish_build(house_job)
	sync_build_flag()
	build_news = _build_off_news()
	if Marriage.day_start(flags, day_number()):   # the wedding day (or a later one): the shrine waits
		message.emit(Marriage.text("due"))
	var spouse_id := Marriage.spouse(flags)   # the child's news or birth due this morning (triggers_house.json)
	Child.day_start(flags, day_number(), affection.band(spouse_id) if spouse_id != "" else 0, festival_today() != "")
	Scion.record(flags, day_number())   # Kiku's twig planted before its day was kept: from today
	DateFlags.day_start(flags, year, season_name(), day)   # a date already past (Nana's scarf, fall 19): set whatever the farmer did
	help_news = spouse_help()
	child_help_news = child_help()
	go_to_spawn(wake_map, wake_spawn)
	day_started.emit()
	changed.emit()


# --- money, bag, stamina ----------------------------------------------------

## The bin's money comes in at 18:00 or overnight, except on a festival day (DESIGN): then it
## waits in the bin and is paid with the next day's shipping.
func pay_bin() -> void:
	if bin_total <= 0:
		return
	if payout_held():
		message.emit("No shipping pickup on %s. Paid tomorrow." % Festivals.name_of(festival_today()))
		return
	money += bin_total
	goals.add("earned", bin_total)
	message.emit("Shipping paid %d G." % bin_total)
	bin_total = 0
	changed.emit()


## Puts every crop the farmer carries (rucksack and hand) into the shipping bin; returns
## the value added. Dishes go in only from the hand: the ones in the rucksack are lunch.
func ship_produce() -> int:
	var total := 0
	var carried := inventory.totals()
	for id in carried:
		var places: Array = ["hand"] if id.begins_with("food:") else Inventory.CARRIED
		var n := inventory.count(id, places)
		if sell_price(id) > 0 and n > 0:
			total += sell_price(id) * n
			inventory.take(id, n, places)
			_note_shipped(id, n)
	bin_total += total
	changed.emit()
	return total


## Counts `n` of `id` as shipped. The first of a kind may bring the buyer's recipe cards
## (data/recipes.json card): those recipes are learned.
func _note_shipped(id: String, n: int) -> void:
	var first := not shipped.has(id)
	shipped[id] = int(shipped.get(id, 0)) + n
	if not first:
		return
	for r in Cooking.cards(id):
		if not Cooking.known(r, flags):
			flags[Cooking.flag(r)] = true
			# Deferred, so it shows after the bin's own "Put ... G" line.
			message.emit.call_deferred("A recipe card in the bin lid: %s!" % String(foods.get(r, {}).get("name", r)))


# --- animals (data/animals.json) -------------------------------------------

## The shop's hook: one more animal of `kind` ("chicken", "cow", "sheep") into its home,
## grown unless `young` (a calf / lamb). False when the home is full or the kind unknown (the
## shop then keeps the money). Fodder for the barn: animals.add_fodder(n).
func add_animal(kind: String, young := false) -> bool:
	var ok := animals.add(kind, young)
	changed.emit()
	return ok


# --- holding and throwing ---------------------------------------------------

func holding() -> bool:
	return held != "" or arms_full()


## Both hands are full while the baby, the crawler or the dog is in the farmer's arms: nothing may
## go into the hand slot (the rucksack and chest menus, the ground).
func arms_full() -> bool:
	return baby_held or crawler_held() or animals.dog.held


## The baby, the crawler or the dog is in the farmer's arms: held against the chest (the cradle
## pose, FigureArt.cradle_at), not overhead like an item.
func cradling() -> bool:
	return baby_held or crawler_held() or animals.dog.held


## How many picture pixels make one of the figure's pixels for what is held (held_key): the dog's
## picture is AnimalArt's, at AnimalArt.SCALE times the density, like the dog on the ground.
func held_density() -> float:
	return float(AnimalArt.SCALE) if animals.dog.held and not (baby_held or crawler_held()) else 1.0


## The sprite key for what is carried overhead: the held item, the dog in the arms, the baby or the crawler.
func held_key() -> String:
	if baby_held:
		return Child.held_key(Child.cradle_look(int(day_minutes())), child_look())
	if crawler_held():
		return Child.carry_key(child_look(), str(flags.get(Child.STAGE, "crawler")))
	return "animal:%s:held:0" % animals.dog_look() if animals.dog.held else PlaceholderArt.world_item_key(held)


# --- the baby (Child; the cradle in the second room) ------------------------

## The child's colours (Child.look): the spouse's hair, the skin between the farmer's and theirs.
func child_look() -> Dictionary:
	return Child.colours(flags)


## The cradle prop on map `map_id` while the child is a baby ({} for none: no baby, not built).
func cradle_prop(map_id: String) -> Dictionary:
	var m := MapManager.data(map_id) if MapManager.has(map_id) else null
	if m == null or not Child.is_baby(flags, day_number()):
		return {}
	for p in m.props:
		if p.kind == Child.CRADLE:
			return p
	return {}


## Is cell `c` of the current map the baby's cradle (shown now)?
func is_cradle(c: Vector2i) -> bool:
	var p := cradle_prop(maps.id)
	return not p.is_empty() and Rect2i(Vector2i(p.cell), Vector2i(p.size)).has_point(c)


## Takes the baby out of the cradle into the arms (hands free, a baby in the cradle here).
func lift_baby() -> bool:
	if holding() or cradle_prop(maps.id).is_empty():
		return false
	baby_held = true
	changed.emit()
	return true


## Lays the baby back in the cradle.
func lay_baby() -> bool:
	if not baby_held:
		return false
	baby_held = false
	changed.emit()
	return true


# --- the crawler in the arms (Child.carried; data/child.json hold) -----------

## Is the little one (at a liftable stage, the crawler) in the farmer's arms?
func crawler_held() -> bool:
	return Child.carried.get("held", false)


## The little one on cell `c` of the current map when they can be lifted now (Villagers.on_map
## under the id Child.ID, a stage in hold.stages); {} otherwise.
func crawler_at(c: Vector2i) -> Dictionary:
	if not Child.about(flags) or not Child.liftable(str(flags.get(Child.STAGE, ""))):
		return {}
	for w in Villagers.on_map(maps.id, day_minutes(), trigger_state(c)):
		if w.id == Child.ID and Vector2i(w.pos.floor()) == c:
			return w
	return {}


## Lifts the crawler off cell `c` into the arms (hands free). False when nobody liftable is there.
func lift_crawler(c: Vector2i) -> bool:
	var w := crawler_at(c)
	if w.is_empty() or holding():
		return false
	Child.carried = {"held": true, "map": maps.id, "from": w.pos, "facing": w.facing}
	changed.emit()
	return true


## Can the crawler be set down on cell `c` of the current map: in the map, floor (not a wall, a
## door or a prop), nobody standing there, and on the farm no crop, item or fixture either?
func crawler_spot_free(c: Vector2i) -> bool:
	var m := maps.current()
	if m == null or not m.in_bounds(c) or m.is_solid(c) or not m.door_at(c).is_empty() or not m.prop_at(c).is_empty():
		return false
	if maps.on_farm() and farm.in_bounds(c) and (farm.cell(c).obj != FarmGrid.Obj.NONE or farm.fixed_at(c) != ""
			or farm.item_at(c) != "" or farm.cell(c).crop != ""):
		return false
	for w in Villagers.on_map(maps.id, day_minutes(), trigger_state(c)):
		if Vector2i(w.pos.floor()) == c:
			return false
	return true


## Sets the crawler down on cell `c` (the farmer faces it along `facing`), turned to the farmer,
## or back where they were lifted when `c` is not free. Returns "front" or "back" ("" when not held).
func set_crawler_down(c: Vector2i, facing: Vector2i) -> String:
	if not crawler_held():
		return ""
	var front := crawler_spot_free(c)
	var pos: Vector2 = Vector2(c) + Vector2(0.5, 0.5) if front else Child.carried.from
	var face: Vector2i = -facing if front else Child.carried.facing
	Child.carried = {"map": maps.id, "pos": pos, "facing": face, "until": day_minutes() + Child.hold_stay()}
	changed.emit()
	return "front" if front else "back"


## The crawler back to the day plan's place (a map change, the night, a new game, a load).
func crawler_back() -> void:
	Child.carried = {}


## One row per thing the bin takes, in a fixed order (crops, animal goods, fish, mine finds,
## wild plants, dishes): [{id, name}]. The shipped page of the pause menu lists them.
func shippable_rows() -> Array:
	var ids: Array[String] = []
	for id in crops:
		ids.append(id)
	for id in animals.rules.get("items", {}):
		ids.append(id)
	for id in fish_data.get("fish", {}):
		ids.append("fish:" + id)
	for id in mine_data.get("items", {}):
		ids.append("mine:" + id)
	for id in Forage.data().get("items", {}):
		ids.append(Forage.PREFIX + id)
	for id in foods:
		ids.append("food:" + id)
	var out := []
	for id in ids:
		if sell_price(id) > 0:
			out.append({"id": id, "name": item_name(id)})
	return out


## What one of `id` fetches in the bin (0 = can't be shipped). Fish are "fish:<id>", dishes
## "food:<id>" (foods.json sell).
func sell_price(id: String) -> int:
	if id.begins_with("fish:"):
		return int(fish_data.get("fish", {}).get(id.trim_prefix("fish:"), {}).get("sell", 0))
	if id.begins_with("mine:"):
		return int(mine_item(id).get("sell", 0))
	if id.begins_with(Forage.PREFIX):
		return int(Forage.item(id).get("sell", 0))
	if id.begins_with("food:"):
		return int(foods.get(id.trim_prefix("food:"), {}).get("sell", 0))
	return int(crops[id].get("sell", 0)) if crops.has(id) else animals.sell_price(id)


## An empty greenhouse grid, the size of the greenhouse map's plots.
func new_greenhouse() -> FarmGrid:
	var m := MapManager.data(GREENHOUSE_MAP)
	return FarmGrid.new(crops, m.plots.size if m != null else Vector2i.ONE, true)


## The greenhouse's beds, made empty the first time they are wanted (a Game set up without
## new_game, as some tests do).
func beds() -> FarmGrid:
	if greenhouse == null:
		greenhouse = new_greenhouse()
	return greenhouse


## Is the farmer in the greenhouse (a map with plots: its beds are Game.greenhouse)?
func in_greenhouse() -> bool:
	var m := maps.current()
	return m != null and m.plots.has_area()


## The field of the map the farmer is on: the greenhouse's beds in there, else the farm.
func field() -> FarmGrid:
	return beds() if in_greenhouse() else farm


## A map cell as a cell of field(): the greenhouse's beds start at the map's plots corner.
func field_cell(c: Vector2i) -> Vector2i:
	return c - maps.current().plots.position if in_greenhouse() else c


## Hands free: takes the item lying on map cell `c`, else harvests a ripe crop there, into the
## holding hand (on the farm, or in the greenhouse's beds). Returns the id taken ("" if nothing).
func pick_up(c: Vector2i) -> String:
	var f := field()
	c = field_cell(c)
	if holding() or not f.in_bounds(c):
		return ""
	var id := f.take_item_at(c)
	if id == "":
		id = f.harvest(c)
	if id != "":
		held = id
		changed.emit()
	return id


## Sets the held item down on `c` (a free cell). Returns whether it was put down.
func put_down(c: Vector2i) -> bool:
	if not holding() or not field().place_item(field_cell(c), held):
		return false
	inventory.take(held, 1, ["hand"])
	changed.emit()
	return true


## Throws the held item from `origin` towards `facing` (FarmGrid.throw_target with the reach
## from data/hold.json). Shipped: its price goes into the bin, paid like the rest. Lost: gone.
## Landed: it lies on the cell. Blocked: still in hand. Returns {result, cell, item, value}.
func throw_held(origin: Vector2i, facing: Vector2i) -> Dictionary:
	if not holding():
		return {"result": "none", "cell": origin, "item": "", "value": 0}
	var item := held
	var value := sell_price(item)
	# Something the bin can't take bounces off it like off a wall.
	var ship_into: Array = hold_rules.get("ship_into", ["bin"]) if value > 0 else []
	var lost_in: Array = hold_rules.get("lost_in", ["pond"])
	var t := farm.throw_target(origin, facing, int(hold_rules.get("throw_cells", 2)), ship_into, lost_in)
	t.item = item
	t.value = 0
	match t.result:
		"blocked":
			return t
		"ship":
			bin_total += value
			_note_shipped(item, 1)
			t.value = value
		"land":
			farm.place_item(t.cell, item)
	inventory.take(item, 1, ["hand"])   # one off the hand's stack
	thrown.emit(item, origin, t.cell, t.result)
	changed.emit()
	return t


## How many of `id` the farmer carries (rucksack items and the hand).
func count(id: String) -> int:
	return inventory.count(id)


## Is there room in the rucksack for `n` more of `id`?
func can_carry(id: String, n := 1) -> bool:
	return inventory.room_for(id) >= n


## Puts `n` of `id` in the rucksack; returns how many did not fit (0 = all went in).
func add_item(id: String, n := 1) -> int:
	var left := inventory.add(id, n)
	changed.emit()
	return left


## Money from an event or a gift (negative: paid); never below 0 G.
func add_money(n: int) -> void:
	money = maxi(money + n, 0)
	changed.emit()


func take_item(id: String, n := 1) -> bool:
	if not inventory.take(id, n):
		return false
	changed.emit()
	return true


## A name to show for any item id: tools, crops, seed bags, food; anything else from its id.
func item_name(id: String) -> String:
	if id in TOOLS:
		return HudLayout.TOOL_NAMES.get(id, id.capitalize())
	if crops.has(id):
		return String(crops[id].name)
	if id.begins_with("seeds:") and crops.has(id.trim_prefix("seeds:")):
		return "%s seeds" % crops[id.trim_prefix("seeds:")].name
	if id.begins_with("food:") and foods.has(id.trim_prefix("food:")):
		return String(foods[id.trim_prefix("food:")].name)
	if animals.item_info(id).has("name"):
		return String(animals.item_info(id).name)
	if id.begins_with("fish:") and fish_data.get("fish", {}).has(id.trim_prefix("fish:")):
		return String(fish_data.fish[id.trim_prefix("fish:")].name)
	if mine_item(id).has("name"):
		return String(mine_item(id).name)
	if Forage.item(id).has("name"):
		return String(Forage.item(id).name)
	if Keepsakes.name_of(id) != "":
		return Keepsakes.name_of(id)
	if id.begins_with("food:") and foods.has(id.trim_prefix("food:")):
		return String(foods[id.trim_prefix("food:")].name)
	return id.replace(":", " ").replace("_", " ").capitalize()


## A swing costs stamina and adds work fatigue. Without enough stamina the farmer still
## works, but every missing point turns into fatigue (overwork), the way to a collapse.
func spend_stamina(n: int) -> bool:
	var missing := maxi(n - stamina, 0)
	stamina -= n - missing
	var tired := work_fatigue() + missing * int(body.get("work", {}).get("overwork_per_stamina", 1))
	add_fatigue(tired / 2 if work_fatigue_half else tired)
	changed.emit()
	return true


# --- fishing (data/fish.json, Fishing) -------------------------------------

## Is `c` water a line can go into: the farm pond, or a water tile on another map?
func is_water(c: Vector2i) -> bool:
	if maps.on_farm():
		return farm.fixed_at(c) == "pond"
	return maps.current().tile(c) == "water" and maps.current().prop_at(c).get("kind", "") != "bridge"   # the water under a bridge's deck is walked over, not fished


## The first water cell up to the rod's reach in front of `origin` (data/tools.json rod);
## anything else solid on the way blocks the cast. Vector2i(-1, -1) when there is none.
func water_ahead(origin: Vector2i, facing: Vector2i) -> Vector2i:
	for i in range(1, int(tools_data.get("rod", {}).get("reach", 2)) + 1):
		var c := origin + facing * i
		if is_water(c):
			return c
		if maps.is_solid(c, farm):
			break
	return Vector2i(-1, -1)


## Casts the rod from `origin` towards `facing`. Returns "cast", "hands_full" (an item
## overhead) or "no_water". A cast costs stamina.
func cast_line(origin: Vector2i, facing: Vector2i) -> String:
	if holding():
		return "hands_full"
	if race != null and not race.running():
		return "race_wait"   # the count-in, or time is up
	var spot := water_ahead(origin, facing)
	if spot == Vector2i(-1, -1):
		return "no_water"
	spend_stamina(int(tools_data.get("rod", {}).get("stamina", 2)))
	fishing.cast(maps.id, spot)
	changed.emit()
	return "cast"


## The button while the line is out. A bite hooks a fish from what fits the place, season,
## hour and weather (Fishing.candidates); it goes up overhead like a harvest, or during a
## fishing race into the race's creel (once-only fish don't bite in a race). Returns
## {result: "catch" / "early" / "none", fish: "fish:<id>" or "", race: true for a fish counted}.
func reel_in() -> Dictionary:
	var at := fishing.place
	var r := fishing.reel()
	var out := {"result": r, "fish": ""}
	if r == "catch":
		var look := weather_look(weather_today, season_name())
		var racing := race != null and race.running()
		var caught := fish_caught
		if racing:
			caught = fish_caught.duplicate()
			for f in fish_data.get("fish", {}):
				if fish_data.fish[f].get("once", false):
					caught[f] = 1
		var id := Fishing.pick(Fishing.candidates(fish_data, at, season_name(), hour, look, caught), rng.randf())
		if id == "":
			out.result = "none"
		else:
			fish_caught[id] = int(fish_caught.get(id, 0)) + 1
			out.fish = "fish:" + id
			if racing:
				race.land(out.fish)
				out.race = true
				race_changed.emit("fish")
			else:
				held = out.fish
	changed.emit()
	return out


# --- the mine (data/mine.json, MineFloor) ----------------------------------

const MINE_MAPS := {"entrance_map": "mine", "entrance_spawn": "cave", "floor_map": "mine_floor"}


## A name from data/mine.json: entrance_map, entrance_spawn or floor_map.
func mine_map(key: String) -> String:
	return str(mine_data.get(key, MINE_MAPS[key]))


## A mine find's data ({} for anything that isn't "mine:<id>").
func mine_item(id: String) -> Dictionary:
	return mine_data.get("items", {}).get(id.trim_prefix("mine:"), {}) if id.begins_with("mine:") else {}


## A fresh floor at `depth`, laid out from a new seed for today's season; the deepest floor
## reached goes up with it, and a landing floor is kept as reached.
func new_mine_floor(depth: int) -> MineFloor:
	mine_deepest = maxi(mine_deepest, depth)
	_reach_landing(depth)
	return MineFloor.make(mine_data, MapManager.data(mine_map("floor_map")), depth, season_name(), rng.randi())


const MINE_LIFT_DIALOGUE := "mine_lift"   # the choice at the cave mouth (built in code: dialogue_made)
const MINE_START_FLAG := "mine_start"     # the floor picked there (a flag only until the text box closes)
const KEEPER_DIALOGUE := "keeper_ask"     # a keeper's buy-or-talk question at the counter (built in code)
const KEEPER_FLAG := "keeper_pick"         # its answer (a flag only until the text box closes)
const BOAT_FLAG := "boat_up"   # "yes" from Mio's ride offer (talk_mio boat_), until the box closes: Game.ride_boat_up
const BATH_TOGETHER_FLAG := "bath_together"   # "yes" from the spouse's bath night ask (wed_bath_invite), until the box closes
var _keeper_talk: Dictionary = {}          # {shop, file, at} while that question is open


## Floor `depth` reached: a landing's first visit is kept, sets the lift's story flag (the winch
## at the cave mouth shows) and leaves the news for map_arrived.
func _reach_landing(depth: int) -> void:
	if not MineFloor.is_landing(mine_data, depth) or depth in mine_landings:
		return
	mine_landings.append(depth)
	mine_landings.sort()
	var land: Dictionary = mine_data.get("landings", {})
	flags[str(land.get("flag", "mine_lift"))] = true
	var found := str(land.get("found", ""))
	mine_news = found % depth if "%d" in found else found


## The floors a trip can start at from the cave mouth: 1 (the ladder) and the landings reached,
## the deepest three of them (a text box holds four choices).
func mine_start_floors() -> Array[int]:
	var out: Array[int] = [1]
	out.append_array(mine_landings.slice(maxi(mine_landings.size() - 3, 0)))
	return out


## Down the mine from the cave mouth to floor `depth`: 1 by the ladder, or a landing already
## reached by the rope lift (anything else is refused). The farmer stands at the floor's ladder.
func mine_go_down(depth: int) -> bool:
	if depth != 1 and not depth in mine_landings:
		return false
	var m := MapManager.data(mine_map("floor_map"))
	_mine_start = depth
	return go_to_map(m.id, m.spawns.start[0], m.spawns.start[1])


## The choice at the cave mouth as a text box: the ladder or the lift to each landing reached.
## Picking sets MINE_START_FLAG; dialogue_closed takes the farmer down.
func ask_mine_lift() -> void:
	var land: Dictionary = mine_data.get("landings", {})
	var choices := []
	for d in mine_start_floors():
		var text := str(land.get("ladder", "Floor 1")) if d == 1 else str(land.get("ride", "Floor %d")) % d
		choices.append({"text": text, "next": "end", "set": {MINE_START_FLAG: d}})
	dialogue_made[MINE_LIFT_DIALOGUE] = {"lines": [{"text": str(land.get("ask", "How far down?")), "choices": choices}]}
	talk(MINE_LIFT_DIALOGUE)


## The view's text box closed dialogue `id`: after the cave mouth's choice, down the mine.
func dialogue_closed(id: String) -> void:
	dialogue_made.erase(id)
	_since_box = 0.0   # a goal's note waits a moment (Goals.note_quiet)
	if id == KEEPER_DIALOGUE:   # the keeper's question: the shop, their line or nothing
		var pick := str(flags.get(KEEPER_FLAG, ""))
		flags.erase(KEEPER_FLAG)
		var k := _keeper_talk
		_keeper_talk = {}
		if pick == "buy":
			open_shop(str(k.get("shop", "")))
		elif pick == "pay":
			pay_entry(shop(str(k.get("shop", ""))))
		elif pick == "talk" and str(k.get("at", "")) != "":
			talk(str(k.file), str(k.at))
		return
	if id.begins_with("talk_") and flags.has(BATH_TOGETHER_FLAG):   # off to the bath with the spouse
		var yes := str(flags[BATH_TOGETHER_FLAG]) == "yes"
		flags.erase(BATH_TOGETHER_FLAG)
		if yes:
			go_bath_together(id.trim_prefix("talk_"))
		return
	if id == "talk_mio" and flags.has(BOAT_FLAG):   # Mio's boat up the gorge
		var up := str(flags[BOAT_FLAG]) == "yes"
		flags.erase(BOAT_FLAG)
		if up:
			ride_boat_up()
		return
	if id == MINE_LIFT_DIALOGUE and flags.has(MINE_START_FLAG):
		var depth := int(flags[MINE_START_FLAG])
		flags.erase(MINE_START_FLAG)
		mine_go_down(depth)


## Mio poles the farmer up the gorge (data/baths.json boat): the clock runs on its minutes, then
## the farmer is set down on the gorge's shore path, with its message. Only once kajika_built.
func ride_boat_up() -> void:
	var b: Dictionary = baths.get("boat", {})
	if b.is_empty() or not flags.has("kajika_built"):
		return
	pass_minutes(int(b.get("minutes", 0)))
	var sp: Array = b.get("spawn", [0, 0])
	go_to_map(str(b.to), Vector2i(int(sp[0]), int(sp[1])), DEMO_FACINGS.get(str(b.get("facing", "down")), Vector2i.DOWN))
	message.emit(str(b.get("message", "")))


## A swing down the mine with `tool` from `origin` towards `facing` at charge step `charge`
## (data/tools.json): the hammer breaks rocks, the hoe digs soft spots, and like field work
## every swing costs stamina and fatigue and teaches the tool. Finds go into the rucksack,
## else up overhead, else they stay lying on their cell. Returns {result: "swung",
## "hands_full" or "wrong_tool"; worked, tough, hole (the way down opened), finds: [{item, to:
## "bag" / "hand" / "floor"}]}.
func mine_swing(tool: String, origin: Vector2i, facing: Vector2i, charge := 0, pay := true) -> Dictionary:
	var out := {"result": "swung", "worked": false, "tough": false, "hole": false, "finds": []}
	var f := maps.mine_floor
	if f == null or not tool in ["hammer", "hoe"]:
		out.result = "wrong_tool"
		return out
	if holding():
		out.result = "hands_full"
		return out
	var rule := charge_rule(tool, charge)
	if pay:   # FarmActions.mine pays on the press and calls this on the hit with pay false
		spend_stamina(swing_stamina(tool, charge))
	for c in f.area_cells(origin, facing, rule.area):
		var r: Dictionary = f.hit(c, int(rule.get("hits", 1))) if tool == "hammer" else f.dig(c)
		out.tough = out.tough or r.result == "tough"
		if r.result == "none" or r.result == "tough":
			continue
		out.worked = true
		if r.find == "stairs":
			out.hole = true
		elif r.find != "":
			var id := MineFloor.item_id(r.find)
			out.finds.append({"item": id, "to": _keep_find(id, c)})
	add_tool_exp(tool, swing_exp(out.worked or out.tough))
	changed.emit()
	return out


func _keep_find(id: String, c: Vector2i) -> String:
	if can_carry(id):
		add_item(id)
		return "bag"
	if not holding():
		held = id
		return "hand"
	maps.mine_floor.leave(c, id)
	return "floor"


## Hands free: a find lying on `c` down the mine goes up overhead. Returns its id or "".
func mine_pick_up(c: Vector2i) -> String:
	if holding() or maps.mine_floor == null:
		return ""
	var id := maps.mine_floor.take(c)
	if id != "":
		held = id
		changed.emit()
	return id


# --- forage (data/forage.json, Forage) ---------------------------------------

## What grows wild on the current map now, not yet picked today: cell -> "wild:<id>".
func forage_here() -> Dictionary:
	return Forage.growing(maps.id, season_name(), forage_picked.get(maps.id, {}))


## Picks the wild thing on `c` of the current map: overhead with free hands, else into the
## rucksack if there is room. Returns {id ("" when nothing grows there), to ("hand",
## "rucksack" or "" when it didn't fit)}.
func forage_pick(c: Vector2i) -> Dictionary:
	var id: String = forage_here().get(c, "")
	if id == "":
		return {"id": "", "to": ""}
	var to := ""
	if not holding():
		held = id
		to = "hand"
	elif can_carry(id):
		inventory.add(id, 1)
		to = "rucksack"
	if to != "":
		if not forage_picked.has(maps.id):
			forage_picked[maps.id] = {}
		forage_picked[maps.id][c] = true
		goals.add("forage")
		forage_changed.emit()
		changed.emit()
	return {"id": id, "to": to}


## Kiku's grown persimmon tree on `c` (the farm's scion prop) with fruit on it: fall, the
## "tree" stage. Persimmons it still gives today (Scion.picks_per_day less the picks), 0 when
## `c` is not a fruiting tree.
func scion_fruit_left(c: Vector2i) -> int:
	if maps.id != "farm" or maps.current().prop_at(c).get("kind", "") != "scion":
		return -1
	if not Scion.fruits(Scion.stage(flags, day_number()), season_name()):
		return -1
	return maxi(Scion.picks_per_day() - scion_picked, 0)


## Picks a persimmon from the tree on `c`, like a wild thing (overhead, else the rucksack).
## Returns {id ("" when `c` is no fruiting tree), to ("hand", "rucksack", "" when it didn't
## fit), left (picks still to come today)}; when the day's picks are used, id is the item with
## to "none" and nothing is taken.
func scion_pick(c: Vector2i) -> Dictionary:
	var left := scion_fruit_left(c)
	if left < 0:
		return {"id": "", "to": "", "left": 0}
	var id := Scion.pick_item()
	if left == 0:
		return {"id": id, "to": "none", "left": 0}
	var to := ""
	if not holding():
		held = id
		to = "hand"
	elif can_carry(id):
		inventory.add(id, 1)
		to = "rucksack"
	if to != "":
		scion_picked += 1
		flags[Scion.PICKED_FLAG] = true   # for good: Kiku's talk after the first pick (talk_kiku.json)
		forage_changed.emit()   # the tree is redrawn with fewer persimmons
		changed.emit()
	return {"id": id, "to": to, "left": left - (1 if to != "" else 0)}


## Where a save made down the mine puts the farmer: at the cave mouth (floors are never kept).
func _mine_exit() -> Dictionary:
	var m := MapManager.data(mine_map("entrance_map"))
	var spot: Array = m.spawns[mine_map("entrance_spawn")]
	return {"id": m.id, "pos": MapManager.cell_pos(spot[0]), "facing": spot[1]}


# --- food and drink (data/foods.json) --------------------------------------

func set_food_data(data: Dictionary) -> void:
	food_data = data
	foods = data.get("foods", {})


## The food in hand ("" when there is no food data).
func current_food() -> String:
	return foods.keys()[food_index] if food_index < foods.size() else ""


## Q with the food slot: the next food the stand sells or the farmer carries (dishes from the
## kitchen and specials only show up while there are some).
func cycle_food() -> void:
	for i in foods.size():
		food_index = (food_index + 1) % foods.size()
		var id: String = foods.keys()[food_index]
		if foods[id].get("shop", false) or count("food:" + id) > 0:
			break
	changed.emit()


## What eating `item` does: a food ("food:<id>") or a raw farm good (foods.json "raw", fish:*
## for any fish), with its name; {} when it can't be eaten.
func food_info(item: String) -> Dictionary:
	if item.begins_with("food:"):
		return foods.get(item.trim_prefix("food:"), {})
	var raw: Dictionary = food_data.get("raw", {})
	var f: Dictionary = raw.get(item, raw.get("fish:*", {}) if item.begins_with("fish:") else {})
	if f.is_empty():
		return {}
	var out := f.duplicate()
	out.name = item_name(item)
	return out


func edible(item: String) -> bool:
	return not food_info(item).is_empty()


## Eats (or drinks) one food `id` (data/foods.json) from the bag; see eat_item.
func eat(id: String) -> bool:
	return eat_item("food:" + id).ok


## Eats (or drinks) one `item` from `places`: stamina up to the max, fatigue down, and the
## specials (a higher max stamina, half swing fatigue for the day). A food that would do
## nothing is kept. Returns {ok, note}; says the note either way.
func eat_item(item: String, places: Array = Inventory.CARRIED) -> Dictionary:
	var f := food_info(item)
	var name := String(f.get("name", item_name(item))).to_lower()
	if f.is_empty():
		return _ate(false, "You can't eat the %s." % name)
	if inventory.count(item, places) == 0:
		return _ate(false, "No %s left." % name)
	var grow := mini(int(f.get("max_stamina", 0)), maxi(int(food_data.get("max_stamina_cap", 200)) - max_stamina, 0))
	var half := bool(f.get("work_fatigue_half", false)) and not work_fatigue_half
	var lowers := int(f.get("fatigue", 0)) < 0 and fatigue > 0
	if stamina >= max_stamina and not lowers and grow == 0 and not half:
		return _ate(false, String(food_data.get("full_message", "You're full.")))
	inventory.take(item, 1, places)
	max_stamina += grow
	stamina = clampi(stamina + int(f.get("stamina", 0)), 0, max_stamina)
	add_fatigue(int(f.get("fatigue", 0)))
	work_fatigue_half = work_fatigue_half or half
	_shown_state = body_state()   # feeling better: a later tired state is told again
	var text := ("You drank the %s." if f.get("drink", false) else "You ate the %s.") % name
	var special := String(f.get("special_message", ""))
	if special != "" and (grow > 0 or half):
		text = Lang.join([text, special % grow if "%d" in special else special])
	start_eat_pose(bool(f.get("drink", false)))
	changed.emit()
	return _ate(true, text)


## The short eat (or drink) pose after something is eaten, its length from foods.json pose.
## It plays once no menu is open (F in the rucksack: when the rucksack closes); the farmer
## can't move or act until it ends (Player).
func start_eat_pose(drink: bool) -> void:
	eat_pose = "drink" if drink else "eat"
	eat_left = float(food_data.get("pose", {}).get(eat_pose, 0.0))
	if eat_left <= 0.0:
		eat_pose = ""


## Soaks the feet at the village footbath (data/ashiyu.json), or gets into a bath up to the
## shoulders (the soak prop's `bath` in data/baths.json, the sento's tub): the farmer sits down and
## stays until stop_soak (E again); the day's first soak gives its stamina (up to the max) and takes
## its fatigue off (a bath's first also its `minutes` of the clock), a later one only rests. The
## footbath counts its own day (soaked_today), the baths share one (bathed_today). Not while holding
## something or cradling the little one, nor where a villager already sits (Villagers.bath_seats). Says what happened; returns {ok, note}.
func soak(origin := Vector2i(-1, -1), facing := Vector2i.ZERO) -> Dictionary:
	if origin != Vector2i(-1, -1):
		soak_cfg = soak_config(maps.current().prop_at(origin + facing))
	if origin != Vector2i(-1, -1) and not can_soak_at(origin, facing):
		var where := String(soak_cfg.get("seat_message", ""))
		if where != "":
			message.emit(where)
		return {"ok": false, "note": where}
	if origin != Vector2i(-1, -1) and Villagers.bath_seats(maps.id, day_minutes(), trigger_state(origin)).has(origin):
		var taken := String(soak_cfg.get("taken_message", ""))   # a villager sat in the tub there already
		message.emit(taken)
		return {"ok": false, "note": taken}
	if origin != Vector2i(-1, -1) and not soaking() and not bath_open(soak_cfg):   # Kajika-yu's hours (data/baths.json `hours`)
		var shut := String(soak_cfg.get("closed_message", ""))
		message.emit(shut)
		return {"ok": false, "note": shut}
	if origin != Vector2i(-1, -1) and not soaking() and bool(soak_cfg.get("towel", false)) and not wearing_towel():   # undressed at the hut first
		var dress := String(soak_cfg.get("towel_message", ""))
		message.emit(dress)
		return {"ok": false, "note": dress}
	if holding() or soaking():
		var no := String(soak_cfg.get("hands_message", "")) if holding() else ""
		if no != "":
			message.emit(no)
		return {"ok": false, "note": no}
	soaking_now = true
	soak_phase = "down"
	soak_t = 0.0
	wade = Vector2.ZERO
	wade_facing = Vector2i.ZERO
	wade_route.clear()
	_route_out = false
	soak_from = maps.pos
	if origin != Vector2i(-1, -1):
		soak_at = origin
		soak_facing = facing
		soak_reach = maxf(shore_reach(maps.current(), origin, facing), 0.0) if str(maps.current().prop_at(origin + facing).get("seats", "")) == "shore" else 0.0
		soak_entry = shore_entry(maps.current(), origin, facing) if soak_reach > 0.0 else 0.0
	var note := String(soak_cfg.get("again_message", ""))
	var bath := str(soak_cfg.get("day", "foot")) == "bath"
	if str(soak_cfg.get("day", "foot")) == "none":   # only sat down (Kajika-yu's bench): no rest of the day's
		note = String(soak_cfg.get("message", ""))
	elif not (bathed_today if bath else soaked_today):
		if bath:
			bathed_today = true
		else:
			soaked_today = true
		soak_owed = int(soak_cfg.get("minutes", 0))   # a bath's hour: run while sat (soak_clock), the rest on getting out
		stamina = max_stamina if bool(soak_cfg.get("stamina_full", false)) else clampi(stamina + int(soak_cfg.get("stamina", 0)), 0, max_stamina)
		add_fatigue(int(soak_cfg.get("fatigue", 0)))
		_shown_state = body_state()   # feeling better: a later tired state is told again
		note = String(soak_cfg.get("message", ""))
	changed.emit()
	message.emit(note)
	return {"ok": true, "note": note}


## Is bath `cfg` open at the clock now: no `hours`, or inside ["H:MM", "H:MM"] (the second may be
## after midnight, a minute of the same game day: Kajika-yu 16:00-02:00)?
func bath_open(cfg: Dictionary, t := -1.0) -> bool:
	var hours = cfg.get("hours")
	if not hours is Array or hours.size() != 2:
		return true
	var now := day_minutes() if t < 0.0 else t
	return now >= DayPlan.minute_of(hours[0]) and now < DayPlan.minute_of(hours[1])


## Is the farmer at the footbath (sitting down, sat or getting up: kept still all the while)?
func soaking() -> bool:
	return soaking_now

## Is the farmer in water now (a soak or a bath), not just sat on a bench (data/baths.json `day`
## "none")? The bath's low camera (VistaRules.view_at) only then.
func in_water() -> bool:
	return soaking_now and str(soak_cfg.get("day", "foot")) != "none"


## Up from the footbath (E again while sitting down or sat): he gets up from where he is over
## stand_seconds, then is free.
func stop_soak() -> void:
	if soaking_now and soak_phase != "up":
		if _route_out:
			return   # already wading to the edge to get out
		wade_route.clear()   # still settling after getting in: out from where they are
		if wade != Vector2.ZERO and not _wade_to_edge():
			if not _wade_out_far():
				message.emit(str(soak_cfg.get("edge_message", "")))   # no way from here to any edge
			return
		soak_phase = "up"
		changed.emit()


## Where the bather is in the water now (map cells, a point): the seat they got in at, moved by `wade`.
func bath_point() -> Vector2:
	return Vector2(soak_at) + Vector2(0.5, 0.5) + Vector2(soak_facing) * seat_reach() + wade


## How far out from the cell they got in from the bather sits: a pool's shore its own (soak_reach),
## else the bath's `seat`.
func seat_reach() -> float:
	return soak_reach if soak_reach > 0.0 else float(soak_cfg.get("seat", 1.0))


## Is the bather moving through the water now (moved within the last 0.25 s, still sat in it)?
## The held `wade` sound plays while this is so (Sfx).
func wading_now() -> bool:
	return soaking_now and float(soak_cfg.get("wade", 0.0)) > 0.0 and _wade_idle < 0.25   # wading about, or the way in and out past the bank


## May the bather move about in the water now (sat in a bath with `wade`, not getting in or out)?
func can_wade() -> bool:
	return soaking_now and soak_phase == "sit" and float(soak_cfg.get("wade", 0.0)) > 0.0 and wade_route.is_empty()   # not while wading somewhere by themselves


## Moves the bather by `step` (cells) in the water if the point they would reach is deep water clear
## of the rocks standing in it (wade_ok); each axis on its own, so they slide along an edge. Turns them
## the way they move. Returns whether they moved.
func wade_by(step: Vector2) -> bool:
	if not can_wade() or step == Vector2.ZERO:
		return false
	var moved := false
	var from := bath_point()
	for part in [Vector2(step.x, 0), Vector2(0, step.y)]:
		if part == Vector2.ZERO:
			continue
		var to: Vector2 = bath_point() + part
		# Into the open water, or (sat down near the edge) only away from the bank: never along it.
		if wade_ok(to) or (_clear_of_rocks(to) and _wade_sum(to) > _wade_sum(bath_point()) + 0.0001):
			wade += part
			moved = true
	if moved:
		_wade_since += bath_point().distance_to(from)
		if _wade_since >= float(soak_cfg.get("ring_every", 0.35)):
			_wade_since = 0.0
			waded.emit(bath_point())   # a ring round them
		_wade_idle = 0.0   # the wading sound runs on while they keep moving (Sfx, wading_now)
	if absf(step.x) > absf(step.y):
		wade_facing = Vector2i.RIGHT if step.x > 0.0 else Vector2i.LEFT
	else:
		wade_facing = Vector2i.DOWN if step.y > 0.0 else Vector2i.UP
	return moved


## Is point `p` (map cells) somewhere a bather may wade to: deep water all round them (wade_depth:
## the figure's shoulders WADE_RING cells either side never over the sloping bank, where they would
## sink into it: the user saw it at the pool's far bank) and clear of the props standing in it (the
## boulders, the lantern's rock) by WADE_CLEAR.
const WADE_DEEP := 0.9
const WADE_CLEAR := 0.45
const WADE_RING := 0.5
func wade_ok(p: Vector2) -> bool:
	return wade_depth(p) >= WADE_DEEP and _clear_of_rocks(p)


## How deep the water is all round point `p` (0 on land .. 1): the least of its own depth
## (PondShape.sink) at p and WADE_RING cells from it each way.
func wade_depth(p: Vector2) -> float:
	return depth_round(maps.current(), p)


static func depth_round(m: MapData, p: Vector2) -> float:
	var least := 1.0
	for o in [Vector2.ZERO, Vector2(WADE_RING, 0), Vector2(-WADE_RING, 0), Vector2(0, WADE_RING), Vector2(0, -WADE_RING)]:
		var q: Vector2 = p + o
		var c := Vector2i(floori(q.x), floori(q.y))
		if m.tile(c) != "water":
			return 0.0
		var pond := PondShape.of(m, m.look(c))
		least = minf(least, pond.sink(q) if pond != null else 0.0)
	return least


## How much water lies round `p`: the pond's blurred water share (PondShape.field) at it and
## WADE_RING each way added up (0 for land), so every step away from the bank raises it.
func _wade_sum(p: Vector2) -> float:
	var m := maps.current()
	var sum := 0.0
	for o in [Vector2.ZERO, Vector2(WADE_RING, 0), Vector2(-WADE_RING, 0), Vector2(0, WADE_RING), Vector2(0, -WADE_RING)]:
		var q: Vector2 = p + o
		var c := Vector2i(floori(q.x), floori(q.y))
		var pond := PondShape.of(m, m.look(c)) if m.tile(c) == "water" else null
		sum += pond.field(q) if pond != null else 0.0   # the blurred water share: it rises smoothly away from the bank
	return sum


## Is point `p` clear of the props standing in the water (by WADE_CLEAR)?
func _clear_of_rocks(p: Vector2) -> bool:
	return clear_of_rocks_on(maps.current(), p)


static func clear_of_rocks_on(m: MapData, p: Vector2) -> bool:
	var rocks := _rock_cells(m)
	for o in [Vector2(WADE_CLEAR, 0), Vector2(-WADE_CLEAR, 0), Vector2(0, WADE_CLEAR), Vector2(0, -WADE_CLEAR), Vector2.ZERO]:
		var q: Vector2 = p + o
		if rocks.has(Vector2i(floori(q.x), floori(q.y))):
			return false
	return true


## The cells under a solid prop on map `m` (every prop on a cell: the pool's own `onsen` prop covers
## them all, so not prop_at), worked out once a map instance: asked each frame while wading.
static var _rocks_cache := {}
static func _rock_cells(m: MapData) -> Dictionary:
	var id := m.get_instance_id()
	if not _rocks_cache.has(id):
		var cells := {}
		for prop in m.props:
			if str(prop.get("use", "")) != "soak" and bool(prop.get("solid", true)):
				var r := Rect2i(prop.cell, prop.size)
				for y in range(r.position.y, r.end.y):
					for x in range(r.position.x, r.end.x):
						cells[Vector2i(x, y)] = true
		_rocks_cache[id] = cells
	return _rocks_cache[id]


## Out at the edge nearest the bather (they moved in the water): the soak spot whose seat is within
## reach of where they are becomes the one they get out at, `wade` what is left to cover (eased away
## while getting up). False when no edge is that near.
const EDGE_REACH := 1.3   # the wading bather keeps WADE_RING off the bank, so the seats are about a cell off
func _wade_to_edge() -> bool:
	var prop := maps.current().prop_at(soak_at + soak_facing)
	var here := bath_point()
	var best := []
	var best_d := EDGE_REACH
	for spot in soak_spots(prop, maps.current()):
		var seat := Vector2(spot[0]) + Vector2(0.5, 0.5) + Vector2(spot[1]) * shore_reach(maps.current(), spot[0], spot[1])
		var d := seat.distance_to(here)
		if d <= best_d:
			best_d = d
			best = spot
	if best.is_empty():
		return false
	soak_at = best[0]
	soak_facing = best[1]
	soak_reach = shore_reach(maps.current(), soak_at, soak_facing)
	soak_entry = shore_entry(maps.current(), soak_at, soak_facing)
	wade = here - (Vector2(soak_at) + Vector2(0.5, 0.5) + Vector2(soak_facing) * soak_reach)
	wade_facing = Vector2i.ZERO
	return true


## Out from far in the pool (no edge within EDGE_REACH): they wade by themselves along the
## shortest way through the open water (route_in_pool) to the nearest seat of a way in, then get
## up there (the user found places in Kajika-yu they could not get out from). False when no seat
## can be reached from here.
func _wade_out_far() -> bool:
	var m := maps.current()
	var prop := m.prop_at(soak_at + soak_facing)
	var seats: Array[Vector2] = []
	var by_seat := {}
	for spot in soak_spots(prop, m):
		var seat := Vector2(spot[0]) + Vector2(0.5, 0.5) + Vector2(spot[1]) * shore_reach(m, spot[0], spot[1])
		seats.append(seat)
		by_seat[seat] = spot
	var route := route_in_pool(m, bath_point(), seats)
	if route.is_empty():   # in a nook the wading grid misses: first over to open water in a straight line
		var grid := _route_grid(m)
		var near := grid.keys().filter(func(q: Vector2) -> bool: return q.distance_to(bath_point()) <= 1.5 and _line_clear(m, bath_point(), q))
		near.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(bath_point()) < b.distance_to(bath_point()))
		for q in near:
			route = route_in_pool(m, q, seats)
			if not route.is_empty():
				route.push_front(q)
				break
	if route.is_empty():
		return false
	var spot: Array = by_seat[route[-1]]
	var here := bath_point()
	soak_at = spot[0]
	soak_facing = spot[1]
	soak_reach = shore_reach(m, soak_at, soak_facing)
	soak_entry = shore_entry(m, soak_at, soak_facing)
	wade = here - (Vector2(soak_at) + Vector2(0.5, 0.5) + Vector2(soak_facing) * soak_reach)   # where they are, from the seat they get out at
	wade_route = route
	_route_out = true
	return true


## Just sat down at a way in whose seat is no place to stay (shore_reach's second try: too near the
## far bank for the low camera, or a rock between them and the eye): they wade on by themselves to
## the nearest good seat (good_seat).
func _settle_route() -> void:
	wade_route.clear()
	_route_out = false
	var m := maps.current()
	if soak_reach <= 0.0 or not soak_cfg.has("bed") or not second_try(m, soak_at, soak_facing):
		return
	wade_route = route_in_pool(m, bath_point(), good_seats(m))


## Wades along wade_route by itself at the bath's wading pace (data/baths.json `wade` of the walk),
## turned the way it goes, rings on the water and the wading sound as when moved by hand; at its end
## they get up if it was the way out.
func _route_step(delta: float) -> void:
	if wade_route.is_empty():
		return
	var speed := float(soak_cfg.get("wade", 0.5)) * WALK_PX / 16.0
	var left := speed * delta
	var from := bath_point()
	while left > 0.0 and not wade_route.is_empty():
		var to: Vector2 = wade_route[0] - bath_point()
		if to.length() <= left:
			wade += to
			left -= to.length()
			wade_route.remove_at(0)
		else:
			wade += to.normalized() * left
			left = 0.0
	var moved := bath_point() - from
	if moved.length() > 0.0001:
		wade_facing = route_facing(wade_facing, moved)
		_wade_idle = 0.0
		_wade_since += moved.length()
		if _wade_since >= float(soak_cfg.get("ring_every", 0.35)):
			_wade_since = 0.0
			waded.emit(bath_point())
	if wade_route.is_empty():
		if _route_out:
			_route_out = false
			soak_phase = "up"
		else:
			wade_facing = Vector2i.ZERO   # settled: turned to the room again, as on sitting down
		changed.emit()


## The way a bather wading by themselves faces, moving by `moved`, from `now`: turned only when the
## other axis leads by FACE_TURN (on a slant they keep the way they faced, never flicking between
## two each frame: the user saw them sway as they went).
const FACE_TURN := 1.5
static func route_facing(now: Vector2i, moved: Vector2) -> Vector2i:
	var along := Vector2i.RIGHT if moved.x > 0.0 else Vector2i.LEFT
	var across := Vector2i.DOWN if moved.y > 0.0 else Vector2i.UP
	if now == along or now == across:   # still one of the two ways it goes: kept until the other clearly leads
		var mine := absf(moved.x) if now == along else absf(moved.y)
		var other := absf(moved.y) if now == along else absf(moved.x)
		if other <= mine * FACE_TURN:
			return now
	return along if absf(moved.x) > absf(moved.y) else across


## A seat in a pool good to stay at (as a first-try way in gives): deep water all round, clear of
## the rocks, none between it and the eye, and open water SEAT_ROOM_NORTH cells behind it (the low
## soak camera looks north: nearer the far bank they read as sat in its edge, the user twice).
const SEAT_ROOM_NORTH := 2.4
const WALK_PX := 60.0   # Player.WALK_SPEED (px a second; not named here: Player names Game), test_baths checks they agree
static func good_seat(m: MapData, p: Vector2) -> bool:
	return depth_round(m, p) >= WADE_DEEP and clear_of_rocks_on(m, p) and _eye_clear(m, p) \
		and m.tile(Vector2i((p - Vector2(0, SEAT_ROOM_NORTH)).floor())) == "water"


## Is the straight way from `a` to `b` all in the water and clear of the rocks standing in it?
static func _line_clear(m: MapData, a: Vector2, b: Vector2) -> bool:
	var n := maxi(int(a.distance_to(b) / 0.1), 1)
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		if m.tile(Vector2i(p.floor())) != "water" or not clear_of_rocks_on(m, p):
			return false
	return true


## The points of the pool's wading grid (ROUTE_STEP apart) that are good seats, once a map.
static var _good_cache := {}
static func good_seats(m: MapData) -> Array[Vector2]:
	var id := m.get_instance_id()
	if not _good_cache.has(id):
		var out: Array[Vector2] = []
		for p in _route_grid(m):
			if good_seat(m, p):
				out.append(p)
		_good_cache[id] = out
	return _good_cache[id]


## The pool's wading grid on map `m`: every point ROUTE_STEP apart where a bather may wade (deep all
## round, clear of the rocks), once a map instance.
const ROUTE_STEP := 0.25
static var _grid_cache := {}
static func _route_grid(m: MapData) -> Dictionary:
	var id := m.get_instance_id()
	if not _grid_cache.has(id):
		var pts := {}
		for y in m.h:
			for x in m.w:
				if m.tile(Vector2i(x, y)) != "water":
					continue
				for j in 4:
					for i in 4:
						var p := Vector2(x + (i + 0.5) * ROUTE_STEP, y + (j + 0.5) * ROUTE_STEP)
						if depth_round(m, p) >= WADE_DEEP and clear_of_rocks_on(m, p):
							pts[p] = true
		_grid_cache[id] = pts
	return _grid_cache[id]


## The grid point nearest `p` among the eight round its snapped place and itself, else INF.
static func _grid_near(grid: Dictionary, p: Vector2) -> Vector2:
	var half := Vector2(0.5, 0.5) * ROUTE_STEP
	var snapped := ((p - half) / ROUTE_STEP).round() * ROUTE_STEP + half
	var best := Vector2.INF
	for o in [Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)]:
		var q: Vector2 = snapped + o * ROUTE_STEP
		if grid.has(q) and (best == Vector2.INF or q.distance_to(p) < best.distance_to(p)):
			best = q
	return best


## The shortest way (a list of points ending at the goal reached) through the open water of map `m`
## from `from` to the nearest of `goals`, over the wading grid (eight ways a step); [] when none can
## be reached. A goal counts when a grid point lies within a step of it.
const ROUTE_WAYS := [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1)]
static func route_in_pool(m: MapData, from: Vector2, goals: Array[Vector2]) -> Array[Vector2]:
	var grid := _route_grid(m)
	var ends := {}
	for g in goals:
		var q := _grid_near(grid, g)
		if q != Vector2.INF and not ends.has(q):
			ends[q] = g
	var start := _grid_near(grid, from)
	if start == Vector2.INF or ends.is_empty():
		return []
	var came := {start: start}
	var cost := {start: 0.0}
	var open: Array[Vector2] = [start]
	var done := {}
	var found := Vector2.INF
	while not open.is_empty():
		var bi := 0
		for i in open.size():
			if cost[open[i]] < cost[open[bi]]:
				bi = i
		var c: Vector2 = open[bi]
		open.remove_at(bi)
		done[c] = true
		if ends.has(c):
			found = c
			break
		for o in ROUTE_WAYS:
			var n: Vector2 = c + o * ROUTE_STEP
			if not grid.has(n) or done.has(n):
				continue
			var nc: float = cost[c] + o.length()
			if not cost.has(n) or nc < cost[n]:
				if not cost.has(n):
					open.append(n)
				cost[n] = nc
				came[n] = c
	if found == Vector2.INF:
		return []
	var path: Array[Vector2] = [ends[found]]
	var c := found
	while c != start:
		path.push_front(c)
		c = came[c]
	return _straighten(m, from, path)


## The route's grid steps pulled straight (a point dropped while the way past it stays in deep water
## clear of the rocks), so the bather wades in a few straight legs, not a stair of the grid's eight
## ways (the user saw them sway).
static func _straighten(m: MapData, from: Vector2, path: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var at := from
	var i := 0
	while i < path.size():
		var j := path.size() - 1
		while j > i and not _wade_line(m, at, path[j]):
			j -= 1
		out.append(path[j])
		at = path[j]
		i = j + 1
	return out


## Is the straight way from `a` to `b` deep all round and clear of the rocks (as wade_ok) the whole way?
static func _wade_line(m: MapData, a: Vector2, b: Vector2) -> bool:
	var n := maxi(int(a.distance_to(b) / 0.1), 1)
	for k in range(1, n):
		var p := a.lerp(b, float(k) / n)
		if depth_round(m, p) < WADE_DEEP or not clear_of_rocks_on(m, p):
			return false
	return true


## The bath's hour run out at once: what the clock has not yet run of it (soak_owed) passes now (on
## leaving the map, out of sight, so no bather is seen to jump).
func soak_owed_paid() -> void:
	var rest := soak_owed
	soak_owed = 0
	pass_minutes(rest)


## How far sat down now, eased: 0 standing .. 1 sat with the feet in the water.
func soak_amount() -> float:
	return smoothstep(0.0, 1.0, soak_t) if soaking_now else 0.0


## Steps the sitting down and the getting up by `delta` seconds: the feet go in (soak_in) as he
## settles; up again, he is free (not soaking).
func _soak_step(delta: float) -> void:
	_glide_step()
	match soak_phase:
		"down":
			soak_t = minf(soak_t + delta / _soak_seconds("sit_seconds", 0.7), 1.0)
			if soak_t >= 1.0:
				soak_phase = "sit"
				_settle_route()
				var sfx := get_node_or_null("/root/Sfx")   # not named: tests load this script without the autoload
				if sfx != null and bool(soak_cfg.get("splash", true)):   # a bench: no water
					sfx.play("soak_in")
		"sit":
			_route_step(delta)
		"up":
			wade = wade.move_toward(Vector2.ZERO, delta * 3.0)   # to the edge they get out at
			soak_t = maxf(soak_t - delta / _soak_seconds("stand_seconds", 0.5), 0.0)
			if soak_t <= 0.0:
				_stand_up_now()
				changed.emit()


## Getting in or out of a pool from its shore (soak_reach): the stretch waded in the bathing pose
## between where the deep bed starts and the seat reads as wading, not a slide (the user): a
## ring on the water every `ring_every` cells (Game.waded) and the wading sound held while it moves.
var _glide_x := -1.0
func _glide_step() -> void:
	if soak_reach <= 0.0 or soak_phase == "sit":
		_glide_x = -1.0
		return
	var x := _soak_path(false).x
	if _glide_x >= 0.0 and x > soak_entry + 0.01 and not is_equal_approx(x, _glide_x):
		_wade_idle = 0.0
		_wade_since += absf(x - _glide_x)
		if _wade_since >= float(soak_cfg.get("ring_every", 0.35)):
			_wade_since = 0.0
			waded.emit(Vector2(soak_at) + Vector2(0.5, 0.5) + Vector2(soak_facing) * x + wade)
	_glide_x = x


## Up from the footbath at once (a map change, the night, a new game).
func _stand_up_now() -> void:
	wade_route.clear()
	_route_out = false
	wade = Vector2.ZERO
	wade_facing = Vector2i.ZERO
	soaking_now = false
	soak_phase = ""
	soak_t = 0.0
	soak_cfg = ashiyu   # the next soak names its own (Game.soak); the footbath's by default


## How far the sitting farmer is drawn from his spot toward the tub he faces, in cells (data/ashiyu.json
## `seat`): at its edge, the feet in the water; seen from behind (`back`: facing up or left) on the
## rim itself (`seat_back`). 0 when not soaking.
func soak_seat(back := false) -> float:
	if not soaking_now:
		return 0.0
	return _soak_path(back).x


## Where the sitting farmer is along the way to the seat, for soak_t now: x the seat (cells toward
## the tub), y the lift (units), eased between the keys of data/ashiyu.json `sit_path` (from behind
## `sit_path_back`) so he never jumps; at soak_t 1 the `seat` / `lift` (`seat_back` / `lift_back`).
func _soak_path(back: bool) -> Vector2:
	var keys := _soak_keys(back)
	if keys.is_empty():
		return Vector2(float(soak_cfg.get("seat_back" if back else "seat", 0.8)), float(soak_cfg.get("lift_back" if back else "lift", 0.0))) * soak_t
	var i := _soak_key_at(keys)
	var a: Array = keys[i]
	if i >= keys.size() - 1:
		return Vector2(_key_x(keys, i), float(a[2]))
	var b: Array = keys[i + 1]
	if b.size() > 4 and str(b[4]) == "cut":   # a key changed to at once (a new picture whose own height differs): held until it
		return Vector2(_key_x(keys, i), float(a[2]))
	var u := smoothstep(0.0, 1.0, (soak_t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001))
	return Vector2(lerpf(_key_x(keys, i), _key_x(keys, i + 1), u), lerpf(float(a[2]), float(b[2]), u))


## Key `i`'s x (cells out from the cell they got in from): a number as written, or for a pool's
## shore spot "entry" where the deep bed starts on its line (soak_entry) and "seat" its own seat
## (seat_reach); without a shore spot both are the bath's `seat`.
func _key_x(keys: Array, i: int) -> float:
	var x: Variant = keys[i][1]
	if x is String:
		if x == "entry" and soak_entry > 0.0:
			return soak_entry
		return seat_reach()
	return float(x)


## How long getting in (`sit_seconds`) or out (`stand_seconds`) takes: `per_cell` more for every
## cell a pool's shore spot sits past the bath's `seat`.
func _soak_seconds(key: String, fallback: float) -> float:
	var extra := maxf(soak_reach - float(soak_cfg.get("seat", 1.0)), 0.0) * float(soak_cfg.get("per_cell", 0.0)) if soak_reach > 0.0 else 0.0
	return maxf(float(soak_cfg.get(key, fallback)) + extra, 0.01)


func _soak_keys(back: bool) -> Array:
	return soak_cfg.get("sit_path_back" if back and soak_cfg.has("sit_path_back") else "sit_path", [])


## The key the stretch of the way at soak_t starts from.
func _soak_key_at(keys: Array) -> int:
	var i := 0
	while i < keys.size() - 1 and soak_t >= float(keys[i + 1][0]):
		i += 1
	return i


## Are the feet in the water now (sat, past data/ashiyu.json `feet_in`; from the front)?
func feet_in() -> bool:
	return soaking_now and soak_cfg.has("feet_in") and soak_t >= float(soak_cfg.feet_in)   # a bath has no feet showing


## How far the sitting farmer is raised in 3D (data/ashiyu.json `lift`, `lift_back` from behind,
## units): the hips at the bench's height, only the feet and shins under the water's top. 0 when not
## soaking.
func soak_lift(back := false) -> float:
	if not soaking_now:
		return 0.0
	var lift := _soak_path(back).y
	if soak_cfg.has("bed"):   # a pool in the ground (Kajika-yu): never below the ground over its bank's slope (it would hide them); over the deep bed they stand in the water to the waist, the bed and the water hiding their legs
		var under := ground_under(Vector2(soak_at) + Vector2(0.5, 0.5) + Vector2(soak_facing) * _soak_path(back).x + wade)
		if under > -float(soak_cfg.bed) * WADE_DEEP:
			lift = maxf(lift, under)
	return lift


## The ground's height (units) at `p` (cells) on this map for a bath with a `bed` (data/baths.json):
## on a soft pond's water its bank or bed (PondShape.sink times `bed`), else the land, 0.
func ground_under(p: Vector2) -> float:
	var m := maps.current() if maps != null else null
	if m == null or m.tile(Vector2i(p.floor())) != "water":
		return 0.0
	var pond := PondShape.of(m, m.look(Vector2i(p.floor())))
	return -float(soak_cfg.get("bed", 0.35)) * (pond.sink(p) if pond != null else 1.0)


## Where one sits at footbath prop `prop`: before the middle of each long side, facing the tub
## ([cell, facing] pairs); the ends and corners are no seats (the user saw the farmer sat at a
## corner by a post). A bath with `seats` "front" (the sento's tub): every cell before its front;
## "shore" (Kajika-yu's pool in the ground, map `m`): every dry, open cell beside one of its water cells.
static var _spots_cache := {}
static func soak_spots(prop: Dictionary, m: MapData = null) -> Array:
	var cell := Vector2i(prop.cell)
	var size := Vector2i(prop.get("size", [1, 1]))
	var out := []
	if str(prop.get("seats", "")) == "shore" and m != null:   # a pool in the ground (Kajika-yu): in from any dry cell beside its water
		var key := "%d|%d,%d" % [m.get_instance_id(), cell.x, cell.y]   # worked out once a map (shore_reach's cache)
		if _spots_cache.has(key):
			return (_spots_cache[key] as Array).duplicate()
		for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN]:   # the front first (stood below the water, facing up)
			for y in range(cell.y, cell.y + size.y):
				for x in range(cell.x, cell.x + size.x):
					var wc := Vector2i(x, y)
					var at: Vector2i = wc - d
					if m.tile(wc) == "water" and m.in_bounds(at) and m.tile(at) != "water" and not m.is_solid(at) and shore_reach(m, at, d) > 0.0:
						out.append([at, d])
		_spots_cache[key] = out.duplicate()
		return out
	if str(prop.get("seats", "")) == "front":   # a bath against the back wall: in from any cell before its front, facing it
		for x in range(cell.x, cell.x + size.x):
			out.append([Vector2i(x, cell.y + size.y), Vector2i.UP])
		return out
	if size.x >= size.y:   # along x: the north and south sides
		var mid := cell.x + size.x / 2
		out.append([Vector2i(mid, cell.y - 1), Vector2i.DOWN])
		out.append([Vector2i(mid, cell.y + size.y), Vector2i.UP])
	else:
		var mid := cell.y + size.y / 2
		out.append([Vector2i(cell.x - 1, mid), Vector2i.RIGHT])
		out.append([Vector2i(cell.x + size.x, mid), Vector2i.LEFT])
	return out


## A pool's shore spot: how far out (cells from the middle of bank cell `at`, along `d`) the bather
## sits, the first point from 1 on where the water is deep all round them and clear of the rocks
## standing in it (as wading: depth_round, clear_of_rocks_on), the way out to it clear of the rocks
## too; -1 when there is none within SHORE_REACH_MOST (no way in there: behind the lantern's rock,
## the user found a nook). So they never sit against the bank (the user saw them sunk in its edge).
const SHORE_REACH_LEAST := 1.9   # at least 1.4 cells out past the water's edge: open water between them and the bank
const SHORE_REACH_TO_EYE := 2.9   # in from the far (north) shore, facing the eye: the low soak camera (pitch 13) sees the bank behind them; under about 2.4 cells off it the bank stood behind their head and shoulders and they read as sat in its edge (the user, twice)
const SHORE_REACH_MOST := 3.6
const SHORE_REACH_FIRST := 1.4   # a second-try way in: sat no nearer the bank than this, then waded on
const EYE_WAY := Vector2(0.7071, 0.7071)   # toward the play and soak cameras (south-east, yaw 45)


## No rock standing in the water between seat `p` and the camera within 1.6 cells (one would hide
## the bather sat behind it, read as sunk: Kajika-yu's boulder before the north shore).
static func _eye_clear(m: MapData, p: Vector2) -> bool:
	for t in [0.5, 1.0, 1.6]:
		if not clear_of_rocks_on(m, p + EYE_WAY * t):
			return false
	return true
## Where on the way out from bank cell `at` along `d` the deep bed starts (the pool's sink there
## at least WADE_DEEP; from 1 cell, never past the spot's reach): walked to, then waded.
static func shore_entry(m: MapData, at: Vector2i, d: Vector2i) -> float:
	var reach := shore_reach(m, at, d)
	var x := 1.0
	while x < reach:
		var p := Vector2(at) + Vector2(0.5, 0.5) + Vector2(d) * x
		var pond := PondShape.of(m, m.look(Vector2i(p.floor()))) if m.tile(Vector2i(p.floor())) == "water" else null
		if pond != null and pond.sink(p) >= WADE_DEEP:
			return x
		x += 0.05
	return reach


## shore_reach worked out once a map (by the MapData's instance: a map loaded again is new):
## every way in steps out through the pool against every prop, about 150 ms for the pool's
## spots, and the action hints ask each frame (the user felt the game stutter by the pool).
static var _reach_cache := {}
static var _second_cache := {}
static func shore_reach(m: MapData, at: Vector2i, d: Vector2i) -> float:
	var key := "%d|%d,%d|%d,%d" % [m.get_instance_id(), at.x, at.y, d.x, d.y]
	if not _reach_cache.has(key):
		var r := _shore_reach_now(m, at, d)   # a second try comes back as -(its reach) - 10
		_second_cache[key] = r <= -10.0
		_reach_cache[key] = -r - 10.0 if r <= -10.0 else r
	return _reach_cache[key]


## Is the way in from `at` along `d` a second try (shore_reach's first deep water, no good seat on
## its line): waded on to a good seat once sat (Game._settle_route)?
static func second_try(m: MapData, at: Vector2i, d: Vector2i) -> bool:
	shore_reach(m, at, d)
	return _second_cache["%d|%d,%d|%d,%d" % [m.get_instance_id(), at.x, at.y, d.x, d.y]]


static func _shore_reach_now(m: MapData, at: Vector2i, d: Vector2i) -> float:
	var from := Vector2(at) + Vector2(0.5, 0.5)
	var least := SHORE_REACH_TO_EYE if d == Vector2i.DOWN else SHORE_REACH_LEAST
	var x := 0.6
	var first := -1.0   # the first deep water on the line past SHORE_REACH_FIRST, clear of the rocks up to it
	while x <= SHORE_REACH_MOST + 0.001:
		var p := from + Vector2(d) * x
		if not clear_of_rocks_on(m, p):
			break
		if first < 0.0 and x >= SHORE_REACH_FIRST - 0.001 and depth_round(m, p) >= WADE_DEEP:
			first = x
		if x >= least - 0.001 and depth_round(m, p) >= WADE_DEEP and _eye_clear(m, p):
			return x
		x += 0.1
	# No good seat on the line (a rock past the first deep water or between it and the eye, or the far
	# bank too near): in to the first deep water all the same, then waded on to a good seat by
	# themselves (Game._settle_route; the user found shore cells with no way in). Coded as
	# -(reach) - 10 for shore_reach to tell it apart (second_try).
	return -first - 10.0 if first > 0.0 else -1.0


## May the farmer on `origin` facing `facing` sit at the footbath in front (one of its soak_spots)?
func can_soak_at(origin: Vector2i, facing: Vector2i) -> bool:
	var prop := maps.current().prop_at(origin + facing)
	return str(prop.get("use", "")) == "soak" and soak_spots(prop, maps.current()).has([origin, facing])


## Is the farmer wrapped in a bathing towel now (in_towel, or anywhere on a towel map)?
func wearing_towel() -> bool:
	var m := maps.current() if maps != null else null
	return in_towel or (m != null and m.towel == "always")


## The sento's changing room (a prop with "use": "change", the basket shelf): the clothes into a
## basket and a towel round the farmer, or dressed again (data/baths.json `changing`). Only on a
## map where a towel may be worn (`towel`); not while holding something. Says what happened; returns whether it changed.
func change_clothes() -> bool:
	var say: Dictionary = baths.get("changing", {})
	if holding() or cradling():
		message.emit(str(say.get("hands", "")))
		return false
	if maps.current().towel == "":
		return false
	in_towel = not in_towel
	FarmerLooks.towel = wearing_towel()
	changed.emit()
	message.emit(str(say.get("to_towel" if in_towel else "to_clothes", "")))
	return true


## The soak data for soak prop `prop`: its bath's in data/baths.json (`bath`), else the footbath's.
func soak_config(prop: Dictionary) -> Dictionary:
	var id := str(prop.get("bath", ""))
	return baths.get(id, ashiyu) if id != "" else ashiyu


## The way the soaking farmer is drawn facing: in a bath they turn to face the room once sat in the
## water (data/baths.json `turn` from `turn_at`) and face away from the tub getting out (the user
## saw them back out); else the way they went in (soak_facing).
func soak_look() -> Vector2i:
	var turn := str(soak_cfg.get("turn", ""))
	if soaking_now and turn != "" and soak_phase == "up":
		return -soak_facing   # getting out: turned away from the tub, stepping out forwards (not backing out)
	if soaking_now and soak_phase == "sit" and wade_facing != Vector2i.ZERO:
		return wade_facing   # moved in the water: facing the way they went
	if soaking_now and turn != "" and soak_t >= float(soak_cfg.get("turn_at", 1.0)):
		return DEMO_FACINGS.get(turn, soak_facing)
	return soak_facing


## Runs the clock on by `n` minutes at once, as if they had passed (a bath's hour; even indoors,
## where the clock stands): every minute's own work, the hour's news, the payout, the night.
func pass_minutes(n: int) -> void:
	for i in maxi(n, 0):
		_tick_minute()


## The pose that holds the farmer still now (FarmerAnim's `eating`): eat / drink, "soak" at the
## footbath, else "".
func still_pose() -> String:
	if eat_pose != "":
		return eat_pose
	if not soaking():
		return ""
	# The pose of the key this stretch of the way starts from (data/ashiyu.json sit_path): a few steps,
	# bending, sat on the bench, the legs lifting and swung over the rim, the feet in.
	var keys := _soak_keys(soak_facing == Vector2i.UP or soak_facing == Vector2i.LEFT)
	if keys.is_empty():
		return "soak"
	return str(keys[_soak_key_at(keys)][3])


## The farmer's pose at the goldfish tub (FarmerAnim): "scoop" while the scoop game is on,
## "scoop_lift" just after a dip, "" when no scoop game is going on.
func scoop_pose() -> String:
	if not scooping:
		return ""
	return "scoop_lift" if scoop_lifted else "scoop"


## A tool swing starts: the farmer's swing_<tool> pose, raised for data/tool_fx.json
## swing.windup, then the blow. On the hit (the blow frame's start) `land` is called, if given:
## it works the cells (the rule's result, the tool's sound) and returns the bursts
## (ToolFxRules.burst) to send out on tool_fx, else `bursts` go out (the empty ones are left out).
## A swing still in the air lands first (finish_swing). The swing remembers its map and mine
## floor: if either changed before the hit (nothing calls finish_swing then), it lands on nothing.
## The farmer stands still until it ends (Player).
func start_swing(tool: String, bursts: Array, land := Callable()) -> void:
	finish_swing()
	swing = {"tool": tool, "time": 0.0, "bursts": _bursts_of(bursts), "hit": false, "land": land,
		"map": maps.id, "floor": maps.mine_floor}


static func _bursts_of(bursts: Variant) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	if bursts is Array:
		for b in bursts:
			if b is Dictionary and not b.is_empty():
				list.append(b)
	return list


## Is a tool swing playing?
func swinging() -> bool:
	return not swing.is_empty()


## The farmer's pose on a tool swing (FarmerAnim): "swing_<tool>"; while the button is held to
## charge a tool (charge_tool), its wind-up; "" when neither.
func swing_pose() -> String:
	var tool := str(swing.tool) if swinging() else charge_tool
	return "swing_" + tool if tool in FigureArt.SWING_TOOLS else ""


## The swing's frame: 0 the wind-up (also while charging), 1 the blow (from the hit on).
func swing_frame() -> int:
	return 1 if swinging() and swing.hit else 0


## Plays `delta` seconds of the swing: on reaching the hit it lands (_hit_swing), at the end it stops.
func swing_step(delta: float) -> void:
	if not swinging():
		return
	var t := ToolFxRules.swing_times()
	swing.time += delta
	if not swing.hit and swing.time >= t.windup:
		_hit_swing()
	if swinging() and swing.time >= t.windup + t.blow:
		swing = {}


## The hit: the cells are worked (`land`) unless the map or the mine floor changed since the
## press, then the bursts go out.
func _hit_swing() -> void:
	var s := swing
	s.hit = true
	var list: Array[Dictionary] = s.bursts
	var land: Callable = s.get("land", Callable())
	if land.is_valid():
		list = []
		if maps.id == s.map and maps.mine_floor == s.floor:
			list = _bursts_of(land.call())
	for b in list:
		tool_fx.emit(b)


## Lands a swing still in the air at once and ends it (the hit's work and bits as on the blow
## frame): before a new swing, an action, a map change, the day's end or a save, and in tests
## that want the result without stepping the clock.
func finish_swing() -> void:
	if not swinging():
		return
	if not swing.hit:
		_hit_swing()
	swing = {}


## Is the eat / drink pose playing?
func eating() -> bool:
	return eat_pose != ""


## Plays `delta` seconds of the eat pose; it ends at 0.
func _eat_step(delta: float) -> void:
	eat_left -= delta
	if eat_left <= 0.0:
		eat_left = 0.0
		eat_pose = ""


func _ate(ok: bool, note: String) -> Dictionary:
	message.emit(note)
	return {"ok": ok, "note": note}


## Sound key for eating food `id`: "drink" or "eat" (both in data/sfx.json).
func eat_sound(id: String) -> String:
	return item_sound("food:" + id)


## Sound key for eating any edible `item`.
func item_sound(item: String) -> String:
	return "drink" if food_info(item).get("drink", false) else "eat"


# --- cooking (data/recipes.json, Cooking) ----------------------------------

## E at the kitchen corner's stove or cupboard: the cooking screen, once the kitchen is built.
func open_cooking() -> bool:
	if not has_built("kitchen"):
		message.emit("There's no kitchen here yet.")
		return false
	cooking_requested.emit()
	return true


## Cooks recipe `id` once (Cooking.cook): needs the kitchen, the recipe known and its kitchen
## tools owned (kitchen_tools); the
## ingredients come from the rucksack, the hand and the chest, the dishes go into the
## rucksack. Returns {ok, note}.
func cook(id: String) -> Dictionary:
	var name := String(foods.get(id, {}).get("name", id))
	if not has_built("kitchen"):
		return {"ok": false, "note": "There's no kitchen here yet."}
	if not Cooking.known(id, flags):
		return {"ok": false, "note": "You don't know how to make that yet."}
	var lack := Cooking.missing_tools(id, kitchen_tools)
	if not lack.is_empty():
		var names := lack.map(func(t: String) -> String: return Cooking.a_tool(t))
		return {"ok": false, "note": "You need %s for that." % Lang.list(names)}
	var r := Cooking.cook(id, inventory)
	changed.emit()
	match r.result:
		"cooked":
			var n := Cooking.makes(id)
			return {"ok": true, "note": "Made %s x%d." % [name.to_lower(), n] if n > 1 else "Made %s." % name.to_lower()}
		"missing":
			return {"ok": false, "note": "Not enough to make %s." % name.to_lower()}
		"full":
			return {"ok": false, "note": "No room in the rucksack for it."}
	return {"ok": false, "note": "No such recipe."}


# --- the ending (data/ending.json, Ending) -----------------------------------

const FIELD_TOOLS: Array[String] = ["hoe", "can", "sickle", "hammer", "axe"]
const START_MONEY := 500

## What every new game measures before any work: nothing, and the recipes known from the start.
func start_values() -> Dictionary:
	var v := {}
	for m in Ending.MEASURES:
		v[m] = 0
	v.recipes_known = Cooking.known_ids({}).size()
	return v


## The numbers the village record grades (Ending.MEASURES), measured from this run.
func ending_values() -> Dictionary:
	var value := 0
	var kinds := 0
	for id in shipped:
		value += int(shipped[id]) * sell_price(id)
		if crops.has(id):
			kinds += 1
	var cared := 0
	for a in animals.list:
		if int(a.happy) * 2 >= animals.happy_max():
			cared += 1
	var hearts := 0
	for id in Villagers.friends():
		hearts += affection.band(id)
	# The villagers without hearts the farmer has come to know (ending.json neighbour_band).
	var known := 0
	for id in Villagers.all():
		if not Villagers.friends().has(id) and affection.band(id) >= int(Ending.data().get("neighbour_band", 1)):
			known += 1
	var levels := 0
	for t in FIELD_TOOLS:
		levels += maxi(int(tool_levels.get(t, 1)) - 1, 0)
	return {"shipped_value": value, "crop_kinds": kinds, "animal_care": cared, "heart_bands": hearts,
		"neighbours_known": known, "mine_deepest": mine_deepest, "fish_kinds": fish_caught.size(), "house_built": house_rooms(),
		"tool_levels": levels, "contest_wins": int(flags.get("contest_wins", 0)),
		"recipes_known": Cooking.known_ids(flags).size()}


## The field's numbers for the record's look back (Ending.FIELD_MEASURES).
func field_counts() -> Dictionary:
	var debris := 0
	var tilled := 0
	for d in farm.cells:
		if int(d.obj) != FarmGrid.Obj.NONE:
			debris += 1
		if d.tilled:
			tilled += 1
	return {"debris": debris, "tilled": tilled, "money": money}


## The record for this run (Ending.grade).
func ending_record(values := ending_values()) -> Dictionary:
	var points := {}
	for id in Villagers.friends():
		points[id] = affection.of(id)
	return Ending.grade(values, points)


## The `ending` event step: grades the run, puts the first day and the last page beside it
## (Ending.compare), writes this year's page (year_pages), sets the flags the lines branch on
## (ending_rank_<n>, ending_friend_<id>, record_first for year 2's first page, record_more with
## more stars than it; earlier ones cleared, record_due too) and opens the EndingScreen.
## `page`: "ending" (year 3, the full record) or "year" (the yearly page).
## ending_open stays true until the screen is closed; with no screen it never opens.
func show_ending(page := "ending") -> Dictionary:
	var values := ending_values()
	var field := field_counts()
	var r := Ending.compare(ending_record(values), first_day, Ending.last_page(year_pages, year), field)
	r.page = page
	r.year = year
	r.spouse = _spouse_line(page)
	year_pages[year] = Ending.page_of(year, values, field, r)
	for k in flags.keys():
		if String(k).begins_with("ending_rank_") or String(k).begins_with("ending_friend_") \
				or k in ["record_due", "record_first", "record_more"]:
			flags.erase(k)
	flags["ending_rank_%d" % r.rank] = true
	flags["ending_friend_" + r.friend] = true
	if r.first and year <= 2:
		flags["record_first"] = true
	elif not r.first and r.gained_stars > 0:
		flags["record_more"] = true
	if not ending_requested.get_connections().is_empty():
		ending_open = true
		ending_requested.emit(r)
	return r


## An event's `child` step: "news" (child_news) or "birth" (child_born, and child_name from the
## name the scene's choice set), on today's day number (Child.event_step).
func child_event(step: String) -> void:
	Child.event_step(flags, step, day_number())
	changed.emit()


## The married farmer's spouse helps this morning (Marriage.help, data/marriage.json help):
## a few dry plots watered on a fair day, the coop's feed box topped up from the stock.
## Returns what the farmer is told on stepping out ("" single, or nothing was done).
func spouse_help() -> String:
	var done := Marriage.help(flags, farm, animals, weather_today, beds() if "greenhouse" in house_built else null)
	var id := Marriage.spouse(flags)
	return Marriage.help_text(done, String(Villagers.all().get(id, {}).get("name", id)))


## The child's morning help (Child.help, data/child.json help): from the child stage and
## heart band 5, on a dry day, a weed or two pulled in the field. Returns what the farmer is
## told on stepping out, after the spouse's line ("" when nothing was pulled).
func child_help() -> String:
	return Child.help_text(Child.help(flags, farm, affection.band(Child.ID), weather_today), Child.child_name(flags))


## The record's line for a married farmer ("" single; Ending.spouse_line): the spouse's name
## and the day the wedding was set for (Marriage.DAY, kept after the wedding), then the child's
## name once born (Ending.child_part: on the yearly page with how far they have grown).
func _spouse_line(page := "ending") -> String:
	var id := Marriage.spouse(flags)
	if id == "":
		return ""
	var n: Variant = flags.get(Marriage.DAY)
	var day_text := short_date_of(int(n)) if n is int or n is float else ""
	var kid := Ending.child_part(Child.child_name(flags), Child.stage(flags, day_number()), page) if Child.is_born(flags) else ""
	return Ending.spouse_line(id, String(Villagers.all().get(id, {}).get("name", id)), day_text, Ending.data(), kid)


# --- fatigue and tired states (data/body.json) -----------------------------

const FATIGUE_MAX := 100
const BODY_STATES: Array[String] = ["fine", "tired", "exhausted"]


func add_fatigue(n: int) -> void:
	fatigue = clampi(fatigue + n, 0, FATIGUE_MAX)


## Extra fatigue a swing costs now: rain or storm, late evening, after midnight.
func work_fatigue() -> int:
	var w: Dictionary = body.get("work", {})
	var n := 0
	if weather_today == "rain" or weather_today == "storm":
		n += int(w.get("rain", 0))
	if hour >= int(w.get("late_from_hour", 22)):
		n += int(w.get("late", 0))
	elif hour < 6:
		n += int(w.get("after_midnight", 0))
	return n


## "fine", "tired" or "exhausted": the worst state whose fatigue or stamina mark is reached.
func body_state() -> String:
	var states: Dictionary = body.get("states", {})
	for s in ["exhausted", "tired"]:
		var r: Dictionary = states.get(s, {})
		if r.is_empty():
			continue
		if fatigue >= int(r.fatigue) or stamina * 100 <= int(r.stamina_pct) * max_stamina:
			return s
	return "fine"


## Walking speed factor for the current state (1.0 when fine).
func speed_factor() -> float:
	return float(body.get("states", {}).get(body_state(), {}).get("speed", 1.0))


func can_run() -> bool:
	return body_state() != "exhausted"


## Fatigue lost in bed from h:m until 6:00: more hours in bed, more rest.
func sleep_rest(h: int, m: int) -> int:
	var minutes := posmod(6 * 60 - (h * 60 + m), 24 * 60)
	if minutes == 0:
		minutes = 24 * 60
	var r: Dictionary = body.get("sleep", {})
	return int(r.get("base", 0)) + int(r.get("per_hour", 0)) * minutes / 60


## The hour the farmer wakes after going to bed at `bed_hour` with fatigue `f`.
func wake_hour(f: int, bed_hour: int) -> int:
	var over: Dictionary = body.get("oversleep", {})
	var wake := 6
	for pair in over.get("fatigue", []):
		if f >= int(pair[0]):
			wake = maxi(wake, int(pair[1]))
	return maxi(wake, int(over.get("bed_hour", {}).get(str(bed_hour), 6)))


## Every minute: fatigue at the top collapses the farmer; a worse tired state says so once.
func check_body() -> void:
	if fatigue >= FATIGUE_MAX:
		collapse()
		return
	var s := body_state()
	if BODY_STATES.find(s) > BODY_STATES.find(_shown_state):
		message.emit(String(body.states[s].get("message", "")))
	_shown_state = s


# --- tool levels and charging ----------------------------------------------

## Every tool with levels back to level 1 with no experience (a new game).
func reset_tool_levels() -> void:
	tool_levels = {}
	tool_exp = {}
	for tool in leveled_tools():
		tool_levels[tool] = 1
		tool_exp[tool] = 0


## The tools that have levels: the charging tools (data/tools.json), then the rod, whose
## levels are bite factors in data/fish.json (raised only by the smithy, no experience).
func leveled_tools() -> Array[String]:
	var out: Array[String] = []
	out.assign(tools_data.get("tools", {}).keys())
	if not rod_rule().get("bite_factor", []).is_empty():
		out.append("rod")
	return out


func rod_rule() -> Dictionary:
	return fish_data.get("rod", {})


## How much the rod's level multiplies the bite chance (1 without levels).
func rod_bite_factor() -> float:
	var f: Array = rod_rule().get("bite_factor", [])
	return float(f[tool_level("rod") - 1]) if f.size() > 0 else 1.0


## Experience one swing gives: "work" when it changed a cell, "miss" when it hit nothing.
## A use that never swung (too tired, empty can) gives nothing and doesn't call this.
func swing_exp(worked: bool) -> int:
	return int(tools_data.get("exp_per_swing", {}).get("work" if worked else "miss", 0))


## Total experience the tool needs to go from `level` to the next one (-1 at the top level).
func exp_for_next_level(tool: String, level: int) -> int:
	var steps: Array = tools_data.get("tools", {}).get(tool, {}).get("exp_to_level", [])
	if level < 1 or level >= tool_max_level(tool) or level > steps.size():
		return -1
	return int(steps[level - 1])


## Adds experience to a tool and raises its level at each threshold it passes. The total is
## kept at most at the last threshold, so a level-5 tool's number stops growing.
func add_tool_exp(tool: String, amount: int) -> void:
	if not tools_data.get("tools", {}).has(tool) or tool_max_level(tool) == 0 or amount <= 0:
		return
	var steps: Array = tools_data.tools[tool].get("exp_to_level", [])
	var top := int(steps.back()) if steps.size() > 0 else 0
	tool_exp[tool] = mini(int(tool_exp.get(tool, 0)) + amount, top)
	while true:
		var need := exp_for_next_level(tool, tool_level(tool))
		if need < 0 or tool_exp[tool] < need:
			break
		raise_tool_level(tool)


## One level up for a tool (experience now; the blacksmith later calls this too).
## Returns false when the tool is already at its top level.
func raise_tool_level(tool: String) -> bool:
	var lv := tool_level(tool)
	if tool_max_level(tool) == 0 or lv >= tool_max_level(tool):
		return false
	tool_levels[tool] = lv + 1
	var rule: Dictionary = tools_data.tools.get(tool, rod_rule() if tool == "rod" else {})
	message.emit(Lang.join([String(rule.get("level_up", "Tool level %d!")) % (lv + 1), str(_master().get("level_up", "")) if is_master(tool) else ""]))
	changed.emit()
	return true


## How many levels a tool has (0 for one without levels, like the seed bag).
func tool_max_level(tool: String) -> int:
	if tool == "rod":
		return rod_rule().get("bite_factor", []).size()
	return tools_data.get("tools", {}).get(tool, {}).get("max_charge", []).size()


func tool_level(tool: String) -> int:
	return clampi(int(tool_levels.get(tool, 1)), 1, maxi(tool_max_level(tool), 1))


## The highest charge step the tool's level allows (0 = taps only).
func max_charge(tool: String) -> int:
	if not tools_data.get("tools", {}).has(tool) or tool_max_level(tool) == 0:
		return 0
	return int(tools_data.tools[tool].max_charge[tool_level(tool) - 1])


## Charge steps reached after holding the button for `seconds`.
func charge_after(tool: String, seconds: float) -> int:
	var step := float(tools_data.get("charge_seconds", 0.6))
	return mini(int(seconds / step), max_charge(tool))


## One charge step's rule: {area, stamina, hits?}. The charge is kept within the tool level.
func charge_rule(tool: String, charge: int) -> Dictionary:
	return tools_data.tools[tool].charges[clampi(charge, 0, max_charge(tool))]


## Stamina a swing at `charge` costs: the charge step's, cut for a tool at the master level
## (data/tools.json master: stamina_pct, rounded up, at least 1).
func swing_stamina(tool: String, charge: int) -> int:
	var n := int(charge_rule(tool, charge).stamina)
	return ceili(n * int(_master().get("stamina_pct", 100)) / 100.0) if is_master(tool) and n > 0 else n


## Has a charging tool reached the master level (data/tools.json master.level)?
func is_master(tool: String) -> bool:
	return tools_data.get("tools", {}).has(tool) and not _master().is_empty() and tool_level(tool) >= int(_master().get("level", 99))


func _master() -> Dictionary:
	return tools_data.get("master", {})


## The tool in hand: the marked tool slot's tool, "" when that slot is empty.
func current_tool() -> String:
	return inventory.id_at("tools", tool_index)


func current_seed() -> String:
	return crops.keys()[seed_index]


func cycle_seed() -> void:
	seed_index = (seed_index + 1) % crops.size()
	changed.emit()


func select_tool(i: int) -> void:
	tool_index = posmod(i, inventory.size("tools"))
	changed.emit()


## Opens the rucksack ("rucksack") or the storage chest ("storage") in the view's screen.
func open_inventory(mode := "rucksack") -> void:
	inventory_requested.emit(mode)


## Opens dialogue `id` (data/dialogue/<id>.json) in the view's text box, at line `at`;
## `mood` is the portrait mood of its lines that name none (an event's say step).
func talk(id: String, at := "", mood := "") -> void:
	dialogue_mood = mood
	dialogue_requested.emit(id, at)


## E facing villager `id` (Talk.facing_villager) from the farmer's side `face` (the way the
## villager turns): an item overhead is a gift, a keeper at their open counter asks buy or talk (ask_keeper),
## anyone else says a line picked for now (Talk.pick). A keepsake they love, once given, is
## kept in their home (story flag Keepsakes.given_flag). Returns "gift", "shop" or "talk".
func talk_to(id: String, face: Vector2i) -> String:
	var t := day_minutes()
	var today := day_number()
	Villagers.turn(id, face, t)
	if id == Child.ID:
		return _talk_child()
	var file := Talk.dialogue_id(id)
	var birthday := Villagers.has_birthday(id, season_name(), day)
	if holding() and held == Marriage.item():
		return propose(id)
	if holding():
		var item := held
		var r := affection.give(id, item, today, birthday)
		if r.ok:
			inventory.take(item, 1, ["hand"])   # one of a stack in hand (dishes come several at a time)
			if r.reaction == "love" and not Keepsakes.keepsake(item).is_empty():
				flags[Keepsakes.given_flag(id, item)] = true   # now kept in their home (a map prop)
			changed.emit()
		# Their own line for a keepsake or dish (Talk.gift_line), else gift_<reaction>.
		var answer := Talk.gift_line(id, item, r.reaction) if r.ok else "gift_again"
		if birthday and r.reaction in ["love", "like", "neutral"] and Talk.has_line(id, "gift_birthday"):
			answer = "gift_birthday"   # glad of being remembered; a bad gift still answers as it is
		talk(file, answer)
		return "gift"
	var w := Villagers.where(id, t, trigger_state(Vector2i.ZERO))
	var shop_id := Talk.keeper_shop(id, maps.id, Vector2i(w.get("pos", Vector2(-1, -1)).floor()))
	var s := trigger_state(Vector2i.ZERO)
	# The persimmon twig's stage for Kiku's lines (Scion); "" while nothing is planted.
	s.merge({"band": affection.band(id), "again": affection.talked_on(id, today), "day_number": today, "birthday": birthday,
		"map": str(w.get("map", maps.id)), "scion": Scion.stage(flags, today) if Scion.planted(flags) else ""})
	affection.talk(id, today)
	var at := Talk.pick(id, s)
	if shop_id != "" and shop_ready(shop_id):
		ask_keeper(shop_id, file, at)
		return "shop"
	if at != "":
		talk(file, at)
	return "talk"


## A keeper at their open counter asks first (data/shops.json ask, keeper_choices): pay (a shop with
## an `entry_fee` not yet paid today, the sento's bath) pays it, buy opens the shop, talk says their line for now (`file` at `at`, picked when E was pressed), leave
## closes the box. The answer waits in KEEPER_FLAG until the text box closes (dialogue_closed).
func ask_keeper(shop_id: String, file: String, at: String) -> void:
	var s := shop(shop_id)
	var c := Shop.keeper_choices()
	_keeper_talk = {"shop": shop_id, "file": file, "at": at}
	var choices := [{"text": c.buy, "next": "end", "set": {KEEPER_FLAG: "buy"}}]
	var own := s.own()
	if int(own.get("entry_fee", 0)) > 0 and not bath_paid_today:   # the sento: the day's bath paid here first
		choices.push_front({"text": str(own.get("entry_choice", "Pay %d G")) % int(own.entry_fee), "next": "end", "set": {KEEPER_FLAG: "pay"}})
	if at != "":
		choices.append({"text": c.talk, "next": "end", "set": {KEEPER_FLAG: "talk"}})
	choices.append({"text": c.leave, "next": "end"})
	dialogue_made[KEEPER_DIALOGUE] = {"lines": [{"speaker": s.keeper, "text": s.ask, "choices": choices}]}
	talk(KEEPER_DIALOGUE)


## E facing the little one (the crawler or the toddler about the house; Child): a talk counts
## once a day like a villager's (the hearts start at band 3 and never fall below it); an item
## overhead is a gift from the toddler on (Child.takes_gifts), else the farmer keeps it. The
## lines are data/dialogue/talk_child.json, picked by Talk.pick with the stage (pick key
## `stage`), the name put in (Child.named_dialogue). Returns "gift" or "talk".
func _talk_child() -> String:
	var today := day_number()
	var stage := str(flags.get(Child.STAGE, ""))
	var name := Child.child_name(flags)
	var file := Talk.dialogue_id(Child.ID)
	dialogue_made[file] = Child.named_dialogue(Talk.data(Child.ID), name)
	if holding():
		if not Child.takes_gifts(stage):
			message.emit("%s is too little for presents yet." % name)
			return "talk"
		var item := held
		var r := affection.give(Child.ID, item, today)
		if r.ok:
			inventory.take(item, 1, ["hand"])
			changed.emit()
		talk(file, Talk.gift_line(Child.ID, item, r.reaction) if r.ok else "gift_again")
		return "gift"
	var s := trigger_state(Vector2i.ZERO)
	s.merge({"band": affection.band(Child.ID), "again": affection.talked_on(Child.ID, today), "day_number": today,
		"stage": stage, "map": maps.id})
	affection.talk(Child.ID, today)
	var at := Talk.pick(Child.ID, s)
	if at != "":
		talk(file, at)
	return "talk"


# --- Tome's first-week list (data/goals.json, Goals) -----------------------

## What the goals count, by stat (data/goals.json "stat").
func goal_stats() -> Dictionary:
	var planted := 0
	for d in (farm.cells if farm != null else []):   # a Game made without new_game has no farm yet
		if d.crop != "":
			planted += 1
	var fish := 0
	for f in fish_caught:
		fish += int(fish_caught[f])
	var crops_shipped := 0
	for id in shipped:
		if crops.has(id):
			crops_shipped += int(shipped[id])
	var out := {"planted": planted, "talked": affection.talked.size(), "fish": fish, "crops_shipped": crops_shipped}
	for k in goals.counts:
		out[k] = goals.counts[k]
	return out


## Pays every goal that has just been reached (in list order) and tells it on the message
## line; their villager lines wait in goals.waiting and the first one opens in a text box as
## soon as nothing holds the screen (no menu, text box or event) and no text box has closed for
## Goals.note_quiet() seconds (not in the gap between two talks). Returns the goal ids done
## now. Game._process calls it a few times a second while the list is on.
func check_goals() -> Array[String]:
	var now := goals.reached(goal_stats())
	for id in now:
		var g := Goals.goal(id)
		goals.done.append(id)
		var given := _give_goal_reward(g.get("reward", {}))
		message.emit(Goals.done_text(g, given))
		if g.has("say"):
			goals.waiting.append(id)
	if not now.is_empty():
		changed.emit()
	if not goals.waiting.is_empty() and not paused() and _since_box >= Goals.note_quiet():
		var say: Dictionary = Goals.goal(goals.waiting.pop_front()).get("say", {})
		if say.has("dialogue"):
			talk(String(say.dialogue), String(say.get("at", "")))
	return now


## Gives goal reward `r` (data/goals.json "reward"); returns short texts of what it gave
## ("+150 G", "+3 Rice ball", "A chick for the coop").
func _give_goal_reward(r: Dictionary) -> Array[String]:
	var given: Array[String] = []
	var cash := int(r.get("money", 0))
	if r.has("animal"):
		if add_animal(String(r.animal), bool(r.get("young", false))):
			given.append(Goals.message("animal") % String(r.get("animal_name", r.animal)))
		else:
			cash += int(r.get("animal_money", 0))   # the home is full: its worth in money
	for id in r.get("items", {}):
		var n := int(r.items[id])
		var left := inventory.add(id, n)
		if left > 0:
			inventory.add(id, left, ["chest"])   # no room in the rucksack: into the storage chest
		given.append(Goals.message("item") % [n, item_name(id)])
	if cash > 0:
		add_money(cash)
		given.push_front(Goals.message("money") % cash)
	changed.emit()
	return given


## The farmer holds the proposal item (data/marriage.json) out to villager `id`: "propose"
## when they say yes (the knot is taken, the engaged flags set, the proposal event plays),
## "kept" when they answer why not, or for anyone who can't marry (the knot stays in hand).
func propose(id: String) -> String:
	var why := Marriage.answer(id, affection.band(id), flags, events_seen, house_built)
	if why == "not_candidate":
		message.emit(Marriage.text("not_candidate"))
		return "kept"
	if why != "":
		talk(Marriage.dialogue(), "%s_%s" % [id, why])
		return "kept"
	inventory.take(held, 1, ["hand"])
	Marriage.engage(flags, id, day_number(), func(n: int) -> bool: return festival_on_day(n) != "")
	changed.emit()
	play_event(Marriage.event("propose", id))
	return "propose"


## The festival on day number `n` (day_number()), or "".
func festival_on_day(n: int) -> String:
	return Festivals.on_date(SEASONS[posmod(n / DAYS_PER_SEASON, SEASONS.size())], posmod(n, DAYS_PER_SEASON) + 1)


## The heart band (0 .. 6) the text box shows for `speaker`, or -1 when the speaker isn't a
## villager (the farmer, narration, people without a villager file).
func heart_band(speaker: String) -> int:
	if speaker == Child.ID:   # the little one's hearts, once born
		return affection.band(speaker) if Child.is_born(flags) else -1
	return affection.band(speaker) if Villagers.all().has(speaker) else -1


## Is a villager in the way of the farmer stepping from `from` to `to` (cell pixels)?
func villager_in_way(from: Vector2, to: Vector2) -> bool:
	return Villagers.blocks(maps.id, day_minutes(), trigger_state(Vector2i.ZERO), from / 16.0, to / 16.0)


## Does a villager on this map stand within block_reach of the farmer's feet at `at` (pixels)?
func villager_near(at: Vector2) -> bool:
	return Villagers.near(maps.id, day_minutes(), trigger_state(Vector2i.ZERO), at / 16.0)


## The feet (cells) of the villager on this map nearest the farmer's feet at `at` (pixels), or Vector2.INF.
func villager_nearest(at: Vector2) -> Vector2:
	return Villagers.nearest(maps.id, day_minutes(), trigger_state(Vector2i.ZERO), at / 16.0)


## Plays event `id` (data/events/<id>.json) in the view's EventPlayer.
func play_event(id: String) -> void:
	event_requested.emit(id)


# --- shops (data/shops.json; rules in Shop) ----------------------------------

## The shop `id` with this game's crop and food data, or null.
func shop(id: String) -> Shop:
	if id.begins_with(Festivals.STALL_PREFIX):   # a festival stall (data/festivals.json stall)
		return Shop.make(id, crops, foods, Festivals.stall_shop_data(id))
	return Shop.make(id, crops, foods) if id != "" else null


## The counter (and later its keeper's talk) opens the shop's screen, or says it is closed.
## `force` skips the hours (the `--shop=<id>` screenshot flag). Returns true when it opened.
func open_shop(id: String, force := false) -> bool:
	var s := shop(id)
	if s == null:
		return false
	if not force and _shop_shut(s):
		return false
	# A shop with a keeper sells only while they are in (their day plan puts them at the counter).
	if not force and s.keeper != "" and not Villagers.is_on(s.keeper, s.map, day_minutes(), trigger_state(Vector2i.ZERO)):
		message.emit(keeper_away_text(s))
		return false
	shop_requested.emit(id)
	return true


## Would open_shop(`id`) open now? Says nothing (the keeper's talk asks only when it would).
func shop_ready(id: String) -> bool:
	var s := shop(id)
	return s != null and not _shop_shut(s, false) and (s.keeper == ""
		or Villagers.is_on(s.keeper, s.map, day_minutes(), trigger_state(Vector2i.ZERO)))


## What the counter of shop `s` says while its keeper is out: the builder's note while they
## are at work on the farm (data/shops.json builds away), the keeper's note on a festival day
## (festival_away), else the shop's own note (away; by default that nobody is there).
func keeper_away_text(s: Shop) -> String:
	var b := shop(str(house_job.get("shop", ""))) if flags.has(BUILD_FLAG) else null
	if b != null and b.builder == s.keeper and b.builds.has(house_job.build):
		var what := b.item_name(house_job.build).to_lower()
		var own: Dictionary = b.builds[house_job.build]   # a job away from the farm says where (Kajika-yu: the gorge)
		if int(house_job.get("late", 0)) > 0:
			return str(own.get("away_late", b.build_away_late)) % [what, date_of(int(house_job.ready)).get_slice(",", 0)]
		return str(own.get("away", b.build_away)) % what
	if s.festival_away != "" and festival_today() != "":
		return s.festival_away % Festivals.name_of(festival_today())
	return s.away


## Is shop `s` shut now (its hours, its day off, or a festival that closes it)? Says why.
func _shop_shut(s: Shop, say := true) -> bool:
	var fest := festival_today()
	if Festivals.closes(fest, s.id):
		if say:
			message.emit("%s is closed today for %s." % [s.name, Festivals.name_of(fest)])
		return true
	if not s.is_open(hour, weekday()):
		if say:
			message.emit(s.closed_text())
		return true
	return false


## Has the day's entry to shop `s` been paid (data/shops.json `entry_fee`)? The door whose `fee`
## names it (the sento's noren into the changing room) asks; unpaid, it stays shut and says to pay
## at the counter first (`entry_needed`).
func entry_paid(s: Shop) -> bool:
	var d := s.own()
	var fee := int(d.get("entry_fee", 0))
	if fee <= 0 or bath_paid_today:
		return true
	message.emit(str(d.get("entry_needed", "Pay %d G at the counter first.")) % fee)
	return false


## Pays shop `s`'s entry fee (the sento's bath, at its counter: ask_keeper's `entry_choice`), once a
## day; then in and out are free that day. Says what happened; false (the
## door stays shut) when the money is short.
## Off to Kawasemi-yu with spouse `id` (their bath night's ask answered yes; data/baths.json
## `together`): they walk with the farmer from here (Companion: behind them along their path, through
## every door, into the bath by them once the farmer goes in to change), and pay Masa for the two of
## them (bath_paid_today). Returns whether they came.
func go_bath_together(id: String) -> bool:
	var cfg: Dictionary = baths.get("together", {})
	Companion.start(id, Villagers.where(id, day_minutes(), trigger_state(Vector2i.ZERO)))
	if not bath_paid_today:
		bath_paid_today = true   # the spouse's treat
	changed.emit()
	message.emit(str(cfg.get("paid", "%s")) % Villagers.all().get(id, {}).get("name", id))
	return true


func pay_entry(s: Shop) -> bool:
	var d := s.own()
	var fee := int(d.get("entry_fee", 0))
	if fee <= 0 or bath_paid_today:
		return true
	if money < fee:
		message.emit(str(d.get("entry_short", "Not enough money (%d G).")) % fee)
		return false
	money -= fee
	bath_paid_today = true
	changed.emit()
	message.emit(str(d.get("entry_message", "Paid %d G.")) % fee)
	return true


## The villagers whose birthday is today (data/villagers birthday), sorted.
func birthdays_today() -> Array[String]:
	return Villagers.birthdays_on(season_name(), day)


## Today's festival id (data/festivals.json), or "".
func festival_today() -> String:
	return Festivals.on_date(season_name(), day)


## The festival going on around the farmer now (today's, in its hours, on its map), or "".
func festival_now() -> String:
	var id := festival_today()
	return id if id != "" and Festivals.on_now(id, maps.id, hour * 60 + minute) else ""


## Is the shipping payout held back today (a festival day)?
func payout_held() -> bool:
	return festival_today() != ""


# --- festival contests and stalls (data/festivals.json; rules in Festivals) ---

## What kind of entry `id` is for a contest: "crop", "fish", "mine", "animal" (eggs, milk,
## wool) or "" for anything else (seeds, food, tools).
func item_kind(id: String) -> String:
	if id.begins_with("fish:"):
		return "fish"
	if id.begins_with("mine:"):
		return "mine"
	if crops.has(id):
		return "crop"
	return "animal" if animals.sell_price(id) > 0 else ""


## E at today's judges' table (Festivals.at_table) during the festival. Empty-handed the judge
## says what the contest takes; with an entry of the right kind overhead it is handed in and
## judged at once (Festivals.judge): the prize is paid, the flags for the result lines are set
## and the contest's event plays. One entry a year. Returns Festivals.judge's result with ok,
## or {ok: false, why: "none" | "entered" | "ask" | "kind"}.
func enter_contest() -> Dictionary:
	var fid := festival_now()
	var c := Festivals.contest(fid)
	if c.is_empty():
		return {"ok": false, "why": "none"}
	if events_seen.has(Festivals.entered_key(fid, year)):
		message.emit("You already entered the %s this year." % c.name)
		return {"ok": false, "why": "entered"}
	if held == "":
		talk(Festivals.DIALOGUE, c.ask)
		return {"ok": false, "why": "ask"}
	if item_kind(held) != c.takes:
		message.emit("The %s only takes %s." % [c.name, {"crop": "crops", "fish": "fish", "animal": "eggs, milk or wool", "mine": "ores and stones from the mine"}[c.takes]])
		return {"ok": false, "why": "kind"}
	var item := held
	var seasons: Array = crops.get(item, {}).get("seasons", [])
	var r := Festivals.judge(fid, year, Festivals.entry_score(fid, seasons, sell_price(item)))
	r.ok = true
	r.item = item
	held = ""
	events_seen[Festivals.entered_key(fid, year)] = true
	_result_flags(r)
	_pay_prize(r.prize)
	_give_ribbon(fid, r.place)
	changed.emit()
	play_event(c.event)
	return r


## E at the prop of today's festival game (Festivals.at_game) during the festival, empty-handed:
## the partner (Festivals.partner_for, by affection) is picked and a MochiScreen plays it
## (game_requested); finish_game ranks the score. A goldfish scoop (kind scoop) has no partner:
## a ScoopScreen plays it. One go a year. Returns {ok, partner} or
## {ok: false, why: "none" | "played" | "held" | "busy"}.
func start_game() -> Dictionary:
	var fid := festival_now()
	var g := Festivals.game(fid)
	if g.is_empty():
		return {"ok": false, "why": "none"}
	if game_partner != "" or race != null or scooping:
		return {"ok": false, "why": "busy"}
	if events_seen.has(Festivals.played_key(fid, year)):
		message.emit("You already took a turn at the %s this year." % g.name)
		return {"ok": false, "why": "played"}
	if g.kind == "fishing":
		return _start_race(fid, g)
	if g.kind == "scoop":
		if held != "":
			message.emit("The scoop and the bowl take both hands. Put the %s down first." % item_name(held))
			return {"ok": false, "why": "held"}
		scooping = true
		game_requested.emit(fid, "")
		return {"ok": true, "partner": ""}
	if held != "":
		message.emit("The mallet takes both hands. Put the %s down first." % item_name(held))
		return {"ok": false, "why": "held"}
	game_partner = Festivals.partner_for(fid, affection.of)
	game_requested.emit(fid, game_partner)
	return {"ok": true, "partner": game_partner}


## The festival game ended with `score` (MochiPound.score): judged against the rivals
## (Festivals.judge_game, the partner sitting out), the prize paid, a ribbon given (keyed by
## the game's id) and the result event played, as for a contest; contest_partner_<id> is set
## too and the best score kept (story flag game_best_<game id>). Returns judge_game's result.
func finish_game(score: int) -> Dictionary:
	var fid := festival_today()
	var g := Festivals.game(fid)
	scooping = false
	scoop_lifted = false
	if g.is_empty():
		game_partner = ""
		return {}
	var partner := game_partner if game_partner != "" else Festivals.partner_for(fid, affection.of)
	game_partner = ""
	var r := Festivals.judge_game(fid, year, score, partner)
	r.partner = partner
	events_seen[Festivals.played_key(fid, year)] = true
	_result_flags(r)
	if partner != "":
		flags["contest_partner_" + partner] = true
	var best := "game_best_" + str(g.id)
	flags[best] = maxi(int(flags.get(best, 0)), score)
	_pay_prize(r.prize)
	_give_ribbon(str(g.id), r.place)
	changed.emit()
	play_event(g.event)
	return r


## The fishing race (a game of kind fishing): the rod in hand, the count-in on. The farmer
## then fishes as usual; landed fish go in the race's creel (reel_in) while the clock holds,
## and when time is up finish_game ranks the count.
func _start_race(fid: String, g: Dictionary) -> Dictionary:
	if held != "":
		message.emit("The rod takes both hands. Put the %s down first." % item_name(held))
		return {"ok": false, "why": "held"}
	var slot := -1
	for i in inventory.size("tools"):
		if inventory.id_at("tools", i) == "rod":
			slot = i
	if slot < 0:
		message.emit("Bring your fishing rod to race. It has to be in your tool slots.")
		return {"ok": false, "why": "rod"}
	tool_index = slot
	fishing.stop()
	race = FishingRace.new(g)
	message.emit("%s: land all the fish you can in %d seconds!" % [g.name, int(g.seconds)])
	race_changed.emit("start")
	game_requested.emit(fid, "")
	changed.emit()
	return {"ok": true, "partner": ""}


func _race_step(delta: float) -> void:
	for e in race.advance(delta):
		match e:
			"go":
				race_changed.emit("go")
			"time":
				if fishing.active():
					fishing.stop()   # the line comes in empty when time is called
				race_changed.emit("time")
			"done":
				_end_race()
				return


## The race is over (time, or the farmer left the map): its fish are let go and the count is
## judged (finish_game).
func _end_race() -> void:
	var n := race.score()
	race = null
	race_changed.emit("done")
	finish_game(n)


## The flags a result event branches on: contest_place_<n>, contest_won_<rival> (earlier ones
## cleared, contest_prize and contest_partner_<id> too), and one more contest win for a first.
func _result_flags(r: Dictionary) -> void:
	for k in flags.keys():
		if k.begins_with("contest_place_") or k.begins_with("contest_won_") or k.begins_with("contest_partner_") or k == "contest_prize":
			flags.erase(k)
	flags["contest_place_%d" % r.place] = true
	if r.winner != "farmer":
		flags["contest_won_" + r.winner] = true
	if r.place == 1:
		flags["contest_wins"] = int(flags.get("contest_wins", 0)) + 1


## A ribbon for placing (Keepsakes.ribbon_id; none below the last place) into the rucksack,
## and noted on the farmhouse board's record even when the rucksack is full.
func _give_ribbon(fid: String, place: int) -> void:
	var ribbon := Keepsakes.ribbon_id(fid, place)
	if ribbon == "":
		return
	Keepsakes.note(flags, fid, place, year)
	if add_item(ribbon) == 0:
		message.emit("You won the %s!" % item_name(ribbon))
	else:
		message.emit("No room in the rucksack for the ribbon. It is on the board at home.")


func _pay_prize(prize: Dictionary) -> void:
	if prize.is_empty():
		return
	flags["contest_prize"] = true
	var got: Array[String] = []
	if int(prize.get("money", 0)) > 0:
		add_money(int(prize.money))
		got.append("%d G" % int(prize.money))
	if prize.has("item"):
		var n := int(prize.get("count", 1))
		var left := add_item(prize.item, n)
		if left < n:
			got.append(("%d x %s" % [n - left, item_name(prize.item)]) if n - left > 1 else item_name(prize.item))
		if left > 0:
			message.emit("No room in the rucksack for the rest of the prize.")
	message.emit("You won %s!" % Lang.list(got))


## E at one of today's festival stalls (Festivals.stall_at: its shop id; "" = the first)
## while the festival is on opens it as a shop.
func open_stall(shop_id := "") -> bool:
	var fid := festival_now()
	var list := Festivals.stalls(fid)
	if shop_id == "" and not list.is_empty():
		shop_id = Festivals.stall_shop_id(fid, list[0])
	var fs := Festivals.stall_of(shop_id)
	if fid == "" or fs[0] != fid or fs[1].is_empty():
		return false
	shop_requested.emit(shop_id)
	return true


## Buys `n` of `item` at shop `id`: the next rucksack ("rucksack"), goods into the rucksack,
## animals into their home (add_animal; "animal:<kind>:young" = a chick / calf / lamb), feed
## into the coop's sack, fodder into the barn's loft.
func shop_buy(id: String, item: String, n := 1) -> Dictionary:
	var s := shop(id)
	if item == "rucksack":
		return _shop_paid(s.buy_rucksack(inventory, money))
	if item.begins_with("kitchen:"):
		var k := s.buy_kitchen_tool(money, item.trim_prefix("kitchen:"), kitchen_tools, house_built)
		if k.ok:
			kitchen_tools.append(k.tool)
		return _shop_paid(k)
	var r := s.buy(inventory, money, item, n, season_name(), shop_room(id, item), house_built)
	if r.ok and r.to == "animal":
		var a := Shop.animal_of(item)
		for i in n:
			add_animal(a.kind, a.young)
	elif r.ok and r.to == "feed":
		animals.add_feed(n)
	elif r.ok and r.to == "fodder":
		animals.add_fodder(n)
	return _shop_paid(r)


## How many of `item` from shop `id` there is room for: in the rucksack, in the animal's home
## (0 for a kind the game doesn't know), any amount of feed or fodder.
func shop_room(id: String, item: String) -> int:
	match str(shop(id).entry(item).get("to", "rucksack")):
		"animal":
			var kind := animals.kind_rule(Shop.animal_of(item).kind)
			return maxi(animals.room(kind.get("home", "")), 0) if not kind.is_empty() else 0
		"feed", "fodder":
			return ShopMenu.MOST
	return inventory.room_for(item)


## Orders house extension `build` at shop `id` (Shop.start_build); one at a time, saved.
func shop_build(id: String, build: String) -> Dictionary:
	var r := shop(id).start_build(money, build, house_built, house_job, day_number(), flags)
	if r.ok:
		house_job = r.job
		house_job.shop = id
	return _shop_paid(r)


## Sets BUILD_FLAG to the job's id while it is under way (the day after it was ordered up to
## its ready day), clears it otherwise. The builder's day plan and the lumber follow the flag.
func sync_build_flag() -> void:
	var s := shop(str(house_job.get("shop", ""))) if not house_job.is_empty() else null
	var b: Dictionary = s.builds.get(house_job.build, {}) if s != null else {}
	if not b.is_empty() and day_number() > int(house_job.ready) - int(b.days) - int(house_job.get("late", 0)):
		flags[BUILD_FLAG] = house_job.build
		if b.has("farm"):
			flags[FARM_FLAG] = house_job.build
		else:
			flags.erase(FARM_FLAG)
		_set_work_flags(b)
	else:
		flags.erase(BUILD_FLAG)
		flags.erase(FARM_FLAG)
		_set_work_flags({})


## The job's own extra flag (data/shops.json builds work_flag: the silo's silo_work) is set while
## it is under way; the work flags of every job are cleared first.
func _set_work_flags(job: Dictionary) -> void:
	for sid in Shop.ids():
		for bid in shop(sid).builds:
			var wf := str(shop(sid).builds[bid].get("work_flag", ""))
			if wf != "":
				flags.erase(wf)
	if str(job.get("work_flag", "")) != "":
		flags[str(job.work_flag)] = true


## Does a solid prop of the farm map (data/maps/farm.json, the ones its story flags show)
## stand on cell `c`? FarmGrid.prop_blocks: the farmer, the dog and throws stop at it.
func farm_prop_blocks(c: Vector2i) -> bool:
	var m := MapManager.data(MapManager.FARM)
	return m != null and m.in_bounds(c) and m.is_solid(c)


## Today was a day of the job under way (BUILD_FLAG set) but the builder's day plan was not
## his building one (data/shops.json builds plan): a storm kept him at the forge, or his
## birthday. Such a day doesn't count: the job is due a day later and `late` counts the lost
## days (saved; the counter's note and the build tab say so).
func _count_build_day() -> void:
	if _builder_off_plan() == "":
		return
	house_job.ready = int(house_job.ready) + 1
	house_job.late = int(house_job.get("late", 0)) + 1


## The builder's day plan today while a job is under way (BUILD_FLAG set) and that plan is not
## his building one, else "".
func _builder_off_plan() -> String:
	if not flags.has(BUILD_FLAG) or house_job.is_empty():
		return ""
	var s := shop(str(house_job.get("shop", "")))
	var v: Dictionary = Villagers.all().get(s.builder, {}) if s != null else {}
	if v.is_empty() or s.build_plan == "":
		return ""
	var plan := Villagers.pick_plan(v, trigger_state(Vector2i.ZERO))
	# His plan for a farm job is his own (building_farm, building_silo, building_greenhouse).
	return "" if plan == s.build_plan or plan.begins_with(s.build_plan + "_") else plan


## The morning's word when the builder won't come today (data/shops.json builds off_day, by
## the plan that keeps him; "" for none); map_arrived tells it once the farmer steps out.
func _build_off_news() -> String:
	var plan := _builder_off_plan()
	if plan == "":
		return ""
	var s := shop(str(house_job.get("shop", "")))
	var text := str(s.build_off_day.get(plan, ""))
	return text % s.item_name(house_job.build).to_lower() if text != "" else ""


func has_built(build: String) -> bool:
	return build in house_built


## House extensions built (the farm buildings' wings left out): the record's House built.
func house_rooms() -> int:
	var n := 0
	for b in house_built:
		var sid := _builder_shop(b)
		n += int(sid != "" and not shop(sid).builds[b].has("farm") and not shop(sid).builds[b].has("site"))   # a job off the farm (Kajika-yu) is no room either
	return n


## The shop that builds extension `build` ("" when none does).
func _builder_shop(build: String) -> String:
	for sid in Shop.ids():
		if shop(sid).builds.has(build):
			return sid
	return ""


## An extension is done: it counts as built, its extras come in (a bigger chest), the maps
## change (MapManager.built); the views see it on the next map change (waking up at home).
func _finish_build(job: Dictionary) -> void:
	var s := shop(str(job.get("shop", "")))
	if s == null or not s.builds.has(job.build):
		return
	if not job.build in house_built:
		house_built.append(job.build)
	var b: Dictionary = s.builds[job.build]
	if str(b.get("sets", "")) != "":   # a story flag the finished job sets (Kajika-yu: kajika_built opens the gorge's path)
		flags[str(b.sets)] = true
	if b.has("chest_slots"):
		inventory.grow("chest", int(b.chest_slots))
	if house_job.get("build", "") == job.build:
		house_job = {}
	sync_build_flag()
	MapManager.set_built(house_built)
	animals.built.assign(house_built)   # a wing: room for more
	farm.set_wings(house_built)   # and the wing on the farm map
	message.emit(s.build_done % s.item_name(job.build).to_lower())
	changed.emit()


func shop_sell(id: String, item: String, n := 1) -> Dictionary:
	return _shop_paid(shop(id).sell(inventory, money, item, n))


## Hands the tool in at shop `id` for its next level (Shop.start_upgrade); the job is saved.
func shop_upgrade(id: String, tool: String) -> Dictionary:
	var r := shop(id).start_upgrade(inventory, money, tool, tool_level(tool), day_number(), shop_jobs.has(id))
	if r.ok:
		shop_jobs[id] = r.job
	return _shop_paid(r)


## Takes a finished tool back from shop `id`, one level up (raise_tool_level), its experience
## lifted to that level's start so the bar reads right.
func shop_collect(id: String) -> Dictionary:
	var job: Dictionary = shop_jobs.get(id, {})
	if job.is_empty():
		return {"ok": false, "money": money, "note": "Nothing is waiting for you here."}
	if not Shop.job_ready(job, day_number()):
		return {"ok": false, "money": money, "note": "Not ready yet. Come back on %s." % date_of(int(job.ready))}
	var where := Shop.give_back(inventory, job)
	while tool_level(job.tool) < int(job.level) and raise_tool_level(job.tool):
		pass
	var start := exp_for_next_level(job.tool, int(job.level) - 1)
	tool_exp[job.tool] = maxi(int(tool_exp.get(job.tool, 0)), start)
	shop_jobs.erase(id)
	var note := ("Your %s is back, now level %d (in the chest)" if where == "chest" else "Your %s is back, now level %d") % [item_name(job.tool).to_lower(), tool_level(job.tool)]
	changed.emit()
	return {"ok": true, "money": money, "note": note}


func _shop_paid(r: Dictionary) -> Dictionary:
	money = int(r.money)
	changed.emit()
	return r


## What trigger tables check (EventTriggers.matches), with the farmer on `cell`.
func trigger_state(cell: Vector2i) -> Dictionary:
	return {"year": year, "season": season_name(), "day": day, "weekday": weekday(),
		"time": hour * 60 + minute, "weather": weather_today, "flags": flags,
		"seen": events_seen, "cell": cell, "hearts": affection.bands(),
		"festival": festival_today()}


# --- save / load ------------------------------------------------------------

## Whole numbers in the save: name -> [lowest, highest]. Stamina is checked against max.
const SAVED_NUMBERS := {
	"year": [1, 9999], "season": [0, 3], "day": [1, DAYS_PER_SEASON], "hour": [0, 23],
	"minute": [0, 59], "money": [0, 1 << 50], "bin_total": [0, 1 << 50],
	"max_stamina": [1, 9999], "water": [0, WATER_MAX], "snow_cover": [0, 100],
	"fatigue": [0, FATIGUE_MAX],
}
## Numbers added after the first saves went out: an older save without them gets these.
const SAVED_DEFAULTS := {"snow_cover": 0, "fatigue": 0}
const SAVED_FLAGS: Array[String] = ["work_fatigue_half", "soaked_today", "bathed_today", "bath_paid_today"]   # true / false; older saves: false


## The run's state as plain data, the farm included (SaveGame writes it).
## The seed is saved by name, so reordering data files doesn't change it; the tool in hand is
## a tool slot.
func to_dict() -> Dictionary:
	var d := {}
	for key in SAVED_NUMBERS:
		d[key] = get(key)
	d.stamina = stamina
	d.weather_today = weather_today
	d.weather_tomorrow = weather_tomorrow
	d.tool_slot = tool_index
	d.seed = current_seed()
	d.inventory = inventory.to_dict()
	d.food = current_food()
	for key in SAVED_FLAGS:
		d[key] = get(key)
	d.tool_levels = tool_levels.duplicate()
	d.flags = flags.duplicate()
	d.tool_exp = tool_exp.duplicate()
	var seen := events_seen.keys()
	seen.sort()
	d.events_seen = seen
	d.map = maps.to_dict()
	if maps.id == mine_map("floor_map"):
		var out := _mine_exit()
		d.map = {"id": out.id, "x": roundi(out.pos.x), "y": roundi(out.pos.y), "facing": [out.facing.x, out.facing.y]}
	d.shipped = shipped.duplicate()
	d.shop_jobs = shop_jobs.duplicate(true)
	d.house = {"built": house_built.duplicate(), "job": house_job.duplicate()}
	d.kitchen_tools = kitchen_tools.duplicate()
	d.animals = animals.to_dict()
	d.fishing = {"caught": fish_caught.duplicate(), "dry_casts": fishing.dry_casts}
	if race != null:
		d.fishing.race = race.to_dict()
	d.affection = affection.to_dict()
	d.goals = goals.to_dict()
	d.mine = {"deepest": mine_deepest, "landings": mine_landings.duplicate()}
	var picked := {}
	for m in forage_picked:
		picked[m] = []
		for c in forage_picked[m]:
			picked[m].append([c.x, c.y])
	d.forage = {"picked": picked, "scion": scion_picked}
	var pages := []
	for y in year_pages:
		pages.append(year_pages[y].duplicate(true))
	pages.sort_custom(func(a, b): return a.year < b.year)
	d.records = {"first_day": first_day.duplicate(true), "pages": pages}
	d.look = farmer_look.duplicate()
	d.farm = farm.to_dict()
	d.greenhouse = beds().to_dict()
	return d


## Puts a saved state back and redraws through the usual signals. Returns "" or what was
## wrong; everything is checked first, so on a problem nothing changes.
func from_dict(data: Dictionary, version := SaveGame.VERSION) -> String:
	var n := {}
	for key in SAVED_NUMBERS:
		n[key] = SaveGame.whole(data.get(key, SAVED_DEFAULTS.get(key)), SAVED_NUMBERS[key][0], SAVED_NUMBERS[key][1])
		if n[key] == null:
			return "Saved %s is broken" % key
	n.stamina = SaveGame.whole(data.get("stamina"), 0, n.max_stamina)
	if n.stamina == null:
		return "Saved stamina is broken"
	for key in ["weather_today", "weather_tomorrow"]:
		if not data.get(key) is String or data[key] == "":
			return "Saved %s is broken" % key
		n[key] = data[key]
	n.seed_index = crops.keys().find(data.get("seed", ""))
	if n.seed_index < 0:
		return "Saved seed is broken"
	# Saves from before food have none in hand: the first one.
	var food = data.get("food", "")
	n.food_index = (foods.keys().find(food) if food != "" else 0) if food is String else -1
	if n.food_index < 0:
		return "Saved food is broken"
	for key in SAVED_FLAGS:
		if not data.get(key, false) is bool:
			return "Saved %s is broken" % key
		n[key] = data.get(key, false)
	if data.has("inventory"):
		var parsed := Inventory.parse(data.inventory, TOOLS)
		if parsed[0] != "":
			return parsed[0]
		n.inventory = parsed[1]
		n.tool_index = SaveGame.whole(data.get("tool_slot"), 0, n.inventory.size("tools") - 1)
		if n.tool_index == null:
			return "Saved tool slot is broken"
	else:
		# Saves from before slots: a bag of counts and the tool by name. The tools go in
		# their starting slots, the bag's things in the rucksack (the rest in the chest).
		var saved_bag = data.get("bag")
		if not saved_bag is Dictionary:
			return "Saved bag is broken"
		var counts := {}
		for id in saved_bag:
			var c = SaveGame.whole(saved_bag[id], 1, 999999)
			if not id is String or id == "" or id in TOOLS or c == null:
				return "Saved bag is broken"
			counts[id] = c
		n.inventory = Inventory.starting(TOOLS)
		n.inventory.set_carried(counts)
		n.tool_index = -1
		for i in n.inventory.size("tools"):
			if n.inventory.id_at("tools", i) == data.get("tool", ""):
				n.tool_index = i
		if n.tool_index < 0:
			return "Saved tool is broken"
	# Saves from before charging tools have no levels: every tool at level 1.
	n.tool_levels = {}
	for tool in leveled_tools():   # saves from before rod levels: the rod at level 1
		n.tool_levels[tool] = 1
	if data.has("tool_levels"):
		var levels = data.tool_levels
		if not levels is Dictionary:
			return "Saved tool levels are broken"
		for tool in levels:
			if not n.tool_levels.has(tool):
				return "Saved tool levels are broken"
			var lv = SaveGame.whole(levels[tool], 1, tool_max_level(tool))
			if lv == null:
				return "Saved tool levels are broken"
			n.tool_levels[tool] = lv
	# Saves from before dialogue have no flags.
	n.flags = {}
	var saved_flags = data.get("flags", {})
	if not saved_flags is Dictionary:
		return "Saved flags are broken"
	for k in saved_flags:
		var v = DialogueRunner.flag_value(saved_flags[k])
		if not k is String or k == "" or v == null:
			return "Saved flags are broken"
		n.flags[k] = v
	# Saves from before tool experience have none: every tool at 0.
	n.tool_exp = {}
	for tool in n.tool_levels:
		n.tool_exp[tool] = 0
	if data.has("tool_exp"):
		var exps = data.tool_exp
		if not exps is Dictionary:
			return "Saved tool experience is broken"
		for tool in exps:
			if not n.tool_exp.has(tool):
				return "Saved tool experience is broken"
			var steps: Array = tools_data.tools.get(tool, {}).get("exp_to_level", [])
			var e = SaveGame.whole(exps[tool], 0, int(steps.back()) if steps.size() > 0 else 0)
			if e == null:
				return "Saved tool experience is broken"
			n.tool_exp[tool] = e
	# Saves from before events have none seen.
	n.events_seen = {}
	var saved_seen = data.get("events_seen", [])
	if not saved_seen is Array:
		return "Saved events are broken"
	for e in saved_seen:
		if not e is String or e == "" or n.events_seen.has(e):
			return "Saved events are broken"
		n.events_seen[e] = true
	# Saves from before house extensions have none built and none ordered.
	var saved_house = data.get("house", {"built": [], "job": {}})
	if not saved_house is Dictionary or not saved_house.get("built") is Array or not saved_house.get("job") is Dictionary:
		return "Saved house is broken"
	n.house_built = [] as Array[String]
	for b in saved_house.built:
		if not b is String or _builder_shop(b) == "" or b in n.house_built:
			return "Saved house is broken"
		n.house_built.append(b)
	n.house_job = {}
	var hj: Dictionary = saved_house.job
	if not hj.is_empty():
		var hs := shop(hj.get("shop")) if hj.get("shop") is String else null
		var ready = SaveGame.whole(hj.get("ready"), 0, 1 << 40)
		var late = SaveGame.whole(hj.get("late", 0), 0, 9999)   # saves from before lost days: none
		if hs == null or not hj.get("build") is String or not hs.builds.has(hj.build) or hj.build in n.house_built 				or ready == null or late == null:
			return "Saved house is broken"
		n.house_job = {"build": hj.build, "shop": hj.shop, "ready": ready}
		if late > 0:
			n.house_job.late = late
	# Version 5 added kitchen tools; an older kitchen gets the tools of the recipes it knows, so
	# whatever it cooked before still cooks.
	n.kitchen_tools = [] as Array[String]
	if version >= 5 or data.has("kitchen_tools"):
		var saved_kit = data.get("kitchen_tools", [])
		if not saved_kit is Array:
			return "Saved kitchen tools are broken"
		for t in saved_kit:
			if not t is String or Cooking.tool_info(t).is_empty() or t in n.kitchen_tools:
				return "Saved kitchen tools are broken"
			n.kitchen_tools.append(t)
	elif "kitchen" in n.house_built:
		n.kitchen_tools = Cooking.tools_for(Cooking.known_ids(n.flags))
	# Saves from before maps load on the farm, in front of the house door.
	var place := {"id": MapManager.FARM, "pos": MapManager.new().pos, "facing": Vector2i.DOWN}
	if data.has("map"):
		var r := MapManager.check_saved(data.map, n.house_built)
		if r[0] != "":
			return r[0]
		place = r[1]
		if place.id == mine_map("floor_map"):
			place = _mine_exit()
	# Saves from before holding: nothing shipped yet (the held item is the inventory's hand).
	var saved_shipped = data.get("shipped", {})
	if not saved_shipped is Dictionary:
		return "Saved shipping counts are broken"
	n.shipped = {}
	for id in saved_shipped:
		var c = SaveGame.whole(saved_shipped[id], 1, 1 << 50)
		if not id is String or id == "" or c == null:
			return "Saved shipping counts are broken"
		n.shipped[id] = c
	# Saves from before shops have no tools at the smithy.
	var saved_jobs = data.get("shop_jobs", {})
	if not saved_jobs is Dictionary:
		return "Saved shop jobs are broken"
	n.shop_jobs = {}
	for sid in saved_jobs:
		var s := shop(sid) if sid is String else null
		var j = saved_jobs[sid]
		if s == null or not j is Dictionary or not j.get("tool") is String or not j.tool in s.upgrade_tools:
			return "Saved shop jobs are broken"
		var job := {"tool": j.tool, "level": SaveGame.whole(j.get("level"), 2, tool_max_level(j.tool)),
			"ready": SaveGame.whole(j.get("ready"), 0, 1 << 40), "slot": SaveGame.whole(j.get("slot"), 0, 998)}
		if null in job.values():
			return "Saved shop jobs are broken"
		n.shop_jobs[sid] = job
	# Version 2 added the animals; older saves start with the new-game flock.
	var flock := Animals.new()
	if version >= 2 or data.has("animals"):
		var parsed_animals := Animals.parse(data.get("animals"), Animals.data(), version, n.house_built)
		if parsed_animals[0] != "":
			return parsed_animals[0]
		flock = parsed_animals[1]
	else:
		flock.start()
	flock.built.assign(n.house_built)
	n.animals = flock
	n.animal_news = [] as Array[String]
	# Saves from before fishing: nothing caught, and the rod goes in a free tool slot (else the chest).
	var saved_fishing = data.get("fishing", {"caught": {}, "dry_casts": 0})
	if not saved_fishing is Dictionary or not saved_fishing.get("caught") is Dictionary:
		return "Saved fishing is broken"
	n.fish_caught = {}
	for id in saved_fishing.caught:
		var c = SaveGame.whole(saved_fishing.caught[id], 1, 1 << 50)
		if not id is String or id == "" or c == null:
			return "Saved fishing is broken"
		n.fish_caught[id] = c
	var dry = SaveGame.whole(saved_fishing.get("dry_casts"), 0, 9999)
	if dry == null:
		return "Saved fishing is broken"
	# A fishing race saved in the middle goes on from there (if the saved day still has one).
	n.race = null
	if saved_fishing.has("race"):
		var rg := Festivals.game(Festivals.on_date(SEASONS[n.season], n.day))
		n.race = FishingRace.parse(rg, saved_fishing.race) if rg.get("kind") == "fishing" else null
		if n.race == null:
			return "Saved fishing race is broken"
	if not data.has("fishing") and n.inventory.count("rod", ["tools", "chest"]) == 0:
		n.inventory.add("rod", 1, ["tools", "chest"])
	# Version 3 added affection; older saves start with everyone a stranger.
	var friends := Affection.new()
	if version >= 3 or data.has("affection"):
		var parsed_friends := Affection.parse(data.get("affection"))
		if parsed_friends[0] != "":
			return parsed_friends[0]
		friends = parsed_friends[1]
	n.affection = friends
	# Saves from before the first-week list: all of it done (Goals.all_done).
	var g_parsed := Goals.parse(data.goals) if data.has("goals") else ["", Goals.all_done()]
	if g_parsed[0] != "":
		return g_parsed[0]
	n.goals = g_parsed[1]
	# Saves from before the mine: no floor reached yet.
	var saved_mine = data.get("mine", {"deepest": 0, "landings": []})
	n.mine_deepest = SaveGame.whole(saved_mine.get("deepest") if saved_mine is Dictionary else null, 0, 9999)
	if n.mine_deepest == null:
		return "Saved mine is broken"
	# Saves from before the rope lifts (version 6): every trip began at floor 1, so each landing
	# down to the deepest floor reached was walked through.
	var lands: Array[int] = []
	if version >= 6 or (saved_mine is Dictionary and saved_mine.has("landings")):
		if not saved_mine is Dictionary or not saved_mine.get("landings") is Array:
			return "Saved mine is broken"
		for v in saved_mine.landings:
			var d = SaveGame.whole(v, 2, n.mine_deepest)
			if d == null or not MineFloor.is_landing(mine_data, d):
				return "Saved mine is broken"
			if not d in lands:
				lands.append(d)
	else:
		for d in MineFloor.landings(mine_data):
			if d <= n.mine_deepest:
				lands.append(d)
	lands.sort()
	n.mine_landings = lands
	if not lands.is_empty():   # the winch at the cave mouth (older saves never set it)
		n.flags[str(mine_data.get("landings", {}).get("flag", "mine_lift"))] = true
	# Saves from before forage: nothing picked today.
	var saved_forage = data.get("forage", {"picked": {}})
	if not saved_forage is Dictionary or not saved_forage.get("picked") is Dictionary:
		return "Saved forage is broken"
	n.forage_picked = {}
	n.scion_picked = clampi(int(saved_forage.get("scion", 0)), 0, Scion.picks_per_day())   # older saves: none picked
	for m in saved_forage.picked:
		if not m is String or not saved_forage.picked[m] is Array:
			return "Saved forage is broken"
		n.forage_picked[m] = {}
		for c in saved_forage.picked[m]:
			var x = SaveGame.whole(c[0], 0, 9999) if c is Array and c.size() == 2 else null
			var y = SaveGame.whole(c[1], 0, 9999) if c is Array and c.size() == 2 else null
			if x == null or y == null:
				return "Saved forage is broken"
			n.forage_picked[m][Vector2i(x, y)] = true
	# Saves from before the yearly pages: no page written yet, and of the first day only what
	# every new game starts with is known (the field's debris and tilling show as "-").
	n.first_day = {"values": start_values(), "field": {"money": START_MONEY}}
	n.year_pages = {}
	if data.has("records"):
		var rec = data.records
		if not rec is Dictionary or not rec.get("pages") is Array:
			return "Saved records are broken"
		var kept := Ending.parse_kept(rec.get("first_day"), false)
		if kept[0] != "":
			return "Saved records are broken"
		n.first_day = kept[1]
		for p in rec.pages:
			var pg := Ending.parse_kept(p, true)
			if pg[0] != "" or n.year_pages.has(pg[1].year):
				return "Saved records are broken"
			n.year_pages[pg[1].year] = pg[1]
	# Saves from before the look was chosen: the farmer's old look (the default).
	var look_parsed = FarmerLooks.parse(data.get("look", {}))
	if look_parsed == null:
		return "Saved look is broken"
	n.farmer_look = look_parsed
	if not data.get("farm") is Dictionary:
		return "Saved farm is missing"
	# Saves from before the greenhouse have none: empty beds. Checked on a spare grid first.
	if data.has("greenhouse") and (not data.greenhouse is Dictionary or new_greenhouse().from_dict(data.greenhouse) != ""):
		return "The saved greenhouse is broken"
	var err := farm.from_dict(data.farm)
	if err != "":
		return err
	farm.add_missing_fixed()   # saves from before the storage chest / the coop / the barn get them
	farm.set_wings(n.house_built)   # the extensions seen from outside follow what is built
	if data.has("greenhouse"):
		beds().from_dict(data.greenhouse)
	else:
		beds().from_dict(new_greenhouse().to_dict())
	for key in n:
		set(key, n[key])
	baby_held = false   # never saved: the baby is back in the cradle
	crawler_back()   # never saved: the crawler at the plan's place
	swing = {}   # never saved: a swing in the air when loading is dropped, it never lands on the loaded game
	charge_tool = ""
	Child.sync_stage(flags, day_number())   # the cradle follows the loaded day
	Companion.clear()   # no one walking with the farmer in a loaded game
	Scion.record(flags, day_number())   # a save from before the twig's planting day: planted the day it is loaded on
	DateFlags.day_start(flags, year, season_name(), day)   # a date already past (Nana's scarf, fall 19): set at the load, as the morning would
	sync_build_flag()
	MapManager.set_built(house_built)
	MapManager.set_flags(flags)
	fishing = Fishing.new(fish_data)
	fishing.dry_casts = dry
	maps = MapManager.new()
	maps.id = place.id
	maps.pos = place.pos
	maps.facing = place.facing
	_accum = 0.0
	_shown_state = body_state()
	day_started.emit()   # the views redo weather and light
	forage_changed.emit()
	map_changed.emit(maps.id)   # and put the farmer where the save says
	changed.emit()
	return ""


func quick_save() -> void:
	var err := SaveGame.write(self)
	message.emit("Game saved." if err == "" else err)


func quick_load() -> void:
	var err := SaveGame.read(self)
	message.emit("Game loaded." if err == "" else "Could not load: %s." % err)


func _input(event: InputEvent) -> void:
	note_input(event)


## Remembers which kind of device the last real input came from: a key or mouse click is the
## keyboard / mouse, a pad button or a stick / trigger pushed past PAD_DEADZONE is the pad.
## Mouse movement and stick drift change nothing. Emits input_device_changed only on a change.
func note_input(event: InputEvent) -> void:
	var pad: bool
	if event is InputEventJoypadButton and event.pressed:
		pad = true
		_note_pad_device(event.device)
	elif event is InputEventJoypadMotion and absf(event.axis_value) >= PAD_DEADZONE:
		pad = true
		_note_pad_device(event.device)
	elif (event is InputEventKey or event is InputEventMouseButton) and event.pressed:
		pad = false
	else:
		return
	if pad != pad_active:
		pad_active = pad
		input_device_changed.emit(pad)


func _note_pad_device(device: int) -> void:
	if device != pad_device:
		var was := pad_style()
		pad_device = device
		Controls.style_now = pad_style()
		if pad_style() != was and pad_active:
			input_device_changed.emit(true)   # the hints redraw with the other names


## The pad button style in use ("xbox" or "playstation"): the Pad buttons setting, or with
## Auto what the last pad used says it is (Controls.style_of on its name and guid).
func pad_style() -> String:
	if pad_style_setting == Controls.STYLE_XBOX or pad_style_setting == Controls.STYLE_PLAYSTATION:
		return pad_style_setting
	if pad_device < 0:
		return Controls.STYLE_XBOX
	var info: Array = joy_lookup.call(pad_device) if joy_lookup.is_valid() else [Input.get_joy_name(pad_device), Input.get_joy_guid(pad_device)]
	return Controls.style_of(str(info[0]), str(info[1]))


## A pad button as the player's pad names it ("A" / "Cross", "LB" / "L1"...).
func pad_text(button: int) -> String:
	return settings.controls.pad_name(button, pad_style()) if settings != null else "-"


func _unhandled_input(event: InputEvent) -> void:
	if paused():
		return
	if event.is_action_pressed("quick_save"):
		quick_save()
	elif event.is_action_pressed("quick_load"):
		quick_load()


# --- setup ------------------------------------------------------------------

func _load_json(path: String) -> Dictionary:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary:
		return data
	push_error("Could not read " + path)
	return {}


## The game actions and their keys: the player's own from the settings, else the defaults in
## data/controls.json.
func _setup_input() -> void:
	(settings.controls if settings != null else Controls.make()).apply()
