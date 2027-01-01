extends SceneTree
## Screenshots of levels (or the gallery list) for visual inspection.
##   godot --path godot --script res://tests/shots.gd -- out=<folder> [menu] [options] [list] <level id> [strike:<level id>] [lost:<level id>] [en] [clear:<level id>] ...
## With --demo: the demo's chapters only, and the item demo-end (the demo cleared: its last screen, and the map before it).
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
		elif a != "--demo":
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
			# two boards cleared since the list was last seen: they are freed on screen, one after the other
			game.save.record("t-row", 1)
			game.save.record("p-02", 4)
			game.show_list()
			await create_timer(0.15).timeout
			root.get_texture().get_image().save_png(out.path_join("list-strike.png"))
			await create_timer(2.5).timeout
			root.get_texture().get_image().save_png(out.path_join("list.png"))
			continue
		if item == "demo-end":
			for d in game.data.levels:
				game.save.record(d.id, int(d.get("par", 1)))
			game.show_list(game.data.levels.size() - 1)
			game.select.celebrate()
			while game.select._ceremony:
				await process_frame
			await create_timer(0.5).timeout
			root.get_texture().get_image().save_png(out.path_join("demo-map.png"))
			game.show_end()
			var t := 0.0
			for at in [0.8, 2.3, 6.0]:
				await create_timer(at - t).timeout
				t = at
				root.get_texture().get_image().save_png(out.path_join("demo-end-%s%.1f.png" % [preload("res://scripts/ui/strings.gd").lang, at]))
			continue
		if item.begins_with("end:"): # every main board of chapter n (1-based) cleared: its constellation forms
			var n := int(item.substr(4)) - 1
			var ch: Dictionary = game.data.chapters[n]
			for d in game.data.mains_of(ch):
				game.save.record(d.id, int(d.get("par", 1)))
			game.show_list()
			game.select.refresh(game.data.index_of(game.data.mains_of(ch)[0].id))
			var waited := 0.0
			for at in [[1.4, "a"], [6.0, "b"], [12.0, "c"], [20.0, "d"]]:
				await create_timer(at[0] - waited).timeout
				waited = at[0]
				root.get_texture().get_image().save_png(out.path_join("end%d-%s.png" % [n + 1, at[1]]))
			continue
		if item.begins_with("region:"): # the list on chapter n (1-based), as it is
			var n := int(item.substr(7)) - 1
			game.show_list()
			game.select.refresh(game.data.index_of(game.data.mains_of(game.data.chapters[n])[0].id))
			await create_timer(0.8).timeout
			root.get_texture().get_image().save_png(out.path_join("region%d.png" % (n + 1)))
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
		if item.begins_with("clear:"): # play a level through; a shot every 0.15 s from the last strike on, and the sound (clear-<id>.wav)
			var kid: String = item.substr(6)
			play.auto_advance = false
			play.reveal_seconds = 9.0
			game.open_level(play.data.index_of(kid))
			await create_timer(0.8).timeout
			var rec := AudioEffectCapture.new()
			rec.buffer_length = 80.0
			AudioServer.add_bus_effect(0, rec)
			var sol: Array = preload("res://scripts/core/solver.gd").analyze(play.board, play.hp).solution
			for i in sol.size():
				play._on_cell_pressed(int(sol[i].cell))
				if i < sol.size() - 1:
					await create_timer(1.0).timeout
			var t0 := Time.get_ticks_msec()
			for i in 20:
				while Time.get_ticks_msec() - t0 < 150 * (i + 1):
					await process_frame
				root.get_texture().get_image().save_png(out.path_join("clear-%s-%02d.png" % [kid, i]))
			var pcm := PackedByteArray()
			# on a surround device every channel pair adds its own 512-frame block: keep the front pair's
			var pairs := AudioServer.get_speaker_mode() + 1
			var all := rec.get_buffer(rec.get_frames_available())
			var loud := []
			loud.resize(pairs)
			loud.fill(0.0)
			for i in all.size():
				loud[(i / 512) % pairs] += all[i].length_squared()
			var front: int = loud.find(loud.max())
			for i in all.size():
				if (i / 512) % pairs != front:
					continue
				var v := all[i]
				pcm.append_array([0, 0])
				pcm.encode_s16(pcm.size() - 2, int(clampf((v.x + v.y) * 0.5, -1.0, 1.0) * 32767.0))
			var wav := AudioStreamWAV.new()
			wav.format = AudioStreamWAV.FORMAT_16_BITS
			wav.mix_rate = int(AudioServer.get_mix_rate())
			wav.data = pcm
			wav.save_to_wav(out.path_join("clear-%s.wav" % kid))
			AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
			continue
		if item == "en": # what follows is in English
			preload("res://scripts/ui/strings.gd").lang = "en"
			play.apply_language()
			continue
		if item.begins_with("lost:"): # play a level badly until the card over the lost board, then close it
			var lid: String = item.substr(5)
			game.open_level(play.data.index_of(lid))
			await create_timer(0.6).timeout
			var S := preload("res://scripts/core/solver.gd")
			var R := preload("res://scripts/core/rules.gd")
			while not play.turned:
				var moves: Array = R.list_moves(play.board, play.hp)
				if moves.is_empty():
					break
				var pick: int = moves[0].cell
				for m in moves:
					if not S.analyze(play.board, R.apply_hits(play.hp, m.hits)).solvable:
						pick = m.cell
						break
				play._on_cell_pressed(pick)
				await create_timer(0.3).timeout
			await create_timer(1.6).timeout
			root.get_texture().get_image().save_png(out.path_join("lost-" + lid + ".png"))
			play._dismiss_notice()
			await create_timer(0.3).timeout
			root.get_texture().get_image().save_png(out.path_join("lost-" + lid + "-closed.png"))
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
