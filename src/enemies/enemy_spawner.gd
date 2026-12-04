class_name EnemySpawner
extends Node3D

# Daily patrols (escalating by day), entrance sniffing, raids when exposure hits 100, and two kinds
# of operations: a sweep (trận càn) every SWEEP_EVERY days — a line of soldiers enters from one side,
# crosses the whole area looking into the hiding spots along its lanes, and leaves; and hunts (đi lùng)
# — a small squad sent to search around a spot after exposure passes HUNT_EXPOSURE, an enemy is killed,
# or a dog sniffs out an entrance.

const ENEMY_SCENE: PackedScene = preload("res://scenes/characters/enemy.tscn")
const E_INF := Constants.EnemyType.INFANTRY
const E_DOG := Constants.EnemyType.SCOUT_DOG
const E_FLAME := Constants.EnemyType.FLAMETHROWER
const E_SNIPER := Constants.EnemyType.SNIPER
const E_TANK := Constants.EnemyType.TANK
const TANK_DAYS: Array[int] = [11, 14]  # one tank rolls in at the edge
# GDD escalation, trimmed for the 15-day MVP and mobile perf: the latest phase whose `from` ≤ day applies
const ESCALATION: Array[Dictionary] = [
	{ "from": 1, "types": [E_INF],                  "count": [4, 6], "phase": "Trinh sát" },
	{ "from": 5, "types": [E_INF, E_INF, E_DOG],        "count": [6, 9], "phase": "Lùng sục" },
	{ "from": 6, "types": [E_INF, E_INF, E_DOG, E_SNIPER], "count": [6, 9], "phase": "Xạ thủ" },
	{ "from": 8, "types": [E_INF, E_INF, E_DOG, E_FLAME, E_SNIPER], "count": [8, 12], "phase": "Tấn công" },
]
const MAX_ENEMIES: int = 26             # alive at once, garrisons included (mobile: ~19k triangles each)
const SWEEP_FIRST_DAY: int = 2
const SWEEP_EVERY: int = 3              # days 2, 5, 8, 11, 14
const SWEEP_DELAY: float = 10.0         # seconds after dawn
const SWEEP_LINE: Array[int] = [8, 12]  # soldiers in the line (+ day / 3, capped by MAX_ENEMIES)
const SWEEP_STEP: float = 10.0          # metres between lane points
const SWEEP_LOOK: float = 7.0           # hiding spots this close to a lane point get looked into
const HUNT_SIZE: Array[int] = [3, 4]
const HUNT_RADIUS: float = 15.0
const HUNT_EXPOSURE: float = 60.0
const HUNT_COOLDOWN: float = 40.0       # seconds between hunts
const AREA_MIN := Vector2(-8.0, -8.0)   # where operations walk (the grid's ground and a margin)
const AREA_MAX := Vector2(72.0, 72.0)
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
var camps: EnemyCamps  # their strongholds: patrols, sweeps and hunts only come from sides they still hold
var play: PlayController
var combat: CombatManager
var raining: bool = false  # Weather sets it: eyes and ears work worse in rain
var cycle: DayNightCycle
var enemies: Array[Enemy] = []
var detected_entrances: Array[Vector3i] = []
var operations: bool = true  # automatic sweeps and hunts (tests switch them off)
var sweep_active: bool = false
var _hunt_cooldown: float = 0.0

func _ready():
	EventBus.day_changed.connect(_on_day_changed)
	EventBus.exposure_raid_triggered.connect(start_raid)
	EventBus.enemy_killed.connect(func(e): if operations: start_hunt(e.global_position, "kill"))
	EventBus.stat_changed.connect(func(stat: int, old: float, new: float):
		if operations and stat == Constants.Stat.EXPOSURE and old < HUNT_EXPOSURE and new >= HUNT_EXPOSURE:
			start_hunt(_hunt_target_for_exposure(), "exposure"))

func _physics_process(delta: float):
	_hunt_cooldown = maxf(0.0, _hunt_cooldown - delta)
	if sweep_active and not enemies.any(func(e): return e.leave_after):
		sweep_active = false
		EventBus.sweep_ended.emit()

func _on_day_changed(day: int):
	detected_entrances.clear()  # dogs sniff again each day
	spawn_for_day(day)
	var bombs: int = Zones.current()["daily_bombing"]
	if operations and bombs > 0:  # Vịnh Mốc: the noon bombing run
		_bombing_run_later(bombs)
	if operations and day >= AIRDROP_FIRST_DAY and day % 2 == 0:
		_airdrop_later()
	if operations and is_sweep_day(day):
		await get_tree().create_timer(SWEEP_DELAY).timeout
		start_sweep(day)

const AIRDROP_FIRST_DAY: int = 10      # days 10, 12, 14: paratroopers at noon
const AIRDROP_SIZE: int = 3
const AIRDROP_HEIGHT: float = 28.0
var moonless: bool = false              # Weather: tonight has no moon
const DAILY_BOMB_WARNING: float = 6.0  # seconds between the plane being heard and the first bomb: time to get under cover
const BOMBING_HOUR_SECONDS: float = Constants.DAY_DURATION_SECONDS * 0.25  # noon

func _bombing_run_later(bombs: int):
	await get_tree().create_timer(BOMBING_HOUR_SECONDS).timeout
	bombing_run(bombs, DAILY_BOMB_WARNING)

func _airdrop_later():
	await get_tree().create_timer(BOMBING_HOUR_SECONDS).timeout
	airdrop(AIRDROP_SIZE)

# Lính dù: soldiers come down under parachutes at random spots on the ground, then patrol
func airdrop(n: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var dropped := 0
	for i in mini(roundi(n * float(Difficulty.current()["enemies"])), room_left()):
		var p := random_patrol_point(rng)
		var e := spawn(Constants.EnemyType.INFANTRY, Vector3(p.x, AIRDROP_HEIGHT, p.z))
		e.deploy_chute()
		dropped += 1
	if dropped > 0: EventBus.airdrop_started.emit()
	return dropped

# Planes over the tunnels: bombs on dug cells (and the ground around them)
func bombing_run(bombs: int, warning: float = 0.0):
	EventBus.bombing_started.emit()
	if warning > 0.0:
		await get_tree().create_timer(warning).timeout
	var dug := world_grid.get_dug_cells()
	for i in bombs:
		await get_tree().create_timer(RAID_BOMB_INTERVAL).timeout
		if dug.is_empty(): return
		var target := world_grid.cell_to_world(dug.pick_random())
		drop_bomb(Vector3(target.x + randf_range(-4, 4), 0.0, target.z + randf_range(-4, 4)))

static func is_sweep_day(day: int) -> bool:
	return day >= SWEEP_FIRST_DAY and (day - SWEEP_FIRST_DAY) % int(Zones.current()["sweep_every"]) == 0

func spawn_for_day(day: int):
	for e in enemies.duplicate():  # yesterday's patrols go; garrisons stay at their posts
		if e.post_camp < 0:
			enemies.erase(e)
			e.queue_free()
	if camps:
		camps.reinforce(day)
	if _open_sides().is_empty(): return  # every stronghold is ours: nowhere for patrols to come from
	var phase := phase_for_day(day)
	var count := roundi(randi_range(phase["count"][0], phase["count"][1]) * float(Zones.current()["patrol_mult"]) * float(Difficulty.current()["enemies"]))
	if day in TANK_DAYS and room_left() > 0:  # first, so a full field of patrols can't crowd it out
		spawn(E_TANK, edge_point())
		EventBus.tank_arrived.emit()
	for i in mini(count, room_left()):
		spawn(phase["types"].pick_random(), edge_point())

func _open_sides() -> Array[String]:
	if camps == null: return ["west", "north", "south"] as Array[String]
	return camps.open_sides()

static func phase_for_day(day: int) -> Dictionary:
	var result: Dictionary = ESCALATION[0]
	for p in ESCALATION:
		if day >= p["from"]:
			result = p
	return result

func room_left() -> int:
	return MAX_ENEMIES - enemies.filter(func(e): return e.hp > 0.0).size()

# --- Trận càn: a line from one side to the other, looking into the hiding spots on the way ---

func start_sweep(day: int, side: String = "") -> int:
	if side == "":
		var sides := _open_sides()
		if sides.is_empty(): return 0  # no stronghold left to launch it from
		side = sides.pick_random()
	var n := mini(roundi((randi_range(SWEEP_LINE[0], SWEEP_LINE[1]) + day / 3) * float(Difficulty.current()["enemies"])), room_left())
	if n <= 0: return 0
	var types: Array = phase_for_day(day)["types"]
	for i in n:
		var lane := lerpf(AREA_MIN.x + 4.0, AREA_MAX.x - 4.0, (i + 0.5) / n)  # spread across the front
		var points: Array[Vector3] = []
		var t := AREA_MIN.x - 4.0
		while t <= AREA_MAX.x + 4.0:
			points.append(_sweep_point(side, lane, t))
			t += SWEEP_STEP
		var route: Array[Vector3] = []
		for p in points:
			route.append(p)
			var spot := _hiding_spot_near(p, SWEEP_LOOK)
			if spot != Vector3.INF:
				route.append(spot)
		route.append(_sweep_point(side, lane, AREA_MAX.x + 14.0))  # off past the far tree line
		var e := spawn(types.pick_random(), route[0] + Vector3(0, 0.1, 0))
		e.route = route
		e.leave_after = true
		e.searching = true
	sweep_active = true
	EventBus.sweep_started.emit(side)
	return n

# `along` runs from the entry side to the far side; `lane` across the front
func _sweep_point(side: String, lane: float, along: float) -> Vector3:
	match side:
		"west": return Vector3(along, 0.0, lane)
		"north": return Vector3(lane, 0.0, along)
	return Vector3(lane, 0.0, AREA_MAX.y + AREA_MIN.y - along)  # south → north

func _hiding_spot_near(p: Vector3, radius: float) -> Vector3:
	if cover == null: return Vector3.INF
	var best := Vector3.INF
	var best_d := radius
	for q in cover._patches:
		var d := Vector2(q.x - p.x, q.y - p.z).length()
		if d < best_d:
			best_d = d
			best = Vector3(q.x, 0.0, q.y)
	return best

# --- Đi lùng: a squad walks to a spot and searches the hiding places and entrances around it ---

func start_hunt(target: Vector3, reason: String) -> int:
	if _hunt_cooldown > 0.0 or _open_sides().is_empty(): return 0
	var n := mini(randi_range(HUNT_SIZE[0], HUNT_SIZE[1]), room_left())
	if n <= 0: return 0
	_hunt_cooldown = HUNT_COOLDOWN
	target.y = 0.0
	var stops: Array[Vector3] = []
	if cover:
		for q in cover._patches:
			if Vector2(q.x - target.x, q.y - target.z).length() < HUNT_RADIUS:
				stops.append(Vector3(q.x, 0.0, q.y))
	for e in world_grid.entrances:
		var w := world_grid.cell_to_world(e)
		if Vector2(w.x - target.x, w.z - target.z).length() < HUNT_RADIUS:
			stops.append(Vector3(w.x + Constants.CELL_SIZE, 0.0, w.z))  # beside the hole, not in it
	stops.shuffle()
	var start := _edge_nearest(target)
	var day := cycle.current_day if cycle else 1
	var types: Array = [E_INF, E_INF, E_DOG] if day >= 5 else [E_INF]
	for i in n:
		var route: Array[Vector3] = [target]
		route.append_array(stops.slice(i % maxi(1, stops.size()), (i % maxi(1, stops.size())) + 3))
		var e := spawn(types.pick_random(), start + Vector3(randf_range(-3, 3), 0.1, randf_range(-3, 3)))
		e.route = route
		e.searching = true
	EventBus.hunt_started.emit(target, reason)
	return n

func _hunt_target_for_exposure() -> Vector3:
	var player := get_player()
	if player and player.global_position.y > -0.5:
		return player.global_position
	if world_grid.entrances.is_empty(): return Vector3(32, 0, 32)
	return world_grid.cell_to_world(world_grid.entrances.pick_random())

func _edge_nearest(p: Vector3) -> Vector3:
	var w := Constants.GRID_WIDTH * Constants.CELL_SIZE
	var l := Constants.GRID_LENGTH * Constants.CELL_SIZE
	var options := []
	var sides := _open_sides()
	if "west" in sides: options.append(Vector3(-6.0, 0.0, clampf(p.z, 0, l)))
	if "north" in sides: options.append(Vector3(clampf(p.x, 0, w), 0.0, -6.0))
	if "south" in sides: options.append(Vector3(clampf(p.x, 0, w), 0.0, l + 6.0))
	if options.is_empty(): return Vector3(-6.0, 0.0, clampf(p.z, 0, l))
	options.sort_custom(func(a, b): return a.distance_to(p) < b.distance_to(p))
	return options[0]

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
	var max_x := Constants.GRID_WIDTH * Constants.CELL_SIZE + (SurfaceScenery.PADDY_WIDTH if Zones.current()["water_walkable"] else 0.0) - 2.0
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
	var sides := _open_sides()
	match sides.pick_random() if not sides.is_empty() else "west":
		"west": return Vector3(-6.0, 0.1, randf_range(0, l))
		"north": return Vector3(randf_range(0, w), 0.1, -6.0)
	return Vector3(randf_range(0, w), 0.1, l + 6.0)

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
	return play.noise_level * Enemy.HEARING_PER_NOISE * (0.7 if is_night() else 1.0) * (Weather.RAIN_FACTOR if raining else 1.0)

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
	if operations:
		start_hunt(world_grid.cell_to_world(cell), "sniffed")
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
