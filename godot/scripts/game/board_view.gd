extends Control
## The board as a painting under overpaint (theme decided 2026-12-01; staging from mockups/paint).
## Layers, bottom to top: the frame and the hidden painting, the overpaint (a shader that opens where
## paint came off), the effects (solvent, dabs, flakes, lines of sight, cursor), and the drying.
## The art is placeholder, drawn in code (canvas_art.gd).
## Shows a state, previews the lines of sight from the cell under the pointer, plays strikes, and reports
## clicks on cells. It never changes the state itself: play.gd does.

signal cell_pressed(cell: int)
signal cue(sound: String, pitch: float)  ## a sound for what the material is doing right now (sfx.gd)
signal tool_toggled(kind: String)
signal tool_dropped(kind: String, cell: int)
signal tool_cancelled

const Rules := preload("res://scripts/core/rules.gd")
const Art := preload("res://scripts/game/canvas_art.gd")
const ToolTray := preload("res://scripts/game/tool_tray.gd")
const Paintings := preload("res://scripts/game/painting_catalog.gd")

const PIGMENTS := Art.PIGMENTS
const RAY := Color("#6b4f26")
const MAX_CELL := 104.0
const PAD := 0.35       ## painting around the cells, in cells
const FRAME_W := 0.34   ## the frame, in cells
const DRY_IN := 7.0     ## seconds for the canvas to dry dull once the room turns
const DRY_OUT := 3.0    ## and to come back
## A strike is physical, never snappy (designer, 2026-12-02): a lone strike keeps its slow, liquid
## timing. Only strikes made in quick succession speed up (CHAIN_*), so a player who has the order in
## mind is not held back (playtest, 2026-12-05). The state changes at once either way and the staging
## plays on behind. Times in seconds, for a lone strike.
const GATHER := 0.32    ## the drop of solvent gathers in the air above the cell (keyboard / gamepad)...
const DROP := 0.54      ## ...and has landed by this time (the fall itself is DROP - GATHER, under gravity)
const SWELL := 0.9      ## a drop held by the button / finger swells to full size this slowly
const SPEED := 7.0      ## cells per second the solvent soaks along the threads (slowing as it goes)
const GLISTEN := 0.18   ## a reached dab turns wet...
const CRACK := 0.32     ## ...then cracks and lifts, then falls away as flakes
const CHAIN_WINDOW := 0.9  ## seconds since the last strike to count as a rapid chain
const CHAIN_DECAY := 0.80  ## multiplicative speed-up per chained move
const CHAIN_MIN := 0.45    ## floor multiplier so chained strikes stay physically readable
const REVEAL := 2.0     ## the overpaint opens where paint came off
const RESTORE := 3.5    ## the rest of the overpaint lifts when the painting is restored
const TRAIL_LIFE := 3.5 ## a wet line stays
const SPLASH := 1.4     ## the ring where the drop landed

var board: Rules.Board
var hp: PackedByteArray
var interactive := true   ## false after a win or on a ruined painting (a strike playing never blocks)
var show_sight := true    ## preview the lines of sight under the pointer (or the cursor)
var cursor := -1          ## the keyboard / gamepad cursor's cell, -1 when the mouse or touch is in use
var pace := 1.0           ## scales a strike's timing (tests run it fast)
var armed_tool := ""      ## "", "tape", or "palette"

var _cell := 64.0
var _origin := Vector2.ZERO
var _paint_rect := Rect2()
var _hover := -1
var _touching := false    ## a finger is down on the board (its cell is previewed in _hover)
var _touch_index := -1    ## which finger
var _mouse_down := false  ## the left button went down on the board and is still down
var _held := -1           ## cell a drop is gathering over while the button / finger is held, or -1
var _held_t0 := 0.0       ## when it began to gather
var _hint := -1           ## cell the hint points at

# the pointer (designer, 2026-12-02): a bead of solvent with light in it follows the mouse (or sits over
# the pad cursor) on a spring, swaying like liquid as it moves; the light falls on the cell it would
# drop onto, a soft pool that slides from cell to cell (the landing preview).
var _mouse_in := false
var _mouse_pos := Vector2.ZERO
var _bead := Vector2.ZERO     ## where the bead is (px)
var _bead_v := Vector2.ZERO
var _wob := Vector2.ZERO      ## its sway: the liquid lags behind the motion and springs back (px)
var _wob_v := Vector2.ZERO
var _bead_a := 0.0            ## how visible it is (fades in and out)
var _bead_grow := 1.0         ## after its drop has fallen, a new bead gathers
var _pool := Vector2.ZERO     ## the pool of light on the landing cell (px)
var _pool_a := 0.0
var _dry := 0.0
var _dry_tween: Tween

# layers
var _art: Painter
var _veil: Painter
var _fx_under: Painter
var _dabs_root: Control
var _shadows_layer: Painter
var _tape_root: Control
var _dab_root: Control
var _fx_over: Painter
var _dry_layer: Painter
var _studio_light: PointLight2D
var _bead_light: PointLight2D
var _studio_base_energy := 0.42
var _tray: ToolTray
var _drag_kind := ""
var _drag_pos := Vector2.ZERO
var _drag_cell := -1
var _scene_vp: SubViewport
var _veil_vp: SubViewport
var _rendered := ""       ## which painting at which size the viewports hold
var _tex: Dictionary
var _dab_shader: Shader
var _dab_sprites: Array[Sprite2D] = []
var _tape_sprites: Array[Sprite2D] = []
var _shadow_dabs := []
var _shadow_tapes := []

# what is playing (times in seconds, _now())
var _lift := {}           ## tile -> {start, flake, flaked, hp}: hp is its layers before the strike (drawn
						  ## until it flakes, though the state has already changed)
var _shine := {}          ## tile -> when the solvent reached it without lifting it
var _drops := []          ## {at (cells), t0}
var _trails := []         ## {a, b (cells), t0, dur, fizzle}
var _flakes := []
var _stains := []         ## {at (cells), t0}: wet where paint came off
var _reveal := PackedFloat32Array()      ## per cell, how open the overpaint is (0..1)
var _reveal_from := PackedFloat32Array() ## per cell, when it began to open (-1: closed)
var _restore_t0 := -1.0
var _cues := []           ## {at, sound, pitch}: sounds timed to the staging (the drop lands, a dab lifts)
var _last_strike_t := -10.0
var _chain := 0

static var _cursor_set := false


## A layer that draws with a callable (so every layer's drawing lives in this script).
class Painter extends Control:
	var paint: Callable
	func _draw() -> void:
		if paint.is_valid():
			paint.call(self)


func show_state(b: Rules.Board, state: PackedByteArray) -> void:
	if b != board:
		board = b
		_new_board()
	hp = state
	_update_reveal()
	if _restore_t0 >= 0.0 and not Rules.is_won(board, hp):
		_restore_t0 = -1.0
	_sync_tray()
	_layout()
	_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	if not _cursor_set and DisplayServer.get_name() != "headless":
		# over the painting the system pointer is hidden: the bead of solvent is the pointer
		var none := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		Input.set_custom_mouse_cursor(ImageTexture.create_from_image(none), Input.CURSOR_CROSS, Vector2(2, 2))
		_cursor_set = true
	resized.connect(_layout)
	_tex = Art.textures()
	_dab_shader = Shader.new()
	_dab_shader.code = Art.DAB_SHADER
	_scene_vp = _viewport()
	_veil_vp = _viewport()
	_art = _layer(_draw_art)
	_veil = _layer(_draw_veil)
	_veil.light_mask = 2
	var vm := _shader_material(Art.VEIL_SHADER)
	vm.set_shader_parameter("linen_tex", _tex.linen_albedo)
	vm.set_shader_parameter("linen_normal_tex", _tex.linen_normal)
	_veil.material = vm
	_fx_under = _layer(_draw_fx_under)
	_dabs_root = Control.new()
	_dabs_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dabs_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dabs_root)
	_shadows_layer = Painter.new()
	_shadows_layer.paint = _draw_shadows
	_shadows_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadows_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dabs_root.add_child(_shadows_layer)
	_tape_root = Control.new()
	_tape_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dabs_root.add_child(_tape_root)
	_dab_root = Control.new()
	_dab_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dabs_root.add_child(_dab_root)
	_fx_over = _layer(_draw_fx_over)
	_dry_layer = _layer(_draw_dry)
	_dry_layer.material = _shader_material(Art.DRY_SHADER)

	_studio_light = PointLight2D.new()
	_studio_light.range_item_cull_mask = 2
	_studio_light.texture = _tex.light_soft
	_studio_light.color = Color("#ffeed4")
	_studio_light.energy = 0.42
	_studio_light.height = 360.0
	add_child(_studio_light)

	_bead_light = PointLight2D.new()
	_bead_light.range_item_cull_mask = 2
	_bead_light.texture = _tex.light_soft
	_bead_light.color = Color("#ffdda0")
	_bead_light.energy = 0.0
	_bead_light.height = 54.0
	_bead_light.visible = false
	add_child(_bead_light)

	_tray = ToolTray.new()
	_tray.visible = false
	_tray.tool_toggled.connect(func(kind: String): tool_toggled.emit(kind))
	_tray.drag_started.connect(_on_tray_drag_started)
	_tray.drag_moved.connect(_on_tray_drag_moved)
	_tray.drag_ended.connect(_on_tray_drag_ended)
	add_child(_tray)


func _viewport() -> SubViewport:
	var vp := SubViewport.new()
	vp.disable_3d = true
	vp.transparent_bg = false
	vp.size = Vector2i(8, 8)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.add_child(Painter.new())
	add_child(vp)
	return vp


func _layer(fn: Callable) -> Painter:
	var p := Painter.new()
	p.paint = fn
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(p)
	return p


static func _shader_material(code: String) -> ShaderMaterial:
	var s := Shader.new()
	s.code = code
	var m := ShaderMaterial.new()
	m.shader = s
	return m


static func _now() -> float:
	return Time.get_ticks_usec() / 1_000_000.0


func _new_board() -> void:
	var n := board.w * board.h
	_reveal = PackedFloat32Array()
	_reveal.resize(n)
	_reveal_from = PackedFloat32Array()
	_reveal_from.resize(n)
	_reveal_from.fill(-1.0)
	_lift.clear()
	_shine.clear()
	_drops.clear()
	_cues.clear()
	_trails.clear()
	_flakes.clear()
	_stains.clear()
	_restore_t0 = -1.0
	_last_strike_t = -10.0
	_chain = 0


## Open the overpaint where a level tile has gone; close it where one is back (undo).
func _update_reveal() -> void:
	var t := _now()
	for c in board.w * board.h:
		var open := board.tile_at[c] >= 0 and Rules.tile_on(board, hp, c) < 0
		if open and _reveal_from[c] < 0.0:
			var l = _lift.get(board.tile_at[c])
			_reveal_from[c] = maxf(t, l.flake) if l != null and not l.flaked else t # once the dab has fallen
		elif not open:
			_reveal_from[c] = -1.0
			_reveal[c] = 0.0


# ---------- the room's mood ----------

## Dry the canvas dull (true) or let it come back (false), slowly.
func set_dry(on: bool) -> void:
	if _dry_tween:
		_dry_tween.kill()
	_dry_tween = create_tween()
	_dry_tween.tween_method(_set_dry_amount, _dry, 1.0 if on else 0.0, DRY_IN if on else DRY_OUT)


## Jump straight to dry or fresh (a new painting).
func reset_dry() -> void:
	if _dry_tween:
		_dry_tween.kill()
	_set_dry_amount(0.0)


func _set_dry_amount(v: float) -> void:
	_dry = v
	if _dry_layer:
		_dry_layer.material.set_shader_parameter("dry", v)
		_dry_layer.queue_redraw()


func dry_amount() -> float:
	return _dry


func set_hint(c: int) -> void:
	_hint = c
	_fx_over.queue_redraw()


func set_armed_tool(kind: String) -> void:
	if armed_tool == kind:
		return
	armed_tool = kind
	_held = -1
	_sync_tray()
	_sync_dabs(_now())
	_fx_under.queue_redraw()
	_fx_over.queue_redraw()


func set_chapter_mood(chapter_id: String) -> void:
	if _studio_light == null:
		return
	match chapter_id:
		"solvent", "shield":
			_studio_light.color = Color("#fff2da")
			_studio_base_energy = 0.44
		"coat", "under":
			_studio_light.color = Color("#f0d4a8")
			_studio_base_energy = 0.36
		"mix":
			_studio_light.color = Color("#ffdfa8")
			_studio_base_energy = 0.40
		_:
			_studio_light.color = Color("#f5dcba")
			_studio_base_energy = 0.39
	_studio_light.energy = _studio_base_energy


func _sync_tray() -> void:
	if _tray == null or board == null:
		return
	var has_tools := board.tape > 0 or board.palette > 0
	_tray.visible = has_tools
	if has_tools:
		_tray.set_state(board.tape, Rules.tape_left(board, hp), board.palette, Rules.palette_left(board, hp), armed_tool, interactive)


# ---------- layout ----------

func _layout() -> void:
	if board == null:
		return
	var span := Vector2(board.w, board.h) + Vector2.ONE * 2.0 * (PAD + FRAME_W)
	_cell = floorf(minf(minf(size.x / span.x, size.y / span.y), MAX_CELL))
	_origin = ((size - Vector2(board.w, board.h) * _cell) / 2.0).floor()
	var has_tools := board.tape > 0 or board.palette > 0
	if _tray != null:
		_sync_tray()
		if has_tools:
			var ts := _tray.desired_size(_cell)
			var gap := clampf(_cell * 0.42, 22.0, 44.0)
			var frame_left := _origin.x - (PAD + FRAME_W) * _cell
			var need := ts.x + gap + 16.0
			if frame_left < need:
				var avail_w := maxf(120.0, size.x - ts.x - gap - 32.0)
				_cell = floorf(minf(minf(avail_w / span.x, size.y / span.y), MAX_CELL))
				ts = _tray.desired_size(_cell)
				gap = clampf(_cell * 0.42, 22.0, 44.0)
				var total_w := ts.x + gap + float(board.w) * _cell + 2.0 * (PAD + FRAME_W) * _cell
				var left_x := maxf(16.0, (size.x - total_w) * 0.5)
				_origin = Vector2(floorf(left_x + ts.x + gap + (PAD + FRAME_W) * _cell), floorf((size.y - float(board.h) * _cell) * 0.5))
			var prect := Rect2(_origin - Vector2.ONE * PAD * _cell, Vector2(board.w, board.h) * _cell + Vector2.ONE * 2.0 * PAD * _cell)
			_tray.position = Vector2(floorf(prect.position.x - _cell * FRAME_W - gap - ts.x), floorf(prect.position.y + (prect.size.y - ts.y) * 0.5))
			_tray.size = ts
	_paint_rect = Rect2(_origin - Vector2.ONE * PAD * _cell, Vector2(board.w, board.h) * _cell + Vector2.ONE * 2.0 * PAD * _cell)
	_render_art()
	var m: ShaderMaterial = _veil.material
	m.set_shader_parameter("grid", Vector2(board.w, board.h))
	m.set_shader_parameter("pad", PAD)
	_dry_layer.material.set_shader_parameter("rect_size", _paint_rect.size)
	if _studio_light != null:
		_studio_light.position = _paint_rect.position + Vector2(_paint_rect.size.x * 0.12, _paint_rect.size.y * 0.08)
		_studio_light.texture_scale = maxf(0.5, maxf(_paint_rect.size.x, _paint_rect.size.y) * 3.2 / 256.0)
	_update_veil(_now())
	_redraw()


## Paint the hidden painting and its overpaint once per level and size (into textures).
func _render_art() -> void:
	var key := "%s %s" % [board.id, _paint_rect.size]
	if key == _rendered or _paint_rect.size.x < 8.0:
		return
	_rendered = key
	var s := _paint_rect.size
	var seed := hash(board.id)
	var p_entry := Paintings.get_entry(board.id)
	var p_tex := Paintings.load_texture(board.id)
	var draw_painting: Callable
	if p_tex != null:
		var src := Paintings.source_rect(p_tex.get_size(), s, p_entry.crop)
		draw_painting = func(ci):
			ci.draw_texture_rect_region(p_tex, Rect2(Vector2.ZERO, s), src)
			Art.weave(ci, s, Art.make_rng(seed), 0.22)
	else:
		draw_painting = func(ci): Art.draw_scene(ci, s, seed)
	for pair in [[_scene_vp, draw_painting], [_veil_vp, func(ci): Art.draw_veil(ci, s, seed)]]:
		var vp: SubViewport = pair[0]
		var p: Painter = vp.get_child(0)
		vp.size = Vector2i(ceili(s.x), ceili(s.y))
		p.size = s
		p.paint = pair[1]
		p.queue_redraw()
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _redraw() -> void:
	_sync_dabs(_now())
	for l in [_art, _veil, _fx_under, _shadows_layer, _fx_over, _dry_layer]:
		l.queue_redraw()


## Cell under a point in this control's coordinates, or -1.
func cell_at(pos: Vector2) -> int:
	if board == null:
		return -1
	var p := (pos - _origin) / _cell
	if p.x < 0 or p.y < 0 or p.x >= board.w or p.y >= board.h:
		return -1
	return int(p.y) * board.w + int(p.x)


func center_of(c: int) -> Vector2:
	return _origin + (Vector2(c % board.w, c / board.w) + Vector2(0.5, 0.5)) * _cell


func _px(cells: Vector2) -> Vector2:
	return _origin + cells * _cell


func _cell_center(c: int) -> Vector2:
	return Vector2(c % board.w, c / board.w) + Vector2(0.5, 0.5)


# ---------- input ----------

## Mouse and touch work the same way (designer, 2026-12-02): pressing an empty cell gathers a drop of
## solvent above it, and it stays gathered, trembling, while held; letting go lets it fall (the strike).
## Slide to another empty cell and the drop gathers there instead; slide onto a tile or off the board
## and it is gone (cancel). A quick click lets a small drop fall at once. The finger or pointer's cell
## is also the hover (lines of sight, when the preview is on). Clicks Godot makes up from touches are
## ignored here. The latest finger down is the one followed (so a lift that never arrived cannot lock
## the board). Its index is not always 0: on the web it is the browser's touch identifier, which iOS
## makes a large number. Keyboard and gamepad strikes (play.gd) gather and fall on their own.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var c := cell_at(event.position)
		if event.pressed:
			_touching = true
			_touch_index = event.index
			_set_hover(c)
			_hold(c)
		elif not event.pressed and _touching and event.index == _touch_index:
			_touching = false
			_set_hover(-1)
			_let_go(c)
		accept_event()
	elif event is InputEventScreenDrag:
		if _touching and event.index == _touch_index:
			var c := cell_at(event.position)
			_set_hover(c)
			_hold(c)
		accept_event()
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event() # a touch, already handled above
	elif event is InputEventMouseMotion:
		_mouse_in = true
		_mouse_pos = event.position
		var c := cell_at(event.position)
		_set_hover(c)
		if _mouse_down:
			_hold(c)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and armed_tool != "":
		tool_cancelled.emit()
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var c := cell_at(event.position)
		if event.pressed:
			_mouse_down = true
			_hold(c)
		elif _mouse_down:
			_mouse_down = false
			_let_go(c)
		accept_event()


func _can_drop_tool(kind: String, c: int) -> bool:
	if c < 0 or not interactive or board == null:
		return false
	return Rules.can_tape(board, hp, c) if kind == "tape" else Rules.can_palette(board, hp, c)


func _on_tray_drag_started(kind: String, global_pos: Vector2, is_touch: bool) -> void:
	if armed_tool != "":
		tool_cancelled.emit()
	_update_drag(kind, global_pos, is_touch)


func _on_tray_drag_moved(kind: String, global_pos: Vector2, is_touch: bool) -> void:
	_update_drag(kind, global_pos, is_touch)


func _on_tray_drag_ended(kind: String, global_pos: Vector2, is_touch: bool, cancelled: bool) -> void:
	_update_drag(kind, global_pos, is_touch)
	var drop_c := -1 if cancelled else _drag_cell
	_drag_kind = ""
	_drag_cell = -1
	_sync_dabs(_now())
	_fx_under.queue_redraw()
	_fx_over.queue_redraw()
	if drop_c >= 0:
		tool_dropped.emit(kind, drop_c)


func _update_drag(kind: String, global_pos: Vector2, is_touch: bool) -> void:
	_drag_kind = kind
	var local := get_global_transform_with_canvas().affine_inverse() * global_pos
	var lift := Vector2(0.0, -(_cell * 0.8 + 28.0)) if is_touch else Vector2.ZERO
	_drag_pos = local + lift
	var c := cell_at(_drag_pos)
	_drag_cell = c if _can_drop_tool(kind, c) else -1
	_sync_dabs(_now())
	_fx_under.queue_redraw()
	_fx_over.queue_redraw()


## Gather a drop over cell c (an empty cell, when a strike may be made), or let it go if c is not one.
func _hold(c: int) -> void:
	if armed_tool != "":
		_held = c if (c >= 0 and interactive and board != null) else -1
		_fx_under.queue_redraw()
		_fx_over.queue_redraw()
		return
	if c == _held:
		return
	if c >= 0 and interactive and board != null and Rules.probe(board, hp, c) != null:
		_held = c
		_held_t0 = _now()
	else:
		_held = -1
	_fx_under.queue_redraw()
	_fx_over.queue_redraw()


## The button or finger is lifted over cell c: the gathered drop falls there (or nothing, if cancelled).
func _let_go(c: int) -> void:
	if _held >= 0 and c == _held and interactive:
		cell_pressed.emit(c) # play.gd strikes now, taking the gathered drop (see _strike)
	_held = -1
	_fx_under.queue_redraw()
	_fx_over.queue_redraw()


func _set_hover(c: int) -> void:
	if c != _hover:
		_hover = c
		_sync_dabs(_now())
		_fx_under.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_mouse_in = false
	if what == NOTIFICATION_MOUSE_EXIT and not _touching and not _mouse_down:
		_hover = -1
		_held = -1
		_sync_dabs(_now())
		_fx_under.queue_redraw()
		_fx_over.queue_redraw()


func set_cursor(c: int) -> void:
	if c != cursor:
		cursor = c
		_sync_dabs(_now())
		_fx_under.queue_redraw()


# ---------- strikes ----------

## The two ends (in cells) of a line of sight from cell `from`: it stops at the edge of what it met.
func _ray_segment(from: int, ray: Dictionary) -> Array:
	var a := _cell_center(from)
	var d := Vector2(Rules.DIRS[ray.dir])
	var b: Vector2
	if ray.end >= 0:
		b = _cell_center(ray.end) - d * 0.42
	else:
		b = Vector2(board.w if d.x > 0 else (0.0 if d.x < 0 else a.x), board.h if d.y > 0 else (0.0 if d.y < 0 else a.y))
	return [a, b]


## Play the strike on `cell` lifting `hits`: a drop of solvent lands, runs along the threads, and each
## dab it lifts glistens, cracks and falls away. Call it with the state from before the strike, then
## show the state after at once: the lifting dabs are drawn as they were until they fall. Returns the
## seconds until the last one has fallen (flakes and the opening overpaint go on after). `sounds`
## ([name, pitch] pairs) play as the first dab cracks.
func play_lift(cell: int, hits: Array, sounds: Array = []) -> float:
	var t0 := _now()
	var end := _strike(cell, t0, hits, false)
	var crack := INF
	for t in hits:
		if _lift.has(t):
			crack = minf(crack, _lift[t].start + _lift[t].glisten)
	if crack < INF:
		for s in sounds:
			_cues.append({"at": crack, "sound": s[0], "pitch": s[1]})
	return end


func _cell_of_tile(t: int) -> int:
	return t - board.off_add if Rules.is_added(board, t) else board.tile_cell[t]


func _make_lift(t: int, start: float, glisten: float, crack: float) -> Dictionary:
	var c := _cell_of_tile(t)
	if Rules.is_added(board, t):
		var ks := Rules.added_pigments(board, hp, c)
		var ca: Color = PIGMENTS[ks[0]] if not ks.is_empty() else PIGMENTS[0]
		var second: int = ks[1] if ks.size() > 1 else -1
		return {"start": start, "glisten": glisten, "crack": crack, "flake": start + glisten + crack, "flaked": false, "hp": 1, "cell": c, "col": ca, "second": second}
	var h: int = hp[t]
	var col := PIGMENTS[board.tile_color[t] if h >= 2 else board.under_color[t]]
	var second: int = -1 if h >= 2 else board.mix_color[t]
	return {"start": start, "glisten": glisten, "crack": crack, "flake": start + glisten + crack, "flaked": false, "hp": h, "cell": c, "col": col, "second": second}


func _flush_lifts(t0: float) -> void:
	var flushed := false
	for t_prev in _lift:
		var prev: Dictionary = _lift[t_prev]
		if not prev.flaked:
			prev.flake = t0
			flushed = true
			var tc: int = prev.cell
			if _reveal_from[tc] > t0:
				_reveal_from[tc] = t0
	if flushed:
		_spawn_due(t0)
		for t_prev in _lift.keys():
			if _lift[t_prev].flaked:
				_lift.erase(t_prev)
	for q in _cues:
		if q.at > t0:
			q.at = t0


## Play a palette gather from `sources` into `cell`.
func play_palette(cell: int, sources: Array, sounds: Array = []) -> float:
	var t0 := _now()
	_flush_lifts(t0)
	for s in sounds:
		_cues.append({"at": t0, "sound": s[0], "pitch": s[1]})
	var p := pace * 0.55
	var end := 0.0
	var a := _cell_center(cell)
	for t in sources:
		var b := _cell_center(_cell_of_tile(t))
		var dist := a.distance_to(b)
		var dur := (dist / SPEED) * 0.65 * p
		_trails.append({"a": a, "b": b, "t0": t0, "dur": dur, "fizzle": false})
		var gl := GLISTEN * p
		var cr := CRACK * p
		var start := t0 + dur * 0.5
		_lift[t] = _make_lift(t, start, gl, cr)
		end = maxf(end, dur * 0.5 + gl + cr)
	while _trails.size() > 16:
		_trails.pop_front()
	_sync_dabs(t0)
	_shadows_layer.queue_redraw()
	_fx_under.queue_redraw()
	_fx_over.queue_redraw()
	return end


## A sound still waiting for its moment in the staging.
func cues_pending() -> bool:
	return not _cues.is_empty()


## A strike that lifts nothing: the solvent runs and soaks in.
func play_fizzle(cell: int) -> void:
	_strike(cell, _now(), [], true)


## Stop what a strike is still playing on the board (undo, restart): dabs mid-lift are simply there or
## gone as the state says, with no flakes; the wet lines fade on their own.
func settle() -> void:
	_cues.clear()
	_lift.clear()
	_shine.clear()
	_drops.clear()
	_last_strike_t = -10.0
	_chain = 0
	_sync_dabs(_now())
	_shadows_layer.queue_redraw()
	_fx_under.queue_redraw()
	_fx_over.queue_redraw()


func _strike(cell: int, t0: float, hits: Array, fizzle: bool) -> float:
	var r = Rules.probe(board, hp, cell)
	if r == null:
		_held = -1
		return 0.0
	var p := pace
	if not fizzle:
		# flush any still-lifting dabs from earlier strikes so rapid chains never leave stale paint
		_flush_lifts(t0)
		if t0 - _last_strike_t <= CHAIN_WINDOW:
			_chain = mini(_chain + 1, 5)
		else:
			_chain = 0
		_last_strike_t = t0
		p = pace * maxf(CHAIN_MIN, pow(CHAIN_DECAY, _chain))
	# a drop gathered by a held button / finger falls at once, at the size it reached; otherwise
	# (keyboard, gamepad) it gathers first
	var full := GATHER * p
	var gathered := full
	var size := 1.0
	if _held == cell:
		gathered = minf(t0 - _held_t0, SWELL * pace)
		size = clampf(sqrt(gathered / maxf(SWELL * pace, 0.001)), 0.45, 1.0)
	var held := _held == cell
	_held = -1
	var fall := (DROP - GATHER) * p
	var land := fall if held else full + fall # from now until the drop lands
	# it falls from where the bead is (it may still be gliding into place), else from over the cell
	var from := _bead if _bead_a > 0.5 else _drop_point(cell)
	_drops.append({"at": _cell_center(cell), "from": (from - _origin) / _cell, "t0": t0 - (gathered if held else 0.0), "gather": gathered, "fall": gathered + fall, "size": size})
	# it lands (a small drop higher), then soaks in
	_cues.append({"at": t0 + land, "sound": "drop", "pitch": lerpf(1.3, 1.0, (size - 0.45) / 0.55)})
	_cues.append({"at": t0 + land, "sound": "soak", "pitch": 1.0 if not fizzle else 0.92})
	_bead_grow = 0.0 # the bead became this drop; a new one gathers
	var end := land
	for ray in r.rays:
		var seg := _ray_segment(cell, ray)
		# soaking slows as it spreads: the time grows faster than the distance
		var dist: float = (seg[0] as Vector2).distance_to(seg[1])
		var dur := (dist / SPEED) * (1.0 + 0.15 * dist) * p
		_trails.append({"a": seg[0], "b": seg[1], "t0": t0 + land, "dur": dur, "fizzle": fizzle})
		if ray.tile >= 0:
			var arrive := land + dur
			var lift := (GLISTEN + CRACK) * p
			if hits.has(ray.tile):
				var t: int = ray.tile
				_lift[t] = _make_lift(t, t0 + arrive, GLISTEN * p, CRACK * p)
				end = maxf(end, arrive + lift)
			else:
				_shine[ray.tile] = t0 + arrive
	while _trails.size() > 16:
		_trails.pop_front()
	_sync_dabs(t0)
	_shadows_layer.queue_redraw()
	_fx_under.queue_redraw()
	_fx_over.queue_redraw()
	return end


## Let the dabs whose time has come fall away as flakes.
func _spawn_due(now: float) -> void:
	for t in _lift:
		var l: Dictionary = _lift[t]
		if l.flaked or now < l.flake:
			continue
		l.flaked = true
		var c := _cell_center(l.cell)
		var col: Color = l.col
		var second: int = l.second
		for k in 16:
			var a := randf() * TAU
			var sp := 0.25 + randf() * 0.6
			var fc := PIGMENTS[second] if second >= 0 and k % 3 == 0 else col
			_flakes.append({"p": c + Vector2.from_angle(a) * 0.2, "v": Vector2.from_angle(a) * sp + Vector2(0, -0.5),
				"rot": randf() * TAU, "vr": (randf() - 0.5) * 3.5, "s": 0.05 + randf() * 0.1,
				"col": fc.darkened(0.1 + randf() * 0.35), "t0": now, "life": 2.2 + randf() * 0.8, "curl": randf() * TAU,
				"kind": randi() % 4})
		_stains.append({"at": c, "t0": now})


## The painting is restored: the rest of the overpaint lifts under a passing band of light.
func play_restore() -> void:
	_restore_t0 = _now()


func _process(delta: float) -> void:
	if board == null:
		return
	var now := _now()
	var due := _cues.filter(func(q): return q.at <= now)
	if not due.is_empty():
		_cues = _cues.filter(func(q): return q.at > now)
		for q in due:
			cue.emit(q.sound, q.pitch)
	_spawn_due(now)
	for t in _lift.keys():
		if _lift[t].flaked:
			_lift.erase(t)
	var busy := false
	for f in _flakes: # light flakes, drifting down slowly
		f.v += Vector2(0, 2.6) * delta
		f.v.x *= 0.985
		f.p += f.v * delta
		f.rot += f.vr * delta
	_flakes = _flakes.filter(func(f): return now - f.t0 < f.life)
	_drops = _drops.filter(func(d): return now - d.t0 < d.fall + SPLASH)
	_stains = _stains.filter(func(s): return now - s.t0 < 3.0)
	_trails = _trails.filter(func(tr): return now - tr.t0 - tr.dur < (1.5 if tr.fizzle else TRAIL_LIFE))
	for t in _shine.keys():
		if now - _shine[t] > 1.2:
			_shine.erase(t)
	busy = not (_flakes.is_empty() and _drops.is_empty() and _stains.is_empty() and _trails.is_empty() and _shine.is_empty() and _lift.is_empty())
	for c in _reveal.size():
		if _reveal_from[c] >= 0.0 and _reveal[c] < 1.0:
			_reveal[c] = _ease(clampf((now - _reveal_from[c]) / REVEAL, 0.0, 1.0))
			busy = true
	if _restore_t0 >= 0.0 and now - _restore_t0 < RESTORE + 0.2:
		busy = true
	_update_pointer(delta)
	if _studio_light != null and DisplayServer.get_name() != "headless":
		_studio_light.energy = _studio_base_energy * (1.0 + 0.04 * sin(now * 0.85))
	var tool_active := _drag_kind != "" or armed_tool != ""
	if _bead_light != null:
		_bead_light.position = _bead
		_bead_light.texture_scale = maxf(0.1, _cell * 4.4 / 256.0)
		_bead_light.energy = 0.0 if tool_active else 0.50 * _bead_a
		_bead_light.visible = (not tool_active) and _bead_a > 0.01
	if busy or _hint >= 0 or _held >= 0:
		_update_veil(now)
		_veil.queue_redraw()
	if busy or ((_hover >= 0 or cursor >= 0) and interactive and (show_sight or tool_active)):
		_sync_dabs(now)
		_shadows_layer.queue_redraw()
	if busy or _hint >= 0 or _held >= 0 or _bead_a > 0.0 or _pool_a > 0.0 or tool_active:
		_fx_under.queue_redraw()
		_fx_over.queue_redraw()


## The cell the drop would fall on now (held, the pad cursor, or under the mouse), or -1.
func _pointer_cell() -> int:
	if _held >= 0:
		return _held
	if cursor >= 0:
		return cursor
	return cell_at(_mouse_pos) if _mouse_in else -1


## Move the bead on its springs and the pool of light toward the landing cell.
func _update_pointer(delta: float) -> void:
	var dt := minf(delta, 1.0 / 30.0)
	var show := _held >= 0 or cursor >= 0 or _mouse_in
	var target := _bead
	if _held >= 0:
		target = _drop_point(_held)       # held: it glides over the cell and waits there
	elif cursor >= 0 and not _mouse_in:
		target = _drop_point(cursor)
	elif _mouse_in:
		target = _mouse_pos - Vector2(0, _cell * BEAD_FLOAT) # it floats a little above the pointer; its light falls below
	if _bead_a <= 0.001 and show:
		_bead = target                     # appear where it is, not flying in from elsewhere
		_bead_v = Vector2.ZERO
	# position: a spring a little under-damped, so it trails the pointer and settles with a soft overshoot
	var k := 220.0
	_bead_v += ((target - _bead) * k - _bead_v * 2.0 * sqrt(k) * 0.6) * dt
	_bead += _bead_v * dt
	# sway: the liquid is drawn out behind its motion and wobbles back when it stops
	var want := (-_bead_v * 0.018).limit_length(_cell * BEAD_R * 1.1)
	var k2 := 420.0
	var damp := 0.8 if _held >= 0 else 0.22 # held, the drop settles without ringing
	_wob_v += ((want - _wob) * k2 - _wob_v * 2.0 * sqrt(k2) * damp) * dt
	_wob += _wob_v * dt
	_bead_a = move_toward(_bead_a, 1.0 if show else 0.0, dt * 4.0)
	_bead_grow = move_toward(_bead_grow, 1.0, dt * 3.5)
	var c := _pointer_cell()
	var open := c >= 0 and interactive and Rules.probe(board, hp, c) != null
	if open:
		if _pool_a <= 0.01:
			_pool = center_of(c)
		_pool = _pool.lerp(center_of(c), 1.0 - exp(-dt * 14.0))
	_pool_a = move_toward(_pool_a, 1.0 if open and show else 0.0, dt * 5.0)


## The restorer's grid (designer, 2026-12-02: with no lines the landing light snapping from cell to
## cell felt arbitrary): fine chalk threads laid over the canvas, barely there, a little clearer
## where the bead's light falls on them.
const GRID_A := 0.16      ## the threads' strength away from the light...
const GRID_LIT := 0.34    ## ...and warm glint right under it
const GRID_REACH := 1.4   ## how far the light reaches along them, in cells


func _draw_grid(ci: CanvasItem) -> void:
	var lines: Array = []
	for x in board.w + 1:
		lines.append([Vector2(x, 0), Vector2(x, board.h)])
	for y in board.h + 1:
		lines.append([Vector2(0, y), Vector2(board.w, y)])
	var light := (_pool - _origin) / _cell
	var base := Color(0.28, 0.22, 0.16, GRID_A)
	var hi := Color(0.98, 0.90, 0.72, GRID_LIT)
	for ln in lines:
		var a: Vector2 = ln[0]
		var b: Vector2 = ln[1]
		var n := (b - a).normalized().orthogonal()
		var steps := int(a.distance_to(b) * 6.0)
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		for i in steps + 1:
			var p := a.lerp(b, float(i) / steps)
			var sag := sin(p.x * 2.3 + p.y * 1.7) * 0.012 # a thread, not a ruled line
			pts.append(_px(p + n * sag))
			var lit := _pool_a * (1.0 - smoothstep(0.0, GRID_REACH, p.distance_to(light)))
			cols.append(base.lerp(hi, lit))
		ci.draw_polyline_colors(pts, cols, 1.0, true)


## The light the bead carries, falling on the cell the drop would land on; while a drop is held there
## the cloth under it darkens as the drop grows heavy.
func _draw_pool(ci: CanvasItem, now: float) -> void:
	if _pool_a <= 0.01 or _drag_kind != "" or armed_tool != "":
		return
	for i in 5:
		ci.draw_circle(_pool, _cell * (0.42 - i * 0.07), Color(1, 0.86, 0.6, 0.045 * _pool_a))
	if _held >= 0:
		var s := clampf((now - _held_t0) / maxf(SWELL * pace, 0.001), 0.0, 1.0)
		ci.draw_circle(_pool, _cell * 0.18 * (0.6 + 0.4 * s), Color(0.2, 0.13, 0.08, 0.16 * s * _pool_a))


## The pointer: a small bead of solvent with light in it, swaying as it moves. Held, it swells slowly
## and hangs heavy, still, waiting to fall (designer, 2026-12-02: a sudden tremble broke the quiet).
func _draw_bead_pointer(ci: CanvasItem, now: float) -> void:
	if _bead_a <= 0.001 or _drag_kind != "" or armed_tool != "":
		return
	var held := _ease_out(clampf((now - _held_t0) / maxf(SWELL * pace, 0.001), 0.0, 1.0)) if _held >= 0 else 0.0
	var r := _cell * lerpf(BEAD_R, DROP_R, sqrt(held)) * _bead_grow
	for i in 4: # its light
		ci.draw_circle(_bead, _cell * (0.22 - i * 0.045), Color(1, 0.85, 0.6, (0.035 + 0.02 * held) * _bead_a))
	if r < 0.5:
		return
	var stretch := clampf(_wob.length() / maxf(r, 0.001) * 0.5, 0.0, 0.9)
	var sway := Transform2D(_wob.angle() if _wob.length() > 0.01 else 0.0, Vector2(1.0 + stretch, 1.0 / (1.0 + 0.6 * stretch)), 0.0, Vector2.ZERO)
	var sag := 1.0 + 0.25 * smoothstep(0.4, 1.0, held)
	var weight := Transform2D(0.0, Vector2(1.0 / sqrt(sag), sag), 0.0, Vector2.ZERO)
	ci.draw_set_transform_matrix(Transform2D(0.0, _bead + _wob * 0.5) * sway * weight)
	ci.draw_circle(Vector2(0, r * 0.28), r * 1.08, Color(0.18, 0.12, 0.08, 0.18 * _bead_a))
	ci.draw_circle(Vector2.ZERO, r, Color(DROP_WATER, DROP_WATER.a * _bead_a))
	ci.draw_circle(Vector2(-0.35, -0.3) * r, r * 0.25, Color(1, 1, 1, 0.8 * _bead_a))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


static func _ease(t: float) -> float:
	return 2.0 * t * t if t < 0.5 else 1.0 - pow(-2.0 * t + 2.0, 2.0) / 2.0


## Fast at first, settling at the end (solvent soaking into cloth).
static func _ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - t, 2.0)


func _update_veil(now: float) -> void:
	if board == null or _veil == null:
		return
	var m: ShaderMaterial = _veil.material
	var rv := PackedFloat32Array()
	rv.resize(64)
	for c in mini(_reveal.size(), 64):
		rv[c] = _reveal[c]
	m.set_shader_parameter("reveal", rv)
	var segs := PackedVector4Array()
	var alphas := PackedFloat32Array()
	segs.resize(16)
	alphas.resize(16)
	for i in _trails.size():
		var tr: Dictionary = _trails[i]
		var k := _ease_out(clampf((now - tr.t0) / maxf(0.001, tr.dur), 0.0, 1.0))
		var fade := 1.0 - clampf((now - tr.t0 - tr.dur) / (1.5 if tr.fizzle else TRAIL_LIFE), 0.0, 1.0)
		var b: Vector2 = (tr.a as Vector2).lerp(tr.b, k)
		segs[i] = Vector4(tr.a.x, tr.a.y, b.x, b.y)
		alphas[i] = 0.16 * fade if k > 0.0 else 0.0
	m.set_shader_parameter("trails", segs)
	m.set_shader_parameter("trail_a", alphas)
	m.set_shader_parameter("fade", _ease(clampf((now - _restore_t0) / RESTORE, 0.0, 1.0)) if _restore_t0 >= 0.0 else 0.0)


# ---------- drawing ----------

func _draw_art(ci: CanvasItem) -> void:
	if board == null:
		return
	var f := _cell * FRAME_W
	var outer := _paint_rect.grow(f)
	var inner := _paint_rect

	# Soft gallery wall drop shadow (bottom-weighted)
	for i in 8:
		var k := float(i)
		ci.draw_rect(Rect2(outer.position + Vector2(0, 5.0 + k * 3.5), outer.size).grow(k * 4.2), Color(0, 0, 0, 0.065))

	# 4 mitered walnut rails
	var o0 := outer.position
	var o1 := Vector2(outer.end.x, outer.position.y)
	var o2 := outer.end
	var o3 := Vector2(outer.position.x, outer.end.y)
	var i0 := inner.position
	var i1 := Vector2(inner.end.x, inner.position.y)
	var i2 := inner.end
	var i3 := Vector2(inner.position.x, inner.end.y)
	ci.draw_colored_polygon(PackedVector2Array([o0, o1, i1, i0]), Color("#5b432e"))
	ci.draw_colored_polygon(PackedVector2Array([o0, i0, i3, o3]), Color("#493524"))
	ci.draw_colored_polygon(PackedVector2Array([o1, o2, i2, i1]), Color("#3c2b1d"))
	ci.draw_colored_polygon(PackedVector2Array([i3, i2, o2, o3]), Color("#2e2016"))

	# Subtle parallel wood grain & stepped molding ridges along each rail
	for g in range(1, 5):
		var t := float(g) / 5.0
		var r_g := inner.grow(f * t)
		var ridge_col := Color(0.95, 0.82, 0.65, 0.065) if g == 2 or g == 4 else Color(0.08, 0.05, 0.03, 0.16)
		ci.draw_rect(r_g, ridge_col, false, 1.0)
	var grain_rng := Art.make_rng(hash(board.id) + 31)
	for g in 14:
		var t := 0.15 + grain_rng.randf() * 0.7
		var a := grain_rng.randf() * 0.55
		var b := a + 0.15 + grain_rng.randf() * 0.3
		var rg := inner.grow(f * t)
		var gcol := Color(0.14, 0.09, 0.06, 0.16)
		ci.draw_line(Vector2(lerpf(rg.position.x, rg.end.x, a), rg.position.y), Vector2(lerpf(rg.position.x, rg.end.x, b), rg.position.y), gcol, 1.0)
		ci.draw_line(Vector2(lerpf(rg.position.x, rg.end.x, a), rg.end.y), Vector2(lerpf(rg.position.x, rg.end.x, b), rg.end.y), gcol, 1.0)
		ci.draw_line(Vector2(rg.position.x, lerpf(rg.position.y, rg.end.y, a)), Vector2(rg.position.x, lerpf(rg.position.y, rg.end.y, b)), gcol, 1.0)
		ci.draw_line(Vector2(rg.end.x, lerpf(rg.position.y, rg.end.y, a)), Vector2(rg.end.x, lerpf(rg.position.y, rg.end.y, b)), gcol, 1.0)

	# 45-degree miter corner seams
	var seam := Color(0.08, 0.05, 0.03, 0.45)
	ci.draw_line(o0, i0, seam, 1.2, true)
	ci.draw_line(o1, i1, seam, 1.2, true)
	ci.draw_line(o2, i2, seam, 1.2, true)
	ci.draw_line(o3, i3, seam, 1.2, true)

	# Outer rim bevel and the dark rabbet edge
	ci.draw_rect(outer, Color(0.06, 0.04, 0.03, 0.65), false, 1.5)
	ci.draw_rect(inner.grow(2.0), Color(0.08, 0.05, 0.03, 0.72), false, 2.5)

	# Hidden painting texture + soft inner rabbet shadow on top & left edges
	ci.draw_texture_rect(_scene_vp.get_texture(), _paint_rect, false)
	for step in 4:
		var d := float(step) * 2.5 + 1.0
		var a := 0.14 * (1.0 - float(step) / 4.0)
		ci.draw_line(i0 + Vector2(0, d), i1 + Vector2(0, d), Color(0.06, 0.04, 0.02, a), 2.5)
		ci.draw_line(i0 + Vector2(d, 0), i3 + Vector2(d, 0), Color(0.06, 0.04, 0.02, a), 2.5)
	ci.draw_rect(_paint_rect.grow(0.5), Color(0, 0, 0, 0.55), false, 1.5)


func _draw_veil(ci: CanvasItem) -> void:
	if board != null:
		ci.draw_texture_rect(_veil_vp.get_texture(), _paint_rect, false)


func _draw_dry(ci: CanvasItem) -> void:
	if board != null and _dry > 0.001:
		ci.draw_rect(_paint_rect, Color.WHITE)


func _draw_fx_under(ci: CanvasItem) -> void:
	if board == null:
		return
	var now := _now()
	for s in _stains:
		_draw_stain(ci, s, now)
	for tr in _trails:
		_draw_trail(ci, tr, now)
	_draw_grid(ci)
	var active_tool := _drag_kind if _drag_kind != "" else armed_tool
	if active_tool != "":
		_draw_tool_under(ci, active_tool)
	var preview = _preview()
	if preview != null:
		_draw_preview(ci, preview)
	_draw_pool(ci, now)


func _draw_tool_under(ci: CanvasItem, active_tool: String) -> void:
	var target_c := _drag_cell if _drag_kind == active_tool else (cursor if cursor >= 0 else _hover)
	if active_tool == "tape":
		for c in board.w * board.h:
			if Rules.can_tape(board, hp, c):
				ci.draw_circle(center_of(c), _cell * 0.04, Color(0.95, 0.90, 0.78, 0.24))
		if target_c >= 0 and Rules.can_tape(board, hp, target_c):
			var at := center_of(target_c)
			var w := _cell * 0.90
			var h := _cell * 0.23
			for rot in [PI * 0.25, -PI * 0.25]:
				ci.draw_set_transform(at, rot, Vector2.ONE)
				ci.draw_texture_rect(_tex.tape_tex, Rect2(-w * 0.5, -h * 0.5, w, h), false, Color(0.95, 0.90, 0.78, 0.62))
			ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	elif active_tool == "palette":
		for c in board.w * board.h:
			var m := Rules.palette_mask(board, hp, c)
			if m == 0:
				continue
			var ks: Array[int] = []
			for k in 6:
				if m & (1 << k):
					ks.append(k)
			if ks.size() < 2:
				continue
			var at := center_of(c)
			var is_target := c == target_c
			var rad := _cell * (0.31 if is_target else 0.26)
			var alpha := 0.92 if is_target else 0.68
			ci.draw_arc(at, rad, 0, TAU, 36, Color(0.08, 0.05, 0.03, 0.35 * alpha), 4.4, true)
			ci.draw_arc(at, rad, -PI * 0.5, PI * 0.5, 20, Color(PIGMENTS[ks[0]], alpha), 2.6, true)
			ci.draw_arc(at, rad, PI * 0.5, PI * 1.5, 20, Color(PIGMENTS[ks[1]], alpha), 2.6, true)
		if target_c >= 0 and Rules.can_palette(board, hp, target_c):
			var from := center_of(target_c)
			for t in Rules.palette_sources(board, hp, target_c):
				var to := center_of(_cell_of_tile(t))
				ci.draw_dashed_line(from, to, Color(RAY, 0.55), 2.0, 6.0)
				ci.draw_dashed_line(from, to, Color(0.98, 0.92, 0.78, 0.75), 1.0, 6.0)


func _draw_shadows(ci: CanvasItem) -> void:
	if board == null:
		return
	for ts in _shadow_tapes:
		ci.draw_set_transform(ts.pos, ts.rot, Vector2.ONE)
		ci.draw_rect(Rect2(-ts.size * 0.5, ts.size), Color(0.05, 0.03, 0.02, 0.22))
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	for ds in _shadow_dabs:
		for i in 3:
			var sc := 1.08 - float(i) * 0.12
			ci.draw_set_transform(ds.pos, 0.0, Vector2(sc, sc * 0.90))
			ci.draw_circle(Vector2.ZERO, ds.rad, Color(0.06, 0.04, 0.02, ds.alpha * (0.05 + float(i) * 0.03)))
			ci.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_fx_over(ci: CanvasItem) -> void:
	if board == null:
		return
	var now := _now()
	for f in _flakes:
		_draw_flake(ci, f, now)
	for d in _drops:
		_draw_drop(ci, d, now)
	if _hint >= 0:
		var pulse := 0.5 + 0.5 * sin(now * TAU / 1.2)
		ci.draw_arc(center_of(_hint), _cell * (0.3 + 0.08 * pulse), 0, TAU, 48, Color("#ffd27a", 0.5 + 0.4 * pulse), 3.0, true)
	_draw_bead_pointer(ci, now)
	if _drag_kind != "":
		_draw_drag_ghost(ci)
	if _restore_t0 >= 0.0:
		_draw_sweep(ci, clampf((now - _restore_t0) / RESTORE, 0.0, 1.0))


func _draw_drag_ghost(ci: CanvasItem) -> void:
	var ok := _drag_cell >= 0
	var alpha := 0.94 if ok else 0.62
	if _drag_kind == "tape":
		var w := _cell * 0.90
		var h := _cell * 0.23
		for rot in [PI * 0.25, -PI * 0.25]:
			ci.draw_set_transform(_drag_pos + Vector2(0, 4.0), rot, Vector2.ONE)
			ci.draw_rect(Rect2(-w * 0.46, -h * 0.42, w * 0.92, h * 0.84), Color(0.04, 0.03, 0.02, 0.24 * alpha))
			ci.draw_set_transform(_drag_pos, rot, Vector2.ONE)
			ci.draw_texture_rect(_tex.tape_tex, Rect2(-w * 0.5, -h * 0.5, w, h), false, Color(0.95, 0.90, 0.78, alpha))
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	elif _drag_kind == "palette":
		var rad := _cell * 0.34
		for i in 3:
			ci.draw_circle(_drag_pos + Vector2(0, 4.0 + float(i) * 1.2), rad * (1.04 - float(i) * 0.05), Color(0.04, 0.03, 0.02, 0.14 * alpha))
		ci.draw_circle(_drag_pos, rad, Color(0.88, 0.85, 0.79, alpha))
		ci.draw_circle(_drag_pos + Vector2(rad * 0.04, rad * 0.04), rad * 0.70, Color(0.93, 0.91, 0.86, alpha))
		ci.draw_arc(_drag_pos, rad * 0.74, PI * 0.9, PI * 1.9, 24, Color(0.45, 0.42, 0.37, 0.42 * alpha), 1.4, true)
		ci.draw_arc(_drag_pos, rad * 0.56, PI * 1.05, PI * 1.55, 16, Color(1.0, 1.0, 1.0, 0.72 * alpha), 2.0, true)


func _ensure_tape_sprite(idx: int) -> Sprite2D:
	while _tape_sprites.size() <= idx:
		var sp := Sprite2D.new()
		sp.light_mask = 2
		sp.texture = _tex.tape_tex
		_tape_root.add_child(sp)
		_tape_sprites.append(sp)
	var s := _tape_sprites[idx]
	s.visible = true
	return s


func _ensure_dab_sprite(idx: int, shaded: bool) -> Sprite2D:
	while _dab_sprites.size() <= idx:
		var sp := Sprite2D.new()
		sp.light_mask = 2
		_dab_root.add_child(sp)
		_dab_sprites.append(sp)
	var s := _dab_sprites[idx]
	if shaded:
		if not (s.material is ShaderMaterial):
			var mat := ShaderMaterial.new()
			mat.shader = _dab_shader
			mat.set_shader_parameter("crack_tex", _tex.crack_mask)
			mat.set_shader_parameter("crack_norm_tex", _tex.crack_normal)
			s.material = mat
		s.modulate = Color.WHITE
		s.light_mask = 2
	else:
		s.material = null
		s.light_mask = 1
	s.visible = true
	return s


func _set_dab_params(sp: Sprite2D, variant: int, color_a: Color, color_b: Color, has_mix: float, wet: float, crack: float, dull: float, alpha_mul: float, mix_variant: int) -> void:
	sp.texture = _tex.dab_albedo[variant]
	var mat := sp.material as ShaderMaterial
	mat.set_shader_parameter("normal_tex", _tex.dab_normal[variant])
	mat.set_shader_parameter("spec_tex", _tex.dab_spec[variant])
	mat.set_shader_parameter("mix_tex", _tex.mix_swirl[mix_variant])
	mat.set_shader_parameter("color_a", color_a)
	mat.set_shader_parameter("color_b", color_b)
	mat.set_shader_parameter("has_mix", has_mix)
	mat.set_shader_parameter("wet", wet)
	mat.set_shader_parameter("crack", crack)
	mat.set_shader_parameter("dull", dull)
	mat.set_shader_parameter("alpha_mul", alpha_mul)


func _sync_dabs(now: float) -> void:
	_shadow_dabs.clear()
	_shadow_tapes.clear()
	var t_idx := 0
	var d_idx := 0
	if board != null and not _tex.is_empty():
		var tape_scale := Vector2(_cell * 0.90 / 256.0, _cell * 0.23 / 64.0)
		var tape_sh_size := Vector2(_cell * 0.84, _cell * 0.17)
		for c in board.w * board.h:
			if board.blocked[c] or Rules.is_taped(board, hp, c):
				var fresh := not board.blocked[c]
				var tcol := Color("#efe4c6") if fresh else Color("#a8a090")
				var at := center_of(c)
				for rot in [PI * 0.25, -PI * 0.25]:
					var sp := _ensure_tape_sprite(t_idx)
					t_idx += 1
					sp.position = at
					sp.rotation = rot
					sp.scale = tape_scale
					sp.modulate = tcol
					_shadow_tapes.append({"pos": at + Vector2(0, _cell * 0.032), "rot": rot, "size": tape_sh_size})
		var preview = _preview()
		var glints: Array = preview.hits if preview != null else []
		var active_tool := _drag_kind if _drag_kind != "" else armed_tool
		if active_tool == "palette":
			var pc := _drag_cell if _drag_kind == "palette" else (cursor if cursor >= 0 else _hover)
			if pc >= 0 and Rules.can_palette(board, hp, pc):
				glints = Rules.palette_sources(board, hp, pc)
		var base_scale := _cell * 0.96 / 256.0
		var b_seed := hash(board.id)
		for c in board.w * board.h:
			var t := Rules.tile_on(board, hp, c)
			var h: int = hp[t] if t >= 0 else 0
			var lt := board.tile_at[c]
			if lt < 0 and _lift.has(board.off_add + c) and not _lift[board.off_add + c].flaked:
				lt = board.off_add + c
			if lt >= 0 and _lift.has(lt) and not _lift[lt].flaked: # mid-lift: drawn as it was
				t = lt
				h = _lift[lt].hp
			if t < 0:
				continue
			var at := center_of(c)
			if Rules.is_added(board, t):
				var v := t & 3
				var rot := (float(absi(t * 29) % 100) / 100.0 - 0.5) * 0.10
				var wet_a := 0.0
				if _shine.has(t):
					wet_a = 0.6 * sin(clampf((now - _shine[t]) / 1.2, 0.0, 1.0) * PI)
				if glints.has(t):
					wet_a = maxf(wet_a, 0.25 + 0.10 * sin(now * 5.0))
				var gone_a := false
				var crack_a := 0.0
				var ca: Color
				var cb: Color
				var has_m := 0.0
				if _lift.has(t):
					var la: Dictionary = _lift[t]
					var ka: float = now - la.start
					if now >= la.flake:
						gone_a = true
					elif ka >= 0.0:
						wet_a = maxf(wet_a, sin(clampf(ka / maxf(la.glisten, 0.001), 0.0, 1.0) * PI / 2.0))
						crack_a = _ease(clampf((ka - la.glisten) / maxf(la.crack, 0.001), 0.0, 1.0))
					ca = la.col
					var sec: int = la.second
					cb = PIGMENTS[sec] if sec >= 0 else ca
					has_m = 1.0 if sec >= 0 else 0.0
				else:
					var ks := Rules.added_pigments(board, hp, t - board.off_add)
					ca = PIGMENTS[ks[0]]
					cb = PIGMENTS[ks[1]] if ks.size() > 1 else ca
					has_m = 1.0 if ks.size() > 1 else 0.0
				if gone_a:
					continue
				var top_a := at - Vector2(0, _cell * 0.06 * crack_a)
				var grow_a := 1.0 + 0.06 * crack_a
				var alpha_a := 1.0 - 0.3 * crack_a
				var sm_a := 1.0 + 2.0 * crack_a
				var sp := _ensure_dab_sprite(d_idx, true)
				d_idx += 1
				sp.position = top_a
				sp.rotation = rot
				sp.scale = Vector2.ONE * (base_scale * 0.82 * grow_a)
				_set_dab_params(sp, v, ca, cb, has_m, wet_a, crack_a, 0.0, alpha_a, v)
				_shadow_dabs.append({"pos": top_a + Vector2(0, _cell * 0.038 * sm_a), "rad": _cell * 0.34 * grow_a, "alpha": 0.9 * alpha_a})
				continue
			var v := (b_seed + t * 13) & 3
			var rot := (float(absi(b_seed + t * 29) % 100) / 100.0 - 0.5) * 0.10
			var wet := 0.0
			if _shine.has(t):
				wet = 0.6 * sin(clampf((now - _shine[t]) / 1.2, 0.0, 1.0) * PI)
			if glints.has(t):
				wet = maxf(wet, 0.25 + 0.10 * sin(now * 5.0))
			var gone := false
			var crack := 0.0
			if _lift.has(t):
				var l: Dictionary = _lift[t]
				var k: float = now - l.start
				if now >= l.flake:
					gone = true
				elif k >= 0.0:
					wet = maxf(wet, sin(clampf(k / maxf(l.glisten, 0.001), 0.0, 1.0) * PI / 2.0))
					crack = _ease(clampf((k - l.glisten) / maxf(l.crack, 0.001), 0.0, 1.0))
			var top_at := at - Vector2(0, _cell * 0.06 * crack)
			var grow := 1.0 + 0.06 * crack
			var alpha := 1.0 - 0.3 * crack
			var shadow_mul := 1.0 + 2.0 * crack
			if h >= 2:
				var under := PIGMENTS[board.under_color[t]]
				if board.under_color[t] == board.tile_color[t]:
					under = _under_shade(under)
				var sp_under := _ensure_dab_sprite(d_idx, true)
				d_idx += 1
				sp_under.position = at
				sp_under.rotation = rot
				sp_under.scale = Vector2.ONE * base_scale
				_set_dab_params(sp_under, v, under, under, 0.0, 0.0, 0.0, 0.0, 1.0, v)
				_shadow_dabs.append({"pos": at + Vector2(0, _cell * 0.02), "rad": _cell * 0.38, "alpha": 1.0})
				if not gone:
					var top_v := (v + 1) & 3
					var top_pos := top_at + Vector2(0, -_cell * 0.015)
					var sp_sh := _ensure_dab_sprite(d_idx, false)
					d_idx += 1
					sp_sh.texture = _tex.dab_albedo[top_v]
					sp_sh.position = top_pos + Vector2(0, _cell * 0.028 * shadow_mul)
					sp_sh.rotation = rot * 1.3
					sp_sh.scale = Vector2.ONE * (base_scale * 0.67 * grow)
					sp_sh.modulate = Color(0.04, 0.02, 0.01, 0.2 * alpha)
					var sp_top := _ensure_dab_sprite(d_idx, true)
					d_idx += 1
					sp_top.position = top_pos
					sp_top.rotation = rot * 1.3
					sp_top.scale = Vector2.ONE * (base_scale * 0.64 * grow)
					var tc_col := PIGMENTS[board.tile_color[t]]
					_set_dab_params(sp_top, top_v, tc_col, tc_col, 0.0, wet, crack, 0.0, alpha, top_v)
				continue
			if gone:
				continue
			var mix_c: int = board.mix_color[t]
			var ca := PIGMENTS[board.under_color[t]]
			var cb := PIGMENTS[mix_c] if mix_c >= 0 else ca
			var dull := 1.0 if Rules.is_original(board, t) else 0.0
			var sp := _ensure_dab_sprite(d_idx, true)
			d_idx += 1
			sp.position = top_at
			sp.rotation = rot
			sp.scale = Vector2.ONE * (base_scale * grow)
			_set_dab_params(sp, v, ca, cb, 1.0 if mix_c >= 0 else 0.0, wet, crack, dull, alpha, v)
			_shadow_dabs.append({"pos": top_at + Vector2(0, _cell * 0.02 * shadow_mul), "rad": _cell * 0.38 * grow, "alpha": alpha})
	for i in range(t_idx, _tape_sprites.size()):
		_tape_sprites[i].visible = false
	for i in range(d_idx, _dab_sprites.size()):
		_dab_sprites[i].visible = false


## Lines of sight from the cell under the pointer / cursor, or null.
func _preview():
	if not (interactive and show_sight) or armed_tool != "" or _drag_kind != "":
		return null
	var from := cursor if cursor >= 0 else _hover
	if from < 0:
		return null
	var r = Rules.probe(board, hp, from)
	if r == null:
		return null
	r.from = from
	return r


func _draw_preview(ci: CanvasItem, r: Dictionary) -> void:
	var lit: bool = r.hits.size() >= 2
	for ray in r.rays:
		var seg := _ray_segment(r.from, ray)
		var hit: bool = ray.tile >= 0 and r.hits.has(ray.tile)
		var alpha := (0.62 if hit else 0.28) if lit else 0.24
		ci.draw_dashed_line(_px(seg[0]), _px(seg[1]), Color(RAY, alpha), 2.0, 6.0)
		ci.draw_dashed_line(_px(seg[0]), _px(seg[1]), Color(0.98, 0.92, 0.78, alpha * 0.75), 1.0, 6.0)
	ci.draw_circle(center_of(r.from), _cell * 0.055, Color(RAY, 0.6))
	ci.draw_circle(center_of(r.from), _cell * 0.032, Color(0.98, 0.92, 0.78, 0.75))


func _draw_trail(ci: CanvasItem, tr: Dictionary, now: float) -> void:
	var p := _ease_out(clampf((now - tr.t0) / maxf(0.001, tr.dur), 0.0, 1.0))
	if p <= 0.0:
		return
	var fade := 1.0 - clampf((now - tr.t0 - tr.dur) / (1.5 if tr.fizzle else TRAIL_LIFE), 0.0, 1.0)
	var a := _px(tr.a)
	var b := _px((tr.a as Vector2).lerp(tr.b, p))
	var length := a.distance_to(b)
	if length < 1.0:
		return
	var n := (b - a).normalized().orthogonal()
	var steps := maxi(2, int(length / 6.0))
	var wet := PackedVector2Array()
	var shine := PackedVector2Array()
	for i in steps + 1:
		var s := float(i) / steps
		var j := sin(s * length * 0.09 + tr.a.x * 3.0) * _cell * 0.02
		wet.append(a.lerp(b, s) + n * j)
		shine.append(a.lerp(b, s) + n * (j - _cell * 0.04))
	ci.draw_polyline(wet, Color(0.2, 0.13, 0.08, 0.28 * fade), _cell * 0.2, true)
	ci.draw_polyline(wet, Color(0.2, 0.13, 0.08, 0.2 * fade), _cell * 0.09, true)
	ci.draw_polyline(shine, Color(1, 0.96, 0.86, 0.35 * fade), maxf(1.0, _cell * 0.025), true)
	# the threads swelling across the wet line: the weave the solvent follows
	var d := 4.0
	var ticks := PackedVector2Array()
	while d < length:
		var q := a.lerp(b, d / length)
		ticks.append(q - n * _cell * 0.1)
		ticks.append(q + n * _cell * 0.1)
		d += 4.2
	if ticks.size() >= 2:
		ci.draw_multiline(ticks, Color(0.16, 0.1, 0.05, 0.22 * fade), 1.0)
	if p < 1.0:
		ci.draw_circle(b, _cell * 0.035, Color(1, 0.97, 0.9, 0.9))


## Wet where paint came off: an uneven blot soaking outward along the weave, never a disc (designer,
## 2026-12-06: a perfect circle looked artificial). Its outline is seeded by the cell, so each blot keeps
## its own shape while it spreads and dries.
func _draw_stain(ci: CanvasItem, s: Dictionary, now: float) -> void:
	var k: float = clampf((now - s.t0) / 3.0, 0.0, 1.0)
	var at: Vector2 = s.at
	var seed := int(at.x * 37.0 + at.y * 101.0)
	var spread := _ease_out(minf(1.0, k * 2.5)) # soaks out fast, then only dries
	var fade := 1.0 - smoothstep(0.35, 1.0, k)
	for layer in 3:
		var r := _cell * (0.20 + 0.09 * layer) * (0.55 + 0.45 * spread)
		var pts := PackedVector2Array()
		var n := 30
		for i in n:
			var a := TAU * i / n
			var w := 1.0 + 0.22 * sin(a * 3.0 + seed * 0.7 + layer) + 0.12 * sin(a * 7.0 + seed * 1.3) 				+ 0.07 * sin(a * 13.0 + seed * 2.1 + layer * 0.5)
			# the weave pulls the wet along the threads (horizontal and vertical) a little further
			w *= 1.0 + 0.12 * pow(absf(cos(2.0 * a)), 6.0)
			pts.append(_px(at) + Vector2.from_angle(a) * r * w)
		ci.draw_colored_polygon(pts, Color(0.16, 0.1, 0.06, (0.12 - 0.03 * layer) * fade))


## The drop as a real drop (designer, 2026-12-02: the first one felt snappy):
## light gathers into a bead that swells (fast, then slower), sags under its weight and trembles;
## it lets go and falls under gravity (slow at first, never slowing at the end), stretching into a
## tear as it speeds up; on landing it squashes flat, throws a few droplets, and a ring spreads.
func _draw_drop(ci: CanvasItem, d: Dictionary, now: float) -> void:
	var k: float = now - d.t0
	var gather: float = d.gather
	var fall: float = d.fall - d.gather
	var at := _px(d.at)
	var from := _px(d.from)
	var r0 := _cell * DROP_R * float(d.get("size", 1.0))
	var water := DROP_WATER
	if gather > 0.0 and k < gather:
		_draw_gathering(ci, from, k / gather)
	elif fall > 0.0 and k < gather + fall:
		var s := (k - gather) / fall                    # 0..1 of the fall
		var y := from.y + (at.y - from.y) * s * s        # gravity: distance grows with the square of time
		var x := lerpf(from.x, at.x, s)                  # (the bead may have been a little off the cell)
		_draw_bead(ci, Vector2(x, y), r0, Vector2(1.0 - 0.2 * s, 1.0 + 0.5 * s), 1.6 * s, water)
	elif k < gather + fall + SPLASH:
		var t := k - gather - fall
		var s := _ease_out(t / SPLASH)
		if t < 0.1: # the squash on impact
			var q := t / 0.1
			ci.draw_set_transform(at, 0.0, Vector2(1.0 + 2.2 * q, 0.55 - 0.35 * q))
			ci.draw_circle(Vector2.ZERO, r0, Color(water, 0.9 * (1.0 - q)))
			ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		var u := t / 0.38 # a few droplets thrown up and falling back
		if u < 1.0:
			for i in 4:
				var a := -PI / 2 + (i - 1.5) * 0.55 + sin(d.t0 * 7.0 + i) * 0.15
				var v := Vector2(cos(a) * 0.9, sin(a) * 1.5) * _cell * 0.32
				var p := at + v * u + Vector2(0, _cell * 0.45 * u * u)
				ci.draw_circle(p, r0 * 0.28, Color(water, 0.8 * (1.0 - u)))
		var ring := PackedVector2Array()
		var rr := _cell * (0.08 + s * 0.38)
		var dseed: float = d.t0 * 13.0
		for i in 37:
			var a := TAU * i / 36.0
			var w := 1.0 + 0.10 * sin(a * 3.0 + dseed) + 0.05 * sin(a * 5.0 + dseed * 1.7)
			ring.append(at + Vector2(cos(a), sin(a) * 0.78) * rr * w)
		ci.draw_polyline(ring, Color(0.98, 0.94, 0.86, 0.5 * (1.0 - s)), 1.5, true)
		var mark := PackedVector2Array()
		for i in 20:
			var a := TAU * i / 20.0
			mark.append(at + Vector2.from_angle(a) * _cell * (0.1 + 0.06 * s) * (1.0 + 0.2 * sin(a * 3.0 + dseed) + 0.1 * sin(a * 7.0 - dseed)))
		ci.draw_colored_polygon(mark, Color(0.24, 0.16, 0.1, 0.28 * (1.0 - s)))


const DROP_HEIGHT := 0.45 ## cells above the cell where the drop gathers before it falls
const DROP_WATER := Color(0.9, 0.95, 0.93, 0.92)
const BEAD_R := 0.04     ## the pointer bead's radius, in cells (a full drop: DROP_R)
const DROP_R := 0.065
const BEAD_FLOAT := 0.22 ## how far above the mouse pointer the bead floats, in cells


func _drop_point(c: int) -> Vector2:
	return center_of(c) - Vector2(0, _cell * DROP_HEIGHT)


## A drop gathering at `top` (keyboard / gamepad strikes), s = 0..1 of the way to full size.
func _draw_gathering(ci: CanvasItem, top: Vector2, s: float) -> void:
	ci.draw_circle(top, _cell * (0.2 - 0.12 * s), Color(1, 0.86, 0.62, 0.16 * (1.0 - s) + 0.04)) # the light condensing
	var r := _cell * DROP_R * sqrt(s)
	var sag := 1.0 + 0.25 * smoothstep(0.4, 1.0, s)
	_draw_bead(ci, top + Vector2(0, r * (sag - 1.0)), r, Vector2(1.0 / sqrt(sag), sag), 0.0, DROP_WATER)


## A bead of liquid at `at`, radius r, stretched by `stretch`, with a tail of `tail` radii pointing up.
func _draw_bead(ci: CanvasItem, at: Vector2, r: float, stretch: Vector2, tail: float, col: Color) -> void:
	if r < 0.5:
		return
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		var p := Vector2(cos(a), sin(a))
		if p.y < 0.0: # upper half drawn out into a tear
			p.y *= 1.0 + tail
			p.x *= 1.0 - 0.55 * (-p.y / (1.0 + tail)) * (tail / (1.0 + tail))
		pts.append(at + p * r * stretch)
	ci.draw_colored_polygon(pts, col)
	ci.draw_circle(at + Vector2(-0.35, -0.3) * r * stretch, r * 0.25, Color(1, 1, 1, 0.8))


func _draw_flake(ci: CanvasItem, f: Dictionary, now: float) -> void:
	var k: float = (now - f.t0) / f.life
	var s: float = f.s * _cell * 2.2
	ci.draw_set_transform(_px(f.p), f.rot, Vector2(cos(f.curl + k * 5.0), 1.0))
	var a := 1.0 - clampf((k - 0.55) / 0.45, 0.0, 1.0)
	var tex_f: Texture2D = _tex.flakes[f.get("kind", 0)]
	ci.draw_texture_rect(tex_f, Rect2(-s * 0.5, -s * 0.5, s, s), false, Color(f.col, a))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## The prototype's same-paint undercoat: CSS brightness(.68) saturate(.9).
static func _under_shade(c: Color) -> Color:
	var d := Color(c.r * 0.68, c.g * 0.68, c.b * 0.68, c.a)
	var grey := d.get_luminance()
	return Color(lerpf(grey, d.r, 0.9), lerpf(grey, d.g, 0.9), lerpf(grey, d.b, 0.9), c.a)


## A band of warm light crossing the painting as the overpaint lets go.
func _draw_sweep(ci: CanvasItem, k: float) -> void:
	var r := _paint_rect
	var x := r.position.x - r.size.x * 0.4 + r.size.x * 1.8 * k
	var half := r.size.x * 0.22
	var tilt := r.size.y * 0.3
	var band := PackedVector2Array([Vector2(x - half, r.position.y), Vector2(x + half, r.position.y), Vector2(x + half - tilt, r.end.y), Vector2(x - half - tilt, r.end.y)])
	var rect := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var strength := 0.3 * (1.0 - k * 0.6)
	for poly in Geometry2D.intersect_polygons(band, rect):
		var cols := PackedColorArray()
		for p in poly:
			var centre := x - tilt * (p.y - r.position.y) / r.size.y
			cols.append(Color(1, 0.86, 0.63, strength * (1.0 - clampf(absf(p.x - centre) / half, 0.0, 1.0))))
		ci.draw_polygon(poly, cols)
