extends SceneTree
## Renders the mockups to img/<variant>-<board>.png, one picture pixel per art pixel.
##   godot --headless --path godot --script <this file, absolute> -- <this folder, absolute>
const Rules := preload("res://scripts/core/rules.gd")
const KINDS := { # every kind of stone at once: plain, two coats, mixed, another colour beneath
	"id": "kinds", "rows": ["ABCD", "abcd", "AABC", "abcd"],
	"mix": ["....", "....", "BCCD", "...."], "under": ["....", "....", "....", "BCDA"], "par": 1}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/flow-v2.json"))
	var defs := [KINDS]
	for l in data.levels:
		if l.id in ["p-order", "p-turn", "p-redshare"]:
			defs.append(l)
	for v in ["", "mark", "shape", "grain"]:
		var view = load(dir + "/stones.gd").new()
		view.variant = v
		root.add_child(view)
		view.size = Vector2(1280, 800)
		view.set_process(false)
		for d in defs:
			seed(7)
			var b := Rules.parse_level(d)
			view.show_state(b, b.init_hp)
			view._wipe_t0 = -10.0
			view._render(3.0, 0.0)
			view._img.save_png("%s/img/%s-%s.png" % [dir, v if v != "" else "now", d.id])
		view.queue_free()
	quit()
