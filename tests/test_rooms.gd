extends Node
# Run: godot --headless --path . --quit-after 600 res://tests/test_rooms.tscn   (prints PASS)

var _failures: int = 0

func _check(ok: bool, msg: String):
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)

func _ready():
	var world = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(world)
	var rooms: RoomManager = world.rooms
	var g: WorldGrid = world.world_grid
	var K := Constants.RoomType.KITCHEN
	var S := Constants.RoomType.STORAGE
	var cx := Constants.GRID_WIDTH / 2
	var cz := Constants.GRID_LENGTH / 2
	var chamber := Vector3i(cx - 1, 1, cz - 1)  # starting 3×3 chamber origin

	# Starting resources: storage affordable, kitchen not (needs 30 clay, start with 20)
	_check(GameManager.resources["wood"] == 80 and GameManager.resources["clay"] == 20, "starting resources")
	_check(not rooms.can_place(chamber, K), "kitchen unaffordable at start")
	_check(rooms.can_place(chamber, S), "storage placeable in the dug starting chamber")
	_check(not rooms.can_place(Vector3i(2, 1, 2), S), "cannot place room in undug area")

	# Ghost preview centres on the tapped cell
	rooms.begin_placement(S)
	_check(rooms.preview_at(Vector3i(cx, 1, cz)), "preview valid at chamber centre")
	_check(rooms.ghost_origin == chamber, "ghost origin = tapped cell - 1")
	_check(rooms.confirm_placement(), "confirm builds the room")
	_check(not rooms.is_placing(), "placement mode ends after confirm")
	_check(GameManager.resources["wood"] == 50, "storage cost 30 wood was spent")
	_check(rooms.get_room_count() == 1, "room visual spawned")
	_check(g.get_cell(Vector3i(cx, 1, cz)).room_type == S, "grid cells marked as storage")
	_check(not rooms.can_place(chamber, S), "rooms cannot overlap")

	# Digging clay yields clay → kitchen becomes affordable
	var clay_before: int = GameManager.resources["clay"]
	EventBus.cell_dug.emit(Vector3i(0, 1, 0), Constants.SoilType.CLAY)
	_check(GameManager.resources["clay"] == clay_before + 2, "digging clay yields 2 clay")
	GameManager.add("clay", 10)

	# Kitchen in a freshly dug 3×3 area on layer 2
	for x in range(4, 7):
		for z in range(4, 7):
			g.dig_cell(Vector3i(x, 2, z))
	_check(rooms.place(Vector3i(4, 2, 4), K), "kitchen placed in dug 3×3 once affordable")

	# Surface layer is not allowed
	for x in range(20, 23):
		for z in range(20, 23):
			g.dig_cell(Vector3i(x, 0, z))
	_check(not rooms.can_place(Vector3i(20, 0, 20), S), "no rooms on the surface layer")

	# Cutaway: rooms below the viewed layer stay visible, above are hidden
	world.set_view_layer(2)
	_check(rooms._room_visuals[0].visible == false and rooms._room_visuals[1].visible, "room visibility follows cutaway")

	print("rooms tests: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)
