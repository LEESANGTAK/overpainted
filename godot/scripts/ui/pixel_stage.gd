extends Control
## A screen laid out in art pixels: `frame` is a 256x160 Control (pixel_kit.gd FW x FH) scaled to the
## largest whole number of screen pixels per art pixel and centred, the rest letterboxed. Children of
## `frame` are ordinary Controls (buttons, labels, containers) in art-pixel units; with nearest filtering
## and the Galmuri font they stay on the pixel grid. Focus, the gamepad and the mouse work as anywhere.
##
## `with_backdrop`: the night clearing behind (off when something else draws it, such as a SoulView).

const Kit := preload("res://scripts/ui/pixel_kit.gd")

var frame: Control
var with_backdrop := true
var _bg: TextureRect


func _init(backdrop := true) -> void:
	with_backdrop = backdrop
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame = Control.new()
	frame.size = Vector2(Kit.FW, Kit.FH)
	frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.theme = Kit.theme()
	if with_backdrop:
		_bg = TextureRect.new()
		_bg.texture = Kit.texture(Kit.backdrop())
		_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(_bg)
	add_child(frame)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(layout)
	get_tree().root.size_changed.connect(layout)
	layout()


func _draw() -> void:
	if with_backdrop:
		draw_rect(Rect2(Vector2.ZERO, size), Kit.LETTERBOX)


## Control units per art pixel.
func art_scale() -> float:
	return frame.scale.x


func layout() -> void:
	if not is_inside_tree():
		return
	var f := Kit.fit(self)
	frame.position = f[0]
	frame.scale = Vector2.ONE * f[1]
	queue_redraw()


## A Label in the pixel font (`small`: Galmuri9 at 10 px).
static func label(text := "", small := false, col := Kit.INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Kit.FONT_SMALL if small else Kit.FONT)
	l.add_theme_font_size_override("font_size", Kit.SIZE_SMALL if small else Kit.SIZE)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## The mark of a playtest build that is recording. A long name ends in "..." at `width`, so the mark
## never runs under a button.
static func rec_label(at: Vector2, width: float) -> Label:
	var l := label("", true, Kit.BAD)
	l.position = at
	l.size = Vector2(width, 12)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.visible = false
	return l


## A square button with a 10x10 pixel icon.
static func icon_button(rects: Array, on_press: Callable) -> Button:
	var b := Button.new()
	b.icon = Kit.icon(rects, Kit.GOLD)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(16, 16)
	b.add_theme_constant_override("h_separation", 0)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb: StyleBoxTexture = Kit.theme().get_stylebox(st, "Button").duplicate()
		sb.content_margin_left = 3
		sb.content_margin_right = 3
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(on_press)
	return b
