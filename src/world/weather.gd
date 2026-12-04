class_name Weather
extends Node3D

# Rain: on some days (RAIN_DAYS) the whole day is rainy. Soldiers see and hear worse (× RAIN_FACTOR),
# the fog thickens, rain falls around the camera and the rain loop plays. Decided by the day number alone,
# so nothing needs saving. Particles are skipped on the low quality setting.

const RAIN_FACTOR: float = 0.75
const RAIN_WATER: float = 20.0   # the squad catches rain: water +20 when it starts
const FIRST_RAIN_DAY: int = 2
const FOG_EXTRA: float = 0.012
const SEA_LEVEL_OFFSET: float = 14.0  # metres above the camera the drops start from

var cycle: DayNightCycle
var spawner: EnemySpawner
var env: Environment
var raining: bool = false
var _base_fog: float = 0.0
var _rain: CPUParticles3D
var _day: int = 0

static func rainy_day(day: int) -> bool:
	return day >= FIRST_RAIN_DAY and (day * 7 + 3) % 5 < 2  # days 4, 6, 9, 11, 14

func _ready():
	if GameManager.quality() != "low":
		_rain = CPUParticles3D.new()
		_rain.amount = 900
		_rain.lifetime = 1.0
		_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_rain.emission_box_extents = Vector3(18, 0.1, 18)
		_rain.direction = Vector3(0.1, -1, 0)
		_rain.spread = 2.0
		_rain.initial_velocity_min = 22.0
		_rain.initial_velocity_max = 26.0
		_rain.gravity = Vector3.ZERO
		_rain.local_coords = false
		var drop := BoxMesh.new()
		drop.size = Vector3(0.02, 0.6, 0.02)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.78, 0.85, 0.95, 0.6)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		drop.material = m
		_rain.mesh = drop
		_rain.emitting = false
		add_child(_rain)

func _process(_delta: float):
	if cycle == null: return
	if cycle.current_day != _day:
		var first := _day == 0  # a new world / a loaded save: the weather is just there, no news and no bonus
		_day = cycle.current_day
		set_raining(rainy_day(_day), not first)
	var cam := get_viewport().get_camera_3d()
	if _rain and cam:
		_rain.global_position = cam.global_position + Vector3(0, SEA_LEVEL_OFFSET, 0)

func set_raining(on: bool, announce: bool = true):
	var changed := on != raining
	if changed and on and env: _base_fog = env.fog_density  # whatever the zone set
	raining = on
	if spawner: spawner.raining = on
	if env: env.fog_density = _base_fog + (FOG_EXTRA if on else 0.0)
	if _rain: _rain.emitting = on
	if changed and announce: EventBus.weather_changed.emit(on)

func _exit_tree():
	if raining and env: env.fog_density = _base_fog  # the Environment resource outlives this world
