extends Control
## The list of boards (pixel art, 2026-12-13): each chapter is a small diamond of stone slabs in the night
## clearing, one slab a board. A board not yet cleared holds its soulstone (the colour of its first stone);
## a cleared one is an empty slab where the spirit's light lingers; a locked extra is a boulder. Focus is
## the gold outline of the play screen's cursor; the line at the bottom names the board in focus. No chapter
## or level names on the map (designer, 2026-12-10), only numbers.
## The chapters run left to right: drag anywhere (a flick glides on), the wheel, or the D-pad and arrows.

signal level_chosen(index: int)
signal back_requested   ## to the title menu (the ◀ button, Esc / Menu)

const Strings := preload("res://scripts/ui/strings.gd")
const LevelData := preload("res://scripts/game/level_data.gd")
const Rules := preload("res://scripts/core/rules.gd")
const Kit := preload("res://scripts/ui/pixel_kit.gd")
const PixelStage := preload("res://scripts/ui/pixel_stage.gd")
const Controls := preload("res://scripts/input/controls.gd")

const WHEEL_STEP := 18.0   ## art pixels the chapters move per wheel notch
const DRAG_START := 10.0   ## screen pixels the pointer moves before a press becomes a drag (less is a tap)
const FRICTION := 4.0      ## how fast a flick slows down (per second, exponential)
const HW_ART := 14.0       ## a slab's half width and half height (ChapterMap.HW / HH)
const HH_ART := 7.0
const FLING_MIN := 6.0     ## art pixels per second below which the glide stops

var data: LevelData
var save

var _stage: PixelStage
var _row: HBoxContainer      ## the chapters, left to right
var _scroll: ScrollContainer
var _rec: Label
var _info: Label
var _back: Button
var _buttons := {}   ## level index -> LevelSlab
var _stick := Vector2i.ZERO   ## the lane the stick holds (it moves the focus here, along the lanes)
var _stick_at := 0.0
var _maps := []      ## per chapter: [columns, its slabs in order] (for the pad's focus moves)
var rec_on := false  ## a playtest build that is recording (shows the REC mark)

var _press := false
var _dragging := false
var _press_at := Vector2.ZERO
var _pos := Vector2.ZERO      ## the scroll position as floats, art pixels
var _vel := Vector2.ZERO      ## art pixels per second the chapters are moving
var _last_move_ms := 0


## One chapter: a plate with its number and progress, over a diamond of slabs (its levels, row by row).
class ChapterMap extends Control:
	const HW := 14
	const HH := 7
	const PLATE := 14       ## the plate's height
	const OVER := 12        ## room over the top slab for its stone
	var columns := 3
	var number := ""
	var count := ""
	var complete := false
	var _rows := 1

	func setup(n: int) -> void:
		columns = 3 if n <= 6 else 4 # (as the ceramic wall: two rows mostly, three at most)
		_rows = ceili(float(n) / columns)
		# (one height for every chapter, so the plates line up: room for the widest diamond, 4 + 3)
		custom_minimum_size = Vector2((columns + _rows) * HW + 8, PLATE + OVER + 7 * HH + 10)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_PASS

	## The middle of the top face of the k-th slab, in this control.
	func cell_center(k: int) -> Vector2i:
		var u := k % columns
		var v := k / columns
		var ox := 4 + _rows * HW
		var oy := PLATE + OVER
		return Vector2i(ox + (u - v) * HW, oy + (u + v + 1) * HH)

	func _draw() -> void:
		var f: Font = Kit.FONT_SMALL
		var text := "%s  %s" % [number, count]
		var w := int(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.SIZE_SMALL).x) + 12
		var r := Rect2(Vector2(roundi((size.x - w) / 2.0), 0), Vector2(w, 13))
		draw_style_box(Kit.plate(), r)
		draw_string(f, Vector2(r.position.x + 6, 10), number, HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.SIZE_SMALL, Kit.GOLD)
		var nw := f.get_string_size(number + "  ", HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.SIZE_SMALL).x
		draw_string(f, Vector2(r.position.x + 6 + nw, 10), count, HORIZONTAL_ALIGNMENT_LEFT, -1, Kit.SIZE_SMALL, Kit.INK if complete else Kit.DIM)


## One board: a slab of the clearing, with its stone, its light, or a boulder.
class LevelSlab extends Button:
	const ANCHOR := Vector2(14, 19)   ## the middle of the slab's top face, in the button
	var cleared := false
	var locked := false
	var col := 0            ## the spirit of the board's first stone
	var info := ""          ## the line at the bottom when this board is in focus

	func _init() -> void:
		custom_minimum_size = Vector2(28, 29)
		size = custom_minimum_size
		focus_mode = Control.FOCUS_ALL
		flat = true
		clip_text = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty)
		add_theme_font_size_override("font_size", 1) # the text is for tests and screen readers only
		for ck in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color", "font_hover_pressed_color"]:
			add_theme_color_override(ck, Color(0, 0, 0, 0))
		for sig in [mouse_entered, mouse_exited, focus_entered, focus_exited]:
			sig.connect(queue_redraw)

	## A press counts on the slab's top face or on the stone standing on it, not on the corners of the rect.
	func _has_point(p: Vector2) -> bool:
		if not Rect2(Vector2.ZERO, size).has_point(p):
			return false
		var d := p - ANCHOR
		if d.y < -HH_FACE:
			return absf(d.x) <= 6.0 and d.y >= -STONE_H and not cleared # the stone standing on it
		return absf(d.x) / 14.0 + absf(d.y) / 7.0 <= 1.1

	const HH_FACE := 7.0
	const STONE_H := 13.0

	func _draw() -> void:
		var hot := (is_hovered() or has_focus()) and not locked
		var a := Vector2i(ANCHOR)
		draw_texture(Kit.sprite("slab"), Vector2(a.x - 13, a.y - 7))
		if cleared:
			draw_texture(Kit.glow_icon(col), Vector2(a.x - 14, a.y - 7))
		if locked:
			var rock := Kit.sprite("rock")
			draw_texture(rock, Vector2(a.x - (rock.get_width() >> 1), a.y + 3 - rock.get_height()))
		elif not cleared:
			draw_texture(Kit.stone_icon([col]), Vector2(a.x, a.y - (1 if hot else 0)) - Vector2(Kit.ICON_ANCHOR))
		if hot:
			draw_texture(Kit.diamond_ring(), Vector2(a.x - 14, a.y - 7))
		if cleared and hot:
			draw_texture(Kit.icon(Kit.ICON_CHECK, Kit.GOLD), Vector2(a.x - 5, a.y - 18))


func setup(level_data: LevelData, save_data) -> void:
	data = level_data
	save = save_data
	_build()


## Rebuild the chapters (after a clear or a language change) and put focus on `focus_index`
## (-1: the first level not yet cleared; -2: no focus, the list is not on screen).
func refresh(focus_index := -1) -> void:
	for child in _row.get_children():
		_row.remove_child(child) # at once: old chapters must not count in the scroll length
		child.queue_free()
	_buttons.clear()
	var maps := [] # per chapter: [columns, its slabs in order]
	_rec.visible = save.tester != "" and rec_on
	_rec.text = "%s · %s" % [Strings.t("rec"), save.tester]
	_back.tooltip_text = Strings.t("to_menu")
	_info.text = ""
	for ch in data.chapters:
		var mains := data.mains_of(ch)
		var done := mains.filter(func(d): return save.cleared(d.id)).size()
		var levels := []
		for i in data.levels.size():
			if data.levels[i].chapter == ch.id:
				levels.append(i)
		var m := ChapterMap.new()
		m.setup(levels.size())
		var slabs := []
		m.number = str(data.chapter_number(ch))
		m.count = "%d/%d" % [done, mains.size()]
		m.complete = done == mains.size()
		for k in levels.size():
			var b := _level_button(levels[k], data.levels[levels[k]])
			var c := m.cell_center(k)
			b.position = Vector2(c) - LevelSlab.ANCHOR
			m.add_child(b)
			slabs.append(b)
		_row.add_child(m)
		maps.append([m.columns, slabs])
	_link_focus(maps)
	if focus_index == -2:
		return # (not on screen: nothing to focus)
	var target: Button = _buttons.get(focus_index, _first_open_button())
	if target:
		_focus_later.call_deferred(target)


## D-pad / stick moves between slabs as the cursor does on the board, along the diamond's lanes:
## up = up-right, right = down-right, down = down-left, left = up-left (controls.gd). Off the top-right or
## bottom-right edge of a chapter goes on to the next chapter, off the other two back to the one before,
## onto its slab nearest in height; a gap in a short last row keeps the focus where it is. (Godot's own
## guess, by screen distance, jumped across chapters from the middle of a diamond.)
func _link_focus(maps: Array) -> void:
	_maps = maps
	for ci in maps.size():
		var cols: int = maps[ci][0]
		var slabs: Array = maps[ci][1]
		for k in slabs.size():
			var b: Button = slabs[k]
			var u := k % cols
			var v := k / cols
			var sides := [[SIDE_TOP, 0, -1], [SIDE_RIGHT, 1, 0], [SIDE_BOTTOM, 0, 1], [SIDE_LEFT, -1, 0]]
			for sd in sides:
				var nu: int = u + sd[1]
				var nv: int = v + sd[2]
				var target: Button = b
				var rows := ceili(float(slabs.size()) / cols)
				if nu >= 0 and nu < cols and nv >= 0 and nv < rows:
					if nv * cols + nu < slabs.size():
						target = slabs[nv * cols + nu]
				else:
					var to: int = ci + (1 if (sd[1] > 0 or sd[2] < 0) else -1)
					if to >= 0 and to < maps.size():
						target = _nearest_slab(maps[to], u + v, to > ci)
				b.set_focus_neighbor(sd[0], b.get_path_to(target))
			b.focus_next = b.get_path_to(slabs[k + 1] if k + 1 < slabs.size() else (maps[ci + 1][1][0] if ci + 1 < maps.size() else b))
			b.focus_previous = b.get_path_to(slabs[k - 1] if k > 0 else (maps[ci - 1][1].back() if ci > 0 else b))


## In a neighbouring chapter, the slab at about the same height (u + v), on the side facing us.
func _nearest_slab(map: Array, height: int, from_left: bool) -> Button:
	var cols: int = map[0]
	var slabs: Array = map[1]
	var xs := []
	for k in slabs.size():
		xs.append(k % cols - k / cols)
	var edge: int = xs.min() if from_left else xs.max()
	var best: Button = slabs[0]
	var best_score := INF
	for k in slabs.size():
		var score := absf((k % cols + k / cols) - height) * HH_ART + absf(xs[k] - edge) * HW_ART * 0.5
		if score < best_score:
			best_score = score
			best = slabs[k]
	return best


func _focus_later(b: Button) -> void:
	if is_instance_valid(b) and b.is_inside_tree():
		b.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	if event.is_action("menu") or event.is_action("ui_cancel"):
		get_viewport().set_input_as_handled()
		back_requested.emit()
	elif event.is_action("prev_level") or event.is_action("next_level"):
		# LB / RB: the first slab of the chapter before / after
		get_viewport().set_input_as_handled()
		var f := get_viewport().gui_get_focus_owner()
		var at := 0
		for ci in _maps.size():
			if _maps[ci][1].has(f):
				at = ci
		var to := clampi(at + (1 if event.is_action("next_level") else -1), 0, _maps.size() - 1)
		if not _maps.is_empty():
			_maps[to][1][0].grab_focus()


## Press and drag anywhere to slide the chapters; a tap still opens a level. Read in _input, before the
## slabs (buttons) see the events, so a drag that starts on a slab moves the chapters instead of opening it.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _scroll == null:
		return
	if event is InputEventJoypadMotion and (event.axis == JOY_AXIS_LEFT_X or event.axis == JOY_AXIS_LEFT_Y):
		get_viewport().set_input_as_handled() # (read in _process, along the lanes, not as ui_up / ui_right)
		return
	var k := _stage.art_scale() # (event positions here are in this screen's units)
	if k <= 0.0:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if _scroll.get_global_rect().has_point(event.position):
				_press = true
				_dragging = false
				_press_at = event.position
				_vel = Vector2.ZERO
				_pos = Vector2(_scroll.scroll_horizontal, _scroll.scroll_vertical)
		elif _press:
			_press = false
			if _dragging:
				_dragging = false # (the release still reaches the slab, which forgot its press: no level opens)
				if Time.get_ticks_msec() - _last_move_ms > 80:
					_vel = Vector2.ZERO # held still before letting go: no glide
	elif event is InputEventMouseMotion and _press:
		if not _dragging and event.position.distance_to(_press_at) >= DRAG_START:
			_dragging = true
			_cancel_tile_press()
		if _dragging:
			var by: Vector2 = -event.relative / k
			_slide(by)
			var now := Time.get_ticks_msec()
			var dt := maxf(0.004, (now - _last_move_ms) / 1000.0)
			_vel = _vel.lerp(by / dt, 0.4) if now - _last_move_ms < 100 else by / dt
			_last_move_ms = now
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_stick_step(delta)
	if _press or _vel.length() < FLING_MIN:
		return
	_slide(_vel * delta)
	_vel *= exp(-FRICTION * delta)
	if _vel.length() < FLING_MIN:
		_vel = Vector2.ZERO


## The left stick moves the focus one slab along a lane, again while held (as on the board).
func _stick_step(delta: float) -> void:
	_stick_at -= delta
	var d := Vector2i.ZERO
	for pad in Input.get_connected_joypads():
		var s := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		if s.length() > Controls.STICK_DEAD:
			d = Controls.stick_lane(s, _stick)
			break
	if d == Vector2i.ZERO or not is_visible_in_tree():
		_stick = Vector2i.ZERO
		return
	if d == _stick and _stick_at > 0.0:
		return
	_stick_at = Controls.REPEAT_DELAY if d != _stick else Controls.REPEAT_EVERY
	_stick = d
	var f := get_viewport().gui_get_focus_owner()
	if not (f is Button and _buttons.values().has(f)):
		return
	var side: int = {Vector2i(0, -1): SIDE_TOP, Vector2i(1, 0): SIDE_RIGHT, Vector2i(0, 1): SIDE_BOTTOM, Vector2i(-1, 0): SIDE_LEFT}[d]
	var to := f.get_node_or_null(f.get_focus_neighbor(side))
	if to is Control and to != f:
		to.grab_focus()


func _slide(by: Vector2) -> void:
	var h := _scroll.get_h_scroll_bar()
	_pos.x = clampf(_pos.x + by.x, 0.0, maxf(0.0, h.max_value - h.page))
	_scroll.scroll_horizontal = roundi(_pos.x)
	if by.x != 0.0 and (_pos.x <= 0.0 or _pos.x >= h.max_value - h.page):
		_vel.x = 0.0 # at an end


## The slab under the press must not open when the finger lifts after a drag: a disabled button forgets
## the press it was holding.
func _cancel_tile_press() -> void:
	for b: Button in _buttons.values():
		if b.is_pressed() or b.is_hovered():
			var was := b.disabled
			b.disabled = true
			b.disabled = was
			b.queue_redraw()


func _on_scroll_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		var step := 0.0
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN or event.button_index == MOUSE_BUTTON_WHEEL_RIGHT:
			step = WHEEL_STEP
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_LEFT:
			step = -WHEEL_STEP
		if step != 0.0:
			_vel = Vector2.ZERO
			_scroll.scroll_horizontal += int(step * (event.factor if event.factor > 0.0 else 1.0))
			_scroll.accept_event()


func _first_open_button() -> Button:
	for i in data.levels.size():
		if not save.cleared(data.levels[i].id) and not data.is_locked(data.levels[i], save):
			return _buttons.get(i)
	return _buttons.get(0)


func _level_button(i: int, def: Dictionary) -> Button:
	var b := LevelSlab.new()
	var locked := data.is_locked(def, save)
	var title := data.label_of(def)
	var cleared: bool = save.cleared(def.id)
	var meta: String
	if locked:
		meta = Strings.t("locked")
		var parent := data.index_of(String(def.get("parent", "")))
		if parent >= 0:
			meta = Strings.t("unlock_hint", {"name": data.label_of(data.levels[parent])})
	elif cleared:
		meta = Strings.t("cleared")
	else:
		meta = ""
	b.text = "%s\n%s" % [title, meta]
	b.info = title if meta == "" else "%s · %s" % [title, meta]
	b.tooltip_text = b.info
	b.cleared = cleared
	b.locked = locked
	var bd := Rules.parse_level(def)
	b.col = maxi(0, bd.under_color[0] if bd.init_hp[0] < 2 else bd.tile_color[0]) if bd != null and bd.n_tiles > 0 else 0
	b.disabled = locked
	b.pressed.connect(func(): level_chosen.emit(i))
	b.focus_entered.connect(func(): _info.text = b.info)
	b.mouse_entered.connect(func(): _info.text = b.info)
	_buttons[i] = b
	return b


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage = PixelStage.new()
	add_child(_stage)
	var f := _stage.frame

	_back = PixelStage.icon_button(Kit.ICON_BACK, func(): back_requested.emit())
	_back.focus_mode = Control.FOCUS_NONE
	_back.position = Vector2(6, 6)
	f.add_child(_back)
	_rec = PixelStage.label("", true, Kit.BAD)
	_rec.position = Vector2(170, 9)
	_rec.visible = false
	f.add_child(_rec)

	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(0, 24)
	_scroll.size = Vector2(Kit.FW, 112)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.gui_input.connect(_on_scroll_input)
	f.add_child(_scroll)
	var wall := MarginContainer.new()
	wall.add_theme_constant_override("margin_left", 14)
	wall.add_theme_constant_override("margin_right", 14)
	wall.custom_minimum_size.y = 112
	_scroll.add_child(wall)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 12)
	_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wall.add_child(_row)

	_info = PixelStage.label("", true, Kit.INK)
	_info.position = Vector2(0, 142)
	_info.size = Vector2(Kit.FW, 12)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	f.add_child(_info)
