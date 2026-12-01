extends Node
# Run: godot --headless --path . --quit-after 600 res://tests/test_squad.tscn   (prints PASS)

var _failures: int = 0

func _check(ok: bool, msg: String):
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)

# Drives the characters' movement manually (deterministic, no real-time waiting).
func _simulate(squad: SquadManager, seconds: float):
	for i in int(seconds / 0.05):
		for c in squad.characters:
			c._physics_process(0.05)

func _ready():
	GameManager.use_test_settings()
	var world = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(world)
	var squad: SquadManager = world.squad
	var g: WorldGrid = world.world_grid
	for c in squad.characters:
		c.set_physics_process(false)

	var cx := Constants.GRID_WIDTH / 2
	var cz := Constants.GRID_LENGTH / 2
	_check(squad.characters.size() == 3, "3 starting characters")
	# Allied cells: 4 more guerrillas in two bases of their own; not the player's squad
	var allies: SquadManager = world.allies
	_check(allies.characters.size() == 4 and not allies.is_player_squad, "4 allies in their own cells")
	for a in allies.characters:
		_check(world.world_grid.is_walkable(a.cell) and a.cell.y == 1 and not a in squad.characters, "%s starts in their own tunnel" % a.stats.display_name)
	_check(Vector2(allies.characters[0].cell.x, allies.characters[0].cell.z).distance_to(Vector2(allies.characters[2].cell.x, allies.characters[2].cell.z)) > 10.0, "two separate bases")
	_check(not allies.characters.any(func(a): return a.is_leader), "allies don't lead the squad")
	var over := [false]
	EventBus.game_over.connect(func(_w): over[0] = true)
	for a in allies.characters:
		a.take_damage(1000.0, "Bom")
	_check(not over[0] and squad.get_alive_characters().size() == 3, "losing the allied cells doesn't end the game")
	var hai_lua := squad.characters[2]
	_check(hai_lua.stats.display_name == "Hai Lúa" and hai_lua.cell == Vector3i(cx + 1, 1, cz), "Hai Lúa starts at east of chamber")

	# Dig east of the chamber → nearest idle character (Hai Lúa, already adjacent) takes it
	var target := Vector3i(cx + 2, 1, cz)
	_check(squad.command_cell(target), "dig command accepted")
	_check(hai_lua.current_task == "dig" and hai_lua.target_cell == target, "nearest character was chosen")
	_check(not squad.command_cell(target), "same cell cannot be assigned twice")

	_simulate(squad, 10.0)
	_check(g.is_walkable(target), "target dug after simulation")
	_check(hai_lua.is_idle(), "character idle after digging")

	# Walk command to the newly dug cell
	_check(squad.command_cell(target), "move command accepted")
	_simulate(squad, 10.0)
	var arrived := false
	for c in squad.characters:
		arrived = arrived or c.cell == target
	_check(arrived, "someone walked to the tapped dug cell")

	# Unreachable undug cell far away is rejected
	_check(not squad.command_cell(Vector3i(0, 4, 0)), "unreachable dig is rejected")

	# Faster digger gets a shorter dig timer: Chị Tư (dig 5) vs Ba Mười (dig 1), same soil
	var chi_tu := squad.characters[1]
	var ba_muoi := squad.characters[0]
	var soil_cell := Vector3i(cx, 2, cz)  # below the chamber centre, reachable by both
	for c in [chi_tu, ba_muoi]:
		c.start_task("dig", soil_cell, [] as Array[Vector3i])
		c.cell = Vector3i(cx, 1, cz)
		c._physics_process(0.0)  # starts the dig timer without progressing it
	_check(chi_tu.dig_remaining < ba_muoi.dig_remaining, "Chị Tư's dig timer is shorter than Ba Mười's")

	print("squad tests: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)
