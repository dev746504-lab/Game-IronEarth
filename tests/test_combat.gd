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

func _patrols() -> int:
	return spawner.enemies.filter(func(e): return e.post_camp < 0).size()

func _clear_enemies():
	for e in spawner.enemies.duplicate():
		e.queue_free()
	await _frames(2)

func _set_time(t: float):
	world.cycle.time_in_day = t
	world.cycle.advance(0.0)

# Point on the crosshair ray `dist` metres out (camera must have settled)
func _crosshair_point(dist: float) -> Vector3:
	play._recoil = 0.0  # let the last shot's kick settle, or the aim drifts off the target placed here
	play._follow(0.0)
	var cam := play.camera
	var centre := cam.get_viewport().get_visible_rect().size / 2.0
	return cam.project_ray_origin(centre) + cam.project_ray_normal(centre) * dist

func _spawn_static(type: int, pos: Vector3, hp: float = 1000.0) -> Enemy:
	var e := spawner.spawn(type, Vector3(pos.x, 0.1, pos.z))
	e.ai_enabled = false
	e.hp = hp
	return e

func _ready():
	GameManager.use_test_settings()
	world = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(world)
	play = world.play
	combat = world.combat
	spawner = world.spawner
	spawner.operations = false  # sweeps / hunts tested on their own (13.)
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
	_check(not (Constants.EnemyType.SNIPER in EnemySpawner.phase_for_day(5)["types"]) and Constants.EnemyType.SNIPER in EnemySpawner.phase_for_day(6)["types"], "snipers from day 6")
	_check(Weather.rainy_day(4) and Weather.rainy_day(6) and not Weather.rainy_day(1) and not Weather.rainy_day(5), "rain days 4, 6, 9, 11, 14")
	spawner.spawn_for_day(1)
	await _frames(1)
	_check(_patrols() >= 4 and _patrols() <= 6, "day 1 spawns 4–6 patrols (got %d)" % _patrols())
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
	combat._shot_cooldown = 0.0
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
	_check(shooter.state == Enemy.State.ATTACK, "enemy spotted the player (state %d spot %.2f pos %s P %s)" % [shooter.state, shooter._spot, shooter.global_position, P])
	await _frames(20)
	_check(world.get_node("GameAudio")._tense, "the tense music comes in when a soldier attacks")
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
	_check(watcher.state == Enemy.State.ATTACK and watcher.shots_fired == 0 or watcher._cooldown > 0.0, "spotted after a moment, rifle comes up first (state %d shots %d cd %.2f)" % [watcher.state, watcher.shots_fired, watcher._cooldown])
	var open_sight := watcher._sight_range(c)
	var y_before := c.global_position.y
	c.global_position.y = -1.0
	_check(is_equal_approx(watcher._sight_range(c), open_sight * Enemy.SHAFT_SIGHT_FACTOR), "head out of a shaft: much harder to see")
	c.global_position.y = y_before
	await _clear_enemies()
	c.stats.hp = c.stats.max_hp

	# 2c. Guns: shots have an interval; the AK fires while held (one exposure per burst); the Mosin one-shots
	var dummy := _spawn_static(Constants.EnemyType.INFANTRY, _crosshair_point(12.0), 5000.0)
	await _frames(3)
	combat.ambush_remaining = 0.0
	combat._shot_cooldown = 0.0
	var ammo0: float = survival.stats[Constants.Stat.AMMO]
	combat._shot_cooldown = 0.0
	combat.fire()
	combat.fire()  # same instant: still cycling
	_check(survival.stats[Constants.Stat.AMMO] == ammo0 - 1.0, "one shot per interval")
	combat.gun = Constants.WeaponType.AK
	combat.weapon_index = 1
	combat._shot_cooldown = 0.0
	combat._last_loud = -100.0
	survival.stats[Constants.Stat.AMMO] = 30.0
	var exp0: float = survival.stats[Constants.Stat.EXPOSURE]
	combat.trigger_held = true
	await _frames(60)  # 1 s at ~9 rounds a second
	combat.trigger_held = false
	var used: float = 30.0 - survival.stats[Constants.Stat.AMMO]
	_check(used >= 6.0 and dummy.hp < 5000.0, "AK fires while the trigger is held (%d rounds)" % used)
	_check(survival.stats[Constants.Stat.EXPOSURE] <= exp0 + CombatManager.SHOT_EXPOSURE + 0.01, "a burst counts once for exposure")
	combat.gun = Constants.WeaponType.MOSIN
	combat._shot_cooldown = 0.0
	combat.ambush_remaining = 0.0
	var hp_before_mosin := dummy.hp
	combat._shot_cooldown = 0.0
	combat.fire()
	_check(hp_before_mosin - dummy.hp >= 100.0 * (0.8 + 0.1 * c.stats.combat_skill) - 0.01, "Mosin: %.0f damage (one-shots infantry)" % (hp_before_mosin - dummy.hp))
	combat.gun = Constants.WeaponType.SKS
	combat._shot_cooldown = 0.0
	combat.ambush_remaining = 0.0
	survival.stats[Constants.Stat.AMMO] = 30.0
	await _clear_enemies()

	# 3. Kill: enemy_killed + morale +15
	var morale: float = survival.stats[Constants.Stat.MORALE]
	var killed := []
	EventBus.enemy_killed.connect(func(e): killed.append(e))
	_spawn_static(Constants.EnemyType.INFANTRY, _crosshair_point(10.0), 30.0)
	await _frames(3)
	combat._shot_cooldown = 0.0
	combat.fire()
	await _frames(2)
	_check(killed.size() == 1 and spawner.enemies.is_empty(), "enemy killed and removed")
	_check(survival.stats[Constants.Stat.MORALE] >= morale + 15.0 - 0.01 or survival.stats[Constants.Stat.MORALE] == 100.0, "kill raises morale")
	# Radio: the one who makes contact calls in those within RADIO_RANGE, not the far ones
	var caller := _spawn_static(Constants.EnemyType.INFANTRY, Vector3(-20, 0, 10))
	var near := _spawn_static(Constants.EnemyType.INFANTRY, Vector3(-20, 0, 30))
	var far := _spawn_static(Constants.EnemyType.INFANTRY, Vector3(-20, 0, 10 + Enemy.RADIO_RANGE + 10))
	caller._radio(Vector3(-10, 0, 10))
	_check(near.state == Enemy.State.INVESTIGATE and near.last_known.is_equal_approx(Vector3(-10, 0, 10)) and far.state == Enemy.State.PATROL, "radio calls in the soldiers nearby")
	await _clear_enemies()
	# Nobody shoots through the ground: a target down a shaft is safe
	var gunner := _spawn_static(Constants.EnemyType.INFANTRY, Vector3(-20, 0, 10))
	var below := c.global_position
	c.global_position = Vector3(-20, -3.0, 14)
	gunner._cooldown = 0.0
	spawner.combat.ambush_remaining = 0.0
	var shots_before := gunner.shots_fired
	gunner._try_shoot(c)
	_check(gunner.shots_fired == shots_before, "a soldier does not shoot at someone underground")
	c.global_position = Vector3(-20, 0.1, 14)
	gunner._cooldown = 0.0
	gunner._try_shoot(c)
	_check(gunner.shots_fired == shots_before + 1, "…but does shoot at them on the surface")
	c.global_position = below
	await _clear_enemies()
	# Sniper: sees farther, aims slower, shoots rarely, holds still; rain cuts sight and hearing
	var inf := _spawn_static(Constants.EnemyType.INFANTRY, Vector3(-20, 0, 10))
	var sniper := _spawn_static(Constants.EnemyType.SNIPER, Vector3(-20, 0, 14))
	var day_sight := inf._sight_range(c)
	_check(sniper._sight_range(c) > day_sight * 1.5, "a sniper sees much farther (%.0f vs %.0f m)" % [sniper._sight_range(c), day_sight])
	_check(sniper.body_mesh._gun == Constants.WeaponType.MOSIN and inf.body_mesh._gun != Constants.WeaponType.MOSIN, "the sniper carries the long rifle")
	var day_music := GameAudio.music_targets(false, false, false)
	var night_music := GameAudio.music_targets(true, false, false)
	var fight_music := GameAudio.music_targets(true, true, false)
	_check(day_music["theme"] > -40.0 and day_music["night"] == -80.0 and night_music["night"] > -40.0 and night_music["theme"] == -80.0, "calm music: day theme by day, night theme at night")
	_check(fight_music["tension"] > -40.0 and fight_music["night"] < night_music["night"] and GameAudio.music_targets(true, true, true)["tension"] == -80.0, "drums in a fight; silence once the game is over")
	_check(sniper.data["aim"] > Enemy.AIM_DELAY and sniper.data["cooldown"] > Enemy.SHOT_COOLDOWN and sniper.data["damage"] >= 50, "slow aim, slow reload, heavy hit")
	GameManager.difficulty = "hard"
	_check(is_equal_approx(inf._sight_range(c), day_sight * 1.15), "hard: soldiers see 15%% farther")
	GameManager.difficulty = "easy"
	_check(is_equal_approx(inf._sight_range(c), day_sight * 0.85), "easy: 15%% less")
	GameManager.difficulty = "normal"
	spawner.raining = true
	_check(is_equal_approx(inf._sight_range(c), day_sight * Weather.RAIN_FACTOR), "rain cuts sight to %.0f%%" % (Weather.RAIN_FACTOR * 100))
	var hear_dry: float = 0.0
	spawner.raining = false
	hear_dry = spawner.hearing_radius()
	spawner.raining = true
	_check(spawner.hearing_radius() <= hear_dry * Weather.RAIN_FACTOR + 0.001, "rain muffles the noise")
	spawner.raining = false
	await _clear_enemies()
	# The weather follows the day: day 4 is rainy, and says so
	var wet := []
	EventBus.weather_changed.connect(func(on): wet.append(on))
	world.cycle.current_day = 3
	world.cycle.advance(Constants.DAY_DURATION_SECONDS + 0.01)  # → day 4
	await get_tree().process_frame  # Weather looks at the day in _process
	await get_tree().process_frame
	_check(world.weather.raining and spawner.raining and wet == [true], "it rains on day 4 (wet %s)" % str(wet))
	world.cycle.advance(Constants.DAY_DURATION_SECONDS)  # day 5
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not world.weather.raining and not spawner.raining and wet == [true, false], "…and stops on day 5")
	# Moonless night (day 3, after dark): soldiers see ×0.7 less and the moon is out
	var dark_news := []
	EventBus.moonless_night.connect(func(): dark_news.append(true))
	var watcher_inf := _spawn_static(Constants.EnemyType.INFANTRY, Vector3(-20, 0, 10))
	world.cycle.current_day = 3
	world.cycle.time_in_day = 0.8
	world.cycle.advance(0.0)
	world.weather._day = 3
	await get_tree().process_frame
	await get_tree().process_frame
	var night_sight := watcher_inf._sight_range(c)
	spawner.moonless = false
	var lit_sight := watcher_inf._sight_range(c)
	spawner.moonless = true
	_check(world.cycle.is_night and dark_news.size() == 1 and is_equal_approx(night_sight, lit_sight * Weather.MOONLESS_FACTOR), "moonless night: sight ×%.1f (%.1f vs %.1f m)" % [Weather.MOONLESS_FACTOR, night_sight, lit_sight])
	_check(world.get_node("Moon").light_energy == 0.0, "…and the moon is off")
	world.cycle.current_day = 5
	world.weather._day = 5
	world.cycle.time_in_day = 0.3
	world.cycle.advance(0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not spawner.moonless, "the moon is back by day")
	await _clear_enemies()
	# Paratroopers: they come down slowly under a chute, which goes on landing
	var landed := spawner.airdrop(3)
	_check(landed == 3 and spawner.enemies.all(func(e): return e.global_position.y > 20.0 and e._chute != null), "three paratroopers appear high up under chutes")
	await _frames(60)
	var falling: Enemy = spawner.enemies[0]
	_check(falling.global_position.y > 5.0 and falling.velocity.y >= -Enemy.CHUTE_FALL_SPEED - 0.01, "the chute slows the fall (y %.1f, vy %.1f)" % [falling.global_position.y, falling.velocity.y])
	await _frames(600)
	_check(spawner.enemies.all(func(e): return e.global_position.y < 1.0 and e._chute == null), "they land and the chutes go")
	await _clear_enemies()
	# Tank: rifles do 10 %, blasts full; it arrives on days 11 and 14; a mine kills what steps on it
	var tank := _spawn_static(Constants.EnemyType.TANK, Vector3(-20, 0, 10), 300.0)
	tank.take_damage(40.0)
	_check(is_equal_approx(tank.hp, 300.0 - 4.0), "a rifle hit does 10%% to a tank (hp %.0f)" % tank.hp)
	tank.take_damage(100.0, true)
	_check(is_equal_approx(tank.hp, 300.0 - 4.0 - 100.0), "a blast goes through the armour")
	_check(tank._tank != null and not tank.body_mesh.visible, "the tank is a vehicle model, not a soldier")
	await _clear_enemies()
	var arrived := []
	EventBus.tank_arrived.connect(func(): arrived.append(true))
	spawner.spawn_for_day(11)
	_check(arrived.size() == 1 and spawner.enemies.any(func(e): return e.type == Constants.EnemyType.TANK), "a tank rolls in on day 11")
	await _clear_enemies()
	spawner.spawn_for_day(12)
	_check(arrived.size() == 1, "none on day 12")
	await _clear_enemies()
	var mine_pos := Vector3(-30, 0, 20)
	world.traps._spawn(Constants.TrapType.MINE, mine_pos)
	var walker := _spawn_static(Constants.EnemyType.INFANTRY, mine_pos + Vector3(0.5, 0.1, 0), 30.0)
	await _frames(5)
	_check(walker.hp <= 0.0 and world.traps.traps.filter(func(t): return t.get_meta("type") == Constants.TrapType.MINE).is_empty(), "a mine kills the soldier who steps on it, once")
	await _clear_enemies()
	world.traps._spawn(Constants.TrapType.MINE, mine_pos)
	var big := _spawn_static(Constants.EnemyType.TANK, mine_pos + Vector3(0.5, 0.1, 0), 300.0)
	await _frames(5)
	_check(big.hp < 300.0 - 100.0, "a mine hurts a tank badly (hp %.0f)" % big.hp)  # 250 − the blast falloff
	await _clear_enemies()
	combat.ambush_remaining = 0.0

	# 4. Spear: silent, in front, 2× when unseen; no exposure
	combat.weapon_index = 0
	var stabbed := _spawn_static(Constants.EnemyType.INFANTRY, P + Vector3(0, 0, -1.5))
	await _frames(3)
	exposure = survival.stats[Constants.Stat.EXPOSURE]
	combat._shot_cooldown = 0.0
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
	combat._shot_cooldown = 0.0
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
	guard.stats.hp = guard.stats.max_hp  # earlier fights may have wounded him (a wounded guard stays below)
	if guard.current_task != "idle" and guard.current_task != SquadAI.TASK:
		guard.current_task = "idle"
		guard.path.clear()
	for i in 80:
		await _frames(10)
		if guard.global_position.y > -0.3 and world.squad_ai._arrived(guard, world.squad_ai._st.get(guard, {}).get("goal", Vector3.INF)):
			break
	_check(guard.global_position.y > -0.3, "the guard went up on their own (hp %.0f alive %s task %s st %s pos %s cell %s)" % [guard.stats.hp, guard.is_alive, guard.current_task, world.squad_ai._st.get(guard, {}), guard.global_position, guard.cell])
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
	await _clear_enemies()  # else our guard keeps shooting the last foe, on the squad's ammo
	var ally_guard: GameCharacter = world.allies.characters[0]
	ally_guard.global_position = Vector3(4, 0.1, 4)
	world.squad_ai._st[ally_guard] = { "mode": "surface", "home": false, "rest": 0.0, "goal": Vector3(4, 0, 4), "wait": 0.0, "cooldown": 0.0, "repath": 0.0, "stuck": 0.0, "side": 0.0 }
	ally_guard.current_task = SquadAI.TASK
	var ammo_before: float = survival.stats[Constants.Stat.AMMO]
	var ally_foe := _spawn_static(Constants.EnemyType.INFANTRY, Vector3(4, 0.1, 14), 400.0)
	for i in 96:  # ~2 s per shot, half miss: give it time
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

	# 13. Operations: a sweep line crosses and leaves; a hunt goes to the spot and searches; sweep days
	await _clear_enemies()
	_check(EnemySpawner.is_sweep_day(2) and EnemySpawner.is_sweep_day(5) and not EnemySpawner.is_sweep_day(3), "sweeps on days 2, 5, …")
	var n := spawner.start_sweep(2, "west")
	await _frames(1)
	var line := spawner.enemies.filter(func(e): return e.leave_after)
	_check(n >= 8 and line.size() == n and spawner.sweep_active, "sweep line of %d" % n)
	var e0: Enemy = line[0]
	_check(e0.searching and e0.route.size() >= 9 and e0.route[-1].x > EnemySpawner.AREA_MAX.x and e0.global_position.x < 0.0, "west → east across the whole area, then off the map")
	e0.global_position = e0.route[-1] + Vector3(0, 0.1, 0)
	e0.route = [e0.route[-1]] as Array[Vector3]
	e0.state = Enemy.State.PATROL
	await _frames(5)
	_check(not is_instance_valid(e0) or e0.is_queued_for_deletion(), "a sweeper at the far side leaves")
	await _clear_enemies()
	await _frames(2)
	_check(not spawner.sweep_active, "sweep over when the line is gone")
	spawner._hunt_cooldown = 0.0
	var spot := Vector3(30, 0, 30)
	var h := spawner.start_hunt(spot, "kill")
	await _frames(1)
	_check(h >= 3 and spawner.enemies.all(func(e): return e.searching and e.route[0].is_equal_approx(spot)), "hunt squad of %d heads for the spot" % h)
	_check(spawner.start_hunt(spot, "kill") == 0, "hunts have a cooldown")
	spawner._hunt_cooldown = 0.0
	for i in 30:
		spawner.spawn(Constants.EnemyType.INFANTRY, Vector3(-6, 0.1, 10))
	_check(spawner.start_sweep(2) == 0 or spawner.room_left() >= 0, "never more than %d enemies" % EnemySpawner.MAX_ENEMIES)
	await _clear_enemies()

	# 14. Strongholds: garrisoned; taken by clearing them and holding the flag; that side is ours after
	var camps: EnemyCamps = world.camps
	await _clear_enemies()
	camps.reinforce(1)
	await _frames(1)
	_check(spawner.enemies.filter(func(e): return e.post_camp == 0).size() == EnemyCamps.garrison_size(1), "west stronghold garrisoned")
	var p2: GameCharacter = play.character if play.is_active() else world.squad.get_alive_characters()[0]
	if not play.is_active():
		world.enter_play(p2)
	p2 = play.character
	var flag_at: Vector3 = EnemyCamps.CAMPS[0]["pos"]
	p2.global_position = flag_at + Vector3(2.0, 0.2, 2.0)
	await _frames(120)
	_check(not camps.captured[0], "can't take it while the garrison holds")
	for e in spawner.enemies.duplicate():
		e.queue_free()
	await _frames(2)
	var ammo_c: float = survival.stats[Constants.Stat.AMMO]
	p2.global_position = flag_at + Vector3(2.0, 0.2, 2.0)
	p2.stats.hp = p2.stats.max_hp
	for i in 80:
		await _frames(10)
		if camps.captured[0]: break
	_check(camps.captured[0], "west stronghold taken after holding the flag")
	_check(survival.stats[Constants.Stat.AMMO] >= minf(ammo_c + 20.0, 100.0) - 0.01 or survival.stats[Constants.Stat.AMMO] == 100.0, "its stores: +20 ammo")
	_check(not "west" in camps.open_sides(), "the west is ours")
	var from_west := false
	for i in 40:
		if spawner.edge_point().x < 0.0: from_west = true
	_check(not from_west, "no more patrols from the west")
	_check(world.get_save_data()["camps"] == [true, false, false], "taken strongholds are saved")
	var won := [false]
	EventBus.game_over.connect(func(w): won[0] = w)
	camps.capture(1)
	camps.capture(2)
	_check(camps.all_captured() and won[0], "all three taken: the area is liberated (win)")

	print("combat tests: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)
