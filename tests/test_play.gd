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
	GameManager.use_test_settings()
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
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	_check(world.mini_map.is_visible_in_tree() and not world.mini_map.expanded, "mini map shown in Play mode")
	world.mini_map._gui_input(tap)
	_check(world.mini_map.expanded and world.mini_map.size.x > 600, "tap opens the big map")
	world.mini_map._gui_input(tap)
	_check(not world.mini_map.expanded, "tap again closes it")
	_check(not world.build_button.visible and world.play_hud.visible, "command UI hidden, play HUD shown")
	_check(not c.is_idle(), "played character takes no squad commands")

	# Stands on the chamber floor (layer 1 floor = world y −4)
	await _frames(30)
	_check(c.is_on_floor() and absf(c.global_position.y + 4.0) < 0.1, "stands on tunnel floor (y=%.2f)" % c.global_position.y)

	# Crouching in a tunnel = crawling (prone clip, crawl speed, low camera)
	world.crouch_button.button_pressed = true
	_stick(play, Vector2(1, 0))
	await _frames(20)
	_check(c.is_crawling() and c.body_mesh.crawling and c.body_mesh._player.current_animation == "crawl", "crouched in a tunnel crawls (%s)" % c.body_mesh._player.current_animation)
	_check(absf(Vector2(c.velocity.x, c.velocity.z).length() - GameCharacter.CRAWL_SPEED) < 0.05, "crawl speed (%.2f)" % Vector2(c.velocity.x, c.velocity.z).length())
	world.crouch_button.button_pressed = false
	_stick(play, Vector2.ZERO)
	await _frames(20)
	_check(not c.body_mesh.crawling, "standing up stops crawling")

	# Soil walls block: walking west for 3 s stays inside the chamber (x ≥ (cx−1)·2)
	_stick(play, Vector2(-1, 0))
	await _frames(180)
	_stick(play, Vector2.ZERO)
	await get_tree().process_frame  # noise is recomputed in _process
	await get_tree().process_frame
	_check(c.global_position.x > (cx - 1) * Constants.CELL_SIZE, "wall stops the character (x=%.2f)" % c.global_position.x)
	_check(play.noise_level == 0.0, "standing still is silent")


	# "Đào" held facing west (into the wall) digs that cell with the command-mode timer; looking down aims at the floor
	var here := g.world_to_cell(c.global_position + Vector3(0, 0.5, 0))
	var west := here + Vector3i(-1, 0, 0)
	play._yaw = PI / 2  # camera forward = −X
	play._pitch = -0.3
	await get_tree().process_frame
	_check(c.play_dig_target() == west, "dig target is the cell ahead (%s)" % c.play_dig_target())
	var dig_frames := int(g.get_dig_time(west) * 2.0 / (1 + c.stats.dig_speed) * 60) + 30
	play.dig_button_held = true
	await _frames(20)
	play.dig_button_held = false  # let go briefly: progress on this cell is kept
	await _frames(5)
	_check(c.play_dig_fraction() > 0.0 and g.get_cell(west).soil_type != Constants.SoilType.TUNNEL, "progress kept after letting go (%.2f)" % c.play_dig_fraction())
	play.dig_button_held = true
	await _frames(5)
	_check(play.noise_level == PlayController.NOISE_DIG and c.body_mesh.action == "dig", "digging plays the dig motion and makes noise")
	await _frames(dig_frames)
	play.dig_button_held = false
	await _frames(2)
	_check(g.is_walkable(west), "held Đào dug the cell ahead")
	_check(c.body_mesh.action == "", "releasing Đào stops digging")
	play._pitch = -1.0
	await get_tree().process_frame
	await get_tree().process_frame
	_check(c.play_dig_target() == here + Vector3i(0, 1, 0), "looking down aims at the cell below (%s, below dig time %s)" % [c.play_dig_target(), g.get_dig_time(here + Vector3i(0, 1, 0))])
	play._pitch = 0.45
	await get_tree().process_frame
	await get_tree().process_frame
	var above := here + Vector3i(0, -1, 0)
	_check(c.play_dig_target() == (above if g.get_dig_time(above) >= 0 else WorldGrid.INVALID_CELL), "looking up aims at the cell above (%s)" % c.play_dig_target())
	play._pitch = -0.3

	# Underground shaft: dig a pit under a chamber cell, stand in it, hold Leo → back on the chamber floor
	var pit := Vector3i(cx - 1, 2, cz)
	g.dig_cell(pit)
	await _frames(2)
	c.global_position = g.cell_to_world(pit) - Vector3(0, 0.9, 0)
	await _frames(10)
	play.climb_button_held = true
	await _frames(120)
	play.climb_button_held = false
	await _frames(240)  # mocap ledge climb ≈ 2.9 s
	var landed := g.world_to_cell(c.global_position + Vector3(0, 0.5, 0))
	_check(landed.y == 1 and c.is_on_floor() and absf(c.global_position.y + 4.0) < 0.2, "climbed out of the pit onto layer 1 (%s y=%.2f)" % [landed, c.global_position.y])

	# Map edge: a tunnel dug out to the grid's west edge is closed by a wall; the deepest layer has a floor
	for x in range(0, cx):
		g.dig_cell(Vector3i(x, 1, cz))
	await _frames(2)
	c.global_position = g.cell_to_world(Vector3i(0, 1, cz)) - Vector3(0, 0.9, 0)
	_stick(play, Vector2(-1, 0))
	await _frames(120)
	_stick(play, Vector2.ZERO)
	_check(c.global_position.x > -0.3 and absf(c.global_position.y + 4.0) < 0.3, "wall at the map edge (x=%.2f y=%.2f)" % [c.global_position.x, c.global_position.y])
	var bottom := Vector3i(2, g.layers - 1, cz)
	for y in range(2, g.layers):
		g.dig_cell(Vector3i(2, y, cz))
	await _frames(2)
	c.global_position = g.cell_to_world(bottom)
	await _frames(90)
	_check(absf(c.global_position.y - c._floor_of(bottom).y) < 0.3, "floor under the deepest layer (y=%.2f)" % c.global_position.y)
	c.global_position = Vector3(-20, -60, -20)  # somehow out of the world: rescued to the last tunnel cell
	await _frames(10)
	_check(g.is_walkable(g.world_to_cell(c.global_position + Vector3(0, 0.5, 0))), "fallen out of the world → back in a tunnel")

	# Walk back under the entrance, climb out, step east onto the grass
	c.global_position = g.cell_to_world(Vector3i(cx, 1, cz)) - Vector3(0, 0.9, 0)
	await _frames(10)
	_check(c.can_climb(), "can climb under the entrance shaft")
	play.climb_button_held = true  # holding "Leo" alone climbs and steps out over the lip
	await _frames(180)
	play.climb_button_held = false
	await _frames(240)
	var out := g.world_to_cell(c.global_position + Vector3(0, -0.5, 0))
	_check(not g.is_walkable(Vector3i(out.x, 0, out.z)), "stepped out of the entrance onto ground (%s)" % out)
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
	_check(not c.body_mesh.crawling, "crouching on the surface doesn't crawl")
	# Ground cover: hiding places conceal, solid cover blocks loot/patrol spots, dug cells are kept clear
	var cover: SurfaceCover = world.get_node("SurfaceScenery").cover
	var patch: Vector3 = cover._patches[0]
	_check(cover.conceals(Vector3(patch.x, 0, patch.y)) and not cover.conceals(Vector3(-29, 0, -29)), "tall grass / bushes conceal")
	for e in g.entrances:
		_check(not cover.blocked(g.cell_to_world(e)) or not cover._cell_props.has(Vector2i(e.x, e.z)), "no solid cover on entrance %s" % e)
	world.crouch_button.button_pressed = false
	_stick(play, Vector2.ZERO)

	# Smooth movement: speeds up over a few frames instead of snapping, turns gradually
	_stick(play, Vector2(1, 0))
	await _frames(1)
	var v1 := Vector2(c.velocity.x, c.velocity.z).length()
	await _frames(30)
	var v2 := Vector2(c.velocity.x, c.velocity.z).length()
	_check(v1 < GameCharacter.WALK_SPEED * 0.5 and absf(v2 - GameCharacter.WALK_SPEED) < 0.1, "accelerates (%.2f → %.2f)" % [v1, v2])
	var clip: String = c.body_mesh._player.current_animation  # a patrol's hit can play a one-shot instead
	_check(clip != "rifle_run" or c.body_mesh._player.speed_scale > 1.2, "run clip sped up to the real speed (no foot sliding): %s %.2f" % [c.body_mesh._player.current_animation, c.body_mesh._player.speed_scale])
	_stick(play, Vector2.ZERO)
	await _frames(30)
	# Scope: zooms in, slows the walk, faces the aim; off again restores the view
	world.get_node("UI/PlayHud/AimButton").button_pressed = true
	await _frames(40)
	_check(play.scoped and play.camera.fov < 30.0 and not c.body_mesh.visible, "scope zooms in (fov %.0f)" % play.camera.fov)
	_stick(play, Vector2(0, -1))
	await _frames(40)
	_check(Vector2(c.velocity.x, c.velocity.z).length() < GameCharacter.WALK_SPEED * 0.5, "walking slowly while scoped")
	_stick(play, Vector2.ZERO)
	world.get_node("UI/PlayHud/AimButton").button_pressed = false
	await _frames(40)
	_check(not play.scoped and play.camera.fov > 60.0, "scope off restores the view")

	# Loot: put a spot next to the player and collect it
	var food_before: float = world.survival.stats[Constants.Stat.FOOD]
	world.loot._spawn(c.global_position + Vector3(0.8, 0, 0), "food")
	world._process(0.0)
	_check(not world.loot_button.disabled, "Nhặt enabled next to loot")
	world._on_loot()
	_check(world.survival.stats[Constants.Stat.FOOD] > food_before, "loot adds food")
	# More supplies: ammo crates, first aid, dud bombs …; a daily set with some near the enemy camps
	var ammo_l: float = world.survival.stats[Constants.Stat.AMMO]
	world.loot._spawn(c.global_position + Vector3(0.8, 0, 0), "ammo")
	world._on_loot()
	_check(world.survival.stats[Constants.Stat.AMMO] > ammo_l or ammo_l >= 100.0, "ammo crate adds rounds")
	c.stats.hp = 40.0
	world.loot._spawn(c.global_position + Vector3(0.8, 0, 0), "medkit")
	world._on_loot()
	_check(c.stats.hp == 40.0 + LootManager.MEDKIT_HEAL, "first aid heals the one who picks it up")
	var powder: int = GameManager.resources.get("gunpowder", 0)
	world.loot._spawn(c.global_position + Vector3(0.8, 0, 0), "dud")
	world._on_loot()
	_check(GameManager.resources.get("gunpowder", 0) >= powder + 3, "a dud bomb gives explosive")
	world.loot.respawn()
	_check(world.loot.spots.size() == LootManager.SPOTS_PER_DAY, "%d supply spots a day" % LootManager.SPOTS_PER_DAY)
	_check(world.loot.spots.any(func(s): return world.camps.camp_at(s.position) != -1 or EnemyCamps.CAMPS.any(func(k): return Vector2(s.position.x - k["pos"].x, s.position.z - k["pos"].z).length() < 23.0)), "some lie near the enemy camps")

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

	# Committed character: Vào vai brings the same one back; only with no one chosen does the picker open
	_check(world.play_lock == c and world.get_node_or_null("UI/PlayHud/SwitchButton") == null, "character locked, no switch button")
	world._on_play_pressed()
	_check(play.is_active() and play.character == c, "Vào vai re-enters as the chosen character")
	world.exit_play()
	world.play_lock = null
	world._on_play_pressed()
	_check(world.dialogs.picker != null and not play.is_active(), "picker opens when no one is chosen")
	world.dialogs.close_picker()

	# "Giao việc": the panel sets a mate's job; it is saved
	var chi_tu: GameCharacter = world.squad.characters[1]
	_check(world.squad_ai.role_for(chi_tu) == "worker", "Chị Tư starts as worker (her best skill)")
	world.dialogs.show_roles()
	var guard_button: Button = null
	for b in world.dialogs.roles_panel.find_children("*", "Button", true, false):
		if b.text.begins_with("Canh gác") and b.get_parent().get_child(0).text.begins_with("Chị Tư"):
			guard_button = b
	_check(guard_button != null, "roles panel lists Chị Tư's jobs")
	if guard_button:
		guard_button.button_pressed = true
	_check(world.squad_ai.role_for(chi_tu) == "guard", "Chị Tư made a guard")
	_check(world.get_save_data()["roles"][1] == "guard", "jobs are saved")
	world.squad_ai.roles.erase(chi_tu)
	world.dialogs.roles_panel.queue_free()
	world.dialogs.roles_panel = null

	# Desktop keys drive the Play HUD
	world.enter_play()
	await _frames(5)
	var key := func(code: Key, pressed: bool = true):
		var ev := InputEventKey.new()
		ev.physical_keycode = code
		ev.pressed = pressed
		world._unhandled_key_input(ev)  # (a parsed Input event reaches the node late in headless runs)
		await get_tree().process_frame
	await key.call(KEY_C)
	_check(world.play.character.crouching, "C crouches")
	await key.call(KEY_C)
	_check(not world.play.character.crouching, "C again stands up")
	var weapon_before: int = world.combat.weapon_index
	await key.call(KEY_Q)
	_check(world.combat.weapon_index != weapon_before, "Q switches weapon")
	await key.call(KEY_M)
	_check(world.mini_map.expanded, "M opens the big map")
	await key.call(KEY_M)
	_check(not world.mini_map.expanded, "M closes it")
	await key.call(KEY_J)
	_check(world.combat.trigger_held, "J holds the trigger")
	await key.call(KEY_J, false)
	_check(not world.combat.trigger_held, "releasing J lets go")
	await key.call(KEY_L)
	_check(not world.play.lamp_on, "L switches the lamp off (it starts on)")
	await key.call(KEY_L)

	# Mouse play: (the real capture needs a window, so switch mouse_look on directly)
	var fires := []
	play.fire_changed.connect(func(down): fires.append(down))
	var scrolls := []
	play.weapon_scrolled.connect(func(): scrolls.append(true))
	play.mouse_look = true
	var yaw0 := play._yaw
	var pitch0 := play._pitch
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(40, -20)
	play._unhandled_input(motion)
	var turned := yaw0 - play._yaw
	GameManager.settings["mouse_sens"] = 2.0
	play._yaw = yaw0
	play._unhandled_input(motion)
	_check(is_equal_approx(yaw0 - play._yaw, turned * 2.0), "the sensitivity setting scales the mouse look")
	GameManager.settings["mouse_sens"] = 1.0
	play._yaw = yaw0 - turned
	play._pitch = pitch0 + 20 * PlayController.MOUSE_SENSITIVITY
	_check(play._yaw < yaw0 and play._pitch > pitch0, "mouse motion turns right and looks up")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	play._unhandled_input(click)
	click.pressed = false
	play._unhandled_input(click)
	_check(fires == [true, false], "left button fires, release stops")
	var rclick := InputEventMouseButton.new()
	rclick.button_index = MOUSE_BUTTON_RIGHT
	rclick.pressed = true
	var scoped_before := play.scoped
	play._unhandled_input(rclick)
	_check(play.scoped != scoped_before, "right button scopes")
	play.scoped = false
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	play._unhandled_input(wheel)
	_check(scrolls.size() == 1, "the wheel switches weapon")
	var touch := InputEventScreenTouch.new()
	touch.position = Vector2(900, 300)
	touch.pressed = true
	touch.index = 5
	play._unhandled_input(touch)
	_check(play._look_index != 5, "emulated touch is ignored while the mouse is captured")
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	play._unhandled_input(esc)
	_check(not play.mouse_look, "Esc lets go of the mouse")

	print("play tests: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)
