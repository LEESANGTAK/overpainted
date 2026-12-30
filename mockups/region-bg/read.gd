extends SceneTree
## Reads a Gemini scene drawn on canvas.png back to 256 x 160 art pixels, in place of the skill's Python read step:
## the median of each cell's middle, then k-means to 32 colours (as the forest scene was read, 2026-12-12).
##   godot --headless --path godot --script <repo>/mockups/region-bg/read.gd -- snow        snow_gemini.png -> snow.png
const W := 256
const H := 160
const COLOURS := 32

func _initialize() -> void:
	var name: String = OS.get_cmdline_user_args()[0]
	var dir := (get_script() as Script).resource_path.get_base_dir()
	var im := Image.load_from_file(dir.path_join(name + "_gemini.png"))
	im.convert(Image.FORMAT_RGB8)
	var cw := im.get_width() / float(W)
	var ch := im.get_height() / float(H)
	print("image ", im.get_size(), ", a cell is %.3f x %.3f px" % [cw, ch])
	_grid(im, cw)
	var cells := PackedVector3Array()
	for y in H:
		for x in W:
			var r := []
			var g := []
			var b := []
			for j in 4:
				for i in 4:
					var c := im.get_pixel(int((x + 0.32 + i * 0.12) * cw), int((y + 0.32 + j * 0.12) * ch))
					r.append(c.r); g.append(c.g); b.append(c.b)
			r.sort(); g.sort(); b.sort()
			cells.append(Vector3(r[8], g[8], b[8]))
	var out := _reduce(cells)
	for y in range(142, 155): # Gemini's mark, covered with the ground to its left
		for x in range(238, 251):
			out.set_pixel(x, y, out.get_pixel(x - 15, y))
	out.save_png(dir.path_join(name + ".png"))
	quit()

## Where colours change along the rows: on the cells' edges (phase 0) or anywhere?
func _grid(im: Image, cw: float) -> void:
	var on := 0.0
	var all := 0.0
	var phase := []
	phase.resize(8)
	phase.fill(0.0)
	for y in range(20, im.get_height() - 20, 23):
		for x in range(1, im.get_width()):
			var a := im.get_pixel(x - 1, y)
			var b := im.get_pixel(x, y)
			var d := absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
			if d < 0.06:
				continue
			phase[int(fposmod(x / cw, 1.0) * 8.0) % 8] += d
			all += d
	print("colour changes by place in the cell: ", phase.map(func(v): return roundi(v / all * 100.0)), " %")

func _reduce(cells: PackedVector3Array) -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var means := [cells[rng.randi() % cells.size()]]
	while means.size() < COLOURS: # the next start: the farthest of some random cells
		var best := Vector3.ZERO
		var far := -1.0
		for k in 200:
			var v := cells[rng.randi() % cells.size()]
			var d := INF
			for m in means:
				d = minf(d, v.distance_squared_to(m))
			if d > far:
				far = d
				best = v
		means.append(best)
	var pick := PackedInt32Array()
	pick.resize(cells.size())
	for turn in 9:
		var sum := []
		var n := []
		for k in COLOURS:
			sum.append(Vector3.ZERO)
			n.append(0)
		for i in cells.size():
			var d := INF
			for k in COLOURS:
				var e := cells[i].distance_squared_to(means[k])
				if e < d:
					d = e
					pick[i] = k
			sum[pick[i]] += cells[i]
			n[pick[i]] += 1
		for k in COLOURS:
			if n[k]:
				means[k] = sum[k] / n[k]
	var im := Image.create_empty(W, H, false, Image.FORMAT_RGB8)
	for i in cells.size():
		var m: Vector3 = means[pick[i]]
		im.set_pixel(i % W, i / W, Color(m.x, m.y, m.z))
	return im
