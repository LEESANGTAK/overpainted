extends Control
## Antique brass restorer's tool tray beside the canvas: holds masking tape and
## the porcelain palette dish. Supports click-to-arm and drag-and-drop (mouse & touch).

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

var _tape_tex: Texture2D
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
	_tape_tex = load("res://assets/textures/tape_strip_albedo.png")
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
	# Drop shadow onto twilight wall + antique brass outer rim
	draw_style_box(_round_style(Color("#5a4a2d"), Color("#9e8455"), 2, 10, 14), full)
	# Outer dark rim hairline
	draw_style_box(_round_style(Color(0, 0, 0, 0), Color(0.08, 0.06, 0.03, 0.72), 1, 10), full)

	# Recessed bronze-walnut bed
	var bed := full.grow(-6.0)
	draw_style_box(_round_style(Color("#473b25"), Color("#2c2315"), 2, 7), bed)
	# Top highlight bevel inside brass rim
	draw_line(bed.position + Vector2(6, 1), Vector2(bed.end.x - 6, bed.position.y + 1), Color(0.88, 0.74, 0.48, 0.22), 1.0, true)
	# Subtle bottom recess shadow
	draw_line(Vector2(bed.position.x + 6, bed.end.y - 1), bed.end - Vector2(6, 1), Color(0, 0, 0, 0.35), 1.0, true)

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
				draw_circle(c, span * (0.46 - float(k) * 0.06), Color(0.95, 0.80, 0.48, 0.09))
			draw_arc(c, span * 0.43, 0, TAU, 36, Color(0.92, 0.78, 0.48, 0.72), 1.6, true)
		elif is_hover:
			draw_circle(c, span * 0.42, Color(0.96, 0.86, 0.62, 0.09))

		var alpha := 0.16 if (is_used or is_lifted) else 1.0
		var scale_mul := 1.08 if is_armed else (1.03 if is_hover else 1.0)

		if sl.kind == "tape":
			_draw_tape_piece(c, span * 0.78 * scale_mul, alpha, not is_used and not is_lifted)
		else:
			_draw_palette_dish(c, span * 0.36 * scale_mul, alpha, not is_used and not is_lifted)


func _draw_tape_piece(center: Vector2, len_px: float, alpha: float, cast_shadow: bool) -> void:
	var w_px := len_px * 0.27
	for rot in [PI * 0.25, -PI * 0.25]:
		if cast_shadow:
			draw_set_transform(center + Vector2(0, 3.0), rot, Vector2.ONE)
			draw_rect(Rect2(-len_px * 0.46, -w_px * 0.42, len_px * 0.92, w_px * 0.84), Color(0.05, 0.03, 0.02, 0.28))
		draw_set_transform(center, rot, Vector2.ONE)
		if _tape_tex != null:
			draw_texture_rect(_tape_tex, Rect2(-len_px * 0.5, -w_px * 0.5, len_px, w_px), false, Color(0.95, 0.90, 0.78, alpha))
		else:
			draw_rect(Rect2(-len_px * 0.5, -w_px * 0.4, len_px, w_px * 0.8), Color(0.95, 0.90, 0.78, alpha))
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_palette_dish(center: Vector2, rad: float, alpha: float, cast_shadow: bool) -> void:
	if cast_shadow:
		for i in 3:
			draw_circle(center + Vector2(0, 3.5 + float(i) * 1.2), rad * (1.04 - float(i) * 0.05), Color(0.04, 0.03, 0.02, 0.14))
	# Outer porcelain rim
	draw_circle(center, rad, Color(0.88, 0.85, 0.79, alpha))
	# Rim top-left bevel light
	draw_arc(center, rad * 0.96, PI * 0.85, PI * 1.85, 24, Color(0.99, 0.98, 0.95, 0.75 * alpha), 1.8, true)
	# Recessed porcelain well
	draw_circle(center, rad * 0.74, Color(0.76, 0.73, 0.67, alpha))
	draw_circle(center + Vector2(rad * 0.05, rad * 0.05), rad * 0.68, Color(0.93, 0.91, 0.86, alpha))
	# Inner bowl rim shadow & glossy specular highlight
	draw_arc(center, rad * 0.74, PI * 0.9, PI * 1.9, 24, Color(0.45, 0.42, 0.37, 0.45 * alpha), 1.4, true)
	draw_arc(center, rad * 0.56, PI * 1.05, PI * 1.55, 16, Color(1.0, 1.0, 1.0, 0.72 * alpha), 2.2, true)
