extends Node
# Prints draw calls / primitives / fps for 4 views. Windowed run: godot --path . res://tests/render_probe.tscn
func _ready():
	var world = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(world)
	world.cycle.is_paused = true
	world.cycle.restore(1, 0.8)
	for view in ["command", "play-tunnel", "play-surface", "command-again"]:
		if view == "play-tunnel":
			world.enter_play()
		elif view == "command-again":
			world.play.character.global_position = world.world_grid.cell_to_world(Vector3i(16, 1, 16)) - Vector3(0, 0.9, 0)
			await get_tree().physics_frame
			world.exit_play()
		elif view == "play-surface":
			world.play.character.global_position = Vector3(58, 0.2, 30)
			world.play._yaw = -PI / 2
		for i in 90:
			await get_tree().process_frame
		var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		var objs := Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		print("RENDER %s: draw calls %d, objects %d, primitives %d, fps %d" % [view, draws, objs, prims, Engine.get_frames_per_second()])
	get_tree().quit()
