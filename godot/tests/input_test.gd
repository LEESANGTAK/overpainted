extends SceneTree
## Plays the demo chapters with one kind of input at a time, sending real input events through Godot's
## Input (as a pad or a touchscreen would):
##   - gamepad only: D-pad to each cell of the solver's line, A to strike, A on the result card to go on
##     (and B to undo once there), LB/RB between paintings
##   - touch: a finger held on a cell previews it, lifting it strikes, sliding onto a tile or off the
##     board cancels; then the demo by taps alone
##   godot --headless --path godot --script res://tests/input_test.gd

const SaveData := preload("res://scripts/game/save_data.gd")

const Solver := preload("res://scripts/core/solver.gd")

var _failures := 0
var play: Control


func _fail(msg: String) -> void:
	_failures += 1
	printerr("FAIL " + msg)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n := 2) -> void:
	for i in n:
		await process_frame


func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _button(index: int) -> void:
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = index
	e.pressed = true
	_send(e)
	await _frames()
	var up := e.duplicate()
	up.pressed = false
	_send(up)
	await _frames()


## Tap at a point on the canvas. Input events are in window coordinates (in a headless run the window
## is tiny and scaled), so the point goes through the root's final transform first.
func _tap(at: Vector2) -> void:
	await _touch_down(at)
	await _touch_up(at)


func _touch_down(at: Vector2, index := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = root.get_final_transform() * at
	e.pressed = true
	_send(e)
	await _frames(1)


func _touch_drag(from: Vector2, to: Vector2, index := 0) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = root.get_final_transform() * to
	e.relative = e.position - root.get_final_transform() * from
	_send(e)
	await _frames(1)


func _touch_up(at: Vector2, index := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = root.get_final_transform() * at
	e.pressed = false
	_send(e)
	await _frames(1)


func _mouse(at: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = root.get_final_transform() * at
	e.global_position = e.position
	_send(e)
	await _frames(1)


func _mouse_move(at: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = root.get_final_transform() * at
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	_send(e)
	await _frames(1)


## Where cell c of the open painting is, in canvas coordinates.
func _at(c: int) -> Vector2:
	return play.view.get_global_transform_with_canvas() * play.view.center_of(c)


func _settle() -> void:
	# a win shows its card once the last dab has fallen (the strike itself never blocks)
	while play.busy or (play.won and not play._overlay.visible):
		await process_frame
	await _frames()


## Move the pad cursor to cell c with D-pad presses.
func _pad_to(c: int) -> void:
	var w: int = play.board.w
	while play.cursor != c:
		var dx: int = c % w - play.cursor % w
		var dy: int = c / w - play.cursor / w
		var before: int = play.cursor
		if dx != 0:
			await _button(JOY_BUTTON_DPAD_RIGHT if dx > 0 else JOY_BUTTON_DPAD_LEFT)
		else:
			await _button(JOY_BUTTON_DPAD_DOWN if dy > 0 else JOY_BUTTON_DPAD_UP)
		if play.cursor == before:
			_fail("%s: the D-pad did not move the cursor" % play.def.id)
			return


func _run() -> void:
	SaveData.path_override = "user://test_save.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.path_override))
	var game: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	play = game.play
	play.reveal_seconds = 0.0 # the result card right after the win
	play.auto_advance = false # (the card stands in for the truck driving off)
	play.view.pace = 0.15 # strikes play fast in tests
	await _frames()
	var demo: Array = play.data.demo
	var pad_levels := 0
	var tap_levels := 0

	# ---- the stick follows the diamond board's lanes ----
	var Controls := load("res://scripts/input/controls.gd")
	var lanes := [
		[Vector2(2, -1), Vector2i(0, -1), "up-right lane"], [Vector2(2, 1), Vector2i(1, 0), "down-right lane"],
		[Vector2(-2, 1), Vector2i(0, 1), "down-left lane"], [Vector2(-2, -1), Vector2i(-1, 0), "up-left lane"],
		[Vector2(0, -1), Vector2i(0, -1), "straight up (as the D-pad)"], [Vector2(1, 0), Vector2i(1, 0), "straight right"],
		[Vector2(0, 1), Vector2i(0, 1), "straight down"], [Vector2(-1, 0), Vector2i(-1, 0), "straight left"],
	]
	for l in lanes:
		if Controls.stick_lane(l[0]) != l[1]:
			_fail("stick %s gave %s" % [l[2], Controls.stick_lane(l[0])])
	# held on one lane and drifting a little past the middle: no flicker to the next lane
	if Controls.stick_lane(Vector2(-0.1, -1), Vector2i(0, -1)) != Vector2i(0, -1):
		_fail("the held stick lane flickered")

	# ---- gamepad only, through the demo in order ----
	play.load_level(0)
	await _frames()
	await _button(JOY_BUTTON_DPAD_RIGHT) # the first press only shows the cursor
	if not play.cursor_active:
		_fail("the first D-pad press did not show the cursor")
	while play.index >= 0 and demo.has(play.def.chapter):
		var id: String = play.def.id
		for m in Solver.analyze(play.board).solution:
			await _pad_to(m.cell)
			await _button(JOY_BUTTON_A)
			await _settle()
		if not play.won:
			_fail("%s: not won with the pad" % id)
			break
		if play.history.size() != int(play.def.get("par", -1)):
			_fail("%s: %d strikes with the pad, par %d" % [id, play.history.size(), int(play.def.get("par", -1))])
		pad_levels += 1
		var next: int = play.data.next_main(play.index)
		if pad_levels == 1:
			await _button(JOY_BUTTON_B) # B on the result card undoes the last strike
			if play.won or play._overlay.visible:
				_fail("%s: B on the result card did not undo" % id)
			var last: Dictionary = Solver.analyze(play.board, play.hp).solution[0]
			await _pad_to(last.cell)
			await _button(JOY_BUTTON_A)
			await _settle()
		await _button(JOY_BUTTON_A) # the card's focused button: next
		if play.index != next:
			_fail("%s: A on the result card did not open the next painting (at %d, want %d)" % [id, play.index, next])
			break
	# LB / RB step between paintings
	var at: int = play.index
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	await _button(JOY_BUTTON_LEFT_SHOULDER)
	if play.index != at:
		_fail("RB then LB did not come back to the same painting")

	# ---- a quick key tap (pressed and released within one frame) still moves the cursor ----
	play.load_level(0)
	await _frames()
	play.cursor_active = true
	play.cursor = 0 # the left edge: room to move right (1-1 is only three cells wide)
	var from: int = play.cursor
	var tap := InputEventKey.new()
	tap.physical_keycode = KEY_RIGHT
	tap.pressed = true
	_send(tap)
	var tap_up := tap.duplicate()
	tap_up.pressed = false
	_send(tap_up)
	await _frames()
	if play.cursor != from + 1:
		_fail("a quick key tap did not move the cursor (%d -> %d)" % [from, play.cursor])

	# ---- touch: holding a finger previews, lifting it strikes, sliding away cancels ----
	play.load_level(0)
	await _frames()
	var first: int = Solver.analyze(play.board).solution[0].cell
	# index 7: on the web a finger index is the browser touch identifier (large on iOS), not 0
	await _touch_down(_at(first), 7)
	if not play.history.is_empty():
		_fail("a finger down struck at once (it should only preview)")
	if play.view._hover != first:
		_fail("a finger down on cell %d did not preview it (preview at %d)" % [first, play.view._hover])
	var tile_cell: int = play.board.tile_cell[0]
	await _touch_drag(_at(first), _at(tile_cell), 7)
	await _touch_up(_at(tile_cell), 7)
	await _settle()
	if not play.history.is_empty():
		_fail("lifting the finger on a tile struck something")
	if play.view._hover != -1:
		_fail("the preview stayed after the finger lifted")
	var off := _at(first) + Vector2(0, -play.view.size.y * 2.0)
	await _touch_down(_at(first))
	await _touch_drag(_at(first), off)
	await _touch_up(off)
	await _settle()
	if not play.history.is_empty():
		_fail("lifting the finger off the board struck something")
	await _touch_down(_at(first), 7)
	await _touch_up(_at(first), 7)
	await _settle()
	if play.history.size() != 1:
		_fail("lifting finger 7 on an empty cell did not strike it")
	if play.view._held != -1:
		_fail("a drop stayed gathered after the finger lifted")

	# ---- mouse: holding the button gathers a drop, letting go drops it, sliding away cancels ----
	play.load_level(0)
	await _frames()
	first = Solver.analyze(play.board).solution[0].cell
	await _mouse(_at(first), true)
	await _frames(6)
	if not play.history.is_empty():
		_fail("holding the mouse button struck at once (it should gather a drop)")
	if play.view._held != first:
		_fail("holding the mouse button on cell %d gathered no drop there (at %d)" % [first, play.view._held])
	await _mouse_move(_at(play.board.tile_cell[0]))
	if play.view._held != -1:
		_fail("sliding onto a tile kept the drop")
	await _mouse(_at(play.board.tile_cell[0]), false)
	await _settle()
	if not play.history.is_empty():
		_fail("letting go on a tile struck something")
	await _mouse(_at(first), true)
	await _mouse(_at(first), false)
	await _settle()
	if play.history.size() != 1:
		_fail("a click on an empty cell did not strike it")

	# ---- touch only: taps on the cells ----
	for i in play.data.levels.size():
		var def: Dictionary = play.data.levels[i]
		if not demo.has(def.chapter) or def.get("extra", false):
			continue
		play.load_level(i)
		await _frames()
		for m in Solver.analyze(play.board).solution:
			await _tap(_at(m.cell))
			await _settle()
		if not play.won:
			_fail("%s: not won by touch" % def.id)
		elif play.history.size() != int(def.get("par", -1)):
			_fail("%s: %d strikes by touch, par %d (a tap struck twice?)" % [def.id, play.history.size(), int(def.get("par", -1))])
		elif play.cursor_active:
			_fail("%s: the pad cursor stayed on under touch" % def.id)
		tap_levels += 1

	# ---- the list of boards: the D-pad goes to the stone that lies that way, off the side to the next
	# region; RB to the next region ----
	game.show_list()
	await _frames(4)
	var sel = game.select
	var by_name := {}
	for i in sel._buttons:
		by_name[sel.data.label_of(sel.data.levels[i])] = i
	var steps := [["1-1", JOY_BUTTON_DPAD_RIGHT, "1-3"], ["1-1", JOY_BUTTON_DPAD_DOWN, "1-2"],
		["1-10", JOY_BUTTON_DPAD_RIGHT, "2-1"], ["2-1", JOY_BUTTON_DPAD_LEFT, "1-10"],
		["1-1", JOY_BUTTON_DPAD_UP, "1-1"], ["1-6", JOY_BUTTON_RIGHT_SHOULDER, "2-1"]]
	for st in steps:
		if not by_name.has(st[0]):
			continue
		sel.refresh(by_name[st[0]]) # (its region on screen, focus on it)
		await _frames()
		await _button(st[1])
		var f = root.gui_get_focus_owner()
		if f != sel._buttons.get(by_name.get(st[2], -1)):
			_fail("list: from %s, pad button %d went to %s, not %s" % [st[0], st[1], f.info if f and "info" in f else f, st[2]])

	print("gamepad: %d paintings in a row · touch: %d paintings · %d failures" % [pad_levels, tap_levels, _failures])
	game.queue_free() # free the game (and its music) before quitting, so nothing is left at exit
	await process_frame
	await process_frame
	quit(1 if _failures > 0 else 0)
