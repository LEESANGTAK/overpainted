extends SceneTree
## Local A/B playthrough. Run with flow-test.cmd or --script res://tests/flow_trial.gd -- coat B [check]
const LevelData := preload("res://scripts/game/level_data.gd")
const SaveData := preload("res://scripts/game/save_data.gd")
const Solver := preload("res://scripts/core/solver.gd")

var game: Control
var log_file: FileAccess


func _initialize() -> void:
	_run.call_deferred()


func _fail(message: String) -> void:
	printerr(message)
	quit(1)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var repo := ProjectSettings.globalize_path("res://project.godot").get_base_dir().get_base_dir()
	var trials = JSON.parse_string(FileAccess.get_file_as_string(repo.path_join("levels/flow/trials.json")))
	if not trials is Dictionary or args.size() < 2 or not trials.has(args[0]) or args[1] not in ["A", "B"]:
		_fail("Expected (coat|palette) (A|B) [check]")
		return
	var chapter := args[0]
	var trial := chapter + "-" + args[1]
	var checking := args.has("check")
	var data := LevelData.new()
	var frozen = JSON.parse_string(FileAccess.get_file_as_string(repo.path_join("levels/flow/67-v1.json")))
	if not frozen is Dictionary or frozen != JSON.parse_string(FileAccess.get_file_as_string(LevelData.PATH)):
		_fail("The game data differs from 67-v1. Check the trial order before playing.")
		return
	var pair: Array = trials[chapter]
	var a := data.index_of(pair[0])
	var b := data.index_of(pair[1])
	if a < 0 or b < 0 or data.levels[a].chapter != chapter or data.levels[b].chapter != chapter:
		_fail("Invalid trial pair")
		return
	if args[1] == "B":
		var first: Dictionary = data.levels[a]
		data.levels[a] = data.levels[b]
		data.levels[b] = first
	var route := data.levels.filter(func(l): return l.chapter == chapter and not l.get("extra", false))
	var run_id := "flow-" + trial + "-" + str(Time.get_unix_time_from_system())
	SaveData.path_override = "user://" + run_id + ".json"
	game = load("res://scenes/main.tscn").instantiate()
	game.data = data
	root.add_child(game)
	game.menu._intro.finish()
	if not checking:
		var folder := repo.path_join("playtests")
		DirAccess.make_dir_recursive_absolute(folder)
		log_file = FileAccess.open(folder.path_join(run_id + ".jsonl"), FileAccess.WRITE)
		if log_file == null:
			_fail("Cannot create trial log in playtests")
			return
		_record("session_start", {"trial": trial, "order": route.map(func(l): return l.id)})
		game.play.logged.connect(_record)
		root.focus_exited.connect(func(): _record("away", {}))
		root.focus_entered.connect(func(): _record("back", {}))
	game.open_level(data.index_of(route[0].id))
	DisplayServer.window_set_title("Where Lights Meet · " + trial)
	if checking:
		await _check_route(route)


func _record(kind: String, details: Dictionary) -> void:
	var event := details.duplicate()
	event.merge({"type": kind, "t": Time.get_ticks_msec(), "lvl": game.play.def.get("id")})
	log_file.store_line(JSON.stringify(event))
	log_file.flush()


func _check_route(route: Array) -> void:
	var play: Control = game.play
	play.view.pace = 0.05
	play.advance_seconds = 0.1
	for level in route:
		if play.def.id != level.id or not play.visible:
			_fail("Expected " + level.id)
			return
		print(play.data.label_of(play.def), " ", level.id)
		for move in Solver.analyze(play.board).solution:
			if move.get("palette", false):
				play.arm_tool("palette")
			await play._on_cell_pressed(move.cell)
		if not play.won:
			_fail("Could not solve " + level.id)
			return
		for frame in 600:
			if play.def.id != level.id or game.select.visible:
				break
			await process_frame
	if not game.select.visible:
		_fail("Missing chapter reward")
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.path_override))
	quit()
