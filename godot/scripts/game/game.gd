extends Control
## The game's root (scenes/main.tscn): loads the save and the levels, and moves between the title menu,
## the list of boards and the play screen. A build exported with the "demo" feature tag (see
## export_presets.cfg) holds only the demo chapters.

const LevelData := preload("res://scripts/game/level_data.gd")
const SaveData := preload("res://scripts/game/save_data.gd")
const Play := preload("res://scripts/game/play.gd")
const LevelSelect := preload("res://scripts/game/level_select.gd")
const DemoEnd := preload("res://scripts/game/demo_end.gd")
const MainMenu := preload("res://scripts/game/main_menu.gd")
const Strings := preload("res://scripts/ui/strings.gd")
const Music := preload("res://scripts/audio/music.gd")
const Playlog := preload("res://scripts/net/playlog.gd")
const Welcome := preload("res://scripts/game/welcome.gd")
const Sfx := preload("res://scripts/audio/sfx.gd")
const UiTheme := preload("res://scripts/ui/theme.gd")

## Run as the demo build from the editor or a test: godot --path godot -- --demo
static var as_demo := "--demo" in OS.get_cmdline_user_args()

var data: LevelData
var save: SaveData
var play: Play
var select: LevelSelect
var menu: MainMenu
var end: DemoEnd      ## the demo's last screen, while it is open
var music: Music
var sfx: Sfx
var playlog: Playlog
var _pad_logged := false
var _fade: ColorRect
var _fade_tween: Tween
var _ready_done := false

## Web on a phone: the 1280x800 layout shrunk to fit a phone screen came out a third of its size. The
## content is scaled up so one design pixel is never under this many CSS pixels (desktop browsers and
## builds are big enough already). The containers then lay out in the smaller logical space.
const MIN_CSS_PER_PX := 0.8


func _ready() -> void:
	theme = UiTheme.build()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if OS.has_feature("web"):
		_fit_small_screen()
		get_tree().root.size_changed.connect(_fit_small_screen)
	save = SaveData.new()
	save.load_file()
	Strings.lang = save.lang if save.lang in ["ko", "en"] else Strings.system_lang()
	DisplayServer.window_set_title(Strings.t("title"))
	data = LevelData.new(OS.has_feature("demo") or as_demo)

	playlog = Playlog.new()
	add_child(playlog)
	playlog.start(OS.has_feature("playtest"))
	music = Music.new()
	add_child(music)
	music.set_muted(not save.sound)
	sfx = Sfx.new()
	add_child(sfx)
	sfx.set_muted(not save.sound)
	play = Play.new()
	add_child(play)
	select = LevelSelect.new()
	add_child(select)
	menu = MainMenu.new()
	add_child(menu)
	_fade = ColorRect.new()
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color("#090c14") # the night, between screens
	_fade.visible = false
	add_child(_fade)
	if data.error != "":
		push_error(data.error)
		return
	play.setup(data, save)
	select.setup(data, save)
	menu.setup(save, data)
	play.back_requested.connect(show_list)
	play.region_reward.connect(func(i: int, completed: bool):
		show_list(i)
		if completed:
			select.celebrate())
	play.title_requested.connect(show_menu)
	play.settings_changed.connect(_on_settings_changed)
	play.level_opened.connect(_show_play)
	select.level_chosen.connect(open_level)
	select.back_requested.connect(show_menu)
	select.end_requested.connect(show_end)
	select.region_shown.connect(func(r: int): if select.visible: music.set_region(r))
	menu.play_requested.connect(_play_from_menu)
	menu.settings_changed.connect(_on_settings_changed)
	menu.sound.connect(sfx.play)
	select.sound.connect(sfx.play)
	play.sound.connect(sfx.play)
	play.logged.connect(_on_logged)
	select.rec_on = playlog.enabled
	menu.rec_on = playlog.enabled
	Input.joy_connection_changed.connect(func(device, connected):
		if connected and not _pad_logged:
			_pad_logged = true
			playlog.add("pad", {"id": Input.get_joy_name(device)}))
	play.sound_toggled.connect(func():
		save.sound = not save.sound
		_on_settings_changed())
	show_menu()
	menu.begin_intro()
	_ready_done = true
	if playlog.enabled:
		_start_session()


## Playtest builds: the anonymous id, the tester's name (asked once), and the session's first event.
func _start_session() -> void:
	if save.browser == "":
		save.browser = Playlog.new_browser_id()
		save.save_file()
	var from_link := ""
	if OS.has_feature("web"):
		var t = JavaScriptBridge.eval("new URLSearchParams(location.search).get('t') || ''", true)
		from_link = String(t).left(40) if t != null else ""
		# ?own=1 marks this browser as the developer's own, for good (?own=0 takes it back)
		var o = JavaScriptBridge.eval("new URLSearchParams(location.search).get('own') || ''", true)
		if String(o) in ["0", "1"] and save.own != (String(o) == "1"):
			save.own = String(o) == "1"
			save.save_file()
			menu.refresh()
			select.refresh(-2)
	if from_link != "":
		save.tester = from_link
		save.save_file()
	var size := get_viewport().get_visible_rect().size
	playlog.add("session_start", {
		"w": int(size.x), "h": int(size.y), "tester": save.tester if save.tester != "" else null,
		"browser": save.browser, "own": save.own, "lang": Strings.lang, "hosted": true, "engine": "godot",
		"platform": OS.get_name(), "version": ProjectSettings.get_setting("application/config/version", ""),
	})
	if save.welcomed and save.tester != "":
		return
	menu.after_intro(_welcome) # (its HTML name field lies over the canvas: it would float on the title scene)


func _welcome() -> void:
	var w := Welcome.new()
	add_child(w)
	w.open(save.tester)
	playlog.add("welcome_shown")
	w.done.connect(func(name: String):
		save.tester = name
		save.welcomed = true
		save.save_file()
		playlog.add("tester", {"tester": name})
		w.queue_free()
		menu.refresh()
		select.refresh(-1))


func _fit_small_screen() -> void:
	var css := Vector2(float(JavaScriptBridge.eval("window.innerWidth", true)), float(JavaScriptBridge.eval("window.innerHeight", true)))
	if css.x <= 0 or css.y <= 0:
		return
	var base := minf(css.x / 1280.0, css.y / 800.0)
	var factor := snappedf(maxf(1.0, MIN_CSS_PER_PX / base), 0.01)
	if not is_equal_approx(get_window().content_scale_factor, factor):
		get_window().content_scale_factor = factor


func _on_logged(type: String, event: Dictionary) -> void:
	playlog.level_id = play.def.get("id") if play.index >= 0 else null
	playlog.add(type, event)


## Play on the title goes straight to the first board not yet cleared (playtest 2026-12-10: a wall of every
## board was a choice a new player could not make). Once every board is cleared, the list.
func _play_from_menu() -> void:
	for i in data.levels.size():
		var d: Dictionary = data.levels[i]
		if not d.get("extra", false) and not save.cleared(String(d.id)):
			open_level(i)
			return
	sfx.play("tick")
	show_list()


func open_level(i: int) -> void:
	sfx.play("tick")
	play.load_level(i) # (emits level_opened -> _show_play)


func _flash_transition(dur := 0.28) -> void:
	if not _ready_done or _fade == null or DisplayServer.get_name() == "headless":
		return
	if _fade_tween:
		_fade_tween.kill()
	_fade.modulate.a = 0.88
	_fade.visible = true
	_fade_tween = create_tween()
	_fade_tween.tween_property(_fade, "modulate:a", 0.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_fade_tween.finished.connect(func(): _fade.visible = false)


func _show_play() -> void:
	select.hide()
	menu.hide()
	play.show()
	music.set_region(data.chapters.find(data.chapter_of(data.levels[play.index])))
	_flash_transition(0.28)


func show_menu() -> void:
	_close_end()
	play.leave()
	play.hide()
	select.hide()
	menu.refresh()
	menu.show()
	menu.arrive()
	music.set_region(0)
	menu.focus()
	_flash_transition(0.28)


## The demo's last screen, over the map it was reached from.
func show_end() -> void:
	_close_end()
	select.hide()
	end = DemoEnd.new()
	end.sound.connect(sfx.play)
	end.logged.connect(playlog.add)
	end.title_requested.connect(show_menu)
	end.map_requested.connect(func(): show_list(data.index_of(data.mains_of(data.chapters[-1])[-1].id)))
	add_child(end)
	move_child(end, _fade.get_index())
	end.setup(data.rest)
	playlog.add("demo_end", {})
	_flash_transition(0.6)


func _close_end() -> void:
	if end:
		end.queue_free()
		end.hide()
		end.set_process_input(false)
		end = null


func show_list(focus_index := -1) -> void:
	_close_end()
	play.leave()
	play.hide()
	menu.hide()
	select.show()
	select.refresh(play.index if focus_index < 0 else focus_index)
	music.set_region(select._region)
	_flash_transition(0.28)


func _on_settings_changed() -> void:
	DisplayServer.window_set_title(Strings.t("title"))
	save.save_file()
	music.set_muted(not save.sound)
	sfx.set_muted(not save.sound)
	play.apply_language()
	menu.refresh()
	select.refresh(-1 if select.visible else -2)
	if menu.visible:
		menu.focus()
