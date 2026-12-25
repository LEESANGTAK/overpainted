extends "res://scripts/game/soul_view.gd"
## Mockup (2026-12-26): soulstones that can be told apart without colour. Not used by the game.
## The game's own board view with only the stones drawn differently:
##   ""      as the game is now
##   "mark"  A: the same crystal, a mark of light inside it
##   "shape" B: each spirit has its own crystal; a mixed stone is half of each; the shell takes the outline too
##   "grain" C: the same crystal, the gas runs in a pattern
var variant := ""

const MARK := [ # fire, ice, storm, nature
	["..#..", ".##..", ".###.", "##.##", ".###."],
	["#.#.#", ".###.", "#####", ".###.", "#.#.#"],
	["..##.", ".##..", "#####", "..##.", ".##.."],
	["##.##", "##.##", ".###.", "..#..", "..#.."],
]
const MARK_SMALL := [ # for a mixed stone, one above the other
	["..#..", ".###.", "##.##", ".###."],
	["#.#.#", ".###.", ".###.", "#.#.#"],
	["..##.", ".##..", "..##.", ".##.."],
	["##.##", ".###.", "..#..", "..#.."],
]
const SHAPE := [ # the part above the ground, 13 x 13
	["......#......", ".....###.....", ".....###.....", "....#####....", ".#..#####..#.", "###.#####.###", "#############",
		"#############", "#############", "#############", "#############", ".###########.", ".###########."],
	[".............", ".............", ".............", "..#########..", ".###########.", "#############", "#############",
		"#############", "#############", "#############", "#############", "#############", "#############"],
	["........####.", ".......#####.", "......######.", ".....######..", "....#######..", "...##########", "..###########", ".###########.", "....########.", "...########..", "..########...", "..#######....", "..######....."],
	[".............", ".....###.....", "...#######...", "..#########..", ".###########.", ".###########.", "#############", "#############", "#############", "#############", ".###########.", ".###########.", "..#########.."],
]


func _solid(k: int, x: int, y: int) -> bool:
	return y >= 0 and y < 13 and x >= 0 and x < 13 and SHAPE[k][y][x] == "#"


func _crystal(o: Dictionary, t: float, x0: int, y0: int, max_y: int) -> void:
	match variant:
		"mark": _marked(o, t, x0, y0, max_y)
		"shape": _shaped(o, t, x0, max_y)
		"grain": _grained(o, t, x0, y0, max_y)
		_: super(o, t, x0, y0, max_y)


func _marked(o: Dictionary, t: float, x0: int, y0: int, max_y: int) -> void:
	super._crystal(o, t, x0, y0, max_y)
	var ks: Array = o.inner
	if ks.size() == 1:
		_glyph(MARK[ks[0]], ks[0], x0 + 3, y0 + 6)
	else:
		_glyph(MARK_SMALL[ks[0]], ks[0], x0 + 3, y0 + 3)
		_glyph(MARK_SMALL[ks[1]], ks[1], x0 + 3, y0 + 8)


## Light on a dark ground, so it reads whatever the stone's own brightness is.
func _glyph(rows: Array, k: int, x0: int, y0: int) -> void:
	for y in rows.size():
		for x in 5:
			_opix(x0 + x, y0 + y, SPIRIT[k][3] if rows[y][x] == "#" else SPIRIT[k][0].darkened(0.35))


func _shaped(o: Dictionary, t: float, x0: int, max_y: int) -> void:
	var ks: Array = o.inner
	var left := x0 - 1
	var top := max_y - 12
	for y in 13:
		for x in 13:
			var k: int = ks[0] if ks.size() == 1 or x < 6 else ks[1]
			if ks.size() > 1 and x == 6:
				if _solid(ks[0], 6, y) or _solid(ks[1], 6, y):
					_opix(left + x, top + y, OUTLINE)
				continue
			if not _solid(k, x, y):
				continue
			var rim: bool = not _solid(k, x - 1, y) or not _solid(k, x + 1, y) or not _solid(k, x, y - 1)
			if rim:
				_opix(left + x, top + y, OUTLINE)
				continue
			# lit from the left as the crystal is, a gleam one in from the left edge
			var run := 0
			while _solid(k, x - run - 1, y):
				run += 1
			var wide := run
			while _solid(k, x - run + wide + 1, y):
				wide += 1
			var s := 2 if run * 3 < wide else (1 if run * 3 < wide * 2 else 0)
			if k == 1 and y in [4, 5]:
				s = 3 # the flat top face catches the sky
			elif run == 1 and y >= 5 and y <= 9:
				_opix(left + x, top + y, WHITE)
				continue
			var n := sin(x * 1.1 + o.dir * t * 2.2 + o.ph) * sin(y * 0.7 - t * 1.8 + o.ph * 1.7) + 0.5 * sin((x + y) * 0.9 + t * 3.0)
			_opix(left + x, top + y, SPIRIT[k][clampi(s + (1 if n > 0.55 else 0), 0, 3)])


## Is this pixel a light line of spirit k's pattern?
func _grain(k: int, x: int, y: int) -> bool:
	match k:
		0: return posmod(x, 3) == 0                       # fire: upright tongues
		1: return posmod(y, 3) == 0                       # ice: layers
		2: return posmod(x + (y if posmod(y, 6) < 3 else -y), 4) < 1 # storm: zigzag
		_: return posmod(x, 3) != 0 and posmod(y, 3) != 0 # nature: seeds


func _grained(o: Dictionary, t: float, x0: int, y0: int, max_y: int) -> void:
	super._crystal(o, t, x0, y0, max_y)
	var ks: Array = o.inner
	for y in mini(_ch, max_y - y0 + 1):
		for x in _cw:
			if _cry[y][x] == -1 or _cry[y][x] == -2:
				continue
			var k: int = ks[0] if ks.size() == 1 or x < 5 else ks[1]
			if ks.size() > 1 and x == 5:
				_opix(x0 + x, y0 + y, OUTLINE)
			else:
				_opix(x0 + x, y0 + y, SPIRIT[k][3] if _grain(k, x, y) else SPIRIT[k][0])


func _shell(o: Dictionary, t: float, cx: int, cy: int) -> void:
	if variant != "shape":
		super(o, t, cx, cy)
		if variant == "mark":
			var k: int = o.cols[0]
			for y in 7:
				for x in 7:
					if (x > 0 and x < 6) or (y > 0 and y < 6):
						_opix(cx - 3 + x, cy - SHELL.y - 5 + y, OUTLINE)
			_glyph(MARK[k], k, cx - 2, cy - SHELL.y - 4)
		return
	_blend(_shell_of(o.cols[0])[1], cx - SHELL.x, cy - SHELL.y)


func _in_shell(k: int, x: int, y: int) -> bool:
	if absi(x) > 8 or absi(y) > 9:
		return false
	match k:
		0: return absf(x) <= minf(8.0, (y + 10) * 0.95) and (y < 7 or absi(x) + y <= 14)  # a point
		1: return absi(x) + absi(y) <= 14                                                 # a cut block
		2: return absi(x) * 1.15 + absi(y) <= 10.2                                        # a diamond
		_: return Vector2(x / 8.4, y / 9.4).length() <= 1.0                               # round


func _shell_of(k: int) -> Array:
	if variant == "grain" and not _shells.has(k):
		var pair: Array = super(k)
		for y in range(-SHELL.y, SHELL.y + 1):
			for x in range(-SHELL.x, SHELL.x + 1):
				var p := Vector2i(x, y) + SHELL
				if pair[0].get_pixelv(p).a > 0.0 and _grain(k, x + 30, y + 30):
					pair[0].set_pixelv(p, Color(SPIRIT[k][3], 0.8))
		return pair
	if variant != "shape" or _shells.has(k):
		return super(k)
	var c: Array = SPIRIT[k]
	var film := Image.create_empty(SHELL.x * 2 + 1, SHELL.y * 2 + 1, false, Image.FORMAT_RGBA8)
	var im: Image = film.duplicate()
	for y in range(-SHELL.y, SHELL.y + 1):
		for x in range(-SHELL.x, SHELL.x + 1):
			if not _in_shell(k, x, y):
				continue
			film.set_pixel(x + SHELL.x, y + SHELL.y, Color(c[1], 0.42))
			if not (_in_shell(k, x - 1, y) and _in_shell(k, x + 1, y) and _in_shell(k, x, y - 1) and _in_shell(k, x, y + 1)):
				im.set_pixel(x + SHELL.x, y + SHELL.y, Color(c[3] if y < 3 else c[2], 1.0))
	_shells[k] = [film, im]
	return _shells[k]
