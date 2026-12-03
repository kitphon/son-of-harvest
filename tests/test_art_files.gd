extends SceneTree
## Drawn art in place of the code's (ArtOverride, docs/ART_PIPELINE.md): a PNG named by a
## picture's key takes its place at the same size, a file of another size or none keeps the
## code's (a figure may be 48 x 64, drawn finer at the same size in both views); and the reference pictures for making that art (tools/art_refs.gd): every figure key,
## its prompt and files, the line art and the mask.

var failures := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	root.get_node("Game").new_game()
	_override()
	_handed()
	_refs()
	print("test_art_files: %s (%d failed)" % ["OK" if failures == 0 else "FAILED", failures])
	quit(1 if failures > 0 else 0)


func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL: ", what)


func _override() -> void:
	check(ArtOverride.ROOT == "res://art/sprites/" and ArtOverride.path_of("player:front:walk:1") == "res://art/sprites/player/front/walk/1.png"
		and ArtOverride.path_of("player:front:idle:0@towel") == "res://art/sprites/player/front/idle/0@towel.png",
		"override: a key's file is its parts as folders (%s)" % ArtOverride.path_of("player:front:walk:1"))
	var key := "villager:tome:front:idle:0"
	var made := PlaceholderArt._make(key)
	ArtOverride.root = "user://dev/art_test/"   # a folder of the test's own: the game's art/sprites has files
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ArtOverride.path_of(key)))
	ArtOverride.clear()
	check(not ArtOverride.has_file(key) and PlaceholderArt._picture(key, key).get_data() == made.get_data(),
		"override: no file, the code's picture")
	var dir := ProjectSettings.globalize_path(ArtOverride.path_of(key)).get_base_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var drawn := Image.create(made.get_width(), made.get_height(), false, Image.FORMAT_RGBA8)
	drawn.fill(Color(0, 0, 0, 0))
	drawn.fill_rect(Rect2i(6, 4, 12, 26), Color(0.2, 0.6, 0.3))
	drawn.save_png(ProjectSettings.globalize_path(ArtOverride.path_of(key)))
	ArtOverride.clear()
	var got := PlaceholderArt._picture(key, key)
	check(ArtOverride.has_file(key) and got.get_size() == made.get_size() and _near(got.get_pixel(10, 10), Color(0.2, 0.6, 0.3))
		and got.get_pixel(0, 0).a == 0.0, "override: a file of the picture's size takes its place")
	var wrong := Image.create(made.get_width() * 2, made.get_height(), false, Image.FORMAT_RGBA8)
	wrong.fill(Color.RED)
	wrong.save_png(ProjectSettings.globalize_path(ArtOverride.path_of(key)))
	ArtOverride.clear()
	check(PlaceholderArt._picture(key, key).get_data() == made.get_data(), "override: a file of another size is left out, the code's kept")
	# A figure drawn at 48 x 64 (one of FIGURE_DENSITIES): taken, shown at the same size in both views.
	var fine := Image.create(made.get_width() * 2, made.get_height() * 2, false, Image.FORMAT_RGBA8)
	fine.fill(Color(0, 0, 0, 0))
	fine.fill_rect(Rect2i(12, 8, 24, 54), Color(0.3, 0.3, 0.7))
	fine.save_png(ProjectSettings.globalize_path(ArtOverride.path_of(key)))
	ArtOverride.clear()
	var big := PlaceholderArt._picture(key, key)
	check(PlaceholderArt.FIGURE_DENSITY == 4 and PlaceholderArt.FIGURE_DENSITIES == [2, 4] and big.get_size() == PlaceholderArt.FIGURE_SIZE * 2 and _near(big.get_pixel(20, 30), Color(0.3, 0.3, 0.7)),
		"override: a figure's file at 48 x 64 takes its place")
	check(PlaceholderArt.code_image(key).get_data() == made.get_data(), "override: code_image keeps the code's picture (the references)")
	var small_tex := ImageTexture.create_from_image(made)
	var big_tex := ImageTexture.create_from_image(big)
	check(PlaceholderArt.figure_density(small_tex) == 1 and PlaceholderArt.figure_density(big_tex) == 2, "override: a figure picture's density from its height")
	var FW: GDScript = load("res://scripts/world3d/farm_world.gd")   # loaded once Game is up (it names Game)
	var s3: Sprite3D = FW.make_figure(small_tex)
	var h_small := s3.texture.get_height() * s3.pixel_size
	var off_small := s3.offset.y * s3.pixel_size
	FW.set_figure(s3, big_tex)
	check(is_equal_approx(s3.texture.get_height() * s3.pixel_size, h_small) and is_equal_approx(s3.offset.y * s3.pixel_size, off_small)
		and is_equal_approx(s3.pixel_size, float(FW.FIGURE_PX) / 2.0), "override: 3D, a 48 x 64 figure as tall in the world, feet on the ground")
	s3.free()
	var s2 := Sprite2D.new()
	var at := Vector2(-12, -30)
	FlatLight.set_figure(s2, small_tex, at)
	var r_small := Rect2(s2.offset * s2.scale, Vector2(small_tex.get_size()) * s2.scale)
	FlatLight.set_figure(s2, big_tex, at)
	var r_big := Rect2(s2.offset * s2.scale, Vector2(big_tex.get_size()) * s2.scale)
	check(r_small == r_big and r_small.position == at and s2.scale == Vector2(0.5, 0.5), "override: flat, a 48 x 64 figure at half scale over the same pixels")
	s2.free()
	# The art size, 96 x 128 (FIGURE_DENSITY 4), and the game drawn at the screen's resolution.
	var hd := Image.create(made.get_width() * 4, made.get_height() * 4, false, Image.FORMAT_RGBA8)
	hd.fill(Color(0, 0, 0, 0))
	hd.fill_rect(Rect2i(24, 16, 48, 108), Color(0.7, 0.3, 0.3))
	hd.save_png(ProjectSettings.globalize_path(ArtOverride.path_of(key)))
	ArtOverride.clear()
	var hd_img := PlaceholderArt._picture(key, key)
	var hd_tex := ImageTexture.create_from_image(hd_img)
	var s4: Sprite3D = FW.make_figure(hd_tex)
	check(hd_img.get_size() == PlaceholderArt.FIGURE_SIZE * 4 and _near(hd_img.get_pixel(40, 60), Color(0.7, 0.3, 0.3)) and PlaceholderArt.figure_density(hd_tex) == 4
		and is_equal_approx(s4.texture.get_height() * s4.pixel_size, h_small) and is_equal_approx(s4.offset.y * s4.pixel_size, off_small),
		"override: a figure's file at 96 x 128 takes its place, as tall in the world")
	s4.free()
	var odd := Image.create(made.get_width() * 3, made.get_height() * 3, false, Image.FORMAT_RGBA8)
	odd.fill(Color.RED)
	odd.save_png(ProjectSettings.globalize_path(ArtOverride.path_of(key)))
	ArtOverride.clear()
	check(PlaceholderArt._picture(key, key).get_data() == made.get_data(), "override: a figure at three times the size is left out")
	check(str(ProjectSettings.get_setting("display/window/stretch/mode")) == "canvas_items"
		and int(ProjectSettings.get_setting("display/window/size/viewport_width")) == 480,
		"the 3D and the 2D drawn at the screen's resolution (canvas_items), the layout still 480 x 270")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ArtOverride.path_of(key)))
	# Not a figure: twice the size is left out.
	var item := "item:turnip"
	var item_made := PlaceholderArt._make(item)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ArtOverride.path_of(item)).get_base_dir())
	var item_big := Image.create(item_made.get_width() * 2, item_made.get_height() * 2, false, Image.FORMAT_RGBA8)
	item_big.fill(Color.RED)
	item_big.save_png(ProjectSettings.globalize_path(ArtOverride.path_of(item)))
	ArtOverride.clear()
	check(not PlaceholderArt.is_figure(item) and PlaceholderArt.is_figure(key) and PlaceholderArt.is_figure("child:figure:toddler")
		and PlaceholderArt._picture(item, item).get_data() == item_made.get_data(), "override: only a figure may be twice the size")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ArtOverride.path_of(item)))
	ArtOverride.root = ArtOverride.ROOT
	ArtOverride.clear()


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01 and absf(a.a - b.a) < 0.01


func _refs() -> void:
	var AR: GDScript = load("res://tools/art_refs.gd")
	var keys: Array = AR.figure_keys()
	var farmer: Array = keys.filter(func(k): return k.who == "player")
	var want := 0
	for pose in FigureArt.POSES:
		if pose in AR.VILLAGER_ONLY:
			continue
		want += FigureArt.frames(pose) * (5 if pose in FarmerAnim.TURNED_POSES else 2)
	check(farmer.size() == want and farmer.any(func(k): return k.key == "player:side:walk:3") and not farmer.any(func(k): return k.pose == "work"),
		"refs: every farmer picture, the walking poses in all five views (%d)" % farmer.size())
	var ids: Array = Villagers.all().keys()
	var tome: Array = keys.filter(func(k): return k.who == "tome")
	check(ids.size() > 5 and tome.size() == 2 * (FigureArt.frames("idle") + FigureArt.frames("walk"))
		and AR.figure_keys(["tome"], true).size() > tome.size(), "refs: each villager's idle and walk front and back, their work poses on asking")
	var sizes_ok := true
	for k in keys:
		var img := PlaceholderArt.code_image(k.key)
		sizes_ok = sizes_ok and img.get_size() == PlaceholderArt.FIGURE_SIZE and str(k.prompt).contains(str(k.pose).replace("_", " ")) and PlaceholderArt.is_figure(k.key)
	check(sizes_ok, "refs: every key draws a 24 x 32 figure and names its pose in the prompt")
	var tiny := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	tiny.fill(Color(0, 0, 0, 0))
	tiny.fill_rect(Rect2i(0, 0, 3, 3), Color(0.8, 0.7, 0.6))
	var line: Image = AR.line_art(tiny)
	var m: Image = AR.mask(tiny)
	check(line.get_pixel(0, 0) == Color.BLACK and line.get_pixel(1, 1) == Color.WHITE and line.get_pixel(3, 3) == Color.WHITE
		and m.get_pixel(1, 1) == Color.WHITE and m.get_pixel(3, 3) == Color.BLACK, "refs: the line art's outline and the mask")
	check((AR.scaled(tiny, 16) as Image).get_size() == Vector2i(64, 64), "refs: scaled up by blocks")


## A villager's right pictures of their own (front_r / back_r, Villagers.sprite_key / flips_of):
## facing right or up, a drawn picture turned that way is shown unflipped, so a thing held in one
## hand stays in that hand; with none, the left picture flipped as before; the code's `_r` picture
## is its left one mirrored.
func _handed() -> void:
	ArtOverride.root = "user://dev/art_test/"
	var left := "villager:hachiro:front:walk:1"
	var right := "villager:hachiro:front_r:walk:1"
	var walker := {"id": "hachiro", "facing": Vector2i.RIGHT, "moving": true, "walked": Villagers.stride() * 1.0}
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ArtOverride.path_of(right)))
	ArtOverride.clear()
	Villagers.clear_own()
	var key := Villagers.sprite_key(walker)
	check(key == left and Villagers.flips_of(key, Vector2i.RIGHT), "handed: no right picture, the left one flipped (%s)" % key)
	var mirrored := PlaceholderArt._make(left)
	mirrored.flip_x()
	check(PlaceholderArt._make(right).get_data() == mirrored.get_data(), "handed: the code's right picture is its left one mirrored")
	var dir := ProjectSettings.globalize_path(ArtOverride.path_of(right)).get_base_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	var own := Image.create(96, 128, false, Image.FORMAT_RGBA8)
	own.fill(Color(0, 0, 0, 0))
	own.fill_rect(Rect2i(24, 16, 48, 108), Color(0.6, 0.4, 0.2))
	own.save_png(ProjectSettings.globalize_path(ArtOverride.path_of(right)))
	ArtOverride.clear()
	Villagers.clear_own()
	key = Villagers.sprite_key(walker)
	check(key == right and not Villagers.flips_of(key, Vector2i.RIGHT), "handed: a right picture of its own, shown unflipped (%s)" % key)
	var down := walker.merged({"facing": Vector2i.DOWN}, true)
	check(Villagers.sprite_key(down) == left and not Villagers.flips_of(left, Vector2i.DOWN), "handed: facing down still the left picture")
	var up := walker.merged({"facing": Vector2i.UP}, true)
	check(Villagers.sprite_key(up) == "villager:hachiro:back:walk:1" and Villagers.flips_of("villager:hachiro:back:walk:1", Vector2i.UP), "handed: up with no back_r, the back flipped")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(ArtOverride.path_of(right)))
	ArtOverride.clear()
	Villagers.clear_own()
