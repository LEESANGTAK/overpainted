extends SceneTree
## The spirits' notes: one sound per colour (A..F), all on A flat 4 (415.3 Hz), the note the clear's recording
## (s_clear_1) is centred on. The game pitches them along the melody (soul_view.gd). Modelled on how the
## instruments ring (a plucked string's loop, struck bars' and bells' own partials, finger and breath noise), in one
## shared night-air reverb. Writes godot/audio/sfx/note_<d..f>_1.wav, all equally loud, and checks their pitch.
##   godot --headless --path godot --script <repo>/tools/make-notes.gd      then: godot --headless --path godot --import
## Also audio-candidates/notes/compare.wav (not in git): the tune in A, B, C with audio-candidates/notes/old, then the new.

const RATE := 32000
const BASE := 415.305
const SECONDS := 2.3
const LOUD := 0.13     ## RMS over the first 0.4 s
const WET := 0.30
const TUNE := [-5, 0, 2, 4, 2, 7, 4, 9, 7, 12]  ## soul_view.gd's, in semitones

var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_rng.seed = 7
	var made := {}
	for k in "abcdef":
		var dry: PackedFloat32Array = call("_voice_" + k)
		var out := _finish(_air(dry))
		made[k] = out
		if k in "def": # (a, b, c are recordings: tools/tune-notes.gd)
			_save(out, "res://audio/sfx/note_%s_1.wav" % k)
		print("note_%s  %+.1f cents  peak %.2f  rings %.2f s" % [k, _cents(out), _peak(out), _ring(out)])
	_compare(made)
	quit()


func _blank() -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(int(SECONDS * RATE))
	return a


# ---------- the instruments ----------

## Partials [ratio, level, seconds to -60 dB], each a pair a hair apart, so it shimmers as it dies.
func _bars(parts: Array, attack: float, spread := 0.0006) -> PackedFloat32Array:
	var out := _blank()
	for p in parts:
		var f: float = BASE * p[0]
		if f > RATE * 0.45:
			continue
		var fall := exp(-6.9 / (p[2] * RATE))
		var e: float = p[1]
		var ph := _rng.randf() * 0.4
		for i in out.size():
			var t := float(i) / RATE
			out[i] += e * (0.62 * sin(TAU * f * (1.0 - spread * 0.62) * t + ph) + 0.38 * sin(TAU * f * (1.0 + spread) * t))
			e *= fall
	for i in int(attack * RATE):
		out[i] *= 0.5 - 0.5 * cos(PI * i / (attack * RATE))
	return out


## The touch at the start: a puff of noise between two one-pole filters.
func _touch(out: PackedFloat32Array, level: float, seconds: float, low: float, high: float) -> void:
	var a := 1.0 - exp(-TAU * high / RATE)
	var b := 1.0 - exp(-TAU * low / RATE)
	var y := 0.0
	var z := 0.0
	for i in int(seconds * 5.0 * RATE):
		y += a * (_rng.randf_range(-1, 1) - y)
		z += b * (y - z)
		out[i] += (y - z) * level * exp(-float(i) / (seconds * RATE)) * minf(1.0, i / 20.0)


## A harp string: a pluck running round a loop as long as one period, losing its brightness every turn.
func _voice_a() -> PackedFloat32Array:
	var out := _blank()
	for s in 2: # two strings, a hair apart
		var period := RATE / (BASE * (1.0 + (s - 0.4) * 0.0007)) - 0.5 # (the averaging below is half a sample)
		var n := int(period - 0.3)
		var frac := period - n
		var ap := (1.0 - frac) / (1.0 + frac)
		var line := PackedFloat32Array()
		line.resize(n)
		var soft := 0.0
		for i in n:
			soft += 0.24 * (_rng.randf_range(-1, 1) - soft)
			line[i] = soft
		var pluck := line.duplicate() # plucked a quarter of the way along: some harmonics go missing
		for i in n:
			line[i] = pluck[i] - 0.8 * pluck[(i + n - n / 4) % n]
		var mean := 0.0
		for v in line:
			mean += v / n
		for i in n:
			line[i] -= mean
		var at := 0
		var last := 0.0
		var x1 := 0.0
		var y1 := 0.0
		for i in out.size():
			var v := line[at]
			out[i] += v * (0.6 if s == 0 else 0.4)
			var avg := (v + last) * 0.5 * 0.9955
			last = v
			var y := ap * avg + x1 - ap * y1
			x1 = avg
			y1 = y
			line[at] = y
			at = (at + 1) % n
	var body := _bars([[1.0, 0.16, 1.6], [2.0, 0.05, 1.0]], 0.006)
	for i in out.size():
		out[i] += body[i]
	return out


## A small glass bell.
func _voice_b() -> PackedFloat32Array:
	var out := _bars([[1.0, 1.0, 3.0], [2.0, 0.22, 2.0], [2.756, 0.26, 1.5], [5.404, 0.13, 0.8], [8.93, 0.05, 0.35]], 0.003, 0.0009)
	_touch(out, 0.35, 0.004, 2500, 9000)
	return out


## A kalimba: a thumb leaves a steel tine on a wooden box.
func _voice_c() -> PackedFloat32Array:
	var out := _bars([[1.0, 1.0, 2.0], [2.0, 0.10, 0.9], [3.0, 0.06, 0.6], [6.27, 0.16, 0.16], [0.5, 0.08, 0.12]], 0.002, 0.0004)
	_touch(out, 0.9, 0.007, 250, 1800)
	return out


## An ocarina, blown softly and let go.
func _voice_d() -> PackedFloat32Array:
	var out := _blank()
	var ph := 0.0
	var y := 0.0
	var z := 0.0
	for i in out.size():
		var t := float(i) / RATE
		ph += TAU * BASE * (1.0 + 0.0035 * sin(TAU * 5.1 * t) * clampf((t - 0.25) * 3.0, 0.0, 1.0)) / RATE
		var env := (1.0 - exp(-t / 0.028)) * exp(-maxf(0.0, t - 0.12) * 3.1)
		y += 0.22 * (_rng.randf_range(-1, 1) - y)
		z += 0.08 * (y - z)
		out[i] = env * (sin(ph) + 0.13 * sin(2.0 * ph) + 0.09 * sin(3.0 * ph) + (y - z) * (0.25 + 0.5 * exp(-t / 0.04)))
	return out


## A wet finger round a glass.
func _voice_e() -> PackedFloat32Array:
	var out := _bars([[1.0, 1.0, 2.6], [2.0, 0.24, 2.0], [3.01, 0.10, 1.4], [4.2, 0.03, 0.9]], 0.07, 0.0022)
	_touch(out, 0.10, 0.05, 1200, 5000)
	return out


## A marimba bar over its tube.
func _voice_f() -> PackedFloat32Array:
	var out := _bars([[1.0, 1.0, 1.5], [3.93, 0.24, 0.35], [9.4, 0.07, 0.10]], 0.002, 0.0003)
	_touch(out, 0.7, 0.005, 300, 1500)
	return out


# ---------- the air ----------

## Four damped echoes and two diffusers: the clearing at night, far trees answering darkly.
func _air(dry: PackedFloat32Array) -> PackedFloat32Array:
	var n := dry.size()
	var wet := PackedFloat32Array()
	wet.resize(n)
	var pre := int(0.018 * RATE)
	for d in [1187, 1361, 1523, 1759]:
		var line := PackedFloat32Array()
		line.resize(d)
		var g := pow(10.0, -3.0 * d / (1.9 * RATE)) # 1.9 s to -60 dB
		var lp := 0.0
		var at := 0
		for i in range(pre, n):
			var v := line[at]
			wet[i] += v * 0.25
			lp += 0.45 * (v - lp)
			line[at] = dry[i - pre] + lp * g
			at = (at + 1) % d
	for d in [241, 83]:
		var line := PackedFloat32Array()
		line.resize(d)
		var at := 0
		for i in n:
			var v := line[at]
			var x := wet[i] + 0.6 * v
			wet[i] = v - 0.6 * x
			line[at] = x
			at = (at + 1) % d
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = dry[i] + wet[i] * WET
	return out


func _finish(a: PackedFloat32Array) -> PackedFloat32Array:
	var sq := 0.0
	var head := int(0.4 * RATE)
	for i in head:
		sq += a[i] * a[i]
	var g := LOUD / sqrt(sq / head)
	if _peak(a) * g > 0.85:
		g = 0.85 / _peak(a)
	var tail := int(0.35 * RATE)
	for i in a.size():
		a[i] *= g * minf(1.0, float(a.size() - 1 - i) / tail)
	return a


# ---------- checks and files ----------

func _peak(a: PackedFloat32Array) -> float:
	var p := 0.0
	for v in a:
		p = maxf(p, absf(v))
	return p


## How far the note is from A flat 4: the loudest frequency near it.
func _cents(a: PackedFloat32Array) -> float:
	var best := 0.0
	var best_at := 0.0
	for c in range(-60, 61, 2):
		var k := 2.0 * cos(TAU * BASE * pow(2.0, c / 1200.0) / RATE)
		var p := 0.0
		var q := 0.0
		for i in range(1600, 33600):
			var s := a[i] + k * p - q
			q = p
			p = s
		var e := p * p + q * q - k * p * q
		if e > best:
			best = e
			best_at = c
	return best_at


## Seconds until it has fallen by 30 dB.
func _ring(a: PackedFloat32Array) -> float:
	var w := RATE / 20
	var top := 0.0
	var at := 0.0
	for j in a.size() / w:
		var sq := 0.0
		for i in w:
			sq += pow(a[j * w + i], 2)
		var r := sqrt(sq / w)
		top = maxf(top, r)
		if r > top * 0.0316:
			at = (j + 1) * 0.05
	return at


func _save(a: PackedFloat32Array, path: String) -> void:
	var data := PackedByteArray()
	data.resize(a.size() * 2)
	for i in a.size():
		data.encode_s16(i * 2, int(clampf(a[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.save_to_wav(path)


func _compare(made: Dictionary) -> void:
	var dir := ProjectSettings.globalize_path("res://").path_join("../audio-candidates/notes")
	if not FileAccess.file_exists(dir + "/old/note_a_1.wav"):
		return
	var out := PackedFloat32Array()
	out.resize(RATE * 18)
	for pass_no in 2:
		for i in TUNE.size():
			var k: String = "abc"[i % 3]
			var src: PackedFloat32Array = made[k]
			if pass_no == 0:
				var b := FileAccess.get_file_as_bytes(dir + "/old/note_%s_1.wav" % k)
				src = PackedFloat32Array()
				for j in (b.size() - 44) / 2:
					src.append(b.decode_s16(44 + j * 2) / 32768.0)
			var step := pow(2.0, TUNE[i] / 12.0)
			var at := int((pass_no * 9.0 + 0.2 + i * 0.65) * RATE)
			for j in int((src.size() - 1) / step):
				if at + j < out.size():
					var x := j * step
					out[at + j] += lerpf(src[int(x)], src[int(x) + 1], x - int(x)) * 0.6
	_save(out, dir + "/compare.wav")
