extends Control
## Grey-box play screen (port stages 2-5): one painting at a time — strike, undo, restart, win,
## hints, and the quiet turn of the room when an attempt has gone wrong.
## The screen is built in code; art and staging come later. game.gd owns it and the list of paintings.
## Input: mouse, touch (taps arrive as clicks), keyboard and gamepad (a cursor on the board; see
## scripts/input/controls.gd). Not here yet: masking tape and palette controls (not in the demo chapters).
##
## The room's mood (the prototype's noteBlunder / turnRoom): after each move the solver checks whether the
## painting can still be restored; the move that makes it impossible is the blunder. The room does not
## turn on that move (that would make every move a free test): only TURN_MOVES moves later, after
## turn_seconds, or at a dead end. Then the board says so at once: every tile rattles, the glaze dulls, and a
## line under the board says to undo (designer, 2026-12-07: the slow dulling and muffled music did not fit a
## light, quick game). Undoing back past the blunder, restarting or winning calms it again.

signal back_requested   ## the player wants the list of paintings
signal level_opened     ## a painting was opened (from the result card, LB/RB, ...)
signal mood_changed(lost: bool)   ## the room turns (true) or comes back (false)
signal sound_toggled    ## the player pressed the sound key
signal sound(name: String, pitch: float)  ## a sound effect (sfx.gd) for what just happened
signal logged(type: String, data: Dictionary)   ## a playtest event (game.gd hands it to playlog.gd)

const Rules := preload("res://scripts/core/rules.gd")
const LevelData := preload("res://scripts/game/level_data.gd")
const BoardView := preload("res://scripts/game/board_view.gd")
const Strings := preload("res://scripts/ui/strings.gd")
const Controls := preload("res://scripts/input/controls.gd")
const Solver := preload("res://scripts/core/solver.gd")
const UiTheme := preload("res://scripts/ui/theme.gd")
const AtelierBg := preload("res://scripts/ui/atelier_bg.gd")
const Truck := preload("res://scripts/game/truck.gd")

const TURN_MOVES := 2        ## the room turns this many moves after the blunder...
## ...or this long after it, or at a dead end (a variable so tests can shorten it)
var turn_seconds := 25.0
var reveal_seconds := 0.7   ## the cleared floor is shown alone this long before the result card (tests: 0; was 2.6 for the painting, designer 2026-12-07: too long)
var _win_seq := 0           ## bumped by undo and a new attempt, so a late result card is not shown
const SOLVER_LIMIT := 300_000

const BG := UiTheme.BG_DEEP
const INK := UiTheme.INK
const MUTED := UiTheme.INK_DIM
const GOLD := UiTheme.GOLD
const BAD := UiTheme.BAD

var data: LevelData
var save                    ## save_data.gd
var index := -1             ## current level in data.levels
var def: Dictionary
var board: Rules.Board
var hp: PackedByteArray
var history: Array[PackedByteArray] = []
var won := false
var busy := false           ## never set now: a strike's staging plays on while the player goes on (kept for tests)
var armed_tool := ""        ## "", "tape", or "palette"
var lost_at := 0            ## moves made when the attempt became impossible (0: still possible)
var turned := false         ## the room has turned
var hints := 0              ## hints asked for in this attempt
var _attempt := 0           ## bumped whenever the blunder is forgotten (stale timers check it)
var _note := ""             ## a line under the board (a hint's message) until the next move
var _guide_hp := PackedByteArray()   ## the state the tap guide's cell was worked out for
var _guide_cell := -1

## Keyboard / gamepad cursor. Shown once a key or pad button is used, hidden again by the mouse or a touch.
var cursor_active := false
var cursor := 0
var pad_last := false       ## the last cursor input came from a gamepad (for the hints line)
var _dir := Vector2i.ZERO   ## direction held at the last frame
var _repeat_at := 0.0       ## when a held direction steps again (seconds of play time)
var _clock := 0.0
var _cursor_w := 0          ## board width the cursor index was made for

var view: BoardView
var truck: Truck            ## under the board: the tiles taken off are loaded on it, and it drives off at the clear
var auto_advance := true    ## a clear sends the truck off and opens the next board (tests turn it off for the card)
var _bg: AtelierBg
var _chapter_label: Label
var _name_label: Label
var _back: Button
var _picker: OptionButton   ## developer picker (editor runs only)
var _status: Label
var _undo: Button
var _restart: Button
var _keys: Label
var _overlay: Control
var _ov_title: Label
var _ov_chapter: Label
var _ov_retry: Button
var _ov_extra: Button
var _ov_next: Button
var _ov_list: Button
var _extra_index := -1
var _next_index := -1


func _ready() -> void:
	Controls.ensure()
	_build()


func setup(level_data: LevelData, save_data) -> void:
	data = level_data
	save = save_data
	_picker.visible = OS.has_feature("editor")
	apply_language()


## Re-label everything after a language change (or at start).
func apply_language() -> void:
	_back.text = "◀ " + Strings.t("back_to_list")
	_undo.text = Strings.t("undo")
	_restart.text = Strings.t("restart")
	_ov_retry.text = Strings.t("retry")
	_ov_list.text = Strings.t("back_to_list")
	_picker.clear()
	for i in data.levels.size():
		var d: Dictionary = data.levels[i]
		_picker.add_item(data.label_of(d), i)
	if index >= 0:
		_picker.select(index)
		_label_level()
		_refresh()


## The truck parks under the middle of the board, its load sized to the board's cells.
func _fit_truck() -> void:
	if truck == null or view == null or view.board == null:
		return
	truck.fit(view.floor_global().get_center().x, view.cell_px())


# ---------- levels ----------

func load_level(i: int, restarting := false) -> void:
	if i < 0 or i >= data.levels.size():
		return
	if restarting:
		logged.emit("restart", {"strikes": history.size(), "wasWon": won})
	else:
		leave()
	index = i
	def = data.levels[i]
	board = Rules.parse_level(def)
	if board == null:
		_status.text = "%s: %s" % [def.id, Rules.last_error]
		return
	hp = board.init_hp
	_guide_hp = PackedByteArray([255]) # another board's state may have the same bytes: work the guide out anew
	history.clear()
	won = false
	_win_seq += 1
	busy = false
	armed_tool = ""
	hints = 0
	_clear_hint()
	_forget_all()
	view.reset_dry()
	_hide_overlay()
	# keep the cursor's column and row where they fit, else start in the middle
	var cx := mini(cursor % maxi(1, _cursor_w), board.w - 1) if _cursor_w > 0 else board.w / 2
	var cy := mini(cursor / maxi(1, _cursor_w), board.h - 1) if _cursor_w > 0 else board.h / 2
	cursor = cy * board.w + cx
	_cursor_w = board.w
	_picker.select(i)
	view.show_sight = save.sight
	var ch_id := String(def.get("chapter", ""))
	if _bg != null:
		_bg.set_mood(ch_id)
	view.set_chapter_mood(ch_id)
	_label_level()
	_refresh()
	if not restarting:
		logged.emit("level_start", _level_start_event())
	level_opened.emit()


## The prototype's level_start event (the analysis tool rebuilds the board from it).
func _level_start_event() -> Dictionary:
	var e := {"chapter": def.get("chapter"), "rows": def.rows, "par": def.get("par"), "dev": false}
	for k in ["under", "mix", "orig", "tape", "palette"]:
		if def.has(k):
			e[k] = def[k]
	return e


## Leaving the painting unfinished (for another one or the list): the playtest log notes it.
func leave() -> void:
	if index >= 0 and not won and board != null:
		logged.emit("leave", {"strikes": history.size()})


func _label_level() -> void:
	var ch := data.chapter_of(def)
	_chapter_label.text = Strings.t("chapter_label", {"n": data.chapter_number(ch), "name": Strings.field(ch, "name")})
	_name_label.text = data.label_of(def)


## The previous / next painting that is open, in list order (LB/RB, Page Up/Down).
func step_level(dir: int) -> void:
	var i := index
	for n in data.levels.size():
		i += dir
		if i < 0 or i >= data.levels.size():
			return
		if not data.is_locked(data.levels[i], save):
			load_level(i)
			return


func undo() -> void:
	if busy or history.is_empty():
		return
	logged.emit("undo", {"wasWon": won})
	sound.emit("undo", 1.0)
	hp = history.pop_back()
	armed_tool = ""
	view.settle()
	view.trim(history.size())
	won = false
	_win_seq += 1
	_clear_hint()
	if lost_at > 0 and history.size() < lost_at:
		_forget_all() # the blunder is no longer on the board
	_hide_overlay()
	_refresh()


func restart() -> void:
	if busy:
		return
	if not history.is_empty():
		sound.emit("restart", 1.0)
	load_level(index, true)


# ---------- play ----------

func _available_tools() -> Array[String]:
	var out: Array[String] = []
	if board == null or won or Rules.is_ruined(board, hp):
		return out
	if Rules.tape_left(board, hp) > 0:
		out.append("tape")
	if Rules.palette_left(board, hp) > 0:
		out.append("palette")
	return out


func arm_tool(kind: String) -> void:
	if board == null or won or Rules.is_ruined(board, hp):
		return
	if armed_tool == kind:
		disarm_tool()
		return
	if kind in _available_tools():
		armed_tool = kind
		sound.emit("tick", 1.0)
		_refresh()


func disarm_tool() -> void:
	if armed_tool == "":
		return
	armed_tool = ""
	sound.emit("tape_off", 1.0)
	_refresh()


func cycle_tool() -> void:
	var tools := _available_tools()
	if tools.is_empty():
		disarm_tool()
		return
	if armed_tool == "":
		arm_tool(tools[0])
	else:
		var idx := tools.find(armed_tool)
		if idx >= 0 and idx + 1 < tools.size():
			arm_tool(tools[idx + 1])
		else:
			disarm_tool()


func _on_tool_dropped(kind: String, c: int) -> void:
	if kind == "tape":
		place_tape(c, "drag")
	elif kind == "palette":
		place_palette(c, "drag")


func place_tape(c: int, via := "click") -> void:
	armed_tool = ""
	if not Rules.can_tape(board, hp, c):
		_refresh()
		return
	logged.emit("tape", {"cell": c, "via": via})
	sound.emit("tape_on", 1.0)
	history.append(hp)
	hp = Rules.apply_tape(board, hp, c)
	_clear_hint()
	_note_blunder()
	if lost_at > 0 and history.size() - lost_at >= TURN_MOVES:
		_turn_room()
	_refresh()


func place_palette(c: int, via := "click") -> void:
	armed_tool = ""
	if not Rules.can_palette(board, hp, c):
		if Rules.is_empty(board, hp, c):
			_note = Strings.t("palette_no")
		_refresh()
		return
	var src := Rules.palette_sources(board, hp, c)
	var after := Rules.apply_palette(board, hp, c)
	var sounds := [["palette", 1.0]]
	if Rules.is_ruined(board, after) and not Rules.is_ruined(board, hp):
		sounds.append(["ruin", 1.0])
	view.play_palette(c, src, sounds)
	logged.emit("palette", {"cell": c, "taken": src.size(), "via": via})
	history.append(hp)
	hp = after
	_clear_hint()
	_note_blunder()
	if lost_at > 0 and history.size() - lost_at >= TURN_MOVES:
		_turn_room()
	_refresh()


func _on_cell_pressed(c: int) -> void:
	if won or Rules.is_ruined(board, hp):
		return
	if armed_tool == "tape":
		place_tape(c, "click")
		return
	if armed_tool == "palette":
		place_palette(c, "click")
		return
	var r = Rules.probe(board, hp, c)
	if r == null:
		return # a tile, a wall or tape: nothing to strike
	logged.emit("strike", {"cell": c, "hits": r.hits.size(), "fizzle": r.hits.size() < 2})
	if r.hits.size() < 2:
		view.play_fizzle(c) # the drop lands and soaks in (its sounds come from the view)
		return
	# the state changes now; the view plays the lift on behind, so the next move never waits for it.
	# Its sounds follow the material: the drop lands, soaks in, and the paint lifts as it cracks.
	var after := Rules.apply_hits(hp, r.hits)
	var sounds := [[_lift_sound(r.hits), 1.0 + 0.04 * (r.hits.size() - 2)]] # more paint at once, a little higher
	if Rules.is_ruined(board, after) and not Rules.is_ruined(board, hp):
		sounds.append(["ruin", 1.0])
	var lifted := view.play_lift(c, r.hits, sounds, history.size() + 1)
	history.append(hp)
	hp = after
	_clear_hint()
	if Rules.is_won(board, hp):
		won = true # no more moves; the painting is restored once the last dab has fallen
		_refresh()
		var seq := _win_seq
		await get_tree().create_timer(lifted).timeout
		if seq != _win_seq or not is_inside_tree():
			return # undone, restarted or another painting opened meanwhile
		_calm_room()
		_win()
	else:
		_note_blunder()
		if lost_at > 0 and history.size() - lost_at >= TURN_MOVES:
			_turn_room()
	_refresh()


## The sound of a strike: a two-colour tile lifted, else the one clack. The top tile of a stack makes
## the same clack as any tile (designer, 2026-12-07: the tile beneath shows itself, no sound needed).
func _lift_sound(hits: Array) -> String:
	var mixed := false
	for t in hits:
		if Rules.is_added(board, t):
			continue
		mixed = mixed or (Rules.is_mixed(board, t) and hp[t] == 1)
	return "lift_mix" if mixed else "lift"


# ---------- the room's mood ----------

## After a move: if this attempt was still winnable and no longer is, this move was the blunder.
func _note_blunder() -> void:
	if lost_at > 0:
		return
	var a := Solver.analyze(board, hp, SOLVER_LIMIT)
	if a.too_big or a.solvable:
		return
	lost_at = history.size()
	var attempt := _attempt
	get_tree().create_timer(turn_seconds).timeout.connect(func():
		if attempt == _attempt and is_inside_tree() and not turned:
			_turn_room()
			_refresh())


func _turn_room() -> void:
	if lost_at == 0 or turned or won:
		return
	turned = true
	view.set_dry(true)
	view.play_jolt()
	sound.emit("miss", 0.8) # the tiles' own rattle, lower: all of them at once
	_undo.add_theme_color_override("font_color", BAD)
	mood_changed.emit(true)
	logged.emit("mood", {"lost": true, "moves": history.size() - lost_at})


func _calm_room() -> void:
	if not turned:
		return
	turned = false
	view.set_dry(false)
	_undo.remove_theme_color_override("font_color")
	mood_changed.emit(false)
	logged.emit("mood", {"lost": false})


## Forget the blunder (undo past it, restart, another painting): calm, and drop its timer.
func _forget_all() -> void:
	lost_at = 0
	_attempt += 1
	_calm_room()


# ---------- hints ----------

## Mark the first move of a shortest line from here (H / Y). Counts in the result.
func hint() -> void:
	if busy or won or board == null:
		return
	var a := Solver.analyze(board, hp, SOLVER_LIMIT)
	if a.too_big:
		_note = Strings.t("hint_too_big")
	elif not a.solvable:
		_note = Strings.t("hint_lost")
		logged.emit("hint", {"lost": true})
	else:
		hints += 1
		var first: Dictionary = a.solution[0]
		logged.emit("hint", {"cell": first.cell})
		view.set_hint(first.cell)
		if first.get("tape", false):
			_note = Strings.t("hint_tape")
		elif first.get("palette", false):
			_note = Strings.t("hint_palette")
		if cursor_active:
			cursor = first.cell
	_refresh()


func _clear_hint() -> void:
	view.set_hint(-1)
	_note = ""


func _win() -> void:
	won = true
	var strikes := history.size()
	var par: int = int(def.get("par", -1))
	var ch := data.chapter_of(def)
	var chapter_was_done := data.chapter_cleared(ch, save)
	save.record(def.id, strikes)
	logged.emit("win", {"strikes": strikes, "par": par if par >= 0 else null, "hints": hints})
	# a short bright "done" (designer, 2026-12-07: a clear needs a sound now; the quiet was for the painting era)
	sound.emit("clear", 1.0)
	# no stars or par (designer, 2026-12-02: a score did not belong in a quiet restoration); the strike
	# count is still saved and logged, for a hidden condition later (docs/later.md: secrets)
	_ov_title.text = Strings.t("restored")
	var chapter_just_done: bool = not def.get("extra", false) and not chapter_was_done and data.chapter_cleared(ch, save)
	_ov_chapter.visible = chapter_just_done
	if chapter_just_done:
		logged.emit("chapter_clear", {"chapter": ch.id})
	_ov_chapter.text = Strings.t("chapter_done", {"n": data.chapter_number(ch), "name": Strings.field(ch, "name")})
	var extras := data.extras_of(def)
	_extra_index = data.index_of(extras[0].id) if not extras.is_empty() else -1
	_ov_extra.visible = _extra_index >= 0
	if _extra_index >= 0:
		_ov_extra.text = data.label_of(extras[0])
	_next_index = data.next_main(index)
	_ov_next.visible = _next_index >= 0
	_ov_list.visible = _next_index < 0 # the last painting (of the demo): back to the list
	if _next_index >= 0:
		var next_ch := data.chapter_of(data.levels[_next_index])
		_ov_next.text = Strings.t("next_chapter", {"name": Strings.field(next_ch, "name")}) if next_ch != ch else Strings.t("next")
	# a band of light crosses the cleared floor for a moment, then the truck takes the load away
	view.play_restore()
	if auto_advance and _next_index >= 0:
		_drive_off(chapter_just_done)
		return
	if reveal_seconds > 0.0:
		var seq := _win_seq
		await get_tree().create_timer(reveal_seconds).timeout
		if seq != _win_seq or not won or not is_inside_tree():
			return
	_overlay.show()
	(_ov_next if _ov_next.visible else _ov_list).grab_focus()


## The clear's reward (designer, 2026-12-08, in place of the result card): the last tiles drop into the
## truck, its engine turns over and it drives off with the load; an empty truck drives in under the next
## board. A chapter just finished says so on the status line meanwhile.
func _drive_off(chapter_just_done: bool) -> void:
	var seq := _win_seq
	if chapter_just_done:
		_note = _ov_chapter.text
		_refresh()
	while view.is_busy() and is_inside_tree(): # the last tiles are still on their way down
		await get_tree().process_frame
	var settle_until := Time.get_ticks_msec() + 1500
	while not truck.is_settled() and Time.get_ticks_msec() < settle_until and is_inside_tree():
		await get_tree().process_frame # the load comes to rest (never more than a moment and a half)
	await get_tree().create_timer(0.25).timeout
	if seq != _win_seq or not won or not is_inside_tree():
		return # undone or left meanwhile
	busy = true
	_refresh()
	sound.emit("truck", 1.0)
	await get_tree().create_timer(truck.depart()).timeout
	if seq != _win_seq or not is_visible_in_tree():
		busy = false
		truck.clear() # left for the list meanwhile: the truck is simply back, empty
		return
	_note = ""
	load_level(_next_index)
	truck.arrive()


func _refresh() -> void:
	view.show_state(board, hp)
	view.interactive = not won and not busy and not Rules.is_ruined(board, hp)
	view.set_armed_tool(armed_tool)
	view.set_cursor(cursor if cursor_active and not won else -1)
	view.set_guide(_guide())
	var has_tools := board.tape > 0 or board.palette > 0
	_keys.text = Strings.t(("keys_pad_tool" if pad_last else "keys_tool") if has_tools else ("keys_pad" if pad_last else "keys"))
	_status.text = _note
	if won:
		return
	if turned and _note == "":
		_status.text = Strings.t("stuck")
	var stuck := false
	if Rules.is_ruined(board, hp):
		_status.text = Strings.t("ruined")
		stuck = true
	elif not Rules.is_clear(hp, board.n_paint) and Rules.list_moves(board, hp).is_empty() and not _tool_can_make_a_strike():
		_status.text = Strings.t("dead_end")
		stuck = true
	if stuck: # nothing more to do here but undo: the room turns now
		if lost_at == 0:
			lost_at = maxi(1, history.size())
		_turn_room()


## Boards marked `guide` (1-1 to 1-3, playtest 2026-12-10) show a finger tapping the next good empty cell,
## until the board is cleared. Nothing on a board gone wrong: undo is the way on there.
func _guide() -> int:
	if not def.get("guide", false) or won or turned or armed_tool != "" or Rules.is_ruined(board, hp):
		return -1
	if hp != _guide_hp:
		_guide_hp = hp.duplicate()
		var a := Solver.analyze(board, hp, SOLVER_LIMIT)
		_guide_cell = int(a.solution[0].cell) if a.solvable and not a.too_big and not a.solution.is_empty() else -1
	return _guide_cell


## A palette dab can open a strike; tape never does (the prototype's dead-end rule).
func _tool_can_make_a_strike() -> bool:
	for m in Rules.list_tool_moves(board, hp):
		if m.get("palette", false):
			return true
	return false


func _hide_overlay() -> void:
	if _overlay.visible:
		var f := get_viewport().gui_get_focus_owner()
		if f:
			f.release_focus()
	_overlay.hide()


# ---------- input ----------

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	# the mouse or a touch takes over from the cursor
	if board != null and cursor_active and (event is InputEventMouseButton or event is InputEventScreenTouch or (event is InputEventMouseMotion and event.relative.length() > 2.0)):
		cursor_active = false
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if board == null or not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	var from_pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	var handled := true
	if event.is_action("undo"):
		if armed_tool != "":
			disarm_tool()
		else:
			undo()
	elif event.is_action("restart"):
		restart()
	elif event.is_action("prev_level"):
		step_level(-1)
	elif event.is_action("next_level"):
		step_level(1)
	elif event.is_action("menu"):
		if armed_tool != "":
			disarm_tool()
		else:
			back_requested.emit()
	elif event.is_action("tool") and not _overlay.visible:
		if from_pad:
			_show_cursor(true)
		cycle_tool()
	elif event.is_action("hint"):
		if from_pad:
			_show_cursor(true)
		hint()
	elif event.is_action("sound"):
		sound_toggled.emit()
	elif event.is_action("strike") and not _overlay.visible:
		if cursor_active:
			_on_cell_pressed(cursor)
		_show_cursor(from_pad)
	elif _is_cursor_event(event) and not _overlay.visible:
		# step at once on the press, so a quick tap (pressed and released within one frame) is never
		# lost; _process only repeats while the direction is held, and reads the analogue stick
		var d := Vector2i(
			int(event.is_action("cursor_right")) - int(event.is_action("cursor_left")),
			int(event.is_action("cursor_down")) - int(event.is_action("cursor_up")))
		_dir = d
		_repeat_at = _clock + Controls.REPEAT_DELAY
		_step_cursor(d, from_pad)
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _is_cursor_event(event: InputEvent) -> bool:
	return event.is_action("cursor_up") or event.is_action("cursor_down") or event.is_action("cursor_left") or event.is_action("cursor_right")


## Show the cursor (the first key or button press only shows it, where it was).
func _show_cursor(from_pad: bool) -> bool:
	pad_last = from_pad
	if cursor_active:
		return false
	cursor_active = true
	_refresh()
	return true


func _process(delta: float) -> void:
	_clock += delta
	if board == null or not is_visible_in_tree() or _overlay.visible:
		_dir = Vector2i.ZERO
		return # on the result card, Godot's own focus moves between its buttons
	var d := Controls.held_direction()
	if d == Vector2i.ZERO:
		_dir = d
		return
	var step := false
	if d != _dir: # a new direction with no press event: the analogue stick
		step = true
		_repeat_at = _clock + Controls.REPEAT_DELAY
	elif _clock >= _repeat_at:
		step = true
		_repeat_at = _clock + Controls.REPEAT_EVERY
	_dir = d
	if step:
		_step_cursor(d, Input.get_connected_joypads().size() > 0 and not _arrow_keys_down())


## One cursor step (the first one only shows the cursor, where it was).
func _step_cursor(d: Vector2i, from_pad: bool) -> void:
	if d == Vector2i.ZERO or _show_cursor(from_pad):
		return
	var x := clampi(cursor % board.w + d.x, 0, board.w - 1)
	var y := clampi(cursor / board.w + d.y, 0, board.h - 1)
	cursor = y * board.w + x
	_refresh()


func _arrow_keys_down() -> bool:
	for k in [KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT]:
		if Input.is_physical_key_pressed(k):
			return true
	return false


# ---------- screen ----------

func _label(size: int, color: Color, text := "") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(on_press)
	return b


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg = AtelierBg.new()
	add_child(_bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 26)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	margin.add_child(col)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	col.add_child(header)
	_back = _button("◀", func(): back_requested.emit())
	_back.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_back.add_theme_font_size_override("font_size", 15)
	UiTheme.style_ghost(_back)
	header.add_child(_back)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 2)
	header.add_child(titles)
	_chapter_label = _label(14, GOLD)
	_chapter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label = _label(30, INK)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.add_theme_font_override("font", UiTheme.FONT_BOLD)
	# no note under the name (designer, 2026-12-02): the rules are learnt from the material, not told
	for l in [_chapter_label, _name_label]:
		titles.add_child(l)
	_picker = OptionButton.new()
	_picker.focus_mode = Control.FOCUS_NONE
	_picker.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_picker.custom_minimum_size.x = 220
	_picker.add_theme_font_size_override("font_size", 14)
	_picker.item_selected.connect(func(i): load_level(_picker.get_item_id(i)))
	header.add_child(_picker)
	var balance := Control.new()
	balance.custom_minimum_size.x = 120
	balance.visible = not OS.has_feature("editor")
	header.add_child(balance)

	view = BoardView.new()
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.cell_pressed.connect(_on_cell_pressed)
	view.cue.connect(func(n: String, p: float): sound.emit(n, p))
	view.tool_toggled.connect(arm_tool)
	view.tool_dropped.connect(_on_tool_dropped)
	view.tool_cancelled.connect(disarm_tool)
	col.add_child(view)
	truck = Truck.new()
	truck.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(truck)
	view.truck = truck
	truck.landed.connect(func(p: float): sound.emit("load", p))
	view.laid_out.connect(_fit_truck)
	truck.resized.connect(_fit_truck)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	col.add_child(footer)
	# no strike / layer count (playtest 2026-12-10: small dim text nobody could read or use)
	_status = _label(15, BAD)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.add_child(_status)
	_undo = _button("", undo)
	_undo.add_theme_font_size_override("font_size", 15)
	UiTheme.style_ghost(_undo)
	_restart = _button("", restart)
	_restart.add_theme_font_size_override("font_size", 15)
	UiTheme.style_ghost(_restart)
	footer.add_child(_undo)
	footer.add_child(_restart)
	_keys = _label(12, Color(MUTED.r, MUTED.g, MUTED.b, 0.48))
	_keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_keys)
	# a phone (scaled-up small screen): the keyboard line only takes room from the board
	var fit_keys := func(): _keys.visible = get_window().content_scale_factor <= 1.0
	fit_keys.call()
	get_tree().root.size_changed.connect(fit_keys)

	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_overlay)
	var shade := ColorRect.new()
	shade.color = Color(0.94, 0.91, 0.86, 0.55) # the cleared floor stays visible behind the card
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var card := PanelContainer.new()
	UiTheme.style_card(card, 32)
	center.add_child(card)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 12)
	card.add_child(lines)
	_ov_title = _label(32, INK)
	_ov_title.add_theme_font_override("font", UiTheme.FONT_BOLD)
	_ov_chapter = _label(16, GOLD)
	for l in [_ov_title, _ov_chapter]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(_ov_title)
	lines.add_child(UiTheme.make_rule(140.0))
	lines.add_child(_ov_chapter)
	var buttons := HFlowContainer.new() # (wraps on a phone held upright)
	buttons.alignment = FlowContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("h_separation", 12)
	buttons.add_theme_constant_override("v_separation", 12)
	lines.add_child(buttons)
	_ov_retry = _button("", restart)
	_ov_extra = _button("", func(): load_level(_extra_index))
	_ov_next = _button("", func(): load_level(_next_index))
	_ov_list = _button("", func(): back_requested.emit())
	for b in [_ov_retry, _ov_extra, _ov_next, _ov_list]:
		b.focus_mode = Control.FOCUS_ALL # D-pad / arrows move between them, A / Enter presses
		buttons.add_child(b)
	_overlay.hide()
