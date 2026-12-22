extends Control
## The title's scene. Each finished region's constellation hangs in its sky and the grove brightens with every
## board. How a constellation forms is shown on the region's own screen (level_select.gd), right after its last
## board; here it is simply there.

const Art := preload("res://scripts/game/region_art.gd")
const BACKGROUND := preload("res://art/soul/title_grove.png")
const SKY := preload("res://art/soul/grove.gdshader")

# Each region's place in the sky (the middle of its constellation, in grove pixels), its size and how near it
# hangs (designer, 2026-12-22): the intricate ones large, bright and warm, the plain ones small and sunk into
# the blue of the night, so the sky has depth. `turn` tilts the later ones, whose shapes are wide and flat.
const SKY_MAP := [
	{"at": Vector2(388, 64), "size": 2.64, "near": 1.0, "turn": 0.0},    # stag
	{"at": Vector2(224, 98), "size": 1.15, "near": 0.55, "turn": 0.0},   # koi
	{"at": Vector2(152, 28), "size": 0.8, "near": 0.25, "turn": 0.0},    # owl
	{"at": Vector2(588, 98), "size": 0.95, "near": 0.45, "turn": 0.0},   # bat
	{"at": Vector2(528, 44), "size": 1.7, "near": 0.8, "turn": 0.0},     # eagle
	{"at": Vector2(302, 100), "size": 0.62, "near": 0.15, "turn": 0.35},
	{"at": Vector2(36, 17), "size": 0.72, "near": 0.3, "turn": -0.22},
	{"at": Vector2(486, 104), "size": 0.66, "near": 0.25, "turn": -0.38},
	{"at": Vector2(258, 38), "size": 1.55, "near": 0.7, "turn": -0.3},
	{"at": Vector2(612, 19), "size": 0.6, "near": 0.1, "turn": 0.35},
]
const NEAR_LIGHT := Color(1, 0.78, 0.44)
const FAR_LIGHT := Color(0.40, 0.55, 0.80)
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


## A soft dusk over the trees behind the title, so it reads (main_menu.gd).
func shadow() -> Image:
	var im := Image.create_empty(256, 160, false, Image.FORMAT_RGBA8)
	for y in range(44, 100):
		for x in 256:
			var d := Vector2((x - 128) / 128.0, (y - 72) / 26.0).length()
			im.set_pixel(x, y, Color(0.01, 0.02, 0.055, 0.62 * (1.0 - smoothstep(0.55, 1.0, d))))
	return im


func _constellation(i: int, n: int) -> Dictionary:
	var home: Dictionary = SKY_MAP[i]
	var shape: Dictionary = Art.shape(i, n)
	var raw: Array = shape.pts.map(func(p): return Vector2(p[0], p[1]))
	var bounds := Rect2(raw[0], Vector2.ZERO)
	for p in raw:
		bounds = bounds.expand(p)
	var points := PackedVector2Array()
	for p: Vector2 in raw:
		points.append((home.at + (p - bounds.get_center()).rotated(home.turn) * home.size).round())
	return {"points": points, "edges": shape.edges, "bright": shape.get("bright", [0, raw.size() - 1]), "near": home.near, "index": i}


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
		if done and i < SKY_MAP.size():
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
	# far to near
	var signs := _signs.values()
	signs.sort_custom(func(a, b): return a.near < b.near)
	for sign in signs:
		_draw_constellation(sign)


func _draw_constellation(sign: Dictionary) -> void:
	var points: PackedVector2Array = sign.points
	var near: float = sign.near
	var pulse := pow(maxf(0, cos(_time * 0.7 - sign.index * 2.4)), 8.0)
	var light := FAR_LIGHT.lerp(NEAR_LIGHT, smoothstep(0.05, 1.0, near))
	var line := lerpf(0.2, 0.5, near) + 0.2 * near * pulse
	for edge in sign.edges:
		draw_line(points[edge[0]], points[edge[1]], Color(light, line), 1)
	for i in points.size():
		var p := points[i]
		if near < 0.4: # far off: a point, no more
			draw_rect(Rect2(p - Vector2.ONE, Vector2(2, 2)), Color(light.lightened(0.25), 0.45 + near * 0.5))
			continue
		var a := lerpf(0.5, 0.85, near) + 0.15 * pulse
		_star(p, a)
		if sign.bright.has(i):
			if near > 0.9:
				draw_circle(p, 7, Color(1, 0.65, 0.16, a * 0.08))
				draw_rect(Rect2(p - Vector2(1, 1), Vector2(3, 3)), Color(1, 0.95, 0.78, a))
			for axis in [Vector2.RIGHT, Vector2.DOWN]:
				var ray: Vector2 = axis * ((1.0 + 2.5 * near) + pulse * 2)
				draw_line(p - ray, p + ray, Color(NEAR_LIGHT, a), 1)


func _star(p: Vector2, a: float) -> void:
	draw_circle(p, 4, Color(1, 0.65, 0.16, a * 0.055))
	draw_circle(p, 2, Color(1, 0.65, 0.16, a * 0.23))
	draw_rect(Rect2(p - Vector2.ONE, Vector2(2, 2)), Color(1, 0.91, 0.65, a))
