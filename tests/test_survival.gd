extends Node
# Run: godot --headless --path . --quit-after 600 res://tests/test_survival.tscn   (prints PASS)

var _failures: int = 0

func _check(ok: bool, msg: String):
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)

func _ready():
	GameManager.use_test_settings()
	var world = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(world)
	var cycle: DayNightCycle = world.cycle
	var s: SurvivalManager = world.survival
	var squad: SquadManager = world.squad
	var g: WorldGrid = world.world_grid
	cycle.is_paused = true  # the test drives time itself
	for c in squad.characters:
		c.set_physics_process(false)
	var F := Constants.Stat.FOOD
	var W := Constants.Stat.WATER
	var A := Constants.Stat.AIR
	var M := Constants.Stat.MORALE
	var E := Constants.Stat.EXPOSURE

	# Difficulty scales the daily food / water loss (3 alive: normal −30 food)
	var food0: float = s.stats[F]
	var stats_before: Dictionary = s.stats.duplicate()
	GameManager.difficulty = "hard"
	s._on_day_changed(1)
	_check(is_equal_approx(food0 - s.stats[F], 30.0 * 1.2), "hard: food drains ×1.2 (lost %.1f)" % (food0 - s.stats[F]))
	GameManager.difficulty = "normal"
	s.stats = stats_before  # (the day change also moved morale and exposure)
	# Day/night: night at half a day, new day after a full one, 24 hourly ticks
	var hours := []
	EventBus.hour_changed.connect(func(h): hours.append(h))
	cycle.advance(Constants.DAY_DURATION_SECONDS * 0.4)
	_check(not cycle.is_night, "still day at 40%")
	cycle.advance(Constants.DAY_DURATION_SECONDS * 0.2)
	_check(cycle.is_night, "night after 50%")
	_check(cycle.get_clock_text() == "20:24", "clock at 60%% of day is 20:24 (got %s)" % cycle.get_clock_text())

	# Full day: 3 alive → food −30, water −45; morale −5; exposure 0 +10 (no kitchen smoke) −5
	cycle.advance(Constants.DAY_DURATION_SECONDS * 0.4 + 0.01)
	_check(cycle.current_day == 2 and not cycle.is_night, "day 2 starts in daytime")
	_check(hours.size() == 23, "an hour tick per in-game hour (got %d)" % hours.size())
	_check(is_equal_approx(s.stats[F], 50.0), "food 80 → 50")
	_check(is_equal_approx(s.stats[W], 35.0), "water 80 → 35")
	_check(is_equal_approx(s.stats[M], 65.0), "morale 70 → 65")
	_check(is_equal_approx(s.stats[E], 5.0), "exposure 0 → 5 without kitchen")

	# Critical warning fires once when crossing 20
	var crits := []
	EventBus.stat_critical.connect(func(stat): crits.append(stat))
	s.modify(W, -20.0)
	s.modify(W, -1.0)
	_check(crits == [W], "stat_critical emitted once for water")

	# Dehydration damages everyone at day change when water is 0
	s.modify(W, -100.0)
	var hp_before: float = squad.characters[0].stats.hp
	cycle.advance(Constants.DAY_DURATION_SECONDS)
	_check(squad.characters[0].stats.hp < hp_before, "water 0 → damage at day change")

	# Air: big tunnel with a single entrance drains; recovery once there are enough openings
	s.stats[A] = 100.0
	for x in range(0, 20):
		g.dig_cell(Vector3i(x, 3, 3))
	s._on_hour_changed(1)
	_check(s.stats[A] < 100.0, "air drains when tunnels outgrow the openings")
	for x in range(0, 3):
		g.dig_cell(Vector3i(x, 0, 0))
	var air_before: float = s.stats[A]
	s._on_hour_changed(2)
	_check(s.stats[A] > air_before, "air recovers with enough entrances")
	# Suffocation (air < 20%) hurts only those underground
	var below: GameCharacter = squad.characters[0]
	var above: GameCharacter = squad.characters[1]
	above.global_position = Vector3(2, 0.05, 2)
	s.stats[A] = 10.0
	var hp_below := below.stats.hp
	var hp_above := above.stats.hp
	g.underground_dug_count += 1000  # far too few openings now
	s._on_hour_changed(3)
	g.underground_dug_count -= 1000
	_check(below.stats.hp < hp_below and above.stats.hp == hp_above, "suffocation hurts underground only (%.0f→%.0f, surface %.0f→%.0f)" % [hp_below, below.stats.hp, hp_above, above.stats.hp])
	above.position = above._floor_of(above.cell)
	s.stats[A] = 100.0

	# Storage raises the food cap
	_check(s.get_max(F) == 100.0, "food cap 100 without storage")
	var cx := Constants.GRID_WIDTH / 2
	var cz := Constants.GRID_LENGTH / 2
	world.rooms.place(Vector3i(cx - 1, 1, cz - 1), Constants.RoomType.STORAGE)
	_check(s.get_max(F) == 150.0, "food cap 150 with one storage room")

	# Forage: someone walks to the entrance, goes out, comes back with food + water; exposure rises
	var food_before: float = s.stats[F]
	var exposure_before: float = s.stats[E]
	var forager := squad.send_forager()
	_check(forager != null and forager.current_task == "forage", "a forager was sent")
	for i in 400:
		forager._physics_process(0.05)
	_check(forager.is_idle() and not forager.is_away, "forager returned")
	_check(s.stats[F] > food_before, "forage adds food")
	_check(s.stats[E] > exposure_before, "forage raises exposure")

	# Exposure 100 → raid signal and reset to 40
	var raids := []
	EventBus.exposure_raid_triggered.connect(func(): raids.append(1))
	s.modify(E, 200.0)
	_check(raids.size() == 1 and s.stats[E] == 40.0, "raid at 100 exposure, reset to 40")

	# Death: hp 0 → not alive, excluded from commands; all dead → game over (lose)
	var results := []
	EventBus.game_over.connect(func(won): results.append(won))
	for c in squad.characters:
		c.take_damage(1000.0)
	_check(squad.get_alive_characters().is_empty(), "everyone dead")
	_check(results == [false], "game over (lose) when all are dead")

	print("survival tests: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)
