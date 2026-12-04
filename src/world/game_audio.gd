class_name GameAudio
extends Node

# Ambience (crickets at night, wind by day) and the "Surface" bus: everything happening above ground goes
# through it, and a low-pass filter closes as the player goes underground (GDD: muffled gunfire below).
# The player's own footsteps / shots stay on Master, unfiltered.

const SURFACE_BUS := "Surface"
const MUSIC_BUS := "Music"  # → Surface (muffled underground) → Master
const CRICKETS := "res://assets/audio/sfx/crickets_loop.wav"
const WIND := "res://assets/audio/sfx/wind_loop.wav"
const BIRDS := "res://assets/audio/sfx/birds_loop.wav"
const RAIN := "res://assets/audio/sfx/rain_loop.wav"
const THEME := "res://assets/audio/sfx/music_theme.wav"
const NIGHT_THEME := "res://assets/audio/sfx/music_night.wav"
const TENSION := "res://assets/audio/sfx/music_tension.wav"
const PICKUP := "res://assets/audio/sfx/pickup.wav"
const WHISTLE := "res://assets/audio/sfx/bomb_whistle.wav"
const STING_WIN := "res://assets/audio/sfx/sting_win.wav"
const STING_LOSE := "res://assets/audio/sfx/sting_lose.wav"
const THEME_DB: float = -16.0
const TENSION_DB: float = -13.0
const NIGHT_DB: float = -17.0
const FADE_DB_PER_SEC: float = 18.0
const OPEN_CUTOFF := 20000.0
const MUFFLED_CUTOFF := 550.0

var cycle: DayNightCycle
var spawner: EnemySpawner  # fights and sweeps bring the tense music in
var _birds: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _theme: AudioStreamPlayer
var _tension: AudioStreamPlayer
var _night_music: AudioStreamPlayer
var _tense: bool = false
var _tense_check: float = 0.0
var _over: bool = false
var _crickets: AudioStreamPlayer
var _wind: AudioStreamPlayer
var _lowpass: AudioEffectLowPassFilter

func _ready():
	var bus := ensure_surface_bus()
	_lowpass = AudioServer.get_bus_effect(bus, 0)
	_crickets = _loop_player(CRICKETS)
	_wind = _loop_player(WIND)
	_birds = _loop_player(BIRDS)
	_rain = _loop_player(RAIN)
	_theme = _loop_player(THEME)
	_tension = _loop_player(TENSION)
	_night_music = _loop_player(NIGHT_THEME)
	_night_music.bus = MUSIC_BUS
	_theme.bus = MUSIC_BUS
	_tension.bus = MUSIC_BUS
	EventBus.bombing_started.connect(func(): play_ui(WHISTLE, -4.0))
	EventBus.game_over.connect(func(won: bool):
		_over = true
		play_ui(STING_WIN if won else STING_LOSE, -2.0))

static func ensure_surface_bus() -> int:
	var bus := AudioServer.get_bus_index(SURFACE_BUS)
	if bus == -1:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, SURFACE_BUS)
		AudioServer.set_bus_send(bus, "Master")
		AudioServer.add_bus_effect(bus, AudioEffectLowPassFilter.new())
	return bus

static func ensure_music_bus() -> int:
	var bus := AudioServer.get_bus_index(MUSIC_BUS)
	if bus == -1:
		var surface := ensure_surface_bus()
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, MUSIC_BUS)
		AudioServer.set_bus_send(bus, AudioServer.get_bus_name(surface))
	return bus

func _process(delta: float):
	if cycle == null: return
	var daylight := cycle.get_daylight()
	_crickets.volume_db = lerpf(-8.0, -40.0, daylight)
	_wind.volume_db = lerpf(-26.0, -16.0, daylight)
	_birds.volume_db = lerpf(-60.0, -24.0, smoothstep(0.4, 1.0, daylight))
	var raining := spawner != null and spawner.raining
	_rain.volume_db = move_toward(_rain.volume_db, -14.0 if raining else -60.0, FADE_DB_PER_SEC * delta)
	_birds.volume_db = minf(_birds.volume_db, -60.0 if raining else 0.0)  # no birds in the rain
	_tense_check -= delta
	if _tense_check <= 0.0:
		_tense_check = 0.25
		_tense = spawner != null and (spawner.sweep_active or spawner.enemies.any(func(e): return e.hp > 0.0 and e.state == Enemy.State.ATTACK))
	# Music: the calm theme by day, the night theme after dark, the drums while something is going on; all fade
	var targets := music_targets(cycle.is_night, _tense, _over)
	_theme.volume_db = move_toward(_theme.volume_db, targets["theme"], FADE_DB_PER_SEC * delta)
	_night_music.volume_db = move_toward(_night_music.volume_db, targets["night"], FADE_DB_PER_SEC * delta)
	_tension.volume_db = move_toward(_tension.volume_db, targets["tension"], FADE_DB_PER_SEC * delta)
	_lowpass.cutoff_hz = lerpf(OPEN_CUTOFF, MUFFLED_CUTOFF, cycle.underground_blend)

# Where each music track's volume is heading (dB); -80 = silent
static func music_targets(night: bool, tense: bool, over: bool) -> Dictionary:
	if over: return { "theme": -80.0, "night": -80.0, "tension": -80.0 }
	var calm := THEME_DB - (10.0 if tense else 0.0)
	return {
		"theme": -80.0 if night else calm,
		"night": NIGHT_DB - (10.0 if tense else 0.0) if night else -80.0,
		"tension": TENSION_DB if tense else -80.0,
	}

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

# One-shot, not positional (pickups, stings, the bomb whistle)
func play_ui(path: String, volume_db: float = 0.0):
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = volume_db
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
