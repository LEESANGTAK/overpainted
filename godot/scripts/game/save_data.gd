extends RefCounted
## What the game remembers between visits: the best strike count per level, and the settings.
## A JSON file in user:// (on Windows %APPDATA%/Godot/app_userdata/Where Lights Meet/). Tests point
## `path_override` at a throwaway file so they never touch a player's save.

const VERSION := 1
const DEFAULT_PATH := "user://save.json"

static var path_override := ""

var pending_grove: Array = [] ## chapters whose ending has not been seen yet (level_select.gd)
var best := {}         ## level id -> fewest strikes it was restored in
var lang := ""         ## "ko" or "en"; "" = follow the system language on first start
var sight := false     ## preview the lines of sight under the pointer / cursor. Off by default (designer,
                       ## 2026-12-02: the guide lines do not fit the mood; the spreading solvent teaches the rule).
                       ## Stored as "sight_preview": the old "sight" key (default on) is ignored, so everyone starts with it off.
var sound := true
var tester := ""       ## playtest builds: the name the tester typed
var browser := ""      ## playtest builds: an anonymous id for this install
var welcomed := false  ## playtest builds: the welcome card was answered
var own := false       ## playtest builds: the developer's own install (opened once with ?own=1), kept apart from testers


func path() -> String:
	return path_override if path_override != "" else DEFAULT_PATH


func load_file() -> void:
	var source := path()
	# Continue desktop saves from before the rename. Never modify the old folder,
	# or import progress into tests, isolated review builds or a reset save.
	var desktop := OS.get_name() in ["Windows", "Linux", "macOS"]
	if desktop and path_override == "" and not FileAccess.file_exists(source) \
			and ProjectSettings.get_setting("application/config/name") == "Where Lights Meet":
		source = OS.get_user_data_dir().get_base_dir().path_join("The Overpainted/save.json")
	var text := FileAccess.get_file_as_string(source)
	if text.is_empty():
		return
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("Unreadable save file %s; starting fresh" % source)
		return
	for id in data.get("best", {}):
		best[id] = int(data.best[id])
	if data.get("pending_grove") is Array:
		pending_grove = data.pending_grove
	var settings: Dictionary = data.get("settings", {})
	lang = String(settings.get("lang", ""))
	sight = bool(settings.get("sight_preview", false))
	sound = bool(settings.get("sound", true))
	var who: Dictionary = data.get("tester", {})
	tester = String(who.get("name", ""))
	browser = String(who.get("browser", ""))
	welcomed = bool(who.get("welcomed", false))
	own = bool(who.get("own", false))


func save_file() -> void:
	var f := FileAccess.open(path(), FileAccess.WRITE)
	if f == null:
		push_error("Cannot write %s (%s)" % [path(), error_string(FileAccess.get_open_error())])
		return
	f.store_string(JSON.stringify({
		"version": VERSION,
		"best": best,
		"pending_grove": pending_grove,
		"settings": {"lang": lang, "sight_preview": sight, "sound": sound},
		"tester": {"name": tester, "browser": browser, "welcomed": welcomed, "own": own},
	}, "  "))


## Record a clear; true if it is the level's first clear or a better one.
func record(id: String, strikes: int) -> bool:
	if best.has(id) and best[id] <= strikes:
		return false
	best[id] = strikes
	save_file()
	return true


func cleared(id: String) -> bool:
	return best.has(id)
