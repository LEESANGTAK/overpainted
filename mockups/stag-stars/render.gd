extends SceneTree
## Ten-star stags for the first region's constellation (one star per main board), drawn on its own sky the way
## level_select.gd draws a finished constellation. The game does not read this; the designer picked B (2026-12-31).
##   godot --headless --path godot --script <repo>/mockups/stag-stars/render.gd      -> mockups/stag-stars/sheet.png
## Top row: as it was (28 stars), A, B. Bottom row: C, D, and the second region's koi to compare with.

const Art := preload("res://scripts/game/region_art.gd")
const Kit := preload("res://scripts/ui/pixel_kit.gd")
const Prompt := preload("res://scripts/ui/prompt.gd")
const CROP := Rect2i(76, 6, 104, 58)
const SCALE := 6
const BEFORE := {"boards": 10, "bright": [3, 4, 5],
		"pts": [[114.0, 13.0], [133.6, 17.5], [113.6, 27.0], [121.7, 23.1], [124.1, 40.6], [141.3, 34.0], [115.8, 47.8], [121.7, 50.9], [134.0, 50.6], [145.5, 51.5], [110.5, 16.9], [113.0, 19.6], [116.5, 17.9], [116.8, 23.1], [123.8, 19.3], [128.7, 21.0], [130.3, 15.5], [118.2, 27.7], [124.7, 30.1], [127.6, 33.0], [119.2, 34.0], [120.6, 38.2], [134.6, 40.6], [118.2, 42.9], [123.1, 46.4], [137.8, 45.5], [141.0, 41.4], [143.8, 45.1]],
		"edges": [[0, 11], [10, 11], [11, 13], [12, 13], [16, 15], [1, 15], [15, 3], [14, 3], [13, 3], [13, 2], [2, 17], [3, 18], [18, 19], [19, 5], [17, 20], [20, 21], [21, 4], [4, 22], [22, 27], [5, 26], [26, 27], [21, 23], [23, 6], [4, 24], [24, 7], [22, 25], [25, 8], [27, 9]]}
const SKETCHES := {
	"A": {"bright": [0, 1, 5], # the ten board stars where they stand now, joined directly
		"pts": [[114, 13], [134, 17], [114, 27], [122, 23], [124, 40], [141, 34], [116, 48], [122, 51], [134, 51], [145, 51]],
		"edges": [[0, 3], [1, 3], [3, 2], [3, 4], [4, 5], [4, 6], [4, 7], [5, 8], [5, 9]]},
	"B": {"bright": [0, 2, 7], # standing, tall forked antlers
		"pts": [[106, 12], [107, 20], [131, 12], [127, 20], [117, 26], [109, 31], [124, 35], [148, 33], [122, 51], [149, 51]],
		"edges": [[0, 1], [1, 4], [2, 3], [3, 4], [4, 5], [4, 6], [6, 7], [6, 8], [7, 9]]},
	"C": {"bright": [2, 3, 5], # leaping
		"pts": [[111, 23], [102, 28], [114, 12], [126, 14], [123, 32], [145, 30], [107, 39], [113, 46], [160, 37], [155, 45]],
		"edges": [[0, 1], [0, 2], [0, 3], [0, 4], [4, 5], [4, 6], [4, 7], [5, 8], [5, 9]]},
	"D": {"bright": [2, 5, 9], # the head from the front
		"pts": [[128, 31], [118, 28], [103, 13], [117, 13], [110, 21], [153, 13], [139, 13], [146, 21], [138, 28], [128, 49]],
		"edges": [[2, 4], [3, 4], [4, 1], [1, 0], [0, 8], [8, 7], [7, 5], [7, 6], [1, 9], [8, 9]]},
}


func _initialize() -> void:
	var cells := [["", BEFORE, 0], ["A", SKETCHES.A, 0], ["B", SKETCHES.B, 0], ["C", SKETCHES.C, 0], ["D", SKETCHES.D, 0], ["", Art.SHAPES[1], 1]]
	var w := CROP.size.x * SCALE
	var h := CROP.size.y * SCALE
	var sheet := Image.create_empty(w * 3 + 16, h * 2 + 8, false, Image.FORMAT_RGBA8)
	sheet.fill(Color.WHITE)
	for i in cells.size():
		var im := _draw(cells[i][1], cells[i][2])
		if cells[i][0] != "":
			var rows: Array = Prompt.FONT3[cells[i][0]]
			for y in 5:
				for x in 3:
					if rows[y][x] == "1":
						im.fill_rect(Rect2i(CROP.position.x + 4 + x * 2, CROP.position.y + 4 + y * 2, 2, 2), Kit.GOLD)
		var cut := im.get_region(CROP)
		cut.resize(w, h, Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(cut, Rect2i(0, 0, w, h), Vector2i((i % 3) * (w + 8), (i / 3) * (h + 8)))
	sheet.save_png((get_script() as Script).resource_path.get_base_dir().path_join("sheet.png"))
	quit()


func _draw(sh: Dictionary, region: int) -> Image:
	var R := Art.region(region)
	var im := Art.scene(R, region + 1)
	var sky := Art.sky_mask(R, im)
	var c: Array = Kit.SPIRIT[R.spirit]
	var put := func(x: int, y: int, col: Color):
		if sky[y * 256 + x]:
			im.set_pixel(x, y, col)
	for e in sh.edges:
		var a := Art.star_at(sh, e[0])
		var b := Art.star_at(sh, e[1])
		var n := maxi(absi(b.x - a.x), absi(b.y - a.y))
		for i in range(1, n):
			put.call(roundi(lerpf(a.x, b.x, float(i) / n)), roundi(lerpf(a.y, b.y, float(i) / n)), c[1])
	for k in sh.pts.size():
		var p := Art.star_at(sh, k)
		if not sky[p.y * 256 + p.x]:
			print("star %d of %s is behind the trees" % [k, sh.pts])
		put.call(p.x, p.y, Color.WHITE)
		if k >= sh.get("boards", 99):
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			put.call(p.x + d.x, p.y + d.y, c[2])
			if sh.get("bright", [0, sh.pts.size() - 1]).has(k):
				put.call(p.x + d.x * 2, p.y + d.y * 2, c[1])
	return im
