extends Control

const StagSpirit := preload("res://scripts/game/stag_spirit.gd")
const SkySpirit := preload("res://scripts/game/sky_spirit.gd")
const SPIRIT_HOLD := 1.65
const Art := preload("res://scripts/game/region_art.gd")
const BACKGROUND := preload("res://art/soul/title_grove.png")
const SKY := preload("res://art/soul/grove.gdshader")

signal cue(name: String, pitch: float)

# Fixed homes in grove pixels. The stag lives in the background painting.
const HOMES := [
	Vector2(554,137), Vector2(114,36), Vector2(229,65), Vector2(424,32), Vector2(543,49),
	Vector2(169,84), Vector2(218,20), Vector2(470,83), Vector2(34,64), Vector2(600,85)
]
const FLOWERS := [Vector2(104, 110), Vector2(142, 115), Vector2(149, 122), Vector2(160, 115), Vector2(174, 171), Vector2(10, 154)]
const STARS := [Vector2(554, 137), Vector2(578, 127), Vector2(551, 112), Vector2(559, 126), Vector2(569, 104), Vector2(542, 148), Vector2(585, 153)]
var paused := false
var _data
var _save
var _current
var _completed := {}
var _age := -1.0
var _stag := false
var _animal: SkySpirit
var _delay := 0.0
var _deer: StagSpirit
var _origin := Vector2.ZERO
var _fx := Node2D.new()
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
	_fx.texture_filter = TEXTURE_FILTER_NEAREST
	_fx.z_index = 1
	_fx.draw.connect(_draw_flight)
	add_child(_fx)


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
	var waiting := 0
	_signs.clear()
	_completed.clear()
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
		if done:
			_completed[ch.id] = _constellation(i, levels.size())
			if save.pending_grove.has(ch.id):
				waiting += 1
		if i == 0:
			_sky.set_shader_parameter("stag", done and (not save.pending_grove.has(ch.id) or (_age >= 0 and _stag)))
		elif done and not save.pending_grove.has(ch.id):
			_signs[ch.id] = _completed[ch.id]
	if _age >= 0.0:
		if not save.pending_grove.has(_current):
			_age = -1.0
			_sky.set_shader_parameter("wave", -1.0)
		elif not _stag and _completed.has(_current):
			_signs[_current] = _completed[_current]
	_lights = mini(solved, 36)
	# Each queued chapter adds a step, so back-to-back waves never dim the grove.
	var seen := _completed.size() - waiting
	var steps := maxi(1, _completed.size())
	var before := lerpf(0.4, 1.0, float(seen) / steps)
	var after := lerpf(0.4, 1.0, float(seen + 1) / steps) if waiting > 0 else 1.0
	_sky.set_shader_parameter("dawn", before / after)
	_sky.set_shader_parameter("progress", after * sqrt(float(solved) / maxi(total, 1)))
	queue_redraw()


func arrive(data, save) -> void:
	_data = data
	_save = save
	_next()


func _next() -> void:
	_age = -1.0
	_sky.set_shader_parameter("wave", -1.0)
	_sky.set_shader_parameter("reveal", 1.0)
	for id in _save.pending_grove:
		if not _completed.has(id):
			continue
		_current = id
		_age = 0.0
		var index: int = _completed[id].index
		_stag = index == 0
		_animal = SkySpirit.new(index, _completed[id].points) if index in [1, 2, 3, 4] else null
		_delay = SPIRIT_HOLD if _stag or _animal != null else 0.0
		if _stag:
			if not _deer:
				_deer = StagSpirit.new()
			_sky.set_shader_parameter("stag", true)
			_origin = Vector2(554, 137)
			_sky.set_shader_parameter("reveal", 0.0)
		else:
			_signs[id] = _completed[id]
			_origin = _completed[id].points[0]
		_sky.set_shader_parameter("origin", _origin)
		_sky.set_shader_parameter("wave", 0.0)
		return


func _process(delta: float) -> void:
	_fx.visible = not paused
	if not is_visible_in_tree() or paused:
		return
	_time += delta
	if _age >= 0.0:
		var old := _age
		_age += delta
		if old < 0.38 and _age >= 0.38:
			cue.emit("s_spirit", 1.0)
		var sky_time := _age - _delay
		if old - _delay < 2.45 and sky_time >= 2.45:
			cue.emit("s_clear", 1.05)
		if _stag:
			_sky.set_shader_parameter("reveal", smoothstep(1.45, 2.65, sky_time))
		if sky_time >= 2.5:
			_sky.set_shader_parameter("wave", (sky_time - 2.5) * 345.0)
		if sky_time >= 5.0:
			_save.pending_grove.erase(_current)
			_save.save_file()
			_age = -1.0
			refresh(_data, _save)
			_next()
	_fx.queue_redraw()
	queue_redraw()


func _flight(u: float) -> Vector2:
	var start := Vector2(320, 161)
	if _stag or _animal:
		return start.bezier_interpolate(start + Vector2(0, -50), SkySpirit.CENTER + Vector2(0, 35), SkySpirit.CENTER, u).round()
	var end := _origin
	var side := signf(end.x - start.x)
	return start.bezier_interpolate(start + Vector2(-34 * side, -88), end + Vector2(-73 * side, 58), end, u).round()


func _draw_flight() -> void:
	if _stag:
		_deer.draw(_fx, _age, SkySpirit.CENTER)
	elif _animal:
		_animal.draw(_fx, _age)
	if _age < 0.3 or _age > 2.1:
		return
	var fade := smoothstep(0.3, 0.65, _age) * (1.0 - smoothstep(1.46, 1.76 if _animal else 2.08, _age))
	for i in range(54, -1, -1):
		var u := smoothstep(0.45, 1.55, _age - i * 0.009)
		var p := _flight(u)
		var a := fade * (1.0 - i / 55.0)
		if i % 3 == 0:
			var dust := p + Vector2(sin(i * 4.3), cos(i * 1.3)) * i * 0.32
			_fx.draw_rect(Rect2(dust.round(), Vector2(2, 2)), Color(1, 0.82, 0.41, a))
		_fx.draw_circle(p, 1.0 + a * 3.0, Color(1, 0.74, 0.32, a * 0.35))
	var head := _flight(smoothstep(0.45, 1.55, _age))
	for i in range(1, 9):
		_fx.draw_circle(head, 3 * i, Color(1, 0.7, 0.24, fade * 0.075))
	for axis in [Vector2.RIGHT, Vector2.DOWN]:
		_fx.draw_line(head - axis * 10, head + axis * 10, Color(1, 0.93, 0.67, fade), 2)
	_fx.draw_circle(head, 4, Color(1, 1, 0.91, fade))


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
	if _age < 1.45:
		return
	if _stag:
		for p in STARS:
			_flare(p, 1.45 + _delay + p.distance_to(_origin) / 60.0)
	for p in FLOWERS:
		_flare(p, 2.5 + _delay + p.distance_to(_origin) / 345.0)


func _flare(p: Vector2, start: float) -> void:
	var a := sin(PI * clampf((_age - start) / 0.74, 0, 1))
	if a <= 0:
		return
	for r in range(2, 19, 3):
		draw_circle(p, r, Color(1, 0.64, 0.16, a * 0.11))
	for axis in [Vector2.RIGHT, Vector2.DOWN]:
		draw_line(p - axis * a * 8, p + axis * a * 8, Color(1, 0.96, 0.76, a), 2)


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
		_draw_constellation(_signs[id], _age >= 0 and id == _current)


func _draw_constellation(sign: Dictionary, building: bool) -> void:
	var points: PackedVector2Array = sign.points
	var pulse := pow(maxf(0, cos(_time * 0.7 - sign.index * 2.4)), 8.0)
	var a := 1.0 if building else 0.74 + 0.26 * pulse
	var step := 1.0 / maxi(1, points.size())
	for edge in sign.edges:
		var u := 1.0
		if building:
			var start := _delay + 1.5 + maxi(edge[0], edge[1]) * step
			u = smoothstep(start, start + 0.25, _age)
		if u > 0:
			var p := points[edge[0]]
			draw_line(p, p.lerp(points[edge[1]], u), Color(1, 0.76, 0.4, 0.42 + 0.32 * pulse), 1)
	for i in points.size():
		var start := _delay + 1.5 + i * step
		if building:
			_flare(points[i], start)
		var visible_now := smoothstep(start, start + 0.2, _age) if building else 1.0
		_star(points[i], a * visible_now)
		if i == 0 or i == points.size() - 1:
			for axis in [Vector2.RIGHT, Vector2.DOWN]:
				var ray: Vector2 = axis * (2.5 + pulse * 2)
				draw_line(points[i] - ray, points[i] + ray, Color(1, 0.81, 0.47, a * visible_now), 1)


func _star(p: Vector2, a: float) -> void:
	draw_circle(p, 4, Color(1, 0.65, 0.16, a * 0.055))
	draw_circle(p, 2, Color(1, 0.65, 0.16, a * 0.23))
	draw_rect(Rect2(p - Vector2.ONE, Vector2(2, 2)), Color(1, 0.91, 0.65, a))
