extends Control
## The room around the painting: a dark plaster wall, a faint lamp glow behind the canvas whose
## warmth follows the chapter, fine grain, and a vignette. Nothing else (2026-12-05 art pass: the
## gold corner filigree and twinkling dust motes read as stock "premium" decoration, removed).

static var _grain: ImageTexture

var _top := Color("#1d1b19")
var _bot := Color("#141311")
var _glow := Color(0.28, 0.25, 0.22, 0.032)
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _grain == null:
		_grain = _make_grain()


func set_mood(chapter_id: String) -> void:
	match chapter_id:
		"solvent", "shield":
			_top = Color("#201e1b")
			_bot = Color("#161513")
			_glow = Color(0.36, 0.30, 0.22, 0.040)
		"coat", "under":
			_top = Color("#161513")
			_bot = Color("#100f0e")
			_glow = Color(0.24, 0.22, 0.22, 0.030)
		"mix":
			_top = Color("#191715")
			_bot = Color("#0e0d0c")
			_glow = Color(0.34, 0.25, 0.16, 0.038)
		"palette", "tape", "orig", "together", "attic2":
			_top = Color("#1a1816")
			_bot = Color("#100f0e")
			_glow = Color(0.29, 0.24, 0.19, 0.033)
		_:
			_top = Color("#1d1b19")
			_bot = Color("#141311")
			_glow = Color(0.28, 0.25, 0.22, 0.032)
	queue_redraw()


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless" or not is_visible_in_tree():
		return
	_time += delta
	queue_redraw()


static func _make_grain() -> ImageTexture:
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41893
	for y in sz:
		for x in sz:
			var n := rng.randf()
			var v := 0.5 + (n - 0.5) * 0.65
			img.set_pixel(x, y, Color(v, v * 0.98, v * 0.93, 0.045))
	return ImageTexture.create_from_image(img)


func _draw() -> void:
	if size.x < 4.0 or size.y < 4.0:
		return

	# Vertical twilight gradient
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
		PackedColorArray([_top, _top, _bot, _bot])
	)

	# Breathing warm gallery spotlight behind the canvas
	var center := Vector2(size.x * 0.5, size.y * 0.48)
	var breath := 1.0 + 0.05 * sin(_time * 0.75)
	var max_r := maxf(size.x, size.y) * 0.52 * breath
	for i in 12:
		var k := 1.0 - float(i) / 12.0
		draw_circle(center, max_r * k, _glow)

	# Tiled fine plaster grain
	if _grain != null:
		draw_texture_rect(_grain, Rect2(Vector2.ZERO, size), true, Color(1, 1, 1, 0.78))

	# Subtle edge vignette
	var vx := minf(size.x * 0.16, 160.0)
	var vy := minf(size.y * 0.18, 130.0)
	var edge := Color(0.04, 0.035, 0.03, 0.42)
	var clear := Color(0.04, 0.035, 0.03, 0.0)
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, vy), Vector2(0, vy)]),
		PackedColorArray([edge, edge, clear, clear])
	)
	draw_polygon(
		PackedVector2Array([Vector2(0, size.y - vy), Vector2(size.x, size.y - vy), size, Vector2(0, size.y)]),
		PackedColorArray([clear, clear, edge, edge])
	)
	draw_polygon(
		PackedVector2Array([Vector2.ZERO, Vector2(vx, 0), Vector2(vx, size.y), Vector2(0, size.y)]),
		PackedColorArray([edge, clear, clear, edge])
	)
	draw_polygon(
		PackedVector2Array([Vector2(size.x - vx, 0), Vector2(size.x, 0), size, Vector2(size.x - vx, size.y)]),
		PackedColorArray([clear, edge, edge, clear])
	)
