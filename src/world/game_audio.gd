class_name GameAudio
extends Node

# Ambience (crickets at night, wind by day) and the "Surface" bus: everything happening above ground goes
# through it, and a low-pass filter closes as the player goes underground (GDD: muffled gunfire below).
# The player's own footsteps / shots stay on Master, unfiltered.

const SURFACE_BUS := "Surface"
const CRICKETS := "res://assets/audio/sfx/crickets_loop.wav"
const WIND := "res://assets/audio/sfx/wind_loop.wav"
const OPEN_CUTOFF := 20000.0
const MUFFLED_CUTOFF := 550.0

var cycle: DayNightCycle
var _crickets: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _lowpass: AudioEffectLowPassFilter

func _ready():
	var bus := ensure_surface_bus()
	_lowpass = AudioServer.get_bus_effect(bus, 0)
	_crickets = _loop_player(CRICKETS)
	_wind = _loop_player(WIND)

static func ensure_surface_bus() -> int:
	var bus := AudioServer.get_bus_index(SURFACE_BUS)
	if bus == -1:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, SURFACE_BUS)
		AudioServer.set_bus_send(bus, "Master")
		AudioServer.add_bus_effect(bus, AudioEffectLowPassFilter.new())
	return bus

func _process(_delta: float):
	if cycle == null: return
	var daylight := cycle.get_daylight()
	_crickets.volume_db = lerpf(-8.0, -40.0, daylight)
	_wind.volume_db = lerpf(-26.0, -16.0, daylight)
	_lowpass.cutoff_hz = lerpf(OPEN_CUTOFF, MUFFLED_CUTOFF, cycle.underground_blend)

func _loop_player(path: String) -> AudioStreamPlayer:
	var stream: AudioStreamWAV = load(path)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = stream.data.size() / 2  # 16-bit mono: frames = bytes / 2
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = SURFACE_BUS
	p.volume_db = -40.0
	p.autoplay = true
	add_child(p)
	return p
