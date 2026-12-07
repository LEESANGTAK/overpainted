extends RefCounted
## The ceramic look (designer's pick, 2026-12-07, from mockups/tiles): glazed tiles on a bisque floor with
## grout. Shared by the board, the level list and the tool tray. Everything is drawn in code.

const PIGMENTS: Array[Color] = [
	Color("#c4572f"), Color("#2f5fa7"), Color("#d9a441"), Color("#5e9c84"), Color("#7d4e7a"), Color("#4a5560"),
]

const PAGE_TOP := Color("#efe8dd")
const PAGE_BOT := Color("#d9cfc0")
const GROUT := Color("#bdb2a2")
const BISQUE := Color("#ece4d7")
const BISQUE_HOT := Color("#f8f3ea")
const BISQUE_PRESSED := Color("#ddd2c1")
const SLATE := Color("#6e655c")
const STONE := Color("#b9ad98")
const SHADOW := Color(0.24, 0.16, 0.12)

## A two-colour tile is glazed in the colour the two make together (designer, 2026-12-07), by pigment
## index pair: red + blue purple, red + yellow orange (brighter than the red), blue + yellow a yellow
## green (apart from the sage green pigment). Other pairs: halfway between the two.
const BLENDS := {
	"0+1": Color("#7a4a93"), "0+2": Color("#ee7a1c"), "1+2": Color("#86ad38"),
}


## A rounded rectangle as a polygon (draw_polygon has no corners of its own).
static func rounded(r: Rect2, rad: float, seg := 5) -> PackedVector2Array:
	rad = minf(rad, minf(r.size.x, r.size.y) * 0.5)
	var pts := PackedVector2Array()
	var corners := [
		[Vector2(r.end.x - rad, r.position.y + rad), -PI * 0.5],
		[Vector2(r.end.x - rad, r.end.y - rad), 0.0],
		[Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5],
		[Vector2(r.position.x + rad, r.position.y + rad), PI],
	]
	for c in corners:
		for i in seg + 1:
			pts.append(c[0] + Vector2.from_angle(c[1] + PI * 0.5 * i / seg) * rad)
	return pts


static func fill(ci: CanvasItem, pts: PackedVector2Array, col: Color) -> void:
	ci.draw_colored_polygon(pts, col)
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, col, 1.0, true) # a soft edge


## A polygon filled with a diagonal gradient from `a` (top left) to `b` (bottom right) over `r`.
static func gradient(ci: CanvasItem, pts: PackedVector2Array, r: Rect2, a: Color, b: Color) -> void:
	var cols := PackedColorArray()
	for p in pts:
		var t := clampf((p.x - r.position.x) / r.size.x * 0.35 + (p.y - r.position.y) / r.size.y * 0.65, 0.0, 1.0)
		cols.append(a.lerp(b, t))
	ci.draw_polygon(pts, cols)


## The colour a tile of pigments `a` and `b` is glazed in.
static func blend(a: Color, b: Color) -> Color:
	var i := PIGMENTS.find(a)
	var j := PIGMENTS.find(b)
	if i >= 0 and j >= 0:
		var key := "%d+%d" % [mini(i, j), maxi(i, j)]
		if BLENDS.has(key):
			return BLENDS[key]
	return a.lerp(b, 0.5)


## The look of one tile: {top, under, mix (Color, alpha 0 if none), layers, orig}.
static func look(top: Color, under: Color, mix: Variant, layers: int, orig := false) -> Dictionary:
	return {"top": top, "under": under, "mix": mix, "layers": layers, "orig": orig}


## Draw a tile in the cell `r`. `lift` 0..1 raises it (its shadow drops away), `gloss` 0..1 is its glaze
## (it dulls when the room turns), `alpha` fades it.
static func draw_tile(ci: CanvasItem, r: Rect2, lk: Dictionary, lift := 0.0, gloss := 1.0, alpha := 1.0) -> void:
	var s := r.size.x
	var a := alpha
	var sh := Rect2(r.position + Vector2(s * (0.03 + lift * 0.06), s * (0.07 + lift * 0.12)), r.size).grow(-s * 0.08)
	fill(ci, rounded(sh, s * 0.14), Color(SHADOW, (0.20 + lift * 0.08) * a))
	if lk.layers >= 2:
		# a stack (designer, 2026-12-07): the top tile covers the one beneath exactly; the one beneath
		# shows only as a band of its colour along the bottom, under the top tile's own edge
		var body := r.grow(-s * 0.08)
		_glazed(ci, Rect2(body.position + Vector2(0, s * 0.03), body.size), lk.under, null, s, gloss * 0.6, a, false, 0.12)
		_glazed(ci, Rect2(body.position + Vector2(0, -s * 0.05), body.size), lk.top, null, s, gloss, a, false)
	else:
		_glazed(ci, r.grow(-s * 0.08), lk.top, lk.mix, s, gloss, a, lk.orig)


## `edge_dark`: how much darker the tile's edge (its thickness) is than its face.
static func _glazed(ci: CanvasItem, r: Rect2, col: Color, mix: Variant, s: float, gloss: float, a: float, orig: bool, edge_dark := 0.38) -> void:
	var rad := s * 0.14
	if mix != null:
		col = blend(col, mix)
	var edge := Rect2(r.position + Vector2(0, s * 0.06), r.size)
	fill(ci, rounded(edge, rad), Color(col.darkened(edge_dark), a))
	var body := rounded(r, rad)
	if orig:
		col = col.lerp(Color(col.get_luminance(), col.get_luminance(), col.get_luminance()), 0.25)
	fill(ci, body, Color(col, a))
	if orig:
		# original: unglazed and matte, with a carved line inside (it is not to be broken)
		var inner := rounded(r.grow(-s * 0.1), rad * 0.6)
		inner.append(inner[0])
		ci.draw_polyline(inner, Color(0, 0, 0, 0.28 * a), maxf(1.0, s * 0.025), true)
		return
	# the glaze: a sheen from the top-left, and a highlight
	var cols := PackedColorArray()
	for p in body:
		var k := clampf(((p.x - r.position.x) / r.size.x * 0.6 + (p.y - r.position.y) / r.size.y * 0.8) / 1.1, 0.0, 1.0)
		cols.append(Color(1, 1, 1, (0.42 * (1.0 - k) * (1.0 - k)) * gloss * a) if k < 0.6 else Color(0, 0, 0, 0.10 * (k - 0.6) * 2.5 * a))
	ci.draw_polygon(body, cols)
	if gloss > 0.02:
		ci.draw_set_transform(r.position + r.size * Vector2(0.27, 0.22), -0.6, Vector2(1.0, 0.42))
		ci.draw_circle(Vector2.ZERO, r.size.x * 0.13, Color(1, 1, 1, 0.75 * gloss * a))
		ci.draw_set_transform_matrix(Transform2D.IDENTITY)


## Old tape in the level ('#'): a slate stone set in the floor. A block the player laid: paler stone.
static func draw_stone(ci: CanvasItem, r: Rect2, fresh: bool, alpha := 1.0) -> void:
	var s := r.size.x
	var col := STONE if fresh else SLATE
	var body := r.grow(-s * 0.07)
	fill(ci, rounded(Rect2(body.position + Vector2(0, s * 0.05), body.size), s * 0.1), Color(col.darkened(0.35), alpha))
	fill(ci, rounded(body, s * 0.1), Color(col, alpha))
	var ln := Color(0, 0, 0, 0.22 * alpha)
	if fresh: # two chiselled grooves, crossed
		ci.draw_line(body.position + body.size * 0.25, body.position + body.size * 0.75, ln, maxf(1.0, s * 0.03), true)
		ci.draw_line(body.position + body.size * Vector2(0.75, 0.25), body.position + body.size * Vector2(0.25, 0.75), ln, maxf(1.0, s * 0.03), true)
	else: # a crack
		ci.draw_polyline(PackedVector2Array([body.position + body.size * Vector2(0.22, 0.28), body.position + body.size * Vector2(0.52, 0.48), body.position + body.size * Vector2(0.68, 0.8)]), ln, maxf(1.0, s * 0.03), true)


## An empty cell of the floor.
static func draw_cell(ci: CanvasItem, r: Rect2, col: Color) -> void:
	var s := r.size.x
	var body := rounded(r.grow(-s * 0.03), s * 0.06)
	fill(ci, body, col)
	body.append(body[0])
	ci.draw_polyline(body, Color(1, 1, 1, 0.45), 1.0, true)


## The page behind everything.
static func draw_page(ci: CanvasItem, size: Vector2, dull := 0.0) -> void:
	var top := PAGE_TOP.lerp(PAGE_BOT, dull * 0.5)
	var bot := PAGE_BOT.darkened(dull * 0.08)
	ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]), PackedColorArray([top, top, bot, bot]))
