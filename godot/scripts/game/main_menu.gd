extends Control
## The title screen (designer, 2026-12-07): Play, Options, Quit. No save slots (one progress, like most
## puzzle games); Play goes straight to the next board not yet cleared (game.gd). The wordmark follows the selected language.

signal play_requested
signal settings_changed
signal sound(name: String, pitch: float)

const Strings := preload("res://scripts/ui/strings.gd")
const Kit := preload("res://scripts/ui/pixel_kit.gd")
const PixelStage := preload("res://scripts/ui/pixel_stage.gd")
const SoulView := preload("res://scripts/game/soul_view.gd")
const Rules := preload("res://scripts/core/rules.gd")
const Wordmark := preload("res://scripts/ui/wordmark.gd")
const OptionsPanel := preload("res://scripts/ui/options_panel.gd")

const Intro := preload("res://scripts/ui/title_intro.gd")
const Grove := preload("res://scripts/game/title_grove.gd")
const TITLE_ROWS := [".B.", "A.A", ".B."]
const CENTER := 4
const BUTTON_W := 104

var save
var _data
var _grove := Grove.new()
var _restart := Timer.new()

var _view: SoulView
var _stage: PixelStage
var _intro := Intro.new()
var _wordmark: Wordmark
var _play: Button
var _options: Button
var _quit: Button
var _rec: Label
var _panel: OptionsPanel     ## the options panel, over the menu (shared with the pause menu)
var _lang: Button            ## (the panel's, for the tests)
var _sight: CheckButton
var _reset: Button
var rec_on := false


func setup(save_data, data) -> void:
	_data = data
	save = save_data
	_build()
	refresh()


func begin_intro() -> void:
	_grove.paused = true
	_intro.begin(not save.best.is_empty() or FileAccess.file_exists(save.path()))


func arrive() -> void:
	_intro.finish()
	_grove.arrive(_data, save)


func refresh() -> void:
	_grove.refresh(_data, save)
	_wordmark.set_title(Strings.t("title"))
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
	_intro.finish()
	refresh()
	_panel.open()
	sound.emit("tick", 1.0)


func close_options() -> void:
	_panel.shut()


class LightButton extends Button:
	const GOLD := Color("#efd08a")
	const LIT := Color("#fff5cf")
	var _time := 0.0
	var _light := 0.0
	var _halo := GradientTexture2D.new()

	func _init() -> void:
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(state, empty)
		add_theme_color_override("font_color", GOLD)
		add_theme_color_override("font_hover_color", GOLD)
		add_theme_color_override("font_focus_color", LIT)
		for state in ["font_pressed_color", "font_hover_pressed_color"]:
			add_theme_color_override(state, Color("#ffb844"))
		_halo.fill = GradientTexture2D.FILL_RADIAL
		_halo.fill_from = Vector2(0.5, 0.5)
		_halo.fill_to = Vector2(1, 0.5)
		_halo.gradient = Gradient.new()
		_halo.gradient.colors = PackedColorArray([Color("#ffac36"), Color("#ffac3600")])
		focus_entered.connect(func():
			add_theme_color_override("font_hover_color", LIT)
			set_process(true)
		)
		focus_exited.connect(func(): add_theme_color_override("font_hover_color", GOLD))
		set_process(false)

	func _gui_input(event: InputEvent) -> void:
		# A stationary pointer must not compete with keyboard or pad focus.
		if event is InputEventMouseMotion and not event.relative.is_zero_approx() and not has_focus():
			grab_focus()

	func _process(delta: float) -> void:
		_time += delta
		_light = move_toward(_light, 1.0 if has_focus() else 0.0, delta * 7.0)
		queue_redraw()
		if _light == 0.0:
			set_process(false)

	func _draw() -> void:
		if _light <= 0.0:
			return
		var center := (size * 0.5).round()
		var pulse := 0.5 + 0.5 * sin(_time * 2.4)
		draw_texture_rect(_halo, Rect2(center - Vector2(32, 10), Vector2(64, 20)),
				false, Color(1, 1, 1, _light * (0.14 + 0.06 * pulse)))
		if not has_focus():
			return
		for side: int in [-1, 1]:
			var star := center + Vector2(side * 29, 0)
			draw_texture_rect(_halo, Rect2(star - Vector2(7, 7), Vector2(14, 14)),
					false, Color(1, 1, 1, 0.45 + 0.25 * pulse))
			var amber := Color("#ffbd48")
			draw_rect(Rect2(star - Vector2(3, 0), Vector2(7, 1)), amber)
			draw_rect(Rect2(star - Vector2(0, 3), Vector2(1, 7)), amber)
			draw_rect(Rect2(star - Vector2.ONE, Vector2(3, 3)), LIT)
			for i in 12:
				var phase := i * 2.4 + side + _time * (0.8 + 0.12 * (i % 4))
				var angle := sin(phase * 0.47) * 1.03
				var mote := center + Vector2(side * (41 + i % 6) * cos(angle), 10 * sin(angle))
				draw_rect(Rect2(mote.round(), Vector2.ONE), Color(1, 0.76, 0.32, 0.5 + 0.5 * sin(phase)))


func _menu_button(on_press: Callable) -> Button:
	var b := LightButton.new()
	b.custom_minimum_size = Vector2(BUTTON_W, 18)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(on_press)
	return b


func _reset_board() -> void:
	_restart.stop()
	var b := Rules.parse_level({"id": "menu", "rows": TITLE_ROWS})
	_view.show_state(b, b.init_hp)
	_view.interactive = true
	_view.set_cursor(CENTER)


func _strike(c: int) -> void:
	if _panel.visible or not _view.interactive:
		return
	var pr = Rules.probe(_view.board, _view.hp, c)
	if pr == null:
		return
	if pr.hits.is_empty():
		_view.play_fizzle(c)
		return
	_view.interactive = false
	_view.set_cursor(-1)
	_view.play_lift(c, pr.hits)
	_view.show_state(_view.board, Rules.apply_hits(_view.hp, pr.hits))
	_restart.start(2.4)


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view = SoulView.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.show_sight = false
	_view.board_shift = Vector2i(0, -22)
	_view.cell_pressed.connect(_strike)
	_view.cue.connect(func(n: String, p: float): sound.emit(n, p))
	add_child(_view)
	_grove.cue.connect(func(n: String, p: float): sound.emit(n, p))
	_view.set_scenery(_grove, _grove.shadow())
	_restart.one_shot = true
	add_child(_restart)
	_restart.timeout.connect(_reset_board)
	visibility_changed.connect(_reset_board)
	_reset_board()

	_stage = PixelStage.new(false)
	add_child(_stage)
	var f := _stage.frame
	f.add_child(_intro)
	_wordmark = _intro.logo
	_intro.finished.connect(func(): _grove.paused = _panel.visible)
	visibility_changed.connect(func():
		if not visible:
			_intro.finish()
	)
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
	# Up from Play lets a controller try the same empty cell.
	var target := Control.new()
	target.position = Vector2(120, 60)
	target.size = Vector2(16, 8)
	target.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target.focus_mode = Control.FOCUS_ALL
	f.add_child(target)
	_play.focus_neighbor_top = _play.get_path_to(target)
	target.focus_neighbor_bottom = target.get_path_to(_play)
	target.focus_entered.connect(func(): _view.set_guide(CENTER))
	target.focus_exited.connect(func(): _view.set_guide(-1))
	target.gui_input.connect(func(event):
		if event.is_action_pressed("ui_accept"):
			target.accept_event()
			_strike(CENTER)
	)
	_rec = PixelStage.label("", true, Kit.BAD)
	_rec.position = Vector2(6, 146)
	_rec.visible = false
	f.add_child(_rec)

	# ---- the options panel (options_panel.gd, title mode) ----
	_panel = OptionsPanel.new(false)
	_panel.visibility_changed.connect(func(): _grove.paused = _panel.visible)
	_panel.save = save
	_panel.settings_changed.connect(func(): settings_changed.emit())
	_panel.closed.connect(func(): _options.grab_focus.call_deferred())
	f.add_child(_panel)
	_lang = _panel.lang
	_sight = _panel.sight
	_reset = _panel.reset
