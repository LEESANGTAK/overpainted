extends Node
## What sounds under everything: each region's ambience (ElevenLabs, the designer's picks, 2026-12-31), and no music while
## a board is played: the spirits' song (soul_view.gd) is the melody, and a piece under it would clash with it.
## A thunderstorm (s_wind) played everywhere before, and a kalimba piece (calm.mp3) before that.
## It does not change when the board can no longer be cleared (designer, 2026-12-07; the board says so at once).

const Art := preload("res://scripts/game/region_art.gd")

## Each kind of region (region_art.gd): its 20 s loop, made to repeat without a seam, and its gain. They were recorded
## at very different levels; these bring each one's usual loudness to that of the wind it replaced.
const FILES := {
	"forest": ["res://audio/ambience/forest.mp3", 16.71],
	"marsh": ["res://audio/ambience/marsh.mp3", 6.43],
	"snow": ["res://audio/ambience/snow.mp3", 4.97],
	"cave": ["res://audio/ambience/cave.mp3", 2.09],
	"canyon": ["res://audio/ambience/canyon.mp3", 4.13],
	"coast": ["res://audio/ambience/coast.mp3", 2.30],
	"temple": ["res://audio/ambience/temple.mp3", 6.61],
	"burnt": ["res://audio/ambience/burnt.mp3", 6.56],
	"peak": ["res://audio/ambience/peak.wav", 1.0], # (this and the next were evened out, so not the mp3 they came as)
	"volcano": ["res://audio/ambience/volcano.wav", 1.0],
}
const VOLUME := 0.42   ## under everything
const BUS := "Music"
const TIME_CONSTANT := 2.0 / 3.0   ## one place fades into another in ~2 s

var muted := false
var place := ""        ## the kind of region heard now

var _gain := {}        ## kind -> its level now (0..VOLUME, linear)
var _players := {}     ## kind -> AudioStreamPlayer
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
		_gain[k] = 0.0
		var stream: AudioStream = load(FILES[k][0])
		if stream == null:
			push_warning("ambience not loaded: %s" % FILES[k][0])
			continue
		if stream is AudioStreamMP3:
			stream.loop = true # (a wav loops by its import settings)
		var p := AudioStreamPlayer.new()
		p.stream = stream
		p.bus = BUS
		p.volume_db = -80.0
		# Mixed by Godot, as on the desktop. The web build (no threads) would otherwise play it as a
		# Web Audio "sample": there the bus made above got no volume (silent music, found 2026-11-26).
		p.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		add_child(p)
		_players[k] = p


func _exit_tree() -> void:
	for p: AudioStreamPlayer in _players.values():
		p.stop()
		p.stream = null # let the audio server drop its playback now, not at exit
	if _made_bus:
		AudioServer.remove_bus(AudioServer.get_bus_index(BUS))
		_made_bus = false


func set_muted(on: bool) -> void:
	muted = on
	AudioServer.set_bus_mute(AudioServer.get_bus_index(BUS), on)


## Fade to the ambience of region r (a chapter's place in the list); the title sounds like the first, a forest.
func set_region(r: int) -> void:
	place = Art.region(maxi(0, r)).kind


## A place's level now (0..VOLUME). For tests.
func level(kind: String) -> float:
	return _gain.get(kind, 0.0)


func _process(delta: float) -> void:
	var a := 1.0 - exp(-delta / TIME_CONSTANT)
	for k in _players:
		var p: AudioStreamPlayer = _players[k]
		_gain[k] += ((VOLUME if k == place else 0.0) - _gain[k]) * a
		if k != place and _gain[k] < 0.002:
			_gain[k] = 0.0
			p.stop()
			continue
		# headless runs (tests) have a dummy audio driver that never mixes, so a playback would only linger
		if not p.playing and DisplayServer.get_name() != "headless":
			p.play()
		p.volume_db = linear_to_db(maxf(_gain[k] * FILES[k][1], 0.00001))
