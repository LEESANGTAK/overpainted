extends Control
## The options card over a 256x160 art-pixel frame (pixel_stage.gd), shared by the title screen and the
## pause menu of the play screen (designer, 2026-12-14): language, sound, lines of sight.
##
##   title mode: + "erase progress" (pressed twice) and Close
##   pause mode: + Resume, Boards (the list), Title. No erasing here: a slip mid-game must not cost it.
##
## The settings are written to `save` and announced with settings_changed (game.gd saves and applies).

signal settings_changed
signal closed
signal list_requested
signal title_requested

const Strings := preload("res://scripts/ui/strings.gd")
const Kit := preload("res://scripts/ui/pixel_kit.gd")
const PixelStage := preload("res://scripts/ui/pixel_stage.gd")

var save
var pause := false
var level_number := ""

var title: Label
var lang_label: Label
var lang: Button
var sound: CheckButton
var sight: CheckButton
var reset: Button          ## title mode only
var reset_note: Label
var close: Button          ## Close (title) / Resume (pause): the first way out
var to_list: Button        ## pause mode only
var to_title: Button
var _reset_armed := false


func _init(pause_mode := false) -> void:
	pause = pause_mode
	size = Vector2(Kit.FW, Kit.FH)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


func open() -> void:
	_reset_armed = false
	reset_note.text = ""
	reset_note.hide()
	refresh()
	show()
	(close if pause else lang).grab_focus.call_deferred()


func shut() -> void:
	if not visible:
		return
	hide()
	_reset_armed = false
	closed.emit()


func refresh() -> void:
	title.text = Strings.t("pause" if pause else "menu_options")
	if pause and not level_number.is_empty():
		title.text += "  " + level_number
	lang_label.text = Strings.t("language")
	lang.text = Strings.t("lang_button")
	sight.text = Strings.t("sight")
	sound.text = Strings.t("sound")
	if save != null:
		sight.set_pressed_no_signal(save.sight)
		sound.set_pressed_no_signal(save.sound)
		reset.disabled = save.best.is_empty() and not _reset_armed
	reset.text = Strings.t("reset_confirm") if _reset_armed else Strings.t("reset")
	close.text = Strings.t("resume" if pause else "close")
	to_list.text = Strings.t("back_to_list")
	to_title.text = Strings.t("to_title")


## Esc / Menu / B close it (and the pause menu's Menu press too, as it opened it).
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if event.is_action("menu") or event.is_action("ui_cancel") or event.is_action("undo"):
		shut()
		get_viewport().set_input_as_handled()
	elif pause and event.is_action("list"):
		hide()
		list_requested.emit()
		get_viewport().set_input_as_handled()


func _on_reset() -> void:
	if not _reset_armed:
		_reset_armed = true # a second press erases: one slip of the finger must not
		reset_note.text = ""
		reset_note.hide()
		refresh()
		return
	_reset_armed = false
	save.best.clear()
	save.pending_grove.clear()
	save.save_file()
	reset_note.text = Strings.t("reset_done")
	reset_note.show()
	settings_changed.emit()
	refresh()
	close.grab_focus.call_deferred()


func _wide(b: Button) -> Button:
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size.x = 72
	return b


func _build() -> void:
	add_child(Kit.shade_rect(10))
	var center := CenterContainer.new()
	center.size = Vector2(Kit.FW, Kit.FH)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var card := PanelContainer.new()
	card.theme = Kit.theme_small()
	center.add_child(card)
	var oc := VBoxContainer.new()
	oc.custom_minimum_size.x = 150
	oc.add_theme_constant_override("separation", 3)
	card.add_child(oc)
	title = PixelStage.label("", false, Kit.GOLD)
	title.add_theme_font_override("font", Kit.FONT_BOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	oc.add_child(title)
	if pause:
		close = _wide(Button.new())
		close.pressed.connect(shut)
		oc.add_child(close)
		oc.add_child(_rule())
	var lang_row := HBoxContainer.new()
	lang_label = PixelStage.label("", true)
	lang_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lang_row.add_child(lang_label)
	lang = Button.new()
	lang.pressed.connect(func():
		Strings.lang = "en" if Strings.lang == "ko" else "ko"
		save.lang = Strings.lang
		settings_changed.emit())
	lang_row.add_child(lang)
	oc.add_child(lang_row)
	sound = CheckButton.new()
	sound.toggled.connect(func(on):
		save.sound = on
		settings_changed.emit())
	sight = CheckButton.new()
	sight.toggled.connect(func(on):
		save.sight = on
		settings_changed.emit())
	for c in [sound, sight]:
		oc.add_child(c)
	oc.add_child(_rule())
	reset = Button.new()
	reset.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for ck in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		reset.add_theme_color_override(ck, Kit.BAD)
	reset.pressed.connect(_on_reset)
	reset_note = PixelStage.label("", true, Kit.DIM)
	reset_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reset_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	to_list = _wide(Button.new())
	to_list.pressed.connect(func():
		hide()
		list_requested.emit())
	to_title = _wide(Button.new())
	to_title.pressed.connect(func():
		hide()
		title_requested.emit())
	# every control is in the tree (no orphans); the other mode's ones stay hidden
	for c in [to_list, to_title]:
		c.visible = pause
		oc.add_child(c)
	reset.visible = not pause
	oc.add_child(reset)
	oc.add_child(reset_note)
	if not pause:
		close = Button.new()
		close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		close.custom_minimum_size.x = 56
		close.pressed.connect(shut)
		oc.add_child(close)


func _rule() -> ColorRect:
	var rule := ColorRect.new()
	rule.color = Kit.SLATE_HI
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule
