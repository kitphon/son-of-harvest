class_name Surroundings
extends Node3D
## The land past an outdoor map's edge, so the camera never looks off the world into empty
## sky: an apron of ground under and round the map whose cells repeat the nearest edge
## cell's kind (grass stays grass, a road or the river runs on out of sight, paddies go on),
## and a wood of pines on the far sides, only where it stands behind the whole map on screen
## (the camera looks in from +x / +z), so it never covers a cell the farmer can reach.
## Snow lies on the apron as on the map (SnowLayer's ground shader, the edge cells' hold).
## Where the far country stands (Backdrop), the land past the back (north and west) edges
## stops after `back` cells, so the camera looks over that rim onto the far ridges.
## A path running off an edge with no way across there (no door past it) does not run on: it
## narrows over a few cells into the grass and ends in a thicket of trees (dead_ends; the user
## saw the river map's shore path run on and stop dead, 2026-11-20).

const MARGIN := 14          # cells of apron round the map (the view reaches ~10 past an edge)
const T := 16
const TREE_SHARE := 45      # % of the allowed cells with a pine
const PINE_SHAPES := 3      # Trees.pine shapes the wood picks from, by cell
const TREE_KINDS: Array[String] = ["grass", "moss"]   # ground a tree of the wood stands on (moss: the forest floor round Kajika-yu; without it the wood past its edges was gone)
const PATH_KINDS: Array[String] = ["path", "gravel", "stone"]   # ground that tapers off at a dead end
const TAPER := 6   # cells past the edge over which a dead-end path narrows to nothing
const THICKET := 3   # rows of trees closing it past where it ends

var material: ShaderMaterial   # the apron's ground; FarmWorld.set_snow sets its cover
var water: WaterSurface   # the moving skin on the water cells (and past the edges)
var snow_mats: Array[ShaderMaterial] = []   # the snow on the pines' pads, set with it
var tufts: GrassTufts   # the apron's grass tufts (FarmWorld.set_farmer parts them too)
var back := MARGIN   # cells of land past the north and west edges (the rim, with a backdrop)
var ways := {}   # cells just past the map's edges a door leads through (a path there runs on): set before build
var dead := {}   # dead_ends: {grass: apron cells of a tapered path left grass, thicket: cells of the trees closing it}
var far_river: Array[Vector2i] = []   # the water running off the map carried on past the apron (VistaRules.far_river; VistaMountain lays its bed and banks)
var share := TREE_SHARE   # % of the allowed cells with a pine (fewer on a rim, so the ridges show)
var broadleaf := {}   # kind -> % of the wood's trees that are that broadleaf tree instead of a pine (VistaRules.apron_trees)
var season := "spring"   # the season the broadleaf trees of the wood are drawn in
const BROAD_SHAPES := 3   # Trees crown shapes the wood's broadleaf trees pick from
const BROAD_CLEAR := 2.0   # a broadleaf tree's wider crown needs this much more room behind the map than a pine
var _size := Vector2i.ZERO   # the map's cells (build)
var broad_at: Array[Vector3] = []   # where the wood's broadleaf trees stand (their feet; for tests: a headless MultiMesh keeps no transforms)
var broad_kinds: Array[String] = []   # and their kinds


## Builds the apron for a w x h map. `kind_at(c)` gives an in-map cell's ground kind
## (grass, path, water...), `hold_at(c)` how much snow it holds (0..1). `back_cells`: the land
## past the north and west edges (MARGIN, or the rim before the far country).
func build(w: int, h: int, kind_at: Callable, hold_at: Callable, back_cells := MARGIN, pine_share := TREE_SHARE) -> void:
	_size = Vector2i(w, h)
	back = back_cells
	share = pine_share
	var cw := w + MARGIN + back
	var ch := h + MARGIN + back
	# Every in-map cell's kind and hold asked once (the apron asks each edge cell many times).
	var kinds := PackedStringArray()
	var holds := PackedFloat32Array()
	for y in h:
		for x in w:
			kinds.append(kind_at.call(Vector2i(x, y)))
			holds.append(hold_at.call(Vector2i(x, y)))
	var kind := func(c: Vector2i) -> String: return kinds[c.y * w + c.x]
	var hold := func(c: Vector2i) -> float: return holds[c.y * w + c.x]
	dead = dead_ends(kind, w, h, ways)
	var id := "%d|%d|%d|%d|%d|%d|%d" % [w, h, back, share, hash(kinds), hash(holds), hash(ways.keys())]
	if not _kept.has(id):   # the same map looks the same past its edges: kept a run
		_kept[id] = _lay(w, h, kind, hold)
	var made: Dictionary = _kept[id]
	material = SnowLayer.ground_material(made.ground, made.mask, made.wet)
	# A grid of cells just under the map's ground, the water past the edges sunk with the map's
	# (SunkenGround); its banks only off the map (the map's own are the map ground's).
	var off := Vector2i(back, back)
	# Under the map it is only there to fill the edge pixels' gap, so past the map's border ring it
	# lies sunk as the water does, under every bed: flat at -0.02 under a soft pond's sloping bank
	# it poked up through the slope as a green square plate (Kajika-yu's west bank, 2026-11-28).
	var inner := Rect2i(Vector2i.ONE, Vector2i(w, h) - Vector2i(2, 2))
	var wet := func(c: Vector2i) -> bool: return inner.has_point(c - off) or kind.call(edge_cell(c - off, w, h)) == "water"
	var outside := func(c: Vector2i) -> bool: return not Rect2i(Vector2i.ZERO, Vector2i(w, h)).has_point(c - off)
	SunkenGround.place(self, cw, ch, Vector2(-back, -back), wet, material, -0.02, outside)
	water = WaterSurface.new()
	add_child(water)
	water.build(w, h, kind, MARGIN, back, far_river)
	_make_pines(made.pines)
	_make_tufts(made.tufts, w, h, hold)


static var _kept := {}   # the map's size, rim and kinds / holds -> what _lay worked out

## The apron's ground picture and snow mask, the wood's pines (per shape, their transforms) and
## the apron's grass cells, worked out from the edge cells' kinds and holds.
func _lay(w: int, h: int, kind: Callable, hold: Callable) -> Dictionary:
	var cw := w + MARGIN + back
	var ch := h + MARGIN + back
	var img := Image.create(cw * T, ch * T, false, Image.FORMAT_RGBA8)
	var mask := Image.create_empty(cw * SnowLayer.MASK_PER_CELL, ch * SnowLayer.MASK_PER_CELL, false, Image.FORMAT_L8)
	for y in range(-back, h + MARGIN):
		for x in range(-back, w + MARGIN):
			var c := Vector2i(x, y)   # under the map too: its edge pixels must not show a gap
			var tile := PlaceholderArt.image(ground_key(kind, w, h, c, dead.grass))
			img.blit_rect(tile, Rect2i(0, 0, T, T), Vector2i(x + back, y + back) * T)
			var v: float = 1.0 if dead.grass.has(c) else hold.call(edge_cell(c, w, h))   # grass holds snow fully (data/snow_cover.json)
			var m := SnowLayer.MASK_PER_CELL
			mask.fill_rect(Rect2i((x + back) * m, (y + back) * m, m, m), Color(v, v, v))
	var wet := WetRules.mask_image(cw, ch, func(c: Vector2i) -> String:   # the edge cell's ground, as the picture
		return "grass" if dead.grass.has(c - Vector2i(back, back)) else kind.call(edge_cell(c - Vector2i(back, back), w, h)))
	return {"ground": ImageTexture.create_from_image(img), "mask": ImageTexture.create_from_image(mask),
		"wet": ImageTexture.create_from_image(wet),
		"pines": _pine_spots(w, h, kind), "tufts": _tuft_cells(w, h, kind)}


## Grass tufts on the apron's grass (GrassTufts), the edge cell's snow hold under each.
func _make_tufts(cells: Array[Vector2i], w: int, h: int, hold: Callable) -> void:
	tufts = GrassTufts.new()
	add_child(tufts)
	snow_mats.append(tufts.snow_material())
	tufts.plant(cells, func(c: Vector2i) -> float: return hold.call(edge_cell(c, w, h)))


## The apron's grass cells (off the map, the edge cell grass).
func _tuft_cells(w: int, h: int, kind: Callable) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(-back, h + MARGIN):
		for x in range(-back, w + MARGIN):
			var c := Vector2i(x, y)
			if (x < 0 or y < 0 or x >= w or y >= h) and (kind.call(edge_cell(c, w, h)) == "grass" or dead.grass.has(c)):
				cells.append(c)
	return cells


## The in-map cell nearest `c` (itself when inside).
static func edge_cell(c: Vector2i, w: int, h: int) -> Vector2i:
	return Vector2i(clampi(c.x, 0, w - 1), clampi(c.y, 0, h - 1))


## The ground picture for apron cell `c`: the nearest edge cell's kind, its own variant
## (so the repeat doesn't show), water banks where the stretched kinds meet.
static func ground_key(kind_at: Callable, w: int, h: int, c: Vector2i, grass := {}) -> String:
	var kind: String = "grass" if grass.has(c) else kind_at.call(edge_cell(c, w, h))
	if kind == "water":
		var mask := 0
		for side in [[Vector2i.UP, PlaceholderArt.WATER_N], [Vector2i.RIGHT, PlaceholderArt.WATER_E],
				[Vector2i.DOWN, PlaceholderArt.WATER_S], [Vector2i.LEFT, PlaceholderArt.WATER_W]]:
			if kind_at.call(edge_cell(c + side[0], w, h)) != "water":
				mask |= side[1]
		return "ground:water:%d" % mask
	return "ground:%s:%d" % [kind, posmod(c.x * 7 + c.y * 13 + (c.x * c.y) % 5, PlaceholderArt.GROUND_VARIANTS)]


## The paths running off a w x h map's edges where no way leads across (no cell of `ways` just
## past the run, nor on it): each such run of path cells (PATH_KINDS) along an edge keeps fewer
## cells a row the further it runs past the edge, the ones nearest its middle (ties to the side a
## hash of the run picks), until none are left within TAPER cells; past where it ends THICKET rows
## of trees close it across its width and a cell either side (only behind the map on screen, so
## never in the way; not on water). {grass: {cell: true} the apron cells left grass,
## thicket: {cell: true}}.
static func dead_ends(kind_at: Callable, w: int, h: int, ways: Dictionary) -> Dictionary:
	var grass := {}
	var thicket := {}
	# Each side: its edge cells in order, the way out.
	var sides := [
		[range(h).map(func(i: int) -> Vector2i: return Vector2i(0, i)), Vector2i.LEFT],
		[range(h).map(func(i: int) -> Vector2i: return Vector2i(w - 1, i)), Vector2i.RIGHT],
		[range(w).map(func(i: int) -> Vector2i: return Vector2i(i, 0)), Vector2i.UP],
		[range(w).map(func(i: int) -> Vector2i: return Vector2i(i, h - 1)), Vector2i.DOWN]]
	for side in sides:
		var cells: Array = side[0]
		var out: Vector2i = side[1]
		var i := 0
		while i < cells.size():
			if not kind_at.call(cells[i]) in PATH_KINDS:
				i += 1
				continue
			var a := i
			while i < cells.size() and kind_at.call(cells[i]) in PATH_KINDS:
				i += 1
			var run: Array = cells.slice(a, i)
			if run.any(func(e: Vector2i) -> bool: return ways.has(e) or ways.has(e + out)):
				continue   # a way across: the path runs on to the next map
			var mid := (run.size() - 1) / 2.0
			var lean := 0.01 if posmod(run[0].x * 7 + run[0].y * 13, 2) == 0 else -0.01
			var order := range(run.size())
			order.sort_custom(func(p: int, q: int) -> bool: return absf(p - mid + lean) < absf(q - mid + lean))
			var end := TAPER
			for d in range(1, TAPER + 1):
				var keep := int(round(run.size() * (1.0 - float(d - 1) / TAPER)))
				if keep <= 0:
					end = d
					break
				for k in range(keep, run.size()):
					grass[run[order[k]] + out * d] = true
			for d in range(end, Surroundings.MARGIN + 1):
				for e: Vector2i in run:
					grass[e + out * d] = true
			var across := Vector2i(absi(out.y), absi(out.x))   # along the edge
			for d in range(end, end + THICKET):
				for t in range(-1, run.size() + 1):
					var e: Vector2i = run[0] + across * t
					var c := e + out * d
					if kind_at.call(edge_cell(c, w, h)) == "water" or not behind_map(Vector2(c) + Vector2(0.5, 0.5), w, h):
						continue
					thicket[c] = true
	return {"grass": grass, "thicket": thicket}


## Does a tall thing at `p` (x, z in cells) stand behind every map cell in its screen column?
## The column is x - z (the camera's right is +x -z), nearness is x + z; the nearest-to-the-
## back map point of column k has nearness |k|. Columns past the map's sides are always fine.
## The margins leave room for a pine's crown (about 0.8 cells round).
static func behind_map(p: Vector2, w: int, h: int) -> bool:
	var k := p.x - p.y
	if k > w + 1.6 or k < -h - 1.6:
		return true
	return p.x + p.y < absf(k) - 0.9


## A pine on apron cell `c`? Off the map, behind it, on grass all round (roads and water
## running out stay clear), and only `pct` % of the cells, picked by the cell so it never changes.
static func pine_at(kind_at: Callable, w: int, h: int, c: Vector2i, pct := TREE_SHARE) -> bool:
	if c.x >= 0 and c.y >= 0 and c.x < w and c.y < h:
		return false
	if not behind_map(Vector2(c) + Vector2(0.5, 0.5), w, h):
		return false
	for oy in range(-1, 2):
		for ox in range(-1, 2):
			if not kind_at.call(edge_cell(c + Vector2i(ox, oy), w, h)) in TREE_KINDS:
				return false
	return posmod(c.x * 92837 + c.y * 68917 + (c.x * c.y) * 31, 100) < pct


## The wood: straight pines (Trees.pine, PINE_SHAPES shapes), each nudged in its cell,
## turned and a little taller or shorter, one MultiMesh per shape and material. Where `broadleaf`
## asks, some of them are cherries, maples or ginkgos instead (_make_broadleaf).
func _make_pines(at: Array) -> void:
	if not broadleaf.is_empty():
		at = _make_broadleaf(at)
	for i in PINE_SHAPES:
		if at[i].is_empty():
			continue
		var meshes := MeshCache.parts("wood_pine:%d" % i,   # the same shapes on every map: built once a run
			func(parts: FarmProps.Parts): Trees.pine(parts, Vector3.ZERO, 101 + i * 37, false, true))
		for key in meshes:
			var mmi := _multi(meshes[key], at[i], FarmProps.Parts.material(key, snow_mats))
			if not FarmProps.Parts.casts_shadow(key):
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Takes the broadleaf trees out of the wood's spots `at` (per pine shape), each by a hash of its
## place and `broadleaf`'s shares, and lays them: in leaf (Trees.crowned) a trunk and its sprays
## in their crown shape (still: the wood is far, it does not sway), bare in winter
## (Trees.broadleaf, snow on the branches driven with the rest). One MultiMesh per kind, shape
## and piece. Returns the spots left for pines (none where the shares add to 100: Nishiki Hill).
func _make_broadleaf(at: Array) -> Array:
	var pines := []
	var trees := {}   # "kind|shape" -> Array[Transform3D]
	var kinds := broadleaf.keys()
	kinds.sort()
	var no_pines: bool = broadleaf.values().reduce(func(a, b): return a + int(b), 0) >= 100   # every tree broadleaf: none left as pines
	for i in at.size():
		pines.append([] as Array[Transform3D])
		for xf: Transform3D in at[i]:
			var roll := posmod(int(xf.origin.x * 73.0) * 31 + int(xf.origin.z * 59.0) * 17, 100)
			var kind := ""
			var acc := 0
			for k in kinds:
				acc += int(broadleaf[k])
				if roll < acc:
					kind = str(k)
					break
			var o := Vector2(xf.origin.x, xf.origin.z)
			if kind == "" or not behind_map(o + Vector2(BROAD_CLEAR, BROAD_CLEAR) * 0.5, _size.x, _size.y) or not behind_map(o + Vector2(BROAD_CLEAR, -BROAD_CLEAR) * 0.5, _size.x, _size.y) 					or not behind_map(o + Vector2(-BROAD_CLEAR, BROAD_CLEAR) * 0.5, _size.x, _size.y):
				if not no_pines:
					pines[i].append(xf)   # too near the map for a broad crown: a pine (or, with no pines wanted, grass)
				continue
			var shape := posmod(int(xf.origin.x) * 7 + int(xf.origin.z) * 3, BROAD_SHAPES)
			var key := "%s|%d" % [kind, shape]
			if not trees.has(key):
				trees[key] = [] as Array[Transform3D]
			var s: float = [0.62, 0.78, 0.9, 1.0, 1.12][posmod(roll * 7 + int(xf.origin.x) * 3, 5)]   # small, middling and big trees mixed
			(trees[key] as Array).append(Transform3D(Basis(Vector3.UP, roll * 0.21).scaled(Vector3(s, s, s)), xf.origin))
			broad_at.append(xf.origin)
			broad_kinds.append(kind)
	for key: String in trees:
		var kind := key.get_slice("|", 0)
		var shape := int(key.get_slice("|", 1))
		var spots: Array[Transform3D] = []
		spots.assign(trees[key])
		if Trees.crowned(kind, season):
			var made := Trees.crown_of(kind, season, shape)
			for mk in made.trunk:
				var mmi := _multi(made.trunk[mk], spots, FarmProps.Parts.material(mk, snow_mats))
				if not FarmProps.Parts.casts_shadow(mk) or (mk is Color and (mk == Trees.PETAL or mk == Trees.GINKGO_LEAF)):
					mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for sp: Dictionary in made.sprays:
				var placed: Array[Transform3D] = []
				for xf in spots:
					placed.append(xf * Transform3D(Basis(), sp.hinge))
				_multi(sp.mesh, placed, Trees.leaf_material(kind, season))
				var cards := _multi(sp.edge, placed, Trees.leaf_edge_material(kind, season))
				cards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			var meshes := MeshCache.parts("wood_%s:%d" % [kind, shape],
				func(parts: FarmProps.Parts): Trees.broadleaf(parts, Vector3.ZERO, kind, "winter", 211 + shape * 53, true))
			for mk in meshes:
				var mmi := _multi(meshes[mk], spots, FarmProps.Parts.material(mk, snow_mats))
				if not FarmProps.Parts.casts_shadow(mk):
					mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return pines


## Where the wood's pines stand: per shape, their transforms.
func _pine_spots(w: int, h: int, kind: Callable) -> Array:
	var at := []
	for i in PINE_SHAPES:
		at.append([] as Array[Transform3D])
	for y in range(-back, h + MARGIN):
		for x in range(-back, w + MARGIN):
			var c := Vector2i(x, y)
			var thick: bool = dead.thicket.has(c)
			if not thick and not pine_at(kind, w, h, c, share):
				continue
			var r := posmod(c.x * 131 + c.y * 197, 1000) / 1000.0
			var s := (0.7 + 0.35 * r) if thick else (0.85 + 0.45 * r)   # the thicket's trees younger, close together
			var nudge := Vector3(posmod(c.x * 37 + c.y * 11, 7) - 3, 0, posmod(c.x * 17 + c.y * 41, 7) - 3) * 0.08
			var basis := Basis(Vector3.UP, r * TAU).scaled(Vector3(s, s, s))
			at[posmod(c.x * 5 + c.y * 3, PINE_SHAPES)].append(Transform3D(basis, Vector3(x + 0.5, 0, y + 0.5) + nudge))
	return at


func _multi(mesh: Mesh, at: Array[Transform3D], mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)
	return mmi
