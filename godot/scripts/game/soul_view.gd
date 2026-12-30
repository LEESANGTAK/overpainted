extends Control
## The soulstone board (2026-12-12, ported from mockups/soulstone4): pixel art on a diamond (2:1 isometric)
## board, crystals half-buried in stone slabs, each holding a spirit's coloured gas. Striking an empty cell
## brings lightning down; it forks along the row and column and frees the spirits that match.
##
## Everything is drawn into one fixed 256x160 image (one image pixel = one art pixel), the same for every
## level, and shown at a whole number of screen pixels per art pixel (x5 on the Steam Deck's 1280x800),
## letterboxed. Effects stay on that grid too: lightning is Bresenham lines, light and fades are ordered
## (Bayer) dither, shards are 2x2 chunks of the stone's own pixels. No smoothing, no sub-pixels.
##
## play.gd changes the state at once and this view plays the strike on behind it: the stones that break
## are drawn as they were (ghosts) until the lightning reaches them. Same interface as the ceramic
## board_view.gd it replaces (cell_pressed, cue, play_lift, play_fizzle, settle, set_dry, ...).
##
## Light (2026-12-12, experiment): light is computed, not painted. The strike, the forks reaching a stone, a
## broken seal and each freed spirit are lights for a moment; round each one the frame's own pixels step up
## to two shades toward the light's colour (dithered between steps, so no new gradients), and every stone
## near it lights its rim on the side that faces the light.

signal cell_pressed(cell: int)
signal cue(sound: String, pitch: float)  ## a sound for what the board is doing right now (sfx.gd)
signal tool_toggled(kind: String)
signal tool_dropped(kind: String, cell: int)
signal tool_cancelled
signal laid_out           ## the board was laid out anew

const Rules := preload("res://scripts/core/rules.gd")
const ToolTray := preload("res://scripts/game/tool_tray.gd")
const BoardScene := preload("res://scripts/game/board_scene.gd")

const FW := 256           ## the screen, in art pixels (16:10, the Steam Deck's shape)
const FH := 160
const SLAB_DEEP := 3        ## how far a slab's foot lies below its top face, art pixels
const SHADOW_CAST := Vector2i(3, 1) ## how far the board's shadow falls, art pixels
const TW := 28            ## a cell on the diamond grid, art pixels
const TH := 14
const HW := 14
const HH := 7
const SHELL := Vector2i(8, 9)  ## the shell round a two-coat stone: half its width and height
const SHELL_UP := 6       ## its middle is this far above the slab
const DRY_IN := 0.25      ## the board dims this fast once it can no longer be cleared...
const DRY_OUT := 0.25     ## ...and comes back
const DRY_SHADE := 7.0    ## how dark: pixels of 16 covered (was 4: a tester never saw it, 2026-12-31)
const BREAK_AT := 0.27    ## seconds from the strike to the stones breaking (times pace)

const SPIRIT := [ # each spirit: dark, mid, light, highlight
	[Color("#6e1c1c"), Color("#c8402a"), Color("#ff8a4a"), Color("#ffd9a0")], # A fire
	[Color("#1b3a80"), Color("#3a78dc"), Color("#7cc0ff"), Color("#dcf4ff")], # B ice-blue
	[Color("#7a4e10"), Color("#d29420"), Color("#ffd04a"), Color("#fff4b8")], # C storm-yellow
	[Color("#185c34"), Color("#36a656"), Color("#7ee68a"), Color("#dcffd4")], # D nature-green
	[Color("#5a1a6a"), Color("#a33cc0"), Color("#e080ff"), Color("#f8dcff")], # E
	[Color("#0f5a5a"), Color("#22a0a0"), Color("#66e0d8"), Color("#d8fff8")], # F
]
const SEAL := [Color("#2a1236"), Color("#6a2a8a"), Color("#b04cff"), Color("#e8c0ff")]
const STONE_HI := Color("#7a7f93")
const STONE_LO := Color("#3c3f4d")
const HOLE := Color("#0b0a10")
const OUTLINE := Color("#140c1c")
const WHITE := Color(1, 1, 1)
const BOLT_CORE := Color("#f4fbff")
const BOLT_GLOW := Color("#7cc0ff")
const BOLT_DEEP := Color("#3a5fbf")
const LANE := Color("#9ccfff")
const HOVER := Color("#8fb8e8")
const GOLD := Color("#e8c77a")
const SHADE := Color("#0b0b11")     ## the dim of a lost board and the wipe between boards
const LETTERBOX := Color("#090c14")
const BAYER := [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

var board: Rules.Board
var hp: PackedByteArray
var interactive := true   ## false after a win or on a ruined board (a strike playing never blocks)
var show_sight := true    ## show the stones a strike would break, from the cell under the pointer (or the cursor)
var cursor := -1          ## the keyboard / gamepad cursor's cell, -1 when the mouse or touch is in use
var pace := 1.0           ## scales a strike's timing (tests run it fast)
var armed_tool := ""      ## "", "tape", or "palette"

var _hover := -1
var _touching := false
var _touch_index := -1
var _mouse_down := false
var _held := -1           ## empty cell pressed in while the button / finger is held, or -1
var _hint := -1
var _guide := -1
var _dry := 0.0
var _dry_tween: Tween
var _tray: ToolTray
var _drag_kind := ""
var _drag_cell := -1

# the screen
var _img: Image
var _tex: ImageTexture
var _screen: TextureRect
var _flash_rect: ColorRect
var _disp_pos := Vector2.ZERO   ## the 256x160 image's place in this control
var _disp_scale := 1.0          ## control units per art pixel
var _ox := 0                    ## the board's grid origin, art pixels
var _oy := 0
var _sx := 0                    ## this frame's screen shake, art pixels
var _sy := 0

# art (from res://art/soul, pixelbanana sprites of mockup 4)
var _backdrop: Image
var _ground: Image             ## the scene with this board's shadow on it, made at each board's first frame
var _backdrops := {}            ## kind of region -> its scene, made when first seen
var _kind := "forest"          ## the kind of region this board lies in (region_art.gd)
var _slabs: Array[Image] = []   ## plain, cracked, worn (mockups/slabs)
var _slab_of := PackedByteArray() ## cell -> which of them lies there
var _slab_top := 7
var _cry := []                  ## the crystal as a shade map: -1 clear, -2 outline, -3 white, 0..3 shade
var _cw := 11
var _ch := 19
var _sink := 8                  ## crystal rows under the ground line
var _hr := 8.0                  ## the hole's half-width
var _vis_mid := 5.5
var _sealed: Image
var _sealed_cracks: Array[Vector2i] = []
var _shells := {}    ## colour -> the shell in that colour, [behind the stone, in front of it] (see _shell_of)
var _rock: Image
var _rock_preview: Image
var _palette_cells: Array[int] = []
var _hole: Image
var _cache := {}                ## dithered stamps (floor light, scorch, glow), by key
var _shades := []               ## full-screen dither of SHADE, by level 0..16

# the board's look
var _objs := []                 ## per cell: {kind: crystal|sealed|rock, cols, shell, inner, jolt, ph, dir} or null
var _ph := PackedFloat32Array()
var _dir := PackedInt32Array()
var _ghost := {}                ## cell -> obj: a stone still standing until the lightning reaches it

# what is playing
var _events := []               ## {at, fn}
var _cues := []                 ## {at, sound, pitch}
var _lanes := []
var _scorches := []
var _bolts := []
var _forks := []
var _parts := []
var _spirits := []
var _flash := 0.0
var _shake := 0.0
var _wipe_t0 := -10.0           ## when the wipe into this board began
const WIPE := 0.45
var _restore_t0 := -10.0
var _last := 0.0
## The spirits' song (every region since 2026-12-31, after a trial in the first). Every strike that frees spirits plays the next note
## of one tune, in the voice of their colour; right and wrong strikes alike, and three stones no louder than two, so
## it never tells whether a move was good. A strike that only bursts shells frees no one and stays without a note.
## The clear closes the tune.
## Sound only: spirits flying off the screen looked like grains, and stars at the clear repeated the region's ending
## (designer, 2026-12-31).
const TUNE := [-2, 0, 1, 2, 1, 3, 2, 4, 3, 5]  ## steps of the A flat pentatonic from A flat 4
const PENTA := [0, 2, 4, 7, 9]
const FINALE_HOLD := 0.12     ## the last stones hang broken in the air this long...
const CLIMB_AT := 0.35        ## the clear: three notes climb from here...
const CLIMB_EVERY := 0.11
const CHORD_AT := 0.72        ## ...into a major chord, rolled upward, its top note the highest and the last
const CHORD_ROLL := 0.035
var _freeze_until := 0.0      ## real seconds
static var _skipped := 0.0    ## time the view's clock has stood still
var _lights := []               ## {x, y, t0, life, r, s, tint, follow}: brief lights (see _light_pass)
var _edges := {}                ## kind -> {left, right, top}: a sprite's rim pixels, local coords
var render_usec := 0            ## the last frame's drawing time (for the bench)


static func _now() -> float:
	return Time.get_ticks_usec() / 1_000_000.0 - _skipped


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	clip_contents = true
	_load_art()
	_img = Image.create_empty(FW, FH, false, Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)
	_screen = TextureRect.new()
	_screen.texture = _tex
	_screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.stretch_mode = TextureRect.STRETCH_SCALE
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_screen)
	_flash_rect = ColorRect.new()
	_flash_rect.color = Color("#c8dcff")
	_flash_rect.modulate.a = 0.0
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash_rect)
	_tray = ToolTray.new()
	_tray.visible = false
	_tray.tool_toggled.connect(func(kind: String): tool_toggled.emit(kind))
	_tray.drag_started.connect(_on_tray_drag_started)
	_tray.drag_moved.connect(_on_tray_drag_moved)
	_tray.drag_ended.connect(_on_tray_drag_ended)
	add_child(_tray)
	resized.connect(_layout)
	get_tree().root.size_changed.connect(_layout)
	_last = _now()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), LETTERBOX)


# ---------- art ----------

func _image(name: String) -> Image:
	var tex: Texture2D = load("res://art/soul/%s.png" % name)
	var im := tex.get_image()
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	return im


func _load_art() -> void:
	_slabs = [_image("slab"), _image("slab_2"), _image("slab_3")]
	_slab_top = roundi(_slabs[0].get_height() * 0.42) # from the sprite's top to the middle of its top face
	_sealed = _image("sealed")
	_rock = _image("rock")
	_rock_preview = _rock.duplicate()
	for y in _rock_preview.get_height():
		for x in _rock_preview.get_width():
			var pixel := _rock_preview.get_pixel(x, y)
			pixel.a *= 0.7
			_rock_preview.set_pixel(x, y, pixel)
	# the crystal as a shade map: its greys, darkest to lightest, spread over the spirit's four shades;
	# near-black is the outline, near-white the glass's gleam
	var cry := _image("crystal")
	_cw = cry.get_width()
	_ch = cry.get_height()
	var lums := []
	for y in _ch:
		var row := []
		for x in _cw:
			var c := cry.get_pixel(x, y)
			if c.a < 0.5:
				row.append(-1.0)
				continue
			var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
			row.append(-2.0 if l < 0.16 else (-3.0 if l > 0.97 else l))
			if l >= 0.16 and l <= 0.97 and not lums.has(l):
				lums.append(l)
		_cry.append(row)
	lums.sort()
	for row in _cry:
		for x in row.size():
			var v: float = row[x]
			row[x] = mini(3, lums.find(v) * 4 / lums.size()) if v >= 0.0 else int(v)
	_sink = roundi(_ch * 0.4) # half-buried, so it hides little of the slab behind
	_hr = _cw / 2.0 + 2.5
	_vis_mid = (_ch - _sink) / 2.0
	# the sealed stone's glowing violet cracks, found once so they can pulse
	for y in _sealed.get_height():
		for x in _sealed.get_width():
			var c := _sealed.get_pixel(x, y)
			if c.a > 0.5 and c.b8 > 180 and c.r8 > 120 and c.g8 < 130:
				_sealed_cracks.append(Vector2i(x, y))
	# the rim pixels a light catches: two deep on each side, one on top
	_edges.crystal = _find_edges(_cw, _ch, func(x, y): return _cry[y][x] != -1)
	_edges.sealed = _find_edges(_sealed.get_width(), _sealed.get_height(), func(x, y): return _sealed.get_pixel(x, y).a > 0.5)
	_edges.rock = _find_edges(_rock.get_width(), _rock.get_height(), func(x, y): return _rock.get_pixel(x, y).a > 0.5)
	# the hole a crystal is driven into, and the stone's lip in front of it
	_hole = Image.create_empty(21, 9, false, Image.FORMAT_RGBA8)
	for y in range(-4, 5):
		for x in range(-10, 11):
			var e := absf(x) / _hr + absf(y) / (_hr / 2.4)
			if e <= 1.0:
				_hole.set_pixel(x + 10, y + 4, STONE_LO if e > 0.72 else HOLE)
	set_chapter_mood(_kind)


## The scene behind (256x160, the whole screen), with a dithered vignette at its corners.
func _make_backdrop(kind: String) -> Image:
	var im := _image("bg" if kind == "forest" else "bg_" + kind) # each kind of region has its own painting (mockups/region-bg)
	for y in FH:
		for x in FW:
			var e := pow((x - FW / 2.0) / (FW * 0.62), 2.0) + pow((y - FH / 2.0) / (FH * 0.55), 2.0)
			if e > 0.8 and _dith(x, y, minf(1.0, (e - 0.8) * 1.4)):
				im.set_pixel(x, y, Color("#08080d"))
	return im


func _find_edges(w: int, h: int, solid: Callable) -> Dictionary:
	var left: Array[Vector2i] = []
	var right: Array[Vector2i] = []
	var top: Array[Vector2i] = []
	for y in h:
		var n := 0
		for x in w:
			if solid.call(x, y):
				left.append(Vector2i(x, y))
				n += 1
				if n == 2:
					break
		n = 0
		for x in range(w - 1, -1, -1):
			if solid.call(x, y):
				right.append(Vector2i(x, y))
				n += 1
				if n == 2:
					break
	for x in w:
		for y in h:
			if solid.call(x, y):
				top.append(Vector2i(x, y))
				break
	return {"left": left, "right": right, "top": top}


static func _dith(x: int, y: int, k: float) -> bool:
	return BAYER[y & 3][x & 3] < k * 16.0


func _in_top(i: int, j: int, s: float) -> bool:
	return absf(i - (HW - 0.5)) / HW + absf(j - (HH - 0.5)) / HH <= s


## A stamp drawn once and kept: `fn(img)` fills a w x h image.
func _stamp(key: String, w: int, h: int, fn: Callable) -> Image:
	if not _cache.has(key):
		var im := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
		fn.call(im)
		_cache[key] = im
	return _cache[key]


func _shade_img(n: int) -> Image:
	if _shades.is_empty():
		_shades.resize(17)
	if _shades[n] == null:
		var im := Image.create_empty(FW, FH, false, Image.FORMAT_RGBA8)
		for y in FH:
			for x in FW:
				if BAYER[y & 3][x & 3] < n:
					im.set_pixel(x, y, SHADE)
		_shades[n] = im
	return _shades[n]


# ---------- layout ----------

func _layout() -> void:
	if not is_inside_tree():
		return
	# whole screen pixels per art pixel keeps every pixel the same size; under 1x it falls back to fractional
	var s := get_viewport().get_final_transform().get_scale().x * get_global_transform().get_scale().x
	if s <= 0.0:
		s = 1.0
	var raw := minf(size.x * s / FW, size.y * s / FH)
	var p := floorf(raw) if raw >= 1.0 else raw
	_disp_scale = p / s
	var disp := Vector2(FW, FH) * _disp_scale
	_disp_pos = (((size - disp) / 2.0) * s).round() / s
	_screen.position = _disp_pos
	_screen.size = disp
	_flash_rect.position = _disp_pos
	_flash_rect.size = disp
	if _tray != null and board != null:
		_sync_tray()
		var ts := _tray.desired_size() # (art pixels: the tray is drawn at the screen's scale, on its grid)
		_tray.size = ts
		_tray.scale = Vector2.ONE * _disp_scale
		_tray.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_tray.position = _disp_pos + Vector2(6, roundi((FH - ts.y) / 2.0)) * _disp_scale
	queue_redraw()
	laid_out.emit()


func _place_board() -> void:
	_ox = roundi(FW / 2.0 - (board.w - board.h) * HW / 2.0)
	_oy = roundi(FH / 2.0 - (board.w + board.h) * HH / 2.0 + 6.0)
	_ground = null


## A grid point (u, v) in art pixels.
func _at(u: float, v: float) -> Vector2:
	return Vector2(_ox + (u - v) * HW, _oy + (u + v) * HH)


## The board's shadow on the ground, so it lies there instead of floating: darkest and sharp where the slabs meet the
## earth, cast a little to the right (the slabs are lit from the left), and fading out all round.
func _cast_shadow() -> void:
	_ground = _backdrop.duplicate()
	var reach := 6
	var left := maxi(0, int(_at(0, board.h).x) - reach)
	var right := mini(FW, int(_at(board.w, 0).x) + reach + SHADOW_CAST.x)
	var top := maxi(0, _oy - reach)
	var bottom := mini(FH, int(_at(board.w, board.h).y) + SLAB_DEEP + SHADOW_CAST.y + reach)
	for y in range(top, bottom):
		for x in range(left, right):
			var near := _off_board(x, y - SLAB_DEEP)
			var cast := minf(_off_board(x - SHADOW_CAST.x, y - SLAB_DEEP - SHADOW_CAST.y), _off_board(x - SHADOW_CAST.x * 0.5, y - SLAB_DEEP - SHADOW_CAST.y * 0.5))
			var dark := maxf(1.0 - near / 5.0, 0.0) * 1.3 # close round the slabs
			dark = maxf(dark, clampf(2.5 - cast * 0.8, 0.0, 2.2)) if cast < 3.2 else dark
			if near < 1.5:
				dark = 3.0
			var n := int(dark) + (1 if _dith(x, y, dark - int(dark)) else 0)
			if n > 0:
				var c := _backdrop.get_pixel(x, y)
				var k: float = [1.0, 0.87, 0.74, 0.58][mini(n, 3)]
				_ground.set_pixel(x, y, Color(c.r * k, c.g * k, c.b * minf(1.0, k * 1.08)))


## How far (x, y) lies outside the board's outline, in art pixels along the ground; 0 inside.
func _off_board(x: float, y: float) -> float:
	var a := (x + 0.5 - _ox) / HW
	var e := (y + 0.5 - _oy) / HH
	var u := (a + e) / 2.0
	var v := (e - a) / 2.0
	return Vector2(maxf(maxf(-u, u - board.w), 0.0), maxf(maxf(-v, v - board.h), 0.0)).length() * HW


## The middle of cell c's top face, art pixels.
func _center(c: int) -> Vector2i:
	var p := _at(c % board.w + 0.5, c / board.w + 0.5)
	return Vector2i(roundi(p.x), roundi(p.y))


## Cell under a point in this control's coordinates, or -1.
func cell_at(pos: Vector2) -> int:
	if board == null:
		return -1
	var b := (pos - _disp_pos) / _disp_scale
	var a := (b.x - _ox) / HW
	var e := (b.y - _oy) / HH
	var u := (a + e) / 2.0
	var v := (e - a) / 2.0
	if u < 0 or v < 0 or u >= board.w or v >= board.h:
		return -1
	return int(v) * board.w + int(u)


## The middle of cell c in this control's coordinates.
func center_of(c: int) -> Vector2:
	return _disp_pos + (Vector2(_center(c)) + Vector2(0.5, 0.5)) * _disp_scale


# ---------- state ----------

func show_state(b: Rules.Board, state: PackedByteArray) -> void:
	var fresh := b != board
	board = b
	hp = state
	if fresh:
		_new_board()
	if _restore_t0 > 0.0 and not Rules.is_won(board, hp):
		_restore_t0 = -10.0
	_build_objs()
	_sync_tray()
	if fresh:
		_layout()


func _new_board() -> void:
	_hover = -1
	_ghost.clear()
	_events.clear()
	_cues.clear()
	for l in [_lanes, _scorches, _bolts, _forks, _parts, _spirits, _lights]:
		l.clear()
	_freeze_until = 0.0
	_restore_t0 = -10.0
	_hint = -1
	_held = -1
	var n := board.w * board.h
	_ph.resize(n)
	_dir.resize(n)
	for c in n:
		_ph[c] = randf() * 6.0
		_dir[c] = 1 if randf() < 0.5 else -1
	_lay_slabs()
	_place_board()
	_wipe_t0 = _now()


## Which slab lies on each cell: about half are plain, no marked one lies beside its like, and a level always has the same.
func _lay_slabs() -> void:
	_slab_of.resize(board.w * board.h)
	for c in _slab_of.size():
		var k: int = [0, 1, 0, 2][absi(hash("%s %d" % [board.id, c * 7919])) / 64 % 4]
		if k > 0 and ((c % board.w > 0 and _slab_of[c - 1] == k) or (c >= board.w and _slab_of[c - board.w] == k)):
			k = 0
		_slab_of[c] = k


func _build_objs() -> void:
	_palette_cells.clear()
	if Rules.palette_left(board, hp) > 0:
		for c in board.w * board.h:
			if Rules.can_palette(board, hp, c):
				_palette_cells.append(c)
	_objs.resize(board.w * board.h)
	for c in board.w * board.h:
		var old = _objs[c]
		var jolt: float = old.jolt if old != null else 0.0
		_objs[c] = null
		if board.blocked[c] or Rules.is_taped(board, hp, c):
			_objs[c] = {"kind": "rock", "jolt": jolt, "ph": _ph[c]}
			continue
		var t := Rules.tile_on(board, hp, c)
		if t < 0:
			continue
		if Rules.is_original(board, t):
			_objs[c] = {"kind": "sealed", "jolt": jolt, "ph": _ph[c]}
			continue
		var m := Rules.mask_of(board, hp, t)
		var cols: Array[int] = []
		for k in 6:
			if m & (1 << k):
				cols.append(k)
		var shell := not Rules.is_added(board, t) and hp[t] >= 2
		# The outside is what counts now: `cols` (the shell, the glow) is the colour the stone matches. The stone
		# seen inside is left when the shell bursts (a pure puzzle: everything can be read from the start).
		var inner := [board.under_color[t]] if shell else cols
		_objs[c] = {"kind": "crystal", "cols": cols, "shell": shell, "inner": inner, "jolt": jolt, "ph": _ph[c], "dir": _dir[c]}


func _sync_tray() -> void:
	if _tray == null or board == null:
		return
	var has_tools := board.tape > 0 or board.palette > 0
	_tray.visible = has_tools
	if has_tools:
		_tray.set_state(board.tape, Rules.tape_left(board, hp), board.palette, Rules.palette_left(board, hp), armed_tool, interactive)


## Stones are still standing until the lightning reaches them.
func is_busy() -> bool:
	return not _ghost.is_empty()


func cues_pending() -> bool:
	return not _cues.is_empty()


## Dim the board (true) or let it come back (false): it can no longer be cleared.
func set_dry(on: bool) -> void:
	if _dry_tween:
		_dry_tween.kill()
	_dry_tween = create_tween()
	_dry_tween.tween_method(func(v: float): _dry = v, _dry, 1.0 if on else 0.0, DRY_IN if on else DRY_OUT)


func reset_dry() -> void:
	if _dry_tween:
		_dry_tween.kill()
	_dry = 0.0


func dry_amount() -> float:
	return _dry


## Every stone gives one shake at once: the board is stuck.
func play_jolt() -> void:
	for o in _objs:
		if o != null:
			o.jolt = 0.5


func set_hint(c: int) -> void:
	_hint = c


func set_guide(c: int) -> void:
	_guide = c


func set_cursor(c: int) -> void:
	cursor = c


func set_armed_tool(kind: String) -> void:
	if armed_tool == kind:
		return
	armed_tool = kind
	_held = -1
	_sync_tray()


## The kind of region the board lies in: its scene and its weather.
func set_chapter_mood(kind: String) -> void:
	_kind = kind
	if not _backdrops.has(kind):
		_backdrops[kind] = _make_backdrop(kind)
	_backdrop = _backdrops[kind]
	_ground = null


## Undo back to `moves` moves (the ceramic truck kept tiles per move; nothing to trim here).
func trim(_moves: int) -> void:
	pass


## Stop what a strike is still playing (undo, restart): stones are simply there or gone as the state says.
func settle() -> void:
	_ghost.clear()
	_events.clear()
	_cues.clear()
	_freeze_until = 0.0
	_held = -1
	_restore_t0 = -10.0


func _later(delay: float, fn: Callable) -> void:
	_events.append({"at": _now() + delay * pace, "fn": fn})


func _cue(delay: float, sound: String, pitch := 1.0) -> void:
	_cues.append({"at": _now() + delay * pace, "sound": sound, "pitch": pitch})


# ---------- strikes ----------

## Play the strike on `cell` freeing `hits`. Call it with the state from before the strike, then show the
## state after: the stones that break stay standing until the lightning reaches them. Returns the seconds
## until they have broken.
func play_lift(cell: int, hits: Array, _sounds: Array = [], move := 1) -> float:
	for t in hits:
		var c := _cell_of_tile(t)
		if c >= 0 and _objs[c] != null:
			_ghost[c] = _objs[c].duplicate()
	_strike(cell, hits, move)
	return (BREAK_AT + 0.05) * pace


## A strike that frees nothing: the lightning lands, the stones it reached shudder.
func play_fizzle(cell: int) -> void:
	_strike(cell, [])


## The palette takes a coat from each of `sources` and sets a mixed stone down on `cell`.
func play_palette(cell: int, sources: Array, _sounds: Array = []) -> float:
	var end := 0.0
	for i in sources.size():
		var t: int = sources[i]
		var c := _cell_of_tile(t)
		if c < 0 or _objs[c] == null:
			continue
		var o: Dictionary = _objs[c].duplicate()
		_ghost[c] = o
		var d := 0.06 * i
		end = maxf(end, d)
		_later(d, func():
			_ghost.erase(c)
			_shatter(c, o))
	_cue(0.0, "palette")
	var at := _center(cell)
	_later(end + 0.08, func(): _burst(at.x, at.y - 4, [GOLD, WHITE], 10, 40))
	return (end + 0.1) * pace


func _cell_of_tile(t: int) -> int:
	return t - board.off_add if Rules.is_added(board, t) else board.tile_cell[t]


func _strike(c: int, hits: Array, move := 1) -> void:
	var pr = Rules.probe(board, hp, c)
	_held = -1
	if pr == null:
		return
	var hit := not hits.is_empty()
	var at := _center(c)
	var x := at.x
	var y := at.y
	var w := board.w
	_cue(0.0, "s_bolt", 1.0 if hit else 0.92)
	_cue(0.05, "s_fork")
	_add_bolt(x + roundi((randf() - 0.5) * FW * 0.3), -4, x, y, 0.34, 0.13, 7, true, 4)
	_flash = 0.16 if hit else 0.08 # the light below does most of it now
	_light(x, y - 4, 1.0 if hit else 0.75, 58.0, 0.42, BOLT_GLOW)
	_shake = maxf(_shake, 0.5 if hit else 0.3)
	_burst(x, y, [BOLT_CORE, BOLT_GLOW, BOLT_DEEP], 18, 80)
	_scorches.append({"c": c, "t0": _now(), "life": 3.0})
	# only the rays that reach a stone are shown; one that runs off the board or into a wall shows nothing
	var live := []
	for ray in pr.rays:
		if ray.tile >= 0:
			live.append(ray)
	var lane_cells := [[c, 0.0]]
	for ray in live:
		var dv: Vector2i = Rules.DIRS[ray.dir]
		var qx := c % w + dv.x
		var qy := c / w + dv.y
		var n := 1
		while qx >= 0 and qy >= 0 and qx < w and qy < board.h:
			var cc := qy * w + qx
			if board.blocked[cc]:
				break
			lane_cells.append([cc, 0.02 + n * 0.018])
			if cc == ray.end:
				break
			qx += dv.x
			qy += dv.y
			n += 1
	_lanes.append({"cells": lane_cells, "t0": _now(), "life": 0.8 if hit else 0.45, "col": LANE})
	_later(0.07, func(): _send_forks(c, live, hits))
	_later(BREAK_AT, func(): _break(hits, move))


func _send_forks(c: int, live: Array, hits: Array) -> void:
	if board == null:
		return
	var at := _center(c)
	for ray in live:
		var is_hit: bool = hits.has(ray.tile)
		var e := _center(ray.end)
		var L := Vector2(e - at).length()
		var arrive := minf(0.12, 0.035 + L / 1400.0)
		_forks.append({"x1": at.x, "y1": at.y, "x2": e.x, "y2": e.y, "t0": _now(), "grow": arrive, "life": 0.5 if is_hit else 0.28,
			"strong": is_hit, "jag_at": -1.0, "pts": [], "twig": []})
		var end: int = ray.end
		_later(arrive / pace, func():
			var o = _ghost.get(end, _objs[end] if end < _objs.size() else null)
			if o == null:
				return
			if not is_hit:
				o.jolt = 0.5
				_burst(e.x, e.y - 2, [Color("#ffe8b0"), Color("#c89040")], 8, 50)
				_light(e.x, e.y - 4, 0.45, 18.0, 0.22, Color("#ffe8b0"))
			else:
				_light(e.x, e.y - 6, 0.8, 26.0, 0.3, BOLT_CORE)
				_add_bolt(e.x, e.y, e.x + roundi((randf() - 0.5) * 2.0), e.y - _ch + _sink + 1, 0.25, 0.25, 3, false, 0)
				_burst(e.x, e.y, [BOLT_CORE, BOLT_GLOW], 10, 50))


func _break(hits: Array, move := 1) -> void:
	if hits.is_empty():
		_cue(0.0, "s_fizzle")
		_shake = 0.6
		return
	var spirit_sound := false
	var freed := [] # the colours freed, once each
	for t in hits:
		var c := _cell_of_tile(t)
		var o = _ghost.get(c)
		_ghost.erase(c)
		if o == null:
			continue
		var at := _center(c)
		var my := at.y - 6
		if o.kind == "sealed":
			_shatter(c, o)
			_shake = 1.2
			_cue(0.0, "s_curse")
			_light(at.x, my, 1.0, 46.0, 0.9, SEAL[2])
			for i in 40:
				var a := randf() * TAU
				var v := 15.0 + randf() * 40.0
				var cols := [Color("#3a1a4a"), Color("#24102e"), Color("#160a1c")] if i % 3 else [SEAL[3], SEAL[2], SEAL[1]]
				_spawn({"x": at.x, "y": my, "vx": cos(a) * v, "vy": -20.0 - randf() * 40.0, "size": 2 + randi() % 2, "life": 1.2 + randf(), "cols": cols, "curl": 30.0})
		elif o.kind == "crystal" and o.shell:
			# first hit: the shell bursts, the stone inside stays (now its under colour)
			var shell_only: Dictionary = o.duplicate()
			shell_only.shell_only = true
			_shatter(c, shell_only)
			_cue(0.0, "s_shatter", 1.15)
			_burst(at.x, my, [WHITE, SPIRIT[o.cols[0]][2], SPIRIT[o.cols[0]][1]], 20, 70)
		elif o.kind == "crystal":
			_shatter(c, o)
			_cue(0.0, "s_shatter")
			spirit_sound = true
			var cols: Array = o.cols
			for i in cols.size():
				var col: Array = SPIRIT[cols[i]]
				var ox := (3 if i else -3) if cols.size() > 1 else 0
				_burst(at.x + ox, my, [col[3], col[2], col[1]], 14, 70)
				_spirit(at.x + ox, my, col)
				if not freed.has(cols[i]):
					freed.append(cols[i])
	if spirit_sound:
		_cue(0.15, "s_spirit")
	var step: int = TUNE[mini(move - 1, TUNE.size() - 1)]
	for i in freed.size():
		_note(0.08 + 0.07 * i, freed[i], step + 2 * i)


## A spirit's note: the voice of its colour, `step` steps up the pentatonic.
func _note(delay: float, colour: int, step: int) -> void:
	var semitones: int = 12 * floori(step / 5.0) + PENTA[posmod(step, 5)]
	_cue(delay, "note_" + "abcdef"[colour], pow(2.0, semitones / 12.0))


## The board is cleared: a wave of light runs over the slabs, then the bright "done".
func play_restore() -> void:
	_restore_t0 = _now()
	var cells := []
	for c in board.w * board.h:
		cells.append([c, (c % board.w + c / board.w) * 0.04])
	_lanes.append({"cells": cells, "t0": _now(), "life": 1.2, "col": GOLD})
	_begin_finale()


## The clear: the last stones hang for a moment, then the tune climbs home, in the voices of the board's
## colours, and rests on A flat major. Not s_clear here: it opens with a low D, three octaves under the climb and a
## tritone from its key, and sinks without a third, which sounded like bad news (designer, 2026-12-31).
func _begin_finale() -> void:
	_freeze_until = Time.get_ticks_usec() / 1_000_000.0 + FINALE_HOLD * pace
	var voices := []
	for c in board.w * board.h:
		var tile := Rules.tile_on(board, board.init_hp, c)
		if tile < 0 or Rules.is_original(board, tile):
			continue
		var m := Rules.mask_of(board, board.init_hp, tile)
		for k in 6:
			if m & (1 << k) and not voices.has(k):
				voices.append(k)
	voices.sort()
	var climb := [0, 2, 3]
	for j in climb.size():
		_note(CLIMB_AT + CLIMB_EVERY * j, voices[j % voices.size()], climb[j])
	var chord := [0, 2, 3, 5]
	for j in chord.size():
		_note(CHORD_AT + CHORD_ROLL * j, 0 if j == 0 else 1, chord[j]) # a harp under, the celesta over it


# ---------- the frame ----------

func _process(_delta: float) -> void:
	var real := Time.get_ticks_usec() / 1_000_000.0
	if real < _freeze_until:
		_skipped = real - _last # the clock stands still
	var t := _now()
	var dt := minf(0.05, t - _last)
	_last = t
	if not _events.is_empty():
		var due := _events.filter(func(e): return e.at <= t)
		_events = _events.filter(func(e): return e.at > t)
		for e in due:
			e.fn.call()
	if not _cues.is_empty():
		var due := _cues.filter(func(q): return q.at <= t)
		_cues = _cues.filter(func(q): return q.at > t)
		for q in due:
			cue.emit(q.sound, q.pitch)
	if board == null or not is_visible_in_tree():
		return
	_render(t, dt)
	_tex.update(_img)
	_flash_rect.modulate.a = _flash
	_flash = maxf(0.0, _flash - dt * 4.0)


func _render(t: float, dt: float) -> void:
	var t_us := Time.get_ticks_usec()
	_tick_spirits(t, dt)
	_lights = _lights.filter(func(l): return t < l.t0 + l.life)
	_sx = 0
	_sy = 0
	if _shake > 0.0:
		_sx = roundi((randf() - 0.5) * _shake * 6.0)
		_sy = roundi((randf() - 0.5) * _shake * 4.0)
		_shake = maxf(0.0, _shake - dt * 2.5)
	_img.fill(LETTERBOX)
	if _ground == null:
		_cast_shadow()
	_img.blit_rect(_ground, Rect2i(0, 0, FW, FH), Vector2i(_sx, _sy))
	BoardScene.weather(_kind, t, _put)
	var rain := _rain_by_cell(t) if _kind == "coast" else {}
	_draw_rain(rain, -1)
	var order := _order()
	for c in order:
		var at := _center(c)
		var slab := _slabs[_slab_of[c]]
		_blend(slab, at.x - (slab.get_width() >> 1), at.y - _slab_top)
	_draw_floor(t)
	for c in order:
		_draw_rain(rain, c) # over the stones behind it, and behind those in front
		var o = _ghost.get(c, _objs[c])
		if o == null:
			continue
		if o.jolt > 0.0:
			o.jolt = maxf(0.0, o.jolt - dt * 2.5)
		_draw_obj(o, c, t)
		if not _lights.is_empty():
			_rim(o, c, t)
	_draw_rain(rain, board.w * board.h)
	for l in _lights:
		_light_pass(l, t)
	_draw_marks(t)
	_draw_parts(t, dt)
	_draw_forks(t)
	_draw_bolts(t)
	if _dry > 0.01:
		_img.blend_rect(_shade_img(int(round(_dry * DRY_SHADE))), Rect2i(0, 0, FW, FH), Vector2i.ZERO)
	render_usec = Time.get_ticks_usec() - t_us
	var wipe := 1.0 - (t - _wipe_t0) / WIPE
	if wipe > 0.0:
		_img.blend_rect(_shade_img(mini(16, ceili(wipe * 16.0))), Rect2i(0, 0, FW, FH), Vector2i.ZERO)


## The rain's drops by where they land: a cell, or the ground behind the board (-1) or before it (w * h).
func _rain_by_cell(t: float) -> Dictionary:
	var out := {}
	for d in BoardScene.rain(t):
		var c := -1
		if _off_board(d.x, d.y) > 0.0 and _off_board(d.x, d.y - SLAB_DEEP - 1) == 0.0:
			d.y += SLAB_DEEP + 1 # not on the slabs' sides, but on the ground at their foot
		var a := (d.x + 0.5 - _ox) / HW
		var e := (d.y + 0.5 - _oy) / HH
		var u := (a + e) / 2.0
		var v := (e - a) / 2.0
		if u >= board.w or v >= board.h:
			c = board.w * board.h
		elif u >= 0.0 and v >= 0.0:
			c = int(v) * board.w + int(u)
		if not out.has(c):
			out[c] = []
		out[c].append(d)
	return out


func _draw_rain(rain: Dictionary, c: int) -> void:
	for d in rain.get(c, []):
		BoardScene.drop(d, _put, c >= 0 and c < board.w * board.h)


## Cells back to front.
func _order() -> Array:
	var out := range(board.w * board.h)
	var w := board.w
	out.sort_custom(func(a, b):
		var da: int = a % w + a / w
		var db: int = b % w + b / w
		return da < db or (da == db and a < b))
	return out


func _put(x: int, y: int, col: Color) -> void:
	x += _sx
	y += _sy
	if x >= 0 and y >= 0 and x < FW and y < FH:
		_img.set_pixel(x, y, col)


func _blend(src: Image, x: int, y: int, h := -1) -> void:
	_img.blend_rect(src, Rect2i(0, 0, src.get_width(), src.get_height() if h < 0 else h), Vector2i(x + _sx, y + _sy))


# ---------- light ----------

## A light for a moment: strength s (about 0..1), reaching r art pixels.
func _light(x: float, y: float, s: float, r: float, life: float, tint: Color) -> void:
	_lights.append({"x": x, "y": y, "t0": _now(), "life": life, "r": r, "s": s, "tint": tint, "follow": null})


## How bright light l is now: it fades fast and flickers while it is strong.
func _light_now(l: Dictionary, t: float) -> float:
	var k: float = 1.0 - (t - l.t0) / l.life
	if k <= 0.0:
		return 0.0
	var i: float = l.s * pow(k, 1.5)
	if k > 0.6:
		i *= 0.8 + 0.2 * randf()
	return i


func _light_pos(l: Dictionary) -> Vector2:
	if l.follow != null:
		return Vector2(l.follow.hx, l.follow.hy)
	return Vector2(l.x, l.y)


## The frame's pixels round a light step up toward its colour: up to two shades, dithered between them.
## Flattened 2:1 like the board, so the pool lies on the ground.
func _light_pass(l: Dictionary, t: float) -> void:
	var i := _light_now(l, t)
	if i < 0.05:
		return
	var p := _light_pos(l)
	var rx: float = l.r
	var ry: float = l.r * 0.55
	var tint: Color = l.tint
	var cx := roundi(p.x) + _sx
	var cy := roundi(p.y) + _sy
	var x0 := maxi(0, cx - int(rx))
	var x1 := mini(FW - 1, cx + int(rx))
	var y0 := maxi(0, cy - int(ry))
	var y1 := mini(FH - 1, cy + int(ry))
	for y in range(y0, y1 + 1):
		var dy := (y - cy) / ry
		for x in range(x0, x1 + 1):
			var dx := (x - cx) / rx
			var d2 := dx * dx + dy * dy
			if d2 >= 1.0:
				continue
			var v := i * (1.0 - sqrt(d2)) * 2.4 # 0..2.4 shades
			var step := int(v)
			if BAYER[y & 3][x & 3] < (v - step) * 16.0:
				step += 1
			if step <= 0:
				continue
			_img.set_pixel(x, y, _img.get_pixel(x, y).lerp(tint, 0.28 if step == 1 else 0.55))


## A stone near a light catches it on its rim: the side facing the light, and its top.
func _rim(o: Dictionary, c: int, t: float) -> void:
	var at := _center(c)
	var cx := at.x
	var cy := at.y + 1
	var best := 0.0
	var lx := 0.0
	var tint := WHITE
	for l in _lights:
		var p := _light_pos(l)
		var d := Vector2((p.x - cx) / l.r, (p.y - (cy - 6)) / (l.r * 0.55)).length()
		var f := _light_now(l, t) * (1.4 - d)
		if f > best:
			best = f
			lx = p.x
			tint = l.tint
	if best < 0.15:
		return
	var jx := roundi(sin(o.jolt * 50.0) * o.jolt * 3.0) if o.jolt > 0.0 else 0
	var x0: int
	var y0: int
	var max_y := 100000
	if o.kind == "crystal":
		if o.get("shell_only", false):
			return
		x0 = cx - (_cw >> 1) + jx
		y0 = cy + _sink - _ch
		max_y = cy + 1
	else:
		var img := _sealed if o.kind == "sealed" else _rock
		x0 = cx - (img.get_width() >> 1) + jx
		y0 = cy + 2 - img.get_height()
	var e: Dictionary = _edges[o.kind]
	var pts: Array = e.top.duplicate()
	if lx < cx - 2:
		pts.append_array(e.left)
	elif lx > cx + 2:
		pts.append_array(e.right)
	var amt := 0.6 if best > 0.5 else 0.35
	for q in pts:
		var x: int = x0 + q.x + _sx
		var y: int = y0 + q.y
		if y > max_y:
			continue
		y += _sy
		if x >= 0 and y >= 0 and x < FW and y < FH:
			_img.set_pixel(x, y, _img.get_pixel(x, y).lerp(tint, amt))


# ---------- floor light ----------

## Light on a cell's top face: a fraction k of its pixels, dithered.
func _shade_top(c: int, k: float, col: Color) -> void:
	var n := clampi(int(ceil(k * 16.0)), 0, 16)
	if n == 0:
		return
	var at := _center(c)
	var px := at.x & 3
	var py := at.y & 3
	var key := "top%d,%d,%d,%s" % [px, py, n, col.to_html()]
	var im := _stamp(key, TW, TH, func(im: Image):
		for j in TH:
			for i in TW:
				if _in_top(i, j, 0.82) and BAYER[(py - HH + j) & 3][(px - HW + i) & 3] < n:
					im.set_pixel(i, j, col))
	_blend(im, at.x - HW, at.y - HH)


func _draw_floor(t: float) -> void:
	_lanes = _lanes.filter(func(l): return t < l.t0 + l.life)
	for l in _lanes:
		var age: float = t - l.t0
		for cd in l.cells:
			var d: float = cd[1]
			if age >= d:
				_shade_top(cd[0], 0.5 * (1.0 - (age - d) / (l.life - d)), l.col)
	_scorches = _scorches.filter(func(s): return t < s.t0 + s.life)
	for s in _scorches:
		var at := _center(s.c)
		var kq := int(ceil((1.0 - (t - s.t0) / s.life) * 20.0))
		var px := at.x & 3
		var py := at.y & 3
		var im := _stamp("scorch%d,%d,%d" % [px, py, kq], 23, 11, func(im: Image):
			var k := kq / 20.0
			for j in range(-5, 6):
				for i in range(-11, 12):
					var r := Vector2(i / 11.0, j / 5.0).length()
					if r <= 1.0 and _dith(px + i, py + j, k * (1.0 - r) * 1.6):
						im.set_pixel(i + 11, j + 5, Color("#3a2a20") if r < 0.35 and k > 0.7 else Color("#17151a")))
		_blend(im, at.x - 11, at.y - 5)
	# each spirit's colour glowing on the slab round its stone, breathing
	for c in _objs.size():
		var o = _ghost.get(c, _objs[c])
		if o == null or o.kind == "rock":
			continue
		var at := _center(c)
		var cols: Array = [SEAL] if o.kind == "sealed" else o.cols.map(func(k): return SPIRIT[k])
		var bq := int(round((0.22 + 0.06 * sin(t * 1.8 + o.ph)) * 50.0))
		var px := at.x & 3
		var py := at.y & 3
		var key := "glow%d,%d,%d,%s" % [px, py, bq, str(o.cols) if o.kind == "crystal" else "seal"]
		var im := _stamp(key, 25, 13, func(im: Image):
			var br := bq / 50.0
			for j in range(-6, 7):
				for i in range(-12, 13):
					var r := Vector2(i / 12.0, j / 5.5).length()
					if r > 1.0 or r < 0.5:
						continue
					if _dith(px + i, py + j, br * (1.0 - r) * 2.2):
						im.set_pixel(i + 12, j + 6, cols[(i + j + 99) % cols.size()][1]))
		_blend(im, at.x - 12, at.y - 6)
	# the pointer (or a finger held down) over an empty cell, and the stones it would break
	var live := interactive and not _dry > 0.5
	var tool := _drag_kind if _drag_kind != "" else armed_tool
	if tool != "":
		if not live:
			return
		var target := _tool_target()
		if tool == "palette":
			for cell in _palette_cells:
				_shade_top(cell, 0.5 if cell == target else 0.18, GOLD)
				_outline(cell, GOLD)
		elif target >= 0 and Rules.can_tape(board, hp, target):
			var pos := _center(target)
			_shade_top(target, 0.18, GOLD)
			_blend(_rock_preview, pos.x - (_rock.get_width() >> 1), pos.y + 2 - _rock.get_height())
			if show_sight:
				_draw_blocked_lanes(target)
	else:
		var c := _held if _held >= 0 else _hover
		if c >= 0 and live and Rules.probe(board, hp, c) != null:
			_shade_top(c, 0.5 if _held >= 0 else 0.25, HOVER)
	var sc := _sight_cell()
	if sc >= 0:
		_sight_floor(sc)


func _tool_target() -> int:
	if _drag_kind != "":
		return _drag_cell
	if cursor >= 0:
		return cursor
	return _held if _held >= 0 else _hover


## A stone cuts sight only if an empty strike cell faces a tile across it.
## Trace back from each visible tile to the last open square on the other side.
func _blocked_lanes(c: int) -> Array[Vector2i]:
	var lanes: Array[Vector2i] = []
	var origin := Vector2i(c % board.w, c / board.w)
	var bounds := Rect2i(0, 0, board.w, board.h)
	for ray in Rules.probe(board, hp, c).rays:
		if ray.tile < 0:
			continue
		var step := Rules.DIRS[ray.dir]
		var p := origin - step
		var source := -1
		while bounds.has_point(p) and Rules.is_empty(board, hp, p.y * board.w + p.x):
			source = p.y * board.w + p.x
			p -= step
		if source >= 0:
			lanes.append(Vector2i(source, ray.end))
	return lanes


func _draw_blocked_lanes(c: int) -> void:
	var at := _center(c)
	for lane in _blocked_lanes(c):
		var src := _center(lane.x)
		var dst := _center(lane.y)
		var dir := (src - at).sign()
		# A bright incoming line stops at a gold bar. Dots lead to the hidden tile.
		var stop := at + dir * Vector2i(9, 5)
		_line(src.x, src.y + 1, stop.x, stop.y + 1, STONE_LO)
		_line(src.x, src.y, stop.x, stop.y, BOLT_CORE)
		var cross := dir * Vector2i(4, -2)
		for dy in [-1, 1, 0]:
			_line(stop.x - cross.x, stop.y - cross.y + dy, stop.x + cross.x, stop.y + cross.y + dy, GOLD if dy == 0 else LETTERBOX)
		for x in range(8, absi(dst.x - at.x), 4):
			_put(at.x - dir.x * x, at.y - dir.y * (x / 2), BOLT_CORE)


## What a strike on c would do to the stones it reaches: [{cell, breaks, col}], col = the colour (SPIRIT
## row) that pairs it, or its own when it reaches the stone alone and leaves it standing.
func sight_targets(c: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pr = Rules.probe(board, hp, c)
	if pr == null:
		return out
	for ray in pr.rays:
		if ray.tile < 0:
			continue
		var own := Rules.mask_of(board, hp, ray.tile)
		var shared := 0
		for other in pr.rays:
			if other.tile >= 0 and other.dir != ray.dir:
				shared |= own & Rules.mask_of(board, hp, other.tile)
		var o = _objs[ray.end]
		var col: Array = SEAL
		if o == null or o.kind != "sealed":
			var bits := shared if shared else own
			var k := 0
			while k < SPIRIT.size() - 1 and not (bits & (1 << k)):
				k += 1
			col = SPIRIT[k]
		out.append({"cell": ray.end, "breaks": shared != 0, "col": col})
	return out


## The cell whose lines of sight are shown (-1: none).
func _sight_cell() -> int:
	if not show_sight or not interactive or _dry > 0.5 or _drag_kind != "" or armed_tool != "":
		return -1
	var c := cursor if cursor >= 0 else (_held if _held >= 0 else _hover)
	return c if c >= 0 and Rules.probe(board, hp, c) != null else -1


## Under the stones: the slab of each stone the strike would break, ringed in its colour.
func _sight_floor(c: int) -> void:
	for s in sight_targets(c):
		if s.breaks:
			_shade_top(s.cell, 0.35, s.col[2])
			_outline(s.cell, s.col[2])


## Over the stones: a line from the struck cell to each stone it reaches (designer, 2026-12-24: show which
## stones pair up and break, not the floor the light crosses). Solid = breaks; short dashes = reached alone, stays.
func _sight_lines(c: int) -> void:
	var lift := Vector2i(0, 4) # both ends off the floor alike, so the lines run straight along the lanes
	var from := _center(c) - lift
	for s in sight_targets(c):
		var to := _center(s.cell) - lift
		if s.breaks:
			_line(from.x, from.y + 1, to.x, to.y + 1, s.col[0])
			_line(from.x, from.y - 1, to.x, to.y - 1, s.col[2])
			_line(from.x, from.y, to.x, to.y, s.col[3])
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i.ZERO]:
				_put(to.x + d.x, to.y + d.y, WHITE)
		else:
			var n := maxi(absi(to.x - from.x), 1)
			for i in range(3, n, 5): # short dashes
				for j in 2:
					var p := Vector2(from).lerp(Vector2(to), float(i + j) / n).round()
					_put(int(p.x), int(p.y) + 1, s.col[0])
					_put(int(p.x), int(p.y), s.col[2])
	_put(from.x, from.y, WHITE)


## The cursor, the hint and the first boards' guide: drawn over the stones.
func _draw_marks(t: float) -> void:
	var sc := _sight_cell()
	if sc >= 0:
		_sight_lines(sc)
	if _hint >= 0 and _hint < _objs.size():
		_shade_top(_hint, 0.3 + (0.2 if fmod(t, 0.9) < 0.45 else 0.0), GOLD)
		_outline(_hint, GOLD)
	if _guide >= 0 and _guide < _objs.size() and interactive:
		# a small bolt-white arrow bobbing over the cell: strike here
		var at := _center(_guide)
		var bob := 1 if fmod(t, 0.8) < 0.4 else 0
		_shade_top(_guide, 0.25 if bob else 0.4, HOVER)
		var rows := [5, 3, 1]
		for r in rows.size():
			for i in rows[r]:
				_put(at.x - (rows[r] >> 1) + i, at.y - 14 + bob + r, BOLT_CORE)
		for r in 3:
			_put(at.x, at.y - 17 + bob + r, BOLT_CORE)
	if cursor >= 0 and cursor < _objs.size():
		_outline(cursor, GOLD)


## A cell's top face outlined (its four edges).
func _outline(c: int, col: Color) -> void:
	var at := _center(c)
	var top := Vector2i(at.x, at.y - HH)
	var right := Vector2i(at.x + HW - 1, at.y)
	var bottom := Vector2i(at.x, at.y + HH - 1)
	var left := Vector2i(at.x - HW + 1, at.y)
	_line(top.x, top.y, right.x, right.y, col)
	_line(right.x, right.y, bottom.x, bottom.y, col)
	_line(bottom.x, bottom.y, left.x, left.y, col)
	_line(left.x, left.y, top.x, top.y, col)


# ---------- stones ----------

var _collect = null   ## an Array while a stone's pixels are gathered for its shatter, else null


func _opix(x: int, y: int, col: Color) -> void:
	if _collect != null:
		_collect.append([x, y, col])
	else:
		_put(x, y, col)


func _draw_obj(o: Dictionary, c: int, t: float) -> void:
	var at := _center(c)
	var cx := at.x
	var cy := at.y + 1
	var jx := 0
	if o.jolt > 0.0:
		jx = roundi(sin(o.jolt * 50.0) * o.jolt * 3.0)
	var gather := _collect != null
	if o.kind == "crystal":
		if not gather:
			_blend(_hole, cx - 10, cy - 4)
		var x0 := cx - (_cw >> 1) + jx
		var y0 := cy + _sink - _ch
		if o.shell and not gather:
			_blend(_shell_of(o.cols[0])[0], cx + jx - SHELL.x, cy - SHELL_UP - SHELL.y)
		if not o.get("shell_only", false):
			_crystal(o, t, x0, y0, cy + 1)
		if not gather:
			var hr := int(floor(_hr))
			for x in range(-hr + 1, hr):
				_put(cx + x, cy + 2, STONE_LO if absf(x) > _hr - 3.0 else STONE_HI)
		if o.shell:
			_shell(o, t, cx + jx, cy - SHELL_UP)
	else:
		var img := _sealed if o.kind == "sealed" else _rock
		var x0 := cx - (img.get_width() >> 1) + jx
		var y0 := cy + 2 - img.get_height()
		_sprite(img, x0, y0)
		if o.kind == "sealed":
			var k := (sin(t * 3.0 + o.ph) + 1.0) / 2.0
			var col: Color = SEAL[3 if k > 0.66 else (2 if k > 0.33 else 1)]
			for p in _sealed_cracks:
				_opix(x0 + p.x, y0 + p.y, col)


## A thin shell of light all round a stone, in the colour the stone matches while it is on; the stone inside
## shows through. The film's tint lies behind the stone, so its own colour stays clear; this is the front. A glint runs round its rim.
func _shell(o: Dictionary, t: float, cx: int, cy: int) -> void:
	var im: Image = _shell_of(o.cols[0])[1]
	if _collect != null: # bursting: the rim flies apart in solid pieces
		for y in im.get_height():
			for x in im.get_width():
				var col := im.get_pixel(x, y)
				if col.a > 0.45:
					_collect.append([cx - SHELL.x + x, cy - SHELL.y + y, Color(col, 1.0)])
		return
	_blend(im, cx - SHELL.x, cy - SHELL.y)
	for i in 5:
		var a: float = o.dir * t * 1.2 + o.ph + i * 0.13
		_put(cx + roundi(cos(a) * SHELL.x), cy + roundi(sin(a) * SHELL.y), WHITE if i in [1, 2, 3] else SPIRIT[o.cols[0]][3])


func _shell_of(k: int) -> Array:
	if not _shells.has(k):
		var c: Array = SPIRIT[k]
		var im := Image.create_empty(SHELL.x * 2 + 1, SHELL.y * 2 + 1, false, Image.FORMAT_RGBA8)
		var film: Image = im.duplicate()
		for y in range(-SHELL.y, SHELL.y + 1):
			for x in range(-SHELL.x, SHELL.x + 1):
				var at := Vector2(x, y) / (Vector2(SHELL) + Vector2(0.4, 0.4))
				var r := at.length()
				if r > 1.0:
					continue
				var edge := (Vector2(absi(x) + 1, y) / (Vector2(SHELL) + Vector2(0.4, 0.4))).length() > 1.0 \
						or (Vector2(x, absi(y) + 1) / (Vector2(SHELL) + Vector2(0.4, 0.4))).length() > 1.0
				film.set_pixel(x + SHELL.x, y + SHELL.y, Color(c[1], 0.42))
				var col := Color(c[1], 0.0)
				if edge:
					col = Color(c[2] if y < 3 else c[1], 0.95)
				elif r > 0.72:
					col = Color(c[1], 0.5)
				if not edge and r > 0.6 and r < 0.8 and x < -1 and y < -2:
					col = Color(c[3], 0.85) # the gleam, high on the left
				im.set_pixel(x + SHELL.x, y + SHELL.y, col)
		_shells[k] = [film, im]
	return _shells[k]


## A sprite drawn whole (rows below max_y are under the ground), or gathered pixel by pixel.
func _sprite(img: Image, x0: int, y0: int, max_y := 100000) -> void:
	var h := mini(img.get_height(), max_y - y0 + 1)
	if _collect == null:
		_blend(img, x0, y0, h)
		return
	for y in h:
		for x in img.get_width():
			var col := img.get_pixel(x, y)
			if col.a > 0.5:
				_collect.append([x0 + x, y0 + y, col])


## The crystal's pixels, shaded by gas turning inside it (a mixed stone: two colours turning opposite ways).
func _crystal(o: Dictionary, t: float, x0: int, y0: int, max_y: int) -> void:
	var cols: Array = o.inner
	var two := cols.size() > 1
	var ph: float = o.ph
	var dir: float = o.dir
	var ax := 0.0
	var ay := 0.0
	var bx := 0.0
	var by := 0.0
	if two:
		# two clouds of gas chasing each other round the inside: each pixel takes the nearer cloud's colour,
		# the distance warped so the edge between them curls like smoke
		var a := ph + dir * t * 1.1
		var R := 2.6
		ax = _cw / 2.0 + cos(a) * R
		ay = _vis_mid + sin(a) * R * 1.5
		bx = _cw / 2.0 - cos(a) * R
		by = _vis_mid - sin(a) * R * 1.5
	for y in _ch:
		if y0 + y > max_y:
			break
		var row: Array = _cry[y]
		var sy := sin(y * 0.7 - t * 1.8 + ph * 1.7)
		for x in _cw:
			var s: int = row[x]
			if s == -1:
				continue
			if s == -2:
				_opix(x0 + x, y0 + y, OUTLINE)
				continue
			if s == -3:
				_opix(x0 + x, y0 + y, WHITE)
				continue
			var k: int = cols[0]
			if two:
				var warp := 1.1 * sin(x * 0.8 + y * 0.5 + t * 2.3) + 0.8 * sin(y * 0.9 - t * 1.7 + ph)
				k = cols[0] if Vector2(x - ax, y - ay).length() + warp < Vector2(x - bx, y - by).length() else cols[1]
			var n := sin(x * 1.1 + dir * t * 2.2 + ph) * sy + 0.5 * sin((x + y) * 0.9 + t * 3.0)
			var shade := clampi(s + (1 if n > 0.55 else (-1 if n < -0.45 else 0)), 0, 3)
			_opix(x0 + x, y0 + y, SPIRIT[k][shade])


## Shatter: the stone's own pixels, in 2x2 chunks, thrown out and bouncing on the slab.
func _shatter(c: int, o: Dictionary) -> void:
	var at := _center(c)
	_collect = []
	_draw_obj(o, c, _now())
	var px: Array = _collect
	_collect = null
	var chunks := {}
	for p in px:
		var key := Vector2i(p[0] >> 1, p[1] >> 1)
		if not chunks.has(key):
			chunks[key] = p
	for key in chunks:
		var p: Array = chunks[key]
		var x: int = p[0] & ~1
		var y: int = p[1] & ~1
		var v := 30.0 + randf() * 50.0
		_spawn({"x": x + 1.0, "y": y + 1.0, "vx": (x - at.x) * 4.0 + (randf() - 0.5) * 40.0, "vy": -v + (y - at.y) * 2.0, "ay": 260.0,
			"size": 2, "life": 1.1 + randf() * 0.6, "cols": [p[2]], "floor": at.y + 1 + randi() % 6 - 2, "blink": true})


# ---------- lightning ----------

func _jagged(x1: float, y1: float, x2: float, y2: float, rough: float, depth: int) -> Array:
	var pts := [Vector2(x1, y1), Vector2(x2, y2)]
	for d in depth:
		var nx := [pts[0]]
		for i in range(1, pts.size()):
			var a: Vector2 = pts[i - 1]
			var b: Vector2 = pts[i]
			var L := maxf(1.0, a.distance_to(b))
			var o := (randf() - 0.5) * L * rough * 2.0
			nx.append(Vector2((a.x + b.x) / 2.0 - (b.y - a.y) / L * o, (a.y + b.y) / 2.0 + (b.x - a.x) / L * o))
			nx.append(b)
		pts = nx
		rough *= 0.9
	return pts.map(func(p): return Vector2i(roundi(p.x), roundi(p.y)))


func _line(x0: int, y0: int, x1: int, y1: int, col: Color) -> void:
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var e := dx + dy
	for k in 2000:
		_put(x0, y0, col)
		if x0 == x1 and y0 == y1:
			break
		var e2 := 2 * e
		if e2 >= dy:
			e += dy
			x0 += sx
		if e2 <= dx:
			e += dx
			y0 += sy


func _polyline(pts: Array, n: int, col: Color, off := Vector2i.ZERO) -> void:
	for i in range(1, mini(n, pts.size())):
		var a: Vector2i = pts[i - 1] + off
		var b: Vector2i = pts[i] + off
		_line(a.x, a.y, b.x, b.y, col)


func _add_bolt(x1: int, y1: int, x2: int, y2: int, life: float, rough: float, depth: int, thick: bool, branches: int) -> void:
	var pts := _jagged(x1, y1, x2, y2, rough, depth)
	_bolts.append({"pts": pts, "t0": _now(), "life": life, "thick": thick})
	for k in branches:
		var b: Vector2i = pts[3 + randi() % maxi(1, pts.size() - 6)]
		var ang := atan2(y2 - y1, x2 - x1) + (randf() - 0.5) * 1.8
		var len := Vector2(x2 - x1, y2 - y1).length() * (0.08 + randf() * 0.15)
		_bolts.append({"pts": _jagged(b.x, b.y, b.x + cos(ang) * len, b.y + sin(ang) * len, 0.25, 3), "t0": _now(), "life": life * 0.6, "thick": false})


func _draw_bolts(t: float) -> void:
	_bolts = _bolts.filter(func(b): return t < b.t0 + b.life)
	for b in _bolts:
		var age: float = t - b.t0
		if age > b.life * 0.4 and int(age * 30.0) % 2:
			continue # flicker out
		var pts: Array = b.pts
		if b.thick and age < b.life * 0.6:
			for off in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				_polyline(pts, pts.size(), BOLT_GLOW, off)
		_polyline(pts, pts.size(), BOLT_CORE)


## Forks run along the slabs (diagonal on screen) from the struck cell, re-jagged every few frames.
func _draw_forks(t: float) -> void:
	_forks = _forks.filter(func(f): return t < f.t0 + f.grow + f.life)
	for f in _forks:
		var age: float = t - f.t0
		var k := minf(1.0, age / f.grow)
		var fade: float = (age - f.grow) / f.life
		if t - f.jag_at > 0.05:
			f.pts = _jagged(f.x1, f.y1, f.x2, f.y2, 0.09, 4)
			f.twig = _jagged(f.x1, f.y1, f.x2, f.y2, 0.16, 3)
			f.jag_at = t
		if fade > 0.5 and int(age * 24.0) % 2:
			continue
		var pts: Array = f.pts
		var n := maxi(2, ceili(pts.size() * k))
		if f.strong or fade < 0.3:
			for off in [Vector2i(0, -1), Vector2i(0, 1)]:
				_polyline(pts, n, BOLT_GLOW, off)
		_polyline(f.twig, maxi(2, ceili(f.twig.size() * k)), BOLT_DEEP)
		_polyline(pts, n, BOLT_CORE)
		if k < 1.0:
			var p: Vector2i = pts[n - 1]
			for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				_put(p.x + d.x, p.y + d.y, BOLT_CORE)
			if randf() < 0.6:
				_spawn({"x": p.x, "y": p.y, "vx": (randf() - 0.5) * 40.0, "vy": -20.0 - randf() * 40.0, "ay": 160.0, "life": 0.3, "cols": [BOLT_CORE, BOLT_GLOW, BOLT_DEEP]})


# ---------- particles and spirits ----------

## Square pixels that walk down a list of colours as they age.
func _spawn(p: Dictionary) -> void:
	var q := {"t0": _now(), "vx": 0.0, "vy": 0.0, "ax": 0.0, "ay": 0.0, "size": 1, "life": 1.0, "cols": [WHITE], "curl": 0.0,
		"ph": randf() * 6.0, "floor": 1e9, "blink": false}
	q.merge(p, true)
	q.x = float(q.x)
	q.y = float(q.y)
	_parts.append(q)


func _burst(x: int, y: int, cols: Array, n: int, sp := 70.0) -> void:
	for i in n:
		var a := randf() * TAU
		var v := sp * (0.3 + randf())
		_spawn({"x": x, "y": y, "vx": cos(a) * v, "vy": sin(a) * v - sp * 0.5, "ay": 180.0, "life": 0.4 + randf() * 0.4, "cols": cols})


func _draw_parts(t: float, dt: float) -> void:
	_parts = _parts.filter(func(p): return t < p.t0 + p.life)
	for p in _parts:
		var age: float = t - p.t0
		var k: float = age / p.life
		p.vx += p.ax * dt
		p.vy += p.ay * dt
		if p.curl != 0.0:
			p.vx += sin(age * 3.0 + p.ph) * p.curl * dt
		p.x += p.vx * dt
		p.y += p.vy * dt
		if p.y > p.floor and p.vy > 0.0:
			p.y = p.floor
			p.vy *= -0.3
			p.vx *= 0.5
		if p.blink and k > 0.75 and int(age * 20.0) % 2:
			continue
		var cols: Array = p.cols
		var col: Color = cols[mini(cols.size() - 1, int(k * cols.size()))]
		var s: int = p.size
		var x := roundi(p.x - s / 2.0) + _sx
		var y := roundi(p.y - s / 2.0) + _sy
		if s == 1:
			if x >= 0 and y >= 0 and x < FW and y < FH:
				_img.set_pixel(x, y, col)
		else:
			var r := Rect2i(x, y, s, s).intersection(Rect2i(0, 0, FW, FH))
			if r.has_area():
				_img.fill_rect(r, col)


## A spirit leaving its stone: pixel smoke spiralling up, light to dark, and a few bright motes.
func _spirit(x: int, y: int, col: Array) -> void:
	var sp := {"x": x, "y": y, "hx": float(x), "hy": float(y), "col": col, "t0": _now(), "dur": 1.0, "side": 1.0 if randf() < 0.5 else -1.0, "acc": 0.0}
	_spirits.append(sp)
	_lights.append({"x": x, "y": y, "t0": _now(), "life": 1.1, "r": 22.0, "s": 0.6, "tint": col[3], "follow": sp})
	for i in 6:
		_spawn({"x": x + (randf() - 0.5) * 6.0, "y": y, "vx": (randf() - 0.5) * 10.0, "vy": -25.0 - randf() * 30.0, "life": 1.4 + randf(), "cols": [col[3], col[2]], "curl": 30.0})


func _tick_spirits(t: float, dt: float) -> void:
	_spirits = _spirits.filter(func(s): return t < s.t0 + s.dur)
	for s in _spirits:
		var k: float = (t - s.t0) / s.dur
		s.acc += dt * 40.0
		var hx: float = s.x + cos(k * 9.0 * s.side) * 5.0 * (1.0 - k * 0.4)
		var hy: float = s.y - k * 34.0
		s.hx = hx
		s.hy = hy
		var col: Array = s.col
		while s.acc >= 1.0:
			s.acc -= 1.0
			_spawn({"x": hx + (randf() - 0.5) * 3.0, "y": hy, "vx": sin(k * 9.0) * 6.0 * s.side, "vy": -10.0 - randf() * 8.0, "size": 2 if randf() < 0.5 else 3,
				"life": 0.9 + randf() * 0.6, "cols": [col[3], col[2], col[2], col[1], col[0]], "curl": 25.0 * s.side})


# ---------- input ----------

## Mouse and touch work the same way: pressing an empty cell presses it in, and it stays pressed while
## held; letting go strikes it. Slide to another empty cell and that one is pressed instead; slide onto a
## stone or off the board and nothing happens (cancel). Clicks Godot makes up from touches are ignored here.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var c := cell_at(event.position)
		if event.pressed:
			_touching = true
			_touch_index = event.index
			_hover = c
			_hold(c)
		elif not event.pressed and _touching and event.index == _touch_index:
			_touching = false
			_hover = -1
			_let_go(c)
		accept_event()
	elif event is InputEventScreenDrag:
		if _touching and event.index == _touch_index:
			var c := cell_at(event.position)
			_hover = c
			_hold(c)
		accept_event()
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event() # a touch, already handled above
	elif event is InputEventMouseMotion:
		var c := cell_at(event.position)
		_hover = c
		if _mouse_down:
			_hold(c)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and armed_tool != "":
		tool_cancelled.emit()
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var c := cell_at(event.position)
		if event.pressed:
			_mouse_down = true
			_hold(c)
		elif _mouse_down:
			_mouse_down = false
			_let_go(c)
		accept_event()


func _hold(c: int) -> void:
	if armed_tool != "":
		_held = c if (c >= 0 and interactive and board != null) else -1
		return
	if c == _held:
		return
	_held = c if c >= 0 and interactive and board != null and Rules.probe(board, hp, c) != null else -1


func _let_go(c: int) -> void:
	if _held >= 0 and c == _held and interactive:
		cell_pressed.emit(c)
	_held = -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and not _touching and not _mouse_down:
		_hover = -1
		_held = -1


func _can_drop_tool(kind: String, c: int) -> bool:
	if c < 0 or not interactive or board == null:
		return false
	return Rules.can_tape(board, hp, c) if kind == "tape" else Rules.can_palette(board, hp, c)


func _on_tray_drag_started(kind: String, global_pos: Vector2, is_touch: bool) -> void:
	if armed_tool != "":
		tool_cancelled.emit()
	_update_drag(kind, global_pos, is_touch)


func _on_tray_drag_moved(kind: String, global_pos: Vector2, is_touch: bool) -> void:
	_update_drag(kind, global_pos, is_touch)


func _on_tray_drag_ended(kind: String, global_pos: Vector2, is_touch: bool, cancelled: bool) -> void:
	_update_drag(kind, global_pos, is_touch)
	var drop_c := -1 if cancelled else _drag_cell
	_drag_kind = ""
	_drag_cell = -1
	if drop_c >= 0:
		tool_dropped.emit(kind, drop_c)


func _update_drag(kind: String, global_pos: Vector2, is_touch: bool) -> void:
	_drag_kind = kind
	var local := get_global_transform_with_canvas().affine_inverse() * global_pos
	if is_touch:
		local.y -= TW * _disp_scale
	var c := cell_at(local)
	_drag_cell = c if _can_drop_tool(kind, c) else -1
