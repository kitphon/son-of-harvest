class_name MapView
extends Node2D
## Draws a map other than the farm in the flat view: its ground tiles, then walls, props and
## doors as flat boxes (like FarmView marks the farm buildings). Outdoors, snow lying
## (show_snow / set_snow) goes over the ground under the props, as on the farm, and a second
## overlay whitens the roofs seen from above.

const T := 16
const CROP_PATCHES := "res://scripts/world/crop_patches.gd"   # loaded when drawn: it needs the autoloads
const FLAT_LIGHT := "res://scripts/world/flat_light.gd"       # the same (the paddies' rice takes the world's light)
## The temple wall, its gate, the station and the line (TempleProps in 3D; named here so the flat
## view keeps no link to the 3D scripts).
const TEMPLE_KINDS: Array[String] = ["tsuiji", "temple_gate", "station", "rails", "bridge"]

const COLORS := {
	"wall": Color("6a5a48"), "door": Color("4a2a14"), "futon": Color("e8e2d0"),
	"low_table": Color("5a3a24"), "tansu": Color("3e3028"), "andon": Color("ffe6a8"),
	"kamado": Color("c8b498"), "mizuya": Color("4a3424"), "nagamochi": Color("8a6a48"), "kotatsu": Color("3a4a7a"),
	"village_house": Color("a0522d"), "torii": Color("c8442c"), "hokora": Color("8a6a48"),
	"stone_lantern": Color("9a968e"), "pine": Color("2f5a34"), "bamboo": Color("6e9c42"),
	"well": Color("8e8a80"), "jizo": Color("c8342c"), "persimmon": Color("e8782a"), "sakura": Color("f2bccb"), "maple": Color("c42a1e"), "ginkgo": Color("f0c020"),
	"hasa": Color("d8b85a"), "woodpile": Color("8a6440"), "garden": Color("5a9a3a"), "wood_fence": Color("b08a5a"), "kiln": Color("9a7656"),
	"hen_barn": Color("7a5a3a"), "ditch": Color("3e5a50"), "ashiyu": Color("8cc4bc"), "ashiyu_roof": Color("4a3626"), "chimney": Color("8c8174"),
	"tsuiji": Color("d2b06a"), "temple_gate": Color("5a3a26"), "station": Color("8a8680"), "rails": Color("6e6e72"), "bridge": Color("8a6440"),
	"counter": Color("4a3424"), "shelf": Color("6a4a30"), "rice_sacks": Color("d8c088"),
	"forge": Color("7a746c"), "anvil": Color("2a2a2e"), "tool_rack": Color("8a6a48"), "water_tub": Color("2a4a5a"), "river_rock": Color("6e6a62"), "garden_rock": Color("6a675f"), "shrub": Color("3f6e2e"), "ferry_boat": Color("8a6440"), "landing": Color("9a7650"), "cloth_rack": Color("2f5a96"), "koinobori": Color("8e8a82"),
	"feed_box": Color("9a7048"), "nest": Color("d8bc78"), "incubator": Color("c8a868"),
	"feed_sack": Color("a88a52"), "hatch": Color("4a2a14"),
	"fodder_box": Color("8a6440"), "stalls": Color("d0b478"), "hay": Color("c8b060"), "barn_gate": Color("4a2a14"),
	"cave_mouth": Color("0c0a08"), "ladder": Color("8a6a3a"),
	"irori": Color("8a847a"), "tokonoma": Color("c9a26b"), "butsudan": Color("1a1616"), "zabuton": Color("8a3a3a"),
	"byobu": Color("e8dcb8"), "toy_box": Color("c8442c"), "mizugame": Color("6a4028"),
	"potting_bench": Color("8a6a48"),
	"yubune": Color("5fa6a2"), "kran": Color("d8e4e6"), "milk_fridge": Color("eeeee8"), "basket_shelf": Color("d8c088"),
	"bench": Color("a07a52"), "getabako": Color("4a3424"), "bath_noren": Color("2f4a7a"), "bath_mural": Color("4e8a4a"), "glass_door": Color("c8e0e6"),
	"onsen": Color("3f8a78"), "oke": Color("d8b884"), "bath_pavilion": Color("5a4636"), "yukimi_doro": Color("aaa498"), "kakehi": Color("6c7a3e"), "bath_sign": Color("5a4636"), "bath_bench": Color("8a6444"), "oke_stack": Color("d8b884"), "fern": Color("3e7630"), "bath_hut": Color("4e3a2c"), "bamboo_screen": Color("a8a464"),
}

var map: MapData
## How much snow each cell holds (SnowLayer.map_mask_image), set by show_snow.
var snow_mask: Image
var _snow: Sprite2D          # on the ground, under the props
var _roof_snow: Sprite2D     # on the roofs, over the props
var _objects: Node2D         # props and doors, above the ground snow
var _water: WaterView        # the moving skin on the water cells, over the ground
var season := "spring"       # the season the maples and the paddies' rice are drawn in (set_season)
var snow_rules: Dictionary = {}   # data/snow_cover.json, set by show_snow (what the paddies hold)
var _tall := false           # paddies stand (their rice sways while the wind blows)
var _sway := {}              # the sway handed to CropPatches.draw ({wind, t}, {} in still air)
var _glint := {}             # the water patches' glint time (CropPatches.glint_now; {} where no water shows)
var _cover := 0.0            # snow lying, 0..1 (set_snow): the paddies' rice stands where it is not white
## How wet the open air is (WetRules, in its 1/50 steps): the ground tiles, the painted roofs and the
## stone props are drawn in their wet tones; 0 draws them as they are.
var wet := 0.0


## The picture key of a maple in the flat view: its season and whether the map lies under snow.
static func maple_key(snow: bool, season: String) -> String:
	return "tree:maple:%s:%d" % [season, 1 if snow else 0]


## The picture key of a cherry in the flat view, as maple_key.
static func sakura_key(snow: bool, season: String) -> String:
	return "tree:sakura:%s:%d" % [season, 1 if snow else 0]


## The picture key of a ginkgo in the flat view, as maple_key.
static func ginkgo_key(snow: bool, season: String) -> String:
	return "tree:ginkgo:%s:%d" % [season, 1 if snow else 0]


## The ground key for a cell: water gets banks where it meets land, others a variant by spot.
## Water at the map's edge has no bank there (the river flows on off the map).
static func ground_key(m: MapData, c: Vector2i) -> String:
	var kind := m.tile(c)
	if kind == "water":
		var mask := 0
		for side in [[Vector2i.UP, PlaceholderArt.WATER_N], [Vector2i.RIGHT, PlaceholderArt.WATER_E],
				[Vector2i.DOWN, PlaceholderArt.WATER_S], [Vector2i.LEFT, PlaceholderArt.WATER_W]]:
			var n: Vector2i = c + side[0]
			if m.in_bounds(n) and m.tile(n) != "water":
				mask |= side[1]
		return "ground:water:%d" % mask + ("" if m.look(c) == "" else ":" + m.look(c))   # the temple pond's jade green
	return "ground:%s:%d" % [kind, posmod(c.x * 7 + c.y * 13 + (c.x * c.y) % 5, PlaceholderArt.GROUND_VARIANTS)]


func _ready() -> void:
	_objects = Node2D.new()
	_objects.draw.connect(_draw_objects)
	_objects.add_to_group("flat_lit")   # FlatLight.GROUP: redrawn when the light changes
	add_child(_objects)
	if map != null:   # a map with water gets the moving skin (none on a house's floor)
		var water := WaterView.new()
		water.build(map.w, map.h, func(c: Vector2i) -> bool: return map.tile(c) == "water", false)
		if water.water_cells > 0:
			_water = water
			add_child(_water)
			move_child(_water, _objects.get_index())
		else:
			water.free()


## Adds `node` over the ground and under the water's moving skin (the pond's koi), or under the
## props when the map has no water.
func add_under_water(node: Node) -> void:
	add_child(node)
	move_child(node, (_water if _water != null else _objects).get_index())


## The season the maples and cherries are drawn in (the flat view calls it on each day's start).
func set_season(season_name: String) -> void:
	if season_name != season:
		season = season_name
		_objects.queue_redraw()
		queue_redraw()   # the paddies' ground changes with the season (ground_key_in)


## Lays snow over an outdoor map by `rules` (data/snow_cover.json); nothing under a roof.
## Call once, then set_snow.
func show_snow(rules: Dictionary) -> void:
	snow_rules = rules
	if not SnowLayer.map_has_snow(map):
		return
	snow_mask = SnowLayer.map_mask_image(map, rules)
	_snow = _snow_sprite(snow_mask)
	add_child(_snow)
	move_child(_snow, _objects.get_index())
	_roof_snow = _snow_sprite(SnowLayer.roof_mask_image(map, rules))
	add_child(_roof_snow)
	move_child(_roof_snow, _objects.get_index() + 1)


## Snow on the ground and roofs, 0 (none) .. 1 (all white where the ground holds it).
func set_snow(cover: float) -> void:
	if not is_equal_approx(cover, _cover):
		_cover = cover
		if _objects != null:
			_objects.queue_redraw()
	for s in [_snow, _roof_snow]:
		if s != null:
			(s.material as ShaderMaterial).set_shader_parameter("cover", cover)
			s.visible = cover > 0.0


func _snow_sprite(mask: Image) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.scale = Vector2.ONE * float(T) / SnowLayer.MASK_PER_CELL
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	s.texture = ImageTexture.create_from_image(mask)
	s.material = SnowLayer.canvas_material()
	return s


func _draw() -> void:
	var paddies := paddy_cells()
	for y in map.h:
		for x in map.w:
			var c := Vector2i(x, y)
			var key := ground_key_in(c, paddies)
			if wet > 0.0:
				draw_texture(PlaceholderArt.tex(key), Vector2(c * T), WetRules.picture_tint(key, WetRules.ground_surface(map.tile(c)), wet))
			else:
				draw_texture(PlaceholderArt.tex(key), Vector2(c * T))
			if map.tile(c) == "wall" and map.walls == "glass":   # the greenhouse: panes in a timber grid
				draw_texture(PlaceholderArt.tex("build:glass"), Vector2(c * T))
			elif map.tile(c) == "wall":
				draw_rect(Rect2(Vector2(c * T), Vector2(T, T)), COLORS.wall)
	for pond in PondShape.all_of(map):   # the soft ponds' shores over their tiles (the 3D ground has the same picture)
		draw_texture(pond_texture(map, pond.look), Vector2(pond.picture.position * T))


## The small stones along `pond`'s waterline seen from above (GardenProps.shore_stones in 3D).
static func shore_stones(ci: CanvasItem, pond: PondShape) -> void:
	for st in pond.shore_stones():
		var size := float(st.size)
		blob(ci, ((st.pos as Vector2) * T).round(), 1 + int(round(size * 2.0)), 1 + int(size), GardenLook.STONE, int(st.seed))


static var _ponds: Dictionary = {}   # map id and tiles -> the soft pond's picture


## The soft pond's picture over its `picture` rect (the pond and the lawn's curve round it) (PondShape.paint on the plain tiles; `keys`: the cells'
## ground keys when the caller has them, else ground_key), kept a run.
static func pond_picture(m: MapData, keys: Dictionary = {}, look := PondShape.LOOK) -> Image:
	var id := _pond_id(m, look)
	if not _ponds.has(id):
		var job := pond_job(m, keys, look)
		pond_rows(m, keys, look, 0, (job.img as Image).get_height())
	return _ponds[id]


static func _pond_id(m: MapData, look: String) -> String:
	return "%s|%d|%d|%s" % [m.id, m.tiles.hash(), m.looks.hash(), look]


static var _pond_jobs := {}   # the same id -> {pond, img, base, grass, gravel, left: rows not painted}

## The pond picture under way for map `m`'s pond of `look` (made if new); {} once it is kept.
static func pond_job(m: MapData, keys: Dictionary, look: String) -> Dictionary:
	var id := _pond_id(m, look)
	if _ponds.has(id):
		return {}
	if not _pond_jobs.has(id):
		var pond := PondShape.of(m, look)
		var base := func(at: Vector2i) -> Color:
			var c := Vector2i(floori(at.x / float(T)), floori(at.y / float(T)))
			var key: String = keys.get(c, ground_key(m, c))
			return PlaceholderArt.image(key).get_pixel(posmod(at.x, T), posmod(at.y, T))
		# The land round the water where a corner of it is rounded off: the pond's own land (moss round
		# Kajika-yu's hot spring, else grass), not a lawn's square on the forest floor (the user saw them).
		var mossy := 0
		var lawn := 0
		for y in range(pond.bounds.position.y, pond.bounds.end.y):
			for x in range(pond.bounds.position.x, pond.bounds.end.x):
				mossy += int(m.tile(Vector2i(x, y)) == "moss")
				lawn += int(m.tile(Vector2i(x, y)) == "grass")
		var land := "moss" if mossy > lawn else "grass"
		var grass := func(at: Vector2i) -> Color:
			return PlaceholderArt.image("ground:%s:%d" % [land, posmod(at.x / T * 7 + at.y / T * 13, PlaceholderArt.GROUND_VARIANTS)]).get_pixel(posmod(at.x, T), posmod(at.y, T))
		var gravel := func(at: Vector2i) -> Color:
			return PlaceholderArt.image("ground:gravel:%d" % posmod(at.x / T * 7 + at.y / T * 13, PlaceholderArt.GROUND_VARIANTS)).get_pixel(posmod(at.x, T), posmod(at.y, T))
		var img := pond.blank()
		_pond_jobs[id] = {"pond": pond, "img": img, "base": base, "grass": grass, "gravel": gravel, "left": {}}
		for y in img.get_height():
			_pond_jobs[id].left[y] = true
	return _pond_jobs[id]


## Paints rows y0 .. y1 - 1 of the pond picture under way (pond_job); keeps it once every row is.
static func pond_rows(m: MapData, keys: Dictionary, look: String, y0: int, y1: int) -> void:
	var job := pond_job(m, keys, look)
	if job.is_empty():
		return
	var pond: PondShape = job.pond
	for y in range(y0, y1):
		if job.left.has(y):
			pond.paint_rows(job.img, job.base, job.grass, job.gravel, y, y + 1)
			job.left.erase(y)
	if job.left.is_empty():
		var id := _pond_id(m, look)
		_ponds[id] = job.img
		_pond_jobs.erase(id)


static var _pond_tex: Dictionary = {}


static func pond_texture(m: MapData, look := PondShape.LOOK) -> ImageTexture:
	var id := "%s|%d|%d|%s" % [m.id, m.tiles.hash(), m.looks.hash(), look]
	if not _pond_tex.has(id):
		_pond_tex[id] = ImageTexture.create_from_image(pond_picture(m, {}, look))
	return _pond_tex[id]


## The water lies lower than the land (SunkenGround in 3D): seen from above, the stone bank the
## 3D view shows under a north shore is a band of grey stones along the water's top edge with a
## dark line of shadow under it, and a narrower one along a west shore; a map's edge, where the
## water runs on, has none. Whole pixels, over the ground tiles.
static func draw_banks(canvas: CanvasItem, w: int, h: int, is_water: Callable) -> void:
	var stone := Color("8e877a")
	var lit := Color("aaa395")
	var shade := Color(0.06, 0.08, 0.12, 0.5)
	for y in h:
		for x in w:
			var c := Vector2i(x, y)
			if not is_water.call(c):
				continue
			var at := Vector2(c * T)
			if y > 0 and not is_water.call(c + Vector2i.UP):
				canvas.draw_rect(Rect2(at, Vector2(T, 4)), stone)
				canvas.draw_rect(Rect2(at, Vector2(T, 1)), lit)
				for k in range(2, T, 5):   # the joints between the stones
					canvas.draw_rect(Rect2(at + Vector2(k + (y % 2) * 2, 1), Vector2(1, 3)), shade)
				canvas.draw_rect(Rect2(at + Vector2(0, 4), Vector2(T, 2)), shade)
			if x > 0 and not is_water.call(c + Vector2i.LEFT):
				canvas.draw_rect(Rect2(at, Vector2(3, T)), stone)
				canvas.draw_rect(Rect2(at + Vector2(3, 0), Vector2(1, T)), shade)


## The ground picture of cell `c` as the flat view draws it: a paddy cell that grows rice (`paddies`,
## paddy_cells) gets the calm picture CropPatches.paddy_ground gives, so the rice and the winter
## water patches read on it; every other cell is ground_key.
func ground_key_in(c: Vector2i, paddies: Dictionary) -> String:
	return ground_key_at(map, c, season, paddies)


## The same ground key for any map and season, shared with the 3D view (MapWorld.ground_keys):
## a paddy cell in `paddies` (paddy_cells_in) gets CropPatches.paddy_ground, every other cell
## is ground_key.
static func ground_key_at(m: MapData, c: Vector2i, season_name: String, paddies: Dictionary) -> String:
	var key := ground_key(m, c)
	if paddies.has(c):
		return (load(CROP_PATCHES) as GDScript).paddy_ground(season_name, key)
	return key


## The paddy cells with no prop and the rice they grow this season (CropClusters.paddy_key;
## empty in winter): cell -> cluster key.
func paddy_cells() -> Dictionary:
	return paddy_cells_in(map, season)


## paddy_cells for any map and season, shared with the 3D view (MapWorld._plant_paddies).
static func paddy_cells_in(m: MapData, season_name: String) -> Dictionary:
	var cells := {}
	var key: String = (load(CROP_PATCHES) as GDScript).paddy_key(season_name)
	if key == "":
		return cells
	for y in m.h:
		for x in m.w:
			var c := Vector2i(x, y)
			if m.tile(c) == "paddy" and m.prop_at(c).is_empty():
				cells[c] = key
	return cells


## The paddies' rice, under the props; the plants on white ground are left out (as in 3D).
func paddy_hold(c: Vector2i) -> float:
	return SnowLayer.map_hold(map, c, snow_rules)


func _sway_for(seconds: float) -> Dictionary:
	var game := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
	return (load(CROP_PATCHES) as GDScript).sway_now(game.wind_strength() if game != null else 0.0, seconds)


## The water patches' glint on the same wind, kept to its own frame rate; {} in seasons with no water.
func _glint_for(seconds: float) -> Dictionary:
	var crops := load(CROP_PATCHES) as GDScript
	if not crops.water_on(season):
		return {}
	var game := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
	return crops.glint_now(game.wind_strength() if game != null else 0.0, seconds)


## The wetness now (WetRules, outdoors only), in its steps: redraws the ground and the objects when it moved.
func update_wet() -> void:
	var game := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
	var now := float(WetRules.step_of(WetRules.wetness_now(game, map))) / 50.0 if game != null and map != null else 0.0
	if now != wet:
		wet = now
		queue_redraw()
		if _objects != null:
			_objects.queue_redraw()


## Redraws the objects when the swaying paddies or the water's glint move on a frame (a few times a second).
func _process(_delta: float) -> void:
	update_wet()
	if _tall and _objects != null:
		var now := Time.get_ticks_msec() / 1000.0
		if _sway_for(now) != _sway or _glint_for(now) != _glint:
			_objects.queue_redraw()


## The footbath (ashiyu) seen from above over `r` (pixels; FootBath in 3D): a stone rim with a lighter
## coping, the pale green spring water with a few light ripples, cedar benches along both long sides,
## wisps of steam.
static func draw_foot_bath(c: CanvasItem, r: Rect2) -> void:
	var box := r.grow(-1)
	c.draw_rect(box, Color("8e8a80"))
	c.draw_rect(box, Color("a29e94"), false, 1.0)
	var water := box.grow(-3)
	c.draw_rect(water, Color("8cc4bc"))
	for k in 3:   # ripples
		var y := water.position.y + 2 + k * maxf(water.size.y - 4, 1.0) / 3.0
		c.draw_rect(Rect2(water.position.x + 3 + k * 5, floorf(y), maxf(water.size.x * 0.35, 2.0), 1), Color("b4ddd6"))
	var cedar := Color("a07a52")
	c.draw_rect(Rect2(box.position.x + 2, box.position.y + 1, box.size.x - 4, 2), cedar)
	c.draw_rect(Rect2(box.position.x + 2, box.end.y - 3, box.size.x - 4, 2), cedar)
	for k in 3:   # steam
		var x := water.position.x + water.size.x * (k + 0.5) / 3.0
		c.draw_rect(Rect2(floorf(x) - 1, water.position.y + 1, 3, 2), Color(1, 1, 1, 0.45))


## The footbath's board roof (ashiyu_roof) seen from above over `r` (pixels), laid thin: a darker
## see-through sheet a pixel past the tub, the ridge across its middle, so the water still reads.
static func draw_foot_bath_roof(c: CanvasItem, r: Rect2) -> void:
	c.draw_rect(r.grow(1), Color(0.29, 0.21, 0.15, 0.32))
	c.draw_rect(Rect2(r.position.x - 1, floorf(r.get_center().y) - 1, r.size.x + 2, 2), Color(0.24, 0.17, 0.12, 0.7))


## The public bath's chimney (Yumachi, BathProps.chimney in 3D) standing up from its cell `r`
## (pixels) like the trees' pictures, its foot on the cell's lower half: a stone plinth, a
## tapering shaft of weathered render with dark iron bands, a sooty lip with a dark mouth, lit
## from the upper left (a lighter left edge).
static func draw_chimney(c: CanvasItem, r: Rect2) -> void:
	var cx := floorf(r.get_center().x)
	var foot := r.end.y - 3
	var tall := 40.0
	c.draw_rect(Rect2(cx - 6, foot - 4, 12, 4), Color("9a968e"))
	c.draw_rect(Rect2(cx - 6, foot - 4, 12, 1), Color("b4b0a8"))
	var shaft := PackedVector2Array([Vector2(cx - 5, foot - 4), Vector2(cx + 5, foot - 4), Vector2(cx + 3, foot - tall), Vector2(cx - 3, foot - tall)])
	c.draw_colored_polygon(shaft, Color("8c8174"))
	c.draw_line(Vector2(cx - 4.5, foot - 4), Vector2(cx - 2.5, foot - tall), Color("a59a8c"), 1.0)   # the lit edge
	for y in [12.0, 23.0, 33.0]:
		var half := lerpf(5.0, 3.0, (y - 4.0) / (tall - 4.0)) + 0.5
		c.draw_rect(Rect2(cx - half, foot - y, half * 2, 2), Color("37302b"))
	c.draw_rect(Rect2(cx - 4, foot - tall - 3, 8, 3), Color("2a2522"))
	c.draw_rect(Rect2(cx - 2, foot - tall - 3, 4, 1), Color("100c0a"))


func _draw_objects() -> void:
	if not map.indoor:   # over the water's moving skin, under the props
		draw_banks(_objects, map.w, map.h, func(c: Vector2i) -> bool: return map.tile(c) == "water" and not map.look(c) in PondShape.LOOKS)   # a soft pond has its own sloping bank
	for pond in PondShape.all_of(map):   # the small stones along the soft ponds' waterlines (GardenProps.shore_stones in 3D)
		shore_stones(_objects, pond)
	var paddies := paddy_cells()
	_tall = not paddies.is_empty()
	var now := Time.get_ticks_msec() / 1000.0
	_sway = _sway_for(now)
	_glint = _glint_for(now)
	if _tall:
		# The winter water patches lie under the stubble (CropPatches.draw_water: winter only), each with its glint.
		(load(CROP_PATCHES) as GDScript).draw_water(_objects, season, paddies, paddy_hold, _cover, _glint)
		(load(CROP_PATCHES) as GDScript).draw(_objects, paddies, paddy_hold, _cover, _sway, Callable(load(FLAT_LIGHT), "at_mid"))
	for p in map.props:
		if p.kind in StoryView.KINDS or p.kind == DyeCloth.KIND or p.kind == KoinoboriRules.KIND or p.kind == Child.CRADLE:   # drawn as pictures by StoryView / DyeClothView / KoinoboriView / CradleView
			continue
		if p.kind in ["maple", "sakura", "ginkgo"]:   # a tree picture, its foot on the cell's middle (PlaceholderArt "tree:")
			var snowy := SnowLayer.map_has_snow(map)
			var key := maple_key(snowy, season) if p.kind == "maple" else (sakura_key(snowy, season) if p.kind == "sakura" else ginkgo_key(snowy, season))
			var tex := PlaceholderArt.tex(key)
			_objects.draw_texture(tex, Vector2(p.cell * T) + Vector2(T / 2 - tex.get_width() / 2, T - tex.get_height()))
			continue
		var r := Rect2(Vector2(p.cell * T), Vector2(p.size * T))
		if p.kind == "village_house":   # a painted kawara roof, the old box's size (RoofArt)
			var style := LitSpots.village_style(p)
			var inner := r.grow(-1)
			var roof_key := RoofArt.key("kawara", style.roof, style.storeys, Vector2i(inner.size))
			_objects.draw_texture(PlaceholderArt.tex(roof_key), inner.position, roof_tint(roof_key, "kawara", wet))
			draw_drips(_objects, inner, wet)
			continue
		if p.kind == "ferry_boat":   # drawn by FerryView, which moves it when Mio takes it across
			continue
		if p.kind == "landing":
			_draw_landing(r)
			continue
		if p.kind in TEMPLE_KINDS:
			_draw_temple(str(p.kind), r, p)
			continue
		if p.kind in GardenLook.KINDS:
			_draw_garden(p, r)
			continue
		if p.kind == "ashiyu":
			draw_foot_bath(_objects, r)
			continue
		if p.kind == "ashiyu_roof":
			draw_foot_bath_roof(_objects, r)
			continue
		if p.kind == "chimney":
			draw_chimney(_objects, r)
			continue
		if p.kind in BathLook.KINDS:   # the public bath's inside
			BathLook.draw(_objects, str(p.kind), r, p)
			continue
		var fill: Color = COLORS.get(p.kind, Color.MAGENTA)
		if p.kind == "water_tub" and p.has("color"):   # a tub of its own water (Shino's indigo vats)
			fill = Color(str(p.color))
		if p.kind == "torii" and str(p.get("color", "")) == "black":   # the black-wood torii by the bamboo
			fill = Color("3a2e26")
		_objects.draw_rect(r.grow(-1), prop_tone(fill, p.kind, wet))
	for door in map.doors:
		for c in door.cells:
			if map.in_bounds(c):
				_objects.draw_rect(Rect2(Vector2(c * T), Vector2(T, T)).grow(-2), COLORS.door)


## The modulate of a painted roof (RoofArt `key` of `material`) at wetness `wet`: white when dry.
static func roof_tint(key: String, material: String, wet_now: float) -> Color:
	if wet_now <= 0.0:
		return Color.WHITE
	return WetRules.picture_tint(key, str(WetRules.config().flat.roofs.get(material, "")), wet_now)


## A plain prop box's `fill` of prop `kind` at wetness `wet` (data/wet.json flat.props; others as they are).
static func prop_tone(fill: Color, kind: String, wet_now: float) -> Color:
	if wet_now <= 0.0:
		return fill
	var surface := str(WetRules.config().flat.props.get(kind, ""))
	return WetRules.tone(fill, WetRules.surface(surface), wet_now) if surface != "" else fill


## The pale glints of water on a painted roof's bottom eave over `r` (WetRules.drips), on `canvas`.
static func draw_drips(canvas: CanvasItem, r: Rect2, wet_now: float) -> void:
	var spots := WetRules.drips(r, wet_now)
	if spots.is_empty():
		return
	var d: Dictionary = WetRules.config().flat.drips
	var col := Color(str(d.color))
	col.a = float(d.alpha)
	for at in spots:
		canvas.draw_rect(Rect2(at, Vector2.ONE), col)


## The temple garden's rocks and clipped shrubs seen from above (GardenProps in 3D), in whole
## pixels (GardenLook): a rock a rounded grey blob, dark at its foot, pale on top with a fleck of moss (out in
## the water a dark rim where it meets the skin); a shrub a round green mound lit from the upper
## left, dotted pink while the azaleas flower, a few red leaves in fall, snow on top when it lies.
func _draw_garden(p: Dictionary, r: Rect2) -> void:
	var shift: Array = p.get("offset", [0, 0])
	var c := (r.get_center() + Vector2(float(shift[0]), float(shift[1])) * T).floor()
	var seed := int(p.cell.x) * 31 + int(p.cell.y) * 17
	var snow := SnowLayer.map_has_snow(map) and _cover >= 0.3   # snow lying now
	if str(p.kind) == "shrub":
		var game := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Game")
		var day: int = game.day if game != null else 1
		var leaf: Array[Color] = GardenLook.LEAF_WINTER if season == "winter" else GardenLook.LEAF
		var wild := bool(p.get("wild", false))
		if wild and season == "fall":
			leaf = GardenLook.wild_fall_tones(seed, day)   # the whole bush turned its own way (as in 3D)
		var rx := int(r.size.x / 2) - 2
		var ry := int(r.size.y / 2) - 3
		blob(_objects, c + Vector2(0, 1), rx, ry, leaf, seed)
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var dot := GardenLook.BLOOM if GardenLook.blooms(season, day) and not wild else (GardenLook.FALL_RED if season == "fall" and not wild else Color.TRANSPARENT)   # a wild bush never flowers nor dots red
		if dot.a > 0.0:
			for i in 7:
				_objects.draw_rect(Rect2(c + Vector2(rng.randi_range(-rx + 2, rx - 2), rng.randi_range(-ry + 1, ry)), Vector2.ONE), dot)
		if snow:
			blob(_objects, c + Vector2(-1, -1), rx - 2, ry - 3, [Color("e8eef2"), Color("f4f8fa"), Color("ffffff")], seed)
		return
	if str(p.kind) == "fern":   # a fern clump from above: fronds out from the middle in its season's greens
		var tones: Array = GardenLook.fern_tones(season)
		for k in 7:
			var d := Vector2.from_angle(TAU * k / 7.0 + float(seed % 5))
			for i in range(1, 5):
				_objects.draw_rect(Rect2((c + d * i).floor(), Vector2.ONE), tones[1] if i < 3 else tones[2])
		_objects.draw_rect(Rect2(c - Vector2(1, 1), Vector2(2, 2)), tones[0])
		return
	var sizes := {"tall": [4, 4], "flat": [6, 4], "pair": [5, 4], "low": [4, 3], "boulder": [8, 6], "granite": [7, 5]}
	var shape := str(p.get("shape", "low"))
	var sz: Array = sizes.get(shape, sizes.low)
	var wet := map.tile(Vector2i(p.cell)) == "water"
	if wet:
		blob(_objects, c + Vector2(0, 2), int(sz[0]) + 1, int(sz[1]), [Color("2c4c6a"), Color("2c4c6a"), Color("2c4c6a")], seed)
	blob(_objects, c, int(sz[0]), int(sz[1]), GardenLook.GRANITE if shape == "granite" else GardenLook.STONE, seed)
	if shape == "pair":
		blob(_objects, c + Vector2(5, 3), 3, 2, GardenLook.STONE, seed + 1)
	elif shape == "boulder":   # a big mossy rock: two lesser ones at its foot, moss over its top
		blob(_objects, c + Vector2(7, 3), 4, 3, GardenLook.STONE, seed + 1)
		blob(_objects, c + Vector2(-6, 4), 3, 2, GardenLook.STONE, seed + 2)
		_objects.draw_rect(Rect2(c + Vector2(-4, -5), Vector2(6, 2)), GardenLook.moss_now())
	elif shape == "tall" or shape == "low":
		blob(_objects, c + Vector2(4, 4), 2, 1, GardenLook.STONE, seed + 2)
	if shape != "granite":   # pale granite keeps no moss (2026-11-28, the user saw its patches as green marks)
		_objects.draw_rect(Rect2(c + Vector2(-1, -int(sz[1]) + 1), Vector2(2, 1)), GardenLook.moss_now())
	if snow:
		_objects.draw_rect(Rect2(c + Vector2(-int(sz[0]) + 2, -int(sz[1])), Vector2(int(sz[0]) * 2 - 3, 2)), Color("f4f8fa"))


## A rounded blob of whole pixels centred at `c`, `rx` x `ry` pixels from the middle: `tones`
## [dark, mid, light] darkest at the foot (bottom rows) and lightest at the upper left.
static func blob(canvas: CanvasItem, c: Vector2, rx: int, ry: int, tones: Array, seed: int) -> void:
	for dy in range(-ry, ry + 1):
		var half := int(round(rx * sqrt(maxf(1.0 - pow(float(dy) / (ry + 0.5), 2.0), 0.0)) + 0.25 * sin(seed + dy)))
		if half <= 0:
			continue
		var tone: Color = tones[1]
		if dy >= ry - 1:
			tone = tones[0]
		canvas.draw_rect(Rect2(c + Vector2(-half, dy), Vector2(half * 2, 1)), tone)
		if dy < 0 and dy > -ry:
			canvas.draw_rect(Rect2(c + Vector2(-half + 1, dy), Vector2(maxi(half - 1, 1), 1)), tones[2])


## The temple's wall, its gate and the station seen from above, in whole pixels (TempleProps in 3D):
## the wall an ochre band under a grey tiled coping with its dark ridge, the gate and the station
## a painted kawara roof (RoofArt) over their footprint, the line its sleepers and two steel rails.
func _draw_temple(kind: String, r: Rect2, p: Dictionary = {}) -> void:
	match kind:
		"tsuiji":
			var along_x := r.size.x >= r.size.y
			var span := map.wall_span(p) * T if not p.is_empty() else (Vector2(r.position.x, r.end.x) if along_x else Vector2(r.position.y, r.end.y))   # closed at the corners
			var band := Rect2(span.x, r.get_center().y - 5, span.y - span.x, 10) if along_x else Rect2(r.get_center().x - 5, span.x, 10, span.y - span.x)
			_objects.draw_rect(band, prop_tone(Color("d2b06a"), "tsuiji", wet))
			var cap := band.grow_individual(0, -2, 0, -2) if along_x else band.grow_individual(-2, 0, -2, 0)
			_objects.draw_rect(cap, prop_tone(Color("6a6e76"), "tsuiji", wet))
			var ridge := Rect2(band.position.x, band.get_center().y - 1, band.size.x, 2) if along_x else Rect2(band.get_center().x - 1, band.position.y, 2, band.size.y)
			_objects.draw_rect(ridge, Color("3e4248"))
		"temple_gate", "station":
			var roof := r.grow(6) if kind == "temple_gate" else r.grow(2)
			var size := Vector2i(roof.size)
			var roof_key := RoofArt.key("kawara", "gable", 1, size)
			_objects.draw_texture(PlaceholderArt.tex(roof_key), roof.position, roof_tint(roof_key, "kawara", wet))
		"bridge":   # the deck's boards across the way, the railings dark along both sides, their posts, a shadow on the water
			_objects.draw_rect(Rect2(r.position.x - 2, r.position.y, 2, r.size.y), Color(0.05, 0.1, 0.2, 0.35))
			_objects.draw_rect(Rect2(r.end.x, r.position.y + 2, 3, r.size.y - 2), Color(0.05, 0.1, 0.2, 0.3))
			_objects.draw_rect(r, prop_tone(Color("8e6a44"), "bridge", wet))
			var y := r.position.y
			var k := 0
			while y < r.end.y:
				_objects.draw_rect(Rect2(r.position.x + 2, y, r.size.x - 4, 1), Color("6a4c30"))
				if k % 2 == 0:
					_objects.draw_rect(Rect2(r.position.x + 2, y + 1, r.size.x - 4, 1), Color("a07c52"))
				y += 4.0
				k += 1
			for x in [r.position.x, r.end.x - 2]:
				_objects.draw_rect(Rect2(x, r.position.y, 2, r.size.y), Color("4a3020"))
				var py := r.position.y
				while py < r.end.y:
					_objects.draw_rect(Rect2(x - 1, py, 4, 3), Color("3a2418"))
					_objects.draw_rect(Rect2(x - 1, py, 4, 1), Color("7a5636"))
					py += 16.0
		"rails":
			var y := r.get_center().y
			_objects.draw_rect(Rect2(r.position.x, y - 6, r.size.x, 12), Color("8a857a"))
			var x := r.position.x + 2.0
			while x < r.end.x:
				_objects.draw_rect(Rect2(x, y - 5, 2, 10), Color("4a3626"))
				x += 7.0
			for dy in [-3.0, 2.0]:
				_objects.draw_rect(Rect2(r.position.x, y + dy, r.size.x, 1), Color("6e6e72"))


## Mio's plank landing over the water, in pixels (her boat is FerryView's).
func _draw_landing(r: Rect2) -> void:
	var o := Color("2a1e14")
	var deck := Rect2(r.position.x + 1, r.position.y - 5, r.size.x - 2, r.size.y + 3)
	_objects.draw_rect(deck.grow(1), o)
	for i in 6:
		var x := deck.position.x + i * deck.size.x / 6.0
		_objects.draw_rect(Rect2(x, deck.position.y, deck.size.x / 6.0 - 1, deck.size.y), Color("9a7650") if i % 2 == 0 else Color("7a5a3a"))
	_objects.draw_rect(Rect2(deck.end.x - 3, deck.end.y - 7, 3, 7), Color("4a3424"))   # the mooring post
