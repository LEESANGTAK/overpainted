extends RefCounted
## A region's guardian: it takes shape where its constellation will be, moves, and scatters into the stars
## as the freed spirits reach them (level_select.gd). On the 256x160 screen's pixels; local coordinates have their origin at the chest.
const Art := preload("res://scripts/game/region_art.gd")
const Kit := preload("res://scripts/ui/pixel_kit.gd")
const HALF := Vector2(56, 48)
const GOLD := Color("#ffcf60")
const WHITE := Color("#fff9da")
const INK := Color("#1d1834")
const CORAL := Color("#ff7950")
const CENTER := Vector2(128, 48)
var region: int
var _colors: Array
var _stars := PackedVector2Array()
var _im := Image.create_empty(112, 96, false, Image.FORMAT_RGBA8)
var _texture: ImageTexture
var _frame := -1
var _at := CENTER
var _rotation := 0.0
var _side := 1


func _init(index: int, stars: PackedVector2Array) -> void:
	region = index
	_colors = Kit.SPIRIT[Art.region(index).spirit]
	_stars = stars
	_texture = ImageTexture.create_from_image(_im)


func _point(x: float, y: float) -> Vector2:
	return HALF + (Vector2(x * _side, y).rotated(_rotation) * 0.89).round()


# Scanline fill plus a one-pixel contour so feather tips survive changes in angle.
func _poly(c: Color, coords: Array, line := false) -> void:
	var pts := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		pts.append(_point(coords[i], coords[i + 1]))
	if not line:
		pts.append(pts[0])
	var rows := {}
	for i in range(1, pts.size()):
		var a := pts[i-1]
		var b := pts[i]
		var n := maxi(1, int(maxf(absf(b.x-a.x), absf(b.y-a.y))))
		for j in n + 1:
			_im.set_pixelv(Vector2i(a.lerp(b, float(j) / n).round()), c)
		if line:
			continue
		for y in range(int(minf(a.y,b.y)), int(maxf(a.y,b.y))):
			if not rows.has(y):
				rows[y] = []
			rows[y].append(roundi(lerpf(a.x, b.x, (y + 0.5 - a.y) / (b.y - a.y))))
	for y in rows:
		var xs: Array = rows[y]
		xs.sort()
		for j in range(1, xs.size(), 2):
			_im.fill_rect(Rect2i(xs[j-1], y, xs[j]-xs[j-1]+1, 1), c)


func _dot(c: Color, x: float, y: float, r: int) -> void:
	for dy in range(-r, r+1):
		for dx in range(-r, r+1):
			if dx*dx + dy*dy <= r*r + r/2:
				_im.set_pixelv(Vector2i(_point(x+dx, y+dy)), c)


func _koi(u: float) -> void:
	var kick := sin(u * TAU * 1.6)
	var tail := roundi(kick * 7)
	_at = CENTER + Vector2(9 - 18*u, 5 - 12*sin(PI*u))
	_rotation = 0.86 - u * 1.56
	_poly(_colors[2], [18,tail, 27,tail-9, 37,tail-11, 32,tail-4, 27,tail, 37,tail+11, 26,tail+8])
	_poly(WHITE, [21,tail, 32,tail-8, 27,tail, 34,tail+9, 25,tail+4])
	_poly(_colors[2], [-10,-7, 3,-15, 11,-14, 6,-10, 16,-6, 9,-4])
	_poly(WHITE, [-29,0,-24,-7,-15,-10,0,-10,12,-6,21,tail-2,23,tail+1,13,tail+3,1,9,-12,10,-23,7])
	_poly(_colors[2], [-25,4,-11,7,2,6,13,tail+1,21,tail,14,tail+3,0,9,-14,10])
	_poly(CORAL, [-23,-7,-16,-9,-11,-7,-12,-3,-18,-2])
	_poly(CORAL, [-6,-9,1,-9,6,-6,4,-1,-2,2,-8,-1])
	_poly(CORAL, [10,-5,15,-3,17,tail,12,tail+1,8,-1])
	_poly(_colors[2], [-10,3,0,3,7,13+kick*3,-1,12+kick*3])
	_poly(WHITE, [-9,4,1,10+kick*3], true)
	_poly(GOLD, [-27,2,-31,6,-35,5], true)
	_dot(GOLD,-20,0,3)
	_dot(INK,-20,0,2)
	_dot(WHITE,-21,-1,0)


func _owl(u: float) -> void:
	var open := sin(PI * smoothstep(0.12, 1.0, u))
	_at = CENTER + Vector2(0, 2 - open*4)
	_poly(_colors[1], [-9,12,-7,29,0,26,7,29,9,12])
	for s in [-1,1]:
		_side = s
		var x := 17 + 21*open
		var y := 16 - 32*open
		_poly(_colors[2], [6,-7,16,-9,x,y-7,x+3,y,x-3,y+1,x,y+6,x-7,y+6,x-5,y+11,10,16,6,13])
		_poly(_colors[3], [9,-6,15,-10,x,y-7,x-5,y,15,1,10,9])
		_poly(_colors[1], [10,9,x-3,y+1,12,12,x-6,y+6,10,15])
	_side = 1
	_poly(_colors[3], [-13,-6,13,-6,11,11,6,20,0,22,-7,19,-12,11])
	for s in [-1,1]:
		_side = s
		for j in 3:
			_poly(_colors[2],[2,5+j*4,5,7+j*4,8,5+j*4],true)
		_poly(GOLD,[2,20,3,23,5,21,7,23,8,19])
	_poly(_colors[2], [-16,-22,-8,-19,0,-20,8,-19,16,-22,14,-12,13,-4,7,1,0,4,-9,0,-14,-5])
	for s in [-1,1]:
		_side = s
		_dot(WHITE,6,-9,8)
		if absf(u-0.56) < 0.04:
			_poly(INK,[3,-8,6,-7,10,-9],true)
		else:
			_dot(GOLD,6,-9,5)
			_dot(INK,6,-9,3)
			_dot(WHITE,5,-10,1)
		_poly(_colors[3],[0,-12,13,-18,10,-14,2,-10])
	_poly(GOLD,[-2,-5,0,-7,2,-5,0,0])


func _bat(u: float) -> void:
	var beat := cos(u * TAU * 2.6)
	_at = CENTER + Vector2(6*sin(u*TAU), 4*beat)
	_rotation = 0.22*sin(TAU*u)
	for s in [-1,1]:
		_side = s
		var y := -8 - 13*beat
		var tip := 5 - 18*beat
		_poly(_colors[1], [3,0,19,y,30,y+3,42,tip,34,tip-1,28,tip+3,24,tip+9,18,tip+6,12,tip+7,6,14,0,8])
		_poly(_colors[2],[4,-2,19,y-2,30,y+2,41,tip,29,y+5,19,y+2,6,4])
		_poly(_colors[3],[4,0,19,y-2,30,y+2,42,tip],true)
		_poly(_colors[2],[24,tip+8,19,y,12,tip+6],true)
		_poly(_colors[3],[17,y,19,y-5,20,y])
	_side = 1
	_poly(_colors[2],[-7,-5,-10,-17,-3,-10,3,-10,10,-17,7,-5,7,6,0,17,-7,6])
	_poly(_colors[0],[-7,-6,0,-4,7,-6,5,0,0,3,-5,0])
	_poly(_colors[3],[-4,4,0,6,4,4,0,13])
	for s in [-1,1]:
		_dot(GOLD,s*3,-2,1)


func _eagle(u: float) -> void:
	var soar := smoothstep(0.08,0.65,u)
	_at = CENTER + Vector2(4 - 8*soar, 2 - 5*soar)
	_rotation = 0.16*cos(u*PI)
	_poly(WHITE,[-5,10,-11,25,-4,24,0,27,4,24,11,25,5,10])
	for s in [-1,1]:
		_side = s
		var y := 1-14*soar + 3*sin(u*TAU*1.5)
		_poly(_colors[1],[4,-6,21,y-2,44,y-9,38,y+4,22,y+12,9,14,4,9])
		for i in 5:
			var x := 47-i*3
			_poly(GOLD,[18,y+i*2,x,y-12+i*6,x-4,y-6+i*6,16,y+5+i*2])
			_poly(WHITE,[x-8,y-8+i*6,x,y-12+i*6],true)
		_poly(_colors[1],[5,-6,19,y-3,30,y-2,22,y+3,29,y+3,19,y+7,23,y+9,7,12])
		_poly(GOLD,[6,-5,19,y-4,32,y-6,20,y,8,4])
	_side = 1
	_poly(_colors[0],[-8,-5,7,-6,9,6,4,16,-5,16,-9,4])
	_poly(GOLD,[-6,2,0,5,6,2,0,14])
	_poly(WHITE,[-12,-12,-7,-17,0,-17,6,-13,9,-3,4,-5,4,0,-2,-3,-6,0,-9,-7])
	_poly(INK,[-11,-13,-18,-11,-20,-7,-18,-3,-15,-6,-10,-6,-8,-9])
	_poly(GOLD,[-11,-12,-17,-10,-18,-6,-15,-8,-10,-8])
	_poly(_colors[1],[-10,-14,-4,-13,-2,-15],true)
	_dot(INK,-7,-12,2)
	_dot(WHITE,-8,-13,0)


func draw(fx: CanvasItem, t: float) -> void:
	if t < 1.08 or t > 4.1:
		return
	var a := smoothstep(1.08,1.65,t) * (1.0-smoothstep(2.82,3.55,t))
	var frame := roundi(36 * smoothstep(1.15,3.38,t))
	if frame != _frame:
		_frame = frame
		_im.fill(Color.TRANSPARENT)
		var u := frame / 36.0
		match region:
			1: _koi(u)
			2: _owl(u)
			3: _bat(u)
			4: _eagle(u)
		_texture.update(_im)
	var tint: Color = _colors[2]
	for r in range(6,43,3):
		fx.draw_circle(_at.round(), r, Color(tint, a * 0.036))
	fx.draw_texture(_texture, _at.round()-HALF, Color(1,1,1,a))
	for i in 54:
		var v := smoothstep(2.78+(i%7)*0.06,3.68+(i%5)*0.09,t)
		if v > 0 and v < 1:
			var start := _at + Vector2(i*17%53-26,i*13%19-9)
			var p := start.lerp(_stars[i%_stars.size()],v) + Vector2(7*sin(i),-5-i%15)*sin(PI*v)
			fx.draw_rect(Rect2(p.round(),Vector2.ONE*(1+i%2)), Color(tint.lerp(WHITE,v),sin(PI*v)))
