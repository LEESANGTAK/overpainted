extends SceneTree
## Screenshots of levels (or the gallery list) for visual inspection.
##   godot --path godot --script res://tests/shots.gd -- out=<folder> [menu] [options] [list] <level id> [strike:<level id>] ...
## strike:<id> opens the level, strikes its first good cell, and shoots the beam a quarter second in.

const SaveData := preload("res://scripts/game/save_data.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ""
	var items := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		else:
			items.append(a)
	SaveData.path_override = "user://test_save.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.path_override))
	var game: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	var play: Control = game.play
	await process_frame
	for item in items:
		if item == "menu" or item == "options":
			game.show_menu()
			if item == "options":
				game.menu.open_options()
			await create_timer(0.7).timeout # the stones fade in
			root.get_texture().get_image().save_png(out.path_join(item + ".png"))
			game.menu.close_options()
			continue
		if item == "list":
			game.save.record("t-row", 1)
			game.save.record("p-02", 4)
			game.show_list()
			await process_frame
			await process_frame
			root.get_texture().get_image().save_png(out.path_join("list.png"))
			continue
		if item.begins_with("armed:"): # a level with a tool, the tool armed
			var aid: String = item.substr(6)
			game.open_level(play.data.index_of(aid))
			await create_timer(0.6).timeout
			play.arm_tool("tape" if play.board.tape > 0 else "palette")
			await create_timer(0.2).timeout
			root.get_texture().get_image().save_png(out.path_join("armed-" + aid + ".png"))
			continue
		if item.begins_with("card:"): # play a level to the end and shoot its result card
			var cid: String = item.substr(5)
			play.auto_advance = false
			play.reveal_seconds = 0.0
			play.view.pace = 0.15
			game.open_level(play.data.index_of(cid))
			await create_timer(0.6).timeout
			for step in preload("res://scripts/core/solver.gd").analyze(play.board, play.hp).solution:
				play._on_cell_pressed(int(step.cell))
				while play.busy:
					await process_frame
			await create_timer(1.0).timeout
			root.get_texture().get_image().save_png(out.path_join("card-" + cid + ".png"))
			continue
		if item.begins_with("strike:"):
			var id: String = item.substr(7)
			for i in play.data.levels.size():
				if play.data.levels[i].id == id:
					game.open_level(i)
					await create_timer(0.6).timeout # the wipe between boards
					var first: Dictionary = preload("res://scripts/core/solver.gd").analyze(play.board, play.hp).solution[0]
					play._on_cell_pressed(int(first.cell))
					await create_timer(0.25).timeout
					root.get_texture().get_image().save_png(out.path_join("strike-" + id + ".png"))
					break
			continue
		for i in play.data.levels.size():
			if play.data.levels[i].id == item:
				game.open_level(i)
				await create_timer(0.6).timeout # the wipe between boards
				root.get_texture().get_image().save_png(out.path_join(item + ".png"))
				break
	quit()
