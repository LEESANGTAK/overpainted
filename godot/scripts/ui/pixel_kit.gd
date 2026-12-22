extends RefCounted
## The pixel-art look shared by every screen (2026-12-13): the 256x160 art-pixel frame and how it is fitted to
## the window, the Galmuri pixel font, the palette, bevelled slate buttons and panels drawn as tiny images
## (shown at the frame's whole-number scale with nearest filtering, so they stay on the pixel grid), pixel
## icons, and the soulstone pieces the menus reuse (crystal, slab, rock).
##
## Galmuri (github.com/quiple/galmuri, SIL OFL 1.1, fonts/Galmuri-OFL.txt): Galmuri11 is drawn for a 12 px em,
## Galmuri9 for 10 px. Their imports turn off antialiasing, hinting and oversampling: each glyph is rendered
## at its own size and scaled up with the frame like any sprite.

const FW := 256           ## the frame, art pixels (16:10, the Steam Deck's shape)
const FH := 160
const FONT := preload("res://fonts/Galmuri11.ttf")
const FONT_BOLD := preload("res://fonts/Galmuri11-Bold.ttf")
const FONT_SMALL := preload("res://fonts/Galmuri9.ttf")
const SIZE := 12
const SIZE_SMALL := 10

const INK := Color("#e8e4d8")
const DIM := Color("#8a8fa3")
const GOLD := Color("#e8c77a")
const BAD := Color("#ff9a6a")
const SHADOW := Color("#08080d")
const SLATE := Color("#2b2d3a")
const SLATE_HI := Color("#4a4d60")
const SLATE_LO := Color("#1d1e28")
const EDGE := Color("#15161d")
const LETTERBOX := Color("#090c14")

const SPIRIT := [ # each spirit: dark, mid, light, highlight (A..F)
	[Color("#6e1c1c"), Color("#c8402a"), Color("#ff8a4a"), Color("#ffd9a0")],
	[Color("#1b3a80"), Color("#3a78dc"), Color("#7cc0ff"), Color("#dcf4ff")],
	[Color("#7a4e10"), Color("#d29420"), Color("#ffd04a"), Color("#fff4b8")],
	[Color("#185c34"), Color("#36a656"), Color("#7ee68a"), Color("#dcffd4")],
	[Color("#5a1a6a"), Color("#a33cc0"), Color("#e080ff"), Color("#f8dcff")],
	[Color("#0f5a5a"), Color("#22a0a0"), Color("#66e0d8"), Color("#d8fff8")],
	[Color("#4a4d60"), Color("#8a8fa3"), Color("#c8ccd8"), Color("#ffffff")], # (6) an empty stone: the palette's
]
const PALE := 6
const OUTLINE := Color("#140c1c")
const STONE_HI := Color("#7a7f93")
const STONE_LO := Color("#3c3f4d")
const HOLE := Color("#0b0a10")
const BAYER := [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

## pixel icons, 10x10 grids of rects [x, y, w, h]
const ICON_RETURN := [[3, 1, 2, 1], [2, 2, 2, 1], [1, 3, 8, 2], [2, 5, 2, 1], [3, 6, 2, 1], [7, 5, 2, 2], [6, 7, 2, 1], [3, 8, 4, 1]]
const ICON_LOCK := [[3, 1, 4, 1], [2, 2, 1, 3], [7, 2, 1, 3], [1, 5, 8, 4], [4, 6, 2, 2]]
const ICON_CHECK := [[8, 2, 1, 1], [7, 3, 1, 1], [6, 4, 1, 1], [5, 5, 1, 1], [4, 6, 1, 1], [3, 5, 1, 1], [2, 4, 1, 1]]

static var _cache := {}


## Where the frame sits in `ctrl` and how big an art pixel is there: [position, scale] in ctrl's units.
## Whole screen pixels per art pixel keep every pixel the same size; under 1x it falls back to fractional.
static func fit(ctrl: Control) -> Array:
	var s := ctrl.get_viewport().get_final_transform().get_scale().x * ctrl.get_global_transform().get_scale().x
	if s <= 0.0:
		s = 1.0
	var raw := minf(ctrl.size.x * s / FW, ctrl.size.y * s / FH)
	var p := floorf(raw) if raw >= 1.0 else raw
	var k := p / s
	var disp := Vector2(FW, FH) * k
	return [(((ctrl.size - disp) / 2.0) * s).round() / s, k]


static func texture(im: Image) -> ImageTexture:
	return ImageTexture.create_from_image(im)


static func image(path: String) -> Image:
	if _cache.has(path):
		return _cache[path]
	var tex: Texture2D = load(path)
	var im := tex.get_image()
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	_cache[path] = im
	return im


## A 10x10 icon (or w x h) from rects, in one colour.
static func icon(rects: Array, col: Color, w := 10, h := 10) -> ImageTexture:
	var im := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for r in rects:
		im.fill_rect(Rect2i(r[0], r[1], r[2], r[3]), col)
	return texture(im)


## A bevelled box as a 9-slice: a dark edge, a lit top-left, a shadowed bottom-right, a flat fill.
static func bevel(fill: Color, hi: Color, lo: Color, edge := EDGE, pad := Vector4(6, 2, 6, 2)) -> StyleBoxTexture:
	var im := Image.create_empty(7, 7, false, Image.FORMAT_RGBA8)
	im.fill(edge)
	im.fill_rect(Rect2i(1, 1, 5, 5), fill)
	if hi.a > 0.0:
		im.fill_rect(Rect2i(1, 1, 5, 1), hi)
		im.fill_rect(Rect2i(1, 1, 1, 5), hi)
	if lo.a > 0.0:
		im.fill_rect(Rect2i(1, 5, 5, 1), lo)
		im.fill_rect(Rect2i(5, 1, 1, 5), lo)
	var sb := StyleBoxTexture.new()
	sb.texture = texture(im)
	sb.set_texture_margin_all(2)
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	return sb


## The focus mark: a one-pixel gold ring just outside the box.
static func ring(col := GOLD) -> StyleBoxTexture:
	var key := "ring" + col.to_html()
	if _cache.has(key):
		return _cache[key] # (kept: a box drawn in _draw must outlive the call)
	var im := Image.create_empty(5, 5, false, Image.FORMAT_RGBA8)
	im.fill(col)
	im.fill_rect(Rect2i(1, 1, 3, 3), Color(0, 0, 0, 0))
	var sb := StyleBoxTexture.new()
	sb.texture = texture(im)
	sb.set_texture_margin_all(1)
	sb.set_expand_margin_all(1)
	sb.draw_center = false
	_cache[key] = sb
	return sb


## A pixel toggle (14x8): a slot, and a knob on the left (off) or on the right and lit (on).
static func toggle(on: bool, enabled := true) -> ImageTexture:
	var im := Image.create_empty(14, 8, false, Image.FORMAT_RGBA8)
	im.fill_rect(Rect2i(0, 1, 14, 6), EDGE)
	im.fill_rect(Rect2i(1, 2, 12, 4), Color("#3a5fbf") if on and enabled else SLATE_LO)
	var kx := 7 if on else 0
	im.fill_rect(Rect2i(kx, 0, 7, 8), EDGE)
	im.fill_rect(Rect2i(kx + 1, 1, 5, 6), GOLD if on and enabled else DIM)
	im.fill_rect(Rect2i(kx + 1, 1, 5, 1), Color("#fff4b8") if on and enabled else Color("#b4b8c6"))
	return texture(im)


## The theme every pixel screen uses (set on its frame).
static func theme() -> Theme:
	if _cache.has("theme"):
		return _cache.theme
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = SIZE
	var normal := bevel(SLATE, SLATE_HI, SLATE_LO)
	var hover := bevel(Color("#363948"), Color("#5a5e74"), SLATE_LO)
	var pressed := bevel(SLATE_LO, SLATE_LO, SLATE, EDGE, Vector4(6, 3, 6, 1))
	var disabled := bevel(Color("#202129"), Color("#2b2d3a"), Color("#1a1b22"))
	for kind in ["Button", "CheckButton", "OptionButton"]:
		t.set_stylebox("normal", kind, normal)
		t.set_stylebox("hover", kind, hover)
		t.set_stylebox("pressed", kind, pressed)
		t.set_stylebox("hover_pressed", kind, pressed)
		t.set_stylebox("disabled", kind, disabled)
		t.set_stylebox("focus", kind, ring())
		t.set_color("font_color", kind, GOLD)
		t.set_color("font_hover_color", kind, Color("#fff4b8"))
		t.set_color("font_pressed_color", kind, GOLD)
		t.set_color("font_hover_pressed_color", kind, GOLD)
		t.set_color("font_focus_color", kind, Color("#fff4b8"))
		t.set_color("font_disabled_color", kind, Color(DIM, 0.6))
		t.set_constant("h_separation", kind, 4)
	t.set_icon("checked", "CheckButton", toggle(true))
	t.set_icon("unchecked", "CheckButton", toggle(false))
	t.set_icon("checked_disabled", "CheckButton", toggle(true, false))
	t.set_icon("unchecked_disabled", "CheckButton", toggle(false, false))
	t.set_icon("checked_mirrored", "CheckButton", toggle(true))
	t.set_icon("unchecked_mirrored", "CheckButton", toggle(false))
	t.set_color("font_color", "Label", INK)
	t.set_color("font_shadow_color", "Label", SHADOW)
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 1)
	t.set_constant("shadow_outline_size", "Label", 0)
	t.set_stylebox("panel", "PanelContainer", bevel(Color("#1f2029"), Color("#3a3d4e"), Color("#15161d"), EDGE, Vector4(10, 8, 10, 8)))
	_cache.theme = t
	return t


## The same theme in Galmuri9 at 10 px, for dense panels (options, cards).
static func theme_small() -> Theme:
	if _cache.has("theme_small"):
		return _cache.theme_small
	var t: Theme = theme().duplicate(true)
	t.default_font = FONT_SMALL
	t.default_font_size = SIZE_SMALL
	t.set_stylebox("panel", "PanelContainer", bevel(Color("#1f2029"), Color("#3a3d4e"), Color("#15161d"), EDGE, Vector4(8, 6, 8, 6)))
	_cache.theme_small = t
	return t


## The plate under a chapter's number in the list (kept: a style box drawn in _draw must outlive the call).
static func plate() -> StyleBoxTexture:
	if not _cache.has("plate"):
		_cache.plate = bevel(SLATE, SLATE_HI, SLATE_LO)
	return _cache.plate


# ---------- soulstone pieces ----------

## The crystal as a shade map from art/soul/crystal.png: its greys, darkest to lightest, spread over the
## spirit's four shades; near-black is the outline (-2), near-white the gleam (-3), clear pixels -1.
static func crystal_map() -> Array:
	if _cache.has("crystal_map"):
		return _cache.crystal_map
	var cry := image("res://art/soul/crystal.png")
	var m := []
	var lums := []
	for y in cry.get_height():
		var row := []
		for x in cry.get_width():
			var c := cry.get_pixel(x, y)
			if c.a < 0.5:
				row.append(-1.0)
				continue
			var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
			row.append(-2.0 if l < 0.16 else (-3.0 if l > 0.97 else l))
			if l >= 0.16 and l <= 0.97 and not lums.has(l):
				lums.append(l)
		m.append(row)
	lums.sort()
	for row in m:
		for x in row.size():
			var v: float = row[x]
			row[x] = mini(3, lums.find(v) * 4 / lums.size()) if v >= 0.0 else int(v)
	_cache.crystal_map = m
	return m


## A still crystal half-buried in its hole, as it stands on a slab (for menus): 21 x 16 art px, its
## anchor (the middle of the slab's top face) at ICON_ANCHOR. `cols`: one or two spirits (two: split down
## the middle).
const ICON_ANCHOR := Vector2i(10, 10)
static func stone_icon(cols: Array, hole := true) -> ImageTexture:
	var key := "stone%s%s" % [str(cols), hole]
	if _cache.has(key):
		return _cache[key]
	var m := crystal_map()
	var ch := m.size()
	var cw: int = m[0].size()
	var sink := roundi(ch * 0.4)
	var hr := cw / 2.0 + 2.5
	var ih := 16 if hole else ch   # (a loose stone: the whole crystal, from the top of the image)
	var im := Image.create_empty(21, ih, false, Image.FORMAT_RGBA8)
	var ax := ICON_ANCHOR.x
	var ay := ICON_ANCHOR.y + 1 # the stone sits a pixel below the face's middle, as on the board
	for y in range(-4, 5) if hole else []:
		for x in range(-10, 11):
			var e := absf(x) / hr + absf(y) / (hr / 2.4)
			if e <= 1.0 and ay + y < 16:
				im.set_pixel(ax + x, ay + y, STONE_LO if e > 0.72 else HOLE)
	var x0 := ax - (cw >> 1)
	var y0 := ay + sink - ch if hole else 0
	for y in ch:
		if (hole and y0 + y > ay + 1) or y0 + y < 0 or y0 + y >= ih:
			continue
		for x in cw:
			var s: int = m[y][x]
			if s == -1:
				continue
			var col: Color
			if s == -2:
				col = OUTLINE
			elif s == -3:
				col = Color.WHITE
			else:
				var k: int = cols[0] if cols.size() < 2 or x < cw / 2 else cols[1]
				col = SPIRIT[k][s]
			im.set_pixel(x0 + x, y0 + y, col)
	for x in range(-int(floor(hr)) + 1, int(floor(hr))) if hole else []:
		if ay + 2 < 16:
			im.set_pixel(ax + x, ay + 2, STONE_LO if absf(x) > hr - 3.0 else STONE_HI)
	var tex := texture(im)
	_cache[key] = tex
	return tex


## A dithered pool of a spirit's light on a slab's top face (a freed stone's place), 28 x 14.
static func glow_icon(col_index: int) -> ImageTexture:
	var key := "glow%d" % col_index
	if _cache.has(key):
		return _cache[key]
	var im := Image.create_empty(28, 14, false, Image.FORMAT_RGBA8)
	var c: Array = SPIRIT[col_index]
	for j in 14:
		for i in 28:
			var d := absf(i - 13.5) / 14.0 + absf(j - 6.5) / 7.0
			if d > 0.8:
				continue
			var k := (0.8 - d) * 1.4
			if BAYER[j & 3][i & 3] < k * 16.0:
				im.set_pixel(i, j, c[2] if d < 0.3 else c[1])
	var tex := texture(im)
	_cache[key] = tex
	return tex


## A one-pixel diamond outline round a slab's top face (28 x 14): the cursor of the board, reused for focus.
static func diamond_ring(col := GOLD) -> ImageTexture:
	var key := "diamond%s" % col.to_html()
	if _cache.has(key):
		return _cache[key]
	var im := Image.create_empty(28, 14, false, Image.FORMAT_RGBA8)
	var pts := [Vector2i(14, 0), Vector2i(27, 7), Vector2i(14, 13), Vector2i(1, 7), Vector2i(14, 0)]
	for i in 4:
		var a: Vector2i = pts[i]
		var b: Vector2i = pts[i + 1]
		var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
		for k in n + 1:
			var p := Vector2(a).lerp(Vector2(b), float(k) / n).round()
			im.set_pixel(clampi(int(p.x), 0, 27), clampi(int(p.y), 0, 13), col)
	var tex := texture(im)
	_cache[key] = tex
	return tex


## The night clearing behind every screen (art/soul/bg.png), with a dithered vignette at its corners.
static func backdrop() -> Image:
	if _cache.has("backdrop"):
		return _cache.backdrop
	var im := image("res://art/soul/bg.png").duplicate()
	for y in FH:
		for x in FW:
			var e := pow((x - FW / 2.0) / (FW * 0.62), 2.0) + pow((y - FH / 2.0) / (FH * 0.55), 2.0)
			if e > 0.8 and BAYER[y & 3][x & 3] < minf(1.0, (e - 0.8) * 1.4) * 16.0:
				im.set_pixel(x, y, Color("#08080d"))
	_cache.backdrop = im
	return im


## A 4x4 dither tile (n of 16 pixels set), to darken whatever is behind an overlay without soft alpha.
static func shade_tile(n: int, col := SHADOW) -> ImageTexture:
	var key := "shade%d%s" % [n, col.to_html()]
	if _cache.has(key):
		return _cache[key]
	var im := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	for y in 4:
		for x in 4:
			if BAYER[y][x] < n:
				im.set_pixel(x, y, col)
	var tex := texture(im)
	_cache[key] = tex
	return tex


## A full-frame dithered shade over a screen (blocks the mouse behind it).
static func shade_rect(n := 10) -> TextureRect:
	var r := TextureRect.new()
	r.texture = shade_tile(n)
	r.stretch_mode = TextureRect.STRETCH_TILE
	r.size = Vector2(FW, FH)
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	return r


## One of the soulstone sprites (art/soul/<name>.png) as a texture, kept.
static func sprite(name: String) -> Texture2D:
	var key := "sprite_" + name
	if not _cache.has(key):
		_cache[key] = texture(image("res://art/soul/%s.png" % name))
	return _cache[key]
