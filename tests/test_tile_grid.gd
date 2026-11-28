extends Node
# Run: godot --headless res://tests/test_tile_grid.tscn   (exit code 0 = all pass)

var _failures: int = 0

func _check(ok: bool, msg: String):
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)

func _ready():
	var s := Constants.SURFACE_Y
	var g := TileGrid.new()
	g.generate(42)

	# Same seed → identical soil (save/load relies on this)
	var g2 := TileGrid.new()
	g2.generate(42)
	var same := true
	for x in g.width:
		for y in g.height:
			same = same and g.grid[x][y].soil_type == g2.grid[x][y].soil_type
	_check(same, "same seed should generate the same grid")
	g2.free()

	# Sky is not diggable, surface is
	_check(g.get_dig_time(Vector2i(0, 0)) < 0, "sky must not be diggable")
	_check(g.get_dig_time(Vector2i(5, s)) > 0, "surface must be diggable")

	# Path from the surface walkway down into the ground only exists after digging
	var start := Vector2i(0, s - 1)
	var goal := Vector2i(5, s + 1)
	_check(g.find_path(start, goal).is_empty(), "no path before digging")

	var dug: Array = []
	EventBus.tile_dug.connect(func(pos, soil): dug.append([pos, soil]))
	var below_soil: int = g.get_tile(goal).soil_type
	_check(g.dig_tile(Vector2i(5, s)), "dig surface")
	_check(g.get_tile(Vector2i(5, s)).is_entrance, "dug surface becomes an entrance")
	_check(g.dig_tile(goal), "dig tile below surface")
	_check(not g.dig_tile(goal), "digging the same tile twice must fail")
	_check(not g.find_path(start, goal).is_empty(), "path exists after digging")
	_check(dug.size() == 2 and dug[1][1] == below_soil, "tile_dug must carry the ORIGINAL soil type")
	_check(g.get_tile(goal).soil_type == Constants.SoilType.TUNNEL, "dug tile becomes TUNNEL")

	# Soft earth gets a collapse timer
	for x in g.width:
		var p := Vector2i(x, s + 2)
		if g.get_tile(p).soil_type == Constants.SoilType.SOFT:
			g.dig_tile(p)
			_check(g.get_tile(p).reinforcement_days == 5, "soft earth must get a 5-day collapse timer")
			break

	g.free()
	print("tile_grid tests: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)
