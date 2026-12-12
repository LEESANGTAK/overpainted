extends Node
## The music: one light, cozy piece (the kalimba candidate of tools/music.mjs, designer's pick 2026-12-07)
## on a loop. It no longer changes when the board can no longer be cleared (designer, 2026-12-07: a slow
## muffle did not fit a light, quick game; the board says so at once instead, see play.gd _turn_room).
## The piece loops on two players that overlap by SEAM seconds, crossfading where it meets its own start.

## Soulstones (2026-12-12): the night wind of mockup 3/4 (s_wind, 12 s) loops in place of the kalimba piece.
## The key stays "calm" (tests and the mute read it).
const FILES := {"calm": "res://audio/sfx/s_wind_1.wav"}
const VOLUME := 0.42   ## music under everything
const SEAM := 6.0      ## seconds of crossfade where a loop meets its own start
const BUS := "Music"

var muted := false

var _gain := {"calm": 0.0}       ## current level (0..1, linear)
var _target := {"calm": 0.0}
var _time_constant := 2.0 / 3.0               ## the first fade in: ~2 s
var _players := {}                            ## piece -> [AudioStreamPlayer, AudioStreamPlayer]
var _current := {}                            ## piece -> index of the player whose pass is newest
var _made_bus := false


func _ready() -> void:
	var bus := AudioServer.get_bus_index(BUS)
	if bus < 0:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, BUS)
		AudioServer.set_bus_send(bus, "Master")
		_made_bus = true
	for k in FILES:
		var stream: AudioStream = load(FILES[k])
		if stream == null:
			push_warning("music not loaded: %s" % FILES[k])
			continue
		var pair := []
		for i in 2:
			var p := AudioStreamPlayer.new()
			p.stream = stream
			p.bus = BUS
			p.volume_db = -80.0
			# Mixed by Godot, as on the desktop. The web build (no threads) would otherwise play it as a
			# Web Audio "sample": there the bus made above got no volume (silent music, found 2026-11-26).
			p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
			add_child(p)
			pair.append(p)
		_players[k] = pair
		_current[k] = 0
		# headless runs (tests) have a dummy audio driver that never mixes, so its playbacks would only
		# linger; the balance still moves, which is what the tests check
		if DisplayServer.get_name() != "headless":
			pair[0].play()
	_apply()


func _exit_tree() -> void:
	for k in _players:
		for p: AudioStreamPlayer in _players[k]:
			p.stop()
			p.stream = null # let the audio server drop its playback now, not at exit
	if _made_bus:
		AudioServer.remove_bus(AudioServer.get_bus_index(BUS))
		_made_bus = false


func set_muted(on: bool) -> void:
	muted = on
	AudioServer.set_bus_mute(AudioServer.get_bus_index(BUS), on)


func _apply() -> void:
	_target.calm = VOLUME


## Current level of a piece (0..1, before the seam fades). For tests.
func level(k: String) -> float:
	return _gain.get(k, 0.0)


func _process(delta: float) -> void:
	# approach the targets exponentially, like Web Audio's setTargetAtTime
	var a := 1.0 - exp(-delta / _time_constant)
	for k in _gain:
		_gain[k] += (_target[k] - _gain[k]) * a
	for k in _players:
		_loop(k)


## Keep piece k going: when the newest pass is SEAM seconds from its end, start the other player from
## the top; each pass fades in over its first SEAM seconds and out over its last.
func _loop(k: String) -> void:
	var pair: Array = _players[k]
	var now: AudioStreamPlayer = pair[_current[k]]
	var length := now.stream.get_length()
	var seam := minf(SEAM, length / 4.0)
	if now.playing and now.get_playback_position() >= length - seam:
		_current[k] = 1 - _current[k]
		var other: AudioStreamPlayer = pair[_current[k]]
		if not other.playing:
			other.play()
	for p: AudioStreamPlayer in pair:
		if not p.playing:
			continue
		var pos: float = p.get_playback_position()
		var fade := clampf(minf(pos / seam, (length - pos) / seam), 0.0, 1.0)
		p.volume_db = linear_to_db(maxf(_gain[k] * fade, 0.00001))
