extends Control
## The game's first moment: in the night two lights drift toward each other, and where they meet a star is
## lit whose light brings out the title. Then the grove brightens round it, and the title simply stays: this
## node is also the menu's title once the scene is over (`playing` false).
## Slow and still on purpose (designer, 2026-12-22: the swarm of particles before this felt fidgety).
## Any press skips it.
const Wordmark := preload("res://scripts/ui/wordmark.gd")
const REVEAL := preload("res://art/soul/title_reveal.gdshader")
const OFFSET := Vector2(0, 49)
const MEET := Vector2(128, 57) ## the star over the title (wordmark.gd)
const SPREAD := 1.7            ## seconds the light takes to reach the title's ends
const GLOW := 0.38           ## what stays of the star's swell behind the title
const REACH := 184.0           ## (the shader's units: past both ends of the title)
const LEAVE := 1.5             ## seconds the night takes to lift off the grove
const GOLD := Color("#ffc874")
const LIGHT := Color("#fff5cb")

signal lifting   ## the grove begins to show
signal finished

var logo := Wordmark.new()
var _plate := SubViewport.new()
var _title := TextureRect.new()
var _halo := GradientTexture2D.new()
var playing := false
var _age := 0.0
var _lifted := false
# the first launch; begin() shortens the way there, never the pace
var _start := 0.5      ## the lights set out...
var _meet := 2.9       ## ...and meet
var _rest := 4.9       ## the title has been read: the night lifts
var _from := 138.0     ## how far out the lights set out


func _ready() -> void:
	size = Vector2(256, 160)
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_NEAREST
	_plate.size = Vector2i(256, 44)
	_plate.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	_plate.transparent_bg = true
	_plate.disable_3d = true
	_plate.gui_disable_input = true
	_plate.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_plate)
	_plate.add_child(logo)
	_title.texture = _plate.get_texture()
	_title.position = OFFSET
	_title.mouse_filter = MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = REVEAL
	_title.material = mat
	add_child(_title)
	_halo.width = 64
	_halo.height = 64
	_halo.fill = GradientTexture2D.FILL_RADIAL
	_halo.fill_from = Vector2(0.5, 0.5)
	_halo.fill_to = Vector2(1, 0.5)
	_halo.gradient = Gradient.new()
	_halo.gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	_halo.gradient.colors = PackedColorArray([GOLD, Color(GOLD, 0.3), Color(GOLD, 0.0)])


func begin(short_version: bool) -> void:
	if short_version:
		_start = 0.1
		_meet = 1.4
		_rest = 3.2
		_from = 70.0
	playing = true
	z_index = 3 # over the menu until the night lifts
	_step_title()


func finish() -> void:
	z_index = 0
	_title.material.set_shader_parameter("reach", REACH)
	queue_redraw()
	if playing:
		playing = false
		finished.emit()


func _input(event: InputEvent) -> void:
	if not playing or not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		get_viewport().set_input_as_handled()
		finish()


func _process(delta: float) -> void:
	if not playing or not is_visible_in_tree():
		return
	_age += minf(delta, 0.05) # (a slow first frame must not swallow the opening)
	if _age >= _rest and not _lifted:
		_lifted = true
		lifting.emit()
	if _age >= _rest + LEAVE:
		finish()
		return
	_step_title()
	queue_redraw()


func _step_title() -> void:
	var u := clampf((_age - _meet) / SPREAD, 0.0, 1.0)
	_title.material.set_shader_parameter("reach", sin(u * PI / 2.0) * REACH)


## Where a light is, `side` -1 or 1: a long, shallow curve that slows as it arrives.
func _light(side: int, t: float) -> Vector2:
	var u := clampf((t - _start) / (_meet - _start), 0.0, 1.0)
	var e := u * u * (3.0 - 2.0 * u)
	var out := (1.0 - e) * _from
	return MEET + Vector2(side * out, side * sin(out * 0.032) * 9.0)


func _glow(at: Vector2, extent: Vector2, a: float) -> void:
	draw_texture_rect(_halo, Rect2((at - extent).round(), extent * 2.0), false, Color(1, 1, 1, a))


func _star_glow(k: float, spread: float) -> void:
	_glow(MEET, Vector2(26, 26), 0.55 * k)
	_glow(MEET + Vector2(0, 10), Vector2(30 + 100 * spread, 34), 0.26 * k)


func _draw() -> void:
	if not playing:
		_star_glow(GLOW, 1.0)
		return
	var night := 1.0 - smoothstep(_rest, _rest + LEAVE, _age)
	var dusk := smoothstep(0.0, _meet + 0.6, _age)
	for y in 80:
		var c := Color("#040914").lerp(Color("#102a47"), sin(PI * y / 80.0) * (0.25 + 0.75 * dusk))
		draw_rect(Rect2(0, y * 2, 256, 2), Color(c, night))
	for i in 84:
		var born := smoothstep(0.0, 1.2, _age - fmod(i * 0.618034, 1.0) * (_meet - 0.6))
		var a := (0.34 + 0.2 * sin(_age * 0.9 + i * 2.2)) * born
		draw_rect(Rect2(i * 71 % 256, i * i * 37 % 157, 1, 1), Color(0.9, 0.96, 1, a * night))
	# the star they light: a slow swell, then a low glow behind the title
	var since := _age - _meet
	if since > -0.25:
		var swell := smoothstep(-0.25, 0.5, since) * (1.0 - (1.0 - GLOW) * smoothstep(0.5, 2.2, since))
		_star_glow(swell, smoothstep(-0.25, SPREAD, since))
	# the two lights
	var there := smoothstep(_start, _start + 0.7, _age) * (1.0 - smoothstep(_meet, _meet + 0.5, _age))
	if there <= 0.0:
		return
	for side: int in [-1, 1]:
		for i in range(44, 0, -1):
			var p := _light(side, _age - i * 0.016)
			draw_rect(Rect2(p.round(), Vector2.ONE), Color(GOLD, there * 0.4 * pow(1.0 - i / 45.0, 1.6)))
		var head := _light(side, _age)
		_glow(head, Vector2(11, 11), 0.55 * there)
		var at := head.round()
		draw_rect(Rect2(at - Vector2(1, 0), Vector2(3, 1)), Color(LIGHT, there))
		draw_rect(Rect2(at - Vector2(0, 1), Vector2(1, 3)), Color(LIGHT, there))
