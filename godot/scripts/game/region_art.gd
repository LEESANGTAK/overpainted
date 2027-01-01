extends RefCounted
## The regions of the select screen (2026-12-16, ported from mockups/soulselect/common.js and b.html, the
## designer's pick): each chapter is a region, one screen of it, with its own spirit colour, sky, skyline,
## ground and weather, and a constellation its spirits become once all of them are free.
##
## The backdrops are drawn in code as stand-ins (sky bands, two silhouettes, the ground; all ordered dither)
## until they are painted with pixelbanana. Ten chapters, ten places (2026-12-31): five of nature, then five
## of disaster, each harsher than the one before (the designer's order). The eighth is the first one's forest, burnt. The constellations are each region's guardian spirit (see SHAPES).

const BoardScene := preload("res://scripts/game/board_scene.gd")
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
	{"kind": "volcano", "spirit": 2, "sky": ["#08070a", "#100c10", "#1c1014", "#30141a"], "far": "#1a1216", "far_hi": "#3a1c20", "mid": "#0b090b",
		"ground": ["#1b191c", "#222023", "#2a272b", "#322f33"], "speck": ["#423e42", "#0f0d10"], "stars": true},
	{"kind": "coast", "spirit": 3, "sky": ["#070b12", "#0c141e", "#14202c", "#1e303c"], "far": "#14242f", "far_hi": "#4f7480", "mid": "#080c12",
		"ground": ["#1b1f24", "#22262a", "#2a2c2d", "#32322f"], "speck": ["#46484a", "#0f1318"], "stars": false},
	{"kind": "temple", "spirit": 5, "sky": ["#040808", "#07100f", "#0b1817", "#10211f"], "far": "#16292a", "far_hi": "#2c4a48", "mid": "#091313",
		"ground": ["#0a1518", "#0d1b1e", "#112226", "#15292c"], "speck": ["#1d3a3c", "#070f11"], "stars": false},
	{"kind": "burnt", "spirit": 1, "sky": ["#0c0a0b", "#171213", "#271c1a", "#3a2822"], "far": "#1d1715", "far_hi": "#30241f", "mid": "#0b0909",
		"ground": ["#211e1d", "#292523", "#322d2a", "#3a3531"], "speck": ["#56504b", "#141211"], "stars": true},
	{"kind": "peak", "spirit": 4, "sky": ["#090a14", "#10121f", "#191c2e", "#262a42"], "far": "#1a1d2e", "far_hi": "#3d4460", "mid": "#0b0c15",
		"ground": ["#1e212b", "#252934", "#2d313d", "#353a47"], "speck": ["#4a5062", "#11131a"], "stars": true},
]
const PLACES := [0, 1, 2, 3, 4, 6, 7, 8, 9, 5] ## chapter -> its region

## Constellations, each region's guardian spirit (designer's picks, 2026-12-16, from mockups/soulselect/shapes.html):
## forest stag, marsh leaping koi, snow owl, cave bat, canyon eagle. Points are art pixels on the 256x160 screen
## (each fits y 12..33, the stag down to y 51 in a gap of the treeline, see scene(): below the chapter markers, above the skylines); the k-th main board's spirit becomes the k-th star,
## and edges are the lines drawn between them. Star counts match the first five chapters' main boards (10, 7, 6, 5, 6).
## (The koi went from 5 stars to 7 and the owl from 4 to 6 on 2027-01-01, with the boards added there.)
## The stag stands as its guardian does, one star per board like the rest (designer, 2026-12-31: drawn in full, with 28,
## it outshone the other regions; the sketches are in mockups/stag-stars). The title's sky (title_grove.gd) draws these same shapes.
const SHAPES := [
	{"bright": [0, 2, 7], "pts": [[106, 12], [107, 20], [131, 12], [127, 20], [117, 26], [109, 31], [124, 35], [148, 33], [122, 51], [149, 51]],
		"edges": [[0, 1], [1, 4], [2, 3], [3, 4], [4, 5], [4, 6], [6, 7], [6, 8], [7, 9]]},
	{"bright": [0, 2, 4], "pts": [[97, 30], [109, 18], [123, 12], [138, 21], [152, 12], [154, 30], [120, 30]], "edges": [[0, 1], [1, 2], [2, 3], [3, 4], [3, 5], [3, 6], [6, 0]]},
	{"bright": [0, 3, 5], "pts": [[113, 12], [110, 23], [128, 19], [128, 33], [146, 23], [143, 12]], "edges": [[0, 1], [0, 2], [2, 5], [1, 3], [3, 4], [4, 5]]},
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
	return REGIONS[PLACES[chapter_index % PLACES.size()]]


## The constellation for a region with n main boards: its own shape when the count fits, else the boards'
## stars along a gentle arc, joined in a line (a stand-in for chapters without a shape yet).
static func shape(chapter_index: int, n: int) -> Dictionary:
	var s: Dictionary = SHAPES[chapter_index % SHAPES.size()]
	if s.pts.size() == n:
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


const CONE_X := 192      ## the volcano's crater, art pixels from the left
const CONE_H := 62.0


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
		"coast": # the sea's edge, and wrecked columns before it
			if not layer:
				return 9.0 + n * 3.0 + absf(sin(x * 0.11)) * 4.0
			var k := floori(x / 31.0)
			var dx := absf(x - (k * 31.0 + 15.0))
			if posmod(k * 7, 5) < 3 and dx < 3.5:
				return 30.0 + posmod(k * 13, 5) * 8.0 - (4.0 if x > k * 31.0 + 15.0 else 0.0)
			return 4.0 + absf(sin(x * 0.19 + 1.0)) * 8.0
		"temple": # a hall of pillars
			var step := 34.0 if layer else 21.0
			var dx := absf(fposmod(x + (9.0 if layer else 0.0), step) - step / 2.0)
			var tall := 50.0 - posmod(floori(x / step) * 7, 3) * (12.0 if layer else 0.0)
			if dx < 3.0:
				return tall
			if dx < 5.0:
				return 7.0 if posmod(floori(x), 2) else 8.0
			return 2.0 if layer else 5.0
		"burnt": # the forest's trees, bare and broken
			var step := 15.0 if layer else 9.0
			var k := floori(x / step)
			var dx := x - (k * step + 3.0 + posmod(k * 104729, int(step) - 6))
			var tall := (34.0 if layer else 30.0) + posmod(k * 7919, 13) * (3.0 if layer else 2.2)
			if posmod(k * 5, 7) > 1:
				if dx >= 0.0 and dx < 1.0: # a trunk, thicker at the foot, snapped off at the top
					return tall
				if dx >= 1.0 and dx < 2.0:
					return tall * 0.8
				if absf(dx - 0.5) < 2.0:
					return tall * 0.16
			return (4.0 if layer else 7.0) + n * 3.0
		"peak": # other summits, standing out of the cloud
			var h := 0.0
			for p in range(-3, 4):
				var k := floori(x / 47.0) + p
				var c := k * 47.0 + posmod(k * 7919, 23)
				h = maxf(h, (14.0 if layer else 44.0) + posmod(k * 104729, 17) - absf(x - c) * (1.5 if layer else 1.9))
			return h + n * 3.0
		"volcano": # one great cone to the right, and broken basalt before it
			if layer:
				return [9.0, 17.0, 13.0, 26.0, 11.0, 20.0, 8.0, 15.0, 23.0, 10.0, 18.0][posmod(floori(x / 7.0) * 4, 11)] + (3.0 if posmod(floori(x), 7) in [2, 3, 4] else 0.0)
			return maxf(minf(CONE_H, CONE_H * 1.12 - absf(posmod(floori(x), 1000) - CONE_X) * 1.05), 5.0 + n * 3.0)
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
	if R.kind == "coast": # waves breaking all along the shore
		for i in FW:
			for w in 3:
				if posmod(floori(i + sin(i * 0.23 + w) * 5.0) + w * 17, 23) < 9 - w * 2:
					im.set_pixel(i, HZ - 1 - w * 3 + roundi(sin(i * 0.31 + w * 2.0)), Color("#8fb0b4") if posmod(i, 5) else Color("#c8dcdc"))
	if R.kind == "peak": # the clouds lie below, round the summits' feet
		for i in FW:
			var top := HZ - 5 - roundi(absf(sin(i * 0.045 + 1.0)) * 4.0 + absf(sin(i * 0.13)) * 2.0)
			for y in range(top, HZ):
				if dith(x0 + i, y, 0.35 + float(y - top) / 10.0):
					im.set_pixel(i, y, Color("#3a4160") if y > top + 1 else Color("#59628a"))
	if R.kind in ["cave", "temple"]: # the ceiling, stalactites hanging from it
		for i in FW:
			var X := x0 + i
			var drop := 4 + posmod(floori(X / 9.0) * 7919, 9) + (6 if posmod(X, 9) == 4 else 0) - absi(posmod(X, 9) - 4)
			for y in drop:
				if R.kind == "cave":
					im.set_pixel(i, y, Color("#2a1e3c") if y == drop - 1 else Color("#05030a"))
				elif y < 5: # the temple's: a beam of hewn blocks
					im.set_pixel(i, y, Color("#1f3634") if y == 4 else (Color("#0c1716") if posmod(i, 19) else Color("#040808")))
	if R.kind == "volcano": # its crater glows, and lava runs down
		var rim := HZ - roundi(CONE_H * SIL)
		for y in range(rim - 12, rim):
			for i in range(CONE_X - 22, CONE_X + 23):
				if dith(i, y, 0.55 * (1.0 - Vector2((i - CONE_X) / 22.0, (y - rim) / 12.0).length())):
					im.set_pixel(i, y, Color("#5a1c1c"))
		for i in range(CONE_X - 7, CONE_X + 8):
			im.set_pixel(i, rim, Color("#c04a28") if absi(i - CONE_X) < 4 else Color("#7a2620"))
		for run in [[-3, -0.55, 17], [1, 0.12, 24], [4, 0.75, 14]]:
			for j in run[2]:
				im.set_pixel(CONE_X + roundi(run[0] + run[1] * j + sin(j * 0.7 + run[0]) * 0.9), rim + 1 + j, Color("#a83a24") if j < run[2] / 2 else Color("#5e1e1c"))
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
		"coast": # what the last wave left in the hollows
			for k in FW / 26:
				var a := rng.randi_range(4, FW - 30)
				var b := rng.randi_range(HZ + 8, FH - 6)
				var L := rng.randi_range(7, 18)
				for j in 3:
					for i in range(j, L - j):
						im.set_pixel(a + i, b + j, Color("#5b7f88") if j == 0 and posmod(i, 5) < 3 else Color("#16252e"))
		"temple": # dark water, and the paving that still stands out of it
			for k in FW / 7:
				var a := rng.randi_range(0, FW - 13)
				var b := rng.randi_range(HZ + 3, FH - 2)
				for i in rng.randi_range(4, 12):
					im.set_pixel(a + i, b, Color("#2f5a5a") if posmod(i, 6) != 5 else Color("#1a3a3c"))
			for k in FW / 22:
				var a := rng.randi_range(2, FW - 24)
				var b := rng.randi_range(HZ + 7, FH - 8)
				var L := rng.randi_range(9, 18)
				for j in 5:
					for i in L:
						im.set_pixel(a + i + (4 - j), b + j, Color("#070f11") if j == 4 else (Color("#3c504c") if j == 0 else Color("#2a3a38")))
		"burnt": # drifts of ash, and charred sticks with a little fire left in them
			for k in FW / 12:
				var a := rng.randi_range(0, FW - 26)
				var b := rng.randi_range(HZ + 5, FH - 4)
				var L := rng.randi_range(10, 24)
				for j in 3:
					for i in range(j * 2, L - j * 2):
						if dith(a + i, b - j, 0.6 - j * 0.12):
							im.set_pixel(a + i, b - j, Color("#6b655f") if j == 2 else Color("#524c48"))
			for k in FW / 20:
				var a := rng.randi_range(0, FW - 10)
				var b := rng.randi_range(HZ + 6, FH - 3)
				for i in rng.randi_range(4, 9):
					im.set_pixel(a + i, b - i / 3, Color("#0d0b0b") if i != 2 or k % 3 else Color("#a8442a"))
		"peak": # split rock
			for k in FW / 11:
				var a := rng.randi_range(0, FW - 14)
				var b := rng.randi_range(HZ + 5, FH - 3)
				for i in rng.randi_range(4, 13):
					var y := b + roundi(sin(i * 0.9 + k) * 1.1)
					im.set_pixel(a + i, y, Color("#0f1118"))
					im.set_pixel(a + i, y + 1, Color("#495066"))
		"volcano": # cracks with lava deep in them, some still hot
			for k in FW / 14:
				var a := rng.randi_range(0, FW - 16)
				var b := rng.randi_range(HZ + 7, FH - 3)
				var L := rng.randi_range(5, 14)
				for i in L:
					var y := b + roundi(sin(i * 0.8 + k) * 1.2)
					im.set_pixel(a + i, y + 1, Color("#0f0d10"))
					im.set_pixel(a + i, y, Color("#8a2c20") if k % 3 == 0 and i > 1 and i < L - 2 else Color("#3a1618"))
	return im


## Sky pixels of a backdrop (stars and lines are only drawn there: they hide behind the skyline).
static func sky_mask(R: Dictionary, im: Image) -> PackedByteArray:
	var sky := {}
	for h in R.sky + ["#c8d0ff", "#5a6488", "#9a4a2c", "#5a1c1c"]:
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
		"coast": # the board's rain, coming down on the shore
			for d in BoardScene.rain(t):
				if d.z < 0.0 or d.y > HZ + 2:
					BoardScene.drop(d, _dot.bind(ci))
		"temple": # drops from the ceiling, and their rings
			for k in 9:
				var u := fposmod(t * 0.33 + k * 0.37, 1.0)
				var x := float(posmod(k * 97 + 31, W))
				var floor_y := HZ + 12.0 + posmod(k * 41, FH - HZ - 22)
				if u < 0.3:
					_px(ci, x, 6.0 + (floor_y - 6.0) * u * u / 0.09, Color("#8fc4c0"))
				elif u < 0.62:
					var r := (u - 0.3) * 26.0
					for i in 14:
						_px(ci, x + cos(i * TAU / 14.0) * r, floor_y + sin(i * TAU / 14.0) * r * 0.4, Color("#5f9a98") if u < 0.45 else Color("#2f5a5a"))
		"burnt": # ash coming down
			for k in W / 7:
				var y := fposmod(k * 53.0 + t * (5.0 + posmod(k, 4) * 1.7), FH + 6.0) - 3.0
				var x := fposmod(k * 89.3 + sin(t * 0.5 + k * 1.91) * 7.0, W)
				_px(ci, x, y, Color("#8a837c") if posmod(k, 3) == 0 else Color("#59534f"))
		"peak": # the wind carries shreds of cloud over the rock
			for k in W / 11:
				var L := 7 + posmod(k, 4) * 4
				var x := fposmod(k * 47.3 + t * (34.0 + posmod(k, 3) * 11.0), W + 40.0) - 20.0
				var y := HZ - 4 + posmod(k * 31, FH - HZ)
				for i in L:
					if posmod(i, 5) != 4:
						_px(ci, x + i, y, Color("#3f4660") if i < 2 or i > L - 3 else Color("#586080"))
		"volcano": # embers going up, and cooling as they go
			for k in W / 13:
				var up := fposmod(k * 0.377 + t * (0.05 + posmod(k, 4) * 0.012), 1.0)
				var x := fposmod(k * 67.3 + sin(t * 0.9 + k * 2.1) * 6.0 + up * 16.0, W)
				var y := FH - posmod(k * 23, 60) - up * 74.0
				_px(ci, x, y, Color("#f0904a") if up < 0.3 else (Color("#a8442a") if up < 0.65 else Color("#4e2428")))


static func _dot(x: int, y: int, col: Color, ci: CanvasItem) -> void:
	_px(ci, x, y, col)


static func _px(ci: CanvasItem, x: float, y: float, col: Color) -> void:
	ci.draw_rect(Rect2(floorf(x), floorf(y), 1, 1), col)
