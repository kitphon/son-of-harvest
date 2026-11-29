extends SceneTree
## Headless checks for maps (data/maps, MapData, MapManager, Game map rules). Run:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/test_maps.gd

var failures := 0


func _init() -> void:
	_map_files()
	_map_rules()
	_clinic()
	_lenses()
	_sprite_casts()


## The temple's pond garden (2026-11-15, after the user's photos): the pond a ragged shape of
## jade water ("look": "jade", its own ground picture and the skin's green troughs), garden rocks
## out in it and on its banks, clipped shrubs, a way to its bank left for fishing; GardenProps
## builds every rock shape and the shrub, the flat view draws them (no plain box).
func _temple_garden() -> void:
	var t := MapManager.data("town")
	var jade := 0
	var plain_in_pond := 0
	for y in range(21, 30):
		for x in range(19, 27):
			var c := Vector2i(x, y)
			if t.tile(c) == "water":
				jade += 1 if t.look(c) == "jade" else 0
				plain_in_pond += 0 if t.look(c) == "jade" else 1
	check(jade >= 30 and plain_in_pond == 0, "temple pond: %d cells of jade water, none plain" % jade)
	check(t.look(Vector2i(10, 40)) == "" and MapView.ground_key(t, Vector2i(10, 40)).count(":") == 2, "the river's water keeps the plain look")
	var img := PlaceholderArt.image("ground:water:0:jade")
	var plain := PlaceholderArt.image("ground:water:0")
	var px: Color = img.get_pixel(0, 0)
	check(px.g > px.b and plain.get_pixel(0, 0).b > plain.get_pixel(0, 0).g, "the jade water is green, the plain water blue")
	var rocks := t.props.filter(func(p): return p.kind == "garden_rock")
	var shrubs := t.props.filter(func(p): return p.kind == "shrub")
	var in_water := rocks.filter(func(p): return t.tile(Vector2i(p.cell)) == "water").size()
	var shapes := {}
	for p in rocks:
		shapes[str(p.get("shape", "low"))] = true
	check(rocks.size() >= 8 and in_water >= 1 and in_water <= 2 and shrubs.size() >= 4 and shapes.size() == 4,
		"temple pond: %d garden rocks (%d in the water, every shape), %d shrubs" % [rocks.size(), in_water, shrubs.size()])
	# The user (2026-11-16): too many rocks in the middle; the ones in the water stand by a bank.
	var mid_pond := rocks.filter(func(p) -> bool:
		if t.tile(Vector2i(p.cell)) != "water":
			return false
		for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
			if t.tile(Vector2i(p.cell) + d) != "water":
				return false
		return true)
	check(mid_pond.is_empty(), "no rock out in the middle of the pond: each in the water has the bank beside it (%s)" % [mid_pond.map(func(p): return p.cell)])
	var spot: Array = t.spawns.get("pond", [])
	check(not spot.is_empty() and not t.is_solid(spot[0]) and t.tile(spot[0] + spot[1]) == "water", "the pond spawn stands on the bank facing the water")
	check(not t.is_solid(Vector2i(27, 21)) and not t.is_solid(Vector2i(27, 20)), "the shrubs leave the hall's path to the gate open")
	# Every shape and the shrub build meshes, in snow too.
	var GP: GDScript = load("res://scripts/world3d/garden_props.gd")
	var FW: GDScript = load("res://scripts/world3d/farm_world.gd")
	for snow in [false, true]:
		var w: Node3D = FW.new()
		for shape in GP.SHAPES:
			GP.rock(w, shape, Vector3(2, 0, 2), 0.35 if shape == "pair" else 0.0, 3, snow)
		GP.shrub(w, Rect2(4, 4, 1, 1), "spring", 20, 5, snow)
		var meshes := w.get_children().filter(func(n): return n is MeshInstance3D and n.mesh != null)
		check(meshes.size() >= 2, "GardenProps builds its rocks and shrub (snow %s): %d meshes" % [snow, meshes.size()])
		w.free()
		# Their facets' shades ride in the vertices (Parts.tint): a rock or a bush one mesh and a
		# draw call, not one a facet (about 10,000 at Kajika-yu: the user felt the game stutter).
		var w3: Node3D = FW.new()
		GP.rock(w3, "boulder", Vector3(2, 0, 2), 0.0, 3, snow)
		GP.shrub(w3, Rect2(4, 4, 1, 1), "fall", 20, 5, snow, true)
		var few := w3.get_children().filter(func(n): return n is MeshInstance3D and n.mesh != null).size()
		var surfaces := {}
		for n in w3.get_children():
			if n is MeshInstance3D and n.has_meta("tint"):
				surfaces[load("res://scripts/wet_rules.gd").material_surface(n.material_override)] = true
		check(surfaces.has("stone") and surfaces.has("plain"), "in the rain the tinted rock wets as stone, the bush's leaves as a plain colour (%s)" % [surfaces.keys()])
		check(few <= 4, "a boulder and a wild bush in %d meshes (snow %s), their facets' shades in the vertices" % [few, snow])
		w3.free()
	# A rock in the water rises WET_SHOW of its dry height above the skin (the user: too tall).
	var tops := []
	for under in [0.0, 0.35]:
		var w2: Node3D = FW.new()
		GP.rock(w2, "tall", Vector3(2, -under, 2), under, 3, false)
		var top := -10.0
		for n in w2.get_children():
			if n is MeshInstance3D and n.mesh != null:
				top = maxf(top, n.mesh.get_aabb().end.y)
		tops.append(top)
		w2.free()
	check(float(GP.WET_SHOW) < 1.0 and tops[1] < tops[0] * 0.75, "a rock in the water shows less above it (%.2f above the skin, %.2f on land)" % [tops[1], tops[0]])
	check(GP.blooms("spring", 20) and GP.blooms("summer", 3) and not GP.blooms("spring", 5) and not GP.blooms("fall", 20),
		"the shrubs flower in late spring and the first days of summer")
	# A wild bush in fall turns as a whole, each its own way, further on late in fall (GardenLook.wild_turn).
	var GL = load("res://scripts/world/garden_look.gd")
	var turns := {}
	var later_ok := true
	for k in 40:
		var sd := k * 31 + (k * 7 % 13) * 17
		var wt: float = GL.wild_turn(sd, 25)
		turns[snappedf(wt, 0.1)] = true
		later_ok = later_ok and GL.wild_turn(sd, 2) <= wt and wt >= 0.0 and wt <= 1.0
	check(turns.size() >= 4 and later_ok, "wild bushes in fall: %d different turns, each further on late in the season" % turns.size())
	var tones: Array = GL.wild_fall_tones(5 * 31 + 9 * 17, 20)
	check(tones.size() == 3 and tones[0].v < tones[2].v, "a wild bush's fall tones dark to light")
	# The rocks' moss changes a little through the year (GardenLook.moss_of; the user asked).
	var m_spring: Color = GL.moss_of("spring", 15)
	var m_rains: Color = GL.moss_of("summer", 9)
	var m_late: Color = GL.moss_of("summer", 26)
	var m_winter: Color = GL.moss_of("winter", 15)
	check(m_rains.s > m_late.s and m_rains.g - m_rains.r > m_late.g - m_late.r, "the moss greenest in the early summer rains, olive in late summer")
	check(m_winter.s < m_spring.s and m_winter.v < m_spring.v, "duller in winter than in spring")
	check(GL.moss_of("fall", 16).is_equal_approx(GL.MOSS), "fall's moss the plain one")
	var near := true
	for d in 119:
		var a: Color = GL.moss_of(["spring", "summer", "fall", "winter"][d / 30], d % 30 + 1)
		var b: Color = GL.moss_of(["spring", "summer", "fall", "winter"][(d + 1) % 120 / 30], (d + 1) % 30 + 1)
		near = near and absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.03
		near = near and absf(a.h - GL.MOSS.h) < 0.12 and absf(a.v - GL.MOSS.v) < 0.12
	check(near, "the moss eased day to day, never far from its green (a little change only)")
	check("moss_now" in FileAccess.get_file_as_string("res://scripts/world3d/garden_props.gd") and "moss_now" in mv_src_early(), "both views draw the moss of the season")
	check("wild_fall_tones" in mv_src_early() and "wild_fall_tones" in FileAccess.get_file_as_string("res://scripts/world3d/garden_props.gd"), "both views turn the wild bushes the same way")
	var mv_src := FileAccess.get_file_as_string("res://scripts/world/map_view.gd")
	check("p.kind in GardenLook.KINDS" in mv_src and "func _draw_garden" in mv_src, "the flat view draws the garden rocks and shrubs (no plain box)")
	var mw_src := FileAccess.get_file_as_string("res://scripts/world3d/map_world.gd")
	check("\"garden_rock\", \"shrub\", \"fern\": GardenProps.prop" in mw_src and "surroundings.water.set_looks" in mw_src, "MapWorld builds the garden pieces and gives the water skin its jade look")


## The temple pond's soft shore (PondShape, 2026-11-16, the user: too square, a straight drop): the
## field is 0.5 on a straight cell edge, rounds a convex corner off and a concave one in, 1 over the
## bed; the bank slopes from the land down to the bed; the 3D ground is sloped there with no stone
## walls round it; the picture paints the bank and the rounded-off corners; the rocks have no point.
## The temple wall's pieces close at its four corners (the user, 2026-11-18: a gap at each):
## where two pieces meet at a corner their footings overlap and neither runs past the other's
## outer face; an end at the gate or the north lane stays at its cell's edge.
func _wall_corners() -> void:
	var t := MapManager.data("town")
	var walls := t.props.filter(func(p) -> bool: return str(p.kind) == "tsuiji")
	var foot := func(p: Dictionary) -> Rect2:
		var r := Rect2(Vector2(p.cell), Vector2(p.size))
		var sp := t.wall_span(p)
		var h := MapData.WALL_HALF
		return Rect2(sp.x, r.get_center().y - h, sp.y - sp.x, h * 2) if r.size.x >= r.size.y else Rect2(r.get_center().x - h, sp.x, h * 2, sp.y - sp.x)
	var corners := 0
	var bad: Array = []
	for i in walls.size():
		for j in range(i + 1, walls.size()):
			var a: Dictionary = walls[i]
			var b: Dictionary = walls[j]
			var ra := Rect2i(a.cell, a.size)
			var rb := Rect2i(b.cell, b.size)
			if (ra.size.x >= ra.size.y) == (rb.size.x >= rb.size.y) or not ra.grow(1).intersects(rb):
				continue
			corners += 1
			var h: Rect2 = foot.call(a if ra.size.x >= ra.size.y else b)   # the piece along x
			var v: Rect2 = foot.call(b if ra.size.x >= ra.size.y else a)   # the one along y
			var eq := func(x: float, y: float) -> bool: return absf(x - y) < 0.001
			# Closed: they overlap. Flush: the x piece ends on the y piece's outer face (no stub past it),
			# and the y piece runs on to the x piece's middle line.
			var flush_h: bool = eq.call(h.position.x, v.position.x) or eq.call(h.end.x, v.end.x)
			var flush_v: bool = eq.call(v.position.y, h.get_center().y) or eq.call(v.end.y, h.get_center().y)
			if not h.intersects(v) or not flush_h or not flush_v:
				bad.append("%s / %s: %s %s" % [a.cell, b.cell, h, v])
	check(corners == 4 and bad.is_empty(), "the temple wall: its %d corners closed and flush (%s)" % [corners, bad])
	var gate_side: Dictionary = walls.filter(func(p) -> bool: return Vector2i(p.cell) == Vector2i(34, 15))[0]
	check(t.wall_span(gate_side).y == 21.0, "the temple wall: its piece by the gate still ends at the gate's edge (%s)" % t.wall_span(gate_side))
	check("wall_span" in FileAccess.get_file_as_string("res://scripts/world/map_view.gd") and "wall_span" in FileAccess.get_file_as_string("res://scripts/world3d/map_world.gd"), "the temple wall: both views lay it by wall_span")


## Every free floor cell of every indoor map can be walked to from its first spawn, with each
## set of its extensions built (the user, 2026-11-18: the farmhouse's andon stood in the room
## extension's doorway and shut the second room off).
func _rooms_reachable() -> void:
	# Shut off on purpose: the keeper's side of a shop counter, and a pocket behind Kota's hearth with
	# nothing to use in it (only a keepsake on show).
	var meant := {"smithy": [Vector2i(3, 1), Vector2i(4, 1), Vector2i(3, 2)],
		"post_office": [Vector2i(4, 1), Vector2i(5, 1), Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2), Vector2i(6, 2), Vector2i(6, 3)],
		"kota_house": [Vector2i(4, 1), Vector2i(5, 1)]}
	var shut: Array = []
	for f in DirAccess.get_files_at("res://data/maps"):
		if not f.ends_with(".json"):
			continue
		var id := f.get_basename()
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/" + f))
		if not raw.get("indoor", false):
			continue
		var exts: Array = (raw.get("extensions", {}) as Dictionary).keys()
		var sets: Array = [[]]
		for e in exts:   # every subset
			var more: Array = []
			for st in sets:
				more.append(st + [e])
			sets.append_array(more)
		for st in sets:
			var r := MapManager.load_map(id, st)
			var m: MapData = r[1]
			if m == null or m.spawns.is_empty():
				continue
			var start: Vector2i = Vector2i(m.spawns.values()[0][0][0], m.spawns.values()[0][0][1])
			var seen := {start: true}
			var todo: Array[Vector2i] = [start]
			while not todo.is_empty():
				var c: Vector2i = todo.pop_back()
				for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					var n: Vector2i = c + d
					if not seen.has(n) and m.in_bounds(n) and not m.is_solid(n):
						seen[n] = true
						todo.append(n)
			for y in m.h:
				for x in m.w:
					var c := Vector2i(x, y)
					if not m.is_solid(c) and not seen.has(c) and not c in meant.get(id, []):
						shut.append("%s%s %s" % [id, st, c])
	check(shut.is_empty(), "indoor maps: every free floor cell can be walked to (%s)" % [shut])
	var room: MapData = MapManager.load_map("house", ["room"])[1]
	check(not room.is_solid(Vector2i(6, 3)) and not room.is_solid(Vector2i(7, 3)), "the farmhouse: the way into the second room is clear (no andon before its doorway)")


## The plainer soft ponds (2026-11-18, the user: the farm pond and Ogura pond by the bamboo with a
## shore like the temple's, but less): look `pond`, a sloping bank and no stone walls in 3D, the bank
## painted, fewer and smaller stones than the temple's, no lawn curve, garden rocks, shrubs or koi.
func _plain_ponds() -> void:
	var t := MapManager.data("town")
	var ogura := PondShape.of(t, "pond")
	var ponds := PondShape.all_of(t)
	check(ogura != null and ogura.cells.size() == 18 and ogura.bounds == Rect2i(1, 6, 8, 5), "Ogura pond is a plain soft pond (%s)" % [ogura.bounds if ogura != null else null])
	check(ponds.size() == 2 and ponds[0].look == "jade" and ponds[1] == ogura, "the village has the temple's pond and Ogura pond")
	check(ogura.swaps.is_empty() and ogura.picture == ogura.bounds, "Ogura pond: no lawn curve (the temple garden's only)")
	var shrubs := t.props.filter(func(p) -> bool: return str(p.kind) in GardenLook.KINDS and Rect2i(ogura.bounds).grow(2).has_point(Vector2i(int(p.cell[0]), int(p.cell[1]))))
	check(shrubs.is_empty(), "Ogura pond: no garden rocks or shrubs by it")
	var koi_ok := true
	for k in KoiPondRules.ponds_on("town"):
		for c in KoiPondRules.water_cells(t, k):
			koi_ok = koi_ok and t.look(c) == "jade"
	check(koi_ok, "the koi swim in the temple's jade pond only")
	var stones := ogura.shore_stones()
	var jade_st := ponds[0].shore_stones()
	var per := func(p: PondShape, n: int) -> float: return float(n) / p.cells.size()
	check(stones.size() >= 4 and float(per.call(ogura, stones.size())) < float(per.call(ponds[0], jade_st.size())), "Ogura pond: a few stones (%d), fewer to the cell than the temple's (%d)" % [stones.size(), jade_st.size()])
	check(float(PondShape.STYLES.pond.size) < float(PondShape.STYLES.jade.size) and PondShape.STYLES.pond.water != PondShape.JADE, "the plain ponds' stones smaller, their water not jade")
	var SG: GDScript = load("res://scripts/world3d/sunken_ground.gd")
	var water := func(c: Vector2i) -> bool: return t.tile(c) == "water"
	var verts: PackedVector3Array = SG.ground(t.w, t.h, Vector2.ZERO, water, ponds).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var slope := 0
	for v in verts:
		if Rect2(ogura.bounds).has_point(Vector2(v.x, v.z)) and v.y < -0.02 and v.y > -float(SG.DROP) + 0.02:
			slope += 1
	check(slope > 100, "3D: Ogura pond's bank slopes down (%d vertices)" % slope)
	var walls: ArrayMesh = SG.banks(t.w, t.h, Vector2.ZERO, water, Callable(), ponds)
	var in_pond := 0
	if walls != null:
		for v in walls.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if Rect2(ogura.bounds).grow(-0.5).has_point(Vector2(v.x, v.z)):
				in_pond += 1
	check(in_pond == 0, "3D: no stone wall round Ogura pond (%d wall vertices)" % in_pond)
	var bank_cols: Array = PondShape.MOSS + PondShape.EARTH + PondShape.PEBBLE + [PondShape.WET, PondShape.EDGE]
	var count_bank := func(img: Image) -> int:
		var n := 0
		for y in img.get_height():
			for x in img.get_width():
				n += 1 if bank_cols.has(img.get_pixel(x, y)) else 0
		return n
	var WS: GDScript = load("res://scripts/world3d/water_surface.gd")
	var FV: GDScript = load("res://scripts/farm/farm_view.gd")
	var bank_n: int = count_bank.call(MapView.pond_picture(t, {}, "pond"))
	check(bank_n > 400, "Ogura pond: its bank painted (%d pixels)" % bank_n)
	check(PlaceholderArt.image("ground:water:0:pond").get_pixel(0, 0) != PlaceholderArt.image("ground:water:0:jade").get_pixel(0, 0) 		and float(WS.look_mix("pond")) > 0.0 and float(WS.look_mix("pond")) < float(WS.look_mix("jade")), "the plain pond's water its own, between plain and jade")
	# The farm's pond.
	var farm := FarmGrid.new(root.get_node("Game").crops)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	farm.generate(rng)
	var fp := PondShape.of_farm(farm)
	check(fp != null and fp.look == "pond" and fp.cells.size() == FarmGrid.POND.size() and fp.bounds == Rect2i(24, 0, 6, 6), "the farm pond is a plain soft pond (%s)" % [fp.bounds if fp != null else null])
	# The user (2026-11-18): the farm pond looked plain. Its own shape, not a block: a bulge north, its south-west corner land.
	check(farm.fixed_at(Vector2i(26, 1)) == "pond" and farm.fixed_at(Vector2i(25, 4)) == "" and farm.fixed_at(Vector2i(25, 3)) == "pond" and farm.fixed_at(Vector2i(24, 3)) == "" and farm.fixed_at(Vector2i(28, 1)) == "",
		"the farm pond's own shape: north bulge, south-west corner land, the fishing spot (24, 3) -> (25, 3) kept")
	check(float(PondShape.STYLES.pond.wobble) > float(PondShape.STYLES.jade.wobble), "the plain pond's shoreline wobbles more than the temple's")
	var old := FarmGrid.new(root.get_node("Game").crops)
	old.generate(rng)
	for c in old.fixed.keys():
		if old.fixed[c] == "pond":
			old.fixed.erase(c)
	for y in range(2, 5):
		for x in range(25, 29):
			old.fixed[Vector2i(x, y)] = "pond"
	old.add_missing_fixed()
	var old_pond := old.fixed.keys().filter(func(c) -> bool: return old.fixed[c] == "pond")
	check(old_pond.size() == FarmGrid.POND.size() and FarmGrid.POND.all(func(c: Vector2i) -> bool: return old.fixed_at(c) == "pond"), "a save with the old block pond loads with the new shape")
	_pond_plants(farm, fp)
	var fwater := func(c: Vector2i) -> bool: return farm.fixed.get(c, "") == "pond"
	var fwalls: ArrayMesh = SG.banks(farm.w, farm.h, Vector2.ZERO, fwater, Callable(), [fp])
	check(fwalls == null, "3D: no stone walls round the farm pond")
	var fpic: Image = FV.pond_texture(farm, fp).get_image()
	check(fpic.get_size() == fp.picture.size * 16 and int(count_bank.call(fpic)) > 300, "the farm pond's bank painted (%d pixels)" % count_bank.call(fpic))
	check(fp.shore_stones().size() >= 4, "the farm pond: stones along its waterline (%d)" % fp.shore_stones().size())
	check(PondShape.of_farm(FarmGrid.new(root.get_node("Game").crops)) == null, "a grid with no pond has no soft pond (the greenhouse's)")
	var fw_src := FileAccess.get_file_as_string("res://scripts/world3d/farm_world.gd")
	var fv_src := FileAccess.get_file_as_string("res://scripts/farm/farm_view.gd")
	check("PondShape.of_farm" in fw_src and "GardenProps.shore_stones" in fw_src and "MapView.shore_stones" in fv_src and "MapView.draw_banks" not in fv_src, "both farm views lay the soft shore and its stones")


## The farm pond's irises and lily pads (data/pond_plants.json, PondPlantRules, PondPlantArt,
## PondPlantLayer, FarmView.draw_pond_plants; 2026-11-18, the user: the farm pond looked plain).
func _pond_plants(farm: FarmGrid, fp: PondShape) -> void:
	var cfg := PondPlantRules.data()
	var spots := PondPlantRules.spots("farm")
	var kinds := {}
	var placed := true
	var clear := Vector2(float(cfg.clear.cell[0]), float(cfg.clear.cell[1]))
	for spot in spots:
		kinds[spot.kind] = int(kinds.get(spot.kind, 0)) + 1
		var f := fp.field(spot.pos)
		var ok := fp.on_bed(spot.pos) if spot.kind == "lily" else (f >= float(cfg.bank[0]) and f <= float(cfg.bank[1]))
		ok = ok and (spot.pos as Vector2).distance_to(clear) > float(cfg.clear.radius)
		if not ok:
			placed = false
			print("  pond plant off its place: %s %s field %.2f" % [spot.kind, spot.pos, f])
	check(kinds.get("iris", 0) >= 2 and kinds.get("lily", 0) >= 3 and not kinds.has("reed"), "pond plants: irises and lily pads, no reeds (the user, 2026-11-18) (%s)" % [kinds])
	check(placed, "pond plants: irises in the shallows on the bank, pads over the bed, none by the fishing spot")
	var iris: Dictionary = spots.filter(func(sp) -> bool: return sp.kind == "iris")[0]
	var pads := spots.filter(func(sp) -> bool: return sp.kind == "lily")
	check(PondPlantRules.key(iris, "winter", 10) == "" and PondPlantRules.key(pads[0], "winter", 10) == "",
		"pond plants: none in winter")
	check(PondPlantRules.key(iris, "summer", 5).contains(":bloom:") and not PondPlantRules.key(iris, "summer", 20).contains(":bloom:") and PondPlantRules.key(iris, "spring", 25).contains(":bloom:"),
		"pond plants: the irises flower late spring into early summer only")
	var pad_blooms := pads.filter(func(sp) -> bool: return PondPlantRules.key(sp, "summer", 10).contains(":bloom:")).size()
	check(pad_blooms >= 1 and pad_blooms < pads.size() and not PondPlantRules.key(pads[0], "fall", 10).contains(":bloom:"), "pond plants: some pads flower in summer (%d)" % pad_blooms)
	var sizes_ok := true
	for k in ["pondplant:iris:bloom:0", "pondplant:iris:fade:2", "pondplant:lily:full:0", "pondplant:lily:bloom:3"]:
		var img := PlaceholderArt.image(k)
		var used := img.get_used_rect()
		sizes_ok = sizes_ok and used.size.x >= 6 and used.size.y >= 6
	check(sizes_ok, "pond plants: every picture drawn")
	var bloom_img := PlaceholderArt.image("pondplant:iris:bloom:0")
	var violet := 0
	for y in bloom_img.get_height():
		for x in bloom_img.get_width():
			violet += 1 if PondPlantArt.IRIS_FLOWER.has(bloom_img.get_pixel(x, y)) else 0
	check(violet >= 8, "pond plants: the iris in bloom shows violet flowers (%d pixels)" % violet)
	var layer: Node3D = load("res://scripts/world3d/pond_plant_layer.gd").new(fp)
	layer._make()
	var season: String = root.get_node("Game").season_name()
	var want := spots.filter(func(sp) -> bool: return PondPlantRules.key(sp, season, root.get_node("Game").day) != "").size()
	check(layer.count() == want and want > 0, "3D: a sprite for each plant showing (%d of %d)" % [layer.count(), want])
	var drop := float(load("res://scripts/world3d/sunken_ground.gd").DROP)
	var pad_ok := layer.get_children().filter(func(n: Node) -> bool: return n.get_meta("pond_plant") == "lily").all(func(n: Sprite3D) -> bool:
		return n.billboard == BaseMaterial3D.BILLBOARD_DISABLED and n.render_priority > 0 and n.position.y > -drop + 0.01)
	check(pad_ok, "3D: the pads lie flat over the water's skin, drawn after it")
	layer.free()
	var fw_src := FileAccess.get_file_as_string("res://scripts/world3d/farm_world.gd")
	var fv_src := FileAccess.get_file_as_string("res://scripts/farm/farm_view.gd")
	check("PondPlantLayer.new" in fw_src and "draw_pond_plants(" in fv_src, "both farm views draw the pond's plants")


func _soft_pond() -> void:
	var sq: Array[Vector2i] = []
	for y in 3:
		for x in 3:
			sq.append(Vector2i(x, y))
	var box := PondShape.from_cells(sq)
	check(absf(box.field(Vector2(1.5, 0.0)) - 0.5) <= PondShape.WOBBLE + 0.01 and box.field(Vector2(1.5, 1.5)) > 0.99 and box.field(Vector2(-0.9, 1.5)) < 0.01,
		"pond field: about 0.5 on a straight edge (give or take the wobble), 1 inside, 0 outside")
	var levels := {}
	for i in 40:
		levels[snappedf(box.field(Vector2(0.0, 0.5 + i * 0.05)), 0.01)] = true
	check(levels.size() > 5, "pond field: the shoreline wobbles along a straight cell edge (%d levels)" % levels.size())
	check(box.field(Vector2(0.08, 0.08)) < PondShape.SHORE, "pond field: a convex corner is rounded off (%.2f)" % box.field(Vector2(0.08, 0.08)))
	var ell: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]
	var l_shape := PondShape.from_cells(ell)
	check(l_shape.field(Vector2(1.05, 1.05)) > PondShape.SHORE, "pond field: a concave corner is rounded in (%.2f)" % l_shape.field(Vector2(1.05, 1.05)))
	check(box.sink(Vector2(1.5, -0.2)) == 0.0 and box.sink(Vector2(1.5, 1.5)) == 1.0 and box.sink(Vector2(1.5, 0.2)) > 0.0 and box.sink(Vector2(1.5, 0.2)) < 1.0,
		"pond bank: 0 on land, 1 on the bed, sloping between")
	# The user (2026-11-16): square green blocks at the edge: the grass along the bank's top lies on level ground (the lip).
	var lip_ok := true
	for i in 60:
		var q := Vector2(0.3 + i * 0.04, 0.0)
		for dy in 40:
			var p2 := Vector2(q.x, -0.4 + dy * 0.02)
			var f := box.field(p2)
			if f >= PondShape.SHORE and f < PondShape.SHORE + PondShape.LIP:
				lip_ok = lip_ok and box.sink(p2) == 0.0
	check(lip_ok and PondShape.LIP > 0.0, "pond bank: its top lip past the shoreline stays level (the grass edge on flat ground)")
	var SG2: GDScript = load("res://scripts/world3d/sunken_ground.gd")
	check(int(SG2.SUB) >= 8, "the bank's slope laid fine (%d quads a cell side), so its facets don't read as blocks" % int(SG2.SUB))
	var t := MapManager.data("town")
	var pond := PondShape.of(t)
	check(pond != null and pond.cells.size() >= 30 and pond.bounds.has_point(Vector2i(19, 21)), "the town's pond shape from its jade cells")
	check(PondShape.of(MapManager.data("river")) == null, "the river has no soft pond (its banks stay stone)")
	# The user (2026-11-16): a spit of land stuck out into the pond's east side at (25, 25); it is water now, a
	# smooth bay, and no lone cell of land pokes into the pond (land with water on three sides).
	check(t.tile(Vector2i(25, 25)) == "water" and t.look(Vector2i(25, 25)) == "jade", "the east shore's spit at (25, 25) is water")
	var spits: Array = []
	for y in range(pond.bounds.position.y, pond.bounds.end.y):
		for x in range(pond.bounds.position.x, pond.bounds.end.x):
			var lc := Vector2i(x, y)
			if t.tile(lc) == "water":
				continue
			var wet_sides := 0
			for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				wet_sides += 1 if pond.cells.has(lc + d) else 0
			if wet_sides >= 3:
				spits.append(lc)
	check(spits.is_empty(), "no lone cell of land pokes into the pond (%s)" % [spits])
	# The user (2026-11-16): the top-left arm (cells (20, 22), (21, 22), two cells wide) stays deep water.
	check(pond.on_bed(Vector2(21.0, 22.5)) and pond.on_bed(Vector2(20.6, 22.6)), "the pond's top-left arm is deep water (%.2f, %.2f)" % [pond.field(Vector2(21.0, 22.5)), pond.field(Vector2(20.6, 22.6))])
	var SG: GDScript = load("res://scripts/world3d/sunken_ground.gd")
	var water := func(c: Vector2i) -> bool: return t.tile(c) == "water"
	var mesh: ArrayMesh = SG.ground(t.w, t.h, Vector2.ZERO, water, [pond])
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var slope := 0
	for v in verts:
		if v.y < -0.02 and v.y > -float(SG.DROP) + 0.02:
			slope += 1
	check(slope > 100, "3D: the pond's bank slopes down (%d vertices between the land and the bed)" % slope)
	var walls: ArrayMesh = SG.banks(t.w, t.h, Vector2.ZERO, water, Callable(), [pond])
	var in_pond := 0
	if walls != null:
		for v in walls.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if Rect2(pond.bounds).grow(-0.5).has_point(Vector2(v.x, v.z)):
				in_pond += 1
	check(in_pond == 0, "3D: no stone wall round the soft pond (%d wall vertices in it)" % in_pond)
	var pic := MapView.pond_picture(t)
	var o := pond.picture.position * 16
	var bank_cols: Array = PondShape.MOSS + PondShape.EARTH + PondShape.PEBBLE + [PondShape.WET, PondShape.EDGE]
	var bank_n := 0
	for y in range(0, pic.get_height(), 2):
		for x in range(0, pic.get_width(), 2):
			bank_n += 1 if bank_cols.has(pic.get_pixel(x, y)) else 0
	check(bank_n > 400, "picture: the bank painted round the shore (%d of every fourth pixel)" % bank_n)
	# The user (2026-11-16): square blocks along the grass edge: the bank's top just past the shoreline
	# is the land's own grass, darkened a little (no moss, pebble or dither pixels there).
	var top_bad := 0
	var top_n := 0
	for y in pic.get_height():
		for x in pic.get_width():
			var at := o + Vector2i(x, y)
			var f := pond.field((Vector2(at) + Vector2(0.5, 0.5)) / 16.0)
			if f >= PondShape.SHORE and f < PondShape.SHORE + 0.04:
				top_n += 1
				var c := pic.get_pixel(x, y)
				if bank_cols.has(c) or not (c.g > c.r and c.g > c.b) and t.tile(Vector2i(at / 16)) != "gravel":
					top_bad += 1
	check(top_n > 100 and top_bad == 0, "picture: the bank's top is the land's grass going over the edge (%d of %d pixels not)" % [top_bad, top_n])
	# The user (2026-11-16) drew the lawn's edge wanted: one arc against the gravel, not the cells' steps. Along
	# the east side (rows 21-29), where the lawn gives way to the gravel moves at most 3 px from row to row.
	var edge_x: Array = []
	for y in range(21 * 16, 30 * 16):
		var found := -1
		var grey := func(x: int) -> bool:
			var c := pic.get_pixel(x - o.x, y - o.y)
			return c.g < c.r + 0.08 and c.r > 0.6   # pale grey gravel, not green
		for x in range(23 * 16, 29 * 16 - 2):
			if grey.call(x) and grey.call(x + 1) and grey.call(x + 2):   # three in a row: not a flower in the grass
				found = x
				break
		if found >= 0:
			edge_x.append(found)
	var jump := 0
	for i in range(1, edge_x.size()):
		jump = maxi(jump, absi(int(edge_x[i]) - int(edge_x[i - 1])))
	check(edge_x.size() > 100 and jump <= 3, "the lawn meets the gravel in a smooth arc on the east (largest step %d px over %d rows)" % [jump, edge_x.size()])
	var stones := pond.shore_stones()
	var ok_stones := stones.all(func(st) -> bool: return absf(pond.field(st.pos) - PondShape.STONE_LEVEL) <= 0.07)
	var gaps := true
	for a in stones.size():
		for b in range(a + 1, stones.size()):
			gaps = gaps and (stones[a].pos as Vector2).distance_to(stones[b].pos) >= PondShape.STONE_GAP
	check(stones.size() > 20 and ok_stones and gaps, "shore stones: %d along the waterline, each on it, none crowding another" % stones.size())
	var riv: MapData = MapManager.data("river")
	var stage := riv.props.filter(func(p) -> bool: return str(p.kind) == "landing")
	var on_stage := Vector2(stage[0].cell) + Vector2(0.5, 0.5) if not stage.is_empty() else Vector2.ZERO
	check(stage.size() == 1 and is_equal_approx(riv.deck_at(on_stage), MapData.LANDING_TOP) and riv.deck_at(on_stage + Vector2(0, -1.0)) == MapData.LANDING_TOP and riv.deck_at(on_stage + Vector2(0, -1.4)) == 0.0
		and riv.deck_at(on_stage + Vector2(0, -1.25)) < MapData.LANDING_TOP, "a figure on the river's landing stage stands on its planks, and just behind them on the shore, eased up from the bank (Mio and the farmer sank into them, the user)")
	var ky: MapData = MapManager.data("kajika_yu")
	check(not ky.props.any(func(p) -> bool: return str(p.kind) == "pine"), "Kajika-yu: no pines, only trees that turn with the seasons (the user, 2026-11-28)")
	# Mio's boat lands at a jetty of its own on the pool's south shore (the user: the ride and the
	# walk both ended on the gorge's path): a landing with its bank south, its foot on an open cell
	# that reaches the path, the boat's spawn there; figures on its planks at their height, none
	# lifted in front of them on the shore.
	var jetty := ky.props.filter(func(p) -> bool: return str(p.kind) == "landing")
	var boat: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/baths.json")).boat
	var foot := Vector2i(jetty[0].cell) + Vector2i.DOWN if not jetty.is_empty() else Vector2i(-1, -1)
	var seen := {foot: true}
	var todo: Array[Vector2i] = [foot]
	var to_path := false
	while not todo.is_empty() and not to_path:
		var c: Vector2i = todo.pop_back()
		to_path = ky.tile(c) == "path"
		for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if ky.in_bounds(c + d) and not seen.has(c + d) and not ky.is_solid(c + d):
				seen[c + d] = true
				todo.append(c + d)
	check(jetty.size() == 1 and str(jetty[0].get("bank", "")) == "down" and ky.tile(Vector2i(jetty[0].cell)) == "water" and not ky.is_solid(foot) and to_path
		and str(boat.to) == "kajika_yu" and Vector2i(int(boat.spawn[0]), int(boat.spawn[1])) == foot, "Kajika-yu: Mio's boat lands at its own jetty on the pool's south shore, its foot open to the path")
	var on_jetty := Vector2(jetty[0].cell) + Vector2(0.5, 0.5)
	check(is_equal_approx(ky.deck_at(on_jetty), MapData.LANDING_TOP) and ky.deck_at(Vector2(foot) + Vector2(0.5, 0.5)) == 0.0, "on the jetty's planks at their height, none on the shore in front of it")
	var ferns := ky.props.filter(func(p) -> bool: return str(p.kind) == "fern")
	var on_land := ferns.all(func(p) -> bool: return ky.tile(Vector2i(p.cell)) != "water" and not ky.is_solid(Vector2i(p.cell)))
	check(ferns.size() >= 5 and on_land, "Kajika-yu: ferns in the crevices on the shore, never in the water or in the way (%d)" % ferns.size())
	check(GardenLook.fern_tones("fall") != GardenLook.fern_tones("summer") and float(GardenLook.FERN_LOW.get("winter", 1.0)) < 1.0, "the ferns yellow in fall and lie low and brown in winter")
	var west_fern := ferns.any(func(p) -> bool: return Vector2(p.cell).distance_to(Vector2(4, 8)) < 2.5)
	check(not ky.props.any(func(p) -> bool: return str(p.kind) == "stepping_stones") and not west_fern, "Kajika-yu: no stones laid at the path's end, no fern by the west boulder (the user, 2026-11-28)")
	var path_end := Vector2(9.5, 12.5)
	var near_path := PondShape.of(ky, "onsen").shore_stones().filter(func(st) -> bool: return (st.pos as Vector2).distance_to(path_end) < PondShape.PATH_CLEAR)
	check(near_path.is_empty(), "no small shore stones where the path meets the water (%d)" % near_path.size())
	check(GardenLook.KINDS.size() == 3, "the garden kinds: rocks, shrubs, ferns")
	var grass_c := Color("4a6a30")
	var smooth := true
	var last := 2.0
	for k in 19:
		var c := PondShape.onsen_bank(grass_c, k / 20.0)
		smooth = smooth and c.get_luminance() <= last + 0.001 and not PondShape.MOSS.has(c)
		last = c.get_luminance()
	check(smooth and "PondShape.onsen_bank" not in "" and FileAccess.get_file_as_string("res://scripts/world/pond_shape.gd").contains("col = onsen_bank(land, u)"), "the hot spring's bank darkens smoothly down to the water, no moss patches (the user's green triangles)")
	var sr_src := FileAccess.get_file_as_string("res://scripts/world3d/surroundings.gd")
	check("inner.has_point(c - off) or" in sr_src, "the apron under the map lies sunk past its border ring, never poking up through a sloping bank")
	var face := PondShape.onsen_bank(grass_c, PondShape.ONSEN_EARTH_FULL)
	check(face.g <= face.r and PondShape.ONSEN_EARTH_FROM <= 0.0, "its steep face bare earth from the shoreline down, not green (%s)" % face)
	var starts: Array[int] = []   # where the water starts on each of the pool's rows: no step of more than two cells down its south-west shore
	for y in range(7, 12):
		for x in ky.w:
			if ky.tile(Vector2i(x, y)) == "water":
				starts.append(x)
				break
	var steep := 0
	for i in range(1, starts.size()):
		steep = maxi(steep, starts[i] - starts[i - 1])
	check(starts.size() == 5 and steep <= 2, "Kajika-yu: the south-west shore rounds off gently, no sharp land corner (rows 7-11 start at %s)" % str(starts))
	var west_rocks := ky.props.filter(func(p) -> bool: return str(p.kind) == "garden_rock" and Vector2(p.cell).distance_to(Vector2(4, 8.5)) < 1.6)
	check(west_rocks.size() == 1 and str(west_rocks[0].get("shape", "")) == "boulder", "Kajika-yu: the west shore one boulder, no granite heaped before it (the user, 2026-11-28; %d rocks)" % west_rocks.size())
	check(not ky.props.any(func(p) -> bool: return str(p.kind) == "garden_rock" and str(p.get("shape", "")) == "granite" and false) and "GardenLook.GRANITE, seed % 3 == 0" not in FileAccess.get_file_as_string("res://scripts/world3d/garden_props.gd"), "the pale granite keeps no moss")
	var gp_src := FileAccess.get_file_as_string("res://scripts/world3d/garden_props.gd")
	check("wet_line = WATER_TOP + WET_BAND if under > 0.0" in gp_src and "<= wet_line" in gp_src, "a rock standing in the water is dark and wet up past the water's top")
	var onsen := PondShape.of(MapManager.data("kajika_yu"), "onsen")
	var at_rock := 0
	for st in onsen.shore_stones():
		for rk in onsen.rocks:
			if (rk[0] as Vector2).distance_to(st.pos) < float(rk[1]):
				at_rock += 1
	check(onsen.rocks.size() > 10 and onsen.shore_stones().size() > 10 and at_rock == 0, "Kajika-yu: no small shore stone at a garden rock's foot (%d rocks, %d stones, %d too close)" % [onsen.rocks.size(), onsen.shore_stones().size(), at_rock])
	var stone_mw := FileAccess.get_file_as_string("res://scripts/world3d/map_world.gd")
	check("_make_pond_stones" in stone_mw and "pond.shore_stones()" in FileAccess.get_file_as_string("res://scripts/world/map_view.gd"), "both views lay the shore stones")
	var corner := pic.get_pixel(20 * 16 - o.x, 22 * 16 - o.y)
	check(corner.g > corner.b and not bank_cols.has(corner) and corner != PondShape.JADE, "picture: a rounded-off corner of water is grass (%s)" % corner)
	var GP_src := FileAccess.get_file_as_string("res://scripts/world3d/garden_props.gd")
	check("OutdoorProps.boulder(" not in GP_src and "static func stone(" in GP_src and "pebble(" not in GP_src, "the garden rocks are rock-shaped stones (no pointed boulder, no ball)")
	# The user (2026-11-16): the stones looked like balls. A stone has an irregular outline and a broad top
	# face: its top facets are near level and wide, and its outline's reach varies round it.
	var GPs: GDScript = load("res://scripts/world3d/garden_props.gd")
	var FPs: GDScript = load("res://scripts/world3d/farm_props.gd")
	var parts: Object = FPs.Parts.new()
	GPs.stone(parts, null, Vector3.ZERO, 0.3, 0.3, 0.26, 11)
	var reach_min := 10.0
	var reach_max := 0.0
	var top_area := 0.0
	var all_area := 0.0
	for key in parts._tools:
		var arr: Array = (parts._tools[key] as SurfaceTool).commit_to_arrays()
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i in range(0, vs.size(), 3):
			var cr := (vs[i + 1] - vs[i]).cross(vs[i + 2] - vs[i])
			var area := cr.length() * 0.5
			all_area += area
			if absf(cr.normalized().y) > 0.9:
				top_area += area
		for v in vs:
			if absf(v.y) < 0.001:
				var r := Vector2(v.x / 0.3, v.z / 0.26).length()
				reach_min = minf(reach_min, r)
				reach_max = maxf(reach_max, r)
	check(top_area / all_area > 0.15 and reach_max - reach_min > 0.12,
		"a stone has a broad flat top (%.0f%% of its faces) and an uneven outline (reach %.2f..%.2f)" % [top_area / all_area * 100.0, reach_min, reach_max])


## Named places (MapData.zones) and the name shown on arriving (PlaceName, the Hud's place box):
## the map's name on a map change, a zone's on walking into it, nothing on walking out, nothing on
## coming back within AGAIN seconds, none on a mine floor; the fade's shape; the zones' names in
## the Thai table.
func _place_names() -> void:
	var t := MapManager.data("town")
	check(t.zone_at(Vector2i(25, 25)).get("name", "") == "Tenryo-ji Temple" and t.zone_at(Vector2i(41, 40)).get("id", "") == "bridge"
		and t.zone_at(Vector2i(29, 7)).get("id", "") == "shrine" and t.zone_at(Vector2i(20, 12)).get("id", "") == "bamboo" and t.zone_at(Vector2i(45, 30)).is_empty(),
		"the village's named places: the temple, the bridge, the shrine, the bamboo path")
	var ids := {}
	for z in t.zones:
		ids[z.id] = true
	check(ids.size() == t.zones.size(), "every zone id is its own")
	var bad := MapData.parse({"id": "x", "size": [4, 4], "legend": {"g": {"tile": "grass"}}, "ground": ["gggg", "gggg", "gggg", "gggg"],
		"spawns": {"start": [[0, 0], "down"]}, "zones": [{"id": "a", "name": "A", "cell": [3, 3], "size": [2, 2]}]})
	check(bad[1] == null and "zone" in str(bad[0]), "a zone off the map is refused: %s" % str(bad[0]))
	var pn := PlaceName.new()
	check(pn.arrive(t, Vector2i(45, 30)) == "Village", "arriving shows the map's name")
	check(pn.arrive(t, Vector2i(28, 21)) == "Tenryo-ji Temple" and pn.zone == "temple", "arriving inside a named place shows its name")
	check(pn.walk(t, Vector2i(28, 22), 0.5) == "", "walking about inside it shows nothing")
	check(pn.walk(t, Vector2i(36, 21), 0.5) == "" and pn.zone == "", "walking out shows nothing")
	check(pn.walk(t, Vector2i(33, 21), 0.5) == "", "back in within %d s: nothing" % int(PlaceName.AGAIN))
	pn.walk(t, Vector2i(36, 21), 0.5)
	pn.walk(t, Vector2i(37, 21), PlaceName.AGAIN + 0.5)
	check(pn.walk(t, Vector2i(33, 21), 0.5) == "Tenryo-ji Temple", "back in after a while: the name again")
	check(pn.walk(t, Vector2i(41, 39), 0.1) == "Tsukiwatari Bridge", "walking onto the bridge names it")
	check(pn.arrive(MapManager.data("mine_floor"), Vector2i(1, 1), true) == "", "a mine floor shows no name (its message says the floor)")
	check(pn.arrive(MapManager.data("tome_house"), Vector2i(2, 2)) == MapManager.data("tome_house").name, "a room shows its name")
	check(PlaceName.alpha(0.0) == 0.0 and PlaceName.alpha(PlaceName.FADE_IN + 1.0) == 1.0 and PlaceName.alpha(PlaceName.FADE_IN + PlaceName.HOLD + PlaceName.FADE_OUT * 0.5) > 0.4
		and PlaceName.alpha(PlaceName.FADE_IN + PlaceName.HOLD + PlaceName.FADE_OUT + 0.01) == 0.0 and is_equal_approx(PlaceName.HOLD, 2.0),
		"the name comes up, stays 2 s and fades away")
	var th: Dictionary = load("res://scripts/ui/lang.gd").table("th")
	var missing := t.zones.filter(func(z): return not th.has(z.name)).map(func(z): return z.name)
	check(missing.is_empty(), "the zones' names are in the Thai table (missing: %s)" % [missing])
	var hud_src := FileAccess.get_file_as_string("res://scripts/ui/hud.gd")
	check("Game.map_entered.connect" in hud_src and "places.walk(" in hud_src and HudLayout.GROUPS.place == HudLayout.GROUPS.message,
		"the HUD shows the name on arriving and on walking into a place, in the message's corner")
	check(HudLayout.place_width("Tenryo-ji Temple") < 240, "the place box fits the top left (%d px)" % HudLayout.place_width("Tenryo-ji Temple"))


## Billboard sprites cast nothing themselves (their shadow is SpriteShadow's caster, steady under
## any lens); the farmer, villagers, animals and the dog each get a SpriteShadow.
func _sprite_casts() -> void:
	var fw_src := FileAccess.get_file_as_string("res://scripts/world3d/farm_world.gd")
	var make := fw_src.substr(fw_src.find("static func make_sprite"), 600)
	check("s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF" in make, "sprite shadows: a billboard sprite casts no shadow of its own (FarmWorld.make_sprite)")
	var main_src := FileAccess.get_file_as_string("res://scripts/main_3d.gd")
	var vill_src := FileAccess.get_file_as_string("res://scripts/world3d/villager_sprites.gd")
	var animal_src := FileAccess.get_file_as_string("res://scripts/world3d/animal_layer.gd")
	check("SpriteShadow.attach(sprite" in main_src and "SpriteShadow.attach(s" in vill_src and animal_src.count("SpriteShadow.attach(s") == 2, "sprite shadows: the farmer, villagers, animals and the dog each get a SpriteShadow")


## Footprints in lying snow (Footprints rules, data/footprints.json, FootprintLayer in
## the world): left / right pairs a step apart along the walk, a ring of at most `cap`, fading
## with age (quicker in falling snow), none under the cover threshold, on ground that holds little
## snow, across a jump, indoors; the world feeds the farmer and the walkers of Parting.GROUP and
## clears them on a map change and a new day.
func _footprints() -> void:
	var g: Node = root.get_node("Game")
	var FP: GDScript = load("res://scripts/footprints.gd")
	var PG: GDScript = load("res://scripts/world3d/parting.gd")
	g.new_game()
	check(FileAccess.file_exists("res://data/footprints.json"), "footprints: the numbers are in data/footprints.json")
	var r: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/footprints.json"))
	for k in FP.DEFAULTS:
		check(r.has(k), "footprints: data has %s" % k)
	check(float(r.step) > 0.2 and float(r.side) > 0.0 and float(r.side) < float(r.step) and int(r.cap) >= 40 and int(r.life) >= 30 and float(r.snowing_rate) > 1.0
		and float(r.min_cover) > 0.0 and float(r.min_cover) < 100.0, "footprints: sane numbers")
	var walk := func(fp, id, from: Vector2, to: Vector2, n: int, hold := Callable()) -> void:
		for i in range(n + 1):
			fp.feed({id: from.lerp(to, float(i) / n)}, hold)
	# A straight walk east: pairs left and right of the line, a step apart, along the walk.
	var fp: Object = FP.new(r)
	walk.call(fp, "farmer", Vector2(2, 5), Vector2(12, 5), 200)
	var expected := 10.0 / float(r.step)
	check(fp.prints.size() >= expected - 2 and fp.prints.size() <= expected + 1, "footprints: about one every %.2f cells (%d for 10 cells)" % [float(r.step), fp.prints.size()])
	var ok_dir := true
	var ok_side := true
	var ok_gap := true
	for i in fp.prints.size():
		var p: Dictionary = fp.prints[i]
		ok_dir = ok_dir and p.dir.distance_to(Vector2.RIGHT) < 0.001
		ok_side = ok_side and is_equal_approx(absf(p.pos.y - 5.0), float(r.side)) and (i == 0 or signf(p.pos.y - 5.0) != signf(fp.prints[i - 1].pos.y - 5.0))
		ok_gap = ok_gap and (i == 0 or (p.pos.x - fp.prints[i - 1].pos.x) >= float(r.step) - 0.2 and (p.pos.x - fp.prints[i - 1].pos.x) <= float(r.step) + 0.2)
	check(ok_dir and ok_side and ok_gap, "footprints: turned along the walk, left and right in turn at +-%.2f, spaced by the step" % float(r.side))
	# Standing still, a jump, a walker gone and back.
	var n_before: int = fp.prints.size()
	for i in 30:
		fp.feed({"farmer": Vector2(12, 5)})
	check(fp.prints.size() == n_before, "footprints: none while standing still")
	fp.feed({"farmer": Vector2(40, 5)})
	fp.feed({"farmer": Vector2(40.1, 5)})
	check(fp.prints.size() == n_before, "footprints: a jump (a door) leaves no trail across it")
	fp.feed({})
	fp.feed({"farmer": Vector2(20, 20)})
	check(fp.prints.size() == n_before, "footprints: a walker back on the map starts afresh (no print first)")
	# Two walkers each leave their own.
	var two: Object = FP.new(r)
	for i in 21:
		two.feed({"farmer": Vector2(2 + i * 0.5, 5), 77: Vector2(2 + i * 0.5, 9)})
	check(two.prints.filter(func(p): return absf(p.pos.y - 5.0) < 0.5).size() > 5 and two.prints.filter(func(p): return absf(p.pos.y - 9.0) < 0.5).size() > 5, "footprints: the villagers' and the dog's walkers leave theirs too")
	# Ground that holds little snow leaves none.
	var bare: Object = FP.new(r)
	walk.call(bare, "farmer", Vector2(2, 5), Vector2(12, 5), 50, func(_at): return 0.3)
	check(bare.prints.is_empty(), "footprints: none where the ground holds under min_hold of the snow")
	# The ring: never over cap, the oldest go first.
	var ring: Object = FP.new(r)
	walk.call(ring, "farmer", Vector2(0, 0), Vector2(150, 0), 3000)
	check(ring.prints.size() == int(r.cap), "footprints: a ring of at most %d (%d)" % [int(r.cap), ring.prints.size()])
	check(ring.prints[ring.prints.size() - 1].pos.x > 148.0 and ring.prints[0].pos.x > 150.0 - (int(r.cap) + 1) * float(r.step) * 1.15, "footprints: the oldest are dropped, the newest kept")
	# Fading: age by game minutes, gone after life, quicker while snow falls.
	var old: Object = FP.new(r)
	walk.call(old, "farmer", Vector2(2, 5), Vector2(6, 5), 20)
	var n0: int = old.prints.size()
	check(n0 > 3 and is_equal_approx(old.strength(old.prints[0]), 1.0), "footprints: fresh prints show in full")
	old.age(float(r.life) / 2.0)
	check(is_equal_approx(old.strength(old.prints[0]), 0.5) and old.prints.size() == n0, "footprints: half way through their life they show half")
	old.age(float(r.life) / 2.0)
	check(old.prints.is_empty(), "footprints: gone after %d minutes" % int(r.life))
	var snowy: Object = FP.new(r)
	walk.call(snowy, "farmer", Vector2(2, 5), Vector2(6, 5), 20)
	snowy.age(float(r.life) / float(r.snowing_rate) + 0.01, true)
	check(snowy.prints.is_empty(), "footprints: fresh snowfall fills them in %.1f times as fast" % float(r.snowing_rate))
	walk.call(snowy, "farmer", Vector2(2, 5), Vector2(6, 5), 20)
	snowy.clear()
	check(snowy.prints.is_empty(), "footprints: clear() empties the ring")
	# The threshold and shelter.
	check(not fp.active(float(r.min_cover) - 1.0, false) and fp.active(float(r.min_cover), false) and fp.active(100.0, false), "footprints: only from min_cover percent of snow")
	check(not fp.active(100.0, true), "footprints: none indoors or in the mine (sheltered)")

	# In the world: the farmer and a PG.GROUP walker, snow 80 on the farm.
	var row := -1
	for y in FarmGrid.H:
		var all := true
		for x in range(4, 16):
			all = all and FP.ground_hold(Vector2(x + 0.5, y + 0.5)) >= float(r.min_hold)
		if all:
			row = y
			break
	check(row >= 0, "footprints: the farm has a row of ground that holds snow (row %d)" % row)
	var w: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	root.add_child(w)
	var walker := Sprite3D.new()
	walker.add_to_group(PG.GROUP)
	w.add_child(walker)
	g.snow_cover = 20
	for i in 40:
		walker.position = Vector3(4.0 + i * 0.3, 0, row + 2.5)
		w.set_farmer(Vector3(4.0 + i * 0.3, 0, row + 0.5))
	check(w.prints == null, "footprints: no layer, no prints while snow lies under the threshold (cover %d)" % g.snow_cover)
	g.snow_cover = 80
	g.weather_today = "sunny"
	for i in 40:
		walker.position = Vector3(4.0 + i * 0.3, 0, row + 2.5)
		w.set_farmer(Vector3(4.0 + i * 0.3, 0, row + 0.5))
	check(w.prints != null and w.prints.count() > 8, "footprints: with snow 80 the world's layer holds the trail (%d)" % (w.prints.count() if w.prints != null else -1))
	if w.prints != null:
		check(w.prints.count() == w.prints.trail.prints.size() and w.prints.count() <= int(r.cap), "footprints: the layer draws exactly the trail, within the cap")
		var rows := {}
		for p in w.prints.trail.prints:
			rows[floori(p.pos.y)] = true
		check(rows.has(row) and rows.has(row + 2), "footprints: the farmer's and the PG.GROUP walker's prints are both there")
		check(w.prints.trail.strength(w.prints.trail.prints[0]) > 0.99, "footprints: a fresh print is drawn in full strength")
		w.age_prints(float(r.life) / 2.0)
		check(w.prints.count() > 0 and is_equal_approx(w.prints.trail.strength(w.prints.trail.prints[0]), 0.5), "footprints: aging dims the world's prints")
		w.clear_prints()
		check(w.prints.count() == 0 and w.prints.trail.prints.is_empty(), "footprints: cleared by clear_prints (map change, new day)")
		for i in 12:
			w.set_farmer(Vector3(4.0 + i * 0.6, 0, row + 0.5))
		check(w.prints.count() > 0, "footprints: and a new trail starts after")
		g.snow_cover = 10
		w.set_farmer(Vector3(10.0, 0, row + 0.5))
		check(w.prints.count() == 0, "footprints: the snow melting below the threshold takes the prints with it")
	w.free()
	g.snow_cover = 0
	# Snow lies in patches: a print appears only where the cover's own noise says snow lies.
	var SL: GDScript = load("res://scripts/world3d/snow_layer.gd")
	g.snow_cover = 80
	var lying := 0
	var total := 0
	for y in range(0, 64):
		for x in range(0, 64):
			total += 1
			if SL.lies(Vector2(x * 0.5 + 0.25, y * 0.5 + 0.25), 0.4):
				lying += 1
	check(absf(float(lying) / total - 0.4 * 0.926) < 0.08, "footprints: at cover 0.4 about that share of the ground has snow lying (%.2f)" % (float(lying) / total))
	check(not SL.lies(Vector2(3.3, 2.1), 0.0) and SL.lies(Vector2(3.3, 2.1), 1.0), "footprints: no snow lies at amount 0, all of it at 1")
	check(SL.noise_at(Vector2(1.3, 2.7)) == SL.noise_at(Vector2(1.3 + 8.0, 2.7 + 16.0)), "footprints: the noise repeats every 8 cells like the shader's texture")
	var with_snow: Object = FP.new(r)
	var any_ground: Object = FP.new(r)
	walk.call(with_snow, "farmer", Vector2(0.5, row + 0.5), Vector2(15.5, row + 0.5), 300, FP.ground_snow)
	walk.call(any_ground, "farmer", Vector2(0.5, row + 0.5), Vector2(15.5, row + 0.5), 300, FP.ground_hold)
	var all_lie := true
	for p in with_snow.prints:
		all_lie = all_lie and SL.lies(p.pos, 0.8 * float(p.hold))
	var bare_ones: Array = any_ground.prints.filter(func(p): return not SL.lies(p.pos, 0.8 * float(p.hold)))
	check(bare_ones.size() > 0, "footprints: the row has bare patches inside the snow (%d prints would be bare)" % bare_ones.size())
	check(all_lie and with_snow.prints.size() > 0 and with_snow.prints.size() == any_ground.prints.size() - bare_ones.size(), "footprints: a trail stops at a bare patch and goes on in the snow (%d of %d)" % [with_snow.prints.size(), any_ground.prints.size()])
	check(FP.ground_snow(Vector2(bare_ones[0].pos)) == 0.0 if bare_ones.size() > 0 else false, "footprints: ground_snow is 0 on a bare patch")
	var lay: Object = load("res://scripts/world3d/footprint_layer.gd").new()
	check("snow_at(world.xz" in lay.SHADER and "COLOR.r" in lay.SHADER, "footprints: the 3D shader tests the same snow noise (snow_at) per pixel")
	lay.free()
	g.snow_cover = 0
	var main_src := FileAccess.get_file_as_string("res://scripts/main_3d.gd")
	var enter := main_src.substr(main_src.find("func _enter_map"), 3200)
	var day := main_src.substr(main_src.find("func _on_day_started"), 300)
	check("world.clear_prints()" in enter and "world.clear_prints()" in day and "age_prints" in main_src, "footprints: Main3D clears them on a map change and a new day and ages them each minute")


## Camera lenses (data/camera.json): ps1 is the measured camera, every lens frames the feet alike.
## Figures stand upright (playtest 2026-11-13: they sank into walls): FarmWorld.stretch makes an
## upright picture's top show where a camera-facing billboard's would, for every lens and across
## the screen; the head of an upright figure 3 px from a wall stays out of it.
func _upright() -> void:
	var fw: GDScript = load("res://scripts/world3d/farm_world.gd")   # it reads Game: loaded once the tree runs
	var cam_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/camera.json"))
	var h: float = 32 * fw.FIGURE_PX
	for lid in cam_data.lenses:
		var l := CameraLens.pick(cam_data, lid)
		var target := Vector3(10, 0, 10)
		var cam := Transform3D(Basis(), target + l.back * l.dist).looking_at(target, Vector3.UP)
		var mid: float = fw.stretch(cam, target, h)
		check(mid > 1.03 and mid < 1.0 / cos(deg_to_rad(float(cam_data.lenses[lid].pitch))),
			"upright: lens %s stretches a figure at the middle a little, under 1 / cos(pitch) as its top is nearer (%.3f)" % [lid, mid])
		var worst := 0.0
		for off in [Vector3(0, 0, 0), Vector3(3, 0, 3), Vector3(-3, 0, -3), Vector3(4, 0, -4), Vector3(-2, 0, 3)]:
			var feet: Vector3 = target + off
			var k: float = fw.stretch(cam, feet, h)
			var inv := cam.affine_inverse()
			var bill: Vector3 = inv * feet + Vector3(0, h, 0)   # a billboard's top: straight up in the camera's frame
			var upr: Vector3 = inv * (feet + Vector3(0, h * k, 0))
			worst = maxf(worst, absf(bill.y / -bill.z - upr.y / -upr.z))
		check(worst < 1e-5, "upright: lens %s, the stretched top shows where the billboard's did across the view (%f)" % [lid, worst])
		# 3 px (0.19 units) from a wall behind: the billboard's top went into it, the upright one stays out.
		var lean: float = h * sin(deg_to_rad(float(cam_data.lenses[lid].pitch)))
		check(lean > 0.19, "upright: lens %s, a full billboard's top leans %.2f back, past a wall 0.19 away" % [lid, lean])
	var s: Sprite3D = fw.make_figure(PlaceholderArt.tex("item:turnip"))
	check(s.billboard == BaseMaterial3D.BILLBOARD_FIXED_Y and s.is_in_group(fw.UPRIGHT), "upright: make_figure turns the figure about y only")
	s.free()
	var src := FileAccess.get_file_as_string("res://scripts/world3d/animal_layer.gd")
	check(src.count("FarmWorld.upright(s)") == 2, "upright: the animals and the dog stand upright too")
	var vs := FileAccess.get_file_as_string("res://scripts/world3d/villager_sprites.gd")
	check(vs.count("FarmWorld.upright_child(") == 2, "upright: a villager's held item and note turn with them")
	_wall_pull(fw, cam_data)


## A figure by a wall behind it (playtest 2026-11-13: its side went into the wall's corner): the
## upright plane's end reaches diagonally into the solid cell behind the feet, so FarmWorld.wall_pull
## draws the figure that much nearer the eye; a wall in front, open floor or a wall far enough
## away pull nothing. Its numbers are data/camera.json "figure_pull".
func _wall_pull(fw: GDScript, cam_data: Dictionary) -> void:
	var rules: Dictionary = cam_data.get("figure_pull", {})
	check(float(rules.get("step", 0)) > 0.0 and float(rules.get("most", 0)) > 0.0, "wall pull: numbers in camera.json %s" % [rules])
	var rr: Dictionary = rules.get("reach", {})
	check(float(rr.get("res", 0)) > 0.0 and float(rr.get("low", -1)) >= 0.0 and float(rr.get("high", 0)) > float(rr.get("low", 1))
		and float(rules.get("gap", 0)) > 0.0 and float(rules.get("march", 0)) > 0.0, "wall pull: reach, gap and march numbers in camera.json %s" % [rr])
	for lid in cam_data.lenses:
		var l := CameraLens.pick(cam_data, lid)
		var target := Vector3(10.5, 0, 10.5)
		var cam := Transform3D(Basis(), target + l.back * l.dist).looking_at(target, Vector3.UP)
		var row := func(z: int) -> Callable: return func(c: Vector2i) -> bool: return c.y == z
		var col := func(x: int) -> Callable: return func(c: Vector2i) -> bool: return c.x == x
		var none := func(_c: Vector2i) -> bool: return false
		var feet := Vector3(10.5, 0, 10.19)   # 3 px (the farmer's feet box) south of the row z = 9
		check(fw.wall_pull(feet, 0.4, 0.4, cam, none) == 0.0, "wall pull: lens %s, open floor pulls nothing" % lid)
		var pull: float = fw.wall_pull(feet, 0.4, 0.4, cam, row.call(9))
		check(pull > 0.0 and pull <= float(rules.most), "wall pull: lens %s, the wall row behind the feet pulls (%.3f)" % [lid, pull])
		# Pulled along the view ray, the right end (towards the north-east) is out of the wall's cell.
		var along := Vector3(cam.basis.x.x, 0, cam.basis.x.z).normalized()
		var toward := Vector3(cam.basis.z.x, 0, cam.basis.z.z)
		var tip: Vector3 = feet + along * 0.4
		check(tip.z < 10.0, "wall pull: lens %s, unpulled the right end is inside the wall (z %.3f)" % [lid, tip.z])
		var moved: Vector3 = tip + toward * (pull - float(rules.margin))
		check(moved.z >= 10.0 - 1e-4, "wall pull: lens %s, pulled it comes out through the wall's face (z %.3f)" % [lid, moved.z])
		check(fw.wall_pull(Vector3(10.5, 0, 10.81), 0.4, 0.4, cam, row.call(11)) == 0.0,
			"wall pull: lens %s, a wall in front of the feet still hides the figure (no pull)" % lid)
		check(fw.wall_pull(Vector3(10.5, 0, 10.6), 0.3, 0.3, cam, row.call(9)) == 0.0,
			"wall pull: lens %s, a wall the picture does not reach pulls nothing" % lid)
		check(fw.wall_pull(Vector3(10.1, 0, 10.5), 0.4, 0.4, cam, col.call(9)) > 0.0,
			"wall pull: lens %s, a wall behind on the west pulls (the left end)" % lid)
		check(fw.wall_pull(Vector3(10.1, 0, 10.5), 0.05, 0.4, cam, col.call(9)) == 0.0,
			"wall pull: lens %s, only the side that reaches it counts" % lid)
		check(fw.wall_pull(Vector3(10.9, 0, 10.5), 0.4, 0.4, cam, col.call(11)) == 0.0,
			"wall pull: lens %s, a wall in front on the east pulls nothing" % lid)
		check(fw.wall_pull(Vector3(10.5, 0, 10.01), 3.0, 3.0, cam, row.call(9)) == float(rules.most),
			"wall pull: lens %s, at most %s" % [lid, rules.most])
		check(fw.wall_pull(Vector3(10.5, 0, 10.19), 0.4, 0.4, cam, func(c: Vector2i) -> bool: return c == Vector2i(10, 10)) == 0.0,
			"wall pull: lens %s, the feet's own cell never counts" % lid)
		_wall_reach(fw, cam, lid, rules)
	# The opaque columns: the farmer's picture reaches to both sides, mirrored with flip_h.
	var s: Sprite3D = fw.make_figure(PlaceholderArt.tex("item:turnip"))
	var cols: Vector2 = fw.opaque_columns(s.texture.get_image())
	check(cols.x > 0.0 and cols.y > 0.0 and cols.x + cols.y <= s.texture.get_width(), "wall pull: a picture's opaque columns %s" % [cols])
	var e: Vector2 = fw.extents(s)
	s.flip_h = true
	var f: Vector2 = fw.extents(s)
	check(is_equal_approx(e.x, f.y) and is_equal_approx(e.y, f.x), "wall pull: mirrored, its reach swaps sides %s %s" % [e, f])
	fw.set_pull(s, 0.2)
	check(s.material_override is ShaderMaterial and is_equal_approx(fw.pull_of(s), 0.2), "wall pull: a pulled figure wears the pull material")
	fw.set_pull(s, 0.0)
	check(s.material_override == null and fw.pull_of(s) == 0.0, "wall pull: unpulled it keeps its own material, as drawn before")
	s.free()


## Low geometry beside the cells (ReachMap): a post that stands in no solid cell pulls a figure whose
## side reaches into it, as a wall does; geometry above a figure (an eave), a thin low slab, a post
## in front of the feet or one out of reach pull nothing. Placed from boxes as a builder places them.
func _wall_reach(fw: GDScript, cam: Transform3D, lid: String, rules: Dictionary) -> void:
	var none := func(_c: Vector2i) -> bool: return false
	var feet := Vector3(10.5, 0, 10.19)
	var rm: GDScript = load("res://scripts/world3d/reach_map.gd")
	var post := func(at: Vector3, size: Vector3) -> Object:
		var r = rm.new()
		var bm := BoxMesh.new()
		bm.size = size
		r.add_mesh(bm, Transform3D(Basis(), at))
		return r
	var behind = post.call(Vector3(10.8, 0.5, 9.9), Vector3(0.3, 1.0, 0.3))   # beside the wall row's cell, behind the feet
	check(behind.count() > 0, "wall reach: lens %s, a post's footprint is laid down (%d tiles)" % [lid, behind.count()])
	check(fw.wall_pull(feet, 0.4, 0.4, cam, none) == 0.0, "wall reach: lens %s, no cell solid and no reach pulls nothing" % lid)
	var pull: float = fw.wall_pull(feet, 0.4, 0.4, cam, none, {}, behind)
	check(pull > 0.0 and pull <= float(rules.most), "wall reach: lens %s, a post behind the feet pulls (%.3f)" % [lid, pull])
	var along := Vector3(cam.basis.x.x, 0, cam.basis.x.z).normalized()
	var toward := Vector3(cam.basis.z.x, 0, cam.basis.z.z)
	var level := toward.length()
	var tip: Vector3 = feet + along * 0.4 + toward / level * (pull - float(rules.margin)) * level
	check(not behind.has_point(tip.x, tip.z), "wall reach: lens %s, pulled, the right end comes out of the post" % lid)
	check(fw.wall_pull(feet, 0.4, 0.4, cam, none, {}, post.call(Vector3(10.8, 1.55, 9.9), Vector3(0.3, 0.3, 0.3))) == 0.0,
		"wall reach: lens %s, an eave over the figure's head pulls nothing" % lid)
	check(fw.wall_pull(feet, 0.4, 0.4, cam, none, {}, post.call(Vector3(10.8, 0.05, 9.9), Vector3(0.3, 0.1, 0.3))) == 0.0,
		"wall reach: lens %s, a slab on the ground pulls nothing" % lid)
	check(fw.wall_pull(feet, 0.4, 0.4, cam, none, {}, post.call(Vector3(10.8, 0.5, 10.5), Vector3(0.3, 1.0, 0.3))) == 0.0,
		"wall reach: lens %s, a post in front of the feet still hides the figure" % lid)
	check(fw.wall_pull(feet, 0.4, 0.4, cam, none, {}, post.call(Vector3(12.0, 0.5, 8.0), Vector3(0.3, 1.0, 0.3))) == 0.0,
		"wall reach: lens %s, a post out of reach pulls nothing" % lid)
	# Turned about y it is the same footprint turned (a prop placed at an angle).
	var r2 = rm.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.6, 1.0, 0.1)
	r2.add_mesh(bm, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(10.8, 0.5, 9.9)))
	check(r2.has_point(10.8, 9.7) and r2.has_point(10.8, 10.1) and not r2.has_point(10.5, 9.9), "wall reach: lens %s, a turned prop's footprint turns with it" % lid)
	# Together with a solid wall: the longer way out counts.
	var wall := func(c: Vector2i) -> bool: return c.y == 9
	var both: float = fw.wall_pull(feet, 0.4, 0.4, cam, wall, {}, behind)
	check(both >= fw.wall_pull(feet, 0.4, 0.4, cam, wall), "wall reach: lens %s, with a wall too the pull is at least the wall's" % lid)


## In the built worlds: the village's stone lantern (a cap and a base wider than its cell) and the
## farm's fence and buildings leave a footprint, and the world's reach is built with it.
func _wall_reach_world() -> void:
	var w = load("res://scripts/world3d/map_world.gd").new()
	_scene.add_child(w)
	var m: MapData = load("res://scripts/world/map_manager.gd").data("town")
	w.build(m)
	check(w.reach != null and w.reach.count() > 100, "wall reach: the town's world has its reach (%d tiles)" % (w.reach.count() if w.reach != null else -1))
	var wide := 0
	for p in m.props:
		if str(p.kind) == "stone_lantern":
			var c: Vector2i = p.cell
			var inside := 0
			var outside := 0
			var per := int(1.0 / w.reach.res)
			for fz in range(c.y * per - per, c.y * per + 2 * per):
				for fx in range(c.x * per - per, c.x * per + 2 * per):
					if w.reach.has_tile(fx, fz):
						if floori(float(fx) / per) == c.x and floori(float(fz) / per) == c.y:
							inside += 1
						else:
							outside += 1
			check(inside > 0, "wall reach: the lantern at %s stands in its cell (%d tiles)" % [c, inside])
			wide += 1 if outside > 0 else 0
	check(true, "wall reach: lanterns reaching past their cell: %d" % wide)
	w.queue_free()


## In the real view: the farmer's figure is upright, stretched for the camera, its children upright.
func _upright_in_view() -> void:
	_wall_reach_world()
	var s: Sprite3D = _scene.sprite
	check(s.billboard == BaseMaterial3D.BILLBOARD_FIXED_Y and s.scale.y > 1.05 and s.scale.y < 1.6,
		"upright: the farmer stands upright, stretched %.3f for the camera" % s.scale.y)
	for c in [_scene.held_sprite, _scene.charge_pips, _scene.lantern_sprite, _scene.bite_mark]:
		check(c.billboard == BaseMaterial3D.BILLBOARD_FIXED_Y, "upright: %s turns with the farmer" % c.name)
	# Against a wall behind him he is drawn nearer the eye, his held item and lantern with him; in
	# the open he keeps his own material (FarmWorld.wall_pull).
	var fw: GDScript = load("res://scripts/world3d/farm_world.gd")
	var keep := s.position
	var cell := Vector2i(floori(keep.x), floori(keep.z))
	s.position = Vector3(cell.x + 0.5, 0, cell.y + 0.19)
	var wall := func(c: Vector2i) -> bool: return c.y == cell.y - 1
	fw.stand_all(_scene.get_tree(), _scene.cam, wall)
	check(fw.pull_of(s) > 0.0, "wall pull: the farmer 3 px in front of a wall is drawn nearer (%.3f)" % fw.pull_of(s))
	check(is_equal_approx(fw.pull_of(_scene.held_sprite), fw.pull_of(s)) and is_equal_approx(fw.pull_of(_scene.lantern_sprite), fw.pull_of(s)),
		"wall pull: his held item and lantern come with him")
	fw.stand_all(_scene.get_tree(), _scene.cam, func(_c: Vector2i) -> bool: return false)
	check(s.material_override == null and _scene.held_sprite.material_override == null, "wall pull: in the open, his own material again")
	# Two figures by the wall, one just in front of the other (FarmWorld.cap_pulls): the one at the
	# wall is pulled, but not nearer the eye than the one in front of its feet.
	var other: Sprite3D = fw.make_figure(s.texture)
	_scene.add_child(other)
	s.position = Vector3(cell.x + 0.5, 0, cell.y + 0.04)   # right against it
	var depth_of := func(f: Sprite3D) -> float: return -(_scene.cam.global_transform.affine_inverse() * f.global_position).z
	other.visible = false
	fw.stand_all(_scene.get_tree(), _scene.cam, wall)
	var raw: float = fw.pull_of(s)
	var gap := float(fw.pull_rules().get("gap", 0.0))
	check(raw > 0.08 and gap > 0.0, "wall pull: alone at the wall he is pulled %.3f (gap %s)" % [raw, gap])
	other.visible = true
	other.position = s.position + Vector3(0.2, 0, 0.2)   # in front of his feet, towards the camera
	fw.stand_all(_scene.get_tree(), _scene.cam, wall)
	var capped: float = fw.pull_of(s)
	check(capped < raw, "wall pull: with a figure just in front of his feet the pull is capped (%.3f of %.3f)" % [capped, raw])
	check(depth_of.call(s) - capped >= depth_of.call(other) - fw.pull_of(other) + gap - 1e-4,
		"wall pull: pulled, he is still no nearer the eye than the figure in front (%.3f against %.3f)" % [depth_of.call(s) - capped, depth_of.call(other) - fw.pull_of(other)])
	other.position = s.position + Vector3(1.5, 0, -1.5)   # well to the right on the screen
	fw.stand_all(_scene.get_tree(), _scene.cam, wall)
	check(is_equal_approx(fw.pull_of(s), raw), "wall pull: a figure to the side does not cap it (%.3f)" % fw.pull_of(s))
	other.position = s.position - Vector3(0.1, 0, 0.1)   # behind him: nothing in front of his feet
	fw.stand_all(_scene.get_tree(), _scene.cam, wall)
	check(is_equal_approx(fw.pull_of(s), raw), "wall pull: a figure behind him does not cap it (%.3f)" % fw.pull_of(s))
	_scene.remove_child(other)
	other.free()
	fw.stand_all(_scene.get_tree(), _scene.cam, func(_c: Vector2i) -> bool: return false)
	s.position = keep


func _lenses() -> void:
	var cam_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/camera.json"))
	var ps1 := CameraLens.pick(cam_data, "ps1")
	check(absf(ps1.dist - 10087.0 / 400.0) < 0.05, "ps1 lens: the eye 25.2 cells away (%.2f)" % ps1.dist)
	check(ps1.back.distance_to(Vector3(0.634, 0.448, 0.634)) < 0.005, "ps1 lens: yaw 45, pitch 26.6")
	for lid in cam_data.lenses:
		var l := CameraLens.pick(cam_data, lid)
		check(is_equal_approx(l.dist * tan(deg_to_rad(l.fov) / 2.0), float(cam_data.half_height)), "lens %s frames the feet alike" % lid)
	check(CameraLens.pick(cam_data).id == cam_data.use, "no --lens: the lens camera.json uses")


var _frame := 0
var _since_door := -1.0          # seconds since the door (the fade runs on real time)
var _warm_before := 0            # ShaderWarm.shown before the door
var _warm_shadows := {}          # the sun's shadow switch seen while the warm-up quads were up
var _scene: Node
var _entered: Array = []
var _farm_world_ok := false


func _process(delta: float) -> bool:
	_frame += 1
	if _since_door >= 0.0:
		_since_door += delta
	if _scene != null and _scene._warm != null:
		_warm_shadows[_scene.sun.shadow_enabled] = true
	if _frame == 1:
		_homes_3d()
		_minka()
		_shrine()
		_farm_props()
		_room_walls()
		_room_props()
		_stable_props()
		_straw_bedding()
		_trees()
		_outdoor_props()
		_field_props()
		_festival_meshes()
		_stall_wares()
		_bamboo_pieces()
		_grass()
		_crop_clusters()
		_parting()
		_water()
		_water_ice()
		_game_maps()
		_bed_and_doors()
		_clinic_doors()
		_arashiyama_town()
		_temple_garden()
		_soft_pond()
		_rooms_reachable()
		_wall_corners()
		_plain_ponds()
		_place_names()
		_world()
		_yumachi()
		_gorge_cliff()
		_sunken_water()
		_story_props()
		_ferry_boat()
		_dye_cloth()
		_shino_noren()
		_kiku_scion()
		_greenhouse()
		_nana_props()
		_story_art_refined()
		_cradle()
		_lane_and_kiln_props()
		_map_snow()
		_footprints()
		_edges_and_fades()
		_backdrop()
		_walk_slide()
		_upright()
		_fade_steps()
		_mesh_cache()
		_occluder_own()
		_kept_lit_and_swaying()
		_shader_warm()
		_hearth_smoke()
		_start_view()
	elif _frame == 3:
		_crops_clock()
		var g: Node = root.get_node("Game")
		_k("shader_warm").clear()   # every kind of the house is new: the fade's black draws them
		_warm_before = _k("shader_warm").shown
		g.use_door(MapManager.data("farm").doors[0])
		check(_scene.fade.busy() and g.paused(), "a door starts the fade and holds the farmer")
		_since_door = 0.0
	elif _since_door > 1.0 or _frame > 2000:
		_check_view()
		print("test_maps: %s (%d failed)" % ["OK" if failures == 0 else "FAILED", failures])
		quit(1 if failures else 0)
	return false


## The real 3D view: through the farm house door, the fade runs, the house is built.
func _start_view() -> void:
	var g: Node = root.get_node("Game")
	g.new_game()
	# The farm's morning events would take the farmer over on entry; this test is about doors.
	g.events_seen = {"first_morning": true, "rainy_day": true}
	g.map_entered.connect(func(id): _entered.append(id))
	_scene = load("res://scenes/main.tscn").instantiate()
	root.add_child(_scene)
	check(_entered == ["farm"], "the view says the farmer entered the farm %s" % [_entered])
	# No fade led here (the title, a load): the first map is built and warmed under black too.
	check(_scene.fade.busy() and _scene.fade.holding() and is_equal_approx(_scene.fade.alpha(), 1.0) and not g.paused()
		and _scene._warm != null and _scene._warm.get_child_count() > 5,
		"shader warm: the first map starts under black, its kinds drawn (%d)" % (_scene._warm.get_child_count() if _scene._warm != null else 0))
	_farm_world_ok = _scene.world.surroundings != null and _scene.world.occluders.count() == 4
	var sun_now: Dictionary = g.sun_light()
	check(is_equal_approx(_scene.sun.rotation_degrees.x, -sun_now.elevation) and is_equal_approx(_scene.sun.rotation_degrees.y, sun_now.yaw)
		and _scene.sun.light_color == sun_now.color, "on the farm the sun follows the clock (%s)" % _scene.sun.rotation_degrees)
	check(_scene.world.windows.size() == 4, "the farmhouse lights three windows and its door (%d)" % _scene.world.windows.size())
	var season_was: int = g.season
	var ice_m: ShaderMaterial = _scene.world.surroundings.water.material_override
	check(is_equal_approx(float(ice_m.get_shader_parameter("ice_on")), 0.0), "the 3D view's pond is open in spring")
	g.season = g.SEASONS.find("winter")
	_scene._show_weather()
	check(is_equal_approx(float(ice_m.get_shader_parameter("ice_on")), 1.0), "the 3D view's pond ices at the shore in winter")
	g.season = season_was
	_scene._show_weather()
	check(is_equal_approx(float(ice_m.get_shader_parameter("ice_on")), 0.0), "and thaws out of winter")
	var lights := _scene.find_children("*", "Control", true, false).filter(func(n): return n.get_script() != null and n.get_script().resource_path.ends_with("night_lights.gd"))
	check(lights.size() == 1, "the 3D view draws the lit windows")
	if lights.size() == 1:
		# The glows come after a copy of the picture, and the figures in front are drawn back
		# from that copy, so a window's glow never tints the farmer standing before it.
		var kids: Array = lights[0].get_children()
		var copy_at := kids.find(lights[0].copy)
		check(copy_at >= 0 and lights[0].copy.copy_mode == BackBufferCopy.COPY_MODE_VIEWPORT
			and copy_at < kids.find(lights[0].glows) and kids.find(lights[0].glows) < kids.find(lights[0].figures),
			"night lights: pools, then a copy of the picture, then the glows, then the figures")
		check(lights[0].figures.material is ShaderMaterial and "hint_screen_texture" in lights[0].figures.material.shader.code,
			"the figures are drawn back from the copy (the screen as it was before the glows)")
		# The night lift (the field's, then the figures') comes first, from its own copy of the tinted picture (no pools yet), so it
		# can tell their own pixels from what stands in front of them.
		var fc := kids.find(lights[0].field_copy)
		check(fc >= 0 and fc < kids.find(lights[0].field) and kids.find(lights[0].field) < kids.find(lights[0].pools)
			and kids.find(lights[0].field) < kids.find(lights[0].figure_lift) and kids.find(lights[0].figure_lift) < kids.find(lights[0].pools)
			and kids.find(lights[0].pools) < copy_at and "hint_screen_texture" in lights[0].field.material.shader.code,
			"night lights: the lift's copy, the field's lift, the figures' lift, the pools, then the copy for the walls and glows")
		check(_scene.sprite.is_in_group(lights[0].FIGURES), "the farmer is a figure the glows keep off")
	# The real lamps: a bounded few OmniLight3Ds without shadows, lit at night, all off by day.
	var lamps: Node3D = _scene.lamps
	var lr: Dictionary = g.light_data().lamps
	check(lamps != null and lamps.lights.size() == int(lr.max) and lamps.tint == _scene.tint
		and lamps.lights.all(func(l): return l is OmniLight3D and not l.shadow_enabled and (l.light_cull_mask & lamps.GROUND_LAYER) == 0),
		"the view has %d night lamps, no shadows, leaving the ground out" % int(lr.max))
	if lamps != null:
		var h: int = g.hour
		var mi: int = g.minute
		g.hour = 21
		g.minute = 0
		_scene.tint.color = g.light_color()
		lamps._process(0.0)
		var on: Array = lamps.lights.filter(func(l): return l.visible)
		var want: int = mini(_scene.world.windows.size(), int(lr.max))
		var warm: bool = on.all(func(l): return l.light_energy > 0.0 and l.light_color.r == 1.0 and l.light_color.b < l.light_color.g)
		check(on.size() == want and warm, "at 21:00 the farmhouse's windows light warm lamps (%d of %d)" % [on.size(), want])
		# The farmer in front of a lit farmhouse window takes the night lift in pass 0 (its own
		# copy shown), carrying (1, 1, 1, lift), and is drawn back in pass 4 over the glows.
		var nl: Control = lights[0] if lights.size() == 1 else null
		var fig_at: Vector3 = _scene.sprite.global_position
		var win: Dictionary = _scene.world.windows[0]
		_scene.sprite.global_position = Vector3(win.pos.x, 0.0, win.pos.z) + win.normal * 0.8
		if nl != null:
			nl._process(0.0)
			var mine: Array = nl._warm.filter(func(q): return q.tex == _scene.sprite.texture)
			# Drawn back for its lift alone (not only for standing in front of a glow).
			nl._shields.clear()
			nl._shielded.clear()
			nl._plan_warmth()
			var shield: bool = nl._shields.any(func(q): return q.tex == _scene.sprite.texture)
			check(mine.size() == 1 and mine[0].color.a > 0.01 and is_equal_approx(mine[0].color.r, 1.0)
				and nl.field_copy.visible and nl.figure_lift.visible and shield,
				"night lights: the farmer by a lit window takes the lift in pass 0 and is drawn back (%d quads)" % mine.size())
		g.hour = 12
		_scene.tint.color = g.light_color()
		lamps._process(0.0)
		if nl != null:
			nl._process(0.0)
			check(nl._warm.is_empty() and nl._field_quads.is_empty() and not nl.field_copy.visible,
				"night lights: by day nothing is lifted and the lift's copy is off")
		_scene.sprite.global_position = fig_at
		check(lamps.lights.all(func(l): return not l.visible), "at noon every lamp is off: the daytime picture is untouched")
		g.hour = h
		g.minute = mi
		_scene.tint.color = g.light_color()
		lamps._process(0.0)


## A few frames into the farm: its tall crops sway on their own clock (CropClusters.clock, not the
## shader's TIME), every picture told each frame, so NightLights' field lift can follow the sway.
func _crops_clock() -> void:
	var is_cc := func(n: Node) -> bool: return n.get_script() != null and n.get_script().resource_path.ends_with("crop_clusters.gd")
	var ccs := _scene.find_children("*", "Node3D", true, false).filter(is_cc)
	var ticking := not ccs.is_empty()
	for cc in ccs:
		ticking = ticking and cc.clock > 0.0 and cc.materials().all(func(m): return is_equal_approx(float(m.get_shader_parameter("clock")), cc.clock))
	check(ticking, "the 3D view's tall crops sway on their clock, every picture told (%d)" % ccs.size())


func _check_view() -> void:
	var g: Node = root.get_node("Game")
	check(not _scene.fade.busy() and not g.paused(), "the fade ended and let go of the pause")
	check(_entered == ["farm", "house"], "map_entered after the fade %s" % [_entered])
	check(_scene.world.get_script().resource_path.ends_with("map_world.gd") and _scene.world.map.id == "house", "the view rebuilt as the house")
	check(_farm_world_ok, "the farm has land past its fence and its house, stand, coop and barn can fade")
	check(_scene.player.position == g.maps.pos and _scene.player.facing == Vector2i.UP, "the farmer stands at the house spawn")
	check(_k("shader_warm").shown > _warm_before and _scene._warm == null and _scene.find_children("ShaderWarm", "", true, false).is_empty(),
		"shader warm: the house's kinds drawn in the fade's black (%d) and taken away before it cleared" % (_k("shader_warm").shown - _warm_before))
	check(_warm_shadows.has(true) and _warm_shadows.has(false) and not _scene.sun.shadow_enabled,
		"shader warm: drawn with the sun's shadows on and off (%s), off again in the house" % [_warm_shadows.keys()])
	var plain: Dictionary = g.sun_light(true)
	check(is_equal_approx(_scene.sun.rotation_degrees.x, -plain.elevation) and is_equal_approx(_scene.sun.rotation_degrees.y, plain.yaw)
		and _scene.sun.light_color == plain.color, "in the house the plain fixed sun (%s)" % _scene.sun.rotation_degrees)
	var events: Array = _scene.get_children().filter(func(n): return n.get_script() != null and n.get_script().resource_path.ends_with("event_player.gd"))
	check(events.size() == 1 and events[0].map_id == "house" and events[0].table.map_id == "house",
		"the event triggers follow the map")
	_upright_in_view()
	_kept_worlds(g)
	_prebuilt_worlds(g)
	_scene.free()
	check(not g.paused(), "leaving the view keeps no pause")
	g.new_game()


## Every file parses; doors lead to real maps, onto free cells; every way in has a way back.
func _map_files() -> void:
	var ids := MapManager.ids()
	for want in ["farm", "house", "town"]:
		check(want in ids, "map %s has a file" % want)
	var crops: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/crops.json"))
	var farm := FarmGrid.new(crops)
	farm.generate(RandomNumberGenerator.new())
	for id in ids:
		var r := MapManager.load_map(id)
		check(r[0] == "", "map %s loads (%s)" % [id, r[0]])
		if r[0] != "":
			continue
		var m: MapData = r[1]
		var solid := func(c: Vector2i) -> bool: return farm.is_solid(c) if m.farm else m.is_solid(c)
		# On the farm a spawn must be clear of buildings and props; the new game's loose debris is
		# random (it may fall on the greenhouse's door cell, cleared when the greenhouse is built).
		var spawn_blocked := func(c: Vector2i) -> bool:
			return (not farm.in_bounds(c) or farm.fixed_at(c) != "" or farm.under_prop(c)) if m.farm else m.is_solid(c)
		for key in m.spawns:
			check(not spawn_blocked.call(m.spawns[key][0]), "%s spawn %s is free" % [id, key])
		for door in m.doors:
			for c in door.cells:
				check(solid.call(c), "%s door %s is a solid cell (walked into, not over)" % [id, c])
			if door.to == "":
				continue
			var to := MapManager.data(door.to)
			check(to != null, "%s door leads to a known map (%s)" % [id, door.to])
			if to == null:
				continue
			var spawn: Vector2i = door.spawn
			check(to.in_bounds(spawn) and to.door_at(spawn).is_empty(), "%s -> %s spawn on the map, not on a door" % [id, door.to])
			if not to.farm:
				check(not to.is_solid(spawn), "%s -> %s spawn is free" % [id, door.to])
			var back := false
			var built_all: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/shops.json")).shops.general.builds.jobs.keys()
			for d in MapManager.load_map(door.to, built_all)[1].doors:   # a way back that a build adds counts (the greenhouse's door)
				back = back or d.to == id
			check(back, "%s -> %s has a way back" % [id, door.to])
	var fm := MapManager.data("farm")
	check(fm.farm and fm.w == FarmGrid.W and fm.h == FarmGrid.H, "farm map is the FarmGrid's size")
	check(farm.fixed_at(fm.doors[0].cells[0]) == "door", "the farm's house door is FarmGrid's door cell")
	for c in fm.gate_cells():
		check(farm.fixed_at(c) == "fence", "the gate %s is a fence cell left open" % c)
	check(MapManager.data("house").indoor and not MapManager.data("town").indoor and not fm.indoor, "only the house is indoors")
	check(MapManager.data("house").spawns.has("home"), "the house has a home spawn")
	# Broken data is refused.
	for bad in [null, {}, {"id": "x", "size": [2, 1], "legend": {"a": {"tile": "grass"}}, "ground": ["ab"], "spawns": {"start": [[0, 0], "up"]}},
			{"id": "x", "size": [1, 1], "legend": {"a": {"tile": "grass"}}, "ground": ["a"], "spawns": {}},
			{"id": "x", "size": [1, 1], "legend": {"a": {"tile": "grass"}}, "ground": ["a"], "spawns": {"start": [[0, 0], "up"]},
				"doors": [{"cells": [[0, 1]], "to": "farm"}]},
			{"id": "x", "size": [1, 1], "legend": {"a": {"tile": "grass"}}, "ground": ["a"], "spawns": {"start": [[0, 0], "up"]},
				"props": [{"kind": "pine", "cell": [1, 0]}]}]:
		check(MapData.parse(bad)[0] != "", "refused broken map %s" % str(bad).left(60))


## Cells, props and doors on the house and the village.
func _map_rules() -> void:
	var h := MapManager.data("house")
	check(h.is_solid(Vector2i(0, 0)) and h.is_solid(Vector2i(-1, 3)) and h.is_solid(Vector2i(8, 3)), "walls and off the map are solid")
	check(not h.is_solid(Vector2i(3, 3)) and h.tile(Vector2i(3, 3)) == "tatami", "tatami is walkable")
	check(h.is_solid(Vector2i(1, 2)) and h.prop_at(Vector2i(1, 2)).get("use", "") == "sleep", "the futon is solid and sleeps")
	check(h.door_at(Vector2i(4, 6)).to == "farm", "the house door goes to the farm")
	check(h.step(Vector2i(3, 3)) == "floor" and h.step(Vector2i(3, 5)) == "soil", "footsteps by floor")
	var t := MapManager.data("town")
	check(t.door_at(Vector2i(-1, 4)).to == "farm", "walking off the west edge by Ogura pond goes to the farm")
	_homes(t)
	check(t.is_solid(Vector2i(28, 10)) and t.is_solid(Vector2i(31, 10)) and not t.is_solid(Vector2i(29, 10)), "torii posts block, the path through it doesn't")
	check(t.is_solid(Vector2i(22, 27)), "the pond is solid")
	check(MapView.ground_key(t, Vector2i(20, 22)) == "ground:water:%d:jade" % (PlaceholderArt.WATER_N | PlaceholderArt.WATER_W), "pond banks, its jade water")
	# The river: down the lane off the village's south edge and back; water across the map with
	# banks only at the shores (none at the map's side edges, it flows on), rocks in the current.
	var rv := MapManager.data("river")
	var mn := MapManager.data("minamino")
	check(t.door_at(Vector2i(41, 48)).get("to", "") == "minamino" and mn.door_at(Vector2i(4, -1)).get("to", "") == "town"
		and t.door_at(Vector2i(-1, 24)).get("to", "") == "river" and rv.door_at(Vector2i(20, 4)).get("to", "") == "town" and mn.door_at(Vector2i(4, 20)).is_empty(),
		"the bridge to Minamino, the gorge path to the river upstream; Minamino has no way down to it now")
	check(not t.is_solid(Vector2i(41, 40)) and t.prop_at(Vector2i(41, 40)).get("kind", "") == "bridge" and t.tile(Vector2i(41, 30)) == "stone" and t.tile(Vector2i(41, 46)) == "path", "the street runs down to the bridge at the village's south edge")
	# The bamboo hill up the village's north lane: doors both ways, the clumps solid, the path
	# open from the foot to the lookout; no cliff along the top (2026-11-17): a band of trees there.
	var hl := MapManager.data("hill")
	var kn := MapManager.data("kaminoda")
	check(t.door_at(Vector2i(41, -1)).get("to", "") == "kaminoda" and kn.door_at(Vector2i(10, 20)).get("to", "") == "town"
		and kn.door_at(Vector2i(10, 20)).spawn == t.spawns.north[0], "the village's north lane and Kaminoda join up")
	check(kn.door_at(Vector2i(22, -1)).get("to", "") == "hill" and hl.door_at(Vector2i(19, 30)).get("to", "") == "kaminoda"
		and hl.door_at(Vector2i(19, 30)).spawn == kn.spawns.hill[0], "Kaminoda's lane north and the hill path join up")
	# Nishiki Hill (2026-11-17): cherries and maples up the slope in place of the old bamboo, a
	# small bamboo stand left at the foot (its bamboo shoots), every tree solid on grass off the path.
	var clumps := hl.props.filter(func(p): return p.kind == "bamboo")
	var at_foot := func(p) -> bool: return hl.is_solid(Vector2i(p.cell)) and hl.tile(Vector2i(p.cell)) == "grass" and int(p.cell[0]) <= 7 and int(p.cell[1]) >= 21
	check(clumps.size() >= 10 and clumps.size() <= 25 and clumps.all(at_foot), "a small bamboo stand at the hill's foot (%d clumps)" % clumps.size())
	check(hl.name == "Nishiki Hill", "the hill's name: %s" % hl.name)
	check(hl.props.filter(func(p): return p.kind == "ginkgo").size() >= 8, "Nishiki Hill has its ginkgos")
	for kind in ["sakura", "maple"]:
		var trs := hl.props.filter(func(p): return p.kind == kind)
		check(trs.size() >= 50 and trs.all(func(p): return hl.is_solid(Vector2i(p.cell)) and hl.tile(Vector2i(p.cell)) == "grass"),
			"the hill's %s trees stand solid on grass (%d)" % [kind, trs.size()])
		check(trs.filter(func(p): return p.cell[1] < 15).size() >= 10 and trs.filter(func(p): return p.cell[1] >= 15).size() >= 10,
			"the hill's %s trees all the way up, low and high" % kind)
	var seen := {hl.spawns.start[0]: true}
	var todo: Array = [hl.spawns.start[0]]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for o in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var n: Vector2i = c + o
			if hl.in_bounds(n) and not seen.has(n) and not hl.is_solid(n):
				seen[n] = true
				todo.append(n)
	check(seen.has(hl.spawns.top[0]), "the lookout can be walked to from the foot")
	var band := hl.props.filter(func(p): return p.cell[1] <= 1 and p.kind in ["sakura", "maple", "ginkgo"])
	var rock := 0
	for x in hl.w:
		for y in hl.h:
			if hl.tile(Vector2i(x, y)) in ["rock_wall", "scree"]:
				rock += 1
	check(hl.props.filter(func(p): return p.kind == "pine").is_empty(), "no pines on Nishiki Hill: cherries, maples and ginkgos")
	check(rock == 0 and band.size() >= 25, "no cliff along the top: %d rock cells, a band of %d trees" % [rock, band.size()])
	check(band.filter(func(p): return p.cell[0] >= 13 and p.cell[0] <= 26).all(func(p): return float(p.get("scale", 1.0)) <= 0.65),
		"the trees behind the lookout are small (the mountains show over them)")
	var sized := hl.props.filter(func(p): return p.kind in ["sakura", "maple", "ginkgo", "persimmon"])
	var small := sized.filter(func(p): return float(p.get("scale", 1.0)) < 0.75).size()
	var big := sized.filter(func(p): return float(p.get("scale", 1.0)) >= 0.95).size()
	check(sized.all(func(p): return p.has("scale") and float(p.scale) >= 0.5 and float(p.scale) <= 1.2) and small >= 20 and big >= 20,
		"the hill's trees of mixed sizes: %d small, %d big of %d" % [small, big, sized.size()])
	# Maples (momiji): a few on the hill, one each in Kaminoda and Sakurazaka, all on open grass
	# clear of the paths, the bamboo and every other prop.
	for spot in [["hill", 3], ["kaminoda", 1], ["sakurazaka", 1]]:
		var mm := MapManager.data(spot[0])
		var maples := mm.props.filter(func(p): return p.kind == "maple")
		check(maples.size() >= spot[1], "%s has %d maples at least" % [spot[0], spot[1]])
		for mp in maples:
			var mc := Vector2i(mp.cell)
			var crowded := mm.props.filter(func(p): return p != mp and Rect2i(Vector2i(p.cell), Vector2i(p.get("size", [1, 1]))).has_point(mc))
			check(mm.tile(mc) == "grass" and crowded.is_empty(), "%s: the maple at %s stands on free grass" % [spot[0], mc])
	# The village's outer parts: every door of each can be walked to from its way in, and every
	# house door leads to a room whose way out comes back in front of it.
	for id in ["kaminoda", "sakurazaka", "minamino"]:
		var m := MapManager.data(id)
		var reach := _walkable(m, m.spawns.start[0])
		for door in m.doors:
			var near: bool = door.cells.any(func(c: Vector2i):
				return [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT].any(func(o): return reach.has(c + o)))
			check(near, "%s: the door to %s can be walked to" % [id, door.to])
			var room := MapManager.data(door.to)
			if room.indoor:
				var out: Dictionary = room.doors[0]
				check(out.to == id and reach.has(out.spawn) and room.door_at(room.spawns.start[0] + Vector2i.DOWN) == out,
					"%s: %s's door comes back out in front of it" % [id, door.to])
	check(rv.tile(Vector2i(0, 7)) == "water" and rv.is_solid(Vector2i(10, 7)) and not rv.is_solid(rv.spawns.shore[0]), "the river is solid, the shore is not")
	check(MapView.ground_key(rv, Vector2i(0, 6)) == "ground:water:%d" % PlaceholderArt.WATER_N, "no bank at the map's edge, one at the shore")
	check(MapView.ground_key(rv, Vector2i(19, 9)) == "ground:water:%d" % PlaceholderArt.WATER_S, "the far shore's bank")
	check(rv.props.filter(func(p): return p.kind == "river_rock").all(func(p): return rv.tile(p.cell) == "water"), "the rocks stand in the water")
	# Ambient by place.
	var rules: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/sfx.json")).ambient.rules
	var outside := AmbientPicker.pick(rules, "rain", "summer", 12, "outdoor")
	var inside := AmbientPicker.pick(rules, "rain", "summer", 12, "indoor")
	check(inside.get("amb_rain", 0.0) > 0.0 and inside.amb_rain < outside.get("amb_rain", 0.0), "rain is muffled indoors")
	check(AmbientPicker.pick(rules, "sunny", "summer", 12, "indoor").is_empty(), "no cicadas indoors")
	check(AmbientPicker.pick(rules, "sunny", "summer", 12) == AmbientPicker.pick(rules, "sunny", "summer", 12, "outdoor"), "outdoor is the default place")


## The villagers' homes: doors from the village with hours, the way back out, the furniture.
func _homes(t: MapData) -> void:
	var want := {Vector2i(46, 8): "tome_house", Vector2i(37, 33): "kota_house", Vector2i(48, 28): "sayo_house"}
	for c in want:
		var d := t.door_at(c)
		check(d.get("to", "") == want[c] and d.has("hours") and d.closed != "", "the village door %s leads to %s, with hours" % [c, want[c]])
		var m := MapManager.data(want[c])
		check(m != null and m.indoor and m.door_at(m.doors[0].cells[0]).to == "town" and m.doors[0].spawn == c + Vector2i.DOWN,
			"%s is indoors and its door comes out in front of the village door" % want[c])
		check(m != null and m.spawns.has("home") and not m.is_solid(m.spawns.home[0]), "%s has a free home spot" % want[c])
	var door := t.door_at(Vector2i(46, 8))
	check(MapData.door_open(door, 7 * 60) and MapData.door_open(door, 6 * 60) and not MapData.door_open(door, 19 * 60)
		and not MapData.door_open(door, 25 * 60) and MapData.door_open({}, 25 * 60), "a home is open 6:00-19:00, a door without hours always")
	check(t.door_at(Vector2i(46, 28)).to == "store" and not t.door_at(Vector2i(46, 28)).has("hours"), "the store's own door keeps its shop hours")
	var store_house: Dictionary = t.prop_at(Vector2i(46, 27))
	check(store_house.get("side_door", -1) == 4 and store_house.cell.x + 4 == 48, "the store house draws Sayo's side door over its door cell")
	# Every prop kind on every map has a look in the flat view, and the homes build in 3D
	# without the magenta stand-in box.
	for id in MapManager.ids():
		var m := MapManager.data(id)
		for p in m.props:
			check(MapView.COLORS.has(p.kind), "map %s prop %s has a flat colour" % [id, p.kind])
	for id in ["tome_house", "kota_house", "sayo_house"]:
		var kinds := MapManager.data(id).props.map(func(p): return p.kind)
		for k in (["irori", "tokonoma", "zabuton", "andon"] if id != "sayo_house" else ["tokonoma", "low_table", "zabuton", "byobu"]):
			check(k in kinds, "%s has a %s" % [id, k])
	for bad in [["06:00"], ["20:00", "06:00"], ["6", "20:00"]]:
		check(MapData.parse({"id": "x", "size": [2, 1], "legend": {"a": {"tile": "grass"}}, "ground": ["aa"], "spawns": {"start": [[0, 0], "up"]},
			"doors": [{"cells": [[1, 0]], "to": "town", "spawn": [5, 7], "facing": "down", "hours": bad, "closed": "Shut."}]})[0] != "",
			"refused door hours %s" % [bad])
	check(MapData.parse({"id": "x", "size": [2, 1], "legend": {"a": {"tile": "grass"}}, "ground": ["aa"], "spawns": {"start": [[0, 0], "up"]},
		"doors": [{"cells": [[1, 0]], "to": "town", "spawn": [5, 7], "facing": "down", "hours": ["06:00", "20:00"]}]})[0] != "",
		"door hours without a closed message are refused")


## A path running off an edge with no door past it narrows into the grass and ends in a thicket
## (Surroundings.dead_ends; the user saw the river map's shore path run on and stop dead,
## 2026-11-20); one with a door past it runs on to the next map.
func _dead_ends(Surroundings: GDScript) -> void:
	var ways_of := func(m: MapData, built := false) -> Dictionary:
		var ways := {}
		for d in m.doors:
			if str(d.get("needs", "")) != "" and not built:
				continue   # a way not yet made (the gorge path before Kajika-yu: FarmWorld.add_surroundings)
			for c in d.cells:
				ways[Vector2i(c)] = true
		return ways
	var river := MapManager.data("river")
	var rk := func(c: Vector2i) -> String: return river.tile(c)
	var dd: Dictionary = Surroundings.dead_ends(rk, river.w, river.h, ways_of.call(river))
	var g: Dictionary = dd.grass
	var taper: int = Surroundings.TAPER
	check(not g.has(Vector2i(-1, 4)) and not g.has(Vector2i(-1, 5)), "the river's shore path: both rows just past the west edge")
	check(int(g.has(Vector2i(-3, 4))) + int(g.has(Vector2i(-3, 5))) == 1, "a few cells on, one row")
	check(g.has(Vector2i(-taper, 4)) and g.has(Vector2i(-taper, 5)) and g.has(Vector2i(-Surroundings.MARGIN, 4)), "gone by %d cells, grass to the apron's end" % taper)
	check(Surroundings.ground_key(rk, river.w, river.h, Vector2i(-taper, 4), g).begins_with("ground:grass:") and Surroundings.ground_key(rk, river.w, river.h, Vector2i(-1, 4), g).begins_with("ground:gravel:"), "its picture: gravel, then grass")
	var t: Dictionary = dd.thicket
	var ok := t.size() > 0
	for c: Vector2i in t:
		ok = ok and not river.in_bounds(c) and river.tile(Surroundings.edge_cell(c, river.w, river.h)) != "water" and Surroundings.behind_map(Vector2(c) + Vector2(0.5, 0.5), river.w, river.h)
	check(ok, "a thicket closing it (%d cells), off the map, behind it, never on the water" % t.size())
	check([3, 4, 5].all(func(y: int) -> bool: return range(-taper - 3, -taper + 3).any(func(x: int) -> bool: return t.has(Vector2i(x, y)))), "across the path's rows and beside them, where it ends")
	check(not g.has(Vector2i(river.w, 4)) and not g.has(Vector2i(river.w + 5, 5)), "the path east to the village (its door) runs on")
	check("moss" in Surroundings.TREE_KINDS and "grass" in Surroundings.TREE_KINDS, "the wood past the edges stands on moss as on grass (Kajika-yu's forest floor: without it the wood behind the pool was gone, the user saw)")
	var built: Dictionary = Surroundings.dead_ends(rk, river.w, river.h, ways_of.call(river, true)).grass
	check([4, 5].all(func(y: int) -> bool: return range(-Surroundings.MARGIN, 0).all(func(x: int) -> bool: return not built.has(Vector2i(x, y)))), "the pool built: the shore path runs on west up the gorge")
	var gorge := MapManager.data("kajika")
	var gk := func(c: Vector2i) -> String: return gorge.tile(c)
	var up: Dictionary = Surroundings.dead_ends(gk, gorge.w, gorge.h, ways_of.call(gorge)).grass
	check([4, 5].all(func(y: int) -> bool: return not up.has(Vector2i(gorge.w + 2, y)) and not up.has(Vector2i(-3, y))), "the gorge's path runs on east down to the river map and west into the clearing")
	for id in ["town", "farm", "kaminoda", "hill", "sakurazaka", "minamino", "yumachi", "kajika_yu"]:
		var m := MapManager.data(id)
		var mk := func(c: Vector2i) -> String: return m.tile(c)
		check((Surroundings.dead_ends(mk, m.w, m.h, ways_of.call(m)).grass as Dictionary).is_empty(), "%s: every path off an edge leads through a door and runs on" % id)


## The land past an outdoor map's edge (Surroundings) and buildings fading while in the
## farmer's way (Occluders), in the 3D view.
func _edges_and_fades() -> void:
	# Loaded, not named: these scripts reach the Game autoload, which a --script test only has at run time.
	var Surroundings: GDScript = load("res://scripts/world3d/surroundings.gd")
	var Occluders: GDScript = load("res://scripts/world3d/occluders.gd")
	var town := MapManager.data("town")
	var world: Node3D = load("res://scripts/world3d/map_world.gd").new()
	root.add_child(world)
	world.build(town)
	check(world.surroundings != null and world.surroundings.material != null, "the village has land past its edge")
	var kind := func(c: Vector2i) -> String: return town.tile(c)
	# The lane off the village's west edge (0, 4) runs on; grass stays grass.
	check(Surroundings.ground_key(kind, town.w, town.h, Vector2i(-5, 4)).begins_with("ground:path:"),
		"the west road runs on past the edge")
	check(Surroundings.ground_key(kind, town.w, town.h, Vector2i(3, -4)).begins_with("ground:grass:"), "grass past the north edge")
	check(Surroundings.edge_cell(Vector2i(-3, town.h + 6), town.w, town.h) == Vector2i(0, town.h - 1), "an apron cell takes the nearest edge cell")
	_dead_ends(Surroundings)
	# Pines only off the map, behind it on screen, never on the road or the near (south / east) sides.
	var pines := 0
	var margin: int = Surroundings.MARGIN
	var wrong := []
	for y in range(-margin, town.h + margin):
		for x in range(-margin, town.w + margin):
			var c := Vector2i(x, y)
			if not Surroundings.pine_at(kind, town.w, town.h, c):
				continue
			pines += 1
			if town.in_bounds(c) or (c.y >= 0 and c.x >= 0) and c.x - c.y <= town.w + 1 and c.x - c.y >= -town.h - 1 					or (c.x < 0 and absi(c.y * 2 - 9) <= 1):
				wrong.append(c)
	check(pines > 50 and wrong.is_empty(), "a wood behind the village (%d pines), none in the way %s" % [pines, wrong.slice(0, 5)])
	check(Surroundings.behind_map(Vector2(5.5, -0.5), town.w, town.h) and Surroundings.behind_map(Vector2(-0.5, 6.5), town.w, town.h)
		and not Surroundings.behind_map(Vector2(5.5, town.h + 0.5), town.w, town.h)
		and not Surroundings.behind_map(Vector2(town.w + 0.5, 6.5), town.w, town.h), "behind the map: north and west yes, south and east no")
	# Each village house is one thing that fades: behind it the farmer sees through it, in front not.
	var house: Dictionary = {}
	for p in town.props:
		if p.kind == "village_house":
			house = p
			break
	var occ: RefCounted = world.occluders
	var back := Vector3(0.634, 0.448, 0.634).normalized()
	var mid := Vector3(house.cell.x + house.size.x / 2.0, 0, 0)
	var behind := mid + Vector3(0, 0, house.cell.y - 0.5)
	var front := mid + Vector3(0, 0, house.cell.y + house.size.y + 1.5)
	var it := -1   # the house's own group
	for i in occ.count():
		var c: Vector3 = occ.box_of(i).get_center()
		if Rect2(Vector2(house.cell), Vector2(house.size)).has_point(Vector2(c.x, c.z)):
			it = i
	check(occ.count() >= 5 and it >= 0, "the village's houses and trees can fade (%d)" % occ.count())
	occ.update(behind, back, 1.0)
	check(it >= 0 and occ.fade_of(it) == Occluders.FADED, "behind a house it fades")
	occ.update(front, back, 1.0)
	check(it >= 0 and occ.fade_of(it) == 0.0, "in front of it the house is solid again")
	check(not Occluders.hides(AABB(Vector3(0, 0, 0), Vector3(4, 2.5, 3)), Vector3(2, 0, 5), back),
		"a house behind the farmer never fades")
	check(Occluders.hides(AABB(Vector3(0, 0, 0), Vector3(4, 2.5, 3)), Vector3(2, 0, -0.5), back),
		"a house in front of the farmer fades")
	# A lantern-sized thing two cells nearer the eye, beside the farmer's line of sight: in the
	# ring of ground round the feet, not over the body. It stays solid (the user saw the
	# snow-viewing lantern fade hiding nothing); a wide thing there still fades, and the lantern
	# fades when it really stands over the farmer.
	var feet := Vector3(6.5, 0, 3.5)
	var lantern := AABB(Vector3(6.0, 0, 5.0), Vector3(1.0, 1.3, 1.0))
	var wide := AABB(Vector3(5.0, 0, 5.0), Vector3(3.0, 2.0, 1.0))
	var hit := Vector3(feet.x, 0.6, feet.z) + back * 1.5
	var over := AABB(Vector3(hit.x - 0.5, 0, hit.z - 0.5), Vector3(1.0, 1.3, 1.0))
	check(not Occluders.hides(lantern, feet, back) and Occluders.hides(wide, feet, back) and Occluders.hides(over, feet, back),
		"a narrow thing (a lantern) fades only over the farmer's body, not the ground ring round them")
	_lit_windows(world, occ)
	world.free()
	var room: Node3D = load("res://scripts/world3d/map_world.gd").new()
	root.add_child(room)
	room.build(MapManager.data("house"))
	check(room.surroundings == null, "no land past a room's walls")
	room.free()


## Lit windows at night (NightLights): the village's houses list theirs (shops' doors under a
## noren stay dark), each faces the camera side and is seen from the eye unless a solid
## building stands between; a faded one lets the light through as much as it is faded.
func _lit_windows(world: Node3D, occ: RefCounted) -> void:
	var NightLights: GDScript = load("res://scripts/world3d/night_lights.gd")
	var houses := MapManager.data("town").props.filter(func(p): return p.kind == "village_house")
	var shops := houses.filter(func(p): return p.get("noren", false))
	check(world.windows.size() >= houses.size() * 2 and world.is_in_group(NightLights.GROUP),
		"the village's %d houses have lit windows (%d)" % [houses.size(), world.windows.size()])
	var facing: bool = world.windows.all(func(w): return w.normal == Vector3(0, 0, 1) or w.normal.is_equal_approx(Vector3(1, 0, 0)))
	check(facing, "every lit window faces +z or +x (the camera side)")
	var doors: Array = world.windows.filter(func(w): return w.key == "build:shoji_door")
	check(doors.size() >= houses.size() - shops.size(), "homes' doors light up, shops' doors under a noren not (%d doors)" % doors.size())
	# The layout is LitSpots', shared with the flat view's NightView.
	var spots: Dictionary = LitSpots.of_map(MapManager.data("town").props)
	var same: bool = spots.windows.size() == world.windows.size() and spots.lamps.size() == world.lamps.size()
	for i in mini(spots.windows.size(), world.windows.size()):
		var a: Dictionary = spots.windows[i]
		var b: Dictionary = world.windows[i]
		same = same and a.key == b.key and a.pos.is_equal_approx(b.pos) and a.size == b.size and a.normal.is_equal_approx(b.normal)
	for i in mini(spots.lamps.size(), world.lamps.size()):
		same = same and spots.lamps[i].pos.is_equal_approx(world.lamps[i].pos)
	check(same, "the village's lit windows and lanterns are the LitSpots layout (%d / %d)" % [world.windows.size(), world.lamps.size()])
	var eye := Vector3(0.634, 0.448, 0.634).normalized() * 25.0
	var seen := 0
	for w in world.windows:
		var cam_at: Vector3 = w.pos + eye
		var k: float = NightLights.how_seen(w, cam_at, occ)
		check(k >= 0.0 and k <= 1.0, "how_seen is 0..1")
		if k == 1.0:
			seen += 1
	check(seen >= world.windows.size() / 2, "most windows are in plain view of the eye (%d of %d)" % [seen, world.windows.size()])
	var win: Dictionary = world.windows[0]
	var away := {"key": win.key, "pos": win.pos, "size": win.size, "normal": -win.normal}
	check(NightLights.how_seen(away, win.pos + eye, occ) == 0.0, "a window turned from the eye stays dark")
	# A solid box between the window and the eye hides it; faded, it lets the light through.
	var Occluders: GDScript = load("res://scripts/world3d/occluders.gd")
	var lone := {"key": "build:shoji", "pos": Vector3(0, 1, 0), "size": Vector2(0.7, 0.5), "normal": Vector3(0, 0, 1)}
	var blocker: RefCounted = Occluders.new()
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2, 3, 1)
	box.mesh = mesh
	box.position = Vector3(0, 1.5, 3)
	box.material_override = StandardMaterial3D.new()
	blocker.add([box])
	check(NightLights.how_seen(lone, Vector3(0, 1, 20), blocker) == 0.0, "a solid house in front hides a window")
	blocker.update(Vector3(0, 0, 2), Vector3(0, 0, 1), 10.0)   # the farmer behind it: it fades
	var through: float = NightLights.how_seen(lone, Vector3(0, 1, 20), blocker)
	check(is_equal_approx(through, Occluders.FADED), "a faded house lets the window's light through (%.2f)" % through)
	check(NightLights.how_seen(lone, Vector3(20, 1, 20), blocker) == 1.0, "seen past the house's side")
	var c: Array = NightLights.corners(lone)
	check(c[0].distance_to(Vector3(-0.35, 1.25, 0)) < 0.001 and c[2].distance_to(Vector3(0.35, 0.75, 0)) < 0.001, "corners: top left to bottom right")
	box.free()
	var room: Node3D = load("res://scripts/world3d/map_world.gd").new()
	room.build(MapManager.data("house"))
	check(room.windows.is_empty() and room.lamps.is_empty(), "no lit windows inside the farmhouse (its own lamp light)")
	room.free()
	_light_pools(world, occ)
	_glow_off_figures()


## Warm pools on the ground at night (NightLights.pools_of, data/light.json "pools"): one for
## every lit window and stone lantern, none by day, as bright as the windows glow at the hour.
func _light_pools(world: Node3D, occ: RefCounted) -> void:
	var NightLights: GDScript = load("res://scripts/world3d/night_lights.gd")
	var game_script: GDScript = load("res://scripts/autoload/game.gd")
	var light: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/light.json"))
	var pr: Dictionary = light.pools
	var lanterns := MapManager.data("town").props.filter(func(p): return p.kind == "stone_lantern")
	check(lanterns.size() > 0 and world.lamps.size() == lanterns.size() and world.is_in_group(NightLights.GROUP),
		"the village's %d stone lanterns burn at night (%d)" % [lanterns.size(), world.lamps.size()])
	var full: Array = NightLights.pools_of(world, 1.0, pr)
	check(full.size() == world.windows.size() + world.lamps.size(), "a pool for every lit window and lantern (%d)" % full.size())
	check(full.all(func(p): return p.strength > 0.0 and absf(p.center.y) < 0.05), "every pool lies on the ground, lit")
	check(NightLights.pools_of(world, 0.0, pr).is_empty(), "no pools while the windows are dark")
	# A window's pool lies in front of its wall, against it; a lantern's round its foot.
	var win: Dictionary = world.windows[0]
	var wp: Dictionary = full[0]
	var near: float = (wp.center - wp.out - Vector3(win.pos.x, 0.02, win.pos.z)).length()
	check(wp.out.dot(win.normal) > 0.0 and near < 0.01, "a window's pool starts at its wall and lies out in front")
	var lp: Dictionary = full[world.windows.size()]
	var foot: Vector3 = world.lamps[0].pos
	check(Vector2(lp.center.x - foot.x, lp.center.z - foot.z).length() < 0.01 and is_equal_approx(lp.across.length(), lp.out.length()),
		"a lantern's pool is a circle round its foot")
	var c: Array = NightLights.pool_corners(wp)
	check(c.size() == 4 and c.all(func(v): return absf(v.y - 0.02) < 0.001), "a pool's corners lie on the ground")
	# A quad with a corner just in front of the eye's plane (the ground under and behind the eye) is
	# not drawn: it would project huge and smear its soft round warm over the whole screen.
	var pcam := Camera3D.new()
	root.add_child(pcam)
	pcam.look_at_from_position(Vector3(0, 6, 10), Vector3.ZERO)
	var ahead := -pcam.global_basis.z
	var far_q: Array[Vector3] = [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]
	var shown: PackedVector2Array = NightLights._project(far_q, pcam)
	var grazing: Array[Vector3] = far_q.duplicate()
	grazing[3] = pcam.global_position + ahead * (NightLights.MIN_DEPTH * 0.5) + pcam.global_basis.x * 4.0
	check(shown.size() == 4 and NightLights._project(grazing, pcam).is_empty(),
		"a quad in plain view projects; one with a corner nearer the eye than %.1f is left out" % NightLights.MIN_DEPTH)
	pcam.free()
	# They follow the windows' schedule: the same dusk / dawn rise and lit hours.
	var rules: Dictionary = light.windows
	var base: Array = full.map(func(p): return p.strength)
	for m in [12 * 60, 17 * 60, 18 * 60 + 30, 19 * 60, 21 * 60, 23 * 60 + 50, 60, 2 * 60, 5 * 60 + 30, 6 * 60 + 40]:
		var glow: float = game_script.window_glow(game_script.sky_at(m, light.sky), m, rules)
		var ps: Array = NightLights.pools_of(world, glow, pr)
		var same := ps.size() == (0 if glow <= 0.0 else base.size())
		for i in ps.size():
			same = same and is_equal_approx(ps[i].strength, base[i] * glow)
		check(same, "the pools at %02d:%02d follow the windows' glow (%.2f)" % [m / 60, m % 60, glow])
	check(game_script.window_glow(game_script.sky_at(720, light.sky), 720, rules) == 0.0
		and game_script.window_glow(game_script.sky_at(1260, light.sky), 1260, rules) == 1.0
		and game_script.window_glow(game_script.sky_at(120, light.sky), 120, rules) == 0.0,
		"pools: off at noon and at 2:00, full at 21:00")
	# A pool behind a solid building is not drawn; its own house never hides it.
	var eye := Vector3(0.634, 0.448, 0.634).normalized() * 25.0
	var seen := 0
	for p in full:
		var k: float = NightLights.ground_seen(p.center, p.own, p.center + eye, occ)
		if k == 1.0:
			seen += 1
	# A third, not a half, since the village is a close-built street (2026-11-14): more houses stand in front of others.
	check(seen >= full.size() / 3, "many pools are in plain view of the eye (%d of %d)" % [seen, full.size()])
	var Occluders: GDScript = load("res://scripts/world3d/occluders.gd")
	var blocker: RefCounted = Occluders.new()
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2, 3, 1)
	box.mesh = mesh
	box.position = Vector3(0, 1.5, 3)
	box.material_override = StandardMaterial3D.new()
	blocker.add([box])
	check(NightLights.ground_seen(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(0, 1, 20), blocker) == 0.0, "a house in front hides a pool")
	check(NightLights.ground_seen(Vector3(0, 0, 1), Vector3(0, 1, 3), Vector3(0, 1, 20), blocker) == 1.0, "the house that casts a pool never hides it")
	box.free()
	_wall_wash(world)
	_finish_wash(world)
	_lamp_wash(world)
	_night_lamps(world)


## The warm wash on the pale walls round the lit windows (NightLights.wall_wash, data/light.json
## "pools" → "wall"), drawn over the tint since the tint caps the real lamps on white plaster:
## pieces on the window's wall plane round (not over) the pane, from the ground to over the
## window, `reach` either side, the falloff's middle at the window; as bright as the windows
## glow; a door brighter; kept to pale pixels by its shader, in its own pass between the copy
## and the glows.
func _wall_wash(world: Node3D) -> void:
	var NightLights: GDScript = load("res://scripts/world3d/night_lights.gd")
	var light: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/light.json"))
	var wr: Dictionary = light.pools.get("wall", {})
	check(not wr.is_empty() and float(wr.get("strength", 0)) > 0.0 and float(wr.reach) > 0.0
		and float(wr.pale_from) < float(wr.pale_full), "data/light.json pools.wall: a strength, a reach, pale_from under pale_full")
	var reach := float(wr.get("reach", 1.0))
	var on_plane := true
	var no_pane := true
	var spans := true
	var centred := true
	var lit := true
	for win in world.windows:
		var wash: Dictionary = NightLights.wall_wash(win, 1.0, wr)
		lit = lit and wash.strength > 0.0 and wash.pieces.size() >= 3
		var right: Vector3 = Vector3.UP.cross(win.normal).normalized()
		var half: Vector2 = win.size / 2.0
		var lo := INF
		var hi := -INF
		var top := -INF
		var foot := INF
		for piece in wash.pieces:
			var cs: Array = piece.corners
			var bb := Rect2()
			for i in 4:
				var d: Vector3 = cs[i] - win.pos
				on_plane = on_plane and absf(d.dot(win.normal)) < 0.0001
				var x := d.dot(right)
				lo = minf(lo, x)
				hi = maxf(hi, x)
				top = maxf(top, cs[i].y)
				foot = minf(foot, cs[i].y)
				var p := Vector2(x, cs[i].y)
				bb = Rect2(p, Vector2.ZERO) if i == 0 else bb.expand(p)
				# The uv is the point's offset from the window's middle in reaches (y down).
				centred = centred and piece.uvs[i].is_equal_approx(Vector2(x, win.pos.y - cs[i].y) / reach)
			var pane := Rect2(-half.x, win.pos.y - half.y, win.size.x, win.size.y)
			no_pane = no_pane and bb.intersection(pane).get_area() < 0.0001
		spans = spans and is_equal_approx(lo, -reach) and is_equal_approx(hi, reach) and foot <= 0.0 \
			and top > win.pos.y + half.y
	check(lit, "every lit window washes its wall (in three or four pieces)")
	check(on_plane, "the wash lies on the window's wall plane")
	check(no_pane, "the wash keeps off the pane itself")
	check(spans, "the wash runs `reach` either side, from the ground to over the window")
	check(centred, "the wash's falloff is centred on the window")
	var win: Dictionary = world.windows[0]
	var full: float = NightLights.wall_wash(win, 1.0, wr).strength
	check(NightLights.wall_wash(win, 0.0, wr).strength == 0.0 and is_equal_approx(NightLights.wall_wash(win, 0.5, wr).strength, full * 0.5),
		"the wash follows the windows' glow (none by day)")
	var small := {"key": "build:shoji", "pos": Vector3(0, 1, 0), "size": Vector2(0.7, 0.5), "normal": Vector3(0, 0, 1)}
	var door := {"key": "build:shoji_door", "pos": Vector3(0, 0.55, 0), "size": Vector2(0.8, 1.1), "normal": Vector3(0, 0, 1)}
	check(NightLights.wall_wash(door, 1.0, wr).strength > NightLights.wall_wash(small, 1.0, wr).strength, "a door washes its wall brighter than a window")
	check(NightLights.wall_wash(door, 1.0, wr).pieces.size() == 3, "a door down to the ground: no piece under it")
	# Its pass: after the copy, before the glows, its shader keeping it to the pale pixels.
	var nl: Control = NightLights.new()
	root.add_child(nl)
	var order: bool = nl.copy.get_index() < nl.washes.get_index() and nl.washes.get_index() < nl.glows.get_index() \
		and nl.glows.get_index() < nl.figures.get_index()
	check(order, "the wash is drawn after the copy and before the glows and the figures")
	var code: String = (nl.washes.material as ShaderMaterial).shader.code
	check("hint_screen_texture" in code and "blend_add" in code and "pale" in code and "tint" in code,
		"the wash's shader adds light only where the copy is pale for the tint")
	# The pale mask splits the walls: white plaster's picture over pale_full, the dark boards'
	# under pale_from (the night sun and sky light keep a lit face near its picture).
	var blue := func(key: String) -> float:
		var img: Image = PlaceholderArt.tex(key).get_image()
		var sum := 0.0
		for y in img.get_height():
			for x in img.get_width():
				sum += img.get_pixel(x, y).b
		return sum / (img.get_width() * img.get_height())
	var plaster: float = blue.call("build:plaster")
	var board: float = blue.call("build:board")
	check(plaster > float(wr.pale_full) and board < float(wr.pale_from),
		"plaster (%.2f) takes the wash, dark boards (%.2f) do not" % [plaster, board])
	nl.free()


## The stone lanterns' wash on the house walls they stand in front of (NightLights.lamp_walls /
## lamp_wash / lamp_washes, data/light.json "pools" → "wall" → "lamp"): smaller and weaker than a
## window's, of the wall's own material, fading with the distance to nothing at `out`, on the
## wall plane within its ends (and the finish's bands, off the posts), round the panes, never
## behind the wall, through another building or by day.
func _lamp_wash(world: Node3D) -> void:
	var NightLights: GDScript = load("res://scripts/world3d/night_lights.gd")
	var light: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/light.json"))
	var wr: Dictionary = light.pools.wall
	var lr: Dictionary = wr.get("lamp", {})
	check(not lr.is_empty() and float(lr.share) > 0.0 and float(lr.share) < 1.0 and float(lr.reach) > 0.0
		and float(lr.reach) < float(wr.reach) and float(lr.out) > 0.0,
		"data/light.json pools.wall.lamp: a share under 1, a reach under the window's, an out")
	var reach := float(lr.reach)
	# The walls: every window's pane on exactly one, every village window with its wall's ends.
	var walls: Array = NightLights.lamp_walls(world.windows)
	var panes := 0
	for wall in walls:
		panes += wall.panes.size()
	check(walls.size() > 0 and walls.size() < world.windows.size() and panes == world.windows.size()
		and world.windows.all(func(w): return w.has("span")),
		"the lit windows stand on %d walls (%d panes), each knowing its ends" % [walls.size(), panes])
	var washes: Array = NightLights.lamp_washes(world.windows, world.lamps, 1.0, wr, world.occluders)
	var kinds := {}
	for lw in washes:
		kinds[lw.finish] = int(kinds.get(lw.finish, 0)) + 1
	check(kinds.get("", 0) >= 1 and kinds.get("earth", 0) >= 1,
		"the lanterns by the clinic's plaster and Tome's earthen wall wash them (%s)" % [kinds])
	# The shrine's lanterns stand in no wall's light.
	var far: Array = world.lamps.filter(func(l): return Vector2(l.pos.x, l.pos.z).distance_to(Vector2(30.0, 8.5)) < 3.0)
	check(far.size() == 2 and NightLights.lamp_washes(world.windows, far, 1.0, wr, world.occluders).is_empty(),
		"the shrine's lanterns, far from any wall, wash none")
	var on_wall := true
	var within := true
	var bands_ok := true
	var no_pane := true
	var weaker := true
	var centred := true
	for l in world.lamps:
		for wall in walls:
			var lw: Dictionary = NightLights.lamp_wash(l, wall, 1.0, wr)
			if lw.strength <= 0.0:
				continue
			var ca: float = l.pos.dot(wall.right)
			var base := float(wr.strength) if wall.finish == "" else float(wr.finishes[wall.finish].strength)
			# A window's wash of the material is `base` at the least (a door's more).
			weaker = weaker and lw.strength <= base * float(lr.share) + 0.0001 and lw.strength < base
			for piece in lw.pieces:
				var bb := Rect2()
				for i in 4:
					var c: Vector3 = piece.corners[i]
					on_wall = on_wall and absf(c.dot(wall.normal) - wall.plane) < 0.0001
					var p := Vector2(c.dot(wall.right), c.y)
					bb = Rect2(p, Vector2.ZERO) if i == 0 else bb.expand(p)
					within = within and p.x >= wall.span.x - 0.0001 and p.x <= wall.span.y + 0.0001 and p.y >= -0.0001 \
						and absf(p.x - ca) <= reach + 0.0001 and absf(p.y - l.pos.y) <= reach + 0.0001
					centred = centred and piece.uvs[i].is_equal_approx(Vector2(p.x - ca, l.pos.y - p.y) / reach)
				if wall.finish != "":
					bands_ok = bands_ok and wall.bands.any(func(b: Vector2): return bb.position.y >= b.x - 0.0001 and bb.end.y <= b.y + 0.0001)
					for post: Vector2 in wall.posts:
						bands_ok = bands_ok and (bb.end.x <= post.x + 0.0001 or bb.position.x >= post.y - 0.0001)
				for pane: Array in wall.panes:
					no_pane = no_pane and bb.intersection(Rect2(pane[0], pane[2], pane[1] - pane[0], pane[3] - pane[2])).get_area() < 0.0001
	check(on_wall, "a lantern's wash lies on its wall's plane")
	check(within, "it keeps within the wall's ends, above the ground, `reach` round the fire box")
	check(centred, "its falloff is centred on the point of the wall square to the fire box")
	check(bands_ok, "on earthen and board walls it keeps to the finish's heights and off the posts")
	check(no_pane, "it keeps off the panes")
	check(weaker, "a lantern washes its wall more faintly than a window would")
	# A plain test wall: the falloff with distance, behind it, by day, a building between.
	var wall: Dictionary = {"normal": Vector3(0, 0, 1), "right": Vector3(1, 0, 0), "plane": 2.0, "span": Vector2(-3, 3),
		"finish": "", "bands": [Vector2(-INF, INF)], "posts": [], "panes": [[0.5, 1.2, 0.8, 1.3]]}
	var at := func(d: float) -> Dictionary: return {"pos": Vector3(0, 0.86, 2.0 + d)}
	var near: float = NightLights.lamp_wash(at.call(0.3), wall, 1.0, wr).strength
	var mid: float = NightLights.lamp_wash(at.call(0.9), wall, 1.0, wr).strength
	check(near > mid and mid > 0.0 and is_equal_approx(near, float(wr.strength) * float(lr.share) * (1.0 - 0.3 / float(lr.out))),
		"the wash fades with the lantern's distance from the wall (%.3f near, %.3f further)" % [near, mid])
	check(NightLights.lamp_wash(at.call(float(lr.out) + 0.01), wall, 1.0, wr).pieces.is_empty()
		and NightLights.lamp_wash(at.call(-0.4), wall, 1.0, wr).pieces.is_empty(),
		"none from `out` cells away or behind the wall")
	check(NightLights.lamp_wash(at.call(0.3), wall, 0.0, wr).strength == 0.0
		and is_equal_approx(NightLights.lamp_wash(at.call(0.3), wall, 0.5, wr).strength, near * 0.5),
		"it follows the lights' glow (none by day)")
	check(NightLights.lamp_wash({"pos": Vector3(3.0 + reach + 0.1, 0.86, 2.5)}, wall, 1.0, wr).pieces.is_empty(),
		"none from a lantern past the wall's end")
	var odd: Dictionary = wall.duplicate()
	odd.finish = "glass"
	check(NightLights.lamp_wash(at.call(0.3), odd, 1.0, wr).pieces.is_empty(), "a finish without rules gets none")
	var win := {"key": "build:shoji", "pos": Vector3(0.85, 1.05, 2.0), "size": Vector2(0.7, 0.5), "normal": Vector3(0, 0, 1),
		"span": Vector2(-3.85, 2.15)}
	var lamp := {"pos": Vector3(0, 0.86, 2.6)}
	var Occluders: GDScript = load("res://scripts/world3d/occluders.gd")
	var occ: RefCounted = Occluders.new()
	check(NightLights.lamp_washes([win], [lamp], 1.0, wr, occ).size() == 1, "a lantern in the open washes the wall")
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(2, 2, 0.2)
	box.mesh = mesh
	box.position = Vector3(0, 1.0, 2.3)
	box.material_override = StandardMaterial3D.new()
	occ.add([box])
	check(NightLights.lamp_washes([win], [lamp], 1.0, wr, occ).is_empty(), "a building between the lantern and the wall stops its wash")
	box.free()


## The earthen and charred board walls' own warm light at night (NightLights.finish_wash,
## data/light.json "pools" → "wall" → "finishes"): the timber and yakisugi houses dress their
## windows (LitSpots.wall_look); the pieces stay inside the plain wash, on the material's heights,
## within the wall and off the posts and the pane; earth a soft glow, boards a fainter, greyer
## sheen; in its own pass with the pale wash, its shader keeping it to warm, not pale pixels.
func _finish_wash(world: Node3D) -> void:
	var NightLights: GDScript = load("res://scripts/world3d/night_lights.gd")
	var light: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/light.json"))
	var wr: Dictionary = light.pools.wall
	var fr: Dictionary = wr.get("finishes", {})
	check(fr.has("earth") and fr.has("board") and float(fr.earth.strength) > 0.0 and float(fr.board.strength) > 0.0
		and float(wr.warm_from) < float(wr.warm_full), "data/light.json pools.wall: earth and board finishes, warm_from under warm_full")
	var earth := Color(str(fr.earth.color))
	var board := Color(str(fr.board.color))
	check(float(fr.board.strength) < float(fr.earth.strength) and board.s < earth.s,
		"the boards take a fainter, greyer sheen than the earthen wall (%.2f / %.2f, saturation %.2f / %.2f)"
		% [float(fr.board.strength), float(fr.earth.strength), board.s, earth.s])
	# Which windows are dressed: the town's timber and yakisugi houses, not the plaster ones.
	var kinds := {}
	var plain := 0
	for w in world.windows:
		if w.has("finish"):
			kinds[w.finish] = int(kinds.get(w.finish, 0)) + 1
		elif NightLights.finish_wash(w, 1.0, wr).pieces.is_empty():
			plain += 1
	check(kinds.get("earth", 0) > 0 and kinds.get("board", 0) > 0 and plain > 0 and plain + kinds.earth + kinds.board == world.windows.size(),
		"timber and yakisugi houses' windows dressed, plaster ones get no finish wash (%s, %d plain)" % [kinds, plain])
	var reach := float(wr.reach)
	var inside := true
	var on_band := true
	var off_posts := true
	var no_pane := true
	var lit := true
	for win in world.windows.filter(func(w): return w.has("finish")):
		var own: Dictionary = NightLights.finish_wash(win, 1.0, wr)
		lit = lit and own.strength > 0.0 and not own.pieces.is_empty()
		var right: Vector3 = Vector3.UP.cross(win.normal).normalized()
		var half: Vector2 = win.size / 2.0
		var pane := Rect2(-half.x, win.pos.y - half.y, win.size.x, win.size.y)
		for piece in own.pieces:
			var bb := Rect2()
			for i in 4:
				var d: Vector3 = piece.corners[i] - win.pos
				var p := Vector2(d.dot(right), piece.corners[i].y)
				bb = Rect2(p, Vector2.ZERO) if i == 0 else bb.expand(p)
				inside = inside and absf(d.dot(win.normal)) < 0.0001 and absf(p.x) <= reach + 0.0001 \
					and p.x >= win.span.x - 0.0001 and p.x <= win.span.y + 0.0001 \
					and piece.uvs[i].is_equal_approx(Vector2(p.x, win.pos.y - p.y) / reach)
			on_band = on_band and win.bands.any(func(b: Vector2): return bb.position.y >= b.x - 0.0001 and bb.end.y <= b.y + 0.0001)
			for post: Vector2 in win.posts:
				off_posts = off_posts and (bb.end.x <= post.x + 0.0001 or bb.position.x >= post.y - 0.0001)
			no_pane = no_pane and bb.intersection(pane).get_area() < 0.0001
	check(lit, "every dressed window lights its own wall")
	check(inside, "the finish wash lies on the wall plane, within reach and the wall's ends, centred on the window")
	check(on_band, "the finish wash keeps to the material's heights")
	check(off_posts, "the finish wash keeps off the front posts")
	check(no_pane, "the finish wash keeps off the pane")
	# The heights clear the timber: the skirt, the rails and the front beam.
	var top := LitSpots.VILLAGE_WALL
	var rail_ok := true
	for b: Vector2 in LitSpots.wall_look("timber", 0.0, top).bands:
		rail_ok = rail_ok and b.x >= LitSpots.TIMBER_SKIRT - 0.0001 and (b.y <= LitSpots.TIMBER_RAIL - LitSpots.RAIL / 2 + 0.0001
			or b.x >= LitSpots.TIMBER_RAIL + LitSpots.RAIL / 2 - 0.0001) and b.y <= top - LitSpots.RAIL + 0.0001
	for b: Vector2 in LitSpots.wall_look("yakisugi", 0.0, top).bands:
		rail_ok = rail_ok and b.y <= top - LitSpots.YAKISUGI_BAND - LitSpots.RAIL / 2 + 0.0001
	check(rail_ok and LitSpots.wall_look("plaster", 0.0, top).is_empty() and LitSpots.wall_look("upper_yakisugi", 1.3, 2.9).is_empty(),
		"the bands clear the skirt, rails and beam; plaster walls have no finish")
	# A timber house's posts: one at every cell's edge, cut from its wash.
	var r := Rect2(10, 4, 5, 3)
	var spots: Array = LitSpots.village_house(r, 2, false, -1, 1, "timber")
	var door: Dictionary = spots[0]
	var cut := true
	for x in [10.1, 11.0, 12.0, 13.0, 14.0, 14.9]:
		cut = cut and door.posts.any(func(p: Vector2): return x - door.pos.x > p.x and x - door.pos.x < p.y)
	check(cut and door.finish == "earth", "a timber house's door: posts cut at the corners and every cell's edge")
	var win: Dictionary = spots[1]
	var full: float = NightLights.finish_wash(win, 1.0, wr).strength
	check(NightLights.finish_wash(win, 0.0, wr).strength == 0.0 and is_equal_approx(NightLights.finish_wash(win, 0.5, wr).strength, full * 0.5)
		and NightLights.finish_wash(door, 1.0, wr).strength > full, "the finish wash follows the glow; a door brighter")
	# Its pass: with the pale wash, between the copy and the glows.
	var nl: Control = NightLights.new()
	root.add_child(nl)
	check(nl.copy.get_index() < nl.finishes.get_index() and nl.finishes.get_index() < nl.glows.get_index(),
		"the finish wash is drawn after the copy and before the glows")
	var code: String = (nl.finishes.material as ShaderMaterial).shader.code
	check("hint_screen_texture" in code and "blend_add" in code and "warm" in code and "pale" in code,
		"the finish wash's shader reads the copy for warm, not pale pixels")
	nl.free()
	# The shader's mask on the pictures (as if lit white): earthen plaster takes it, white
	# plaster (its own wash) and the blue roof tiles do not, the boards some.
	var weight := func(key: String) -> float:
		var img: Image = PlaceholderArt.tex(key).get_image()
		var sum := 0.0
		for y in img.get_height():
			for x in img.get_width():
				var c := img.get_pixel(x, y)
				sum += smoothstep(float(wr.warm_from), float(wr.warm_full), c.r - maxf(c.g, c.b)) \
					* (1.0 - smoothstep(float(wr.pale_from), float(wr.pale_full), c.b))
		return sum / (img.get_width() * img.get_height())
	var w_earth: float = weight.call("build:tsuchi")
	var w_plaster: float = weight.call("build:plaster")
	var w_roof: float = weight.call("build:kawara")
	var w_board: float = weight.call("build:board")
	check(w_earth > 0.8 and w_plaster < 0.01 and w_roof < 0.01 and w_board > 0.1,
		"the mask: earth %.2f, boards %.2f take it, plaster %.2f and roof tiles %.2f not" % [w_earth, w_board, w_plaster, w_roof])


## Real warm lights at night (NightLamps, data/light.json "lamps"): one for every lit window and
## lantern while they glow, none by day, the nearest few kept with the farthest faded, the colour
## divided by the tint, and the ground, water and grass left to the drawn pools.
func _night_lamps(world: Node3D) -> void:
	var NightLamps: GDScript = load("res://scripts/world3d/night_lamps.gd")
	var light: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/light.json"))
	var lr: Dictionary = light.lamps
	var all: Array = NightLamps.spots_of([world], [], 1.0, 0.0, lr)
	check(all.size() == world.windows.size() + world.lamps.size(), "a lamp for every lit window and lantern (%d)" % all.size())
	check(NightLamps.spots_of([world], [], 0.0, 0.0, lr).is_empty(), "no lamps while the windows are dark (by day)")
	var win: Dictionary = world.windows[0]
	check(all[0].pos.is_equal_approx(win.pos + win.normal * float(lr.out)) and is_equal_approx(all[0].energy, float(lr.window)),
		"a window's lamp hangs %.2f in front of its pane, as bright as lamps.window" % float(lr.out))
	var lamp: Dictionary = all[world.windows.size()]
	var fire: Vector3 = world.lamps[0].pos
	check(lamp.pos.distance_to(fire) < float(lr.lamp_out) + 0.001 and lamp.pos.x > fire.x and lamp.pos.z > fire.z
		and is_equal_approx(lamp.energy, float(lr.lamp)), "a stone lantern's lamp sits by its fire box, toward the camera")
	var half: Array = NightLamps.spots_of([world], [], 0.5, 0.0, lr)
	check(half.size() == all.size() and is_equal_approx(half[0].energy, all[0].energy * 0.5), "the lamps dim with the windows' glow")
	# The nearest few, nearest first; the last one kept fades out before it is dropped.
	var row: Array = []
	for i in 12:
		row.append({"pos": Vector3(i, 1, 0), "energy": 1.0})
	var picked: Array = NightLamps.nearest(row, Vector3(0, 0, 0), 8, 1.5)
	var order := picked.size() <= 8
	for i in range(1, picked.size()):
		order = order and picked[i].pos.x > picked[i - 1].pos.x
	check(order and picked.size() == 8 and picked[0].energy == 1.0, "at most 8 lamps, nearest first (%d)" % picked.size())
	check(is_equal_approx(picked[7].energy, 1.0 / 1.5) and picked[6].energy == 1.0, "the farthest kept fades as it nears the cut (%.2f)" % picked[7].energy)
	var even: Array = NightLamps.nearest(row, Vector3(7.5, 0, 0), 7, 1.5)   # x 4 and 11 as near: the 7th sits at the cut
	check(even.size() == 6 and even.all(func(s): return s.pos.x != 11.0 and s.pos.x != 4.0), "a lamp right at the cut is faded out, not kept (%d)" % even.size())
	check(NightLamps.nearest(row.slice(0, 5), Vector3.ZERO, 8, 1.5).size() == 5, "fewer spots than lamps: all of them, full")
	check(NightLamps.nearest(row, Vector3(11, 0, 0), 8, 1.5)[0].pos.x == 11.0, "the nearest the middle of the view come first")
	# The tint multiplies the picture afterwards: the light's colour is warm / tint, so it lands as warm.
	var night: Color = Color(str(light.sky[0][1]))
	var warm := Color(str(lr.color))
	var t: Dictionary = NightLamps.color_through(warm, night, float(lr.boost))
	var lands := Color(t.color.r * t.energy * night.r, t.color.g * t.energy * night.g, t.color.b * t.energy * night.b)
	check(maxf(t.color.r, maxf(t.color.g, t.color.b)) == 1.0 and t.energy > 1.0 and lands.is_equal_approx(warm),
		"through the night blue the lamps land warm %s (colour %s x %.2f)" % [lands, t.color, t.energy])
	var day: Dictionary = NightLamps.color_through(warm, Color.WHITE, float(lr.boost))
	check(day.color.is_equal_approx(warm) and is_equal_approx(day.energy, 1.0), "under no tint the colour is its own")
	check(NightLamps.color_through(warm, Color(0.01, 0.01, 0.01), float(lr.boost)).energy == float(lr.boost), "a near-black tint is held at the boost")
	check(int(lr.max) <= 8 and int(lr.max) > 0, "a bounded number of lamps (%d)" % int(lr.max))
	# The ground, the water and the grass are on GROUND_LAYER, which the lamps leave out.
	var is_ground := func(n: Node) -> bool:
		var m: Material = n.material_override
		if m is ShaderMaterial and "uniform sampler2D ground" in str((m as ShaderMaterial).shader.code):
			return true
		return n.get_script() != null and n.get_script().resource_path.get_file() in ["water_surface.gd", "grass_tufts.gd"]
	var grounds: Array = world.find_children("*", "GeometryInstance3D", true, false).filter(is_ground)
	var plain_ground: Array = world.find_children("*", "MeshInstance3D", true, false).filter(func(n): return n.mesh != null and (n.mesh.get_class() == "PlaneMesh" or n.has_meta("ground")))   # not a QuadMesh picture
	var lit: Array = (grounds + plain_ground).filter(func(n): return n.layers != NightLamps.GROUND_LAYER or (n.layers & NightLamps.LIT_MASK) != 0)
	check(not grounds.is_empty() and not plain_ground.is_empty() and lit.is_empty(),
		"the ground, water and grass are left out of the lamps (%d lit as the ground; still lit: %s)" % [grounds.size() + plain_ground.size(),
		lit.map(func(n): return "%s %s" % [n.get_class(), n.get_script().resource_path.get_file() if n.get_script() else ""])])


## The glow keeps off figures in front of it (NightLights.shielded, sprite_corners, hidden).
func _glow_off_figures() -> void:
	var NightLights: GDScript = load("res://scripts/world3d/night_lights.gd")
	var lit := [{"rect": Rect2(100, 50, 40, 30), "pos": Vector3(4, 1.1, 3.6), "normal": Vector3(0, 0, 1)}]
	check(NightLights.shielded(Rect2(110, 40, 16, 30), Vector3(4, 0, 4.5), lit), "a figure in front of a window and over its glow: kept off")
	check(not NightLights.shielded(Rect2(110, 40, 16, 30), Vector3(4, 0, 2.5), lit), "a figure behind the window's wall is not (nothing to show)")
	check(not NightLights.shielded(Rect2(200, 40, 16, 30), Vector3(4, 0, 4.5), lit), "a figure away from the glow on screen is left alone")
	var side := [{"rect": Rect2(100, 50, 40, 30), "pos": Vector3(7, 1.1, 2), "normal": Vector3(1, 0, 0)}]
	check(NightLights.shielded(Rect2(110, 40, 16, 30), Vector3(8, 0, 2), side) and not NightLights.shielded(Rect2(110, 40, 16, 30), Vector3(6, 0, 2), side),
		"a side window: in front means out past its wall")
	var lamp := [{"rect": Rect2(100, 50, 40, 30), "pos": Vector3(5, 0.86, 5), "normal": Vector3(0.7, 0, 0.7)}]
	check(NightLights.shielded(Rect2(110, 40, 16, 30), Vector3(6, 0, 6), lamp) and not NightLights.shielded(Rect2(110, 40, 16, 30), Vector3(4, 0, 4), lamp),
		"a lantern's glow keeps off a figure nearer the eye, not one behind it")
	var fw: GDScript = load("res://scripts/world3d/farm_world.gd")
	var art: GDScript = load("res://scripts/art/placeholder_art.gd")
	var s: Sprite3D = fw.make_sprite(art.tex("item:turnip"))
	var h: float = s.texture.get_height() * fw.PX
	var hw: float = s.texture.get_width() * fw.PX / 2.0
	var root3 := Node3D.new()
	root.add_child(root3)
	root3.add_child(s)
	s.position = Vector3(2, 0, 3)
	var c: Array = NightLights.sprite_corners(s, Basis.IDENTITY)
	check(c[0].distance_to(Vector3(2 - hw, h, 3)) < 0.001 and c[2].distance_to(Vector3(2 + hw, 0, 3)) < 0.001,
		"a figure's quad: feet on the ground, top left to bottom right")
	var Occluders: GDScript = load("res://scripts/world3d/occluders.gd")
	var occ: RefCounted = Occluders.new()
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(4, 3, 2)
	box.mesh = mesh
	box.position = Vector3(2, 1.5, 6)
	box.material_override = StandardMaterial3D.new()
	occ.add([box])
	check(NightLights.hidden(Vector3(2, 0.5, 3), Vector3(2, 5, 25), occ), "a figure behind a solid house is hidden (no glow kept off it)")
	check(not NightLights.hidden(Vector3(2, 0.5, 9), Vector3(2, 5, 25), occ), "one in front of it is not")
	occ.update(Vector3(2, 0, 3), Vector3(0, 0.45, 1).normalized(), 10.0)
	check(not NightLights.hidden(Vector3(2, 0.5, 3), Vector3(2, 5, 25), occ), "behind a house faded see-through it shows again")
	box.free()
	root3.free()


## Winter snow off the farm: outdoor maps hold it by tile kind (paths a little less, water
## none) and on their roofs, in both views; rooms and the mine floors stay bare.
func _map_snow() -> void:
	var rules: Dictionary = root.get_node("Game").snow_rules
	var town := MapManager.data("town")
	var k := SnowLayer.MASK_PER_CELL
	var grass := SnowLayer.map_hold(town, Vector2i(0, 0), rules)
	var path := SnowLayer.map_hold(town, Vector2i(0, 4), rules)
	var gravel := SnowLayer.map_hold(town, Vector2i(29, 9), rules)
	var pond := SnowLayer.map_hold(town, Vector2i(22, 27), rules)
	check(grass == 1.0 and path < grass and gravel < grass and gravel > 0.0 and pond == 0.0,
		"village snow: grass %s, path %s, gravel %s, pond %s" % [grass, path, gravel, pond])
	for kind in ["gravel", "scree", "rock_wall"]:
		check(rules.ground.has(kind), "snow hold for %s ground" % kind)
	for id in ["town", "river", "mine"]:
		check(SnowLayer.map_has_snow(MapManager.data(id)), "snow lies on %s" % id)
	for id in ["house", "store", "smithy", "coop", "barn", "tome_house", "mine_floor", "farm"]:
		check(not SnowLayer.map_has_snow(MapManager.data(id)), "no map snow on %s" % id)
	var room := SnowLayer.map_mask_image(MapManager.data("house"), rules)
	var room_white := 0.0
	for y in room.get_height():
		for x in room.get_width():
			room_white = maxf(room_white, room.get_pixel(x, y).r)
	check(room_white == 0.0, "a room's mask holds no snow")
	var mask := SnowLayer.map_mask_image(town, rules)
	check(mask.get_size() == Vector2i(town.w * k, town.h * k) and absf(mask.get_pixel(1, 4 * k + 1).r - path) < 0.01,
		"the village mask spans the map and holds the path value")
	var roofs := SnowLayer.roof_mask_image(town, rules)
	var door: Vector2i = town.doors.filter(func(d): return d.to == "post_office")[0].cells[0]   # the post office door, on its house front
	check(roofs.get_pixel(45 * k + 1, 6 * k + 1).r > 0.5 and roofs.get_pixel(door.x * k + 1, door.y * k + 1).r == 0.0
		and roofs.get_pixel(4 * k + 1, door.y * k + 1).r == 0.0 and roofs.get_pixel(1, 4 * k + 1).r == 0.0,
		"2D roof snow over the houses, not on their front row or the road")

	# The flat view: ground snow under the props, roof snow over them, hidden without cover.
	var v2 := MapView.new()
	v2.map = town
	root.add_child(v2)
	v2.show_snow(rules)
	var sprites: Array = v2.get_children().filter(func(n): return n is Sprite2D and not n is WaterView)
	var objects: Node = v2.get_children().filter(func(n): return not n is Sprite2D)[0]
	check(sprites.size() == 2 and sprites[0].get_index() < objects.get_index() and sprites[1].get_index() > objects.get_index(),
		"2D village: snow under the props and on the roofs")
	v2.set_snow(0.0)
	check(not sprites[0].visible and not sprites[1].visible, "2D village: no cover, no snow")
	v2.set_snow(0.7)
	check(sprites.all(func(s): return s.visible and is_equal_approx(s.material.get_shader_parameter("cover"), 0.7)),
		"2D village: the snow takes the cover")
	v2.free()
	var room_2d := MapView.new()
	room_2d.map = MapManager.data("house")
	root.add_child(room_2d)
	room_2d.show_snow(rules)
	check(room_2d.get_children().all(func(n): return not n is Sprite2D) and room_2d.snow_mask == null, "2D: no snow indoors")
	room_2d.set_snow(1.0)
	room_2d.free()

	# 3D: the village ground and roofs take the cover; the mine floor has nothing to whiten.
	var tops := func(w: Node3D) -> Array:
		return w.get_children().filter(func(n): return n is MeshInstance3D and n.material_override is ShaderMaterial and n.name != "BridgeWake")   # the wake on the open water holds no snow
	var v3: Node3D = load("res://scripts/world3d/map_world.gd").new()
	v3.build(town)
	v3.set_snow(0.5)
	var snowy: Array = tops.call(v3)
	# The ground, five house roofs, the torii, the hokora roof and two lanterns: one cover each.
	check(snowy.size() >= 10 and snowy.all(func(n): return is_equal_approx(n.material_override.get_shader_parameter("cover"), 0.5)),
		"3D village: ground and roof tops take the cover (%d)" % snowy.size())
	v3.free()
	for id in ["mine_floor", "house"]:
		var w3: Node3D = load("res://scripts/world3d/map_world.gd").new()
		w3.build(MapManager.data(id))
		check(tops.call(w3).is_empty(), "3D %s: no snow" % id)
		w3.free()


## The homes build in 3D without the magenta stand-in box (MapWorld needs the autoloads, so
## this runs on the first frame).
## The farmhouse's thatched roof (Minka): every face turned the way its normal says (Godot
## draws clockwise fronts), the soffit at the front eave above the farmer's head, the ridge
## where the pitch puts it.
## The far country (Backdrop, data/backdrop.json): on the listed outdoor maps only, the land
## stopping at the rim, the ridges past it and below the ground, toned by season, hazed with the
## sky by the clock, snow caps in winter; and, through the game's own lens with the camera held
## at the village's north edge, peaks in the frame with sky above them, not hidden by the land.
func _backdrop() -> void:
	var Backdrop: GDScript = load("res://scripts/world3d/backdrop.gd")
	var Surroundings: GDScript = load("res://scripts/world3d/surroundings.gd")
	var cfg: Dictionary = Backdrop.config()
	var rim: int = Backdrop.rim()
	var listed := true
	for id in ["farm", "town", "hill", "kaminoda", "sakurazaka", "minamino", "river", "yumachi"]:
		listed = listed and Backdrop.on_map(id) and MapManager.data(id) != null
	for id in ["house", "mine", "mine_floor", "store", "clinic"]:
		listed = listed and not Backdrop.on_map(id)
	check(listed, "the far country on the eight outdoor maps, not in rooms, the mine or its cave mouth")
	check(rim > 0 and rim < Surroundings.MARGIN and Backdrop.rim_pines() < Surroundings.TREE_SHARE and cfg.layers.size() >= 2,
		"the land stops %d cells past the back edges, a thinner wood on the rim" % rim)
	var town := MapManager.data("town")
	# Where the mountains stand (data/vista.json, every outdoor map now) the land runs on its whole
	# apron and no ridges are built: the viewpoints look level, past any rim (2026-11-15).
	var world: Node3D = load("res://scripts/world3d/map_world.gd").new()
	root.add_child(world)
	world.build(town)
	check(world.backdrop == null and world.surroundings.back == Surroundings.MARGIN and world.vista != null,
		"the village: the land runs its whole apron, the mountains past it, no ridges")
	world.free()
	# The ridges themselves (a map with the far country and no mountains would have them).
	var bd: Node3D = Backdrop.new()
	root.add_child(bd)
	bd.build(town.w, town.h)
	check(bd.layers.size() == cfg.layers.size(), "the ridges build their layers")
	var rimmed: Node3D = load("res://scripts/world3d/surroundings.gd").new()
	root.add_child(rimmed)
	rimmed.build(town.w, town.h, func(c: Vector2i) -> String: return town.tile(c), func(_c: Vector2i) -> float: return 0.0, rim, Backdrop.rim_pines())
	var past_rim := 0
	var wood := 0
	for n in rimmed.get_children():
		if n is MultiMeshInstance3D:
			for i in n.multimesh.instance_count:
				var o: Vector3 = n.multimesh.get_instance_transform(i).origin
				wood += 1
				if o.x < -rim or o.z < -rim:
					past_rim += 1
	check(wood > 0 and past_rim == 0, "a rimmed apron: pines on the rim, none past it (%d pine parts)" % wood)
	rimmed.free()
	# The ridges: past the rim, below the ground, so they never stand in front of the land.
	var points := []   # [layer index, Vector3 peak]
	var bad := 0
	for i in cfg.layers.size():
		var layer: Dictionary = cfg.layers[i]
		var pts: PackedVector2Array = Backdrop.samples(Backdrop.path(town.w, town.h, float(layer.gap), float(cfg.span)), float(layer.step))
		var tops: PackedFloat32Array = Backdrop.tops_for(pts.size(), float(layer.low), float(layer.high), int(layer.seed))
		for k in pts.size():
			points.append([i, Vector3(pts[k].x, tops[k], pts[k].y)])
			if (pts[k].x >= -rim and pts[k].y >= -rim) or tops[k] >= 0.0 or float(layer.bottom) > float(layer.low) - 20.0:
				bad += 1
	check(points.size() > 40 and bad == 0, "the ridges stand past the rim and below the ground (%d points, %d wrong)" % [points.size(), bad])
	# Tone: the season's colour, the sky's colour as the haze, snow caps in winter only.
	var sky := Color("e8cdbd")
	bd.tone("winter", sky)
	var near: ShaderMaterial = bd.layers[-1].mat
	var winter_line: float = near.get_shader_parameter("snow_line")
	var hazed: Color = near.get_shader_parameter("haze_color")
	var toned: Color = near.get_shader_parameter("ridge")
	bd.tone("summer", sky)
	var summer_line: float = near.get_shader_parameter("snow_line")
	check(winter_line < float(cfg.layers[-1].high) and summer_line >= Backdrop.NO_SNOW, "snow caps in winter (line %.1f), none in summer" % winter_line)
	check(hazed.is_equal_approx(sky) and toned.is_equal_approx(Color(str(cfg.layers[-1].colors.winter)))
		and Color(near.get_shader_parameter("ridge")).is_equal_approx(Color(str(cfg.layers[-1].colors.summer))),
		"the ridges take the season's colour and the sky's as their haze")
	var g: Node = root.get_node("Game")
	bd.refresh()
	check(Color(near.get_shader_parameter("haze_color")).is_equal_approx(g.sky_color()), "the haze follows Game.sky_color by the clock")
	check(float(cfg.layers[0].haze) > float(cfg.layers[-1].haze), "the far ridge more hazed than the near one")
	# Through the game's lens, the camera held at the north edge (Main3D's clamp): peaks in the
	# frame, over the rim's line of sight, sky's room above some.
	var lens: RefCounted = load("res://scripts/world3d/camera_lens.gd").pick(
		JSON.parse_string(FileAccess.get_file_as_string("res://data/camera.json")))
	var margin: Vector2 = load("res://scripts/main_3d.gd").CAM_MARGIN
	var shown := [0, 0]
	var open_sky := 0
	for target in [Vector3(town.w / 2.0, 0, margin.y), Vector3(margin.x, 0, town.h / 2.0), Vector3(margin.x, 0, margin.y)]:
		for p in points:
			if _in_frame(lens, target, p[1], rim):
				shown[p[0]] += 1
				if _in_frame(lens, target, p[1] + Vector3(0, 0.6, 0), rim):
					open_sky += 1
	check(shown[0] >= 3 and shown[1] >= 3 and open_sky >= 3,
		"the %s lens shows the ridges from the back edges (far %d, near %d peaks, %d with sky above)" % [lens.id, shown[0], shown[1], open_sky])
	var mid := 0
	for p in points:
		if _in_frame(lens, Vector3(town.w / 2.0, 0, town.h / 2.0), p[1], rim):
			mid += 1
	check(mid == 0, "from the middle of the village the rim hides them (%d)" % mid)
	bd.free()
	for id in ["house", "mine"]:
		var other: Node3D = load("res://scripts/world3d/map_world.gd").new()
		root.add_child(other)
		other.build(MapManager.data(id))
		check(other.backdrop == null and (other.surroundings == null or other.surroundings.back == Surroundings.MARGIN),
			"no ridges at the %s, its land (if any) runs on" % id)
		other.free()


## Is `p` inside the 480 x 270 frame of `lens` looking at `target`, and not under the land
## (its line of sight meets the ground past the rim, or not at all)?
func _in_frame(lens: RefCounted, target: Vector3, p: Vector3, rim: int) -> bool:
	var eye: Vector3 = target + lens.back * lens.dist
	var fwd: Vector3 = -lens.back
	var right := fwd.cross(Vector3.UP).normalized()
	var up := right.cross(fwd)
	var v := p - eye
	var depth := v.dot(fwd)
	var t := tan(deg_to_rad(lens.fov) / 2.0)
	if depth <= 0.0 or absf(v.dot(up) / depth) > t or absf(v.dot(right) / depth) > t * 480.0 / 270.0:
		return false
	if p.y >= 0.0:
		return true
	var ground := eye + v * (eye.y / (eye.y - p.y))
	return ground.x < -rim or ground.z < -rim


func _minka() -> void:
	var w: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	var crest: float = load("res://scripts/world3d/minka.gd").roof(w, Rect2(1.45, 0.55, 6.1, 3.5), 1.45, 1.25, 0.5)
	check(is_equal_approx(crest, 1.45 + 1.75 * 1.25 + 0.5 + 0.4), "Minka ridge height (%.2f)" % crest)
	var faces := 0
	var wrong := 0
	var low := 99.0
	for n in w.get_children():
		if n is MeshInstance3D and n.mesh is ArrayMesh and n.mesh.get_surface_count() > 0:
			var arr: Array = n.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in range(0, v.size(), 3):
				faces += 1
				if (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).dot(nm[i]) >= 0.0:
					wrong += 1
				for k in 3:
					if v[i + k].z > 4.0:
						low = minf(low, v[i + k].y)
	check(faces >= 26 and wrong == 0, "Minka faces turned outwards (%d of %d wrong)" % [wrong, faces])
	check(low >= 1.4, "Minka front eave above the farmer's head (%.2f)" % low)
	check(_walls_facing_in(w, Vector2(4.5, 2.3)) == 0, "Minka's eave band faces away from the house")
	w.free()
	# The gable roofs of the coop (thatch) and the barn (kawara with tile rolls).
	var minka: GDScript = load("res://scripts/world3d/minka.gd")
	for rolls in [0.0, 0.25]:
		w = load("res://scripts/world3d/farm_world.gd").new()
		var eave := Rect2(18.78, 0.68, 5.44, 3.6)
		crest = minka.gable(w, eave, 1.45, 0.55, 0.15, "build:kawara", "build:kawara_edge", rolls)
		var want := 1.45 + 1.8 * 0.55 + 0.15 + (0.06 if rolls > 0.0 else 0.0)
		check(is_equal_approx(crest, want), "gable ridge height %.3f (rolls %.2f)" % [crest, rolls])
		faces = 0
		wrong = 0
		low = 99.0
		for n in w.get_children():
			if n is MeshInstance3D and n.mesh is ArrayMesh and n.mesh.get_surface_count() > 0:
				var arr: Array = n.mesh.surface_get_arrays(0)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				for i in range(0, v.size(), 3):
					faces += 1
					if (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).dot(nm[i]) >= 0.0:
						wrong += 1
					for k in 3:
						if v[i + k].z > 4.2:
							low = minf(low, v[i + k].y)
		var expect := 24 + (21 * 2 * 5 if rolls > 0.0 else 0)   # slopes, soffit, bands, verges, snow; 21 rolls a side
		check(faces == expect and wrong == 0, "gable faces turned outwards (%d of %d wrong, %d expected)" % [wrong, faces, expect])
		check(low >= 1.45, "gable front eave above the farmer's head (%.2f)" % low)
		check(_walls_facing_in(w, eave.get_center()) == 0, "gable eave bands and verges face outwards (rolls %.2f)" % rolls)
		w.free()
	# The tiled ridge: it rises at both ends (the curl) and stays level in the middle (the
	# onigawara are BoxMeshes, not counted here).
	w = load("res://scripts/world3d/farm_world.gd").new()
	minka.ridge(w, 0.0, 5.0, 2.0, 1.5)
	var tops := {}   # x rounded to a tenth: highest y of the ridge meshes there
	faces = 0
	wrong = 0
	for n in w.get_children():
		if n is MeshInstance3D and n.mesh is ArrayMesh and n.mesh.get_surface_count() > 0:
			var arr: Array = n.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in range(0, v.size(), 3):
				faces += 1
				if (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).dot(nm[i]) >= 0.0:
					wrong += 1
				for k in 3:
					var key := snappedf(v[i + k].x, 0.1)
					tops[key] = maxf(tops.get(key, -1.0), v[i + k].y)
	check(faces > 0 and wrong == 0, "ridge faces turned outwards (%d of %d wrong)" % [wrong, faces])
	var level: float = tops.get(0.8, 0.0)   # where the curl starts (sweep 0.8); one span between
	check(is_equal_approx(level, tops.get(4.2, -1.0)) and tops.get(0.0, 0.0) > level + 0.1
		and tops.get(5.0, 0.0) > level + 0.1, "the ridge curls up at both ends (%s)" % [tops])
	w.free()
	_hip_roof()
	_village_styles()


## Every ArrayMesh face of `w`: [faces, wrongly wound, lowest y of a vertex past z `front`, highest y].
func _mesh_faces(w: Node3D, front: float) -> Array:
	var faces := 0
	var wrong := 0
	var low := 99.0
	var high := -99.0
	for n in w.get_children():
		if n is MeshInstance3D and n.mesh is ArrayMesh and n.mesh.get_surface_count() > 0:
			var arr: Array = n.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in range(0, v.size(), 3):
				faces += 1
				if (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).dot(nm[i]) >= 0.0:
					wrong += 1
				for k in 3:
					high = maxf(high, v[i + k].y)
					if v[i + k].z > front:
						low = minf(low, v[i + k].y)
	return [faces, wrong, low, high]


## The tiled hip roof (Minka.hip): faces wound to their normals, the upright ones (eave bands,
## roll ends, the hips' end faces) facing out, the eave all round at its height, the ridge
## height, tile rolls on all four slopes that stop at the hips (nothing stands more than the
## hip crest off the roof surface), a snow layer driven by set_snow, and the ridge ends.
func _hip_roof() -> void:
	var minka: GDScript = load("res://scripts/world3d/minka.gd")
	var w: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	var eave := Rect2(1.0, 1.0, 5.5, 3.45)
	var crest: float = minka.hip(w, eave, 1.45, 0.5, 0.14, "build:kawara", "build:kawara_edge", 0.25)
	check(is_equal_approx(crest, 1.45 + 3.45 / 2.0 * 0.5 + 0.14 + 0.06), "hip ridge height %.3f" % crest)
	var f := _mesh_faces(w, eave.end.y - 0.01)
	check(f[0] > 200 and f[1] == 0, "hip roof faces turned outwards (%d of %d wrong)" % [f[1], f[0]])
	check(f[2] >= 1.45 - 0.001, "hip roof's front eave above the farmer's head (%.2f)" % f[2])
	check(_walls_facing_in(w, eave.get_center()) == 0, "hip roof's eave bands, roll ends and hip ends face outwards")
	# Off the roof surface: the height grows with the distance to the nearest eave line.
	var above := 0.0
	var outside := 0
	var end_rolls := 0
	for n in w.get_children():
		if n is MeshInstance3D and n.mesh is ArrayMesh and n.material_override is StandardMaterial3D:
			var arr: Array = n.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in v.size():
				var p := v[i]
				if not eave.grow(0.001).has_point(Vector2(p.x, p.z)):
					outside += 1
				var d := maxf(0.0, minf(minf(p.z - eave.position.y, eave.end.y - p.z), minf(p.x - eave.position.x, eave.end.x - p.x)))
				above = maxf(above, p.y - (1.45 + 0.14 + d * 0.5))
			for i in range(0, v.size(), 3):
				if absf(nm[i].x) > 0.99 and minf(v[i].y, minf(v[i + 1].y, v[i + 2].y)) > 1.55 and v[i].y < 1.7:
					end_rolls += 1   # a roll's round end on a hip end's eave
	check(outside == 0, "nothing of the hip roof past its eave line (%d)" % outside)
	check(above <= 0.13 + 0.001, "rolls and hips keep to the roof (%.3f above it at most)" % above)
	check(end_rolls >= 10, "the hip ends carry tile rolls too (%d roll ends)" % end_rolls)
	var snow := w.get_children().filter(func(n): return n is MeshInstance3D and n.material_override is ShaderMaterial and n.material_override in w._snow_mats)
	check(snow.size() == 1, "the hip roof has a snow layer driven by set_snow")
	var ends: Vector2 = minka.hip_ridge_ends(eave)
	check(ends.x < eave.position.x + 3.45 / 2.0 and ends.y > eave.end.x - 3.45 / 2.0 and ends.x < ends.y,
		"the main ridge reaches a little past the hips (%.2f .. %.2f)" % [ends.x, ends.y])
	w.free()


## The village houses' looks (LitSpots.village_style, MapWorld._village_house): defaults, every
## map house's fields known, a mix across the villages, and each look built: faces outwards,
## the front eave over the farmer, windows as LitSpots lays them, the upper ones seen between the
## pent roof and the main eave, snow on every roof, one fading thing.
func _village_styles() -> void:
	var plain: Dictionary = LitSpots.village_style({})
	check(plain == {"roof": "gable", "storeys": 1, "wall": "plaster", "street": ""}, "a village house's plain look (%s)" % plain)
	var seen := {}
	var odd: Array = []
	for id in ["town", "kaminoda", "minamino", "sakurazaka"]:
		for p in MapManager.data(id).props:
			if p.kind != "village_house":
				continue
			var s: Dictionary = LitSpots.village_style(p)
			if not (s.roof in ["gable", "hip"] and s.wall in ["plaster", "yakisugi", "timber"] and int(p.get("storeys", 1)) in [1, 2]):
				odd.append("%s %s" % [id, p.cell])
			for k in s:
				seen["%s=%s" % [k, s[k]]] = true
	check(odd.is_empty(), "every village house's look is a known one %s" % [odd])
	var want := ["roof=gable", "roof=hip", "storeys=1", "storeys=2", "wall=plaster", "wall=yakisugi", "wall=timber"]
	check(want.all(func(k): return seen.has(k)), "the villages mix every roof, storey and wall (%s)" % [seen.keys()])
	# Sayo's store keeps its one-storey gable: the new sign stands on its front slope.
	for p in MapManager.data("town").props:
		if p.kind == "village_house" and p.get("side_door", -1) >= 0:
			var s: Dictionary = LitSpots.village_style(p)
			check(s.roof == "gable" and s.storeys == 1, "the store under its roof sign stays a one-storey gable")
	var r := Rect2(0, 0, 5, 3)
	var heights := {}
	for roof in ["gable", "hip"]:
		for storeys in [1, 2]:
			for wall in ["plaster", "yakisugi", "timber"]:
				var style := {"roof": roof, "storeys": storeys, "wall": wall}
				var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
				w.map = MapManager.data("town")
				w.occlude(func(): w._village_house(r, 2, false, -1, style))
				var front := LitSpots.village_front(r)
				var f := _mesh_faces(w, front + 0.05)
				var name := "%s / %d / %s" % [roof, storeys, wall]
				var mid := Vector2(r.get_center().x, (r.position.y + 0.1 + front) / 2.0)
				check(f[1] == 0 and _walls_facing_in(w, mid) == 0, "%s: faces turned and facing outwards" % name)
				check(f[2] >= 1.45 - 0.001, "%s: front eave above the farmer's head (%.2f)" % [name, f[2]])
				heights[name] = f[3]
				var spots: Array = LitSpots.village_house(r, 2, false, -1, storeys)
				var same: bool = spots.size() == w.windows.size()
				for i in mini(spots.size(), w.windows.size()):
					same = same and spots[i].pos.is_equal_approx(w.windows[i].pos) and spots[i].normal.is_equal_approx(w.windows[i].normal)
				var uppers: Array = w.windows.filter(func(s): return s.pos.y > 2.0)
				check(same and uppers.size() == (3 if storeys == 2 else 0), "%s: lit windows as LitSpots lays them (%d, %d upstairs)" % [name, w.windows.size(), uppers.size()])
				var snowy := w.get_children().filter(func(n): return n is MeshInstance3D and n.material_override is ShaderMaterial and n.material_override in w._snow_mats)
				check(snowy.size() == storeys, "%s: snow on each roof (%d)" % [name, snowy.size()])
				check(w.occluders.count() == 1 and w.occluders.box_of(0).end.y >= f[3] - 0.01,
					"%s: one thing that fades, as tall as the house" % name)
				w.free()
	# Upstairs windows: above where the pent roof meets the wall, below the line under the main
	# eave seen from the camera (its eye slope about 0.5 along the diagonal).
	var hide_below := LitSpots.UPPER_TOP - 0.35 * 0.5 - 0.35 * sqrt(2.0) * 0.5
	var up: Dictionary = LitSpots.village_house(r, 2, false, -1, 2).back()
	check(up.pos.y - up.size.y / 2 > LitSpots.UPPER_FLOOR and up.pos.y + up.size.y / 2 < hide_below,
		"upper windows between the pent roof (%.2f) and the main eave's shadow line (%.2f)" % [LitSpots.UPPER_FLOOR, hide_below])
	check(heights["gable / 2 / plaster"] > heights["gable / 1 / plaster"] + 0.8 and heights["hip / 1 / plaster"] <= heights["gable / 1 / plaster"] + 0.3,
		"two storeys stand taller; a hip roof about as tall as a gable (%s)" % [heights])


## The shrine pieces (Shrine): every mesh face turned to its normal, the lantern's facets
## facing away from its axis, the torii's kasagi rising to its ends.
func _shrine() -> void:
	var shrine: GDScript = load("res://scripts/world3d/shrine.gd")
	var w: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	shrine.stone_lantern(w, Vector3(3.5, 0, 3.5))
	var faces := 0
	var wrong := 0
	var inward := 0
	for n in w.get_children():
		if n is MeshInstance3D and n.mesh is ArrayMesh and n.mesh.get_surface_count() > 0:
			var arr: Array = n.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in range(0, v.size(), 3):
				faces += 1
				if (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).dot(nm[i]) >= 0.0:
					wrong += 1
				var c := (v[i] + v[i + 1] + v[i + 2]) / 3.0
				if Vector2(nm[i].x, nm[i].z).dot(Vector2(c.x - 3.5, c.z - 3.5)) < -0.0001:
					inward += 1
	check(faces > 100 and wrong == 0 and inward == 0, "stone lantern facets turned outwards (%d wrong, %d inward of %d)" % [wrong, inward, faces])
	w.free()
	w = load("res://scripts/world3d/farm_world.gd").new()
	shrine.torii(w, Vector3(19, 0, 6.5), Rect2(17, 6, 4, 1))
	shrine.hokora(w, Vector3(19, 0, 2))
	faces = 0
	wrong = 0
	var ends := -1.0
	var middle := -1.0
	for n in w.get_children():
		if n is MeshInstance3D and n.mesh is ArrayMesh and n.mesh.get_surface_count() > 0:
			var arr: Array = n.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in range(0, v.size(), 3):
				faces += 1
				if (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).dot(nm[i]) >= 0.0:
					wrong += 1
			if n.material_override is StandardMaterial3D and n.material_override.albedo_color == shrine.BLACK:
				for p in v:
					if is_equal_approx(p.x, 19.0):
						middle = maxf(middle, p.y)
					elif absf(p.x - 19.0) > 2.1:
						ends = maxf(ends, p.y)
	check(faces > 0 and wrong == 0, "torii and hokora faces turned outwards (%d of %d wrong)" % [wrong, faces])
	check(middle > 2.0 and ends > middle + 0.12, "the kasagi rises to its ends (middle %.2f, ends %.2f)" % [middle, ends])
	w.free()


## The bin, chest and seed stand (FarmProps): every face drawn the way its normal points, a
## tapered block's faces all turned out from its middle, every material lit, and the stand's
## front eave clear of the farmer (1.45 or more over z past its posts).
func _farm_props() -> void:
	var props: GDScript = load("res://scripts/world3d/farm_props.gd")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	props.block(st, Rect2(0, 0, 1, 0.8), 0.0, Rect2(0.1, 0.1, 0.8, 0.6), 0.5)
	var arr: Array = st.commit().surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var out := 0
	for i in range(0, v.size(), 3):
		var c := (v[i] + v[i + 1] + v[i + 2]) / 3.0
		if nm[i].dot(c - Vector3(0.5, 0.25, 0.4)) > 0.0 and (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).dot(nm[i]) < 0.0:
			out += 1
	check(v.size() == 36 and out == 12, "a tapered block's 12 triangles face out (%d)" % out)
	for what in ["bin", "chest", "stand"]:
		var w: Node3D = load("res://scripts/world3d/farm_world.gd").new()
		props.call(what, w)
		var faces := 0
		var wrong := 0
		var unlit := 0
		var low_eave := 9.0
		for n in w.get_children():
			if not n is MeshInstance3D:
				continue
			var mat: Variant = n.material_override
			if mat is StandardMaterial3D and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				unlit += 1
			if n.mesh is ArrayMesh and n.mesh.get_surface_count() > 0:
				arr = n.mesh.surface_get_arrays(0)
				v = arr[Mesh.ARRAY_VERTEX]
				nm = arr[Mesh.ARRAY_NORMAL]
				for i in range(0, v.size(), 3):
					faces += 1
					if (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).dot(nm[i]) >= 0.0:
						wrong += 1
				for p in v:
					if p.z > 4.06:
						low_eave = minf(low_eave, p.y)
		check(faces > 50 and wrong == 0 and unlit == 0,
			"%s: %d faces, %d drawn the wrong way, %d unlit materials" % [what, faces, wrong, unlit])
		if what == "stand":
			check(low_eave >= 1.45, "the seed stand's front eave clears the farmer (%.2f)" % low_eave)
		w.free()


## Interiors (RoomWalls): every face drawn the way its normal points, all lit; the back walls'
## room face stays within 0.05 of the wall line (things hung on it sit 0.08 out), the front
## sills stay low; a shoe stone below the door's step where the earth there is clear; the
## coop's and barn's walls are boards, a house's plaster.
func _room_walls() -> void:
	for id in ["house", "clinic", "store", "smithy", "coop", "barn", "greenhouse"]:
		var m := MapManager.data(id)
		var w: Node3D = load("res://scripts/world3d/farm_world.gd").new()
		load("res://scripts/world3d/room_walls.gd").build(w, m)
		var wrong := 0
		var unlit := 0
		var proud := 0.0
		var front_top := 0.0
		var keys := []
		var stones := 0
		for n in w.get_children():
			if not n is MeshInstance3D:
				continue
			var mat: Variant = n.material_override
			if mat is StandardMaterial3D:
				if mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
					unlit += 1
				if mat.albedo_texture != null:
					keys.append(mat.albedo_texture)
			if not n.mesh is ArrayMesh:
				continue
			var arr: Array = n.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in range(0, v.size(), 3):
				if (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).dot(nm[i]) >= 0.0:
					wrong += 1
			var is_stone: bool = mat is StandardMaterial3D and mat.albedo_color == Color("8a8680")
			for p in v:
				if p.y > 0.5 and p.x > 1.2 and p.z < 1.5:    # the back wall, past the corner post
					proud = maxf(proud, p.z - 1.0)
				if p.x > 1.2 and p.z > m.h - 1.5 and p.x < m.w - 1:   # along the front sill
					front_top = maxf(front_top, p.y)
				if is_stone and p.y > 0.0:
					stones += 1
		var free_stone := false   # the earth below the step in the door's column is clear
		for d in m.doors:
			for c: Vector2i in d.cells:
				free_stone = free_stone or load("res://scripts/world3d/room_walls.gd")._shoe_stone(m, c.x) != Vector2i(-1, -1)
		var plaster := PlaceholderArt.tex("build:plaster") in keys
		check(wrong == 0 and unlit == 0, "%s walls: %d faces the wrong way, %d unlit" % [id, wrong, unlit])
		check(proud <= 0.05, "%s: the back wall's face stands %.3f out (things hang at 0.08)" % [id, proud])
		check(front_top <= 0.4, "%s: the front sill keeps the room in view (%.2f high)" % [id, front_top])
		check(plaster == (m.walls == "plaster"), "%s: walls are %s" % [id, m.walls])
		check((PlaceholderArt.tex("build:glass") in keys) == (m.walls == "glass"), "%s: glass panes only in a glass room" % id)
		check((stones > 0) == free_stone, "%s: a shoe stone below the door's step (%d corners)" % [id, stones])
		w.free()
	var bad := MapData.parse({"id": "x", "size": [1, 1], "ground": ["."], "legend": {".": {"tile": "earth"}}, "walls": "stone"})
	check(bad[0] != "", "a map with unknown walls is refused")


## The rooms' furniture (RoomProps): every kind is used by some map and has a look; each
## piece is built of lit meshes (only GLOWS colours unshaded: the lamp, embers, fire), its
## faces wound to their normals, inside its footprint (a little overhang allowed) and clear
## of the full-height back walls above and to the left (their posts stand 0.04 out), so
## nothing pokes through the timber. The front walls are low sills inside their own cells.
func _room_props() -> void:
	var rp: GDScript = load("res://scripts/world3d/room_props.gd")
	var used := {}
	var glowing := {}
	for id in MapManager.ids():
		var m := MapManager.data(id)
		for p in m.props:
			if not str(p.kind) in rp.KINDS:
				continue
			used[p.kind] = true
			var r := Rect2(Vector2(p.cell), Vector2(p.size))
			var w: Node3D = load("res://scripts/world3d/farm_world.gd").new()
			rp.prop(w, p, Vector3(r.get_center().x, 0, r.get_center().y), r)
			var shapes := 0
			var unlit := 0
			var wrong := 0
			var outside := 0
			var in_wall := 0
			for n in w.get_children():
				if not n is MeshInstance3D:
					continue
				if not n.mesh is ArrayMesh:
					shapes += 1
					continue
				var mat: StandardMaterial3D = n.material_override
				if mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
					if mat.albedo_color in rp.GLOWS:
						glowing[p.kind] = true
					else:
						unlit += 1
				var arr: Array = n.mesh.surface_get_arrays(0)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
				for i in range(0, idx.size(), 3):
					var c := (v[idx[i + 1]] - v[idx[i]]).cross(v[idx[i + 2]] - v[idx[i]])
					if c.length() > 1e-9 and c.dot(nm[idx[i]]) >= 0.0:
						wrong += 1
				for q in v:
					if not r.grow(0.16).has_point(Vector2(q.x, q.z)):
						outside += 1
					for o in [Vector2(-0.035, 0), Vector2(0, -0.035)]:
						var cell := Vector2i((Vector2(q.x, q.z) + o).floor())
						if m.in_bounds(cell) and m.tile(cell) == "wall":
							in_wall += 1
							break
			check(shapes == 0 and unlit == 0 and wrong == 0 and outside == 0 and in_wall == 0,
				"%s %s at %s: %d primitive shapes, %d unlit, %d faces the wrong way, %d corners outside, %d in a wall"
				% [id, p.kind, p.cell, shapes, unlit, wrong, outside, in_wall])
			w.free()
	var texts := ""   # the house's extensions (kotatsu, nagamochi) are only in its file
	for id in MapManager.ids():
		texts += FileAccess.get_file_as_string("res://data/maps/%s.json" % id)
	for kind in rp.KINDS:
		check(used.has(kind) or texts.contains('"%s"' % kind), "some map has a %s" % kind)
	for kind in ["andon", "kamado", "forge", "irori", "butsudan"]:
		check(glowing.has(kind), "the %s gives off light (an unshaded glow)" % kind)


## The coop's and barn's furniture (CoopProps, BarnProps): every prop is lit meshes (no
## primitive shapes, nothing unshaded but the incubator's lantern), its faces wound to their
## normals, standing inside its own cells (a little overhang allowed), clear of the back walls
## (the hatch and the gate sit in the side wall on purpose), and where AnimalLayer lays things
## on them they still show: an egg above the straw of its nest and above the incubator's straw,
## the feed above the trough's floor.
func _stable_props() -> void:
	var seen := {}
	var rp: GDScript = load("res://scripts/world3d/room_props.gd")
	var makers := {"coop": load("res://scripts/world3d/coop_props.gd"), "barn": load("res://scripts/world3d/barn_props.gd")}
	for id in ["coop", "barn"]:
		var m := MapManager.data(id)
		for p in m.props:
			var kind := str(p.kind)
			if not kind in ["feed_box", "nest", "incubator", "feed_sack", "hatch", "fodder_box", "stalls", "hay", "barn_gate"]:
				continue
			seen[kind] = true
			var r := Rect2(Vector2(p.cell), Vector2(p.size))
			var w: Node3D = load("res://scripts/world3d/farm_world.gd").new()
			var mid := Vector3(r.get_center().x, 0, r.get_center().y)
			makers[id].prop(w, p, mid, r)
			var meshes := 0
			var shapes := 0
			var unlit := 0
			var wrong := 0
			var outside := 0
			var in_wall := 0
			var tris := PackedVector3Array()   # three points a triangle, in the world's frame
			for n in w.get_children():
				if not n is MeshInstance3D:
					continue
				if not n.mesh is ArrayMesh:
					shapes += 1
					continue
				meshes += 1
				var mat: StandardMaterial3D = n.material_override
				if mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and not mat.albedo_color in rp.GLOWS:
					unlit += 1
				var arr: Array = n.mesh.surface_get_arrays(0)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
				for i in range(0, idx.size(), 3):
					var c := (v[idx[i + 1]] - v[idx[i]]).cross(v[idx[i + 2]] - v[idx[i]])
					if c.length() > 1e-9 and c.dot(nm[idx[i]]) >= 0.0:
						wrong += 1
				for i in idx:
					tris.append(v[i])
				for q in v:
					if not r.grow(0.2).has_point(Vector2(q.x, q.z)):
						outside += 1
					if kind in ["hatch", "barn_gate"]:
						continue
					for o in [Vector2(-0.035, 0), Vector2(0, -0.035)]:
						var cell := Vector2i((Vector2(q.x, q.z) + o).floor())
						if m.in_bounds(cell) and m.tile(cell) == "wall":
							in_wall += 1
							break
			check(meshes >= 1 and shapes == 0 and unlit == 0 and wrong == 0 and outside == 0 and in_wall == 0,
				"%s %s at %s: %d meshes, %d primitive shapes, %d unlit, %d faces the wrong way, %d corners outside, %d in a wall"
				% [id, kind, p.cell, meshes, shapes, unlit, wrong, outside, in_wall])
			var glows := 0
			for n in w.get_children():
				if n is MeshInstance3D and n.material_override.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
					glows += 1
			check((glows > 0) == (kind == "incubator"), "%s: only the incubator's lantern gives off light (%d glows)" % [kind, glows])
			# What AnimalLayer puts on the piece: the highest mesh point near each spot.
			var spots: Array[Vector3] = []
			if kind == "nest":
				for i in int(r.size.y):
					spots.append(Vector3(p.cell.x + 0.42, 0.34, p.cell.y + i + 0.5))
			elif kind == "incubator":
				spots.append(Vector3(p.cell.x + 0.45, 0.48, p.cell.y + 0.4))
			elif kind == "feed_box":
				spots.append(Vector3(r.get_center().x, 0.12, r.get_center().y - 0.1))
			elif kind == "fodder_box":
				spots.append(Vector3(r.get_center().x, 0.22, r.get_center().y + 0.05))
			for spot in spots:
				var top := _height_at(tris, Vector2(spot.x, spot.z))
				check(top >= 0.0 and top <= spot.y, "%s %s: the egg / feed spot at %s stands clear of the mesh (surface at %.2f)" % [id, kind, spot, top])
			w.free()
	for kind in ["feed_box", "nest", "incubator", "feed_sack", "hatch", "fodder_box", "stalls", "hay", "barn_gate"]:
		check(seen.has(kind), "the coop / barn have a %s" % kind)


## The barn's straw stalls (BarnProps._bedding): each space between the partitions has straw
## bedding under it. Its middle stands 0.02 to 0.06 up (a pad an animal
## stands on), and across the stall nothing rises above 0.06, so the cows and sheep and the items
## they stand by still sit right. The partitions and the stall's count (six) stay as they were.
func _straw_bedding() -> void:
	var bp: GDScript = load("res://scripts/world3d/barn_props.gd")
	var m := MapManager.data("barn")
	for p in m.props:
		if str(p.kind) != "stalls":
			continue
		var r := Rect2(Vector2(p.cell), Vector2(p.size))
		var w: Node3D = load("res://scripts/world3d/farm_world.gd").new()
		var mid := Vector3(r.get_center().x, 0, r.get_center().y)
		bp.prop(w, p, mid, r)
		var tris := PackedVector3Array()
		for n in w.get_children():
			if n is MeshInstance3D and n.mesh is ArrayMesh:
				var arr: Array = n.mesh.surface_get_arrays(0)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
				for i in idx:
					tris.append(v[i])
		var blocked := {}
		for b in p.get("blocks", []):
			blocked[int(b[0])] = true
		var stalls := 0
		var middle_ok := 0
		var over := 0
		var covered := 0
		var k := 0
		var n := int(r.size.x)
		while k < n:
			if blocked.has(k):
				k += 1
				continue
			var first := k
			while k < n and not blocked.has(k):
				k += 1
			stalls += 1
			var x_from := r.position.x + first
			var x_to := r.position.x + k
			var centre := _height_at(tris, Vector2((x_from + x_to) / 2.0, r.position.y + 0.5))
			if centre >= 0.02 and centre <= 0.06:
				middle_ok += 1
			for i in 5 * (k - first):
				for j in 5:
					var q := Vector2(x_from + 0.1 + (x_to - x_from - 0.2) * i / (5.0 * (k - first) - 1.0), r.position.y + 0.1 + 0.2 * j)
					var top := _height_at(tris, q)
					if top > 0.06:
						over += 1
					elif top >= 0.02:
						covered += 1
		check(stalls == 6, "the barn's stalls: six spaces between the partitions (%d)" % stalls)
		check(middle_ok == stalls, "barn stalls: the bedding's middle stands 0.02 to 0.06 up in every stall (%d of %d)" % [middle_ok, stalls])
		check(over == 0 and covered >= 60, "barn stalls: nothing in a stall rises above 0.06 (%d over), and the bedding covers the stalls (%d spots)" % [over, covered])
		w.free()


## The highest surface of `tris` (triangles, three points each) above the ground point `at`
## (x, z), or -1.0 if there is none: a vertical ray's hit on the upward faces.
func _height_at(tris: PackedVector3Array, at: Vector2) -> float:
	var best := -1.0
	for i in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		var n := (b - a).cross(c - a)
		if absf(n.y) < 1e-9:
			continue
		# barycentric in x, z
		var d := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
		var u := ((at.x - a.x) * (c.z - a.z) - (c.x - a.x) * (at.y - a.z)) / d
		var v := ((b.x - a.x) * (at.y - a.z) - (at.x - a.x) * (b.z - a.z)) / d
		if u < -1e-6 or v < -1e-6 or u + v > 1.0 + 1e-6:
			continue
		best = maxf(best, a.y + u * (b.y - a.y) + v * (c.y - a.y))
	return best


## Trees (Trees): lit meshes wound to their normals, inside about 0.95 of the trunk (the
## wood scales its pines up to 1.3, still inside 1.0) and
## 2.3 high (the wood's margins count on it); broadleaf leaves by season, bare in winter,
## persimmons hanging in fall and winter, petals under a cherry in bloom; snow on the bare
## branches in winter and on the pines' tiers only when asked; the wood past the map's edge is MultiMeshes of the same pines with
## its snow driven by the world's set_snow.
func _trees() -> void:
	var trees: GDScript = load("res://scripts/world3d/trees.gd")
	# The flat view's maple picture keeps the 3D maple's colours (PlaceholderArt copies them, it does not load Trees).
	var flat_art: GDScript = load("res://scripts/art/placeholder_art.gd")
	for season in ["spring", "summer", "fall"]:
		check(flat_art.MAPLE_LEAVES[season] == trees.LEAVES.maple[season], "the flat maple's %s leaves are the 3D maple's" % season)
	check(flat_art.MAPLE_FLAME == trees.MAPLE_FLAME and flat_art.MAPLE_AMBER == trees.MAPLE_AMBER and flat_art.MAPLE_NEW == trees.MAPLE_NEW,
		"the flat maple's orange, amber and new leaves are the 3D maple's")
	for season in ["spring", "summer", "fall"]:
		check(flat_art.SAKURA_LEAVES[season] == trees.LEAVES.sakura[season], "the flat cherry's %s leaves are the 3D cherry's" % season)
	check(flat_art.SAKURA_BARK == trees.SAKURA_BARK and flat_art.SAKURA_PETAL == trees.PETAL, "the flat cherry's bark and petals are the 3D cherry's")
	for season in ["spring", "summer", "fall"]:
		check(flat_art.GINKGO_LEAVES[season] == trees.LEAVES.ginkgo[season], "the flat ginkgo's %s leaves are the 3D ginkgo's" % season)
	check(flat_art.GINKGO_BARK == trees.GINKGO_BARK and flat_art.GINKGO_LEAF == trees.GINKGO_LEAF, "the flat ginkgo's bark and fallen leaves are the 3D ginkgo's")
	_apron_broadleaf()
	check(not trees.LEAVES.maple.has("winter") or trees.LEAVES.maple.winter.a == 0.0, "the 3D maple is bare in winter, as the flat one")
	var parts_of := func(build: Callable) -> Node3D:
		var w: Node3D = load("res://scripts/world3d/farm_world.gd").new()
		var p = load("res://scripts/world3d/farm_props.gd").Parts.new()
		build.call(p)
		p.commit(w)
		return w
	var look := func(w: Node3D) -> Dictionary:
		var out := {"bad": 0, "colours": [], "snow": 0, "reach": 0.0, "top": 0.0}
		for n in w.get_children():
			if not n is MeshInstance3D:
				continue
			if not n.mesh is ArrayMesh:
				out.bad += 1
				continue
			var mat: Material = n.material_override
			if mat is ShaderMaterial:
				out.snow += 1
			elif mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				out.bad += 1
			else:
				out.colours.append(mat.albedo_color)
			var arr: Array = n.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in range(0, v.size(), 3):
				var c := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
				if c.length() > 1e-9 and c.dot(nm[i]) >= 0.0:
					out.bad += 1
			for q in v:
				out.reach = maxf(out.reach, Vector2(q.x, q.z).length())
				out.top = maxf(out.top, q.y)
		return out
	for kind in ["persimmon", "sakura", "maple"]:
		for season in ["spring", "summer", "fall", "winter"]:
			for seed in [3, 40]:
				var w: Node3D = parts_of.call(func(p): trees.broadleaf(p, Vector3.ZERO, kind, season, seed))
				var l: Dictionary = look.call(w)
				var leaf: Color = trees.LEAVES[kind][season]
				var leafy: bool = leaf in l.colours or leaf.darkened(0.14) in l.colours
				var fruit: bool = trees.FRUIT in l.colours
				check(l.bad == 0 and l.reach < 0.95 and l.top < 2.3, "%s in %s (seed %d): %d faults, reaches %.2f, %.2f high" % [kind, season, seed, l.bad, l.reach, l.top])
				check(leafy == (season != "winter"), "%s in %s: leaves %s" % [kind, season, leafy])
				check(fruit == (kind == "persimmon" and season in ["fall", "winter"]), "%s in %s: fruit %s" % [kind, season, fruit])
				check(kind != "maple" or ((trees.MAPLE_FLAME in l.colours or trees.MAPLE_FLAME.darkened(0.04) in l.colours) == (season == "fall")), "maple in %s: orange among the reds only in fall" % season)
				check((trees.PETAL in l.colours) == (kind == "sakura" and season == "spring"), "%s in %s: petals on the ground" % [kind, season])
				w.free()
	# Snow on the bare branches: a snow piece (driven by set_snow) in winter with snow, none
	# without snow, none in a leafy season; the sheets stay in the tree's reach and the winding
	# is right (the same look checks as above).
	for kind in ["persimmon", "sakura", "maple"]:
		for seed in [3, 40]:
			for case in [["winter", true], ["winter", false], ["spring", true]]:
				var w: Node3D = parts_of.call(func(p): trees.broadleaf(p, Vector3.ZERO, kind, case[0], seed, case[1]))
				var l: Dictionary = look.call(w)
				var snow_mesh: bool = false
				for n in w.get_children():
					if n is MeshInstance3D and n.material_override is ShaderMaterial and n.material_override in w._snow_mats:
						snow_mesh = true
				var want: bool = case[0] == "winter" and case[1]
				check(l.bad == 0 and l.reach < 0.95 and l.top < 2.3 and (l.snow > 0) == want and snow_mesh == want,
					"%s in %s (seed %d, snow %s): %d faults, reaches %.2f, %.2f high, %d snow" % [kind, case[0], seed, case[1], l.bad, l.reach, l.top, l.snow])
				w.free()
	_crowned_trees(trees)
	_foliage_tiles()
	for garden in [true, false]:
		for snow in [true, false]:
			var w: Node3D = parts_of.call(func(p): trees.pine(p, Vector3.ZERO, 7, garden, snow))
			var l: Dictionary = look.call(w)
			check(l.bad == 0 and l.reach * (1.0 if garden else 1.3) < 1.0 and l.top * 1.3 < 2.6 and (l.snow > 0) == snow and trees.NEEDLES[0] in l.colours,
				"pine (garden %s, snow %s): %d faults, reaches %.2f, %.2f high, %d snow" % [garden, snow, l.bad, l.reach, l.top, l.snow])
			w.free()
	var m: Node3D = load("res://scripts/world3d/map_world.gd").new()
	m.build(MapManager.data("kaminoda"))
	var wood: Array = m.surroundings.get_children().filter(func(n): return n is MultiMeshInstance3D)
	var instances := 0
	for n in wood:
		instances += n.multimesh.instance_count
	var driven: bool = not m.surroundings.snow_mats.is_empty() and m.surroundings.snow_mats.all(func(s): return s in m._snow_mats)
	check(wood.size() >= 4 and instances > 20 and driven, "the wood: %d MultiMeshes, %d pine parts, snow driven %s" % [wood.size(), instances, driven])
	m.free()


## The wood past Nishiki Hill's edges (data/vista.json apron_trees): cherries, maples and ginkgos
## stand among its pines, in their season's crown in leaf and bare in winter, none near enough to
## the map for a broad crown to hang over it; other maps' woods are pines only.
func _apron_broadleaf() -> void:
	var g: Node = root.get_node("Game")
	var old_season = g.get("season")
	for season in ["spring", "fall", "winter"]:
		g.set("season", ["spring", "summer", "fall", "winter"].find(season))
		var m: Node3D = load("res://scripts/world3d/map_world.gd").new()
		m.build(MapManager.data("hill"))
		var s: Node3D = m.surroundings
		var colours := {}
		var vertex := 0
		var near := 0
		var hl := MapManager.data("hill")
		for n in s.get_children():
			if not n is MultiMeshInstance3D:
				continue
			var mat: StandardMaterial3D = n.material_override as StandardMaterial3D
			if mat != null and mat.vertex_color_use_as_albedo:
				vertex += 1
			elif mat != null:
				colours[mat.albedo_color.to_html(false)] = true
		for o: Vector3 in s.broad_at:
			if not s.behind_map(Vector2(o.x, o.z) + Vector2(0.9, 0.9), hl.w, hl.h):
				near += 1
		check(s.broad_at.size() > 60 and s.broad_kinds.has("sakura") and s.broad_kinds.has("maple") and s.broad_kinds.has("ginkgo"),
			"the hill's wood in %s: %d broadleaf trees of %s" % [season, s.broad_at.size(), s.broad_kinds.duplicate()])
		var gold: bool = colours.has(load("res://scripts/world3d/trees.gd").GINKGO_LEAF.to_html(false))
		check((vertex > 0) == (season != "winter") and near == 0, "the hill's wood in %s: %d swaying-crown pieces, %d too near the map" % [season, vertex, near])
		check(gold == (season == "fall") and colours.has(load("res://scripts/world3d/trees.gd").GINKGO_BARK.to_html(false)), "the hill's wood in %s: ginkgos in it (gold carpet %s)" % [season, gold])
		var needles: Array = load("res://scripts/world3d/trees.gd").NEEDLES
		check(not needles.any(func(c): return colours.has(c.to_html(false))), "the hill's wood in %s: no pines (user, 2026-11-17)" % season)
		m.free()
	g.set("season", old_season)
	var k: Node3D = load("res://scripts/world3d/map_world.gd").new()
	k.build(MapManager.data("kaminoda"))
	check(k.surroundings.get_children().all(func(n): return not (n is MultiMeshInstance3D and n.material_override is StandardMaterial3D and n.material_override.vertex_color_use_as_albedo)),
		"Kaminoda's wood: pines only")
	k.free()


## The swaying crowns (Trees.place_crowned, 2026-11-17): cherries and maples in leaf or bloom get
## them, bare trees and persimmons do not; the cherry is grand (eight sprays, reaching past the old
## 0.95 but inside 1.5 round and 3.05 up), the maple keeps its size (four sprays); every spray a lit
## mesh of vertex colours wound to its normals, its facets in several tones; florets on the cherry
## in spring only; each spray in the world's Sway as a "crown" that stirs even in a calm, more in a
## wind, staying near its rest; the trunk below 1.2 as the old one (the cicadas' trunk).
func _crowned_trees(trees: GDScript) -> void:
	for kind in ["persimmon", "sakura", "maple", "ginkgo"]:
		for season in ["spring", "summer", "fall", "winter"]:
			check(trees.crowned(kind, season) == (kind != "persimmon" and season != "winter"), "crowned: %s in %s" % [kind, season])
	for kind in ["sakura", "maple", "ginkgo"]:
		for season in ["spring", "summer", "fall"]:
			for seed in [3, 40, 517]:
				var w: Node3D = load("res://scripts/world3d/farm_world.gd").new()
				var at := Vector3(5.5, 0, 7.5)
				var sprays: Array = trees.place_crowned(w, at, kind, season, seed)
				var bad := 0
				var reach := 0.0
				var top := 0.0
				var tones := {}
				var florets := 0
				var cards := 0
				var trunk_r := 0.0
				for n in w.get_children():
					if not n is MeshInstance3D:
						continue
					var mat: StandardMaterial3D = n.material_override
					if mat == null or mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
						bad += 1
						continue
					var arr: Array = n.mesh.surface_get_arrays(0)
					var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
					var cols = arr[Mesh.ARRAY_COLOR]
					if mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:   # leaf cards: both faces drawn, lit as their lump
						cards += 1
						check(mat.cull_mode == BaseMaterial3D.CULL_DISABLED and mat.albedo_texture != null and n.has_meta("crown"), "crowned %s: leaf cards cut out, both faces" % kind)
						continue
					for i in range(0, v.size(), 3):
						var c := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
						if c.length() > 1e-9 and c.dot(nm[i]) >= 0.0:
							bad += 1
					for i in v.size():
						var q: Vector3 = n.transform * v[i]
						reach = maxf(reach, Vector2(q.x - at.x, q.z - at.z).length())
						top = maxf(top, q.y)
						if q.y > 0.15 and q.y < 0.9 and n in sprays:
							bad += 1   # no spray hangs down by the trunk's foot
						if q.y > 0.3 and q.y < 0.8 and not n in sprays and mat.albedo_color == trees.bark_of(kind):
							trunk_r = maxf(trunk_r, Vector2(q.x - at.x, q.z - at.z).length())
					if n in sprays:
						check(mat.vertex_color_use_as_albedo and cols != null and (cols as PackedColorArray).size() == v.size(), "crowned %s: a spray of vertex colours" % kind)
						for c in cols:
							tones[c.to_html(false)] = true
							if c.is_equal_approx(trees.FLORET):
								florets += 1
				var what := "%s in %s (seed %d)" % [kind, season, seed]
				var wide: float = {"sakura": 1.5, "maple": 1.3, "ginkgo": 1.05}[kind]
				var high: float = {"sakura": 3.05, "maple": 2.3, "ginkgo": 3.4}[kind]
				check(bad == 0 and reach < wide and top < high, "crowned %s: %d faults, reaches %.2f, %.2f high" % [what, bad, reach, top])
				check(kind != "sakura" or (reach > 1.2 and top > 2.6), "crowned %s: grand, reaching %.2f, %.2f high" % [what, reach, top])
				check(kind != "maple" or (reach > 0.95 and top < 2.3 and reach * 2.0 > top), "crowned %s: a wide low umbrella, %.2f round, %.2f high" % [what, reach, top])
				check(kind != "ginkgo" or (top > 2.9 and reach < 1.05), "crowned %s: tall and upright, %.2f high, %.2f round" % [what, top, reach])
				var golds := 0
				for n in w.get_children():
					if n is MeshInstance3D and n.material_override.albedo_color == trees.GINKGO_LEAF:
						golds += 1
				check((golds > 0) == (kind == "ginkgo" and season == "fall"), "crowned %s: the gold carpet of fallen leaves only under a ginkgo in fall" % what)
				check(sprays.size() == {"sakura": trees.LIMBS + 1, "maple": 7, "ginkgo": 10}[kind] and tones.size() > 12, "crowned %s: %d sprays, %d tones" % [what, sprays.size(), tones.size()])
				check((florets > 0) == (kind == "sakura" and season == "spring"), "crowned %s: florets %d" % [what, florets])
				check(cards == sprays.size(), "crowned %s: leaf cards round every spray (%d)" % [what, cards])
				check(trunk_r > 0.08 and trunk_r < 0.14, "crowned %s: the old trunk under the crown (%.3f)" % [what, trunk_r])
				var sway = w.get_node("WindSway")
				check(sway.count_of("crown") == sprays.size(), "crowned %s: every spray in the Sway" % what)
				var lm: StandardMaterial3D = (sprays[0] as MeshInstance3D).material_override
				var uvs = (sprays[0] as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
				check(lm.albedo_texture != null and lm.vertex_color_use_as_albedo and lm.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST
					and uvs != null and (uvs as PackedVector2Array).size() > 0, "crowned %s: its leaf tile laid on the sprays, crisp" % what)
				if seed == 3:
					var first: Transform3D = sprays[0].transform
					var moved := 0.0
					var most := 0.0
					for wind in [0.0, 0.9]:
						sway.wind = wind
						for t in [0.0, 0.7, 1.9, 3.3]:
							sway.pose(t)
							var tip: Vector3 = (sprays[0] as Node3D).transform * Vector3(0.4, 0.5, 0)
							most = maxf(most, tip.distance_to(first * Vector3(0.4, 0.5, 0)))
							moved = maxf(moved, (sprays[0] as Node3D).transform.basis.x.distance_to(first.basis.x))
					check(moved > 0.01 and most < 0.25, "crowned %s: the sprays stir (%.3f) and stay near rest (%.3f)" % [what, moved, most])
					sway.wind = 0.0
					sway.pose(0.0)
					var calm_a: Basis = (sprays[1] as Node3D).basis
					sway.pose(1.3)
					check(not (sprays[1] as Node3D).basis.is_equal_approx(calm_a), "crowned %s: a spray stirs even in a calm" % what)
				w.free()


## The leaf and blossom tiles (FoliageArt): 32 x 32, opaque; a leaf tile grey (the tree's colour comes
## from its vertices) with lit leaves and darker gaps; the cherry in bloom's in colour with petals,
## deep pink hearts and gaps; the pattern runs on across the tile's edges (it repeats).
func _foliage_tiles() -> void:
	var fa: GDScript = load("res://scripts/art/foliage_art.gd")
	for kind in ["sakura", "maple", "ginkgo"]:
		for season in ["spring", "summer", "fall"]:
			var img: Image = fa.make(kind, season)
			var lit := 0
			var gap := 0
			var hearts := 0
			var petals := 0
			var grey := true
			for y in 32:
				for x in 32:
					var c := img.get_pixel(x, y)
					if c.a < 1.0:
						grey = false
					var near := func(k: Color) -> bool: return Vector3(c.r - k.r, c.g - k.g, c.b - k.b).length() < 0.01
					if near.call(fa.HEART):
						hearts += 1
					if near.call(fa.PETAL) or near.call(fa.PETAL_SHADE):
						petals += 1
					if absf(c.r - c.g) > 0.01 or absf(c.g - c.b) > 0.01:
						grey = false
					if c.r >= 0.8:
						lit += 1
					if absf(c.r - fa.GAP) < 0.01:
						gap += 1
			var what := "%s in %s" % [kind, season]
			check(img.get_size() == Vector2i(32, 32), "foliage %s: a 32 x 32 tile" % what)
			var tuft: Image = fa.edge(kind, season)
			var solid := 0
			for y in fa.EDGE:
				for x in fa.EDGE:
					if tuft.get_pixel(x, y).a > 0.5:
						solid += 1
			check(tuft.get_pixel(0, 7).a < 0.5 or tuft.get_pixel(7, 7).a < 0.5, "foliage %s: the edge tuft cut out round its leaves" % what)
			check(solid >= 18 and solid <= 56, "foliage %s: an edge tuft of leaves, clear between (%d of 64)" % [what, solid])
			if kind == "sakura" and season == "spring":
				check(hearts >= 20 and petals >= 200 and not grey, "foliage %s: flowers with deep pink hearts (%d petals, %d hearts)" % [what, petals, hearts])
			else:
				check(grey and lit >= 400 and gap >= 60, "foliage %s: grey leaves (%d lit) over darker gaps (%d)" % [what, lit, gap])


## The outdoor small props (OutdoorProps): bamboo, well, jizo, woodpile and river rock are lit
## meshes (no boxes / cylinders left in their cells), inside their cells, the faces turned out,
## the snow skins only where snow lies, the bamboo's colours by season, one mesh a clump
## (shared look, own yaw) swaying about its foot without leaving its cell.
func _outdoor_props() -> void:
	var op: GDScript = load("res://scripts/world3d/outdoor_props.gd")
	var g: Node = root.get_node("Game")
	var faults := func(w: Node3D) -> Dictionary:
		var out := {"bad": 0, "tris": 0, "lo": Vector3(1e9, 1e9, 1e9), "hi": Vector3(-1e9, -1e9, -1e9), "snow": 0, "unlit": 0, "prim": 0}
		for n in w.get_children():
			if not n is MeshInstance3D:
				continue
			if not n.mesh is ArrayMesh:
				out.prim += 1
				continue
			var mat: Material = n.material_override
			if mat is ShaderMaterial:
				out.snow += 1
			elif mat is StandardMaterial3D and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				out.unlit += 1
			var arr: Array = n.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in range(0, v.size(), 3):
				out.tris += 1
				var c := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
				if c.length() > 1e-9 and c.dot(nm[i]) >= 0.0:
					out.bad += 1
			for q in v:
				var gq: Vector3 = n.transform * q
				out.lo = out.lo.min(gq)
				out.hi = out.hi.max(gq)
		return out
	var mid := Vector3(5.5, 0, 7.5)
	var new_world := func() -> Node3D:
		return load("res://scripts/world3d/farm_world.gd").new()
	# Bamboo: a clump is one lit mesh at its cell's middle, a grove's tall culms (CULM_TALL), nodes
	# and leaves in the season's colours, snow only where it lies, the crowns reaching a little
	# over the neighbouring cells (the stands close up into one).
	var seen_culm := {}
	for season in ["spring", "summer", "fall", "winter"]:
		for snow in [false, true]:
			var w: Node3D = new_world.call()
			op.bamboo(w, mid, Vector2i(5, 7), season, snow)
			var f: Dictionary = faults.call(w)
			var rows: Dictionary = op.BAMBOO[season]
			var meshes := w.get_children().filter(func(n): return n is MeshInstance3D)
			var body: MeshInstance3D = meshes[0]
			var cols: PackedColorArray = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			var culm := 0
			var node := 0
			var leaf := 0
			for col in cols:
				var rc: Color = rows.culm
				culm += 1 if absf(col.r - rc.r) < 0.08 and absf(col.g - rc.g) < 0.08 and absf(col.b - rc.b) < 0.08 else 0
				node += 1 if col.is_equal_approx(rows.node) else 0
				leaf += 1 if rows.leaves.any(func(l): return col.is_equal_approx(l)) else 0
			check(meshes.size() == (2 if snow else 1) and f.prim == 0 and f.unlit == 0 and f.bad == 0 and f.snow == (1 if snow else 0),
				"bamboo (%s, snow %s): %d mesh(es), %d primitives, %d unlit, %d facing faults, %d snow" % [season, snow, meshes.size(), f.prim, f.unlit, f.bad, f.snow])
			check(body.position == mid and body.material_override.vertex_color_use_as_albedo and node >= 40 and leaf >= 100 and culm >= 40,
				"bamboo (%s): at its cell, %d culm / %d node ring / %d leaf vertices" % [season, culm, node, leaf])
			check(f.hi.y > op.CULM_TALL.x and f.hi.y < op.CULM_TALL.y + 0.3 and f.lo.y >= -0.02 and f.lo.x > mid.x - 1.25 and f.hi.x < mid.x + 1.25 and f.lo.z > mid.z - 1.25 and f.hi.z < mid.z + 1.25,
				"bamboo (%s): %.2f..%.2f high, x %.2f..%.2f, z %.2f..%.2f" % [season, f.lo.y, f.hi.y, f.lo.x - mid.x, f.hi.x - mid.x, f.lo.z - mid.z, f.hi.z - mid.z])
			if snow:
				check(meshes[1].material_override in w._snow_mats, "bamboo (%s): snow skin driven by set_snow" % season)
			seen_culm[season] = rows.culm
			w.free()
	check(seen_culm["spring"] != seen_culm["summer"] and seen_culm["summer"] != seen_culm["fall"] and seen_culm["fall"] != seen_culm["winter"], "bamboo: a colour for each season")
	# The brushwood fence along a grove's path: on the edges facing a path only, low, just
	# inside the cell, lit, not in the wind; none with no path beside.
	var fw: Node3D = new_world.call()
	var sides: Array[Vector2i] = [Vector2i(0, 1)]
	var fence: MeshInstance3D = op.brush_fence(fw, mid, sides)
	var ff: Dictionary = faults.call(fw)
	check(fence != null and fence.has_meta("fence") and ff.prim == 0 and ff.unlit == 0 and ff.bad == 0
		and ff.hi.y > 0.45 and ff.hi.y < 0.8 and ff.lo.z > mid.z + 0.35 and ff.hi.z < mid.z + 0.55 and ff.lo.x > mid.x - 0.56 and ff.hi.x < mid.x + 0.56,
		"bamboo: the brushwood fence along the +z edge, %.2f high, z %.2f..%.2f" % [ff.hi.y, ff.lo.z - mid.z, ff.hi.z - mid.z])
	check(op.brush_fence(fw, mid, [] as Array[Vector2i]) == null and op._sway(fw).count() == 0, "bamboo: no fence with no path beside; the fence is not in the wind")
	fw.free()
	var town := MapManager.data("town")
	var MW: GDScript = load("res://scripts/world3d/map_world.gd")
	check(MW.fence_sides(town, Vector2i(20, 13)) == ([Vector2i(0, -1)] as Array[Vector2i]) and MW.fence_sides(town, Vector2i(20, 10)) == ([Vector2i(0, 1)] as Array[Vector2i])
		and MW.fence_sides(town, Vector2i(20, 7)).is_empty(), "bamboo: the village's grove fences the bamboo path on both sides, none inside the stand")
	# The grove is a stand, not a scatter: the path's two sides full of clumps along its length.
	var grove := {}
	for q in town.props:
		if q.kind == "bamboo":
			grove[Vector2i(q.cell)] = true
	var lined := range(12, 24).all(func(x): return grove.has(Vector2i(x, 10)) and grove.has(Vector2i(x, 13)))
	var deep := range(5, 11).all(func(y): return grove.has(Vector2i(16, y))) and grove.has(Vector2i(16, 3)) and not grove.has(Vector2i(16, 4))
	var lane := range(13, 24).all(func(y): return grove.has(Vector2i(10, y)))
	check(lined and deep and lane, "bamboo: the village's grove lines the path x 12-23 both sides, six deep north of it (row 4 kept open: the walk west), and the west lane down to the gorge path")
	# A bamboo clump in the way fades nearly clear (Occluders.THIN), more than a house (FADED).
	var Occ: GDScript = load("res://scripts/world3d/occluders.gd")
	var oc: RefCounted = Occ.new()
	var stalk := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1, 4, 1)
	stalk.mesh = bm
	stalk.position = Vector3(0, 2, 2)
	stalk.material_override = StandardMaterial3D.new()
	oc.add([stalk], "", Occ.THIN)
	oc.update(Vector3.ZERO, Vector3(0, 0.5, 1).normalized(), 1.0)
	check(Occ.THIN > Occ.FADED and is_equal_approx(oc.fade_of(0), Occ.THIN), "bamboo: a clump in front of the farmer fades to %.2f" % oc.fade_of(0))
	stalk.free()
	# Many clumps: the same shapes shared, each its own yaw; the sway leans them about their
	# feet and never moves a foot.
	var w: Node3D = new_world.call()
	for i in 6:
		op.bamboo(w, Vector3(i + 0.5, 0, 0.5), Vector2i(i, 0), "summer", false)
	var sway: Node = w.get_node(op.SWAY)
	var first: MeshInstance3D = w.get_children().filter(func(n): return n is MeshInstance3D)[0]
	var shapes := {}
	for n in w.get_children():
		if n is MeshInstance3D:
			shapes[n.mesh] = true
	check(sway.count() == 6 and shapes.size() <= op.CLUMP_LOOKS and shapes.size() >= 2, "bamboo: 6 clumps, %d shared shapes, one sway" % shapes.size())
	var before: Basis = first.basis
	sway.pose(0.7)
	var moved: bool = first.basis != before
	var at := first.position
	sway.pose(2.9)
	check(moved and first.position == at and absf(sway.angle_of(0)) <= 0.0281, "bamboo: the sway leans a clump (%s) about its foot, at most 0.028 rad" % moved)
	w.free()
	# The small props alone: all lit meshes inside their cells.
	var cell := Rect2(5, 7, 1, 1)
	for kind in ["well", "jizo", "river_rock"]:
		for snow in [false, true]:
			var pw: Node3D = new_world.call()
			match kind:
				"well": op.well(pw, mid)
				"jizo": op.jizo(pw, mid, snow)
				_: op.river_rock(pw, mid, snow)
			var f: Dictionary = faults.call(pw)
			var inside: bool = f.lo.x >= cell.position.x - 0.03 and f.hi.x <= cell.end.x + 0.03 and f.lo.z >= cell.position.y - 0.03 and f.hi.z <= cell.end.y + 0.03
			var want_snow: bool = snow or kind == "well"   # the well's roof always carries its snow layer
			check(f.prim == 0 and f.unlit == 0 and f.bad == 0 and f.tris > 100 and inside and (f.snow > 0) == want_snow,
				"%s (snow %s): %d tris, %d primitives, %d unlit, %d facing faults, inside %s, %d snow" % [kind, snow, f.tris, f.prim, f.unlit, f.bad, inside, f.snow])
			if kind == "well":
				check(f.hi.y > 1.4 and f.hi.y < 1.9, "well: roof at %.2f" % f.hi.y)
			elif kind == "jizo":
				check(f.hi.y > 0.6 and f.hi.y < 0.8, "jizo: %.2f high" % f.hi.y)
			else:
				check(f.hi.y > 0.2 and f.hi.y < 0.5, "river rock: %.2f high" % f.hi.y)
			pw.free()
	for length in [1, 2]:
		var r := Rect2(5, 7, length, 1)
		for snow in [false, true]:
			var pw: Node3D = new_world.call()
			op.woodpile(pw, r, Vector3(r.get_center().x, 0, r.get_center().y), snow)
			var f: Dictionary = faults.call(pw)
			var inside: bool = f.lo.x >= r.position.x - 0.03 and f.hi.x <= r.end.x + 0.03 and f.lo.z >= r.position.y - 0.03 and f.hi.z <= r.end.y + 0.03
			check(f.prim == 0 and f.unlit == 0 and f.bad == 0 and f.tris > 200 and inside and (f.snow > 0) == snow and f.hi.y > 0.9 and f.hi.y < 1.1,
				"woodpile %dx1 (snow %s): %d tris, %d primitives, %d facing faults, inside %s, %d snow, %.2f high" % [length, snow, f.tris, f.prim, f.bad, inside, f.snow, f.hi.y])
			pw.free()
	# Ichiro's kiln (2 x 2): lit meshes inside its cells, a low dome under its chimney, snow
	# skins only where snow lies, the two thumbprints over its mouth.
	var kr := Rect2(5, 7, 2, 2)
	for snow in [false, true]:
		var pw: Node3D = new_world.call()
		op.kiln(pw, kr, Vector3(kr.get_center().x, 0, kr.get_center().y), snow)
		var f: Dictionary = faults.call(pw)
		var inside: bool = f.lo.x >= kr.position.x - 0.03 and f.hi.x <= kr.end.x + 0.03 and f.lo.z >= kr.position.y - 0.03 and f.hi.z <= kr.end.y + 0.03
		var marks := pw.get_children().filter(func(n): return n is MeshInstance3D and n.material_override is StandardMaterial3D and n.material_override.albedo_color == Color("4a2e1c")).size()
		check(f.prim == 0 and f.unlit == 0 and f.bad == 0 and f.tris > 200 and inside and (f.snow > 0) == snow and f.hi.y > 0.95 and f.hi.y < 1.1 and marks == 2,
			"kiln (snow %s): %d tris, %d primitives, %d facing faults, inside %s, %d snow, %.2f high, %d thumbprints" % [snow, f.tris, f.prim, f.bad, inside, f.snow, f.hi.y, marks])
		pw.free()
	for i in 3:
		var spot: Vector3 = op.kiln_mark_at(kr, i)
		check(absf(spot.x - kr.get_center().x) + 0.1 < 0.47 and spot.y > 0.5 and spot.y < 0.7 and spot.z > kr.get_center().y + 0.75 and spot.z < kr.end.y,
			"thumbprint %d sits on the kiln's face over the mouth (%s)" % [i, spot])
	# The old kiln's wear: one lit mesh of cracks and a chip in a dark colour, flat on the face
	# (in the footprint, facing the front); the finished new kiln has none.
	var seam_color := Color("2e1d12")
	var seams := func(w: Node3D) -> int:
		return w.get_children().filter(func(n): return n is MeshInstance3D and n.material_override is StandardMaterial3D and n.material_override.albedo_color == seam_color).size()
	var worn_pw: Node3D = new_world.call()
	op.kiln(worn_pw, kr, Vector3(kr.get_center().x, 0, kr.get_center().y), false)
	var wf: Dictionary = faults.call(worn_pw)
	var slo := Vector3(1e9, 1e9, 1e9)
	var shi := Vector3(-1e9, -1e9, -1e9)
	for n in worn_pw.get_children():
		if n is MeshInstance3D and n.mesh is ArrayMesh and n.material_override is StandardMaterial3D and n.material_override.albedo_color == seam_color:
			for v in n.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				slo = slo.min(v)
				shi = shi.max(v)
	check(seams.call(worn_pw) == 1 and wf.bad == 0 and wf.prim == 0 and wf.unlit == 0 and slo.x > kr.position.x and shi.x < kr.end.x
		and slo.z > kr.get_center().y + 0.7 and shi.z < kr.end.y and slo.y > 0.2 and shi.y < 0.7,
		"the old kiln's cracks and chip: one lit mesh of seams on the face (%s .. %s)" % [slo, shi])
	worn_pw.free()
	var new_pw: Node3D = new_world.call()
	op.kiln(new_pw, kr, Vector3(kr.get_center().x, 0, kr.get_center().y), false, [1], false)
	check(seams.call(new_pw) == 0, "the finished new kiln has no cracks")
	new_pw.free()
	var bw: Node3D = new_world.call()
	op.jizo_bibs(bw, mid)
	var bf: Dictionary = faults.call(bw)
	check(bf.prim == 0 and bf.unlit == 0 and bf.bad == 0 and bf.lo.x > 5.3 and bf.hi.x < 5.7 and bf.lo.z > 7.39 and bf.hi.z < 7.7
		and bf.lo.y > 0.15 and bf.hi.y < 0.5, "the jizo's new bib and tie: lit meshes on his chest and neck (%s .. %s)" % [bf.lo, bf.hi])
	bw.free()
	# On the maps: no box or cylinder left in the cells of these props, and a bamboo mesh for
	# every clump in the data.
	var spots := {"hill": ["bamboo"], "kaminoda": ["well", "jizo", "woodpile", "bamboo"], "river": ["river_rock"],
		"minamino": ["well", "jizo", "woodpile", "bamboo", "hen_barn", "ditch"], "sakurazaka": ["jizo", "woodpile", "bamboo", "kiln"]}
	for id in spots:
		var m: Node3D = load("res://scripts/world3d/map_world.gd").new()
		m.build(MapManager.data(id))
		var stray := 0
		var clumps := 0
		var rects: Array[Rect2] = []
		for p in MapManager.data(id).props:
			if str(p.kind) in spots[id]:
				rects.append(Rect2(Vector2(p.cell), Vector2(p.get("size", [1, 1]))))
		for n in m.get_children():
			if n is MeshInstance3D and n.mesh is ArrayMesh and n.material_override is StandardMaterial3D and n.material_override.vertex_color_use_as_albedo 					and not n.has_meta("fence") and not n.has_meta("crown") and not n.has_meta("tint"):
				clumps += 1
			if n is MeshInstance3D and (n.mesh is BoxMesh or n.mesh is CylinderMesh or n.mesh is SphereMesh):
				var q: Vector3 = n.position
				for r in rects:
					if r.has_point(Vector2(q.x, q.z)) and q.y < 1.6:
						stray += 1
		var want_clumps: int = MapManager.data(id).props.filter(func(p): return p.kind == "bamboo").size()
		check(clumps == want_clumps and stray == 0, "%s: %d bamboo meshes for %d clumps, %d boxes / cylinders left in the props' cells" % [id, clumps, want_clumps, stray])
		m.free()


## What a built world holds: mesh instances only as ArrayMeshes (no BoxMesh / cylinder / sphere
## left), triangles facing their normals, the bounds in world space, the snow-driven skins and
## the unshaded (glow) ones.
func _mesh_report(w: Node3D) -> Dictionary:
	var out := {"bad": 0, "tris": 0, "lo": Vector3(1e9, 1e9, 1e9), "hi": Vector3(-1e9, -1e9, -1e9), "snow": 0, "unlit": 0, "prim": 0}
	for n in w.get_children():
		if not n is MeshInstance3D:
			continue
		if not n.mesh is ArrayMesh:
			out.prim += 1
			continue
		var mat: Material = n.material_override
		if mat is ShaderMaterial:
			out.snow += 1
		elif mat is StandardMaterial3D and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			out.unlit += 1
		var arr: Array = n.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in range(0, v.size(), 3):
			out.tris += 1
			var c := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
			if c.length() > 1e-9 and c.dot(nm[i]) >= 0.0:
				out.bad += 1
		for q in v:
			var gq: Vector3 = n.transform * q
			out.lo = out.lo.min(gq)
			out.hi = out.hi.max(gq)
	return out


## The farm's bamboo fence and the New Year bamboo as lit meshes: no box or cylinder left, faces
## turned out, the fence on its line (posts at the border cells' middles, 0.64 high, rails and
## canes inside them), cut at the gate, snow skins driven by set_snow; the kadomatsu with three
## cut culms of different heights (a pale cut face each), node rings, pine, snow only where it
## lies, and inside its cell.
func _bamboo_pieces() -> void:
	var fm: GDScript = load("res://scripts/world3d/festival_meshes.gd")
	var farm_script: GDScript = load("res://scripts/world3d/farm_world.gd")
	var W := float(FarmGrid.W)
	var H := float(FarmGrid.H)
	var counts := []
	for gate in [false, true]:
		var w: Node3D = farm_script.new()
		if gate:
			w.gaps.append(Vector2i(0, 5))
		w._make_fence()
		var rep: Dictionary = _mesh_report(w)
		counts.append(rep.tris)
		var snow_ok: bool = rep.snow == 1 and w.get_children().all(func(n): return not (n is MeshInstance3D and n.material_override is ShaderMaterial) or n.material_override in w._snow_mats)
		check(rep.prim == 0 and rep.unlit == 0 and rep.bad == 0 and rep.tris > 20000 and snow_ok,
			"fence (gate %s): %d tris, %d primitives, %d unlit, %d facing faults, snow skin driven %s" % [gate, rep.tris, rep.prim, rep.unlit, rep.bad, snow_ok])
		check(rep.lo.x > 0.5 - 0.15 and rep.hi.x < W - 0.5 + 0.15 and rep.lo.z > 0.5 - 0.15 and rep.hi.z < H - 0.5 + 0.15 and rep.lo.y >= -0.02
			and rep.hi.y > 0.66 and rep.hi.y < 0.72, "fence line and height: x %.2f..%.2f, z %.2f..%.2f, y %.2f..%.2f" % [rep.lo.x, rep.hi.x, rep.lo.z, rep.hi.z, rep.lo.y, rep.hi.y])
		var in_gate := 0
		for n in w.get_children():
			if n is MeshInstance3D and n.mesh is ArrayMesh:
				for q in n.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					if absf(q.x - 0.5) < 0.2 and q.z > 5.0 and q.z < 6.0:
						in_gate += 1
		check((in_gate == 0) == gate, "fence: %d vertices in the gate cell (gate %s)" % [in_gate, gate])
		w.free()
	check(counts[1] < counts[0], "fence: the gate takes pieces out (%d < %d tris)" % [counts[1], counts[0]])
	var mid := Vector3(5.5, 0, 7.5)
	for snow in [false, true]:
		var w: Node3D = farm_script.new()
		fm.kadomatsu(w, mid, snow)
		var rep: Dictionary = _mesh_report(w)
		var cut := 0
		var rings := 0
		for n in w.get_children():
			if not n is MeshInstance3D:   # the world's WindSway
				continue
			var mat: Material = n.material_override
			if mat is StandardMaterial3D and mat.albedo_color.is_equal_approx(Color("d8e8b0")):
				cut += n.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
			if mat is StandardMaterial3D and mat.albedo_color.is_equal_approx(fm.KADO_NODE):
				rings += n.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
		check(rep.prim == 0 and rep.unlit == 0 and rep.bad == 0 and rep.tris > 600 and rep.snow == (6 if snow else 0),
			"kadomatsu (snow %s): %d tris, %d primitives, %d unlit, %d facing faults, %d snow skins" % [snow, rep.tris, rep.prim, rep.unlit, rep.bad, rep.snow])
		check(cut == 3 * 8 * 3 and rings >= 3 * 96 and rep.hi.y > 1.3 and rep.hi.y < 1.45 and rep.lo.y >= -0.03
			and rep.lo.x > mid.x - 0.6 and rep.hi.x < mid.x + 0.6 and rep.lo.z > mid.z - 0.6 and rep.hi.z < mid.z + 0.6,
			"kadomatsu: 3 cut faces (%d verts), %d node ring vertices, %.2f..%.2f high, inside its cell" % [cut, rings, rep.lo.y, rep.hi.y])
		w.free()


## The farm-country props (FieldProps): the drying rack, the kitchen garden and the board fence
## as lit meshes on every map that has them, inside their cells and as high as the boxes were,
## their faces turned out, no box left on the maps, snow only where it lies, the fall straw on
## the rack, the winter garden bare.
func _field_props() -> void:
	var fp: GDScript = load("res://scripts/world3d/field_props.gd")
	var new_world := func() -> Node3D:
		return load("res://scripts/world3d/farm_world.gd").new()
	var tris := {}
	var seen := {}
	for id in ["kaminoda", "minamino", "sakurazaka", "town"]:
		for p in MapManager.data(id).props:
			var kind := str(p.kind)
			if not kind in ["hasa", "garden", "wood_fence"]:
				continue
			seen[kind] = true
			var r := Rect2(Vector2(p.cell), Vector2(p.get("size", [1, 1])))
			var mid := Vector3(r.get_center().x, 0, r.get_center().y)
			for season in ["spring", "fall", "winter"]:
				for snow in [false, true]:
					var w: Node3D = new_world.call()
					match kind:
						"hasa": fp.hasa(w, r, mid, season, snow)
						"garden": fp.garden(w, r, mid, season, snow)
						_: fp.board_fence(w, r, mid, snow)
					var f: Dictionary = _mesh_report(w)
					var inside: bool = f.lo.x >= r.position.x - 0.03 and f.hi.x <= r.end.x + 0.03 and f.lo.z >= r.position.y - 0.03 and f.hi.z <= r.end.y + 0.03
					var high := {"hasa": [1.4, 1.5], "garden": [0.12, 0.45], "wood_fence": [0.68, 0.78]}[kind] as Array
					check(f.prim == 0 and f.unlit == 0 and f.bad == 0 and f.tris > 50 and inside and f.lo.y >= -0.01 and f.hi.y > high[0] and f.hi.y < high[1] and (f.snow > 0) == snow,
						"%s %s %s (%s, snow %s): %d tris, %d primitives, %d unlit, %d facing faults, inside %s, %.2f..%.2f high, %d snow" % [id, kind, r, season, snow, f.tris, f.prim, f.unlit, f.bad, inside, f.lo.y, f.hi.y, f.snow])
					if not snow:
						tris["%s|%s|%d|%d" % [kind, season, r.size.x, r.size.y]] = f.tris
					w.free()
	check(seen.size() == 3, "all three kinds sit on the maps checked (%s)" % [seen.keys()])
	var hasa_key := func(season: String) -> int:
		for k in tris:
			if k.begins_with("hasa|" + season):
				return tris[k]
		return 0
	check(hasa_key.call("fall") > hasa_key.call("spring") + 1000, "the rack carries sheaves in fall (%d tris against %d in spring)" % [hasa_key.call("fall"), hasa_key.call("spring")])
	var garden_key := func(season: String) -> int:
		for k in tris:
			if k.begins_with("garden|" + season):
				return tris[k]
		return 0
	check(garden_key.call("winter") < garden_key.call("spring") / 2 and garden_key.call("winter") > 20, "the garden is bare in winter (%d tris against %d in spring)" % [garden_key.call("winter"), garden_key.call("spring")])
	# On the maps themselves: no box left in the cells of these props.
	for id in ["kaminoda", "minamino"]:
		var m: Node3D = load("res://scripts/world3d/map_world.gd").new()
		m.build(MapManager.data(id))
		var rects: Array[Rect2] = []
		for p in MapManager.data(id).props:
			if str(p.kind) in ["hasa", "garden", "wood_fence"]:
				rects.append(Rect2(Vector2(p.cell), Vector2(p.get("size", [1, 1]))))
		var stray := 0
		for n in m.get_children():
			if n is MeshInstance3D and (n.mesh is BoxMesh or n.mesh is CylinderMesh or n.mesh is SphereMesh):
				for r in rects:
					if r.has_point(Vector2(n.position.x, n.position.z)) and n.position.y < 1.6:
						stray += 1
		check(not rects.is_empty() and stray == 0, "%s: %d boxes / cylinders left in the cells of %d racks, gardens and fences" % [id, stray, rects.size()])
		m.free()


## The festival decorations (FestivalMeshes): every prop of every festival as lit meshes only
## (the paper of the lanterns and the flame unshaded), faces turned out, near their cells and as
## tall as before, the lights (glows) listed as before (the wares: `_stall_wares`).
func _festival_meshes() -> void:
	var fprops: GDScript = load("res://scripts/world3d/festival_props.gd")
	var kinds := {}
	var tall := {"stall": [1.5, 1.9], "judge_table": [1.25, 1.4], "lantern_line": [1.85, 2.0], "drum_stage": [1.5, 1.8], "moon_table": [0.6, 0.8],
		"pampas": [1.3, 1.6], "paper_lantern": [1.4, 1.6], "kadomatsu": [1.2, 1.45], "bonfire": [0.5, 0.9], "mochi_usu": [0.8, 1.0],
		"race_flag": [1.6, 1.8], "picnic_mat": [0.1, 0.25], "red_mat": [0.1, 0.25]}
	for fest in Festivals.all():
		var data: Dictionary = Festivals.get_festival(fest)
		for p in data.get("props", []):
			var kind := str(p.kind)
			if not tall.has(kind):
				continue
			var fpn: Node3D = fprops.new(str(data.get("map", "town")))
			fpn.festival = fest
			fpn._make(p)
			var r := Rect2(Vector2(p.cell[0], p.cell[1]), Vector2(p.get("size", [1, 1])[0], p.get("size", [1, 1])[1]))
			var rep: Dictionary = _mesh_report(fpn)
			var near: bool = rep.lo.x >= r.position.x - 0.6 and rep.hi.x <= r.end.x + 0.6 and rep.lo.z >= r.position.y - 0.7 and rep.hi.z <= r.end.y + 0.7
			var band: Array = tall[kind]
			kinds[kind] = true
			check(rep.prim == 0 and rep.bad == 0 and rep.tris > 100 and near and rep.lo.y >= -0.03 and rep.hi.y >= band[0] and rep.hi.y <= band[1],
				"%s %s at %s: %d tris, %d primitives, %d facing faults, near its cell %s, %.2f..%.2f high" % [fest, kind, r, rep.tris, rep.prim, rep.bad, near, rep.lo.y, rep.hi.y])
			var glowing: bool = kind in ["stall", "lantern_line", "drum_stage", "paper_lantern", "bonfire"]
			check((fpn.glows.size() > 0) == glowing, "%s: lights listed (%d)" % [kind, fpn.glows.size()])
			# Unshaded parts exist only on the lantern paper and the flame.
			var paper: bool = kind in ["stall", "lantern_line", "paper_lantern", "bonfire"]
			check((rep.unlit > 0) == paper, "%s: %d unshaded parts" % [kind, rep.unlit])
			fpn.free()
	check(kinds.size() >= 12, "festival kinds checked: %d" % kinds.size())


## The festival stalls' wares (StallWares): every item any stall sells has a mesh; each selling
## stall of every festival sets its stock out as one lit vertex-coloured mesh (no pictures left),
## faces turned out, on the counter top between the posts and under the curtain's hem, no taller
## than TALL; steam over each hot item, rising and fading; the wind chimes' strips blow in the
## wind with the curtain; the lights unchanged (one per stall); an item without a mesh keeps its
## picture in its slot.
func _stall_wares() -> void:
	var fprops: GDScript = load("res://scripts/world3d/festival_props.gd")
	var sw: GDScript = load("res://scripts/world3d/stall_wares.gd")
	var stalls := 0
	for fest in Festivals.all():
		var data: Dictionary = Festivals.get_festival(fest)
		for s in Festivals.stalls(fest):
			var items: Array = s.get("stock", []).map(func(it: Dictionary) -> String: return str(it.item))
			var no_look := items.filter(func(it: String) -> bool: return not sw.has_look(it))
			check(no_look.is_empty(), "%s: every ware has a mesh (%s without)" % [fest, no_look])
			var prop: Dictionary = {}
			for p in data.get("props", []):
				if str(p.kind) == "stall" and Festivals.stall_of_prop(fest, p) == s:
					prop = p
			if prop.is_empty():
				check(false, "%s: the stall at %s has a prop" % [fest, s.cell])
				continue
			stalls += 1
			var fpn: Node3D = fprops.new(str(data.get("map", "town")))
			fpn.festival = fest
			fpn._make(prop)
			var r := Rect2(Vector2(prop.cell[0], prop.cell[1]), Vector2(prop.size[0], prop.size[1]))
			var mid := Vector3(r.get_center().x, 0, r.get_center().y)
			var sprites := fpn.get_children().filter(func(n): return n is Sprite3D).size()
			var ware_meshes := fpn.get_children().filter(func(n): return n is MeshInstance3D and n.has_meta("wares"))
			var steams := fpn.get_children().filter(func(n): return n is Node3D and n.has_method("strength"))
			var hot := items.filter(func(it: String) -> bool: return it in sw.STEAMING).size()
			check(sprites == 0 and ware_meshes.size() == 1 and fpn.wares == items.size(),
				"%s %s: %d pictures, %d ware meshes, %d wares counted (%d sold)" % [fest, s.get("id", ""), sprites, ware_meshes.size(), fpn.wares, items.size()])
			if ware_meshes.size() != 1:
				fpn.free()
				continue
			var mi: MeshInstance3D = ware_meshes[0]
			var mat: StandardMaterial3D = mi.material_override
			var arr: Array = mi.mesh.surface_get_arrays(0)
			var lo := Vector3(1e9, 1e9, 1e9)
			var hi := -lo
			var bad := 0
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in range(0, v.size(), 3):
				var c := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
				if c.length() > 1e-9 and c.dot(nm[i]) >= 0.0:
					bad += 1
			for q in v:
				lo = lo.min(q)
				hi = hi.max(q)
			var colours := {}
			for c in (arr[Mesh.ARRAY_COLOR] as PackedColorArray):
				colours[c.to_html(false)] = true
			check(mi.get_meta("wares") == items and mat.vertex_color_use_as_albedo and mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED
					and colours.size() >= 6 and bad == 0 and v.size() / 3 > 300,
				"%s %s: wares %s as one lit mesh, %d tris, %d colours, %d facing faults" % [fest, s.get("id", ""), mi.get_meta("wares"), v.size() / 3, colours.size(), bad])
			var wd := r.size.x - 0.2   # FestivalMeshes.stall: posts at mid.x +- wd / 2, the counter top z -0.43..0.23
			var on_counter: bool = lo.y >= sw.COUNTER_TOP - 0.03 and hi.y <= sw.COUNTER_TOP + sw.TALL and hi.y < 1.25 - 0.2 \
				and lo.x >= mid.x - wd / 2 + 0.03 and hi.x <= mid.x + wd / 2 - 0.03 and lo.z >= mid.z - 0.43 and hi.z <= mid.z + 0.23
			check(on_counter, "%s %s: wares on the counter, x %.2f..%.2f (posts %.2f / %.2f), y %.3f..%.3f, z %.2f..%.2f (counter %.2f..%.2f)" % [
				fest, s.get("id", ""), lo.x, hi.x, mid.x - wd / 2, mid.x + wd / 2, lo.y, hi.y, lo.z, hi.z, mid.z - 0.43, mid.z + 0.23])
			check(steams.size() == hot, "%s %s: steam over %d hot wares (%d)" % [fest, s.get("id", ""), hot, steams.size()])
			for st in steams:
				var before: Vector3 = st.get_child(0).position
				var a0: float = st.strength()
				st._process(0.4)
				check(st.get_child(0).position != before and st.strength() > 0.0 and st.strength() <= 3 * 0.6 and a0 > 0.0,
					"%s: steam moves and fades (%.2f then %.2f)" % [fest, a0, st.strength()])
			check(fpn.glows.size() == 1 and fpn.glows[0].pool == "stall", "%s %s: the stall's one light (%d)" % [fest, s.get("id", ""), fpn.glows.size()])
			var sway: Node = fpn.get_node_or_null("WindSway")   # OutdoorProps.SWAY
			var cloth: int = sway.count_of("cloth") if sway != null else 0
			var strips := 2 if "keep:wind_chime" in items else 0
			var pieces := maxi(2, int((r.size.x - 0.2) / 0.3))
			check(cloth == pieces + strips, "%s %s: %d cloth pieces in the wind (curtain %d, chime strips %d)" % [fest, s.get("id", ""), cloth, pieces, strips])
			fpn.free()
	check(stalls >= 7, "selling stalls checked: %d" % stalls)
	# The stalls that sell nothing set out a display (goldfish tub, masks): one lit mesh on the counter,
	# under TALL, clear of the posts and the lantern, no shop; the goldfish swim and wiggle in the tub.
	var shown := {}
	for fest in Festivals.all():
		var data: Dictionary = Festivals.get_festival(fest)
		for prop in data.get("props", []):
			if str(prop.kind) != "stall" or not prop.has("display"):
				continue
			var kind := str(prop.display)
			shown[kind] = true
			check(kind in sw.DISPLAYS and Festivals.stall_of_prop(fest, prop).is_empty(), "%s: the %s display is on a stall that sells nothing" % [fest, kind])
			var dn: Node3D = fprops.new(str(data.get("map", "town")))
			dn.festival = fest
			dn._make(prop)
			var dr := Rect2(Vector2(prop.cell[0], prop.cell[1]), Vector2(prop.size[0], prop.size[1]))
			var dmid := Vector3(dr.get_center().x, 0, dr.get_center().y)
			var meshes := dn.get_children().filter(func(n): return n is MeshInstance3D and n.has_meta("display"))
			check(meshes.size() == 1 and meshes[0].get_meta("display") == kind and dn.wares == 0
				and dn.get_children().filter(func(n): return n is Sprite3D).is_empty(), "%s %s: one display mesh, no wares, no pictures (%d)" % [fest, kind, meshes.size()])
			if meshes.size() == 1:
				var arr: Array = meshes[0].mesh.surface_get_arrays(0)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				var lo := Vector3(1e9, 1e9, 1e9)
				var hi := -lo
				var bad := 0
				for i in range(0, v.size(), 3):
					var c := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
					if c.length() > 1e-9 and c.dot(nm[i]) >= 0.0:
						bad += 1
				for q in v:
					lo = lo.min(q)
					hi = hi.max(q)
				var colours := {}
				for c in (arr[Mesh.ARRAY_COLOR] as PackedColorArray):
					colours[c.to_html(false)] = true
				var wd := dr.size.x - 0.2
				var mat: StandardMaterial3D = meshes[0].material_override
				check(mat.vertex_color_use_as_albedo and mat.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED and colours.size() >= 6 and bad == 0 and v.size() / 3 > 300,
					"%s %s: a lit vertex-coloured mesh, %d tris, %d colours, %d facing faults" % [fest, kind, v.size() / 3, colours.size(), bad])
				check(lo.y >= sw.COUNTER_TOP - 0.03 and hi.y <= sw.COUNTER_TOP + sw.TALL and hi.y < 1.25 - 0.2 and lo.x >= dmid.x - wd / 2 + 0.03 and hi.x <= dmid.x + wd / 2 - 0.3
						and lo.z >= dmid.z - 0.43 and hi.z <= dmid.z + 0.23,
					"%s %s: on the counter, clear of the lantern, x %.2f..%.2f, y %.3f..%.3f, z %.2f..%.2f" % [fest, kind, lo.x, hi.x, lo.y, hi.y, lo.z, hi.z])
			var swimmers := dn.get_children().filter(func(n): return n is Node3D and n.has_method("positions"))
			check(swimmers.size() == (1 if kind == "goldfish" else 0), "%s %s: swimming fish %d" % [fest, kind, swimmers.size()])
			for sn in swimmers:
				var before: Array = sn.positions()
				sn._process(0.5)
				var after: Array = sn.positions()
				var moved := 0
				var inside := true
				var fish: Array = sn.get_children().filter(func(n): return n is MeshInstance3D and n.mesh.get_surface_count() > 0 and n.material_override.vertex_color_use_as_albedo)
				for i in before.size():
					moved += 1 if before[i] != after[i] else 0
					inside = inside and Vector2(after[i].x, after[i].z).length() < 0.185 and after[i].y < sn.WATER_Y
				check(before.size() >= 3 and moved == before.size() and inside and fish.size() == before.size(),
					"%s: %d goldfish swim round in the tub and stay under its water (%d moved)" % [fest, before.size(), moved])
				var yaw0: float = fish[0].rotation.y
				sn._process(0.3)
				check(not is_equal_approx(fish[0].rotation.y, yaw0), "%s: a goldfish wiggles as it swims" % fest)
			dn.free()
	check(shown.size() == sw.DISPLAYS.size(), "every display is used: %s" % [shown.keys()])
	check(Festivals.get_festival("lantern_night").props.filter(func(p): return p.kind == "stall").all(func(p): return p.has("display") or not Festivals.stall_of_prop("lantern_night", p).is_empty()),
		"no Lantern Night stall is bare")
	# An item with no mesh keeps its picture in its slot.
	var w: Node3D = fprops.new("town")
	w._wares(Vector3(10, 0, 7.5), Rect2(9, 7, 2, 1), {"stock": [{"item": "food:dango"}, {"item": "food:milk"}]})
	var pics := w.get_children().filter(func(n): return n is Sprite3D)
	check(w.wares == 2 and pics.size() == 1 and absf(pics[0].position.x - sw.slot(Vector3(10, 0, 7.5), Rect2(9, 7, 2, 1), 1, 2).x) < 0.001,
		"an item with no mesh keeps its picture (%d wares, %d pictures)" % [w.wares, pics.size()])
	w.free()


## Grass tufts (GrassTufts): the same tufts for a cell every time, inside it; on a map only
## on free grass cells with no prop, each carrying its cell's snow hold, the material driven
## by set_snow; the apron grows them too; none indoors; on the farm none on tilled ground,
## things or fixed cells, and tilling a cell clears its tufts.
func _grass() -> void:
	var gt: GDScript = load("res://scripts/world3d/grass_tufts.gd")
	var cells: Array[Vector2i] = []
	for i in 200:
		cells.append(Vector2i(i % 20, i / 20))
	var spots: Array = gt.spots_for(cells)
	var inside := spots.all(func(s): return Rect2(Vector2(s.cell), Vector2.ONE).grow(-0.1).has_point(Vector2(s.pos.x, s.pos.z)))
	var share := spots.size() / float(cells.size() * gt.PER_CELL) * 100.0
	check(inside and absf(share - gt.SHARE) < 10 and gt.spots_for(cells) == spots,
		"tufts inside their cells, %.0f%% of the places (%d%% wanted), the same each time" % [share, gt.SHARE])
	var tuft_cells := func(t: MultiMeshInstance3D) -> Array:
		var out := []
		for sp in t.planted:
			out.append([Vector2i(int(floor(sp.pos.x)), int(floor(sp.pos.z))), sp.hold])
		return out
	var m := MapManager.data("kaminoda")
	var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
	w.build(m)
	var bad := 0
	var hold_wrong := 0
	var rules: Dictionary = root.get_node("Game").snow_rules
	for e in tuft_cells.call(w.tufts):
		var c: Vector2i = e[0]
		if m.tile(c) != "grass" or not m.prop_at(c).is_empty() or m.is_solid(c):
			bad += 1
		if absf(e[1] - SnowLayer.map_hold(m, c, rules)) > 0.01:
			hold_wrong += 1
	var apron: Array = w.surroundings.get_children().filter(func(n): return n is MultiMeshInstance3D and n.get_script() == gt)
	check(w.tufts.multimesh.instance_count > 100 and bad == 0 and hold_wrong == 0 and w.tufts.snow_material() in w._snow_mats,
		"kaminoda: %d tufts, %d off free grass, %d with the wrong snow hold" % [w.tufts.multimesh.instance_count, bad, hold_wrong])
	check(apron.size() == 1 and apron[0].multimesh.instance_count > 100 and apron[0].snow_material() in w._snow_mats,
		"the apron past kaminoda's edge grows tufts, their snow driven")
	w.free()
	var house: Node3D = load("res://scripts/world3d/map_world.gd").new()
	house.build(MapManager.data("house"))
	check(house.tufts == null, "no grass tufts indoors")
	house.free()
	var crops: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/crops.json"))
	var farm := FarmGrid.new(crops)
	farm.generate(RandomNumberGenerator.new())
	var fw: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	fw.setup(farm)
	var on_bad := func() -> int:
		var n := 0
		for e in tuft_cells.call(fw.tufts):
			var d: Dictionary = farm.cell(e[0])
			if farm.fixed_at(e[0]) != "" or d.tilled or d.obj != FarmGrid.Obj.NONE or d.crop != "" or farm.items.has(e[0]):
				n += 1
		return n
	var grown: Array = tuft_cells.call(fw.tufts).map(func(e): return e[0])
	var target := Vector2i(-1, -1)
	for c in grown:
		if farm.can_farm(c) and farm.cell(c).obj == FarmGrid.Obj.NONE:
			target = c
			break
	check(fw.tufts.multimesh.instance_count > 100 and on_bad.call() == 0, "the farm: %d tufts, %d on tilled ground or things" % [fw.tufts.multimesh.instance_count, on_bad.call()])
	check(target != Vector2i(-1, -1) and farm.till(target), "a grassy farm cell can be tilled")
	var after: Array = tuft_cells.call(fw.tufts).map(func(e): return e[0])
	check(not target in after and on_bad.call() == 0, "tilling %s cleared its tufts" % [target])
	fw.free()


## Tall crops (CropClusters): only rice and corn past the sprout stand as clusters, the rest
## (and their seeds and sprouts) stay one sprite a cell; the plants stay inside their cell,
## the same each time, rice in nine hills (six young), corn in three stalks; the pictures are
## small single plants, ripe rice gold-eared; on the farm a cluster cell has no sprite and a
## harvest takes its plants away; the village paddies grow rice by the season (cut stubble in
## winter, with its grey-blue water patches, _paddy_winter), each plant carrying the paddy's snow
## hold, the cover driven by set_snow.
## Grass and tall crops part round the farmer (Parting): the push math, the data, the shader
## code and the `farmer` uniform reaching every tuft and crop material through FarmWorld.
func _parting() -> void:
	var pt: GDScript = load("res://scripts/world3d/parting.gd")
	var part: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/wind.json")).get("part", {})
	var radius := float(part.get("radius", 0.0))
	var bend: Dictionary = part.get("bend", {})
	check(radius >= 0.7 and radius <= 1.5 and float(bend.get("grass", 0)) > 0.0 and float(bend.get("crops", 0)) > float(bend.get("grass", 0))
		and float(part.get("dip", -1)) >= 0.0 and float(part.get("dip", 2)) <= 1.0 and float(part.get("full", -1)) >= 0.0 and float(part.get("full", 1)) < 0.8,
		"parting: data/wind.json has a radius of about a cell (%.2f), a bend for grass and a bigger one for crops, a dip 0..1, a full share under 0.8" % radius)
	var g: Dictionary = pt.rules("grass")
	var c: Dictionary = pt.rules("crops")
	check(is_equal_approx(g.radius, radius) and is_equal_approx(g.bend, float(bend.grass)) and is_equal_approx(c.bend, float(bend.crops)),
		"parting: Parting.rules reads the data (grass %.2f, crops %.2f)" % [g.bend, c.bend])
	var feet := Vector2(5.5, 5.5)
	var at := func(dx: float, dz: float) -> Vector2:
		return pt.push(feet + Vector2(dx, dz), feet, 1.0, 0.2, 0.3)
	check(at.call(1.0, 0.0) == Vector2.ZERO and at.call(0.0, 1.3) == Vector2.ZERO and at.call(-3.0, 2.0) == Vector2.ZERO,
		"parting: nothing bends from the radius out")
	var right: Vector2 = at.call(0.3, 0.0)
	var up: Vector2 = at.call(0.0, -0.3)
	var diag: Vector2 = at.call(-0.4, 0.4)
	check(right.x > 0.0 and is_zero_approx(right.y) and up.y < 0.0 and is_zero_approx(up.x) and diag.x < 0.0 and diag.y > 0.0
		and absf(diag.angle_to(Vector2(-1, 1))) < 0.001, "parting: a tip is pushed straight away from the feet")
	var prev := INF
	var smooth := true
	var top := 0.0
	for i in range(1, 101):
		var l: float = (at.call(i / 100.0, 0.0) as Vector2).length()
		top = maxf(top, l)
		if i >= 8:
			smooth = smooth and l <= prev + 0.000001 and (prev == INF or prev - l < 0.012)
			prev = l
	check(smooth and top <= 0.2 + 0.000001 and top > 0.199 and is_equal_approx((at.call(0.25, 0.0) as Vector2).length(), 0.2)
		and (at.call(0.95, 0.0) as Vector2).length() < 0.005, "parting: the full bend near the feet (%.3f of 0.2), easing smoothly to nothing at the radius" % top)
	check((at.call(0.0, 0.0) as Vector2).is_finite() and (at.call(0.0, 0.0) as Vector2).length() < 0.001,
		"parting: a root right under the feet does not jump")
	# The shaders carry the same function and use it.
	var gt: GDScript = load("res://scripts/world3d/grass_tufts.gd")
	var cc: GDScript = load("res://scripts/world3d/crop_clusters.gd")
	check(pt.GLSL in gt.SHADER and "part_push(root.xz)" in gt.SHADER and pt.GLSL in cc.SHADER and "part_push(root.xz)" in cc.SHADER
		and "smoothstep(part_radius * part_full, part_radius, dist)" in pt.GLSL, "parting: the tufts' and crops' shaders include part_push and call it")
	# The uniform: the farmer's feet reach every tuft and crop material through FarmWorld.
	var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
	w.build(MapManager.data("kaminoda"))
	w.crops.plant({Vector2i(20, 20): "stalk:corn:3:growing"}, func(_c: Vector2i) -> float: return 0.0)   # a picture the paddies don't have
	w.set_farmer(Vector3(10.5, 0.0, 13.5))
	var mats: Array = [w.tufts.material_override, w.surroundings.tufts.material_override]
	mats.append_array(w.crops.materials())
	var fed := mats.all(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter("pusher_count") == 1 and m.get_shader_parameter("pushers")[0] == Vector2(10.5, 13.5))
	var tuned: bool = is_equal_approx(float(w.tufts.material_override.get_shader_parameter("part_bend")), g.bend) \
		and is_equal_approx(float(w.crops.materials()[1].get_shader_parameter("part_bend")), c.bend) \
		and is_equal_approx(float(w.crops.materials()[1].get_shader_parameter("part_radius")), radius) \
		and is_equal_approx(float(w.tufts.material_override.get_shader_parameter("part_full")), float(part.full))
	check(fed and tuned and mats.size() >= 3, "parting: FarmWorld.set_farmer feeds the feet to the map's and the apron's tufts and every crop picture (%d materials), each with its bend" % mats.size())
	w.crops.plant({Vector2i(21, 20): "stalk:rice:3:ripe", Vector2i(20, 20): "stalk:corn:3:growing"}, func(_c: Vector2i) -> float: return 0.0)
	check(w.crops.materials().all(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter("pusher_count") == 1 and m.get_shader_parameter("pushers")[0] == Vector2(10.5, 13.5)),
		"parting: a crop picture made later starts with the feet where they are")
	w.free()
	# Several pushers: the villagers' and the dog's sprites part the plants too, the cap holds.
	var cap := int(part.get("max", 0))
	check(cap >= 2 and cap <= pt.MAX_PUSHERS and pt.rules("grass").max == cap and ("PART_MAX = %d" % pt.MAX_PUSHERS) in pt.GLSL
		and "uniform vec2 pushers[PART_MAX]" in pt.GLSL, "parting: data/wind.json caps the pushers at %d, no more than the shader's array of %d" % [cap, pt.MAX_PUSHERS])
	var near: Vector2 = pt.push(feet + Vector2(0.4, 0.0), feet, 1.0, 0.2, 0.3)
	check((pt.push_all(feet + Vector2(0.4, 0.0), PackedVector2Array([feet]), 1.0, 0.2, 0.3) as Vector2).is_equal_approx(near),
		"parting: the farmer alone parts the plants exactly as before")
	var villager := feet + Vector2(3.0, 0.0)
	var both := PackedVector2Array([feet, villager])
	var beside_v: Vector2 = pt.push_all(villager + Vector2(0.4, 0.0), both, 1.0, 0.2, 0.3)
	check(beside_v.x > 0.0 and absf(beside_v.length() - near.length()) < 0.0001, "parting: a plant beside a villager leans away from them as from the farmer (%.3f)" % beside_v.length())
	check(pt.push_all(feet + Vector2(1.5, 0.0), both, 1.0, 0.2, 0.3) == Vector2.ZERO, "parting: a plant out of every radius stands")
	var pinched: Vector2 = pt.push_all(feet + Vector2(0.5, 0.0), PackedVector2Array([feet, feet + Vector2(1.0, 0.0), feet + Vector2(0.9, 0.1)]), 1.0, 0.2, 0.3)
	check(pinched.length() <= 0.2 + 0.000001, "parting: pushers together never bend a tip past the bend (%.3f)" % pinched.length())
	var many: Array = []
	for i in 20:
		many.append(feet + Vector2(20.0 - i, 0.5))
	var picked: PackedVector2Array = pt.pick(feet, many, cap)
	check(picked.size() == cap and picked[0] == feet, "parting: the farmer first, %d pushers at most of %d" % [cap, many.size() + 1])
	var nearest := true
	for i in range(2, picked.size()):
		nearest = nearest and picked[i].distance_to(feet) >= picked[i - 1].distance_to(feet)
	check(nearest and picked[1].distance_to(feet) < picked[picked.size() - 1].distance_to(feet) + 0.001, "parting: past the farmer the nearest come first (%s)" % picked[1])
	check(pt.pick(feet, many, 99).size() == pt.MAX_PUSHERS and pt.pick(feet, [], cap).size() == 1, "parting: never over the array, just the farmer when nobody is near")
	# In the tree: sprites in the group feed the shaders through FarmWorld.set_farmer.
	var w2: Node3D = load("res://scripts/world3d/map_world.gd").new()
	w2.build(MapManager.data("kaminoda"))
	root.add_child(w2)
	var npc := Node3D.new()
	npc.position = Vector3(12.0, 0.0, 13.5)
	npc.add_to_group(pt.GROUP)
	w2.add_child(npc)
	var stray := Node3D.new()   # another world's figure is not this one's
	stray.add_to_group(pt.GROUP)
	root.add_child(stray)
	w2.set_farmer(Vector3(10.5, 0.0, 13.5))
	var gm: ShaderMaterial = w2.tufts.material_override
	check(gm.get_shader_parameter("pusher_count") == 2 and gm.get_shader_parameter("pushers")[1] == Vector2(12.0, 13.5)
		and gm.get_shader_parameter("pushers")[0] == Vector2(10.5, 13.5), "parting: a figure in the group is a second pusher, a stray one is not")
	npc.visible = false
	w2.set_farmer(Vector3(10.5, 0.0, 13.5))
	check(gm.get_shader_parameter("pusher_count") == 1, "parting: a hidden figure parts nothing")
	# A vine on its stake: the villagers' and the dog's pushes go through the same shader path as the
	# farmer's, scaled by the vine layer's stiffness, so the stake holds the vine as firm for them.
	npc.visible = true
	w2.crops.plant({Vector2i(12, 13): "stalk:cucumber:3:ripe"}, func(_c: Vector2i) -> float: return 0.0)
	w2.set_farmer(Vector3(10.5, 0.0, 13.5))
	var vines: Array = w2.crops.materials().filter(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter("stiff") < 1.0)
	var cc_gd: GDScript = load("res://scripts/world3d/crop_clusters.gd")
	var stiff := float(cc_gd.layout("stalk:cucumber:3:ripe").get("stiff", 1.0))
	var pushed_firm := func(m: ShaderMaterial) -> bool:
		return is_equal_approx(float(m.get_shader_parameter("stiff")), stiff) and m.get_shader_parameter("pusher_count") == 2 \
			and m.get_shader_parameter("pushers")[1] == Vector2(12.0, 13.5)
	check(vines.size() >= 1 and stiff < 1.0 and vines.all(pushed_firm) and "part_push(root.xz) * k * stiff" in cc_gd.SHADER,
		"parting: a villager beside a vine stake is a pusher too, scaled by the vine's stiffness %.2f (%d vine pictures)" % [stiff, vines.size()])
	stray.queue_free()
	w2.queue_free()
	var vs_src := FileAccess.get_file_as_string("res://scripts/world3d/villager_sprites.gd")
	var an_src := FileAccess.get_file_as_string("res://scripts/world3d/animal_layer.gd")
	check("add_to_group(Parting.GROUP)" in vs_src and "add_to_group(Parting.GROUP)" in an_src, "parting: the villagers' and the dog's sprites join the group")


func _crop_clusters() -> void:
	var cc: GDScript = load("res://scripts/world3d/crop_clusters.gd")
	check(cc.key_for("crop:rice:3:ripe") == "stalk:rice:3:ripe" and cc.key_for("crop:corn:2:growing") == "stalk:corn:2:growing"
		and cc.key_for("crop:rice:1:growing") == "" and cc.key_for("crop:corn:0:growing") == ""
		and cc.key_for("crop:tomato:3:ripe") == "stalk:tomato:3:ripe" and cc.key_for("crop:cucumber:2:growing") == "stalk:cucumber:2:growing"
		and cc.key_for("crop:tomato:1:growing") == "" and cc.key_for("crop:turnip:3:ripe") == "" and cc.key_for("crop:potato:3:ripe") == "" and cc.key_for("weed") == "",
		"clusters: rice, corn, cucumber and tomato from growth 2; seeds, sprouts and other crops stay sprites")
	var cells := {}
	for i in 30:
		cells[Vector2i(i % 6, i / 6)] = ["stalk:rice:3:ripe", "stalk:rice:2:growing", "stalk:corn:3:ripe"][i % 3]
	var spots: Array = cc.spots_for(cells)
	var inside := spots.all(func(s): return Rect2(Vector2(s.cell), Vector2.ONE).grow(-0.05).has_point(Vector2(s.pos.x, s.pos.z)))
	var per := {}
	for s in spots:
		per[s.key] = per.get(s.key, 0) + 1
	check(inside and cc.spots_for(cells) == spots and per == {"stalk:rice:3:ripe": 90, "stalk:rice:2:growing": 60, "stalk:corn:3:ripe": 30},
		"clusters: plants inside their cells, the same each time, %s" % [per])
	var variants := {}
	for s in spots:
		variants[s.tex] = true
	var ripe := PlaceholderArt.tex("stalk:rice:3:ripe:0").get_image()
	var young := PlaceholderArt.tex("stalk:rice:2:growing:1").get_image()
	var corn := PlaceholderArt.tex("stalk:corn:3:ripe:2").get_image()
	# Vines: a stake each, the fruit showing only when ripe, taller grown than young.
	var vine_ok := true
	for id in ["cucumber", "tomato"]:
		var fc := Color(PlaceholderArt.crop_look(id).get("ripe_fruit", PlaceholderArt.crop_look(id).fruit))
		var counts := {}
		for st in ["3:ripe", "3:growing", "2:ripe", "2:growing"]:
			var im := PlaceholderArt.tex("stalk:%s:%s:1" % [id, st]).get_image()
			var n := 0
			var ft: Array = ItemArt.tones(fc)   # the fruit in any of its refined tones
			for y in im.get_height():
				for x in im.get_width():
					var px := im.get_pixel(x, y)
					if ft.any(func(t: Color) -> bool: return _near(px, t)):
						n += 1
			counts[st] = [n, im.get_height()]
		vine_ok = vine_ok and counts["3:ripe"][0] >= 8 and counts["3:growing"][0] == 0 and counts["2:ripe"][0] >= 4 and counts["2:growing"][0] == 0 			and counts["3:ripe"][1] > counts["2:ripe"][1]
		check(vine_ok, "clusters: the %s vine shows fruit only when ripe, taller grown (%s)" % [id, counts])
	var vspots: Array = cc.spots_for({Vector2i(3, 3): "stalk:cucumber:3:ripe", Vector2i(4, 3): "stalk:tomato:2:growing"})
	check(vspots.size() == 4 and vspots.all(func(s): return Rect2(Vector2(s.cell), Vector2.ONE).grow(-0.05).has_point(Vector2(s.pos.x, s.pos.z)))
		and cc.layout("stalk:tomato:3:ripe").get("stiff", 1.0) < 1.0, "clusters: two stakes a vine cell, inside it, held firmer than rice")
	# A ripe cucumber stands apart: its fruit is paler than its leaves, and no leaf touches it
	# (only its own refined tones, or a rim, lie beside a fruit pixel; never a leaf tone).
	var cuc: Dictionary = PlaceholderArt.crop_look("cucumber")
	var pale := Color(cuc.get("ripe_fruit", "000000"))
	var leafc := Color(cuc.leaf)
	var same := func(a: Color, b: Color) -> bool: return absf(a.r - b.r) < 0.02 and absf(a.g - b.g) < 0.02 and absf(a.b - b.b) < 0.02
	var tones: Array = ItemArt.tones(pale)
	var is_fruit := func(c: Color) -> bool: return c.a >= 0.5 and tones.any(func(t: Color) -> bool: return same.call(c, t))
	var leaf_tones: Array = ItemArt.tones(leafc)
	var stand_off := true
	var fruit_px := 0
	for v in 3:
		for growth in [2, 3]:
			var im := PlaceholderArt.tex("stalk:cucumber:%d:ripe:%d" % [growth, v]).get_image()
			var iw := im.get_width()
			var ih := im.get_height()
			for y in ih:
				for x in iw:
					if not is_fruit.call(im.get_pixel(x, y)):
						continue
					fruit_px += 1
					for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
						var q: Vector2i = Vector2i(x, y) + d
						if q.x < 0 or q.y < 0 or q.x >= iw or q.y >= ih:
							continue
						var n := im.get_pixel(q.x, q.y)
						if n.a >= 0.5 and leaf_tones.any(func(t: Color) -> bool: return same.call(n, t)):
							stand_off = false
	var lum := func(c: Color) -> float: return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
	check(stand_off and fruit_px >= 40 and lum.call(pale) - lum.call(leafc) >= 0.15,
		"clusters: a ripe cucumber's fruit is paler than its leaves (%.2f vs %.2f) and no leaf touches it (%d fruit pixels)" % [lum.call(pale), lum.call(leafc), fruit_px])
	var gold := 0
	var gold_tones: Array = ItemArt.tones(Color(PlaceholderArt.crop_look("rice").fruit))   # the ears in their refined tones
	for y in ripe.get_height():
		for x in ripe.get_width():
			var px := ripe.get_pixel(x, y)
			if gold_tones.any(func(t: Color) -> bool: return _near(px, t)):
				gold += 1
	check(variants.size() == 9 and ripe.get_width() < 12 and young.get_height() < ripe.get_height() and corn.get_height() > ripe.get_height() and gold >= 10,
		"clusters: %d pictures, a rice hill %dx%d (young %d high), a corn stalk %d high, %d gold ear pixels"
		% [variants.size(), ripe.get_width(), ripe.get_height(), young.get_height(), corn.get_height(), gold])
	# On the farm: a rice cell grown is a cluster, not a sprite; harvested, its plants go.
	var g: Node = root.get_node("Game")
	var crops: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/crops.json"))
	var farm := FarmGrid.new(crops)
	farm.generate(RandomNumberGenerator.new())
	var fw: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	fw.setup(farm)
	var rc := Vector2i(-1, -1)
	var tc := Vector2i(-1, -1)
	for i in farm.cells.size():
		var c := Vector2i(i % FarmGrid.W, i / FarmGrid.W)
		if farm.can_farm(c) and farm.cell(c).obj == FarmGrid.Obj.NONE and farm.fixed_at(c) == "":
			if rc.x < 0:
				rc = c
			elif tc.x < 0 and c.y == rc.y and c.x > rc.x + 1:
				tc = c
	farm.till(rc)
	farm.sow(rc, "rice", "summer")
	farm.till(tc)
	farm.sow(tc, "onion", "summer")
	farm.cell(rc).stage = farm.ripe_stage("rice")
	farm.cell(tc).stage = farm.ripe_stage("onion")
	farm.cells_changed.emit()
	var on_rc: Array = fw.crops.planted.filter(func(s): return s.cell == rc)
	check(on_rc.size() == 9 and not fw._sprites.has(rc) and fw._sprites.has(tc) and fw.crops.planted.size() == 9
		and fw.crops.layer_counts().values().reduce(func(a, b): return a + b, 0) == 9,
		"the farm: ripe rice %s is 9 plants and no sprite, the onion %s a sprite" % [rc, tc])
	farm.cell(rc).stage = 1
	farm.cells_changed.emit()
	check(fw.crops.planted.is_empty() and fw._sprites.has(rc), "the farm: rice at its sprout is a sprite again")
	# A tomato vine: two stakes, fruit when ripe, a sprite again at its sprout.
	farm.cell(tc).crop = ""
	farm.sow(tc, "tomato", "summer")
	farm.cell(tc).stage = farm.ripe_stage("tomato")
	farm.cells_changed.emit()
	var on_tc: Array = fw.crops.planted.filter(func(s): return s.cell == tc)
	check(on_tc.size() == 2 and not fw._sprites.has(tc) and on_tc.all(func(s): return s.key == "stalk:tomato:3:ripe"),
		"the farm: a ripe tomato %s is 2 stakes and no sprite (%d)" % [tc, on_tc.size()])
	farm.cell(tc).stage = 0
	farm.cells_changed.emit()
	check(fw.crops.planted.is_empty() and fw._sprites.has(tc), "the farm: a tomato at its seed is a sprite again")
	farm.cell(tc).crop = ""
	farm.cells_changed.emit()
	farm.cell(rc).crop = ""
	farm.cells_changed.emit()
	check(fw.crops.planted.is_empty() and not fw._sprites.has(rc), "the farm: the cell cleared, nothing stands")
	fw.free()
	# The village paddies by season.
	var keep: int = g.season
	var m := MapManager.data("kaminoda")
	var paddies := 0
	for y in m.h:
		for x in m.w:
			if m.tile(Vector2i(x, y)) == "paddy" and m.prop_at(Vector2i(x, y)).is_empty():
				paddies += 1
	var rules: Dictionary = g.snow_rules
	for si in 4:
		g.season = si
		var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
		w.build(m)
		var season: String = g.season_name()
		var want: String = cc.paddy_key(season)
		var cl: Array = w.crops.planted
		var keys := {}
		var bad_hold := 0
		for s in cl:
			keys[s.key] = true
			if m.tile(s.cell) != "paddy" or absf(s.hold - SnowLayer.map_hold(m, s.cell, rules)) > 0.01:
				bad_hold += 1
		w.set_snow(0.4)
		var driven: bool = w.crops.materials().all(func(mat): return is_equal_approx(float(mat.get_shader_parameter("cover")), 0.4))
		var water: Array = w.crops.water_planted
		var bad_water := 0
		for s in water:
			if m.tile(s.cell) != "paddy" or absf(s.hold - SnowLayer.map_hold(m, s.cell, rules)) > 0.01:
				bad_water += 1
		check(keys.keys() == [want] and cl.size() == paddies * cc.layout(want).places.size() and bad_hold == 0 and driven
			and (water.size() > 0) == cc.water_on(season) and bad_water == 0,
			"kaminoda in %s: %d paddy cells grow %s (%d plants), %d off a paddy or wrong hold, snow driven %s, %d water patches (%d off a paddy or wrong hold)"
			% [season, paddies, want, cl.size(), bad_hold, driven, water.size(), bad_water])
		w.free()
	g.season = keep
	check(cc.paddy_key("spring") == "stalk:rice:2:growing" and cc.paddy_key("summer") == "stalk:rice:3:growing"
		and cc.paddy_key("fall") == "stalk:rice:3:ripe" and cc.paddy_key("winter") == "stalk:rice:0:stubble"
		and cc.water_on("winter") and not cc.water_on("spring") and not cc.water_on("summer") and not cc.water_on("fall"),
		"paddies: young in spring, tall and green in summer, ripe in fall, cut stubble and water in winter")
	_paddy_winter(cc)
	_paddy_ground_3d()


## The 3D ground of the village paddies (MapWorld.ground_keys): a paddy cell that grows rice takes
## the flat view's calm ground, paddy_mud in winter and paddy_flood in the other seasons, every
## cell's key is the one MapView.ground_key_in gives, and a paddy tile with no rice keeps the
## painted "paddy" tile.
func _paddy_ground_3d() -> void:
	var mw: GDScript = load("res://scripts/world3d/map_world.gd")
	var m := MapManager.data("kaminoda")
	var mv := MapView.new()
	mv.map = m
	var rice := {}      # season -> cells drawn with rice
	var bad := 0        # rice cells whose 3D key is not the season's calm ground
	var disagree := 0   # cells where the 3D and flat keys differ
	var painted := 0    # paddy tiles with no rice
	var painted_bad := 0
	var sample := {}    # season -> the key of one rice cell
	for season in ["winter", "spring", "summer", "fall"]:
		mv.season = season   # the field itself: set_season redraws, and this view is not in the tree
		var flat_paddies: Dictionary = mv.paddy_cells()
		var keys: Dictionary = mw.ground_keys(m, season)
		var want := "ground:paddy_mud:" if season == "winter" else "ground:paddy_flood:"
		rice[season] = flat_paddies.size()
		for y in m.h:
			for x in m.w:
				var c := Vector2i(x, y)
				if keys[c] != mv.ground_key_in(c, flat_paddies):
					disagree += 1
				if flat_paddies.has(c):
					if not keys[c].begins_with(want):
						bad += 1
					if not sample.has(season):
						sample[season] = keys[c]
				elif m.tile(c) == "paddy":
					painted += 1
					if not keys[c].begins_with("ground:paddy:"):
						painted_bad += 1
	mv.free()
	check(rice.values().all(func(n): return n > 0), "paddy ground 3d: rice cells in every season %s" % [rice])
	check(sample.get("winter", "").begins_with("ground:paddy_mud:") and sample.get("summer", "").begins_with("ground:paddy_flood:"),
		"paddy ground 3d: a rice cell is paddy_mud in winter (%s) and paddy_flood in summer (%s)" % [sample.get("winter", ""), sample.get("summer", "")])
	check(bad == 0, "paddy ground 3d: every rice cell has its season's calm ground (%d off)" % bad)
	check(disagree == 0, "paddy ground 3d: the 3D and flat views pick the same ground key for every cell (%d differ)" % disagree)
	check(painted_bad == 0, "paddy ground 3d: paddy tiles with no rice keep the painted tile (%d of %d painted)" % [painted_bad, painted])


## The winter paddies (CropClusters): the stubble and the water patches as pictures, the water
## patches' places and counts from data/paddy.json, and the snow rule: a plant or patch folds away
## exactly where the shader's snow_at says snow or its rim lies on its cell (the paddy's hold),
## more of them as the cover grows.
func _paddy_winter(cc: GDScript) -> void:
	var g: Node = root.get_node("Game")
	var keep: int = g.season
	var stub := PlaceholderArt.tex("stalk:rice:0:stubble:0").get_image()
	var young := PlaceholderArt.tex("stalk:rice:2:growing:1").get_image()
	var straw := 0   # straw browns are much redder than blue; the dark rim is not (r - b 0.16 vs 0.24 and up)
	for y in stub.get_height():
		for x in stub.get_width():
			var c := stub.get_pixel(x, y)
			if c.a >= 0.5 and c.r - c.b > 0.2:
				straw += 1
	var pond := PlaceholderArt.tex("patch:paddy_water").get_image()
	var grey := 0
	for y in pond.get_height():
		for x in pond.get_width():
			var c := pond.get_pixel(x, y)
			if c.a >= 0.5 and c.b > c.r and c.b > 0.3 and c.r < 0.7:
				grey += 1
	check(stub.get_height() < young.get_height() and straw >= 8 and stub.get_width() == 9 and stub.get_height() == 6,
		"paddy winter: the stubble is %dx%d (young rice %d high) with %d straw pixels" % [stub.get_width(), stub.get_height(), young.get_height(), straw])
	check(pond.get_width() == 12 and pond.get_height() == 5 and grey >= 30 and pond.get_pixel(0, 0).a < 0.5,
		"paddy winter: the water patch is a 12x5 grey-blue oval (%d pixels)" % grey)
	# The data: winter only, a chance per row gap, the row gaps between the rows.
	var data: Dictionary = cc.paddy_data().get("water", {})
	check(data.get("seasons", []) == ["winter"] and float(data.get("chance", 0)) > 0.0 and float(data.get("chance", 2)) < 1.0
		and (data.z as Array).size() == 2 and float(data.z[0]) > 0.17 and float(data.z[1]) < 0.83 and float(data.z[0]) < float(data.z[1]),
		"paddy winter: data/paddy.json puts water in winter only, a chance under 1, two row gaps between the rows")
	# A few patches, between the rows: no patch off a row gap, the count near the chance.
	var cells: Array = []
	for i in 400:
		cells.append(Vector2i(i % 20, i / 20))
	var spots: Array = cc.water_spots_for(cells)
	var between := spots.all(func(s): return absf(s.pos.z - s.cell.y - 0.33) <= float(data.nudge) + 0.001 or absf(s.pos.z - s.cell.y - 0.67) <= float(data.nudge) + 0.001)
	var inside := spots.all(func(s): return Rect2(Vector2(s.cell), Vector2.ONE).has_point(Vector2(s.pos.x, s.pos.z)))
	var expected := 2.0 * cells.size() * float(data.chance)
	var spread := 4.0 * sqrt(2.0 * cells.size() * float(data.chance) * (1.0 - float(data.chance)))
	check(between and inside and absf(spots.size() - expected) <= spread and spots == cc.water_spots_for(cells),
		"paddy winter: %d water patches on 400 cells (about %d expected), each between two rows and inside its cell" % [spots.size(), expected])
	# Snow: the plants and patches fold where the shader's rule says, and more of them as it grows.
	var m := MapManager.data("kaminoda")
	g.season = g.SEASONS.find("winter")
	var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
	w.build(m)
	var folded_by_rule := func(list: Array, cover: float) -> int:
		var n := 0
		for s in list:
			var amount := cover * float(s.hold)
			if SnowLayer.snow_kind(SnowLayer.noise_at(Vector2(s.pos.x, s.pos.z)), amount) > 0:
				n += 1
		return n
	var plants: Array = w.crops.planted
	var patches: Array = w.crops.water_planted
	var none_at_0: int = folded_by_rule.call(plants, 0.0) + folded_by_rule.call(patches, 0.0)
	var part: int = folded_by_rule.call(plants, 0.8)
	var water_part: int = folded_by_rule.call(patches, 0.8)
	check(none_at_0 == 0 and part > 0 and part < plants.size() and water_part > 0 and water_part < patches.size()
		and folded_by_rule.call(plants, 1.0) >= part and folded_by_rule.call(patches, 1.0) >= water_part,
		"paddy winter: no snow, nothing folds; heavy snow (0.8) folds %d of %d stubble plants and %d of %d patches, by the paddy's hold" % [part, plants.size(), water_part, patches.size()])
	check("snow_at(root.xz, cover * INSTANCE_CUSTOM.r) > 0.5" in cc.SHADER and "snow_at(root.xz, cover * INSTANCE_CUSTOM.r) > 0.5" in cc.WATER_SHADER
		and "render_mode unshaded" in cc.WATER_SHADER,
		"paddy winter: the plants' and the patches' shaders fold them on the same snow rule")
	w.set_snow(0.8)
	check(is_equal_approx(float(w.crops._water_material.get_shader_parameter("cover")), 0.8) and w.crops.materials().all(func(mat): return is_equal_approx(float(mat.get_shader_parameter("cover")), 0.8)),
		"paddy winter: set_snow drives the patches' cover too")
	_paddy_glint(cc, w, patches)
	w.free()
	g.season = keep


## The 3D winter patches' glint (CropClusters.WATER_SHADER, glint_columns is its sum in GDScript):
## phase by place, quicker in a storm, none under snow, the colour and numbers from data.
func _paddy_glint(cc: GDScript, w: Node3D, patches: Array) -> void:
	var wind_d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/wind.json"))
	var gd: Dictionary = wind_d["3d"]["glint"]
	var cfg: Dictionary = cc.glint_config()
	check(patches.size() > 3 and is_equal_approx(float(cfg.speed), float(gd.speed)) and is_equal_approx(float(cfg.swing), float(gd.swing))
		and is_equal_approx(float(cfg.faster), float(gd.faster)) and is_equal_approx(float(cfg.rate), float(gd.rate)),
		"3d glint: the numbers come from data/wind.json \"3d\"")
	var gv: Vector4 = w.crops._water_material.get_shader_parameter("glint")
	var sv: Vector3 = w.crops._water_material.get_shader_parameter("shine")
	var shine := Color(String(JSON.parse_string(FileAccess.get_file_as_string("res://data/paddy.json")).water.shine))
	check(is_equal_approx(gv.y, float(gd.speed)) and is_equal_approx(gv.w, float(gd.swing)) and is_equal_approx(sv.x, shine.r) and is_equal_approx(sv.z, shine.b),
		"3d glint: the material carries data's numbers and water.shine")
	check("glint_columns" in cc.WATER_SHADER and "cover <= 0.0" in cc.WATER_SHADER and "px.y == 1.0" in cc.WATER_SHADER,
		"3d glint: the shader draws it only with no snow cover, on the second row")
	# Phase by place: patches are not in step.
	var in_step := 0
	var frames := 0
	var a: Vector3 = patches[0].pos
	var b: Vector3 = a
	for s in patches:
		if absf(fposmod(s.pos.x * 12.9898 + s.pos.z * 78.233, 1.0) - fposmod(a.x * 12.9898 + a.z * 78.233, 1.0)) > 0.15:
			b = s.pos
			break
	for f in 120:
		var t := f * 0.25
		if cc.glint_columns(a, 0.0, t)[0] == cc.glint_columns(b, 0.0, t)[0]:
			in_step += 1
		frames += 1
	check(b != a and in_step < frames / 2, "3d glint: two patches are not in step (%d of %d frames in the same column)" % [in_step, frames])
	# One or two lights, whole columns inside the oval, both seen.
	var seen := {}
	var inside := true
	for s in patches:
		var cols: Array = cc.glint_columns(s.pos, 0.5, 3.0)
		seen[cols.size()] = true
		for c in cols:
			inside = inside and c >= 3 and c <= 8
	check(seen.has(1) and seen.has(2) and inside, "3d glint: one or two lights a patch (both seen), inside the oval")
	# Quicker in a storm: more column changes in 30 s.
	var changes := func(wind: float) -> int:
		var n := 0
		var last: int = cc.glint_columns(a, wind, 0.0)[0]
		for f in 1200:
			var c: int = cc.glint_columns(a, wind, f * 0.025)[0]
			if c != last:
				n += 1
			last = c
		return n
	var calm: int = changes.call(0.15)
	var storm: int = changes.call(1.0)
	check(storm > calm and calm > 0, "3d glint: more changes in a storm (%d) than a sunny day (%d)" % [storm, calm])
	var moved := {}
	for f in 300:
		moved[cc.glint_columns(a, 0.15, f * 0.1)[0]] = true
	check(moved.size() >= 3, "3d glint: a light takes at least 3 places in 30 s (%d)" % moved.size())
	check(cc.glint_columns(a, 1.0, 5.0, 0.4).is_empty() and cc.glint_columns(a, 0.0, 5.0, 1.0).is_empty() and not cc.glint_columns(a, 1.0, 5.0, 0.0).is_empty(),
		"3d glint: none with snow lying")


## The moving skin on the water (WaterSurface): a sheet over the farm pond, the village pond
## and the river, pulled in from the banks, kept inside the water.
func _water() -> void:
	var crops: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/crops.json"))
	var farm := FarmGrid.new(crops)
	farm.generate(RandomNumberGenerator.new())
	var fw: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	fw.setup(farm)
	var sheet = fw.surroundings.water
	var pond := 0
	var covered := 0
	var stray := 0
	var cover := {}
	for q in sheet.quads:
		cover[q.cell] = q.rect
		if q.cell.x >= 0 and q.cell.y >= 0 and q.cell.x < FarmGrid.W and q.cell.y < FarmGrid.H and farm.fixed_at(q.cell) != "pond":
			stray += 1
	for y in FarmGrid.H:
		for x in FarmGrid.W:
			if farm.fixed_at(Vector2i(x, y)) == "pond":
				pond += 1
				covered += 1 if cover.has(Vector2i(x, y)) else 0
	check(pond > 0 and covered == pond and stray == 0, "the farm pond: %d of %d water cells under the sheet, %d quads on land" % [covered, pond, stray])
	var inset := 0
	for c in cover:
		var r: Rect2 = cover[c]
		if r.size.x < 1.0 - 0.001 or r.size.y < 1.0 - 0.001:
			inset += 1
		if r.position.x < c.x - 0.001 or r.position.y < c.y - 0.001 or r.end.x > c.x + 1.001 or r.end.y > c.y + 1.001:
			stray += 1
	check(inset > 0 and inset < cover.size() and stray == 0, "the sheet is pulled in from the banks only (%d of %d quads) and stays in its cells" % [inset, cover.size()])
	check(sheet.material_override is ShaderMaterial and sheet.material_override.shader.code.contains("TIME")
		and sheet.position.y > -load("res://scripts/world3d/sunken_ground.gd").DROP and sheet.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and sheet.mesh != null,
		"the sheet moves with time, lies above the sunk bed and casts no shadow")
	# Ripple rings: slots, strength, life, reuse of the oldest, and the shader draws them.
	check(sheet.material_override.shader.code.contains("ripples[8]") and sheet.ripples.size() == sheet.MAX_RIPPLES
		and sheet.ripples_alive() == 0, "the sheet has room for %d ripple rings and none at the start" % sheet.MAX_RIPPLES)
	sheet.ripple(Vector2(25.5, 3.5))
	sheet.ripple(Vector2(25.5, 3.5), true)
	check(sheet.ripples_alive() == 2 and sheet.ripples[0].w > 0.0 and sheet.ripples[1].w < 0.0
		and absf(sheet.ripples[1].w) > absf(sheet.ripples[0].w), "a ring is gentle, a strong one lasts longer")
	sheet.advance(sheet.RING_LIFE + 0.05)
	check(sheet.ripples_alive() == 1, "a gentle ring fades out first")
	sheet.advance(sheet.RING_LIFE_STRONG)
	check(sheet.ripples_alive() == 0 and is_equal_approx(float(sheet.material_override.get_shader_parameter("clock")), sheet.clock),
		"every ring fades out and the shader's clock follows")
	for i in sheet.MAX_RIPPLES + 3:
		sheet.ripple(Vector2(1, 1))
	check(sheet.ripples_alive() == sheet.MAX_RIPPLES and sheet.ripples.size() == sheet.MAX_RIPPLES,
		"more rings than slots reuse the oldest slot")
	# Rain dimples: dry by default, set from data/weather_fx.json, in the shader, no slots used.
	var fx: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/weather_fx.json"))
	var rain_d: Dictionary = fx.rain.dimples
	var storm_d: Dictionary = fx.storm.dimples
	var m3: ShaderMaterial = sheet.material_override
	check(sheet.rain_density == 0.0 and is_equal_approx(float(m3.get_shader_parameter("dimple_density")), 0.0)
		and m3.shader.code.contains("dimple_density"), "the water is dry until it rains")
	fw.set_rain(rain_d)
	check(is_equal_approx(float(m3.get_shader_parameter("dimple_density")), float(rain_d.density))
		and is_equal_approx(float(m3.get_shader_parameter("dimple_life")), float(rain_d.life)), "rain sets the dimples' density and life on the sheet")
	check(float(storm_d.density) > float(rain_d.density) and float(storm_d.life) < float(rain_d.life), "a storm dimples more and quicker than rain")
	check(sheet.ripples_alive() == sheet.MAX_RIPPLES, "dimples take none of the bobber's ring slots")
	fw.set_rain({})
	check(is_equal_approx(float(m3.get_shader_parameter("dimple_density")), 0.0), "no dimples once it stops")
	for look in ["sunny", "snow", "blizzard"]:
		check(not fx[look].has("dimples"), "%s has no rain dimples" % look)
	fw.free()
	for id in ["river", "town"]:
		var m := MapManager.data(id)
		var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
		w.build(m)
		var water_cells := 0
		for y in m.h:
			for x in m.w:
				if m.tile(Vector2i(x, y)) == "water":
					water_cells += 1
		var inside: Array = w.surroundings.water.quads.filter(func(q): return q.cell.x >= 0 and q.cell.y >= 0 and q.cell.x < m.w and q.cell.y < m.h)
		check(water_cells > 0 and inside.size() == water_cells, "%s: %d of %d water cells under the sheet" % [id, inside.size(), water_cells])
		if id == "river":
			check(w.surroundings.water.quads.size() > water_cells, "the river runs on past the edges under the sheet")
		w.free()
	var house: Node3D = load("res://scripts/world3d/map_world.gd").new()
	house.build(MapManager.data("house"))
	check(house.surroundings == null, "no water sheet indoors (so no dimples)")
	house.free()


## Winter ice on the water (data/snow_cover.json "ice", WaterSurface.set_ice): winter only, thin
## at the shore with the middle open, the land round each cell on the sheet's quads, the
## uniforms from the data, the snow dusting by the cover, rings and dimples on open water only.
func _water_ice() -> void:
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/snow_cover.json"))
	var game_script: GDScript = load("res://scripts/autoload/game.gd")
	var style: Dictionary = game_script.ice_for("winter", rules)
	check(not style.is_empty(), "winter has ice on the water")
	for s in ["spring", "summer", "fall"]:
		check(game_script.ice_for(s, rules).is_empty(), "no ice in %s" % s)
	var wmin := float(style.width[0])
	var wmax := float(style.width[1])
	check(wmin >= 1.0 and wmax >= wmin and wmax <= 16.0 / 3.0, "the ice is %s..%s px from the bank, a third of a cell at most" % [wmin, wmax])
	check(WaterIce.shore_px(Vector2(8, 8), 255) >= wmax, "a cell's middle stays open even with land all round (the bobber's water)")
	var narrow := WaterIce.BITS.left | WaterIce.BITS.right
	var open := 0
	for px in 16:
		if WaterIce.shore_px(Vector2(px + 0.5, 8.5), narrow) >= wmax and px >= 3 and px < 13:
			open += 1
	check(open >= 2, "a channel one cell wide keeps open water down its middle (%d px)" % open)
	# The ice grows over the winter and with the snow lying, and never past the open middle.
	var early: Array = game_script.ice_for("winter", rules, 1, 0).width
	var mid: Array = game_script.ice_for("winter", rules, 22, 0).width
	var late: Array = game_script.ice_for("winter", rules, 30, 0).width
	var snowy: Array = game_script.ice_for("winter", rules, 22, 100).width
	check(float(early[1]) < float(mid[1]) - 1.0 and float(late[1]) < float(mid[1]) - 0.5,
		"the ice is thin early (%.2f), widest in late winter (%.2f) and recedes by the end (%.2f)" % [early[1], mid[1], late[1]])
	check(float(snowy[1]) > float(mid[1]) and float(snowy[0]) > float(mid[0]),
		"snow lying widens it (%.2f -> %.2f)" % [mid[1], snowy[1]])
	check(float(game_script.ice_for("winter", rules, 12, 100).width[1]) > float(game_script.ice_for("winter", rules, 12, 0).width[1]),
		"with snow lying the ice is wider on the same day")
	var cap_ok := true
	for d in range(1, 31):
		for cv in [0, 50, 100]:
			var gw: Array = game_script.ice_for("winter", rules, d, cv).width
			cap_ok = cap_ok and float(gw[0]) > 0.0 and float(gw[1]) >= float(gw[0]) and float(gw[1]) <= float(rules.ice.grow.max) 				and WaterIce.shore_px(Vector2(8.5, 8.5), 255) >= float(gw[1]) and float(gw[1]) <= 16.0 / 3.0
	check(cap_ok, "every day and cover keeps the cell's middle open")
	check(game_script.ice_for("spring", rules, 22, 100).is_empty(), "no grown ice outside winter")
	var wv := WaterView.new()
	wv.build(3, 3, func(c: Vector2i) -> bool: return c == Vector2i(1, 1), false)
	wv.set_ice(game_script.ice_for("winter", rules, 1, 0), 0.0)
	check((wv.material as ShaderMaterial).get_shader_parameter("ice_width") == Vector2(float(early[0]), float(early[1])),
		"the flat view takes the same grown width")
	wv.free()
	# The sheet's quads carry the land round their cell; inner cells have none (no ice there).
	var fw: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	var farm := FarmGrid.new(JSON.parse_string(FileAccess.get_file_as_string("res://data/crops.json")))
	farm.generate(RandomNumberGenerator.new())
	var pond := func(c: Vector2i) -> bool: return farm.fixed_at(Vector2i(clampi(c.x, 0, FarmGrid.W - 1), clampi(c.y, 0, FarmGrid.H - 1))) == "pond"
	var sheet: Node3D = load("res://scripts/world3d/water_surface.gd").new()
	fw.add_child(sheet)
	var cells: Array[Vector2i] = []
	for y in FarmGrid.H:
		for x in FarmGrid.W:
			if pond.call(Vector2i(x, y)):
				cells.append(Vector2i(x, y))
	sheet.set_cells(cells, pond)
	var wrong := 0
	var inner := 0
	var shore := 0
	for q in sheet.quads:
		var expect := 0
		for k in WaterIce.STEPS:
			if not pond.call(q.cell + WaterIce.STEPS[k]):
				expect |= int(WaterIce.BITS[k])
		wrong += 0 if int(q.land) == expect else 1
		inner += 1 if int(q.land) == 0 else 0
		shore += 1 if int(q.land) != 0 else 0
	check(cells.size() > 0 and wrong == 0 and inner > 0 and shore > 0,
		"the pond's quads carry the land round them (%d shore cells, %d open ones, %d wrong)" % [shore, inner, wrong])
	var code: String = sheet.material_override.shader.code
	check(code.contains("ice_at(") and not code.contains("//ICE//") and code.find("ice.a > 0.0") < code.find("ripples[i]"),
		"the sheet's shader draws the ice first, the rings and dimples only off it")
	var m: ShaderMaterial = sheet.material_override
	check(is_equal_approx(float(m.get_shader_parameter("ice_on")), 0.0), "no ice until it is set")
	sheet.set_ice(style, 0.8)
	check(is_equal_approx(float(m.get_shader_parameter("ice_on")), 1.0)
		and m.get_shader_parameter("ice_width") == Vector2(wmin, wmax)
		and is_equal_approx(float(m.get_shader_parameter("ice_snow")), 0.8 * float(style.snow))
		and m.get_shader_parameter("ice_color") == Color(String(style.colors.ice))
		and m.get_shader_parameter("ice_snow_color") == Color(String(style.colors.snow)),
		"winter sets the ice's width, colours and the snow on it from the data")
	sheet.set_ice(style, 0.0)
	check(is_equal_approx(float(m.get_shader_parameter("ice_snow")), 0.0), "no snow lying, no snow on the ice")
	sheet.set_ice({})
	check(is_equal_approx(float(m.get_shader_parameter("ice_on")), 0.0), "the ice goes in spring")
	# Ice set before the sheet is built carries into it, and a world passes it on.
	var built: Node3D = load("res://scripts/world3d/water_surface.gd").new()
	built.set_ice(style, 0.5)
	built.set_cells(cells, pond)
	check(is_equal_approx(float(built.material_override.get_shader_parameter("ice_on")), 1.0), "a sheet built in winter has its ice")
	built.free()
	fw.free()
	var town: Node3D = load("res://scripts/world3d/map_world.gd").new()
	town.set_ice(style, 0.3)
	town.build(MapManager.data("town"))
	var tm: ShaderMaterial = town.surroundings.water.material_override
	check(is_equal_approx(float(tm.get_shader_parameter("ice_on")), 1.0)
		and is_equal_approx(float(tm.get_shader_parameter("ice_snow")), 0.3 * float(style.snow)), "the village water takes the world's ice")
	town.set_ice({})
	check(is_equal_approx(float(tm.get_shader_parameter("ice_on")), 0.0), "and lets it go")
	town.free()


## Upright faces (eave bands, verges, roll ends) of the meshes in `w` whose normal points
## back towards `mid` (x, z) instead of away from it.
func _walls_facing_in(w: Node3D, mid: Vector2) -> int:
	var bad := 0
	for n in w.get_children():
		if n is MeshInstance3D and n.mesh is ArrayMesh and n.mesh.get_surface_count() > 0:
			var arr: Array = n.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for i in range(0, v.size(), 3):
				if absf(nm[i].y) > 0.1:
					continue
				var c := (v[i] + v[i + 1] + v[i + 2]) / 3.0
				if Vector2(nm[i].x, nm[i].z).dot(Vector2(c.x, c.z) - mid) <= 0.0:
					bad += 1
	return bad


func _homes_3d() -> void:
	for id in ["tome_house", "kota_house", "sayo_house"]:
		var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
		w.build(MapManager.data(id))
		var stand_in := 0
		var meshes := 0
		for n in w.get_children():
			if n is MeshInstance3D:
				meshes += 1
				var mat: Variant = n.material_override
				if mat is StandardMaterial3D and mat.albedo_color == Color.MAGENTA:
					stand_in += 1
		check(stand_in == 0 and meshes > 30, "%s builds in 3D (%d meshes, %d stand-ins)" % [id, meshes, stand_in])
		w.free()
	var river: Node3D = load("res://scripts/world3d/map_world.gd").new()
	river.build(MapManager.data("river"))
	var magenta := 0
	for n in river.get_children():
		if n is MeshInstance3D and n.material_override is StandardMaterial3D and n.material_override.albedo_color == Color.MAGENTA:
			magenta += 1
	check(magenta == 0 and river.get_child_count() > 10, "the river builds in 3D (%d nodes, %d stand-ins)" % [river.get_child_count(), magenta])
	river.free()


## The props the band 5 heart events leave (StoryProps): each shows only with its flag (the
## sign by its value), follows the shared flags, survives save / load, builds in both views,
## and the bell rings when used.
func _story_props() -> void:
	var where := {"door_bell": "farm", "store_sign": "town", "ume_jar": "house", "carp_streamer": "farm"}
	var kinds := func(id: String, f: Dictionary) -> Array:
		var out := []
		for p in MapManager.load_map(id, null, f)[1].props:
			if p.kind in StoryView.KINDS:
				out.append(p.kind + ("" if not p.has("style") else ":" + p.style))
		return out
	for kind in where:
		check(kinds.call(where[kind], {}).is_empty(), "no %s without its flag" % kind)
	check(kinds.call("farm", {"hachiro_bell": true}) == ["door_bell"], "the bell hangs once hachiro_bell is set")
	check(kinds.call("farm", {"hachiro_bell": false}).is_empty(), "no bell while hachiro_bell is false")
	check(kinds.call("house", {"tome_grandma": true}) == ["ume_jar"], "Tome's jar is in the house once tome_grandma is set")
	check(kinds.call("farm", {"kota_streamer": true}) == ["carp_streamer"], "Kota's streamer flies once kota_streamer is set (band 6)")
	check(kinds.call("farm", {"kota_streamer": true, "hachiro_bell": true}) == ["door_bell", "carp_streamer"], "the bell and the streamer together")
	var pole: Dictionary = MapManager.load_map("farm", null, {"kota_streamer": true})[1].prop_at(Vector2i(1, 6))
	var grid := FarmGrid.new({})
	grid.generate(RandomNumberGenerator.new())
	check(pole.get("kind", "") == "carp_streamer" and not grid.fixed.has(Vector2i(1, 6)), "the streamer stands on open ground at the front left of the house")
	check(kinds.call("town", {"sayo_sign": "old"}) == ["store_sign:old"], "sayo_sign old: the old name repainted")
	check(kinds.call("town", {"sayo_sign": "new"}) == ["store_sign:new"], "sayo_sign new: Sayo's own sign")
	check(kinds.call("town", {"sayo_sign": true}).is_empty(), "sayo_sign set to true (no answer) shows no sign")
	check(kinds.call("town", {"hachiro_bell": true, "tome_grandma": true}).is_empty(), "other flags show no sign")
	check(MapManager.gate_flags(JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/town.json"))) == ["sayo_sign"],
		"the village is gated by sayo_sign only")
	var bell: Dictionary = MapManager.load_map("farm", null, {"hachiro_bell": true})[1].prop_at(Vector2i(5, 3))
	check(bell.get("use", "") == "examine" and root.get_node("Sfx").sounds.has(bell.get("sound", "")) and str(bell.get("message", "")) != "",
		"the bell rings with a known sound and a message")
	var jar_map: MapData = MapManager.load_map("house", ["chest", "kitchen", "room"], {"tome_grandma": true})[1]
	check(jar_map.prop_at(Vector2i(5, 1)).get("kind", "") == "ume_jar" and jar_map.is_solid(Vector2i(5, 1)),
		"the jar stands on its own cell with every extension built")
	for key in ["story:door_bell", "story:sign_old", "story:sign_new", "story:ume_jar", "story:carp_streamer"]:
		var img := PlaceholderArt.tex(key).get_image()
		check(img.get_width() > 8 and img.get_pixel(img.get_width() / 2, img.get_height() / 2) != Color.MAGENTA, "art %s is drawn" % key)

	# The shared flags (Game.flags): the cached map follows them, and they come back with a save.
	var game_script: GDScript = load("res://scripts/autoload/game.gd")
	var a: Node = game_script.new()
	a.crops = JSON.parse_string(FileAccess.get_file_as_string("res://data/crops.json"))
	a.new_game()
	var on := func(id: String, kind: String) -> bool:
		return MapManager.data(id).props.any(func(p): return p.kind == kind)
	check(not on.call("farm", "door_bell") and not on.call("town", "store_sign"), "a new game has no story props")
	a.flags["hachiro_bell"] = true   # as the event's "set" step writes it
	a.flags["sayo_sign"] = "new"
	check(on.call("farm", "door_bell") and on.call("town", "store_sign") and not on.call("house", "ume_jar"),
		"setting the flags puts the bell and the sign in the cached maps")
	var saved: Dictionary = a.to_dict()
	a.new_game()
	check(not on.call("farm", "door_bell"), "a new game takes the bell away again")
	var b: Node = game_script.new()
	b.crops = a.crops
	b.new_game()
	check(b.from_dict(JSON.parse_string(JSON.stringify(saved))) == "", "the save loads")
	var sign: Array = MapManager.data("town").props.filter(func(p): return p.kind == "store_sign")
	check(on.call("farm", "door_bell") and sign.size() == 1 and sign[0].style == "new" and not on.call("house", "ume_jar"),
		"the bell and Sayo's sign come back with the save")

	# Both views draw them from the story art.
	var town_3d: Node3D = load("res://scripts/world3d/map_world.gd").new()
	town_3d.build(MapManager.data("town"))
	var sign_tex := PlaceholderArt.tex("story:sign_new")
	check(town_3d.get_children().any(func(n): return n is MeshInstance3D and n.material_override is StandardMaterial3D 		and n.material_override.albedo_texture == sign_tex), "the village in 3D has Sayo's sign")
	town_3d.free()
	var farm_3d: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	farm_3d.make_story_props(MapManager.data("farm"))
	var bell_tex := PlaceholderArt.tex("story:door_bell")
	check(farm_3d.get_children().any(func(n): return n is Sprite3D and n.texture == bell_tex), "the farm in 3D has the bell")
	farm_3d.free()
	var town_2d := MapView.new()
	town_2d.map = MapManager.data("town")
	var story_2d := StoryView.new(town_2d.map)
	check(story_2d.map.props.filter(func(p): return p.kind in StoryView.KINDS).size() == 1, "the flat view gets the one sign")
	town_2d.free()
	story_2d.free()

	# Using the bell on the farm (the real Game autoload, as the views call it).
	var g: Node = root.get_node("Game")
	g.new_game()
	g.flags["hachiro_bell"] = true
	g.maps.place("farm", Vector2i(5, 4), Vector2i.UP)
	var said := []
	var hear := func(t): said.append(t)
	g.message.connect(hear)
	load("res://scripts/farm_actions.gd").interact(Vector2i(5, 3))
	g.message.disconnect(hear)
	check(said == [bell.message], "using the bell rings it %s" % [said])

	# Solid story props on the farm block in FarmGrid (the farmer in both views, the dog,
	# throws) while their flag shows them; the bell on the house wall is not solid.
	check(not g.farm.is_solid(Vector2i(1, 4)) and g.farm.can_farm(Vector2i(1, 4)), "no lumber: its cells are open ground")
	g.flags[g.BUILD_FLAG] = "kitchen"
	g.flags["kota_streamer"] = true
	for c in [Vector2i(1, 4), Vector2i(1, 5), Vector2i(1, 6)]:
		check(g.farm.is_solid(c) and g.maps.is_solid(c, g.farm) and not g.farm.can_farm(c) and not g.farm.till(c),
			"the lumber and the streamer pole block %s" % c)
	# under_prop, not is_solid: the field is rolled at random and a rock or weed may lie there.
	check(not g.farm.under_prop(Vector2i(2, 4)) and not g.farm.under_prop(Vector2i(2, 5)) and not g.farm.under_prop(Vector2i(1, 7)),
		"the cells beside them stay open (Hachiro works and fetches from there)")
	check(MapManager.data("farm").prop_at(Vector2i(5, 3)).get("kind", "") == "door_bell" and not MapManager.data("farm").is_solid(Vector2i(5, 3)),
		"the bell's prop is not solid")
	check(g.farm.throw_target(Vector2i(4, 5), Vector2i.LEFT, 4, ["bin"], ["pond"]) == {"result": "land", "cell": Vector2i(2, 5)},
		"a throw at the lumber drops before it")
	var nights := FarmGrid.new({})
	nights.generate(RandomNumberGenerator.new())
	nights.prop_blocks = g.farm_prop_blocks
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for i in 400:
		nights.day_end("spring", "sunny", rng)
	check(nights.cell(Vector2i(1, 4)).obj == FarmGrid.Obj.NONE and nights.cell(Vector2i(1, 6)).obj == FarmGrid.Obj.NONE
		and nights.cell(Vector2i(2, 5)).obj != FarmGrid.Obj.NONE, "no weeds grow under them (beside them they do)")
	g.maps.place("farm", Vector2i(3, 4), Vector2i.LEFT)
	said.clear()
	g.message.connect(hear)
	load("res://scripts/farm_actions.gd").interact(Vector2i(1, 4))
	g.message.disconnect(hear)
	check(said.size() == 1 and said[0].begins_with("Planed boards"), "the lumber can still be looked at %s" % [said])
	g.flags.erase(g.BUILD_FLAG)
	g.flags.erase("kota_streamer")
	check(not g.farm.is_solid(Vector2i(1, 4)) and not g.farm.is_solid(Vector2i(1, 6)) and g.farm.can_farm(Vector2i(1, 5)),
		"gone with their flags: open ground again")
	for n in [a, b]:
		n.free()


## What Genzo's and Ichiro's heart events leave out in the lanes: the jizo's new red bibs in
## Kaminoda (genzo_jizo, heart_genzo_5) and the farmer's thumbprint on Ichiro's kiln in
## Sakurazaka (ichiro_mark, heart_ichiro_6). Gated by the flags the events set, drawn in both
## views, and examining the jizo or the kiln reads the line for what is there.
func _lane_and_kiln_props() -> void:
	var sets := func(event: String) -> Dictionary:
		var out := {}
		for step in JSON.parse_string(FileAccess.get_file_as_string("res://data/events/%s.json" % event)).steps:
			if step.get("do", "") == "set":
				out.merge(step.flags)
		return out
	check(sets.call("heart_genzo_5").get("genzo_jizo", false) and sets.call("heart_ichiro_6").get("ichiro_mark", false),
		"the events set genzo_jizo and ichiro_mark")
	var raw := func(id: String) -> Variant:
		return JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/%s.json" % id))
	check(MapManager.gate_flags(raw.call("kaminoda")) == ["genzo_jizo"] and MapManager.gate_flags(raw.call("sakurazaka")) == ["ichiro_mark", "ichiro_kiln"],
		"Kaminoda is gated by genzo_jizo, Sakurazaka by ichiro_mark and ichiro_kiln")
	var kinds := func(id: String, f: Dictionary) -> Array:
		var out := []
		for p in MapManager.load_map(id, null, f)[1].props:
			if p.kind in StoryView.KINDS:
				out.append(p.kind)
		return out
	check(kinds.call("kaminoda", {}).is_empty() and kinds.call("sakurazaka", {}).is_empty(), "no bibs or third mark without their flags")
	check(kinds.call("kaminoda", {"genzo_jizo": true}) == ["jizo_bibs", "jizo_bibs"], "both jizo by the lane wear new bibs once genzo_jizo is set")
	check(kinds.call("sakurazaka", {"ichiro_kiln": true}) == ["kiln_site"], "the new kiln is going up once ichiro_kiln is set (and nothing else)")
	check(kinds.call("sakurazaka", {"ichiro_kiln": true, "ichiro_mark": true}) == ["kiln_mark", "kiln_new"],
		"once ichiro_mark is set too the site gives way to the finished kiln and the farmer's thumbprint")
	check(kinds.call("sakurazaka", {"ichiro_mark": true}) == ["kiln_mark", "kiln_new"], "ichiro_mark alone shows the finished kiln")
	check(kinds.call("kaminoda", {"ichiro_mark": true}).is_empty() and kinds.call("sakurazaka", {"genzo_jizo": true}).is_empty(),
		"each flag shows only its own prop")
	check(kinds.call("minamino", {"genzo_jizo": true}).is_empty(), "the other villages' jizo keep their old bibs")
	var lane: MapData = MapManager.load_map("kaminoda", null, {"genzo_jizo": true})[1]
	for c in [Vector2i(8, 12), Vector2i(9, 12)]:
		var bib := lane.prop_at(c)
		check(bib.get("kind", "") == "jizo_bibs" and bib.get("use", "") == "examine" and lane.is_solid(c)
			and lane.props.any(func(p): return p.kind == "jizo" and p.cell == c), "the bib is on the jizo at %s, which still blocks" % c)
	var plain_lane: MapData = MapManager.load_map("kaminoda", null, {})[1]
	check(plain_lane.prop_at(Vector2i(8, 12)).get("kind", "") == "jizo", "without the flag the jizo is the prop there")
	var kiln_map: MapData = MapManager.load_map("sakurazaka", null, {})[1]
	var kiln := kiln_map.prop_at(Vector2i(23, 17))
	check(kiln.get("kind", "") == "kiln" and kiln.size == Vector2i(2, 2) and kiln_map.is_solid(Vector2i(24, 18)) and str(kiln.get("message", "")) != "",
		"the kiln stands below Ichiro's house, 2 x 2 and solid, with a line to read")
	for c in [Vector2i(22, 16), Vector2i(25, 16), Vector2i(19, 16), Vector2i(25, 18)]:
		check(not kiln_map.is_solid(c), "the kiln leaves %s open (Ichiro's path and work spot, the kiln spawn)" % c)
	var marked: MapData = MapManager.load_map("sakurazaka", null, {"ichiro_mark": true})[1]
	var site: MapData = MapManager.load_map("sakurazaka", null, {"ichiro_kiln": true})[1]
	var site_prop := site.prop_at(Vector2i(21, 18))
	check(site_prop.get("kind", "") == "kiln_site" and site_prop.size == Vector2i(2, 2) and site.is_solid(Vector2i(20, 17))
		and site.prop_at(Vector2i(24, 18)).get("kind", "") == "kiln", "the site is a solid 2 x 2 beside the old kiln, which stays")
	check(site.prop_at(Vector2i(24, 18)).cell == kiln.cell and not site.is_solid(Vector2i(22, 18)) and not site.is_solid(Vector2i(18, 18)),
		"the old kiln has not moved and the cells between and the newkiln spawn stay open")
	var mark := marked.prop_at(Vector2i(21, 18))
	check(mark.get("kind", "") == "kiln_mark" and mark.cell == site_prop.cell and mark.size == kiln.size and mark.message != kiln.message
		and marked.prop_at(Vector2i(24, 18)).get("kind", "") == "kiln", "with ichiro_mark, the new kiln reads the line about the farmer's print; the old kiln stays")
	check(MapManager.data("sakurazaka").spawns.has("newkiln"), "the newkiln spawn exists (screenshots)")
	for key in ["story:jizo_bibs", "story:kiln_mark", "story:kiln_site", "story:kiln_new"]:
		var img := PlaceholderArt.tex(key).get_image()
		check(img.get_width() >= 6 and img.get_pixel(img.get_width() / 2, img.get_height() / 2) != Color.MAGENTA, "art %s is drawn" % key)

	# 3D: the new red cloth on the jizo, a third thumbprint on the kiln.
	var count := func(m: MapData, color: Color) -> int:
		var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
		w.build(m)
		var n := w.get_children().filter(func(c): return c is MeshInstance3D and c.material_override is StandardMaterial3D and c.material_override.albedo_color == color).size()
		w.free()
		return n
	var new_red: Color = load("res://scripts/world3d/outdoor_props.gd").NEW_RED
	check(count.call(plain_lane, new_red) == 0 and count.call(lane, new_red) == 2, "in 3D the new red cloth is there only with the flag (one mesh a jizo)")
	var dark := Color("4a2e1c")
	check(count.call(kiln_map, dark) == 2 and count.call(marked, dark) == 4, "in 3D the old kiln has two thumbprints; the finished new one adds Ichiro's and the farmer's")
	check(count.call(site, dark) == 2, "in 3D the site has no thumbprints yet (only the old kiln's two)")
	var wear: Color = Color("2e1d12")
	check(count.call(kiln_map, wear) == 1 and count.call(site, wear) == 1 and count.call(marked, wear) == 1,
		"in 3D the old kiln keeps its cracks while the new kiln goes up beside it")
	var brick: Color = Color("b4553a")
	check(count.call(kiln_map, brick) == 0 and count.call(site, brick) >= 1 and count.call(marked, brick) == 0,
		"in 3D the clay bricks are there only while the kiln is going up")
	# Flat view: StoryView draws them, MapView has a colour for the kiln.
	var flat := StoryView.new(lane)
	check(MapView.COLORS.has("kiln") and flat.map.props.filter(func(p): return p.kind in StoryView.KINDS).size() == 2,
		"the flat view has the kiln's colour and the two bibs")
	var wear_img: Image = PlaceholderArt.tex("story:kiln_worn").get_image()
	check(wear_img.get_size() == Vector2i(32, 32) and wear_img.get_pixel(6, 6) == Color("2e1d12") and wear_img.get_pixel(0, 0).a == 0.0,
		"the flat old kiln has its cracks as a 32 x 32 overlay (dark lines, the rest see-through)")
	flat.free()

	# Examining them in the game (the real Game, as the views call it).
	var g: Node = root.get_node("Game")
	g.new_game()
	var said := []
	var hear := func(t): said.append(t)
	g.message.connect(hear)
	var fa: GDScript = load("res://scripts/farm_actions.gd")
	g.maps.place("sakurazaka", Vector2i(25, 18), Vector2i.LEFT)
	fa.interact(Vector2i(24, 18))
	g.flags["ichiro_kiln"] = true
	fa.interact(Vector2i(21, 18))
	g.flags["ichiro_mark"] = true
	fa.interact(Vector2i(21, 18))
	g.maps.place("kaminoda", Vector2i(9, 13), Vector2i.UP)
	fa.interact(Vector2i(9, 12))
	g.flags["genzo_jizo"] = true
	fa.interact(Vector2i(9, 12))
	g.message.disconnect(hear)
	check(said == [kiln.message, site_prop.message, mark.message, lane.prop_at(Vector2i(9, 12)).message],
		"examining: the old kiln, the site, the new kiln with the farmer's print, then the bibs (the old jizo says nothing) %s" % [said])
	g.new_game()


## Game: the clock stops indoors, map signals, day end puts the farmer home, the saved part.
func _game_maps() -> void:
	var game_script: GDScript = load("res://scripts/autoload/game.gd")
	var g: Node = game_script.new()
	g.crops = JSON.parse_string(FileAccess.get_file_as_string("res://data/crops.json"))
	g.rng.seed = 3
	g.new_game()
	var seen := {"changed": [], "entered": []}
	g.map_changed.connect(func(id): seen.changed.append(id))
	g.map_entered.connect(func(id): seen.entered.append(id))
	check(g.maps.id == "farm" and g.ticking(), "a new game starts on the farm, ticking")
	check(g.go_to_map("house", Vector2i(4, 5), Vector2i.UP), "into the house")
	check(seen.changed == ["house"] and seen.entered.is_empty(), "map_changed at once, map_entered waits for the view")
	g.map_arrived()
	check(seen.entered == ["house"], "map_entered after the fade")
	check(g.indoors() and not g.ticking() and not g.paused(), "indoors: no time, but not paused (the farmer walks)")
	var before: String = g.time_text()
	g._process(30.0)
	check(g.time_text() == before, "no time passes indoors (%s)" % g.time_text())
	check(not g.go_to_map("moon", Vector2i.ZERO, Vector2i.DOWN) and g.maps.id == "house", "an unknown map is refused")
	g.use_door({"to": "", "message": "Locked."})
	check(g.maps.id == "house", "a door with only a message goes nowhere")
	# A villager's home: in by day, shut at night with its message.
	var said := []
	g.message.connect(func(text): said.append(text))
	var tome_door: Dictionary = MapManager.data("town").door_at(Vector2i(46, 8))
	g.go_to_map("town", Vector2i(46, 9), Vector2i.UP)
	g.hour = 19
	g.minute = 30
	g.use_door(tome_door)
	check(g.maps.id == "town" and not said.is_empty() and said.back() == tome_door.closed, "Tome's house is shut at 19:30 %s" % [said])
	g.hour = 8
	g.minute = 0
	g.use_door(tome_door)
	check(g.maps.id == "tome_house" and g.maps.pos == MapManager.cell_pos(Vector2i(4, 5)) and g.indoors(), "and open at 8:00")
	g.use_door(MapManager.data("tome_house").doors[0])
	check(g.maps.id == "town" and g.maps.pos == MapManager.cell_pos(Vector2i(46, 9)), "out again in front of her door")
	g.go_to_map("house", Vector2i(4, 5), Vector2i.UP)
	g.use_door(MapManager.data("house").doors[0])
	check(g.maps.id == "farm" and g.maps.pos == MapManager.cell_pos(Vector2i(4, 4)) and g.maps.facing == Vector2i.DOWN, "out of the house to the farm door")
	check(g.ticking(), "outside the clock runs again")
	g._process(1.0)
	check(g.time_text() != before, "time passes outside")
	# Arriving on a cell where a weed grew pushes it aside.
	g.farm.cell(Vector2i(30, 6)).obj = FarmGrid.Obj.WEED
	g.go_to_map("farm", Vector2i(30, 6), Vector2i.LEFT)
	check(g.farm.cell(Vector2i(30, 6)).obj == FarmGrid.Obj.NONE, "arrival cell cleared")
	# Night: wake at home, in the house by the futon.
	g.go_to_map("town", Vector2i(2, 10), Vector2i.RIGHT)
	g.end_day()
	var home: Array = MapManager.data("house").spawns.home
	check(g.maps.id == "house" and g.maps.pos == MapManager.cell_pos(home[0]), "a new day starts at home")
	# The saved part, and checks on it.
	g.maps.pos = Vector2(40.6, 50.2)
	var d: Dictionary = g.maps.to_dict()
	check(d == {"id": "house", "x": 41, "y": 50, "facing": [0, 1]}, "map save data %s" % d)
	check(MapManager.check_saved(d)[0] == "", "saved map checks")
	for bad in [{"id": "moon", "x": 1, "y": 1, "facing": [0, 1]}, {"id": "house", "x": 999, "y": 1, "facing": [0, 1]},
			{"id": "house", "x": 1, "y": 1, "facing": [1, 1]}, {"id": "house", "x": 1.5, "y": 1, "facing": [0, 1]}, "house"]:
		check(MapManager.check_saved(bad)[0] != "", "refused saved map %s" % str(bad))
	g.free()


## On the real Game: the futon sleeps, the farm door leads in, tools rest indoors.
func _bed_and_doors() -> void:
	var g: Node = root.get_node("Game")
	var actions: GDScript = load("res://scripts/farm_actions.gd")
	var keep_save := SaveGame.snapshot()   # the slot, its backup and temp file
	g.new_game()
	actions.interact(Vector2i(4, 3))
	check(g.maps.id == "house" and g.maps.facing == Vector2i.UP, "using the farm house door goes in")
	var day: int = g.day
	var stamina: int = g.stamina
	g.select_tool(g.TOOLS.find("hoe"))
	actions.use_tool(Vector2i(3, 3), Vector2i.DOWN, 0)
	check(g.stamina == stamina, "no tool swings indoors")
	actions.interact(Vector2i(1, 2))
	check(g.day == day + 1 and g.maps.id == "house", "the futon sleeps (next day, still home)")
	actions.on_action("enter", Vector2i(4, 5), Vector2i.DOWN)
	check(g.maps.id == "farm", "walking into the house door goes out")
	# Sleeping wrote the real save slot: put it back.
	SaveGame.restore(keep_save)
	g.new_game()


## The long bridge is walked on its deck, not in it, and on and off only at its ends (2026-11-15:
## the user walked out through the railing at the deck's ends, where land lies beside, and saw
## the feet sunk in the boards): MapData.deck_at / rails / rail_blocks, the farmer's steps.
func _bridge_walk(t: MapData) -> void:
	var SG: GDScript = load("res://scripts/world3d/sunken_ground.gd")
	var VG: GDScript = load("res://scripts/villagers/villagers.gd")
	var FW: GDScript = load("res://scripts/world3d/farm_world.gd")
	var RM: GDScript = load("res://scripts/world3d/reach_map.gd")
	var decks := t.decks()
	check(decks.size() == 1 and decks[0] == Rect2(40, 37, 3, 6), "one deck, the bridge's, over the water's rows (%s)" % [decks])
	var r := decks[0]
	check(is_equal_approx(t.deck_at(Vector2(41.5, 40.0)), MapData.DECK_TOP) and t.deck_at(Vector2(41.5, 37.0)) == 0.0 and t.deck_at(Vector2(41.5, 36.9)) == 0.0 and t.deck_at(Vector2(39.9, 40.0)) == 0.0,
		"deck_at: high over the middle, the land's height at its ends and off it")
	var prev := -1.0
	var rising := true
	for k in 6:
		var h := MapData.deck_height(r, r.position.y + k * 0.1)
		rising = rising and h >= prev
		prev = h
	var mid_h := MapData.deck_height(r, r.position.y + MapData.DECK_RAMP * 0.5)
	check(rising and mid_h > 0.0 and mid_h < MapData.DECK_TOP, "it eases up from the bank (no step)")
	var flat := true
	var y := r.position.y + MapData.DECK_RAMP
	while y <= r.end.y - MapData.DECK_RAMP:
		flat = flat and is_equal_approx(MapData.deck_height(r, y), MapData.DECK_TOP)
		y += 0.25
	check(flat, "flat between its ends")
	check(MapData.DECK_TOP + SG.DROP > 0.5, "the water runs under it, %.2f below the boards" % (MapData.DECK_TOP + SG.DROP))
	var g0: Node = root.get_node("Game")
	var kept_id: String = g0.maps.id
	var kept_pos: Vector2 = g0.maps.pos
	g0.maps.place("town", Vector2i(41, 36), Vector2i.DOWN)
	check(not g0.is_water(Vector2i(41, 40)) and g0.is_water(Vector2i(38, 40)), "no fishing line onto the deck; the open river either side")
	g0.maps.place(kept_id, Vector2i(kept_pos / 16.0), Vector2i.DOWN)
	var BR: GDScript = load("res://scripts/bird_rules.gd")
	var shore: Array = BR.scene_of(t, null, 1).shore
	check(not shore.any(func(c): return t.prop_at(Vector2i(c)).get("kind", "") == "bridge"), "the heron never stands under the deck")
	check(t.rails().size() == 2 and is_equal_approx(t.rails()[0].size.x, MapData.RAIL) and t.rails()[1].end.x == 43.0, "a railing strip along each long side")
	var box := func(px: Vector2) -> Rect2: return Rect2((px - Vector2(5, 3)) / 16.0, Vector2(10, 6) / 16.0)
	var end := Vector2(41.5, 37.5) * 16.0
	check(not t.rail_blocks(box.call(end), box.call(end + Vector2(0, -16))) and not t.rail_blocks(box.call(end), box.call(end + Vector2(0, 16))), "walking along the deck and off its end is free")
	check(not t.rail_blocks(box.call(Vector2(41.5, 36.5) * 16.0), box.call(Vector2(41.5, 37.2) * 16.0)), "walking onto it from the road is free")
	check(not t.rail_blocks(box.call(Vector2(38.5, 36.5) * 16.0), box.call(Vector2(44.5, 36.5) * 16.0)), "the riverside road past the bridge's end crosses no railing")
	check(t.rail_blocks(box.call(Vector2(40.5, 37.5) * 16.0), box.call(Vector2(40.5, 37.5) * 16.0 + Vector2(-4, 0))), "the west railing stops a step out sideways")
	check(t.rail_blocks(box.call(Vector2(42.5, 42.5) * 16.0), box.call(Vector2(42.5, 42.5) * 16.0 + Vector2(4, 0))), "the east railing too")
	# The farmer's own steps (Player._free asks Game.maps.rail_blocks).
	var g: Node = root.get_node("Game")
	var saved_id: String = g.maps.id
	var saved_pos: Vector2 = g.maps.pos
	g.maps.place("town", Vector2i(41, 37), Vector2i.LEFT)
	var p: Node2D = load("res://scripts/player/player.gd").new()
	p.farm = g.farm
	p.position = Vector2(40.6, 37.5) * 16.0
	var moved := 0
	for i in 20:
		if p._try_move(Vector2(-1, 0)):
			moved += 1
	check(p.position.x / 16.0 - 5.0 / 16.0 >= 40.0 + MapData.RAIL - 0.001 and moved < 20, "the farmer stops at the west railing (feet at %.2f)" % (p.position.x / 16.0))
	p.position = Vector2(41.5, 37.5) * 16.0
	check(p._try_move(Vector2(0, -8)) and p._try_move(Vector2(0, -8)), "and walks off the deck's end onto the road")
	p.free()
	g.maps.place(saved_id, Vector2i(saved_pos / 16.0), Vector2i.DOWN)
	# The villagers keep inside the railings too (their routes crossed the old deck's end row).
	var crossed := {}
	var saved_day: int = g.day
	for day in range(1, 8):
		g.day = day
		var m := 360.0
		while m < 1320.0:
			for w in VG.on_map("town", m, g.trigger_state(Vector2i.ZERO)):
				for rail in t.rails():
					if rail.has_point(w.pos):
						crossed[w.id] = true
			m += 0.1
	g.day = saved_day
	check(crossed.is_empty(), "no villager walks through a railing in a week (%s)" % [crossed.keys()])
	# 3D: the deck, its beams and piers stay out of the figures' wall pull; the railings count.
	var mw: Node3D = load("res://scripts/world3d/map_world.gd").new()
	root.add_child(mw)
	for step in mw.build_steps(t):
		step.call()
	var reach: RefCounted = RM.new(FW.pull_rules().get("reach", {}))
	reach.collect(mw)
	check(not reach.has_point(41.5, 40.0) and reach.has_point(40.08, 40.0) and reach.has_point(42.9, 40.0), "the deck is walked on (no pull), the railings stood against")
	var wakes := mw.get_children().filter(func(n): return n.name == "BridgeWake")
	check(wakes.size() == 1 and wakes[0].legs() == 12, "a wake at each of its twelve legs (%s)" % [wakes.map(func(n): return n.legs())])
	check(SG.ground(t.w, t.h, Vector2.ZERO, func(c: Vector2i) -> bool: return t.tile(c) == "water").surface_get_arrays(0)[Mesh.ARRAY_VERTEX].has(Vector3(41, -SG.DROP, 40)), "the river bed sunk under the deck")
	mw.free()



## The village after Arashiyama (2026-11-14): the main street in stone paving, the temple's wall
## solid but its gate open, the black-wood torii, the station and its line (crossed on foot), the
## shop fronts on the street side, and every new piece built in 3D and drawn in the flat view.
func _arashiyama_town() -> void:
	var t := MapManager.data("town")
	check(t.w == 56 and t.h == 48, "the village is 56 x 48")
	for y in range(0, 35):
		check(t.tile(Vector2i(41, y)) == "stone" and not t.is_solid(Vector2i(41, y)), "the main street is stone paving at (41, %d)" % y)
	# Its south end: the paving three wide right up to the bridge, none stray beside it (the user saw
	# a paving stone out by a house at (39, 33) and the dirt row before the bridge, 2026-11-20).
	check([40, 41, 42].all(func(x: int) -> bool: return t.tile(Vector2i(x, 36)) == "stone"), "the paving reaches the bridge (row 36)")
	check(range(26, 37).all(func(y: int) -> bool: return t.tile(Vector2i(39, y)) != "stone" and t.tile(Vector2i(43, y)) != "stone"), "no paving stray beside the street's south end")
	for y in range(37, 43):
		check(t.tile(Vector2i(41, y)) == "water" and t.is_solid(Vector2i(39, y)) and t.prop_at(Vector2i(41, y)).get("kind", "") == "bridge"
			and not t.is_solid(Vector2i(41, y)) and t.step(Vector2i(41, y)) == "floor", "the bridge over the river at (41, %d): the water runs on under its deck, walked over (wood underfoot)" % y)
	for y in [36, 43]:   # the village's paving at the north end (since 2026-11-20), Minamino's dirt road at the south
		check(t.tile(Vector2i(41, y)) == ("stone" if y == 36 else "path") and t.prop_at(Vector2i(41, y)).is_empty(), "the road at the bridge's end, off the deck (41, %d)" % y)
	_bridge_walk(t)
	for x in [2, 20, 39, 43, 55]:
		var col := []
		for y in t.h:
			if t.tile(Vector2i(x, y)) == "water":
				col.append(y)
		check(col.slice(-6) == [37, 38, 39, 40, 41, 42], "the river's long reach lies on rows 37-42 at x %d, banks straight (%s)" % [x, col])
	var water := 0
	for x in t.w:
		for y in t.h:
			water += int(t.tile(Vector2i(x, y)) == "water")
	check(water > 300 and t.tile(Vector2i(0, 28)) == "water" and t.tile(Vector2i(55, 38)) == "water", "a wide river in from the west edge and out at the east (%d cells)" % water)
	check(t.is_solid(Vector2i(34, 18)) and t.is_solid(Vector2i(34, 26)) and t.is_solid(Vector2i(22, 14)) and t.is_solid(Vector2i(25, 30)) and t.is_solid(Vector2i(18, 22)),
		"the temple wall stands round the court")
	check(not t.is_solid(Vector2i(34, 21)) and not t.is_solid(Vector2i(34, 22)) and t.prop_at(Vector2i(34, 21)).get("kind", "") == "temple_gate",
		"the gate lets the farmer in from the street")
	check(not t.is_solid(Vector2i(25, 14)) and not t.is_solid(Vector2i(26, 14)), "a north gate out to the bamboo path")
	check(t.prop_at(Vector2i(28, 10)).get("color", "") == "black", "the little shrine's torii is black wood")
	var bamboo := t.props.filter(func(p): return p.kind == "bamboo" and int(p.cell.y) >= 5 and int(p.cell.y) <= 13)
	check(bamboo.size() > 60 and t.tile(Vector2i(20, 11)) == "path" and t.tile(Vector2i(20, 12)) == "path", "thick bamboo either side of the bamboo path (%d)" % bamboo.size())
	# The station east of the street is gone (the user's word, 2026-11-20): the footbath at the
	# lane's end (test_ashiyu); the one station is the north-west's.
	check(t.props.filter(func(p): return p.kind == "station").size() == 1 and t.props.filter(func(p): return p.kind == "rails").size() == 1
		and t.props.any(func(p): return p.kind == "station" and Vector2i(p.cell) == Vector2i(5, 0)), "one station and its line, in the north-west")
	check(t.prop_at(Vector2i(46, 22)).get("kind", "") == "ashiyu" and t.is_solid(Vector2i(46, 22)) and t.tile(Vector2i(46, 21)) == "path"
		and Vector2i(t.spawns.ashiyu[0]) == Vector2i(46, 21), "the footbath at the end of the lane off the street, a spawn before it")
	var fronts := t.props.filter(func(p): return p.kind == "village_house" and str(p.get("street", "")) == "east")
	check(fronts.size() == 4 and fronts.all(func(p): return int(p.cell.x) + int(p.size.x) == 39), "the houses west of the street show a shop front to it")
	check(LitSpots.village_style({"street": "east"}).street == "east" and LitSpots.village_style({}).street == "", "the house style carries its street side")
	var snow: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/snow_cover.json"))
	check(SnowLayer.map_hold(t, Vector2i(41, 10), snow) > 0.0 and WetRules.config().ground.get("stone", "") == "stone",
		"stone paving holds snow and gets wet like stone")
	check(PlaceholderArt.image("ground:stone:0").get_used_rect().has_area(), "the stone paving has its picture")
	var temple: GDScript = load("res://scripts/world3d/temple_props.gd")
	for kind in temple.KINDS:
		check(MapView.COLORS.has(kind), "%s has a flat colour" % kind)
		var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
		w.map = t
		var before := w.get_child_count()
		temple.prop(w, {"kind": kind}, Rect2(2, 2, 1 if kind == "temple_gate" else 4, 2 if kind == "temple_gate" else 1), false)
		check(w.get_child_count() > before, "%s builds its meshes in 3D" % kind)
		w.free()


## The outdoor maps on one plan (data/world.json): no two overlap, every way across lines up cell
## for cell with the way back (a door off or on a map's edge to its neighbour), it leads to an open
## cell near where it comes out, and water meets water along the edges where two maps touch
## (the river upstream joining the village's), the farm's fence aside.
## Yumachi, the bath lane east of the village (2026-11-22, Baths step 1; docs/DESIGN.md →
## ที่อาบน้ำ): on the plan below Sakurazaka, the village's path running on into it, the river on
## through it, the bath's front at the end of the path.
func _yumachi() -> void:
	var t := MapManager.data("town")
	var y := MapManager.data("yumachi")
	check(y != null and not y.indoor and Vector2i(y.w, y.h) == Vector2i(14, 22) and y.name == "Yumachi", "Yumachi is an outdoor map, 14 x 22")
	check(WorldPlan.places().get("yumachi", Vector2i(-99, -99)) == Vector2i(56, 26), "it lies at [56, 26] on the plan: east of the village, below Sakurazaka")
	var east: Dictionary = t.door_at(Vector2i(56, 29))
	check(east.get("to", "") == "yumachi" and t.door_at(Vector2i(56, 30)) == east and t.tile(Vector2i(55, 29)) == "path" and t.tile(Vector2i(55, 30)) == "path",
		"the village's path along rows 29-30 runs on to its east edge and into Yumachi")
	var reach := _walkable(y, y.spawns.start[0])
	check(y.door_at(Vector2i(-1, 3)).get("to", "") == "town" and reach.has(Vector2i(0, 3)), "the way back west to the village")
	var rows_wet := true
	for ry in range(11, 17):
		for rx in y.w:
			rows_wet = rows_wet and y.tile(Vector2i(rx, ry)) == "water" and t.tile(Vector2i(55, ry + 26)) == "water"
	check(rows_wet and y.tile(Vector2i(0, 10)) != "water" and y.tile(Vector2i(0, 17)) != "water", "the village's river runs on through it (rows 11-16, the plan's 37-42)")
	var house: Array = y.props.filter(func(p): return p.kind == "village_house")
	check(house.size() == 1 and bool(house[0].get("noren", false)) and int(house[0].get("storeys", 1)) == 2, "the bath: one two-storey house with a noren")
	var door := Vector2i(house[0].cell) + Vector2i(int(house[0].door), int(house[0].size[1]) - 1)
	var front: Dictionary = y.door_at(door)
	check(not front.is_empty() and str(front.to) == "sento" and str(front.get("shop", "")) == "sento" and reach.has(door + Vector2i.DOWN) and y.tile(door + Vector2i.DOWN) == "path",
		"its door at the end of the path, into the bath under the shop's hours (test_baths)")
	check(y.spawns.sento[0] == door + Vector2i.DOWN and reach.has(y.spawns.river[0]), "spawns before the door and on the river walk, both walkable")
	var stack: Array = y.props.filter(func(p): return p.kind == "chimney")
	check(stack.size() == 1 and y.is_solid(Vector2i(stack[0].cell)) and MapView.COLORS.has("chimney"), "the bath's chimney: one, solid, with a flat colour")
	var chimney_cell := Vector2i(stack[0].cell)
	var house_rect := Rect2i(Vector2i(house[0].cell), Vector2i(house[0].size))
	check(chimney_cell.x == house_rect.end.x + 1 and chimney_cell.y == house_rect.end.y - 1, "the chimney stands by the house's east wall at its front corner, where the play camera sees it")
	var zone: Dictionary = y.zone_at(Vector2i(7, 5))
	check(zone.get("name", "") == "Kawasemi-yu", "in front of it the bath's name comes up (%s)" % zone.get("name", ""))
	# 3D: the chimney rises well over the two-storey roof; flat: it stands up from its cell.
	var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
	root.add_child(w)
	var before := w.get_child_count()
	(load("res://scripts/world3d/bath_props.gd") as GDScript).chimney(w, Vector3(0.5, 0, 0.5), true)   # loaded: it needs Game
	var top := 0.0
	for i in range(before, w.get_child_count()):
		var mi := w.get_child(i) as MeshInstance3D
		if mi != null and mi.mesh != null:
			top = maxf(top, mi.get_aabb().end.y)
	check(w.get_child_count() - before >= 5 and top >= LitSpots.UPPER_TOP + 1.5, "the chimney's parts built, its top %.2f over the roof's" % top)
	w.free()
	var mv_src := FileAccess.get_file_as_string("res://scripts/world/map_view.gd")
	check("p.kind == \"chimney\"" in mv_src and "func draw_chimney" in mv_src, "the flat view draws it standing up from its cell")


func _world() -> void:
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json")).maps
	check(plan.size() == 11 and plan.has("town") and Vector2i(plan.town[0], plan.town[1]) == Vector2i.ZERO, "the plan has the village at its middle and the ten maps round it")
	var at := func(id: String) -> Vector2i: return Vector2i(int(plan[id][0]), int(plan[id][1]))
	var ids: Array = plan.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a := Rect2i(at.call(ids[i]), Vector2i(MapManager.data(ids[i]).w, MapManager.data(ids[i]).h))
			var b := Rect2i(at.call(ids[j]), Vector2i(MapManager.data(ids[j]).w, MapManager.data(ids[j]).h))
			check(not a.intersects(b), "%s and %s do not overlap" % [ids[i], ids[j]])
	# Each way across as pairs (this side's cell, the cell across), in plan cells.
	var crossings := func(id: String, door: Dictionary) -> Dictionary:
		var m := MapManager.data(id)
		var out := {}
		for c: Vector2i in door.cells:
			var d := Vector2i.ZERO
			var inside := c
			if c.x < 0: d = Vector2i.LEFT
			elif c.x >= m.w: d = Vector2i.RIGHT
			elif c.y < 0: d = Vector2i.UP
			elif c.y >= m.h: d = Vector2i.DOWN
			elif c.x == m.w - 1: d = Vector2i.RIGHT
			elif c.x == 0: d = Vector2i.LEFT
			if d == Vector2i.ZERO:
				continue
			if not m.in_bounds(c):
				inside = c - d
			out[[inside + at.call(id), inside + d + at.call(id)]] = true
		return out
	for id in ids:
		for door in MapManager.data(id).doors:
			var to := str(door.get("to", ""))
			if not plan.has(to):
				continue
			var here: Dictionary = crossings.call(id, door)
			var back := {}
			for bd in MapManager.data(to).doors:
				if str(bd.get("to", "")) == id:
					for p in crossings.call(to, bd):
						back[[p[1], p[0]]] = true
			check(not here.is_empty() and here.keys().all(func(k): return back.has(k)) and here.size() == back.size(),
				"%s -> %s lines up cell for cell with the way back (%d cells)" % [id, to, here.size()])
			var spawn: Vector2i = Vector2i(door.spawn) + at.call(to)
			check(here.keys().any(func(k): return (k[1] as Vector2i).distance_to(spawn) <= 2.0) and not MapManager.data(to).is_solid(Vector2i(door.spawn)),
				"%s -> %s comes out on an open cell by the edge" % [id, to])
	# Water meets water where two maps touch (the farm's fence aside).
	var owner := func(c: Vector2i) -> String:
		for id in ids:
			if Rect2i(at.call(id), Vector2i(MapManager.data(id).w, MapManager.data(id).h)).has_point(c):
				return id
		return ""
	var met := 0
	for id in ids:
		if id == "farm":
			continue
		var m := MapManager.data(id)
		for y in m.h:
			for x in m.w:
				if x != 0 and y != 0 and x != m.w - 1 and y != m.h - 1:
					continue
				for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var c := Vector2i(x, y)
					if m.in_bounds(c + d):
						continue
					var other: String = owner.call(c + d + at.call(id))
					if other == "" or other == "farm":
						continue
					var om := MapManager.data(other)
					var oc: Vector2i = c + d + at.call(id) - at.call(other)
					var wet_here := m.tile(c) == "water"
					if wet_here or om.tile(oc) == "water":
						met += 1
						check(wet_here == (om.tile(oc) == "water"), "%s %s and %s %s: water meets water" % [id, c, other, oc])
	check(met >= 8, "the river runs on from the gorge into the village (%d edge cells)" % met)
	# The water running off the maps (data/world.json `waters`, WorldPlan): every off-plan stream
	# is listed, once per map edge, and a meeting meets on no map.
	var cfg: Dictionary = WorldPlan.config()
	var places: Dictionary = WorldPlan.places(cfg)
	var runs: Array[Dictionary] = WorldPlan.off_plan_runs(places)
	var waters: Dictionary = cfg.get("waters", {})
	check(runs.size() == 5, "five streams run off the maps (%s)" % ", ".join(runs.map(func(r): return r.key)))
	for r in runs:
		check(waters.has(r.key), "%s: where its water goes is on the plan" % r.key)
		var span: Rect2i = WorldPlan._span(r.cells)
		check(span.size.x == 1 or span.size.y == 1, "%s: one stream along the edge" % r.key)
		check(r.cells.size() == (span.size.y if span.size.x == 1 else span.size.x), "%s: no gap in it" % r.key)
		var w: Dictionary = waters.get(r.key, {})
		if w.has("goes"):
			check(w.goes in ["up", "down"], "%s goes up or down" % r.key)
	for key in waters:
		if key.begins_with("_"):
			continue
		var a := WorldPlan.run_of(runs, key)
		check(not a.is_empty(), "%s: a stream on that edge" % key)
		if waters[key].has("meets"):
			var b := WorldPlan.run_of(runs, str(waters[key].meets))
			var r := WorldPlan.meeting(a, b) if not b.is_empty() else Rect2i()
			check(r.has_area(), "%s meets %s" % [key, waters[key].meets])
			var on_none := true
			for c in WorldPlan.carried(a, r) + WorldPlan.carried(b, r):
				on_none = on_none and WorldPlan.owner(c, places) == ""
			for y in range(r.position.y, r.end.y):
				for x in range(r.position.x, r.end.x):
					on_none = on_none and WorldPlan.owner(Vector2i(x, y), places) == ""
			check(r.has_area() and on_none, "%s and %s meet in the gap, on no map (%s)" % [key, waters[key].meets, r])
	var creek := WorldPlan.meeting(WorldPlan.run_of(runs, "sakurazaka:south"), WorldPlan.run_of(runs, "yumachi:east"))   # past the bath lane's east edge since 2026-11-22
	check(creek == Rect2i(70, 37, 2, 6), "the creek falls into the river at plan x 70-71, rows 37-42 (%s)" % creek)


## Water lies lower than the land (SunkenGround): the village's ground is a grid with its water
## cells DROP down and stone banks where water meets land (none along the map's edge, where the
## river runs on), the water's skin over the sunk bed, the bridge's deck at the land's height
## over it, the farm's pond sunk the same; the flat view draws the banks.
func _sunken_water() -> void:
	var sg: GDScript = load("res://scripts/world3d/sunken_ground.gd")
	# sink_at: the depth smoothed between cell centres, the full drop at a water cell's centre,
	# none at a land cell's, half way across a bank's edge; past the edge the edge cell's.
	var rvr := MapManager.data("town")
	var wc := Vector2i(-1, -1)
	var lc := Vector2i(-1, -1)
	for y in rvr.h:
		for x in rvr.w - 1:
			if rvr.tile(Vector2i(x, y)) != "water" and rvr.tile(Vector2i(x + 1, y)) == "water" and rvr.tile(Vector2i(x, y - 1)) != "water" and rvr.tile(Vector2i(x, y + 1)) != "water" 					and rvr.tile(Vector2i(x + 1, y - 1)) == "water" and rvr.tile(Vector2i(x + 1, y + 1)) == "water" and lc.x < 0:
				lc = Vector2i(x, y)
				wc = Vector2i(x + 1, y)
	var wf: Callable = sg.water_of(rvr)
	check(wc.x >= 0, "a west bank of the village's river found (%s)" % wc)
	if wc.x >= 0:
		check(is_equal_approx(sg.sink_at(Vector2(wc) + Vector2(0.5, 0.5), wf), -sg.DROP), "sink_at: the full drop at a water cell's centre")
		check(is_zero_approx(sg.sink_at(Vector2(lc) + Vector2(0.5, 0.5), wf)), "sink_at: none at a land cell's")
		check(is_equal_approx(sg.sink_at(Vector2(wc.x, wc.y + 0.5), wf), -sg.DROP * 0.5), "sink_at: half across the bank")
	check(wf.call(Vector2i(-3, 39)) == (rvr.tile(Vector2i(0, 39)) == "water"), "water_of: past the edge the edge cell's")
	var fg := FarmGrid.new({})
	fg.fixed[Vector2i(2, 2)] = "pond"
	var ff: Callable = sg.water_of(MapManager.data("farm"), fg)
	check(ff.call(Vector2i(2, 2)) and not ff.call(Vector2i(3, 2)), "water_of: the farm's pond cells")
	var t := MapManager.data("town")
	var wet := func(c: Vector2i) -> bool: return t.tile(c) == "water"
	var mesh: ArrayMesh = sg.ground(t.w, t.h, Vector2.ZERO, wet)
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var low := 0
	var flat := 0
	for v in verts:
		if is_equal_approx(v.y, -sg.DROP):
			low += 1
			check(t.tile(Vector2i(floori(v.x - 0.001 if v.x >= t.w else v.x), floori(v.z - 0.001 if v.z >= t.h else v.z))) == "water" or v.x == floorf(v.x) or v.z == floorf(v.z), "a sunk corner belongs to water (%s)" % v)
		elif is_equal_approx(v.y, 0.0):
			flat += 1
	check(verts.size() == t.w * t.h * 6 and low > 0 and flat > 0, "the village ground: a quad a cell, some sunk (%d), most flat (%d)" % [low, flat])
	var banks: ArrayMesh = sg.banks(t.w, t.h, Vector2.ZERO, wet)
	var walls: PackedVector3Array = banks.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var in_range := true
	var on_edge := 0
	for i in range(0, walls.size(), 6):
		var all_west := true
		for k in 6:
			var v: Vector3 = walls[i + k]
			in_range = in_range and v.y <= 0.001 and v.y >= -sg.DROP - 0.001
			all_west = all_west and absf(v.x) < 0.001
		on_edge += int(all_west)
	check(walls.size() > 0 and walls.size() % 6 == 0 and in_range, "stone banks stand from the land down to the water (%d walls)" % (walls.size() / 6))
	check(on_edge == 0, "no bank along the map's west edge where the river runs on from the gorge")
	var none: ArrayMesh = sg.banks(4, 4, Vector2.ZERO, func(_c): return false)
	check(none == null, "no water, no banks")
	var ws: GDScript = load("res://scripts/world3d/water_surface.gd")
	var skin: Node3D = ws.new()
	skin.set_cells([Vector2i(2, 37)] as Array[Vector2i], func(c): return true)
	check(is_equal_approx(skin.position.y, ws.LIFT - sg.DROP), "the water's skin lies just over the sunk bed")
	skin.free()
	check(sg.DROP > 0.2 and sg.DROP < 0.6, "the water a third of a cell or so below the land (%.2f)" % sg.DROP)


## The village clinic: a small house east of the smithy, its door clear of the river lane, the
## alley along to the street; inside a bed (no sleeping), the doctor's counter and the way out.
func _clinic() -> void:
	var t := MapManager.data("town")
	var d := t.door_at(Vector2i(51, 15))
	check(d.get("to", "") == "clinic" and d.get("shop", "") == "clinic", "the small house east of the smithy is the clinic")
	var house: Dictionary = t.prop_at(Vector2i(51, 14))
	check(house.get("kind", "") == "village_house" and Vector2i(house.cell).x + int(house.door) == 51, "the clinic house draws its door at the door cell")
	for x in range(43, 52):
		check(t.tile(Vector2i(x, 16)) == "path" and not t.is_solid(Vector2i(x, 16)), "the alley from the clinic door to the street (%d, 16)" % x)
	check(Vector2i(t.spawns.clinic[0]) == Vector2i(51, 16) and t.spawns.clinic[1] == Vector2i.DOWN, "the town's clinic spawn is outside its door")
	check(Vector2i(house.cell).x > 10, "the clinic is far from the river lane on the west side")
	var c := MapManager.data("clinic")
	check(c.indoor and c.door_at(Vector2i(4, 6)).to == "town" and Vector2i(c.door_at(Vector2i(4, 6)).spawn) == Vector2i(51, 16), "clinic: indoors, door back to the village by its door")
	var bed: Vector2i = c.spawns.bed[0]
	check(not c.is_solid(bed) and c.prop_at(bed + Vector2i.LEFT).get("kind", "") == "futon" and c.prop_at(bed + Vector2i.LEFT).get("use", "") == "",
		"the bed spawn stands by the clinic bed, which doesn't sleep")
	check(not c.is_solid(c.spawns.keeper[0]) and not c.is_solid(c.spawns.counter[0]), "the doctor's spot and the counter spot are free")


## Through the clinic door while it is open, shut after hours; its bed is not the farmer's futon.
func _clinic_doors() -> void:
	var g: Node = root.get_node("Game")
	var actions: GDScript = load("res://scripts/farm_actions.gd")
	g.new_game()
	var said := []
	var note := func(t): said.append(t)
	g.message.connect(note)
	var door := MapManager.data("town").door_at(Vector2i(51, 15))
	g.go_to_map("town", Vector2i(51, 16), Vector2i.UP)
	g.hour = 20
	g.use_door(door)
	check(g.maps.id == "town" and said.size() > 0 and said.back().begins_with("Hinata Clinic is closed"), "the clinic is shut at 20:00 (%s)" % [said])
	g.hour = 10
	g.use_door(door)
	check(g.maps.id == "clinic", "an open clinic's door leads in")
	var day: int = g.day
	actions.interact(Vector2i(1, 2))
	check(g.day == day and g.maps.id == "clinic", "the clinic bed doesn't sleep")
	g.message.disconnect(note)
	g.new_game()


## The cells reachable on foot from `from` (not solid, inside the map).
func _walkable(m: MapData, from: Vector2i) -> Dictionary:
	var seen := {from: true}
	var todo: Array = [from]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for o in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var n: Vector2i = c + o
			if m.in_bounds(n) and not seen.has(n) and not m.is_solid(n):
				seen[n] = true
				todo.append(n)
	return seen


## A world3d script by its file name, loaded when the tests run (it reaches the Game autoload).
## Hearth smoke (HearthSmoke, data/smoke.json): the farmhouse and every village house on an
## outdoor map send up smoke at meal times (7:00 yes, 12:00 no), indoors none; a storm buries it;
## the wind leans it; the farmhouse's vent sits over its ridge.
func _hearth_smoke() -> void:
	var HS: GDScript = _k("hearth_smoke")   # loaded at run time: a class name here would compile farm_world too early
	var g: Node = root.get_node("Game")
	var hour0: int = g.hour
	var min0: int = g.minute
	var weather0: String = g.weather_today
	var cfg: Dictionary = HS.config()
	check(cfg.windows.size() == 2 and int(cfg.puffs) > 0, "smoke data: two meal windows and puffs (%s)" % [cfg.windows])
	check(HS.strength_at(7.0) == 1.0 and HS.strength_at(18.0) == 1.0, "smoke: full at 7:00 and 18:00")
	check(HS.strength_at(12.0) == 0.0 and HS.strength_at(3.0) == 0.0, "smoke: none at noon or 3:00")
	check(HS.strength_at(6.0) == 0.0 and HS.strength_at(20.0) == 0.0, "smoke: none at the window's edges (6:00, 20:00)")
	var mid: float = HS.strength_at(6.0 + float(cfg.fade_hours) / 2.0)
	check(mid > 0.0 and mid < 1.0, "smoke: eases in over the fade (%.2f)" % mid)
	# The farmhouse: over the ridge's middle (Minka.roof: eave Rect2(1.45, 0.55, 6.1, 3.5), soffit 1.45, pitch 1.25).
	var farm: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	farm._make_hearth_smoke()
	var farm_smoke := farm.get_children().filter(func(n): return n.get_script() == HS)
	check(farm_smoke.size() == 1, "the farmhouse has one hearth smoke (%d)" % farm_smoke.size())
	if farm_smoke.size() == 1:
		var fs: Node3D = farm_smoke[0]
		check(fs._tag == farm.FARM_HOUSE and fs._tag != "", "the farmhouse smoke is tied to the farmhouse's occluder tag")
		check(fs.position.distance_to(Vector3(4.5, 1.45 + 1.75 * 1.25 + HS.RIDGE_LIFT, 2.3)) < 0.001, "the farmhouse's smoke rises from the ridge's middle (%s)" % fs.position)
		g.hour = 7
		g.minute = 0
		fs.refresh()
		check(fs.visible and fs.strength() == 1.0, "farmhouse smoke at 7:00")
		g.hour = 12
		fs.refresh()
		check(not fs.visible and fs.strength() == 0.0, "farmhouse smoke gone at 12:00")
		g.hour = 7
		fs.refresh()
		g.weather_today = "storm"
		if g.weather_look("storm", g.season_name()) == "storm":
			fs.refresh()
			check(not fs.visible, "a storm buries the farmhouse's smoke")
		g.weather_today = weather0
		# The wind leans the puffs: a gale moves the top of a rise further than a calm day.
		fs.refresh()
		var calm: Array = []
		for mi in fs._puffs:
			calm.append(mi.position.x)
		farm.set_wind(1.0)
		fs.refresh()
		var gale: Array = []
		for mi in fs._puffs:
			gale.append(mi.position.x)
		var leans := false
		for i in calm.size():
			leans = leans or absf(gale[i] - calm[i]) > 0.001
		check(leans, "the wind leans the farmhouse's smoke")
	farm.free()
	# A village: every house with its own smoke, shown at 7:00, gone at noon; indoors none.
	var town_data := MapManager.data("town")
	var houses := 0
	for p in town_data.props:
		if p.kind == "village_house":
			houses += 1
	var town: Node3D = load("res://scripts/world3d/map_world.gd").new()
	town.build(town_data)
	var smokes := town.get_children().filter(func(n): return n.get_script() == HS)
	check(houses > 0 and smokes.size() == houses, "town: one hearth smoke per village house (%d of %d)" % [smokes.size(), houses])
	g.hour = 7
	g.minute = 0
	var shown := 0
	for n in smokes:
		n.refresh()
		shown += 1 if n.visible else 0
	check(shown == smokes.size() and smokes.size() > 0, "town: every house smokes at 7:00 (%d)" % shown)
	g.hour = 12
	var still := 0
	for n in smokes:
		n.refresh()
		still += 1 if n.visible else 0
	check(still == 0, "town: no smoke at noon (%d)" % still)
	# The first house's vent stands over its roof, not in the walls.
	if not smokes.is_empty():
		var at: Vector3 = smokes[0].position
		check(at.y > 2.0 and at.y < 4.5, "a village house's vent is over its roof (%.2f)" % at.y)
	# The rules both views share (SmokeRules): the 3D smoke asks them, so the two cannot drift apart.
	var SR: GDScript = load("res://scripts/smoke_rules.gd")
	check(SR.strength_at(7.0) == HS.strength_at(7.0) and SR.strength_at(6.1) == HS.strength_at(6.1), "SmokeRules and HearthSmoke give the same strength")
	g.hour = 7
	g.minute = 0
	g.weather_today = "sunny"
	check(SR.strength_now(g) == 1.0, "SmokeRules.strength_now: 7:00 in fair weather")
	g.hour = 12
	check(SR.strength_now(g) == 0.0 and SR.strength_now(null) == 0.0, "SmokeRules.strength_now: noon, and no clock, none")
	g.hour = 7
	g.weather_today = "storm"
	if g.weather_look("storm", g.season_name()) == "storm":
		check(SR.strength_now(g) == 0.0, "SmokeRules.strength_now: a storm buries it")
	g.weather_today = weather0
	check(SR.farm_vent().is_equal_approx(Vector3(4.5, 1.45 + 1.75 * 1.25 + SR.RIDGE_LIFT, 2.3)), "SmokeRules.farm_vent is the ridge's middle")
	check(SR.village_vents(town_data.props).size() == houses, "SmokeRules.village_vents: one per village house")
	var q0: Dictionary = SR.puff(0.0, 0, 4, 0, 0.0)
	var q1: Dictionary = SR.puff(0.0, 0, 4, 0, 1.0)
	check(is_equal_approx(float(q0.u), 0.0) and float(q0.alpha) == 0.0 and float(q1.lean) == 0.0, "a puff starts at the vent, clear")
	var qa: Dictionary = SR.puff(1.5, 0, 4, 0, 0.0)
	var qb: Dictionary = SR.puff(1.5, 0, 4, 0, 1.0)
	check(float(qb.lean) > float(qa.lean) and float(qa.grow) > 1.0, "the wind leans a puff more; it grows as it rises")
	# The smoke fades with its own house (the 2026-11-13 fix: a see-through house in front of the
	# farmer at 6:30 left its smoke whole, a big faceted pale blob hanging over the road).
	var OC: GDScript = load("res://scripts/world3d/occluders.gd")
	var keep := float(cfg.faded_keep)
	check(keep > 0.0 and keep < 0.5, "smoke data: faded_keep is a small share (%.2f)" % keep)
	check(SR.house_keep(0.0, OC.FADED) == 1.0 and is_equal_approx(SR.house_keep(OC.FADED, OC.FADED), keep), "SmokeRules.house_keep: whole for a solid house, faded_keep at the full fade")
	var half_keep: float = SR.house_keep(OC.FADED / 2.0, OC.FADED)
	check(half_keep < 1.0 and half_keep > keep, "SmokeRules.house_keep: in step with the walls' fade (%.2f)" % half_keep)
	var puff_mesh: Mesh = HS.puff_mesh()
	check(puff_mesh is SphereMesh and (puff_mesh as SphereMesh).radial_segments >= int(cfg.sides) and int(cfg.sides) >= 12, "a smoke puff is a smooth sphere (%d sides), not a faceted lathe" % int(cfg.sides))
	if not smokes.is_empty():
		var sm: Node3D = smokes[0]
		var occ = town.occluders
		var own := -1
		for i in occ.count():
			if occ.tag_of(i) == sm._tag:
				own = i
		check(sm._tag != "" and own >= 0, "the first house's smoke is tied to its own house's occluder (%s)" % sm._tag)
		check(occ.fade_of_tag(sm._tag) == 0.0 and occ.fade_of_tag("nothing") == 0.0, "Occluders.fade_of_tag: 0 while solid and for an unknown tag")
		g.hour = 7
		g.minute = 0
		g.weather_today = "sunny"
		sm.refresh()
		var solid_a := 0.0
		for mi in sm._puffs:
			solid_a = maxf(solid_a, (mi.material_override as StandardMaterial3D).albedo_color.a)
		check(sm.house_keep() == 1.0 and solid_a > 0.0, "a solid house's smoke is whole (%.2f)" % solid_a)
		if own >= 0:
			# Another thing faded, with a box that holds the vent (a tree, a neighbour): no effect.
			for i in occ.count():
				if i != own:
					occ._groups[i].now = OC.FADED
			occ._groups.append({"nodes": [], "box": AABB(sm.position - Vector3.ONE, Vector3.ONE * 2.0), "now": OC.FADED, "target": 0.0, "tag": ""})
			sm.refresh()
			check(sm.house_keep() == 1.0, "a faded tree or neighbour over the vent does not fade another house's smoke")
			occ._groups.pop_back()
			for i in occ.count():
				occ._groups[i].now = 0.0
			occ._groups[own].now = OC.FADED
			check(is_equal_approx(occ.fade_of_tag(sm._tag), OC.FADED), "Occluders.fade_of_tag: the faded house")
			sm.refresh()
			var faded_a := 0.0
			for mi in sm._puffs:
				faded_a = maxf(faded_a, (mi.material_override as StandardMaterial3D).albedo_color.a)
			check(is_equal_approx(sm.house_keep(), keep) and faded_a <= solid_a * keep + 0.02, "a see-through house's smoke fades with it (%.2f of %.2f)" % [faded_a, solid_a])
			occ._groups[own].now = 0.0
			sm.refresh()
			check(sm.house_keep() == 1.0, "the smoke comes back whole with its house")
		g.weather_today = weather0
	town.free()
	var inside: Node3D = load("res://scripts/world3d/map_world.gd").new()
	inside.build(MapManager.data("tome_house"))
	check(inside.get_children().filter(func(n): return n.get_script() == HS).is_empty(), "indoors (Tome's house): no hearth smoke")
	inside.free()
	g.hour = hour0
	g.minute = min0
	g.weather_today = weather0


func _k(file: String) -> GDScript:
	return load("res://scripts/world3d/%s.gd" % file)


## True when two colours are the same as an RGBA8 picture stores them.
func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.006 and absf(a.g - b.g) < 0.006 and absf(a.b - b.b) < 0.006 and a.a > 0.0


func mv_src_early() -> String:
	return FileAccess.get_file_as_string("res://scripts/world/map_view.gd")


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: " + what)


## Faster first visits (2026-11-07): meshes the same every build are kept a run (MeshCache) and
## placed again; a world built again looks the same piece by piece, with its own materials.
func _mesh_cache() -> void:
	var MeshCacheS: GDScript = load("res://scripts/world3d/mesh_cache.gd")
	var fw: GDScript = load("res://scripts/world3d/farm_world.gd")
	var snow_layer: GDScript = load("res://scripts/world3d/snow_layer.gd")
	var runs := [0]
	var make := func(w: Node3D) -> float:
		runs[0] += 1
		w._box(Vector3(1, 0.5, 1), Vector3(2.5, 0.25, 3.5), w.flat_material(Color("2e221a")))
		w._snow_top(Vector3(0.9, 0.03, 0.9), Vector3(2.5, 0.52, 3.5))
		return 1.5
	var a: Node3D = fw.new()
	var b: Node3D = fw.new()
	var id := "test|box %d" % Time.get_ticks_usec()
	var out_a: Variant = MeshCacheS.build(a, id, make.bind(a))
	var out_b: Variant = MeshCacheS.build(b, id, make.bind(b))
	var ka := a.get_children()
	var kb := b.get_children()
	var same := ka.size() == 2 and kb.size() == 2
	for i in mini(ka.size(), kb.size()):
		same = same and ka[i].mesh == kb[i].mesh and ka[i].transform == kb[i].transform and ka[i].cast_shadow == kb[i].cast_shadow \
			and ka[i].material_override != kb[i].material_override and ka[i].material_override.get_class() == kb[i].material_override.get_class()
	check(runs[0] == 1 and out_a == 1.5 and out_b == 1.5 and same and MeshCacheS.kept(id),
		"mesh cache: the second build places the kept meshes (built %d times, %s / %s, same pieces %s)" % [runs[0], out_a, out_b, same])
	check(b._snow_mats.size() == 1 and kb.size() == 2 and b._snow_mats[0] == kb[1].material_override
		and kb[1].material_override.shader == snow_layer.top_material().shader,
		"mesh cache: the snow top's own material is in the new world's snow (set_snow drives it)")
	a.free()
	b.free()
	# A build with a lit window is kept too: the window is listed on every world, the build ran once.
	runs[0] = 0
	var lit := func(w: Node3D) -> void:
		runs[0] += 1
		w._lit_picture("build:shoji", Vector2(0.5, 0.5), Vector3(1, 1, 1))
	id = "test|lit %d" % Time.get_ticks_usec()
	for i in 2:
		var w: Node3D = fw.new()
		MeshCacheS.build(w, id, lit.bind(w))
		check(w.windows.size() == 1, "mesh cache: a lit window is made on every world (%d)" % i)
		w.free()
	check(runs[0] == 1 and MeshCacheS.kept(id), "mesh cache: a build with a lit window is kept (ran %d times)" % runs[0])
	# One that makes anything else (here a MultiMesh) is not kept: it runs each time.
	runs[0] = 0
	var multi := func(w: Node3D) -> void:
		runs[0] += 1
		w._multi(BoxMesh.new(), [Transform3D()] as Array[Transform3D], w.flat_material(Color.RED))
	id = "test|multi %d" % Time.get_ticks_usec()
	for i in 2:
		var w: Node3D = fw.new()
		MeshCacheS.build(w, id, multi.bind(w))
		check(w.get_child_count() == 1 and w.get_child(0) is MultiMeshInstance3D, "mesh cache: a MultiMesh is made on every world (%d)" % i)
		w.free()
	check(runs[0] == 2 and not MeshCacheS.kept(id), "mesh cache: a build with a MultiMesh is not kept (ran %d times)" % runs[0])
	runs[0] = 0
	id = "test|parts %d" % Time.get_ticks_usec()
	var parts := func(p: RefCounted) -> void:
		runs[0] += 1
		load("res://scripts/world3d/farm_props.gd").block(p.st(Color.RED), Rect2(0, 0, 1, 1), 0.0, Rect2(0, 0, 1, 1), 1.0)
	var m1: Dictionary = MeshCacheS.parts(id, parts)
	var m2: Dictionary = MeshCacheS.parts(id, parts)
	check(runs[0] == 1 and m1 == m2 and m1.size() == 1, "mesh cache: parts are built once and handed out again")
	# Real maps: a second village, farm, room and hill look the same piece by piece and share meshes.
	var g: Node = root.get_node("Game")
	# The farm from one fixed field: Game's own field comes from an unseeded rng, and its share of
	# field pieces (never kept) made the half-shared check pass or fail from run to run.
	var field := FarmGrid.new(g.crops)
	var seeded := RandomNumberGenerator.new()
	seeded.seed = 20261107
	field.generate(seeded)
	for map_id in ["town", "farm", "house", "hill"]:
		var m := MapManager.data(map_id)
		var worlds := []
		for i in 2:
			var w: Node3D = fw.new() if m.farm else load("res://scripts/world3d/map_world.gd").new()
			if m.farm:
				w.setup(field, m.gate_cells())
			else:
				w.build(m)
			worlds.append(w)
		var p0: Array = worlds[0].find_children("*", "GeometryInstance3D", true, false)
		var p1: Array = worlds[1].find_children("*", "GeometryInstance3D", true, false)
		var shared := 0
		var meshes := 0
		var alike: bool = p0.size() == p1.size() and worlds[0].windows.size() == worlds[1].windows.size() \
			and worlds[0]._snow_mats.size() == worlds[1]._snow_mats.size() and worlds[0].occluders.count() == worlds[1].occluders.count()
		var own := true
		for i in mini(p0.size(), p1.size()):
			var x: GeometryInstance3D = p0[i]
			var y: GeometryInstance3D = p1[i]
			alike = alike and x.get_class() == y.get_class() and x.transform.is_equal_approx(y.transform) and x.cast_shadow == y.cast_shadow \
				and x.layers == y.layers and x.visible == y.visible
			if x is MeshInstance3D and y is MeshInstance3D:
				shared += int(x.mesh == y.mesh)
				meshes += 1
				var ma: Material = x.material_override
				var mb: Material = y.material_override
				own = own and (ma == null or ma != mb)
				if ma is StandardMaterial3D and mb is StandardMaterial3D:
					alike = alike and ma.albedo_color == mb.albedo_color and ma.albedo_texture == mb.albedo_texture and ma.transparency == mb.transparency \
						and ma.vertex_color_use_as_albedo == mb.vertex_color_use_as_albedo and ma.shading_mode == mb.shading_mode
				elif ma is ShaderMaterial and mb is ShaderMaterial:
					alike = alike and ma.shader == mb.shader
				if x.mesh is ArrayMesh and y.mesh is ArrayMesh and x.mesh != y.mesh:
					alike = alike and x.mesh.get_surface_count() == y.mesh.get_surface_count() \
						and x.mesh.surface_get_array_len(0) == y.mesh.surface_get_array_len(0)
		check(alike and own and shared * 2 > meshes,
			"mesh cache: %s built again looks the same (%d pieces, %d of %d meshes shared, own materials %s, alike %s)" % [map_id, p0.size(), shared, meshes, own, alike])
		for w in worlds:
			w.free()
	check(PlaceholderArt.image("ground:grass:0").get_data() == PlaceholderArt.tex("ground:grass:0").get_image().get_data(),
		"the kept tile pictures are the textures' pictures")


## A thing that fades in the farmer's way gets its own materials (Occluders.add): one only its
## meshes hold is used as it is (no copy), one anything else holds is copied (cheaper rebuilds,
## 2026-11-07).
func _occluder_own() -> void:
	var occ: RefCounted = _k("occluders").new()
	var parent := Node3D.new()
	var fresh: Array[int] = []
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		mi.mesh.size = Vector3(1, 2, 1)
		mi.material_override = StandardMaterial3D.new()
		parent.add_child(mi)
		fresh.append(mi.material_override.get_instance_id())
	# Two meshes wear one material, which nothing else holds.
	var kids := parent.get_children()
	kids[2].material_override = kids[1].material_override
	fresh[2] = fresh[1]
	var outside := MeshInstance3D.new()   # not in the thing, wears a material of it
	var held := StandardMaterial3D.new()  # and one a variable here holds
	held.albedo_color = Color(0.2, 0.4, 0.6)
	var a := MeshInstance3D.new()
	a.mesh = BoxMesh.new()
	a.mesh.size = Vector3(1, 2, 1)
	a.material_override = held
	parent.add_child(a)
	var shared_with_outside := MeshInstance3D.new()
	shared_with_outside.mesh = BoxMesh.new()
	shared_with_outside.mesh.size = Vector3(1, 2, 1)
	shared_with_outside.material_override = StandardMaterial3D.new()
	outside.material_override = shared_with_outside.material_override
	parent.add_child(shared_with_outside)
	occ.add(parent.get_children())
	kids = parent.get_children()
	var kept_fresh: bool = kids[0].material_override.get_instance_id() == fresh[0] and kids[1].material_override.get_instance_id() == fresh[1] \
		and kids[1].material_override == kids[2].material_override
	check(kept_fresh, "occluders: a material only the thing's meshes hold is used as it is, still one for both that share it")
	check(kids[3].material_override != held and kids[3].material_override.albedo_color == held.albedo_color
		and kids[4].material_override != outside.material_override,
		"occluders: a material held elsewhere (a variable, a mesh outside) is copied")
	# The copy is the same as duplicate() would make.
	var src: StandardMaterial3D = _k("farm_world").surface_material("build:plaster")
	src.albedo_color = Color(0.9, 0.8, 0.7, 0.5)
	src.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	src.set_meta("solid", [0, 1.0])
	var c: Material = _k("mesh_cache").copy(src)
	var d: Material = src.duplicate()
	var same := c != src
	for prop in d.get_property_list():
		if prop.usage & PROPERTY_USAGE_STORAGE:
			var x: Variant = c.get(prop.name)
			var y: Variant = d.get(prop.name)
			same = same and typeof(x) == typeof(y) and x == y
	check(same and c.get_meta("solid") == [0, 1.0], "mesh cache: a material made from its recipe equals its duplicate()")
	outside.free()
	parent.free()


## Village houses (lit windows, a shop's noren in the wind), the farmhouse and the stand are kept
## a run too (MeshCache): a second world gets the same windows, the noren in its own Sway, the
## NightLights group, and the same Sway poses.
func _kept_lit_and_swaying() -> void:
	var g: Node = root.get_node("Game")
	var mw: GDScript = load("res://scripts/world3d/map_world.gd")
	var worlds := []
	for i in 2:
		var w: Node3D = mw.new()
		w.build(MapManager.data("town"))
		worlds.append(w)
	var a: Node3D = worlds[0]
	var b: Node3D = worlds[1]
	var house_ids := 0
	for p in MapManager.data("town").props:
		if str(p.kind) == "village_house":
			house_ids += int(_k("mesh_cache").kept("prop|%s|%s|%s|%s" % ["town", p, g.season_name(), _k("snow_layer").map_has_snow(MapManager.data("town"))]))
	check(house_ids == 13, "mesh cache: the village's thirteen houses (the temple's halls, the street shops and the museum since the Arashiyama-style town) are kept with their windows (%d)" % house_ids)
	check(a.windows.size() > 0 and a.windows == b.windows and a.lamps == b.lamps and b.is_in_group(_k("night_lights").GROUP),
		"mesh cache: a village built again lists the same lit windows and lamps (%d, %d) and glows" % [b.windows.size(), b.lamps.size()])
	var sa: Node3D = a.get_node_or_null("WindSway")
	var sb: Node3D = b.get_node_or_null("WindSway")
	var ok: bool = sa != null and sb != null and sa.count() == sb.count() and sa.count_of("cloth") > 0
	if ok:
		sa.wind = 0.8
		sb.wind = 0.8
		sa.pose(3.7)
		sb.pose(3.7)
		for i in sa.count():
			ok = ok and sa.kind_of(i) == sb.kind_of(i) and sa.nodes_of(i).size() == sb.nodes_of(i).size()
			for k in sa.nodes_of(i).size():
				var na: Node3D = sa.nodes_of(i)[k]
				var nb: Node3D = sb.nodes_of(i)[k]
				ok = ok and na != nb and nb.get_parent() == b and na.transform.is_equal_approx(nb.transform) \
					and a.get_children().find(na) == b.get_children().find(nb)
	check(ok, "mesh cache: the noren sway in the second village as in the first (own nodes, same poses in a wind)")
	for w in worlds:
		w.free()
	# The farm: the farmhouse with its windows and the stand with its noren are kept.
	var fw: Node3D = _k("farm_world").new()
	fw.setup(g.farm, MapManager.data("farm").gate_cells())
	check(_k("mesh_cache").kept("farm|house") and _k("mesh_cache").kept("farm|stand") and fw.windows.size() == _k("lit_spots").farmhouse().size()
		and fw.get_node_or_null("WindSway") != null,
		"mesh cache: the farmhouse (with its %d windows) and the stand (its noren swaying) are kept" % fw.windows.size())
	fw.free()


## Shader warm-up (ShaderWarm): a material's kind is its switches and textures, not its colours;
## a world's new kinds (with the faded twins of what fades) are kept once and drawn by tiny quads
## in front of the camera.
func _shader_warm() -> void:
	var a: StandardMaterial3D = _k("farm_world").surface_material("build:plaster")
	var b: StandardMaterial3D = _k("farm_world").surface_material("build:plaster")
	b.albedo_color = Color(0.3, 0.5, 0.7)
	var c: StandardMaterial3D = _k("farm_world").flat_material(Color.RED)
	check(_k("shader_warm").signature(a) == _k("shader_warm").signature(b) and _k("shader_warm").signature(a) != _k("shader_warm").signature(c)
		and _k("shader_warm").signature(a) != _k("shader_warm").signature(_k("shader_warm").faded(a)) and _k("shader_warm").signature(a) != _k("shader_warm").signature(a, true),
		"shader warm: one kind for the same switches in another colour; another when flat, faded or on a MultiMesh")
	_k("shader_warm").clear()
	var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
	w.build(MapManager.data("town"))
	var first: Array = _k("shader_warm").news(w)
	var again: Array = _k("shader_warm").news(w)
	var faded := first.filter(func(k): return k.mat is StandardMaterial3D and k.mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA)
	var multi := first.filter(func(k): return k.multi)
	check(first.size() > 5 and again.is_empty() and faded.size() > 0 and multi.size() > 0 and _k("shader_warm").count() == first.size(),
		"shader warm: the village's kinds kept once (%d, %d faded, %d on MultiMeshes; again %d)" % [first.size(), faded.size(), multi.size(), again.size()])
	var cam := Camera3D.new()
	var holder := Node3D.new()
	holder.add_child(cam)
	var node: Node3D = _k("shader_warm").show(holder, cam, first)
	var near := true
	var quads: Array = node.get_children().filter(func(q): return q is GeometryInstance3D)
	for q in quads:
		near = near and (q.position - cam.position).length() < 1.0 and q.material_override in first.map(func(k): return k.mat)
	check(quads.size() == first.size() and near and _k("shader_warm").show(holder, cam, again) == null,
		"shader warm: one tiny quad a new kind, just in front of the camera; none when nothing is new")
	# The night's lamps make another variant on what they light: those quads stand under a lamp
	# like theirs (no shadows, the same cull mask) reaching only the quads; the ground's do not.
	var lamps: Array = node.get_children().filter(func(q): return q is OmniLight3D)
	var lit := first.filter(func(k): return k.lit)
	var reach := true
	var layers_ok := true
	for i in quads.size():
		layers_ok = layers_ok and quads[i].layers == (_k("night_lamps").LIT_MASK if first[i].lit else _k("night_lamps").GROUND_LAYER)
		if lamps.size() == 1:
			reach = reach and (quads[i].position - lamps[0].position).length() < lamps[0].omni_range
	check(lamps.size() == 1 and not lamps[0].shadow_enabled and lamps[0].light_cull_mask == _k("night_lamps").LIT_MASK
		and lamps[0].omni_range < _k("shader_warm").NEAR and reach and layers_ok and lit.size() > 5 and lit.size() < first.size(),
		"shader warm: a lamp over the lit kinds' quads (%d of %d lit), reaching only them" % [lit.size(), first.size()])
	holder.free()
	w.free()
	# A kind first seen on the ground is kept again where a lamp lights it; not the other way.
	_k("shader_warm").clear()
	var plain: StandardMaterial3D = _k("farm_world").flat_material(Color(0.2, 0.6, 0.3))
	var on_ground := MeshInstance3D.new()
	on_ground.material_override = plain
	on_ground.layers = _k("night_lamps").GROUND_LAYER
	var on_wall := MeshInstance3D.new()
	on_wall.material_override = plain
	var wn := Node3D.new()
	wn.add_child(on_ground)
	var ground_first: Array = _k("shader_warm").news(wn)
	wn.add_child(on_wall)
	var then_lit: Array = _k("shader_warm").news(wn)
	var wn2 := Node3D.new()
	var g2 := MeshInstance3D.new()
	g2.material_override = plain.duplicate()
	g2.layers = _k("night_lamps").GROUND_LAYER
	wn2.add_child(g2)
	var ground_after: Array = _k("shader_warm").news(wn2)
	check(ground_first.size() == 1 and not ground_first[0].lit and then_lit.size() == 1 and then_lit[0].lit and ground_after.is_empty(),
		"shader warm: a kind seen on the ground, then lit, is kept lit too; on the ground again, nothing new")
	wn.free()
	wn2.free()
	_k("shader_warm").clear()


## Maps next door built ahead (Main3D._prebuild): while the farmer stands still the farm's
## doors' maps are built a few steps a frame and kept (outdoor first, none past KEEP_WORLDS);
## going through finds the world ready; one half built is finished on the way in.
func _prebuilt_worlds(g: Node) -> void:
	g.maps.place("farm", Vector2i(10, 10), Vector2i.DOWN)
	_scene._enter_map()
	_scene._drop_worlds()
	var before: int = _scene.prebuilt
	_scene.player.moving = true
	_scene._prebuild(1.0)
	check(_scene._pre.is_empty(), "built ahead: nothing while the farmer walks")
	_scene.player.moving = false
	_scene._prebuild(0.1)
	check(_scene._pre.is_empty(), "built ahead: not before the farmer has stood still a moment")
	var first := ""
	for i in 3000:
		_scene._prebuild(0.1)
		if first == "" and not _scene._pre.is_empty():
			first = _scene._pre.id
		if _scene._pre.is_empty() and _scene._next_prebuild() == null:
			break
	var ids: Array = _scene._worlds.keys()
	ids.sort()
	check(first == "town" and ids == ["barn", "coop", "house", "town"] and _scene.prebuilt - before == 4,
		"built ahead from the farm: the village first, then the house, coop and barn (%s first, %s)" % [first, ids])
	var ok := true
	for id in ids:
		var w: Node = _scene._worlds[id].world
		ok = ok and not w.is_inside_tree() and w.away and _scene._worlds[id].key == _scene.world_key(MapManager.data(id))
	check(ok, "built ahead: kept out of the tree, away, for today's look")
	var town_world: Node = _scene._worlds.town.world if _scene._worlds.has("town") else null
	g.maps.place("town", Vector2i(2, 10), Vector2i.RIGHT)
	_scene._enter_map()
	check(town_world != null and _scene.world == town_world and _scene.world.is_inside_tree(), "built ahead: the village is ready on the way in")
	# Half built: the rest of its steps on the way in, the same world.
	_scene._drop_worlds()
	var guard := 0
	while (_scene._pre.is_empty() or _scene._pre.next < 1) and guard < 100:
		_scene._prebuild(0.1)
		guard += 1
	var half_id: String = _scene._pre.get("id", "")
	var half: Node = _scene._pre.get("world")
	var at: int = _scene._pre.get("next", 0)
	var steps: int = _scene._pre.get("steps", []).size()
	check(half_id != "" and at < steps, "built ahead: one under way (%s, step %d of %d)" % [half_id, at, steps])
	if half_id != "" and at < steps:
		var m := MapManager.data(half_id)
		g.maps.place(half_id, m.spawns.values()[0][0], Vector2i.DOWN)
		_scene._enter_map()
		check(_scene.world == half and _scene._pre.is_empty() and _scene.world.get_meta("map_id") == half_id,
			"built ahead: the half built %s is finished on the way in" % half_id)
	_scene._still = 1.0
	_scene._prebuild(0.1)
	_scene._on_day_started()
	check(_scene._pre.is_empty() and _scene._worlds.is_empty(), "built ahead: a new day drops them")

## Walking (playtest 2026-11-07: the farmer stuck on things until wiggled free): straight into a
## corner a few pixels off a gap slides into the gap and through it; a solid cell that came
## over the feet never traps them.
func _walk_slide() -> void:
	var g: Node = root.get_node("Game")
	var farm := FarmGrid.new(g.crops)
	var at := Vector2i(-1, -1)   # a clear 5 x 5 patch of field
	for y in range(4, FarmGrid.H - 6):
		for x in range(4, FarmGrid.W - 6):
			var ok := true
			for dy in 5:
				for dx in 5:
					if not farm.can_farm(Vector2i(x + dx, y + dy)):
						ok = false
			if ok:
				at = Vector2i(x, y)
				break
		if at.x >= 0:
			break
	check(at.x >= 0, "walking: a clear patch of field to test on")
	if at.x < 0:
		return
	for dy in 5:
		for dx in 5:
			farm.cell(at + Vector2i(dx, dy)).obj = FarmGrid.Obj.NONE
	var gap := at + Vector2i(2, 2)
	farm.cell(gap + Vector2i.LEFT).obj = FarmGrid.Obj.ROCK
	farm.cell(gap + Vector2i.RIGHT).obj = FarmGrid.Obj.ROCK
	var saved_farm: FarmGrid = g.farm
	var saved_id: String = g.maps.id
	var saved_pos: Vector2 = g.maps.pos
	g.farm = farm
	g.maps.id = MapManager.FARM
	var p: Node2D = load("res://scripts/player/player.gd").new()
	p.farm = farm
	# Below the gap, 6 px right of its middle: the right foot hits the rock beside it.
	p.position = Vector2(gap.x * 16 + 8 + 6, (gap.y + 1) * 16 + 4)
	var d := Vector2(0, -2)
	check(not p._try_move(d), "walking: 6 px off the gap the step up is blocked by the rock")
	var x0 := p.position.x
	check(p._slide(d) and p.position.x < x0 and p.position.y == (gap.y + 1) * 16 + 4, "walking: blocked, the farmer slides sideways towards the gap (%s)" % p.position)
	for i in 40:
		if not p._try_move(d):
			p._slide(d)
	check(p.position.y < gap.y * 16, "walking: holding up walks round the corner and through the gap (%s)" % p.position)
	# Far off any gap: no slide.
	var q: Node2D = load("res://scripts/player/player.gd").new()
	q.farm = farm
	farm.cell(gap).obj = FarmGrid.Obj.ROCK
	q.position = Vector2(gap.x * 16 + 8, (gap.y + 1) * 16 + 4)
	check(not q._try_move(d) and not q._slide(d) and q.position == Vector2(gap.x * 16 + 8, (gap.y + 1) * 16 + 4), "walking: a wall with no gap near stays a wall")
	# A rock over the feet: every step out is free, a step into another rock is not.
	var r: Node2D = load("res://scripts/player/player.gd").new()
	r.farm = farm
	var mid := at + Vector2i(2, 4)
	r.position = Vector2(mid.x * 16 + 8, mid.y * 16 + 8)
	farm.cell(mid).obj = FarmGrid.Obj.ROCK
	check(r._try_move(Vector2(0, 2)) and r._try_move(Vector2(2, 0)), "walking: a solid cell under the feet lets them walk off it")
	farm.cell(mid + Vector2i.LEFT).obj = FarmGrid.Obj.ROCK
	r.position = Vector2(mid.x * 16 + 8, mid.y * 16 + 8)
	check(not r._try_move(Vector2(-4, 0)), "walking: but not into the next one")
	# Running into a map's edge exit (playtest 2026-11-07: only walking went through): the feet
	# stop up to a running step short of the edge, and the exit is still found (the village's
	# lane west to the farm, off its west edge).
	g.maps.place("town", Vector2i(0, 4), Vector2i.LEFT)
	var e: Node2D = load("res://scripts/player/player.gd").new()
	e.farm = saved_farm
	var entered := []
	e.action.connect(func(kind, origin, face, _c): entered.append([kind, origin, face]))
	for gap_px in [0.2, 1.0, 1.6]:
		entered.clear()
		e.position = Vector2(5.0 + gap_px, 4 * 16 + 10)
		Input.action_press("move_left")
		Input.action_press("run")
		e._physics_process(1.0 / 60.0)
		Input.action_release("move_left")
		Input.action_release("run")
		check(not entered.is_empty() and entered[0][0] == "enter" and entered[0][2] == Vector2i.LEFT,
			"walking: running into the village's west exit %.1f px short of the edge goes through (%s, running %s)" % [gap_px, entered, e.running])
	for n in [p, q, r, e]:
		n.free()
	g.farm = saved_farm
	g.maps.id = saved_id
	g.maps.pos = saved_pos


## The map fade: never jumps on a slow frame, swaps at black, stays black HOLD_FRAMES frames.
func _fade_steps() -> void:
	var g: Node = root.get_node("Game")
	var fade_script: GDScript = load("res://scripts/ui/map_fade.gd")
	var f: Node = fade_script.new()
	var MAX_STEP: float = fade_script.MAX_STEP
	var OUT_S: float = fade_script.OUT_SECONDS
	var IN_S: float = fade_script.IN_SECONDS
	var HOLD: int = fade_script.HOLD_FRAMES
	root.add_child(f)
	var swaps := [0]
	f.run(func(): swaps[0] += 1)
	check(f.busy() and g.paused(), "fade: running holds the clock")
	f._process(1.0)   # a one-second hitch
	check(f.alpha() <= MAX_STEP / OUT_S + 0.001, "fade: a slow frame moves it one small step (%.2f)" % f.alpha())
	var frames := 0
	while swaps[0] == 0 and frames < 100:
		f._process(1.0)
		frames += 1
	check(swaps[0] == 1 and is_equal_approx(f.alpha(), 1.0), "fade: the swap comes at black")
	for i in HOLD:
		f._process(1.0)
	check(is_equal_approx(f.alpha(), 1.0), "fade: black for %d frames after the swap" % HOLD)
	f._process(1.0)
	check(f.alpha() < 1.0 and f.alpha() >= 1.0 - MAX_STEP / IN_S - 0.001, "fade: back in by small steps (%.2f)" % f.alpha())
	check(f.busy() and not g.paused(), "fade: the farmer may walk as the picture comes back")
	f.run(func(): swaps[0] += 10)   # a second change on the way back: dark again, swapped again
	frames = 0
	while f.busy() and frames < 200:
		f._process(1.0 / 60.0)
		frames += 1
	check(swaps[0] == 11 and not f.busy() and f.alpha() == 0.0 and not g.paused(), "fade: a change on the way back swaps again, then the fade ends (%d)" % swaps[0])
	f.free()


## Worlds built today are kept for going back (a build is a long frame): back on the farm the
## same world returns, its field changes caught up; a new day or a changed map builds anew.
func _kept_worlds(g: Node) -> void:
	var farm_kept: Dictionary = _scene._worlds.get("farm", {})
	check(not farm_kept.is_empty() and not farm_kept.world.is_inside_tree() and farm_kept.world.away, "kept worlds: the farm's world waits out of the tree while in the house")
	if farm_kept.is_empty():
		return
	var house_world: Node = _scene.world
	var c := Vector2i(-1, -1)
	for i in g.farm.cells.size():
		var cc := Vector2i(i % FarmGrid.W, i / FarmGrid.W)
		if g.farm.can_farm(cc) and g.farm.cell(cc).obj == FarmGrid.Obj.NONE and not g.farm.cell(cc).tilled:
			c = cc
			break
	g.farm.till(c)
	check(farm_kept.world._stale, "kept worlds: a field change while away only marks the farm stale")
	g.maps.place("farm", Vector2i(10, 10), Vector2i.DOWN)
	_scene._enter_map()
	check(_scene.world == farm_kept.world and _scene.world.is_inside_tree() and not _scene.world.away and not _scene.world._stale,
		"kept worlds: back on the farm the same world returns and catches up")
	check(_scene.world.find_children("*", "", false, false).filter(func(n): return n.get_script() != null and n.get_script().resource_path.ends_with("villager_sprites.gd")).size() == 1,
		"kept worlds: one fresh set of villagers and animals on it")
	check(_scene._worlds.has("house") and _scene._worlds.house.world == house_world, "kept worlds: and the house waits in turn")
	g.maps.place("house", Vector2i(3, 3), Vector2i.UP)
	_scene._enter_map()
	check(_scene.world == house_world, "kept worlds: the house again, not rebuilt")
	_scene._on_day_started()
	check(_scene._worlds.is_empty(), "kept worlds: a new day drops them")
	g.day += 1
	g.maps.place("farm", Vector2i(10, 10), Vector2i.DOWN)
	_scene._enter_map()
	check(_scene.world != farm_kept.world, "kept worlds: the next day the farm is built anew")


## Mio's ferry boat and landing on the river (heart_mio_6 names the boat): both stand on the
## water below her hut and keep the shore open, the name shows by her answer (mio_boat), its two
## pictures are drawn and differ, and the 3D river builds the hull.
func _ferry_boat() -> void:
	var river: MapData = MapManager.load_map("river", null, {})[1]
	var boat := river.prop_at(Vector2i(14, 7))
	var stage := river.prop_at(Vector2i(13, 6))
	check(boat.get("kind", "") == "ferry_boat" and boat.size == Vector2i(3, 1) and stage.get("kind", "") == "landing", "the boat (3 x 1) and its landing below Mio's hut")
	for c in [Vector2i(13, 6), Vector2i(13, 7), Vector2i(14, 7), Vector2i(15, 7)]:
		check(river.tile(c) == "water", "%s is on the water" % c)
	for c in [Vector2i(13, 5), Vector2i(14, 5), Vector2i(12, 5)]:
		check(not river.is_solid(c), "the shore at %s stays open" % c)
	check(river.spawns.has("ferry"), "a ferry spawn to look at it from")
	var names := func(f: Dictionary) -> Array:
		var out := []
		for p in MapManager.load_map("river", null, f)[1].props:
			if p.kind == "boat_name":
				out.append(StoryView.art_key(p))
		return out
	check(names.call({}).is_empty(), "no name before Mio has named the boat")
	check(names.call({"mio_boat": "father"}) == ["story:boat_father"] and names.call({"mio_boat": "new"}) == ["story:boat_new"],
		"her father's name or the new one, by her answer")
	var a := PlaceholderArt.tex("story:boat_father").get_image()
	var b := PlaceholderArt.tex("story:boat_new").get_image()
	check(a.get_size() == Vector2i(14, 6) and a.get_data() != b.get_data(), "the two names are drawn and differ")
	var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
	w.build(river)
	var ride: Node3D = w.get_node_or_null("FerryBoat")
	var hull := 0 if ride == null else ride.get_children().filter(func(c): return c is MeshInstance3D and c.material_override is StandardMaterial3D and c.material_override.albedo_color == Color("8a6440")).size()
	w.free()
	check(hull > 0, "the 3D river has the boat's hull, in the piece that moves (%d)" % hull)
	var named: Node3D = load("res://scripts/world3d/map_world.gd").new()
	named.build(MapManager.load_map("river", null, {"mio_boat": "new"})[1])
	var on_boat: Node3D = named.get_node_or_null("FerryBoat")
	check(on_boat != null and on_boat.get_children().any(func(c): return c is MeshInstance3D and c.mesh is QuadMesh),
		"its painted name goes with it")
	named.free()
	var fv := FerryView.new(river)
	check(fv.has_boat(), "the flat view draws the boat")
	fv.free()


## Shino's drying rack by her vats (DyeCloth): in Minamino beside the vats, its cells solid and
## her work spots open; out 7:00-17:00 on dry days only; three shades, the palest first; the
## pictures drawn; the 3D rack builds its frame and three swaying lengths shown by the clock;
## the flat view's strips shift downwind, the hem the most, none in still air.
func _dye_cloth() -> void:
	var m: MapData = MapManager.load_map("minamino", null, {})[1]
	var rack := m.prop_at(Vector2i(0, 15))
	check(rack.get("kind", "") == DyeCloth.KIND and rack.size == Vector2i(2, 3), "the drying rack (2 x 3) west of Shino's vats")
	check(m.prop_at(Vector2i(2, 15)).get("kind", "") == "water_tub", "the first pole is beside the vats")
	for c in [Vector2i(0, 15), Vector2i(1, 16), Vector2i(1, 17)]:
		check(m.is_solid(c), "the rack stands on %s" % c)
	for c in [Vector2i(1, 14), Vector2i(2, 16), Vector2i(3, 16), Vector2i(4, 16)]:
		check(not m.is_solid(c), "Shino's way at %s stays open" % c)
	check(DyeCloth.out(rack, 10 * 60, "sunny") and DyeCloth.out(rack, 7 * 60, "sunny") and DyeCloth.out(rack, 16 * 60 + 59, "sunny"),
		"out in her hours on a dry day")
	check(not DyeCloth.out(rack, 6 * 60 + 59, "sunny") and not DyeCloth.out(rack, 17 * 60, "sunny") and not DyeCloth.out(rack, 22 * 60, "sunny"),
		"taken in before seven and from five")
	for look in ["rain", "storm", "snow", "blizzard"]:
		check(not DyeCloth.out(rack, 10 * 60, look), "taken in on a %s day" % look)
	check(DyeCloth.out(rack, 10 * 60, "sunny", "mon", "spring", 1) and not DyeCloth.out(rack, 10 * 60, "sunny", "sun", "spring", 7),
		"in on Sundays, when her vats rest")
	check(not DyeCloth.out(rack, 10 * 60, "sunny", "tue", "winter", 4) and DyeCloth.out(rack, 10 * 60, "sunny", "wed", "winter", 5),
		"in on her birthday (winter 4), out the day after")
	var shades := DyeCloth.shades(rack)
	check(shades.size() == 3 and shades[0].get_luminance() > shades[1].get_luminance() and shades[1].get_luminance() > shades[2].get_luminance(),
		"three lengths, the palest on the first pole and the darkest on the last")
	var a := PlaceholderArt.tex(DyeCloth.art_key(shades[0])).get_image()
	var b := PlaceholderArt.tex(DyeCloth.art_key(shades[2])).get_image()
	check(a.get_size() == Vector2i(DyeCloth.ART_W, DyeCloth.ART_H) and a.get_data() != b.get_data() and a.get_pixel(5, 10).a > 0.9,
		"the lengths are drawn, each in its own blue")
	var g: Node = root.get_node("Game")
	var keep := [g.hour, g.minute, g.weather_today]
	g.hour = 10
	g.minute = 0
	g.weather_today = "sunny"
	var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
	w.build(m)
	root.add_child(w)
	var show: Node3D = w.get_node_or_null("DyeCloth")
	var sway: Node = w.get_node_or_null("WindSway")   # OutdoorProps.SWAY
	check(show != null and show.get_child_count() == 3 and show.visible, "the 3D rack hangs its three lengths at 10:00 on a sunny day")
	var poles := w.get_children().filter(func(c): return c is MeshInstance3D and c.material_override is StandardMaterial3D and c.material_override.albedo_color == Color("cdbd80")).size()
	check(poles > 0, "and its bamboo poles (%d)" % poles)
	if show != null and sway != null:
		var cloth: MeshInstance3D = show.get_child(2)
		var i := -1
		for k in sway.count():
			if cloth in sway.nodes_of(k):
				i = k
		check(i >= 0 and sway.kind_of(i) == "cloth", "each length sways as a cloth")
		if i >= 0:
			sway.wind = 0.0
			sway.pose(3.0)
			var rest: Vector3 = sway.moved(i, Vector3(0, -DyeCloth.DROP, 0))
			sway.wind = 0.5
			sway.pose(3.0)
			var blown: Vector3 = sway.moved(i, Vector3(0, -DyeCloth.DROP, 0))
			check(rest.is_equal_approx(Vector3(0, -DyeCloth.DROP, 0)) and blown.x > 0.1, "still in calm air, the hem blown downwind in a wind (%s)" % blown)
		g.hour = 18
		show.refresh()
		check(not show.visible, "taken in at 18:00, the frame left standing")
		g.hour = 10
		g.weather_today = "rain"
		show.refresh()
		check(not show.visible, "and on a rainy morning")
	w.queue_free()
	var calm := DyeClothView.band_shifts(0.0, 4.0, 0.0)
	var gale := DyeClothView.band_shifts(1.0, 4.0, 0.0)
	check(calm.all(func(x): return x == 0), "the flat view's lengths hang straight in still air")
	var rising := true
	for k in range(1, gale.size()):
		rising = rising and gale[k] >= gale[k - 1]
	check(DyeCloth.STREAM == load("res://scripts/world3d/outdoor_props.gd").Sway.CLOTH_STREAM, "the flat view's shear is the 3D cloth's")
	check(gale[0] == 0 and gale.back() > 0 and rising, "in a gale the strips shift downwind, the hem the most %s" % [gale])
	g.weather_today = "sunny"
	var v := DyeClothView.new(m)
	root.add_child(v)
	check(v.has_racks() and v.cloth_out(), "the flat view hangs the cloth at 10:00 on a sunny day")
	g.hour = 20
	v.refresh()
	check(not v.cloth_out(), "and takes it in at night")
	v.queue_free()
	g.hour = keep[0]
	g.minute = keep[1]
	g.weather_today = keep[2]


## The noren Shino dyed (heart_shino_6, shino_noren rows / flowers): over the farmhouse door
## by the farmer's answer, and her own new one with the dye house's mark over her door; none
## before; the three pictures drawn and different; the doors still work; the 3D noren sways.
func _shino_noren() -> void:
	var keys := func(map_id: String, f: Dictionary) -> Array:
		var out := []
		for p in MapManager.load_map(map_id, null, f)[1].props:
			if p.kind == "noren":
				out.append(StoryView.art_key(p))
		return out
	check(keys.call("farm", {}).is_empty() and keys.call("minamino", {}).is_empty(), "no noren before Shino has dyed one")
	check(keys.call("farm", {"shino_noren": "rows"}) == ["story:noren_rows"] and keys.call("farm", {"shino_noren": "flowers"}) == ["story:noren_flowers"],
		"the farmhouse noren by the farmer's answer: the field's rows or her wildflowers")
	check(keys.call("minamino", {"shino_noren": "rows"}) == ["story:noren_shino"] and keys.call("minamino", {"shino_noren": "flowers"}) == ["story:noren_shino"],
		"and her own new one over the dye house door either way")
	var imgs := []
	for k in ["story:noren_rows", "story:noren_flowers", "story:noren_shino"]:
		imgs.append(PlaceholderArt.tex(k).get_image())
	check(imgs[0].get_size() == Vector2i(22, 10) and imgs[0].get_data() != imgs[1].get_data() and imgs[1].get_data() != imgs[2].get_data() and imgs[0].get_data() != imgs[2].get_data(),
		"the three noren are drawn and differ")
	var m: MapData = MapManager.load_map("minamino", null, {"shino_noren": "rows"})[1]
	check(m.door_at(Vector2i(1, 13)).get("to", "") == "shino_house", "the dye house door still opens under it")
	var farm: MapData = MapManager.load_map("farm", null, {"shino_noren": "rows"})[1]
	check(not farm.door_at(Vector2i(4, 3)).is_empty() or farm.is_solid(Vector2i(4, 3)) == MapManager.load_map("farm", null, {})[1].is_solid(Vector2i(4, 3)),
		"the farmhouse door is as it was")
	var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
	w.build(m)
	var cloth: MeshInstance3D = null
	for c in w.get_children():
		if c is MeshInstance3D and c.material_override is StandardMaterial3D and c.material_override.albedo_texture == PlaceholderArt.tex("story:noren_shino"):
			cloth = c
	var sway: Node = w.get_node_or_null("WindSway")
	var swaying := false
	if sway != null and cloth != null:
		for i in sway.count():
			swaying = swaying or cloth in sway.nodes_of(i)
	check(cloth != null and swaying, "the 3D dye house hangs it, swaying in the wind")
	w.free()


## The persimmon twig Kiku gave (heart_kiku_6, kiku_scion door / field): planted by the farmhouse
## door or at the field's edge by the farmer's answer, none before; solid, off the door path, the
## plots' rows, the bin and the gate road; the four seasons' pictures drawn and different.
## The greenhouse (data/maps/greenhouse.json, the farm's extension `greenhouse`): its door on the
## farm only once built, the way in and out, the beds open floor, the tub and bench, the lumber
## while Hachiro builds it (the gap's stack hidden), Game's field and cells inside and out, and in
## 3D the glasshouse on the farm (GreenhouseProps, kept as farm|greenhouse) and the beds' world.
func _greenhouse() -> void:
	var g: Node = root.get_node("Game")
	g.new_game()
	var farm: MapData = MapManager.load_map("farm", [])[1]
	check(farm.door_at(FarmGrid.GREENHOUSE_DOOR).is_empty(), "greenhouse: no door on the unbuilt farm")
	farm = MapManager.load_map("farm", ["greenhouse"])[1]
	var door := farm.door_at(FarmGrid.GREENHOUSE_DOOR)
	check(door.get("to", "") == "greenhouse" and door.spawn == Vector2i(4, 6) and door.facing == Vector2i.UP, "greenhouse: the built farm's door leads in")
	check(farm.door_at(Vector2i(4, 3)).get("to", "") == "house" and farm.doors.size() == 5, "greenhouse: the farm keeps its other doors")
	var m := MapManager.data("greenhouse")
	var back: Dictionary = m.door_at(Vector2i(4, 7))
	check(back.get("to", "") == "farm" and back.spawn == Vector2i(27, 17) and not m.is_solid(m.spawns.start[0]), "greenhouse: its door out leads to the cell before the farm's door")
	check(m.prop_at(Vector2i(8, 1)).get("use", "") == "water" and m.prop_at(Vector2i(1, 1)).get("kind", "") == "potting_bench", "greenhouse: the water tub and the potting bench at the back")
	var walk := _walkable(m, m.spawns.start[0])
	for y in range(m.plots.position.y, m.plots.end.y):
		for x in range(m.plots.position.x, m.plots.end.x):
			check(walk.has(Vector2i(x, y)), "greenhouse: bed (%d, %d) can be walked to" % [x, y])
	# The work: the lumber by the site, not in the gap; the spots Hachiro and the farmer use free.
	var working: MapData = MapManager.load_map("farm", [], {"house_work": "greenhouse", "farm_work": "greenhouse", "greenhouse_work": true})[1]
	var lumber := working.props.filter(func(p): return p.kind == "lumber")
	check(lumber.size() == 1 and lumber[0].cell == Vector2i(25, 17) and lumber[0].size == Vector2i(2, 1), "greenhouse: the lumber lies along the site's front only")
	for c in [Vector2i(27, 17), Vector2i(28, 17), Vector2i(28, 18), Vector2i(30, 17), Vector2i(30, 6)]:
		check(not working.is_solid(c), "greenhouse: %s stays open while it is built" % c)
	# The footprint: only once built, nothing it covers was a fixed cell or a spawn.
	var before: Dictionary = g.farm.fixed.duplicate()
	for y in range(FarmGrid.GREENHOUSE.position.y, FarmGrid.GREENHOUSE.end.y):
		for x in range(FarmGrid.GREENHOUSE.position.x, FarmGrid.GREENHOUSE.end.x):
			check(not before.has(Vector2i(x, y)) and g.farm.can_farm(Vector2i(x, y)), "greenhouse: (%d, %d) open field before it is built" % [x, y])
	g._finish_build({"build": "greenhouse", "shop": "general", "ready": 0})
	var added := 0
	for c in g.farm.fixed:
		if not before.has(c):
			added += 1
			check(FarmGrid.GREENHOUSE.has_point(c), "greenhouse: only its own cells are new (%s)" % c)
		elif before[c] != g.farm.fixed[c]:
			check(false, "greenhouse: a cell changed (%s)" % c)
	check(added == 15 and g.farm.fixed_at(FarmGrid.GREENHOUSE_DOOR) == "greenhouse_door", "greenhouse: fifteen cells, the door in the front row")
	for sp in MapManager.data("farm").spawns.values():
		check(g.farm.fixed_at(sp[0]) == "", "greenhouse: the farm spawn %s is free of buildings" % sp[0])
	for c in [Vector2i(30, 8), Vector2i(31, 5), Vector2i(31, 6), Vector2i(29, 6), Vector2i(18, 1), Vector2i(24, 15), Vector2i(30, 15), Vector2i(27, 17)]:
		check(g.farm.fixed_at(c) == before.get(c, ""), "greenhouse: %s untouched" % c)
	# Game's field: the beds inside, the farm outside.
	g.go_to_map("greenhouse", Vector2i(4, 6), Vector2i.UP)
	check(g.in_greenhouse() and g.field() == g.greenhouse and g.field_cell(Vector2i(1, 2)) == Vector2i.ZERO and g.sheltered(), "greenhouse: inside, the field is the beds from (1, 2), sheltered")
	g.go_to_map("farm", Vector2i(27, 17), Vector2i.UP)
	check(not g.in_greenhouse() and g.field() == g.farm and g.field_cell(Vector2i(3, 3)) == Vector2i(3, 3), "greenhouse: outside, the farm")
	# 3D: the glasshouse on the farm and the beds' own world.
	var w: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	load("res://scripts/world3d/greenhouse_props.gd").greenhouse(w)
	var glass := 0
	var box := AABB()
	for n in w.get_children():
		if n is MeshInstance3D:
			box = box.merge(n.transform * n.get_aabb()) if box.size != Vector3.ZERO else n.transform * n.get_aabb()
			var mat: Variant = n.material_override
			glass += int(mat is StandardMaterial3D and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and mat.albedo_texture == PlaceholderArt.tex("build:glass"))
	check(glass >= 6, "greenhouse 3D: glazed walls, roof and gables (%d glass pieces)" % glass)
	var foot := Rect2(FarmGrid.GREENHOUSE).grow(0.75)
	check(foot.has_point(Vector2(box.position.x, box.position.z)) and foot.has_point(Vector2(box.end.x, box.end.z)) and box.end.y < 2.6, "greenhouse 3D: within its footprint and low (%s)" % box)
	# Snow on the glass slopes (a sheet a bay between the rafters), the ridge cap and the barrel:
	# snow tops in the world's snow materials, casting nothing, over the roof's glass.
	var tops := 0
	var high := true
	for n in w.get_children():
		if n is MeshInstance3D and n.material_override is ShaderMaterial and n.material_override in w._snow_mats:
			tops += 1
			high = high and n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and (n.position.y > 1.4 or n.position.y > 0.5 and n.position.x > FarmGrid.GREENHOUSE.end.x)
	check(tops == w._snow_mats.size() and tops >= 11 and high, "greenhouse 3D: snow on the glass roof, ridge and barrel (%d tops)" % tops)
	w.set_snow(0.8)
	check(float(w._snow_mats[0].get_shader_parameter("cover")) == 0.8, "greenhouse 3D: its snow follows the cover")
	# The lantern inside lights the glass at night: LitSpots.greenhouse, listed for NightLights.
	var NL: GDScript = load("res://scripts/world3d/night_lights.gd")
	check(w.windows.size() == LitSpots.greenhouse().size() and w.is_in_group(NL.GROUP), "greenhouse 3D: its lit glass is listed for the night lights (%d)" % w.windows.size())
	# And the glow through its glass roof, on both slopes, just over the glass and under its snow.
	var under: bool = w.roof_glows.size() == 2
	for gl: Dictionary in w.roof_glows:
		for c: Vector3 in gl.corners:
			under = under and c.y < LitSpots.GREENHOUSE_EAVE + LitSpots.GREENHOUSE_RISE + 0.1
	check(under, "greenhouse 3D: the lantern's glow on its glass roof is listed for the night lights (%d)" % w.roof_glows.size())
	w.free()
	# The silo's cone takes snow too (the flat view's farm roofs match it).
	var sw: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	load("res://scripts/world3d/silo_props.gd").silo(sw)
	var cone := 0
	for n in sw.get_children():
		cone += int(n is MeshInstance3D and n.material_override is ShaderMaterial and n.material_override in sw._snow_mats and n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and n.position.y > 2.0)
	check(cone == 1 and sw._snow_mats.size() == 1, "silo 3D: snow on its tiled cone (%d)" % cone)
	sw.free()
	# Kept a run (MeshCache): a second build gives the same snow tops and lit glass.
	var MC: GDScript = load("res://scripts/world3d/mesh_cache.gd")
	var GP: GDScript = load("res://scripts/world3d/greenhouse_props.gd")
	var first: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	MC.build(first, "farm|greenhouse_test", func(): GP.greenhouse(first))
	var again: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	MC.build(again, "farm|greenhouse_test", func(): GP.greenhouse(again))
	check(MC.kept("farm|greenhouse_test") and again._snow_mats.size() == first._snow_mats.size() and again.windows.size() == 2
		and again.roof_glows.size() == 2 and again.is_in_group(NL.GROUP), "greenhouse 3D: kept whole, snow, lit glass and the roof's glow with it")
	first.free()
	again.free()
	var andon := m.prop_at(Vector2i(1, 6))
	check(andon.get("kind", "") == "andon" and not m.is_solid(m.spawns.start[0]) and m.door_at(Vector2i(4, 7)).get("to", "") == "farm",
		"greenhouse: the paper lantern stands inside by the door, the way out clear")
	g._demo_greenhouse()
	var beds: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	root.add_child(beds)
	beds.setup_plots(g.greenhouse)
	var sprites := 0
	for n in beds._objects.get_children():
		sprites += int(n is Sprite3D)
	check(beds.tufts == null and beds.surroundings == null and (sprites > 0 or beds.crops != null), "greenhouse 3D: the beds' world has crops, no grass or land past it (%d sprites)" % sprites)
	beds.free()
	g.new_game()


func _kiku_scion() -> void:
	var cells := func(f: Dictionary) -> Array:
		var out := []
		for p in MapManager.load_map("farm", null, f)[1].props:
			if p.kind == "scion":
				out.append(p.cell)
		return out
	check(cells.call({}).is_empty() and cells.call({"kiku_graft": true}).is_empty(), "no sapling before the farmer has chosen where it goes")
	check(cells.call({"kiku_scion": "door"}) == [Vector2i(3, 4)] and cells.call({"kiku_scion": "field"}) == [Vector2i(30, 8)],
		"the sapling by the farmhouse door or at the field's edge by the answer")
	var base: MapData = MapManager.load_map("farm", null, {})[1]
	for answer in ["door", "field"]:
		var m: MapData = MapManager.load_map("farm", null, {"kiku_scion": answer})[1]
		var c: Vector2i = cells.call({"kiku_scion": answer})[0]
		check(m.is_solid(c) and not base.is_solid(c), "the %s sapling blocks its own cell" % answer)
		var fixed := FarmGrid.new({})
		fixed.generate(RandomNumberGenerator.new())
		check(fixed.fixed_at(c) == "" and c.y != 5 and c != Vector2i(4, 4) and c != Vector2i(4, 3) and c != Vector2i(8, 6)
			and m.door_at(c).is_empty() and not m.doors.any(func(d): return c in d.cells), "and sits clear of the fixtures, doors and the road of row 5 (%s)" % answer)
	var seasons := ["spring", "summer", "fall", "winter"]
	for stage in Scion.stage_ids():
		var imgs := []
		for k in seasons:
			var img := PlaceholderArt.tex(Scion.art_key(stage, k, false)).get_image()
			check(img.get_size() == Scion.size(stage), "the %s %s is drawn at its size" % [k, stage])
			imgs.append(img.get_data())
		for i in 4:
			for j in range(i + 1, 4):
				check(imgs[i] != imgs[j], "the %s's seasons differ (%d, %d)" % [stage, i, j])
		check(PlaceholderArt.tex(Scion.art_key(stage, "winter", true)).get_image().get_data() != imgs[3], "snow lies on the winter %s" % stage)
	check(Scion.stage_ids() == ["sapling", "young", "tree"], "three stages: sapling, young, tree")
	var sizes := Scion.stage_ids().map(func(s): return Scion.size(s))
	check(sizes[0].y < sizes[1].y and sizes[1].y < sizes[2].y, "it grows taller each stage")
	check(sizes.all(func(z): return z.x <= 26), "never wider than the cell and a third either side (clear of the door's column)")
	# Persimmons: only the grown tree in fall; the fall picture has more orange than the young one's.
	check(Scion.fruits("tree", "fall") and not Scion.fruits("tree", "summer") and not Scion.fruits("young", "fall") and not Scion.fruits("sapling", "fall"),
		"persimmons hang on the grown tree in fall")
	var orange := func(key: String) -> int:
		var img := PlaceholderArt.tex(key).get_image()
		var tones := {}   # the fruit's refined tones (ItemArt.refine)
		for t: Color in ItemArt.tones(PlaceholderArt.PERSIMMON):
			tones[FigureArt._key(t)] = true
		var n := 0
		for y in img.get_height():
			for x in img.get_width():
				n += int(tones.has(img.get_pixel(x, y).to_html()))
		return n
	check(orange.call(Scion.art_key("tree", "fall", false)) >= 8 * 4 and orange.call(Scion.art_key("young", "fall", false)) == 0,
		"the tree's fall crown hangs persimmons, the young tree's none")
	check(orange.call(Scion.art_key("tree", "fall", false, 1)) < orange.call(Scion.art_key("tree", "fall", false)) and orange.call(Scion.art_key("tree", "fall", false, 2)) == 0
		and Scion.art_key("tree", "summer", false, 1) == Scion.art_key("tree", "summer", false), "picking takes persimmons off the drawn tree (fall only)")
	# Growth by the days since planting (kiku_scion_day), a year being 120 days.
	var days: int = 4 * root.get_node("Game").DAYS_PER_SEASON
	var f := {"kiku_scion": "door", "kiku_scion_day": 10}
	check(Scion.stage(f, 10) == "sapling" and Scion.stage(f, 10 + days - 1) == "sapling", "a sapling through its first year")
	check(Scion.stage(f, 10 + days) == "young" and Scion.stage(f, 10 + 2 * days - 1) == "young", "a young tree in its second")
	check(Scion.stage(f, 10 + 2 * days) == "tree" and Scion.stage(f, 10 + 9 * days) == "tree", "a small fruiting tree from its third on")
	check(Scion.stage(f, 3) == "sapling", "a day before planting reads as planted today")
	# An old save: the place chosen, no day kept. It is given the day it is first seen.
	var old := {"kiku_scion": "field"}
	check(Scion.stage(old, 400) == "sapling", "no planting day: a sapling")
	check(Scion.record(old, 400) and old.kiku_scion_day == 400 and not Scion.record(old, 500) and old.kiku_scion_day == 400,
		"an old save's twig is planted the day it is loaded on, once")
	check(not Scion.record({}, 5) and not Scion.record({"kiku_graft": true}, 5), "nothing kept before the farmer chose a place")
	# The event keeps the day: heart_kiku_6 has the date step, and it sets today's day number.
	var ev: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(EventRunner.DIR + "heart_kiku_6.json"))
	check(ev.steps.any(func(s): return s.get("do") == "date" and s.get("flag") == Scion.day_flag()), "Kiku's band 6 scene keeps the planting day")
	var g: Node = root.get_node("Game")
	var keep: Dictionary = g.flags.duplicate()
	g.flags.erase("kiku_scion_day")
	var r := EventRunner.new({"steps": [{"do": "date", "flag": "kiku_scion_day"}]}, g)
	check(r.error == "", "a date step is a step (%s)" % r.error)
	r.update(0.1)
	check(g.flags.get("kiku_scion_day") == g.day_number(), "the date step keeps today's day number (%s)" % str(g.flags.get("kiku_scion_day")))
	g.flags = keep
	var key := StoryView.art_key({"kind": "scion"})
	var game_season: String = g.season_name()
	check(key == Scion.art_key(Scion.stage(g.flags, g.day_number()), game_season, Scion.snowy(game_season, g.snow_cover)), "the picture follows the age and the season")
	var w: Node3D = load("res://scripts/world3d/farm_world.gd").new()
	var farm_w: Node3D = w
	var props_script = load("res://scripts/world3d/story_props.gd")
	var sprites := 0
	var m: MapData = MapManager.load_map("farm", null, {"kiku_scion": "door"})[1]
	for p in m.props:
		if p.kind == "scion":
			props_script.prop(farm_w, p)
	for c in farm_w.get_children():
		sprites += int(c is Sprite3D and c.texture == PlaceholderArt.tex(key))
	check(sprites == 1, "the 3D view stands one sapling sprite")
	w.free()

## The story props (PlaceholderArt._story, _noren_story, _scion_story) are laid in flat
## materials and toned by ItemArt.refine: every kind, noren style and scion stage / season /
## snow keeps its size, has no near-black 2a1e1e pixel and at least four colours. The noren's
## slits stay see-through; the old kiln's wear overlay keeps its own crack colour.
func _story_art_refined() -> void:
	var old := FigureArt._key(PlaceholderArt.OUTLINE)
	var sizes := {"boat_father": Vector2i(14, 6), "boat_new": Vector2i(14, 6), "captain_jar": Vector2i(10, 13),
		"frog": Vector2i(12, 10), "jizo_bibs": Vector2i(8, 7), "jizo_scarf": Vector2i(10, 9), "kiln_mark": Vector2i(10, 8),
		"kiln_site": Vector2i(32, 30), "kiln_new": Vector2i(32, 30), "rope_lift": Vector2i(20, 28), "lumber": Vector2i(16, 28),
		"door_bell": Vector2i(12, 16), "sign_old": Vector2i(48, 14), "sign_new": Vector2i(48, 14), "ume_jar": Vector2i(12, 12),
		"carp_streamer": Vector2i(26, 40), "noren_rows": Vector2i(22, 10), "noren_flowers": Vector2i(22, 10),
		"noren_shino": Vector2i(22, 10)}
	var keys := {}
	for kind in sizes:
		keys["story:" + kind] = sizes[kind]
	for stage in Scion.stage_ids():
		for season in ["spring", "summer", "fall", "winter"]:
			for snow in [false, true]:
				keys[Scion.art_key(stage, season, snow)] = Scion.size(stage)
	for key in keys:
		var img: Image = PlaceholderArt.tex(key).get_image()
		var colours := {}
		var outline := 0
		for y in img.get_height():
			for x in img.get_width():
				var p := img.get_pixel(x, y)
				if p.a == 0.0:
					continue
				colours[p.to_html()] = true
				outline += int(p.to_html() == old)
		check(img.get_size() == keys[key] and outline == 0 and colours.size() >= 4,
			"story art %s: size %s kept, no 2a1e1e pixel (%d), several tones (%d)" % [key, str(img.get_size()), outline, colours.size()])
	var noren: Image = PlaceholderArt.tex("story:noren_rows").get_image()
	check(noren.get_pixel(7, 5).a == 0.0 and noren.get_pixel(14, 8).a == 0.0, "the noren's slits stay see-through")
	var bark := {}
	for t: Color in ItemArt.tones(Color("5e4632")):
		bark[FigureArt._key(t)] = true
	var tree: Image = PlaceholderArt.tex(Scion.art_key("tree", "summer", false)).get_image()
	check(bark.has(tree.get_pixel(13, 30).to_html()), "the tree's trunk is in a refined bark tone (%s)" % tree.get_pixel(13, 30).to_html())
	var wear: Image = PlaceholderArt.tex("story:kiln_worn").get_image()
	check(wear.get_size() == Vector2i(32, 32) and wear.get_pixel(6, 6) == Color("2e1d12"), "the kiln's wear stays an overlay of cracks")


## What Nana's heart scenes leave in Minamino (data/maps/minamino.json): Captain's jar by
## Shige's door once she kept him till he has legs (nana_captain "jar"), gone at her band 6
## scene; Captain the frog in the ditch behind the beds (heart_nana_6) and her sky map on the
## hen barn's front (nana_sky), its stars by her answers; the barn and the ditch always there,
## solid; the pictures in both views.
func _nana_props() -> void:
	var kinds := func(f: Dictionary) -> Array:
		var out := []
		for p in MapManager.load_map("minamino", null, f)[1].props:
			if p.kind in ["captain_jar", "frog", "sky_map"]:
				out.append(p.kind)
		return out
	check(kinds.call({}).is_empty() and kinds.call({"heart_nana": true, "nana_captain": "pond"}).is_empty(), "no jar, frog or sky map before Nana's scenes (or with Captain let go)")
	check(kinds.call({"heart_nana": true, "nana_captain": "jar"}) == ["captain_jar"], "Captain's jar by Shige's door once Nana keeps him till he has legs")
	check(kinds.call({"nana_captain": "jar", "heart_nana_6": true, "nana_sky": true}) == ["frog", "sky_map"]
		and kinds.call({"nana_captain": "pond", "heart_nana_6": true, "nana_sky": true}) == ["frog", "sky_map"],
		"at band 6 the jar is gone, Captain sings in the ditch and the sky map hangs on the barn")
	var dlg := FileAccess.get_file_as_string("res://data/dialogue/heart_events.json")
	check('"set": {"nana_captain": "pond"}' in dlg and '"set": {"nana_captain": "jar"}' in dlg, "Nana's band 3 answers set nana_captain")
	check(StoryView.sky_map_key({}) == "story:sky_map:steady:near" and StoryView.sky_map_key({"nana_beside": true, "nana_star": "field"}) == "story:sky_map:beside:field"
		and StoryView.sky_map_key({"nana_steady": true, "nana_star": "near"}) == "story:sky_map:steady:near", "the sky map's stars by her answers")
	var datas := []
	var sized := true
	for k in ["story:sky_map:steady:near", "story:sky_map:steady:field", "story:sky_map:beside:near", "story:sky_map:beside:field"]:
		var img: Image = PlaceholderArt.tex(k).get_image()
		sized = sized and img.get_size() == Vector2i(30, 20)
		datas.append(img.get_data())
	var differ := true
	for i in datas.size():
		for j in range(i + 1, datas.size()):
			differ = differ and datas[i] != datas[j]
	check(sized and differ, "the four sky maps are drawn, 30 x 20, and differ")
	check(PlaceholderArt.tex("story:captain_jar").get_size() == Vector2(10, 13) and PlaceholderArt.tex("story:frog").get_size() == Vector2(12, 10), "the jar and the frog are drawn")
	var jar_f := {"nana_captain": "jar", "heart_nana": true}
	var m: MapData = MapManager.load_map("minamino", null, jar_f)[1]
	check(m.is_solid(Vector2i(19, 4)) and m.is_solid(Vector2i(20, 5)) and m.is_solid(Vector2i(16, 2)) and m.is_solid(Vector2i(10, 7)) and not m.is_solid(Vector2i(10, 8)),
		"the hen barn, the ditch and the jar block their cells")
	check(m.door_at(Vector2i(11, 6)).get("to", "") == "shige_house", "Shige's door still opens beside the jar")
	# 3D: the barn and the ditch are lit meshes (the box check in _lane_and_kiln_props), the pictures by flag.
	var pics := func(f: Dictionary) -> Array:
		var was: Dictionary = MapManager.flags
		MapManager.set_flags(f)   # the sky map's stars come from the shared flags, as in the game
		var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
		w.build(MapManager.load_map("minamino", null, f)[1])
		MapManager.set_flags(was)
		var out := []
		for c in w.get_children():
			var tex: Variant = null
			if c is Sprite3D:
				tex = c.texture
			elif c is MeshInstance3D and c.material_override is StandardMaterial3D:
				tex = c.material_override.albedo_texture
			for k in ["story:captain_jar", "story:frog", StoryView.sky_map_key(f)]:
				if tex != null and tex == PlaceholderArt.tex(k):
					out.append([k, c.position])
		w.free()
		return out
	var jar: Array = pics.call(jar_f)
	check(jar.size() == 1 and jar[0][0] == "story:captain_jar" and Rect2(10, 7, 1, 1).has_point(Vector2(jar[0][1].x, jar[0][1].z)), "the 3D jar stands on its cell (%s)" % [jar])
	var six := {"nana_captain": "jar", "heart_nana_6": true, "nana_sky": true, "nana_beside": true, "nana_star": "field"}
	var later: Array = pics.call(six)
	var frog: Array = later.filter(func(e): return e[0] == "story:frog")
	var sky: Array = later.filter(func(e): return e[0] == "story:sky_map:beside:field")
	check(later.size() == 2 and frog.size() == 1 and Rect2(15, 2, 3, 1).has_point(Vector2(frog[0][1].x, frog[0][1].z))
		and sky.size() == 1 and absf(sky[0][1].z - load("res://scripts/world3d/outdoor_props.gd").hen_barn_front(Rect2(19, 5, 2, 1)) - 0.04) < 0.001 and sky[0][1].x > 19.0 and sky[0][1].x < 21.0,
		"the 3D frog in the ditch and the sky map on the barn's front (%s)" % [later])
	# The flat view draws them from the same keys (StoryView) and leaves them out of its boxes.
	check(StoryView.KINDS.has("captain_jar") and StoryView.KINDS.has("frog") and StoryView.KINDS.has("sky_map") and MapView.COLORS.has("hen_barn") and MapView.COLORS.has("ditch"),
		"the flat view knows the jar, the frog, the sky map, the barn and the ditch")
	_nana_scarf()


## Nana's birthday scarf on the jizo by the Minamino lane (nana_scarf): the silent event that
## sets it once the farmer is in Minamino on fall 19 from 9:40, the prop gated by it in both
## views, the jizo still blocking and readable.
func _nana_scarf() -> void:
	var ev: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/events/nana_scarf.json"))
	check(ev is Dictionary and ev.steps.size() == 1 and ev.steps[0].get("do", "") == "set" and ev.steps[0].flags == {"nana_scarf": true},
		"the nana_scarf event only sets the flag")
	var tbl := EventTriggers.open("minamino", true)
	check(tbl.error == "", "Minamino's trigger table loads (%s)" % tbl.error)
	var s := {"year": 1, "season": "fall", "day": 19, "weekday": "mon", "time": 10 * 60, "weather": "sunny", "flags": {}, "seen": {}, "cell": Vector2i(5, 17)}
	check(tbl.pick("enter", s) == "nana_scarf" and tbl.pick("minute", s) == "nana_scarf", "on her birthday the scarf is set on entering and each minute")
	check(tbl.pick("enter", s.merged({"time": 9 * 60 + 39}, true)) == "" and tbl.pick("enter", s.merged({"time": 23 * 60 + 59}, true)) == "nana_scarf",
		"not before 9:40, still on late in the day")
	check(tbl.pick("enter", s.merged({"day": 18}, true)) == "" and tbl.pick("enter", s.merged({"season": "winter"}, true)) == "" and tbl.pick("enter", s.merged({"seen": {"nana_scarf": true}}, true)) == "",
		"not on other days or seasons, and only once")
	var scarves := func(f: Dictionary) -> Array:
		return MapManager.load_map("minamino", null, f)[1].props.filter(func(p): return p.kind == "jizo_scarf")
	check(scarves.call({}).is_empty() and scarves.call({"nana_scarf": true}).size() == 1, "the scarf shows only with nana_scarf")
	var m: MapData = MapManager.load_map("minamino", null, {"nana_scarf": true})[1]
	var scarf := m.prop_at(Vector2i(5, 18))
	check(scarf.get("kind", "") == "jizo_scarf" and scarf.get("use", "") == "examine" and str(scarf.get("message", "")) != "" and m.is_solid(Vector2i(5, 18))
		and m.props.any(func(p): return p.kind == "jizo" and p.cell == Vector2i(5, 18)), "the scarf is on the jizo at (5, 18), which still blocks")
	check(MapManager.load_map("minamino", null, {})[1].prop_at(Vector2i(5, 18)).get("kind", "") == "jizo", "without the flag the jizo is the prop there")
	check(MapManager.load_map("kaminoda", null, {"nana_scarf": true})[1].props.all(func(p): return p.kind != "jizo_scarf"), "the Kaminoda jizo get no scarf")
	check(StoryView.KINDS.has("jizo_scarf") and StoryView.art_key(scarf) == "story:jizo_scarf", "the flat view draws it from story:jizo_scarf")
	var img: Image = PlaceholderArt.tex("story:jizo_scarf").get_image()
	check(img.get_width() >= 8 and img.get_pixel(img.get_width() / 2, 1) != Color.MAGENTA, "the scarf is drawn")
	var count := func(mp: MapData) -> int:
		var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
		w.build(mp)
		var n := w.get_children().filter(func(c): return c is MeshInstance3D and c.material_override is StandardMaterial3D and c.material_override.albedo_color == load("res://scripts/world3d/outdoor_props.gd").SCARF_RED).size()
		w.free()
		return n
	check(count.call(MapManager.load_map("minamino", null, {})[1]) == 0 and count.call(m) == 1, "in 3D the red scarf is there only with the flag (one mesh)")
	# The morning rule (data/date_flags.json, DateFlags): set from fall 20 on even if the farmer
	# was never in Minamino on fall 19; not before, and the rule is in the data.
	var early := {}
	for d in [[1, "spring", 1], [1, "fall", 18], [1, "fall", 19]]:
		DateFlags.day_start(early, d[0], d[1], d[2])
	check(not early.has("nana_scarf"), "the scarf flag is not set on or before the morning of fall 19")
	var late := {}
	DateFlags.day_start(late, 1, "fall", 20)
	check(late.get("nana_scarf") == true, "the scarf flag is set on the morning of fall 20 with the farmer away")
	var later := {}
	DateFlags.day_start(later, 1, "winter", 1)
	var next_year := {}
	DateFlags.day_start(next_year, 2, "spring", 1)
	check(later.get("nana_scarf") == true and next_year.get("nana_scarf") == true, "and later in the year and in later years")
	check(DateFlags.rows().any(func(r): return r.get("flag", "") == "nana_scarf" and r.get("after", {}).get("season", "") == "fall" and int(r.after.get("day", 0)) == 19),
		"the rule is in data/date_flags.json (fall 19)")


## The baby's cradle (Child, data/maps/house.json): in the second room only while child_stage is
## "baby"; the 3D house builds round it with no stand-in box (CradleLayer shows it), and the
## layer stands its picture on the cradle's cell, empty while the baby is held.
func _cradle() -> void:
	var g: Node = root.get_node("Game")
	var has := func(f: Dictionary) -> bool:
		return MapManager.load_map("house", ["room"], f)[1].props.any(func(p): return p.kind == Child.CRADLE)
	check(has.call({Child.STAGE: "baby"}) and not has.call({}) and not has.call({Child.STAGE: "crawler"}), "the house's cradle only while the child is a baby")
	var m: MapData = MapManager.load_map("house", ["room"], {Child.STAGE: "baby"})[1]
	var w: Node3D = load("res://scripts/world3d/map_world.gd").new()
	w.build(m)
	var magenta := 0
	for c in w.find_children("*", "MeshInstance3D", true, false):
		var mat: Variant = (c as MeshInstance3D).material_override
		magenta += int(mat is StandardMaterial3D and mat.albedo_color == Color.MAGENTA)
	check(magenta == 0, "the 3D house has no stand-in box for the cradle")
	w.free()
	g.new_game()
	g._finish_build({"build": "room", "shop": g._builder_shop("room"), "ready": 0})
	g.flags.merge({"spouse": "fumi", "married_fumi": true})
	Child.tell_news(g.flags, g.day_number())
	Child.give_birth(g.flags, g.day_number(), "Nagisa")
	Child.sync_stage(g.flags, g.day_number())
	g.maps.place("house", Vector2i(10, 2), Vector2i.UP)
	var layer: Node3D = load("res://scripts/world3d/cradle_layer.gd").new("house")
	root.add_child(layer)
	check(layer.sprite != null and layer.sprite.visible and layer.sprite.position == Vector3(10.5, 0, 1.5)
		and is_equal_approx(layer.sprite.pixel_size, load("res://scripts/world3d/farm_world.gd").FIGURE_PX), "the 3D cradle stands on its cell at the figures' size")
	var full: String = layer.sprite.get_meta("key")
	g.lift_baby()
	layer.refresh()
	check(full.begins_with("child:cradle:") and not full.contains(":empty:") and layer.sprite.get_meta("key").contains(":empty:"), "and shows it empty while the baby is held")
	layer.free()
	g.new_game()


## Kajika Gorge's rock wall as one natural cliff (GorgeCliff, the map's "cliff": "gorge"; the user
## found the block a cell read as brown blocks, 2026-11-24): tall over the rock, clear of every cell
## one walks, carried on past the north edge and tapering off past the sides, ledges and moss.
func _gorge_cliff() -> void:
	var m := MapManager.data("kajika")
	check(m.cliff == "gorge" and MapManager.data("mine").cliff == "", "the gorge's wall a cliff; the mine's rock as before")
	var GC: GDScript = load("res://scripts/world3d/gorge_cliff.gd")   # loaded, not named: its 3D helpers reach the Game autoload
	var cliff = GC.of(m)
	var tall := true
	var clear := true
	for y in m.h:
		for x in m.w:
			var c := Vector2i(x, y)
			var mid := Vector2(c) + Vector2(0.5, 0.5)
			if m.tile(c) == "rock_wall" and m.tile(c + Vector2i.DOWN) == "rock_wall":
				tall = tall and cliff.height(mid) > 1.2
			if not m.is_solid(c):
				clear = clear and cliff.height(mid) < 0.05
	check(tall, "tall over the rock")
	check(clear, "clear of the middle of every open cell")
	check(cliff.height(Vector2(8.5, -2.5)) > 1.0 and cliff.height(Vector2(8.5, -9.0)) == 0.0, "running on past the north edge, then rounding away")
	check(cliff.height(Vector2(m.w + 5.0, 0.5)) == 0.0 and cliff.height(Vector2(-5.0, 0.5)) == 0.0 and cliff.height(Vector2(m.w + 0.5, 0.5)) > 0.5, "tapering off past the sides, no cut at the edge")
	var tops := {}
	for x in range(2, 18):
		tops[snappedf(cliff.height(Vector2(x + 0.3, 0.4)), 0.1)] = true
	check(tops.size() >= 4, "an uneven top (%d heights)" % tops.size())
	check(GC.face_key(Vector3.UP, Vector3(5, 2, 0), false) in GC.TOP_GRASS and str(GC.face_key(Vector3.UP, Vector3(5, 2, 0), true)) == "snow", "grass on its top, snow when snow lies")
	check(GC.face_key(Vector3(0, 0.1, 1).normalized(), Vector3(5, 1, 0.5), false) is Color, "its face bare rock")
