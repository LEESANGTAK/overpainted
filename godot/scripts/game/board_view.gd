extends Control
## The board as glazed ceramic tiles on a bisque floor (designer's pick 2026-12-07, mockups/tiles; the paint
## theme before it is kept at tag overpainted-final). Shows a state, plays strikes, and reports clicks on
## cells. It never changes the state itself: play.gd does.
##
## A strike: light runs out from the struck cell along the grout, up, right, down and left. Where it
## reaches a matched tile the tile clacks, hops and falls away (a double coat loses its top coat only);
## a tile it reaches that does not match gives a small shake. The state changes at once; the staging
## plays on behind it and never blocks the next move.

signal cell_pressed(cell: int)
signal cue(sound: String, pitch: float)  ## a sound for what the tiles are doing right now (sfx.gd)
signal tool_toggled(kind: String)
signal tool_dropped(kind: String, cell: int)
signal tool_cancelled
signal laid_out           ## the board was laid out anew (its floor moved or changed size)

const Rules := preload("res://scripts/core/rules.gd")
const Tiles := preload("res://scripts/game/tile_art.gd")
const ToolTray := preload("res://scripts/game/tool_tray.gd")

const PIGMENTS := Tiles.PIGMENTS
const MAX_CELL := 104.0
const PAD := 0.22        ## grout around the cells, in cells
const DRY_IN := 0.25     ## seconds for the glaze to dull once the board is stuck (was 7 s; designer
						 ## 2026-12-07: a slow turn did not fit a light, quick game: say it at once)
const DRY_OUT := 0.25    ## and to come back
const JOLT := 0.32       ## every tile on a stuck board gives one shake this long
## Times in seconds for a lone strike. Strikes made in quick succession speed up (CHAIN_*), so a player
## who has the order in mind is not held back (playtest, 2026-12-05).
const SPEED := 13.0      ## cells per second the light runs along the grout
const RIPPLE := 0.35     ## how long a cell glows after the light has passed
const BEAM_HOLD := 0.35  ## a strike's beam stays this long once it has run its length, then fades...
const BEAM_FADE := 0.45  ## ...over this long
const GUIDE_BEAT := 1.5  ## seconds between two taps of the guide's finger
const HOP_V := 4.2       ## a matched tile's hop, cells per second upward...
const GRAVITY := 22.0    ## ...and its fall, cells per second squared
const PIECE_LIFE := 1.7     ## a tile that falls away (not collected: taken by the palette) fades by then
const LOAD_LIFE := 3.0      ## a tile on its way to the truck gives up after this long (it never should)
const SHRINK := 0.45        ## seconds over which a collected tile shrinks to its size in the truck
const SHARD_LIFE := 0.9     ## a cracked tile's shards fall and fade this long
const SHAKE := 0.18      ## a reached tile that does not match shakes this long
const CHAIN_WINDOW := 0.9  ## seconds since the last strike to count as a rapid chain
const CHAIN_DECAY := 0.80  ## multiplicative speed-up per chained move
const CHAIN_MIN := 0.45    ## floor multiplier so chained strikes stay readable
const RESTORE := 0.9     ## a band of light crosses the cleared floor
const APPEAR := 0.22     ## a tile set down by the palette settles into place

var board: Rules.Board
var hp: PackedByteArray
var interactive := true   ## false after a win or on a ruined board (a strike playing never blocks)
var show_sight := true    ## preview the lines of sight under the pointer (or the cursor)
var cursor := -1          ## the keyboard / gamepad cursor's cell, -1 when the mouse or touch is in use
var pace := 1.0           ## scales a strike's timing (tests run it fast)
var armed_tool := ""      ## "", "tape", or "palette"

var _cell := 64.0
var _origin := Vector2.ZERO
var _floor_rect := Rect2()
var _hover := -1
var _touching := false    ## a finger is down on the board (its cell is previewed in _hover)
var _touch_index := -1    ## which finger
var _mouse_down := false  ## the left button went down on the board and is still down
var _held := -1           ## cell pressed in while the button / finger is held, or -1
var _hint := -1           ## cell the hint points at
var _guide := -1          ## cell the first boards' tap guide points at (play.gd), -1 for none
var _dry := 0.0
var _dry_tween: Tween

var _floor: Painter       ## page, grout, empty cells, the light running
var _tiles: Painter       ## stones and tiles
var _over: Painter        ## falling tiles, hint, tool ghosts, the closing light
var _tray: ToolTray
var _drag_kind := ""
var _drag_pos := Vector2.ZERO
var _drag_cell := -1

# what is playing (times in seconds, _now())
var _lift := {}           ## tile -> {at, look, cell}: drawn as it was until the light reaches it
var _shake := {}          ## tile -> when the light reached it without a match
var _jolt_t0 := -10.0     ## when the whole board last shook (stuck)
var _appear := {}         ## cell -> when a palette tile is set down
var _sweeps := []         ## {cell, t0, speed, rays: [{d (Vector2), len, stop}]}
var _pieces := []         ## {look, p (cells), v, rot, vr, t0, move, keep}
var _shards := []         ## a cracked tile, shattered: {pts (px, around c), c (px), v (px/s), rot, vr, col, t0}
var truck                 ## truck.gd under the board (set by play.gd); collected tiles drop into its bed
var _move := 0            ## the move the strike now playing belongs to (history length after it)
var _cues := []           ## {at, sound, pitch}
var _restore_t0 := -1.0
var _last_strike_t := -10.0
var _chain := 0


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
	if _restore_t0 >= 0.0 and not Rules.is_won(board, hp):
		_restore_t0 = -1.0
	_sync_tray()
	_layout()
	_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	resized.connect(_layout)
	_floor = _layer(_draw_floor)
	_tiles = _layer(_draw_tiles)
	_over = _layer(_draw_over)
	_tray = ToolTray.new()
	_tray.visible = false
	_tray.tool_toggled.connect(func(kind: String): tool_toggled.emit(kind))
	_tray.drag_started.connect(_on_tray_drag_started)
	_tray.drag_moved.connect(_on_tray_drag_moved)
	_tray.drag_ended.connect(_on_tray_drag_ended)
	add_child(_tray)


func _layer(fn: Callable) -> Painter:
	var p := Painter.new()
	p.paint = fn
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(p)
	return p


static func _now() -> float:
	return Time.get_ticks_usec() / 1_000_000.0


func _new_board() -> void:
	_lift.clear()
	_shake.clear()
	_jolt_t0 = -10.0
	_appear.clear()
	_sweeps.clear()
	_pieces.clear()
	_shards.clear()
	if truck:
		truck.clear()
	_cues.clear()
	_restore_t0 = -1.0
	_last_strike_t = -10.0
	_chain = 0


# ---------- the room's mood ----------

## Dull the glaze (true) or let it come back (false), quickly: with the jolt and the line under the
## board, the sign that the board can no longer be cleared.
func set_dry(on: bool) -> void:
	if _dry_tween:
		_dry_tween.kill()
	_dry_tween = create_tween()
	_dry_tween.tween_method(_set_dry_amount, _dry, 1.0 if on else 0.0, DRY_IN if on else DRY_OUT)


## Every tile left gives one sharp shake at once: the board is stuck.
func play_jolt() -> void:
	_jolt_t0 = _now()
	_redraw()


## Jump straight to fresh (a new board).
func reset_dry() -> void:
	if _dry_tween:
		_dry_tween.kill()
	_set_dry_amount(0.0)


func _set_dry_amount(v: float) -> void:
	_dry = v
	_redraw()


func dry_amount() -> float:
	return _dry


func set_hint(c: int) -> void:
	_hint = c
	_over.queue_redraw()


## The first boards (playtest 2026-12-10: a new player tapped and dragged the tiles, never the empty cells):
## a finger taps on cell c, over and over, until the player strikes. -1 hides it.
func set_guide(c: int) -> void:
	if c == _guide:
		return
	_guide = c
	_over.queue_redraw()


func set_armed_tool(kind: String) -> void:
	if armed_tool == kind:
		return
	armed_tool = kind
	_held = -1
	_sync_tray()
	_redraw()


func set_chapter_mood(_chapter_id: String) -> void:
	pass # one floor for every chapter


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
	var span := Vector2(board.w, board.h) + Vector2.ONE * 2.0 * PAD
	_cell = floorf(minf(minf(size.x / span.x, size.y / span.y), MAX_CELL))
	_origin = ((size - Vector2(board.w, board.h) * _cell) / 2.0).floor()
	var has_tools := board.tape > 0 or board.palette > 0
	if _tray != null:
		_sync_tray()
		if has_tools:
			var ts := _tray.desired_size() * 4.0 # (unused view: the tray is pixel art now)
			var gap := clampf(_cell * 0.42, 22.0, 44.0)
			var left := _origin.x - PAD * _cell
			if left < ts.x + gap + 16.0:
				var avail_w := maxf(120.0, size.x - ts.x - gap - 32.0)
				_cell = floorf(minf(minf(avail_w / span.x, size.y / span.y), MAX_CELL))
				ts = _tray.desired_size() * 4.0 # (unused view: the tray is pixel art now)
				gap = clampf(_cell * 0.42, 22.0, 44.0)
				var total_w := ts.x + gap + float(board.w) * _cell + 2.0 * PAD * _cell
				var left_x := maxf(16.0, (size.x - total_w) * 0.5)
				_origin = Vector2(floorf(left_x + ts.x + gap + PAD * _cell), floorf((size.y - float(board.h) * _cell) * 0.5))
			var fr := Rect2(_origin - Vector2.ONE * PAD * _cell, (Vector2(board.w, board.h) + Vector2.ONE * 2.0 * PAD) * _cell)
			_tray.position = Vector2(floorf(fr.position.x - gap - ts.x), floorf(fr.position.y + (fr.size.y - ts.y) * 0.5))
			_tray.size = ts
	_floor_rect = Rect2(_origin - Vector2.ONE * PAD * _cell, (Vector2(board.w, board.h) + Vector2.ONE * 2.0 * PAD) * _cell)
	_redraw()
	laid_out.emit()


## The board's floor, in global coordinates (the truck parks under its middle).
func floor_global() -> Rect2:
	return get_global_transform() * _floor_rect


func cell_px() -> float:
	return _cell


## Tiles are still coming off, falling or breaking.
func is_busy() -> bool:
	return not (_pieces.is_empty() and _shards.is_empty() and _lift.is_empty())


func _redraw() -> void:
	for l in [_floor, _tiles, _over]:
		if l != null:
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


func _cell_rect(c: int) -> Rect2:
	return Rect2(_origin + Vector2(c % board.w, c / board.w) * _cell, Vector2.ONE * _cell)


func _px(cells: Vector2) -> Vector2:
	return _origin + cells * _cell


# ---------- input ----------

## Mouse and touch work the same way: pressing an empty cell presses it in, and it stays pressed while
## held; letting go strikes it. Slide to another empty cell and that one is pressed instead; slide onto a
## tile or off the board and nothing happens (cancel). Clicks Godot makes up from touches are ignored here.
## The latest finger down is the one followed (so a lift that never arrived cannot lock the board). Its
## index is not always 0: on the web it is the browser's touch identifier, which iOS makes a large number.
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
	_redraw()
	if drop_c >= 0:
		tool_dropped.emit(kind, drop_c)


func _update_drag(kind: String, global_pos: Vector2, is_touch: bool) -> void:
	_drag_kind = kind
	var local := get_global_transform_with_canvas().affine_inverse() * global_pos
	var lift := Vector2(0.0, -(_cell * 0.8 + 28.0)) if is_touch else Vector2.ZERO
	_drag_pos = local + lift
	var c := cell_at(_drag_pos)
	_drag_cell = c if _can_drop_tool(kind, c) else -1
	_redraw()


## Press cell c in (an empty cell, when a strike may be made), or nothing if c is not one.
func _hold(c: int) -> void:
	if armed_tool != "":
		_held = c if (c >= 0 and interactive and board != null) else -1
		_redraw()
		return
	if c == _held:
		return
	_held = c if c >= 0 and interactive and board != null and Rules.probe(board, hp, c) != null else -1
	_redraw()


## The button or finger is lifted over cell c: strike it (or nothing, if it was cancelled).
func _let_go(c: int) -> void:
	if _held >= 0 and c == _held and interactive:
		cell_pressed.emit(c)
	_held = -1
	_redraw()


func _set_hover(c: int) -> void:
	if c != _hover:
		_hover = c
		_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and not _touching and not _mouse_down:
		_hover = -1
		_held = -1
		_redraw()


func set_cursor(c: int) -> void:
	if c != cursor:
		cursor = c
		_redraw()


# ---------- strikes ----------

## The look of tile t as it is in the state now.
func _look_of(t: int) -> Dictionary:
	if Rules.is_added(board, t):
		var ks := Rules.added_pigments(board, hp, t - board.off_add)
		var ca: Color = PIGMENTS[ks[0]] if not ks.is_empty() else PIGMENTS[0]
		return Tiles.look(ca, ca, PIGMENTS[ks[1]] if ks.size() > 1 else null, 1)
	var h: int = hp[t]
	if h >= 2:
		var under := PIGMENTS[board.under_color[t]]
		if board.under_color[t] == board.tile_color[t]:
			under = under.darkened(0.3)
		return Tiles.look(PIGMENTS[board.tile_color[t]], under, null, 2)
	var m: int = board.mix_color[t]
	return Tiles.look(PIGMENTS[board.under_color[t]], PIGMENTS[board.under_color[t]], PIGMENTS[m] if m >= 0 else null, 1, Rules.is_original(board, t), board.tile_cell[t])


func _cell_of_tile(t: int) -> int:
	return t - board.off_add if Rules.is_added(board, t) else board.tile_cell[t]


## Play the strike on `cell` lifting `hits`. Call it with the state from before the strike, then show the
## state after at once: the lifting tiles are drawn as they were until they go. They all hop off together,
## once the light has reached the farthest of them, and `sounds` ([name, pitch] pairs) play once, then
## (designer, 2026-12-07: a clack for every tile, one after another, sounded messy). Returns the seconds
## until they have hopped off.
func play_lift(cell: int, hits: Array, sounds: Array = [], move := 0) -> float:
	_move = move
	return _strike(cell, _now(), hits, sounds)


## A strike that lifts nothing: the light runs out and fades.
func play_fizzle(cell: int) -> void:
	_strike(cell, _now(), [], [])


## A sound still waiting for its moment in the staging.
func cues_pending() -> bool:
	return not _cues.is_empty()


## The palette takes a coat from each of `sources` and sets a mixed tile down on `cell`.
func play_palette(cell: int, sources: Array, sounds: Array = []) -> float:
	var t0 := _now()
	_flush(t0)
	var p := pace
	var end := 0.0
	for i in sources.size():
		var t: int = sources[i]
		var at := t0 + 0.06 * i * p
		_lift[t] = {"at": at, "look": _look_of(t), "cell": _cell_of_tile(t), "keep": false} # used up by the palette
		end = maxf(end, at - t0)
	_appear[cell] = t0 + end + 0.08 * p
	for s in sounds:
		_cues.append({"at": t0, "sound": s[0], "pitch": s[1]})
	_redraw()
	return end + 0.08 * p + APPEAR * p


## Undo back to `moves` moves: tiles of the undone moves leave the truck, and any still falling vanish.
func trim(moves: int) -> void:
	_pieces = _pieces.filter(func(pc): return not pc.keep or pc.move <= moves)
	if truck:
		truck.trim(moves)


## Stop what a strike is still playing (undo, restart): tiles are simply there or gone as the state says.
func settle() -> void:
	_cues.clear()
	_lift.clear()
	_shake.clear()
	_appear.clear()
	_sweeps.clear()
	_last_strike_t = -10.0
	_chain = 0
	_redraw()


## Tiles from an earlier strike still waiting for the light go at once (rapid chains never leave stale tiles).
func _flush(t0: float) -> void:
	for t in _lift:
		if _lift[t].at > t0:
			_lift[t].at = t0
	_spawn_due(t0)
	for q in _cues:
		if q.at > t0:
			q.at = t0


func _strike(cell: int, t0: float, hits: Array, sounds: Array) -> float:
	var r = Rules.probe(board, hp, cell)
	if r == null:
		_held = -1
		return 0.0
	_held = -1
	var p := pace
	if not hits.is_empty():
		_flush(t0)
		_chain = mini(_chain + 1, 5) if t0 - _last_strike_t <= CHAIN_WINDOW else 0
		_last_strike_t = t0
		p = pace * maxf(CHAIN_MIN, pow(CHAIN_DECAY, _chain))
	var speed := SPEED / maxf(p, 0.001)
	var x0 := cell % board.w
	var y0 := cell / board.w
	var rays := []
	var lifting := []
	var last := -INF
	var first_shake := INF
	for ray in r.rays:
		var d := Vector2(Rules.DIRS[ray.dir])
		var stop: bool = ray.end >= 0
		var n: int
		if stop:
			n = absi(ray.end % board.w - x0) + absi(ray.end / board.w - y0)
		else:
			n = (board.w - x0 if d.x > 0 else (x0 + 1 if d.x < 0 else (board.h - y0 if d.y > 0 else y0 + 1)))
		# the beam takes the colour of the tiles it lifts; a ray that lifts nothing stays a grey line
		var hit: bool = ray.tile >= 0 and hits.has(ray.tile)
		rays.append({"d": d, "len": n, "stop": stop, "hit": hit, "col": _look_of(ray.tile).top if hit else Tiles.SLATE})
		if ray.tile < 0:
			continue
		var arrive := t0 + (n - 0.4) / speed
		if hits.has(ray.tile):
			lifting.append(ray.tile)
			last = maxf(last, arrive)
		else:
			_shake[ray.tile] = arrive
			first_shake = minf(first_shake, arrive)
	var end := 0.0
	if hits.is_empty() and first_shake < INF:
		# no match: the tiles the light reached rock in place, with one soft rattle (designer, 2026-12-07)
		_cues.append({"at": first_shake, "sound": "miss", "pitch": 1.0})
	if not lifting.is_empty():
		for t in lifting:
			_lift[t] = {"at": last, "look": _look_of(t), "cell": _cell_of_tile(t), "keep": true, "move": _move}
		for s in sounds:
			_cues.append({"at": last, "sound": s[0], "pitch": s[1]})
		end = last - t0 + 0.3 * p
	_sweeps.append({"cell": cell, "t0": t0, "speed": speed, "rays": rays})
	while _sweeps.size() > 8:
		_sweeps.pop_front()
	_redraw()
	return end


## Tiles the light has reached hop off.
func _spawn_due(now: float) -> void:
	for t in _lift.keys():
		var l: Dictionary = _lift[t]
		if now < l.at:
			continue
		_lift.erase(t)
		var lk: Dictionary = l.look
		var c: int = l.cell
		if lk.orig:
			_shatter(c, lk, now) # a cracked tile does not come off whole
			continue
		var piece := Tiles.look(lk.top, lk.top, null, 1) if lk.layers >= 2 else lk.duplicate()
		piece.layers = 1
		_pieces.append({"look": piece, "p": Vector2(c % board.w, c / board.w), "v": Vector2((randf() - 0.5) * 0.8, -HOP_V),
			"rot": 0.0, "vr": (randf() - 0.5) * 5.0, "t0": now, "keep": l.get("keep", false), "move": l.get("move", 0)})


## A cracked tile reached by a match breaks where it lies: its face splits along lines from a point near
## the middle into shards that burst out, fall and fade.
func _shatter(c: int, lk: Dictionary, now: float) -> void:
	var r := _cell_rect(c).grow(-_cell * 0.08)
	var col: Color = Tiles.blend(lk.top, lk.mix) if lk.mix != null else lk.top
	var mid := r.get_center() + Vector2(randf() - 0.5, randf() - 0.5) * _cell * 0.15
	# points around the rim (a little uneven), and a ring halfway in: inner and outer shards
	var n := 7
	var rim := PackedVector2Array()
	var ring := PackedVector2Array()
	for i in n:
		var ang := TAU * (i + randf() * 0.6) / n
		var d := Vector2(cos(ang), sin(ang))
		var edge := d / maxf(absf(d.x), absf(d.y)) * r.size.x * 0.5 # out to the square's edge
		rim.append(r.get_center() + edge)
		ring.append(mid + edge * (0.35 + randf() * 0.2))
	for i in n:
		var j := (i + 1) % n
		for tri in [[mid, ring[i], ring[j]], [ring[i], rim[i], rim[j]], [ring[i], rim[j], ring[j]]]:
			var cen: Vector2 = (tri[0] + tri[1] + tri[2]) / 3.0
			var out := (cen - mid).normalized()
			var far := (cen - mid).length() / (r.size.x * 0.5)
			_shards.append({"pts": PackedVector2Array([tri[0] - cen, tri[1] - cen, tri[2] - cen]), "c": cen,
				"v": (out * (0.6 + far * 1.6 + randf() * 0.6) + Vector2(0, -1.2 - randf() * 0.8)) * _cell,
				"rot": 0.0, "vr": (randf() - 0.5) * 10.0, "col": col.lightened(randf() * 0.1), "t0": now})


## How big a falling tile is drawn: a collected one shrinks on its way to its size in the truck.
func _piece_scale(pc: Dictionary, now: float) -> float:
	if not pc.keep or truck == null:
		return 1.0
	var target: float = truck.tile_side / (_cell * 0.84)
	return lerpf(1.0, target, clampf((now - pc.t0) / SHRINK, 0.0, 1.0))


## Collected tiles steer toward the truck's bed as they fall; once down at its mouth they drop in as bodies.
func _hand_to_truck(delta: float) -> void:
	if truck == null or not truck.is_visible_in_tree():
		return
	var mouth: float = truck.mouth_global_y()
	var bed: Rect2 = truck.bed_global()
	var margin: float = truck.tile_side * 0.7
	var keep := []
	for pc in _pieces:
		if pc.keep:
			# drift over the bed: the tile lands inside it whatever column it came from
			var gx := (get_global_transform() * _px(pc.p + Vector2(0.5, 0.5))).x
			var want := clampf(gx, bed.position.x + margin, bed.end.x - margin)
			pc.p.x += (want - gx) / _cell * minf(1.0, delta * 3.5)
		if pc.keep and pc.v.y > 0.0:
			var at := get_global_transform() * _px(pc.p + Vector2(0.5, 0.5))
			if at.y >= mouth:
				var vel := get_global_transform().basis_xform(Vector2(pc.v.x * 0.35, pc.v.y) * _cell)
				truck.add(at, vel, pc.rot, pc.vr, pc.look, pc.move)
				continue
		keep.append(pc)
	if keep.size() != _pieces.size():
		_pieces = keep
		_redraw()


## The board is cleared: a band of light crosses the empty floor.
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
	for pc in _pieces:
		pc.v.y += GRAVITY * delta
		pc.p += Vector2(pc.v.x * 0.35, pc.v.y) * delta
		pc.rot += pc.vr * delta
	_hand_to_truck(delta)
	_pieces = _pieces.filter(func(pc): return now - pc.t0 < (LOAD_LIFE if pc.keep else PIECE_LIFE))
	for sh in _shards:
		sh.v.y += GRAVITY * _cell * delta
		sh.c += sh.v * delta
		sh.rot += sh.vr * delta
	_shards = _shards.filter(func(sh): return now - sh.t0 < SHARD_LIFE)
	_sweeps = _sweeps.filter(func(sw): return now - sw.t0 < 2.0)
	for t in _shake.keys():
		if now - _shake[t] > SHAKE:
			_shake.erase(t)
	for c in _appear.keys():
		if now - _appear[c] > APPEAR:
			_appear.erase(c)
	var busy := not (_pieces.is_empty() and _shards.is_empty() and _sweeps.is_empty() and _lift.is_empty() and _shake.is_empty() and _appear.is_empty())
	if _restore_t0 >= 0.0 and now - _restore_t0 < RESTORE + 0.2:
		busy = true
	if now - _jolt_t0 < JOLT + 0.05:
		busy = true
	if busy or _hint >= 0 or _guide >= 0:
		_redraw()


# ---------- drawing ----------

func _draw_floor(ci: CanvasItem) -> void:
	if board == null:
		return
	var fr := _floor_rect
	Tiles.fill(ci, Tiles.rounded(Rect2(fr.position + Vector2(0, _cell * 0.06), fr.size), _cell * 0.16), Color(Tiles.SHADOW, 0.12))
	Tiles.fill(ci, Tiles.rounded(fr, _cell * 0.16), Tiles.GROUT)
	var target := _target_cell()
	for c in board.w * board.h:
		var col := Tiles.BISQUE
		if c == _held:
			col = Tiles.BISQUE_PRESSED
		elif c == target and interactive and Rules.is_empty(board, hp, c):
			col = Tiles.BISQUE_HOT
		Tiles.draw_cell(ci, _cell_rect(c), col)
	_draw_sweeps(ci, _now())
	var active_tool := _drag_kind if _drag_kind != "" else armed_tool
	if active_tool != "":
		_draw_tool_under(ci, active_tool)
	var preview = _preview()
	if preview != null:
		_draw_preview(ci, preview)


## The cell the pointer, finger or cursor is on.
func _target_cell() -> int:
	if _held >= 0:
		return _held
	return cursor if cursor >= 0 else _hover


## A strike runs out from the struck cell, up, right, down and left, as a beam along the row and the column
## (playtest 2026-12-10: the old cream light along the grout was almost the floor's own colour). A beam that
## reaches a matching tile takes that tile's colour, and the tile is ringed in it; a beam that lifts nothing
## is a thin grey line. Each cell's outline still glows as the front passes.
func _draw_sweeps(ci: CanvasItem, now: float) -> void:
	for sw in _sweeps:
		var x0: int = sw.cell % board.w
		var y0: int = sw.cell / board.w
		var t0: float = sw.t0
		var speed: float = sw.speed
		var run: float = (now - t0) * speed
		var from := _px(Vector2(x0, y0) + Vector2(0.5, 0.5))
		var any_hit := false
		for r in sw.rays:
			var d: Vector2 = r.d
			var col: Color = r.col
			var hit: bool = r.hit
			any_hit = any_hit or hit
			# the beam: from the struck cell's centre to the tile it stops at (or the floor's edge)
			var reach: float = float(r.len) if r.stop else float(r.len) - 0.5
			var front := minf(run, reach)
			var done_at: float = t0 + reach / speed
			var fade := 1.0 - clampf((now - done_at - BEAM_HOLD) / BEAM_FADE, 0.0, 1.0)
			if fade > 0.0 and front > 0.0:
				var to := from + d * front * _cell
				var w := _cell * (0.2 if hit else 0.07)
				var a := (0.8 if hit else 0.45) * fade
				ci.draw_line(from, to, Color(col, a), w, true)
				ci.draw_circle(to, w * 0.5, Color(col, a))
				if hit and run >= reach:
					# the tile it reached is ringed in its own colour as it hops off
					var tc: Vector2 = Vector2(x0, y0) + d * r.len
					var ring := Tiles.rounded(Rect2(_px(tc), Vector2.ONE * _cell).grow(_cell * 0.04), _cell * 0.14)
					ring.append(ring[0])
					ci.draw_polyline(ring, Color(col, 0.9 * fade), maxf(2.5, _cell * 0.07), true)
			var last: int = r.len - (1 if r.stop else 0)
			for k in range(1, mini(int(run) + 1, last + 1)):
				var a2: float = 1.0 - (now - t0 - k / speed) / (RIPPLE + BEAM_HOLD)
				if a2 <= 0.0:
					continue
				var c: Vector2 = Vector2(x0, y0) + d * k
				if c.x < 0 or c.y < 0 or c.x >= board.w or c.y >= board.h:
					continue
				var rect := Rect2(_px(c), Vector2.ONE * _cell).grow(-_cell * 0.02)
				var pts := Tiles.rounded(rect, _cell * 0.08)
				pts.append(pts[0])
				ci.draw_polyline(pts, Color(col, (0.55 if hit else 0.3) * a2), maxf(1.5, _cell * 0.05), true)
		# the struck cell itself flashes once
		var a0: float = 1.0 - (now - t0) / (RIPPLE + BEAM_HOLD)
		if a0 > 0.0:
			var cell_r := Rect2(_px(Vector2(x0, y0)), Vector2.ONE * _cell).grow(-_cell * 0.05)
			Tiles.fill(ci, Tiles.rounded(cell_r, _cell * 0.08), Color(Tiles.SLATE, (0.22 if any_hit else 0.12) * a0))
			ci.draw_circle(from, _cell * 0.13, Color(Tiles.SLATE, 0.55 * a0))


func _draw_tiles(ci: CanvasItem) -> void:
	if board == null:
		return
	var now := _now()
	var gloss := 1.0 - 0.85 * _dry
	for c in board.w * board.h:
		var r := _cell_rect(c)
		if board.blocked[c]:
			Tiles.draw_stone(ci, r, false, 1.0, c)
			continue
		if Rules.is_taped(board, hp, c):
			Tiles.draw_stone(ci, r, true, 1.0, c)
			continue
		var t := Rules.tile_on(board, hp, c)
		var lk: Dictionary
		# a tile the light has not reached yet is drawn as it was (the state has already moved on)
		var waiting := -1
		if board.tile_at[c] >= 0 and _lift.has(board.tile_at[c]):
			waiting = board.tile_at[c]
		elif _lift.has(board.off_add + c):
			waiting = board.off_add + c
		if waiting >= 0:
			lk = _lift[waiting].look
		elif t >= 0:
			lk = _look_of(t)
		else:
			continue
		var tile := waiting if waiting >= 0 else t
		if _shake.has(tile):
			var k: float = now - _shake[tile]
			if k >= 0.0:
				r.position.x += sin(k * 70.0) * _cell * 0.03 * (1.0 - k / SHAKE)
		var j := now - _jolt_t0
		if j >= 0.0 and j < JOLT:
			r.position.x += sin(j * 62.0) * _cell * 0.06 * (1.0 - j / JOLT)
		var alpha := 1.0
		if _appear.has(c):
			var k := clampf((now - _appear[c]) / APPEAR, 0.0, 1.0)
			if k <= 0.0:
				continue
			r = r.grow(_cell * 0.25 * (1.0 - k))
			alpha = k
		Tiles.draw_tile(ci, r, lk, 0.0, gloss, alpha)


func _draw_over(ci: CanvasItem) -> void:
	if board == null:
		return
	var now := _now()
	var gloss := 1.0 - 0.85 * _dry
	for pc in _pieces:
		var a: float = now - pc.t0
		var center := _px(pc.p + Vector2(0.5, 0.5))
		ci.draw_set_transform(center, pc.rot, Vector2.ONE * _piece_scale(pc, now))
		var fade := 1.0 if pc.keep else clampf((PIECE_LIFE - a) / 0.5, 0.0, 1.0)
		Tiles.draw_tile(ci, Rect2(-Vector2.ONE * _cell * 0.5, Vector2.ONE * _cell), pc.look, minf(1.0, a * 6.0), gloss, fade)
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	for sh in _shards:
		var k: float = (now - sh.t0) / SHARD_LIFE
		ci.draw_set_transform(sh.c, sh.rot, Vector2.ONE)
		ci.draw_colored_polygon(sh.pts, Color(sh.col, 1.0 - k * k))
		var edge: PackedVector2Array = sh.pts.duplicate()
		edge.append(edge[0])
		ci.draw_polyline(edge, Color(sh.col.darkened(0.4), (1.0 - k * k) * 0.8), 1.0, true)
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)
	if _hint >= 0:
		var pulse := 0.5 + 0.5 * sin(now * TAU / 1.2)
		var pts := Tiles.rounded(_cell_rect(_hint).grow(-_cell * (0.06 + 0.04 * pulse)), _cell * 0.1)
		pts.append(pts[0])
		ci.draw_polyline(pts, Color(0.35, 0.22, 0.12, 0.45 + 0.4 * pulse), 3.0, true)
	if _guide >= 0 and interactive:
		_draw_guide(ci, now)
	if _drag_kind != "":
		_draw_drag_ghost(ci)
	if _restore_t0 >= 0.0:
		_draw_restore(ci, clampf((now - _restore_t0) / RESTORE, 0.0, 1.0))


## A fingertip that taps the guide's cell: it presses in, a ring spreads out from it, and it rests.
func _draw_guide(ci: CanvasItem, now: float) -> void:
	var c := center_of(_guide)
	var k := fmod(now, GUIDE_BEAT) / GUIDE_BEAT
	var ink := Tiles.SLATE
	# the ring the tap sends out
	if k < 0.6:
		var e := k / 0.6
		ci.draw_arc(c, _cell * (0.2 + 0.3 * e), 0.0, TAU, 40, Color(ink, 0.8 * (1.0 - e)), maxf(2.5, _cell * 0.06), true)
	# the fingertip: presses in at the start of each beat
	var press := 1.0 - 0.18 * sin(clampf(k / 0.18, 0.0, 1.0) * PI)
	ci.draw_circle(c + Vector2(_cell * 0.02, _cell * 0.04), _cell * 0.19 * press, Color(Tiles.SHADOW, 0.18))
	ci.draw_circle(c, _cell * 0.19 * press, Color(ink, 0.85))
	ci.draw_circle(c - Vector2(_cell * 0.04, _cell * 0.05) * press, _cell * 0.055 * press, Color(1, 1, 1, 0.35))


func _draw_tool_under(ci: CanvasItem, active_tool: String) -> void:
	var target_c := _drag_cell if _drag_kind == active_tool else _target_cell()
	if active_tool == "tape":
		for c in board.w * board.h:
			if Rules.can_tape(board, hp, c):
				ci.draw_circle(center_of(c), _cell * 0.04, Color(Tiles.STONE.darkened(0.3), 0.5))
		if target_c >= 0 and Rules.can_tape(board, hp, target_c):
			Tiles.draw_stone(ci, _cell_rect(target_c), true, 0.55, target_c)
	elif active_tool == "palette":
		for c in board.w * board.h:
			var m := Rules.palette_mask(board, hp, c)
			var ks: Array[int] = []
			for k in 6:
				if m & (1 << k):
					ks.append(k)
			if ks.size() != 2:
				continue
			# a faint tile of the colour the two make together (designer, 2026-12-07; was a ring of the
			# two colours): small where it could go, full size where it is about to be set down
			var is_target := c == target_c
			var r := _cell_rect(c)
			if not is_target:
				r = r.grow(-_cell * 0.22)
			Tiles.draw_tile(ci, r, Tiles.look(PIGMENTS[ks[0]], PIGMENTS[ks[0]], PIGMENTS[ks[1]], 1), 0.0, 1.0, 0.5 if is_target else 0.42)
		if target_c >= 0 and Rules.can_palette(board, hp, target_c):
			var from := center_of(target_c)
			for t in Rules.palette_sources(board, hp, target_c):
				ci.draw_line(from, center_of(_cell_of_tile(t)), Color(1, 0.99, 0.92, 0.85), maxf(2.0, _cell * 0.05), true)


func _draw_drag_ghost(ci: CanvasItem) -> void:
	var alpha := 0.94 if _drag_cell >= 0 else 0.6
	var r := Rect2(_drag_pos - Vector2.ONE * _cell * 0.5, Vector2.ONE * _cell)
	if _drag_kind == "tape":
		Tiles.draw_stone(ci, r, true, alpha)
	elif _drag_kind == "palette":
		# a blank tile; over a cell where it can go, it already shows the colour it will be glazed in
		var lk := Tiles.look(Color("#f4efe6"), Color("#f4efe6"), null, 1)
		if _drag_cell >= 0 and Rules.can_palette(board, hp, _drag_cell):
			var ks: Array[int] = []
			var m := Rules.palette_mask(board, hp, _drag_cell)
			for k in 6:
				if m & (1 << k):
					ks.append(k)
			if ks.size() == 2:
				lk = Tiles.look(PIGMENTS[ks[0]], PIGMENTS[ks[0]], PIGMENTS[ks[1]], 1)
		Tiles.draw_tile(ci, r.grow(-_cell * 0.1), lk, 0.6, 1.0, alpha)


## Lines of sight from the cell under the pointer / cursor, or null.
func _preview():
	if not (interactive and show_sight) or armed_tool != "" or _drag_kind != "":
		return null
	var from := _target_cell()
	if from < 0:
		return null
	var r = Rules.probe(board, hp, from)
	if r == null:
		return null
	r.from = from
	return r


func _draw_preview(ci: CanvasItem, r: Dictionary) -> void:
	var lit: bool = r.hits.size() >= 2
	var a := center_of(r.from)
	for ray in r.rays:
		var d := Vector2(Rules.DIRS[ray.dir])
		var b: Vector2
		if ray.end >= 0:
			b = center_of(ray.end) - d * _cell * 0.42
		else:
			var e := Vector2(r.from % board.w, r.from / board.w) + Vector2(0.5, 0.5)
			b = _px(Vector2(board.w if d.x > 0 else (0.0 if d.x < 0 else e.x), board.h if d.y > 0 else (0.0 if d.y < 0 else e.y)))
		var hit: bool = ray.tile >= 0 and r.hits.has(ray.tile)
		# in the colour of the tiles it would lift, else grey (the cream line vanished on the floor)
		if lit and hit:
			ci.draw_line(a, b, Color(_look_of(ray.tile).top, 0.75), maxf(3.0, _cell * 0.1), true)
		else:
			ci.draw_line(a, b, Color(Tiles.SLATE, 0.35), maxf(2.0, _cell * 0.04), true)


## A band of warm light crossing the floor once it is clear.
func _draw_restore(ci: CanvasItem, k: float) -> void:
	var r := _floor_rect
	var x := r.position.x - r.size.x * 0.4 + r.size.x * 1.8 * k
	var half := r.size.x * 0.2
	var tilt := r.size.y * 0.3
	var band := PackedVector2Array([Vector2(x - half, r.position.y), Vector2(x + half, r.position.y), Vector2(x + half - tilt, r.end.y), Vector2(x - half - tilt, r.end.y)])
	var strength := 0.45 * (1.0 - k * 0.6)
	for poly in Geometry2D.intersect_polygons(band, Tiles.rounded(r, _cell * 0.16)):
		var cols := PackedColorArray()
		for p in poly:
			var centre := x - tilt * (p.y - r.position.y) / r.size.y
			cols.append(Color(1, 0.98, 0.9, strength * (1.0 - clampf(absf(p.x - centre) / half, 0.0, 1.0))))
		ci.draw_polygon(poly, cols)
