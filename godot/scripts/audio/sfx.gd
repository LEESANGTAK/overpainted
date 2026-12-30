extends Node
## Placeholder sound effects, synthesized when the game starts (no files, nothing to license). They
## are stand-ins until the sound design pass: short, soft, and tuned around D, the music's tonal
## centre, so they sit under the music rather than on top of it.
##
##   lift      a matched tile clacks and hops off (ceramic, 2026-12-07)
##   lift_mix  a two-colour tile hops off (a double click)
##   ruin      a tile that must stay was broken
##   miss      a strike with no match: the tiles the light reached rock in place
##   clear     the board is cleared (the level is won)
##   load      a collected tile lands in the truck's bed (silent until a recorded one is picked)
##   truck     the truck drives off with the load (silent until a recorded one is picked)
##   undo      undo (a scrape played backwards)
##   restart   restart (a soft swell)
##   tick      a painting opened from the list
##   tape_on, tape_off, palette   a stone set down / taken away, a palette tile set down
##
## Soulstones (2026-12-11, picked in tools/sfx-pick.html?set=soul; recorded only, no stand-in):
##   s_bolt     the lightning comes down        s_fork     it forks along the row and column
##   s_shatter  a crystal breaks                s_spirit   its spirit leaves
##   s_curse    a sealed stone was broken       s_fizzle   a strike that frees nothing; a stuck board
##   s_clear    the board is cleared            (s_wind loops under everything: music.gd)
##   note_a .. note_f   a spirit's note, one voice per colour, all A flat 4 (a, b, c: ElevenLabs, tools/tune-notes.gd;
##                         d, e, f: modelled, tools/make-notes.gd; the melody is soul_view.gd's)
##
## Recorded sounds replace a placeholder when they are there: res://audio/sfx/<name>_<k>.wav (k = 1..3,
## made with tools/sfx.mjs and picked in tools/sfx-pick.html); one of them plays at random each time.
## s_shatter_1 is the picked recording reworked (2026-12-24; two testers' notes: it rang like coins, and freeing a
## spirit hit softer than the lightning): pitched down to 0.7, its tinkle held back, a low thud and a crack under it.

const RATE := 22050
const BUS := "Sfx"
const VOLUME_DB := -10.0  ## a strike peaked at -5 dB at -6, over music peaking at -20 (2026-11-26)
const VOICES := 6
const MAX_RECORDED := 3
const NOTES := ["note_a", "note_b", "note_c", "note_d", "note_e", "note_f"]
const NOTE_GAIN := 1.0
const NOTE_VOICES := 10   ## their own players, so a ringing note is not cut off by the next strike, nor cuts it off
const SOUL := ["s_bolt", "s_fork", "s_shatter", "s_spirit", "s_curse", "s_fizzle", "s_clear"]
## the mix of mockup 4, by ear (linear gain; everything else plays at 1)
const GAIN := {"s_fork": 0.7, "s_fizzle": 0.8, "s_spirit": 0.8, "s_shatter": 0.75, "s_clear": 0.9}

var muted := false
var _streams := {}          ## name -> AudioStreamWAV (synthesized)
var _recorded := {}         ## name -> [AudioStream] picked files, used instead of the synthesized one
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _note_players: Array[AudioStreamPlayer] = []
var _next_note := 0
var _made_bus := false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var bus := AudioServer.get_bus_index(BUS)
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, BUS)
		AudioServer.set_bus_send(bus, "Master")
		_made_bus = true
	AudioServer.set_bus_volume_db(bus, VOLUME_DB)
	for i in VOICES + NOTE_VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = BUS
		# mixed by Godot, as the music (see music.gd: a runtime bus is silent in the web's sample mode)
		p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		add_child(p)
		(_players if i < VOICES else _note_players).append(p)
	_build_all()
	for sound in _streams:
		var files: Array[AudioStream] = []
		for k in range(1, MAX_RECORDED + 1):
			var path := "res://audio/sfx/%s_%d.wav" % [sound, k]
			if ResourceLoader.exists(path):
				files.append(load(path))
		if not files.is_empty():
			_recorded[sound] = files


func _exit_tree() -> void:
	for p in _players + _note_players:
		p.stop()
		p.stream = null
	if _made_bus:
		AudioServer.remove_bus(AudioServer.get_bus_index(BUS))
		_made_bus = false


func set_muted(on: bool) -> void:
	muted = on
	AudioServer.set_bus_mute(AudioServer.get_bus_index(BUS), on)


func has(sound: String) -> bool:
	return _streams.has(sound)


## "recorded" when picked files are used for this sound, else "synth".
func source(sound: String) -> String:
	return "recorded" if _recorded.has(sound) else "synth"


## Play a sound; `pitch` > 1 is higher. A little random pitch keeps repeats from sounding mechanical.
func play(sound: String, pitch := 1.0) -> void:
	if not _streams.has(sound) or DisplayServer.get_name() == "headless":
		return
	var note := sound in NOTES
	var p := _note_players[_next_note] if note else _players[_next]
	if note:
		_next_note = (_next_note + 1) % _note_players.size()
	else:
		_next = (_next + 1) % _players.size()
	if _recorded.has(sound):
		var files: Array = _recorded[sound]
		p.stream = files[_rng.randi() % files.size()]
	else:
		p.stream = _streams[sound]
	p.pitch_scale = pitch if note else pitch * _rng.randf_range(0.97, 1.03) # (a note stays in tune)
	p.volume_db = linear_to_db(NOTE_GAIN if note else GAIN.get(sound, 1.0))
	p.play()


# ---------- synthesis ----------

const D2 := 73.42
const D3 := 146.83
const A3 := 220.0
const D6 := 1174.66


func _build_all() -> void:
	_streams.lift = _wav(_sum([_scrape(0.30, 3200.0, 500.0, 1.0), _thock(0.12, D3 * 0.75, 0.6)]))
	_streams.lift_mix = _wav(_sum([_scrape(0.30, 3200.0, 500.0, 1.0), _thock(0.12, D3 * 0.75, 0.4), _thock(0.12, A3 * 0.75, 0.35)]))
	_streams.drop = _wav(_sum([_thock(0.06, D3 * 1.5, 0.35), _chirp(0.09, D6 * 0.8, D6 * 1.7, 0.22)]))
	_streams.soak = _wav(_sum([_hush(1.6, 2600.0, 500.0, 0.11), _crackle(1.2, 0.05, 7000.0)]))
	_streams.ruin = _wav(_sum([_tone(0.7, D2, 0.5, 0.25), _tone(0.7, D2 * 1.06, 0.4, 0.25), _scrape(0.10, 1800.0, 300.0, 0.6)]))
	_streams.undo = _wav(_reverse(_scrape(0.18, 3000.0, 700.0, 0.7)))
	_streams.restart = _wav(_swell(0.45, 400.0, 2400.0, 0.6))
	_streams.tick = _wav(_thock(0.03, 1200.0, 0.3))
	_streams.tape_on = _wav(_crackle(0.14, 0.5, 4000.0))
	_streams.tape_off = _wav(_crackle(0.30, 0.7, 6000.0))
	_streams.miss = _wav(_sum([_thock(0.07, D3, 0.4), _mix_at(PackedFloat32Array(), _thock(0.07, D3 * 0.9, 0.3), int(0.09 * RATE))]))
	_streams.load = _wav(PackedFloat32Array([0.0])) # no stand-in either
	_streams.truck = _wav(PackedFloat32Array([0.0])) # no stand-in: the truck is silent until one is picked
	_streams.clear = _wav(_sum([_tone(0.5, D6 * 0.5, 0.25, 0.02), _mix_at(PackedFloat32Array(), _tone(0.5, D6 * 0.63, 0.25, 0.02), int(0.1 * RATE)),
		_mix_at(PackedFloat32Array(), _tone(0.9, D6 * 0.75, 0.3, 0.02), int(0.2 * RATE))]))
	for n in SOUL + NOTES:
		_streams[n] = _wav(PackedFloat32Array([0.0])) # silent unless its recording is there
	_streams.palette = _wav(_sum([_thock(0.09, 300.0, 0.45), _scrape(0.08, 2200.0, 800.0, 0.4)]))


## Low-passed noise whose cutoff falls from `f0` to `f1`: paint scraped off.
func _scrape(seconds: float, f0: float, f1: float, amp: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / n
		var fc := lerpf(f0, f1, t)
		var a := 1.0 - exp(-TAU * fc / RATE)
		y += a * (_rng.randf_range(-1.0, 1.0) - y)
		out[i] = y * amp * _env(i, n, 0.006)
	return out


## A sine sweeping up in pitch and dying fast: the bubble a drop makes as it lands.
func _chirp(seconds: float, f0: float, f1: float, amp: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		phase += TAU * lerpf(f0, f1, sqrt(t)) / RATE
		out[i] = sin(phase) * amp * minf(1.0, i / (0.003 * RATE)) * exp(-t * 5.0)
	return out


## Soft noise that eases in, darkens and fades slowly: liquid going into cloth.
func _hush(seconds: float, f0: float, f1: float, amp: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / n
		var a := 1.0 - exp(-TAU * lerpf(f0, f1, sqrt(t)) / RATE)
		y += a * (_rng.randf_range(-1.0, 1.0) - y)
		out[i] = y * amp * minf(1.0, t / 0.04) * pow(1.0 - t, 2.0)
	return out


## A short sine that drops in pitch: a soft knock.
func _thock(seconds: float, freq: float, amp: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		phase += TAU * freq * lerpf(1.0, 0.7, t) / RATE
		out[i] = sin(phase) * amp * _env(i, n, 0.002)
	return out


func _tone(seconds: float, freq: float, amp: float, attack: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = sin(TAU * freq * i / RATE) * amp * _env(i, n, attack * seconds)
	return out


## Noise that rises and opens, then stops: a breath in.
func _swell(seconds: float, f0: float, f1: float, amp: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / n
		var a := 1.0 - exp(-TAU * lerpf(f0, f1, t) / RATE)
		y += a * (_rng.randf_range(-1.0, 1.0) - y)
		out[i] = y * amp * sin(PI * t) * sin(PI * t)
	return out


## Sticky crackle: noise gated by random short bursts.
func _crackle(seconds: float, amp: float, fc: float) -> PackedFloat32Array:
	var n := int(seconds * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var y := 0.0
	var a := 1.0 - exp(-TAU * fc / RATE)
	var gate := 0.0
	for i in n:
		if _rng.randf() < 0.004:
			gate = 1.0
		gate *= 0.993
		y += a * (_rng.randf_range(-1.0, 1.0) - y)
		out[i] = y * amp * (0.25 + gate) * _env(i, n, 0.004)
	return out


## Attack over `attack` seconds, then an exponential fall to silence at the end.
func _env(i: int, n: int, attack: float) -> float:
	var t := float(i) / RATE
	var rise := minf(1.0, t / maxf(attack, 0.0005))
	var fall := exp(-4.0 * float(i) / n) * (1.0 - float(i) / n)
	return rise * fall


func _reverse(a: PackedFloat32Array) -> PackedFloat32Array:
	var out := a.duplicate()
	out.reverse()
	return out


func _mix_at(base: PackedFloat32Array, add: PackedFloat32Array, offset: int) -> PackedFloat32Array:
	if base.size() < offset + add.size():
		base.resize(offset + add.size()) # (new samples are 0)
	for i in add.size():
		base[offset + i] += add[i]
	return base


## Parts played together (for packed arrays `+` would play them one after another).
func _sum(parts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for part in parts:
		out = _mix_at(out, part, 0)
	return out


## 16-bit mono WAV.
func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w
