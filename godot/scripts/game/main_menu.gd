extends Control
## The title screen (designer, 2026-12-07): Play, Options, Quit. No save slots (one progress, like most
## puzzle games); Play goes straight to the next board not yet cleared (game.gd). No title or tagline
## (playtest 2026-12-10: they set the wrong idea before the first board): the stones say it.
##
## Pixel art (2026-12-13): the night clearing of the play screen with four soulstones driven into a small
## diamond of slabs, a toy: strike one and the lightning comes down on it; it shudders and glows, and stays
## (the ceramic title's hopping tiles, in the soulstone world). The buttons sit under it on the same
## 256x160 art-pixel frame, in the Galmuri pixel font. Options open as a panel over it.

signal play_requested
signal settings_changed
signal sound(name: String, pitch: float)

const Strings := preload("res://scripts/ui/strings.gd")
const Kit := preload("res://scripts/ui/pixel_kit.gd")
const PixelStage := preload("res://scripts/ui/pixel_stage.gd")
const SoulView := preload("res://scripts/game/soul_view.gd")
const Rules := preload("res://scripts/core/rules.gd")

const TOY_ROWS := ["AB", "CD"]   ## the four spirits, one stone each
const BUTTON_W := 104

var save

var _view: SoulView
var _stage: PixelStage
var _play: Button
var _options: Button
var _quit: Button
var _rec: Label
var _panel: Control          ## the options panel, over the menu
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


func setup(save_data) -> void:
	save = save_data
	_build()
	refresh()


func refresh() -> void:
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


## Put the focus on Play (keyboard and pad), or on the options panel when it is open.
func focus() -> void:
	if _panel.visible:
		_close.grab_focus.call_deferred()
	else:
		_play.grab_focus.call_deferred()


func open_options() -> void:
	_reset_armed = false
	_reset_note.text = ""
	_reset_note.hide()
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
		_reset_note.hide()
		refresh()
		return
	_reset_armed = false
	save.best.clear()
	save.save_file()
	_reset_note.text = Strings.t("reset_done")
	_reset_note.show()
	settings_changed.emit()
	refresh()
	_close.grab_focus.call_deferred()


func _menu_button(on_press: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(BUTTON_W, 18)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(on_press)
	return b


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# the clearing and the toy stones (the play screen's own renderer)
	_view = SoulView.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.toy = true
	_view.show_sight = false
	_view.board_shift = Vector2i(0, -34)
	_view.cell_pressed.connect(func(c: int): _view.play_toy(c))
	_view.cue.connect(func(n: String, p: float): sound.emit(n, p))
	add_child(_view)
	var b := Rules.parse_level({"id": "menu", "rows": TOY_ROWS})
	_view.show_state(b, b.init_hp)

	_stage = PixelStage.new(false)
	add_child(_stage)
	var f := _stage.frame
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 4)
	col.position = Vector2((Kit.FW - BUTTON_W) / 2, 92)
	col.size = Vector2(BUTTON_W, 62)
	f.add_child(col)
	_play = _menu_button(func(): play_requested.emit())
	_options = _menu_button(open_options)
	_quit = _menu_button(func(): get_tree().quit())
	_quit.visible = not OS.has_feature("web") # a browser tab is closed by the browser
	for bt in [_play, _options, _quit]:
		col.add_child(bt)
	_rec = PixelStage.label("", true, Kit.BAD)
	_rec.position = Vector2(6, 146)
	_rec.visible = false
	f.add_child(_rec)

	# ---- the options panel ----
	_panel = Control.new()
	_panel.size = Vector2(Kit.FW, Kit.FH)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.visible = false
	f.add_child(_panel)
	_panel.add_child(Kit.shade_rect(10))
	var center := CenterContainer.new()
	center.size = Vector2(Kit.FW, Kit.FH)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(center)
	var card := PanelContainer.new()
	card.theme = Kit.theme_small()
	center.add_child(card)
	var oc := VBoxContainer.new()
	oc.custom_minimum_size.x = 150
	oc.add_theme_constant_override("separation", 3)
	card.add_child(oc)
	_opt_title = PixelStage.label("", false, Kit.GOLD)
	_opt_title.add_theme_font_override("font", Kit.FONT_BOLD)
	_opt_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	oc.add_child(_opt_title)
	var lang_row := HBoxContainer.new()
	_lang_label = PixelStage.label("", true)
	_lang_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_row.add_child(_lang_label)
	_lang = Button.new()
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
		oc.add_child(c)
	var rule := ColorRect.new()
	rule.color = Kit.SLATE_HI
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	oc.add_child(rule)
	_reset = Button.new()
	_reset.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for ck in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		_reset.add_theme_color_override(ck, Kit.BAD)
	_reset.pressed.connect(_on_reset)
	oc.add_child(_reset)
	_reset_note = PixelStage.label("", true, Kit.DIM)
	_reset_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reset_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	oc.add_child(_reset_note)
	_close = Button.new()
	_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close.custom_minimum_size.x = 56
	_close.pressed.connect(close_options)
	oc.add_child(_close)
