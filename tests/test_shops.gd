extends SceneTree
## Headless shop checks (data/shops.json, Shop, ShopMenu, Game's shop calls and saved jobs,
## the shop maps and doors, the counter and the screen). Run:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/test_shops.gd

const TOOLS: Array[String] = ["hoe", "can", "sickle", "hammer", "axe", "seeds", "food"]
const TOOLS_ALL: Array[String] = ["hoe", "can", "sickle", "hammer", "axe", "seeds", "food", "rod"]

var failures := 0
var crops: Dictionary
var foods: Dictionary
var tools_data: Dictionary
var fish_rules: Dictionary
var animal_rules: Dictionary
var _frame := 0


func _init() -> void:
	crops = JSON.parse_string(FileAccess.get_file_as_string("res://data/crops.json"))
	foods = JSON.parse_string(FileAccess.get_file_as_string("res://data/foods.json")).foods
	tools_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/tools.json"))
	fish_rules = JSON.parse_string(FileAccess.get_file_as_string("res://data/fish.json"))
	animal_rules = Animals.data()
	_data()
	_hours()
	_stock_and_deals()
	_upgrades()
	_maps()
	_game()
	_menu()
	_save()
	_rucksack()
	_animal_goods()
	_barn_goods()
	_builds()
	_builder_away()
	_build_storm_day()
	_kajika_job()
	_rod()
	_extras_save()
	_ores_and_finds()
	_dishes_sold()
	_teahouse()


# The real Game autoload and a screen need the tree, so they wait for the first frame.
func _process(_delta: float) -> bool:
	_frame += 1
	if _frame == 1:
		_counter_and_screen()
		print("test_shops: %s (%d failed)" % ["OK" if failures == 0 else "FAILED", failures])
		quit(1 if failures else 0)
	return false


## Every shop in the data has a known map with a counter for it, sane hours, stock with
## prices, and upgrades only for tools that have that level.
func _data() -> void:
	var ids := Shop.ids()
	check("general" in ids and "smithy" in ids, "data: a general store and a smithy")
	for id in ids:
		var s := Shop.make(id, crops, foods)
		check(s != null and s.name != "", "data: %s loads" % id)
		check(s.open_hour >= 0 and s.open_hour < s.close_hour and s.close_hour <= 24, "data: %s hours" % id)
		for day in s.days_off:
			check(day in Shop.DAY_NAMES, "data: %s day off %s is a weekday" % [id, day])
		check(MapManager.has(s.map) and MapManager.data(s.map).indoor, "data: %s has an indoor map" % id)
		var m := MapManager.data(s.map)
		var counter := false
		for p in m.props:
			counter = counter or (p.get("use", "") == "shop" and p.get("shop", "") == id)
		check(counter, "data: %s map has its counter" % id)
		check(m.spawns.has("counter") and m.prop_at(m.spawns.counter[0] + m.spawns.counter[1]).get("shop", "") == id,
			"data: %s counter spawn faces the counter" % id)
		check(m.spawns.has("keeper"), "data: %s has a keeper spot" % id)
		for season in ["spring", "summer", "fall", "winter"]:
			for e in s.stock(season):
				check(e.price > 0, "data: %s sells %s for a price" % [id, e.item])
				var crop: String = e.item.trim_prefix("seeds:")
				if e.item.begins_with("seeds:"):
					check(crops.has(crop) and season in crops[crop].seasons, "data: %s seeds %s in their season %s" % [id, crop, season])
				elif e.to == "animal":
					check(animal_rules.kinds.has(Shop.animal_of(e.item).kind), "data: %s sells the animal %s" % [id, e.item])
				elif e.to == "feed" or e.to == "fodder":
					check(e.item == e.to, "data: %s sells %s" % [id, e.to])
				elif animal_rules.get("items", {}).has(e.item):
					check(s.item_name(e.item) == animal_rules.items[e.item].name, "data: %s calls %s by its name" % [id, e.item])
				elif Keepsakes.is_keepsake(e.item):   # the store's mizuhiki knot (data/marriage.json)
					check(not Keepsakes.keepsake(e.item).is_empty() and s.item_name(e.item) == Keepsakes.name_of(e.item), "data: %s keepsake %s exists" % [id, e.item])
				else:
					check(e.item.begins_with("food:") and foods.has(e.item.trim_prefix("food:")), "data: %s food %s exists" % [id, e.item])
		for tool in s.upgrade_tools:
			var top: int = fish_rules.rod.bite_factor.size() if tool == "rod" else tools_data.tools.get(tool, {}).get("max_charge", []).size()
			check(tool in TOOLS_ALL and top > 1, "data: %s upgrades the tool %s" % [id, tool])
			for lv in s.tool_upgrade_levels.get(tool, s.upgrade_levels):
				check(int(lv) >= 2 and int(lv) <= top, "data: %s level %s exists for %s" % [id, lv, tool])
		var last := 0
		for e in s.rucksack_levels:
			check(int(e.slots) > last and int(e.price) > 0, "data: %s rucksack levels grow" % id)
			last = int(e.slots)
		for b in s.builds:
			check(s.build_map == MapManager.HOME and int(s.builds[b].price) > 0 and int(s.builds[b].days) >= 1, "data: %s builds %s" % [id, b])
			if s.builds[b].has("site"):   # built away from the farm and the house (Kajika-yu's pool): a story flag before and after, Hachiro's own plan
				check(str(s.builds[b].get("needs", "")) != "" and str(s.builds[b].get("sets", "")) != "" and str(s.builds[b].get("work_flag", "")) != "", "data: the site job %s has needs, sets and a work flag" % b)
				continue
			var on_map := str(s.builds[b].get("farm", "house"))   # a farm job builds onto that building's map
			if on_map == "silo":   # the silo is no animal home and has no map of its own: the farm's footprint and its rules
				check(str(Animals.data().get("silo", {}).get("build", "")) == b and FarmGrid.SILO.has_area(), "data: animals.json silo is built by %s" % b)
				check(str(s.builds[b].get("work_flag", "")) != "", "data: %s sets a work flag for Hachiro's plan" % b)
				continue
			if on_map == "greenhouse":   # a building of its own: the farm's footprint, its door an extension of the farm map, its own map inside
				var farm_raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/farm.json"))
				var doors: Array = farm_raw.extensions.get(b, {}).get("doors", [])
				check(doors.size() == 1 and doors[0].to == "greenhouse" and FarmGrid.GREENHOUSE.has_point(Vector2i(int(doors[0].cells[0][0]), int(doors[0].cells[0][1]))), "data: farm.json's %s extension adds the door into the greenhouse" % b)
				check(MapManager.data("greenhouse").plots.has_area() and str(s.builds[b].get("work_flag", "")) != "", "data: the greenhouse map has its beds, the job a work flag")
				continue
			var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s.json" % on_map))
			check(raw.extensions.has(b), "data: %s.json has the %s extension" % [on_map, b])
			if s.builds[b].has("farm"):
				var wing: Dictionary = Animals.data().homes[on_map].get("wing", {})
				check(str(wing.get("build", "")) == b, "data: homes.%s.wing is built by %s" % [on_map, b])
	# Every mix of extensions makes a house that still has its futon, door and spawns free.
	var ext: Array = Shop.make("general", crops, foods).builds.keys().filter(func(b): return not Shop.make("general", crops, foods).builds[b].has("farm") and not Shop.make("general", crops, foods).builds[b].has("site"))   # the farm jobs: test_animals; a site job (Kajika-yu) changes no house
	for mask in 1 << ext.size():
		var on := []
		for i in ext.size():
			if mask & (1 << i):
				on.append(ext[i])
		var r := MapManager.load_map("house", on)
		check(r[0] == "", "house with %s parses: %s" % [on, r[0]])
		if r[0] == "":
			var m: MapData = r[1]
			check(m.door_at(Vector2i(4, 6)).to == "farm" and m.prop_at(Vector2i(1, 1)).get("use", "") == "sleep", "house with %s: door and futon" % [on])
			for sp in m.spawns:
				check(not m.is_solid(m.spawns[sp][0]), "house with %s: spawn %s is free" % [on, sp])
			check(not m.is_solid(Vector2i(4, 5)), "house with %s: the way in is free" % [on])
	var store := Shop.make("general", crops, foods)
	check(store.price("seeds:turnip", "spring") == int(crops.turnip.seed_price), "data: seed price from crops.json")
	check(store.price("food:milk", "summer") == 100, "data: a price set in shops.json wins")
	check(store.price("seeds:turnip", "summer") == -1, "data: spring seeds aren't sold in summer")
	# Every crop's seeds are on the store's shelf in each of its seasons (daikon and rice too).
	for crop in crops:
		for season in crops[crop].seasons:
			check(store.price("seeds:" + crop, season) == int(crops[crop].seed_price), "data: the store sells %s seeds in %s" % [crop, season])
	check(store.price("seeds:rice", "summer") > 0 and store.price("seeds:rice", "fall") > 0 and store.price("seeds:daikon", "summer") == -1,
		"data: rice seeds in summer and fall, daikon only in fall")
	check(store.buy_back("daikon") == int(crops.daikon.sell) * int(store.buys.crop) / 100 and store.buy_back("rice") > 0, "data: the store buys daikon and rice")
	check(Shop.make("nowhere", crops, foods) == null, "data: unknown shop")


func _fixture() -> Dictionary:
	return {"closed_message": "%s shut. %s, %s.", "shops": {"t": {"name": "Test Shop", "map": "store",
		"open": [9, 17], "days_off": ["sun", "wed"],
		"stock": {"spring": [{"item": "seeds:turnip"}, {"item": "seeds:corn", "price": 999}], "any": [{"item": "food:onigiri"}]},
		"buys": {"crop": 75, "food": 50},
		"upgrades": {"tools": ["hoe", "axe"], "levels": {"2": {"price": 100, "days": 2}, "3": {"price": 300, "days": 0, "items": {"turnip": 2}}}}}}}


func _hours() -> void:
	var s := Shop.make("t", crops, foods, _fixture())
	check(s.is_open(9, "mon") and s.is_open(16, "tue"), "open from 9 to before 17")
	check(not s.is_open(8, "mon") and not s.is_open(17, "mon"), "shut before and from closing")
	check(not s.is_open(12, "sun") and not s.is_open(12, "wed"), "shut on days off")
	check(s.closed_text(_fixture()) == "Test Shop shut. 9:00-17:00, closed Sun, Wed.", "closed text: %s" % s.closed_text(_fixture()))
	s.days_off.clear()
	check(s.days_off_text() == "open every day", "no days off")


func _stock_and_deals() -> void:
	var s := Shop.make("t", crops, foods, _fixture())
	var spring := s.stock("spring")
	check(spring.size() == 3 and spring[0].item == "seeds:turnip" and spring[2].item == "food:onigiri", "season first, then any")
	check(s.stock("fall").size() == 1, "out of season only the any stock")
	var inv := Inventory.empty(TOOLS, {"slots": {"tools": 7, "bag": 2, "hand": 1, "chest": 4}, "stack_max": 10})
	var poor := int(crops.turnip.seed_price) - 1
	var r := s.buy(inv, poor, "seeds:turnip", 1, "spring")
	check(not r.ok and r.money == poor and inv.count("seeds:turnip") == 0, "not enough money: nothing bought")
	r = s.buy(inv, 1000, "seeds:turnip", 3, "spring")
	check(r.ok and r.money == 1000 - 3 * int(crops.turnip.seed_price) and inv.count("seeds:turnip") == 3, "bought 3: %s" % r.note)
	check(not s.buy(inv, 9999, "seeds:turnip", 1, "summer").ok, "out of season can't be bought")
	check(not s.buy(inv, 9999, "food:milk", 1, "spring").ok, "not in stock can't be bought")
	inv.add("potato", 10)
	r = s.buy(inv, 99999, "food:onigiri", 1, "spring")
	check(not r.ok and r.money == 99999 and r.note == "Your rucksack is full.", "a full rucksack refuses")
	r = s.buy(inv, 99999, "seeds:turnip", 7, "spring")
	check(r.ok and inv.count("seeds:turnip") == 10, "stacking onto the same bag still fits")
	# Selling: a percent of the value, rounded down; only what it buys, only what is carried.
	check(s.buy_back("potato") == int(crops.potato.sell) * 75 / 100, "crop bought at 75%")
	check(s.buy_back("food:onigiri") == int(foods.onigiri.price) / 2, "food bought at 50%")
	check(s.buy_back("seeds:turnip") == 0 and s.buy_back("hoe") == 0, "seeds and tools aren't bought")
	r = s.sell(inv, 0, "potato", 4)
	check(r.ok and r.money == 4 * s.buy_back("potato") and inv.count("potato") == 6, "sold 4: %s" % r.note)
	check(not s.sell(inv, 0, "potato", 7).ok and inv.count("potato") == 6, "can't sell more than carried")
	check(not s.sell(inv, 0, "seeds:turnip", 1).ok, "can't sell what it doesn't buy")
	var list := s.sellable(inv)
	check(list.size() == 1 and list[0].item == "potato" and list[0].have == 6, "sellable: what it buys from the rucksack")


func _upgrades() -> void:
	var s := Shop.make("t", crops, foods, _fixture())
	check(s.upgrade_offer("hoe", 1) == {"level": 2, "price": 100, "days": 2, "items": {}}, "offer for level 2")
	check(s.upgrade_offer("hoe", 3).is_empty() and s.upgrade_offer("can", 1).is_empty(), "no offer past the data or for other tools")
	var inv := Inventory.starting(TOOLS)
	var r := s.start_upgrade(inv, 50, "hoe", 1, 10)
	check(not r.ok and inv.id_at("tools", 0) == "hoe", "no money: the hoe stays")
	r = s.start_upgrade(inv, 500, "hoe", 1, 10, true)
	check(not r.ok and r.note == "One tool at a time, please.", "busy smith refuses")
	r = s.start_upgrade(inv, 500, "hoe", 1, 10)
	check(r.ok and r.money == 400 and inv.id_at("tools", 0) == "" and inv.count("hoe", ["tools"]) == 0, "the hoe is handed in")
	check(r.job == {"tool": "hoe", "level": 2, "ready": 12, "slot": 0}, "job %s" % r.job)
	check(not Shop.job_ready(r.job, 11) and Shop.job_ready(r.job, 12), "ready after the days")
	check(not s.start_upgrade(inv, 500, "hoe", 1, 10).ok, "a tool not in the tool slots can't be handed in")
	check(Shop.give_back(inv, r.job) == "tools" and inv.id_at("tools", 0) == "hoe", "the hoe goes back in its slot")
	# Materials: needed and taken; the slot taken meanwhile: another tool slot, else the chest.
	r = s.start_upgrade(inv, 500, "axe", 2, 3)
	check(not r.ok and r.note.begins_with("Bring 2"), "materials missing: %s" % r.note)
	inv.add("turnip", 3)
	r = s.start_upgrade(inv, 500, "axe", 2, 3)
	check(r.ok and inv.count("turnip") == 1 and r.job.ready == 3 and r.note.ends_with("Ready now."), "materials taken, ready the same day")
	inv.slots.tools[4] = {"id": "hoe", "n": 1}
	inv.slots.tools[0] = {}
	check(Shop.give_back(inv, r.job) == "tools" and inv.id_at("tools", 0) == "axe", "the axe takes a free tool slot")
	for i in inv.size("tools"):
		if inv.id_at("tools", i) == "":
			inv.slots.tools[i] = {"id": "seeds", "n": 1}
	inv.slots.tools[0] = {"id": "seeds", "n": 1}
	var chest := inv.size("chest")
	check(Shop.give_back(inv, {"tool": "axe", "level": 3, "ready": 0, "slot": 0}) == "chest" and inv.count("axe", ["chest"]) == 1,
		"no free tool slot: into the chest")
	check(inv.size("chest") >= chest, "the chest never shrinks")


## The village doors lead into the shops and back; the counters are props.
func _maps() -> void:
	var t := MapManager.data("town")
	var store := _door_to(t, "store")   # found by where it leads: the village's layout moves
	var smith := _door_to(t, "smithy")
	check(store.to == "store" and store.shop == "general", "the noren house is the store")
	check(smith.to == "smithy" and smith.shop == "smithy", "the north-east house is the smithy")
	for id in ["store", "smithy"]:
		var m := MapManager.data(id)
		check(m.indoor and m.door_at(Vector2i(4, 6)).to == "town", "%s: indoors, door back to the village" % id)
		check(not m.is_solid(m.spawns.keeper[0]), "%s: the keeper spot is free" % id)


## The door of map `m` that leads to `to` ({} when there is none).
func _door_to(m: MapData, to: String) -> Dictionary:
	for d in m.doors:
		if str(d.get("to", "")) == to:
			return d
	return {}


## Game: closed doors and counters, buying, selling, an upgrade over days.
func _game() -> void:
	var g := _new_game()
	var seen := {"opened": [], "said": []}
	g.shop_requested.connect(func(id): seen.opened.append(id))
	g.message.connect(func(t): seen.said.append(t))
	var store_door := _door_to(MapManager.data("town"), "store")
	var at: Vector2i = store_door.cells[0]
	g.go_to_map("town", at + Vector2i.DOWN, Vector2i.UP)
	g.hour = 7
	g.use_door(store_door)
	check(g.maps.id == "town" and seen.said.back().begins_with("Yorozu Store is closed"), "a shut shop's door says so")
	g.hour = 10
	g.use_door(store_door)
	check(g.maps.id == "store", "an open shop's door leads in")
	check(g.weekday() == "mon" and g.day_number() == 0, "the first day is a Monday, day 0")
	g.day = 7
	check(g.weekday() == "sun", "day 7 is a Sunday")
	check(not g.open_shop("general") and seen.opened.is_empty(), "the store's counter is shut on Sunday")
	check(g.open_shop("general", true) and seen.opened == ["general"], "forced open (the screenshot flag)")
	g.day = 1
	check(g.open_shop("general") and seen.opened.size() == 2, "Monday 10:00: open")
	check(not g.open_shop("nowhere"), "no such shop")
	var money: int = g.money
	var r: Dictionary = g.shop_buy("general", "food:dango", 2)
	check(r.ok and g.money == money - 2 * int(foods.dango.price) and g.count("food:dango") == 2, "Game buys: %s" % r.note)
	g.inventory.add("turnip", 5)
	money = g.money
	r = g.shop_sell("general", "turnip", 5)
	check(r.ok and g.money == money + 5 * (int(crops.turnip.sell) * 80 / 100) and g.count("turnip") == 0, "Game sells: %s" % r.note)
	# The smithy: hand in (with the ores from the rucksack), wait, collect one level up.
	g.money = 5000
	r = g.shop_upgrade("smithy", "hoe")
	check(not r.ok and r.note == "Bring 3 Akagane ore." and g.money == 5000 and g.inventory.count("hoe", ["tools"]) == 1, "no ore: %s" % r.note)
	g.inventory.add("mine:akagane", 2)
	r = g.shop_upgrade("smithy", "hoe")
	check(not r.ok and r.note == "Bring 1 Akagane ore." and g.count("mine:akagane") == 2, "short of ore: %s" % r.note)
	g.inventory.add("mine:akagane", 2)
	r = g.shop_upgrade("smithy", "hoe")
	check(r.ok and g.count("mine:akagane") == 1, "three ores taken from the rucksack")
	check(r.ok and g.money == 4000 and g.shop_jobs.smithy.tool == "hoe" and g.inventory.count("hoe", ["tools"]) == 0, "hoe left at the smithy")
	check(not g.shop_upgrade("smithy", "axe").ok, "one job at a time")
	r = g.shop_collect("smithy")
	check(not r.ok and r.note == "Not ready yet. Come back on Spring 3, Year 1.", "too early: %s" % r.note)
	g.end_day()
	g.end_day()
	r = g.shop_collect("smithy")
	check(r.ok and g.tool_level("hoe") == 2 and g.inventory.id_at("tools", 0) == "hoe" and g.shop_jobs.is_empty(), "collected: %s" % r.note)
	check(int(g.tool_exp.hoe) == int(tools_data.tools.hoe.exp_to_level[0]), "the hoe's experience starts at level 2")
	check(not g.shop_collect("smithy").ok, "nothing more to collect")
	check(g.date_of(0) == "Spring 1, Year 1" and g.date_of(125) == "Spring 6, Year 2", "dates of day numbers")
	g.free()


func _menu() -> void:
	var g := _new_game()
	var m := ShopMenu.new(g, "general")
	check(m.tabs == ["buy", "sell", "build"], "store tabs %s" % [m.tabs])
	check(ShopMenu.new(g, "smithy").tabs == ["tools", "sell"], "smithy tabs")
	var rows := m.rows()
	check(rows.size() == 20 and rows[0].item == "rucksack" and rows[1].item == "animal:chicken" and rows[9].item == "musubi_cord"
		and rows[10].item == "seeds:turnip" and rows[19].item == Marriage.item(),
		"spring stock: the rucksack, 9 supplies (the musubi cord last), 4 for spring, 6 any (the mizuhiki knot last)")
	m.move(-1)
	check(m.cursor == 19, "the cursor wraps up")
	m.move(1)
	check(m.most() == 1, "one rucksack at a time")
	m.point(10)
	var bag := int(crops.turnip.seed_price)
	g.money = 2 * bag + 60
	m.change_count(1)
	check(m.count == 2 and m.total() == 2 * bag, "two turnip bags cost %d" % (2 * bag))
	m.change_count(1)
	check(m.count == 1, "only two affordable: wraps to 1")
	m.change_count(-1)
	check(m.count == 2, "left from 1 goes to the most")
	var before: int = g.count("seeds:turnip")
	check(m.choose().begins_with("Bought 2") and m.last_ok and g.money == 60 and g.count("seeds:turnip") == before + 2, "bought through the menu")
	check(m.count == 1, "the count drops to what is still affordable")
	m.next_tab()
	check(m.tab_id() == "sell" and m.rows().is_empty() and m.choose() == "Nothing to sell here.", "nothing to sell")
	g.inventory.add("potato", 3)
	check(m.rows().size() == 1 and m.most() == 3, "potatoes to sell")
	m.change_count(-1)
	m.choose()
	check(g.count("potato") == 0 and m.rows().is_empty() and m.cursor == 0, "sold them all, list empty")
	var t := ShopMenu.new(g, "smithy")
	check(t.rows().size() == 6 and t.current().state == "short" and t.current().price == 1000 and t.current().lack == {"mine:akagane": 3},
		"smithy offers, short of ore")
	g.inventory.add("mine:akagane", 9)
	check(t.current().state == "offer" and t.current().items == {"mine:akagane": 3}, "with the ore it's an offer")
	g.money = 999
	check(not t.choose().is_empty() and not t.last_ok and g.shop_jobs.is_empty(), "not enough money for the smith")
	g.money = 2000
	t.choose()
	check(t.last_ok and t.rows()[0].state == "away" and t.rows()[1].state == "busy", "hoe away, others wait")
	g.tool_levels.axe = 5
	check(t.rows()[4].state == "top", "a top-level axe")
	g.inventory.slots.tools[2] = {}
	g.shop_jobs.clear()
	check(t.rows()[2].state == "missing", "a sickle not in the tool slots")
	g.free()


func _save() -> void:
	var a := _new_game()
	a.money = 3000
	a.inventory.add("mine:akagane", 3)
	a.shop_upgrade("smithy", "can")
	var saved: Dictionary = a.to_dict()
	check(saved.shop_jobs == {"smithy": {"tool": "can", "level": 2, "ready": 2, "slot": 1}}, "saved job %s" % saved.shop_jobs)
	var b := _new_game()
	check(b.from_dict(JSON.parse_string(JSON.stringify(saved))) == "", "loads")
	check(b.to_dict() == saved and b.shop_jobs.smithy.ready == 2 and b.inventory.count("can", ["tools"]) == 0, "the job comes back")
	var old := saved.duplicate(true)
	old.erase("shop_jobs")
	check(b.from_dict(old) == "" and b.shop_jobs.is_empty(), "a save from before shops loads with no jobs")
	for bad in [[], {"nowhere": {"tool": "can", "level": 2, "ready": 2, "slot": 1}},
			{"general": {"tool": "can", "level": 2, "ready": 2, "slot": 1}},
			{"smithy": {"tool": "seeds", "level": 2, "ready": 2, "slot": 1}},
			{"smithy": {"tool": "can", "level": 9, "ready": 2, "slot": 1}},
			{"smithy": {"tool": "can", "level": 2, "ready": -1, "slot": 1}},
			{"smithy": {"tool": "can", "level": 2, "ready": 2}}]:
		var d := saved.duplicate(true)
		d.shop_jobs = bad
		check(b.from_dict(d) != "", "refused jobs %s" % str(bad))
	a.free()
	b.free()


## Bigger rucksacks: bought once per level, in order, the bag keeps what is in it.
func _rucksack() -> void:
	var s := Shop.make("general", crops, foods)
	check(s.rucksack_offer(8) == {"item": "rucksack", "level": 2, "slots": 12, "price": 2000, "to": "rucksack"}, "first bigger rucksack")
	check(s.rucksack_offer(12).slots == 16 and s.rucksack_offer(12).price == 6500, "then the biggest")
	check(s.rucksack_offer(16).is_empty() and Shop.make("smithy", crops, foods).rucksack_offer(8).is_empty(), "none past the top, none at the smithy")
	var g := _new_game()
	g.inventory.add("turnip", 3)
	g.money = 1999
	var r: Dictionary = g.shop_buy("general", "rucksack")
	check(not r.ok and g.money == 1999 and g.inventory.size("bag") == 8 and r.note == "Not enough money (2000 G).", "rucksack: no money")
	g.money = 9500
	r = g.shop_buy("general", "rucksack")
	check(r.ok and g.money == 7500 and g.inventory.size("bag") == 12 and g.count("turnip") == 3, "rucksack level 2: %s" % r.note)
	var m := ShopMenu.new(g, "general")
	check(m.rows()[0].item == "rucksack" and m.rows()[0].slots == 16, "the menu offers the next one")
	check(m.choose().begins_with("Your rucksack has 16") and g.money == 1000 and g.inventory.size("bag") == 16, "rucksack level 3 through the menu")
	check(m.rows()[0].item != "rucksack", "no rucksack row at the top level")
	g.house_built.append("kitchen")
	check(m.rows()[0].item == "kitchen:knife" and m.rows()[0].price == 600, "with a kitchen, its tools head the buy tab")
	g.house_built.erase("kitchen")
	g.money = 99999
	r = g.shop_buy("general", "rucksack")
	check(not r.ok and g.money == 99999 and g.inventory.size("bag") == 16 and r.note == "That's the biggest rucksack there is.", "rucksack: max level")
	g.free()


## Chickens (only with room in the coop), feed into the coop's sack, Animal Medicine.
func _animal_goods() -> void:
	var g := _new_game()
	var room: int = g.animals.room("coop")
	check(room == 4 and g.shop_room("general", "animal:chicken") == 4, "the coop has room for 4 more")
	var hen: int = g.shop("general").price("animal:chicken", "spring")
	g.money = hen - 1
	var r: Dictionary = g.shop_buy("general", "animal:chicken")
	check(not r.ok and g.money == hen - 1 and g.animals.list.size() == 2, "chicken: no money")
	g.money = 99999
	r = g.shop_buy("general", "animal:chicken", 5)
	check(not r.ok and g.money == 99999 and g.animals.list.size() == 2 and r.note == "The coop is full.", "five don't fit: none bought")
	r = g.shop_buy("general", "animal:chicken", 4)
	check(r.ok and g.money == 99999 - 4 * hen and g.animals.list.size() == 6 and g.animals.is_adult(g.animals.list[5]), "4 grown hens: %s" % r.note)
	r = g.shop_buy("general", "animal:chicken")
	check(not r.ok and g.animals.list.size() == 6 and r.note == "The coop is full.", "chicken: coop full")
	var m := ShopMenu.new(g, "general")
	m.point(1)
	check(m.current().item == "animal:chicken" and m.most() == 1 and not m.choose().begins_with("Bought") and not m.last_ok, "the menu refuses a hen for a full coop")
	var feed: int = g.animals.feed_stock
	var portion: int = g.shop("general").price("feed", "spring")
	g.money = 20 * portion - 1
	check(not g.shop_buy("general", "feed", 20).ok and g.animals.feed_stock == feed, "feed: no money")
	g.money = 20 * portion
	r = g.shop_buy("general", "feed", 20)
	check(r.ok and g.money == 0 and g.animals.feed_stock == feed + 20 and g.count("feed") == 0, "20 feed into the sack: %s" % r.note)
	var cure: int = g.shop("general").price("medicine", "spring")
	g.money = 2 * cure
	r = g.shop_buy("general", "medicine", 2)
	check(r.ok and g.money == 0 and g.count("medicine") == 2 and r.note == "Bought 2 Animal medicine for %d G." % (2 * cure), "medicine: %s" % r.note)
	check(not g.shop_buy("general", "medicine").ok, "medicine: no money")
	# A kind the game doesn't know (cows before the barn) has no room; the shop refuses.
	var fx := {"shops": {"t": {"name": "T", "map": "store", "stock": {"any": [{"item": "animal:cow", "price": 10, "to": "animal"}]}}}}
	var t := Shop.make("t", crops, foods, fx)
	check(not t.buy(g.inventory, 100, "animal:cow", 1, "spring", 0).ok and t.buy(g.inventory, 100, "animal:cow", 1, "spring", 1).to == "animal",
		"no room: refused; room: the caller delivers")
	g.free()


## Cows, sheep, calves and lambs into the barn (only with room), fodder into its loft.
func _barn_goods() -> void:
	var g := _new_game()
	var store: Shop = g.shop("general")
	var cow := store.price("animal:cow", "spring")
	check(cow > 0 and store.price("animal:sheep", "winter") > 0 and store.price("fodder", "fall") > 0, "barn goods sold all year")
	check(store.price("animal:cow:young", "spring") < cow and store.price("animal:sheep:young", "spring") < store.price("animal:sheep", "spring"),
		"a calf / lamb costs less than a grown one")
	check(Shop.animal_of("animal:cow") == {"kind": "cow", "young": false} and Shop.animal_of("animal:sheep:young") == {"kind": "sheep", "young": true},
		"animal items name the kind and the young")
	check(g.animals.room("barn") == 6 and g.shop_room("general", "animal:cow") == 6 and g.shop_room("general", "animal:sheep:young") == 6,
		"the barn starts empty with room for 6")
	var hens: int = g.animals.list.size()
	g.money = cow - 1
	var r: Dictionary = g.shop_buy("general", "animal:cow")
	check(not r.ok and g.money == cow - 1 and g.animals.in_home("barn").is_empty(), "cow: no money")
	g.money = 99999
	r = g.shop_buy("general", "animal:cow", 2)
	var barn: Array = _barn(g)
	check(r.ok and g.money == 99999 - 2 * cow and barn.size() == 2 and barn[1].kind == "cow" and g.animals.is_adult(barn[1]),
		"2 grown cows: %s" % r.note)
	check(g.shop_room("general", "animal:chicken") == 6 - hens, "cows don't take the coop's room")
	var money: int = g.money
	r = g.shop_buy("general", "animal:cow:young")
	barn = _barn(g)
	check(r.ok and g.money == money - store.price("animal:cow:young", "spring") and barn[2].kind == "cow" and not g.animals.is_adult(barn[2]),
		"a calf: %s" % r.note)
	r = g.shop_buy("general", "animal:sheep:young")
	barn = _barn(g)
	check(r.ok and barn[3].kind == "sheep" and not g.animals.is_adult(barn[3]), "a lamb: %s" % r.note)
	money = g.money
	r = g.shop_buy("general", "animal:sheep", 3)
	check(not r.ok and g.money == money and g.animals.in_home("barn").size() == 4 and r.note == "The barn is full.", "three sheep don't fit: none bought")
	r = g.shop_buy("general", "animal:sheep", 2)
	barn = _barn(g)
	check(r.ok and barn.size() == 6 and barn[5].kind == "sheep" and g.animals.is_adult(barn[5]), "2 grown sheep: %s" % r.note)
	r = g.shop_buy("general", "animal:cow:young")
	check(not r.ok and r.note == "The barn is full." and g.animals.in_home("barn").size() == 6 and g.animals.list.size() == hens + 6, "barn full")
	var m := ShopMenu.new(g, "general")
	m.point(2)
	check(m.current().item == "animal:cow" and m.most() == 1 and not m.choose().begins_with("Bought") and not m.last_ok, "the menu refuses a cow for a full barn")
	var loft: int = g.animals.stock_of("barn")
	var bundle := store.price("fodder", "spring")
	g.money = 30 * bundle - 1
	check(not g.shop_buy("general", "fodder", 30).ok and g.animals.stock_of("barn") == loft, "fodder: no money")
	g.money = 30 * bundle
	r = g.shop_buy("general", "fodder", 30)
	check(r.ok and g.money == 0 and g.animals.stock_of("barn") == loft + 30 and g.count("fodder") == 0 and g.animals.feed_stock == g.animals.stock_of("coop"),
		"30 fodder into the loft: %s" % r.note)
	check(g.shop_room("general", "fodder") == ShopMenu.MOST, "any amount of fodder fits")
	g.free()


## The animals in the barn, in stall order.
func _barn(g: Node) -> Array:
	var out := []
	for i in g.animals.in_home("barn"):
		out.append(g.animals.list[i])
	return out


## House extensions: ordered and paid at the store, one at a time, finished overnight on the
## ready day; the house map and the chest follow.
func _builds() -> void:
	var g := _new_game()
	var said := []
	g.message.connect(func(t): said.append(t))
	var kitchen := int(Shop.make("general", crops, foods).builds.kitchen.price)
	g.money = kitchen - 1
	var r: Dictionary = g.shop_build("general", "kitchen")
	check(not r.ok and g.money == kitchen - 1 and g.house_job.is_empty() and r.note == "Not enough money (%d G)." % kitchen, "build: no money")
	g.money = 30000
	r = g.shop_build("general", "kitchen")
	check(r.ok and g.money == 30000 - kitchen and g.house_job == {"build": "kitchen", "ready": 3, "shop": "general"}, "kitchen ordered: %s" % r.note)
	check(r.note == "Ordered the kitchen corner for %d G. Done in 3 days." % kitchen, "order note: %s" % r.note)
	check(not g.shop_build("general", "kitchen").ok and not g.shop_build("general", "room").ok and g.money == 30000 - kitchen, "one job at a time")
	check(not g.shop_build("general", "nowhere").ok and not g.shop_build("smithy", "kitchen").ok, "unknown builds refused")
	var m := ShopMenu.new(g, "general")
	m.next_tab(2)
	var states := []
	for row in m.rows():
		states.append(row.state)
	check(m.tab_id() == "build" and states == ["busy", "building", "busy", "busy", "busy", "busy", "busy"], "build rows: %s" % [states])
	g.end_day()
	g.end_day()
	check(not g.has_built("kitchen") and MapManager.data("house").prop_at(Vector2i(1, 5)).is_empty(), "not done before the ready day")
	g.end_day()
	check(g.has_built("kitchen") and g.house_job.is_empty() and g.day_number() == 3, "done on day 3")
	check(MapManager.data("house").prop_at(Vector2i(1, 5)).get("kind", "") == "kamado", "the house map has the stove now")
	check(g.maps.id == "house" and "Hachiro the carpenter has finished the kitchen corner." in said, "the morning message")
	r = g.shop_build("general", "kitchen")
	check(not r.ok and r.note == "The kitchen corner is already built." and g.money == 30000 - kitchen, "build: already built")
	r = g.shop_build("general", "chest")
	check(r.ok and m.rows()[0].state == "building" and m.rows()[1].state == "done", "chest ordered, kitchen done")
	g.end_day()
	g.end_day()
	check(g.has_built("chest") and g.inventory.size("chest") == 48, "the chest has 48 slots")
	check(MapManager.data("house").prop_at(Vector2i(4, 1)).get("use", "") == "storage", "a chest lid in the house")
	r = g.shop_build("general", "room")
	for i in 5:
		g.end_day()
	var house := MapManager.data("house")
	check(g.has_built("room") and house.w == 12 and house.prop_at(Vector2i(9, 2)).get("kind", "") == "kotatsu", "the second room")
	check(not house.is_solid(Vector2i(7, 3)) and house.is_solid(Vector2i(7, 2)) and house.prop_at(Vector2i(1, 5)).kind == "kamado",
		"an opening into the room, the stove still there")
	check(g.house_built == ["kitchen", "chest", "room"], "all three built")
	_greenhouse_job(g, said)
	g.new_game()
	check(MapManager.built.is_empty() and MapManager.data("house").w == 8, "a new game has the plain house")
	g.free()


## While Hachiro builds (Game.BUILD_FLAG, from the morning after the order) his smithy
## counter has nobody and says where he is; he talks about the job; the save keeps it.
func _builder_away() -> void:
	var g := _new_game()
	var said := []
	g.message.connect(func(t): said.append(t))
	g.money = 30000
	g.hour = 10
	check(g.shop_build("general", "kitchen").ok and not g.flags.has(g.BUILD_FLAG), "ordered on day 0: no work yet")
	check(g.open_shop("smithy"), "the order day: the smithy keeps its hours")
	g.end_day()
	g.weather_today = "sunny"
	g.hour = 10
	check(g.flags.get(g.BUILD_FLAG) == "kitchen" and MapManager.flags.get(g.BUILD_FLAG) == "kitchen", "day 1: the kitchen under way")
	check(not g.open_shop("smithy") and said.back() == "A note on the counter: \"Out at the farm, building the kitchen corner. -Hachiro\"",
		"the smithy counter while he builds: %s" % said.back())
	check(g.open_shop("general"), "the store keeps its counter (Sayo)")
	g.weather_today = "storm"
	check(g.open_shop("smithy"), "a storm keeps him at the forge, the smithy open")
	g.weather_today = "sunny"
	var t := {"year": 1, "season": "spring", "day": 2, "weekday": "tue", "weather": "sunny", "flags": g.flags,
		"time": 600, "band": 2, "again": false, "day_number": 1}
	check(Talk.pick("hachiro", t) in ["build_1", "build_2", "build_3"], "he talks about the job at work: %s" % Talk.pick("hachiro", t))
	check(not Talk.pick("hachiro", t.merged({"time": 1150}, true)).begins_with("build"), "not in the evening")
	var saved: Dictionary = g.to_dict()
	check(saved.flags.get(g.BUILD_FLAG) == "kitchen", "the save has the job's flag")
	var b := _new_game()
	check(b.from_dict(JSON.parse_string(JSON.stringify(saved))) == "" and b.flags.get(b.BUILD_FLAG) == "kitchen", "loaded, still under way")
	var broken := saved.duplicate(true)
	broken.house.job = {}
	check(b.from_dict(broken) == "" and not b.flags.has(b.BUILD_FLAG), "a flag without a job is cleared on load")
	g.end_day()
	check(g.flags.get(g.BUILD_FLAG) == "kitchen", "day 2: still at it")
	g.end_day()
	g.weather_today = "sunny"
	g.hour = 10
	check(g.has_built("kitchen") and not g.flags.has(g.BUILD_FLAG) and g.open_shop("smithy"), "done on day 3: back at the counter")
	g.free()
	b.free()
	MapManager.set_built([])


## Kajika-yu's pool (Baths step 4b): Mio's news of the warm spring (mio_warm_water, talking to her
## on the river from heart band 1, once) sets kajika_heard; only then does the store's build tab
## offer the hot spring pool; Hachiro builds it up the gorge (building_kajika, his own note on the
## smithy counter, no lumber by the farmhouse), no room on the record, and when it is done
## kajika_built opens the river map's west door.
func _kajika_job() -> void:
	var g := _new_game()
	var said := []
	g.message.connect(func(t): said.append(t))
	g.money = 30000
	g.hour = 10
	var rows := func() -> Array:
		var m := ShopMenu.new(g, "general")
		m.next_tab(2)
		return m.rows().map(func(r): return str(r.item))
	check(m_tab_ok(g) and not "kajika" in rows.call() and not g.shop_build("general", "kajika").ok and g.money == 30000,
		"the pool not offered before Mio's news")
	var t := EventTriggers.open("river")
	var st := {"year": 1, "season": "spring", "day": 3, "weekday": "wed", "time": 600, "weather": "sunny",
		"flags": {}, "seen": {}, "cell": Vector2i.ZERO, "who": "mio", "hearts": {"mio": 1}}
	check(t.error == "" and t.pick("talk", st) == "mio_warm_water", "talking to Mio on the river at band 1 plays mio_warm_water")
	check(t.pick("talk", st.merged({"hearts": {"mio": 0}}, true)) != "mio_warm_water", "not at band 0")
	check(t.pick("talk", st.merged({"flags": {"kajika_heard": true}}, true)) != "mio_warm_water", "only once (kajika_heard)")
	check(t.pick("talk", st.merged({"hearts": {"mio": 3}}, true)) == "heart_mio", "her heart event first at band 3")
	var ev: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/events/mio_warm_water.json"))
	check(ev.steps.any(func(s): return s.get("do", "") == "set" and s.flags.get("kajika_heard", false)), "the event sets kajika_heard")
	g.flags["kajika_heard"] = true
	check("kajika" in rows.call(), "after it the build tab offers the hot spring pool")
	var price := int(Shop.make("general", crops, foods).builds.kajika.price)
	var r: Dictionary = g.shop_build("general", "kajika")
	check(r.ok and g.money == 30000 - price and r.note == "Ordered the hot spring pool for %d G. Done in 5 days." % price, "ordered: %s" % r.note)
	g.end_day()
	g.weather_today = "sunny"
	g.hour = 10
	check(g.flags.has("kajika_work") and g.flags.get(g.BUILD_FLAG) == "kajika" and not g.flags.has(g.FARM_FLAG), "day 1: under way up the gorge, no farm job")
	var v: Dictionary = Villagers.all().get("hachiro", {})
	check(Villagers.pick_plan(v, g.trigger_state(Vector2i.ZERO)) == "building_kajika", "Hachiro on his gorge plan")
	check(not g.open_shop("smithy") and said.back() == "A note on the counter: \"Up Kajika Gorge, building the hot spring pool. -Hachiro\"",
		"the smithy note says the gorge: %s" % said.back())
	var farm_raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/farm.json"))
	var lumber: Array = farm_raw.props.filter(func(p): return str(p.kind) == "lumber" and str(p.get("flag", "")) == "house_work")
	check(lumber.size() == 1 and "kajika_work" in lumber[0].get("unless", []), "no lumber by the farmhouse for it")
	var door: Dictionary = MapManager.data("river").doors.filter(func(d): return str(d.get("to", "")) == "kajika")[0]
	check(not g.door_unlocked(door), "the shore path still shut while he builds")
	for i in 4:
		g.end_day()
	check(g.has_built("kajika") and g.flags.get("kajika_built", false) and g.door_unlocked(door) and g.house_job.is_empty()
		and not g.flags.has("kajika_work") and g.house_rooms() == 0, "done on day 5: kajika_built, the path open, no room counted")
	check(said.has("Hachiro the carpenter has finished the hot spring pool."), "the morning's word")
	check("kajika" in rows.call(), "the tab shows it built")
	# Then Mio's boat up the gorge (data/baths.json boat): offered on the river by day, not in
	# winter; "Take me up" runs the clock on and sets the farmer down on the gorge's shore path.
	var ts := {"year": 1, "season": "spring", "day": 8, "weekday": "mon", "weather": "sunny", "flags": g.flags,
		"time": 600, "band": 2, "again": false, "day_number": 8, "map": "river"}
	check(Talk.pick("mio", ts) in ["boat_1", "boat_2"], "Mio offers the ride once it is built: %s" % Talk.pick("mio", ts))
	check(not Talk.pick("mio", ts.merged({"season": "winter"}, true)).begins_with("boat"), "not in winter")
	check(not Talk.pick("mio", ts.merged({"flags": {}}, true)).begins_with("boat"), "not before the pool")
	var lines: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/dialogue/talk_mio.json"))
	var b1: Dictionary = lines.lines.filter(func(l): return str(l.get("id", "")) == "boat_1")[0]
	check(b1.choices[0].set.get(g.BOAT_FLAG, "") == "yes", "its first choice sets boat_up")
	g.go_to_map("river", Vector2i(13, 4), Vector2i.DOWN)
	g.hour = 10
	g.minute = 0
	g.baths = JSON.parse_string(FileAccess.get_file_as_string("res://data/baths.json"))   # _new_game loads no baths
	var boat: Dictionary = g.baths.boat
	g.flags[g.BOAT_FLAG] = "no"
	g.dialogue_closed("talk_mio")
	check(g.maps.id == "river" and not g.flags.has(g.BOAT_FLAG), "\"Not today\": stays")
	g.flags[g.BOAT_FLAG] = "yes"
	g.dialogue_closed("talk_mio")
	check(g.maps.id == str(boat.to) and Vector2i(g.maps.pos / 16.0) == Vector2i(int(boat.spawn[0]), int(boat.spawn[1])) and g.hour * 60 + g.minute == 600 + int(boat.minutes)
		and not g.flags.has(g.BOAT_FLAG) and said.back() == str(boat.message), "the ride: up the gorge %d minutes later (%s %s %d:%02d)" % [int(boat.minutes), g.maps.id, g.maps.pos, g.hour, g.minute])
	g.free()
	MapManager.set_built([])


func m_tab_ok(g: Node) -> bool:
	var m := ShopMenu.new(g, "general")
	m.next_tab(2)
	return m.tab_id() == "build"


## A day of the job that Hachiro doesn't spend building (a storm keeps him at the forge)
## doesn't count: the job is due a day later, the smithy note and the build tab say so, and
## the save keeps the lost day.
func _build_storm_day() -> void:
	var g := _new_game()
	var said := []
	g.message.connect(func(t): said.append(t))
	g.money = 30000
	check(g.shop_build("general", "kitchen").ok and int(g.house_job.ready) == 3, "kitchen ordered on day 0, due on day 3")
	g.weather_today = "storm"
	g.weather_tomorrow = "storm"
	g.end_day()
	check(int(g.house_job.ready) == 3 and not g.house_job.has("late"), "a storm on the order day costs nothing (no work yet)")
	# That stormy morning the farmer hears it once outside, and only once.
	var off := "Word from the smithy: \"Too wild out to raise beams. No building today; the kitchen corner will be a day late. -Hachiro\""
	check(g.build_news == off, "the storm morning's word waits: %s" % g.build_news)
	var heard := said.size()
	g.map_arrived()
	check(said.size() == heard, "not told in the house")
	g.go_to_map("farm", Vector2i(4, 5), Vector2i.DOWN)
	g.map_arrived()
	check(said.size() == heard + 1 and said.back() == off and g.build_news == "", "told on stepping out: %s" % said.back())
	g.go_to_map("town", Vector2i(23, 16), Vector2i.UP)
	g.map_arrived()
	check(said.size() == heard + 1, "told once")
	var sm: Shop = g.shop("general")
	for plan in sm.build_off_day:
		check(Villagers.all()[sm.builder].plans.has(plan) and "%s" in str(sm.build_off_day[plan]), "off_day %s names a day plan of the builder" % plan)
	g.weather_today = "storm"
	g.end_day()
	check(int(g.house_job.ready) == 4 and int(g.house_job.late) == 1 and g.flags.get(g.BUILD_FLAG) == "kitchen",
		"a storm on day 1: due a day later %s" % g.house_job)
	g.weather_today = "sunny"
	g.hour = 10
	check(not g.open_shop("smithy") and said.back() == "A note on the counter: \"Out at the farm, building the kitchen corner. The storm cost me a day; done on Spring 5. -Hachiro\"",
		"the smithy note: %s" % said.back())
	var m := ShopMenu.new(g, "general")
	m.next_tab(2)
	var row: Dictionary = m.rows()[1]
	check(m.tab_id() == "build" and row.state == "building" and int(row.ready) == 4 and int(row.late) == 1, "the build tab row %s" % row)
	check(m.shop.build_late % g.date_of(int(row.ready)) == "Done on Spring 5, Year 1, a day late: a storm kept Hachiro at the forge.",
		"the build tab line: %s" % (m.shop.build_late % g.date_of(int(row.ready))))
	var saved: Dictionary = g.to_dict()
	check(saved.house.job == {"build": "kitchen", "ready": 4, "shop": "general", "late": 1}, "saved job %s" % saved.house.job)
	var b := _new_game()
	check(b.from_dict(JSON.parse_string(JSON.stringify(saved))) == "" and b.house_job == g.house_job and b.flags.get(b.BUILD_FLAG) == "kitchen",
		"the lost day comes back with the save")
	for bad in [-1, "one", 1.5]:
		var broken := saved.duplicate(true)
		broken.house.job.late = bad
		check(b.from_dict(broken) != "", "a broken lost-day count is refused: %s" % [bad])
	g.weather_today = "sunny"
	g.weather_tomorrow = "sunny"
	g.end_day()
	check(not g.has_built("kitchen") and g.flags.get(g.BUILD_FLAG) == "kitchen" and g.day_number() == 3, "day 3, the old due day: still at it")
	check(g.build_news == "", "a fair morning: no word")
	g.weather_today = "sunny"
	g.end_day()
	check(g.has_built("kitchen") and g.day_number() == 4 and not g.flags.has(g.BUILD_FLAG), "done on day 4 instead of 3")
	# A day he spends on the job in the rain counts as usual.
	check(g.shop_build("general", "chest").ok and int(g.house_job.ready) == 6, "chest ordered on day 4, due on day 6")
	g.weather_today = "sunny"
	g.end_day()
	g.weather_today = "rain"
	g.end_day()
	check(g.has_built("chest") and g.day_number() == 6, "rain doesn't hold the chest up")
	g.free()
	b.free()
	MapManager.set_built([])


## The rod at the smithy: levels from data/fish.json, a bite factor per level.
func _rod() -> void:
	var g := _new_game()
	check(g.tool_max_level("rod") == 4 and g.tool_level("rod") == 1 and is_equal_approx(g.rod_bite_factor(), 1.0), "the rod starts at level 1")
	check(g.max_charge("rod") == 0, "the rod still doesn't charge")
	var s: Shop = g.shop("smithy")
	check(s.upgrade_offer("rod", 1) == {"level": 2, "price": 800, "days": 2, "items": {"mine:akagane": 2}}, "rod level 2 offer")
	g.inventory.add("mine:akagane", 2)
	check(s.upgrade_offer("rod", 4).is_empty(), "no rod level 5")
	g.money = 799
	check(not g.shop_upgrade("smithy", "rod").ok and g.inventory.count("rod", ["tools"]) == 1, "rod: no money")
	g.money = 800
	var r: Dictionary = g.shop_upgrade("smithy", "rod")
	check(r.ok and g.money == 0 and g.inventory.count("rod", ["tools"]) == 0, "rod handed in: %s" % r.note)
	g.end_day()
	g.end_day()
	r = g.shop_collect("smithy")
	check(r.ok and g.tool_level("rod") == 2 and is_equal_approx(g.rod_bite_factor(), 1.2) and g.inventory.count("rod", ["tools"]) == 1, "rod level 2: %s" % r.note)
	g.tool_levels.rod = 4
	var t := ShopMenu.new(g, "smithy")
	check(t.tab_id() == "tools" and t.rows()[5].item == "rod" and t.rows()[5].state == "top" and is_equal_approx(g.rod_bite_factor(), 1.6), "rod at the top level")
	g.money = 99999
	check(not g.shop_upgrade("smithy", "rod").ok and g.money == 99999, "rod: max level refused")
	g.free()


## Saving: built extensions, the job underway, the rod's level; older saves and broken ones.
func _extras_save() -> void:
	var a := _new_game()
	a.money = 99999
	a.shop_build("general", "room")
	for i in 5:
		a.end_day()
	a.shop_build("general", "chest")
	a.tool_levels.rod = 3
	a.go_to_map("house", Vector2i(9, 3), Vector2i.UP)   # in the second room
	var saved: Dictionary = a.to_dict()
	check(saved.house == {"built": ["room"], "job": {"build": "chest", "ready": 7, "shop": "general"}}, "saved house %s" % saved.house)
	check(saved.tool_levels.rod == 3, "the rod's level is saved")
	var b := _new_game()
	check(b.from_dict(JSON.parse_string(JSON.stringify(saved))) == "", "loads")
	check(b.to_dict() == saved and b.has_built("room") and MapManager.data("house").w == 12 and b.maps.id == "house", "the house comes back")
	b.end_day()
	b.end_day()
	check(b.has_built("chest") and b.inventory.size("chest") == 48, "the saved job finishes")
	var old := saved.duplicate(true)
	old.erase("house")
	old.map = {"id": "house", "x": 72, "y": 58, "facing": [0, -1]}
	old.tool_levels.erase("rod")
	check(b.from_dict(old) == "" and b.house_built.is_empty() and b.house_job.is_empty() and MapManager.data("house").w == 8 and b.tool_level("rod") == 1,
		"a save from before extensions and rod levels")
	var in_room := saved.duplicate(true)
	in_room.house.built = []
	check(b.from_dict(in_room) != "", "standing in a room that isn't built is refused")
	for bad in [[], {"built": ["attic"], "job": {}}, {"built": ["room", "room"], "job": {}}, {"built": "room", "job": {}},
			{"built": ["room"], "job": {"build": "room", "ready": 1, "shop": "general"}},
			{"built": ["room"], "job": {"build": "chest", "ready": -1, "shop": "general"}},
			{"built": ["room"], "job": {"build": "chest", "ready": 1, "shop": "smithy"}},
			{"built": ["room"], "job": {"build": "chest", "ready": 1}}]:
		var d := saved.duplicate(true)
		d.house = bad
		check(b.from_dict(d) != "", "refused house %s" % str(bad))
	var d2 := saved.duplicate(true)
	d2.tool_levels.rod = 5
	check(b.from_dict(d2) != "", "a rod past its top level is refused")
	a.free()
	b.free()
	MapManager.set_built([])


## The smithy's ores (data/shops.json upgrade items, mine items in data/mine.json) and the
## shops buying mine finds by kind.
func _ores_and_finds() -> void:
	var mine: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/mine.json")).items
	var smithy := Shop.make("smithy", crops, foods)
	var store := Shop.make("general", crops, foods)
	var ores := ["mine:akagane", "mine:shirogane", "mine:kogane", "mine:hoshigane"]
	for tool in smithy.upgrade_tools:
		var top: int = fish_rules.rod.bite_factor.size() if tool == "rod" else tools_data.tools[tool].max_charge.size()
		var last := -1
		for lv in range(1, top):
			var offer := smithy.upgrade_offer(tool, lv)
			check(not offer.items.is_empty(), "data: %s level %d asks for ore" % [tool, lv + 1])
			var best := -1
			for item in offer.items:
				check(item.begins_with("mine:") and mine.has(item.trim_prefix("mine:")) and mine[item.trim_prefix("mine:")].kind == "ore"
					and int(offer.items[item]) > 0, "data: %s level %d: %s is an ore" % [tool, lv + 1, item])
				best = maxi(best, ores.find(item))
			check(best > last, "data: %s level %d needs a rarer ore than the one before" % [tool, lv + 1])
			last = best
	check(smithy.upgrade_offer("hoe", 1).items == {"mine:akagane": 3} and smithy.upgrade_offer("axe", 4).items == {"mine:hoshigane": 2, "mine:kogane": 2},
		"data: akagane for level 2, hoshigane for level 5")
	check(smithy.item_name("mine:akagane") == "Akagane ore" and store.item_name("mine:hisui") == "Jade", "shops call mine finds by their names")
	check(smithy.materials_text({"mine:shirogane": 3, "mine:satetsu": 2}) == "3 Shirogane ore and 2 Iron sand"
		and smithy.materials_text({"mine:kogane": 1}) == "1 Kogane ore", "materials text")
	# Only what is in the rucksack counts: an ore overhead isn't handed over.
	var inv := Inventory.starting(TOOLS)
	inv.add("mine:akagane", 2)
	inv.slots.hand = [{"id": "mine:akagane", "n": 1}]
	check(Shop.short_of(inv, {"mine:akagane": 3}) == {"mine:akagane": 1} and Shop.short_of(inv, {"mine:akagane": 2}).is_empty(), "short of: the rucksack only")
	var r := smithy.start_upgrade(inv, 5000, "hoe", 1, 0)
	check(not r.ok and r.note == "Bring 1 Akagane ore." and inv.count("mine:akagane") == 3, "the ore overhead doesn't count")
	# Selling finds: the smithy takes stone and ore, the store gems, each a percent of the find's sell.
	check(smithy.buy_back("mine:stone") == int(mine.stone.sell) * int(smithy.buys.stone) / 100 and int(smithy.buys.stone) > 100, "the smithy buys stone above the bin's price")
	check(smithy.buy_back("mine:kogane") == int(mine.kogane.sell) * int(smithy.buys.ore) / 100 and smithy.buy_back("mine:kogane") > int(mine.kogane.sell), "and ore")
	check(smithy.buy_back("mine:hisui") == 0 and smithy.buy_back("turnip") == 0, "the smithy buys no gems or crops")
	check(store.buy_back("mine:hisui") == int(mine.hisui.sell) * int(store.buys.gem) / 100 and store.buy_back("mine:hisui") > int(mine.hisui.sell), "the store buys gems")
	check(store.buy_back("mine:akagane") == 0 and store.buy_back("mine:stone") == 0 and store.buy_back("mine:nothing") == 0, "but no ore or stone")
	for id in mine:
		check(smithy.buy_back("mine:" + id) > 0 or store.buy_back("mine:" + id) > 0, "some shop buys %s" % id)
	var g := _new_game()
	g.inventory.add("mine:kogane", 2)
	g.inventory.add("mine:meno", 1)
	g.inventory.add("turnip", 1)
	var m := ShopMenu.new(g, "smithy")
	m.next_tab()
	check(m.tab_id() == "sell" and m.rows().size() == 1 and m.rows()[0].item == "mine:kogane" and m.rows()[0].have == 2, "the smithy's sell tab lists the ore")
	var money: int = g.money
	r = g.shop_sell("smithy", "mine:kogane", 2)
	check(r.ok and g.money == money + 2 * smithy.buy_back("mine:kogane") and g.count("mine:kogane") == 0, "ore sold: %s" % r.note)
	money = g.money
	r = g.shop_sell("general", "mine:meno", 1)
	check(r.ok and g.money == money + store.buy_back("mine:meno"), "agate sold at the store: %s" % r.note)
	g.free()


## The store buys every cooked dish (a food with a sell, not on a shelf) for less than the bin
## pays, and no food it sells itself (onigiri); the sell tab lists a dish carried.
func _dishes_sold() -> void:
	var store := Shop.make("general", crops, foods)
	var pct := int(store.buys.get("dish", 0))
	check(pct > 0 and pct < 100, "data: the store buys dishes below the bin's price (%d%%)" % pct)
	for id in foods:
		var sell := int(foods[id].get("sell", 0))
		if sell > 0 and not foods[id].get("shop", false):
			check(store.buy_back("food:" + id) == sell * pct / 100 and store.buy_back("food:" + id) > 0, "data: the store buys %s for %d" % [id, store.buy_back("food:" + id)])
		else:
			check(store.buy_back("food:" + id) == 0, "data: the store doesn't buy %s back (no sell, or on a shelf)" % id)
	check(Shop.make("smithy", crops, foods).buy_back("food:potato_stew") == 0, "the smithy buys no dishes")
	check(foods.onigiri.shop and int(foods.onigiri.sell) > 0 and store.buy_back("food:onigiri") == 0, "a cooked onigiri isn't bought: the store sells them")
	var g := _new_game()
	g.inventory.add("food:potato_stew", 2)
	g.inventory.add("food:dango", 1)
	var m := ShopMenu.new(g, "general")
	m.next_tab()
	var rows: Array = m.rows()
	check(m.tab_id() == "sell" and rows.size() == 1 and rows[0].item == "food:potato_stew" and rows[0].have == 2
		and rows[0].price == store.buy_back("food:potato_stew"), "the sell tab lists the stew, not the dango %s" % [rows])
	var money: int = g.money
	var r: Dictionary = g.shop_sell("general", "food:potato_stew", 2)
	check(r.ok and g.money == money + 2 * store.buy_back("food:potato_stew") and g.count("food:potato_stew") == 0, "stew sold: %s" % r.note)
	g.held = "food:tamagoyaki"
	r = g.shop_sell("general", "food:tamagoyaki", 1)
	check(r.ok and g.held == "", "a dish overhead sells too: %s" % r.note)
	g.free()


## Fumi's Hanami Teahouse in Sakurazaka: a sweet per season, tea and matcha the year round,
## only while Fumi is in (her note while she is out front), and her talk at the counter opens it.
func _teahouse() -> void:
	var tea := Shop.make("teahouse", crops, foods)
	check(tea != null and tea.keeper == "fumi" and tea.map == "teahouse", "data: the teahouse is Fumi's")
	var sweets := {"spring": "food:sakura_mochi", "summer": "food:warabi_mochi", "fall": "food:kuri_yokan", "winter": "food:zenzai"}
	for season in sweets:
		var items := []
		for e in tea.stock(season):
			items.append(e.item)
		check(sweets[season] in items and "food:matcha" in items and "food:green_tea" in items and items.size() == 4,
			"data: the teahouse in %s sells %s" % [season, items])
		check(tea.price(sweets[season], season) == int(foods[sweets[season].trim_prefix("food:")].price), "data: %s at its own price" % sweets[season])
	for id in ["matcha", "warabi_mochi", "kuri_yokan", "zenzai"]:
		check(not foods[id].shop and int(foods[id].price) > 0 and not foods[id].has("sell"), "data: %s is the teahouse's alone" % id)
		check(Shop.make("general", crops, foods).price("food:" + id, "winter") == -1, "data: the store has no %s" % id)
	check(float(foods.matcha.fatigue) < float(foods.green_tea.fatigue) and float(foods.matcha.fatigue) > float(foods.herb_tonic.fatigue),
		"data: matcha cures more fatigue than tea, less than the tonic")
	var m := MapManager.data("teahouse")
	check(m.spawns.keeper[0] == Vector2i(4, 1) and not m.is_solid(m.spawns.keeper[0]), "the keeper spot behind the counter is free")
	check(m.prop_at(Vector2i(4, 2)).get("shop", "") == "teahouse" and m.prop_at(m.spawns.keeper[0] + Vector2i.DOWN).get("shop", "") == "teahouse",
		"Fumi faces the counter from her spot")
	check(Talk.keeper_shop("fumi", "teahouse", Vector2i(4, 1)) == "teahouse" and Talk.keeper_shop("fumi", "teahouse", Vector2i(5, 1)) == "",
		"talking to Fumi at her spot opens the teahouse")
	var g := _new_game()
	var seen := {"opened": [], "said": []}
	g.shop_requested.connect(func(id): seen.opened.append(id))
	g.message.connect(func(t): seen.said.append(t))
	g.weather_today = "sunny"
	g.hour = 10
	check(g.open_shop("teahouse") and seen.opened == ["teahouse"], "10:00: Fumi pours tea")
	g.hour = 13
	g.minute = 30
	check(not g.open_shop("teahouse") and seen.said.back() == tea.away and tea.away.contains("-Fumi"), "13:30: her note (%s)" % seen.said.back())
	g.weather_today = "rain"
	check(g.open_shop("teahouse"), "a wet day: she stays at her counter")
	g.weather_today = "sunny"
	g.hour = 18
	g.minute = 0
	check(not g.open_shop("teahouse") and seen.said.back().begins_with("Hanami Teahouse is closed"), "18:00: closed")
	g.hour = 16
	var money: int = g.money
	var r: Dictionary = g.shop_buy("teahouse", "food:matcha", 1)
	check(r.ok and g.money == money - int(foods.matcha.price) and g.count("food:matcha") == 1, "a matcha bought: %s" % r.note)
	check(g.shop("general").away == "Nobody is at the counter.", "a shop without a note says nobody is there")
	g.free()


## On the real Game: E at the counter opens the screen (paused), Esc closes it.
func _counter_and_screen() -> void:
	var g: Node = root.get_node("Game")
	g.new_game()
	g.hour = 10
	var screen: Node = load("res://scripts/ui/shop_screen.gd").new()
	root.add_child(screen)
	var actions: GDScript = load("res://scripts/farm_actions.gd")
	g.go_to_map("store", Vector2i(3, 4), Vector2i.UP)
	actions.interact(Vector2i(3, 3))
	check(screen.is_open() and g.paused() and screen.menu.shop.id == "general", "the counter opens the store's screen")
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	screen._input(esc)
	check(not screen.is_open() and not g.paused(), "Esc closes it")
	g.hour = 18
	actions.interact(Vector2i(3, 3))
	check(not screen.is_open(), "after hours the counter stays shut")
	# The smithy's screen says what ore a tool needs.
	screen.open("smithy")
	check(screen.menu.tab_id() == "tools" and screen._info_text() == "Still needs 3 Akagane ore.", "screen: %s" % screen._info_text())
	g.inventory.add("mine:akagane", 3)
	screen._refresh()
	check(screen._info_text() == "Needs 3 Akagane ore. 2 days.", "screen: %s" % screen._info_text())
	screen.close()
	# The store's screen says how the Musubi cord is used, on its own row only.
	screen.open("general")
	check(screen.menu.tab_id() == "buy", "the store opens on its buy tab")
	var cord: String = g.animals.breed_item()
	var seen := false
	for i in screen.menu.rows().size():
		screen.menu.cursor = i
		var row: Dictionary = screen.menu.current()
		if row.get("item", "") == cord:
			seen = true
			check(screen._info_text() == "Hold it up, then E on a happy, grown cow or ewe.", "the cord's row: %s" % screen._info_text())
		elif not row.is_empty() and str(row.get("to", "")) == "":
			check(screen._info_text() != "Hold it up, then E on a happy, grown cow or ewe.", "%s's row has its own line" % row.get("item", ""))
	check(seen, "the store sells the cord (%s)" % cord)
	screen.close()
	# `--shop-row=N` (go_to_row): with the greenhouse built the glass rows come last; the cursor
	# goes to the first of them and the list scrolls to show it, clamped at both ends.
	g.house_built.append("greenhouse")
	screen.open("general")
	var glass_at := -1
	for i in screen.menu.rows().size():
		if screen.menu.rows()[i].get("glass", false):
			glass_at = i
			break
	screen.go_to_row(glass_at)
	var shown: int = glass_at - int(screen._top)
	check(glass_at > 0 and screen.menu.cursor == glass_at and shown >= 0 and shown < screen.ROWS
		and screen._names[shown].text.ends_with("under glass"), "--shop-row: the first glass row (%d) is on screen" % glass_at)
	screen.go_to_row(999)
	check(screen.menu.cursor == screen.menu.rows().size() - 1 and screen._top > 0, "a row past the list is the last row")
	screen.go_to_row(-5)
	check(screen.menu.cursor == 0 and screen._top == 0, "a row before the list is the first row")
	g.house_built.erase("greenhouse")
	screen.close()
	screen.free()
	g.new_game()


func _new_game() -> Node:
	var g: Node = load("res://scripts/autoload/game.gd").new()
	g.crops = crops
	g.tools_data = tools_data
	g.set_food_data(JSON.parse_string(FileAccess.get_file_as_string("res://data/foods.json")))
	g.fish_data = fish_rules
	g.rng.seed = 5
	g.new_game()
	return g


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: " + what)


## The greenhouse: the dearest farm job, built by Hachiro over its days through the nights
## (his own plan, building_greenhouse, counts as a day of work: it is done on time), the farm's
## footprint and door once done, the record's House built leaving it out.
func _greenhouse_job(g: Node, said: Array) -> void:
	var jobs: Dictionary = Shop.make("general", crops, foods).builds
	var gh: Dictionary = jobs.greenhouse
	for b in jobs:
		if b != "greenhouse" and jobs[b].has("farm"):
			check(int(gh.price) > int(jobs[b].price), "the greenhouse is the dearest farm job (%d over %s's %d)" % [gh.price, b, jobs[b].price])
	check(int(gh.price) == 30000 and int(gh.days) == 6 and gh.farm == "greenhouse" and gh.work_flag == "greenhouse_work", "the greenhouse job: 30000 G, 6 days")
	# Off-season seeds: none on the shelf and none to buy until the greenhouse stands (winter here).
	var store := Shop.make("general", crops, foods)
	g.season = 3   # winter
	g.money = 1000
	check(store.under_glass.get("needs", "") == "greenhouse" and not store.glass_built(g.house_built), "data: the store's under_glass waits for the greenhouse")
	check(store.price("seeds:carrot", "winter", g.house_built) == -1 and store.stock("winter", g.house_built).size() == store.stock("winter").size(),
		"before the greenhouse: no off-season seeds on the winter shelf")
	var early: Dictionary = g.shop_buy("general", "seeds:carrot", 1)
	check(not early.ok and g.money == 1000 and g.count("seeds:carrot") == 0, "before the greenhouse a fall seed can't be bought in winter: %s" % early.note)
	g.money = 30000
	g.weather_today = "sunny"
	g.weather_tomorrow = "sunny"
	var r: Dictionary = g.shop_build("general", "greenhouse")
	check(r.ok and g.money == 0, "the greenhouse ordered: %s" % r.note)
	var start: int = g.day_number()
	var plans := []
	while not g.has_built("greenhouse") and g.day_number() < start + 20:
		g.weather_tomorrow = "sunny"
		g.end_day()
		if g.flags.has("greenhouse_work"):
			plans.append(Villagers.pick_plan(Villagers.all().hachiro, g.trigger_state(Vector2i.ZERO)))
	check(g.has_built("greenhouse") and g.day_number() == start + 6, "built on time, six days on (%d)" % (g.day_number() - start))
	check(not plans.is_empty() and plans.all(func(p): return p == "building_greenhouse"), "Hachiro's plan while it is under way: %s" % [plans])
	check("Hachiro the carpenter has finished the greenhouse." in said, "the morning message")
	check(g.farm.fixed_at(FarmGrid.GREENHOUSE_DOOR) == "greenhouse_door" and g.house_rooms() == 3, "its door on the farm; House built leaves it out")
	check(MapManager.data("farm").door_at(FarmGrid.GREENHOUSE_DOOR).get("to", "") == "greenhouse", "the farm map's door into it")
	_off_season_seeds(g, store)


## Once the greenhouse stands the store sells every other season's seeds (winter here): each
## once, marked glass, at under_glass.percent of the seed price. They buy and sow under glass
## only; the field outside still refuses them out of season.
func _off_season_seeds(g: Node, store: Shop) -> void:
	g.season = 3   # winter
	g.money = 10000
	var want := {}
	for season in ["spring", "summer", "fall"]:
		for crop in crops:
			if season in crops[crop].seasons:
				want["seeds:" + crop] = true
	var shelf := store.stock("winter", g.house_built)
	var glass := shelf.filter(func(e): return e.get("glass", false))
	var items := glass.map(func(e): return e.item)
	check(glass.size() == want.size() and want.keys().all(func(i): return i in items) and items.size() == glass.size(),
		"under the greenhouse: each other season's seeds once (%d of %d)" % [glass.size(), want.size()])
	var pct: int = int(store.under_glass.percent)
	var carrot := int(crops.carrot.seed_price) * pct / 100
	check(store.price("seeds:carrot", "winter", g.house_built) == carrot and carrot > int(crops.carrot.seed_price) and pct == 150,
		"carrot seeds in winter at %d (%d%% of %d)" % [carrot, pct, crops.carrot.seed_price])
	check(store.price("seeds:rice", "winter", g.house_built) == int(crops.rice.seed_price) * pct / 100 and store.price("seeds:turnip", "winter") == -1,
		"rice (listed in two seasons) once; the plain winter shelf has no seeds")
	check(store.price("seeds:turnip", "summer", g.house_built) == int(crops.turnip.seed_price) * pct / 100 and store.price("seeds:turnip", "spring", g.house_built) == int(crops.turnip.seed_price),
		"in summer the spring seeds are the glass ones, the summer seeds keep their price")
	check(store.stock("spring", g.house_built).filter(func(e): return e.get("glass", false)).size() == want.size() - 3,
		"in spring the spring seeds are not repeated as glass")
	var menu := ShopMenu.new(g, "general")
	check(menu.tab_id() == "buy" and menu.rows().any(func(r): return r.get("glass", false) and r.item == "seeds:carrot"),
		"the buy tab lists the carrot seeds under glass")
	var r: Dictionary = g.shop_buy("general", "seeds:carrot", 2)
	check(r.ok and g.money == 10000 - 2 * carrot and g.count("seeds:carrot") == 2, "two carrot seeds bought in winter: %s" % r.note)
	var bed := Vector2i(1, 1)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			g.beds().till(bed + Vector2i(dx, dy))
	check(g.beds().sow(bed, "carrot", "winter") == 9, "the carrot seed sown under glass in winter")
	check(g.farm.sow(Vector2i(10, 10), "carrot", "winter") == 0, "but the field outside still refuses a fall seed in winter")

