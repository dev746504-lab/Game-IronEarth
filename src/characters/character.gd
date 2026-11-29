class_name GameCharacter
extends CharacterBody3D

# Command mode: walks cell-to-cell along WorldGrid.astar paths and digs.
# (Play mode in Phase 5 drives this same body with physics instead.)

signal task_finished(character: GameCharacter, task: String)

const MOVE_SPEED: float = 3.0  # metres/sec
const FORAGE_SECONDS: float = 8.0  # time spent outside per foraging trip
				
var stats: CharacterStats
var world_grid: WorldGrid
var cell: Vector3i = WorldGrid.INVALID_CELL         # cell the character stands in
var current_task: String = "idle"                   # idle, move, dig, forage
var target_cell: Vector3i = WorldGrid.INVALID_CELL  # cell being walked to / dug
var path: Array[Vector3i] = []
var dig_remaining: float = -1.0                     # -1 = dig not started yet
var is_alive: bool = true
var is_away: bool = false                           # outside foraging (hidden)
var is_leader: bool = false                         # GDD: losing the leader costs extra morale
var last_damage_cause: String = ""                  # for the memorial wall
var away_remaining: float = 0.0

@onready var body_mesh: Humanoid = $Body
@onready var name_label: Label3D = $NameLabel

# Call after add_child (needs @onready nodes).
func setup(p_stats: CharacterStats, p_grid: WorldGrid, start_cell: Vector3i, color: Color):
	stats = p_stats
	world_grid = p_grid
	cell = start_cell
	position = _floor_of(start_cell)
	name_label.text = stats.display_name
	body_mesh.set_look("guerrilla", color)

func is_idle() -> bool:
	return is_alive and current_task == "idle"

func take_damage(amount: float, cause: String = ""):
	if not is_alive: return
	if cause != "":
		last_damage_cause = cause
	stats.hp = maxf(stats.hp - amount, 0.0)
	if stats.hp <= 0.0:
		_die()

func heal(amount: float):
	stats.hp = minf(stats.hp + amount, stats.max_hp)

# Loading a save: a fighter who already fell (no signal, no memorial entry)
func restore_dead():
	is_alive = false
	current_task = "dead"
	visible = false

# shortcut: death just removes the character; memorial/inventory drop come in Phase 7
func _die():
	is_alive = false
	current_task = "dead"
	path.clear()
	visible = false
	EventBus.character_died.emit(self)

# Shortest path to any dug cell next to `target` (the character digs from beside it). Empty = can't.
func plan_dig_path(target: Vector3i) -> Array[Vector3i]:
	var best: Array[Vector3i] = []
	if world_grid.get_dig_time(target) < 0: return best
	for n in world_grid.get_neighbors(target):
		var p := world_grid.find_path(cell, n)
		if not p.is_empty() and (best.is_empty() or p.size() < best.size()):
			best = p
	return best

func start_task(task: String, target: Vector3i, new_path: Array[Vector3i]):
	current_task = task
	target_cell = target
	path = new_path
	dig_remaining = -1.0

func _physics_process(delta: float):
	if is_player_controlled:
		_play_physics(delta)
	elif is_alive and current_task != "idle":
		_advance(delta)

# --- Play mode: the player drives this body with physics (collides with soil via the GridMaps) ---

const WALK_SPEED: float = 3.5
const CROUCH_SPEED: float = 1.5
const CLIMB_SPEED: float = 2.5
const GRAVITY: float = 12.0

var is_player_controlled: bool = false
var move_dir: Vector3 = Vector3.ZERO  # world-space horizontal direction, length <= 1
var crouching: bool = false
var climb_held: bool = false

func start_play():
	path.clear()
	current_task = "played"
	dig_remaining = -1.0
	is_away = false
	velocity = Vector3.ZERO
	is_player_controlled = true

# Back to command mode: only from inside a dug cell. Returns false (and stays in play) otherwise.
func end_play() -> bool:
	var c := world_grid.world_to_cell(global_position + Vector3(0, 0.5, 0))
	if not world_grid.is_walkable(c): return false
	is_player_controlled = false
	crouching = false
	climb_held = false
	move_dir = Vector3.ZERO
	velocity = Vector3.ZERO
	body_mesh.crouching = false
	cell = c
	position = _floor_of(c)
	current_task = "idle"
	return true

func is_on_surface() -> bool:
	return global_position.y > -0.25

# Climbable: under an open shaft, or inside/just above an entrance (to step out onto the ground).
func can_climb() -> bool:
	var c := world_grid.world_to_cell(global_position + Vector3(0, 0.1, 0))
	if c.y >= 1:
		return world_grid.is_walkable(c + Vector3i(0, -1, 0))
	return world_grid.is_walkable(Vector3i(c.x, 0, c.z)) and global_position.y < 0.3

func _play_physics(delta: float):
	var speed := CROUCH_SPEED if crouching else WALK_SPEED
	velocity.x = move_dir.x * speed
	velocity.z = move_dir.z * speed
	if climb_held and can_climb():
		velocity.y = CLIMB_SPEED
		if move_dir.length() < 0.1:  # drift to the shaft centre so the head clears the opening
			var centre := world_grid.cell_to_world(world_grid.world_to_cell(global_position + Vector3(0, 0.1, 0)))
			velocity.x = (centre.x - global_position.x) * 4.0
			velocity.z = (centre.z - global_position.z) * 4.0
	elif is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if move_dir.length() > 0.1:
		rotation.y = atan2(move_dir.x, move_dir.z)
	body_mesh.crouching = crouching
	cell = world_grid.world_to_cell(global_position + Vector3(0, 0.5, 0))

func _advance(delta: float):
	if not path.is_empty():
		var dest := _floor_of(path[0])
		position = position.move_toward(dest, MOVE_SPEED * delta)
		if position.is_equal_approx(dest):
			cell = path[0]
			path.remove_at(0)
		return

	if current_task == "move":
		_finish()
		return

	if current_task == "forage":  # at the entrance: go out, come back with loot
		if not is_away:
			is_away = true
			away_remaining = FORAGE_SECONDS
			return
		away_remaining -= delta
		if away_remaining <= 0:
			is_away = false
			_finish()
		return

	# Arrived beside the dig target: run the dig timer, then complete the dig
	if dig_remaining < 0:
		var base_time := world_grid.get_dig_time(target_cell)
		if base_time < 0:  # already dug meanwhile
			_finish()
			return
		# dig_speed 1 → 1× soil time, 5 → ⅓×
		dig_remaining = base_time * 2.0 / (1 + stats.dig_speed)
		var soil: int = world_grid.get_cell(target_cell).soil_type
		body_mesh.dig_hard = soil == Constants.SoilType.ROCK or soil == Constants.SoilType.LATERITE
	body_mesh.action = "dig"
	dig_remaining -= delta
	if dig_remaining <= 0:
		world_grid.dig_cell(target_cell)
		_finish()

func _finish():
	body_mesh.action = ""
	var task := current_task
	current_task = "idle"
	target_cell = WorldGrid.INVALID_CELL
	dig_remaining = -1.0
	task_finished.emit(self, task)
	EventBus.character_task_completed.emit(self, task)

# Standing position: bottom face of the cell.
func _floor_of(c: Vector3i) -> Vector3:
	return world_grid.cell_to_world(c) - Vector3(0, Constants.CELL_SIZE / 2.0, 0)
