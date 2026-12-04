extends RefCounted
## Gallery UI theme for The Overpainted: dark twilight slate, warm parchment ink,
## and muted antique gold borders replacing Godot's default grey controls.

const BG_DEEP := Color("#10141d")
const BG_MID := Color("#181e2c")
const INK := Color("#f2e8d2")
const INK_DIM := Color("#9c9383")
const GOLD := Color("#c6a46c")
const GOLD_BRIGHT := Color("#e0c088")
const GOLD_DIM := Color("#7d6847")
const BAD := Color("#d98870")
const CARD_BG := Color("#1b1f29")

const FONT_BOLD := preload("res://fonts/ui_bold.tres")


class RuleDivider extends Control:
	var rule_width := 160.0

	func _init(w := 160.0) -> void:
		rule_width = w
		custom_minimum_size = Vector2(w, 12.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var y := size.y * 0.5
		var cx := size.x * 0.5
		var half := minf(rule_width * 0.5, size.x * 0.5)
		var gap := 8.0
		var line_col := Color(GOLD.r, GOLD.g, GOLD.b, 0.42)
		if half > gap + 2.0:
			draw_line(Vector2(cx - half, y), Vector2(cx - gap, y), line_col, 1.0, true)
			draw_line(Vector2(cx + gap, y), Vector2(cx + half, y), line_col, 1.0, true)
		var d := 3.2
		var diamond := PackedVector2Array([
			Vector2(cx, y - d), Vector2(cx + d, y),
			Vector2(cx, y + d), Vector2(cx - d, y),
		])
		draw_colored_polygon(diamond, Color(GOLD.r, GOLD.g, GOLD.b, 0.72))


static func _box(bg: Color, border: Color, bw := 1, radius := 3, pad_x := 14, pad_y := 7) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


static func build() -> Theme:
	var t := Theme.new()

	var btn_normal := _box(Color("#191e2a"), Color(GOLD.r, GOLD.g, GOLD.b, 0.35), 1, 3)
	var btn_hover := _box(Color("#222838"), Color(GOLD.r, GOLD.g, GOLD.b, 0.68), 1, 3)
	var btn_pressed := _box(Color("#151923"), Color(GOLD_BRIGHT.r, GOLD_BRIGHT.g, GOLD_BRIGHT.b, 0.8), 1, 3)
	var btn_focus := _box(Color("#202636"), GOLD_BRIGHT, 1, 3)
	var btn_disabled := _box(Color("#141822"), Color(GOLD.r, GOLD.g, GOLD.b, 0.14), 1, 3)

	for kind in ["Button", "OptionButton"]:
		t.set_stylebox("normal", kind, btn_normal)
		t.set_stylebox("hover", kind, btn_hover)
		t.set_stylebox("pressed", kind, btn_pressed)
		t.set_stylebox("focus", kind, btn_focus)
		t.set_stylebox("disabled", kind, btn_disabled)
		t.set_color("font_color", kind, INK)
		t.set_color("font_hover_color", kind, GOLD_BRIGHT)
		t.set_color("font_pressed_color", kind, GOLD_BRIGHT)
		t.set_color("font_focus_color", kind, GOLD_BRIGHT)
		t.set_color("font_disabled_color", kind, Color(INK_DIM.r, INK_DIM.g, INK_DIM.b, 0.55))

	# CheckButton: clean borderless toggle matching quiet settings bar
	var chk_norm := _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3, 10, 6)
	var chk_hover := _box(Color(INK.r, INK.g, INK.b, 0.06), Color(GOLD.r, GOLD.g, GOLD.b, 0.25), 1, 3, 10, 6)
	var chk_focus := _box(Color(INK.r, INK.g, INK.b, 0.06), Color(GOLD.r, GOLD.g, GOLD.b, 0.55), 1, 3, 10, 6)
	t.set_stylebox("normal", "CheckButton", chk_norm)
	t.set_stylebox("hover", "CheckButton", chk_hover)
	t.set_stylebox("pressed", "CheckButton", chk_norm)
	t.set_stylebox("hover_pressed", "CheckButton", chk_hover)
	t.set_stylebox("focus", "CheckButton", chk_focus)
	t.set_stylebox("disabled", "CheckButton", chk_norm)
	t.set_color("font_color", "CheckButton", INK_DIM)
	t.set_color("font_hover_color", "CheckButton", GOLD_BRIGHT)
	t.set_color("font_pressed_color", "CheckButton", GOLD)
	t.set_color("font_hover_pressed_color", "CheckButton", GOLD_BRIGHT)
	t.set_color("font_focus_color", "CheckButton", GOLD_BRIGHT)

	# LineEdit: recessed dark inset with gold focus
	t.set_stylebox("normal", "LineEdit", _box(Color("#121620"), Color(GOLD.r, GOLD.g, GOLD.b, 0.35), 1, 3, 12, 8))
	t.set_stylebox("focus", "LineEdit", _box(Color("#141925"), GOLD_BRIGHT, 1, 3, 12, 8))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(INK_DIM.r, INK_DIM.g, INK_DIM.b, 0.6))
	t.set_color("caret_color", "LineEdit", GOLD_BRIGHT)
	t.set_color("selection_color", "LineEdit", Color(GOLD.r, GOLD.g, GOLD.b, 0.32))

	# VScrollBar: slim transparent track + muted gold grabber
	var sb_track := _box(Color(0, 0, 0, 0.14), Color(0, 0, 0, 0), 0, 4, 3, 3)
	var sb_grab := _box(Color(GOLD.r, GOLD.g, GOLD.b, 0.25), Color(0, 0, 0, 0), 0, 4, 3, 3)
	var sb_grab_hi := _box(Color(GOLD.r, GOLD.g, GOLD.b, 0.48), Color(0, 0, 0, 0), 0, 4, 3, 3)
	t.set_stylebox("scroll", "VScrollBar", sb_track)
	t.set_stylebox("grabber", "VScrollBar", sb_grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", sb_grab_hi)
	t.set_stylebox("grabber_pressed", "VScrollBar", sb_grab_hi)

	# PopupMenu (for OptionButton in editor)
	t.set_stylebox("panel", "PopupMenu", _box(CARD_BG, Color(GOLD.r, GOLD.g, GOLD.b, 0.6), 1, 3, 6, 6))
	t.set_stylebox("hover", "PopupMenu", _box(Color(GOLD.r, GOLD.g, GOLD.b, 0.18), Color(0, 0, 0, 0), 0, 2, 6, 4))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", GOLD_BRIGHT)

	# Tooltips
	var tip_panel := _box(CARD_BG, Color(GOLD.r, GOLD.g, GOLD.b, 0.65), 1, 4, 12, 8)
	tip_panel.shadow_color = Color(0, 0, 0, 0.45)
	tip_panel.shadow_size = 8
	t.set_stylebox("panel", "TooltipPanel", tip_panel)
	t.set_color("font_color", "TooltipLabel", INK)

	return t


static func style_ghost(b: Button) -> void:
	var norm := _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 3, 12, 6)
	var hover := _box(Color(INK.r, INK.g, INK.b, 0.08), Color(GOLD.r, GOLD.g, GOLD.b, 0.22), 1, 3, 12, 6)
	var press := _box(Color(INK.r, INK.g, INK.b, 0.12), Color(GOLD.r, GOLD.g, GOLD.b, 0.35), 1, 3, 12, 6)
	var focus := _box(Color(INK.r, INK.g, INK.b, 0.05), Color(GOLD.r, GOLD.g, GOLD.b, 0.55), 1, 3, 12, 6)
	b.add_theme_stylebox_override("normal", norm)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", press)
	b.add_theme_stylebox_override("focus", focus)
	b.add_theme_stylebox_override("disabled", norm)
	b.add_theme_color_override("font_color", INK_DIM)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_pressed_color", GOLD_BRIGHT)
	b.add_theme_color_override("font_focus_color", INK)
	b.add_theme_color_override("font_disabled_color", Color(INK_DIM.r, INK_DIM.g, INK_DIM.b, 0.4))


static func style_card(p: PanelContainer, pad := 30) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = CARD_BG
	s.border_color = GOLD
	s.set_border_width_all(1)
	s.set_corner_radius_all(4)
	s.set_content_margin_all(pad)
	s.shadow_color = Color(0, 0, 0, 0.55)
	s.shadow_size = 18
	s.shadow_offset = Vector2(0, 8)
	p.add_theme_stylebox_override("panel", s)


static func make_rule(width := 160.0) -> Control:
	return RuleDivider.new(width)
