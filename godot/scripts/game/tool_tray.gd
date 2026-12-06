extends Control
## The tool tray beside the board: stones to set down (the tape rule) and blank tiles (the palette).
## Supports click-to-arm and drag-and-drop (mouse & touch).

const Tiles := preload("res://scripts/game/tile_art.gd")

signal tool_toggled(kind: String)
signal drag_started(kind: String, global_pos: Vector2, is_touch: bool)
signal drag_moved(kind: String, global_pos: Vector2, is_touch: bool)
signal drag_ended(kind: String, global_pos: Vector2, is_touch: bool, cancelled: bool)

var tape_total := 0
var tape_left := 0
var palette_total := 0
var palette_left := 0
var armed := ""
var dragging := ""
var interactive := true

var _slots: Array[Dictionary] = []
var _hover_idx := -1
var _down_idx := -1
var _down_pos := Vector2.ZERO
var _down_touch := false
var _touch_id := -1
var _is_dragging := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(_rebuild_slots)


func set_state(t_tot: int, t_left: int, p_tot: int, p_left: int, armed_kind: String, can_interact: bool) -> void:
	tape_total = t_tot
	tape_left = t_left
	palette_total = p_tot
	palette_left = p_left
	armed = armed_kind
	interactive = can_interact
	_rebuild_slots()
	queue_redraw()


func desired_size(cell: float) -> Vector2:
	var n := tape_total + palette_total
	if n <= 0:
		return Vector2.ZERO
	var w := clampf(cell * 1.18, 82.0, 118.0)
	var slot_h := clampf(cell * 0.98, 68.0, 98.0)
	var pad_y := clampf(cell * 0.18, 12.0, 18.0)
	var gap := clampf(cell * 0.10, 6.0, 12.0)
	var h := pad_y * 2.0 + float(n) * slot_h + float(maxi(0, n - 1)) * gap
	return Vector2(w, h)


func _rebuild_slots() -> void:
	_slots.clear()
	var n := tape_total + palette_total
	if n <= 0 or size.x < 10.0 or size.y < 10.0:
		return
	var pad_x := 8.0
	var pad_y := clampf(size.x * 0.12, 10.0, 16.0)
	var inner_h := maxf(10.0, size.y - pad_y * 2.0)
	var slot_h := inner_h / float(n)
	var idx := 0
	for i in tape_total:
		_slots.append({
			"kind": "tape",
			"index": i,
			"used": i >= tape_left,
			"rect": Rect2(pad_x, pad_y + float(idx) * slot_h, size.x - pad_x * 2.0, slot_h),
		})
		idx += 1
	for i in palette_total:
		_slots.append({
			"kind": "palette",
			"index": i,
			"used": i >= palette_left,
			"rect": Rect2(pad_x, pad_y + float(idx) * slot_h, size.x - pad_x * 2.0, slot_h),
		})
		idx += 1


func _slot_at(pos: Vector2) -> int:
	for i in _slots.size():
		if (_slots[i].rect as Rect2).has_point(pos):
			return i
	return -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and not _is_dragging:
		if _hover_idx != -1:
			_hover_idx = -1
			queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if _slots.is_empty():
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if not interactive:
				return
			var idx := _slot_at(event.position)
			if idx >= 0 and not _slots[idx].used:
				_down_idx = idx
				_down_pos = event.position
				_down_touch = true
				_touch_id = event.index
				_is_dragging = false
				_hover_idx = idx
				queue_redraw()
		elif _down_idx >= 0 and _down_touch and event.index == _touch_id:
			var kind: String = _slots[_down_idx].kind
			var was_drag := _is_dragging
			var gpos: Vector2 = get_global_transform_with_canvas() * event.position
			_reset_press()
			if was_drag:
				drag_ended.emit(kind, gpos, true, false)
			elif interactive:
				tool_toggled.emit(kind)
		accept_event()
	elif event is InputEventScreenDrag:
		if _down_idx >= 0 and _down_touch and event.index == _touch_id:
			var kind: String = _slots[_down_idx].kind
			var gpos: Vector2 = get_global_transform_with_canvas() * event.position
			if not _is_dragging and event.position.distance_to(_down_pos) > 6.0:
				_is_dragging = true
				dragging = kind
				queue_redraw()
				drag_started.emit(kind, gpos, true)
			elif _is_dragging:
				drag_moved.emit(kind, gpos, true)
		accept_event()
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event()
	elif event is InputEventMouseMotion:
		if _down_idx >= 0 and not _down_touch:
			var kind: String = _slots[_down_idx].kind
			var gpos: Vector2 = get_global_transform_with_canvas() * event.position
			if not _is_dragging and event.position.distance_to(_down_pos) > 6.0:
				_is_dragging = true
				dragging = kind
				queue_redraw()
				drag_started.emit(kind, gpos, false)
			elif _is_dragging:
				drag_moved.emit(kind, gpos, false)
		else:
			var h := _slot_at(event.position)
			if h >= 0 and _slots[h].used:
				h = -1
			if h != _hover_idx:
				_hover_idx = h
				queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if not interactive:
				return
			var idx := _slot_at(event.position)
			if idx >= 0 and not _slots[idx].used:
				_down_idx = idx
				_down_pos = event.position
				_down_touch = false
				_is_dragging = false
				queue_redraw()
		elif _down_idx >= 0 and not _down_touch:
			var kind: String = _slots[_down_idx].kind
			var was_drag := _is_dragging
			var gpos: Vector2 = get_global_transform_with_canvas() * event.position
			_reset_press()
			if was_drag:
				drag_ended.emit(kind, gpos, false, false)
			elif interactive:
				tool_toggled.emit(kind)
		accept_event()


func _reset_press() -> void:
	_down_idx = -1
	_touch_id = -1
	_is_dragging = false
	dragging = ""
	queue_redraw()


static func _round_style(bg: Color, border: Color, bw: int, radius: int, shadow := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	if shadow > 0:
		s.shadow_color = Color(0, 0, 0, 0.45)
		s.shadow_size = shadow
		s.shadow_offset = Vector2(0, 5)
	return s


func _draw() -> void:
	if size.x < 10.0 or size.y < 10.0 or _slots.is_empty():
		return

	var full := Rect2(Vector2.ZERO, size)
	# the tray: a strip of the same grout and floor as the board
	Tiles.fill(self, Tiles.rounded(Rect2(full.position + Vector2(0, 4), full.size), 12.0), Color(Tiles.SHADOW, 0.12))
	Tiles.fill(self, Tiles.rounded(full, 12.0), Tiles.GROUT)
	Tiles.fill(self, Tiles.rounded(full.grow(-6.0), 8.0), Tiles.BISQUE)

	for i in _slots.size():
		var sl: Dictionary = _slots[i]
		var r: Rect2 = sl.rect
		var kind: String = sl.kind
		var c := r.get_center()
		var span := minf(r.size.x, r.size.y)
		var is_used: bool = sl.used
		var is_lifted: bool = (not is_used) and dragging == kind and _down_idx == i
		var is_armed: bool = (not is_used) and armed == kind and not is_lifted
		var is_hover: bool = (not is_used) and _hover_idx == i and interactive

		if is_armed:
			for k in 4:
				draw_circle(c, span * (0.46 - float(k) * 0.06), Color(0.24, 0.16, 0.12, 0.06))
			draw_arc(c, span * 0.43, 0, TAU, 36, Color(0.24, 0.16, 0.12, 0.6), 1.6, true)
		elif is_hover:
			draw_circle(c, span * 0.42, Color(1, 1, 1, 0.45))

		var alpha := 0.16 if (is_used or is_lifted) else 1.0
		var scale_mul := 1.08 if is_armed else (1.03 if is_hover else 1.0)

		if sl.kind == "tape":
			_draw_tape_piece(c, span * 0.78 * scale_mul, alpha, not is_used and not is_lifted)
		else:
			_draw_palette_dish(c, span * 0.36 * scale_mul, alpha, not is_used and not is_lifted)


## A stone the player can set down (the tape rule: it blocks the light).
func _draw_tape_piece(center: Vector2, len_px: float, alpha: float, _cast_shadow: bool) -> void:
	var side := len_px * 0.8
	Tiles.draw_stone(self, Rect2(center - Vector2.ONE * side * 0.5, Vector2.ONE * side), true, alpha)


## A blank white tile: the palette sets a new tile down, glazed from the two colours it takes.
func _draw_palette_dish(center: Vector2, rad: float, alpha: float, _cast_shadow: bool) -> void:
	var side := rad * 2.2
	var lk := Tiles.look(Color("#f4efe6"), Color("#f4efe6"), null, 1)
	Tiles.draw_tile(self, Rect2(center - Vector2.ONE * side * 0.5, Vector2.ONE * side), lk, 0.0, 1.0, alpha)
