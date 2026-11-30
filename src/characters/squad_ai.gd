class_name SquadAI
extends Node

# Squad mates back the player up in Play mode. Every mate who isn't busy with a command (digging,
# foraging) follows: through the tunnels on the grid path, up an entrance near the player, then on
# the ground in a loose file behind them, crouching when they crouch. They hold fire while the enemy
# hasn't noticed anyone (stealth first); once a fight is on (an enemy attacking, or the ambush window)
# each shoots the nearest enemy it can see with the squad's ammo. When the player goes underground,
# or leaves Play mode, they walk back to the nearest entrance, climb down, and are free for orders again.
# shortcut: straight-line steering on the ground with a sidestep when stuck — no navmesh.

const SURFACE_SPEED: float = 3.2
const CROUCH_SPEED: float = 1.6
const UNDER_SPEED: float = 3.0
const FOLLOW_GAP: float = 2.8        # metres behind the player, per place in the file
const ENGAGE_RANGE: float = 40.0
const FIRE_INTERVAL: float = 1.8
const HIT_CHANCE: float = 0.5        # × (0.8 + 0.1 · combat skill), like the player's damage
const CLIMB_SECONDS: float = 1.2
const TASK := "follow"               # GameCharacter leaves bodies with this task to us

var enabled: bool = true
var world: Node  # GameWorld: play, squad, spawner, world_grid, combat, survival
var _st := {}    # GameCharacter -> { mode: under / climbing / surface, cooldown, repath, stuck, side }

func _physics_process(delta: float):
	if not enabled or world == null or world.squad == null: return
	var player: GameCharacter = world.play.character if world.play.is_active() else null
	var place := 0
	for c: GameCharacter in world.squad.characters:
		if c == player or not c.is_alive or c.is_away:
			_st.erase(c)
			continue
		if c.current_task != "idle" and c.current_task != TASK:
			continue  # busy with a command
		var st: Dictionary = _st.get(c, {})
		if st.is_empty():
			if player == null and c.global_position.y < -0.5:
				continue  # nothing to do: stays where it is
			st = { "mode": "under" if c.global_position.y < -0.5 else "surface", "cooldown": 0.0, "repath": 0.0, "stuck": 0.0, "side": 0.0 }
			_st[c] = st
			c.current_task = TASK
			c.path.clear()
		place += 1
		match st["mode"]:
			"under": _under(c, st, player, delta)
			"surface": _surface(c, st, player, place, delta)

func _release(c: GameCharacter):
	_st.erase(c)
	c.path.clear()
	c.current_task = "idle"
	c.body_mesh.armed = false
	c.crouching = false
	c.body_mesh.crouching = false

# --- In the tunnels: grid path towards the player, or to the entrance nearest to them ---

func _under(c: GameCharacter, st: Dictionary, player: GameCharacter, delta: float):
	var g: WorldGrid = world.world_grid
	if player == null:
		_release(c)
		return
	var up_top := player.global_position.y > -0.5
	var goal: Vector3i = _nearest_entrance(player.global_position) if up_top else player.cell
	st["repath"] -= delta
	if st["repath"] <= 0.0:
		st["repath"] = 1.0
		c.path = g.find_path(c.cell, goal) if g.is_walkable(c.cell) and g.is_walkable(goal) else ([] as Array[Vector3i])
		if not up_top and c.path.size() <= 2:
			c.path.clear()  # next to the player already
	if _walk(c, delta): return
	if up_top and c.cell == goal and goal.y == 0:
		_climb(c, st, goal, true, player.global_position)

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

# --- On the ground: follow in file, fight, or head home ---

func _surface(c: GameCharacter, st: Dictionary, player: GameCharacter, place: int, delta: float):
	if c.global_position.y < -1.0:  # dropped into a hole
		st["mode"] = "under"
		c.cell = world.world_grid.world_to_cell(c.global_position + Vector3(0, 0.5, 0))
		return
	var home := player == null or player.global_position.y < -0.5
	var goal: Vector3
	if home:
		var e := _nearest_entrance(c.global_position)
		if e == WorldGrid.INVALID_CELL: return
		goal = world.world_grid.cell_to_world(e)
		goal.y = 0.0
		if Vector2(goal.x - c.global_position.x, goal.z - c.global_position.z).length() < 1.2:
			_climb(c, st, e, false, goal)
			return
	else:
		# In file behind the player, alternating sides
		var back := Basis(Vector3.UP, player.rotation.y) * Vector3(0.9 * (1 if place % 2 else -1), 0, -FOLLOW_GAP * place)
		goal = player.global_position + back
	c.crouching = not home and player.crouching
	c.body_mesh.crouching = c.crouching
	var to := goal - c.global_position
	to.y = 0.0
	var dir := Vector3.ZERO
	if to.length() > (0.8 if home else 1.2):
		dir = to.normalized()
		if st["side"] > 0.0:  # sidestepping around cover
			st["side"] -= delta
			dir = (dir + Basis(Vector3.UP, PI / 2) * dir * 1.5).normalized()
	var speed := CROUCH_SPEED if c.crouching else SURFACE_SPEED
	c.velocity.x = dir.x * speed
	c.velocity.z = dir.z * speed
	c.velocity.y = 0.0 if c.is_on_floor() else c.velocity.y - GameCharacter.GRAVITY * delta
	c.move_and_slide()
	var real := c.get_real_velocity()
	st["stuck"] = st["stuck"] + delta if dir != Vector3.ZERO and Vector2(real.x, real.z).length() < speed * 0.3 else 0.0
	if st["stuck"] > 1.0:
		st["stuck"] = 0.0
		st["side"] = 1.2
	var shooting := false
	if not home:
		shooting = _fight(c, st, delta)
	if dir != Vector3.ZERO and not shooting:
		c.rotation.y = lerp_angle(c.rotation.y, atan2(dir.x, dir.z), minf(1.0, delta * 10.0))

func _fight(c: GameCharacter, st: Dictionary, delta: float) -> bool:
	st["cooldown"] -= delta
	var combat: CombatManager = world.combat
	var spawner: EnemySpawner = world.spawner
	if not (spawner.any_attacking() or combat.ambush_active): return false  # don't give the squad away
	var foe := _visible_enemy(c)
	if foe == null: return false
	var to := foe.global_position - c.global_position
	c.rotation.y = atan2(to.x, to.z)
	if st["cooldown"] > 0.0: return true
	var survival: SurvivalManager = world.survival
	if survival.stats[Constants.Stat.AMMO] < 1.0: return true
	st["cooldown"] = FIRE_INTERVAL + randf() * 0.6
	survival.modify(Constants.Stat.AMMO, -1.0)
	c.body_mesh.aim_for(2.0)
	c.body_mesh.play_action("rifle_fire")
	var muzzle := c.global_position + Vector3(0, 1.3, 0)
	Effects.muzzle_flash(c.get_parent(), muzzle)
	Effects.sound(c.get_parent(), muzzle, Effects.GUNSHOT)
	spawner.alert_all(c.global_position, CombatManager.ALERT_RADIUS)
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
		var q := PhysicsRayQueryParameters3D.create(c.global_position + Vector3(0, 1.3, 0), e.global_position + Vector3(0, 1.2, 0), 1, [c.get_rid(), e.get_rid()])
		if space.intersect_ray(q).is_empty():
			best = e
			best_d = d
	return best
