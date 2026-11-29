extends Node
# Run: godot --headless --path . --quit-after 3000 res://tests/test_play.tscn   (prints PASS)
# Uses real physics frames (move_and_slide against the soil GridMaps), so it takes a few seconds.

var _failures: int = 0

func _check(ok: bool, msg: String):
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)

# Drive movement like a thumb on the joystick. With the camera yaw at 0, stick (x, y) = world (x, 0, y).
func _stick(play: PlayController, v: Vector2):
	play._yaw = 0.0
	play._joy_vector = v

func _frames(n: int):
	for i in n:
		await get_tree().physics_frame

func _ready():
	var world = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(world)
	var play: PlayController = world.play
	var g: WorldGrid = world.world_grid
	var cycle: DayNightCycle = world.cycle
	cycle.is_paused = true
	cycle.time_in_day = 0.3  # daytime: Play mode is allowed too
	cycle.advance(0.0)
	_check(not cycle.is_night and not world.play_button.disabled, "Vào vai enabled in daytime")
	cycle.time_in_day = 0.75  # midnight
	cycle.advance(0.0)
	await _frames(2)

	var cx := Constants.GRID_WIDTH / 2
	var cz := Constants.GRID_LENGTH / 2
	_check(not world.play_button.disabled, "Vào vai enabled at night")
	_check(world.enter_play(), "enter play mode")
	var c: GameCharacter = play.character
	_check(c.stats.display_name == "Hai Lúa", "stealthiest idle character (Hai Lúa) is picked")
	_check(play.camera.current, "play camera is current")
	_check(not world.build_button.visible and world.play_hud.visible, "command UI hidden, play HUD shown")
	_check(not c.is_idle(), "played character takes no squad commands")

	# Stands on the chamber floor (layer 1 floor = world y −4)
	await _frames(30)
	_check(c.is_on_floor() and absf(c.global_position.y + 4.0) < 0.1, "stands on tunnel floor (y=%.2f)" % c.global_position.y)

	# Soil walls block: walking west for 3 s stays inside the chamber (x ≥ (cx−1)·2)
	_stick(play, Vector2(-1, 0))
	await _frames(180)
	_stick(play, Vector2.ZERO)
	await get_tree().process_frame  # noise is recomputed in _process
	await get_tree().process_frame
	_check(c.global_position.x > (cx - 1) * Constants.CELL_SIZE, "wall stops the character (x=%.2f)" % c.global_position.x)
	_check(play.noise_level == 0.0, "standing still is silent")

	# Walk back under the entrance, climb out, step east onto the grass
	c.global_position = g.cell_to_world(Vector3i(cx, 1, cz)) - Vector3(0, 0.9, 0)
	await _frames(10)
	_check(c.can_climb(), "can climb under the entrance shaft")
	play.climb_button_held = true
	await _frames(120)
	_check(c.global_position.y > 0.0, "climbed up to the surface (y=%.2f)" % c.global_position.y)
	_stick(play, Vector2(1, 0))
	await _frames(60)
	play.climb_button_held = false
	await _frames(60)
	_stick(play, Vector2.ZERO)
	await _frames(10)
	_check(c.is_on_surface() and c.is_on_floor(), "standing on the grass (y=%.2f)" % c.global_position.y)
	_check(cycle.underground_blend == 0.0, "sky light back on the surface")
	_check(world.exit_button.disabled, "can't return to command mode from the surface")
	_check(not play.detach(), "detach refused on the surface")

	# Noise + exposure on the surface
	_stick(play, Vector2(0, 1))
	await _frames(5)
	_check(play.noise_level >= PlayController.NOISE_WALK + PlayController.NOISE_LAMP_ON_SURFACE, "walking with the lamp is loud")
	world.crouch_button.button_pressed = true
	play.set_lamp(false)
	await _frames(5)
	_check(play.noise_level == PlayController.NOISE_CROUCH, "crouching without the lamp is quiet")
	world.crouch_button.button_pressed = false
	_stick(play, Vector2.ZERO)

	# Loot: put a spot next to the player and collect it
	var food_before: float = world.survival.stats[Constants.Stat.FOOD]
	world.loot._spawn(c.global_position + Vector3(0.8, 0, 0), "food")
	world._process(0.0)
	_check(not world.loot_button.disabled, "Nhặt enabled next to loot")
	world._on_loot()
	_check(world.survival.stats[Constants.Stat.FOOD] > food_before, "loot adds food")

	# Back into the hole: walk over the entrance and fall in, then return to command mode
	c.global_position = Vector3((cx + 0.5) * Constants.CELL_SIZE, 0.5, (cz + 0.5) * Constants.CELL_SIZE)
	await _frames(90)
	_check(c.global_position.y < -1.0, "fell back down the entrance (y=%.2f)" % c.global_position.y)
	world._process(0.0)
	_check(not world.exit_button.disabled, "can return to command mode underground")
	_check(world.exit_play(), "exit play mode")
	_check(c.is_idle() and g.is_walkable(c.cell), "character snapped to a dug cell and is idle")
	_check(world.command_camera.camera.current, "command camera is current again")
	_check(world.build_button.visible and not world.play_hud.visible, "command UI back")

	print("play tests: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)
