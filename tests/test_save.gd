extends Node
# Run: godot --headless --path . --quit-after 1200 res://tests/test_save.tscn   (prints PASS)
# Uses its own save file so the player's real save is never touched.

const TEST_SAVE := "user://test_save.json"
const WORLD := "res://scenes/game/game_world.tscn"

var _failures: int = 0

func _check(ok: bool, msg: String):
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)

func _frames(n: int):
	for i in n:
		await get_tree().process_frame

func _ready():
	GameManager.use_test_settings()
	process_mode = Node.PROCESS_MODE_ALWAYS
	SaveManager.save_path = TEST_SAVE
	SaveManager.delete_save()
	SaveManager.enabled = true
	_check(not SaveManager.has_save(), "no save at start")

	# --- World A: change a bit of everything, then save ---
	var a = load(WORLD).instantiate()
	add_child(a)
	await _frames(2)
	a.cycle.is_paused = true
	var g: WorldGrid = a.world_grid
	var cx := Constants.GRID_WIDTH / 2
	var cz := Constants.GRID_LENGTH / 2
	for x in range(cx + 2, cx + 5):
		g.dig_cell(Vector3i(x, 1, cz))
	var new_entrance := Vector3i(cx + 4, 0, cz)
	g.dig_cell(new_entrance)
	GameManager.add("wood", 100)
	_check(a.rooms.place(Vector3i(cx - 1, 1, cz - 1), Constants.RoomType.STORAGE), "storage built")
	var squad: SquadManager = a.squad
	squad.characters[1].take_damage(30.0, "Bom")
	squad.characters[0].take_damage(1000.0, "Trúng đạn")  # leader falls → Hai Lúa leads
	squad.characters[2].cell = Vector3i(cx + 3, 1, cz)
	a.survival.modify(Constants.Stat.FOOD, -33.0)
	a.survival.modify(Constants.Stat.EXPOSURE, 27.0)
	GameManager.add("metal", 5)
	a.traps._spawn(Constants.TrapType.PUNJI, Vector3(5, 0, 7))
	a.spawner.detected_entrances.append(new_entrance)
	a.combat.weapon_index = 2
	a.cycle.restore(4, 0.62)
	var undug_soil: int = g.get_cell(Vector3i(3, 4, 3)).soil_type
	_check(a.save_game(), "save succeeds")
	var expected: Dictionary = a.get_save_data()
	_check(expected.get("difficulty") == "normal" and expected.get("zone") == "cu_chi", "difficulty and zone are saved")
	_check(FileAccess.get_file_as_bytes(TEST_SAVE).size() < 1_000_000, "save file < 1 MB")
	remove_child(a)
	a.queue_free()
	await _frames(2)

	# --- World B: load and compare ---
	GameManager.reset()
	var b = load(WORLD).instantiate()
	b.load_from_save = true
	add_child(b)
	b.cycle.is_paused = true  # before any frame runs, so the clock stays where it was saved
	await _frames(2)
	_check(JSON.stringify(b.get_save_data()) == JSON.stringify(expected), "loaded world re-saves identically")
	var gb: WorldGrid = b.world_grid
	_check(gb.get_cell(Vector3i(3, 4, 3)).soil_type == undug_soil, "undug soil regenerated from the seed")
	_check(gb.is_walkable(new_entrance) and gb.entrances.size() == 2 + b.ALLY_BASES.size(), "entrances restored (+ the allied cells' own)")
	_check(b.allies.characters.size() == 4 and b.allies.characters.all(func(a): return gb.is_walkable(a.cell)), "allied cells restored in their tunnels")
	_check(not gb.find_path(Vector3i(cx, 1, cz), Vector3i(cx + 4, 1, cz)).is_empty(), "tunnel paths restored")
	_check(b.rooms.count_rooms(Constants.RoomType.STORAGE) == 1 and b.survival.get_max(Constants.Stat.FOOD) == 150.0, "storage restored (food cap 150)")
	var sb: SquadManager = b.squad
	_check(not sb.characters[0].is_alive and not sb.characters[0].visible, "fallen stay fallen")
	_check(sb.characters[2].is_leader and sb.characters[1].stats.hp == 40.0, "leader and hp restored")
	_check(b.cycle.current_day == 4 and b.cycle.is_night and not b.forage_button.disabled, "day 4 night restored")
	_check(b.traps.traps.size() == 1 and new_entrance in b.spawner.detected_entrances, "traps and sniffed entrances restored")
	_check(b._fallen.size() == 1 and b._fallen[0]["name"] == "Ba Mười", "this run's fallen restored")
	_check(not sb.characters[2].is_idle() or sb.command_cell(Vector3i(cx + 5, 1, cz)), "loaded squad takes commands")

	# --- Auto-save every morning ---
	b.cycle.advance(Constants.DAY_DURATION_SECONDS * 0.5)
	await _frames(2)
	_check(int(SaveManager.load_game()["day"]) == 5, "auto-saved on day 5")

	# --- Corrupt / wrong version → no save ---
	var f := FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	_check(not SaveManager.has_save(), "corrupt save is ignored")
	f = FileAccess.open(TEST_SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify({ "version": 999 }))
	f.close()
	_check(not SaveManager.has_save(), "other-version save is ignored")

	# --- Game over deletes the save ---
	b.save_game()
	_check(SaveManager.has_save(), "saved again")
	for c in sb.characters:
		c.take_damage(1000.0)
	await _frames(2)
	_check(not SaveManager.has_save(), "game over deletes the save")
	get_tree().paused = false

	# --- Disabled (tests / scenes run alone) never writes ---
	SaveManager.enabled = false
	_check(not b.save_game() and not FileAccess.file_exists(TEST_SAVE), "disabled SaveManager writes nothing")

	SaveManager.delete_save()
	print("save tests: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)
