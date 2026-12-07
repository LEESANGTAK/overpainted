extends Control
## The title screen (designer, 2026-12-07): Play, Options, Quit. No save slots (designer's choice the same
## day: one progress, like most puzzle games); Play goes straight to the list of boards. The settings that
## sat on the list's header live in Options now, with a reset of the progress.
## Over the title a row of glazed tiles: a toy, each one hops and clacks back when struck.

signal play_requested
signal settings_changed
signal sound(name: String, pitch: float)

const Strings := preload("res://scripts/ui/strings.gd")
const UiTheme := preload("res://scripts/ui/theme.gd")
const AtelierBg := preload("res://scripts/ui/atelier_bg.gd")
const Tiles := preload("res://scripts/game/tile_art.gd")

var save

var _title: Label
var _sub: Label
var _play: Button
var _options: Button
var _quit: Button
var _rec: Label
var _panel: Control          ## the options card, over the menu
var _opt_title: Label
var _lang_label: Label
var _lang: Button
var _sight: CheckButton
var _sound: CheckButton
var _reset: Button
var _reset_note: Label
var _close: Button
var _reset_armed := false
var rec_on := false


## The row of tiles over the title. Strike one and it hops off its place and drops back with a clack.
class TileRow extends Control:
	signal struck(i: int)
	const N := 5
	const CELL := 58.0
	const GAP := 8.0
	const HOP := 0.42
	var colors := [0, 1, 2, 3, 4]
	var _hop := {}   ## tile -> when it was struck

	func _init() -> void:
		custom_minimum_size = Vector2(N * CELL + (N - 1) * GAP + 24.0, CELL + 40.0)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	func _rect(i: int) -> Rect2:
		var w := N * CELL + (N - 1) * GAP
		return Rect2(Vector2((size.x - w) * 0.5 + i * (CELL + GAP), size.y - CELL - 10.0), Vector2.ONE * CELL)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			for i in N:
				if _rect(i).grow(GAP * 0.5).has_point(event.position):
					_hop[i] = Time.get_ticks_msec() / 1000.0
					struck.emit(i)
					queue_redraw()
					accept_event()
					return

	func _process(_d: float) -> void:
		if not _hop.is_empty():
			queue_redraw()

	func _draw() -> void:
		var now := Time.get_ticks_msec() / 1000.0
		for i in N:
			var r := _rect(i)
			Tiles.fill(self, Tiles.rounded(r.grow(4.0), 8.0), Color(Tiles.GROUT, 0.55))
			Tiles.draw_cell(self, r, Tiles.BISQUE)
		for i in N:
			var r := _rect(i)
			var lift := 0.0
			if _hop.has(i):
				var k: float = (now - _hop[i]) / HOP
				if k >= 1.0:
					_hop.erase(i)
				else:
					lift = 4.0 * k * (1.0 - k) # up and back down
			r.position.y -= lift * CELL * 0.55
			var c: Color = Tiles.PIGMENTS[colors[i]]
			Tiles.draw_tile(self, r, Tiles.look(c, c, null, 1, true), lift)


func setup(save_data) -> void:
	save = save_data
	_build()
	refresh()


func refresh() -> void:
	_title.text = Strings.t("title")
	_sub.text = Strings.t("title_sub")
	_play.text = Strings.t("menu_play")
	_options.text = Strings.t("menu_options")
	_quit.text = Strings.t("menu_quit")
	_rec.visible = save.tester != "" and rec_on
	_rec.text = "%s · %s" % [Strings.t("rec"), save.tester]
	_opt_title.text = Strings.t("menu_options")
	_lang_label.text = Strings.t("language")
	_lang.text = Strings.t("lang_button")
	_sight.text = Strings.t("sight")
	_sound.text = Strings.t("sound")
	_sight.set_pressed_no_signal(save.sight)
	_sound.set_pressed_no_signal(save.sound)
	_reset.text = Strings.t("reset_confirm") if _reset_armed else Strings.t("reset")
	_reset.disabled = save.best.is_empty() and not _reset_armed
	_close.text = Strings.t("close")


## Put the focus on Play (keyboard and pad), or on the options card when it is open.
func focus() -> void:
	if _panel.visible:
		_close.grab_focus.call_deferred()
	else:
		_play.grab_focus.call_deferred()


func open_options() -> void:
	_reset_armed = false
	_reset_note.text = ""
	refresh()
	_panel.show()
	sound.emit("tick", 1.0)
	_lang.grab_focus.call_deferred()


func close_options() -> void:
	_panel.hide()
	_reset_armed = false
	_options.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	if (event.is_action("menu") or event.is_action("ui_cancel") or event.is_action("undo")) and _panel.visible:
		close_options()
		get_viewport().set_input_as_handled()


func _on_reset() -> void:
	if not _reset_armed:
		_reset_armed = true # a second press erases: one slip of the finger must not
		_reset_note.text = ""
		refresh()
		return
	_reset_armed = false
	save.best.clear()
	save.save_file()
	_reset_note.text = Strings.t("reset_done")
	settings_changed.emit()
	refresh()
	_close.grab_focus.call_deferred()


func _label(size: int, color: Color, text := "") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _menu_button(on_press: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(260, 54)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(on_press)
	return b


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(AtelierBg.new())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)

	var row := TileRow.new()
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.struck.connect(func(i: int): sound.emit("lift", 0.92 + 0.05 * i))
	col.add_child(row)
	_title = _label(72, UiTheme.INK)
	_title.add_theme_font_override("font", UiTheme.FONT_BOLD)
	col.add_child(_title)
	_sub = _label(17, UiTheme.GOLD)
	col.add_child(_sub)
	_rec = _label(14, UiTheme.BAD)
	_rec.visible = false
	col.add_child(_rec)
	var gap := Control.new()
	gap.custom_minimum_size.y = 26
	col.add_child(gap)

	_play = _menu_button(func(): play_requested.emit())
	_options = _menu_button(open_options)
	_quit = _menu_button(func(): get_tree().quit())
	_quit.visible = not OS.has_feature("web") # a browser tab is closed by the browser
	for b in [_play, _options, _quit]:
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(b)

	# ---- the options card ----
	_panel = Control.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.visible = false
	add_child(_panel)
	var shade := ColorRect.new()
	shade.color = Color(0.94, 0.91, 0.86, 0.82)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(shade)
	var pc := CenterContainer.new()
	pc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(pc)
	var card := PanelContainer.new()
	UiTheme.style_card(card, 30)
	pc.add_child(card)
	var oc := VBoxContainer.new()
	oc.custom_minimum_size.x = 420
	oc.add_theme_constant_override("separation", 14)
	card.add_child(oc)
	_opt_title = _label(26, UiTheme.INK)
	_opt_title.add_theme_font_override("font", UiTheme.FONT_BOLD)
	oc.add_child(_opt_title)
	var lang_row := HBoxContainer.new()
	_lang_label = _label(17, UiTheme.INK)
	_lang_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_lang_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_row.add_child(_lang_label)
	_lang = Button.new()
	_lang.add_theme_font_size_override("font_size", 16)
	_lang.pressed.connect(func():
		Strings.lang = "en" if Strings.lang == "ko" else "ko"
		save.lang = Strings.lang
		settings_changed.emit())
	lang_row.add_child(_lang)
	oc.add_child(lang_row)
	_sound = CheckButton.new()
	_sound.toggled.connect(func(on):
		save.sound = on
		settings_changed.emit())
	_sight = CheckButton.new()
	_sight.toggled.connect(func(on):
		save.sight = on
		settings_changed.emit())
	for c in [_sound, _sight]:
		c.add_theme_font_size_override("font_size", 17)
		oc.add_child(c)
	oc.add_child(UiTheme.make_rule(360.0))
	_reset = Button.new()
	_reset.add_theme_font_size_override("font_size", 16)
	UiTheme.style_ghost(_reset)
	_reset.add_theme_color_override("font_color", UiTheme.BAD)
	_reset.add_theme_color_override("font_hover_color", UiTheme.BAD)
	_reset.add_theme_color_override("font_focus_color", UiTheme.BAD)
	_reset.pressed.connect(_on_reset)
	oc.add_child(_reset)
	_reset_note = _label(14, UiTheme.INK_DIM)
	oc.add_child(_reset_note)
	_close = Button.new()
	_close.add_theme_font_size_override("font_size", 18)
	_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close.custom_minimum_size.x = 160
	_close.pressed.connect(close_options)
	oc.add_child(_close)
