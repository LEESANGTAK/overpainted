extends SceneTree
## Turns ElevenLabs candidates for the spirits' notes (audio-candidates/sfx/note_<a..f>/*.mp3, tools/sfx.mjs) into
## game files: finds each one's pitch, brings it to A flat 4 (415.3 Hz, the key of s_clear_1), trims, levels and saves it.
##   godot --headless --path godot --script <repo>/tools/tune-notes.gd                      measure every candidate
##   ... -- a=<file name without .mp3> b=... c=...      write those as godot/audio/sfx/note_<x>_1.wav, then --import
## The modelled notes of tools/make-notes.gd stand in for the colours without a picked recording.

const RATE := 44100
const BASE := 415.305
const OUT_SECONDS := 1.9
const LOUD := 0.13     ## RMS over the first 0.4 s, as tools/make-notes.gd


func _initialize() -> void:
	var root_dir := ProjectSettings.globalize_path("res://").path_join("../audio-candidates/sfx")
	var picks := {}
	for a in OS.get_cmdline_user_args():
		picks[a.get_slice("=", 0)] = a.get_slice("=", 1)
	for k in "abcdef":
		var dir := root_dir.path_join("note_" + k)
		if not DirAccess.dir_exists_absolute(dir):
			continue
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".mp3") or (not picks.is_empty() and picks.get(k, "") != f.get_basename()):
				continue
			var x := _decode(dir.path_join(f))
			var on := _onset(x)
			var p := _pitch(x, on)
			print("%s %s  at %.2f s  %.1f Hz (%+.2f semitones)  clear %.2f  strikes %d  -20 dB after %.2f s" % [k, f.get_basename(), float(on) / RATE, p[0],
				12.0 * log(p[0] / BASE) / log(2.0), p[1], _strikes(x), _fall(x, on)])
			if picks.has(k):
				_write(x, on, p[0], "res://audio/sfx/note_%s_1.wav" % k)
	quit()


func _decode(path: String) -> PackedFloat32Array:
	var s := AudioStreamMP3.new()
	s.data = FileAccess.get_file_as_bytes(path)
	var pb := s.instantiate_playback()
	pb.start()
	var out := PackedFloat32Array()
	var n := int(s.get_length() * AudioServer.get_mix_rate())
	while out.size() < n:
		var got := pb.mix_audio(1.0, 1024)
		if got.is_empty(): # the file ends a few samples early
			break
		for v in got:
			out.append((v.x + v.y) * 0.5)
	# the mixer hands it over at its own rate: bring it back to RATE
	var step := AudioServer.get_mix_rate() / RATE
	return _resample(out, 0, step, int(n / step) - 2)


func _resample(x: PackedFloat32Array, from: int, step: float, n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var p := from + i * step
		var j := int(p)
		if j < 1 or j + 2 >= x.size():
			continue
		var t := p - j # cubic
		var a := x[j - 1]
		var b := x[j]
		var c := x[j + 1]
		var d := x[j + 2]
		out[i] = b + 0.5 * t * (c - a + t * (2.0 * a - 5.0 * b + 4.0 * c - d + t * (3.0 * (b - c) + d - a)))
	return out


func _env(x: PackedFloat32Array) -> PackedFloat32Array: # RMS every 10 ms
	var w := RATE / 100
	var out := PackedFloat32Array()
	for j in x.size() / w:
		var sq := 0.0
		for i in w:
			sq += x[j * w + i] * x[j * w + i]
		out.append(sqrt(sq / w))
	return out


func _onset(x: PackedFloat32Array) -> int:
	var top := 0.0
	for v in x:
		top = maxf(top, absf(v))
	for i in x.size():
		if absf(x[i]) > top * 0.06:
			return maxi(0, i - 90)
	return 0


func _strikes(x: PackedFloat32Array) -> int:
	var e := _env(x)
	var top := 0.0
	for v in e:
		top = maxf(top, v)
	var n := 0
	var last := -20
	for j in range(e.size()):
		var before := e[maxi(0, j - 4)] if j >= 4 else 0.0
		if e[j] > top * 0.15 and e[j] > before * 1.8 and j - last > 10:
			n += 1
			last = j
	return n


func _fall(x: PackedFloat32Array, on: int) -> float:
	var e := _env(x)
	var top := 0.0
	var at := 0
	for j in e.size():
		if e[j] > top:
			top = e[j]
		if e[j] > top * 0.1:
			at = j
	return at * 0.01 - float(on) / RATE


## [Hz, 0..1]: the period the ringing repeats at, and how exactly it does.
func _pitch(x: PackedFloat32Array, on: int) -> Array:
	var a := on + int(0.06 * RATE)
	var n := mini(12000, x.size() - a - 700)
	var best := -1.0
	var r := PackedFloat32Array()
	r.resize(402)
	for lag in range(20, 402): # 110 Hz .. 2.2 kHz
		var xy := 0.0
		var xx := 0.0
		var yy := 0.0
		for i in range(a, a + n, 2):
			xy += x[i] * x[i + lag]
			xx += x[i] * x[i]
			yy += x[i + lag] * x[i + lag]
		r[lag] = xy / maxf(sqrt(xx * yy), 1e-9)
		best = maxf(best, r[lag])
	for lag in range(21, 401): # the shortest period nearly as good as the best is the note, not an octave under it
		if r[lag] > best * 0.93 and r[lag] >= r[lag - 1] and r[lag] >= r[lag + 1]:
			var den := r[lag - 1] - 2.0 * r[lag] + r[lag + 1]
			var d := 0.5 * (r[lag - 1] - r[lag + 1]) / den if den != 0.0 else 0.0
			return [_fine(x, a, RATE / (lag + d)), r[lag]]
	return [BASE, 0.0]


func _fine(x: PackedFloat32Array, a: int, f0: float) -> float:
	var best := 0.0
	var at := f0
	var n := mini(26000, x.size() - a)
	for c in range(-50, 51, 2):
		var f := f0 * pow(2.0, c / 1200.0)
		var k := 2.0 * cos(TAU * f / RATE)
		var p := 0.0
		var q := 0.0
		for i in range(a, a + n):
			var s := x[i] + k * p - q
			q = p
			p = s
		var e := p * p + q * q - k * p * q
		if e > best:
			best = e
			at = f
	return at


func _write(x: PackedFloat32Array, on: int, hz: float, path: String) -> void:
	# to the nearest octave of A flat: a small shift keeps the instrument's own colour
	var oct := roundf(log(hz / BASE) / log(2.0))
	var y := _resample(x, on, BASE / hz, int(OUT_SECONDS * RATE))
	if oct != 0.0:
		print("  note: recorded %+d octave(s) from A flat 4, shifted all the way" % oct)
	var sq := 0.0
	var head := int(0.4 * RATE)
	var top := 0.0
	for i in head:
		sq += y[i] * y[i]
	for v in y:
		top = maxf(top, absf(v))
	var g := minf(LOUD / sqrt(sq / head), 0.85 / top)
	var tail := int(0.5 * RATE)
	var data := PackedByteArray()
	data.resize(y.size() * 2)
	for i in y.size():
		var v := y[i] * g * minf(1.0, i / 40.0) * minf(1.0, float(y.size() - 1 - i) / tail)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.save_to_wav(path)
	print("  wrote ", path, "  peak %.2f" % (top * g))
