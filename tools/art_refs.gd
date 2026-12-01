extends SceneTree
## Reference pictures of every figure picture the game draws, for making real art from them in
## ComfyUI (ControlNet keeps the pose, the proportions and the feet where the game's are; img2img
## starts from the colours) or by hand (docs/ART_PIPELINE.md). Headless is enough:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tools/art_refs.gd -- --out=build/art_refs
## For each key, scaled up `--scale` times (16: 24 x 32 -> 384 x 512), nearest neighbour:
##   <name>_color.png  the picture as drawn, transparent round it (img2img, IPAdapter);
##   <name>_line.png   black lines on white: the outline and the drawn part lines (ControlNet lineart);
##   <name>_mask.png   the figure white on black (a mask, ControlNet's silhouette).
## <name> is the key with ":" made "_" (player_front_walk_1). manifest.json lists every key with
## its files, the code's picture's size (`size`, 24 x 32), the size to draw it at (`art_size`,
## 96 x 128: PlaceholderArt.FIGURE_DENSITY; 48 x 64 and 24 x 32 work too), the scale, where the finished PNG
## goes for the game to use it (ArtOverride.path_of) and a prompt stub (who, view, pose, frame). sheet_<who>.png lays
## each figure's colour pictures out in rows, one row a pose (its views side by side), for a look over them all.
## `--who=player,tome` some figures only; `--villager-poses` the villagers' work poses too (their
## idle and walk always); `--scale=N`.

const VIEW_WORDS := {
	"front": "three-quarter front view, facing lower left",
	"back": "three-quarter back view, facing upper left",
	"face": "front view, facing the viewer",
	"away": "back view, facing away",
	"side": "side view, facing left",
}
const VILLAGER_ONLY: Array[String] = ["work", "fish", "post", "pole"]
const VILLAGER_EXTRA: Array[String] = ["work", "fish", "post", "pole", "bathe"]
const LINE_DARK := 0.22   # a pixel this dark (luminance) or darker is a drawn line

var _out := "res://build/art_refs"
var _scale := 16
var _who: Array = []
var _villager_poses := false


func _init() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = "res://" + arg.trim_prefix("--out=")
		elif arg.begins_with("--scale="):
			_scale = maxi(1, int(arg.trim_prefix("--scale=")))
		elif arg.begins_with("--who="):
			_who = Array(arg.trim_prefix("--who=").split(",", false))
		elif arg == "--villager-poses":
			_villager_poses = true
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var game: Node = root.get_node("Game")
	game.new_game()
	var keys := figure_keys(_who, _villager_poses)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	var manifest: Array[Dictionary] = []
	var by_who := {}
	for k in keys:
		var img: Image = PlaceholderArt.code_image(k.key)
		var name := str(k.key).replace(":", "_")
		_save(scaled(img, _scale), name + "_color.png")
		_save(scaled(line_art(img), _scale), name + "_line.png")
		_save(scaled(mask(img), _scale), name + "_mask.png")
		var e: Dictionary = k.duplicate()
		e.merge({"files": {"color": name + "_color.png", "line": name + "_line.png", "mask": name + "_mask.png"},
			"size": [img.get_width(), img.get_height()], "scale": _scale,
			"art_size": [img.get_width() * PlaceholderArt.FIGURE_DENSITY, img.get_height() * PlaceholderArt.FIGURE_DENSITY],
			"override": ArtOverride.path_of(FarmerLooks.cache_key(k.key)).trim_prefix("res://")})
		manifest.append(e)
		if not by_who.has(k.who):
			by_who[k.who] = []
		by_who[k.who].append([k, img])
	for who in by_who:
		_save(sheet(by_who[who]), "sheet_%s.png" % who)
	var f := FileAccess.open(_out.path_join("manifest.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"scale": _scale, "pictures": manifest}, "\t"))
	f.close()
	print("art_refs: %d pictures of %d figures in %s" % [manifest.size(), by_who.size(), _out])
	quit(0)


## Every figure picture to make: the farmer's poses in each view they are drawn in (the walking
## ones in all five, the rest front and back), and each villager's idle and walk front and back
## (their work poses too with `villager_poses`). Each {key, who, view, pose, frame, frames, prompt}.
static func figure_keys(who: Array = [], villager_poses := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if who.is_empty() or "player" in who:
		for pose in FigureArt.POSES:
			if pose in VILLAGER_ONLY:
				continue
			var views: Array = ["front", "back"]
			if pose in FarmerAnim.TURNED_POSES:
				views = ["front", "back", "face", "away", "side"]
			for view in views:
				for i in FigureArt.frames(pose):
					out.append(_entry("player:%s:%s:%d" % [view, pose, i], "player", view, pose, i))
	var ids: Array = Villagers.all().keys()
	ids.sort()
	for id in ids:
		if not (who.is_empty() or id in who):
			continue
		var poses: Array = ["idle", "walk"]
		if villager_poses:
			poses.append_array(VILLAGER_EXTRA)
		for pose in poses:
			for view in ["front", "back"]:
				for i in FigureArt.frames(pose):
					out.append(_entry("villager:%s:%s:%s:%d" % [id, view, pose, i], id, view, pose, i))
	return out


static func _entry(key: String, who: String, view: String, pose: String, frame: int) -> Dictionary:
	var frames := FigureArt.frames(pose)
	var person := "the farmer" if who == "player" else "villager " + who
	return {"key": key, "who": who, "view": view, "pose": pose, "frame": frame, "frames": frames,
		"prompt": "pixel art, %s, %s, %s, frame %d of %d, full body, plain background" % [person, VIEW_WORDS.get(view, view), pose.replace("_", " "), frame + 1, frames]}


## `img` `n` times bigger, each pixel a block (nearest neighbour).
static func scaled(img: Image, n: int) -> Image:
	var out := img.duplicate() as Image
	out.resize(img.get_width() * n, img.get_height() * n, Image.INTERPOLATE_NEAREST)
	return out


## Black lines on white: every opaque pixel on the outline (next to an empty one, four ways) or
## drawn dark (a part line, LINE_DARK).
static func line_art(img: Image) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color.WHITE)
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			var edge := false
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				edge = edge or q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or img.get_pixelv(q).a < 0.5
			if edge or c.get_luminance() <= LINE_DARK:
				out.set_pixel(x, y, Color.BLACK)
	return out


## The figure white on black.
static func mask(img: Image) -> Image:
	var out := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
	out.fill(Color.BLACK)
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a >= 0.5:
				out.set_pixel(x, y, Color.WHITE)
	return out


## One figure's pictures (`items`: [entry, image]) in rows, a row a pose (its views one after
## another, each view's frames in order), at 4 times,
## on a pale grey ground so the outline shows.
static func sheet(items: Array) -> Image:
	var rows := {}
	var order: Array = []
	var cell := Vector2i(0, 0)
	for it in items:
		var row_key: String = it[0].pose
		if not rows.has(row_key):
			rows[row_key] = []
			order.append(row_key)
		rows[row_key].append(it[1])
		cell = Vector2i(maxi(cell.x, it[1].get_width()), maxi(cell.y, it[1].get_height()))
	var most := 1
	for r in order:
		most = maxi(most, rows[r].size())
	var z := 4
	var out := Image.create((cell.x + 2) * most * z, (cell.y + 2) * order.size() * z, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.86, 0.86, 0.86))
	for ri in order.size():
		var pics: Array = rows[order[ri]]
		for ci in pics.size():
			var big := scaled(pics[ci], z)
			out.blend_rect(big, Rect2i(Vector2i.ZERO, big.get_size()), Vector2i((cell.x + 2) * ci * z + z, (cell.y + 2) * ri * z + z))
	return out


func _save(img: Image, file: String) -> void:
	img.save_png(ProjectSettings.globalize_path(_out.path_join(file)))
