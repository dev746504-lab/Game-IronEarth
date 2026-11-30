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
	body_mesh.set_look("guerrilla", color, stats.id)

func is_idle() -> bool:
	return is_alive and current_task == "idle"

func take_damage(amount: float, cause: String = ""):
	if not is_alive: return
	if cause != "":
		last_damage_cause = cause
	stats.hp = maxf(stats.hp - amount, 0.0)
	if stats.hp <= 0.0:
		_die()
	else:
		body_mesh.flash()  # hit reaction

func heal(amount: float):
	stats.hp = minf(stats.hp + amount, stats.max_hp)

# Loading a save: a fighter who already fell (no signal, no memorial entry)
func restore_dead():
	is_alive = false
	current_task = "dead"
	visible = false

# Falls (death animation), lies there a few seconds, then is gone; memorial is recorded by GameWorld
const CORPSE_SECONDS: float = 4.0
var show_corpse: bool = false

func _die():
	is_alive = false
	current_task = "dead"
	path.clear()
	show_corpse = true
	body_mesh.die()
	get_tree().create_timer(CORPSE_SECONDS).timeout.connect(func(): show_corpse = false)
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
	elif is_alive and current_task != "idle" and current_task != SquadAI.TASK:  # "follow": SquadAI moves it
		_advance(delta)

# --- Play mode: the player drives this body with physics (collides with soil via the GridMaps) ---

const WALK_SPEED: float = 3.5
const CROUCH_SPEED: float = 1.2
const ACCEL: float = 14.0        # m/s²: speeds up / slows down over ~0.25 s instead of snapping
const TURN_RATE: float = 12.0    # body turns towards where it goes (exponential, ~0.2 s)
const SCOPED_SPEED_FACTOR: float = 0.45
const CRAWL_SPEED: float = 0.9   # crouching underground = crawling on hands and knees through the tunnel
const CLIMB_SPEED: float = 2.5
const GRAVITY: float = 12.0

var is_player_controlled: bool = false
var move_dir: Vector3 = Vector3.ZERO  # world-space horizontal direction, length <= 1
var crouching: bool = false
var climb_held: bool = false
var dig_held: bool = false            # Play mode: "Đào" held → dig the cell ahead (or below)
var dig_aim: Vector3 = Vector3.FORWARD  # camera's horizontal forward
var dig_down: bool = false            # camera looking steeply down → dig a shaft under the feet
var aim_scoped: bool = false          # looking through the scope: faces aim_yaw, moves slowly
var aim_yaw: float = 0.0
var dig_up: bool = false              # camera looking up → dig the cell overhead (from layer 1 it opens a new entrance)

func start_play():
	path.clear()
	current_task = "played"
	dig_remaining = -1.0
	is_away = false
	velocity = Vector3.ZERO
	is_player_controlled = true
	floor_snap_length = 0.35  # stay glued to the bumpy tunnel floor instead of skipping off it
	body_mesh.action = ""
	body_mesh.armed = true  # out on the ground: rifle in the hands

# Back to command mode: only from inside a dug cell. Returns false (and stays in play) otherwise.
func end_play() -> bool:
	var c := world_grid.world_to_cell(global_position + Vector3(0, 0.5, 0))
	if not world_grid.is_walkable(c): return false
	is_player_controlled = false
	crouching = false
	climb_held = false
	dig_held = false
	move_dir = Vector3.ZERO
	velocity = Vector3.ZERO
	body_mesh.crouching = false
	body_mesh.crawling = false
	body_mesh.armed = false  # back to work: rifle slung
	cell = c
	position = _floor_of(c)
	current_task = "idle"
	return true

func is_on_surface() -> bool:
	return global_position.y > -0.25

# Climbable: under an open shaft, or inside/just above an entrance (to step out onto the ground).
func is_crawling() -> bool:
	return crouching and global_position.y < -0.5

func can_climb() -> bool:
	var c := world_grid.world_to_cell(global_position + Vector3(0, 0.1, 0))
	if c.y >= 1:
		return world_grid.is_walkable(c + Vector3i(0, -1, 0))
	return world_grid.is_walkable(Vector3i(c.x, 0, c.z)) and global_position.y < 0.3

# Climbing a shaft with "Leo" held: once the chest (1 m above the feet) is past the top lip, where
# to step out — the floor just past the lip of the neighbouring cell most in line with `prefer`
# (stick, else camera forward). Underground it must be a dug cell; at an entrance, solid ground.
# Vector3.INF = not at a top yet / nowhere to step.
const CHEST: float = 1.0     # fallback: start when the chest passes the lip
const HANG_GAP: float = 0.35  # mocap ledge climb: hips this far back from the wall at the start
var _mantling: bool = false
var _safe_cell: Vector3i = WorldGrid.INVALID_CELL  # last dug cell stood in (rescue if fallen out of the world)

func mantle_spot(prefer: Vector3) -> Vector3:
	var path := body_mesh.mantle_path()
	var rise := path[path.size() - 1].y if path.size() > 0 else CHEST       # mocap: start hanging that far below the lip
	var reach := path[path.size() - 1].z - HANG_GAP if path.size() > 0 else 0.5  # landing distance past the wall
	var chest := world_grid.world_to_cell(global_position + Vector3(0, rise, 0))
	var col: Vector3i
	var surface := false
	if chest.y < 0:  # chest above ground: in an entrance shaft?
		col = Vector3i(chest.x, 0, chest.z)
		surface = world_grid.is_walkable(col) and global_position.y < 0.0
		if not surface: return Vector3.INF
	else:
		col = chest
		var top_of_shaft := chest.y >= 1 and world_grid.is_walkable(chest) and world_grid.is_walkable(chest + Vector3i(0, 1, 0)) \
			and not world_grid.is_walkable(chest + Vector3i(0, -1, 0))
		if not top_of_shaft or global_position.y >= _floor_of(chest).y: return Vector3.INF
	var best := Vector3.INF
	var best_score := -INF
	for d in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
		var n: Vector3i = col + d
		if not world_grid.is_valid(n): continue
		var ok := not world_grid.is_walkable(n) if surface else world_grid.is_walkable(n)
		if not ok: continue
		var score := Vector3(d).dot(prefer)
		if not surface and world_grid.is_walkable(n + Vector3i(0, 1, 0)):
			score -= 2.0  # another hole: step there only if nothing else
		if score > best_score:
			best_score = score
			var centre := world_grid.cell_to_world(col)
			best = Vector3(centre.x, 0.0 if surface else _floor_of(col).y, centre.z) + Vector3(d) * (Constants.CELL_SIZE / 2.0 + reach)
	return best

func is_mantling() -> bool:
	return _mantling

func _mantle_over():
	body_mesh.action = ""
	body_mesh.crouching = true

func _mantle(to: Vector3):
	_mantling = true
	velocity = Vector3.ZERO
	rotation.y = atan2(to.x - global_position.x, to.z - global_position.z)
	var path := body_mesh.mantle_path()
	var tw := create_tween()
	if path.size() > 0:
		# Mocap: move to the hanging spot (end of path lands on `to`), then follow the clip's hips path
		var basis_y := Basis(Vector3.UP, rotation.y)
		var start := to - basis_y * path[path.size() - 1]
		body_mesh.action = "climb"
		tw.tween_property(self, "global_position", start, 0.2)
		tw.tween_callback(func(): body_mesh.action = ""; body_mesh.play_mantle())
		var step := Humanoid.MANTLE_STEP / Humanoid.MANTLE_CLIP_SPEED
		for i in range(1, path.size()):
			tw.tween_property(self, "global_position", start + basis_y * path[i], step)
	else:
		# Fallback clips: haul up against the wall ("climb"), knee over (crouch), stand
		var secs := body_mesh.play_mantle()
		body_mesh.action = "climb"
		var flat := Vector3(to.x - global_position.x, 0, to.z - global_position.z).normalized()
		var over := to - flat * 0.85 + Vector3(0, -0.35, 0)
		tw.tween_property(self, "global_position", over, secs * 0.6).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(_mantle_over)
		tw.tween_property(self, "global_position", to + Vector3(0, 0.05, 0), secs * 0.4).set_trans(Tween.TRANS_SINE)
	tw.finished.connect(_mantle_done)

func _mantle_done():
	_mantling = false
	global_position.y += 0.05  # clear the floor before physics resumes
	body_mesh.crouching = crouching
	body_mesh.end_mantle()

# Cell "Đào" would open: below the feet when looking down, overhead when looking up, else the neighbour ahead (4-way) on the
# player's layer; on the surface, the ground cell ahead (a new entrance). INVALID_CELL if not diggable.
func play_dig_target() -> Vector3i:
	var c := world_grid.world_to_cell(global_position + Vector3(0, 0.5, 0))
	var t: Vector3i
	if dig_down:
		t = Vector3i(c.x, maxi(c.y + 1, 0), c.z)
	elif dig_up:
		t = c + Vector3i(0, -1, 0)  # on the surface c.y = −1 → y −2: invalid, nothing to dig
	else:
		var step := Vector3i(signi(roundi(dig_aim.x)), 0, 0) if absf(dig_aim.x) > absf(dig_aim.z) else Vector3i(0, 0, signi(roundi(dig_aim.z)))
		t = Vector3i(c.x, maxi(c.y, 0), c.z) + step
	return t if world_grid.get_dig_time(t) >= 0 else WorldGrid.INVALID_CELL

var _dig_total: float = 1.0

# 0–1 progress on the cell being dug in Play mode (for the HUD)
func play_dig_fraction() -> float:
	return 0.0 if dig_remaining < 0 else 1.0 - dig_remaining / _dig_total

# Progress is kept per cell: letting go, a physics frame off the (bumpy) floor or stepping around
# doesn't throw it away; only starting on a different cell does.
func _play_dig(delta: float) -> bool:
	var t := play_dig_target() if dig_held and not (climb_held and can_climb()) else WorldGrid.INVALID_CELL
	if t == WorldGrid.INVALID_CELL:
		if body_mesh.action == "dig":
			body_mesh.action = ""
		return false
	if t != target_cell or dig_remaining < 0:  # new target: same timer as command-mode digging
		target_cell = t
		_dig_total = world_grid.get_dig_time(t) * 2.0 / (1 + stats.dig_speed)
		dig_remaining = _dig_total
		var soil: int = world_grid.get_cell(t).soil_type
		body_mesh.dig_hard = soil == Constants.SoilType.ROCK or soil == Constants.SoilType.LATERITE
	var face := world_grid.cell_to_world(t) - global_position
	if Vector2(face.x, face.z).length() > 0.3:
		rotation.y = atan2(face.x, face.z)
	body_mesh.action = "dig"
	dig_remaining -= delta
	if dig_remaining <= 0:
		world_grid.dig_cell(t)
		dig_remaining = -1.0
		target_cell = WorldGrid.INVALID_CELL
	return true

func _play_physics(delta: float):
	if _mantling: return
	if climb_held:
		var spot := mantle_spot(move_dir if move_dir.length() > 0.1 else dig_aim)
		if spot != Vector3.INF:
			_mantle(spot)
			return
	var digging := _play_dig(delta)
	var crawl := is_crawling()
	var speed := 0.0 if digging else (CRAWL_SPEED if crawl else CROUCH_SPEED if crouching else WALK_SPEED)
	if aim_scoped:
		speed *= SCOPED_SPEED_FACTOR
	var flat := Vector2(velocity.x, velocity.z).move_toward(Vector2(move_dir.x, move_dir.z) * speed, ACCEL * delta)
	velocity.x = flat.x
	velocity.z = flat.y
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
	if aim_scoped:
		rotation.y = lerp_angle(rotation.y, aim_yaw, 1.0 - exp(-TURN_RATE * 2.0 * delta))
	elif move_dir.length() > 0.1 and not digging:
		rotation.y = lerp_angle(rotation.y, atan2(move_dir.x, move_dir.z), 1.0 - exp(-TURN_RATE * delta))
	body_mesh.crouching = crouching
	body_mesh.crawling = crawl and not (climb_held and can_climb())
	cell = world_grid.world_to_cell(global_position + Vector3(0, 0.5, 0))
	if world_grid.is_walkable(cell):
		_safe_cell = cell
	elif global_position.y < -(world_grid.layers + 1) * Constants.CELL_SIZE and _safe_cell != WorldGrid.INVALID_CELL:
		position = _floor_of(_safe_cell) + Vector3(0, 0.1, 0)  # fell out of the world: back to the last tunnel cell
		velocity = Vector3.ZERO

func _advance(delta: float):
	if not path.is_empty():
		var dest := _floor_of(path[0])
		var step := dest - position
		if Vector2(step.x, step.z).length() > 0.01:
			rotation.y = lerp_angle(rotation.y, atan2(step.x, step.z), minf(1.0, delta * 10.0))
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
