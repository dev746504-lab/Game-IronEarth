extends Node
# Script-cost profile of a crowded moment (day 8 sweep + garrisons, the player on the surface), headless:
#   godot --headless --path . tests/profile.tscn
# Prints the average physics / process time per frame (ms) with one system switched off at a time, so the
# difference to "all on" is that system's cost. Rendering is not measured here (no GPU in headless).

const FRAMES := 240

func _frames(n: int):
	for i in n:
		await get_tree().physics_frame

# Best of 4 blocks of 60 frames: the minimum ignores hiccups (garbage collection, other programs)
func _measure(label: String) -> float:
	var best := INF
	var best_phys := 0.0
	var best_proc := 0.0
	for block in 4:
		var phys := 0.0
		var proc := 0.0
		for i in 60:
			await get_tree().physics_frame
			phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
			proc += Performance.get_monitor(Performance.TIME_PROCESS)
		if phys + proc < best:
			best = phys + proc
			best_phys = phys
			best_proc = proc
	print("%-28s physics %5.2f ms  process %5.2f ms  = %5.2f ms" % [label, best_phys / 60.0 * 1000.0, best_proc / 60.0 * 1000.0, best / 60.0 * 1000.0])
	return best / 60.0 * 1000.0

func _ready():
	GameManager.use_test_settings()
	var world = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(world)
	world.cycle.is_paused = true
	world.cycle.current_day = 8
	world.cycle.time_in_day = 0.3
	world.cycle.advance(0.0)
	world.squad_ai.enabled = true
	world.enter_play()
	world.play.character.global_position = Vector3(32, 0.2, 40)
	for i in 4:
		world.spawner.spawn_for_day(8)
	world.spawner.start_sweep(8, "west")
	await _frames(120)  # let everything settle
	print("enemies alive: ", world.spawner.enemies.filter(func(e): return e.hp > 0.0).size(), "  nodes: ", Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	# Each system is compared with "all on" measured just before and after it (the scene calms down over time)
	var tests := {
		"enemy AI": [func(): for e in world.spawner.enemies: e.ai_enabled = false, func(): for e in world.spawner.enemies: e.ai_enabled = true],
		"squad AI": [func(): world.squad_ai.enabled = false, func(): world.squad_ai.enabled = true],
		"mini map": [func(): world.mini_map.set_process(false), func(): world.mini_map.set_process(true)],
		"game_world _process": [func(): world.set_process(false), func(): world.set_process(true)],
		"humanoid _process": [func(): for h in world.find_children("*", "Humanoid", true, false): h.set_process(false),
			func(): for h in world.find_children("*", "Humanoid", true, false): h.set_process(true)],
		"enemy physics (all)": [func(): for e in world.spawner.enemies: e.set_physics_process(false), func(): for e in world.spawner.enemies: e.set_physics_process(true)],
	}
	var base := await _measure("all on")
	for name in tests:
		tests[name][0].call()
		var off := await _measure(name + " OFF")
		tests[name][1].call()
		var after := await _measure("all on")
		print("   -> %s costs about %.2f ms/frame (all on %.2f / %.2f)" % [name, (base + after) / 2.0 - off, base, after])
		base = after
	get_tree().quit()
