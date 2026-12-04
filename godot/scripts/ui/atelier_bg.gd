extends Control
## Deep twilight gallery backdrop with chapter-aware lighting mood, breathing studio glow,
## drifting warm dust motes, subtle plaster grain, edge vignette, and Art Deco corner filigree.

static var _grain: ImageTexture

var _top := Color("#171d29")
var _bot := Color("#11151f")
var _glow := Color(0.28, 0.25, 0.22, 0.032)
var _time := 0.0
var _motes: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _grain == null:
		_grain = _make_grain()
	_init_motes()


func _init_motes() -> void:
	_motes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 90211
	for i in 26:
		_motes.append({
			"x": rng.randf(),
			"y": rng.randf(),
			"vx": rng.randf_range(-0.004, 0.005),
			"vy": -rng.randf_range(0.004, 0.011),
			"r": rng.randf_range(1.1, 2.3),
			"phase": rng.randf() * TAU,
			"a": rng.randf_range(0.28, 0.72),
		})


func set_mood(chapter_id: String) -> void:
	match chapter_id:
		"solvent", "shield":
			_top = Color("#1c2230")
			_bot = Color("#131823")
			_glow = Color(0.36, 0.30, 0.22, 0.040)
		"coat", "under":
			_top = Color("#131823")
			_bot = Color("#0d1018")
			_glow = Color(0.24, 0.22, 0.22, 0.030)
		"mix":
			_top = Color("#10131d")
			_bot = Color("#0a0c13")
			_glow = Color(0.34, 0.25, 0.16, 0.038)
		"palette", "tape", "orig", "together", "attic2":
			_top = Color("#131722")
			_bot = Color("#0d1018")
			_glow = Color(0.29, 0.24, 0.19, 0.033)
		_:
			_top = Color("#171d29")
			_bot = Color("#11151f")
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

	# Drifting warm dust motes caught in the gallery lamp
	for m in _motes:
		var mx := fposmod(float(m.x) + _time * float(m.vx) + sin(_time * 0.45 + float(m.phase)) * 0.008, 1.0)
		var my := fposmod(float(m.y) + _time * float(m.vy), 1.0)
		var p := Vector2(mx * size.x, my * size.y)
		var d_norm := p.distance_to(center) / maxf(max_r, 1.0)
		var lamp_lit := clampf(1.15 - d_norm * 0.9, 0.15, 1.0)
		var edge_fade := clampf(minf(minf(mx, 1.0 - mx), minf(my, 1.0 - my)) * 8.0, 0.0, 1.0)
		var twinkle := 0.75 + 0.25 * sin(_time * 1.4 + float(m.phase))
		var alpha := float(m.a) * lamp_lit * edge_fade * twinkle * 0.26
		if alpha > 0.008:
			draw_circle(p, float(m.r), Color(0.98, 0.89, 0.72, alpha))

	# Subtle edge vignette
	var vx := minf(size.x * 0.16, 160.0)
	var vy := minf(size.y * 0.18, 130.0)
	var edge := Color(0.03, 0.04, 0.07, 0.42)
	var clear := Color(0.03, 0.04, 0.07, 0.0)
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

	# Delicate Art Deco corner filigree
	var margin := 16.0
	if size.x > margin * 6.0 and size.y > margin * 6.0:
		var r := Rect2(Vector2(margin, margin), size - Vector2(margin * 2.0, margin * 2.0))
		var line_col := Color(0.78, 0.65, 0.45, 0.14)
		var fil_col := Color(0.78, 0.65, 0.45, 0.16)
		draw_rect(r, line_col, false, 1.0)
		var scale_rad := clampf(minf(size.x, size.y) * 0.11, 36.0, 92.0)
		var corners := [
			[r.position, 0.0, PI * 0.5],
			[Vector2(r.end.x, r.position.y), PI * 0.5, PI],
			[r.end, PI, PI * 1.5],
			[Vector2(r.position.x, r.end.y), PI * 1.5, TAU],
		]
		for c in corners:
			var origin: Vector2 = c[0]
			var a0: float = c[1]
			var a1: float = c[2]
			draw_arc(origin, scale_rad, a0, a1, 24, fil_col, 1.0, true)
			draw_arc(origin, scale_rad * 0.72, a0, a1, 20, Color(fil_col.r, fil_col.g, fil_col.b, 0.11), 1.0, true)
			draw_arc(origin, scale_rad * 0.38, a0, a1, 14, fil_col, 1.0, true)
			for step in [0.25, 0.5, 0.75]:
				var ang := lerpf(a0, a1, step)
				var dir := Vector2.from_angle(ang)
				draw_line(origin + dir * (scale_rad * 0.38), origin + dir * (scale_rad * 1.12), Color(fil_col.r, fil_col.g, fil_col.b, 0.10), 1.0, true)
			var mid_dir := Vector2.from_angle((a0 + a1) * 0.5)
			var dc := origin + mid_dir * (scale_rad * 0.55)
			var dd := 2.8
			draw_colored_polygon(PackedVector2Array([
				dc + Vector2(0, -dd), dc + Vector2(dd, 0),
				dc + Vector2(0, dd), dc + Vector2(-dd, 0),
			]), Color(fil_col.r, fil_col.g, fil_col.b, 0.22))
