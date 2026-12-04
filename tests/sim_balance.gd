extends Node
# Balance report, not a pass/fail test. Plays each battle zone with no human: the squad AI does its jobs
# and a forager goes out every night. Prints one line per day: stats, who is alive, enemies, kills.
#   godot --headless --fixed-fps 20 --path . tests/sim_balance.tscn -- [days] [zone ...]
# No human: nobody plays a character, so the squad stays in the chamber (the guard's and scout's jobs
# need a player in Play mode) and one forager goes out each night. It shows the pressure the game puts on a
# squad that only hides: thirst, exposure raids, bombing, patrols at the entrance.
# Fixed fps = a fixed step per frame (no real-time wait); 20 physics ticks a second keeps it quick —
# coarser than the game's 60, fine for a balance picture, not for exact fights.
const TICKS := 20
const WALL_LIMIT_MS := 150000

var _kills: int = 0

func _ready():
	Engine.physics_ticks_per_second = TICKS
	GameManager.use_test_settings()
	var days := 6
	var zones: Array = Zones.ORDER.duplicate()
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: days = int(args[0])
	if args.size() > 1: zones = args.slice(1)
	for a in args.duplicate():
		if a.begins_with("diff="):  # diff=easy|normal|hard
			GameManager.difficulty = a.substr(5)
			zones.erase(a)
	EventBus.enemy_killed.connect(func(_e): _kills += 1)
	for z in zones:
		await _run(z, days)
	get_tree().quit()

func _run(zone: String, days: int):
	GameManager.zone_id = zone
	_kills = 0
	var world = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(world)
	world.squad_ai.enabled = true
	var started := Time.get_ticks_msec()
	print("== ", Zones.ZONES[zone]["name"], " ==")
	print("day  food water air  ammo morale expo | alive | enemies | kills | fell")
	var day := 1
	var foraged_day := 0
	var fell: Array[String] = []
	EventBus.character_died.connect(func(c): fell.append("%s (ngày %d, %s)" % [c.stats.display_name, world.cycle.current_day, c.last_damage_cause]))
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
	if fell.size() > 0 and ending.is_empty(): print("fallen: ", ", ".join(fell))
	world.queue_free()
	await get_tree().process_frame
