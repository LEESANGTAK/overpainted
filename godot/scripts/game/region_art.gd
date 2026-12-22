extends RefCounted
## The regions of the select screen (2026-12-16, ported from mockups/soulselect/common.js and b.html, the
## designer's pick): each chapter is a region, one screen of it, with its own spirit colour, sky, skyline,
## ground and weather, and a constellation its spirits become once all of them are free.
##
## The backdrops are drawn in code as stand-ins (sky bands, two silhouettes, the ground; all ordered dither)
## until they are painted with pixelbanana. The demo's five chapters have five kinds; later chapters reuse
## them with another seed for now. The constellations are each region's guardian spirit (see SHAPES).

const FW := 256
const FH := 160
const HZ := 58           ## the horizon, art pixels from the top
const SIL := 0.5         ## the silhouettes at half height: the sky is where the ending plays
const SIL_SNOW := 0.32   ## the snow peaks lower still, under the owl
const BAYER := [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]

const REGIONS := [
	{"kind": "forest", "spirit": 3, "sky": ["#070a14", "#0b1220", "#101c2c", "#14263a"], "far": "#0e1a24", "far_hi": "#16283a", "mid": "#08110f",
		"ground": ["#121c14", "#18261a", "#1e301e", "#243822"], "speck": ["#2c4228", "#101810"], "stars": true},
	{"kind": "marsh", "spirit": 5, "sky": ["#070c10", "#0b1618", "#10201f", "#162a27"], "far": "#0e1a18", "far_hi": "#1a2c28", "mid": "#091210",
		"ground": ["#0f1a18", "#132220", "#172a26", "#1c322c"], "speck": ["#24403a", "#0a1412"], "water": ["#0a1418", "#14303a", "#2a5a64"], "stars": true},
	{"kind": "snow", "spirit": 1, "sky": ["#080c1e", "#0e1630", "#162248", "#22305e"], "far": "#26305a", "far_hi": "#8a98c8", "mid": "#1a2244",
		"ground": ["#3a4672", "#46548a", "#5262a0", "#5e70b0"], "speck": ["#8090c8", "#2e3a62"], "stars": true},
	{"kind": "cave", "spirit": 4, "sky": ["#06040a", "#0a0612", "#0e0a1a", "#140e22"], "far": "#1a1228", "far_hi": "#2a1e3c", "mid": "#0c0814",
		"ground": ["#160f20", "#1c1428", "#221a30", "#2a2038"], "speck": ["#3a2c4c", "#0e0a14"], "stars": false},
	{"kind": "canyon", "spirit": 2, "sky": ["#120a16", "#2a1222", "#4a1e26", "#7a3428"], "far": "#2a1420", "far_hi": "#5a2a26", "mid": "#1a0c14",
		"ground": ["#2a1a1c", "#362220", "#422a24", "#4e3428"], "speck": ["#5e4030", "#1e1214"], "stars": true},
]

## Constellations, each region's guardian spirit (designer's picks, 2026-12-16, from mockups/soulselect/shapes.html):
## forest stag, marsh leaping koi, snow owl, cave bat, canyon eagle. Points are art pixels on the 256x160 screen
## (each fits y 12..33, the stag down to y 51 in a gap of the treeline, see scene(): below the chapter markers, above the skylines); the k-th main board's spirit becomes the k-th star,
## and edges are the lines drawn between them. Star counts match the demo chapters' main boards (10, 5, 4, 5, 6).
## The stag is drawn in full: its first `boards` points are the boards' stars, the small rest are lit by the guardian as
## it scatters. The title's sky (title_grove.gd) draws these same shapes.
const SHAPES := [
	{"boards": 10, "bright": [3, 4, 5],
		"pts": [[114.0, 13.0], [133.6, 17.5], [113.6, 27.0], [121.7, 23.1], [124.1, 40.6], [141.3, 34.0], [115.8, 47.8], [121.7, 50.9], [134.0, 50.6], [145.5, 51.5], [110.5, 16.9], [113.0, 19.6], [116.5, 17.9], [116.8, 23.1], [123.8, 19.3], [128.7, 21.0], [130.3, 15.5], [118.2, 27.7], [124.7, 30.1], [127.6, 33.0], [119.2, 34.0], [120.6, 38.2], [134.6, 40.6], [118.2, 42.9], [123.1, 46.4], [137.8, 45.5], [141.0, 41.4], [143.8, 45.1]],
		"edges": [[0, 11], [10, 11], [11, 13], [12, 13], [16, 15], [1, 15], [15, 3], [14, 3], [13, 3], [13, 2], [2, 17], [3, 18], [18, 19], [19, 5], [17, 20], [20, 21], [21, 4], [4, 22], [22, 27], [5, 26], [26, 27], [21, 23], [23, 6], [4, 24], [24, 7], [22, 25], [25, 8], [27, 9]]},
	{"pts": [[98, 33], [114, 16], [136, 21], [150, 12], [152, 28]], "edges": [[0, 1], [1, 2], [2, 3], [3, 4], [4, 2]]},
	{"pts": [[114, 12], [142, 12], [128, 21], [128, 33]], "edges": [[0, 2], [2, 1], [0, 3], [1, 3]]},
	{"pts": [[94, 25], [112, 16], [128, 29], [144, 16], [162, 25]], "edges": [[0, 1], [1, 2], [2, 3], [3, 4], [0, 2], [2, 4]]},
	{"pts": [[94, 12], [116, 20], [128, 14], [140, 20], [162, 12], [128, 33]], "edges": [[0, 1], [1, 2], [2, 3], [3, 4], [1, 5], [3, 5]]},
	# The five later regions share these motifs with the title sky.
	{"pts": [[104,30],[114,20],[123,24],[131,12],[145,22],[138,33]], "edges": [[0,1],[1,2],[2,3],[3,4],[4,5],[5,0]]},
	{"pts": [[98,24],[113,12],[142,12],[156,24],[128,34],[128,23]], "edges": [[0,1],[1,2],[2,3],[3,4],[4,0],[1,5],[2,5],[5,4]]},
	{"pts": [[98,14],[112,31],[128,22],[144,31],[158,14],[128,12]], "edges": [[0,1],[1,2],[2,3],[3,4],[4,5],[5,0],[2,5]]},
	{"pts": [[98,24],[110,13],[123,23],[136,13],[151,23],[136,34],[110,34],[123,12]], "edges": [[0,1],[1,2],[2,3],[3,4],[4,5],[5,2],[2,6],[6,0],[1,7],[7,3]]},
	{"pts": [[100,30],[100,17],[116,17],[116,28],[134,28],[134,12],[151,12],[151,24]], "edges": [[0,1],[1,2],[2,3],[3,4],[4,5],[5,6],[6,7],[7,4]]},
]
const BOX := Rect2(62, 8, 132, 24)    ## where the stand-in arc sits (chapters without a shape yet), art pixels


static func dith(x: int, y: int, k: float) -> bool:
	return BAYER[y & 3][x & 3] < k * 16.0


## The region a chapter (by its place in the list) is drawn as.
static func region(chapter_index: int) -> Dictionary:
	return REGIONS[chapter_index % REGIONS.size()]


## The constellation for a region with n main boards: its own shape when the count fits, else the boards'
## stars along a gentle arc, joined in a line (a stand-in for chapters without a shape yet).
static func shape(chapter_index: int, n: int) -> Dictionary:
	var s: Dictionary = SHAPES[chapter_index % SHAPES.size()]
	if s.get("boards", s.pts.size()) == n:
		return s
	var pts := []
	var edges := []
	for k in n:
		var u := float(k) / maxf(1.0, n - 1.0)
		var v := 0.5 - 0.45 * sin(u * PI) + (0.12 if k % 2 else -0.12)
		pts.append([roundi(BOX.position.x + u * BOX.size.x), roundi(BOX.position.y + v * BOX.size.y)])
		if k > 0:
			edges.append([k - 1, k])
	return {"pts": pts, "edges": edges}


static func star_at(sh: Dictionary, k: int) -> Vector2i:
	var p: Array = sh.pts[k]
	return Vector2i(roundi(p[0]), roundi(p[1]))


static func _noise(x: float, s: float) -> float:
	return sin(x * 0.031 + s) * 0.5 + sin(x * 0.073 + s * 2.1) * 0.3 + sin(x * 0.17 + s * 3.7) * 0.2


## The skyline's height above the horizon at column x (layer 0 far, 1 near).
static func _silhouette(kind: String, x: float, layer: int, s: float) -> float:
	var n := _noise(x * (1.4 if layer else 1.0), s + layer * 9)
	match kind:
		"forest": # a treeline, pines standing out of it
			var h := (10.0 if layer else 16.0) + n * 4.0
			var step := 9.0 if layer else 13.0
			var k := floori((x + s * 31.0) / step)
			var c := k * step - s * 31.0 + step / 2.0
			var th := (20.0 if layer else 30.0) + posmod(k * 7919, 13) * (1.2 if layer else 1.6)
			var w := th * 0.32
			var dx := absf(x - c)
			if dx < w:
				h = maxf(h, th - dx / w * th * 0.85 - (2.0 if posmod(floori(dx), 3) == 2 else 0.0))
			return h
		"marsh": # low reeds, a dead tree now and then
			var h := (4.0 if layer else 9.0) + n * 3.0
			var k := floori((x + s * 17.0) / 23.0)
			if not layer and posmod(k * 31, 5) == 0:
				var dx := absf(x - (k * 23.0 - s * 17.0 + 11.0))
				if dx < 1.0:
					h = 26.0 + posmod(k, 3) * 4.0
				elif dx < 5.0 and absf(dx - 3.0) < 1.0:
					h = maxf(h, 18.0)
			return h
		"snow": # peaks
			var h := 0.0
			for p in range(-3, 4):
				var k := floori(x / 60.0) + p
				var c := k * 60.0 + posmod(k * 7919, 30)
				var ph := (22.0 if layer else 46.0) + posmod(k * 104729, 23)
				h = maxf(h, ph - absf(x - c) * (0.9 if layer else 0.75))
			return h + n * 3.0
		"cave": # pillars
			var k := floori((x + s * 13.0) / 37.0)
			if posmod(k * 13, 3) == 0:
				var dx := absf(x - (k * 37.0 - s * 13.0 + 18.0))
				var w := 5.0 + posmod(k, 3)
				if dx < w:
					return (28.0 if layer else 60.0) - (3.0 if dx > w - 2.0 else 0.0) - (2.0 if posmod(floori(x), 4) == 0 else 0.0)
			return (3.0 if layer else 5.0) + n * 2.0
		"canyon": # mesas
			var k := floori((x + s * 7.0) / 70.0)
			var base := (12.0 if layer else 34.0) + posmod(k * 7919, 3) * 8.0
			var e := fposmod(x + s * 7.0, 70.0)
			if e < 8.0:
				return base * e / 8.0 + n * 2.0
			if e > 58.0:
				return base * (70.0 - e) / 12.0 + n * 2.0
			return base + n * 1.5
	return 0.0


## A region's backdrop, 256 x 160, drawn once (seed: which one of its kind).
static func scene(R: Dictionary, seed_n: int) -> Image:
	var im := Image.create_empty(FW, FH, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 97 + seed_n * 131
	var s := float(seed_n)
	var x0 := seed_n * 1000
	var sky: Array = R.sky.map(func(h): return Color(h))
	var gr: Array = R.ground.map(func(h): return Color(h))
	var speck: Array = R.speck.map(func(h): return Color(h))
	for y in FH:
		for i in FW:
			var X := x0 + i
			var pal: Array = sky if y < HZ else gr
			var k := (float(y) / HZ if y < HZ else float(y - HZ) / (FH - HZ)) * (pal.size() - 1)
			var a := floori(k)
			im.set_pixel(i, y, pal[mini(pal.size() - 1, a + 1)] if dith(X, y, k - a) else pal[a])
	if R.stars:
		for k in FW * HZ / 90:
			var a := rng.randi_range(0, FW - 1)
			var b := rng.randi_range(0, HZ - 13)
			im.set_pixel(a, b, Color("#c8d0ff") if rng.randf() < 0.2 else Color("#5a6488"))
	if R.kind == "canyon": # the last of the sun, high behind the mesas
		for i in FW:
			for y in range(HZ - 46, HZ - 30):
				if dith(x0 + i, y, 0.3 * (1.0 - absf(y - HZ + 38) / 8.0)):
					im.set_pixel(i, y, Color("#9a4a2c"))
	var far := Color(R.far)
	var far_hi := Color(R.far_hi)
	var mid := Color(R.mid)
	for layer in 2:
		for i in FW:
			var X := x0 + i
			var h := roundi(_silhouette(R.kind, X, layer, s) * (0.75 if layer else 1.0) * (SIL_SNOW if R.kind == "snow" else SIL))
			if seed_n == 1: # the first forest opens on a low gap, where the stag's constellation stands
				h = roundi(lerpf(minf(h, (4.0 if layer else 3.0) + h * 0.1), h, smoothstep(24.0, 42.0, absf(i - 128.0))))
			var top := HZ - h + (3 if layer else 0)
			for y in range(maxi(0, top), HZ + (3 if layer else 1)):
				im.set_pixel(i, y, mid if layer else far)
			if not layer and R.kind == "snow":
				for y in range(maxi(0, top), mini(top + 7, HZ)):
					if dith(X, y, 1.0 - float(y - top) / 7.0):
						im.set_pixel(i, y, far_hi)
			elif not layer and top < HZ and top >= 0:
				im.set_pixel(i, top, far_hi)
	if R.kind == "cave": # the ceiling, stalactites hanging from it
		for i in FW:
			var X := x0 + i
			var drop := 4 + posmod(floori(X / 9.0) * 7919, 9) + (6 if posmod(X, 9) == 4 else 0) - absi(posmod(X, 9) - 4)
			for y in drop:
				im.set_pixel(i, y, Color("#2a1e3c") if y == drop - 1 else Color("#05030a"))
	# the ground's texture: specks, and the region's own marks
	for k in FW * (FH - HZ) / 14:
		im.set_pixel(rng.randi_range(0, FW - 1), rng.randi_range(HZ + 2, FH - 1), speck[0] if rng.randf() < 0.6 else speck[1])
	match R.kind:
		"forest":
			for k in FW / 3:
				var a := rng.randi_range(1, FW - 2)
				var b := rng.randi_range(HZ + 4, FH - 1)
				im.set_pixel(a, b, Color("#2e4a2a"))
				im.set_pixel(a + 1, b - 1, Color("#36562e"))
				im.set_pixel(a - 1, b - 1, Color("#2e4a2a"))
		"marsh":
			var water: Array = R.water.map(func(h): return Color(h))
			for k in FW / 40:
				var a := rng.randi_range(0, FW - 1)
				var b := rng.randi_range(HZ + 8, FH - 9)
				var L := rng.randi_range(10, 35)
				for j in 4:
					for i in range(-L, L + 1):
						if absf(i) / L + j / 4.0 < 1.0 and a + i >= 0 and a + i < FW:
							im.set_pixel(a + i, b + j, water[2] if j == 0 and posmod(i, 4) == 0 else (water[0] if j else water[1]))
		"snow":
			for k in FW / 4:
				im.set_pixel(rng.randi_range(0, FW - 1), rng.randi_range(HZ + 3, FH - 1), Color("#a8b8e8"))
		"cave":
			for k in FW / 30:
				var a := rng.randi_range(0, FW - 2)
				var b := rng.randi_range(HZ + 6, FH - 3)
				im.set_pixel(a, b, Color("#5a3a8a"))
				im.set_pixel(a, b - 1, Color("#9a6ad8"))
				im.set_pixel(a + 1, b, Color("#3a2a5a"))
		"canyon":
			for k in FW / 12:
				var a := rng.randi_range(0, FW - 8)
				var b := rng.randi_range(HZ + 4, FH - 2)
				var L := rng.randi_range(2, 6)
				for i in L:
					im.set_pixel(a + i, b + (1 if i > L / 2 else 0), Color("#1e1214"))
	return im


## Sky pixels of a backdrop (stars and lines are only drawn there: they hide behind the skyline).
static func sky_mask(R: Dictionary, im: Image) -> PackedByteArray:
	var sky := {}
	for h in R.sky + ["#c8d0ff", "#5a6488", "#9a4a2c"]:
		sky[Color(h).to_rgba32()] = true
	var m := PackedByteArray()
	m.resize(FW * FH)
	for y in FH:
		for x in FW:
			m[y * FW + x] = 1 if sky.has(im.get_pixel(x, y).to_rgba32()) else 0
	return m


## The region's weather, drawn live on `ci` (fireflies, mist, snow, spores, dust).
static func weather(ci: CanvasItem, R: Dictionary, t: float) -> void:
	var W := FW
	match R.kind:
		"forest":
			for k in W / 22:
				var ph := k * 2.39
				var x := fposmod(k * 61.7 + sin(t * 0.4 + ph) * 14.0, W)
				var y := HZ + 6 + posmod(k * 37, FH - HZ - 12) + sin(t * 0.7 + ph * 2.0) * 5.0
				var b := sin(t * 1.6 + ph * 3.0)
				if b > 0.2:
					_px(ci, x, y, Color("#d8f070"))
					if b > 0.8:
						_px(ci, x + 1, y, Color("#5a7a2a"))
						_px(ci, x - 1, y, Color("#5a7a2a"))
		"marsh": # mist: short pale streaks drifting low over the water
			for k in W / 9:
				var ph := k * 2.13
				var L := 5 + posmod(k, 4) * 3
				var x := fposmod(k * 47.3 + t * (3.0 + posmod(k, 3)), W)
				var y := HZ - 3 + posmod(k * 31, FH - HZ)
				var on := sin(t * 0.5 + ph)
				if on > -0.3:
					for i in L:
						if posmod(i, 4) != 3 or on > 0.4:
							_px(ci, x + i, y, Color("#1e3430") if i == 0 or i == L - 1 else Color("#2c4842"))
		"snow":
			for k in W / 6:
				var sp := 9.0 + posmod(k, 5) * 3.0
				var y := fposmod(k * 53.0 + t * sp, FH + 10.0) - 5.0
				var x := fposmod(k * 89.3 + sin(t * 0.9 + k * 1.91) * 4.0, W)
				_px(ci, x, y, Color("#c8d4f8") if posmod(k, 3) else Color("#8896c8"))
		"cave":
			for k in W / 26:
				var ph := k * 2.7
				var y := FH - fposmod(k * 41.0 + t * (4.0 + posmod(k, 3)), FH - 20.0)
				var x := fposmod(k * 71.3 + sin(t * 0.8 + ph) * 6.0, W)
				_px(ci, x, y, Color("#9a6ad8") if sin(t * 2.0 + ph) > 0.0 else Color("#5a3a8a"))
		"canyon":
			for k in W / 14:
				var x := fposmod(k * 57.1 + t * (18.0 + posmod(k, 4) * 6.0), W)
				var y := HZ - 10 + posmod(k * 29, FH - HZ + 6) + sin(t + k * 1.3) * 2.0
				_px(ci, x, y, Color("#8a5a3a"))
				_px(ci, x - 1, y, Color("#5e4030"))


static func _px(ci: CanvasItem, x: float, y: float, col: Color) -> void:
	ci.draw_rect(Rect2(floorf(x), floorf(y), 1, 1), col)
