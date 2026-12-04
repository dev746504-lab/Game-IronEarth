extends Node
# Renders the game world with a dug tunnel and the cutaway on a given layer, for screenshot checks:
#   godot --path . --write-movie out.png --fixed-fps 30 --quit-after 10 res://tests/visual_check.tscn -- 2

func _ready():
	if "--safe" in OS.get_cmdline_user_args(): SafeArea.forced = Vector4(79, 0, 79, 35)  # iPhone 14 Plus landscape
	for arg in OS.get_cmdline_user_args():  # zone=<id>: render another battle zone
		if arg.begins_with("zone="):
			GameManager.zone_id = arg.substr(5)
	var world = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(world)
	var g: WorldGrid = world.world_grid
	# Entrance shaft down to layer 2, then an L-shaped tunnel and a 3×3 room
	for y in range(0, 3):
		g.dig_cell(Vector3i(16, y, 16))
	for x in range(16, 24):
		g.dig_cell(Vector3i(x, 2, 16))
	for z in range(16, 22):
		g.dig_cell(Vector3i(23, 2, z))
	for x in range(12, 15):
		for z in range(12, 15):
			g.dig_cell(Vector3i(x, 2, z))
	g.dig_cell(Vector3i(15, 2, 13))
	g.dig_cell(Vector3i(15, 2, 16))
	g.dig_cell(Vector3i(15, 2, 15))
	g.dig_cell(Vector3i(15, 2, 14))
	var args := OS.get_cmdline_user_args()
	world.set_view_layer(int(args[0]) if args.size() > 0 else 0)
	# Optional 2nd arg "rooms": a built storage room and a red (invalid) placement ghost
	if args.size() > 1 and args[1] == "rooms":
		var cx := Constants.GRID_WIDTH / 2
		var cz := Constants.GRID_LENGTH / 2
		world.rooms.place(Vector3i(cx - 1, 1, cz - 1), Constants.RoomType.STORAGE)
		world._on_room_chosen(Constants.RoomType.SLEEPING)
		world._on_cell_tapped(Vector3i(cx + 3, 1, cz))
	# Optional 3rd arg: time of day 0–1 (0.25 = noon, 0.75 = midnight), frozen
	if args.size() > 2:
		world.cycle.is_paused = true
		world.cycle.time_in_day = float(args[2])
		world.cycle.advance(0.0)
	# 2nd arg "play-under" / "play-surface" / "play-crawl": Play mode in the chamber, or at the east edge looking at the paddy
	if args.size() > 1 and args[1].begins_with("play"):
		world.enter_play()
		var c: GameCharacter = world.play.character
		if args[1] == "play-field":  # open ground; args after the time: x z yaw
			c.global_position = Vector3(float(args[3]) if args.size() > 3 else 4.0, 0.2, float(args[4]) if args.size() > 4 else 60.0)
			world.play._yaw = float(args[5]) if args.size() > 5 else PI * 0.25
			world.play._pitch = float(args[6]) if args.size() > 6 else -0.1
		elif args[1] == "play-surface":
			c.global_position = Vector3(58, 0.2, 30)
			world.play._yaw = -PI / 2  # look east
			world.play._pitch = -0.15
		else:
			world.play._yaw = PI * 0.75
		if "--scope" in args:
			world.play.scoped = true
		if "--sweep" in args:
			world.spawner.start_sweep(2, "west")
		for gun_flag in [["--ak", Constants.WeaponType.AK], ["--mosin", Constants.WeaponType.MOSIN]]:
			if gun_flag[0] in args:
				world.combat.gun = gun_flag[1]
		if "--bigmap" in args:
			world.mini_map.expanded = true
			world.mini_map._layout()
		if args[1] == "play-crawl":  # crawling through the chamber
			world.crouch_button.button_pressed = true
			c.move_dir = Vector3(-1, 0, -1).normalized()
	# 2nd arg "picker": the Vào vai character choice
	if args.size() > 1 and args[1] == "picker":
		world._on_play_pressed()
	if "--roles" in args:
		world.dialogs.show_roles()
	if "--nohud" in args:  # clean frame (menu background)
		for layer in world.find_children("*", "CanvasLayer", true, false):
			layer.visible = false
	if "--tank" in args and world.play.is_active():  # a tank and a sniper ahead of the player
		var ahead := Vector3(-sin(world.play._yaw), 0, -cos(world.play._yaw))
		for e in world.spawner.enemies.duplicate():
			e.queue_free()
		var t: Enemy = world.spawner.spawn(Constants.EnemyType.TANK, world.play.character.global_position + ahead * 14.0 + Vector3(0, 0.1, 0))
		t.ai_enabled = false
		t.rotation.y = atan2(-ahead.x, -ahead.z)
		var sn: Enemy = world.spawner.spawn(Constants.EnemyType.SNIPER, world.play.character.global_position + ahead * 9.0 + Vector3(4, 0.1, 0))
		sn.ai_enabled = false
		sn.rotation.y = atan2(-ahead.x, -ahead.z)
	if "--rain" in args:
		world.weather._day = 1
		world.weather.set_raining(true)
	if "--tutorial" in args:
		var tut := Tutorial.new()
		tut.world = world
		world.get_node("UI").add_child(tut)
	if "--settings" in args:
		world.settings_menu.open()
	# 2nd arg "play-combat": surface view east with three soldiers ahead, a punji trap and an explosion
	if args.size() > 1 and args[1] == "play-combat":
		world.enter_play()
		var p: GameCharacter = world.play.character
		p.global_position = Vector3(58, 0.2, 30)
		world.play._yaw = -PI / 2
		world.play._pitch = -0.12
		for e in world.spawner.enemies.duplicate():
			e.queue_free()
		for i in 3:
			var e: Enemy = world.spawner.spawn(Constants.EnemyType.INFANTRY, Vector3(68 + i * 4, 0.1, 26 + i * 4))
			e.ai_enabled = false
			e.rotation.y = -PI / 2
		world.traps._spawn(Constants.TrapType.PUNJI, Vector3(61, 0, 30))
		Effects.explosion(world, Vector3(78, 0, 36))
	# 2nd arg "gameover": two fallen, then the lose screen
	if args.size() > 1 and args[1] == "gameover":
		world.squad.characters[0].take_damage(1000.0, "Trúng đạn")
		world.squad.characters[1].take_damage(1000.0, "Bom")
		world.squad.characters[2].take_damage(1000.0, "Chết khát")
	# 2nd arg "pause": the pause menu over the game
	if args.size() > 1 and args[1] == "pause":
		world.pause_menu.open()
