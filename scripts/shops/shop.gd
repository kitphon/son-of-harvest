class_name Shop
extends RefCounted
## One shop from data/shops.json and its rules, without any drawing (ShopMenu / ShopScreen
## show it, Game applies the results, headless tests check it): opening hours and days off,
## the stock per season with prices, buying into and selling from an Inventory (or for the
## coop: animals, feed), bigger rucksacks, tool upgrades that take a tool away for some days
## (and the ores they need), house extensions built over some days, and kitchen tools for
## cooking once the kitchen is built. Every action gets the inventory and the
## money it may change and returns {ok, money, note}; nothing here touches Game.

const DATA := "res://data/shops.json"
const MINE_DATA := "res://data/mine.json"
const DAY_NAMES := {"mon": "Mon", "tue": "Tue", "wed": "Wed", "thu": "Thu", "fri": "Fri", "sat": "Sat", "sun": "Sun"}

var id := ""
var name := ""
var map := ""                       # the inside (data/maps/<map>.json)
var open_hour := 0
var close_hour := 24
var days_off: Array[String] = []
var keeper := ""                    # the villager at the counter; "" = the counter works alone
var ask := ""                       # the keeper's line when talked to at the counter (Game.talk_to asks buy or talk)
var stock_by_season: Dictionary = {}   # season, "any" or "supplies" -> [{item, price?, name?, to?, full?}]
var buys: Dictionary = {}           # kind (crop, dish, food; stone, ore, gem from the mine) -> percent of the item's value
var under_glass: Dictionary = {}    # {needs (a built farm job), percent}: other seasons' seeds once it stands
var upgrade_tools: Array[String] = []
var upgrade_levels: Dictionary = {}    # "2".."5" -> {price, days, items?}
var tool_upgrade_levels: Dictionary = {}   # tool -> its own levels (the rod)
var rucksack_name := ""
var rucksack_levels: Array = []        # [{slots, price}] in order
var kitchen_tools: Array[String] = []  # cooking tools sold (data/recipes.json tools), each bought once
var kitchen_needs := ""                # the house extension they wait for ("kitchen")
var builder := ""                      # the villager who builds (data/villagers)
var build_map := ""                    # the map the extensions change
var builds: Dictionary = {}            # id -> {name, about, price, days, chest_slots?}
var build_done := ""                   # the morning message when one is finished (%s = its name)
var build_away := ""                   # at the builder's own counter while they build (%s = its name)
var build_away_late := ""              # the same once a day was lost (%s = its name, then the new due date)
var festival_away := ""                # the keeper's note while they are out at a festival (%s = its name)
var away := "Nobody is at the counter."  # what the counter says while the keeper is out on other days
var build_late := ""                   # the build tab's line for a job a day was lost on (%s = the due date)
var build_plan := ""                   # the builder's day plan while building: other days don't count
var build_off_day: Dictionary = {}     # the builder's other day plan -> the morning's word that he won't build (%s = its name)
var crops: Dictionary = {}
var foods: Dictionary = {}
var mine_items: Dictionary = {}       # data/mine.json "items": names, kinds and sell prices of finds

static var _data := {}
static var _mine_items := {}


## data/shops.json, read once.
static func data() -> Dictionary:
	if _data.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(DATA))
		_data = d if d is Dictionary else {}
	return _data


## The mine finds from data/mine.json, read once.
static func mine_data() -> Dictionary:
	if _mine_items.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(MINE_DATA))
		_mine_items = d.get("items", {}) if d is Dictionary else {}
	return _mine_items


## The answers when a keeper is talked to at the counter: {buy, talk, leave} (data/shops.json keeper_choices).
static func keeper_choices(d := data()) -> Dictionary:
	var c: Dictionary = d.get("keeper_choices", {})
	return {"buy": str(c.get("buy", "Buy")), "talk": str(c.get("talk", "Talk")), "leave": str(c.get("leave", "Never mind"))}


static func ids(d := data()) -> Array[String]:
	var out: Array[String] = []
	out.assign(d.get("shops", {}).keys())
	return out


## The shop `shop_id` from `d`, or null when there is none. `crop_data` / `food_data` give
## the items' own prices and names (crops.json, foods.json "foods").
## This shop's own entry in data/shops.json (its `shops` row).
func own() -> Dictionary:
	return data().get("shops", {}).get(id, {})


static func make(shop_id: String, crop_data: Dictionary, food_data: Dictionary, d := data()) -> Shop:
	var s = d.get("shops", {}).get(shop_id)
	if not s is Dictionary:
		return null
	var shop := Shop.new()
	shop.id = shop_id
	shop.name = str(s.get("name", shop_id))
	shop.map = str(s.get("map", ""))
	var hours: Array = s.get("open", [0, 24])
	shop.open_hour = int(hours[0])
	shop.close_hour = int(hours[1])
	shop.days_off.assign(s.get("days_off", []))
	shop.keeper = str(s.get("keeper", ""))
	shop.ask = str(s.get("ask", "What can I do for you?"))
	shop.stock_by_season = s.get("stock", {})
	shop.buys = s.get("buys", {})
	shop.under_glass = s.get("under_glass", {})
	shop.upgrade_tools.assign(s.get("upgrades", {}).get("tools", []))
	shop.upgrade_levels = s.get("upgrades", {}).get("levels", {})
	shop.tool_upgrade_levels = s.get("upgrades", {}).get("tool_levels", {})
	shop.rucksack_name = str(s.get("rucksack", {}).get("name", "Bigger rucksack"))
	shop.rucksack_levels = s.get("rucksack", {}).get("levels", [])
	shop.kitchen_tools.assign(s.get("kitchen_tools", {}).get("items", []))
	shop.kitchen_needs = str(s.get("kitchen_tools", {}).get("needs", ""))
	shop.builder = str(s.get("builds", {}).get("builder", ""))
	shop.build_map = str(s.get("builds", {}).get("map", ""))
	shop.builds = s.get("builds", {}).get("jobs", {})
	shop.build_done = str(s.get("builds", {}).get("done", "The %s is built."))
	shop.build_away = str(s.get("builds", {}).get("away", "Nobody is at the counter."))
	shop.build_away_late = str(s.get("builds", {}).get("away_late", shop.build_away))
	shop.build_late = str(s.get("builds", {}).get("late", "Done on %s."))
	shop.festival_away = str(s.get("festival_away", ""))
	shop.away = str(s.get("away", shop.away))
	shop.build_plan = str(s.get("builds", {}).get("plan", ""))
	shop.build_off_day = s.get("builds", {}).get("off_day", {})
	shop.crops = crop_data
	shop.foods = food_data
	shop.mine_items = mine_data()
	return shop


# --- hours ------------------------------------------------------------------

func is_open(hour: int, weekday: String) -> bool:
	return hour >= open_hour and hour < close_hour and not weekday in days_off


## "9:00-17:00" and "closed Sun" (or "open every day").
func hours_text() -> String:
	return "%d:00-%d:00" % [open_hour, close_hour]


func days_off_text() -> String:
	if days_off.is_empty():
		return "open every day"
	var names: Array[String] = []
	for day in days_off:
		names.append(DAY_NAMES.get(day, day))
	return "closed %s" % ", ".join(names)


## What the door and the counter say while it is shut.
func closed_text(d := data()) -> String:
	return str(d.get("closed_message", "%s is closed. Open %s, %s.")) % [name, hours_text(), days_off_text()]


# --- items and prices --------------------------------------------------------

## A name for an item the shop deals in (its own names in the stock, seed bags, food, crops,
## tools, the rucksack, house extensions).
func item_name(item: String) -> String:
	if entry(item).has("name"):
		return str(entry(item).name)
	if item == "rucksack":
		return rucksack_name
	if item.begins_with("kitchen:"):
		return Cooking.tool_name(item.trim_prefix("kitchen:"))
	if builds.has(item):
		return str(builds[item].get("name", item))
	if item.begins_with("seeds:") and crops.has(item.trim_prefix("seeds:")):
		return "%s seeds" % crops[item.trim_prefix("seeds:")].name
	if item.begins_with("food:") and foods.has(item.trim_prefix("food:")):
		return str(foods[item.trim_prefix("food:")].name)
	if crops.has(item):
		return str(crops[item].name)
	if _mine(item).has("name"):
		return str(_mine(item).name)
	if HudLayout.TOOL_NAMES.has(item):
		return HudLayout.TOOL_NAMES[item]
	if Keepsakes.name_of(item) != "":
		return Keepsakes.name_of(item)
	return item.replace(":", " ").replace("_", " ").capitalize()


## The item's own price: a seed bag's seed_price, a food's price; 0 when it has none.
func base_price(item: String) -> int:
	if item.begins_with("seeds:"):
		return int(crops.get(item.trim_prefix("seeds:"), {}).get("seed_price", 0))
	if item.begins_with("food:"):
		return int(foods.get(item.trim_prefix("food:"), {}).get("price", 0))
	return 0


## What is for sale in `season`: [{item, price, to}], the supplies first, then that season's
## goods, then "any". `to` is where it goes: "rucksack", "animal", "feed" or "fodder". `built`
## is the farm jobs standing (Game.house_built): once the under_glass job is among them, the
## seeds of the other seasons come last, marked glass (under_glass.percent of their price).
func stock(season: String, built := []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key in ["supplies", season, "any"]:
		for e in stock_by_season.get(key, []):
			var p := int(e.get("price", base_price(e.item)))
			if p > 0:
				out.append({"item": str(e.item), "price": p, "to": str(e.get("to", "rucksack"))})
	if glass_built(built):
		out.append_array(_under_glass(season, out))
	return out


## Is the under_glass job built (its "needs" among `built`)? Shops without the rule: never.
func glass_built(built: Array) -> bool:
	return not under_glass.is_empty() and str(under_glass.get("needs", "")) in built


## The seeds of the other seasons the shop lists, not already in `have` (this season's rows),
## at under_glass.percent of their price: [{item, price, to, glass}], in season order.
func _under_glass(season: String, have: Array[Dictionary]) -> Array[Dictionary]:
	var shown := {}
	for e in have:
		shown[e.item] = true
	var out: Array[Dictionary] = []
	for s in ["spring", "summer", "fall", "winter"]:
		if s == season:
			continue
		for e in stock_by_season.get(s, []):
			var item := str(e.item)
			if not item.begins_with("seeds:") or shown.has(item):
				continue
			shown[item] = true
			var p := base_price(item) * int(under_glass.get("percent", 100)) / 100
			if p > 0:
				out.append({"item": item, "price": p, "to": "rucksack", "glass": true})
	return out


## The animal an "animal:<kind>" item brings: {kind, young}; "animal:<kind>:young" is a young
## one (a chick, calf or lamb).
static func animal_of(item: String) -> Dictionary:
	var parts := item.trim_prefix("animal:").split(":")
	return {"kind": parts[0], "young": parts.size() > 1 and parts[1] == "young"}


## The stock entry for `item` as in the data ({} when there is none).
func entry(item: String) -> Dictionary:
	for key in stock_by_season:
		for e in stock_by_season[key]:
			if e.get("item", "") == item:
				return e
	return {}


## The price of `item` here in `season`, -1 when it isn't sold then.
func price(item: String, season: String, built := []) -> int:
	for e in stock(season, built):
		if e.item == item:
			return e.price
	return -1


## A mine find's data ({} for anything that isn't "mine:<id>").
func _mine(item: String) -> Dictionary:
	return mine_items.get(item.trim_prefix("mine:"), {}) if item.begins_with("mine:") else {}


## What the shop pays for one `item` (0 = it doesn't buy it): a percent of a crop's sell
## price, a dish's sell price (a kitchen food: sell in foods.json, shop false), a food's price or a mine
## find's sell price (by its kind: stone, ore, gem), rounded down.
func buy_back(item: String) -> int:
	var find := _mine(item)
	if not find.is_empty():
		return int(find.get("sell", 0)) * int(buys.get(str(find.get("kind", "")), 0)) / 100
	if crops.has(item) and buys.has("crop"):
		return int(crops[item].get("sell", 0)) * int(buys.crop) / 100
	var dish: Dictionary = foods.get(item.trim_prefix("food:"), {}) if item.begins_with("food:") else {}
	if int(dish.get("sell", 0)) > 0 and not dish.get("shop", false) and buys.has("dish"):
		return int(dish.sell) * int(buys.dish) / 100
	if item.begins_with("food:") and buys.has("food"):
		return base_price(item) * int(buys.food) / 100
	return 0


## Buys `n` of `item`: it must be in stock this season, paid in full and fit (all or
## nothing). Rucksack goods go into `inv`; others (to "animal" / "feed" / "fodder") need `room` for that
## many, and the caller delivers them when the result is ok (the result's `to`).
func buy(inv: Inventory, money: int, item: String, n: int, season: String, room := 0, built := []) -> Dictionary:
	var p := price(item, season, built)
	if p < 0 or n < 1:
		return _no(money, "That isn't sold in %s." % season)
	if money < p * n:
		return _no(money, "Not enough money (%d G)." % (p * n))
	var to := str(entry(item).get("to", "rucksack"))
	if to == "rucksack" and inv.room_for(item) < n:
		return _no(money, "Your rucksack is full.")
	if to != "rucksack" and room < n:
		return _no(money, str(entry(item).get("full", "There's no room for that.")))
	if to == "rucksack":
		inv.add(item, n)
	var what := item_name(item) if n == 1 else "%d %s" % [n, item_name(item)]
	return {"ok": true, "money": money - p * n, "note": "Bought %s for %d G." % [what, p * n], "to": to}


# --- the rucksack --------------------------------------------------------------

## The next bigger rucksack for a bag of `bag_size` slots: {item "rucksack", level, slots,
## price, to}; {} when it is as big as the shop makes them. Level 1 is the starting bag.
func rucksack_offer(bag_size: int) -> Dictionary:
	for i in rucksack_levels.size():
		var e: Dictionary = rucksack_levels[i]
		if int(e.get("slots", 0)) > bag_size:
			return {"item": "rucksack", "level": i + 2, "slots": int(e.slots), "price": int(e.get("price", 0)), "to": "rucksack"}
	return {}


## Buys the next rucksack: the bag grows to its slots, what is in it stays.
func buy_rucksack(inv: Inventory, money: int) -> Dictionary:
	var offer := rucksack_offer(inv.size("bag"))
	if offer.is_empty():
		return _no(money, "That's the biggest rucksack there is.")
	if money < offer.price:
		return _no(money, "Not enough money (%d G)." % offer.price)
	inv.grow("bag", offer.slots)
	return {"ok": true, "money": money - offer.price,
		"note": "Your rucksack has %d slots now (%d G)." % [offer.slots, offer.price]}


# --- kitchen tools ---------------------------------------------------------------

## The kitchen tools for sale now: [{item "kitchen:<id>", tool, price, to "kitchen"}], the ones
## not in `owned`; none until `kitchen_needs` is among `built`.
func kitchen_offers(owned: Array, built: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if kitchen_needs != "" and not kitchen_needs in built:
		return out
	for t in kitchen_tools:
		var p := int(Cooking.tool_info(t).get("price", 0))
		if p > 0 and not t in owned:
			out.append({"item": "kitchen:" + t, "tool": t, "price": p, "to": "kitchen"})
	return out


## Buys kitchen tool `tool` (once; the caller adds the result's tool to what is owned).
func buy_kitchen_tool(money: int, tool: String, owned: Array, built: Array) -> Dictionary:
	if tool in owned:
		return _no(money, "You already have %s." % Cooking.a_tool(tool))
	var offer: Dictionary = {}
	for o in kitchen_offers(owned, built):
		if o.tool == tool:
			offer = o
	if offer.is_empty():
		return _no(money, "There's no kitchen to put it in yet." if tool in kitchen_tools else "That isn't sold here.")
	if money < offer.price:
		return _no(money, "Not enough money (%d G)." % offer.price)
	return {"ok": true, "money": money - offer.price, "tool": tool,
		"note": "Bought %s for %d G." % [Cooking.a_tool(tool), offer.price]}


## Sells `n` of `item` from what the farmer carries (rucksack and hand).
func sell(inv: Inventory, money: int, item: String, n: int) -> Dictionary:
	var p := buy_back(item)
	if p <= 0:
		return _no(money, "%s doesn't buy that." % name)
	if n < 1 or not inv.take(item, n):
		return _no(money, "You don't have that many.")
	var what := item_name(item) if n == 1 else "%d %s" % [n, item_name(item)]
	return {"ok": true, "money": money + p * n, "note": "Sold %s for %d G." % [what, p * n]}


## Carried items the shop buys: [{item, price, have}], in rucksack order.
func sellable(inv: Inventory) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := inv.totals()
	for item in t:
		if buy_back(item) > 0:
			out.append({"item": item, "price": buy_back(item), "have": int(t[item])})
	return out


# --- tool upgrades -----------------------------------------------------------

func upgrades() -> bool:
	return not upgrade_tools.is_empty()


## The deal to take `tool` from `level` to the next: {level, price, days, items (id -> how
## many, brought in the rucksack)}; {} when this shop doesn't work on the tool or the next
## level has no entry (top level).
func upgrade_offer(tool: String, level: int) -> Dictionary:
	var e = tool_upgrade_levels.get(tool, upgrade_levels).get(str(level + 1))
	if not tool in upgrade_tools or not e is Dictionary:
		return {}
	var items := {}
	for item in e.get("items", {}):
		items[item] = int(e.items[item])
	return {"level": level + 1, "price": int(e.get("price", 0)), "days": maxi(int(e.get("days", 1)), 0), "items": items}


## The materials of an offer the rucksack lacks: id -> how many more (empty = all there).
static func short_of(inv: Inventory, items: Dictionary) -> Dictionary:
	var out := {}
	for item in items:
		var lack := int(items[item]) - inv.count(item, ["bag"])
		if lack > 0:
			out[item] = lack
	return out


## "3 Akagane ore and 2 Iron sand" for materials id -> how many.
func materials_text(items: Dictionary) -> String:
	var parts: Array[String] = []
	for item in items:
		parts.append("%d %s" % [int(items[item]), item_name(item)])
	return Lang.list(parts)


## Hands `tool` (at `level`, in a tool slot) in for an upgrade on day `today`. One job at a
## time; the price and any materials (from the rucksack) are paid now. The result also has the job:
## {tool, level (the new one), ready (day number), slot (where the tool was)}.
func start_upgrade(inv: Inventory, money: int, tool: String, level: int, today: int, busy := false) -> Dictionary:
	var offer := upgrade_offer(tool, level)
	if busy:
		return _no(money, "One tool at a time, please.")
	if offer.is_empty():
		return _no(money, "The %s can't be improved anymore." % item_name(tool).to_lower())
	if money < offer.price:
		return _no(money, "Not enough money (%d G)." % offer.price)
	var lack := short_of(inv, offer.items)
	if not lack.is_empty():
		return _no(money, "Bring %s." % materials_text(lack))
	var slot := -1
	for i in inv.size("tools"):
		if inv.id_at("tools", i) == tool:
			slot = i
	if slot < 0:
		return _no(money, "Bring the %s in your rucksack." % item_name(tool).to_lower())
	for item in offer.items:
		inv.take(item, int(offer.items[item]), ["bag"])
	inv.lift("tools", slot)
	var r := {"ok": true, "money": money - offer.price,
		"job": {"tool": tool, "level": offer.level, "ready": today + offer.days, "slot": slot}}
	var days := "tomorrow" if offer.days == 1 else "in %d days" % offer.days
	r.note = "Left the %s for %d G. Ready %s." % [item_name(tool).to_lower(), offer.price, days]
	if offer.days == 0:
		r.note = "Left the %s for %d G. Ready now." % [item_name(tool).to_lower(), offer.price]
	return r


static func job_ready(job: Dictionary, today: int) -> bool:
	return not job.is_empty() and today >= int(job.ready)


## Gives a finished tool back: into its old tool slot when that is free, else any tool slot,
## else the chest. The caller raises its level (Game.raise_tool_level).
static func give_back(inv: Inventory, job: Dictionary) -> String:
	var rest := inv.stow({"id": job.tool, "n": 1}, "tools", int(job.slot), ["tools", "chest"])
	if not rest.is_empty():
		inv.grow("chest", inv.size("chest") + 1)
		inv.add(job.tool, 1, ["chest"])
		return "chest"
	for i in inv.size("tools"):
		if inv.id_at("tools", i) == job.tool:
			return "tools"
	return "chest"


# --- house extensions ----------------------------------------------------------

## The order for extension `id` given what is `built` and the `job` underway ({build, ready}):
## {item, price, days, state, ready?} with state offer / done / building (this one) / busy
## (another one); {} when the shop doesn't build it, or not yet: a job with `needs` (a story
## flag: Kajika-yu's kajika_heard, from Mio's event) is offered only once `flags` has it.
func build_offer(id: String, built: Array, job: Dictionary, flags: Dictionary = {}) -> Dictionary:
	if not builds.has(id):
		return {}
	var b: Dictionary = builds[id]
	if str(b.get("needs", "")) != "" and not flags.has(str(b.needs)) and not id in built:
		return {}
	var out := {"item": id, "price": int(b.get("price", 0)), "days": maxi(int(b.get("days", 1)), 1), "state": "offer"}
	if id in built:
		out.state = "done"
	elif job.get("build", "") == id:
		out.state = "building"
		out.ready = int(job.ready)
		out.late = int(job.get("late", 0))
	elif not job.is_empty():
		out.state = "busy"
	return out


## Orders extension `id` on day `today`, paid now; the result has the job {build, ready}. It
## is finished overnight going into the ready day (Game.end_day).
func start_build(money: int, id: String, built: Array, job: Dictionary, today: int, flags: Dictionary = {}) -> Dictionary:
	var offer := build_offer(id, built, job, flags)
	if offer.is_empty():
		return _no(money, "%s doesn't build that." % name)
	match str(offer.state):
		"done":
			return _no(money, "The %s is already built." % item_name(id).to_lower())
		"building":
			return _no(money, "The %s is being built." % item_name(id).to_lower())
		"busy":
			return _no(money, "One job at a time, please.")
	if money < offer.price:
		return _no(money, "Not enough money (%d G)." % offer.price)
	var days := "tomorrow" if offer.days == 1 else "in %d days" % offer.days
	return {"ok": true, "money": money - offer.price, "job": {"build": id, "ready": today + offer.days},
		"note": "Ordered the %s for %d G. Done %s." % [item_name(id).to_lower(), offer.price, days]}


func _no(money: int, note: String) -> Dictionary:
	return {"ok": false, "money": money, "note": note}
