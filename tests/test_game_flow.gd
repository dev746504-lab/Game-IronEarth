extends Node
# Run: godot --headless --path . --quit-after 1200 res://tests/test_game_flow.tscn   (prints PASS)
# Uses its own memorial file so the player's real memorial wall is never touched.

const TEST_MEMORIAL := "user://test_memorial.json"
const TEST_SAVE := "user://test_flow_save.json"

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
	process_mode = Node.PROCESS_MODE_ALWAYS  # keep running while the game is paused on the end screen
	GameManager.memorial_path = TEST_MEMORIAL
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_MEMORIAL))
	SaveManager.save_path = TEST_SAVE
	SaveManager.delete_save()

	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _frames(2)
	_check(main.menu.visible, "starts on the main menu")
	_check(main.menu.continue_button.disabled, "Tiếp tục disabled until saving exists")
	main.menu.show_memorial()
	_check(main.menu.memorial_list.text == "Chưa có ai hy sinh.", "empty memorial")
	main.menu.memorial_panel.visible = false

	# New game
	main.menu.new_game_pressed.emit()
	await _frames(2)
	var world = main.world
	_check(world != null and not main.menu.visible, "new game shows the world")
	_check(GameManager.record_memorial, "games from the menu record the memorial")

	# Leader dies: −30 morale (not −20), Chị Tư or Hai Lúa takes over by combat skill
	var squad: SquadManager = world.squad
	var ba_muoi := squad.characters[0]
	_check(ba_muoi.is_leader, "Ba Mười leads")
	var morale: float = world.survival.stats[Constants.Stat.MORALE]
	ba_muoi.take_damage(1000.0, "Trúng đạn")
	_check(is_equal_approx(world.survival.stats[Constants.Stat.MORALE], morale - 30.0), "leader death costs 30 morale")
	_check(squad.characters[2].is_leader, "Hai Lúa (combat 2 > Chị Tư's 1) becomes leader")
	var wall := GameManager.load_memorial()
	_check(wall.size() == 1 and wall[0]["name"] == "Ba Mười" and wall[0]["cause"] == "Trúng đạn" and wall[0]["day"] == 1, "memorial records name, day, cause")
	morale = world.survival.stats[Constants.Stat.MORALE]
	squad.characters[1].take_damage(1000.0, "Bom")
	_check(is_equal_approx(world.survival.stats[Constants.Stat.MORALE], morale - 20.0), "non-leader death costs 20 morale")

	# Win: surviving past day 15
	world.cycle.current_day = Constants.MAX_DAYS_MVP
	world.cycle.time_in_day = 0.999
	world.cycle.advance(1.0)
	await _frames(2)
	_check(get_tree().paused, "game paused on the end screen")
	_check(world.game_over_screen.visible and world.game_over_screen.title.text == "Chiến thắng", "win screen")
	_check("Hai Lúa" in world.game_over_screen.details.text and "Ba Mười — ngày 1 — Trúng đạn" in world.game_over_screen.details.text, "win screen lists survivors and the fallen")
	var screen: GameOverScreen = world.game_over_screen
	_check("Điểm:" in screen.score_label.text and "hạ " in screen.details.text and "cứ điểm" in screen.details.text, "win screen shows score and run stats")
	GameManager.difficulty = "hard"
	var hard_score := GameOverScreen.score(true, 15, 10, 1, 2)
	GameManager.difficulty = "normal"
	var normal_score := GameOverScreen.score(true, 15, 10, 1, 2)
	_check(normal_score == 15 * 100 + 10 * 25 + 300 + 2 * 200 + 500 and hard_score == roundi(normal_score * 1.5), "score = 100/day + 25/kill + 300/stronghold + 200/survivor + 500 win, × difficulty (%d / %d)" % [normal_score, hard_score])
	_check(int(GameManager.settings["best_score"]) > 0, "the best score is kept")

	# Restart from the end screen → fresh world, unpaused
	world.game_over_screen.restart_pressed.emit()
	await _frames(3)
	_check(main.world != world and is_instance_valid(main.world), "restart creates a new world")
	_check(not get_tree().paused, "unpaused after restart")
	world = main.world
	_check(world.squad.get_alive_characters().size() == 3, "full squad again")

	# Lose: everyone dies
	for c in world.squad.characters:
		c.take_damage(1000.0, "Chết khát")
	await _frames(2)
	_check(world.game_over_screen.visible and world.game_over_screen.title.text == "Thất bại", "lose screen")
	_check(world.game_over_screen.details.text.count("Chết khát") == 3, "lose screen lists all three fallen, including the last one")
	_check(GameManager.load_memorial().size() == 5, "memorial keeps the fallen across playthroughs (2 + 3)")

	# Back to the menu; memorial wall shows newest first
	world.game_over_screen.menu_pressed.emit()
	await _frames(2)
	_check(main.menu.visible and main.world == null and not get_tree().paused, "back on the menu")
	main.menu.show_memorial()
	_check(main.menu.memorial_list.text.count("\n") == 4 and main.menu.memorial_list.text.begins_with("Hai Lúa"), "memorial wall lists all 5, newest first")

	# Pause → "Lưu và về menu" → Tiếp tục loads that game
	main.menu.new_game_pressed.emit()
	await _frames(2)
	main.world.cycle.restore(3, 0.4)
	main.world.pause_menu.open()
	_check(get_tree().paused, "pause menu pauses")
	main.world.pause_menu.save_and_quit_pressed.emit()
	await _frames(2)
	_check(main.menu.visible and not main.menu.continue_button.disabled, "Tiếp tục enabled after saving")
	main.menu.continue_pressed.emit()
	await _frames(2)
	_check(main.world != null and main.world.cycle.current_day == 3, "Tiếp tục resumes day 3")
	main.show_menu()
	await _frames(2)
	main.menu.new_game_pressed.emit()
	await _frames(2)
	_check(main.world.cycle.current_day == 1, "Chơi mới starts over")
	main.show_menu()
	await _frames(2)
	_check(main.menu.continue_button.disabled, "Chơi mới replaced the old save (nothing saved yet)")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_MEMORIAL))
	SaveManager.delete_save()
	SaveManager.enabled = false
	GameManager.record_memorial = false
	# Settings: saved and loaded; quality drives low-spec; the chosen character is committed in a new game
	GameManager.settings["quality"] = "low"
	GameManager.settings["character"] = "chi_tu"
	GameManager.settings["gun"] = Constants.WeaponType.MOSIN
	GameManager.save_settings()
	_check(GameManager.low_spec, "low quality = low-spec path")
	GameManager.use_test_settings()  # defaults again, then load what was saved
	GameManager.load_settings()
	_check(GameManager.settings["character"] == "chi_tu" and int(GameManager.settings["gun"]) == Constants.WeaponType.MOSIN, "settings saved and loaded")
	GameManager.settings["quality"] = "high"
	var w2 = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(w2)
	await get_tree().process_frame
	_check(w2.play_lock != null and w2.play_lock.stats.id == "chi_tu", "the character from settings plays from the start")
	_check(w2.combat.gun == Constants.WeaponType.MOSIN and w2.combat.current_weapon() == Constants.WeaponType.MOSIN, "carries the gun from settings")
	w2.settings_menu.open()
	_check(w2.settings_menu.visible and w2.settings_menu.find_children("*", "Button", true, false).size() >= 12, "settings menu opens in game")
	w2.settings_menu._change("gun", Constants.WeaponType.AK)
	_check(w2.combat.gun == Constants.WeaponType.AK, "gun changed in game")
	w2.settings_menu.close()
	w2.queue_free()
	GameManager.use_test_settings()

	# Battle zones: chosen at "Chơi mới", saved, and they change the ground and the rules
	_check(Zones.current()["name"] == "Củ Chi", "default zone: Củ Chi")
	GameManager.zone_id = "rung_sac"
	var w3 = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(w3)
	await get_tree().process_frame
	_check(w3.get_save_data()["zone"] == "rung_sac", "zone saved with the game")
	var hard := 0
	for y in range(1, w3.world_grid.layers):
		for z in w3.world_grid.length:
			for x in w3.world_grid.width:
				var soil: int = w3.world_grid.get_cell(Vector3i(x, y, z)).soil_type
				if soil == Constants.SoilType.LATERITE or soil == Constants.SoilType.ROCK: hard += 1
	_check(hard == 0, "Rừng Sác: mud and clay only (no laterite / rock)")
	_check(EnemySpawner.is_sweep_day(4) and not EnemySpawner.is_sweep_day(5), "Rừng Sác: sweeps every 2 days")
	w3.queue_free()
	await get_tree().process_frame
	GameManager.zone_id = "vinh_moc"
	var w4 = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(w4)
	await get_tree().process_frame
	var rng := RandomNumberGenerator.new()
	var off_shore := false
	for i in 50:
		if w4.spawner.random_patrol_point(rng).x > Constants.GRID_WIDTH * Constants.CELL_SIZE: off_shore = true
	_check(not off_shore, "Vịnh Mốc: patrols stay off the sea")
	w4.queue_free()
	await get_tree().process_frame
	GameManager.zone_id = "cu_chi"
	main.menu.show_zones()
	_check(main.menu.zone_panel.visible and main.menu.zone_panel.find_children("*", "Button", true, false).size() == Zones.ORDER.size() + 1 + Difficulty.ORDER.size(), "zone picker lists the zones and the difficulties")

	print("game flow tests: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(_failures)
