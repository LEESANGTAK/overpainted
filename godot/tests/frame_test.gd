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
		await play._on_cell_pressed(m.cell)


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
	await _button(JOY_BUTTON_A)
	await _frames()
	_check(play.visible and play.index == 0 and not game.select.visible, "A on Play did not open the first board")

	# restore it: the best is saved, Menu goes back to the list, which marks it restored
	await _solve(play)
	_check(play.won, "first painting not restored")
	_check(game.save.best.get(play.def.id) == play.history.size(), "best not recorded")
	var on_disk = JSON.parse_string(FileAccess.get_file_as_string(SaveData.path_override))
	_check(on_disk != null and int(on_disk.best.get(play.def.id, -1)) == play.history.size(), "best not written to the save file")
	# Menu opens the pause menu over the board (Menu again closes it); View goes straight to the list
	await _button(JOY_BUTTON_START)
	_check(play.visible and play._pause.visible, "Menu did not open the pause menu")
	await _button(JOY_BUTTON_START)
	_check(play.visible and not play._pause.visible, "Menu again did not close the pause menu")
	await _button(JOY_BUTTON_BACK)
	_check(game.select.visible and not play.visible, "View did not go back to the list")
	var first_button: Button = game.select._buttons[0]
	_check(first_button.text.contains(Strings.t("cleared")), "the list does not mark it restored: %s" % first_button.text)

	# the wall of sample boards: the wheel over a tile moves it sideways, and the D-pad crosses from one
	# chapter's board to the next
	var sel: Control = game.select
	var scroll: ScrollContainer = sel._scroll
	await _frames(3)
	var before := scroll.scroll_horizontal
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = root.get_final_transform() * (first_button.get_global_rect().get_center())
	wheel.global_position = wheel.position
	Input.parse_input_event(wheel)
	Input.flush_buffered_events()
	await _frames()
	_check(scroll.scroll_horizontal > before, "the wheel over a tile did not move the wall sideways (%d)" % scroll.scroll_horizontal)
	scroll.scroll_horizontal = 0
	var ch0: Dictionary = game.data.chapters[0]
	var last_of_row := -1
	for i in game.data.levels.size():
		if game.data.levels[i].chapter == ch0.id and sel._buttons[i].get_index() == sel._buttons[i].get_parent().columns - 1:
			last_of_row = i # the last tile of the first row
	sel._buttons[last_of_row].grab_focus()
	await _frames()
	await _button(JOY_BUTTON_DPAD_RIGHT)
	var owner: Control = root.gui_get_focus_owner()
	var landed = sel._buttons.find_key(owner)
	_check(landed != null and game.data.levels[landed].chapter == game.data.chapters[1].id,
		"the D-pad did not cross to the next chapter's board (%s)" % str(landed))
	_check(scroll.scroll_horizontal > 0 or owner.get_global_rect().end.x <= scroll.get_global_rect().end.x, "the wall did not follow the focus")
	# drag anywhere: a press on a tile that moves slides the wall and opens nothing; a flick glides on;
	# a tap still opens the level
	sel.refresh(0)
	await _frames(3)
	scroll.scroll_horizontal = 0
	var tile: Button = sel._buttons[1]
	var at := tile.get_global_rect().get_center()
	await _mouse_button(at, true)
	for k in 6:
		await _mouse_motion(at - Vector2(40.0 * (k + 1), 0), Vector2(-40, 0))
	var dragged := scroll.scroll_horizontal
	# (the list is laid out in art pixels: 240 px of finger is 240 / scale of them)
	_check(dragged * sel._stage.art_scale() >= 200, "dragging the wall did not slide it (%d)" % dragged)
	await _mouse_button(at - Vector2(240, 0), false)
	await _frames(10)
	_check(not play.visible, "the tile under a drag opened its level")
	_check(scroll.scroll_horizontal > dragged, "a flick did not glide on (%d after %d)" % [scroll.scroll_horizontal, dragged])
	await create_timer(1.5).timeout
	var resting := scroll.scroll_horizontal
	await _frames(5)
	_check(scroll.scroll_horizontal == resting, "the glide never stopped")
	scroll.scroll_horizontal = 0
	await _frames(3)
	at = sel._buttons[0].get_global_rect().get_center()
	await _mouse_button(at, true)
	await _mouse_button(at, false)
	await _frames()
	_check(play.visible and play.index == 0, "a tap on a tile did not open its level")
	game.show_list()
	sel.refresh(0)
	await _frames()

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

	# the chapter-done line: restore every main painting of chapter 1, the last one through play
	var ch: Dictionary = data.chapters[0]
	var mains: Array = data.mains_of(ch)
	for d in mains.slice(0, mains.size() - 1):
		game.save.record(d.id, int(d.par))
	game.open_level(data.index_of(mains[-1].id))
	await _solve(play)
	_check(play._ov_chapter.visible, "no chapter-done line after the chapter's last painting")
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
	play.auto_advance = false

	# settings (in the menu's options): language and sight preview, kept across a restart
	game.show_menu()
	game.menu.open_options()
	var was: String = Strings.lang
	game.menu._lang.pressed.emit()
	_check(Strings.lang != was, "the language button did not switch")
	_check(play._undo.tooltip_text == Strings.t("undo"), "the play screen kept the old language")
	_check(not game.save.sight and not play.view.show_sight, "sight preview is on by default")
	game.menu._sight.toggled.emit(true)
	await _start_game()
	_check(Strings.lang != was, "the language was not kept across a restart")
	_check(game.save.sight, "sight preview on was not kept")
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
