extends Control
## The tool tray beside the board: boulders to set down (the tape rule) and empty stones (the palette).
## Supports click-to-arm and drag-and-drop (mouse & touch).
##
## Pixel art (2026-12-13): laid out in art pixels and drawn at the play screen's whole-number scale
## (soul_view.gd sets `scale`): a slate strip of slots; a boulder is the rock the board shows where one
## was set down, the palette an empty (pale) soulstone. Armed: a gold ring and the piece lifted a pixel;
## used or lifted away: an empty slot.

const Kit := preload("res://scripts/ui/pixel_kit.gd")
const Prompt := preload("res://scripts/ui/prompt.gd")

const SLOT := 20   ## a slot, art pixels
const PAD := 3
const GAP := 2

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
	var g := Prompt.new("tool") # X / T, over the tray
	add_child(g)
	g.pin(Vector2(PAD + SLOT / 2.0, -6), Prompt.Align.CENTER)


func set_state(t_tot: int, t_left: int, p_tot: int, p_left: int, armed_kind: String, can_interact: bool) -> void:
	tape_total = t_tot
	tape_left = t_left
	palette_total = p_tot
	palette_left = p_left
	armed = armed_kind
	interactive = can_interact
	_rebuild_slots()
	queue_redraw()


## The tray's size in art pixels (0 with no tools).
func desired_size() -> Vector2:
	var n := tape_total + palette_total
	if n <= 0:
		return Vector2.ZERO
	return Vector2(SLOT + PAD * 2, PAD * 2 + n * SLOT + (n - 1) * GAP)


func _rebuild_slots() -> void:
	_slots.clear()
	var idx := 0
	for kind in ["tape", "palette"]:
		var total := tape_total if kind == "tape" else palette_total
		var left := tape_left if kind == "tape" else palette_left
		for i in total:
			_slots.append({
				"kind": kind,
				"index": i,
				"used": i >= left,
				"rect": Rect2(PAD, PAD + idx * (SLOT + GAP), SLOT, SLOT),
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
			if not _is_dragging and event.position.distance_to(_down_pos) > 1.5:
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
			if not _is_dragging and event.position.distance_to(_down_pos) > 1.5:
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


func _draw() -> void:
	if _slots.is_empty():
		return
	draw_style_box(_style("panel"), Rect2(Vector2.ZERO, size))
	for i in _slots.size():
		var sl: Dictionary = _slots[i]
		var r: Rect2 = sl.rect
		var kind: String = sl.kind
		var is_used: bool = sl.used
		var is_lifted: bool = (not is_used) and dragging == kind and _down_idx == i
		var is_armed: bool = (not is_used) and armed == kind and not is_lifted
		var is_hover: bool = (not is_used) and _hover_idx == i and interactive
		draw_style_box(_style("hot" if is_hover or is_armed else "slot"), r)
		if is_used or is_lifted:
			continue # an empty slot
		var tex := Kit.sprite("rock") if kind == "tape" else Kit.stone_icon([Kit.PALE], false)
		var at := (r.get_center() - tex.get_size() / 2.0).floor() + Vector2(0, -1 if is_armed or is_hover else 0)
		draw_texture(tex, at)
		if is_armed:
			draw_style_box(Kit.ring(), r)
		if not interactive:
			draw_texture_rect(Kit.shade_tile(8), r.grow(-1), true)


## The tray's boxes, kept (a style box drawn in _draw must outlive the call).
static var _styles := {}
static func _style(k: String) -> StyleBox:
	if not _styles.has(k):
		match k:
			"panel": _styles[k] = Kit.bevel(Color("#1f2029"), Color("#3a3d4e"), Color("#15161d"))
			"slot": _styles[k] = Kit.bevel(Kit.SLATE_LO, Color("#15161d"), Color("#2b2d3a"))
			"hot": _styles[k] = Kit.bevel(Color("#2b2d3a"), Color("#1d1e28"), Kit.SLATE_HI)
	return _styles[k]
