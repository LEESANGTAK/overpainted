extends Control
## A single low-resolution capture gives both alphabets the same particle animation.
const Wordmark := preload("res://scripts/ui/wordmark.gd")
const OFFSET := Vector2(0, 49)
signal finished

var logo := Wordmark.new()
var _plate := SubViewport.new()
var _pixels := PackedVector2Array()
var _age := 0.0
var _rate := 1.0


func _ready() -> void:
	size = Vector2(256, 160)
	z_index = 3
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	_plate.size = Vector2i(256, 44)
	_plate.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_plate.transparent_bg = true
	_plate.disable_3d = true
	_plate.gui_disable_input = true
	_plate.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_plate)
	_plate.add_child(logo)
	hide()


func begin(short_version: bool) -> void:
	_rate = 1.6 if short_version else 1.0
	show()
	if DisplayServer.get_name() == "headless":
		return
	_plate.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if not visible:
		return
	var image := _plate.get_texture().get_image()
	for y in image.get_height():
		for x in image.get_width():
			var color := image.get_pixel(x, y)
			if color.a > 0.5 and color.g > 0.5:
				_pixels.append(Vector2(x, y) + OFFSET)


func finish() -> void:
	if visible:
		hide()
		_pixels.clear()
		finished.emit()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		get_viewport().set_input_as_handled()
		finish()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_age += delta * _rate
	if _age >= 3.5:
		finish()
	else:
		queue_redraw()


func _draw() -> void:
	var curtain := 1.0 - smoothstep(2.25, 3.43, _age)
	for y in 80:
		var c := Color("#040914").lerp(Color("#102a47"), sin(PI*y/80.0))
		draw_rect(Rect2(0, y*2, 256, 2), Color(c, curtain))
	for i in 84:
		var a := 0.35 + 0.3 * sin(_age*2.7 + i*2.2)
		draw_rect(Rect2(i*71%256, i*i*37%157, 1, 1), Color(0.9, 0.96, 1, a * curtain))
	var solid := smoothstep(0.94, 1.2, _age) * (1.0 - smoothstep(2.0, 2.23, _age))
	if solid > 0:
		draw_texture(_plate.get_texture(), OFFSET, Color(1,1,1,solid))
	if solid >= 1:
		return
	for i in _pixels.size():
		var p := _pixels[i]
		var seed := float(i*337%997) / 997.0
		var start := 0.12 + seed * 0.42
		var gather := smoothstep(start, start + 0.63, _age)
		var scatter := smoothstep(2.0 + seed*0.32, 3.05 + seed*0.42, _age)
		var from := Vector2(i*53%256, int(seed*160))
		var to := Vector2(i*97%256, int(46 * fmod(i*0.618034,1.0)))
		var at := from.lerp(p, gather).lerp(to, scatter)
		at.x += sin(gather*PI) * 13.0 * sin(i * 1.37)
		at.y -= sin(scatter*PI) * (i%15)
		var a := (1.0 - solid) * (0.12 + 0.88*gather) * (1.0 - scatter)
		draw_rect(Rect2(at.round(), Vector2.ONE), Color(1, 0.67 + seed*0.32, 0.34 + seed*0.49, a))
