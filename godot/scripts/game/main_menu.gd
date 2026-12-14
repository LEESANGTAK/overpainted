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
const OptionsPanel := preload("res://scripts/ui/options_panel.gd")

const TOY_ROWS := ["AB", "CD"]   ## the four spirits, one stone each
const BUTTON_W := 104

var save

var _view: SoulView
var _stage: PixelStage
var _play: Button
var _options: Button
var _quit: Button
var _rec: Label
var _panel: OptionsPanel     ## the options panel, over the menu (shared with the pause menu)
var _lang: Button            ## (the panel's, for the tests)
var _sight: CheckButton
var _reset: Button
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
	_panel.refresh()


## Put the focus on Play (keyboard and pad), or on the options panel when it is open.
func focus() -> void:
	if _panel.visible:
		_panel.close.grab_focus.call_deferred()
	else:
		_play.grab_focus.call_deferred()


func open_options() -> void:
	refresh()
	_panel.open()
	sound.emit("tick", 1.0)


func close_options() -> void:
	_panel.shut()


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

	# ---- the options panel (options_panel.gd, title mode) ----
	_panel = OptionsPanel.new(false)
	_panel.save = save
	_panel.settings_changed.connect(func(): settings_changed.emit())
	_panel.closed.connect(func(): _options.grab_focus.call_deferred())
	f.add_child(_panel)
	_lang = _panel.lang
	_sight = _panel.sight
	_reset = _panel.reset
