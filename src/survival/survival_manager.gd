class_name SurvivalManager
extends Node

# The squad's six shared stats (GDD "Survival System"), 0–100 except food, whose cap grows with storage.

const STARTING_STATS: Dictionary = {
	Constants.Stat.FOOD:     80.0,
	Constants.Stat.WATER:    80.0,
	Constants.Stat.AIR:      100.0,
	Constants.Stat.AMMO:     30.0,
	Constants.Stat.MORALE:   70.0,
	Constants.Stat.EXPOSURE: 0.0,
}
const STAT_NAMES: Dictionary = {
	Constants.Stat.FOOD: "Lương thực", Constants.Stat.WATER: "Nước", Constants.Stat.AIR: "Không khí",
	Constants.Stat.AMMO: "Đạn", Constants.Stat.MORALE: "Tinh thần", Constants.Stat.EXPOSURE: "Độ lộ",
}
const CRITICAL: float = 20.0
const BASE_FOOD_CAP: float = 100.0
const STORAGE_FOOD_BONUS: float = 50.0       # Kho gạo: +50 max food
const SLEEPING_MORALE_PER_NIGHT: float = 5.0 # Phòng ngủ
const NO_KITCHEN_SMOKE_EXPOSURE: float = 10.0 # cooking without a Hoàng Cầm kitchen shows smoke
const UNDERGROUND_EXPOSURE_DECAY: float = -5.0
const CELLS_PER_OPENING: int = 10            # GDD: every 10 tunnel cells need an air opening
const AIR_RECOVERY_PER_HOUR: float = 10.0
const STARVATION_DAMAGE: float = 10.0        # per day at 0 food
const DEHYDRATION_DAMAGE: float = 20.0       # per day at 0 water
const SUFFOCATION_DAMAGE: float = 5.0        # per hour below CRITICAL air
const RAID_RESET_EXPOSURE: float = 40.0
const FORAGE_DANGER_RADIUS: float = 15.0  # patrol this close to the entrance when the forager comes back
const FORAGE_HIT_DAMAGE: float = 20.0

var stats: Dictionary = {}
var squad: SquadManager
var rooms: RoomManager
var world_grid: WorldGrid
var spawner: EnemySpawner
var _short_of_air: bool = false

func _ready():
	reset()
	EventBus.day_changed.connect(_on_day_changed)
	EventBus.hour_changed.connect(_on_hour_changed)
	# GDD: a death costs 20 morale, the leader's 30
	EventBus.character_died.connect(func(c): modify(Constants.Stat.MORALE, -30.0 if c.is_leader else -20.0))
	EventBus.enemy_killed.connect(func(_e): modify(Constants.Stat.MORALE, 15.0))
	EventBus.character_task_completed.connect(_on_task_completed)

func reset():
	stats = STARTING_STATS.duplicate()

func get_max(stat: int) -> float:
	if stat == Constants.Stat.FOOD and rooms:
		return BASE_FOOD_CAP + STORAGE_FOOD_BONUS * rooms.count_rooms(Constants.RoomType.STORAGE)
	return 100.0

func modify(stat: int, amount: float):
	var old: float = stats[stat]
	stats[stat] = clampf(old + amount, 0.0, get_max(stat))
	EventBus.stat_changed.emit(stat, old, stats[stat])
	if stat != Constants.Stat.EXPOSURE and stats[stat] <= CRITICAL and old > CRITICAL:
		EventBus.stat_critical.emit(stat)
	if stat == Constants.Stat.EXPOSURE and stats[stat] >= 100.0:
		EventBus.exposure_raid_triggered.emit()  # the raid itself comes in Phase 6
		stats[stat] = RAID_RESET_EXPOSURE
		EventBus.stat_changed.emit(stat, 100.0, RAID_RESET_EXPOSURE)

func _on_day_changed(_day: int):
	var alive := squad.get_alive_characters().size()
	var drain: float = Difficulty.current()["drain"]
	modify(Constants.Stat.FOOD, Constants.STAT_DRAIN[Constants.Stat.FOOD] * alive * drain)
	modify(Constants.Stat.WATER, Constants.STAT_DRAIN[Constants.Stat.WATER] * alive * drain)
	var morale: float = Constants.STAT_DRAIN[Constants.Stat.MORALE]
	if rooms.count_rooms(Constants.RoomType.SLEEPING) > 0:
		morale += SLEEPING_MORALE_PER_NIGHT
	modify(Constants.Stat.MORALE, morale)
	var exposure := UNDERGROUND_EXPOSURE_DECAY
	if rooms.count_rooms(Constants.RoomType.KITCHEN) == 0:
		exposure += NO_KITCHEN_SMOKE_EXPOSURE
	modify(Constants.Stat.EXPOSURE, exposure)
	for c in squad.get_alive_characters():
		if stats[Constants.Stat.FOOD] <= 0.0: c.take_damage(STARVATION_DAMAGE, "Chết đói")
		if stats[Constants.Stat.WATER] <= 0.0: c.take_damage(DEHYDRATION_DAMAGE, "Chết khát")

# Air: enough openings (entrances) for the tunnel size → recovers, otherwise drains.
func _on_hour_changed(_hour: int):
	var openings_needed := ceili(world_grid.underground_dug_count / float(CELLS_PER_OPENING))
	var short := world_grid.entrances.size() < openings_needed
	if short and not _short_of_air:
		EventBus.air_openings_short.emit(world_grid.entrances.size(), openings_needed)
	_short_of_air = short
	if short:
		modify(Constants.Stat.AIR, Constants.STAT_DRAIN[Constants.Stat.AIR])
	else:
		modify(Constants.Stat.AIR, AIR_RECOVERY_PER_HOUR)
	if stats[Constants.Stat.AIR] < CRITICAL:
		for c in squad.get_alive_characters():
			if not c.is_away and c.global_position.y < -0.5:  # only the stale tunnel air hurts; up top they breathe
				c.take_damage(SUFFOCATION_DAMAGE, "Ngạt thở")

# Foraging trip finished: food, water and some scrap; exposure grows, less for stealthy characters.
func _on_task_completed(character, task: String):
	if task != "forage": return
	modify(Constants.Stat.FOOD, randf_range(10.0, 20.0))
	modify(Constants.Stat.WATER, randf_range(15.0, 25.0))
	GameManager.add("wood", randi_range(2, 6))
	GameManager.add("bamboo", randi_range(1, 4))
	modify(Constants.Stat.EXPOSURE, 16.0 - 2.0 * character.stats.stealth)  # stealth 1 → 14, 5 → 6
	if spawner and spawner.enemies_near(world_grid.cell_to_world(character.cell), FORAGE_DANGER_RADIUS):
		character.take_damage(FORAGE_HIT_DAMAGE, "Trúng đạn khi đi kiếm ăn")
		EventBus.forager_hit.emit(character)
