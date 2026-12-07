extends SceneTree
## Screenshots of levels (or the gallery list) for visual inspection.
##   godot --path godot --script res://tests/shots.gd -- out=<folder> [menu] [options] [list] <level id> ...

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
			for f in 3:
				await process_frame
			root.get_texture().get_image().save_png(out.path_join(item + ".png"))
			game.menu.close_options()
			continue
		if item == "list":
			game.save.record("p-01", 2)
			game.save.record("p-02", 4)
			game.show_list()
			await process_frame
			await process_frame
			root.get_texture().get_image().save_png(out.path_join("list.png"))
			continue
		for i in play.data.levels.size():
			if play.data.levels[i].id == item:
				game.open_level(i)
				await process_frame
				await process_frame
				root.get_texture().get_image().save_png(out.path_join(item + ".png"))
				break
	quit()
