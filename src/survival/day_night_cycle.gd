class_name DayNightCycle
extends Node

# One in-game day = DAY_DURATION_SECONDS. time_in_day 0.0–0.5 = day (06:00–18:00), 0.5–1.0 = night.
# Also drives the lighting: sun arc by day, dim blue moonlight at night.

@export var sun: DirectionalLight3D
@export var moon: DirectionalLight3D
@export var world_environment: WorldEnvironment

const DAY_START_HOUR: int = 6
const DAY_FOG := Color(0.7, 0.68, 0.6)
const NIGHT_FOG := Color(0.05, 0.07, 0.12)

var current_day: int = 1
var time_in_day: float = 0.0
var is_night: bool = false
var is_paused: bool = false
var _hour: int = 0  # hours since the day started (0–23)
var underground_blend: float = 0.0  # 0 = sky light, 1 = deep in a tunnel (Play mode): only lamps light it

func _process(delta: float):
	if not is_paused:
		advance(delta)
	_update_lighting()

func advance(delta: float):
	time_in_day += delta / Constants.DAY_DURATION_SECONDS
	while true:
		# Emit every hour passed, even on large deltas, before rolling over (hour 24 = the day change)
		var hour := mini(int(time_in_day * 24.0), 23)
		while _hour < hour:
			_hour += 1
			EventBus.hour_changed.emit(_hour)
		if time_in_day < 1.0:
			break
		time_in_day -= 1.0
		current_day += 1
		_hour = 0
		_set_night(false)
		EventBus.day_changed.emit(current_day)
		if current_day > Constants.MAX_DAYS_MVP:
			is_paused = true
			EventBus.game_over.emit(true)  # WIN — screen comes in Phase 7
			return
	_set_night(time_in_day >= Constants.DAY_PHASE_RATIO)

func _set_night(night: bool):
	if night != is_night:
		is_night = night
		EventBus.phase_changed.emit(is_night)

# Loading a save: jump to a time without emitting the hours in between (no air/drain ticks)
func restore(day: int, t: float):
	current_day = day
	time_in_day = clampf(t, 0.0, 0.999)
	_hour = int(time_in_day * 24.0)
	_set_night(time_in_day >= Constants.DAY_PHASE_RATIO)

func get_clock_text() -> String:
	var minutes := int(time_in_day * 24.0 * 60.0) + DAY_START_HOUR * 60
	return "%02d:%02d" % [(minutes / 60) % 24, minutes % 60]

# 1 at full day, 0 at night. Half-lit at 06:00/18:00; dark from ~18:40 to ~05:20.
func get_daylight() -> float:
	return clampf(sin(TAU * time_in_day) * 3.0 + 0.5, 0.0, 1.0)

func _update_lighting():
	if sun == null: return
	var daylight := get_daylight()
	var elevation := maxf(sin(TAU * time_in_day) * 65.0, 3.0)
	sun.rotation_degrees = Vector3(-elevation, 50.0 - time_in_day * 160.0, 0)
	sun.light_energy = 1.3 * daylight
	sun.visible = daylight > 0.01
	if moon:
		moon.light_energy = 0.3 * (1.0 - daylight)
		moon.visible = daylight < 0.99
	if world_environment:
		var env := world_environment.environment
		var sky_light := lerpf(1.0, 0.04, underground_blend)  # no GI: fake the earth blocking the sky
		env.background_energy_multiplier = lerpf(0.06, 1.0, daylight) * sky_light
		env.ambient_light_energy = lerpf(0.22, 0.8, daylight) * sky_light  # night stays dark but readable in command mode
		env.fog_light_color = NIGHT_FOG.lerp(Zones.current()["fog"], daylight)
