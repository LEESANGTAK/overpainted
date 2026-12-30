extends SceneTree
## The room's mood and hints (port stage 5), through the real screens:
##   - a blunder does not turn the room; TURN_MOVES moves later it does (every tile rattles, the glaze dulls at once, a line says to undo; the music stays)
##   - undo back past the blunder calms it; the timer turns it too; a dead end turns it at once
##   - a hint marks the first move of a shortest line, is counted (for the log), says so when lost
##   - sound effects: a strike (bolt, fork, shatter, spirit), a miss, ice, a mixed stone, undo, restart and a win each ask for
##     their sound, every sound asked for exists (sfx.gd), and a picked recording is used when there
##   - M toggles the sound (saved, the music and effects buses muted)
##   godot --headless --path godot --script res://tests/mood_test.gd

const Solver := preload("res://scripts/core/solver.gd")
const Rules := preload("res://scripts/core/rules.gd")
const Strings := preload("res://scripts/ui/strings.gd")
const SaveData := preload("res://scripts/game/save_data.gd")

var _failures := 0
var game: Control
var play: Control


func _fail(msg: String) -> void:
	_failures += 1
	printerr("FAIL " + msg)


func _check(ok: bool, msg: String) -> void:
	if not ok:
		_fail(msg)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n := 2) -> void:
	for i in n:
		await process_frame


## A demo level, a blunder from its start, and a line of `after` more strikes from there that never
## dead-ends (so the room can only turn by the move count). Returns {} if there is none.
func _find_blunder(after: int) -> Dictionary:
	for i in play.data.levels.size():
		var def: Dictionary = play.data.levels[i]
		if not play.data.demo.has(def.chapter) or def.has("tape") or def.has("palette"):
			continue
		var b := Rules.parse_level(def)
		for m in Rules.list_moves(b, b.init_hp):
			var hp := Rules.apply_hits(b.init_hp, m.hits)
			if Solver.analyze(b, hp).solvable:
				continue
			var line := []
			var state := hp
			for k in after:
				var next := Rules.list_moves(b, state)
				if next.is_empty():
					break
				line.append(next[0].cell)
				state = Rules.apply_hits(state, next[0].hits)
			if line.size() == after and not Rules.list_moves(b, state).is_empty():
				return {"index": i, "blunder": m.cell, "line": line}
	return {}


func _strike(c: int) -> void:
	await play._on_cell_pressed(c)
	while play.view.cues_pending(): # its sounds come as the light reaches each tile
		await process_frame
	await _frames()


func _click(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		root.push_input(e, true)
		await _frames()


func _run() -> void:
	SaveData.path_override = "user://test_mood_save.json"
	var save_file := ProjectSettings.globalize_path(SaveData.path_override)
	DirAccess.remove_absolute(save_file)
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(3)
	play = game.play
	play.reveal_seconds = 0.0 # the result card right after the win
	play.auto_advance = false # (the card stands in for the truck driving off)
	play.view.pace = 0.15 # strikes play fast in tests
	var music: Node = game.music
	var heard: Array[String] = []
	play.sound.connect(func(n: String, _pitch: float): heard.append(n))

	# ---- the room turns late, and calms when the blunder is undone ----
	var found := _find_blunder(play.TURN_MOVES)
	_check(not found.is_empty(), "no demo level with a blunder followed by %d moves" % play.TURN_MOVES)
	if not found.is_empty():
		game.open_level(found.index)
		await _strike(found.blunder)
		_check(play.lost_at == 1, "the blunder was not noticed (lost_at %d)" % play.lost_at)
		_check(not play.turned, "the room turned on the blunder itself")
		await _strike(found.line[0])
		_check(not play.turned, "the room turned one move after the blunder")
		await _strike(found.line[1])
		_check(play.turned, "the room did not turn %d moves after the blunder" % play.TURN_MOVES)
		_check(play._status.text.begins_with(Strings.t("stuck")), "no line under a stuck board (%s)" % play._status.text)
		_check(heard.has("s_fizzle"), "a stuck board made no sound")
		await create_timer(play.view.DRY_IN + 0.1).timeout
		_check(play.view.dry_amount() > 0.99, "the glaze did not dull at once (%.2f)" % play.view.dry_amount())
		_check(play._notice.visible and not play._status.visible, "no card over a stuck board")
		play._dismiss_notice()
		_check(play._notice.visible, "a tap meant for the board closed the card")
		await create_timer(play.NOTICE_GUARD + 0.1).timeout
		# a real click on the card closes it and strikes nothing; then the board strikes again
		var moves: int = play.history.size()
		var at: Vector2 = play.view.get_global_transform_with_canvas() * play.view.center_of(Rules.list_moves(play.board, play.hp)[0].cell)
		await _click(play._notice_title.get_global_transform_with_canvas() * (play._notice_title.size / 2.0))
		_check(not play._notice.visible and play._status.visible, "the card did not close")
		_check(play.history.size() == moves, "a click struck the board through the card")
		await _click(at)
		_check(play.history.size() == moves + 1, "the board takes no strike after the card is closed")
		play.undo()
		_check(music.place == "forest", "the ambience changed on a stuck board") # not since 2026-12-07
		play.undo()
		play.undo()
		_check(play.turned, "undoing moves after the blunder calmed the room")
		await create_timer(play.NOTICE_DELAY * play.view.pace + 0.1).timeout
		_check(not play._notice.visible, "the card came back while undoing")
		play.undo()
		_check(not play.turned and play.lost_at == 0 and play._status.text == "", "undoing the blunder did not calm the room")

		# the timer turns it too
		play.turn_seconds = 0.3
		await _strike(found.blunder)
		_check(not play.turned, "turned at once with the timer path")
		await create_timer(0.6).timeout
		_check(play.turned, "the room did not turn after turn_seconds")
		play.undo() # before its card is up
		await create_timer(play.NOTICE_DELAY * play.view.pace + 0.1).timeout
		_check(not play._notice.visible, "a late card came up on a board already undone")
		# a stale timer does nothing after a restart
		play.restart()
		await _strike(found.blunder)
		play.restart()
		await create_timer(0.6).timeout
		_check(not play.turned, "a stale timer turned the room after a restart")
		play.turn_seconds = 25.0
		# the card comes first: no line below while it is on its way, nor while it is up
		play.restart()
		play._on_cell_pressed(found.blunder)
		play._turn_room()
		play._refresh()
		_check(not play._notice.visible and not play._status.visible, "the line below came before the card")
		await create_timer(play.NOTICE_DELAY * play.view.pace + 0.1).timeout
		_check(play._notice.visible and not play._status.visible, "the line below shows with the card")
		# any pad button or key only closes it, the undo button too; beside the card a click does as well
		for how in ["pad", "key", "click"]:
			if not play._notice.visible:
				play._show_notice()
				await create_timer(play.NOTICE_DELAY * play.view.pace + 0.1).timeout
			await create_timer(play.NOTICE_GUARD + 0.1).timeout
			var before: int = play.history.size()
			if how == "click":
				await _click(play.size * Vector2(0.5, 0.93))
			else:
				var press: InputEvent = InputEventJoypadButton.new() if how == "pad" else InputEventKey.new()
				if how == "pad":
					press.button_index = JOY_BUTTON_B
				else:
					press.physical_keycode = KEY_Z
					press.keycode = KEY_Z
				press.pressed = true
				root.push_input(press)
				await _frames()
			_check(not play._notice.visible and play._status.visible, "the card did not close (%s)" % how)
			_check(play.history.size() == before, "closing the card also undid a move (%s)" % how)
		play.restart()
		_check(not play._notice.visible and play._status.visible and play._status.text == "", "a restart left the card or its line")

	# ---- a dead end turns it at once ----
	var dead := {}
	for i in play.data.levels.size():
		var def: Dictionary = play.data.levels[i]
		if not play.data.demo.has(def.chapter):
			continue
		var b := Rules.parse_level(def)
		for m in Rules.list_moves(b, b.init_hp):
			var hp := Rules.apply_hits(b.init_hp, m.hits)
			if not Rules.is_clear(hp, b.n_paint) and Rules.list_moves(b, hp).is_empty():
				dead = {"index": i, "cell": m.cell}
				break
		if not dead.is_empty():
			break
	if dead.is_empty():
		print("(no one-move dead end in the demo levels; dead-end check skipped)")
	else:
		game.open_level(dead.index)
		await _strike(dead.cell)
		_check(play.turned and play._status.text != "", "a dead end did not turn the room at once")

	# ---- hints ----
	game.open_level(0)
	var first: Dictionary = Solver.analyze(play.board).solution[0]
	play.hint()
	_check(play.hints == 1 and play.view._hint == first.cell, "the hint did not mark the first move (%d)" % play.view._hint)
	await _strike(first.cell)
	_check(play.view._hint == -1, "the hint stayed after the strike")
	for m in Solver.analyze(play.board, play.hp).solution:
		await _strike(m.cell)
	_check(play.won and play.hints == 1, "the hint was not counted: %d" % play.hints) # (logged, not shown: no score on the card)
	if not found.is_empty():
		game.open_level(found.index)
		await _strike(found.blunder)
		play.hint()
		_check(play.hints == 0 and play._status.text != "", "a hint on a lost attempt did not say so")

	# ---- sound effects ----
	_check(heard.has("s_bolt") and heard.has("s_shatter") and not heard.has("win"), "a strike made no sound, or a win made one: %s" % [heard])
	for level_id in ["p-twice", "p-mix1"]:
		var li: int = play.data.index_of(level_id)
		_check(li >= 0, "no level %s" % level_id)
		if li < 0:
			continue
		game.open_level(li)
		heard.clear()
		for m in Solver.analyze(play.board).solution:
			await _strike(m.cell)
		var want := "s_shatter" if level_id == "p-twice" else "s_spirit" # ice breaks like a crystal; a mixed stone frees its spirits
		await create_timer(play.view.pace + 0.3).timeout
		_check(heard.filter(func(n): return n.begins_with("note_")).size() >= 8 and not heard.has("s_clear"), "%s did not end on the song: %s" % [level_id, heard])
		_check(heard.has(want), "%s made no %s sound: %s" % [level_id, want, heard])
	game.open_level(0)
	heard.clear()
	var miss := -1
	for c in play.board.w * play.board.h:
		var r = Rules.probe(play.board, play.hp, c)
		if r != null and r.hits.size() < 2:
			miss = c
			break
	if miss >= 0:
		await _strike(miss)
	await _strike(Solver.analyze(play.board).solution[0].cell)
	play.undo()
	await _strike(Solver.analyze(play.board).solution[0].cell)
	play.restart()
	for m in Solver.analyze(play.board).solution:
		await _strike(m.cell)
	for i in 200:
		if play._overlay.visible:
			break
		await process_frame
	for n in ["s_bolt", "s_fork", "s_shatter", "s_spirit", "undo", "restart", "s_fizzle"]: # soulstones (2026-12-12)
		_check(n in heard, "no %s sound: %s" % [n, heard])
	for n in heard + ["tick", "s_curse", "tape_on", "tape_off", "palette"]:
		_check(game.sfx.has(n), "sound %s is asked for but not made" % n)
		# a picked recording (tools/sfx-pick.html) replaces the synthesized sound
		var recorded := ResourceLoader.exists("res://audio/sfx/%s_1.wav" % n)
		_check(game.sfx.source(n) == ("recorded" if recorded else "synth"), "sound %s: %s, file there: %s" % [n, game.sfx.source(n), recorded])

	# ---- the spirits' song: one note per strike, the same tune whatever is struck ----
	var pitches := []
	var note_heard := func(n: String, p: float):
		if n.begins_with("note_"):
			pitches.append(p)
	play.sound.connect(note_heard)
	var start: Array = Rules.list_moves(play.board, play.board.init_hp)
	game.open_level(play.data.index_of("p-06"))
	start = Rules.list_moves(play.board, play.hp)
	var firsts := {}
	for m in start:
		pitches.clear()
		await _strike(m.cell)
		await create_timer(0.6 * play.view.pace + 0.05).timeout # the notes come once the stones break
		_check(not pitches.is_empty(), "a strike played no note")
		if not pitches.is_empty():
			firsts[snappedf(pitches[0], 0.001)] = true
		play.undo()
	_check(firsts.size() == 1, "the first note tells the first moves apart: %s" % [firsts.keys()])
	for m in Solver.analyze(play.board).solution:
		pitches.clear()
		await _strike(m.cell)
		await create_timer(play.view.pace + 0.2).timeout
	_check(pitches.size() >= 8 and is_equal_approx(pitches[-1], 2.0) and pitches.slice(-7).max() == pitches[-1],
		"the clear does not end on its highest note, the octave: %s" % [pitches])
	# a strike that only bursts shells frees no one: no note; the one that frees them sings
	game.open_level(play.data.index_of("v-echo"))
	var silent := 0
	for m in Solver.analyze(play.board).solution:
		pitches.clear()
		heard.clear()
		await _strike(m.cell)
		await create_timer(0.6 * play.view.pace + 0.05).timeout
		_check(heard.has("s_spirit") != pitches.is_empty(), "v-echo: spirits freed and notes do not match: %s" % [heard])
		silent += 1 if pitches.is_empty() else 0
	_check(silent > 0, "v-echo has no strike that only bursts shells")
	# the fourth colour, in the ninth region, has its voice too
	game.open_level(play.data.index_of("p-11"))
	heard.clear()
	for m in Solver.analyze(play.board).solution:
		await _strike(m.cell)
		await create_timer(0.6 * play.view.pace + 0.05).timeout
	_check(heard.has("note_d"), "p-11: the fourth colour made no note")
	play.sound.disconnect(note_heard)

	# ---- each region sounds like itself, on its map and on its boards; the title like the first ----
	for r in game.data.chapters.size():
		var kind: String = game.music.Art.region(r).kind
		game.open_level(play.data.index_of(game.data.mains_of(game.data.chapters[r])[0].id))
		_check(music.place == kind, "a board of region %d sounds like %s" % [r + 1, music.place])
		_check(play.view._kind == kind, "a board of region %d lies in the %s" % [r + 1, play.view._kind])
		game.show_menu()
		_check(music.place == "forest", "the title sounds like %s" % music.place)
		game.show_list()
		_check(music.place == kind, "the map of region %d sounds like %s" % [r + 1, music.place])
		game.select._go(posmod(r + 1, 10))
		_check(music.place == game.music.Art.region(r + 1).kind, "turning the map on from region %d kept its sound" % (r + 1))
	var scenes := {}
	for kind in play.view._backdrops:
		scenes[hash(play.view._backdrops[kind].get_data())] = kind
	_check(scenes.size() == 10, "the ten kinds of region do not each have their own scene: %s" % [scenes.values()])
	await create_timer(4.5).timeout
	_check(music.level(music.place) > 0.9 * music.VOLUME and music.FILES.keys().all(func(k): return k == music.place or music.level(k) == 0.0),
		"the ambience did not settle on one place: %s" % music._gain)
	game.open_level(0)

	# ---- the sound key ----
	var was_on: bool = game.save.sound
	var e := InputEventKey.new()
	e.physical_keycode = KEY_M
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await _frames()
	_check(game.save.sound != was_on and music.muted == was_on, "M did not toggle the sound")
	var bus := AudioServer.get_bus_index("Music")
	_check(bus >= 0 and AudioServer.is_bus_mute(bus) == was_on, "the music bus mute does not follow the setting")
	var sfx_bus := AudioServer.get_bus_index("Sfx")
	_check(sfx_bus >= 0 and AudioServer.is_bus_mute(sfx_bus) == was_on, "the effects bus mute does not follow the setting")

	DirAccess.remove_absolute(save_file)
	print("mood: %d failures" % _failures)
	game.queue_free() # free the game (and its music) before quitting, so nothing is left at exit
	await process_frame
	await process_frame
	quit(1 if _failures > 0 else 0)
