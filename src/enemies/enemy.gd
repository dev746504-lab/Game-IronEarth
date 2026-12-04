class_name Enemy
extends CharacterBody3D

# Surface soldier. PATROL between random points → INVESTIGATE a noise/gunshot → ATTACK when the player is
# seen. Sight shrinks at night (a lit lamp doubles it, crouching cuts it); hearing scales with the
# player's noise. During the 5 s ambush window they don't fire back (GDD combat flow).
# shortcut: steers straight at its target and turns away from entrance holes instead of a navmesh —
# the surface is flat and open; switch to NavigationAgent3D if obstacles (huts, trees) get collision.

enum State { PATROL, INVESTIGATE, ATTACK }

const GRAVITY: float = 12.0
const FOV_DOT: float = 0.35            # ~140° field of view
const SIGHT_DAY: float = 32.0
const SIGHT_NIGHT: float = 12.0
const LAMP_SIGHT_FACTOR: float = 2.0   # lit lamp at night
const CROUCH_SIGHT_FACTOR: float = 0.6
const CLOSE_SENSE: float = 3.0         # noticed regardless of facing
# Recognising someone takes a moment: SPOT_BASE s face to face, + SPOT_FAR s at the edge of sight.
# Until then the soldier only comes to look; once sure, raising the rifle takes AIM_DELAY.
const SPOT_BASE: float = 0.6
const SPOT_FAR: float = 2.4
const AIM_DELAY: float = 0.8
const SHAFT_SIGHT_FACTOR: float = 0.35  # still in an entrance shaft: only the head shows
const HEARING_PER_NOISE: float = 0.3   # metres of hearing per point of noise (×0.7 at night: GDD)
const SHOT_COOLDOWN: float = 1.6
const LOSE_TRACK_SECONDS: float = 4.0
const LOOK_AROUND_SECONDS: float = 3.0
const BLEED_DPS: float = 5.0
const SNIFF_RANGE_CELLS: float = 5.0   # scout dog: GDD "detects tunnel entrances within 5 tiles"

var type: int
var data: Dictionary
var hp: float
var state: State = State.PATROL
var spawner: EnemySpawner
var waypoint: Vector3
var last_known: Vector3
var rng := RandomNumberGenerator.new()
var shots_fired: int = 0
var ai_enabled: bool = true

var _cooldown: float = 0.0
var _unseen_time: float = 0.0
var _look_around: float = 0.0
var _bleed_time: float = 0.0
var _sniff_timer: float = 0.0
var foe: GameCharacter  # who it is shooting at
# Orders from the spawner (sweeps / hunts): points to visit in turn instead of random patrol points;
# `leave_after` = walk off the map at the end (a sweep line). `searching` = sharper eyes.
var route: Array[Vector3] = []
var post_camp: int = -1  # garrison of EnemyCamps.CAMPS[post_camp]: patrols around it
var leave_after: bool = false
var searching: bool = false
const SEARCH_SIGHT_FACTOR: float = 1.25
const SEARCH_CONCEAL_FACTOR: float = 0.6  # instead of SurfaceCover's 0.35: they look into the bushes
var _spot: float = 0.0   # 0 → 1 while someone stays in sight; ATTACK at 1
var _stuck: float = 0.0  # no navmesh: walking into cover for a while → pick another way
# Perception (raycasts per target) runs PERCEIVE_EVERY s, staggered, not every tick: 26 soldiers × 7 targets
const PERCEIVE_EVERY: float = 0.1
var _perceive_left: float = 0.0  # first look at once (before the first step turns it away)
var _perceive_acc: float = 0.0
# Tactics: a soldier who opens fire radios the ones nearby; under fire they shift sideways, not stand still
const RADIO_RANGE: float = 30.0
const STRAFE_SPEED_FACTOR: float = 0.6
var _chute: Node3D  # a parachute while coming down (slow fall), gone on landing
const CHUTE_FALL_SPEED: float = 3.0
var _strafe_dir: float = 0.0
var _strafe_left: float = 0.0

@onready var body_mesh: Humanoid = $Body

func setup(p_type: int, p_spawner: EnemySpawner):
	type = p_type
	data = Constants.ENEMY_DATA[type]
	hp = data["hp"]
	spawner = p_spawner
	rng.randomize()
	body_mesh.set_look("soldier", data["color"])  # uniform shade per enemy type
	if type == Constants.EnemyType.SNIPER:
		body_mesh.set_gun(Constants.WeaponType.MOSIN)  # the sniper's long scoped rifle
	if data.get("vehicle", false):
		_build_tank()
	waypoint = pick_waypoint()

var _tank: Node3D

# A tank from boxes: hull, two tracks, turret and gun; the soldier body underneath is hidden
func _build_tank():
	body_mesh.visible = false
	_tank = Node3D.new()
	add_child(_tank)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = data["color"]
	paint.roughness = 0.9
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.1, 0.1, 0.09)
	var parts := [
		[Vector3(2.6, 0.9, 5.0), Vector3(0, 0.95, 0), paint],       # hull
		[Vector3(0.7, 0.85, 5.4), Vector3(-1.55, 0.45, 0), dark],    # tracks
		[Vector3(0.7, 0.85, 5.4), Vector3(1.55, 0.45, 0), dark],
		[Vector3(1.9, 0.7, 2.2), Vector3(0, 1.75, -0.3), paint],     # turret
	]
	for part in parts:
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		box.material = part[2]
		m.mesh = box
		m.position = part[1]
		_tank.add_child(m)
	var gun := MeshInstance3D.new()
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.09
	barrel.bottom_radius = 0.11
	barrel.height = 3.4
	barrel.material = dark
	gun.mesh = barrel
	gun.rotation.x = PI / 2
	gun.position = Vector3(0, 1.8, 2.1)
	_tank.add_child(gun)
	var hull_shape := CollisionShape3D.new()  # shots and shoves hit the hull, not just the thin soldier capsule
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(3.4, 1.9, 5.4)
	hull_shape.shape = box_shape
	hull_shape.position = Vector3(0, 0.95, 0)
	add_child(hull_shape)

func deploy_chute():
	_chute = MeshInstance3D.new()
	var dome := SphereMesh.new()
	dome.radius = 1.5
	dome.height = 1.1
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.82, 0.7)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	dome.material = m
	_chute.mesh = dome
	_chute.position = Vector3(0, 3.4, 0)
	add_child(_chute)

func _physics_process(delta: float):
	if hp <= 0.0:
		if _chute: _chute.queue_free()
		return
	if _chute and is_on_floor():
		_chute.queue_free()
		_chute = null
	_cooldown -= delta
	if _bleed_time > 0.0:
		_bleed_time -= delta
		take_damage(BLEED_DPS * delta)
		if hp <= 0.0: return
	if not ai_enabled: return
	_perceive_acc += delta
	_perceive_left -= delta
	if _perceive_left <= 0.0:
		_perceive_left = rng.randf_range(0.8, 1.2) * PERCEIVE_EVERY  # jitter: soldiers spawned together drift apart
		_perceive(_perceive_acc)
		_perceive_acc = 0.0
	var target := global_position
	body_mesh.aiming = state == State.ATTACK
	match state:
		State.PATROL:
			if not route.is_empty():
				target = route[0]
				if _flat_distance(route[0]) < 1.2:
					_next_route_point()
			else:
				target = waypoint
				if _flat_distance(waypoint) < 1.0:
					waypoint = pick_waypoint()
		State.INVESTIGATE:
			target = last_known
			if _flat_distance(last_known) < 1.5:
				target = global_position
				_look_around += delta
				if _look_around > LOOK_AROUND_SECONDS:
					_back_to_patrol()
		State.ATTACK:
			if is_instance_valid(foe) and foe.is_alive:
				_face(foe.global_position - global_position)
				_try_shoot(foe)
				if not data.get("hold", false):
					target = _strafe_target(delta)
	_move_towards(target, data["speed"] * (STRAFE_SPEED_FACTOR if state == State.ATTACK else 1.0), delta)
	if type == Constants.EnemyType.SCOUT_DOG:
		_sniff(delta)
	if global_position.y < -0.6:
		spawner.on_enemy_fell(self)

# Nearest guerrilla in sight (the player or a squad mate up top) becomes the foe; the player can also be heard
func _perceive(delta: float):
	var seen: GameCharacter = null
	var seen_d := INF
	for t in spawner.targets():
		var to := t.global_position - global_position
		var d := to.length()
		if d < seen_d and _can_see(t, to, d):
			seen = t
			seen_d = d
	if seen:
		last_known = seen.global_position
		if state != State.ATTACK:
			var sight := _sight_range(seen)
			_spot += delta / (SPOT_BASE + SPOT_FAR * clampf(seen_d / sight, 0.0, 1.0)) if seen_d > CLOSE_SENSE else 1.0
			if _spot < 1.0:
				if state == State.PATROL:  # "what was that?" — goes to look
					state = State.INVESTIGATE
					_look_around = 0.0
				return
			_cooldown = maxf(_cooldown, data.get("aim", AIM_DELAY))
		foe = seen
		_unseen_time = 0.0
		if state != State.ATTACK:
			_radio(seen.global_position)
			if type == Constants.EnemyType.SNIPER and seen.is_player_controlled:
				EventBus.sniper_aiming.emit(self)
		state = State.ATTACK
		return
	_spot = maxf(0.0, _spot - delta * 0.5)
	if state == State.ATTACK:
		_unseen_time += delta
		if _unseen_time > LOSE_TRACK_SECONDS or not (is_instance_valid(foe) and foe.is_alive):
			_lose_track()
	var player := spawner.get_player()
	if player and state != State.ATTACK and global_position.distance_to(player.global_position) < spawner.hearing_radius():
		hear(player.global_position)

# "Contact!": soldiers in earshot of the radio come to that spot (they still have to see for themselves)
func _radio(pos: Vector3):
	for e in spawner.enemies:
		if e != self and e.hp > 0.0 and e.state == State.PATROL and e.global_position.distance_to(global_position) < RADIO_RANGE:
			e.hear(pos)

# In a firefight: a few steps left or right every couple of seconds (a moving target, and a way around cover)
func _strafe_target(delta: float) -> Vector3:
	_strafe_left -= delta
	if _strafe_left <= 0.0:
		_strafe_left = rng.randf_range(1.2, 2.5)
		_strafe_dir = [-1.0, 0.0, 1.0][rng.randi() % 3]
	var side := global_transform.basis.x * _strafe_dir
	return global_position + side * 2.0 if _strafe_dir != 0.0 else global_position

# Something worth checking at `pos` (noise, gunshot nearby)
func hear(pos: Vector3):
	last_known = pos
	if state != State.ATTACK:
		state = State.INVESTIGATE
		_look_around = 0.0

func _can_see(player: GameCharacter, to: Vector3, d: float) -> bool:
	if player.global_position.y < -1.5: return false  # down in the tunnels
	if d > _sight_range(player): return false
	var forward := global_transform.basis.z
	if d > CLOSE_SENSE and forward.dot(Vector3(to.x, 0, to.z).normalized()) < FOV_DOT:
		return false
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0, 1.6, 0), player.global_position + Vector3(0, 0.7 if player.crouching else 1.2, 0), 1,
		[get_rid(), player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _sight_range(player: GameCharacter) -> float:
	var sight := SIGHT_NIGHT if spawner.is_night() else SIGHT_DAY
	if spawner.is_night() and spawner.moonless:
		sight *= Weather.MOONLESS_FACTOR
	if spawner.is_night() and spawner.play.lamp_on and player.is_player_controlled:
		sight *= LAMP_SIGHT_FACTOR
	if player.crouching:
		sight *= CROUCH_SIGHT_FACTOR
		if spawner.cover and spawner.cover.conceals(player.global_position):
			sight *= SEARCH_CONCEAL_FACTOR if searching else SurfaceCover.CONCEAL_SIGHT_FACTOR
	if player.global_position.y < -0.3:
		sight *= SHAFT_SIGHT_FACTOR
	if searching:
		sight *= SEARCH_SIGHT_FACTOR
	if spawner.raining:
		sight *= Weather.RAIN_FACTOR
	return sight * float(Zones.current()["sight_mult"]) * float(data.get("sight_mult", 1.0)) * float(Difficulty.current()["sight"])

func _try_shoot(player: GameCharacter):
	if spawner.combat.ambush_active: return  # GDD: 5 s before they return fire
	if player.global_position.y < -1.5: return  # whoever dropped into a shaft is out of sight: no shooting through the ground
	if _cooldown > 0.0 or global_position.distance_to(player.global_position) > data["range"]: return
	_cooldown = data.get("cooldown", SHOT_COOLDOWN)
	shots_fired += 1
	body_mesh.play_action("rifle_fire")
	Effects.muzzle_flash(get_parent(), global_position + Vector3(0, 1.3 if not _tank else 1.8, 0) + global_transform.basis.z * (0.6 if not _tank else 3.6))
	Effects.sound(get_parent(), global_position + Vector3(0, 1.3, 0), Effects.GUNSHOT_MOSIN if data.get("hold", false) else Effects.GUNSHOT, GameAudio.SURFACE_BUS, -2.0)
	var chance: float = data.get("accuracy", 0.5)
	if player.crouching: chance *= 0.6
	if spawner.is_night(): chance *= 0.75
	chance *= 1.0 - 0.05 * player.stats.stealth
	if rng.randf() < chance:
		var cause := "Bị lửa thiêu" if type == Constants.EnemyType.FLAMETHROWER else ("Trúng đạn pháo" if _tank else "Trúng đạn")
		if _tank: Effects.explosion(get_parent(), player.global_position)
		if player.is_player_controlled:
			spawner.combat.damage_player(data["damage"], cause)
		else:
			player.take_damage(data["damage"], cause)

func _move_towards(target: Vector3, speed: float, delta: float):
	var to := target - global_position
	to.y = 0.0
	var move := Vector3.ZERO
	if to.length() > 0.5:
		var dir := to.normalized()
		if _hole_ahead(dir):
			if state == State.ATTACK:
				_strafe_dir = -_strafe_dir  # sidestep the other way, keep fighting
			elif state == State.PATROL and not route.is_empty():
				_next_route_point()  # don't walk into the tunnels: on to the next point
			else:
				_back_to_patrol()  # lost the trail at a hole
		else:
			move = dir * speed
			if state != State.ATTACK:
				_face(dir)
	velocity.x = move.x
	velocity.z = move.z
	velocity.y = 0.0 if is_on_floor() else maxf(velocity.y - GRAVITY * delta, -CHUTE_FALL_SPEED if _chute else -INF)
	move_and_slide()
	var real := get_real_velocity()
	_stuck = _stuck + delta if move.length() > 0.1 and Vector2(real.x, real.z).length() < speed * 0.3 else 0.0
	if _stuck > 1.5:
		_stuck = 0.0
		if state == State.ATTACK:
			_strafe_dir = -_strafe_dir
		elif state == State.PATROL and not route.is_empty():
			_next_route_point()
		else:
			_back_to_patrol()

func pick_waypoint() -> Vector3:
	if post_camp >= 0:
		var a := rng.randf() * TAU
		return EnemyCamps.CAMPS[post_camp]["pos"] + Vector3(cos(a), 0, sin(a)) * rng.randf_range(1.5, EnemyCamps.POST_RADIUS)
	return spawner.random_patrol_point(rng)

func _next_route_point():
	route.remove_at(0)
	if route.is_empty():
		if leave_after:
			queue_free()  # the sweep line has passed: off the map
		else:
			searching = false  # hunt over: back to normal patrols
			waypoint = pick_waypoint()

func _hole_ahead(dir: Vector3) -> bool:
	var g := spawner.world_grid
	return g.is_walkable(g.world_to_cell(global_position + dir * 1.0 - Vector3(0, 0.1, 0)))

func _sniff(delta: float):
	_sniff_timer -= delta
	if _sniff_timer > 0.0: return
	_sniff_timer = 1.0
	for e in spawner.world_grid.entrances:
		if e in spawner.detected_entrances: continue
		var centre := spawner.world_grid.cell_to_world(e)
		if Vector2(centre.x - global_position.x, centre.z - global_position.z).length() < SNIFF_RANGE_CELLS * Constants.CELL_SIZE:
			spawner.on_entrance_sniffed(e)

func _face(dir: Vector3):
	if Vector2(dir.x, dir.z).length() > 0.01:
		rotation.y = atan2(dir.x, dir.z)

func _flat_distance(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

func _lose_track():
	state = State.INVESTIGATE
	_look_around = 0.0

func _back_to_patrol():
	state = State.PATROL
	waypoint = pick_waypoint()

# heavy = a blast or a trap: goes through armour (a tank takes only 10 % from rifles and spears)
func take_damage(amount: float, heavy: bool = false):
	if hp <= 0.0: return
	if not heavy: amount *= 1.0 - float(data.get("armor", 0.0))
	hp -= amount
	if hp > 0.0:
		body_mesh.flash()  # hit reaction
		return
	# Death: out of the fight at once (AI, collision, enemy list), body falls and is cleared later
	spawner.enemies.erase(self)
	collision_layer = 0
	body_mesh.die()
	if _tank:
		Effects.explosion(get_parent(), global_position)
	EventBus.enemy_killed.emit(self)
	get_tree().create_timer(4.0).timeout.connect(queue_free)

func apply_bleed(seconds: float):
	_bleed_time = maxf(_bleed_time, seconds)
