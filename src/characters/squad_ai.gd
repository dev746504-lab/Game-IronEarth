class_name SquadAI
extends Node

# While the player is out in Play mode, each squad mate does their own job, picked from their best skill
# (role_of) — they don't tag along behind the player:
#   guard  (combat) — goes up the entrance nearest to them and holds it from a hiding spot close by,
#                     crouched; shoots enemies that come within GUARD_RANGE, or anyone in sight once a
#                     fight is on; falls back underground when badly hurt.
#   scout  (stealth) — goes up and creeps between hiding spots around the tunnels, watching; never opens
#                     fire; when an enemy has them in its sights they shoot back and slip underground,
#                     rest a while, then go out again.
#   worker (digging) — stays below and keeps doing whatever the commander ordered.
# A mate busy with a command (digging, foraging) is left alone. Play mode over → everyone up top walks
# back to an entrance, climbs down, and is free for orders again.
# shortcut: straight-line steering on the ground with a sidestep when stuck — no navmesh.

const SURFACE_SPEED: float = 3.2
const CROUCH_SPEED: float = 1.2
const UNDER_SPEED: float = 3.0
const ENGAGE_RANGE: float = 40.0
const GUARD_RANGE: float = 25.0      # a guard opens fire on anyone closer than this, fight or not
const GUARD_POST_RADIUS: float = 12.0
const GUARD_RETREAT_HP: float = 0.35 # fraction of max HP
const SCOUT_RADIUS: float = 35.0     # around the entrance it came out of
const SCOUT_REST: float = 20.0       # seconds below after being shot at
const FIRE_INTERVAL: float = 1.8
const HIT_CHANCE: float = 0.5        # × (0.8 + 0.1 · combat skill), like the player's damage
const CLIMB_SECONDS: float = 1.2
const TASK := "follow"               # GameCharacter leaves bodies with this task to us
const ROLE_NAMES := { "guard": "Canh gác", "scout": "Trinh sát", "worker": "Hậu cần" }

var enabled: bool = true
var world: Node  # GameWorld: play, squad, spawner, world_grid, combat, survival
var _st := {}    # GameCharacter -> { mode: under / climbing / surface, home, rest, goal, wait, cooldown, repath, stuck, side }

var roles := {}  # GameCharacter -> role set by the commander ("Giao việc"); otherwise role_of

func role_for(c: GameCharacter) -> String:
	return roles.get(c, role_of(c))

func set_role(c: GameCharacter, role: String):
	roles[c] = role
	if _st.has(c):  # new job: pick a new spot, come out again if it was resting / heading home
		_st[c]["goal"] = Vector3.INF
		_st[c]["home"] = role == "worker"
		_st[c]["rest"] = 0.0

# Suggested job from the best skill
static func role_of(c: GameCharacter) -> String:
	var s := c.stats
	if s.combat_skill >= s.stealth and s.combat_skill >= s.dig_speed: return "guard"
	if s.stealth >= s.dig_speed: return "scout"
	return "worker"

func _physics_process(delta: float):
	if not enabled or world == null or world.squad == null: return
	var player: GameCharacter = world.play.character if world.play.is_active() else null
	for c: GameCharacter in world.squad.characters + world.allies.characters:
		if c == player or not c.is_alive or c.is_away:
			_st.erase(c)
			continue
		if c.current_task != "idle" and c.current_task != TASK:
			continue  # busy with a command
		var up_top := c.global_position.y > -0.5
		var st: Dictionary = _st.get(c, {})
		if st.is_empty():
			if not up_top and (player == null or role_for(c) == "worker" or _wounded(c)):
				continue  # stays below, free for orders
			st = { "mode": "surface" if up_top else "under", "home": false, "rest": 0.0, "goal": Vector3.INF,
				"wait": 0.0, "cooldown": 0.0, "repath": 0.0, "stuck": 0.0, "side": 0.0 }
			_st[c] = st
			c.current_task = TASK
			c.path.clear()
		if player == null or role_for(c) == "worker":
			st["home"] = true
		match st["mode"]:
			"under": _under(c, st, delta)
			"surface": _surface(c, st, delta)

func _release(c: GameCharacter):
	_st.erase(c)
	c.path.clear()
	c.current_task = "idle"
	c.body_mesh.armed = false
	c.crouching = false
	c.body_mesh.crouching = false

# --- In the tunnels: to the nearest entrance and up, unless resting / heading home ---

func _under(c: GameCharacter, st: Dictionary, delta: float):
	if st["home"]:
		_release(c)
		return
	if st["rest"] > 0.0:
		st["rest"] -= delta
		return
	var g: WorldGrid = world.world_grid
	var goal := _nearest_entrance(c.global_position)
	if goal == WorldGrid.INVALID_CELL: return
	st["repath"] -= delta
	if st["repath"] <= 0.0:
		st["repath"] = 1.0
		c.path = g.find_path(c.cell, goal) if g.is_walkable(c.cell) else ([] as Array[Vector3i])
	if _walk(c, delta): return
	if c.cell == goal:
		var out := g.cell_to_world(goal) + Vector3(_rng_dir(c) * 6.0)  # step out on some side
		_climb(c, st, goal, true, out)

func _rng_dir(c: GameCharacter) -> Vector3:
	var a := float(c.get_instance_id() % 628) / 100.0
	return Vector3(cos(a), 0, sin(a))

func _walk(c: GameCharacter, delta: float) -> bool:
	if c.path.is_empty(): return false
	var dest := c._floor_of(c.path[0])
	var step := dest - c.position
	if Vector2(step.x, step.z).length() > 0.01:
		c.rotation.y = lerp_angle(c.rotation.y, atan2(step.x, step.z), minf(1.0, delta * 10.0))
	c.position = c.position.move_toward(dest, UNDER_SPEED * delta)
	if c.position.is_equal_approx(dest):
		c.cell = c.path[0]
		c.path.remove_at(0)
	return true

# Up an entrance shaft onto the ground (towards `toward`), or back down it
func _climb(c: GameCharacter, st: Dictionary, e: Vector3i, up: bool, toward: Vector3):
	st["mode"] = "climbing"
	c.path.clear()
	var g: WorldGrid = world.world_grid
	var top := g.cell_to_world(e)
	top.y = -0.6
	var floor_pos := c._floor_of(e)
	c.body_mesh.action = "climb"
	var tw := c.create_tween()
	if up:
		var out := _ground_beside(e, toward)
		tw.tween_property(c, "global_position", top, CLIMB_SECONDS)
		tw.tween_callback(func(): c.body_mesh.action = "")
		tw.tween_property(c, "global_position", out, 0.5)
		tw.tween_callback(func():
			c.velocity = Vector3.ZERO
			c.body_mesh.armed = true
			st["goal"] = Vector3.INF
			st["mode"] = "surface")
	else:
		tw.tween_property(c, "global_position", top, 0.4)
		tw.tween_property(c, "global_position", floor_pos, CLIMB_SECONDS)
		tw.tween_callback(func():
			c.body_mesh.action = ""
			c.cell = e
			st["mode"] = "under"
			st["repath"] = 0.0)

# Solid ground just outside an entrance, on the side facing `toward`
func _ground_beside(e: Vector3i, toward: Vector3) -> Vector3:
	var g: WorldGrid = world.world_grid
	var centre := g.cell_to_world(e)
	centre.y = 0.05
	var best := centre + Vector3(Constants.CELL_SIZE / 2 + 0.5, 0, 0)
	var best_score := -INF
	for d: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
		if g.is_walkable(e + d): continue  # another hole
		var spot := centre + Vector3(d) * (Constants.CELL_SIZE / 2 + 0.5)
		var score := -spot.distance_to(toward)
		if score > best_score:
			best_score = score
			best = spot
	return best

func _nearest_entrance(pos: Vector3) -> Vector3i:
	var g: WorldGrid = world.world_grid
	var best := WorldGrid.INVALID_CELL
	var best_d := INF
	for e in g.entrances:
		var d := Vector2(g.cell_to_world(e).x - pos.x, g.cell_to_world(e).z - pos.z).length()
		if d < best_d:
			best_d = d
			best = e
	return best

# A hiding spot (tall grass / bush) within `radius` of `around`; `pick_random` for the scout's rounds
func _hiding_spot(around: Vector3, radius: float, pick_random: bool) -> Vector3:
	var cover: SurfaceCover = world.spawner.cover
	var best := Vector3.INF
	var best_d := INF
	var options: Array[Vector3] = []
	if cover:
		for p in cover._patches:
			var spot := Vector3(p.x, 0.0, p.y)
			var d := Vector2(spot.x - around.x, spot.z - around.z).length()
			if d > radius or d < 3.0: continue
			options.append(spot)
			if d < best_d:
				best_d = d
				best = spot
	if pick_random and not options.is_empty():
		return options.pick_random()
	if best == Vector3.INF:  # open ground: a few metres out from the entrance
		var a := randf() * TAU
		best = around + Vector3(cos(a), 0, sin(a)) * 5.0
	return best

# --- On the ground ---

func _surface(c: GameCharacter, st: Dictionary, delta: float):
	if c.global_position.y < -1.0:  # dropped into a hole
		st["mode"] = "under"
		c.cell = world.world_grid.world_to_cell(c.global_position + Vector3(0, 0.5, 0))
		return
	var role := role_for(c)
	var hunted := _hunted(c)
	if not st["home"]:
		if role == "guard" and _wounded(c):
			st["home"] = true
		elif role == "scout" and hunted:
			st["home"] = true
			st["rest"] = SCOUT_REST
	var goal: Vector3
	var crouch := true
	if st["home"]:
		var e := _nearest_entrance(c.global_position)
		if e == WorldGrid.INVALID_CELL: return
		goal = world.world_grid.cell_to_world(e)
		goal.y = 0.0
		crouch = false  # get there fast
		if Vector2(goal.x - c.global_position.x, goal.z - c.global_position.z).length() < 1.2:
			var resting: float = st["rest"]
			_climb(c, st, e, false, goal)
			if world.play.is_active() and role != "worker" and resting > 0.0:
				st["home"] = false  # a scout goes out again after its rest
			return
	else:
		if st["goal"] == Vector3.INF or (role == "scout" and _arrived(c, st["goal"]) and st["wait"] <= 0.0):
			var base: Vector3 = world.world_grid.cell_to_world(_nearest_entrance(c.global_position))
			base.y = 0.0
			st["goal"] = _hiding_spot(base, GUARD_POST_RADIUS if role == "guard" else SCOUT_RADIUS, role == "scout")
			st["wait"] = randf_range(4.0, 8.0)
		goal = st["goal"]
		if _arrived(c, goal):
			st["wait"] -= delta
	_move(c, st, goal, crouch, delta)
	var shooting := false
	if not st["home"] or hunted:
		shooting = _fight(c, st, role, hunted, delta)
	if not shooting and _arrived(c, goal) and role == "guard":
		var foe := _nearest_enemy(c)  # watch the likeliest threat
		if foe:
			var to := foe.global_position - c.global_position
			c.rotation.y = lerp_angle(c.rotation.y, atan2(to.x, to.z), minf(1.0, delta * 4.0))

func _wounded(c: GameCharacter) -> bool:
	return role_for(c) == "guard" and c.stats.hp < c.stats.max_hp * GUARD_RETREAT_HP

func _arrived(c: GameCharacter, goal: Vector3) -> bool:
	return goal != Vector3.INF and Vector2(goal.x - c.global_position.x, goal.z - c.global_position.z).length() < 1.0

func _move(c: GameCharacter, st: Dictionary, goal: Vector3, crouch: bool, delta: float):
	c.crouching = crouch
	c.body_mesh.crouching = crouch
	var to := goal - c.global_position
	to.y = 0.0
	var dir := Vector3.ZERO
	if to.length() > 0.8:
		dir = to.normalized()
		if st["side"] > 0.0:  # sidestepping around cover
			st["side"] -= delta
			dir = (dir + Basis(Vector3.UP, PI / 2) * dir * 1.5).normalized()
		if not st["home"] or to.length() > 2.5:  # heading home the hole is the goal; otherwise walk round it
			dir = _around_holes(c, dir)
	var speed := CROUCH_SPEED if crouch else SURFACE_SPEED
	var flat := Vector2(c.velocity.x, c.velocity.z).move_toward(Vector2(dir.x, dir.z) * speed, GameCharacter.ACCEL * delta)
	c.velocity.x = flat.x
	c.velocity.z = flat.y
	c.velocity.y = 0.0 if c.is_on_floor() else c.velocity.y - GameCharacter.GRAVITY * delta
	c.move_and_slide()
	var real := c.get_real_velocity()
	st["stuck"] = st["stuck"] + delta if dir != Vector3.ZERO and Vector2(real.x, real.z).length() < speed * 0.3 else 0.0
	if st["stuck"] > 1.0:
		st["stuck"] = 0.0
		st["side"] = 1.2
	if dir != Vector3.ZERO:
		c.rotation.y = lerp_angle(c.rotation.y, atan2(dir.x, dir.z), 1.0 - exp(-GameCharacter.TURN_RATE * delta))

# Entrance holes on the way: turn along the rim (the side nearer the goal direction) until clear
func _around_holes(c: GameCharacter, dir: Vector3) -> Vector3:
	var g: WorldGrid = world.world_grid
	for k in [0.0, 0.6, -0.6, 1.2, -1.2, PI / 2, -PI / 2]:
		var d := Basis(Vector3.UP, k) * dir
		var ahead := g.world_to_cell(c.global_position + d * 1.2 - Vector3(0, 0.1, 0))
		if not g.is_walkable(Vector3i(ahead.x, 0, ahead.z)):
			return d
	return dir

# An enemy has this mate in its sights
func _hunted(c: GameCharacter) -> bool:
	for e: Enemy in world.spawner.enemies:
		if e.hp > 0.0 and e.state == Enemy.State.ATTACK and e.foe == c:
			return true
	return false

func _nearest_enemy(c: GameCharacter) -> Enemy:
	var best: Enemy = null
	var best_d := INF
	for e: Enemy in world.spawner.enemies:
		var d := c.global_position.distance_to(e.global_position)
		if e.hp > 0.0 and d < best_d:
			best = e
			best_d = d
	return best

# Guard: anyone within GUARD_RANGE, or anyone in sight once a fight is on. Scout: only shoots back.
func _fight(c: GameCharacter, st: Dictionary, role: String, hunted: bool, delta: float) -> bool:
	st["cooldown"] -= delta
	var fight_on: bool = world.spawner.any_attacking() or world.combat.ambush_active
	var foe := _visible_enemy(c)
	if foe == null: return false
	var near := c.global_position.distance_to(foe.global_position) < GUARD_RANGE
	var allowed := hunted if role == "scout" else (near or fight_on)
	if not allowed: return false
	var to := foe.global_position - c.global_position
	c.rotation.y = atan2(to.x, to.z)
	if st["cooldown"] > 0.0: return true
	var survival: SurvivalManager = world.survival
	var ours: bool = c in world.squad.characters  # allied cells shoot from their own supply
	if ours and survival.stats[Constants.Stat.AMMO] < 1.0: return true
	st["cooldown"] = FIRE_INTERVAL + randf() * 0.6
	if ours:
		survival.modify(Constants.Stat.AMMO, -1.0)
	c.body_mesh.aim_for(2.0)
	c.body_mesh.play_action("rifle_fire")
	var muzzle := c.global_position + Vector3(0, 1.3, 0)
	Effects.muzzle_flash(c.get_parent(), muzzle)
	Effects.sound(c.get_parent(), muzzle, Effects.GUNSHOT)
	world.spawner.alert_all(c.global_position, CombatManager.ALERT_RADIUS)
	var skill := 0.8 + 0.1 * c.stats.combat_skill
	if randf() < HIT_CHANCE * skill:
		foe.take_damage(Constants.WEAPON_DATA[Constants.WeaponType.SKS]["damage"] * skill)
	return true

func _visible_enemy(c: GameCharacter) -> Enemy:
	var best: Enemy = null
	var best_d := ENGAGE_RANGE
	var space := c.get_world_3d().direct_space_state
	for e: Enemy in world.spawner.enemies:
		if e.hp <= 0.0: continue
		var d := c.global_position.distance_to(e.global_position)
		if d >= best_d: continue
		var q := PhysicsRayQueryParameters3D.create(c.global_position + Vector3(0, 1.0, 0), e.global_position + Vector3(0, 1.2, 0), 1, [c.get_rid(), e.get_rid()])
		if space.intersect_ray(q).is_empty():
			best = e
			best_d = d
	return best
