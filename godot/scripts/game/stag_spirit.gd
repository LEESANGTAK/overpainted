extends RefCounted
## Seventeen poses on the grove's own pixel grid. Anchor the silhouette midway between antlers and hooves.
const IVORY := Color("#fffad2")
const GOLD := Color("#ffce70")
const AMBER := Color("#df8346")
const PAD := Vector2i(16, 8)
const EYE := Color("#42263d")
const CHEST := Vector2(40, 49)
const POLL := Vector2(26, 28)
const DEST := [Vector2(551,112), Vector2(559,126), Vector2(554,137), Vector2(578,127), Vector2(585,153), Vector2(542,148)]

var _frames: Array[ImageTexture] = []
var _img: Image
var _angle := 0.0
var _tilt := 0.0


func _init() -> void:
	for i in 17:
		_img = Image.create_empty(104, 96, false, Image.FORMAT_RGBA8)
		_pose(i / 16.0)
		_frames.append(ImageTexture.create_from_image(_img))
	_img = null


func _joint(p: Vector2, part: int) -> Vector2:
	if part == 2:
		p = POLL + (p - POLL).rotated(_tilt)
	if part > 0:
		p = CHEST + (p - CHEST).rotated(_angle)
	return p.round() + Vector2(PAD)


# Rasterise only once, keeping narrow tines and the facial markings crisp.
func _shape(coords: Array, color: Color, part := 0, stroke := false) -> void:
	var pts := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		pts.append(_joint(Vector2(coords[i], coords[i + 1]), part))
	if not stroke:
		var box := Rect2(pts[0], Vector2.ZERO)
		for p in pts:
			box = box.expand(p)
		for y in range(int(box.position.y), int(box.end.y)):
			for x in range(int(box.position.x), int(box.end.x)):
				if Geometry2D.is_point_in_polygon(Vector2(x, y), pts):
					_img.set_pixel(x, y, color)
		pts.append(pts[0])
	for i in range(1, pts.size()):
		var v := pts[i] - pts[i - 1]
		var n := maxi(1, int(maxf(absf(v.x), absf(v.y))))
		for j in n + 1:
			_img.set_pixelv(Vector2i((pts[i - 1] + v * j / n).round()), color)


func _pose(lift: float) -> void:
	_angle = lerpf(-0.34, 0.0, lift)
	_tilt = lerpf(-0.38, 0.09, lift)
	# Far legs, then the two weight-bearing legs.
	_shape([39,53,44,54,41,65,34,80,34,82,30,82,38,65], AMBER)
	_shape([60,51,65,53,61,59,66,68,62,83,58,83,61,80,63,68,55,59], AMBER)
	_shape([39,52,45,52,44,65,43,67,44,80,43,82,40,82,42,79,40,66], GOLD)
	_shape([61,48,71,49,68,58,74,67,73,70,76,86,72,86,73,83,70,68,61,61,58,56], GOLD)
	_shape([71,69,74,83,72,85], IVORY, 0, true)
	_shape([40,59,41,67,43,79], IVORY, 0, true)
	_shape([67,44,74,44,79,39 - 3*sin(lift*PI),78,45,73,50,69,51], IVORY)
	_shape([32,43,40,39,49,43,64,42,70,44,72,48,69,54,66,56,56,55,47,58,39,58,34,54], GOLD)
	_shape([37,53,47,54,59,51,66,48,62,54,54,55,46,58,39,57], AMBER)
	_shape([39,41,49,43,64,42,69,44,71,47,64,45,48,46], IVORY)
	_shape([44,57,55,54,61,54], IVORY, 0, true)
	# Neck, breast ruff and cheek.
	_shape([23,30,31,25,34,33,45,43,47,49,42,55,35,53,31,45,28,37], GOLD, 1)
	_shape([23,31,27,32,32,43,39,49,34,47,37,54,31,48,30,43,28,44], IVORY, 1)
	_shape([31,29,34,34,42,42,38,41,35,38], AMBER, 1)
	_shape([27,25,34,19,40,19 - 4*sin(lift*TAU),36,24,30,27], IVORY, 2)
	_shape([30,25,37,20], AMBER, 2, true)
	_shape([18,24,24,22,30,25,30,30,24,33,18,32,11,34,8,31,15,28], GOLD, 2)
	_shape([10,33,18,30,22,31,27,30,24,33,16,33], IVORY, 2)
	_shape([8,31,10,30,11,32,9,33], EYE, 2)
	_shape([17,27,22,25,24,26], IVORY, 2, true)
	_shape([19,27,21,27,20,28], EYE, 2)
	# Asymmetric antler branches leave open sky between the tines.
	for branch in [[23,24,18,19,16,13,17,7],[18,19,11,16,8,10],[16,13,12,9,12,5],
			[25,24,28,17,27,10,29,5],[28,17,36,14,41,8,41,4],[35,14,35,7,33,3],
			[27,12,23,9,22,4],[40,10,47,7,49,3]]:
		_shape(branch, IVORY, 2, true)
	_shape([24,23,29,17,32,16,28,20,26,24], GOLD, 2)
	for p in [Vector2i(47,48), Vector2i(52,50), Vector2i(56,47), Vector2i(61,48), Vector2i(65,46)]:
		_img.fill_rect(Rect2i(p + PAD, Vector2i(2, 2)), IVORY)


func draw(fx: Node2D, t: float, center: Vector2) -> void:
	if t < 1.08 or t > 4.05:
		return
	var base := center - Vector2(40, 44)
	var form := smoothstep(1.08, 1.68, t)
	var release := smoothstep(2.82, 3.64, t)
	var a := form * (1.0 - release)
	var pose := roundi(16 * smoothstep(1.75, 2.68, t))
	for i in range(1, 17):
		fx.draw_circle(base + Vector2(45, 46), 3 * i, Color(1, 0.62, 0.19, a * 0.026))
	fx.draw_texture(_frames[pose], base - Vector2(PAD), Color(1, 1, 1, a))
	# The antlers catch the first points of light before the body dissolves.
	var tips := [Vector2(12, 5), Vector2(22, 4), Vector2(33, 3), Vector2(49, 3)]
	for j in tips.size():
		var shine := sin(PI * clampf((t - 2.5 - j * 0.09) / 0.55, 0, 1))
		var tip: Vector2 = base + tips[j] + Vector2(2, 0)
		for axis in [Vector2.DOWN, Vector2.RIGHT]:
			fx.draw_line(tip - axis * 4 * shine, tip + axis * 4 * shine, Color(1, 0.91, 0.53, shine), 1)
	for i in 80:
		var u := smoothstep(2.76 + (i % 7) * 0.065, 3.7 + (i % 4) * 0.1, t)
		if u <= 0 or u >= 1:
			continue
		var start := base + Vector2(34 + i * 19 % 36, 43 + i * 13 % 12)
		if i % 3 == 0:
			start = base + Vector2(25, 26).lerp(Vector2(39, 48), (i % 11) * 0.1)
		elif i % 5 == 0:
			start = base + tips[i % tips.size()]
		var arc := -3 if start.y < base.y + 13 else -15 - i % 22
		var p := start.lerp(DEST[i % DEST.size()], u) + Vector2(sin(i * 2.7) * 16, arc) * sin(u * PI)
		fx.draw_rect(Rect2(p.round(), Vector2.ONE * (1 + i % 2)), Color(1, 0.87, 0.51, sin(u * PI)))
