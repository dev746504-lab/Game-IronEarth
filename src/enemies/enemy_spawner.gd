class_name EnemySpawner
extends Node3D

# Daily patrols (escalating by day), entrance sniffing, and raids when exposure hits 100.

const ENEMY_SCENE: PackedScene = preload("res://scenes/characters/enemy.tscn")
const E_INF := Constants.EnemyType.INFANTRY
const E_DOG := Constants.EnemyType.SCOUT_DOG
const E_FLAME := Constants.EnemyType.FLAMETHROWER
# GDD escalation, trimmed for the 15-day MVP and mobile perf: the latest phase whose `from` ≤ day applies
const ESCALATION: Array[Dictionary] = [
	{ "from": 1, "types": [E_INF],                  "count": [2, 3], "phase": "Trinh sát" },
	{ "from": 5, "types": [E_INF, E_INF, E_DOG],        "count": [3, 5], "phase": "Lùng sục" },
	{ "from": 8, "types": [E_INF, E_INF, E_DOG, E_FLAME], "count": [4, 7], "phase": "Tấn công" },
]
const SNIFF_EXPOSURE: float = 10.0
const FELL_IN_EXPOSURE: float = 10.0
const RAID_BOMBS: int = 6
const RAID_BOMB_INTERVAL: float = 0.4
const RAID_BOMB_RADIUS: float = 3.0      # cells within this (metres, horizontal) of the impact are hit
const RAID_BOMB_DAMAGE: float = 40.0     # to anyone on layers 0–1; layer 2+ is deep enough (GDD: depth matters)
const RAID_SURFACE_DAMAGE: float = 60.0  # to the player caught on the surface
const RAID_REINFORCEMENTS: int = 4

var world_grid: WorldGrid
var cover: SurfaceCover
var survival: SurvivalManager
var squad: SquadManager
var allies: SquadManager
var play: PlayController
var combat: CombatManager
var cycle: DayNightCycle
var enemies: Array[Enemy] = []
var detected_entrances: Array[Vector3i] = []

func _ready():
	EventBus.day_changed.connect(_on_day_changed)
	EventBus.exposure_raid_triggered.connect(start_raid)

func _on_day_changed(day: int):
	detected_entrances.clear()  # dogs sniff again each day
	spawn_for_day(day)

func spawn_for_day(day: int):
	for e in enemies.duplicate():
		e.queue_free()
	enemies.clear()
	var phase := phase_for_day(day)
	for i in randi_range(phase["count"][0], phase["count"][1]):
		spawn(phase["types"].pick_random(), edge_point())

static func phase_for_day(day: int) -> Dictionary:
	var result: Dictionary = ESCALATION[0]
	for p in ESCALATION:
		if day >= p["from"]:
			result = p
	return result

func spawn(type: int, pos: Vector3) -> Enemy:
	var e: Enemy = ENEMY_SCENE.instantiate()
	add_child(e)
	e.global_position = pos
	e.setup(type, self)
	enemies.append(e)
	e.tree_exiting.connect(func(): enemies.erase(e))
	return e

# Patrol area: the grid's surface plus the paddy
func random_patrol_point(rng: RandomNumberGenerator) -> Vector3:
	var max_x := Constants.GRID_WIDTH * Constants.CELL_SIZE + SurfaceScenery.PADDY_WIDTH - 2.0
	var max_z := Constants.GRID_LENGTH * Constants.CELL_SIZE - 2.0
	for i in 20:
		var p := Vector3(rng.randf_range(2.0, max_x), 0.0, rng.randf_range(2.0, max_z))
		if not world_grid.is_walkable(world_grid.world_to_cell(p - Vector3(0, 0.1, 0))) and not (cover and cover.blocked(p)):
			return p
	return Vector3(2, 0, 2)

# They come in from the tree line (west/north/south edges)
func edge_point() -> Vector3:
	var w := Constants.GRID_WIDTH * Constants.CELL_SIZE
	var l := Constants.GRID_LENGTH * Constants.CELL_SIZE
	match randi() % 3:
		0: return Vector3(-6.0, 0.1, randf_range(0, l))
		1: return Vector3(randf_range(0, w), 0.1, -6.0)
		_: return Vector3(randf_range(0, w), 0.1, l + 6.0)

func get_player() -> GameCharacter:
	if play and play.is_active() and play.character.is_alive:
		return play.character
	return null

# Everyone the enemy can shoot at: the player, and squad mates out on the ground
func targets() -> Array[GameCharacter]:
	var result: Array[GameCharacter] = []
	var player := get_player()
	if player: result.append(player)
	for group: SquadManager in [squad, allies]:
		if group == null: continue
		for c in group.characters:
			if c != player and c.is_alive and not c.is_away and c.global_position.y > -1.0:
				result.append(c)
	return result

func is_night() -> bool:
	return cycle != null and cycle.is_night

func hearing_radius() -> float:
	if play == null or not play.is_active(): return 0.0
	return play.noise_level * Enemy.HEARING_PER_NOISE * (0.7 if is_night() else 1.0)

func any_attacking() -> bool:
	for e in enemies:
		if e.state == Enemy.State.ATTACK:
			return true
	return false

func enemies_near(pos: Vector3, radius: float) -> bool:
	for e in enemies:
		if e.global_position.distance_to(pos) < radius:
			return true
	return false

func alert_all(pos: Vector3, radius: float):
	for e in enemies:
		if e.global_position.distance_to(pos) < radius:
			e.hear(pos)

func on_entrance_sniffed(cell: Vector3i):
	detected_entrances.append(cell)
	survival.modify(Constants.Stat.EXPOSURE, SNIFF_EXPOSURE)
	EventBus.entrance_detected.emit(cell)

func on_enemy_fell(e: Enemy):
	survival.modify(Constants.Stat.EXPOSURE, FELL_IN_EXPOSURE)  # they found a hole
	e.queue_free()

# --- Raid (exposure 100): bombs on the tunnel area + a ground assault from the entrances ---

func start_raid():
	for i in RAID_REINFORCEMENTS:
		var near := world_grid.cell_to_world(world_grid.entrances.pick_random()) if not world_grid.entrances.is_empty() else Vector3(10, 0, 10)
		spawn(E_INF, Vector3(near.x + randf_range(-12, 12), 0.1, near.z + randf_range(-12, 12)))
	var dug := world_grid.get_dug_cells()
	for i in RAID_BOMBS:
		await get_tree().create_timer(RAID_BOMB_INTERVAL).timeout
		if dug.is_empty(): return
		var target := world_grid.cell_to_world(dug.pick_random())
		drop_bomb(Vector3(target.x + randf_range(-2, 2), 0.0, target.z + randf_range(-2, 2)))

func drop_bomb(impact: Vector3):
	Effects.explosion(self, impact)
	for c in squad.get_alive_characters():
		if c.is_player_controlled:
			if c.is_on_surface() and c.global_position.distance_to(impact) < RAID_BOMB_RADIUS + 2.0:
				c.take_damage(RAID_SURFACE_DAMAGE, "Bom")
			elif c.cell.y <= 1 and _flat(c.global_position, impact) < RAID_BOMB_RADIUS:
				c.take_damage(RAID_BOMB_DAMAGE, "Bom")
		elif c.cell.y <= 1 and _flat(world_grid.cell_to_world(c.cell), impact) < RAID_BOMB_RADIUS:
			c.take_damage(RAID_BOMB_DAMAGE, "Bom")

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
