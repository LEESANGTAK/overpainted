extends SceneTree
## Plays every level through the real play screen, clicking the solver's line cell
## by cell (with the strike animation), and checks the win, the strike count, undo and restart.
##   godot --headless --path godot --script res://tests/play_test.gd
##   godot --path godot --script res://tests/play_test.gd -- shots=<folder>   (also saves screenshots)

const SaveData := preload("res://scripts/game/save_data.gd")

const Solver := preload("res://scripts/core/solver.gd")
const Rules := preload("res://scripts/core/rules.gd")

var _failures := 0


func _fail(msg: String) -> void:
	_failures += 1
	printerr("FAIL " + msg)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var shots := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.substr(6)
	SaveData.path_override = "user://test_save.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.path_override))
	var game: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	var play: Control = game.play
	play.reveal_seconds = 0.0 # the result card right after the win
	play.auto_advance = false # (the card stands in for the truck driving off)
	play.view.pace = 0.15 # strikes play fast in tests
	await process_frame
	var played := 0
	var expected_main := 0
	var resume_after := {}
	if play.data.index_of("v-open") < 0:
		_fail("The improved campaign did not load")
	for i in play.data.levels.size():
		var def: Dictionary = play.data.levels[i]
		if play.data.is_locked(def, game.save):
			_fail("%s: branch still locked after parent" % def.id)
		if not def.get("extra", false) and i != expected_main:
			_fail("%s: unreachable on main route" % def.id)
		for extra in play.data.extras_of(def):
			if not play.data.is_locked(extra, game.save):
				_fail("%s: branch opened too early" % extra.id)
		play.load_level(i)
		var line: Array = Solver.analyze(play.board).solution
		for k in line.size():
			var m: Dictionary = line[k]
			if shots != "" and i == 0 and k == 0:
				_shot_during(play, m.cell, shots.path_join("strike.png"))
			if m.get("tape", false):
				play.arm_tool("tape")
			elif m.get("palette", false):
				play.arm_tool("palette")
			await play._on_cell_pressed(m.cell)
		if not play.won:
			_fail("%s: not won after its solution" % def.id)
			continue
		if play.history.size() != int(def.get("par", -1)):
			_fail("%s: %d strikes, par %d" % [def.id, play.history.size(), int(def.get("par", -1))])
		if not play._overlay.visible:
			_fail("%s: no result card" % def.id)
		if not def.get("extra", false):
			expected_main = play._next_index
		elif play._next_index != resume_after.get(def.parent, -2):
			_fail("%s: branch returns to wrong board" % def.id)
		resume_after[def.id] = play._next_index
		if shots != "" and i == 0:
			await process_frame
			await process_frame
			_save(shots.path_join("won.png"))
		play.undo()
		if play.won or play.history.size() != line.size() - 1:
			_fail("%s: undo after the win" % def.id)
		play.restart()
		if play.history.size() != 0 or play.hp != play.board.init_hp:
			_fail("%s: restart" % def.id)
		played += 1
	var saved := SaveData.new()
	saved.load_file()
	if expected_main != -1 or saved.best.size() != played:
		_fail("Campaign did not finish or progress was lost")
	for chapter in play.data.chapters:
		if not play.data.chapter_cleared(chapter, saved):
			_fail("Incomplete chapter %s" % chapter.id)
	# tool tray visibility, arm/cancel cycle, drag placement, and undo
	play.load_level(play.data.index_of("p-palette1"))
	play.arm_tool("palette")
	if play.view._palette_cells != [1, 5, 7]:
		_fail("6-1: expected all three valid palette cells")
	play._on_cell_pressed(2) # only blue
	if play.armed_tool != "palette" or play.view.armed_tool != "palette" or play._status.text.is_empty():
		_fail("6-1: invalid target lost the palette or its feedback")
	if play.hp != play.board.init_hp or not play.history.is_empty():
		_fail("6-1: invalid palette changed the board")
	play.disarm_tool()
	if not play._status.text.is_empty():
		_fail("6-1: cancelled palette left a message")
	play.arm_tool("palette")
	play._on_cell_pressed(2)
	play._on_cell_pressed(1)
	if play.armed_tool != "" or play.history.size() != 1 or Rules.palette_left(play.board, play.hp) != 0:
		_fail("6-1: retry without rearming failed")
	play.load_level(play.data.index_of("p-mask"))
	play.arm_tool("tape")
	play.view.set_cursor(5)
	play.view.show_sight = true
	play.view._draw_floor(0.0)
	if play.view._tool_target() != 5:
		_fail("7-1: preview did not follow cursor")
	play.view.set_cursor(-1)
	play.view._hold(5)
	if play.view._tool_target() != 5:
		_fail("7-1: preview did not follow held cell")
	play.view._let_go(-1)
	var pos: Vector2 = play.view.get_global_transform_with_canvas() * play.view.center_of(5)
	play.view._on_tray_drag_started("tape", pos, false)
	if play.view._tool_target() != 5:
		_fail("7-1: preview did not follow tray drag")
	play.view._on_tray_drag_ended("tape", pos, false, true)
	play.arm_tool("tape")
	if play.view._blocked_lanes(5) != [Vector2i(6, 4)] or not play.view._blocked_lanes(8).is_empty():
		_fail("7-1: incorrect blocked directions")
	if play.hp != play.board.init_hp or not play.history.is_empty() or Rules.probe(play.board, play.hp, 6).hits.size() != 3:
		_fail("7-1: preview changed the board")
	play._on_cell_pressed(5)
	if Rules.probe(play.board, play.hp, 6).hits.size() != 2:
		_fail("7-1: placed stone did not block the third hit")
	# the preview marks exactly the stones the strike would break, on every board and cell
	for i in play.data.levels.size():
		play.load_level(i)
		for c in play.board.w * play.board.h:
			var pr = Rules.probe(play.board, play.hp, c)
			var marked: Array[int] = []
			for s in play.view.sight_targets(c):
				if s.breaks:
					marked.append(Rules.tile_on(play.board, play.hp, s.cell))
			marked.sort()
			if marked != (pr.hits if pr != null else []):
				_fail("%s: preview of cell %d marks the wrong stones" % [play.def.id, c])
	play.load_level(0)
	if play.view._tray.visible:
		_fail("tool tray visible on a level with no tools")
	var mixmask_i: int = play.data.index_of("p-mixmask")
	if mixmask_i >= 0:
		play.load_level(mixmask_i)
		if not play.view._tray.visible:
			_fail("tool tray hidden on p-mixmask")
		play.cycle_tool()
		if play.armed_tool != "tape":
			_fail("cycle_tool did not arm tape (%s)" % play.armed_tool)
		play.cycle_tool()
		if play.armed_tool != "palette":
			_fail("cycle_tool did not arm palette (%s)" % play.armed_tool)
		play.cycle_tool()
		if play.armed_tool != "":
			_fail("cycle_tool did not disarm (%s)" % play.armed_tool)
		var empty_c := -1
		for c in play.board.w * play.board.h:
			if Rules.can_tape(play.board, play.hp, c):
				empty_c = c
				break
		if empty_c >= 0:
			play._on_tool_dropped("tape", empty_c)
			if Rules.tape_left(play.board, play.hp) != play.board.tape - 1 or not Rules.is_taped(play.board, play.hp, empty_c):
				_fail("drag drop tape failed")
			play.undo()
			if Rules.tape_left(play.board, play.hp) != play.board.tape or Rules.is_taped(play.board, play.hp, empty_c):
				_fail("undo after tape did not restore tape")
	# a strike that lifts nothing changes nothing
	play.load_level(0)
	var before: PackedByteArray = play.hp
	for c in play.board.w * play.board.h:
		var r = Rules.probe(play.board, play.hp, c)
		if r != null and r.hits.size() < 2:
			await play._on_cell_pressed(c)
			break
	if play.hp != before or play.history.size() != 0:
		_fail("a fizzle changed the state")
	print("%d levels played to the end, %d failures" % [played, _failures])
	game.queue_free() # free the game (and its music) before quitting, so nothing is left at exit
	await process_frame
	await process_frame
	quit(1 if _failures > 0 else 0)


## Save a screenshot ~half way through the strike that starts now.
func _shot_during(play: Control, cell: int, path: String) -> void:
	var waiter := func():
		await create_timer(0.12).timeout
		_save(path)
	waiter.call()


func _save(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_png(path)
