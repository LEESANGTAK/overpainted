extends Control
## The Restorer's Gallery Wall: chapters in chronological order with brass picture rails,
## miniature framed paintings (showing restored art once cleared, overpainted canvases before),
## mouse, keyboard, and gamepad focus navigation.

signal level_chosen(index: int)
signal settings_changed

const Strings := preload("res://scripts/ui/strings.gd")
const LevelData := preload("res://scripts/game/level_data.gd")
const Play := preload("res://scripts/game/play.gd")
const UiTheme := preload("res://scripts/ui/theme.gd")
const AtelierBg := preload("res://scripts/ui/atelier_bg.gd")
const Paintings := preload("res://scripts/game/painting_catalog.gd")
const Art := preload("res://scripts/game/canvas_art.gd")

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


class PaintingCard extends Button:
	var level_title := ""
	var meta_text := ""
	var cleared := false
	var locked := false
	var is_extra := false
	var painting_tex: Texture2D
	var painting_crop := Rect2(0, 0, 1, 1)
	var dab_colors: Array[Color] = []
	var seed_id := 0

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
		var frame_w := 156.0
		var frame_h := 112.0
		var fx := (size.x - frame_w) * 0.5
		var fy := 14.0
		var frame_rect := Rect2(fx, fy, frame_w, frame_h)
		var hot := (is_hovered() or has_focus()) and not locked

		# Hanging brass wires up to the chapter gallery rail
		var wire_col := Color(0.84, 0.71, 0.46, 0.52 if hot else 0.28)
		draw_line(Vector2(fx + 22.0, 0.0), Vector2(fx + 22.0, fy), wire_col, 1.0, true)
		draw_line(Vector2(fx + frame_w - 22.0, 0.0), Vector2(fx + frame_w - 22.0, fy), wire_col, 1.0, true)

		# Warm spotlight glow on hover or keyboard/pad focus
		if hot:
			for i in 4:
				draw_rect(frame_rect.grow(3.0 + float(i) * 3.5), Color(0.95, 0.80, 0.48, 0.07))

		# Wall drop shadow beneath miniature frame
		for i in 4:
			var k := float(i)
			draw_rect(Rect2(frame_rect.position + Vector2(0, 3.0 + k * 2.0), frame_rect.size).grow(k * 1.8), Color(0, 0, 0, 0.11))

		# Carved mitered walnut miniature frame
		var border := 8.0
		var art_rect := frame_rect.grow(-border)
		var o0 := frame_rect.position
		var o1 := Vector2(frame_rect.end.x, frame_rect.position.y)
		var o2 := frame_rect.end
		var o3 := Vector2(frame_rect.position.x, frame_rect.end.y)
		var i0 := art_rect.position
		var i1 := Vector2(art_rect.end.x, art_rect.position.y)
		var i2 := art_rect.end
		var i3 := Vector2(art_rect.position.x, art_rect.end.y)
		draw_colored_polygon(PackedVector2Array([o0, o1, i1, i0]), Color("#5b432e"))
		draw_colored_polygon(PackedVector2Array([o0, i0, i3, o3]), Color("#493524"))
		draw_colored_polygon(PackedVector2Array([o1, o2, i2, i1]), Color("#3c2b1d"))
		draw_colored_polygon(PackedVector2Array([i3, i2, o2, o3]), Color("#2e2016"))
		var seam := Color(0.08, 0.05, 0.03, 0.45)
		draw_line(o0, i0, seam, 1.0, true)
		draw_line(o1, i1, seam, 1.0, true)
		draw_line(o2, i2, seam, 1.0, true)
		draw_line(o3, i3, seam, 1.0, true)
		var rim_col := UiTheme.GOLD_BRIGHT if hot else Color(GOLD.r, GOLD.g, GOLD.b, 0.65 if cleared else (0.16 if locked else 0.30))
		draw_rect(frame_rect, Color(0.06, 0.04, 0.03, 0.72), false, 1.2)
		draw_rect(art_rect.grow(1.5), rim_col, false, 1.2)

		# Artwork inside the frame
		if cleared:
			if painting_tex != null:
				var src := Paintings.source_rect(painting_tex.get_size(), art_rect.size, painting_crop)
				draw_texture_rect_region(painting_tex, art_rect, src)
			else:
				draw_rect(art_rect, Color("#9e8970"))
				draw_circle(art_rect.get_center() - Vector2(0, 6), art_rect.size.y * 0.28, Color("#c7b296", 0.55))
			# Subtle top/left inner frame shadow
			draw_line(i0 + Vector2(0, 1.5), i1 + Vector2(0, 1.5), Color(0.05, 0.03, 0.02, 0.25), 3.0)
			draw_line(i0 + Vector2(1.5, 0), i3 + Vector2(1.5, 0), Color(0.05, 0.03, 0.02, 0.25), 3.0)
		elif locked:
			draw_rect(art_rect, Color("#1e1c1a"))
			draw_line(art_rect.position + Vector2(8, 8), art_rect.end - Vector2(8, 8), Color(1, 1, 1, 0.03), 1.0)
			var lc := art_rect.get_center()
			draw_arc(lc - Vector2(0, 4), 5.0, PI, TAU, 12, Color(GOLD.r, GOLD.g, GOLD.b, 0.45), 1.4, true)
			draw_rect(Rect2(lc - Vector2(6.5, 3.0), Vector2(13, 10)), Color(GOLD.r, GOLD.g, GOLD.b, 0.35), false, 1.4)
		else:
			# Open painting waiting to be restored: the grey-umber overpaint + faint hint + mini oil dabs
			draw_rect(art_rect, Color("#857a69"))
			if painting_tex != null:
				var src := Paintings.source_rect(painting_tex.get_size(), art_rect.size, painting_crop)
				draw_texture_rect_region(painting_tex, art_rect, src, Color(1, 1, 1, 0.10))
			var rng := Art.make_rng(seed_id)
			var spots := [Vector2(0.28, 0.32), Vector2(0.72, 0.34), Vector2(0.36, 0.70), Vector2(0.68, 0.68)]
			var count := mini(dab_colors.size(), spots.size())
			for i in count:
				var p := art_rect.position + Vector2(
					(spots[i].x + (rng.randf() - 0.5) * 0.08) * art_rect.size.x,
					(spots[i].y + (rng.randf() - 0.5) * 0.08) * art_rect.size.y
				)
				# a small flat knife dab, as on the board (no shine)
				draw_set_transform(p, (rng.randf() - 0.5) * 0.3, Vector2.ONE)
				draw_rect(Rect2(-5.5, -5.0, 11.0, 10.0), dab_colors[i])
				draw_rect(Rect2(3.0, -5.0, 2.5, 10.0), Color(1, 1, 1, 0.08))
				draw_set_transform_matrix(Transform2D.IDENTITY)

		draw_rect(art_rect, Color(0, 0, 0, 0.48), false, 1.0)

		# Museum wall plaque below the frame
		var title_col := UiTheme.GOLD_BRIGHT if hot else (Color(MUTED.r, MUTED.g, MUTED.b, 0.52) if locked else INK)
		draw_string(UiTheme.FONT_BOLD, Vector2(4.0, frame_rect.end.y + 20.0), level_title, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, 13, title_col)
		if cleared:
			var sub_col := UiTheme.GOLD_BRIGHT if hot else GOLD
			draw_string(FONT_REG, Vector2(4.0, frame_rect.end.y + 36.0), "◆ " + meta_text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, 11, sub_col)
		elif locked:
			draw_string(FONT_REG, Vector2(4.0, frame_rect.end.y + 36.0), meta_text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, 11, Color(MUTED.r, MUTED.g, MUTED.b, 0.45))
		elif is_extra:
			draw_string(FONT_REG, Vector2(4.0, frame_rect.end.y + 36.0), "Extra", HORIZONTAL_ALIGNMENT_CENTER, size.x - 8.0, 11, Color(GOLD.r, GOLD.g, GOLD.b, 0.72))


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


static func _sample_dab_colors(def: Dictionary) -> Array[Color]:
	var out: Array[Color] = []
	var seen := {}
	for row in def.get("rows", []):
		for idx in String(row).length():
			var code := String(row).unicode_at(idx) - 65
			if code >= 0 and code < Art.PIGMENTS.size() and not seen.has(code):
				seen[code] = true
				out.append(Art.PIGMENTS[code])
				if out.size() >= 4:
					return out
	if out.is_empty():
		out.append(Art.PIGMENTS[0])
	return out


func _level_button(i: int, def: Dictionary) -> Button:
	var b := PaintingCard.new()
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
	b.seed_id = hash(def.id)
	b.dab_colors = _sample_dab_colors(def)
	var p_entry := Paintings.get_entry(def.id)
	if not p_entry.is_empty():
		b.painting_tex = Paintings.load_texture(def.id)
		b.painting_crop = p_entry.crop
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
	var main_title := _label(38, INK, "THE OVERPAINTED")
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
