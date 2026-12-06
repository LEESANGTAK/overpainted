extends Control
## The list of boards: chapters in order, each board drawn as a small floor of its tiles (empty once
## cleared), with mouse, keyboard, and gamepad focus navigation.

signal level_chosen(index: int)
signal settings_changed

const Strings := preload("res://scripts/ui/strings.gd")
const LevelData := preload("res://scripts/game/level_data.gd")
const Play := preload("res://scripts/game/play.gd")
const UiTheme := preload("res://scripts/ui/theme.gd")
const AtelierBg := preload("res://scripts/ui/atelier_bg.gd")
const Tiles := preload("res://scripts/game/tile_art.gd")
const Rules := preload("res://scripts/core/rules.gd")

const BG := UiTheme.BG_DEEP
const INK := UiTheme.INK
const MUTED := UiTheme.INK_DIM
const GOLD := UiTheme.GOLD
const FONT_REG := preload("res://fonts/ui_regular.tres")

var data: LevelData
var save

var _list: VBoxContainer
var _scroll: ScrollContainer
var _title_sub: Label
var _rec: Label
var _keys: Label
var _lang: Button
var _sight: CheckButton
var _sound: CheckButton
var _buttons := {}   ## level index -> Button
var rec_on := false  ## a playtest build that is recording (shows the REC mark)


class BoardCard extends Button:
	var level_title := ""
	var meta_text := ""
	var cleared := false
	var locked := false
	var is_extra := false
	var board: Rules.Board  ## the level, drawn as a small floor of tiles

	func _init() -> void:
		custom_minimum_size = Vector2(186, 170)
		focus_mode = Control.FOCUS_ALL
		flat = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty)
		var zero := Color(0, 0, 0, 0)
		for ck in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
			add_theme_color_override(ck, zero)

	func _draw() -> void:
		var hot := (is_hovered() or has_focus()) and not locked
		var area := Rect2((size.x - 156.0) * 0.5, 10.0, 156.0, 116.0)
		if board == null:
			return
		var cell := floorf(minf((area.size.x - 12.0) / board.w, (area.size.y - 12.0) / board.h))
		var span := Vector2(board.w, board.h) * cell
		var origin := (area.position + (area.size - span) * 0.5).floor()
		var fr := Rect2(origin - Vector2.ONE * 6.0, span + Vector2.ONE * 12.0)
		if hot:
			Tiles.fill(self, Tiles.rounded(fr.grow(4.0), 12.0), Color(Tiles.SHADOW, 0.18))
		Tiles.fill(self, Tiles.rounded(Rect2(fr.position + Vector2(0, 3), fr.size), 10.0), Color(Tiles.SHADOW, 0.12))
		Tiles.fill(self, Tiles.rounded(fr, 10.0), Tiles.GROUT.lerp(Tiles.BISQUE, 0.4) if locked else Tiles.GROUT)
		for c in board.w * board.h:
			var r := Rect2(origin + Vector2(c % board.w, c / board.w) * cell, Vector2.ONE * cell)
			Tiles.draw_cell(self, r, Tiles.BISQUE)
			if locked:
				continue
			if board.blocked[c]:
				Tiles.draw_stone(self, r, false)
				continue
			var t := board.tile_at[c]
			if t < 0 or (cleared and not Rules.is_original(board, t)):
				continue
			var h: int = board.init_hp[t]
			var m: int = board.mix_color[t]
			var lk: Dictionary
			if h >= 2:
				var under := Tiles.PIGMENTS[board.under_color[t]]
				if board.under_color[t] == board.tile_color[t]:
					under = under.darkened(0.3)
				lk = Tiles.look(Tiles.PIGMENTS[board.tile_color[t]], under, null, 2)
			else:
				lk = Tiles.look(Tiles.PIGMENTS[board.under_color[t]], Tiles.PIGMENTS[board.under_color[t]], Tiles.PIGMENTS[m] if m >= 0 else null, 1, Rules.is_original(board, t))
			Tiles.draw_tile(self, r, lk)
		var title_col := UiTheme.GOLD_BRIGHT if hot else (Color(MUTED.r, MUTED.g, MUTED.b, 0.52) if locked else INK)
		draw_string(UiTheme.FONT_BOLD, Vector2(4.0, area.end.y + 22.0), level_title, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, 13, title_col)
		if cleared:
			draw_string(FONT_REG, Vector2(4.0, area.end.y + 38.0), "✓ " + meta_text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, 11, MUTED)
		elif locked:
			draw_string(FONT_REG, Vector2(4.0, area.end.y + 38.0), meta_text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, 11, Color(MUTED.r, MUTED.g, MUTED.b, 0.45))
		elif is_extra:
			draw_string(FONT_REG, Vector2(4.0, area.end.y + 38.0), "Extra", HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, 11, MUTED)


func setup(level_data: LevelData, save_data) -> void:
	data = level_data
	save = save_data
	_build()


## Rebuild the gallery wall (after a clear or a language change) and put focus on `focus_index`
## (-1: the first painting not yet restored; -2: leave focus where it is).
func refresh(focus_index := -1) -> void:
	for child in _list.get_children():
		_list.remove_child(child) # at once: old rows must not count in scroll length
		child.queue_free()
	_buttons.clear()
	_title_sub.text = Strings.t("title_sub")
	_rec.visible = save.tester != "" and rec_on
	_rec.text = "%s · %s" % [Strings.t("rec"), save.tester]
	_keys.text = Strings.t("select_keys")
	_lang.text = Strings.t("lang_button")
	_sight.text = Strings.t("sight")
	_sound.text = Strings.t("sound")
	_sight.set_pressed_no_signal(save.sight)
	_sound.set_pressed_no_signal(save.sound)
	for ch in data.chapters:
		var mains := data.mains_of(ch)
		var done := mains.filter(func(d): return save.cleared(d.id)).size()
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 12)
		var ch_title := _label(20, INK, "%d · %s" % [data.chapter_number(ch), Strings.field(ch, "name")])
		ch_title.add_theme_font_override("font", UiTheme.FONT_BOLD)
		head.add_child(ch_title)
		head.add_child(_label(15, GOLD if done == mains.size() else MUTED, "%d/%d" % [done, mains.size()]))
		_list.add_child(head)

		var rail_group := VBoxContainer.new()
		rail_group.add_theme_constant_override("separation", 0)
		_list.add_child(rail_group)

		var rail := ColorRect.new()
		rail.custom_minimum_size.y = 2
		rail.color = Color(0.76, 0.62, 0.39, 0.34)
		rail_group.add_child(rail)

		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 14)
		row.add_theme_constant_override("v_separation", 16)
		rail_group.add_child(row)
		for i in data.levels.size():
			var def: Dictionary = data.levels[i]
			if def.chapter == ch.id:
				row.add_child(_level_button(i, def))
		var gap := Control.new()
		gap.custom_minimum_size.y = 14
		_list.add_child(gap)
	if focus_index == -2:
		return # (a settings change: focus stays on the setting)
	var target: Button = _buttons.get(focus_index, _first_open_button())
	if target:
		target.grab_focus.call_deferred()


func _first_open_button() -> Button:
	for i in data.levels.size():
		if not save.cleared(data.levels[i].id) and not data.is_locked(data.levels[i], save):
			return _buttons.get(i)
	return _buttons.get(0)


func _level_button(i: int, def: Dictionary) -> Button:
	var b := BoardCard.new()
	var locked := data.is_locked(def, save)
	var is_extra: bool = def.get("extra", false)
	var title := Strings.field(def, "name")
	if is_extra:
		title = "%s · %s" % [Strings.t("extra"), title]
	var cleared: bool = save.cleared(def.id)
	var meta: String
	if locked:
		meta = Strings.t("locked")
		var parent := data.index_of(String(def.get("parent", "")))
		if parent >= 0:
			b.tooltip_text = Strings.t("unlock_hint", {"name": Strings.field(data.levels[parent], "name")})
	elif cleared:
		meta = Strings.t("cleared")
	else:
		meta = " "
	b.text = "%s\n%s" % [title, meta]
	b.level_title = title
	b.meta_text = meta
	b.cleared = cleared
	b.locked = locked
	b.is_extra = is_extra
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
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	margin.add_child(col)

	var header := HFlowContainer.new() # the settings drop under the title on a narrow screen
	header.add_theme_constant_override("v_separation", 8)
	col.add_child(header)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	var main_title := _label(38, INK, "CROSS TILES") # working title (2026-12-07)
	main_title.add_theme_font_override("font", UiTheme.FONT_BOLD)
	titles.add_child(main_title)
	_title_sub = _label(16, GOLD)
	titles.add_child(_title_sub)
	_rec = _label(14, UiTheme.BAD)
	_rec.visible = false
	titles.add_child(_rec)
	var settings := HBoxContainer.new()
	settings.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	settings.add_theme_constant_override("separation", 10)
	header.add_child(settings)
	_lang = Button.new()
	_lang.pressed.connect(func():
		Strings.lang = "en" if Strings.lang == "ko" else "ko"
		save.lang = Strings.lang
		settings_changed.emit())
	_sight = CheckButton.new()
	_sight.toggled.connect(func(on):
		save.sight = on
		settings_changed.emit())
	_sound = CheckButton.new()
	_sound.toggled.connect(func(on):
		save.sound = on
		settings_changed.emit())
	for c in [_lang, _sight, _sound]:
		c.add_theme_font_size_override("font_size", 15)
		settings.add_child(c)

	var header_rule := ColorRect.new()
	header_rule.custom_minimum_size.y = 1
	header_rule.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.25)
	col.add_child(header_rule)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	col.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	_scroll.add_child(_list)
	_keys = _label(12, Color(MUTED.r, MUTED.g, MUTED.b, 0.55))
	_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_keys)
	var fit_keys := func(): _keys.visible = get_window().content_scale_factor <= 1.0
	fit_keys.call()
	get_tree().root.size_changed.connect(fit_keys)
