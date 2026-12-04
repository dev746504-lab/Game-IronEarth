extends Node
# Run: godot --headless --path . tests/test_tutorial.tscn   (prints PASS)
# The first-game walkthrough moves on as the player does each thing, and ends for good when finished.

var _failures: int = 0

func _check(ok: bool, msg: String):
	if not ok:
		_failures += 1
		printerr("FAIL: ", msg)

func _frames(n: int):
	for i in n:
		await get_tree().physics_frame

func _ready():
	GameManager.use_test_settings()
	GameManager.settings["tutorial_done"] = false
	var world = load("res://scenes/game/game_world.tscn").instantiate()
	add_child(world)
	var t := Tutorial.new()
	t.world = world
	world.get_node("UI").add_child(t)
	await _frames(40)
	_check(t._i == 0, "step 1 waits for Vào vai (at %d)" % t._i)
	world.enter_play()
	await _frames(60)
	_check(t._i == 1, "entering Play moves to step 2 (at %d)" % t._i)
	var c: GameCharacter = world.play.character
	c.global_position += Vector3(6, 0, 0)
	await _frames(40)
	_check(t._i == 2, "walking moves on (at %d)" % t._i)
	world.play._yaw += 1.0
	await _frames(40)
	_check(t._i == 3, "turning the camera moves on (at %d)" % t._i)
	var done := []
	t.finished.connect(func(): done.append(true))
	for k in 5:  # steps 5–8, then the end
		t._next()
	_check(done.size() == 1 and GameManager.settings["tutorial_done"], "finishing ends the tutorial for good")
	GameManager.settings["tutorial_done"] = false
	GameManager.save_settings()  # leave the test settings file clean
	print("tutorial tests: ", "PASS" if _failures == 0 else "%d FAILED" % _failures)
	get_tree().quit(1 if _failures else 0)
