extends SceneTree
## The two images to attach in Gemini for a region's board scene, in place of the Python prep of the pixelbanana skill:
##   godot --headless --path godot --script <repo>/mockups/region-bg/prep.gd
## canvas.png: a 256 x 160 checkerboard, 8 px a cell. sample.png: the forest scene, 8 px an art pixel.
func _initialize() -> void:
	var dir := (get_script() as Script).resource_path.get_base_dir()
	var c := Image.create_empty(256, 160, false, Image.FORMAT_RGB8)
	for y in 160:
		for x in 256:
			c.set_pixel(x, y, Color("#ff5cff") if (x + y) % 2 else Color("#ff00ff"))
	c.resize(2048, 1280, Image.INTERPOLATE_NEAREST)
	c.save_png(dir.path_join("canvas.png"))
	var s := Image.load_from_file(ProjectSettings.globalize_path("res://art/soul/bg.png"))
	s.convert(Image.FORMAT_RGB8)
	print(s.get_size())
	s.resize(2048, 1280, Image.INTERPOLATE_NEAREST)
	s.save_png(dir.path_join("sample.png"))
	quit()
