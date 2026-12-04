extends Node

# Entry scene: main menu ↔ game world. Games started here save and record to the memorial wall.

const GAME_WORLD_PATH := "res://scenes/game/game_world.tscn"

var world: Node

@onready var menu: MainMenu = $UI/MainMenu

func _ready():
	menu.new_game_pressed.connect(start_game)
	# Debug builds: DIADAO_AUTOSTART=1 skips the menu (testing on simulators/devices without tapping)
	if OS.is_debug_build() and OS.get_environment("DIADAO_AUTOSTART") == "1":
		start_game.call_deferred()
	menu.continue_pressed.connect(func(): start_game(true))
	_refresh_continue()

func start_game(from_save: bool = false):
	_close_world()
	GameManager.record_memorial = true
	SaveManager.enabled = true
	if not from_save:
		SaveManager.delete_save()  # a new run replaces the old one
	else:
		var saved := SaveManager.load_game()
		GameManager.zone_id = str(saved.get("zone", "cu_chi"))  # scenery is built before the save is read
		GameManager.difficulty = str(saved.get("difficulty", "normal"))
	world = load(GAME_WORLD_PATH).instantiate()
	world.load_from_save = from_save
	world.restart_requested.connect(start_game)
	world.menu_requested.connect(show_menu)
	add_child(world)
	menu.visible = false
	if not from_save and not GameManager.settings["tutorial_done"]:
		var tutorial := Tutorial.new()
		tutorial.world = world
		world.get_node("UI").add_child(tutorial)

func show_menu():
	_close_world()
	menu.visible = true
	_refresh_continue()

func _refresh_continue():
	menu.continue_button.disabled = not SaveManager.has_save()

func _close_world():
	get_tree().paused = false
	if world:
		remove_child(world)  # out of the tree now; freed after the current (button) callback returns
		world.queue_free()
		world = null
