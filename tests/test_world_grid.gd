extends Node
# Run: godot --headless --path . --quit-after 600 res://tests/test_world_grid.tscn
# Prints PASS and exits 0; --quit-after stops it if a script error prevents quit().

var _failures: int = 0

func _check(ok: bool, msg: String):
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)

func _ready():
	var g := WorldGrid.new()
	g.generate(42)

	# Same seed → identical soil (save/load relies on this)
	var g2 := WorldGrid.new()
	g2.generate(42)
	var same := true
	for i in g.cells.size():
		same = same and g.cells[i].soil_type == g2.cells[i].soil_type
	_check(same, "same seed should generate the same grid")
	g2.free()

	var entrance := Vector3i(5, 0, 5)
	var below := Vector3i(5, 1, 5)
	_check(g.get_cell(entrance).soil_type == Constants.SoilType.SURFACE, "layer 0 is surface")
	_check(g.get_dig_time(entrance) > 0, "surface must be diggable")
	_check(g.get_dig_time(Vector3i(-1, 0, 0)) < 0, "out of bounds is not diggable")
	_check(g.find_path(entrance, below).is_empty(), "no path before digging")

	var dug: Array = []
	EventBus.cell_dug.connect(func(pos, soil): dug.append([pos, soil]))
	var below_soil: int = g.get_cell(below).soil_type
	_check(g.dig_cell(entrance), "dig surface")
	_check(g.get_cell(entrance).is_entrance, "dug surface becomes an entrance")
	_check(g.dig_cell(below), "dig cell below surface")
	_check(not g.dig_cell(below), "digging the same cell twice must fail")
	var path := g.find_path(entrance, below)
	_check(path.size() == 2 and path[0] == entrance and path[1] == below, "path entrance → below after digging")
	_check(dug.size() == 2 and dug[1][1] == below_soil, "cell_dug must carry the ORIGINAL soil type")

	# Disconnected dug cell is not reachable
	var far := Vector3i(20, 0, 20)
	g.dig_cell(far)
	_check(g.find_path(entrance, far).is_empty(), "unconnected tunnels have no path")

	# Soft earth gets a collapse timer
	for x in g.width:
		var p := Vector3i(x, 1, 10)
		if g.get_cell(p).soil_type == Constants.SoilType.SOFT:
			g.dig_cell(p)
			_check(g.get_cell(p).reinforcement_days == 5, "soft earth must get a 5-day collapse timer")
			break

	# Room needs a fully dug 3×3 footprint on one layer
	var origin := Vector3i(10, 1, 20)
	_check(not g.can_build_room(origin, Constants.RoomType.KITCHEN), "cannot build room in undug area")
	for x in range(10, 13):
		for z in range(20, 23):
			g.dig_cell(Vector3i(x, 1, z))
	_check(g.build_room(origin, Constants.RoomType.KITCHEN), "build kitchen in dug 3×3")
	_check(not g.can_build_room(origin, Constants.RoomType.STORAGE), "rooms cannot overlap")

	_check(g.cell_to_world(Vector3i(0, 0, 0)) == Vector3(1, -1, 1), "cell centre in world space")

	g.free()
	print("world_grid tests: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)
