extends SceneTree
## The snow scene behind real boards: as the game has it now, the new one as drawn, and the new one brought down to night.
## Writes compare.png and snow_night.png here; the game itself does not read either.
##   godot --path godot --script <repo>/mockups/region-bg/compare.gd        (needs a window)
var dir: String

func _initialize() -> void:
	dir = (get_script() as Script).resource_path.get_base_dir()
	_run.call_deferred()

func _run() -> void:
	load("res://scripts/game/save_data.gd").path_override = "user://probe_save.json"
	var game: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var drawn := Image.load_from_file(dir.path_join("snow.png"))
	drawn.convert(Image.FORMAT_RGBA8)
	for y in range(142, 155): # Gemini's mark, covered with the snow to its left
		for x in range(238, 251):
			drawn.set_pixel(x, y, drawn.get_pixel(x - 15, y))
	var night := drawn.duplicate()
	for y in 160:
		for x in 256:
			var c: Color = drawn.get_pixel(x, y)
			var l := c.get_luminance()
			var k := lerpf(0.72, 0.56, smoothstep(0.1, 0.5, l)) # by colour, so it keeps its 32: the snow comes down more than the stones
			night.set_pixel(x, y, Color(c.r * k * 0.84, c.g * k * 0.95, c.b * k * 1.16))
	night.save_png(dir.path_join("snow_night.png"))
	var sheet := Image.create_empty(1536, 1448, false, Image.FORMAT_RGBA8)
	sheet.fill(Color.WHITE)
	var view = game.play.view
	var row := 0
	var now: Image = null
	for scene in [null, drawn, night]:
		var col := 0
		for id in ["p-count", "p-09"]:
			game.open_level(game.data.index_of(id))
			if now == null:
				now = view._backdrop
			var im: Image = now if scene == null else scene.duplicate()
			if scene != null: # the same dark corners as every scene
				for y in 160:
					for x in 256:
						var e := pow((x - 128.0) / (256 * 0.62), 2.0) + pow((y - 80.0) / (160 * 0.55), 2.0)
						if e > 0.8 and view._dith(x, y, minf(1.0, (e - 0.8) * 1.4)):
							im.set_pixel(x, y, Color("#08080d"))
			view._backdrop = im
			await create_timer(1.3).timeout
			var shot: Image = view._img.duplicate()
			shot.resize(764, 478, Image.INTERPOLATE_NEAREST)
			sheet.blit_rect(shot, Rect2i(0, 0, 764, 478), Vector2i(772 * col, 485 * row))
			col += 1
		row += 1
	sheet.save_png(dir.path_join("compare.png"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://probe_save.json"))
	quit()
