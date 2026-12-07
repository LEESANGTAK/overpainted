extends Control
## The list of boards as a showroom wall (designer's pick 2026-12-07, mockups/levelselect ①): each chapter
## is a plywood sample board with a brass name plate, and each level a sample tile mounted on it. A solved
## level is a fired tile, its pattern glazed; an unsolved one is bisque with the pattern sketched in pencil;
## a locked extra is blank bisque. The boards run left to right; the wheel scrolls them sideways. Mouse,
## keyboard and gamepad focus navigation as before.

signal level_chosen(index: int)
signal back_requested   ## to the title menu (the ◀ button, Esc / Menu)

const Strings := preload("res://scripts/ui/strings.gd")
const LevelData := preload("res://scripts/game/level_data.gd")
const UiTheme := preload("res://scripts/ui/theme.gd")
const AtelierBg := preload("res://scripts/ui/atelier_bg.gd")
const Tiles := preload("res://scripts/game/tile_art.gd")
const Rules := preload("res://scripts/core/rules.gd")

const INK := UiTheme.INK
const MUTED := UiTheme.INK_DIM
const GOLD := UiTheme.GOLD
const FONT_REG := preload("res://fonts/ui_regular.tres")
const WHEEL_STEP := 90.0   ## pixels the wall moves per wheel notch
## Drag the wall anywhere with the mouse or a finger, as on a phone (designer, 2026-12-07: the thin scroll
## bar was awkward), and it glides on after a flick.
const DRAG_START := 10.0   ## pixels the pointer moves before a press becomes a drag (less is a tap)
const FRICTION := 4.0      ## how fast a flick slows down (per second, exponential)
const FLING_MIN := 30.0    ## pixels per second below which the glide stops

var data: LevelData
var save

var _row: HBoxContainer      ## the chapter boards, left to right
var _scroll: ScrollContainer
var _title_sub: Label
var _rec: Label
var _keys: Label
var _back: Button
var _buttons := {}   ## level index -> Button
var rec_on := false  ## a playtest build that is recording (shows the REC mark)

var _press := false           ## the left button / a finger is down on the wall
var _dragging := false        ## ...and has moved far enough to be a drag
var _press_at := Vector2.ZERO
var _pos := Vector2.ZERO      ## the scroll position as floats (the container keeps whole pixels)
var _vel := Vector2.ZERO      ## pixels per second the wall is moving
var _last_move_ms := 0


## One chapter: a plywood board with screws in its corners and a brass plate with the name and count.
class ChapterBoard extends MarginContainer:
	const PLATE_TOP := 16.0
	var title := ""
	var count := ""
	var complete := false

	func _init() -> void:
		add_theme_constant_override("margin_top", 70)
		for side in ["left", "right", "bottom"]:
			add_theme_constant_override("margin_" + side, 26)
		size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		Tiles.fill(self, Tiles.rounded(Rect2(r.position + Vector2(0, 12), r.size).grow(-4.0), 10.0), Color(0.35, 0.24, 0.14, 0.16))
		Tiles.fill(self, Tiles.rounded(Rect2(r.position + Vector2(0, 5), r.size), 7.0), Color(0.35, 0.24, 0.14, 0.18))
		var board := Tiles.rounded(r, 6.0)
		Tiles.gradient(self, board, r, Color("#e4cca6"), Color("#cdab7c"))
		# grain: faint, slightly wandering lines across the ply
		var x := 9.0
		var k := 0
		while x < size.x - 4.0:
			var lean := sin(k * 1.7) * 3.0
			draw_line(Vector2(x, 4.0), Vector2(x + lean, size.y - 4.0), Color(0.54, 0.37, 0.2, 0.09 + 0.05 * (k % 3)), 1.0, true)
			x += 17.0 + 13.0 * absf(sin(k * 2.3))
			k += 1
		var edge := board.duplicate()
		edge.append(board[0])
		draw_polyline(edge, Color(0.6, 0.43, 0.24, 0.45), 2.0, true)
		draw_line(Vector2(7, 1.5), Vector2(size.x - 7, 1.5), Color(1, 1, 1, 0.35), 1.0)
		for p in [Vector2(14, 14), Vector2(size.x - 14, 14), Vector2(14, size.y - 14), Vector2(size.x - 14, size.y - 14)]:
			draw_circle(p + Vector2(0, 1), 5.5, Color(0, 0, 0, 0.25))
			draw_circle(p, 5.0, Color("#a9a49c"))
			draw_circle(p - Vector2(1.2, 1.2), 3.0, Color("#e6e2dc"))
			draw_line(p - Vector2(3, -3), p + Vector2(3, -3), Color("#7d776f"), 1.2, true)
		# the brass plate
		var f_b: Font = UiTheme.FONT_BOLD
		var f_r: Font = FONT_REG
		var tw := f_b.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var cw := f_r.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var pw := tw + cw + 10.0 + 36.0
		var pr := Rect2(Vector2((size.x - pw) * 0.5, PLATE_TOP), Vector2(pw, 32.0))
		Tiles.fill(self, Tiles.rounded(Rect2(pr.position + Vector2(0, 2), pr.size), 3.0), Color(0, 0, 0, 0.25))
		var plate := Tiles.rounded(pr, 3.0)
		Tiles.gradient(self, plate, pr, Color("#ecdba3") if not complete else Color("#f3e3a8"), Color("#b6934c"))
		draw_line(pr.position + Vector2(4, 1), Vector2(pr.end.x - 4, pr.position.y + 1), Color(1, 1, 1, 0.55), 1.0)
		var base := pr.position.y + 22.0
		draw_string(f_b, Vector2(pr.position.x + 18.0, base), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color("#4a3716"))
		draw_string(f_r, Vector2(pr.position.x + 18.0 + tw + 10.0, base), count, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#4a3716", 0.75))


## One level: a sample tile with the level's pattern on its face, and a small label under it.
class BoardCard extends Button:
	const FACE := 120.0
	var level_title := ""
	var meta_text := ""
	var cleared := false
	var locked := false
	var is_extra := false
	var board: Rules.Board

	func _init() -> void:
		custom_minimum_size = Vector2(FACE, FACE + 30.0)
		focus_mode = Control.FOCUS_ALL
		flat = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty)
		var zero := Color(0, 0, 0, 0)
		for ck in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
			add_theme_color_override(ck, zero)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func _draw() -> void:
		if board == null:
			return
		var hot := (is_hovered() or has_focus()) and not locked
		var lift := -4.0 if hot else 0.0
		if is_pressed() and not locked:
			lift = -1.0
		var face := Rect2(Vector2((size.x - FACE) * 0.5, 4.0 + lift), Vector2.ONE * FACE)
		# the tile itself
		Tiles.fill(self, Tiles.rounded(Rect2(face.position + Vector2(1, 7 - lift), face.size).grow(-2.0), 10.0), Color(0.35, 0.24, 0.14, 0.28 if hot else 0.22))
		var body := Tiles.rounded(face, 9.0)
		if cleared:
			Tiles.gradient(self, body, face, Color("#fbf7f0"), Color("#e4d8c6"))
		else:
			Tiles.gradient(self, body, face, Color("#f0e7d8"), Color("#e2d5c1"))
		if has_focus() and not locked:
			var ring := Tiles.rounded(face.grow(4.0), 12.0)
			ring.append(ring[0])
			draw_polyline(ring, INK, 2.5, true)
		if not locked:
			_draw_pattern(face.grow(-11.0))
		if cleared: # the glaze catches the light
			var p := face.position
			draw_colored_polygon(PackedVector2Array([p + Vector2(7, 7), p + Vector2(50, 7), p + Vector2(7, 50)]), Color(1, 1, 1, 0.26))
		# the label
		var col := UiTheme.GOLD_BRIGHT if hot else (Color(MUTED, 0.6) if locked else Color("#4a3716"))
		var text := meta_text if locked else level_title
		var y := face.end.y + 22.0 - lift
		if cleared:
			var w := UiTheme.FONT_BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 18.0
			var x0 := (size.x - w) * 0.5
			draw_string(UiTheme.FONT_BOLD, Vector2(x0, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
			draw_string(FONT_REG, Vector2(x0 + w - 13.0, y), "✓", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#2f7a4f"))
		else:
			draw_string(UiTheme.FONT_BOLD if not locked else FONT_REG, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, 14 if not locked else 13, col)

	## The level's pattern: glazed tiles once solved, a pencil sketch before.
	func _draw_pattern(area: Rect2) -> void:
		var cell := floorf(minf(area.size.x / board.w, area.size.y / board.h))
		var span := Vector2(board.w, board.h) * cell
		var origin := (area.position + (area.size - span) * 0.5).floor()
		var pencil := Color(0.42, 0.36, 0.31, 0.5)
		for c in board.w * board.h:
			var r := Rect2(origin + Vector2(c % board.w, c / board.w) * cell, Vector2.ONE * cell)
			if cleared:
				Tiles.draw_cell(self, r, Tiles.BISQUE)
			else:
				draw_rect(r.grow(-0.5), Color(0.42, 0.36, 0.31, 0.12), false, 1.0)
		for c in board.w * board.h:
			var r := Rect2(origin + Vector2(c % board.w, c / board.w) * cell, Vector2.ONE * cell)
			if board.blocked[c]:
				if cleared:
					Tiles.draw_stone(self, r, false, 1.0, c)
				else:
					var pts := PackedVector2Array()
					for i in 18:
						pts.append(r.get_center() + Vector2(cos(TAU * i / 18.0) * cell * 0.34, sin(TAU * i / 18.0) * cell * 0.28))
					pts.append(pts[0])
					draw_polyline(pts, pencil, 1.0, true)
				continue
			var t := board.tile_at[c]
			if t < 0:
				continue
			var top := Tiles.PIGMENTS[board.tile_color[t] if board.init_hp[t] >= 2 else board.under_color[t]]
			if not cleared:
				if board.init_hp[t] == 1 and board.mix_color[t] >= 0:
					top = Tiles.blend(top, Tiles.PIGMENTS[board.mix_color[t]])
				var pts := Tiles.rounded(r.grow(-cell * 0.1), cell * 0.16)
				draw_colored_polygon(pts, Color(top, 0.16))
				pts.append(pts[0])
				draw_polyline(pts, pencil, 1.0, true)
				if board.init_hp[t] >= 2: # a double: a second outline inside
					var inner := Tiles.rounded(r.grow(-cell * 0.26), cell * 0.1)
					inner.append(inner[0])
					draw_polyline(inner, pencil, 1.0, true)
				if Rules.is_original(board, t): # a cracked tile: its cracks sketched in
					Tiles.draw_crack(self, r.grow(-cell * 0.1), cell, Color(0.75, 0.66, 0.58), c, 0.6)
				continue
			var h: int = board.init_hp[t]
			var m: int = board.mix_color[t]
			var lk: Dictionary
			if h >= 2:
				var under := Tiles.PIGMENTS[board.under_color[t]]
				if board.under_color[t] == board.tile_color[t]:
					under = under.darkened(0.3)
				lk = Tiles.look(top, under, null, 2)
			else:
				lk = Tiles.look(top, top, Tiles.PIGMENTS[m] if m >= 0 else null, 1, Rules.is_original(board, t), c)
			Tiles.draw_tile(self, r, lk)


func setup(level_data: LevelData, save_data) -> void:
	data = level_data
	save = save_data
	_build()


## Rebuild the wall (after a clear or a language change) and put focus on `focus_index`
## (-1: the first level not yet cleared; -2: no focus, the list is not on screen).
func refresh(focus_index := -1) -> void:
	for child in _row.get_children():
		_row.remove_child(child) # at once: old boards must not count in the scroll length
		child.queue_free()
	_buttons.clear()
	_title_sub.text = Strings.t("title_sub")
	_rec.visible = save.tester != "" and rec_on
	_rec.text = "%s · %s" % [Strings.t("rec"), save.tester]
	_keys.text = Strings.t("select_keys")
	_back.tooltip_text = Strings.t("to_menu")
	for ch in data.chapters:
		var mains := data.mains_of(ch)
		var done := mains.filter(func(d): return save.cleared(d.id)).size()
		var levels := []
		for i in data.levels.size():
			if data.levels[i].chapter == ch.id:
				levels.append(i)
		var b := ChapterBoard.new()
		b.title = "%d · %s" % [data.chapter_number(ch), Strings.field(ch, "name")]
		b.count = "%d/%d" % [done, mains.size()]
		b.complete = done == mains.size()
		var grid := GridContainer.new()
		grid.columns = 3 if levels.size() <= 6 else 4 # two rows mostly, three at most: the wall stays one screen tall
		grid.add_theme_constant_override("h_separation", 16)
		grid.add_theme_constant_override("v_separation", 14)
		b.add_child(grid)
		for i in levels:
			grid.add_child(_level_button(i, data.levels[i]))
		_row.add_child(b)
	if focus_index == -2:
		return # (not on screen: nothing to focus)
	var target: Button = _buttons.get(focus_index, _first_open_button())
	if target:
		_focus_later.call_deferred(target)


## Focus a tile once the frame settles, unless a newer refresh has taken it off the wall meanwhile.
func _focus_later(b: Button) -> void:
	if is_instance_valid(b) and b.is_inside_tree():
		b.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	if event.is_action("menu") or event.is_action("ui_cancel"):
		get_viewport().set_input_as_handled()
		back_requested.emit()


## Press and drag anywhere on the wall to slide it; a tap still opens a level. Read in _input, before the
## tiles (buttons) see the events, so a drag that starts on a tile moves the wall instead of opening it.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _scroll == null:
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
				_dragging = false # (the release still reaches the tile, which forgot its press: no level opens)
				if Time.get_ticks_msec() - _last_move_ms > 80:
					_vel = Vector2.ZERO # held still before letting go: no glide
	elif event is InputEventMouseMotion and _press:
		if not _dragging and event.position.distance_to(_press_at) >= DRAG_START:
			_dragging = true
			_cancel_tile_press()
		if _dragging:
			_slide(-event.relative)
			var now := Time.get_ticks_msec()
			var dt := maxf(0.004, (now - _last_move_ms) / 1000.0)
			_vel = _vel.lerp(-event.relative / dt, 0.4) if now - _last_move_ms < 100 else -event.relative / dt
			_last_move_ms = now
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _press or _vel.length() < FLING_MIN:
		return
	_slide(_vel * delta)
	_vel *= exp(-FRICTION * delta)
	if _vel.length() < FLING_MIN:
		_vel = Vector2.ZERO


func _slide(by: Vector2) -> void:
	var h := _scroll.get_h_scroll_bar()
	var v := _scroll.get_v_scroll_bar()
	_pos.x = clampf(_pos.x + by.x, 0.0, maxf(0.0, h.max_value - h.page))
	_pos.y = clampf(_pos.y + by.y, 0.0, maxf(0.0, v.max_value - v.page))
	_scroll.scroll_horizontal = roundi(_pos.x)
	_scroll.scroll_vertical = roundi(_pos.y)
	if (by.x != 0.0 and (_pos.x <= 0.0 or _pos.x >= h.max_value - h.page)):
		_vel.x = 0.0 # at an end of the wall
	if (by.y != 0.0 and (_pos.y <= 0.0 or _pos.y >= v.max_value - v.page)):
		_vel.y = 0.0


## The tile under the press must not open when the finger lifts after a drag: a disabled button forgets
## the press it was holding.
func _cancel_tile_press() -> void:
	for b: Button in _buttons.values():
		if b.is_pressed() or b.is_hovered():
			var was := b.disabled
			b.disabled = true
			b.disabled = was
			b.queue_redraw()


## The wheel moves the wall sideways (the boards run left to right).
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
	var b := BoardCard.new()
	var locked := data.is_locked(def, save)
	var title := data.label_of(def)
	var cleared: bool = save.cleared(def.id)
	var meta: String
	if locked:
		meta = Strings.t("locked")
		var parent := data.index_of(String(def.get("parent", "")))
		if parent >= 0:
			b.tooltip_text = Strings.t("unlock_hint", {"name": data.label_of(data.levels[parent])})
	elif cleared:
		meta = Strings.t("cleared")
	else:
		meta = " "
	b.text = "%s\n%s" % [title, meta]
	b.level_title = title
	b.meta_text = meta
	b.cleared = cleared
	b.locked = locked
	b.is_extra = def.get("extra", false)
	b.board = Rules.parse_level(def)
	b.disabled = locked
	b.pressed.connect(func(): level_chosen.emit(i))
	_buttons[i] = b
	return b


func _label(size: int, color: Color, text := "") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(AtelierBg.new())
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.add_theme_constant_override("separation", 6)
	add_child(col)

	var head_margin := MarginContainer.new()
	for side in ["left", "right", "top"]:
		head_margin.add_theme_constant_override("margin_" + side, 28)
	col.add_child(head_margin)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	head_margin.add_child(header)
	_back = Button.new()
	_back.text = "◀"
	_back.focus_mode = Control.FOCUS_NONE
	_back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_back.add_theme_font_size_override("font_size", 15)
	UiTheme.style_ghost(_back)
	_back.pressed.connect(func(): back_requested.emit())
	header.add_child(_back)
	var main_title := _label(32, INK, Strings.t("title"))
	main_title.add_theme_font_override("font", UiTheme.FONT_BOLD)
	header.add_child(main_title)
	_title_sub = _label(15, GOLD)
	_title_sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title_sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_sub)
	_rec = _label(14, UiTheme.BAD)
	_rec.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rec.visible = false
	header.add_child(_rec)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO # a phone held upright may be shorter than a board
	_scroll.follow_focus = true
	_scroll.gui_input.connect(_on_scroll_input)
	var bar := _scroll.get_h_scroll_bar()
	var track := StyleBoxFlat.new()
	track.bg_color = Color(MUTED, 0.12)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(MUTED, 0.45)
	grab.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("scroll", track)
	for st in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var g := grab.duplicate()
		if st != "grabber":
			g.bg_color = Color(MUTED, 0.7)
		bar.add_theme_stylebox_override(st, g)
	col.add_child(_scroll)
	var wall := MarginContainer.new()
	wall.add_theme_constant_override("margin_left", 40)
	wall.add_theme_constant_override("margin_right", 60)
	wall.add_theme_constant_override("margin_top", 18)
	wall.add_theme_constant_override("margin_bottom", 24)
	_scroll.add_child(wall)
	wall.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 46)
	_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER # the boards hang at mid-height on the wall
	wall.add_child(_row)

	_keys = _label(12, Color(MUTED.r, MUTED.g, MUTED.b, 0.55))
	_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_keys)
	var keys_gap := Control.new()
	keys_gap.custom_minimum_size.y = 10
	col.add_child(keys_gap)
	var fit_keys := func(): _keys.visible = get_window().content_scale_factor <= 1.0
	fit_keys.call()
	get_tree().root.size_changed.connect(fit_keys)
