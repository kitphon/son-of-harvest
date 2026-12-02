extends SceneTree
## Headless rule checks for FarmGrid. Run:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/test_farm.gd

var failures := 0
var crop_data: Dictionary


func _init() -> void:
	ArtOverride.root = "res://tests/no_art/"   # the code's own pictures: these checks measure what the code draws, and art/sprites/ replaces some of it (test_art_files checks the files)
	var crops: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/crops.json"))
	crop_data = crops
	var rng := RandomNumberGenerator.new()
	rng.seed = 1

	# Turnip: ripe after its stage days watered, gone after picking.
	var f := FarmGrid.new(crops)
	var c := Vector2i(10, 10)
	check(f.till(c), "till")
	check(not f.till(c), "till twice refused")
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			f.till(c + Vector2i(dx, dy))
	check(f.sow(c, "turnip", "spring") == 9, "seed bag sows 3x3")
	var days := 0
	while not f.is_ripe(c) and days < 20:
		f.water_cell(c)
		f.day_end("spring", "sunny", rng)
		days += 1
	check(days == _grow_days("turnip"), "turnip ripe after %d watered days (got %d)" % [_grow_days("turnip"), days])
	check(f.harvest(c) == "turnip", "harvest turnip")
	check(f.cell(c).crop == "", "turnip gone after picking")

	# Unwatered crops don't grow; rain waters them.
	var u := Vector2i(10, 11)
	f.day_end("spring", "sunny", rng)
	check(f.cell(u).stage == 0, "dry crop did not grow")
	f.day_end("spring", "rain", rng)
	check(f.cell(u).wet, "rain waters tilled cells")

	# Cucumber regrows to stage 2 after picking.
	var g := FarmGrid.new(crops)
	var k := Vector2i(5, 10)
	g.till(k)
	g.sow(k, "cucumber", "spring")
	for i in _grow_days("cucumber"):
		g.water_cell(k)
		g.day_end("spring", "sunny", rng)
	check(g.harvest(k) == "cucumber", "cucumber ripe after %d days" % _grow_days("cucumber"))
	check(g.cell(k).stage == 2, "cucumber back to stage 2")

	# Out of season crops wither; wrong season refuses seeds.
	g.day_end("summer", "sunny", rng)
	check(g.cell(k).crop == "", "spring crop withers in summer")
	check(g.sow(k, "turnip", "summer") == 0, "turnip not sown in summer")

	# Daikon: a fall root; rice: summer into fall, and its plot holds water like a paddy.
	check("fall" in crops.daikon.seasons and not crops.daikon.has("regrow_stage"), "daikon: a fall crop, picked once")
	check(crops.rice.seasons == ["summer", "fall"] and crops.rice.get("holds_water", false), "rice: summer and fall, holds water")
	var p := FarmGrid.new(crops)
	var pc := Vector2i(12, 12)
	p.till(pc)
	check(p.sow(pc, "rice", "summer") == 1 and p.sow(Vector2i(4, 4), "rice", "spring") == 0, "rice sown in summer, not in spring")
	p.day_end("summer", "sunny", rng)
	check(not p.cell(pc).wet and p.cell(pc).stage == 0, "a dry paddy doesn't grow and stays dry")
	p.water_cell(pc)
	var rice_days := 0
	while not p.is_ripe(pc) and rice_days < 40:
		check(p.cell(pc).wet, "the paddy is still wet on night %d" % rice_days)
		p.day_end("summer" if rice_days < 10 else "fall", "sunny", rng)
		rice_days += 1
	check(rice_days == _grow_days("rice"), "rice ripe after %d nights from one watering, across the season change (got %d)" % [_grow_days("rice"), rice_days])
	check(p.harvest(pc) == "rice" and p.cell(pc).crop == "", "rice picked once")
	p.day_end("fall", "sunny", rng)
	check(not p.cell(pc).wet, "an empty plot dries out again")
	# The empty plot's night above may have grown a weed (WEED_CHANCE, which also untills it);
	# this check is about daikon, so the plot is bare tilled earth again.
	if p.cell(pc).obj == FarmGrid.Obj.WEED:
		p.cell(pc).obj = FarmGrid.Obj.NONE
		p.cell(pc).tilled = true
	p.sow(pc, "daikon", "fall")
	p.water_cell(pc)
	p.day_end("fall", "sunny", rng)
	check(not p.cell(pc).wet and p.cell(pc).stage == 0 and p.cell(pc).days == 1, "daikon dries like any crop")
	p.day_end("winter", "sunny", rng)
	check(p.cell(pc).crop == "", "daikon withers in winter")

	# Obstacles: the right tool, the right number of hits.
	var h := FarmGrid.new(crops)
	var s := Vector2i(3, 12)
	h.cell(s).obj = FarmGrid.Obj.STUMP
	check(h.is_solid(s), "stump blocks")
	check(h.hit(s, "hammer") == 0, "hammer does nothing to a stump")
	check(h.hit(s, "axe") == 1 and h.hit(s, "axe") == 1 and h.hit(s, "axe") == 1, "3 axe hits")
	check(h.hit(s, "axe") == 2 and not h.is_solid(s), "4th hit clears the stump")

	# Farmer animation: idle stands still, walking cycles 4 frames at WALK_FPS, starting on a step.
	var a := FarmerAnim.new()
	a.step(1.0, false, false)
	check(a.key(Vector2i.DOWN) == "player:front:idle:0", "idle frame")
	a.step(0.0, true, false)
	check(a.key(Vector2i.UP) == "player:back:walk:1", "walk starts on a step frame")
	a.step(2.0 / FarmerAnim.WALK_FPS, true, false)
	check(a.frame() == 3, "walk advances at WALK_FPS (got %d)" % a.frame())
	a.step(1.0 / FarmerAnim.WALK_FPS, true, false)
	check(a.frame() == 0, "walk cycle wraps")
	a.step(0.0, true, true)
	check(a.pose == "run" and a.frame() == 1, "run restarts the cycle")
	a.step(0.0, false, false)
	check(a.key(Vector2i.RIGHT) == "player:front:idle:0" and FarmerAnim.is_mirrored(Vector2i.RIGHT), "right = mirrored front")
	check(FarmerAnim.is_back(Vector2i.LEFT) and not FarmerAnim.is_mirrored(Vector2i.LEFT), "left = back, not mirrored")
	# Tired: idle / walk become the tired poses (slower steps, slow breaths); running stays a run.
	a.step(0.0, false, false, true)
	check(a.key(Vector2i.DOWN) == "player:front:tired_idle:0", "tired idle frame")
	a.step(1.0 / FarmerAnim.TIRED_IDLE_FPS, false, false, true)
	check(a.frame() == 1, "tired idle breathes")
	a.step(0.0, true, false, true)
	check(a.key(Vector2i.UP) == "player:back:tired_walk:1", "tired walk starts on a step frame")
	a.step(2.0 / FarmerAnim.TIRED_WALK_FPS, true, false, true)
	check(a.frame() == 3 and FarmerAnim.TIRED_WALK_FPS < FarmerAnim.WALK_FPS, "tired walk steps slower")
	a.step(0.0, true, true, true)
	check(a.pose == "run", "a tired run is a run")
	a.step(0.0, false, false)
	check(PlaceholderArt.tex("player:front:tired_idle:0").get_image().get_data() != PlaceholderArt.tex("player:front:idle:0").get_image().get_data(), "tired idle looks different")
	for pose in ["idle", "walk", "run", "tired_idle", "tired_walk"]:
		for i in PlaceholderArt.farmer_frames(pose):
			var img := PlaceholderArt.tex("player:front:%s:%d" % [pose, i]).get_image()
			var foot := false
			for x in img.get_width():
				foot = foot or img.get_pixel(x, img.get_height() - 2).a > 0
			check(img.get_size() == PlaceholderArt.FIGURE_SIZE and foot, "%s %d: 24 x 32 with a foot on the ground" % [pose, i])

	# Field sprites: every crop has a look in the data and a sprite per growth look; the key
	# follows the crop's stage.
	var keys := {}
	for id in crops:
		check(crops[id].has("look"), "%s has a look" % id)
		for growth in 4:
			for ripe in ["growing", "ripe"] if growth == 3 else ["growing"]:
				var key := "crop:%s:%d:%s" % [id, growth, ripe]
				var img := PlaceholderArt.tex(key).get_image()
				check(img.get_width() == 16 and img.get_used_rect().end.y == img.get_height(),
					"%s: 16 wide, stands on its bottom row" % key)
				if ripe == "ripe":
					keys[img.get_data()] = key
	check(keys.size() == crops.size(), "ripe crops all look different (%d distinct)" % keys.size())
	_crop_art(crops)
	_crop_art_refined(crops)
	_farmer_art()
	var q := FarmGrid.new(crops)
	var qc := Vector2i(6, 6)
	q.till(qc)
	q.sow(qc, "pumpkin", "fall")
	check(PlaceholderArt.cell_key(q, q.cell(qc)) == "crop:pumpkin:0:growing", "sown = seed look")
	q.cell(qc).stage = 3
	check(PlaceholderArt.cell_key(q, q.cell(qc)) == "crop:pumpkin:3:ripe", "ripe pumpkin key")
	q.cell(qc).obj = FarmGrid.Obj.ROCK
	check(PlaceholderArt.cell_key(q, q.cell(qc)) == "rock", "obstacle key wins")

	# Ground tiles: soil state picks the tile, wet soil is clearly darker than dry, the pond
	# gets banks only on its land sides.
	var gk := PlaceholderArt.ground_key(q, qc)
	check(gk.begins_with("ground:tilled:"), "tilled cell -> tilled tile (%s)" % gk)
	q.water_cell(qc)
	check(PlaceholderArt.ground_key(q, qc).begins_with("ground:wet:"), "watered cell -> wet tile")
	check(PlaceholderArt.ground_key(q, Vector2i(20, 15)).begins_with("ground:grass:"), "untouched cell -> grass")
	var dry_l := _mean_luma(PlaceholderArt.tex("ground:tilled:0").get_image())
	var wet_l := _mean_luma(PlaceholderArt.tex("ground:wet:0").get_image())
	check(dry_l - wet_l > 0.12, "wet soil darker than dry (%.2f vs %.2f)" % [wet_l, dry_l])
	var pond := FarmGrid.new(crops)
	for y in range(2, 5):
		for x in range(25, 29):
			pond.fixed[Vector2i(x, y)] = "pond"
	check(PlaceholderArt.ground_key(pond, Vector2i(25, 2)) == "ground:water:%d:pond" % (PlaceholderArt.WATER_N | PlaceholderArt.WATER_W), "pond corner has two banks")
	check(PlaceholderArt.ground_key(pond, Vector2i(26, 3)) == "ground:water:0:pond", "pond middle has no bank")
	for key in ["ground:grass:1", "ground:path:2", "ground:water:15", "ground:wet:3"]:
		var img := PlaceholderArt.tex(key).get_image()
		check(img.get_size() == Vector2i(16, 16) and img.get_used_rect().size == Vector2i(16, 16) \
			and not img.detect_alpha(), "%s: full opaque 16 x 16" % key)

	# Building surfaces: repeating ones are one world unit (16 x 16), all opaque, none missing.
	for kind in ["plaster", "board", "kawara", "planks", "planks_dark", "sugi", "bamboo",
			"noren", "shoji_door", "shoji"]:
		var img := PlaceholderArt.tex("build:" + kind).get_image()
		var tiled: bool = not (kind.begins_with("shoji") or kind == "noren")
		check(not img.detect_alpha() and img.get_pixel(0, 0) != Color("ff00ff")
			and (img.get_size() == Vector2i(16, 16) or not tiled), "build:%s drawn" % kind)

	# Weather looks: every weather that can be rolled has one, a winter storm is a blizzard,
	# the tint multiplies the day light, and the particle sprites are drawn.
	var fx: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weather_fx.json"))
	var odds: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weather.json"))
	var game_script: GDScript = load("res://scripts/autoload/game.gd")
	for season_id in odds:
		for kind in odds[season_id].keys() + ["sunny"]:
			var look: String = game_script.weather_look(kind, season_id)
			check(fx.has(look) and fx[look].get("fall", "") in ["", "rain", "snow"], "%s in %s has a look" % [kind, season_id])
	check(game_script.weather_look("storm", "winter") == "blizzard", "winter storm = blizzard")
	check(game_script.weather_look("storm", "summer") == "storm", "summer storm = rain storm")
	var gm: Node = game_script.new()
	gm.weather_fx = fx
	gm.hour = 12
	var sunny_l: float = gm.light_color().get_luminance()
	gm.weather_today = "rain"
	check(gm.light_color().is_equal_approx(Color(fx.rain.tint)), "rainy noon = rain tint")
	gm.weather_today = "storm"
	check(gm.light_color().get_luminance() < Color(fx.rain.tint).get_luminance() and sunny_l == 1.0, "storm darker than rain, sun untinted")
	gm.free()
	for key in ["fx:rain", "fx:snow", "fx:splash"]:
		var img := PlaceholderArt.tex(key).get_image()
		check(img.get_pixel(0, 0) != Color("ff00ff") and img.get_used_rect().has_area(), "%s drawn" % key)

	# HUD: the pixel font draws every character the HUD and the game's messages use, the
	# FontFile measures text like PixelFont.width, UI pieces are drawn, boxes fit the screen.
	var font := PixelFont.font()
	var hud_text := "0123456789:/x>G Bin "
	for season_id in game_script.SEASONS:
		hud_text += "%s 30, Year 99" % season_id.capitalize()
	for name in HudLayout.TOOL_NAMES.values():
		hud_text += name
	for id in crops:
		hud_text += crops[id].name + " seeds"
	check(PixelFont.missing(hud_text) == "", "font has the HUD's glyphs (missing '%s')" % PixelFont.missing(hud_text))
	var quote := RegEx.create_from_string("message\\.emit\\(\"([^\"]*)\"")
	for path in ["res://scripts/autoload/game.gd", "res://scripts/farm_actions.gd"]:
		for m in quote.search_all(FileAccess.get_file_as_string(path)):
			var msg := m.get_string(1).replace("%d", "0").replace("%s", "")
			check(PixelFont.missing(msg) == "", "font has the glyphs of '%s'" % msg)
	for txt in ["Spring 1, Year 1", "10:00", "Watering can", "x12"]:
		var fw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, PixelFont.size()).x
		check(int(fw) == PixelFont.width(txt) + int(PixelFont.data().spacing), "font width of '%s' (%d vs %d)" % [txt, fw, PixelFont.width(txt)])
	check(font.get_height(PixelFont.size()) == PixelFont.size(), "font line height")
	var glyph_a := PixelFont.atlas()
	check(glyph_a.get_height() >= PixelFont.size() and glyph_a.get_used_rect().has_area(), "font atlas drawn")
	for ch in PixelFont.data().glyphs:
		var rows: Array = PixelFont.data().glyphs[ch]
		var ok := rows.size() <= PixelFont.size()
		for row in rows:
			ok = ok and String(row).length() == String(rows[0]).length()
		check(ok, "glyph '%s' rows even and fit the line" % ch)
	var frame := PlaceholderArt.tex("ui:frame:paper").get_image()
	check(frame.get_pixel(0, 8).v < 0.3 and frame.get_pixel(1, 8).v < 0.65 and frame.get_pixel(8, 8).v > 0.85, "paper box: dark wood edge, light paper inside")
	var ui_keys := ["ui:frame:wood", "ui:slot:on", "ui:slot:off", "ui:coin", "ui:stamina"]
	for t in game_script.TOOLS:
		ui_keys.append("ui:seeds:turnip" if t == "seeds" else ("ui:food:onigiri" if t == "food" else "ui:tool:" + t))
	for w in HudLayout.WEATHER_ICONS:
		ui_keys.append("ui:weather:" + w)
	for key in ui_keys:
		var img := PlaceholderArt.tex(key).get_image()
		check(img.get_pixel(img.get_width() / 2, img.get_height() / 2) != Color("ff00ff") and img.get_used_rect().has_area(), "%s drawn" % key)
	var screen := Rect2i(0, 0, 480, 270)
	var boxes: Array = HudLayout.BOXES.values()
	for i in boxes.size():
		check(screen.encloses(boxes[i]), "HUD box %s on screen" % boxes[i])
		for j in range(i + 1, boxes.size()):
			check(not boxes[i].intersects(boxes[j]), "HUD boxes %s and %s apart" % [boxes[i], boxes[j]])
	var bar_w: int = 10 + game_script.TOOLS.size() * (HudLayout.SLOT + HudLayout.SLOT_GAP) - HudLayout.SLOT_GAP
	check(bar_w <= HudLayout.BOXES.tools.size.x, "tool bar holds every tool")
	var clock_w := 6 + PixelFont.width("Winter 30, Year 99") + 4
	check(clock_w <= HudLayout.BOXES.clock.size.x, "longest date fits the clock box")
	var pips_w := PlaceholderArt.tex(PlaceholderArt.charge_key(5, 5)).get_width()
	var can_end := 6 + PixelFont.width(HudLayout.TOOL_NAMES.can) + 4 + pips_w
	check(can_end + 4 <= HudLayout.BOXES.item.size.x - 6 - PixelFont.width("40/40"), "can name, level pips and water fit the item box")

	_charge_rules(crops, game_script)
	_wide_save(crops)
	_greenhouse_beds(crops)
	_greenhouse_site_debris(crops)
	# FarmActions works on the Game autoload, which is in the tree from the first frame.


func _process(_delta: float) -> bool:
	_charge_actions()
	_tool_exp()
	print("test_farm: %s (%d failed)" % ["OK" if failures == 0 else "FAILED", failures])
	quit(1 if failures else 0)
	return true


## Charging tools: area patterns turned by facing, edge cells, levels and charge timing.
func _charge_rules(crops: Dictionary, game_script: GDScript) -> void:
	var tools: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/tools.json"))
	check(FarmGrid.area_offsets(["@", "#", "#"]) == ([Vector2i(0, 1), Vector2i(0, 2)] as Array[Vector2i]), "line area offsets")
	check(FarmGrid.area_offsets([".@.", "###"]) == ([Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)] as Array[Vector2i]), "row area offsets")
	check(FarmGrid.area_offsets(["##"]).is_empty(), "area without a farmer is empty")
	# One cell ahead and one to the drawing's right, for each facing.
	var turned := {}
	for f in [Vector2i.DOWN, Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT]:
		turned[f] = [FarmGrid.turn(Vector2i(0, 1), f), FarmGrid.turn(Vector2i(1, 1), f)]
	check(turned[Vector2i.DOWN] == [Vector2i(0, 1), Vector2i(1, 1)], "facing down keeps the drawing")
	check(turned[Vector2i.UP] == [Vector2i(0, -1), Vector2i(-1, -1)], "facing up turns it round")
	check(turned[Vector2i.RIGHT] == [Vector2i(1, 0), Vector2i(1, -1)], "facing right")
	check(turned[Vector2i.LEFT] == [Vector2i(-1, 0), Vector2i(-1, 1)], "facing left")
	for tool in tools.tools:
		var t: Dictionary = tools.tools[tool]
		check(t.max_charge.size() == 5 and t.max_charge.max() < t.charges.size(), "%s: 5 levels within its charges" % tool)
		var steps: Array = t.get("exp_to_level", [])
		var rising: bool = steps.size() == t.max_charge.size() - 1 and int(steps[0]) > 0
		for i in range(1, steps.size()):
			rising = rising and int(steps[i]) > int(steps[i - 1])
		check(rising, "%s: an exp step per level up, each higher" % tool)
		check(String(t.get("level_up", "")).count("%d") == 1, "%s: level-up message takes the level" % tool)
		var last := 0
		for i in t.charges.size():
			var ch: Dictionary = t.charges[i]
			var cells := FarmGrid.area_offsets(ch.area).size()
			check(cells >= 1 and int(ch.stamina) > last, "%s charge %d: an area and more stamina" % [tool, i])
			last = int(ch.stamina)
	var ff := FarmGrid.new(crops)
	var frng := RandomNumberGenerator.new()
	frng.seed = 3
	ff.generate(frng)
	var hoe5: Array = tools.tools.hoe.charges[2].area
	check(ff.area_cells(Vector2i(10, 10), Vector2i.DOWN, hoe5).size() == 5, "hoe charge 2 covers 5 cells in the open")
	check(ff.area_cells(Vector2i(10, FarmGrid.H - 3), Vector2i.DOWN, hoe5) == ([Vector2i(10, FarmGrid.H - 2)] as Array[Vector2i]), "area stops at the fence")
	check(ff.area_cells(Vector2i(0, 5), Vector2i.LEFT, hoe5).is_empty(), "area off the grid is empty")
	check(ff.area_cells(Vector2i(4, 4), Vector2i.UP, hoe5).is_empty(), "area leaves out the house")
	var can6: Array = tools.tools.can.charges[2].area
	var by_pond := ff.area_cells(Vector2i(24, 4), Vector2i.RIGHT, can6)
	check(by_pond == ([Vector2i(25, 5), Vector2i(25, 4), Vector2i(26, 5)] as Array[Vector2i]), "can area leaves out the pond, (25, 4) land since the pond's own shape (%s)" % [by_pond])
	# A charged swing hits harder: 2 hits on a 4-hit stump, then a 4-hit swing clears it.
	var st := Vector2i(12, 12)
	ff.cell(st).obj = FarmGrid.Obj.STUMP
	check(ff.hit(st, "axe", 2) == 1 and ff.cell(st).hits == 2, "power 2 = two hits")
	check(ff.hit(st, "axe", 4) == 2 and ff.cell(st).obj == FarmGrid.Obj.NONE, "power 4 clears the stump")
	# Levels: level 1 charges once, level 3 three times; holding counts up every charge_seconds.
	var gm: Node = game_script.new()
	gm.tools_data = tools
	gm.reset_tool_levels()
	var step := float(tools.charge_seconds)
	check(gm.tool_level("hoe") == 1 and gm.max_charge("hoe") == 1, "hoe starts at level 1, one charge")
	check(gm.max_charge("seeds") == 0 and gm.tool_max_level("seeds") == 0, "seed bag doesn't charge")
	check(gm.charge_after("hoe", step * 0.9) == 0 and gm.charge_after("hoe", step) == 1, "charge after one step")
	check(gm.charge_after("hoe", step * 10) == 1, "level 1 hoe stops at charge 1")
	check(gm.charge_rule("hoe", 4) == tools.tools.hoe.charges[1], "a charge past the level is cut to it")
	gm.tool_levels.hoe = 3
	check(gm.max_charge("hoe") == 3 and gm.charge_after("hoe", step * 3.5) == 3, "level 3 hoe charges three times")
	gm.tool_levels.hoe = 99
	check(gm.tool_level("hoe") == 5, "level kept within the tool's levels")
	# Level 5 adds no charge step; the master's perk is a lighter swing (data/tools.json master).
	var pct := int(tools.master.stamina_pct)
	check(int(tools.master.level) == 5 and pct > 0 and pct < 100, "master: level 5, a cut stamina %s" % tools.master)
	check(gm.is_master("hoe") and gm.swing_stamina("hoe", 4) == ceili(int(tools.tools.hoe.charges[4].stamina) * pct / 100.0)
		and gm.swing_stamina("hoe", 4) < int(tools.tools.hoe.charges[4].stamina), "a level 5 hoe's top swing costs less: %d" % gm.swing_stamina("hoe", 4))
	gm.tool_levels.sickle = 5
	check(gm.swing_stamina("sickle", 0) == 1, "a 1-stamina swing stays 1 at level 5")
	gm.tool_levels.hoe = 4
	check(not gm.is_master("hoe") and gm.swing_stamina("hoe", 4) == int(tools.tools.hoe.charges[4].stamina), "level 4: full stamina")
	check(not gm.is_master("rod") and not gm.is_master("seeds"), "only charging tools have the perk")
	var said := []
	gm.message.connect(func(t): said.append(t))
	gm.raise_tool_level("hoe")
	check(said.back() == Lang.join([String(tools.tools.hoe.level_up) % 5, String(tools.master.level_up)]), "level 5 says the perk: %s" % said.back())
	gm.raise_tool_level("axe")
	check(said.back() == String(tools.tools.axe.level_up) % 2, "level 2 says nothing more: %s" % said.back())
	var pips := PlaceholderArt.tex(PlaceholderArt.charge_key(1, 2)).get_image()
	check(pips.get_pixel(2, 2) == PlaceholderArt.UI_SEAL and pips.get_pixel(7, 2) == PlaceholderArt.UI_PAPER, "charge pips: reached filled, next empty")
	gm.free()


## FarmActions with charges on the real Game: area work, stamina and water per cell.
func _charge_actions() -> void:
	var g: Node = root.get_node("Game")
	# Loaded here, not named: FarmActions uses the Game autoload, unknown when this file compiles.
	var actions: GDScript = load("res://scripts/farm_actions.gd")
	var crops: Dictionary = g.crops
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	g.farm = FarmGrid.new(crops)
	g.farm.generate(rng)
	for y in range(5, FarmGrid.H - 1):
		for x in range(1, FarmGrid.W - 1):
			g.farm.cell(Vector2i(x, y)).obj = FarmGrid.Obj.NONE
	g.reset_tool_levels()
	g.stamina = 100
	var tools: Dictionary = g.tools_data.tools
	g.select_tool(g.TOOLS.find("hoe"))
	swing(actions, Vector2i(10, 8), Vector2i.DOWN, 1)
	var tilled := []
	for y in range(9, 13):
		tilled.append(g.farm.cell(Vector2i(10, y)).tilled)
	check(tilled == [true, true, true, false], "charged hoe tills 3 in a line %s" % [tilled])
	check(g.stamina == 100 - int(tools.hoe.charges[1].stamina), "charged hoe costs its stamina")
	swing(actions, Vector2i(10, 8), Vector2i.DOWN, 4)
	check(g.stamina == 100 - 2 * int(tools.hoe.charges[1].stamina), "charge past the level costs the level's top charge")
	g.tool_levels.hoe = 5
	g.stamina = 100
	swing(actions, Vector2i(14, 8), Vector2i.DOWN, 4)
	check(g.stamina == 100 - g.swing_stamina("hoe", 4) and g.swing_stamina("hoe", 4) < int(tools.hoe.charges[4].stamina),
		"a level 5 hoe's swing costs the master's stamina (%d)" % (100 - g.stamina))
	g.tool_levels.hoe = 1
	g.stamina = 100 - 2 * int(tools.hoe.charges[1].stamina)
	# Watering can: level 2 waters 3 across ahead, one water per cell; a short can stops early.
	g.tool_levels.can = 2
	for x in range(9, 12):
		g.farm.till(Vector2i(x, 9))
		g.farm.till(Vector2i(x, 10))
	g.select_tool(g.TOOLS.find("can"))
	g.water = 40
	swing(actions, Vector2i(10, 8), Vector2i.DOWN, 2)
	var wet := 0
	for y in range(9, 11):
		for x in range(9, 12):
			wet += int(g.farm.cell(Vector2i(x, y)).wet)
	check(wet == 6 and g.water == 34, "can charge 2 waters 6 cells for 6 water (%d wet, %d left)" % [wet, g.water])
	g.farm.day_end("spring", "sunny", rng)
	# The night may grow a weed on a bare plot (WEED_CHANCE, which also untills it); this check
	# is about the can, so the six plots go back to bare tilled earth.
	for y in range(9, 11):
		for x in range(9, 12):
			var nd: Dictionary = g.farm.cell(Vector2i(x, y))
			if nd.obj == FarmGrid.Obj.WEED:
				nd.obj = FarmGrid.Obj.NONE
				nd.tilled = true
	g.water = 2
	swing(actions, Vector2i(10, 8), Vector2i.DOWN, 2)
	check(g.water == 0 and g.farm.cell(Vector2i(9, 9)).wet and g.farm.cell(Vector2i(10, 9)).wet 		and not g.farm.cell(Vector2i(11, 9)).wet, "a can with 2 water waters the first 2 cells")
	g.water = 5
	swing(actions, Vector2i(24, 3), Vector2i.RIGHT, 2)
	check(g.water == g.WATER_MAX, "the pond fills the can whatever the charge")
	# Sickle charge 1 cuts the three weeds ahead; hammer charge 1 = two hits.
	for x in range(14, 17):
		g.farm.cell(Vector2i(x, 13)).obj = FarmGrid.Obj.WEED
	g.select_tool(g.TOOLS.find("sickle"))
	swing(actions, Vector2i(15, 12), Vector2i.DOWN, 1)
	var cut := true
	for x in range(14, 17):
		cut = cut and g.farm.cell(Vector2i(x, 13)).obj == FarmGrid.Obj.NONE
	check(cut, "charged sickle cuts 3 across")
	g.farm.cell(Vector2i(20, 13)).obj = FarmGrid.Obj.STUMP
	g.select_tool(g.TOOLS.find("axe"))
	swing(actions, Vector2i(20, 12), Vector2i.DOWN, 1)
	check(g.farm.cell(Vector2i(20, 13)).hits == 2, "charged axe hits twice")
	# Out of stamina the swing still happens; the missing stamina becomes fatigue (test_body.gd).
	g.stamina = 1
	g.fatigue = 0
	swing(actions, Vector2i(20, 12), Vector2i.DOWN, 1)
	check(g.farm.cell(Vector2i(20, 13)).obj == FarmGrid.Obj.NONE and g.stamina == 0 and g.fatigue > 0, "overwork: the swing clears the stump, fatigue %d" % g.fatigue)


## Tool experience on the real Game: per swing, none for a use that never swung, levels at
## the data thresholds, the cap at level 5, and more charge after a level-up.
func _tool_exp() -> void:
	var g: Node = root.get_node("Game")
	var actions: GDScript = load("res://scripts/farm_actions.gd")
	var work := int(g.tools_data.exp_per_swing.work)
	var miss := int(g.tools_data.exp_per_swing.miss)
	check(work > miss and miss >= 0, "a swing that works teaches more than a miss")
	var said := []
	var listen := func(text: String): said.append(text)
	g.message.connect(listen)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	g.farm = FarmGrid.new(g.crops)
	g.farm.generate(rng)
	for y in range(5, FarmGrid.H - 1):
		for x in range(1, FarmGrid.W - 1):
			g.farm.cell(Vector2i(x, y)).obj = FarmGrid.Obj.NONE
	g.reset_tool_levels()
	g.stamina = 100
	check(g.tool_exp.hoe == 0 and g.tool_level("hoe") == 1, "a new game: no exp, level 1")
	g.select_tool(g.TOOLS.find("hoe"))
	swing(actions, Vector2i(10, 8), Vector2i.DOWN, 0)
	check(g.tool_exp.hoe == work, "a hoe swing that tills gives work exp (%d)" % g.tool_exp.hoe)
	swing(actions, Vector2i(10, 8), Vector2i.DOWN, 0)
	check(g.tool_exp.hoe == work + miss, "a hoe swing on tilled soil gives miss exp (%d)" % g.tool_exp.hoe)
	check(g.tool_exp.can == 0 and g.tool_exp.sickle == 0, "only the tool used learns")
	g.stamina = 1
	swing(actions, Vector2i(11, 8), Vector2i.DOWN, 0)
	# Fatigue rule: an empty stamina bar doesn't stop the swing, the shortfall turns into fatigue.
	check(g.tool_exp.hoe == work + miss + work and g.farm.cell(Vector2i(11, 9)).tilled, "overworked swing still tills and teaches (%d)" % g.tool_exp.hoe)
	g.stamina = 100
	g.select_tool(g.TOOLS.find("can"))
	g.water = 0
	swing(actions, Vector2i(10, 8), Vector2i.DOWN, 0)
	check(g.tool_exp.can == 0, "an empty can gives no exp")
	swing(actions, Vector2i(24, 3), Vector2i.RIGHT, 0)
	check(g.tool_exp.can == 0 and g.water == g.WATER_MAX, "filling at the pond gives no exp")
	swing(actions, Vector2i(10, 8), Vector2i.DOWN, 0)
	check(g.tool_exp.can == work and g.farm.cell(Vector2i(10, 9)).wet, "watering tilled soil gives work exp")
	g.select_tool(g.TOOLS.find("axe"))
	g.farm.cell(Vector2i(20, 13)).obj = FarmGrid.Obj.STUMP
	swing(actions, Vector2i(20, 12), Vector2i.DOWN, 0)
	check(g.tool_exp.axe == work, "a hit on a stump that holds still counts as work")

	# Thresholds: one swing short of the step, then the swing that reaches it levels up.
	var step := float(g.tools_data.charge_seconds)
	var need: int = g.exp_for_next_level("hoe", 1)
	check(need == int(g.tools_data.tools.hoe.exp_to_level[0]), "level 2 needs the first exp step")
	g.select_tool(g.TOOLS.find("hoe"))
	g.tool_exp.hoe = need - work - 1
	swing(actions, Vector2i(12, 8), Vector2i.DOWN, 0)
	check(g.tool_level("hoe") == 1, "one exp short: still level 1")
	said.clear()
	swing(actions, Vector2i(13, 8), Vector2i.DOWN, 0)
	check(g.tool_level("hoe") == 2 and g.tool_exp.hoe >= need, "reaching the step: level 2")
	check(said.size() == 1 and said[0].contains("level 2"), "level-up message %s" % [said])
	check(g.max_charge("hoe") == 2 and g.charge_after("hoe", step * 5) == 2, "level 2 hoe charges twice")
	swing(actions, Vector2i(14, 4), Vector2i.DOWN, 2)
	var tilled := 0
	for y in range(5, 10):
		tilled += int(g.farm.cell(Vector2i(14, y)).tilled)
	check(tilled == g.farm.area_cells(Vector2i(14, 4), Vector2i.DOWN, g.tools_data.tools.hoe.charges[2].area).size(),
		"after the level-up a charge-2 swing tills its whole area (%d)" % tilled)
	# A big gain passes several steps at once; the top level is the cap and exp stops there.
	said.clear()
	g.add_tool_exp("hoe", 1 << 20)
	var top := int(g.tools_data.tools.hoe.exp_to_level.back())
	check(g.tool_level("hoe") == 5 and g.tool_exp.hoe == top, "big gain: level 5, exp kept at %d" % top)
	check(said.size() == 3, "one message per level passed (%d)" % said.size())
	check(g.exp_for_next_level("hoe", 5) == -1, "nothing after level 5")
	check(not g.raise_tool_level("hoe") and g.tool_level("hoe") == 5, "no raise past level 5")
	g.add_tool_exp("hoe", work)
	check(g.tool_exp.hoe == top, "a level-5 tool's exp stays at the cap")
	g.add_tool_exp("seeds", 50)
	check(not g.tool_exp.has("seeds"), "the seed bag has no levels or exp")
	# The blacksmith path: a raise without exp, then the next level still needs its own step.
	check(g.raise_tool_level("sickle") and g.tool_level("sickle") == 2 and g.tool_exp.sickle == 0, "raise_tool_level: one level, exp kept")
	g.add_tool_exp("sickle", int(g.tools_data.tools.sickle.exp_to_level[0]))
	check(g.tool_level("sickle") == 2, "after a raise the next level needs the level-3 step")
	g.message.disconnect(listen)
	g.reset_tool_levels()

## A save from the day the farm was 64 x 48 loads cut back to the farm's size: what lay
## inside the fence line stays in place, the rest is dropped, the border is fenced again.
func _wide_save(crops: Dictionary) -> void:
	var rows := []
	for i in FarmGrid.WIDE_W * FarmGrid.WIDE_H:
		rows.append({"tilled": false, "wet": false, "obj": 0, "crop": "", "stage": 0, "days": 0, "hits": 0})
	rows[10 * FarmGrid.WIDE_W + 10] = {"tilled": true, "wet": false, "obj": 0, "crop": "turnip", "stage": 1, "days": 0, "hits": 0}
	rows[30 * FarmGrid.WIDE_W + 40] = {"tilled": true, "wet": false, "obj": 0, "crop": "turnip", "stage": 1, "days": 0, "hits": 0}
	var wide := {"w": FarmGrid.WIDE_W, "h": FarmGrid.WIDE_H, "cells": rows,
		"fixed": [[7, 3, "chest"], [31, 0, "fence"], [63, 5, "fence"]], "items": [[12, 12, "potato"], [50, 40, "potato"]]}
	var f := FarmGrid.new(crops)
	check(f.from_dict(JSON.parse_string(JSON.stringify(wide))) == "", "a 64 x 48 save loads")
	check(f.cells.size() == FarmGrid.W * FarmGrid.H and f.cell(Vector2i(10, 10)).crop == "turnip" and f.fixed_at(Vector2i(7, 3)) == "chest"
		and f.item_at(Vector2i(12, 12)) == "potato" and f.items.size() == 1, "cut back: what was inside the fence line stays")
	check(f.fixed_at(Vector2i(FarmGrid.W - 1, 5)) == "fence" and f.fixed_at(Vector2i(10, FarmGrid.H - 1)) == "fence"
		and not f.fixed.has(Vector2i(63, 5)), "cut back: the border is fenced again")


## The greenhouse's site is open field until it is built, so the new-game debris (15% of the cells)
## may lie anywhere on it, its door cell included. Building must clear it: the door and every cell of
## the footprint end up fixed and free of debris; unbuilding gives open ground back. Seeds are
## searched so that the door cell holds debris at generation (this is what made a test that read
## the cell on a random farm fail now and then).
func _greenhouse_site_debris(crops: Dictionary) -> void:
	var f: FarmGrid = null
	var rng := RandomNumberGenerator.new()
	for s in 400:
		rng.seed = s
		var t := FarmGrid.new(crops)
		t.generate(rng)
		if t.cell(FarmGrid.GREENHOUSE_DOOR).obj != FarmGrid.Obj.NONE:
			f = t
			break
	check(f != null, "some farms open with debris on the greenhouse door cell (rule: the site is open field)")
	if f == null:
		return
	check(f.is_solid(FarmGrid.GREENHOUSE_DOOR) and f.fixed_at(FarmGrid.GREENHOUSE_DOOR) == "", "debris on the unbuilt door cell: solid, not a door")
	f.set_wings(["greenhouse"])
	var clear := f.fixed_at(FarmGrid.GREENHOUSE_DOOR) == "greenhouse_door"
	for y in range(FarmGrid.GREENHOUSE.position.y, FarmGrid.GREENHOUSE.end.y):
		for x in range(FarmGrid.GREENHOUSE.position.x, FarmGrid.GREENHOUSE.end.x):
			clear = clear and f.cell(Vector2i(x, y)).obj == FarmGrid.Obj.NONE and f.fixed_at(Vector2i(x, y)) != ""
	check(clear, "building the greenhouse clears the debris under its footprint and door")
	f.set_wings([])
	check(f.fixed_at(FarmGrid.GREENHOUSE_DOOR) == "" and not f.is_solid(FarmGrid.GREENHOUSE_DOOR), "unbuilt again: open ground")


## The greenhouse's beds: a FarmGrid of the plots' size under glass (`sheltered`). Seeds of any
## season are sown and grow in any season, nothing withers; rain never waters them (the can
## does), a storm never ruins them, no weed comes up, no dice are thrown; the field outside keeps
## its season rules; the beds save and load at their own size, and a farm-sized save is refused.
func _greenhouse_beds(crops: Dictionary) -> void:
	var m := MapManager.data("greenhouse")
	check(m != null and m.plots == Rect2i(1, 2, 8, 4) and m.indoor and m.walls == "glass", "the greenhouse map: indoor, glass walls, beds 8 x 4 at (1, 2)")
	for y in range(m.plots.position.y, m.plots.end.y):
		for x in range(m.plots.position.x, m.plots.end.x):
			check(not m.is_solid(Vector2i(x, y)) and m.prop_at(Vector2i(x, y)).is_empty(), "bed (%d, %d) is open floor" % [x, y])
	var gh := FarmGrid.new(crops, m.plots.size, true)
	check(gh.w == 8 and gh.h == 4 and gh.cells.size() == 32 and gh.sheltered and gh.fixed.is_empty(), "the beds: 32 cells, nothing fixed")
	check(not gh.in_bounds(Vector2i(8, 0)) and not gh.in_bounds(Vector2i(0, 4)) and gh.in_bounds(Vector2i(7, 3)), "the beds' bounds")
	var outside := FarmGrid.new(crops)
	var c := Vector2i(1, 1)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			gh.till(c + Vector2i(dx, dy))
			outside.till(Vector2i(10, 10) + Vector2i(dx, dy))
	check(gh.sow(c, "tomato", "winter") == 9, "a summer seed sown in winter under glass")
	check(outside.sow(Vector2i(10, 10), "tomato", "winter") == 0, "but not in the field outside")
	check(PlaceholderArt.ground_key(gh, Vector2i(5, 0)).begins_with("ground:bed:") and PlaceholderArt.ground_key(outside, Vector2i(5, 5)).begins_with("ground:grass:"), "an unhoed bed is loam, the field grass")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var before := rng.state
	gh.day_end("winter", "rain", rng)
	check(not gh.cell(c).wet and gh.cell(c).crop == "tomato" and gh.cell(c).stage == 0, "rain does not water the beds, the crop waits")
	check(rng.state == before, "no dice thrown under glass")
	var nights := 0
	while not gh.is_ripe(c) and nights < 30:
		gh.water_cell(c)
		gh.day_end(["winter", "spring", "fall"][nights % 3], "storm" if nights % 2 else "snow", rng)
		nights += 1
	check(nights == _grow_days("tomato") and gh.harvest(c) == "tomato", "watered by hand: ripe after %d nights through storms, snow and season changes (got %d)" % [_grow_days("tomato"), nights])
	check(gh.cell(c).crop == "tomato" and gh.cell(c).stage == int(crops.tomato.regrow_stage), "it regrows as outside")
	for i in 60:   # two months of storms: no crop lost, no weed on the bare beds
		gh.day_end("summer", "storm", rng)
	var weeds := 0
	for d in gh.cells:
		weeds += int(d.obj != FarmGrid.Obj.NONE)
	check(weeds == 0 and gh.cell(c).crop == "tomato" and gh.cell(c + Vector2i.RIGHT).crop == "tomato", "no weeds and no storm losses under glass")
	gh.place_item(Vector2i(7, 3), "potato")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(gh.to_dict()))
	check(saved.w == 8 and saved.h == 4 and saved.cells.size() == 32, "the beds save at their size")
	var back := FarmGrid.new(crops, Vector2i(8, 4), true)
	check(back.from_dict(saved) == "" and back.cell(c).crop == "tomato" and back.item_at(Vector2i(7, 3)) == "potato", "and load")
	check(back.from_dict(outside.to_dict()) != "" and back.cells.size() == 32, "a farm-sized save is refused, the beds unchanged")
	check(FarmGrid.new(crops).from_dict(saved) != "", "and the beds' save does not load as the farm")


func _mean_luma(img: Image) -> float:
	var sum := 0.0
	for y in img.get_height():
		for x in img.get_width():
			sum += img.get_pixel(x, y).get_luminance()
	return sum / (img.get_width() * img.get_height())


## Watered days from sowing until `crop` is ripe (its stage days in data/crops.json).
func _grow_days(crop: String) -> int:
	var n := 0
	for d in crop_data[crop].stage_days:
		n += int(d)
	return n


## The tall crops refined (PlaceholderArt._crop's grown vine / stalk / grain and _stalk, the
## clusters' plants): every crop id and growth, ripe or not, and every stalk variant keeps its size
## and stands on its bottom row, has no near-black 2a1e1e pixel, has several tones, and shows its
## leaf in a refined tone (ItemArt.refine: lit from the upper left, deep-tone part lines; the rice's
## one-pixel blades hold no lit side, so for them a shade or deep part line counts).
func _crop_art_refined(crops: Dictionary) -> void:
	var sizes := {"vine": [Vector2i(13, 14), Vector2i(13, 23)], "stalk": [Vector2i(11, 15), Vector2i(11, 24)],
		"grain": [Vector2i(9, 11), Vector2i(9, 16)]}
	var n := 0
	for id in crops:
		var look: Dictionary = crops[id].look
		var shape: String = look.get("shape", "bush")
		var tall := shape == "vine" or shape == "stalk"
		# The refined tones of the leaf (or of the ripe grain's straw stem and its back blades)
		# other than the flat base: lit, shade or the deep part line.
		var leaf := Color(look.leaf)
		var straw := leaf.lerp(Color(look.fruit).darkened(0.2), 0.55)
		var toned: Array = []
		for m in [leaf, leaf.darkened(0.2), straw, straw.darkened(0.2)] if shape == "grain" else [leaf]:
			var t: Array = ItemArt.tones(m)
			toned.append_array([t[0], t[2], t[3]])
		var keys := {}
		for growth in 4:
			for ripe in ["growing", "ripe"] if growth == 3 else ["growing"]:
				var want := Vector2i(16, 24 if tall and growth >= 2 else 16)
				keys["crop:%s:%d:%s" % [id, growth, ripe]] = [want, growth >= 2 and not CropArt.draws_grown(shape)]
		if sizes.has(shape):
			for growth in [2, 3]:
				for ripe in ["growing", "ripe"]:
					for v in 3:
						keys["stalk:%s:%d:%s:%d" % [id, growth, ripe, v]] = [sizes[shape][growth - 2], true]
		for key in keys:
			var img := PlaceholderArt.tex(key).get_image()
			var outline := 0
			var has_lit := false
			var colours := {}
			for y in img.get_height():
				for x in img.get_width():
					var c := img.get_pixel(x, y)
					if c.a == 0:
						continue
					colours[c.to_html()] = true
					if c.is_equal_approx(PlaceholderArt.OUTLINE):
						outline += 1
					if toned.any(func(t: Color) -> bool: return _near(c, t)):
						has_lit = true
			check(img.get_size() == keys[key][0] and img.get_used_rect().end.y == img.get_height(),
				"%s: keeps its size %s and stands on its bottom row (%s)" % [key, keys[key][0], img.get_size()])
			check(outline == 0 and colours.size() >= 4, "%s: no 2a1e1e outline pixel (%d), several tones (%d)" % [key, outline, colours.size()])
			if keys[key][1]:
				check(has_lit, "%s: refined, the leaf shows its lit, shade or deep tone" % key)
			n += 1
	check(n > 100, "tall crop art checked (%d pictures)" % n)


## CropArt (scripts/art/crop_art.gd): the single-sprite crops drawn part by part. Every crop and growth
## keeps the old picture size, the ripe pictures differ, the rim is a deep shade (no black outline),
## and the produce is lit from the upper left.
func _crop_art(crops: Dictionary) -> void:
	var rims := 0
	for id in crops:
		var shape: String = crops[id].look.get("shape", "bush")
		for growth in 4:
			for ripe in [false, true] if growth == 3 else [false]:
				var key := "crop:%s:%d:%s" % [id, growth, "ripe" if ripe else "growing"]
				var img := PlaceholderArt.tex(key).get_image()
				var tall := growth >= 2 and (shape == "vine" or shape == "stalk")
				check(img.get_size() == Vector2i(16, 24 if tall else 16), "%s: the old picture size" % key)
				var black := 0
				var opaque := 0
				for y in img.get_height():
					for x in img.get_width():
						var c := img.get_pixel(x, y)
						if c.a > 0:
							opaque += 1
							if c.is_equal_approx(PlaceholderArt.OUTLINE) or maxf(c.r, maxf(c.g, c.b)) < 0.12:
								black += 1
				check(opaque > 8 and black == 0, "%s: drawn, with no black outline pixels" % key)
				rims += 1
		if CropArt.draws_grown(shape):
			var a := PlaceholderArt.tex("crop:%s:2:growing" % id).get_image().get_data()
			var b := PlaceholderArt.tex("crop:%s:3:growing" % id).get_image().get_data()
			var c := PlaceholderArt.tex("crop:%s:3:ripe" % id).get_image().get_data()
			check(a != b and b != c and a != c, "%s: young, grown and ripe all look different" % id)
			# The produce alone: the upper left half is lighter than the lower right half.
			var pr := CropArt.draw(id, 3, true, true)
			var used := pr.get_used_rect()
			check(used.has_area(), "%s: its produce is drawn" % id)
			var mid := Vector2(used.position) + Vector2(used.size) * 0.5
			var ul := 0.0
			var lr := 0.0
			var nul := 0
			var nlr := 0
			for y in pr.get_height():
				for x in pr.get_width():
					var px := pr.get_pixel(x, y)
					if px.a == 0:
						continue
					var d := (x + 0.5 - mid.x) * 0.5 + (y + 0.5 - mid.y) * 0.7
					if d < 0.0:
						ul += px.get_luminance()
						nul += 1
					else:
						lr += px.get_luminance()
						nlr += 1
			check(nul > 0 and nlr > 0 and ul / maxi(nul, 1) > lr / maxi(nlr, 1), "%s: produce lit from the upper left (%.3f vs %.3f)" % [id, ul / maxi(nul, 1), lr / maxi(nlr, 1)])
	check(rims > 20, "crop art checked (%d pictures)" % rims)
	var ripe_pics := {}
	for id in crops:
		ripe_pics[PlaceholderArt.tex("crop:%s:3:ripe" % id).get_image().get_data()] = id
	check(ripe_pics.size() == crops.size(), "ripe crops differ from each other")
	# The seed and sprout are drawn by CropArt for every crop; the grown tall crops are not.
	check(CropArt.draws_grown("root") and CropArt.draws_grown("bush") and CropArt.draws_grown("ground")
		and not CropArt.draws_grown("vine") and not CropArt.draws_grown("grain"), "CropArt draws the single-sprite shapes grown")
	# The bush's leaf mass reads as separate leaves: its young and grown pictures have many
	# pixels on a tone edge (leaf against leaf, lit against shade).
	for id in crops:
		if crops[id].look.get("shape", "bush") != "bush":
			continue
		# Before the leaf detail: 62 (young) and 119 (grown) tone-edge pixels for both bushes.
		for growth in [2, 3]:
			var img := PlaceholderArt.tex("crop:%s:%d:growing" % [id, growth]).get_image()
			var edges := _edge_pixels(img)
			check(edges > (62 if growth == 2 else 119), "%s growth %d: more leaf-edge pixels than before (%d)" % [id, growth, edges])

## The farmer's refined art (FigureArt with farmer = true, data/farmer_art.json): every key of
## every look keeps its size and feet; no black outline (lines in each material's deep tone, a
## darker rim round the silhouette); three tones per material lit from the upper left; more
## tone-edge pixels than the plain drawing; the villagers' drawing (farmer = false) is refined
## too, with data/villager_art.json's numbers (checked in test_villagers _villager_art).
func _farmer_art() -> void:
	var def := FarmerLooks.default_choice()
	var looks: Array = [def]
	for part in ["style", "clothes"]:
		for id in FarmerLooks.ids(part):
			var c := def.duplicate()
			c[part] = id
			looks.append(c)
	var bad: Array[String] = []
	var dark_rim := 0
	var rim_px := 0
	for choice in looks:
		var look := FarmerLooks.figure_look(choice)
		for pose in ["idle", "walk", "run", "tired_idle", "tired_walk", "hold_idle", "hold_walk", "fish_wait", "fish_bite", "eat", "drink"]:
			for f in FigureArt.frames(pose):
				for back in [false, true]:
					var img := FigureArt.draw(look, back, pose, f, true)
					var foot := false
					var black := false
					for y in img.get_height():
						for x in img.get_width():
							var col := img.get_pixel(x, y)
							if col.a == 0.0:
								continue
							black = black or col.is_equal_approx(PlaceholderArt.OUTLINE)
							foot = foot or y == img.get_height() - 2
							if pose in ["idle", "walk"] and _open(img, x, y):
								rim_px += 1
								dark_rim += int(col.get_luminance() < 0.22)
					if img.get_size() != Vector2i(24, 32) or not foot or black:
						bad.append("%s %s %s %d" % [FarmerLooks.signature(choice), "back" if back else "front", pose, f])
	check(bad.is_empty(), "the farmer's refined frames: 24 x 32, feet on the ground, no black outline (%d off: %s)" % [bad.size(), bad.slice(0, 4)])
	check(rim_px > 0 and dark_rim >= rim_px * 0.9, "a dark rim round the silhouette (%d of %d edge pixels)" % [dark_rim, rim_px])
	# Three tones per material, the lit ones left of the shade ones (light from the upper left).
	var c := FigureArt.colors(FigureArt.FARMER_LOOK)
	for back in [false, true]:
		var img := FigureArt.draw(FigureArt.FARMER_LOOK, back, "idle", 0, true)
		for k in ["t", "l", "s"]:
			var tn: Array = FigureArt.tones(c[k], k == "s")
			var n := [0, 0, 0]
			var sx := [0.0, 0.0, 0.0]
			for y in img.get_height():
				for x in img.get_width():
					for i in 3:
						if _near(img.get_pixel(x, y), tn[i]):
							n[i] += 1
							sx[i] += x
			check(n[0] > 0 and n[1] > 0 and n[2] > 0, "%s %s: shade, base and lit tones all used (%s)" % ["back" if back else "front", k, n])
			if k != "s" and n[0] > 0 and n[2] > 0:
				check(sx[2] / n[2] < sx[0] / n[0], "%s %s: the lit tone sits left of the shade" % ["back" if back else "front", k])
		# Before the refined pass: 268 (front) and 243 (back) tone-edge pixels standing.
		var edges := _edge_pixels(img)
		check(edges > (243 if back else 268), "%s idle: more tone-edge pixels than the plain drawing (%d)" % ["back" if back else "front", edges])
	var plain := FigureArt.draw(FigureArt.FARMER_LOOK, false, "idle", 0)
	var has_outline := false
	for y in plain.get_height():
		for x in plain.get_width():
			has_outline = has_outline or plain.get_pixel(x, y).is_equal_approx(PlaceholderArt.OUTLINE)
	check(not has_outline, "the villagers' drawing (farmer = false) is refined too: no black outline")


func _open(img: Image, x: int, y: int) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var q: Vector2i = Vector2i(x, y) + d
		if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height() or img.get_pixelv(q).a == 0.0:
			return true
	return false


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.012 and a.a > 0.0

func _edge_pixels(img: Image) -> int:
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a == 0:
				continue
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x < img.get_width() and q.y < img.get_height():
					var o: Color = img.get_pixelv(q)
					if o.a > 0 and not o.is_equal_approx(c):
						n += 1
						break
	return n

## A tool through FarmActions: the press, then the swing stepped through to its end (the cells
## change on its hit, Game.swing_step).
func swing(actions: GDScript, origin: Vector2i, facing: Vector2i, charge := 0) -> void:
	var g: Node = root.get_node("Game")
	actions.use_tool(origin, facing, charge)
	while g.swinging():
		g.swing_step(1.0 / 30.0)


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: " + what)
