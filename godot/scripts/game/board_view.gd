extends Control
## The board as a painting under overpaint (theme decided 2026-12-01; staging from mockups/paint).
## Layers, bottom to top: the frame and the hidden painting, the overpaint (a shader that opens where
## paint came off), the effects (solvent, dabs, flakes, lines of sight, cursor), and the drying.
## The art is placeholder, drawn in code (canvas_art.gd).
## Shows a state, previews the lines of sight from the cell under the pointer, plays strikes, and reports
## clicks on cells. It never changes the state itself: play.gd does.

signal cell_pressed(cell: int)
signal cue(sound: String, pitch: float)  ## a sound for what the material is doing right now (sfx.gd)

const Rules := preload("res://scripts/core/rules.gd")
const Art := preload("res://scripts/game/canvas_art.gd")

const PIGMENTS := Art.PIGMENTS
const RAY := Color("#f4e9c8")
const MAX_CELL := 104.0
const PAD := 0.35       ## painting around the cells, in cells
const FRAME_W := 0.26   ## the frame, in cells
const DRY_IN := 7.0     ## seconds for the canvas to dry dull once the room turns
const DRY_OUT := 3.0    ## and to come back
## A strike is physical, never snappy (designer, 2026-12-02), but it never makes the player wait: the
## state changes at once and the staging plays on behind (a new move, undo or restart never waits for
## it). Kept short so a puzzle's many retries do not become a toll. Times in seconds.
const GATHER := 0.32    ## the drop of solvent gathers in the air above the cell (keyboard / gamepad)...
const DROP := 0.54      ## ...and has landed by this time (the fall itself is DROP - GATHER, under gravity)
const SWELL := 0.9      ## a drop held by the button / finger swells to full size this slowly
const SPEED := 7.0      ## cells per second the solvent soaks along the threads (slowing as it goes)
const GLISTEN := 0.18   ## a reached dab turns wet...
const CRACK := 0.32     ## ...then cracks and lifts, then falls away as flakes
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
var _fx: Painter
var _dry_layer: Painter
var _scene_vp: SubViewport
var _veil_vp: SubViewport
var _rendered := ""       ## which painting at which size the viewports hold
var _shapes := {}         ## tile -> {shape, marks}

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
	_scene_vp = _viewport()
	_veil_vp = _viewport()
	_art = _layer(_draw_art)
	_veil = _layer(_draw_veil)
	_veil.material = _shader_material(Art.VEIL_SHADER)
	_fx = _layer(_draw_fx)
	_dry_layer = _layer(_draw_dry)
	_dry_layer.material = _shader_material(Art.DRY_SHADER)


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
	_shapes.clear()
	var seed := hash(board.id)
	for t in board.n_tiles:
		_shapes[t] = {"shape": Art.dab_shape(seed + t * 13), "marks": Art.dab_marks(seed + t * 13)}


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
	_fx.queue_redraw()


# ---------- layout ----------

func _layout() -> void:
	if board == null:
		return
	var span := Vector2(board.w, board.h) + Vector2.ONE * 2.0 * (PAD + FRAME_W)
	_cell = floorf(minf(minf(size.x / span.x, size.y / span.y), MAX_CELL))
	_origin = ((size - Vector2(board.w, board.h) * _cell) / 2.0).floor()
	_paint_rect = Rect2(_origin - Vector2.ONE * PAD * _cell, Vector2(board.w, board.h) * _cell + Vector2.ONE * 2.0 * PAD * _cell)
	_render_art()
	var m: ShaderMaterial = _veil.material
	m.set_shader_parameter("grid", Vector2(board.w, board.h))
	m.set_shader_parameter("pad", PAD)
	_dry_layer.material.set_shader_parameter("rect_size", _paint_rect.size)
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
	for pair in [[_scene_vp, func(ci): Art.draw_scene(ci, s, seed)], [_veil_vp, func(ci): Art.draw_veil(ci, s, seed)]]:
		var vp: SubViewport = pair[0]
		var p: Painter = vp.get_child(0)
		vp.size = Vector2i(ceili(s.x), ceili(s.y))
		p.size = s
		p.paint = pair[1]
		p.queue_redraw()
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _redraw() -> void:
	for l in [_art, _veil, _fx, _dry_layer]:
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
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var c := cell_at(event.position)
		if event.pressed:
			_mouse_down = true
			_hold(c)
		elif _mouse_down:
			_mouse_down = false
			_let_go(c)
		accept_event()


## Gather a drop over cell c (an empty cell, when a strike may be made), or let it go if c is not one.
func _hold(c: int) -> void:
	if c == _held:
		return
	if c >= 0 and interactive and board != null and Rules.probe(board, hp, c) != null:
		_held = c
		_held_t0 = _now()
	else:
		_held = -1
	_fx.queue_redraw()


## The button or finger is lifted over cell c: the gathered drop falls there (or nothing, if cancelled).
func _let_go(c: int) -> void:
	if _held >= 0 and c == _held and interactive:
		cell_pressed.emit(c) # play.gd strikes now, taking the gathered drop (see _strike)
	_held = -1
	_fx.queue_redraw()


func _set_hover(c: int) -> void:
	if c != _hover:
		_hover = c
		_fx.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_mouse_in = false
	if what == NOTIFICATION_MOUSE_EXIT and not _touching and not _mouse_down:
		_hover = -1
		_held = -1
		_fx.queue_redraw()


func set_cursor(c: int) -> void:
	if c != cursor:
		cursor = c
		_fx.queue_redraw()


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
	_fx.queue_redraw()


func _strike(cell: int, t0: float, hits: Array, fizzle: bool) -> float:
	var r = Rules.probe(board, hp, cell)
	if r == null:
		_held = -1
		return 0.0
	# a drop gathered by a held button / finger falls at once, at the size it reached; otherwise
	# (keyboard, gamepad) it gathers first
	var full := GATHER * pace
	var gathered := full
	var size := 1.0
	if _held == cell:
		gathered = minf(t0 - _held_t0, SWELL * pace)
		size = clampf(sqrt(gathered / maxf(SWELL * pace, 0.001)), 0.45, 1.0)
	var held := _held == cell
	_held = -1
	var fall := (DROP - GATHER) * pace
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
		var dur := (dist / SPEED) * (1.0 + 0.15 * dist) * pace
		_trails.append({"a": seg[0], "b": seg[1], "t0": t0 + land, "dur": dur, "fizzle": fizzle})
		if ray.tile >= 0:
			var arrive := land + dur
			var lift := (GLISTEN + CRACK) * pace
			if hits.has(ray.tile):
				var t: int = ray.tile
				if _lift.has(t) and not _lift[t].flaked: # still falling from the last strike: let it go now
					_lift[t].flake = t0
					_spawn_due(t0)
				_lift[t] = {"start": t0 + arrive, "glisten": GLISTEN * pace, "crack": CRACK * pace, "flake": t0 + arrive + lift, "flaked": false, "hp": hp[t]}
				end = maxf(end, arrive + lift)
			else:
				_shine[ray.tile] = t0 + arrive
	while _trails.size() > 16:
		_trails.pop_front()
	_fx.queue_redraw()
	return end


## Let the dabs whose time has come fall away as flakes.
func _spawn_due(now: float) -> void:
	for t in _lift:
		var l: Dictionary = _lift[t]
		if l.flaked or now < l.flake:
			continue
		l.flaked = true
		var c := _cell_center(board.tile_cell[t])
		var col := PIGMENTS[board.tile_color[t] if l.hp >= 2 else board.under_color[t]]
		var second := -1 if l.hp >= 2 else board.mix_color[t]
		for k in 16:
			var a := randf() * TAU
			var sp := 0.25 + randf() * 0.6
			var fc := PIGMENTS[second] if second >= 0 and k % 3 == 0 else col
			_flakes.append({"p": c + Vector2.from_angle(a) * 0.2, "v": Vector2.from_angle(a) * sp + Vector2(0, -0.5),
				"rot": randf() * TAU, "vr": (randf() - 0.5) * 3.5, "s": 0.05 + randf() * 0.1,
				"col": fc.darkened(0.1 + randf() * 0.35), "t0": now, "life": 2.2 + randf() * 0.8, "curl": randf() * TAU})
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
	if busy or _hint >= 0 or _held >= 0:
		_update_veil(now)
		_veil.queue_redraw()
	if busy or _hint >= 0 or _held >= 0 or _bead_a > 0.0 or _pool_a > 0.0:
		_fx.queue_redraw()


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
	_bead_grow = move_toward(_bead_grow, 1.0, dt * 1.6)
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
const GRID_A := 0.07      ## the threads' strength away from the light...
const GRID_LIT := 0.2     ## ...and added right under it
const GRID_REACH := 1.4   ## how far the light reaches along them, in cells


func _draw_grid(ci: CanvasItem) -> void:
	var lines: Array = []
	for x in board.w + 1:
		lines.append([Vector2(x, 0), Vector2(x, board.h)])
	for y in board.h + 1:
		lines.append([Vector2(0, y), Vector2(board.w, y)])
	var light := (_pool - _origin) / _cell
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
			cols.append(Color(0.96, 0.9, 0.78, GRID_A + GRID_LIT * lit))
		ci.draw_polyline_colors(pts, cols, 1.0, true)


## The light the bead carries, falling on the cell the drop would land on; while a drop is held there
## the cloth under it darkens as the drop grows heavy.
func _draw_pool(ci: CanvasItem, now: float) -> void:
	if _pool_a <= 0.01:
		return
	for i in 5:
		ci.draw_circle(_pool, _cell * (0.42 - i * 0.07), Color(1, 0.86, 0.6, 0.045 * _pool_a))
	if _held >= 0:
		var s := clampf((now - _held_t0) / maxf(SWELL * pace, 0.001), 0.0, 1.0)
		ci.draw_circle(_pool, _cell * 0.18 * (0.6 + 0.4 * s), Color(0.2, 0.13, 0.08, 0.16 * s * _pool_a))


## The pointer: a small bead of solvent with light in it, swaying as it moves. Held, it swells slowly
## and hangs heavy, still, waiting to fall (designer, 2026-12-02: a sudden tremble broke the quiet).
func _draw_bead_pointer(ci: CanvasItem, now: float) -> void:
	if _bead_a <= 0.001:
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
	for i in 6: # the frame's shadow on the wall
		ci.draw_rect(Rect2(outer.position + Vector2(0, 6 + i * 3), outer.size).grow(i * 4), Color(0, 0, 0, 0.07))
	ci.draw_polygon(PackedVector2Array([outer.position, Vector2(outer.end.x, outer.position.y), outer.end, Vector2(outer.position.x, outer.end.y)]),
		PackedColorArray([Color("#5a3f2a"), Color("#3b2819"), Color("#22160f"), Color("#3b2819")]))
	ci.draw_rect(_paint_rect.grow(f * 0.35), Color(0.82, 0.69, 0.43, 0.55), false, 1.5)
	ci.draw_texture_rect(_scene_vp.get_texture(), _paint_rect, false)
	ci.draw_rect(_paint_rect.grow(1), Color(0, 0, 0, 0.6), false, 2.0)


func _draw_veil(ci: CanvasItem) -> void:
	if board != null:
		ci.draw_texture_rect(_veil_vp.get_texture(), _paint_rect, false)


func _draw_dry(ci: CanvasItem) -> void:
	if board != null and _dry > 0.001:
		ci.draw_rect(_paint_rect, Color.WHITE)


func _draw_fx(ci: CanvasItem) -> void:
	if board == null:
		return
	var now := _now()
	for s in _stains:
		var k: float = (now - s.t0) / 3.0
		ci.draw_circle(_px(s.at), _cell * 0.38 * (1.0 + k * 0.2), Color(0.16, 0.1, 0.06, 0.3 * (1.0 - k)))
	for tr in _trails:
		_draw_trail(ci, tr, now)
	_draw_grid(ci)
	var preview = _preview()
	if preview != null:
		_draw_preview(ci, preview)
	_draw_pool(ci, now)
	for c in board.w * board.h:
		var r := Rect2(_origin + Vector2(c % board.w, c / board.w) * _cell, Vector2(_cell, _cell))
		if board.blocked[c]:
			Art.draw_tape(ci, r, false)
		elif Rules.is_taped(board, hp, c):
			Art.draw_tape(ci, r, true)
	var glints: Array = preview.hits if preview != null else []
	for c in board.w * board.h:
		var t := Rules.tile_on(board, hp, c)
		var h: int = hp[t] if t >= 0 else 0
		var lt := board.tile_at[c]
		if lt >= 0 and _lift.has(lt) and not _lift[lt].flaked: # mid-lift: drawn as it was
			t = lt
			h = _lift[lt].hp
		if t >= 0:
			_draw_tile(ci, c, t, now, glints.has(t), h)
	for f in _flakes:
		_draw_flake(ci, f, now)
	for d in _drops:
		_draw_drop(ci, d, now)
	if _hint >= 0:
		var pulse := 0.5 + 0.5 * sin(now * TAU / 1.2)
		ci.draw_arc(center_of(_hint), _cell * (0.3 + 0.08 * pulse), 0, TAU, 48, Color("#ffd27a", 0.5 + 0.4 * pulse), 3.0, true)
	_draw_bead_pointer(ci, now)
	if _restore_t0 >= 0.0:
		_draw_sweep(ci, clampf((now - _restore_t0) / RESTORE, 0.0, 1.0))


## Lines of sight from the cell under the pointer / cursor, or null.
func _preview():
	if not (interactive and show_sight):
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
		ci.draw_dashed_line(_px(seg[0]), _px(seg[1]), Color(RAY, (0.5 if hit else 0.22) if lit else 0.2), 1.5, 6.0)
	ci.draw_circle(center_of(r.from), _cell * 0.05, Color(RAY, 0.5))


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
	if k < gather:
		_draw_gathering(ci, from, k / gather)
	elif k < gather + fall:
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
		ci.draw_set_transform(at, 0.0, Vector2(1.0, 0.78))
		ci.draw_arc(Vector2.ZERO, _cell * (0.08 + s * 0.38), 0, TAU, 40, Color(0.98, 0.94, 0.86, 0.5 * (1.0 - s)), 1.5, true)
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
		ci.draw_circle(at, _cell * (0.1 + 0.06 * s), Color(0.24, 0.16, 0.1, 0.28 * (1.0 - s)))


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
	var s: float = f.s * _cell
	ci.draw_set_transform(_px(f.p), f.rot, Vector2(cos(f.curl + k * 5.0), 1.0))
	var a := 1.0 - clampf((k - 0.55) / 0.45, 0.0, 1.0)
	var pts := PackedVector2Array()
	for j in 5:
		pts.append(Vector2.from_angle(TAU * j / 5.0) * s * (0.7 + 0.3 * sin(j * 2.3 + f.curl)))
	ci.draw_colored_polygon(pts, Color(f.col, a))
	ci.draw_line(Vector2(-s * 0.3, -s * 0.3), Vector2(0, -s * 0.3), Color(1, 1, 1, 0.25 * a), maxf(1.0, s * 0.15))
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_tile(ci: CanvasItem, c: int, t: int, now: float, glint: bool, h: int) -> void:
	var at := center_of(c)
	var rad := _cell * 0.36
	if Rules.is_added(board, t):
		var ks := Rules.added_pigments(board, hp, t - board.off_add)
		var sh0: Dictionary = _shapes.get(0, {"shape": Art.dab_shape(t), "marks": Art.dab_marks(t)})
		Art.draw_dab(ci, at, rad * 0.82, sh0.shape, sh0.marks, PIGMENTS[ks[0]], ks[1] if ks.size() > 1 else -1, 1.0)
		return
	var sh: Dictionary = _shapes[t]
	var wet := 0.0
	if _shine.has(t):
		wet = 0.6 * sin(clampf((now - _shine[t]) / 1.2, 0.0, 1.0) * PI)
	if glint:
		wet = maxf(wet, 0.22 + 0.08 * sin(now * 5.0))
	# a lift in progress: wet, then cracking and rising, then gone (the flakes take over)
	var gone := false
	var crack := 0.0
	if _lift.has(t):
		var l: Dictionary = _lift[t]
		var k: float = now - l.start
		if now >= l.flake:
			gone = true
		elif k >= 0.0:
			wet = maxf(wet, sin(clampf(k / l.glisten, 0.0, 1.0) * PI / 2.0))
			crack = _ease(clampf((k - l.glisten) / l.crack, 0.0, 1.0))
	var top_at := at - Vector2(0, _cell * 0.06 * crack)
	var grow := 1.0 + 0.06 * crack
	var alpha := 1.0 - 0.3 * crack
	if h >= 2:
		# two coats: a dab laid on a wider dab. The coat beneath is darkened when it is the same paint
		# (so a double coat is never missed); another pigment beneath keeps its own colour.
		var under := PIGMENTS[board.under_color[t]]
		if board.under_color[t] == board.tile_color[t]:
			under = _under_shade(under)
		Art.draw_dab(ci, at, rad, sh.shape, sh.marks, under, -1, 1.0, 0.0, 0.0, 1.0)
		if not gone:
			Art.draw_dab(ci, top_at, rad * 0.64 * grow, sh.shape, sh.marks, PIGMENTS[board.tile_color[t]], -1, alpha, wet, crack, 1.0 + 2.0 * crack)
		return
	if gone:
		return
	Art.draw_dab(ci, top_at, rad * grow, sh.shape, sh.marks, PIGMENTS[board.under_color[t]], board.mix_color[t], alpha, wet, crack, 1.0 + 2.0 * crack, Rules.is_original(board, t))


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
