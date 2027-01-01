extends Control
## The end of the demo (2027-01-01): once every main board of the demo is cleared, the regions it leaves out stand side
## by side, a tall window on each one's painting (art/soul/bg_<kind>.png) with its weather, and in each a spirit still
## in its stone. They light up one after another, a note of the spirit's own voice each; then the way out is offered.
## A press while they light up shows them all at once. Reached from the last constellation, or off the right side of
## the demo's last region (level_select.gd).

signal map_requested
signal title_requested
signal sound(name: String, pitch: float)
signal logged(type: String, event: Dictionary)

const Strings := preload("res://scripts/ui/strings.gd")
const Kit := preload("res://scripts/ui/pixel_kit.gd")
const PixelStage := preload("res://scripts/ui/pixel_stage.gd")
const Art := preload("res://scripts/game/region_art.gd")
const BoardScene := preload("res://scripts/game/board_scene.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")

## The Steam page. Empty until there is one: the wishlist button is only there with it.
static var store_url := ""

const TOP := 37         ## the windows, art pixels
const TALL := 78
const GAP := 2
const MARGIN := 4
const STONE_Y := 64     ## where a stone stands in its window
## What a window looks at: every painting has its ruin in the middle, at the top; the volcano's crater is beside it.
const MIDDLE := {"volcano": 158}
const FIRST_AT := 1.0   ## seconds: the first window lights up...
const EVERY := 0.5      ## ...the next ones this much later each...
const LIGHT := 0.7      ## ...and each one takes this long
const TUNE := [1.0, 1.125, 1.25, 1.5, 1.6875, 2.0, 2.25] ## the notes go up a pentatonic scale

var pace := 1.0         ## scales the lighting up (tests run it fast)
var revealed := false

var _regions := []      ## the regions left out (region_art.gd)
var _stage: PixelStage
var _view: Control
var _after: Array[Control] = []  ## what comes once every window is lit
var _wishlist: Button
var _map: Button
var _title: Button
var _time := 0.0
var _rung := 0


## `rest`: the places in the chapter list of the regions the demo leaves out (level_data.gd).
func setup(rest: Array) -> void:
	for i in rest:
		_regions.append(Art.region(i))
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage = PixelStage.new(false)
	add_child(_stage)
	var f := _stage.frame
	_view = Control.new()
	_view.size = Vector2(Kit.FW, Kit.FH)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.draw.connect(_draw_view)
	f.add_child(_view)
	_line(Strings.t("end_here"), 4, false, Kit.GOLD)
	_line(Strings.t("end_rest", {"n": _regions.size()}), 21, true, Kit.INK)
	_after.append(_line(Strings.t("end_full"), 119, true, Kit.GOLD))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	row.position = Vector2(0, 136)
	row.size = Vector2(Kit.FW, 19)
	f.add_child(row)
	_after.append(row)
	if store_url != "":
		_wishlist = _button(row, "wishlist", func():
			logged.emit("wishlist", {})
			OS.shell_open(store_url))
	_map = _button(row, "to_map", func(): map_requested.emit())
	_title = _button(row, "to_title", func(): title_requested.emit())
	for c in _after:
		c.hide()


func _line(text: String, y: int, small: bool, col: Color) -> Label:
	var l := PixelStage.label(text, small, col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.frame.add_child(l)
	l.position = Vector2(0, y)
	l.size = Vector2(Kit.FW, 14) # (only now: before, it was as wide as its text in another font)
	return l


func _button(row: Control, key: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = Strings.t(key)
	b.pressed.connect(on_press)
	row.add_child(b)
	return b


func _process(delta: float) -> void:
	_time += delta / pace
	while _rung < _regions.size() and _time >= FIRST_AT + _rung * EVERY:
		if not revealed:
			sound.emit(Sfx.NOTES[_regions[_rung].spirit], TUNE[_rung % TUNE.size()])
		_rung += 1
	if not revealed and _time >= _all_lit():
		_reveal()
	_view.queue_redraw()


func _all_lit() -> float:
	return FIRST_AT + (_regions.size() - 1) * EVERY + LIGHT


func _reveal() -> void:
	revealed = true
	_time = maxf(_time, _all_lit())
	for c in _after:
		c.show()
	(_wishlist if _wishlist else _title).grab_focus()


## Read before the buttons see it. A, Enter, a click or a tap while the windows light up: all of them at once.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("menu") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("undo"): # (undo: the pad's B)
		get_viewport().set_input_as_handled()
		map_requested.emit()
	elif not revealed and (event.is_action_pressed("ui_accept")
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)):
		get_viewport().set_input_as_handled()
		_reveal()


# ---------- drawing ----------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Kit.LETTERBOX)


func _draw_view() -> void:
	var n := _regions.size()
	var wide := (Kit.FW - 2 * MARGIN - (n - 1) * GAP) / n
	var left := (Kit.FW - n * wide - (n - 1) * GAP) / 2
	for k in n:
		_draw_window(_regions[k], k, Rect2i(left + k * (wide + GAP), TOP, wide, TALL))


func _draw_window(R: Dictionary, k: int, at: Rect2i) -> void:
	var lit := clampf((_time - FIRST_AT - k * EVERY) / LIGHT, 0.0, 1.0)
	var bg: String = "bg" if R.kind == "forest" else "bg_" + R.kind
	var from := Vector2i(MIDDLE.get(R.kind, Kit.FW / 2) - at.size.x / 2, 0)
	_view.draw_texture_rect_region(Kit.sprite(bg), Rect2(at), Rect2(from, at.size))
	var put := func(x: int, y: int, col: Color) -> void:
		var p := Vector2i(x, y) - from
		if p.x >= 0 and p.y >= 0 and p.x < at.size.x and p.y < at.size.y:
			_view.draw_rect(Rect2(at.position + p, Vector2.ONE), col)
	if lit > 0.0:
		BoardScene.weather(R.kind, _time, put)
		if R.kind == "coast":
			for d in BoardScene.rain(_time):
				BoardScene.drop(d, put)
	if lit < 1.0:
		_view.draw_texture_rect(Kit.shade_tile(roundi(16.0 - 12.0 * lit - 4.0 * lit * lit), Kit.LETTERBOX), Rect2(at), true)
	# the stone: its spirit shows through before its window is lit
	var mid := Vector2i(at.position.x + at.size.x / 2, at.position.y + STONE_Y)
	var slab := Kit.sprite("slab")
	if lit > 0.3:
		_view.draw_texture(slab, Vector2(mid.x - (slab.get_width() >> 1), mid.y - roundi(slab.get_height() * 0.42)))
	if lit > 0.0:
		if sin(_time * 1.6 + k * 1.3) > -0.4:
			_view.draw_texture(Kit.glow_icon(R.spirit), Vector2(mid.x - 14, mid.y - 7))
		_view.draw_texture(Kit.stone_icon([R.spirit]), Vector2(mid - Kit.ICON_ANCHOR))
