extends Node
# Run: godot --headless --path . --quit-after 6000 res://tests/test_combat.tscn   (prints PASS)
# Real physics frames (rays, move_and_slide); takes ~20 s.

var _failures: int = 0
var world
var play: PlayController
var combat: CombatManager
var spawner: EnemySpawner
var survival: SurvivalManager

func _check(ok: bool, msg: String):
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)

func _frames(n: int):
	for i in n:
		await get_tree().physics_frame

func _clear_enemies():
	for e in spawner.enemies.duplicate():
		e.queue_free()
	await _frames(2)

func _set_time(t: float):
	world.cycle.time_in_day = t
	world.cycle.advance(0.0)

# Point on the crosshair ray `dist` metres out (camera must have settled)
func _crosshair_point(dist: float) -> Vector3:
	var cam := play.camera
	var centre := cam.get_viewport().get_visible_rect().size / 2.0
	return cam.project_ray_origin(centre) + cam.project_ray_normal(centre) * dist

func _spawn_static(type: int, pos: Vector3, hp: float = 1000.0) -> Enemy:
	var e := spawner.spawn(type, Vector3(pos.x, 0.1, pos.z))
	e.ai_enabled = false
	e.hp = hp
	return e

func _ready():
	world = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(world)
	play = world.play
	combat = world.combat
	spawner = world.spawner
	survival = world.survival
	var g: WorldGrid = world.world_grid
	world.cycle.is_paused = true
	_set_time(0.75)  # night
	await _frames(2)
	await _clear_enemies()

	# Escalation by day
	_check(EnemySpawner.phase_for_day(1)["types"] == [Constants.EnemyType.INFANTRY], "day 1: infantry only")
	_check(Constants.EnemyType.SCOUT_DOG in EnemySpawner.phase_for_day(6)["types"], "day 6: scout dogs")
	_check(Constants.EnemyType.FLAMETHROWER in EnemySpawner.phase_for_day(9)["types"], "day 9: flamethrowers")
	spawner.spawn_for_day(1)
	await _frames(1)
	_check(spawner.enemies.size() >= 2 and spawner.enemies.size() <= 3, "day 1 spawns 2–3 (got %d)" % spawner.enemies.size())
	await _clear_enemies()

	# Player on the surface, camera level and facing −Z (squad mates stay out of it until test 12)
	world.squad_ai.enabled = false
	world.enter_play()
	var c: GameCharacter = play.character
	var P := Vector3(20, 0.1, 40)
	c.global_position = P
	play._yaw = 0.0
	play._pitch = 0.0
	await _frames(20)

	# 1. SKS from concealment: ambush starts, 2× damage, ammo −1, exposure +15
	var target := _spawn_static(Constants.EnemyType.INFANTRY, _crosshair_point(10.0))
	await _frames(3)
	var ammo: float = survival.stats[Constants.Stat.AMMO]
	var exposure: float = survival.stats[Constants.Stat.EXPOSURE]
	combat.weapon_index = 1  # SKS
	combat.fire()
	var expected := 40.0 * (0.8 + 0.1 * c.stats.combat_skill) * 2.0
	_check(is_equal_approx(1000.0 - target.hp, expected), "SKS ambush hit for %.0f (got %.0f)" % [expected, 1000.0 - target.hp])
	_check(combat.ambush_active, "ambush window started")
	_check(survival.stats[Constants.Stat.AMMO] == ammo - 1.0, "one round used")
	_check(survival.stats[Constants.Stat.EXPOSURE] >= exposure + 15.0, "gunshot raises exposure")
	await _clear_enemies()

	# 2. Ambush window: an enemy that sees the player holds fire until it ends, then shoots
	var shooter := spawner.spawn(Constants.EnemyType.INFANTRY, P + Vector3(0, 0, -8))
	shooter.rotation.y = 0.0  # faces +Z = the player
	await _frames(150)
	_check(shooter.state == Enemy.State.ATTACK, "enemy spotted the player")
	_check(shooter.shots_fired == 0, "no return fire during the ambush window")
	while combat.ambush_active:
		await _frames(10)
	await _frames(150)
	_check(shooter.shots_fired > 0, "enemy fires after the window")
	await _clear_enemies()
	c.stats.hp = c.stats.max_hp

	# 2b. Spotting takes time (longer far away); someone still in a shaft is hard to see
	var watcher := spawner.spawn(Constants.EnemyType.INFANTRY, P + Vector3(0, 0, -20))
	watcher.rotation.y = 0.0
	watcher.waypoint = watcher.global_position  # stand and watch
	await _frames(20)
	_check(watcher.state != Enemy.State.ATTACK, "not spotted at once at 20 m")
	await _frames(200)
	_check(watcher.state == Enemy.State.ATTACK and watcher.shots_fired == 0 or watcher._cooldown > 0.0, "spotted after a moment, rifle comes up first")
	var open_sight := watcher._sight_range(c)
	var y_before := c.global_position.y
	c.global_position.y = -1.0
	_check(is_equal_approx(watcher._sight_range(c), open_sight * Enemy.SHAFT_SIGHT_FACTOR), "head out of a shaft: much harder to see")
	c.global_position.y = y_before
	await _clear_enemies()
	c.stats.hp = c.stats.max_hp

	# 3. Kill: enemy_killed + morale +15
	var morale: float = survival.stats[Constants.Stat.MORALE]
	var killed := []
	EventBus.enemy_killed.connect(func(e): killed.append(e))
	_spawn_static(Constants.EnemyType.INFANTRY, _crosshair_point(10.0), 30.0)
	await _frames(3)
	combat.fire()
	await _frames(2)
	_check(killed.size() == 1 and spawner.enemies.is_empty(), "enemy killed and removed")
	_check(survival.stats[Constants.Stat.MORALE] >= morale + 15.0 - 0.01 or survival.stats[Constants.Stat.MORALE] == 100.0, "kill raises morale")
	combat.ambush_remaining = 0.0

	# 4. Spear: silent, in front, 2× when unseen; no exposure
	combat.weapon_index = 0
	var stabbed := _spawn_static(Constants.EnemyType.INFANTRY, P + Vector3(0, 0, -1.5))
	await _frames(3)
	exposure = survival.stats[Constants.Stat.EXPOSURE]
	combat.fire()
	_check(is_equal_approx(1000.0 - stabbed.hp, 15.0 * (0.8 + 0.1 * c.stats.combat_skill) * 2.0), "spear silent kill damage")
	_check(survival.stats[Constants.Stat.EXPOSURE] == exposure, "spear makes no exposure")
	_check(not combat.ambush_active, "spear doesn't start an ambush")
	await _clear_enemies()

	# 5. Grenade: lands where the crosshair hits the ground, damages after the fuse
	combat.weapon_index = 2
	play._pitch = -0.35
	await _frames(5)
	var cam := play.camera
	var centre := cam.get_viewport().get_visible_rect().size / 2.0
	var from := cam.project_ray_origin(centre)
	var hit := c.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(centre) * 16.0, 1, [c.get_rid()]))
	_check(not hit.is_empty(), "grenade aim hits the ground")
	var blasted := _spawn_static(Constants.EnemyType.FLAMETHROWER, hit.get("position", P) + Vector3(1, 0, 0))
	var grenades: int = GameManager.resources["grenade"]
	combat.fire()
	_check(GameManager.resources["grenade"] == grenades - 1, "grenade used")
	await get_tree().create_timer(1.3).timeout
	_check(blasted.hp < 1000.0, "grenade blast damaged the enemy")
	await _clear_enemies()
	combat.ambush_remaining = 0.0
	play._pitch = 0.0

	# 6. Hearing: walking with the lamp is heard 15 m away (daytime, enemy facing away); crouching dark isn't
	_set_time(0.3)
	var listener := spawner.spawn(Constants.EnemyType.INFANTRY, P + Vector3(0, 0, 15))
	listener.rotation.y = 0.0  # faces +Z, away from the player
	listener.waypoint = listener.global_position + Vector3(0, 0, 30)  # patrol away: never turns to see the player
	play._joy_vector = Vector2(1, 0)
	await _frames(10)
	_check(listener.state != Enemy.State.PATROL, "loud walking is heard (it turns to investigate, then spots the player)")
	await _clear_enemies()
	world.crouch_button.button_pressed = true
	play.set_lamp(false)
	# noise is recomputed in _process; several physics frames can run within one process frame
	await get_tree().process_frame
	await get_tree().process_frame
	var deaf := spawner.spawn(Constants.EnemyType.INFANTRY, P + Vector3(0, 0, 15))
	deaf.rotation.y = 0.0
	deaf.waypoint = deaf.global_position + Vector3(0, 0, 30)
	await _frames(10)
	_check(deaf.state == Enemy.State.PATROL, "crouching without the lamp isn't heard")
	play._joy_vector = Vector2.ZERO
	world.crouch_button.button_pressed = false
	play.set_lamp(true)
	await _clear_enemies()
	_set_time(0.75)
	c.global_position = P
	await _frames(10)

	# 7. Traps: punji costs bamboo, triggers with damage + bleeding; tripwire explodes
	var forward := Vector3(0, 0, -1)
	var bamboo: int = GameManager.resources["bamboo"]
	_check(world.traps.place(Constants.TrapType.PUNJI, c, forward).begins_with("Đã đặt"), "punji placed")
	_check(GameManager.resources["bamboo"] == bamboo - 10, "punji costs 10 bamboo")
	var trap_pos: Vector3 = world.traps.traps[0].position
	var victim := _spawn_static(Constants.EnemyType.INFANTRY, trap_pos)
	await _frames(3)
	_check(world.traps.traps.is_empty() and victim.hp <= 970.0, "punji triggered (hp %.0f)" % victim.hp)
	var hp_after_trigger := victim.hp
	await get_tree().create_timer(1.0).timeout
	_check(victim.hp < hp_after_trigger, "punji bleeding keeps hurting")
	await _clear_enemies()
	GameManager.add("wire", 5)
	GameManager.add("grenade", 1)
	_check(world.traps.place(Constants.TrapType.TRIPWIRE, c, forward).begins_with("Đã đặt"), "tripwire placed")
	trap_pos = world.traps.traps[0].position
	c.global_position = P + Vector3(0, 0, 10)  # step away from the blast
	var wired := _spawn_static(Constants.EnemyType.FLAMETHROWER, trap_pos)
	await _frames(3)
	_check(wired.hp < 1000.0, "tripwire exploded on the enemy")
	await _clear_enemies()

	# 8. Scout dog sniffs out the starting entrance (within 5 cells)
	var entrance: Vector3i = g.entrances[0]
	var e_world := g.cell_to_world(entrance)
	exposure = survival.stats[Constants.Stat.EXPOSURE]
	var dog := spawner.spawn(Constants.EnemyType.SCOUT_DOG, Vector3(e_world.x + 6.0, 0.1, e_world.z))
	dog._sniff(1.1)
	_check(entrance in spawner.detected_entrances, "dog detected the entrance")
	_check(survival.stats[Constants.Stat.EXPOSURE] >= exposure + 10.0, "sniffed entrance raises exposure")
	await _clear_enemies()

	# 8b. Squad mates do their own jobs: the guard (Ba Mười) goes up and holds the entrance, the worker
	# (Chị Tư) stays below; nobody trails the player
	_check(SquadAI.role_of(world.squad.characters[0]) == "guard" and SquadAI.role_of(world.squad.characters[1]) == "worker" \
		and SquadAI.role_of(world.squad.characters[2]) == "scout", "roles from best skill")
	world.squad_ai.enabled = true
	var ent: Vector3 = g.cell_to_world(g.entrances[0]) * Vector3(1, 0, 1)
	c.global_position = ent + Vector3(30.0, 0.1, 0.0)  # the player is far off
	var guard: GameCharacter = world.squad.characters[0]
	var worker: GameCharacter = world.squad.characters[1]
	for i in 80:
		await _frames(10)
		if guard.global_position.y > -0.3 and world.squad_ai._arrived(guard, world.squad_ai._st.get(guard, {}).get("goal", Vector3.INF)):
			break
	_check(guard.global_position.y > -0.3, "the guard went up on their own")
	_check(Vector2(guard.global_position.x - ent.x, guard.global_position.z - ent.z).length() < SquadAI.GUARD_POST_RADIUS + 2.0, "…and holds near the entrance, not by the player")
	_check(worker.global_position.y < -0.5, "the worker stays below")
	if guard.global_position.y > -0.3:
		_check(guard in spawner.targets(), "enemies can target a mate on the ground")
		var foe := _spawn_static(Constants.EnemyType.INFANTRY, guard.global_position + Vector3(0, 0, 12), 400.0)
		for i in 48:  # within GUARD_RANGE: fires without waiting for a fight; ~2 s per shot, half miss
			await _frames(10)
			if foe.hp < 400.0: break
		_check(foe.hp < 400.0, "the guard shoots an enemy coming close (hp %.0f)" % foe.hp)
	# An allied cell's guard shoots from its own supply, not the squad's ammo
	var ally_guard: GameCharacter = world.allies.characters[0]
	ally_guard.global_position = Vector3(4, 0.1, 4)
	world.squad_ai._st[ally_guard] = { "mode": "surface", "home": false, "rest": 0.0, "goal": Vector3(4, 0, 4), "wait": 0.0, "cooldown": 0.0, "repath": 0.0, "stuck": 0.0, "side": 0.0 }
	ally_guard.current_task = SquadAI.TASK
	var ammo_before: float = survival.stats[Constants.Stat.AMMO]
	var ally_foe := _spawn_static(Constants.EnemyType.INFANTRY, Vector3(4, 0.1, 14), 400.0)
	for i in 48:
		await _frames(10)
		if ally_foe.hp < 400.0: break
	_check(ally_foe.hp < 400.0 and survival.stats[Constants.Stat.AMMO] >= ammo_before - 2.0, "an ally fights with its own ammo (hp %.0f)" % ally_foe.hp)
	await _clear_enemies()
	combat.ambush_remaining = 0.0
	world.squad_ai.enabled = false
	for m in world.squad.characters + world.allies.characters:  # back to their posts for the bomb test
		if m != c:
			world.squad_ai._release(m)
			m.position = m._floor_of(m.cell)
	c.global_position = P

	# 9. Raid bombs: layer 1 near the impact is hurt, layer 2 is safe
	var ba_muoi: GameCharacter = world.squad.characters[0]
	var chi_tu: GameCharacter = world.squad.characters[1]
	var deep := Vector3i(chi_tu.cell.x, 2, chi_tu.cell.z)
	g.dig_cell(deep)
	chi_tu.cell = deep
	var hp_ba: float = ba_muoi.stats.hp
	var hp_tu: float = chi_tu.stats.hp
	spawner.drop_bomb(g.cell_to_world(ba_muoi.cell) * Vector3(1, 0, 1))
	spawner.drop_bomb(g.cell_to_world(deep) * Vector3(1, 0, 1))
	_check(ba_muoi.stats.hp <= hp_ba - EnemySpawner.RAID_BOMB_DAMAGE, "bomb hurts layer 1 (both bombs are within reach of Ba Mười)")
	_check(chi_tu.stats.hp == hp_tu, "layer 2 is safe from bombs")
	var before := spawner.enemies.size()
	spawner.start_raid()
	_check(spawner.enemies.size() == before + EnemySpawner.RAID_REINFORCEMENTS, "raid brings reinforcements")
	await _clear_enemies()

	# 10. Player killed in Play mode → back to command mode
	c.stats.hp = 10.0
	combat.damage_player(15.0)
	_check(not c.is_alive and not play.is_active(), "player died and Play mode ended")
	_check(world.command_camera.camera.current, "command camera back after death")

	# 11. Forager comes back to an entrance with a patrol nearby → gets shot
	_set_time(0.75)
	var forager: GameCharacter = world.squad.send_forager()
	_check(forager != null, "forager sent")
	_spawn_static(Constants.EnemyType.INFANTRY, e_world + Vector3(4, 0, 0))
	var hp_forager: float = forager.stats.hp
	forager.set_physics_process(false)
	for i in 400:
		forager._physics_process(0.05)
	_check(forager.stats.hp == hp_forager - SurvivalManager.FORAGE_HIT_DAMAGE, "forager hit by the patrol")

	# 12. The fallen player frees the choice
	_check(world.play_lock == null, "the played character fell: next Vào vai chooses again")

	print("combat tests: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)
