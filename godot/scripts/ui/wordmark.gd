extends Control
## Title lettering on the same 256 x 160 pixel grid as the clearing.
const Kit := preload("res://scripts/ui/pixel_kit.gd")
const GOLD := Color("#eeb976")
const LIGHT := Color("#fff5cb")
const NIGHT := Color("#100f20")
const LETTERS := {
	"W": ["100000001","100000001","100010001","100010001","010101010","010101010","010101010","001000100","001000100"],
	"H": ["10001","10001","10001","11111","10001","10001","10001"],
	"E": ["11111","10001","10000","11110","10000","10001","11111"],
	"R": ["11110","10001","10001","11110","10100","10010","10001"],
	"L": ["111000","010000","010000","010000","010000","010000","010000","010001","111111"],
	"I": ["111","010","010","010","010","010","111"],
	"G": ["01110","10001","10000","10111","10001","10001","01110"],
	"T": ["11111","10101","00100","00100","00100","00100","01110"],
	"S": ["01111","10001","10000","01110","00001","10001","11110"],
	"M": ["1000001","1100011","1100011","1010101","1010101","1001001","1000001","1000001","1000001"],
	" ": ["000"],
}

var title := ""
var _time := 0.0
var _latin: TextureRect
var _korean: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(Kit.FW, 44)
	_latin = TextureRect.new()
	_latin.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_latin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_latin)
	_korean = Label.new()
	_korean.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_korean.add_theme_font_override("font", Kit.FONT)
	_korean.add_theme_font_size_override("font_size", Kit.SIZE)
	_korean.add_theme_color_override("font_color", LIGHT)
	_korean.add_theme_color_override("font_shadow_color", Color("#966143"))
	_korean.add_theme_constant_override("shadow_offset_x", 0)
	_korean.add_theme_constant_override("shadow_offset_y", 1)
	_korean.add_theme_color_override("font_outline_color", NIGHT)
	_korean.add_theme_constant_override("outline_size", 1)
	_korean.scale = Vector2(2, 2)
	_korean.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_korean.size = Vector2(Kit.FW / 2, 16)
	_korean.position.y = 12
	add_child(_korean)


func set_title(value: String) -> void:
	if title == value:
		return
	title = value
	var latin := title.to_upper()
	_latin.visible = true
	for letter in latin:
		if not LETTERS.has(letter):
			_latin.hide()
			break
	_korean.visible = not _latin.visible
	if _korean.visible:
		_korean.text = title
		return
	# Small capitals share a baseline, with taller initials for the three words.
	var im := Image.create_empty(Kit.FW, 24, false, Image.FORMAT_RGBA8)
	var left := 1
	for letter in latin:
		if letter == " ":
			left += 9
			continue
		var rows: Array = LETTERS[letter]
		var h := rows.size() * 2
		var w: int = rows[0].length() * 2
		for y in h:
			var row: String = rows[y / 2]
			for x in w:
				if row[x / 2] == "1":
					im.set_pixel(left + x, 20 - h + y, LIGHT.lerp(GOLD, pow(float(y) / h, 2.0)))
		left += w + 2
	var shadow := Image.create_empty(left, 24, false, Image.FORMAT_RGBA8)
	for y in range(2, 20):
		for x in range(1, left - 1):
			if im.get_pixel(x, y).a > 0:
				shadow.fill_rect(Rect2i(x - 1, y - 1, 3, 5), NIGHT)
	var rect := Rect2i(0, 0, left, 21)
	var bevel := im.duplicate() as Image
	bevel.fill_rect(Rect2i(0, 0, left, 21), Color("#905344"))
	shadow.blit_rect_mask(bevel, im, rect, Vector2i(0, 2))
	shadow.blend_rect(im, rect, Vector2i.ZERO)
	_latin.texture = ImageTexture.create_from_image(shadow)
	_latin.position = Vector2((Kit.FW - shadow.get_width()) / 2, 13)


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_time += delta
		queue_redraw()


func _draw() -> void:
	# Opposite rays meet over the title, like a strike on the board.
	for side in [-1, 1]:
		for d in range(6, 49):
			draw_rect(Rect2(128 + side*d, 8, 1, 1), Color(GOLD, (49 - d) / 60.0))
		for d in [12, 27, 55, 86]:
			var y := 8 if d < 50 else (6 if d == 55 else 10)
			_star(128 + d * side, y, 1 if d == 27 or d == 55 else 0, d)
	_star(128, 8, 4, 0)


func _star(x: int, y: int, r: int, phase: int) -> void:
	var k := 0.5 + 0.5 * sin(_time * 2.2 + phase)
	var color := GOLD.lerp(LIGHT, k)
	for i in range(-r, r + 1):
		var half := maxi(0, r / 2 - absi(i))
		draw_rect(Rect2(x - half, y + i, 1 + half * 2, 1), color)
	draw_rect(Rect2(x - r, y, 2 * r + 1, 1), color)
	draw_rect(Rect2(x, y, 1, 1), Color.WHITE)
