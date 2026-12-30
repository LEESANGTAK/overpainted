extends RefCounted
## The weather round a board, by kind of region (region_art.gd, 2026-12-31). The scene itself is a painting:
## art/soul/bg.png for the forest, bg_<kind>.png for the others (how they were made: mockups/region-bg).
## The weather is drawn between the scene and the slabs, so it never passes over a stone or the board; only the coast's
## rain comes down in front of it, each drop to a place of its own (rain(), and _draw_rain() in soul_view.gd).

const FW := 256
const FH := 160
const BAYER := [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
const FLAKES := 80
const FLIES := 15
## Where the marsh's painting has open water, for the rings.
const WATER := [[52, 65], [207, 65], [76, 147], [178, 147]]
## Where the drops fall in the temple's, and where fire still sits in the burnt forest's logs.
const POOLS := [[22, 116], [235, 122], [60, 151], [105, 149], [160, 151]]
const EMBERS := [[5, 60], [203, 37], [86, 142], [197, 152], [84, 140], [199, 155]]
## Where the volcano's painting has open lava.
const LAVA := [[7, 90], [16, 92], [249, 88], [238, 92], [9, 149], [20, 153], [31, 157], [240, 156], [228, 154], [250, 150]]


## This moment's weather, through put(x, y, colour).
static func weather(kind: String, t: float, put: Callable) -> void:
	match kind:
		"snow": # driven across by a wind that comes and goes
			var blown := t * 9.0 + sin(t * 0.37) * 14.0 + sin(t * 0.83) * 5.0
			for k in FLAKES:
				var near := k % 5 == 0
				var speed := (20.0 if near else 9.0) + (k * 7 % 5) * 1.6
				var y := fposmod(k * 53.7 + t * speed, FH + 8.0) - 4.0
				var x := fposmod(k * 89.3 - blown * (1.7 if near else 1.0) + sin(t * 1.1 + k * 1.91) * 3.0, FW)
				var col := Color("#eef4ff") if near else (Color("#b4c2ea") if k % 3 else Color("#8494c4"))
				put.call(floori(x), floori(y), col)
				if near:
					put.call(floori(x) + 1, floori(y), col)
					put.call(floori(x), floori(y) + 1, Color("#b4c2ea"))
		"marsh": # mist in long low banks, and a ring on the water now and then
			for k in 11:
				var on := 0.55 + 0.45 * sin(t * 0.3 + k * 2.13)
				var half := 20.0 + k * 7 % 15
				var tall := 3.0 + k % 3
				var cx := fposmod(k * 83.3 + t * (2.0 + k % 3), FW + 80.0) - 40.0
				var cy := 44 + k * 37 % 104
				for j in range(-int(tall), int(tall) + 1):
					for i in range(-int(half), int(half) + 1):
						var d := 1.0 - (i * i) / (half * half) - (j * j) / (tall * tall)
						var x := floori(cx) + i
						if d > 0.0 and BAYER[(cy + j) & 3][x & 3] < d * on * 12.0: # (the pattern stands still, the mist moves through it)
							put.call(x, cy + j, Color("#55716a"))
			for k in WATER.size():
				var p: Array = WATER[k]
				var r := fposmod(t * 0.42 + k * 0.29, 1.0) * 9.0
				if r < 7.0:
					for i in 16:
						put.call(roundi(p[0] + cos(i * TAU / 16.0) * r), roundi(p[1] + sin(i * TAU / 16.0) * r * 0.4), Color("#7ab0a8") if r < 4.0 else Color("#3e6a6a"))
		"cave": # spores rising, glowing and going out
			for k in 34:
				var ph := k * 2.7
				var y := FH - fposmod(k * 41.0 + t * (3.5 + k % 4), FH - 24.0)
				var x := fposmod(k * 71.3 + sin(t * 0.6 + ph) * 7.0, FW)
				var glow := sin(t * 1.3 + ph)
				if glow < -0.4:
					continue
				put.call(floori(x), floori(y), Color("#a4f0dc") if glow > 0.4 else Color("#4a8a90"))
				if glow > 0.6 and k % 3 == 0:
					for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						put.call(floori(x) + d.x, floori(y) + d.y, Color("#2e6068"))
		"canyon": # sand carried across, in gusts
			var blown := t * 26.0 + sin(t * 0.41) * 30.0 + sin(t * 0.97) * 8.0
			for k in 58:
				var near := k % 4 == 0
				var x := fposmod(k * 57.1 + blown * (1.5 if near else 0.8 + (k % 5) * 0.08), FW + 12.0) - 6.0
				var y := 26.0 + fposmod(k * 29.7, FH - 30.0) + sin(t * 1.1 + k * 1.3) * 2.5
				for i in (5 if near else 2):
					put.call(floori(x) - i, floori(y), Color("#d8a878") if near and i < 2 else Color("#9a6c4c"))
		"coast": # (the rain is apart, in rain()) the sea breaking over the rocks at both sides
			for k in 5:
				var side := k % 2
				var u := fposmod(t * 0.21 + k * 0.23, 1.0) * 2.2
				if u < 1.0:
					for i in 16:
						var a := -PI * (0.2 + 0.6 * i / 15.0)
						var far := 9.0 + (i * 7 + k * 3) % 9
						var x: float = [22.0, 232.0][side] + (k - 2) * 3.0 + cos(a) * far * u * 1.2
						var y := 40.0 + sin(a) * far * 1.7 * u + 22.0 * u * u
						put.call(floori(x), floori(y), Color("#dcecec") if u < 0.45 else (Color("#8fb0b8") if u < 0.75 else Color("#56737e")))
		"temple": # dust in the shaft of light, and drops falling into the water round the platform
			for k in 16:
				var up := fposmod(k * 0.313 + t * 0.03, 1.0)
				var x := 128.0 + sin(k * 2.7 + t * 0.21) * (5.0 + up * 17.0)
				if sin(t * 0.9 + k * 1.9) > -0.2:
					put.call(floori(x), floori(3.0 + up * 44.0), Color("#b8d8c8") if up < 0.4 else Color("#6c9488"))
			for k in POOLS.size():
				var p: Array = POOLS[k]
				var u := fposmod(t * 0.29 + k * 0.37, 1.0)
				if u < 0.16:
					var y: float = p[1] * u * u / 0.0256
					put.call(p[0], floori(y), Color("#a8d4cc"))
					put.call(p[0], floori(y) - 1, Color("#5a8a86"))
				elif u < 0.5:
					var r := (u - 0.16) * 27.0
					for i in 18:
						put.call(roundi(p[0] + cos(i * TAU / 18.0) * r), roundi(p[1] + sin(i * TAU / 18.0) * r * 0.4), Color("#7ab8b0") if u < 0.3 else Color("#355f60"))
		"burnt": # ash coming down, and embers that glow up as the wind passes
			for k in EMBERS.size():
				var p: Array = EMBERS[k]
				var glow := sin(t * 1.1 + k * 1.7) + 0.4 * sin(t * 5.0 + k)
				if glow > 0.0:
					for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
						put.call(p[0] + d.x, p[1] + d.y, Color("#f08a40") if glow > 0.8 and d == Vector2i.ZERO else Color("#a8402a"))
				var up := fposmod(k * 0.31 + t * 0.14, 1.0)
				put.call(floori(p[0] + sin(t * 1.3 + k) * 3.0 + up * 9.0), floori(p[1] - up * 30.0), Color("#d8683a") if up < 0.35 else Color("#5e2e28"))
			for k in 58:
				var near := k % 5 == 0
				var y := fposmod(k * 53.7 + t * (9.0 if near else 5.0 + k % 3), FH + 6.0) - 3.0
				var x := fposmod(k * 89.3 + sin(t * 0.5 + k * 1.91) * 8.0 + t * 1.5, FW)
				put.call(floori(x), floori(y), Color("#a8a09a") if near else (Color("#7a736e") if k % 3 else Color("#5c5652")))
				if near:
					put.call(floori(x) + 1, floori(y), Color("#7a736e"))
		"peak": # cloud torn over the summit; far off, now and then, a storm lights a cloud from inside
			for k in 3:
				var u := fposmod(t + [0.0, 3.1, 7.4][k], 11.0) # (faint and without a bolt: it must not pass for the player's lightning)
				var on := maxf(0.0, 1.0 - absf(u - 0.25) / 0.25) + 0.6 * maxf(0.0, 1.0 - absf(u - 0.8) / 0.35)
				if on > 0.0:
					var c: Array = [[24, 10], [88, 12], [218, 9]][k]
					for y in range(-7, 8):
						for x in range(-26, 27):
							var d := 1.0 - Vector2(x / 26.0, y / 7.0).length()
							if d > 0.0 and c[1] + y >= 0 and BAYER[posmod(c[1] + y, 4)][posmod(c[0] + x, 4)] < d * on * 9.0:
								put.call(c[0] + x, c[1] + y, Color("#6c7298"))
			for k in 20:
				var long := 9 + k * 5 % 14
				var x := fposmod(k * 67.3 + t * (46.0 + k % 4 * 13.0), FW + 60.0) - 30.0
				var y := 38 + k * 37 % 118 + roundi(sin(t * 0.7 + k) * 2.0)
				for i in long:
					if (i + k) % 5 != 4:
						put.call(floori(x) + i, y + (1 if i > long / 2 else 0), Color("#59627c") if i > 2 and i < long - 3 else Color("#434a60"))
		"volcano": # the lava glimmers and throws embers, the crater spits, and ash comes down over it all
			for k in 30:
				var up := fposmod(k * 0.413 + t * 0.07, 1.0)
				var x := fposmod(k * 61.7 + sin(t * 0.13 + k) * 20.0, FW)
				put.call(floori(x + sin(t * 0.8 + k * 1.7) * 2.0), floori(up * FH), Color("#6a666c") if k % 3 else Color("#85808a"))
			for k in LAVA.size():
				var p: Array = LAVA[k]
				var glow := sin(t * 1.4 + k * 2.3)
				if glow > 0.0:
					for i in 3 + k % 3:
						put.call(p[0] + i, p[1] + i % 2, Color("#e8823a") if glow > 0.6 and i in [1, 2] else Color("#b8442a"))
				for j in 3: # each pool's embers, drifting in over the ground as they cool
					var up := fposmod(j / 3.0 + k * 0.17 + t * 0.16, 1.0)
					var x: float = p[0] + (1.0 if p[0] < FW / 2.0 else -1.0) * up * (8.0 + (k * 5 + j * 7) % 18) + sin(t * 1.7 + k + j * 2.0) * 2.0
					put.call(floori(x), floori(p[1] - up * (34.0 + (k * 11 + j * 13) % 26)), Color("#ffb060") if up < 0.25 else (Color("#d85a30") if up < 0.6 else Color("#6e2a28")))
			for k in 9: # sparks out of the crater
				var up := fposmod(k * 0.271 + t * 0.4, 1.0)
				var side := sin(k * 4.7) * 13.0
				put.call(floori(164.0 + side * up), floori(12.0 - 17.0 * up + 17.0 * up * up), Color("#f09048") if up < 0.4 else Color("#a03a28"))
		"forest": # fireflies: each wanders, lights up and goes out
			for k in FLIES:
				var ph := k * 2.39
				var side := -1.0 if k % 2 else 1.0 # to the left and right of the board, a few behind it
				var x := FW / 2.0 + side * (58.0 + fposmod(k * 23.7, 62.0)) + sin(t * 0.43 + ph) * 11.0 + sin(t * 0.19 + ph * 2.0) * 7.0
				var y := 42.0 + fposmod(k * 41.3, 98.0) + sin(t * 0.61 + ph * 1.7) * 7.0
				var glow := sin(t * 1.25 + ph * 3.0)
				if glow < 0.0:
					continue
				var px := floori(x)
				var py := floori(y)
				put.call(px, py, Color("#f2ffa0") if glow > 0.45 else Color("#8aa83c"))
				if glow > 0.45:
					for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						put.call(px + d.x, py + d.y, Color("#8aa83c"))
				if glow > 0.8:
					for d in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
						put.call(px + d.x, py + d.y, Color("#46602a"))


const DROPS := 84
const DROP_EVERY := 1.35 ## seconds from one drop to the next in its place: the longest fall and its splash
const SPLASH := 0.3
const SEA := 44          ## above this the coast's painting is sea and sky: no splash to be seen there

## The rain now: for each drop where it lands (x, y) and its age in seconds, negative while it still falls.
static func rain(t: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for k in DROPS:
		var at := t / DROP_EVERY + k * 0.618
		var h := hash(Vector2i(k, floori(at))) # a new place each time
		var x := h % FW
		var y := 28 + (h >> 10) % (FH - 28)
		var age := (at - floorf(at)) * DROP_EVERY - (y + 6.0) / _fall(y)
		if age < SPLASH:
			out.append(Vector3(x, y, age))
	return out


## Nearer drops come down faster, art pixels a second.
static func _fall(y: float) -> float:
	return 130.0 + y * 0.4


## One drop, through put(x, y, colour): a streak on the wind until it lands, then its splash.
## Over the board it is brighter, or the grey slabs would hide it.
static func drop(d: Vector3, put: Callable, over_slabs := false) -> void:
	var x := int(d.x)
	var y := int(d.y)
	var near := y > 84
	var bright := Color("#a9c2cc") if near else Color("#6f8b97")
	var dim := Color("#718c98") if near else Color("#4c6571")
	if over_slabs:
		bright = Color("#e2f2fa")
		dim = Color("#a6c2d2")
	if d.z < 0.0:
		var up := -d.z * _fall(d.y)
		for i in (6 if near else 4):
			var h := up + i
			put.call(floori(x + h * 0.4), floori(y - h), bright if i == 0 else dim)
	elif y < SEA:
		return
	elif d.z < 0.08:
		for p in [[0, 0], [-1, -1], [1, -1]]:
			put.call(x + p[0], y + p[1], bright)
	elif d.z < 0.17:
		for p in [[-2, -2], [2, -2], [-1, 0], [1, 0]]:
			put.call(x + p[0], y + p[1], bright)
		if near:
			put.call(x, y - 3, bright)
	else: # its ring, going flat
		for p in ([[-3, 0], [3, 0], [-2, 1], [2, 1], [-1, -1], [1, -1]] if near else [[-2, 0], [2, 0]]):
			put.call(x + p[0], y + p[1], dim)
