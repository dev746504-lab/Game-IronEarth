extends Node
# Balance report, not a pass/fail test. Plays each battle zone with no human: the squad AI does its jobs
# and a forager goes out every night. Prints one line per day: stats, who is alive, enemies, kills.
#   godot --headless --fixed-fps 20 --path . tests/sim_balance.tscn -- [days] [zone ...]
# No human: nobody plays a character, so the squad stays in the chamber (the guard's and scout's jobs
# need a player in Play mode) and one forager goes out each night. It shows the pressure the game puts on a
# squad that only hides: thirst, exposure raids, bombing, patrols at the entrance.
# With "bot" in the arguments a simple player takes part: in Play mode by day, shoots what it sees, picks up
# supplies, goes down to the tunnels at night or when hurt, and a forager goes out at night:
#   godot --headless --fixed-fps 20 --path . tests/sim_balance.tscn -- 15 bot diff=hard cu_chi
# "deep" first digs three cells on layer 2 under the chamber and moves the squad down (bombs only reach layers 0–1):
#   godot --headless --fixed-fps 20 --path . tests/sim_balance.tscn -- 15 bot deep diff=normal cu_chi
# Fixed fps = a fixed step per frame (no real-time wait); 20 physics ticks a second keeps it quick —
# coarser than the game's 60, fine for a balance picture, not for exact fights.
const TICKS := 20
const WALL_LIMIT_MS := 150000

var _kills: int = 0
var _bot_on: bool = false
var _deep: bool = false

func _ready():
	Engine.physics_ticks_per_second = TICKS
	GameManager.use_test_settings()
	var days := 6
	var zones: Array = Zones.ORDER.duplicate()
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: days = int(args[0])
	if args.size() > 1: zones = args.slice(1)
	for a in args.duplicate():
		if a == "deep":
			_deep = true
			zones.erase(a)
		if a == "bot":
			_bot_on = true
			zones.erase(a)
		if a.begins_with("diff="):  # diff=easy|normal|hard
			GameManager.difficulty = a.substr(5)
			zones.erase(a)
	EventBus.enemy_killed.connect(func(_e): _kills += 1)
	for z in zones:
		await _run(z, days)
	get_tree().quit()

# Three cells on layer 2 under the middle of the chamber, then everyone moves down (a player's first job)
func _dig_deep(world):
	var cx := Constants.GRID_WIDTH / 2
	var cz := Constants.GRID_LENGTH / 2
	var cells: Array[Vector3i] = [Vector3i(cx, 2, cz), Vector3i(cx - 1, 2, cz), Vector3i(cx + 1, 2, cz)]
	var left := TICKS * 400  # at most 400 s of game time
	while left > 0 and not cells.all(func(c): return world.world_grid.is_walkable(c)):
		for c in cells:
			if not world.world_grid.is_walkable(c): world.squad.command_cell(c)  # no-op while someone is already on it
		for i in TICKS:
			await get_tree().physics_frame
		left -= TICKS
	for i in world.squad.characters.size():
		world.squad.characters[i].path.clear()
		world.squad.characters[i].current_task = "idle"
		world.squad.command_cell(cells[i])
	for i in TICKS * 20:
		await get_tree().physics_frame
	print("(dug deep: %s, squad cells %s)" % [cells.all(func(c): return world.world_grid.is_walkable(c)), world.squad.characters.map(func(c): return c.cell)])

func _run(zone: String, days: int):
	GameManager.zone_id = zone
	_kills = 0
	var world = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(world)
	world.squad_ai.enabled = true
	if _deep:
		await _dig_deep(world)
	if _bot_on:
		for c in world.squad.characters:
			world.squad_ai.set_role(c, "worker")  # the mates stay below (the player decides who fights)
		var bot := Bot.new()
		bot.world = world
		world.add_child(bot)
	var started := Time.get_ticks_msec()
	print("== ", Zones.ZONES[zone]["name"], " ==")
	print("day  food water air  ammo morale expo | alive | enemies | kills | fell")
	var day := 1
	var foraged_day := 0
	var fell: Array[String] = []
	EventBus.character_died.connect(func(c):
		var near_foes: Array = world.spawner.enemies.filter(func(e): return e.hp > 0.0 and e.global_position.distance_to(c.global_position) < 40.0)
		print("   [death] ", c.stats.display_name, " t=%.2f day %d at %s, soldiers within 40 m: %d (attacking %d), play active %s task %s away %s" % [world.cycle.time_in_day, world.cycle.current_day, c.global_position, near_foes.size(), near_foes.filter(func(e): return e.state == Enemy.State.ATTACK).size(), world.play.is_active(), c.current_task, c.is_away])
		fell.append("%s (ngày %d, %s)" % [c.stats.display_name, world.cycle.current_day, c.last_damage_cause]))
	var ending := []
	EventBus.game_over.connect(func(won: bool): ending.append("%s ở ngày %d, tổ còn %d, %s" % ["THẮNG" if won else "THUA", world.cycle.current_day, world.squad.get_alive_characters().size(), ", ".join(world.squad.characters.map(func(c): return "%s hp %.0f %s" % [c.stats.display_name, c.stats.hp, c.is_alive]))]))
	while world.cycle.current_day <= days and world.cycle.current_day <= Constants.MAX_DAYS_MVP and not world._game_over:
		for i in TICKS * 10:  # 10 s of game time per step
			await get_tree().physics_frame
		if world.cycle.is_night and foraged_day != world.cycle.current_day:
			foraged_day = world.cycle.current_day  # one forager a night, like a careful player
			world.squad.send_forager()
		if Time.get_ticks_msec() - started > WALL_LIMIT_MS:
			print("(stopped: wall-time limit)")
			break
		if world.cycle.current_day != day:
			day = world.cycle.current_day
			var s: Dictionary = world.survival.stats
			var alive: int = world.squad.characters.filter(func(c): return c.is_alive).size()
			var foes: int = world.spawner.enemies.filter(func(e): return e.hp > 0.0).size()
			print("%3d  %4.0f %4.0f %4.0f %5.0f %5.0f %5.0f | %d/%d   | %3d     | %3d   | %s" % [
				day, s[Constants.Stat.FOOD], s[Constants.Stat.WATER], s[Constants.Stat.AIR], s[Constants.Stat.AMMO],
				s[Constants.Stat.MORALE], s[Constants.Stat.EXPOSURE], alive, world.squad.characters.size(), foes, _kills, ", ".join(fell)])
	print("(%d s wall time, end: %s, day %d)" % [(Time.get_ticks_msec() - started) / 1000, ending, world.cycle.current_day])
	if fell.size() > 0: print("fallen: ", ", ".join(fell))
	world.queue_free()
	await get_tree().process_frame


# A simple sneaky player: out at night (the game's stealth time: soldiers see 12 m, 7 m if crouched), home by day
# or when noticed or hurt
class Bot extends Node:
	var world
	var _t: float = 0.0
	const WARY := 14.0
	const LOOT_RADIUS := 45.0

	func _physics_process(delta: float):
		_t -= delta
		if _t > 0.0 or world == null or world._game_over: return
		_t = 0.25
		var play: PlayController = world.play
		var night: bool = world.cycle.is_night
		if not play.is_active():
			var e0: Vector3 = world.world_grid.cell_to_world(world.world_grid.entrances[0])
			var clear: bool = not world.spawner.enemies.any(func(e): return e.hp > 0.0 and e.global_position.distance_to(e0) < WARY + 6.0)
			if night and clear and world.squad.get_alive_characters().size() > 0:
				if world.enter_play():
					world.combat.weapon_index = 1  # the rifle
					var e: Vector3 = world.world_grid.cell_to_world(world.world_grid.entrances[0])
					play.character.global_position = Vector3(e.x + 2.5, 0.2, e.z)  # shortcut: the shaft climb is skipped
			return
		var c: GameCharacter = play.character
		var hurt: bool = c.stats.hp < c.stats.max_hp * 0.4
		# Sneaky: crouches, never starts a fight (shots raise exposure: raids, bombs); shoots only what is almost on top of it
		world.crouch_button.button_pressed = true
		var foes: Array = world.spawner.enemies.filter(func(e): return e.hp > 0.0 and e.global_position.distance_to(c.global_position) < 5.0)
		# Careful: heads home as soon as any soldier is within WARY m or has noticed it
		var noticed: bool = world.spawner.enemies.any(func(e): return e.hp > 0.0 and (e.state == Enemy.State.ATTACK or e.global_position.distance_to(c.global_position) < WARY))
		play._joy_vector = Vector2.ZERO
		if c.global_position.y < -0.5:  # already below: out of Play mode (and wait for day)
			world.exit_play()
			return
		if not night or hurt or noticed:
			_go_home(play, c)
			return
		if not foes.is_empty():
			var target: Enemy = foes[0]
			for e in foes:
				if e.global_position.distance_to(c.global_position) < target.global_position.distance_to(c.global_position): target = e
			_aim(play, c, target.global_position + Vector3(0, 1.0, 0))
			world.combat.fire()
			return
		var spot: Node3D = _nearest_supply(c)
		if spot != null:
			var to: Vector3 = spot.global_position - c.global_position
			if Vector2(to.x, to.z).length() < 2.0:
				if world.loot.nearest_in_range(c.global_position) != null: world._on_loot()
			else:
				_walk_towards(play, c, spot.global_position)
		else:
			_go_home(play, c)

	func _nearest_supply(c: GameCharacter) -> Node3D:
		var best: Node3D = null
		for s in world.loot.spots:
			var d: float = s.global_position.distance_to(c.global_position)
			if d > LOOT_RADIUS: continue
			if world.spawner.enemies.any(func(e): return e.hp > 0.0 and e.global_position.distance_to(s.global_position) < 18.0): continue
			if best == null or d < best.global_position.distance_to(c.global_position): best = s
		return best

	func _walk_towards(play: PlayController, c: GameCharacter, p: Vector3):
		var d := p - c.global_position
		play._yaw = atan2(-d.x, -d.z)
		play._pitch = -0.1
		play._joy_vector = Vector2(0, -1)

	func _aim(play: PlayController, c: GameCharacter, p: Vector3):
		var cam: Vector3 = play.camera.global_position
		var d := p - cam
		play._yaw = atan2(-d.x, -d.z)
		play._pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.2, 0.5)

	func _go_home(play: PlayController, c: GameCharacter):
		var entrance: Vector3 = world.world_grid.cell_to_world(world.world_grid.entrances[0]) * Vector3(1, 0, 1)
		var d := entrance - c.global_position
		if Vector2(d.x, d.z).length() < 1.5 and world.world_grid.is_walkable(world.world_grid.world_to_cell(c.global_position + Vector3(0, 0.5, 0))):
			world.exit_play()
		else:
			_walk_towards(play, c, entrance)
