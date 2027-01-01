extends SceneTree
## The game's frame (port stage 4): the title menu (A on Play opens the list, Menu goes back to it, the
## options and the progress reset), the list of paintings, opening one with the pad, the saved best,
## Menu back to the list, extras opening after their parent, the chapter-done line, settings and
## language kept across a restart, and the demo holding only its chapters.
##   godot --headless --path godot --script res://tests/frame_test.gd

const Solver := preload("res://scripts/core/solver.gd")
const SaveData := preload("res://scripts/game/save_data.gd")
const LevelData := preload("res://scripts/game/level_data.gd")
const Strings := preload("res://scripts/ui/strings.gd")

var _failures := 0
var game: Control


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


func _button(index: int) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = index
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await _frames()
	var up := e.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await _frames()


func _mouse_button(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.position = root.get_final_transform() * at
	e.global_position = e.position
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await _frames(1)


func _mouse_motion(at: Vector2, rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	e.position = root.get_final_transform() * at
	e.global_position = e.position
	e.relative = rel * root.get_final_transform().get_scale()
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await _frames(1)


func _start_game() -> void:
	if game:
		game.queue_free()
		await _frames()
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(3)


func _solve(play: Control) -> void:
	for m in Solver.analyze(play.board).solution:
		if m.get("palette", false):
			play.arm_tool("palette")
		elif m.get("tape", false):
			play.arm_tool("tape")
		await play._on_cell_pressed(m.cell)


func _wait_for_region() -> void:
	for i in 600:
		if game.select.visible:
			break
		await process_frame
	await _frames(3)


## The demo's last board cleared: its region's ending, then the way to the demo's last screen and out of it.
func _demo_ending() -> void:
	_check(game.data.rest.is_empty() and not game.data.demo_over(game.save), "the full game has a demo ending")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.path_override))
	var Game: GDScript = load("res://scripts/game/game.gd")
	var DemoEnd: GDScript = load("res://scripts/game/demo_end.gd")
	Game.as_demo = true
	await _start_game()
	game.menu._intro.finish()
	var data: LevelData = game.data
	var sel: Control = game.select
	sel.pace = 0.05
	_check(data.chapters.size() == data.demo.size() and data.rest.size() == 10 - data.demo.size(), "wrong regions left out: %s" % str(data.rest))
	var mains := data.mains_of(data.chapters[-1])
	for d in data.levels:
		if not d.get("extra", false) and d.id != mains[-1].id:
			game.save.record(d.id, int(d.par))
	# not over yet: nothing beyond the last region
	game.show_list(data.index_of(mains[-1].id))
	await _frames(3)
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check(game.end == null and sel.visible, "the demo ended with a board left")
	game.play.view.pace = 0.15
	game.open_level(data.index_of(mains[-1].id))
	await _solve(game.play)
	await _wait_for_region()
	for i in 2000:
		if sel._onward.visible:
			break
		await process_frame
	await _frames(3)
	_check(sel._onward.visible and root.gui_get_focus_owner() == sel._onward and sel._onward.text.begins_with(Strings.t("onward_end")), "the last constellation does not lead on")
	await _button(JOY_BUTTON_A)
	_check(game.end != null and not sel.visible, "A did not open the demo's last screen")
	if game.end == null:
		Game.as_demo = false
		return
	_check(game.end._regions.size() == data.rest.size() and not game.end.revealed and game.end._wishlist == null, "the last screen did not start dark, without a store page")
	for l in game.end._stage.frame.get_children():
		if l is Label:
			_check(l.size.x <= 256.0, "a line of the last screen runs off it: %s" % l.text)
	await _button(JOY_BUTTON_A)
	_check(game.end != null and game.end.revealed and root.gui_get_focus_owner() == game.end._title, "a press did not light every window, or went further")
	await _button(JOY_BUTTON_DPAD_LEFT)
	_check(root.gui_get_focus_owner() == game.end._map, "the D-pad did not reach the map button")
	await _button(JOY_BUTTON_A)
	_check(game.end == null and sel.visible and sel._region == data.chapters.size() - 1, "the map button did not go back to the last region")
	# off the right side again, left alone this time; then B, and the title by a click
	await _frames(3)
	await _button(JOY_BUTTON_RIGHT_SHOULDER)
	_check(game.end != null, "RB past the last region did not open the last screen")
	game.end.pace = 0.02
	for i in 2000:
		if game.end.revealed:
			break
		await process_frame
	_check(game.end.revealed, "the windows never finished lighting up")
	await _button(JOY_BUTTON_B)
	_check(game.end == null and sel.visible, "B did not go back to the map")
	var at: Vector2 = sel._stage.frame.get_global_transform_with_canvas() * Vector2(252, 86)
	await _mouse_button(at, true)
	await _mouse_button(at, false)
	_check(game.end != null, "a tap on the arrow did not open the last screen")
	DemoEnd.store_url = "https://example.com"
	game.show_end()
	await _frames()
	game.end._reveal()
	await _frames()
	_check(game.end._wishlist != null and root.gui_get_focus_owner() == game.end._wishlist, "no wishlist button with a store page")
	for lang in ["ko", "en"]:
		Strings.lang = lang
		game.show_end()
		game.end._reveal()
		await _frames()
		_check(game.end._title.get_parent().get_combined_minimum_size().x <= 248.0, "the last screen's buttons do not fit (%s)" % lang)
	DemoEnd.store_url = ""
	at = game.end._title.get_global_transform_with_canvas() * (game.end._title.size / 2)
	await _mouse_button(at, true)
	await _mouse_button(at, false)
	await _frames()
	_check(game.end == null and game.menu.visible and not sel.visible, "the title button did not go to the title")
	Game.as_demo = false


func _run() -> void:
	SaveData.path_override = "user://test_frame_save.json"
	var save_file := ProjectSettings.globalize_path(SaveData.path_override)
	DirAccess.remove_absolute(save_file)
	await _start_game()
	var play: Control = game.play
	play.reveal_seconds = 0.0 # the result card right after the win
	play.auto_advance = false # (the card stands in for the truck driving off)
	play.view.pace = 0.15 # strikes play fast in tests

	# the menu first; A on Play opens the first board not yet cleared (with a fresh save: the first one)
	_check(game.menu.visible and not game.select.visible and not play.visible, "the game does not start on the menu")
	_check(game.menu._intro.playing, "missing launch logo")
	await _button(JOY_BUTTON_A)
	_check(game.menu.visible and not game.menu._intro.playing, "skip also triggered Play")
	for step in [[JOY_BUTTON_DPAD_DOWN, game.menu._options], [JOY_BUTTON_DPAD_DOWN, game.menu._quit], [JOY_BUTTON_DPAD_UP, game.menu._options], [JOY_BUTTON_DPAD_UP, game.menu._play]]:
		await _button(step[0])
		_check(root.gui_get_focus_owner() == step[1], "up and down left the title's buttons")
	await _button(JOY_BUTTON_A)
	await _frames()
	_check(play.visible and play.index == 0 and not game.select.visible, "A on Play did not open the first board")
	_check(play._level_number.text == "1-1" and play._level_number.modulate.a > 0, "missing entry number")

	# restore it: the best is saved, Menu goes back to the list, which marks it restored
	await _solve(play)
	_check(play.won, "first painting not restored")
	_check(game.save.best.get(play.def.id) == play.history.size(), "best not recorded")
	var on_disk = JSON.parse_string(FileAccess.get_file_as_string(SaveData.path_override))
	_check(on_disk != null and int(on_disk.best.get(play.def.id, -1)) == play.history.size(), "best not written to the save file")
	# Menu opens the pause menu over the board (Menu again closes it); View goes straight to the list
	await _button(JOY_BUTTON_START)
	_check(play.visible and play._pause.visible, "Menu did not open the pause menu")
	_check(play._pause.title.text.ends_with("1-1"), "missing pause number")
	await _button(JOY_BUTTON_START)
	_check(play.visible and not play._pause.visible, "Menu again did not close the pause menu")
	await _button(JOY_BUTTON_BACK)
	_check(game.select.visible and not play.visible, "View did not go back to the list")
	var first_button: Button = game.select._buttons[0]
	_check(first_button.text.contains(Strings.t("cleared")), "the list does not mark it restored: %s" % first_button.text)

	# the list (2026-12-16): one region on screen at a time. The D-pad goes to the stone that lies that way,
	# off the right side to the next region; LB goes back; a sideways swipe changes the region and opens
	# nothing; a tap on a stone opens its board
	var sel: Control = game.select
	sel.pace = 0.1
	await _frames(3)
	_check(sel._region == 0, "the list did not open on the first chapter's region (%d)" % sel._region)
	_check(sel._back.position == Vector2(234, 6), "menu return should be at top right")
	# the REC mark of a playtest build: a usual name in full, and even the longest never under the button
	sel.rec_on = true
	for who in ["하늘QA", "m".repeat(40)]:
		game.save.tester = who
		sel.refresh(0)
		await _frames()
		_check(sel._rec.visible and not sel._rec.get_global_rect().intersects(sel._back.get_global_rect()), "the REC mark is under the menu button (%s)" % who)
		if who.length() < 40:
			_check(sel._rec.get_theme_font("font").get_string_size(sel._rec.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sel._rec.get_theme_font_size("font_size")).x <= sel._rec.size.x, "a usual name is cut off")
	game.save.own = true
	game.save.save_file()
	var reread := SaveData.new()
	reread.load_file()
	_check(reread.own, "the mark of the developer's own install was not kept")
	sel.refresh(0)
	_check(sel._rec.text == Strings.t("rec_own"), "the REC mark does not say these are the developer's own plays")
	game.save.own = false
	game.save.tester = ""
	game.save.save_file()
	sel.rec_on = false
	sel.refresh(0)
	await _frames()
	var menu_at: Vector2 = sel._back.get_global_transform_with_canvas() * (sel._back.size / 2)
	await _mouse_button(menu_at, true)
	await _mouse_button(menu_at, false)
	await _frames(4)
	_check(game.menu.visible and not sel.visible, "return icon did not open title menu")
	game.show_list(0)
	await _frames(4)
	_check(not sel._buttons[sel._spots[1][0].i].visible, "a board of the next region is on screen")
	var right_most: Dictionary = sel._spots[0][0]
	for st in sel._spots[0]:
		if st.x > right_most.x:
			right_most = st
	sel._buttons[right_most.i].grab_focus()
	await _frames()
	await _button(JOY_BUTTON_DPAD_RIGHT)
	var owner: Control = root.gui_get_focus_owner()
	var landed = sel._buttons.find_key(owner)
	_check(landed != null and game.data.levels[landed].chapter == game.data.chapters[1].id and sel._region == 1,
		"the D-pad off the right side did not go to the next region's board (%s)" % str(landed))
	await _button(JOY_BUTTON_LEFT_SHOULDER)
	_check(sel._region == 0 and sel._buttons.find_key(root.gui_get_focus_owner()) != null, "LB did not go back to the first region")
	await _frames(3)
	var at: Vector2 = sel._buttons[1].get_global_rect().get_center()
	await _mouse_button(at, true)
	for k in 6:
		await _mouse_motion(at - Vector2(40.0 * (k + 1), 0), Vector2(-40, 0))
	await _mouse_button(at - Vector2(240, 0), false)
	await _frames(5)
	_check(not play.visible, "the stone under a swipe opened its board")
	_check(sel._region == 1, "a swipe did not move to the next region (%d)" % sel._region)
	var transform: Transform2D = sel._stage.frame.get_global_transform_with_canvas()
	for target in [[Vector2(4, 86), 0], [Vector2(252, 86), 1], [Vector2(sel._marker_x(5), 6), 5]]:
		at = transform * target[0]
		await _mouse_button(at, true)
		await _mouse_button(at, false)
		_check(sel._region == target[1], "map tap failed at %s" % str(target[0]))
	at = transform * Vector2(252, 86)
	var drag := transform * Vector2(200, 86)
	await _mouse_button(at, true)
	await _mouse_motion(drag, drag - at)
	await _mouse_motion(at, at - drag)
	await _mouse_button(at, false)
	_check(sel._region == 6 and not play.visible, "arrow swipe counted twice")
	sel.refresh(0)
	await _frames(3)
	at = sel._buttons[0].get_global_rect().get_center()
	await _mouse_button(at, true)
	await _mouse_button(at, false)
	await _frames()
	_check(play.visible and play.index == 0, "a tap on a stone did not open its board")
	game.show_list()
	sel.refresh(0)
	await _frames()

	# First cross visits the lit stones, with the next puzzle already selected.
	play.auto_advance = true
	var cross: int = game.data.index_of("p-02")
	game.open_level(cross)
	await _solve(play)
	await _wait_for_region()
	_check(sel.visible and root.gui_get_focus_owner() == sel._buttons[game.data.next_main(cross)], "cross did not focus next puzzle on region map")
	await _button(JOY_BUTTON_A)
	_check(play.visible and play.index == game.data.next_main(cross), "A did not continue from first reward")
	await _button(JOY_BUTTON_DPAD_LEFT)
	_check(play._compact and not play._undo.visible, "pad HUD should hide empty undo")
	_check(not play._sight.visible, "pad HUD should leave lines of sight to the options")
	await _mouse_motion(Vector2(400, 300), Vector2(20, 20))
	_check(not play._compact and play._undo.visible, "pointer did not restore button targets")
	play.auto_advance = false

	# an extra is locked until its parent is restored, and the parent's card offers it
	var data: LevelData = game.data
	var extra_i := -1
	for i in data.levels.size():
		if data.levels[i].get("extra", false) and data.demo.has(data.levels[i].chapter):
			extra_i = i
			break
	_check(extra_i >= 0, "no extra in the demo chapters")
	var extra: Dictionary = data.levels[extra_i]
	var parent_i := data.index_of(extra.parent)
	_check(data.is_locked(extra, game.save), "%s open before %s" % [extra.id, extra.parent])
	_check(game.select._buttons[extra_i].disabled, "the locked extra's button is not disabled")
	game.open_level(parent_i)
	await _solve(play)
	_check(not data.is_locked(extra, game.save), "%s still locked after %s" % [extra.id, extra.parent])
	_check(play._ov_extra.visible, "the parent's result card does not offer the extra")
	play.step_level(1) # from the parent, the next open painting in the list is now the extra
	_check(play.index == extra_i, "LB/RB stepping skipped the opened extra")
	game.show_list(parent_i)
	await _frames()
	var side: Dictionary = sel._spot_of(extra_i)
	_check(sel._side_label.visible and side.y < sel._spot_of(parent_i).y - 26, "Extra overlaps main path")
	_check(sel._buttons[extra_i].info.contains(Strings.t("optional")), "missing optional challenge hint")
	sel._offer_next_region()
	await _frames()
	await _button(JOY_BUTTON_DPAD_UP)
	_check(root.gui_get_focus_owner() == sel._buttons[extra_i], "cannot reach Extra from onward")
	await _button(JOY_BUTTON_DPAD_DOWN)
	_check(root.gui_get_focus_owner() == sel._buttons[parent_i], "cannot return from Extra")
	var branch := data.index_of("p-11")
	var fork_id: String = data.levels[branch].parent
	var fork := data.index_of(fork_id)
	var tip := data.index_of("p-12")
	game.save.best[fork_id] = 1
	game.show_list(fork)
	await _frames()
	_check(sel._buttons[tip].disabled and not sel._buttons[branch].disabled, "wrong branch unlock order")
	await _button(JOY_BUTTON_DPAD_RIGHT)
	_check(root.gui_get_focus_owner() == sel._buttons[data.next_main(fork)], "main path diverted to Extra")
	game.save.best["p-11"] = 1
	game.show_list(fork)
	await _frames()
	await _button(JOY_BUTTON_DPAD_UP)
	_check(root.gui_get_focus_owner() == sel._buttons[branch], "missing first side challenge")
	await _button(JOY_BUTTON_DPAD_RIGHT)
	_check(root.gui_get_focus_owner() == sel._buttons[tip], "missing second side challenge")
	game.save.best.erase(fork_id)
	game.save.best.erase("p-11")

	# the chapter-done line: restore every main painting of chapter 1, the last one through play
	var ch: Dictionary = data.chapters[0]
	var mains: Array = data.mains_of(ch)
	for d in mains.slice(0, mains.size() - 1):
		game.save.record(d.id, int(d.par))
	play.auto_advance = true
	game.open_level(data.index_of(mains[-1].id))
	await _solve(play)
	await _wait_for_region()
	_check(play._ov_chapter.visible, "no chapter-done line after the chapter's last painting")
	_check(sel.visible and sel._ceremony and not sel._onward.visible, "the way on was offered before the ending")
	_check(root.gui_get_focus_owner() == null, "a board has the focus during the ending")
	await _button(JOY_BUTTON_A)
	_check(sel.visible and sel._ceremony, "the ending was skipped before it began")
	for i in 1200:
		if sel._ending(0, sel._now()) >= 0.0:
			break
		await process_frame
	_check(game.save.pending_grove.is_empty(), "the ending is playing but still pending")
	await _button(JOY_BUTTON_A)
	_check(not sel._ceremony and root.gui_get_focus_owner() == sel._onward, "a press did not finish the constellation")
	_check(sel._ending(0, sel._now()) >= sel._ending_length(0), "the skipped constellation is not finished")
	await _button(JOY_BUTTON_A)
	_check(play.visible and play.def.id == data.mains_of(data.chapters[1])[0].id, "next region did not open its first board")
	play.auto_advance = false
	game.open_level(data.index_of(mains[-1].id))
	await _solve(play)
	_check(not play._ov_chapter.visible, "the chapter-done line again on a second clear")

	# the clear opens the next board by itself (the truck until 2026-12-12)
	play.auto_advance = true
	game.open_level(0)
	var first_next: int = data.next_main(0)
	await _solve(play)
	var waited := 0
	while play.index == 0 and waited < 600:
		await process_frame
		waited += 1
	_check(play.index == first_next and not play.won, "the next board did not open after the clear (at %d)" % play.index)
	_check(not play._overlay.visible, "the result card showed on an advancing clear")
	# Click the tray before any other input can refresh it on the new board.
	var palette_first := data.index_of("p-palette1")
	game.open_level(palette_first)
	await _solve(play)
	for frame in 600:
		if play.index != palette_first:
			break
		await process_frame
	_check(play.index == data.index_of("p-palette2"), "6-1 did not advance to 6-2")
	var tray: Control = play.view._tray
	_check(tray.interactive and tray.palette_left == 1, "6-2 palette disabled on entry")
	at = tray.get_global_rect().get_center()
	await _mouse_button(at, true)
	await _mouse_button(at, false)
	_check(play.armed_tool == "palette", "6-2 palette ignored first click")
	play.auto_advance = false

	# settings (in the menu's options): language and sight preview, kept across a restart
	game.show_menu()
	_check(game.menu._grove._signs.has(ch.id), "the title lacks the finished constellation")
	_check(not game.menu._intro.playing, "logo replayed on menu return")
	game.menu.open_options()
	var was: String = Strings.lang
	game.menu._lang.pressed.emit()
	_check(Strings.lang != was, "the language button did not switch")
	_check(game.menu._wordmark.title == Strings.t("title"), "the logo kept the old language")
	_check(game.menu._wordmark._latin.visible == (Strings.lang == "en"), "incorrect logo variant")
	_check(play._undo.tooltip_text == Strings.t("undo"), "the play screen kept the old language")
	_check(not game.save.sight and not play.view.show_sight, "sight preview is on by default")
	play._sight.pressed.emit()
	_check(game.save.sight and play.view.show_sight and game.menu._sight.button_pressed, "the eye button did not turn the lines of sight on everywhere")
	play._sight.pressed.emit()
	_check(not game.save.sight and not play.view.show_sight, "the eye button did not turn them off")
	game.menu._sight.toggled.emit(true)
	await _start_game()
	_check(Strings.lang != was, "the language was not kept across a restart")
	_check(game.save.sight, "sight preview on was not kept")
	# An ending never seen (the game was closed first) plays when its region is next on screen.
	var marsh: Dictionary = game.data.chapters[1]
	for level in game.data.mains_of(marsh):
		game.save.best[level.id] = 1
	game.save.pending_grove.append(marsh.id)
	game.save.save_file()
	await _start_game()
	game.menu.refresh()
	var sky = game.menu._grove
	_check(sky._signs.has(marsh.id), "the title lacks the second constellation")
	game.show_list(game.data.index_of(game.data.mains_of(marsh)[0].id))
	await _frames(90)
	_check(game.save.pending_grove.is_empty(), "an unseen ending did not play on its region")
	for r in 5:
		_check(game.select._guardian_of(r) != null, "region %d has no guardian" % r)
	_check(game.select._guardian_of(5) == null, "unexpected guardian")
	game.show_menu()
	var all_regions := LevelData.new(false)
	var complete := SaveData.new()
	for level in all_regions.levels:
		complete.best[level.id] = 1
	sky.refresh(all_regions, complete)
	var fixed: Dictionary = sky._signs.duplicate(true)
	_check(fixed.size() == 10, "full sky missing signs")
	sky._process(16.0)
	sky.refresh(all_regions, complete)
	_check(fixed == sky._signs, "constellation positions changed")
	for id in fixed:
		for point in fixed[id].points:
			_check(Rect2(4, 4, 632, 122).has_point(point), "star outside the sky at %s" % point)
			for other in fixed:
				if other != id:
					for q in fixed[other].points:
						_check(point.distance_to(q) > 10.0, "two constellations touch")
	game.menu.refresh()
	game.open_level(0)
	_check(game.play.view.show_sight, "the board does not preview lines of sight")
	_check(game.save.cleared(data.levels[0].id), "the records were not kept across a restart")

	# reset progress: the first press only arms it, the second erases
	game.show_menu()
	game.menu.open_options()
	game.menu._reset.pressed.emit()
	_check(not game.save.best.is_empty(), "one press of reset erased the progress")
	game.menu._reset.pressed.emit()
	_check(game.save.best.is_empty(), "the second press of reset did not erase the progress")
	var reset_disk = JSON.parse_string(FileAccess.get_file_as_string(SaveData.path_override))
	_check(reset_disk != null and reset_disk.best.is_empty(), "the reset was not written to the save file")
	_check(game.save.sight, "the reset touched the settings")
	game.menu.close_options()

	await _demo_ending()

	# the demo: only its chapters
	var demo := LevelData.new(true)
	_check(demo.chapters.size() == demo.demo.size(), "demo data has %d chapters" % demo.chapters.size())
	_check(demo.levels.all(func(d): return demo.demo.has(d.chapter)), "demo data has a level outside the demo")
	var last_main := -1
	for i in demo.levels.size():
		if not demo.levels[i].get("extra", false):
			last_main = i
	_check(demo.next_main(last_main) == -1, "the demo's last painting has a next one")

	Strings.lang = was
	DirAccess.remove_absolute(save_file)
	print("frame: %d failures (demo: %d chapters, %d paintings)" % [_failures, demo.chapters.size(), demo.levels.size()])
	game.queue_free() # free the game (and its music) before quitting, so nothing is left at exit
	await process_frame
	await process_frame
	quit(1 if _failures > 0 else 0)
