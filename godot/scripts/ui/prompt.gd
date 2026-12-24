extends TextureRect
## Input-aware prompts in art pixels
## (a 3x5 letter font of our own, so it stays on the grid at any whole-number scale); monochrome like the
## Steam Deck's own buttons, so it never reads as a spirit's colour.
##
## Place it with pin(): `at` is the point it hangs on, `align` which edge of the prompt sits there.

const Kit := preload("res://scripts/ui/pixel_kit.gd")

enum Align { LEFT, CENTER, RIGHT }

## action -> [pad glyph, keyboard key] (controls.gd binds the same)
const GLYPHS := {
	"menu": ["MENU", "ESC"],
	"next_level": ["RB", "PGDN"],
	"prev_level": ["LB", "PGUP"],
	"undo": ["B", "Z"],
	"restart": ["Y", "R"],
	"sight": ["", "V"],
	"tool": ["X", "T"],
	"strike": ["A", "SPACE"],
	"ui_accept": ["A", "ENTER"],
}

## 3x5 letters, rows top to bottom
const FONT3 := {
	"A": ["010", "101", "111", "101", "101"], "B": ["110", "101", "110", "101", "110"],
	"C": ["011", "100", "100", "100", "011"], "D": ["110", "101", "101", "101", "110"],
	"E": ["111", "100", "110", "100", "111"], "G": ["011", "100", "101", "101", "011"],
	"L": ["100", "100", "100", "100", "111"], "N": ["101", "111", "111", "101", "101"],
	"P": ["110", "101", "110", "100", "100"], "R": ["110", "101", "110", "101", "101"],
	"S": ["011", "100", "010", "001", "110"], "T": ["111", "010", "010", "010", "010"],
	"U": ["101", "101", "101", "101", "111"], "V": ["101", "101", "101", "101", "010"], "X": ["101", "101", "010", "101", "101"],
	"Y": ["101", "101", "010", "010", "010"], "Z": ["111", "001", "010", "100", "111"],
}

const FACE := Color("#1d1e28")     ## a button's face (Kit.SLATE_LO)
const RIM := Color("#8a8fa3")      ## its rim (Kit.DIM)
const MARK := Color("#e8e4d8")     ## the letter (Kit.INK)

static var pad := false            ## the last input came from a pad (shared by every prompt)
static var pointer := true
static var touched := false
static var _known := false
static var _cache := {}

var target: Button
var available := true
var action := ""
var align := Align.LEFT
var _at := Vector2.ZERO
var _shown := -1


func _init(act := "") -> void:
	action = act
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stretch_mode = TextureRect.STRETCH_KEEP
	if not _known:
		_known = true
		pad = Input.get_connected_joypads().size() > 0
		pointer = not pad


func _ready() -> void:
	_apply()
	modulate.a = 0.0


## Hang the prompt on `at` (art pixels in the parent), `al` = which of its edges sits there; it is
## centred vertically on at.y.
func pin(at: Vector2, al := Align.LEFT) -> void:
	_at = at
	align = al
	_place()


func _input(event: InputEvent) -> void:
	# A touch also sends an emulated mouse event. Don't let it bring back keycaps.
	if event is InputEventScreenTouch:
		touched = true
		pointer = true
	elif (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		pad = true
		pointer = false
		touched = false
	elif event is InputEventKey and event.pressed:
		pad = false
		pointer = false
		touched = false
	elif event.device != InputEvent.DEVICE_ID_EMULATION and ((event is InputEventMouseButton and event.pressed) or (event is InputEventMouseMotion and event.relative.length() > 2.0)):
		pointer = true
		touched = false
		# Deck trackpads can send mouse motion between pad inputs.
		if event is InputEventMouseButton and Input.get_connected_joypads().is_empty():
			pad = false


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	if _shown != int(pad):
		_apply()
	var hover := target != null and target.is_hovered() and not touched and not pad
	var show_prompt := available and (not pointer or hover) and (target == null or not target.disabled)
	modulate.a = move_toward(modulate.a, 1.0 if show_prompt else 0.0, delta * 8.0)


func _apply() -> void:
	_shown = int(pad)
	var g: Array = GLYPHS.get(action, ["", ""])
	texture = glyph(g[0] if pad else g[1], pad)
	size = texture.get_size() if texture else Vector2.ZERO
	_place()


func _place() -> void:
	var w := size.x
	var x := _at.x - (0.0 if align == Align.LEFT else (w / 2.0 if align == Align.CENTER else w))
	position = Vector2(roundf(x), roundf(_at.y - size.y / 2.0))


## The picture for one glyph: a pad button (a round face for one letter, a pill for LB / RB, the Menu
## button's three lines) or a keyboard key (a keycap).
static func glyph(name: String, is_pad: bool) -> ImageTexture:
	if name == "":
		return null
	var key := ("p:" if is_pad else "k:") + name
	if _cache.has(key):
		return _cache[key]
	var im: Image
	if is_pad and name == "MENU":
		im = _round(11)
		for i in 3:
			for x in range(3, 8):
				im.set_pixel(x, 3 + i * 2, MARK)
	elif is_pad and name.length() == 1:
		im = _round(11)
		_text(im, name, 4, 3)
	else:
		# a pill (LB / RB) or a keycap: the letters with a pixel of room each side
		var tw := name.length() * 4 - 1
		var w := tw + 4
		im = Image.create(w, 9, false, Image.FORMAT_RGBA8)
		im.fill(Color(0, 0, 0, 0))
		for y in 9:
			for x in w:
				var corner := (x == 0 or x == w - 1) and (y == 0 or y == 8)
				if corner and is_pad:
					continue
				var edge := x == 0 or x == w - 1 or y == 0 or y == 8
				if not is_pad and y == 8:
					edge = true # a keycap's thicker bottom lip
				im.set_pixel(x, y, RIM if edge else FACE)
		if not is_pad:
			for x in range(1, w - 1):
				im.set_pixel(x, 7, RIM.darkened(0.35)) # the key's side, under its top
			for corner in [Vector2i(0, 0), Vector2i(w - 1, 0), Vector2i(0, 8), Vector2i(w - 1, 8)]:
				im.set_pixelv(corner, Color(0, 0, 0, 0))
		_text(im, name, 2, 1 if not is_pad else 2)
	var t := ImageTexture.create_from_image(im)
	_cache[key] = t
	return t


static func _round(n: int) -> Image:
	var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
	im.fill(Color(0, 0, 0, 0))
	var c := (n - 1) / 2.0
	for y in n:
		for x in n:
			var d := Vector2(x - c, y - c).length()
			if d <= c + 0.25:
				im.set_pixel(x, y, RIM if d > c - 0.7 else FACE)
	return im


static func _text(im: Image, s: String, x0: int, y0: int) -> void:
	for i in s.length():
		var rows: Array = FONT3.get(s[i], [])
		for y in rows.size():
			for x in 3:
				if rows[y][x] == "1":
					im.set_pixel(x0 + i * 4 + x, y0 + y, MARK)
