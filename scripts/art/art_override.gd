class_name ArtOverride
extends RefCounted
## Drawn pictures in place of the code-drawn ones, key by key (the user, 2026-12-01: the way in
## for hand-drawn or ComfyUI-made art; docs/ART_PIPELINE.md). Every picture the game shows has a
## PlaceholderArt key ("player:front:walk:1", "villager:tome:back:idle:0", "animal:cow:idle:0:dl",
## "item:turnip", ...); a PNG at `path_of(key)` takes its place, and a key with no file keeps the
## code's picture, so art can come in one picture at a time and the game always runs.
##
## The file: ROOT + the key with each ":" made a "/" + ".png", e.g. art/sprites/player/front/walk/1.png.
## The farmer's keys carry their look (FarmerLooks.cache_key: "@<signature>" for a look other
## than the default, "@towel" in the bathing towel), so a file is for that look only:
## art/sprites/player/front/walk/1.png is the default look's. It must be the size of the picture
## it replaces, or for a figure (the farmer, a villager, the little one: 24 x 32) four times it,
## 96 x 128, or twice, 48 x 64 (PlaceholderArt.FIGURE_DENSITIES: drawn finer at the same size in the
## world; the feet, hands and rod tips stay measured on the 24 x 32 grid); a file of another size
## is left out with a warning. The rest (normal maps for the HD-2D light,
## the rim, the night lift) works on it as on the code's.
##
## A file imported by Godot (res://, as an export holds it) is loaded as a resource; one dropped
## in since the last import is read straight from the folder, so a dev run sees new art without
## an import step (run `--import` before exporting).

const ROOT := "res://art/sprites/"

## Where files are looked for (tests point it elsewhere); ROOT unless changed.
static var root := ROOT
static var _found := {}   # cache key -> Image, or null when there is no usable file


## The file that replaces the picture of cache key `ck` (FarmerLooks.cache_key of a key).
static func path_of(ck: String) -> String:
	return root + ck.replace(":", "/") + ".png"


## The drawn picture for cache key `ck` if a usable file is there (RGBA8, one of `sizes` big;
## a file of another size gives null with a warning), else null. Looked up once a key.
static func image(ck: String, sizes: Array[Vector2i]) -> Image:
	if _found.has(ck):
		return _found[ck]
	var img := _read(path_of(ck))
	if img != null and not img.get_size() in sizes:
		var said: Array[String] = []
		for v in sizes:
			said.append("%dx%d" % [v.x, v.y])
		push_warning("%s is %dx%d, the picture it replaces takes %s: left out" % [path_of(ck), img.get_width(), img.get_height(), " or ".join(said)])
		img = null
	_found[ck] = img
	return img


## Whether a file is there for cache key `ck` (usable or not).
static func has_file(ck: String) -> bool:
	var p := path_of(ck)
	return ResourceLoader.exists(p) or FileAccess.file_exists(p)


## Forgets what was looked up (a test, or art added while the game runs).
static func clear() -> void:
	_found.clear()


static func _read(path: String) -> Image:
	var img: Image = null
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		img = tex.get_image() if tex != null else null
	elif FileAccess.file_exists(path):
		img = Image.load_from_file(ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path)
	if img == null or img.is_empty():
		return null
	img = img.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	return img
