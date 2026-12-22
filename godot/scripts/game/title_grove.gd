extends Control
## The title's scene. Each finished region's constellation hangs in its sky and the grove brightens with every
## board. How a constellation forms is shown on the region's own screen (level_select.gd), right after its last
## board; here it is simply there.

const Art := preload("res://scripts/game/region_art.gd")
const BACKGROUND := preload("res://art/soul/title_grove.png")
const SKY := preload("res://art/soul/grove.gdshader")

# Fixed homes in grove pixels. The stag lives in the background painting.
const HOMES := [
	Vector2(554,137), Vector2(114,36), Vector2(229,65), Vector2(424,32), Vector2(543,49),
	Vector2(169,84), Vector2(218,20), Vector2(470,83), Vector2(34,64), Vector2(600,85)
]
const FLOWERS := [Vector2(104, 110), Vector2(142, 115), Vector2(149, 122), Vector2(160, 115), Vector2(174, 171), Vector2(10, 154)]
var paused := false
var _sky := ShaderMaterial.new()
var _signs := {}
var _lights := 0
var _time := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	size = BACKGROUND.get_size()
	var plate := TextureRect.new()
	plate.texture = BACKGROUND
	plate.texture_filter = TEXTURE_FILTER_NEAREST
	plate.mouse_filter = MOUSE_FILTER_IGNORE
	_sky.shader = SKY
	plate.material = _sky
	plate.show_behind_parent = true
	add_child(plate)


func shadow() -> Image:
	var im := Image.create_empty(256, 160, false, Image.FORMAT_RGBA8)
	for y in range(40, 94):
		for x in range(76, 180):
			var d := absi(x - 128) + absi(y - 67) * 2
			im.set_pixel(x, y, Color(0.01, 0.02, 0.055, clampf((52.0 - d) / 18.0, 0.0, 0.60)))
	return im


func _constellation(i: int, n: int) -> Dictionary:
	var shape := Art.shape(i, n)
	var points := PackedVector2Array()
	var bounds := Rect2(Vector2(Art.star_at(shape, 0)), Vector2.ZERO)
	for k in n:
		bounds = bounds.expand(Vector2(Art.star_at(shape, k)))
	var scale_px := 1.5 if i < 5 else 0.92
	for k in n:
		var local := Vector2(Art.star_at(shape, k)) - bounds.get_center()
		if i >= 5:
			local = local.rotated([0.35, -0.22, -0.38, -0.4, 0.35][i-5])
		points.append((HOMES[i] + local * scale_px).round())
	return {"points": points, "edges": shape.edges, "index": i}


func refresh(data, save) -> void:
	var total := 0
	var solved := 0
	_signs.clear()
	for i in data.chapters.size():
		var ch: Dictionary = data.chapters[i]
		var levels: Array = data.mains_of(ch)
		total += levels.size()
		for level in levels:
			if save.cleared(level.id):
				solved += 1
		var done: bool = not levels.is_empty() and data.chapter_cleared(ch, save)
		if i >= HOMES.size():
			continue
		if i == 0:
			_sky.set_shader_parameter("stag", done) # (the stag's stars are in the painting)
		elif done:
			_signs[ch.id] = _constellation(i, levels.size())
	_lights = mini(solved, 36)
	_sky.set_shader_parameter("progress", sqrt(float(solved) / maxi(total, 1)))
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or paused:
		return
	_time += delta
	queue_redraw()


func _ambient() -> void:
	# Sparks and petals have a staggered lifetime and drift on the same breeze.
	for i in 9:
		var u := fmod(_time * 0.48 + i * 0.37, 1.0)
		var p := Vector2(94 + sin(i * 4.1 + u * 6) * (3 + u * 8), 248 - u * 36)
		draw_rect(Rect2(p.round(), Vector2.ONE), Color(1, 0.65, 0.2, sin(PI * u)))
	for i in mini(_lights / 3, 10):
		var u := fmod(_time * 0.16 + i * 0.61, 1.0)
		var p: Vector2 = FLOWERS[i % FLOWERS.size()] + Vector2(u * 28 + sin(13 * u) * 9, u * 97)
		var w := 1 + roundi(absf(cos(u * 19)) * 2)
		draw_rect(Rect2(p.round(), Vector2(w, 2)), Color(1, 0.7, 0.35, sin(u * PI)))


func _draw() -> void:
	_ambient()
	for i in _lights:
		var phase := i * 2.4 + _time
		var p := Vector2(40 + i * 59 % 135, 145 + i * 47 % 168)
		if i % 2:
			p.x = 640 - p.x
		p += Vector2(sin(phase) * 4, cos(phase * 0.6) * 7).round()
		_star(p, 0.55 + 0.4 * sin(phase * 1.3))
	for id in _signs:
		_draw_constellation(_signs[id])


func _draw_constellation(sign: Dictionary) -> void:
	var points: PackedVector2Array = sign.points
	var pulse := pow(maxf(0, cos(_time * 0.7 - sign.index * 2.4)), 8.0)
	var a := 0.74 + 0.26 * pulse
	for edge in sign.edges:
		draw_line(points[edge[0]], points[edge[1]], Color(1, 0.76, 0.4, 0.42 + 0.32 * pulse), 1)
	for i in points.size():
		_star(points[i], a)
		if i == 0 or i == points.size() - 1:
			for axis in [Vector2.RIGHT, Vector2.DOWN]:
				var ray: Vector2 = axis * (2.5 + pulse * 2)
				draw_line(points[i] - ray, points[i] + ray, Color(1, 0.81, 0.47, a), 1)


func _star(p: Vector2, a: float) -> void:
	draw_circle(p, 4, Color(1, 0.65, 0.16, a * 0.055))
	draw_circle(p, 2, Color(1, 0.65, 0.16, a * 0.23))
	draw_rect(Rect2(p - Vector2.ONE, Vector2(2, 2)), Color(1, 0.91, 0.65, a))
