extends Control
## The list of boards (2026-12-16, mockups/soulselect/b.html, the designer's pick): the shaman frees good
## spirits from soulstones. Each chapter is a region, one screen of it, its boards' soulstones scattered
## over the ground in play order, left to right. The region starts in the dark; every freed spirit stays,
## drifting by its broken stone and lighting the ground round it, and the dark lifts a little with each
## one. With every main board of the chapter cleared the region's guardian appears in the sky; the spirits
## rise to it one by one and, as it dissolves, become the stars of its constellation, which stays there.
## Winged charms mark optional side paths.
##
## A board cleared since the list was last on screen is freed here, in front of the player: the lightning
## strikes its stone, the stone breaks and the spirit comes out (then the constellation, if that was the
## last one). Wordless but for the board's number at the bottom, as before.
##
## Moving: the D-pad, arrows and stick go to the stone that lies that way on the screen; off the left or
## right side to the region next door. LB / RB (Page Up / Down), the wheel and a sideways swipe change the
## region; the small diamonds along the top are the regions (gold round this one, its colour when done).
## A, Enter, a click or a tap opens the board.

signal level_chosen(index: int)
signal region_shown(r: int)
signal back_requested   ## to the title menu (the ◀ button, Esc / Menu)
signal end_requested    ## the demo is over: its last screen (demo_end.gd)
signal sound(name: String, pitch: float)

const Strings := preload("res://scripts/ui/strings.gd")
const LevelData := preload("res://scripts/game/level_data.gd")
const Kit := preload("res://scripts/ui/pixel_kit.gd")
const PixelStage := preload("res://scripts/ui/pixel_stage.gd")
const Controls := preload("res://scripts/input/controls.gd")
const Art := preload("res://scripts/game/region_art.gd")
const SkySpirit := preload("res://scripts/game/sky_spirit.gd")
const StagSpirit := preload("res://scripts/game/stag_spirit.gd")
const DARK_SHADER := preload("res://scripts/game/select_dark.gdshader")

const FW := 256
const FH := 160
const SWIPE := 28.0      ## art pixels sideways a press must move to change the region (less is a tap)
const LEAVE0 := 0.7      ## the ending: the first spirit leaves for the sky this long after it starts...
const LEAVE_TO_GUARDIAN := 1.4 ## (where a guardian appears first: once it has taken shape)
const LEAVE_WITHIN := 1.4 ## (and there all have left within this time, so it is still there to meet them)
const LEAVE_EVERY := 0.32  ## ...the next ones this much later each...
const FLY := 1.4         ## ...and each one takes this long to get there
const GUARDIAN_AT := 0.9   ## the guardians' own clock (they show from 1.08, dissolve from 2.8, end at 4.1): where
const GUARDIAN_PACE := 0.75 ## it stands when the ending starts, and how fast it runs, so they dissolve as the spirits land
const MAX_LIGHTS := 24
const BOLT_CORE := Color("#f4fbff")
const BOLT_GLOW := Color("#7cc0ff")
const BOLT_DEEP := Color("#3a5fbf")
const GLASS := [Color("#1e2030"), Color("#33374a"), Color("#555b72"), Color("#8a92aa")]

var data: LevelData
var save
var rec_on := false  ## a playtest build that is recording (shows the REC mark)
var pace := 1.0      ## scales the freeing and the ending (tests run them fast)

var _stage: PixelStage
var _scene: Control      ## the region, its stones (under the dark)
var _dark: ColorRect     ## the dark (select_dark.gdshader)
var _top: Control        ## spirits, stars, lightning, the cursor (over the dark)
var _rec: Label
var _onward: Button
var _info: Label
var _side_label: Label
var _back: Button
var _buttons := {}       ## level index -> StoneButton (every board; only this region's are shown)
var _chapter_of := {}    ## level index -> chapter index
var _spots := []         ## per chapter: [{i, parent, main_k, x, y, ph}] in play order
var _region := 0         ## the chapter on screen
var _scenes := {}        ## chapter index -> {tex, mask}
var _seen := {}          ## level id -> true: its spirit is out on screen (else its stone still stands)
var _stars := {}         ## chapter id -> true: its constellation is in the sky
var _end_at := {}        ## chapter index -> when its ending began (absent: long ago)
var _guardians := {}     ## chapter index -> its guardian (made when its ending first needs it)
var _cues := 0           ## the ending's sounds already played: the guardian's, then the constellation's
var _ceremony := false   ## the ending plays before anything is offered (celebrate)
var _focus_index := 0    ## the board refresh() put the focus on
var _born := {}          ## level index -> when its spirit came out here
var _queue: Array[int] = []   ## boards cleared elsewhere, waiting to be freed on screen
var _busy_until := 0.0
var _events := []        ## {at, fn}
var _popped := {}

# effects (art pixels)
var _parts := []
var _bolts := []
var _rises := []
var _flash := 0.0
var _shake := 0.0
var _wipe := 0.0
var _last := 0.0

# input
var _stick := Vector2i.ZERO
var _stick_at := 0.0
var _press := false
var _press_at := Vector2.ZERO
var _swiped := false
var _pressed_region := -1

# art
var _cry := []
var _cw := 11
var _ch := 19
var _sink := 8
var _hole: ImageTexture
var _stump: ImageTexture
var _glows := {}


## One board: an invisible button over its stone (focus, mouse, the pad's A); the screen draws the stone.
class StoneButton extends Button:
	var level := -1
	var cleared := false
	var locked := false
	var info := ""          ## the line at the bottom when this board is in focus

	func _init() -> void:
		custom_minimum_size = Vector2(24, 26)
		size = custom_minimum_size
		focus_mode = Control.FOCUS_ALL
		flat = true
		clip_text = true
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty := StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty)
		add_theme_font_size_override("font_size", 1) # the text is for tests and screen readers only
		for ck in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color", "font_hover_pressed_color"]:
			add_theme_color_override(ck, Color(0, 0, 0, 0))


static func _now() -> float:
	return Time.get_ticks_usec() / 1_000_000.0


static func _dith(x: int, y: int, k: float) -> bool:
	return Art.dith(x, y, k)


func setup(level_data: LevelData, save_data) -> void:
	data = level_data
	save = save_data
	# what is already free when the game starts is simply free: nothing to play
	for d in data.levels:
		if save.cleared(d.id):
			_seen[d.id] = true
	for ch in data.chapters:
		if data.chapter_cleared(ch, save) and not save.pending_grove.has(ch.id): # (pending: its ending was never seen)
			_stars[ch.id] = true
	_build()


## Bring the list up to date (after a clear or a language change) and put focus on `focus_index`
## (-1: the first board not yet cleared; -2: no focus, the list is not on screen).
func refresh(focus_index := -1) -> void:
	_rec.visible = save.tester != "" and rec_on
	_rec.text = Strings.t("rec_own") if save.own else "%s · %s" % [Strings.t("rec"), save.tester]
	_back.tooltip_text = Strings.t("to_menu")
	_side_label.text = Strings.t("side_path")
	_info.text = ""
	for i in _buttons:
		_update_button(_buttons[i])
	# progress erased in the options: those stones stand again, and their ending can play again
	for d in data.levels:
		if not save.cleared(d.id):
			_seen.erase(d.id)
	for r in data.chapters.size():
		if not data.chapter_cleared(data.chapters[r], save):
			_stars.erase(data.chapters[r].id)
			_end_at.erase(r)
	if focus_index == -2:
		return # (not on screen)
	var target: int = focus_index if _buttons.has(focus_index) else _first_open()
	_show_region(_chapter_of.get(target, 0), false)
	_focus_index = target
	_focus_later.call_deferred(_buttons.get(target))


## The region on screen was just completed: its ending plays with nothing else asking for attention, then
## the way on is offered. A press during it goes straight to the finished constellation.
func celebrate() -> void:
	_ceremony = true
	get_viewport().gui_release_focus()


func _skip_ending() -> void:
	if _ending(_region, _now()) < 0.0:
		return # (the last stone is still breaking)
	_end_at[_region] = _now() - _ending_length(_region) * pace
	if _cues < 2:
		sound.emit("s_clear", 1.0)
	_cues = 2
	for s in _spots[_region]:
		_popped[_pop_key(s)] = true
	_finish_ceremony()


## Keep the new constellation on screen until the player chooses to leave.
func _finish_ceremony() -> void:
	_ceremony = false
	if _region + 1 < data.chapters.size() or data.demo_over(save):
		_offer_next_region()
	else:
		_focus_later.call_deferred(_buttons[_focus_index])


func _offer_next_region() -> void:
	_info.hide()
	_onward.text = Strings.t("onward_end" if data.demo_over(save) else "onward") + " >"
	_onward.show()
	_focus_later.call_deferred(_onward)


func _first_open() -> int:
	for i in data.levels.size():
		if not data.levels[i].get("extra", false) and not save.cleared(data.levels[i].id):
			return i
	return 0


func _focus_later(b: Button) -> void:
	if not _ceremony and is_instance_valid(b) and b.is_inside_tree() and b.visible:
		b.grab_focus()


func _update_button(b: StoneButton) -> void:
	var def: Dictionary = data.levels[b.level]
	b.locked = data.is_locked(def, save)
	b.cleared = save.cleared(def.id)
	var title := data.label_of(def)
	var meta := ""
	if b.locked:
		meta = Strings.t("locked")
		var parent := data.index_of(String(def.get("parent", "")))
		if parent >= 0:
			meta = Strings.t("unlock_hint", {"name": data.label_of(data.levels[parent])})
	elif b.cleared:
		meta = Strings.t("cleared")
	elif def.get("extra", false):
		meta = Strings.t("optional")
	b.text = "%s\n%s" % [title, meta]
	b.info = title if meta == "" else "%s · %s" % [title, meta]
	b.tooltip_text = b.info
	b.disabled = b.locked


## Show chapter r's region (with the dither wipe when moving from one to the next), and queue the boards
## cleared there since it was last on screen to be freed in front of the player.
func _show_region(r: int, wipe := true) -> void:
	r = clampi(r, 0, data.chapters.size() - 1)
	if r != _region and wipe:
		_wipe = 1.0
		sound.emit("tick", 1.0)
	_region = r
	region_shown.emit(r)
	_ceremony = false
	_onward.hide()
	_info.show()
	_side_label.hide()
	var branch_x := []
	for i in _buttons:
		_buttons[i].visible = _chapter_of[i] == r
	_queue.clear()
	for s in _spots[r]:
		if s.main_k < 0:
			branch_x.append(s.x)
		var id: String = data.levels[s.i].id
		if save.cleared(id) and not _seen.has(id):
			_queue.append(s.i)
	if not branch_x.is_empty():
		_side_label.position = Vector2((branch_x.min() + branch_x.max()) / 2 - 35, 37)
		_side_label.show()


func _go(r: int, from_side := 0) -> void:
	if r == data.chapters.size() and data.demo_over(save): # past the demo's last region
		_press = false
		end_requested.emit()
		return
	if r < 0 or r >= data.chapters.size() or r == _region:
		return
	_show_region(r)
	# come in at the near side: the left-most stone going right, the right-most going left
	var sp: Array = _spots[r].filter(func(t): return t.main_k >= 0)
	var s: Dictionary = sp[0] if from_side >= 0 else sp[sp.size() - 1]
	if from_side == 0:
		for t in sp:
			if not save.cleared(data.levels[t.i].id) and not _buttons[t.i].locked:
				s = t
				break
	_buttons[s.i].grab_focus()


# ---------- building ----------

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load_art()
	_stage = PixelStage.new(false)
	add_child(_stage)
	var f := _stage.frame
	_scene = Control.new()
	_scene.size = Vector2(FW, FH)
	_scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene.draw.connect(_draw_scene)
	f.add_child(_scene)
	_dark = ColorRect.new()
	_dark.size = Vector2(FW, FH)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = DARK_SHADER
	mat.set_shader_parameter("horizon", float(Art.HZ))
	_dark.material = mat
	f.add_child(_dark)
	_top = Control.new()
	_top.size = Vector2(FW, FH)
	_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top.draw.connect(_draw_top)
	f.add_child(_top)

	# the boards: the stones of each chapter scattered over its ground in a loose zig-zag, in play order
	for ci in data.chapters.size():
		var ch: Dictionary = data.chapters[ci]
		var levels := []
		for i in data.levels.size():
			if data.levels[i].chapter == ch.id:
				levels.append(i)
		var n := data.mains_of(ch).size()
		var sp := []
		var by_id := {}
		var mk := 0
		for k in levels.size():
			var def: Dictionary = data.levels[levels[k]]
			var main: bool = not def.get("extra", false)
			var x := roundi(30 + mk * (FW - 60) / maxf(1.0, n - 1.0)) if n > 1 else FW / 2
			var y := roundi(104 + (15 if mk % 2 else -15) + 5 * sin(mk * 0.9 + ci * 2))
			var parent := -1
			if not main:
				var origin: Dictionary = by_id[def.parent]
				parent = origin.i
				x = origin.x + 32 if origin.main_k < 0 else mini(origin.x, 208)
				y = 66
			elif levels.size() > n:
				y = maxi(y, 98)
			sp.append({"i": levels[k], "parent": parent, "main_k": mk if main else -1, "x": x, "y": y, "ph": fmod(levels[k] * 2.399, TAU)})
			by_id[def.id] = sp.back()
			if main:
				mk += 1
			_chapter_of[levels[k]] = ci
			var b := StoneButton.new()
			b.level = levels[k]
			b.position = Vector2(x - 12, y - 19)
			b.visible = false
			var li: int = levels[k]
			b.pressed.connect(func(): level_chosen.emit(li))
			b.focus_entered.connect(func(): _info.text = b.info)
			b.mouse_entered.connect(func():
				if not _press and b.visible and not _onward.visible and not _ceremony:
					b.grab_focus())
			f.add_child(b)
			_buttons[levels[k]] = b
		_spots.append(sp)

	_side_label = PixelStage.label("", true, Kit.GOLD)
	_side_label.size = Vector2(70, 12)
	_side_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_side_label.add_theme_constant_override("outline_size", 2)
	_side_label.hide()
	f.add_child(_side_label)
	_back = PixelStage.icon_button(Kit.ICON_RETURN, func(): back_requested.emit())
	_back.focus_mode = Control.FOCUS_NONE
	_back.position = Vector2(FW - 22, 6)
	f.add_child(_back)
	# top left, under the region diamonds and short of the button (it ran under it, QA 2026-12-25)
	_rec = PixelStage.rec_label(Vector2(6, 11), _back.position.x - 12)
	f.add_child(_rec)
	_info = PixelStage.label("", true, Kit.INK)
	_info.position = Vector2(0, 146)
	_info.size = Vector2(FW, 12)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	f.add_child(_info)
	_onward = Button.new()
	_onward.position = Vector2(76, 139)
	_onward.size = Vector2(104, 18)
	_onward.pressed.connect(func(): # straight into the next region's first board
		if data.demo_over(save):
			end_requested.emit()
			return
		level_chosen.emit(data.index_of(data.mains_of(data.chapters[_region + 1])[0].id)))
	_onward.hide()
	f.add_child(_onward)
	_last = _now()


func _load_art() -> void:
	_cry = Kit.crystal_map()
	_ch = _cry.size()
	_cw = _cry[0].size()
	_sink = roundi(_ch * 0.4)
	var hr := _cw / 2.0 + 2.5
	# the hole a stone is driven into (21 x 9, centred), and what is left once its spirit is out:
	# the crystal's foot in clear glass, broken off unevenly, with the stone's lip in front (21 x 16)
	var hole := Image.create_empty(21, 9, false, Image.FORMAT_RGBA8)
	for y in range(-4, 5):
		for x in range(-10, 11):
			var e := absf(x) / hr + absf(y) / (hr / 2.4)
			if e <= 1.0:
				hole.set_pixel(x + 10, y + 4, Kit.STONE_LO if e > 0.72 else Kit.HOLE)
	_hole = Kit.texture(hole)
	var st := Image.create_empty(21, 16, false, Image.FORMAT_RGBA8)
	var ax := 10
	var ay := 8 # the slab's face middle in the image
	st.blit_rect(hole, Rect2i(0, 0, 21, 9), Vector2i(0, ay + 1 - 4))
	var x0 := ax - (_cw >> 1)
	var y0 := ay + 1 + _sink - _ch
	for y in _ch:
		for x in _cw:
			var s: int = _cry[y][x]
			var sy := y0 + y
			if s == -1 or sy > ay + 2 or sy < ay - 1 - posmod(x * 7 + 3, 3) or sy < 0:
				continue
			st.set_pixel(x0 + x, sy, Kit.OUTLINE if s == -2 else GLASS[3 if s < 0 else s])
	for x in range(-int(floor(hr)) + 1, int(floor(hr))):
		st.set_pixel(ax + x, ay + 3, Kit.STONE_LO if absf(x) > hr - 3.0 else Kit.STONE_HI)
	_stump = Kit.texture(st)


func _scene_of(r: int) -> Dictionary:
	if not _scenes.has(r):
		var R := Art.region(r)
		var im := Art.scene(R, r + 1)
		_scenes[r] = {"tex": Kit.texture(im), "mask": Art.sky_mask(R, im)}
	return _scenes[r]


# ---------- time ----------

func _process(delta: float) -> void:
	if not is_visible_in_tree() or data == null:
		return
	var t := _now()
	var dt := minf(0.05, t - _last)
	_last = t
	_stick_step(delta)
	for e in _events.duplicate():
		if t >= e.at:
			_events.erase(e)
			e.fn.call()
	# boards cleared while away: freed one after another, once the wipe has cleared
	if t >= _busy_until and _wipe < 0.3:
		if not _queue.is_empty():
			_free(_queue.pop_front())
		else:
			_maybe_end()
	var a := _ending(_region, t)
	if a < 1e8:
		if _cues == 0 and a >= 0.2:
			_cues = 1
			if _guardian_of(_region) != null:
				sound.emit("s_spirit", 0.8)
		if _cues == 1 and a >= _lines_start(_region):
			_cues = 2
			sound.emit("s_clear", 1.0)
	if _ceremony and a >= _ending_length(_region):
		_finish_ceremony()
	_tick_fx(t, dt)
	_flash = maxf(0.0, _flash - dt * 4.0)
	_shake = maxf(0.0, _shake - dt * 2.5)
	_wipe = maxf(0.0, _wipe - dt * 2.4)
	_update_dark(t)
	_scene.queue_redraw()
	_top.queue_redraw()


func _later(delay: float, fn: Callable) -> void:
	_events.append({"at": _now() + delay * pace, "fn": fn})


func _spot_of(i: int) -> Dictionary:
	for s in _spots[_chapter_of[i]]:
		if s.i == i:
			return s
	return {}


## The lightning frees a board's stone: bolt, flash, the stone breaks, the spirit comes out.
func _free(i: int) -> void:
	var s := _spot_of(i)
	var R := Art.region(_region)
	_busy_until = _now() + (0.75 if _queue.size() < 2 else 0.4) * pace # (many waiting: quicker)
	sound.emit("s_bolt", 1.0)
	_add_bolt(Vector2(s.x + randi_range(-35, 35), -4), Vector2(s.x, s.y - 6), 0.34, 4, 7)
	_flash = 0.35
	_shake = 0.5
	_burst(Vector2(s.x, s.y - 4), [BOLT_CORE, BOLT_GLOW, BOLT_DEEP], 18, 80.0)
	_later(0.09, func():
		if s.main_k >= 0:
			_shatter(s, R.spirit)
		else:
			_burst(Vector2(s.x, s.y - 6), [Color.WHITE, Kit.GOLD], 12, 35.0)
		_seen[data.levels[i].id] = true
		_born[i] = _now()
		_rise(Vector2(s.x, s.y - 4), R.spirit, 22.0)
		sound.emit("s_shatter", 1.0)
		_later(0.1, func(): sound.emit("s_spirit", 1.0)))


## Every main board of the chapter on screen free and shown: the spirits go up to make its constellation.
func _maybe_end() -> void:
	var ch: Dictionary = data.chapters[_region]
	if _stars.has(ch.id) or not data.chapter_cleared(ch, save):
		return
	for d in data.mains_of(ch):
		if not _seen.has(d.id):
			return
	_stars[ch.id] = true
	_end_at[_region] = _now()
	_cues = 0
	if save.pending_grove.has(ch.id):
		save.pending_grove.erase(ch.id)
		save.save_file()
	_busy_until = _now() + (LEAVE0 + 1.0) * pace


# ---------- what is where ----------

## How far into its ending a chapter is (seconds), or -1 before it.
func _ending(r: int, t: float) -> float:
	if not _stars.has(data.chapters[r].id):
		return -1.0
	return (t - _end_at[r]) / pace if _end_at.has(r) else 1e9


## When the first line of the constellation is drawn, and when the whole ending is over (seconds into it).
func _lines_start(r: int) -> float:
	return _leave(_mains(r) - 1, r) + FLY + 0.3


func _ending_length(r: int) -> float:
	return _lines_start(r) + Art.shape(r, _mains(r)).edges.size() * _line_every(r) + 0.5


## One line after another; an intricate shape is not drawn for longer than a plain one.
func _line_every(r: int) -> float:
	return minf(0.22, 2.0 / Art.shape(r, _mains(r)).edges.size())


func _mains(r: int) -> int:
	return data.mains_of(data.chapters[r]).size()


## The first five regions each have a guardian; the later ones have none yet.
func _guardian_of(r: int) -> RefCounted:
	if r > 4:
		return null
	if not _guardians.has(r):
		var sh := Art.shape(r, data.mains_of(data.chapters[r]).size())
		var stars := PackedVector2Array()
		for k in sh.pts.size():
			stars.append(Vector2(Art.star_at(sh, k)))
		_guardians[r] = StagSpirit.new(stars) if r == 0 else SkySpirit.new(r, stars)
	return _guardians[r]


func _pop_key(s: Dictionary) -> String:
	return "%d:%d:%f" % [_region, s.main_k, _end_at.get(_region, 0.0)]


func _leave(k: int, r := _region) -> float:
	if _guardian_of(r) == null:
		return LEAVE0 + k * LEAVE_EVERY
	return LEAVE_TO_GUARDIAN + k * minf(LEAVE_EVERY, LEAVE_WITHIN / maxf(1.0, _mains(r) - 1.0))


## A freed spirit drifting by its stone.
func _drift(s: Dictionary, t: float) -> Vector2:
	if s.main_k < 0:
		return Vector2(s.x + 9 * sin(t + s.ph), s.y + 7 + 2 * cos(t + s.ph))
	var age := minf(1.0, (t - _born[s.i]) / 1.2) if _born.has(s.i) else 1.0
	return Vector2(s.x + sin(t * 0.45 + s.ph) * 12.0, s.y - 14.0 - 16.0 * (1.0 - age) + sin(t * 0.8 + s.ph * 2.0) * 4.0)


## Where a freed spirit is now, or null once it has become a star.
func _spirit_pos(s: Dictionary, t: float, a: float, sh: Dictionary):
	var from := _drift(s, t)
	if s.main_k < 0 or a < _leave(s.main_k):
		return from
	var f := minf(1.0, (a - _leave(s.main_k)) / FLY)
	if f >= 1.0:
		return null
	var e := f * f * (3.0 - 2.0 * f)
	var to := Vector2(Art.star_at(sh, s.main_k))
	return Vector2(from.x + (to.x - from.x) * e + sin(f * 7.0 + s.ph) * 6.0 * (1.0 - f), from.y + (to.y - from.y) * e)


func _is_free(i: int) -> bool:
	return _seen.has(data.levels[i].id) and save.cleared(data.levels[i].id)


func _update_dark(t: float) -> void:
	var sp: Array = _spots[_region]
	var a := _ending(_region, t)
	var mains := 0
	var freed := 0
	var lights := []
	var sh := Art.shape(_region, data.mains_of(data.chapters[_region]).size())
	for s in sp:
		if s.main_k >= 0:
			mains += 1
		if _is_free(s.i):
			if s.main_k >= 0:
				freed += 1
			var p = _spirit_pos(s, t, a, sh)
			if p != null:
				var grow := minf(1.0, (t - _born[s.i]) / 1.5) if _born.has(s.i) else 1.0
				var near := maxf(0.0, 1.0 - (s.y - 14.0 - p.y) / 40.0)
				lights.append(Vector4(p.x, p.y + 10.0, 30.0 + 6.0 * sin(t * 1.3 + s.ph), 0.9 * grow * near))
		elif not _buttons[s.i].locked:
			lights.append(Vector4(s.x, s.y - 4, 9.0, 0.6)) # a trapped spirit glows a little through its stone
	var f := get_viewport().gui_get_focus_owner()
	if f is StoneButton and f.visible:
		var fs := _spot_of(f.level)
		lights.append(Vector4(fs.x, fs.y - 2, 16.0, 0.5))
	var base := 0.0 if a >= 0.0 else 0.8 * pow(1.0 - float(freed) / maxi(1, mains), 0.8)
	lights.resize(mini(lights.size(), MAX_LIGHTS))
	var n := lights.size()
	while lights.size() < MAX_LIGHTS:
		lights.append(Vector4.ZERO)
	var m: ShaderMaterial = _dark.material
	m.set_shader_parameter("lights", lights)
	m.set_shader_parameter("n_lights", n)
	m.set_shader_parameter("base", base)
	_dark.position = Vector2(_sx(), _sy())


var _shake_off := Vector2i.ZERO
func _sx() -> int:
	return _shake_off.x


func _sy() -> int:
	return _shake_off.y


# ---------- drawing ----------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Kit.LETTERBOX)


func _px(ci: CanvasItem, x: float, y: float, col: Color) -> void:
	ci.draw_rect(Rect2(floorf(x), floorf(y), 1, 1), col)


func _draw_scene() -> void:
	var t := _now()
	var R := Art.region(_region)
	var ci := R.spirit as int
	_scene.draw_set_transform(Vector2(_shake_off))
	_scene.draw_texture(_scene_of(_region).tex, Vector2.ZERO)
	Art.weather(_scene, R, t)
	var sp: Array = _spots[_region].duplicate()
	if _side_label.visible:
		_draw_paths(sp, t)
	sp.sort_custom(func(a, b): return a.y < b.y)
	var slab := Kit.sprite("slab")
	var slab_top := roundi(slab.get_height() * 0.42)
	for s in sp:
		if s.main_k < 0:
			continue
		var b: StoneButton = _buttons[s.i]
		_scene.draw_texture(slab, Vector2(s.x - (slab.get_width() >> 1), s.y - slab_top))
		if _is_free(s.i):
			_scene.draw_texture(_glow(ci, 0.3), Vector2(s.x - 12, s.y - 5))
			_scene.draw_texture(_stump, Vector2(s.x - 10, s.y - 8))
		else:
			_scene.draw_texture(_glow(ci, 0.16 + 0.05 * sin(t * 1.8 + s.ph)), Vector2(s.x - 12, s.y - 5))
			_draw_crystal(s.x, s.y, ci, t, s.ph, 1 if b.has_focus() else 0)


## Flat stepping stones stay on the ground. A lighter dotted trail climbs to each charm.
func _draw_paths(sp: Array, t: float) -> void:
	var previous := {}
	for s in sp:
		var branch: bool = s.main_k < 0
		var origin := _spot_of(s.parent) if branch else previous
		if not branch:
			previous = s
		if origin.is_empty():
			continue
		var start := Vector2(origin.x, origin.y - (6 if origin.main_k < 0 else 0))
		var end := Vector2(s.x, s.y - (6 if branch else 0))
		var count := roundi(start.distance_to(end) / (4.0 if branch else 7.0))
		for j in range(1, count):
			var p := start.lerp(end, float(j) / count).round()
			if branch:
				var lit: bool = not _buttons[s.i].locked
				var glint := (j - int(t * 3)) % 7 == 0
				_scene.draw_rect(Rect2(p - Vector2.ONE, Vector2(3, 3)), Color("#232237"))
				_px(_scene, p.x, p.y, (Color.WHITE if glint else Kit.GOLD) if lit else GLASS[3])
			else:
				_scene.draw_rect(Rect2(p + Vector2(-2, 0), Vector2(5, 2)), Color("#16192999"))
				_scene.draw_rect(Rect2(p + Vector2(-1, 0), Vector2(3, 1)), Color("#c1d7ee88"))


const CHARM_STAR := ["...#...", "...#...", "..###..", "#######", "..###..", "...#...", "...#..."]
const CHARM_LOCK := ["..###..", ".#...#.", ".#...#.", "#######", "###.###", "###.###", "#######"]
const CHARM_DONE := [".......", "......#", ".....##", "#...##.", "##.##..", ".###...", "..#...."]


func _draw_charm(s: Dictionary, t: float) -> void:
	var b: StoneButton = _buttons[s.i]
	var done := _is_free(s.i)
	var active := not b.locked and not done
	var rim := GLASS[3] if b.locked else (BOLT_GLOW if done else Kit.GOLD)
	var x: int = s.x
	var y: int = s.y - 6
	if active:
		y += roundi(sin(t * 2.5 + s.ph))
	for side in [-1, 1]:
		for row in 3:
			var tip: int = 12 - row * 2
			for dx in range(5, tip + 1):
				var wy: int = y - 3 + row * 2 - (dx - 5) / 3
				_px(_top, x + dx * side, wy + 1, Kit.OUTLINE)
				_px(_top, x + dx * side, wy, Color.WHITE if active and row == 0 else rim)
	for dy in range(-7, 8):
		for dx in range(-7, 8):
			var d := maxi(maxi(absi(dx), absi(dy)), absi(dx) + absi(dy) - 3)
			if d <= 7:
				_px(_top, x + dx, y + dy, Kit.OUTLINE if d == 7 else (rim if d == 6 else GLASS[0]))
	var glyph := CHARM_LOCK if b.locked else (CHARM_DONE if done else CHARM_STAR)
	for j in 7:
		for i in 7:
			if glyph[j][i] == "#":
				_px(_top, x + i - 3, y + j - 3, Color.WHITE if active and (i == 3 or j == 3) else rim)
	if b.has_focus():
		for side in [-1, 1]:
			for j in range(-2, 3):
				_px(_top, x + (13 + absi(j)) * side, y + j, Kit.GOLD)


## A soulstone, its spirit swirling inside; (cx, cy) = the middle of its slab's top face.
func _draw_crystal(cx: int, cy: int, ci: int, t: float, ph: float, lift: int) -> void:
	var c: Array = Kit.SPIRIT[ci]
	_scene.draw_texture(_hole, Vector2(cx - 10, cy + 1 - 4))
	var x0 := cx - (_cw >> 1)
	var y0 := cy + 1 + _sink - _ch - lift
	for y in _ch:
		if y0 + y > cy + 2:
			break
		for x in _cw:
			var s: int = _cry[y][x]
			if s == -1:
				continue
			var col: Color
			if s == -2:
				col = Kit.OUTLINE
			elif s == -3:
				col = Color.WHITE
			else:
				var n := sin(x * 1.1 + t * 2.2 + ph) * sin(y * 0.7 - t * 1.8 + ph * 1.7) + 0.5 * sin((x + y) * 0.9 + t * 3.0)
				col = c[clampi(s + (1 if n > 0.55 else (-1 if n < -0.45 else 0)), 0, 3)]
			_scene.draw_rect(Rect2(x0 + x, y0 + y, 1, 1), col)
	var hr := _cw / 2.0 + 2.5
	for x in range(-int(floor(hr)) + 1, int(floor(hr))):
		_scene.draw_rect(Rect2(cx + x, cy + 3, 1, 1), Kit.STONE_LO if absf(x) > hr - 3.0 else Kit.STONE_HI)


## A dithered pool of a spirit's light on the ground (25 x 11), kept by strength.
func _glow(ci: int, k: float) -> ImageTexture:
	var step := clampi(roundi(k * 20.0), 0, 20)
	var key := ci * 100 + step
	if not _glows.has(key):
		var c: Array = Kit.SPIRIT[ci]
		var im := Image.create_empty(25, 11, false, Image.FORMAT_RGBA8)
		var kk := step / 20.0
		for j in range(-5, 6):
			for i in range(-12, 13):
				var r := Vector2(i / 12.0, j / 5.5).length()
				if r <= 1.0 and _dith(i + 12, j + 5, kk * (1.0 - r) * 1.6):
					im.set_pixel(i + 12, j + 5, c[2] if r < 0.35 else c[1])
		_glows[key] = Kit.texture(im)
	return _glows[key]


func _draw_top() -> void:
	var t := _now()
	var R := Art.region(_region)
	var ci := R.spirit as int
	var c: Array = Kit.SPIRIT[ci]
	_top.draw_set_transform(Vector2(_shake_off))
	var a := _ending(_region, t)
	var sh := Art.shape(_region, data.mains_of(data.chapters[_region]).size())
	if a >= 0.0:
		if a < _ending_length(_region):
			_guardian_draw(GUARDIAN_AT + a * GUARDIAN_PACE)
		_draw_constellation(sh, a, t, c)
	# the freed spirits
	for s in _spots[_region]:
		if s.main_k < 0:
			_draw_charm(s, t)
		if not _is_free(s.i):
			continue
		var p = _spirit_pos(s, t, a, sh)
		if p == null:
			var key := _pop_key(s)
			if a < 1e8 and not _popped.has(key):
				_popped[key] = true
				_burst(Vector2(Art.star_at(sh, s.main_k)), [c[3], c[2], c[1]], 8, 25.0)
				sound.emit("s_spirit", 1.3)
			continue
		var flying: bool = s.main_k >= 0 and a >= _leave(s.main_k)
		_draw_wisp(p, c, t, s.ph, flying)
		if randf() < (30.0 if flying else 6.0) / 60.0:
			_parts.append({"p": p + Vector2(randf_range(-1, 1), 1), "v": Vector2(randf_range(-2, 2), randf_range(3, 7)), "a": Vector2.ZERO, "t0": t, "life": randf_range(0.5, 0.9), "cols": [c[2], c[1], c[0]], "size": 1})
	# lightning and particles
	for p in _parts:
		var k: float = (t - p.t0) / p.life
		if p.get("blink", false) and k > 0.75 and int((t - p.t0) * 20.0) % 2:
			continue
		var cols: Array = p.cols
		var sz: int = p.size
		_top.draw_rect(Rect2(roundi(p.p.x - sz / 2.0), roundi(p.p.y - sz / 2.0), sz, sz), cols[mini(cols.size() - 1, int(k * cols.size()))])
	for b in _bolts:
		var age: float = t - b.t0
		if age > b.life * 0.4 and int(age * 30.0) % 2:
			continue
		if b.thick and age < b.life * 0.6:
			for off in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				_polyline(b.pts, BOLT_GLOW, off)
		_polyline(b.pts, BOLT_CORE, Vector2i.ZERO)
	# the cursor
	var f := get_viewport().gui_get_focus_owner()
	if f is StoneButton and f.visible:
		var fs := _spot_of(f.level)
		if fs.main_k >= 0:
			_top.draw_texture(Kit.diamond_ring(), Vector2(fs.x - 14, fs.y - 7))
	_top.draw_set_transform(Vector2.ZERO)
	# the regions along the top: gold round this one; its colour once all its spirits are out
	var n := data.chapters.size()
	for r in n:
		var cx := _marker_x(r)
		var full: bool = _stars.has(data.chapters[r].id)
		var cc: Array = Kit.SPIRIT[Art.region(r).spirit]
		var some := false
		for d in data.mains_of(data.chapters[r]):
			if save.cleared(d.id):
				some = true
				break
		for j in range(-3, 4):
			for i in range(-3, 4):
				var e := absi(i) + absi(j)
				if e > 3:
					continue
				var col: Color
				if e == 3:
					col = Kit.GOLD if r == _region else Color("#3a3c4a")
				else:
					col = (cc[3] if e < 1 else cc[2]) if full else (cc[0] if some else Color("#14151c"))
				_px(_top, cx + i, 6 + j, col)
	# a gold notch at a side with a region beyond it
	var on := int(t * 2.0) % 2 == 0
	var over := data.demo_over(save)
	for j in range(-3, 4):
		for i in 4 - absi(j):
			if _region < n - 1 or over:
				_px(_top, FW - 6 + i, 86 + j, Kit.GOLD if on else Color("#b8954a"))
			if _region > 0:
				_px(_top, 5 - i, 86 + j, Kit.GOLD if on else Color("#b8954a"))
	if _wipe > 0.0:
		_top.draw_texture_rect(Kit.shade_tile(clampi(roundi(_wipe * 16.0), 0, 16), Color("#05060a")), Rect2(0, 0, FW, FH), true)
	if _flash > 0.0:
		_top.draw_rect(Rect2(0, 0, FW, FH), Color(0.78, 0.86, 1.0, _flash))


func _guardian_draw(at: float) -> void:
	var guardian := _guardian_of(_region)
	if guardian != null:
		guardian.draw(_top, at)


func _sky(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= FW or y >= FH:
		return false
	return _scene_of(_region).mask[y * FW + x] == 1


func _spx(x: int, y: int, col: Color) -> void:
	if _sky(x, y):
		_top.draw_rect(Rect2(x, y, 1, 1), col)


## The constellation: stars as the spirits arrive, then its lines drawn in one after another.
func _draw_constellation(sh: Dictionary, a: float, t: float, c: Array) -> void:
	var n: int = sh.pts.size()
	var lines0 := _lines_start(_region)
	var every := _line_every(_region)
	var bright: Array = sh.get("bright", [0, n - 1])
	for e in sh.edges.size():
		var k := clampf((a - lines0 - e * every) / 0.3, 0.0, 1.0)
		if k <= 0.0:
			continue
		var p0 := Art.star_at(sh, sh.edges[e][0])
		var p1 := Art.star_at(sh, sh.edges[e][1])
		var L := maxi(absi(p1.x - p0.x), absi(p1.y - p0.y))
		var glint := fmod(t * 0.5 + e * 0.37, 1.0) * L
		for i in range(1, L):
			if float(i) / L > k:
				break
			var x := roundi(p0.x + (p1.x - p0.x) * float(i) / L)
			var y := roundi(p0.y + (p1.y - p0.y) * float(i) / L)
			_spx(x, y, c[1])
			if absf(i - glint) < 1.0:
				_spx(x, y, c[3])
	for k in n:
		var since := a - (_leave(k) + FLY)
		if since < 0.0:
			continue
		var p := Art.star_at(sh, k)
		var tw := sin(t * 2.1 + k * 1.7)
		var big := bright.has(k)
		var pop := maxf(0.0, 1.0 - since / 0.4)
		_spx(p.x, p.y, Color.WHITE if tw > 0.5 or pop > 0.0 else c[3])
		if tw > -0.3 or big or pop > 0.0:
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				_spx(p.x + d.x, p.y + d.y, c[2])
		if (big and tw > 0.3) or pop > 0.3:
			for d in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
				_spx(p.x + d.x, p.y + d.y, c[1])


## A freed spirit: a bright mote with a dithered halo, flickering (bigger while it flies to the sky).
func _draw_wisp(p: Vector2, c: Array, t: float, ph: float, big: bool) -> void:
	var x := roundi(p.x)
	var y := roundi(p.y)
	var R := 5.5 if big else 4.0
	for j in range(-6, 7):
		for i in range(-6, 7):
			var r := Vector2(i, j).length()
			if r > R or r < 1.5:
				continue
			if _dith(x + i, y + j, (1.0 - r / R) * 0.8):
				_top.draw_rect(Rect2(x + i, y + j, 1, 1), c[1])
	for d in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)]:
		_top.draw_rect(Rect2(x + d.x, y + d.y, 1, 1), c[2])
	if big:
		for d in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
			_top.draw_rect(Rect2(x + d.x, y + d.y, 1, 1), c[2])
	_top.draw_rect(Rect2(x, y, 1, 1), Color.WHITE if sin(t * 9.0 + ph) > 0.7 else c[3])


# ---------- effects ----------

func _jagged(a: Vector2, b: Vector2, rough: float, depth: int) -> Array:
	var pts := [a, b]
	for d in depth:
		var nx := [pts[0]]
		for i in range(1, pts.size()):
			var p: Vector2 = pts[i - 1]
			var q: Vector2 = pts[i]
			var L := maxf(1.0, p.distance_to(q))
			var o := randf_range(-1.0, 1.0) * L * rough
			nx.append((p + q) / 2.0 + Vector2(-(q.y - p.y), q.x - p.x) / L * o)
			nx.append(q)
		pts = nx
		rough *= 0.9
	return pts.map(func(v): return Vector2i(v.round()))


func _add_bolt(a: Vector2, b: Vector2, life: float, branches: int, depth: int) -> void:
	var t := _now()
	var pts := _jagged(a, b, 0.13, depth)
	_bolts.append({"pts": pts, "t0": t, "life": life * pace, "thick": true})
	for k in branches:
		var p: Vector2 = Vector2(pts[randi_range(3, pts.size() - 4)])
		var ang := (b - a).angle() + randf_range(-0.9, 0.9)
		var blen := a.distance_to(b) * randf_range(0.08, 0.23)
		_bolts.append({"pts": _jagged(p, p + Vector2.from_angle(ang) * blen, 0.25, 3), "t0": t, "life": life * 0.6 * pace, "thick": false})


func _polyline(pts: Array, col: Color, off: Vector2i) -> void:
	for i in range(1, pts.size()):
		_line(pts[i - 1] + off, pts[i] + off, col)


func _line(p0: Vector2i, p1: Vector2i, col: Color) -> void:
	var dx := absi(p1.x - p0.x)
	var dy := -absi(p1.y - p0.y)
	var sx := 1 if p0.x < p1.x else -1
	var sy := 1 if p0.y < p1.y else -1
	var e := dx + dy
	var p := p0
	for k in 3000:
		_top.draw_rect(Rect2(p.x, p.y, 1, 1), col)
		if p == p1:
			break
		var e2 := 2 * e
		if e2 >= dy:
			e += dy
			p.x += sx
		if e2 <= dx:
			e += dx
			p.y += sy


func _burst(at: Vector2, cols: Array, n: int, sp: float) -> void:
	for k in n:
		var v := Vector2.from_angle(randf() * TAU) * sp * randf_range(0.3, 1.3)
		_parts.append({"p": at, "v": v - Vector2(0, sp * 0.5), "a": Vector2(0, 180), "t0": _now(), "life": randf_range(0.4, 0.8), "cols": cols, "size": 1})


## The stone's own pixels, in 2x2 chunks, thrown out and bouncing on the slab.
func _shatter(s: Dictionary, ci: int) -> void:
	var c: Array = Kit.SPIRIT[ci]
	var x0: int = s.x - (_cw >> 1)
	var y0: int = s.y + 1 + _sink - _ch
	var t := _now()
	for y in range(0, _ch, 2):
		if y0 + y > s.y + 2:
			break
		for x in range(0, _cw, 2):
			var v: int = _cry[y][x]
			if v == -1:
				continue
			var col: Color = Kit.OUTLINE if v == -2 else (Color.WHITE if v == -3 else c[v])
			var sp := randf_range(30.0, 80.0)
			_parts.append({"p": Vector2(x0 + x + 1, y0 + y + 1), "v": Vector2((x0 + x - s.x) * 4.0 + randf_range(-20, 20), -sp + (y0 + y - s.y) * 2.0),
				"a": Vector2(0, 260), "t0": t, "life": randf_range(1.0, 1.5), "cols": [col], "size": 2, "floor": s.y + 2 + randi_range(-2, 3), "blink": true})


## A spirit leaving its stone: pixel smoke spiralling up, light to dark.
func _rise(at: Vector2, ci: int, height: float) -> void:
	var c: Array = Kit.SPIRIT[ci]
	_rises.append({"p": at, "c": c, "t0": _now(), "dur": 1.0, "side": 1.0 if randf() < 0.5 else -1.0, "acc": 0.0, "h": height})
	for k in 6:
		_parts.append({"p": at + Vector2(randf_range(-3, 3), 0), "v": Vector2(randf_range(-5, 5), randf_range(-55, -25)), "a": Vector2.ZERO, "t0": _now(), "life": randf_range(1.4, 2.4), "cols": [c[3], c[2]], "size": 1, "curl": 30.0})


func _tick_fx(t: float, dt: float) -> void:
	for r in _rises.duplicate():
		var k: float = (t - r.t0) / r.dur
		if k >= 1.0:
			_rises.erase(r)
			continue
		r.acc += dt * 40.0
		var h: Vector2 = r.p + Vector2(cos(k * 9.0 * r.side) * 5.0 * (1.0 - k * 0.4), -k * r.h)
		while r.acc >= 1.0:
			r.acc -= 1.0
			var c: Array = r.c
			_parts.append({"p": h + Vector2(randf_range(-1.5, 1.5), 0), "v": Vector2(sin(k * 9.0) * 6.0 * r.side, randf_range(-18, -10)), "a": Vector2.ZERO, "t0": t,
				"life": randf_range(0.8, 1.3), "cols": [c[3], c[2], c[2], c[1], c[0]], "size": 2 if randf() < 0.5 else 3, "curl": 25.0 * r.side})
	var keep := []
	for p in _parts:
		var age: float = t - p.t0
		if age >= p.life:
			continue
		p.v += p.a * dt
		if p.has("curl"):
			p.v.x += sin(age * 3.0 + p.t0) * p.curl * dt
		p.p += p.v * dt
		if p.has("floor") and p.p.y > p.floor and p.v.y > 0.0:
			p.p.y = p.floor
			p.v.y *= -0.3
			p.v.x *= 0.5
		keep.append(p)
	_parts = keep
	_bolts = _bolts.filter(func(b): return t < b.t0 + b.life)
	_shake_off = Vector2i(roundi(randf_range(-0.5, 0.5) * _shake * 6.0), roundi(randf_range(-0.5, 0.5) * _shake * 4.0)) if _shake > 0.0 else Vector2i.ZERO


# ---------- input ----------

func _marker_x(r: int) -> int:
	return FW / 2 + (r * 2 - (data.chapters.size() - 1)) * 6


func _region_at(pos: Vector2) -> int:
	var p := _stage.frame.get_global_transform_with_canvas().affine_inverse() * pos
	if p.y >= 0 and p.y < 15:
		for r in data.chapters.size():
			if p.x >= _marker_x(r) - 6 and p.x < _marker_x(r) + 6:
				return r
	# The first and last stone buttons start 18 pixels from the edges.
	if absf(p.y - 86) < 13:
		if p.x >= 0 and p.x < 18 and _region > 0:
			return _region - 1
		if p.x >= FW - 18 and p.x < FW and (_region + 1 < data.chapters.size() or data.demo_over(save)):
			return _region + 1
	return -1


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	if event.is_action("menu") or event.is_action("ui_cancel"):
		get_viewport().set_input_as_handled()
		back_requested.emit()
	elif event.is_action("prev_level") or event.is_action("next_level"):
		get_viewport().set_input_as_handled()
		_go(_region + (1 if event.is_action("next_level") else -1))


## Read before the buttons see the events: the D-pad / arrows (to the stone that way on the screen, not
## Godot's own guess), the stick (in _process), the wheel and a sideways swipe (the region).
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or data == null:
		return
	if _ceremony and _is_skip(event):
		get_viewport().set_input_as_handled()
		_skip_ending()
		return
	if event is InputEventJoypadMotion and (event.axis == JOY_AXIS_LEFT_X or event.axis == JOY_AXIS_LEFT_Y):
		get_viewport().set_input_as_handled()
		return
	for d in ["cursor_up", "cursor_down", "cursor_left", "cursor_right"]:
		if event.is_action_pressed(d, true):
			get_viewport().set_input_as_handled()
			_step(d.substr(7))
			return
	var k := _stage.art_scale()
	if k <= 0.0:
		return
	if event is InputEventMouseButton:
		if event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_DOWN or event.button_index == MOUSE_BUTTON_WHEEL_RIGHT):
			_go(_region + 1)
			get_viewport().set_input_as_handled()
		elif event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_LEFT):
			_go(_region - 1)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press = true
				_swiped = false
				_press_at = event.position
				_pressed_region = _region_at(event.position)
				if _pressed_region >= 0:
					get_viewport().set_input_as_handled()
			else:
				_press = false
				if _pressed_region >= 0:
					if not _swiped and _region_at(event.position) == _pressed_region:
						_go(_pressed_region)
					_pressed_region = -1
					get_viewport().set_input_as_handled()
				_swiped = false
	elif event is InputEventMouseMotion and _press and not _swiped:
		var dx: float = (event.position.x - _press_at.x) / k
		if absf(dx) >= SWIPE:
			_swiped = true
			_cancel_presses()
			_go(_region + (1 if dx < 0.0 else -1), 1 if dx < 0.0 else -1)
			get_viewport().set_input_as_handled()


## A, Enter, a click or a tap (which arrives as a click), but not on the way out or a region marker.
func _is_skip(event: InputEvent) -> bool:
	if event.is_action_pressed("ui_accept"):
		return true
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	var p: Vector2 = _stage.frame.get_global_transform_with_canvas().affine_inverse() * event.position
	return _region_at(event.position) < 0 and not Rect2(_back.position, _back.size).has_point(p)


## To the stone that lies that way on the screen (within 60 degrees, nearest first); none: off the side to
## the region next door.
func _step(dir: String) -> void:
	if _ceremony:
		return
	var f := get_viewport().gui_get_focus_owner()
	if f == _onward and dir == "right":
		_go(data.chapters.size() if data.demo_over(save) else _region + 1)
		return
	if f == _onward and dir == "up":
		for spot in _spots[_region]:
			if spot.main_k < 0 and not _buttons[spot.i].locked and not _buttons[spot.i].cleared:
				_buttons[spot.i].grab_focus()
				return
	if _onward.visible and dir == "down" and (f == _onward or (f is StoneButton and _spot_of(f.level).y > 104)):
		_onward.grab_focus()
		return
	if not (f is StoneButton and f.visible):
		_go_first()
		return
	var from := _spot_of(f.level)
	# Follow the zig-zag in order even when the next stone on this row is closer.
	if _side_label.visible and from.main_k >= 0 and dir in ["left", "right"]:
		var adjacent: int = from.main_k + (1 if dir == "right" else -1)
		for spot in _spots[_region]:
			if spot.main_k >= 0 and spot.main_k == adjacent:
				_buttons[spot.i].grab_focus()
				sound.emit("tick", 1.4)
				return
	var v: Vector2 = {"up": Vector2(0, -1), "down": Vector2(0, 1), "left": Vector2(-1, 0), "right": Vector2(1, 0)}[dir]
	var best := -1
	var best_score := INF
	for s in _spots[_region]:
		if _buttons[s.i].locked:
			continue
		if from.main_k >= 0 and s.main_k < 0 and dir != "up":
			continue
		var d := Vector2(s.x - from.x, s.y - from.y)
		var L := d.length()
		if L < 1.0:
			continue
		var cosv := d.dot(v) / L
		if cosv < 0.5:
			continue
		var score := L / (cosv * cosv)
		if score < best_score:
			best_score = score
			best = s.i
	if best >= 0:
		_buttons[best].grab_focus()
		sound.emit("tick", 1.4)
	elif dir == "right":
		_go(_region + 1, 1)
	elif dir == "left":
		_go(_region - 1, -1)


func _go_first() -> void:
	for s in _spots[_region]:
		if _buttons[s.i].visible:
			_buttons[s.i].grab_focus()
			return


## The left stick: the same steps as the D-pad, by the way it leans (again while held).
func _stick_step(delta: float) -> void:
	_stick_at -= delta
	var d := Vector2i.ZERO
	for pad in Input.get_connected_joypads():
		var s := Vector2(Input.get_joy_axis(pad, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		if s.length() > Controls.STICK_DEAD:
			d = Vector2i(signi(roundi(s.x)), 0) if absf(s.x) > absf(s.y) else Vector2i(0, signi(roundi(s.y)))
			break
	if d == Vector2i.ZERO:
		_stick = Vector2i.ZERO
		return
	if d == _stick and _stick_at > 0.0:
		return
	_stick_at = Controls.REPEAT_DELAY if d != _stick else Controls.REPEAT_EVERY
	_stick = d
	_step({Vector2i(0, -1): "up", Vector2i(0, 1): "down", Vector2i(-1, 0): "left", Vector2i(1, 0): "right"}[d])


## The stone under a swipe must not open when the finger lifts: a disabled button forgets its press.
func _cancel_presses() -> void:
	for b: StoneButton in _buttons.values():
		if b.is_pressed() or b.is_hovered():
			var was := b.disabled
			b.disabled = true
			b.disabled = was
