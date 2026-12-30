extends Control
## The play screen: one board at a time — strike, undo, restart, win, hints, and the turn of the board
## when an attempt has gone wrong. The board is soul_view.gd (soulstones, pixel art on a diamond board,
## 2026-12-12); this screen lays the buttons over it. game.gd owns it and the list of boards.
## Input: mouse, touch (taps arrive as clicks), keyboard and gamepad (a cursor on the board; see
## scripts/input/controls.gd). Not here yet: masking tape and palette controls (not in the demo chapters).
##
## The room's mood (the prototype's noteBlunder / turnRoom): after each move the solver checks whether the
## painting can still be restored; the move that makes it impossible is the blunder. The room does not
## turn on that move (that would make every move a free test): only TURN_MOVES moves later, after
## turn_seconds, or at a dead end. Then the board says so at once: every tile rattles, the glaze dulls, and a
## line under the board says to undo (designer, 2026-12-07: the slow dulling and muffled music did not fit a
## light, quick game). Undoing back past the blunder, restarting or winning calms it again.
## A card over the board says it too, and the board takes no strike until it is closed: a tester (2026-12-31)
## kept striking, eyes on the board, and never saw the dimming or the line below.

signal back_requested   ## the player wants the list of paintings
signal region_reward(focus_index: int, completed: bool)
signal title_requested  ## the pause menu's Title
signal settings_changed ## the pause menu changed a setting (save.* already written)
signal level_opened     ## a painting was opened (from the result card, LB/RB, ...)
signal mood_changed(lost: bool)   ## the room turns (true) or comes back (false)
signal sound_toggled    ## the player pressed the sound key
signal sound(name: String, pitch: float)  ## a sound effect (sfx.gd) for what just happened
signal logged(type: String, data: Dictionary)   ## a playtest event (game.gd hands it to playlog.gd)

const Rules := preload("res://scripts/core/rules.gd")
const LevelData := preload("res://scripts/game/level_data.gd")
const SoulView := preload("res://scripts/game/soul_view.gd")
const Prompt := preload("res://scripts/ui/prompt.gd")
const OptionsPanel := preload("res://scripts/ui/options_panel.gd")
const Strings := preload("res://scripts/ui/strings.gd")
const Controls := preload("res://scripts/input/controls.gd")
const Solver := preload("res://scripts/core/solver.gd")
const UiTheme := preload("res://scripts/ui/theme.gd")
const Kit := preload("res://scripts/ui/pixel_kit.gd")
const PixelStage := preload("res://scripts/ui/pixel_stage.gd")

const TURN_MOVES := 2        ## the room turns this many moves after the blunder...
## ...or this long after it, or at a dead end (a variable so tests can shorten it)
var turn_seconds := 25.0
var advance_seconds := 2.2  ## a cleared board stays this long before the next one opens (mockup 4)
var reveal_seconds := 0.7   ## the cleared floor is shown alone this long before the result card (tests: 0; was 2.6 for the painting, designer 2026-12-07: too long)
var _win_seq := 0           ## bumped by undo and a new attempt, so a late result card is not shown
const NOTICE_DELAY := 0.7   ## the last strike plays out before the card covers it
const NOTICE_GUARD := 0.4   ## taps this soon after it appears were meant for the board: they do not close it
const SOLVER_LIMIT := 300_000

const INK := UiTheme.INK
const GOLD := UiTheme.GOLD
const PIX_GOLD := Color("#e8c77a")  ## the pixel buttons' icons
const PIX_BAD := Color("#ff9a6a")   ## undo, once the board can no longer be cleared
const NOTE := Color("#e8b48a")      ## the line under the board
const MUTED := Color("#8a8fa3")
## pixel icons, 10x10 grids of rects [x, y, w, h] (from mockups/soulstone4)
const ICON_UNDO := [[3, 2, 1, 1], [2, 3, 1, 1], [1, 4, 7, 1], [2, 5, 1, 1], [3, 6, 1, 1], [8, 5, 1, 3], [5, 8, 3, 1]]
const ICON_RESTART := [[3, 1, 4, 1], [2, 2, 1, 1], [7, 2, 1, 1], [1, 3, 1, 4], [8, 1, 1, 3], [6, 3, 3, 1], [2, 7, 1, 1], [7, 7, 1, 1], [3, 8, 4, 1], [8, 6, 1, 1]]
const ICON_BACK := [[6, 1, 2, 1], [5, 2, 2, 1], [4, 3, 2, 1], [3, 4, 2, 2], [4, 6, 2, 1], [5, 7, 2, 1], [6, 8, 2, 1]]
const ICON_MENU := [[1, 2, 8, 1], [1, 5, 8, 1], [1, 8, 8, 1]]
const ICON_NEXT := [[2, 1, 2, 1], [3, 2, 2, 1], [4, 3, 2, 1], [5, 4, 2, 2], [4, 6, 2, 1], [3, 7, 2, 1], [2, 8, 2, 1]] ## ICON_BACK mirrored
## an open eye while the lines of sight are shown, a shut one while they are not
const ICON_EYE := [[3, 2, 4, 1], [1, 3, 2, 1], [7, 3, 2, 1], [0, 4, 1, 2], [9, 4, 1, 2], [4, 4, 2, 2], [1, 6, 2, 1], [7, 6, 2, 1], [3, 7, 4, 1]]
const ICON_EYE_SHUT := [[0, 4, 1, 1], [9, 4, 1, 1], [1, 5, 2, 1], [7, 5, 2, 1], [3, 6, 4, 1], [1, 7, 1, 1], [8, 7, 1, 1], [4, 8, 2, 1]]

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
var _palette_miss := false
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
var pad_last := false       ## the last cursor input came from a gamepad
var _dir := Vector2i.ZERO   ## direction held at the last frame
var _repeat_at := 0.0       ## when a held direction steps again (seconds of play time)
var _clock := 0.0
var _cursor_w := 0          ## board width the cursor index was made for

var view: SoulView
var auto_advance := true    ## a clear opens the next board by itself (tests turn it off for the card)
var _back: Button
var _prev: Button          ## < the board before (LB), beside the menu button
var _next: Button          ## > the next board (RB), top right
var _prompts := {}
var _compact := false
var _tap: Prompt
var _tap_label: Label
var _status: Label
var _notice: Control        ## the card over a board that can no longer be cleared
var _notice_title: Label
var _notice_undo: Button
var _notice_prompt: Prompt
var _notice_key := ""       ## why the board is lost (a Strings key), "" while it is not
var _notice_seq := 0        ## bumped when the card is shown or closed, so a late one is dropped
var _notice_at := 0.0       ## when it appeared (_clock)
var _level_number: Label
var _number_fade: Tween
var _sight: Button         ## the eye: lines of sight on / off (a tester, 2026-12-24: it was lost in the options)
var _undo: Button
var _restart: Button
var _overlay: Control
var _pause: OptionsPanel    ## the pause menu (Menu / Esc / the ≡ button)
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
	apply_language()


## Re-label everything after a language change (or at start).
func apply_language() -> void:
	_back.tooltip_text = Strings.t("pause")
	_tap_label.text = Strings.t("tap")
	_sight.tooltip_text = Strings.t("sight")
	_undo.tooltip_text = Strings.t("undo")
	_restart.tooltip_text = Strings.t("restart")
	_next.tooltip_text = Strings.t("next")
	_pause.refresh()
	if save != null:
		view.show_sight = save.sight
		_sight.icon = Kit.icon(ICON_EYE, Kit.GOLD) if save.sight else Kit.icon(ICON_EYE_SHUT, MUTED)
	_prev.tooltip_text = Strings.t("prev")
	_ov_retry.text = Strings.t("retry")
	_ov_list.text = Strings.t("back_to_list")
	if index >= 0:
		_refresh()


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
	_level_number.text = data.label_of(def)
	_pause.level_number = _level_number.text
	if _number_fade:
		_number_fade.kill()
	_level_number.modulate.a = 1.0
	_number_fade = create_tween()
	_number_fade.tween_interval(1.6)
	_number_fade.tween_property(_level_number, "modulate:a", 0.0, 0.4)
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
	view.show_sight = save.sight
	view.set_chapter_mood(String(def.get("chapter", "")))
	_refresh()
	if not restarting:
		logged.emit("level_start", _level_start_event())
	level_opened.emit()


## The prototype's level_start event (the analysis tool rebuilds the board from it).
func _level_start_event() -> Dictionary:
	var e := {"chapter": def.get("chapter"), "rows": def.rows, "par": def.get("par"), "dev": false, "sight": save.sight}
	for k in ["under", "mix", "orig", "tape", "palette"]:
		if def.has(k):
			e[k] = def[k]
	return e


## Leaving the painting unfinished (for another one or the list): the playtest log notes it.
func leave() -> void:
	close_pause()
	if index >= 0 and not won and board != null:
		logged.emit("leave", {"strikes": history.size()})


## The previous / next painting that is open, in list order (LB/RB, Page Up/Down).
func step_level(dir: int) -> void:
	var i := _next_open(dir)
	if i >= 0:
		load_level(i)


## The nearest board that is open, dir steps on from this one (-1 if none).
func _next_open(dir := 1) -> int:
	var i := index
	for n in data.levels.size():
		i += dir
		if i < 0 or i >= data.levels.size():
			return -1
		if not data.is_locked(data.levels[i], save):
			return i
	return -1


## Show or hide the lines of sight (the same setting as in the options).
func toggle_sight() -> void:
	save.sight = not save.sight
	logged.emit("sight", {"on": save.sight})
	settings_changed.emit()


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
	_close_notice()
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
	if not Rules.can_palette(board, hp, c):
		_palette_miss = true
		_refresh()
		return
	armed_tool = ""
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
		view.play_fizzle(c) # the lightning lands and frees nothing (its sounds come from the view)
		return
	# the state changes now; the view plays the strike on behind, so the next move never waits for it.
	# Its sounds come from the view too: bolt, fork, the stones breaking, the spirits leaving.
	var after := Rules.apply_hits(hp, r.hits)
	var lifted := view.play_lift(c, r.hits, [], history.size() + 1)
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
	sound.emit("s_fizzle", 0.8) # the stones' shudder, lower: all of them at once
	_undo.modulate = PIX_BAD
	mood_changed.emit(true)
	logged.emit("mood", {"lost": true, "moves": history.size() - lost_at})


func _calm_room() -> void:
	if not turned:
		return
	turned = false
	_notice_key = ""
	_close_notice()
	view.set_dry(false)
	_undo.modulate = Color.WHITE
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
	var first_cross: bool = def.id == "p-02" and not save.cleared(def.id)
	var chapter_was_done := data.chapter_cleared(ch, save)
	save.record(def.id, strikes)
	logged.emit("win", {"strikes": strikes, "par": par if par >= 0 else null, "hints": hints})
	# the clear's sound (s_clear) comes with the view's wave of light (play_restore)
	# no stars or par (designer, 2026-12-02: a score did not belong in a quiet restoration); the strike
	# count is still saved and logged, for a hidden condition later (docs/later.md: secrets)
	_ov_title.text = Strings.t("restored")
	var chapter_just_done: bool = not def.get("extra", false) and not chapter_was_done and data.chapter_cleared(ch, save)
	_ov_chapter.visible = chapter_just_done
	if chapter_just_done:
		save.pending_grove.append(ch.id)
		save.save_file()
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
	# a wave of light crosses the cleared board, then the next board opens
	view.play_restore()
	if auto_advance and (_next_index >= 0 or chapter_just_done):
		_advance(chapter_just_done, first_cross)
		return
	if reveal_seconds > 0.0:
		var seq := _win_seq
		await get_tree().create_timer(reveal_seconds).timeout
		if seq != _win_seq or not won or not is_inside_tree():
			return
	_overlay.show()
	(_ov_next if _ov_next.visible else _ov_list).grab_focus()


## The clear (mockup 4, in place of the ceramic truck): the last stones break, the light runs over the board,
## Visit the region once after the opening lesson and on every new constellation.
func _advance(chapter_just_done: bool, first_cross: bool) -> void:
	var seq := _win_seq
	while view.is_busy() and is_inside_tree(): # the last stones are still standing
		await get_tree().process_frame
	await get_tree().create_timer(advance_seconds * view.pace).timeout
	if seq != _win_seq or not won or not is_visible_in_tree():
		return # undone or left meanwhile
	_note = ""
	if chapter_just_done or first_cross:
		region_reward.emit(index if chapter_just_done else _next_index, chapter_just_done)
	else:
		load_level(_next_index)


func _refresh() -> void:
	# show_state syncs the tray, so it must see this board's input state.
	view.interactive = not won and not busy and not Rules.is_ruined(board, hp)
	view.show_state(board, hp)
	view.set_armed_tool(armed_tool)
	view.set_cursor(cursor if cursor_active and not won else -1)
	view.set_guide(_guide())
	_undo.disabled = history.is_empty()
	_restart.disabled = history.is_empty() and armed_tool == ""
	_next.disabled = _next_open() < 0
	_prev.disabled = _next_open(-1) < 0
	if armed_tool != "palette":
		_palette_miss = false
	_status.text = Strings.t("palette_no") if _palette_miss else _note
	if won:
		return
	var lost := ""
	if Rules.is_ruined(board, hp):
		lost = "ruined"
	elif not Rules.is_clear(hp, board.n_paint) and Rules.list_moves(board, hp).is_empty() and not _tool_can_make_a_strike():
		lost = "dead_end"
	if lost != "": # nothing more to do here but undo: the room turns now
		if lost_at == 0:
			lost_at = maxi(1, history.size())
		_turn_room()
	elif turned:
		lost = "stuck"
	if lost != "" and (_note == "" or lost != "stuck"):
		_status.text = Strings.t(lost) + "\n" + Strings.t("undo_more")
	var was := _notice_key
	_notice_key = lost
	if lost != "":
		_notice_title.text = Strings.t(lost)
		_notice_undo.text = Strings.t("undo")
		# once when the room turns, and again if the player plays on until nothing is left to strike
		if lost != was and (was == "" or lost != "stuck"):
			_show_notice()


## The card over the lost board, once the strike that lost it has played out.
func _show_notice() -> void:
	_notice_seq += 1
	var seq := _notice_seq
	_status.hide() # the card speaks first; the line below only once it is closed (designer, 2026-12-31)
	await get_tree().create_timer(NOTICE_DELAY * view.pace).timeout
	if seq != _notice_seq or not is_inside_tree():
		return # undone, restarted or another board opened meanwhile
	_notice_at = _clock
	_notice.show()


func _close_notice() -> void:
	_notice_seq += 1
	_notice.hide()
	_status.show()


## A tap beside the card (or the strike key): look at the board again, still dimmed.
func _dismiss_notice() -> void:
	if _notice.visible and _clock - _notice_at >= NOTICE_GUARD:
		_close_notice()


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
	if board == null or not is_visible_in_tree() or not event.is_pressed() or event.is_echo() or _pause.visible:
		return
	var from_pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	if _notice.visible and (event.is_action("strike") or event.is_action("tool") or _is_cursor_event(event)):
		if event.is_action("strike"):
			_dismiss_notice()
		get_viewport().set_input_as_handled()
		return
	var handled := true
	if event.is_action("undo"):
		if armed_tool != "":
			disarm_tool()
		else:
			undo()
	elif event.is_action("sight"):
		toggle_sight()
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
			open_pause()
	elif event.is_action("list"):
		back_requested.emit()
	elif event.is_action("tool") and not _overlay.visible:
		if from_pad:
			_show_cursor(true)
		cycle_tool()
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


## On the Deck the pad glyph is the button. Keep the action symbol beside it.
## Pointer input restores the larger, framed hit targets.
func _layout_prompts(compact: bool) -> void:
	_compact = compact
	for b in [_back, _prev, _next, _undo, _restart]:
		b.flat = compact
	_prompts.menu.available = not compact
	_prompts.sight.available = not compact
	_undo.position.x = 199 if compact else 214
	_prompts.undo.pin(Vector2(191, 146) if compact else Vector2(222, 131), Prompt.Align.CENTER)
	_prompts.restart.pin(Vector2(226, 146) if compact else Vector2(242, 131), Prompt.Align.CENTER)
	_status.size.x = 176 if compact else 184


func _process(delta: float) -> void:
	_clock += delta
	if turned: # the way on: undo blinks until the board can be cleared again
		_undo.modulate = PIX_BAD if fmod(_clock, 0.9) < 0.55 else Color.WHITE
	if _compact != (Prompt.pad and not Prompt.pointer):
		_layout_prompts(not _compact)
	_sight.visible = not _compact # (with a pad it stays in the options: every button is taken)
	_undo.visible = not _compact or not _undo.disabled
	_restart.visible = not _compact or not _restart.disabled
	_tap.available = cursor_active and not won and not turned and _status.text.is_empty() and armed_tool == ""
	_tap_label.position.x = _tap.size.x + 4
	var width := _tap_label.position.x + _tap_label.get_minimum_size().x
	_tap.pin(Vector2(roundf((Kit.FW - width) * 0.5), 146))
	if board == null or not is_visible_in_tree() or _overlay.visible or _pause.visible or _notice.visible:
		_dir = Vector2i.ZERO
		return # on the result card, Godot's own focus moves between its buttons
	var d := Controls.held_direction(_dir)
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
	b.custom_minimum_size.x = 44
	b.pressed.connect(on_press)
	return b


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# the board fills the screen (it letterboxes its own 256x160 picture); the buttons lie over it
	view = SoulView.new()
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.cell_pressed.connect(_on_cell_pressed)
	view.cue.connect(func(n: String, p: float): sound.emit(n, p))
	view.tool_toggled.connect(arm_tool)
	view.tool_dropped.connect(_on_tool_dropped)
	view.tool_cancelled.connect(disarm_tool)
	add_child(view)

	# the buttons, the line under the board and the result card lie on the same 256x160 art-pixel frame
	# (pixel_stage.gd), in the Galmuri pixel font
	var stage := PixelStage.new(false)
	add_child(stage)
	var f := stage.frame
	_build_notice(f) # first, so undo, restart and the menu stay in reach over it
	# each button carries its pad button / key beside it (prompt.gd), as Steam games do (2026-12-14).
	# Top left: < the board before; top right: > the next board, so < and > sit on the side of the
	# shoulder button that works them; the menu (back to the list) under > (designer, 2026-12-14).
	_prev = PixelStage.icon_button(ICON_BACK, func(): step_level(-1))
	_prev.position = Vector2(6, 6)
	_level_number = PixelStage.label("", true, Kit.GOLD)
	_level_number.position = Vector2(0, 4)
	_level_number.size = Vector2(Kit.FW, 16)
	_level_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_level_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_level_number.add_theme_constant_override("outline_size", 2)
	f.add_child(_level_number)
	_back = PixelStage.icon_button(ICON_MENU, open_pause)
	_back.position = Vector2(Kit.FW - 22, 26)
	_next = PixelStage.icon_button(ICON_NEXT, func(): step_level(1))
	_next.position = Vector2(Kit.FW - 22, 6)
	_sight = PixelStage.icon_button(ICON_EYE_SHUT, toggle_sight)
	_sight.position = Vector2(194, 138)
	_undo = PixelStage.icon_button(ICON_UNDO, undo)
	_undo.position = Vector2(214, 138)
	_restart = PixelStage.icon_button(ICON_RESTART, restart)
	_restart.position = Vector2(234, 138)
	for b in [_back, _prev, _next, _sight, _undo, _restart]:
		b.focus_mode = Control.FOCUS_NONE
		f.add_child(b)
	var prompts := [
		["prev_level", Vector2(25, 14), Prompt.Align.LEFT, _prev],     # right of <
		["menu", Vector2(Kit.FW - 25, 34), Prompt.Align.RIGHT, _back], # left of ≡ (under >)
		["next_level", Vector2(Kit.FW - 25, 14), Prompt.Align.RIGHT, _next], # left of >
		["sight", Vector2(202, 131), Prompt.Align.CENTER, _sight],     # over the eye
		["undo", Vector2(222, 131), Prompt.Align.CENTER, _undo],       # over ↶
		["restart", Vector2(242, 131), Prompt.Align.CENTER, _restart],    # over ⟳
	]
	for p in prompts:
		var g := Prompt.new(p[0])
		_prompts[p[0]] = g
		g.target = p[3]
		f.add_child(g)
		g.pin(p[1], p[2])
	_tap = Prompt.new("strike")
	f.add_child(_tap)
	_tap_label = PixelStage.label("", true, Kit.INK)
	_tap_label.position = Vector2(5, 0)
	_tap.add_child(_tap_label)
	_status = PixelStage.label("", true, NOTE)
	_status.position = Vector2(6, 129)
	_status.size = Vector2(184, 30)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	f.add_child(_status)

	# the result card: the cleared board stays visible through a dither
	_overlay = Control.new()
	_overlay.size = Vector2(Kit.FW, Kit.FH)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	f.add_child(_overlay)
	var shade := Kit.shade_rect(6)
	_overlay.add_child(shade)
	var center := CenterContainer.new()
	center.size = Vector2(Kit.FW, Kit.FH)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)
	var card := PanelContainer.new()
	card.theme = Kit.theme_small()
	center.add_child(card)
	var lines := VBoxContainer.new()
	lines.custom_minimum_size.x = 120
	lines.add_theme_constant_override("separation", 5)
	card.add_child(lines)
	_ov_title = PixelStage.label("", false, Kit.GOLD)
	_ov_title.add_theme_font_override("font", Kit.FONT_BOLD)
	_ov_chapter = PixelStage.label("", true, Kit.INK)
	_ov_chapter.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ov_chapter.custom_minimum_size.x = 160
	for l in [_ov_title, _ov_chapter]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(_ov_title)
	var rule := ColorRect.new()
	rule.color = Kit.SLATE_HI
	rule.custom_minimum_size = Vector2(60, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(rule)
	lines.add_child(_ov_chapter)
	var buttons := HFlowContainer.new()
	buttons.alignment = FlowContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("h_separation", 4)
	buttons.add_theme_constant_override("v_separation", 4)
	lines.add_child(buttons)
	_ov_retry = _button("", restart)
	_ov_extra = _button("", func(): load_level(_extra_index))
	_ov_next = _button("", func(): load_level(_next_index))
	_ov_list = _button("", func(): back_requested.emit())
	for b in [_ov_retry, _ov_extra, _ov_next, _ov_list]:
		b.focus_mode = Control.FOCUS_ALL # D-pad / arrows move between them, A / Enter presses
		buttons.add_child(b)
	_overlay.hide()

	# the pause menu (options_panel.gd, pause mode): over everything, the board held still behind it
	_pause = OptionsPanel.new(true)
	_pause.settings_changed.connect(func(): settings_changed.emit())
	_pause.list_requested.connect(func():
		_unfreeze()
		back_requested.emit())
	_pause.title_requested.connect(func():
		_unfreeze()
		title_requested.emit())
	_pause.closed.connect(func():
		_unfreeze()
		if _overlay.visible:
			(_ov_next if _ov_next.visible else _ov_list).grab_focus())
	f.add_child(_pause)


## The card over a board that can no longer be cleared: why, and an undo button. It covers the board's taps.
func _build_notice(f: Control) -> void:
	_notice = Control.new()
	_notice.position = Vector2(-Kit.FW, -Kit.FH) # past the frame's edges: the letterbox too
	_notice.size = Vector2(Kit.FW, Kit.FH) * 3.0
	_notice.mouse_filter = Control.MOUSE_FILTER_STOP
	_notice.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed: # (a touch arrives as one too)
			_dismiss_notice())
	f.add_child(_notice)
	var center := CenterContainer.new()
	center.size = _notice.size
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notice.add_child(center)
	var card := PanelContainer.new()
	center.add_child(card)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 6)
	card.add_child(lines)
	_notice_title = PixelStage.label("", false, PIX_BAD)
	_notice_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lines.add_child(_notice_title)
	_notice_undo = _button("", undo)
	_notice_undo.icon = Kit.icon(ICON_UNDO, PIX_GOLD)
	_notice_undo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	lines.add_child(_notice_undo)
	_notice_prompt = Prompt.new("undo")
	_notice_undo.add_child(_notice_prompt)
	_notice_undo.resized.connect(func(): _notice_prompt.pin(Vector2(_notice_undo.size.x + 4, _notice_undo.size.y / 2.0)))
	_notice.hide()


## The pause menu: the board's motion (bolts, spirits, wind) holds still while it is open. Nothing else
## to stop: there is no clock in this game.
func open_pause() -> void:
	if _pause.visible:
		return
	_pause.save = save
	view.process_mode = Node.PROCESS_MODE_DISABLED
	sound.emit("tick", 1.0)
	_pause.open()


func close_pause() -> void:
	if _pause != null and _pause.visible:
		_pause.shut()


func _unfreeze() -> void:
	view.process_mode = Node.PROCESS_MODE_INHERIT
