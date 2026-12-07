extends Control
## The dump truck under the board (designer, 2026-12-08; it was a basket the day before): the tiles a
## strike takes come off whole and are collected. They drop into the truck's bed and settle there under
## real physics (Godot's 2D bodies). A cracked tile never gets here, it shatters on the board.
##
## When the board is cleared the truck rumbles and drives off with its load, and that is the reward for
## the level (no result card); an empty truck then drives in under the next board.
##
## The board view hands a falling tile over with add() once it reaches the bed's mouth. Every tile
## carries the move it came from, so undo takes the tiles of undone moves back out (trim), and a new
## board or a restart empties the bed (clear). Bodies come to rest quickly and then sleep, so the truck
## is still while the player thinks.
##
## It is a wooden toy truck: natural wood, so it never competes with the glaze colours it carries.

const Tiles := preload("res://scripts/game/tile_art.gd")

signal landed(pitch: float)  ## a collected tile hit the bed (or the load) for the first time: its sound

const HEIGHT := 128.0        ## the truck's strip on screen (a heaped load rises above it, over the board's foot)
const BED_TILES := 7         ## the bed is this many collected tiles wide inside
const MAX_TILES := 90        ## the oldest leave beyond this many (a long board never overflows)
const RUMBLE := 0.45         ## seconds the engine turns over before the truck moves off
const DRIVE := 1.4           ## seconds to drive off the screen
const ARRIVE := 0.9          ## seconds for an empty truck to drive in
const WOOD := Color("#d9b384")
const WOOD_DARK := Color("#a97d4c")
const WOOD_IN := Color("#9b7448")
const WHEEL := Color("#4b3527")
const HUB := Color("#eadcc2")
const GLASS := Color("#f4ecdc")

var tile_side := 40.0        ## a collected tile's side, in pixels
var center_x := -1.0         ## the truck's middle, in this control's x (-1: not placed yet)
var drive := 0.0             ## how far the truck has driven (pixels; negative: still coming in)
var bob := 0.0               ## the engine's shake, up and down
var driving := false         ## leaving or arriving: no tiles are taken in

var _bodies: Node2D          ## the tiles, between the back of the bed and its side panel
var _front: Control          ## the side panel, cab and wheels, drawn over the tiles
var _walls: StaticBody2D
var _wall_shapes: Array[CollisionShape2D] = []
var _rumble_t := -1.0
var _arriving := false
var _drive_t := -1.0         ## seconds since the truck began to pull away (-1: not pulling away)
var _far := 0.0              ## how far it drives off
var _tw: Tween


## One collected tile: a small rigid square, drawn as a tile.
## The physics stays in the bed's own frame (the bed never moves in the physics world); a tile is drawn
## where the driving truck has taken it, and the truck's pull is felt as a force (see _physics_process).
class LoadTile extends RigidBody2D:
	var truck
	var look: Dictionary
	var side := 30.0
	var move := 0          ## the move (history length after it) the tile came from
	var fade := 1.0
	var down := false      ## it has landed (its sound played)

	func _draw() -> void:
		var off: Vector2 = Vector2(truck.drive, truck.bob).rotated(-rotation)
		Tiles.draw_tile(self, Rect2(off - Vector2.ONE * side * 0.5 / 0.84, Vector2.ONE * side / 0.84), look, 0.0, 1.0, fade)

	func _process(_d: float) -> void:
		if not sleeping or truck.driving:
			queue_redraw()


class Front extends Control:
	var truck
	func _draw() -> void:
		truck._draw_front(self)


func _ready() -> void:
	custom_minimum_size.y = HEIGHT
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	_walls = StaticBody2D.new()
	add_child(_walls)
	for i in 3:
		var cs := CollisionShape2D.new()
		cs.shape = RectangleShape2D.new()
		_walls.add_child(cs)
		_wall_shapes.append(cs)
	_bodies = Node2D.new()
	add_child(_bodies)
	_front = Front.new()
	_front.truck = self
	_front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_front.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_front)
	resized.connect(_layout)
	item_rect_changed.connect(_follow)


## Park the truck under global x `gx`, sized for a board whose cells are `cell` pixels: a collected tile
## is half a cell (a whole one would heap far over the bed).
func fit(gx: float, cell: float) -> void:
	var x := (get_global_transform().affine_inverse() * Vector2(gx, 0)).x
	var side := clampf(floorf(cell * 0.5), 22.0, 46.0)
	if is_equal_approx(x, center_x) and is_equal_approx(side, tile_side):
		return
	center_x = x
	tile_side = side
	_layout()


# ---------- geometry (local, before driving) ----------

func _wheel_r() -> float:
	return clampf(tile_side * 0.42, 12.0, 20.0)


func _bed_w() -> float:
	return tile_side * BED_TILES


func _cab_w() -> float:
	return tile_side * 1.9


func _left() -> float:
	return center_x - (_bed_w() + 12.0 + _cab_w()) * 0.5


func _bed_bottom() -> float:
	return HEIGHT - 6.0 - _wheel_r() * 1.15


## The inside of the bed: from the top of its back wall down to its floor.
func _inner() -> Rect2:
	var floor_y := _bed_bottom() - 7.0
	var top := floor_y - tile_side * 1.05
	return Rect2(Vector2(_left() + 6.0, top), Vector2(_bed_w(), floor_y - top))


func _layout() -> void:
	if center_x < 0.0:
		return
	var inner := _inner()
	var t := 40.0
	var floor_r := Rect2(inner.position.x - t, inner.end.y, inner.size.x + 2 * t, t)
	var left_r := Rect2(inner.position.x - t, inner.position.y - 600.0, t, inner.size.y + 600.0)
	var right_r := Rect2(inner.end.x, inner.position.y - 600.0, t, inner.size.y + 600.0)
	var rects := [floor_r, left_r, right_r]
	for i in 3:
		(_wall_shapes[i].shape as RectangleShape2D).size = rects[i].size
		_wall_shapes[i].position = rects[i].get_center()
	# tiles already in the bed stay inside it (a resize, a wider or narrower board)
	for b: LoadTile in _bodies.get_children():
		b.position = Vector2(clampf(b.position.x, inner.position.x + tile_side * 0.6, inner.end.x - tile_side * 0.6), minf(b.position.y, inner.end.y - tile_side * 0.5))
		b.sleeping = false
	queue_redraw()
	_front.queue_redraw()


## The truck moved on screen (the window changed): the bodies live in the physics world's coordinates,
## so they are moved along with it.
func _follow() -> void:
	for b: LoadTile in _bodies.get_children():
		b.global_transform = b.global_transform # push where the node now is to the physics server


## The bed, in global coordinates (falling tiles steer into its width).
func bed_global() -> Rect2:
	return get_global_transform() * _inner()


## Where a falling tile drops in, in global y: the top of the bed's back wall, or just above the heap
## once the load rises over it (a tile never appears inside the heap).
func mouth_global_y() -> float:
	var y := _inner().position.y
	for b: LoadTile in _bodies.get_children():
		y = minf(y, b.position.y - tile_side * 1.1)
	return (get_global_transform() * Vector2(0, y)).y


# ---------- the load ----------

## A tile falling off the board reaches the bed at `global_pos` with `velocity` (pixels per second).
func add(global_pos: Vector2, velocity: Vector2, rot: float, spin: float, look: Dictionary, move: int) -> void:
	if center_x < 0.0 or driving:
		return
	var b := LoadTile.new()
	b.truck = self
	b.look = look.duplicate()
	b.look.layers = 1
	b.side = tile_side
	b.move = move
	b.mass = 1.0
	b.can_sleep = true
	var mat := PhysicsMaterial.new()
	mat.friction = 0.7
	mat.bounce = 0.12
	b.physics_material_override = mat
	b.linear_damp = 0.6
	b.angular_damp = 2.0
	b.contact_monitor = true # to hear it land
	b.max_contacts_reported = 1
	b.body_entered.connect(_on_hit.bind(b))
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2.ONE * tile_side * 0.92
	cs.shape = shape
	b.add_child(cs)
	_bodies.add_child(b)
	var local := get_global_transform().affine_inverse() * global_pos
	var inner := _inner()
	local.x = clampf(local.x, inner.position.x + tile_side * 0.6, inner.end.x - tile_side * 0.6)
	b.position = local
	b.rotation = rot
	b.linear_velocity = Vector2(clampf(velocity.x, -160.0, 160.0), clampf(velocity.y, 0.0, 700.0))
	b.angular_velocity = clampf(spin, -8.0, 8.0)
	while _bodies.get_child_count() > MAX_TILES:
		var old := _bodies.get_child(0)
		_bodies.remove_child(old)
		old.queue_free()


var _last_land := 0


## A tile lands in the bed (designer, 2026-12-08: loading it should be heard). Only its first knock; tiles
## of one strike landing together are spread a little so they do not stack into one loud hit.
func _on_hit(_other: Node, b: LoadTile) -> void:
	if b.down or driving:
		return
	b.down = true
	var now := Time.get_ticks_msec()
	if now - _last_land < 45:
		return
	_last_land = now
	landed.emit(randf_range(0.92, 1.08))


## Undo: the tiles of moves after `moves` leave the bed (they are back on the board).
func trim(moves: int) -> void:
	for b: LoadTile in _bodies.get_children():
		if b.move > moves:
			_take_out(b)


## A new board or a restart: an empty bed, the truck parked (unless it is just driving in).
func clear() -> void:
	for b in _bodies.get_children():
		_bodies.remove_child(b)
		b.queue_free()
	if not _arriving:
		_park()


func _park() -> void:
	if _tw:
		_tw.kill()
	driving = false
	_arriving = false
	_rumble_t = -1.0
	_drive_t = -1.0
	bob = 0.0
	_set_drive(0.0)


## Every tile in the bed lies still.
func is_settled() -> bool:
	for b: LoadTile in _bodies.get_children():
		if not b.sleeping and b.linear_velocity.length() > 12.0:
			return false
	return true


func count() -> int:
	var n := 0
	for b: LoadTile in _bodies.get_children():
		if b.fade >= 1.0:
			n += 1
	return n


func _take_out(b: LoadTile) -> void:
	if b.fade < 1.0:
		return
	b.fade = 0.99
	b.freeze = true
	b.collision_layer = 0
	var tw := b.create_tween()
	tw.tween_method(func(v: float):
		b.fade = v
		b.queue_redraw(), 0.99, 0.0, 0.15)
	tw.finished.connect(b.queue_free)


# ---------- driving ----------

## The board is cleared: the engine turns over, then the truck drives off the right of the screen with
## its load. Returns how long that takes.
func depart() -> float:
	driving = true
	for b: LoadTile in _bodies.get_children():
		# the load stays loose (designer, 2026-12-08): it rattles with the engine and slides back as the
		# truck pulls away, carried only by the bed's floor and walls
		b.can_sleep = false
		b.sleeping = false
	_rumble_t = 0.0
	_far = get_viewport_rect().size.x - (get_global_transform() * Vector2(_left(), 0)).x + 40.0
	_tw = create_tween()
	_tw.tween_interval(RUMBLE)
	_tw.tween_callback(func(): _drive_t = 0.0)
	_tw.tween_method(_set_drive, 0.0, _far, DRIVE).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	return RUMBLE + DRIVE


## An empty truck drives in from the left and parks under the board.
func arrive() -> float:
	clear()
	driving = true
	_arriving = true
	_rumble_t = 0.0
	var right := (get_global_transform() * Vector2(_left() + _bed_w() + 12.0 + _cab_w(), 0)).x
	_tw = create_tween()
	_tw.tween_method(_set_drive, -right - 40.0, 0.0, ARRIVE).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_tw.finished.connect(_park)
	return ARRIVE


func _set_drive(x: float) -> void:
	drive = x
	queue_redraw()
	_front.queue_redraw()


## The load is loose (designer, 2026-12-08): the engine rattles it, and as the truck pulls away the tiles
## lag behind (inertia), slide back and knock against the back of the bed. In the bed's frame that is a
## push backwards as strong as the truck's acceleration.
func _physics_process(delta: float) -> void:
	if _rumble_t < 0.0 or _arriving:
		return
	var push := 0.0
	if _drive_t >= 0.0:
		_drive_t += delta
		if _drive_t < DRIVE:
			push = 2.0 * _far / (DRIVE * DRIVE) # the ease-in drive: x = far (t/D)^2
	for b: LoadTile in _bodies.get_children():
		if push > 0.0:
			b.apply_central_force(Vector2(-push * b.mass, 0.0))
		if randf() < (0.12 if _drive_t < 0.0 else 0.05): # a knock from the engine or the road
			b.apply_central_impulse(Vector2(randf_range(-6.0, 6.0), -randf_range(20.0, 75.0)) * b.mass)
			b.apply_torque_impulse(randf_range(-1.0, 1.0) * 300.0)


func _process(delta: float) -> void:
	if _rumble_t < 0.0:
		return
	_rumble_t += delta
	bob = sin(_rumble_t * 55.0) * 1.2 + sin(_rumble_t * 23.0) * 0.6 # an engine idling, a little uneven
	_set_drive(drive)


# ---------- drawing ----------

## The back of the bed: its inside wall, behind the tiles.
func _draw() -> void:
	if center_x < 0.0:
		return
	draw_set_transform(Vector2(drive, bob))
	var inner := _inner()
	var back := Rect2(inner.position - Vector2(6.0, 0.0), inner.size + Vector2(12.0, 0.0))
	Tiles.fill(self, Tiles.rounded(back, 5.0), WOOD_IN)
	var y := back.position.y + tile_side * 0.35
	while y < back.end.y - 3.0: # boards of the back wall
		draw_line(Vector2(back.position.x + 3.0, y), Vector2(back.end.x - 3.0, y), Color(0, 0, 0, 0.13), 1.5, true)
		y += tile_side * 0.35
	draw_set_transform_matrix(Transform2D.IDENTITY)


## The front: the bed's side panel over the lower part of the load, the chassis, the cab and the wheels.
func _draw_front(ci: Control) -> void:
	if center_x < 0.0:
		return
	ci.draw_set_transform(Vector2(drive, bob))
	var inner := _inner()
	var left := _left()
	var bed_bottom := _bed_bottom()
	var total := _bed_w() + 12.0 + _cab_w()
	var r := _wheel_r()
	var wheel_y := HEIGHT - 6.0 - r
	# shadow on the floor (it stays on the ground: no bob)
	ci.draw_set_transform(Vector2(drive, 0))
	Tiles.fill(ci, Tiles.rounded(Rect2(Vector2(left + 4.0, HEIGHT - 9.0), Vector2(total - 8.0, 6.0)), 3.0), Color(Tiles.SHADOW, 0.16))
	ci.draw_set_transform(Vector2(drive, bob))
	# chassis
	var chassis := Rect2(Vector2(left - 2.0, bed_bottom - 2.0), Vector2(total + 4.0, 10.0))
	Tiles.fill(ci, Tiles.rounded(chassis, 4.0), WOOD_DARK)
	# the dump body's side: tall enough to hide most of the bottom row, its rear corner cut away, upright
	# ribs, a rail along the top and a lip reaching forward over the cab
	var top := inner.end.y - tile_side * 0.78
	var right := left + _bed_w() + 12.0
	var bottom := bed_bottom + 4.0
	var cut := minf(tile_side * 0.45, bottom - inner.end.y + 6.0) # the cut stays below the load
	var side_pts := PackedVector2Array([Vector2(left, top), Vector2(right, top), Vector2(right, bottom),
		Vector2(left + cut, bottom), Vector2(left, bottom - cut)])
	var side_r := Rect2(Vector2(left, top), Vector2(right - left, bottom - top))
	Tiles.gradient(ci, side_pts, side_r, WOOD.lightened(0.1), WOOD.darkened(0.06))
	_grain(ci, side_r.grow_individual(-cut * 0.5, 0, 0, 0))
	var rib_n := maxi(2, int(_bed_w() / (tile_side * 1.4)))
	for i in range(1, rib_n):
		var x := left + (right - left) * i / rib_n
		ci.draw_line(Vector2(x, top + 4.0), Vector2(x, bottom - 1.0), Color(WOOD_DARK, 0.55), 3.0, true)
		ci.draw_line(Vector2(x + 2.0, top + 4.0), Vector2(x + 2.0, bottom - 1.0), Color(1, 1, 1, 0.18), 1.0, true)
	var closed := side_pts.duplicate()
	closed.append(side_pts[0])
	ci.draw_polyline(closed, Color(WOOD_DARK, 0.7), 1.0, true)
	# the headboard: the bed's front wall stands up to the cab's roof and leans over it a little
	var roof := inner.end.y - tile_side * 1.55
	var head := PackedVector2Array([Vector2(right - 9.0, top), Vector2(right - 9.0, roof - 2.0), Vector2(right + 8.0, roof - 5.0),
		Vector2(right + 8.0, roof + 1.0), Vector2(right, roof + 3.0), Vector2(right, top)])
	Tiles.fill(ci, head, WOOD_DARK.lightened(0.12))
	var rail := Rect2(Vector2(left - 2.0, top - 4.0), Vector2(right - left + 2.0, 7.0))
	Tiles.fill(ci, Tiles.rounded(rail, 3.0), WOOD_DARK)
	ci.draw_line(rail.position + Vector2(3.0, 2.0), Vector2(rail.end.x - 3.0, rail.position.y + 2.0), Color(1, 1, 1, 0.3), 1.5, true)
	# the cab
	var cab := Rect2(Vector2(left + _bed_w() + 12.0, inner.end.y - tile_side * 1.55), Vector2(_cab_w(), bed_bottom + 4.0 - (inner.end.y - tile_side * 1.55)))
	var cab_pts := _cab_shape(cab)
	Tiles.gradient(ci, cab_pts, cab, WOOD.lightened(0.14), WOOD.darkened(0.04))
	_grain(ci, Rect2(cab.position + Vector2(0, cab.size.y * 0.55), Vector2(cab.size.x, cab.size.y * 0.45)))
	var win := Rect2(cab.position + Vector2(cab.size.x * 0.2, cab.size.y * 0.14), Vector2(cab.size.x * 0.58, cab.size.y * 0.34))
	Tiles.fill(ci, _cab_shape(win), GLASS)
	ci.draw_line(win.position + Vector2(win.size.x * 0.25, win.size.y * 0.8), win.position + Vector2(win.size.x * 0.55, win.size.y * 0.2), Color(1, 1, 1, 0.8), 2.0, true)
	var outline := cab_pts.duplicate()
	outline.append(cab_pts[0])
	ci.draw_polyline(outline, Color(WOOD_DARK, 0.6), 1.0, true)
	# a little headlight
	ci.draw_circle(Vector2(cab.end.x - 3.0, cab.end.y - cab.size.y * 0.3), 3.0, GLASS)
	# wheels: two under the bed, one under the cab; they roll as the truck drives
	for wx in [left + _bed_w() * 0.22, left + _bed_w() * 0.72, cab.position.x + cab.size.x * 0.52]:
		_wheel(ci, Vector2(wx, wheel_y - bob), r)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## A cab: square at the back, its front top corner rounded well over.
func _cab_shape(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array([r.position, Vector2(r.end.x - r.size.x * 0.4, r.position.y)])
	var c := Vector2(r.end.x - r.size.x * 0.4, r.position.y + r.size.x * 0.4)
	for i in range(1, 7):
		var ang := -PI * 0.5 + PI * 0.5 * i / 6.0
		pts.append(c + Vector2(cos(ang), sin(ang)) * r.size.x * 0.4)
	pts.append(r.end)
	pts.append(Vector2(r.position.x, r.end.y))
	return pts


func _grain(ci: Control, r: Rect2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var y := r.position.y + 6.0
	while y < r.end.y - 3.0:
		var x0 := r.position.x + 6.0 + rng.randf() * 20.0
		var x1 := r.end.x - 6.0 - rng.randf() * 20.0
		ci.draw_line(Vector2(x0, y), Vector2(x1, y + (rng.randf() - 0.5) * 1.5), Color(WOOD_DARK, 0.28), 1.0, true)
		y += 5.0 + rng.randf() * 4.0


func _wheel(ci: Control, c: Vector2, r: float) -> void:
	ci.draw_circle(c, r, WHEEL)
	ci.draw_circle(c, r * 0.45, HUB)
	var ang := drive / r # it rolls
	for k in 3:
		var d := Vector2.from_angle(ang + TAU * k / 3.0)
		ci.draw_line(c + d * r * 0.5, c + d * r * 0.85, Color(HUB, 0.35), 1.5, true)
	ci.draw_circle(c, r * 0.14, WOOD_DARK)
