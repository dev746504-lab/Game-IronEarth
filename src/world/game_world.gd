extends Node3D

signal restart_requested
signal menu_requested

var load_from_save: bool = false  # used from Phase 8

@onready var world_grid: WorldGrid = $WorldGrid
@onready var renderer: WorldRenderer = $WorldGrid/WorldRenderer
@onready var rooms: RoomManager = $Rooms
@onready var squad: SquadManager = $Squad
@onready var cycle: DayNightCycle = $DayNightCycle
@onready var survival: SurvivalManager = $SurvivalManager
@onready var command_camera: CommandCamera = $CommandCamera
@onready var touch_input: TouchInput = $TouchInput
@onready var layer_label: Label = $UI/LayerLabel
@onready var resource_label: Label = $UI/ResourceLabel
@onready var build_button: Button = $UI/BuildButton
@onready var build_menu: BuildMenu = $UI/BuildMenu
@onready var confirm_bar: Control = $UI/ConfirmBar
@onready var confirm_button: Button = $UI/ConfirmBar/Confirm
@onready var forage_button: Button = $UI/ForageButton
@onready var status_label: Label = $UI/StatusLabel
@onready var play: PlayController = $PlayController
@onready var loot: LootManager = $Loot
@onready var spawner: EnemySpawner = $Enemies
@onready var combat: CombatManager = $Combat
@onready var traps: TrapManager = $Traps
@onready var weapon_button: Button = $UI/PlayHud/WeaponButton
@onready var play_button: Button = $UI/PlayButton
@onready var play_hud: Control = $UI/PlayHud
@onready var loot_button: Button = $UI/PlayHud/LootButton
@onready var exit_button: Button = $UI/PlayHud/ExitButton
@onready var crouch_button: Button = $UI/PlayHud/CrouchButton
@onready var noise_bar: ProgressBar = $UI/PlayHud/NoiseBar

var _status_timer: SceneTreeTimer
var _command_controls: Array[Control] = []  # hidden while in Play mode
var _fallen: Array[Dictionary] = []          # this run, for the end screen
var _game_over: bool = false
var game_over_screen: GameOverScreen
var pause_menu: PauseMenu
var settings_menu: SettingsMenu
var mini_map: MiniMap
var weather: Weather
var kills: int = 0  # soldiers killed this run (saved)
var allies: SquadManager  # allied cells in their own tunnels (Tổ Tây, Tổ Nam)
# Allied bases: an entrance over a 3×2 chamber on layer 1 (cell coords of the entrance column)
const ALLY_BASES: Array[Dictionary] = [
	{ "name": "Tổ Tây", "x": 6, "z": 9 },
	{ "name": "Tổ Nam", "x": 24, "z": 26 },
]
var squad_ai: SquadAI
var camps: EnemyCamps  # enemy strongholds; taking one makes that side ours
var play_lock: GameCharacter  # GDD-style commitment: the chosen character is played until they fall
var dialogs: SquadDialogs  # the character picker and the jobs dialog
const ICON_DIR := "res://assets/ui/icons/"
const HUD_ICONS := { "FireButton": "fire", "CrouchButton": "crouch", "ClimbButton": "climb", "DigButton": "dig",
	"LootButton": "loot", "LampButton": "lamp", "ExitButton": "command",
	"PunjiButton": "punji", "TripwireButton": "tripwire", "MineButton": "mine", "WeaponButton": "sks", "AimButton": "scope", "RolesHudButton": "roles" }
const WEAPON_ICONS := { Constants.WeaponType.SPEAR: "spear", Constants.WeaponType.SKS: "sks", Constants.WeaponType.GRENADE: "grenade",
	Constants.WeaponType.AK: "ak", Constants.WeaponType.MOSIN: "mosin" }

func _ready():
	_set_hud_icons()
	dialogs = SquadDialogs.new(self)
	add_child(dialogs)
	camps = EnemyCamps.new()
	camps.name = "EnemyCamps"
	add_child(camps)
	allies = SquadManager.new()
	allies.name = "Allies"
	allies.roster = SquadManager.ALLY_CELLS
	allies.is_player_squad = false
	add_child(allies)
	squad_ai = SquadAI.new()  # squad mates follow and fight alongside the player
	squad_ai.world = self
	add_child(squad_ai)
	var scope := ScopeOverlay.new()
	scope.play = play
	$UI/PlayHud.add_child(scope)
	$UI/PlayHud.move_child(scope, 0)  # behind every HUD control, over the 3D view
	mini_map = MiniMap.new()
	mini_map.world = self
	$UI/PlayHud.add_child(mini_map)  # last child: on top of the joystick area
	SafeArea.apply($UI)  # notch / rounded corners / home bar (before pause & game-over screens are added)
	combat.gun = int(GameManager.settings["gun"])
	apply_quality()
	var zone_fog: float = Zones.current()["fog_density"]
	if zone_fog > 0.0 and GameManager.quality() != "low":
		$WorldEnvironment.environment.fog_density = zone_fog
	_wire_systems()
	var data: Dictionary = SaveManager.load_game() if load_from_save else {}
	if data.is_empty():
		_start_new_game()
	else:
		_restore(data)
	$SurfaceScenery.cover.sync(world_grid)  # dug cells (base, entrances, saved tunnels) clear their ground cover
	$UI/SurvivalHud.setup(survival, cycle)
	loot.respawn()
	spawner.spawn_for_day(cycle.current_day)
	show_status("Đặc khu %s · %s" % [Zones.current()["name"], Zones.current()["traits"]], 5.0)

	$UI/LayerUp.pressed.connect(func(): set_view_layer(renderer.view_layer - 1))
	$UI/LayerDown.pressed.connect(func(): set_view_layer(renderer.view_layer + 1))
	build_button.pressed.connect(func(): build_menu.visible = not build_menu.visible)
	build_menu.room_chosen.connect(_on_room_chosen)
	confirm_button.pressed.connect(_on_confirm_room)
	$UI/ConfirmBar/Cancel.pressed.connect(_end_placement)
	touch_input.cell_tapped.connect(_on_cell_tapped)
	forage_button.pressed.connect(_on_forage)
	EventBus.phase_changed.connect(_on_phase_changed)
	play_button.pressed.connect(_on_play_pressed)
	$UI/PlayHud/ClimbButton.button_down.connect(func(): play.climb_button_held = true)
	$UI/PlayHud/ClimbButton.button_up.connect(func(): play.climb_button_held = false)
	$UI/PlayHud/DigButton.button_down.connect(func(): play.dig_button_held = true)
	$UI/PlayHud/DigButton.button_up.connect(func(): play.dig_button_held = false)
	crouch_button.toggled.connect(func(on: bool): if play.is_active(): play.character.crouching = on)
	$UI/PlayHud/LampButton.toggled.connect(play.set_lamp)
	loot_button.pressed.connect(_on_loot)
	exit_button.pressed.connect(exit_play)
	play.fire_changed.connect(func(down: bool): if down: _fire_down() else: _fire_up())
	play.weapon_scrolled.connect(combat.cycle_weapon)
	$UI/PlayHud/FireButton.button_down.connect(_fire_down)
	$UI/PlayHud/FireButton.button_up.connect(_fire_up)
	weapon_button.pressed.connect(combat.cycle_weapon)
	$UI/RolesButton.pressed.connect(dialogs.show_roles)
	$UI/PlayHud/RolesHudButton.pressed.connect(dialogs.show_roles)
	$UI/PlayHud/AimButton.toggled.connect(func(on: bool):
		if on and not combat.is_gun(combat.current_weapon()):
			combat.weapon_index = 1  # sights are on the rifle
		play.scoped = on)
	$UI/PlayHud/PunjiButton.pressed.connect(func(): _place_trap(Constants.TrapType.PUNJI))
	$UI/PlayHud/TripwireButton.pressed.connect(func(): _place_trap(Constants.TrapType.TRIPWIRE))
	$UI/PlayHud/MineButton.pressed.connect(func(): _place_trap(Constants.TrapType.MINE))
	EventBus.player_damaged.connect(func(amount: float): show_status("Trúng đạn! −%d máu" % amount))
	EventBus.entrance_detected.connect(func(_cell): show_status("Chó phát hiện một cửa hầm!"))
	EventBus.moonless_night.connect(func(): show_status("Đêm không trăng — địch nhìn kém hơn, nhưng đường cũng tối", 5.0))
	EventBus.airdrop_started.connect(func(): show_status("Lính dù đang đổ xuống khu vực!", 5.0))
	EventBus.tank_arrived.connect(func(): show_status("Xe tăng địch tiến vào! Súng trường gần như vô dụng — dùng mìn, lựu đạn hoặc bẫy lựu đạn", 7.0))
	EventBus.sniper_aiming.connect(func(_s): show_status("Xạ thủ bắn tỉa đã thấy bạn — tìm chỗ nấp!", 4.0))
	EventBus.weather_changed.connect(func(on: bool):
		if on: survival.modify(Constants.Stat.WATER, Weather.RAIN_WATER)  # jars left out under the eaves
		show_status("Trời mưa — hứng được nước, địch nhìn và nghe kém hơn" if on else "Mưa đã tạnh", 4.0))
	EventBus.forager_hit.connect(func(c): show_status("%s bị bắn khi về hầm" % c.stats.display_name))
	EventBus.air_openings_short.connect(func(have: int, needed: int):
		show_status("Hầm thiếu lỗ thông hơi (%d/%d cửa) — mỗi 10 ô hầm cần 1 cửa, không khí đang giảm" % [have, needed], 6.0))
	EventBus.sweep_started.connect(func(side: String):
		show_status("Địch mở trận càn từ phía %s! Lùng sục khắp nơi — xuống hầm hoặc nấp kỹ" % {"west": "tây", "north": "bắc", "south": "nam"}[side], 6.0))
	EventBus.camp_progress.connect(func(i: int, f: float):
		show_status("Đang chiếm %s… %d%%" % [EnemyCamps.CAMPS[i]["name"], int(f * 100)], 1.0))
	EventBus.camp_captured.connect(func(i: int):
		show_status("Đã chiếm %s! Vùng phía %s thuộc về ta · +20 đạn, +15 lương thực, +1 lựu đạn" % [EnemyCamps.CAMPS[i]["name"], {"west": "tây", "north": "bắc", "south": "nam"}[EnemyCamps.CAMPS[i]["side"]]], 6.0))
	EventBus.bombing_started.connect(func(): show_status("Máy bay! Bom rải xuống khu hầm — xuống tầng sâu!", 5.0))
	EventBus.sweep_ended.connect(func(): show_status("Trận càn đã qua"))
	EventBus.hunt_started.connect(func(_t, reason: String):
		show_status({"kill": "Địch phái một toán đi lùng chỗ vừa có lính chết", "exposure": "Độ lộ cao — một toán địch đi lùng quanh khu hầm", "sniffed": "Chó đánh hơi được — địch kéo tới lục soát cửa hầm"}[reason], 5.0))
	EventBus.ambush_started.connect(func(): show_status("Phục kích! 5 giây trước khi địch bắn trả"))
	EventBus.enemy_killed.connect(func(_e): show_status("Hạ một lính địch"))
	EventBus.trap_triggered.connect(func(_t, _e): show_status("Bẫy đã sập"))
	_command_controls = [$UI/LayerUp, $UI/LayerDown, $UI/LayerLabel, build_button, forage_button, play_button, $UI/RolesButton]
	EventBus.stat_critical.connect(func(stat: int): show_status("%s sắp cạn!" % SurvivalManager.STAT_NAMES[stat]))
	EventBus.exposure_raid_triggered.connect(func(): show_status("Địch phát hiện hầm — càn quét!"))
	EventBus.character_died.connect(_on_character_died)
	EventBus.enemy_killed.connect(func(_e): kills += 1)
	EventBus.game_over.connect(_on_game_over)
	squad.leader_changed.connect(func(c): show_status("%s trở thành tổ trưởng" % c.stats.display_name))
	game_over_screen = GameOverScreen.new()
	$UI.add_child(game_over_screen)
	game_over_screen.restart_pressed.connect(restart_requested.emit)
	game_over_screen.menu_pressed.connect(menu_requested.emit)
	pause_menu = PauseMenu.new()
	$UI.add_child(pause_menu)
	pause_menu.save_and_quit_pressed.connect(_save_and_quit)
	settings_menu = SettingsMenu.new()
	settings_menu.world = self
	$UI.add_child(settings_menu)
	pause_menu.settings_pressed.connect(settings_menu.open)
	$UI/PauseButton.pressed.connect(pause_menu.open)
	EventBus.day_changed.connect(func(_d): save_game.call_deferred())  # auto-save each morning, after the day's updates
	forage_button.disabled = not cycle.is_night
	GameManager.resources_changed.connect(_update_resource_label)
	_update_resource_label()
	set_view_layer(1)  # start looking at the squad's chamber

# Cài đặt → cấu hình: shadows and render scale apply at once; grass / textures on the next load
func apply_quality():
	var q := GameManager.quality()
	if q == "low":
		_apply_low_spec()
		return
	$Sun.shadow_enabled = true
	$Moon.shadow_enabled = true
	get_viewport().scaling_3d_scale = GameManager.RENDER_SCALE[q]

func _apply_low_spec():
	$Sun.shadow_enabled = false
	$Moon.shadow_enabled = false
	var env: Environment = $WorldEnvironment.environment
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.52, 0.58)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.58)
	env.glow_enabled = false
	env.adjustment_enabled = false
	env.fog_enabled = false
	get_viewport().scaling_3d_scale = 0.35

func _wire_systems():
	$GameAudio.cycle = cycle
	$GameAudio.spawner = spawner
	weather = Weather.new()
	weather.cycle = cycle
	weather.spawner = spawner
	weather.env = $WorldEnvironment.environment
	weather.moon = $Moon
	add_child(weather)
	play.renderer = renderer
	if OS.is_debug_build():
		add_child(DebugOverlay.new())
	survival.squad = squad
	survival.rooms = rooms
	survival.world_grid = world_grid
	survival.spawner = spawner
	play.survival = survival
	play.cycle = cycle
	loot.world_grid = world_grid
	loot.survival = survival
	$UI/PlayHud/Joystick.controller = play
	spawner.world_grid = world_grid
	spawner.cover = $SurfaceScenery.cover
	loot.cover = $SurfaceScenery.cover
	loot.camps = camps
	spawner.survival = survival
	spawner.squad = squad
	spawner.camps = camps
	camps.spawner = spawner
	camps.squad = squad
	camps.survival = survival
	spawner.allies = allies
	spawner.play = play
	spawner.combat = combat
	spawner.cycle = cycle
	combat.play = play
	combat.spawner = spawner
	combat.survival = survival
	traps.spawner = spawner
	traps.combat = combat
	traps.world_grid = world_grid

func _start_new_game():
	world_grid.generate(randi())
	renderer.render_full_grid()   # must run before any dig: the renderer redraws on cell_dug
	squad.spawn_squad(world_grid, _carve_starting_base())
	for c in squad.characters:  # Cài đặt → nhân vật: played from the start
		if c.stats.id == GameManager.settings["character"]:
			play_lock = c
	allies.spawn_squad(world_grid, _carve_ally_bases(false))
	GameManager.reset()  # after carving: the pre-dug base must not yield clay
	survival.reset()

# --- Save / load (one slot; SaveManager does the file IO) ---

func save_game() -> bool:
	if _game_over: return false
	return SaveManager.save_game(get_save_data())

func get_save_data() -> Dictionary:
	var cells := []
	for pos in world_grid.get_dug_cells():
		var cell := world_grid.get_cell(pos)
		cells.append([pos.x, pos.y, pos.z, cell.is_entrance, cell.is_reinforced, cell.reinforcement_days])
	var characters := []
	for c in squad.characters:
		characters.append({
			"id": c.stats.id, "hp": c.stats.hp, "stamina": c.stats.stamina, "alive": c.is_alive,
			"leader": c.is_leader, "cause": c.last_damage_cause, "cell": _vec_to_array(_safe_cell(c)),
		})
	var stats := []
	for stat in Constants.Stat.values():
		stats.append(survival.stats[stat])
	var detected := []
	for e in spawner.detected_entrances:
		detected.append(_vec_to_array(e))
	return {
		"seed": world_grid.map_seed,
		"day": cycle.current_day,
		"time": cycle.time_in_day,
		"cells": cells,
		"rooms": rooms.get_save_data(),
		"traps": traps.get_save_data(),
		"stats": stats,
		"resources": GameManager.resources.duplicate(),
		"play_lock": squad.characters.find(play_lock) if play_lock else -1,
		"roles": squad.characters.map(func(m): return squad_ai.role_for(m)),
		"camps": camps.captured.duplicate(),
		"zone": GameManager.zone_id,
		"difficulty": GameManager.difficulty,
		"kills": kills,
		"allies": allies.characters.map(func(a): return { "hp": a.stats.hp, "alive": a.is_alive, "cause": a.last_damage_cause, "cell": _vec_to_array(_safe_cell(a)) }),
		"characters": characters,
		"fallen": _fallen.duplicate(),
		"detected_entrances": detected,
		"weapon": combat.weapon_index,
	}

func _restore(data: Dictionary):
	kills = int(data.get("kills", 0))
	world_grid.generate(int(data["seed"]))  # same seed → same undug soil
	for c in data["cells"]:
		world_grid.restore_dug_cell(Vector3i(int(c[0]), int(c[1]), int(c[2])), c[3], c[4], int(c[5]))
	var ally_starts := _carve_ally_bases(true)  # saves from before the allied cells: open their bases
	renderer.render_full_grid()
	var start_cells: Array[Vector3i] = []
	for c in data["characters"]:
		start_cells.append(_array_to_vec(c["cell"]))
	squad.spawn_squad(world_grid, start_cells)
	var saved_allies: Array = data.get("allies", [])
	for i in mini(saved_allies.size(), ally_starts.size()):
		ally_starts[i] = _array_to_vec(saved_allies[i]["cell"])
	allies.spawn_squad(world_grid, ally_starts)
	for i in mini(saved_allies.size(), allies.characters.size()):
		var a := allies.characters[i]
		a.stats.hp = saved_allies[i]["hp"]
		a.last_damage_cause = saved_allies[i]["cause"]
		if not saved_allies[i]["alive"]:
			a.restore_dead()
	for i in data["characters"].size():
		var saved: Dictionary = data["characters"][i]
		var c := squad.characters[i]
		c.stats.hp = saved["hp"]
		c.stats.stamina = saved["stamina"]
		c.is_leader = saved["leader"]
		c.last_damage_cause = saved["cause"]
		if not saved["alive"]:
			c.restore_dead()
	for r in data["rooms"]:
		rooms.restore_room(Vector3i(int(r[0]), int(r[1]), int(r[2])), int(r[3]))
	for t in data["traps"]:
		traps._spawn(int(t[0]), Vector3(t[1], t[2], t[3]))
	GameManager.resources = {}
	for key in data["resources"]:
		GameManager.resources[key] = int(data["resources"][key])
	GameManager.resources_changed.emit()
	survival.reset()
	var stat_values: Array = data["stats"]
	for stat in Constants.Stat.values():
		survival.stats[stat] = float(stat_values[stat])
	for f in data["fallen"]:
		_fallen.append({ "name": f["name"], "day": int(f["day"]), "cause": f["cause"] })
	for e in data["detected_entrances"]:
		spawner.detected_entrances.append(_array_to_vec(e))
	combat.weapon_index = int(data["weapon"])
	camps.restore(data.get("camps", []))
	var saved_roles: Array = data.get("roles", [])
	for i in mini(saved_roles.size(), squad.characters.size()):
		squad_ai.roles[squad.characters[i]] = str(saved_roles[i])
	var lock := int(data.get("play_lock", -1))
	if lock >= 0 and lock < squad.characters.size() and squad.characters[lock].is_alive:
		play_lock = squad.characters[lock]
	cycle.restore(int(data["day"]), float(data["time"]))

# Where a character should come back: its cell if dug, else the nearest way in (played on the surface)
func _safe_cell(c: GameCharacter) -> Vector3i:
	if world_grid.is_walkable(c.cell): return c.cell
	if not world_grid.entrances.is_empty(): return world_grid.entrances[0]
	return world_grid.get_dug_cells()[0]

func _vec_to_array(v: Vector3i) -> Array:
	return [v.x, v.y, v.z]

func _array_to_vec(a: Array) -> Vector3i:
	return Vector3i(int(a[0]), int(a[1]), int(a[2]))

# Auto-pause + save when the app goes to the background (GDD: incoming call, notification, home button)
func _notification(what: int):
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST:
			_auto_pause()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			if OS.has_feature("mobile"):
				_auto_pause()

func _save_and_quit():
	save_game()
	menu_requested.emit()

func _auto_pause():
	if _game_over or get_tree().paused: return
	save_game()
	pause_menu.open()

# New game: an entrance in the middle of the map above a 3×3 chamber on layer 1.
# Returns the squad's start cells.
# Each allied base: entrance + 3×2 chamber; returns the start cells in ALLY_CELLS order.
# silent = loading an old save: open the cells without signals (before rendering), like restored cells.
func _carve_ally_bases(silent: bool) -> Array[Vector3i]:
	var starts: Array[Vector3i] = []
	for b in ALLY_BASES:
		var x: int = b["x"]
		var z: int = b["z"]
		var cells: Array[Vector3i] = [Vector3i(x, 0, z)]
		for dx in range(-1, 2):
			for dz in range(0, 2):
				cells.append(Vector3i(x + dx, 1, z + dz))
		for c in cells:
			if world_grid.is_walkable(c): continue
			if silent:
				world_grid.restore_dug_cell(c, c.y == 0, false, 0)
			else:
				world_grid.dig_cell(c)
	for d in SquadManager.ALLY_CELLS:
		var b: Dictionary = ALLY_BASES[d["cell"]]
		var first := starts.filter(func(s): return s.x == b["x"] - 1 and s.z == b["z"]).is_empty()
		starts.append(Vector3i(b["x"] - 1 if first else b["x"] + 1, 1, b["z"]))
	return starts

func _carve_starting_base() -> Array[Vector3i]:
	var cx := Constants.GRID_WIDTH / 2
	var cz := Constants.GRID_LENGTH / 2
	world_grid.dig_cell(Vector3i(cx, 0, cz))
	for x in range(cx - 1, cx + 2):
		for z in range(cz - 1, cz + 2):
			world_grid.dig_cell(Vector3i(x, 1, z))
	return [Vector3i(cx - 1, 1, cz), Vector3i(cx, 1, cz), Vector3i(cx + 1, 1, cz)]

func _on_cell_tapped(cell: Vector3i):
	if rooms.is_placing():
		confirm_button.disabled = not rooms.preview_at(cell)
	elif not squad.command_cell(cell):
		show_status("Không ai làm được việc này")

func _on_phase_changed(is_night: bool):
	forage_button.disabled = not is_night
	# Play mode works day and night; daylight is just riskier (exposure ×3, enemies see 32 m vs 12 m)
	if is_night:
		show_status("Trời tối — ra ngoài dễ ẩn nấp hơn")
	elif play.is_active() and play.character.is_on_surface():
		show_status("Trời sáng — mau về hầm!")

func _on_character_died(c: GameCharacter):
	show_status("%s%s đã hy sinh" % [c.stats.display_name, "" if c in squad.characters else " (tổ bạn)"])
	var entry := { "name": c.stats.display_name, "day": cycle.current_day, "cause": c.last_damage_cause if c.last_damage_cause != "" else "Không rõ" }
	_fallen.append(entry)
	var record := entry.duplicate()
	record["date"] = Time.get_date_string_from_system()
	GameManager.add_fallen(record)
	if play_lock == c:
		play_lock = null  # next "Vào vai" chooses again
	if play.character == c:
		play.detach(true)
		_show_command_ui()

func _on_game_over(won: bool):
	if _game_over: return
	_game_over = true
	# Deferred: the last death triggers game_over before this world's own character_died handler records it
	_show_game_over.call_deferred(won)

func _show_game_over(won: bool):
	SaveManager.delete_save()  # the run is over: nothing to continue
	var survivors: Array[String] = []
	for c in squad.get_alive_characters():
		survivors.append(c.stats.display_name)
	# The win fires at the start of day 16, so report the last day survived
	game_over_screen.show_result(won, mini(cycle.current_day, Constants.MAX_DAYS_MVP), survivors, _fallen,
		{ "kills": kills, "camps": camps.captured.count(true) })
	get_tree().paused = true

# --- Play mode ---

func enter_play(c: GameCharacter = null) -> bool:
	if c == null:
		c = play_lock if play_lock and play_lock.is_alive else _pick_player()
	if c == null:
		show_status("Không ai rảnh để vào vai")
		return false
	if c.is_away:
		show_status("%s đang đi kiếm ăn" % c.stats.display_name)
		return false
	play_lock = c
	_end_placement()
	build_menu.visible = false
	for n in _command_controls:
		n.visible = false
	play_hud.visible = true
	crouch_button.set_pressed_no_signal(false)
	command_camera.set_process_unhandled_input(false)
	touch_input.set_process_unhandled_input(false)
	renderer.set_view_layer(0)  # no cutaway while walking around
	squad.view_layer = 0
	allies.view_layer = 0
	rooms.set_view_layer(0)
	play.attach(c)
	var jobs: PackedStringArray = []
	for m in squad.characters:
		if m != c and m.is_alive and not m.is_away:
			jobs.append("%s: %s" % [m.stats.display_name, {"guard": "canh cửa hầm", "scout": "đi trinh sát", "worker": "ở lại hầm"}[squad_ai.role_for(m)]])
	show_status("Vào vai %s" % c.stats.display_name + ("  ·  " + "  ·  ".join(jobs) if not jobs.is_empty() else ""), 4.0)
	return true

func exit_play() -> bool:
	var c := play.character
	if not play.detach():
		show_status("Phải ở trong hầm mới về chỉ huy được")
		return false
	_show_command_ui()
	set_view_layer(c.cell.y)
	return true

func _show_command_ui():
	play_hud.visible = false
	for n in _command_controls:
		n.visible = true
	command_camera.camera.current = true
	command_camera.set_process_unhandled_input(true)
	touch_input.set_process_unhandled_input(true)

# Stealthiest idle character goes first (Hai Lúa is the scout)
func _pick_player() -> GameCharacter:
	var best: GameCharacter = null
	for c in squad.characters:
		if c.is_idle() and (best == null or c.stats.stealth > best.stats.stealth):
			best = c
	return best

# "Vào vai": the committed character, or — first time / after they fell — choose one
func _on_play_pressed():
	if play_lock and play_lock.is_alive:
		enter_play(play_lock)
	else:
		dialogs.show_picker()

func _status_if(text: String):
	if text != "":
		show_status(text)

func _place_trap(type: int):
	var forward := -play.camera.global_transform.basis.z
	show_status(traps.place(type, play.character, forward))

func _on_loot():
	var spot := loot.nearest_in_range(play.character.global_position)
	if spot:
		show_status(loot.collect(spot, play.character))
		$GameAudio.play_ui(GameAudio.PICKUP, -4.0)

var _last_dig_pct: int = -1
var _icon_weapon: int = -1

# Play HUD buttons show icons; the old label stays as the tooltip (desktop) and for screen readers
func _fire_down():
	combat.trigger_held = true
	_status_if(combat.fire())

func _fire_up():
	combat.trigger_held = false

# Desktop keys for the Play HUD (movement, dig F, climb Space and the scope on the right mouse button are in PlayController)
func _unhandled_key_input(event: InputEvent):
	if not (event is InputEventKey) or event.echo or not play.is_active() or get_tree().paused: return
	var key: Key = event.physical_keycode
	if key == KEY_J or key == KEY_ENTER or key == KEY_KP_ENTER:
		if event.pressed: _fire_down()
		else: _fire_up()
		return
	if not event.pressed: return
	match key:
		KEY_C: crouch_button.button_pressed = not crouch_button.button_pressed
		KEY_E: if not loot_button.disabled: _on_loot()
		KEY_Q: combat.cycle_weapon()
		KEY_M:
			mini_map.expanded = not mini_map.expanded
			mini_map._layout()
		KEY_R: dialogs.show_roles()
		KEY_T: _place_trap(Constants.TrapType.PUNJI)
		KEY_Y: _place_trap(Constants.TrapType.TRIPWIRE)
		KEY_N: _place_trap(Constants.TrapType.MINE)
		KEY_L: $UI/PlayHud/LampButton.button_pressed = not $UI/PlayHud/LampButton.button_pressed

func _set_hud_icons():
	for node_name in HUD_ICONS:
		var b: Button = $UI/PlayHud.get_node(node_name)
		b.focus_mode = Control.FOCUS_NONE  # Enter / Space must reach the keyboard shortcuts, not a focused button
		b.tooltip_text = b.text
		b.text = ""
		b.icon = load(ICON_DIR + HUD_ICONS[node_name] + ".svg")
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", int((b.offset_right - b.offset_left) * 0.7))
	weapon_button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	weapon_button.add_theme_font_size_override("font_size", 18)

func _process(_delta: float):
	if not play.is_active(): return
	var pos := play.character.global_position
	loot.update_labels(pos)
	loot_button.disabled = loot.nearest_in_range(pos) == null
	exit_button.disabled = not world_grid.is_walkable(world_grid.world_to_cell(pos + Vector3(0, 0.5, 0)))
	noise_bar.value = play.noise_level
	var weapon_name := combat.weapon_label()
	weapon_button.tooltip_text = weapon_name
	var held: Dictionary = Constants.WEAPON_DATA[combat.current_weapon()]
	if play.scoped and not combat.is_gun(combat.current_weapon()):
		play.scoped = false  # switched to the spear / a grenade
	play.scope_fov = held.get("zoom_fov", 22.0)
	play.scope_lens = held.get("scope", true)
	play.character.body_mesh.set_gun(combat.gun)
	$UI/PlayHud/AimButton.set_pressed_no_signal(play.scoped)
	$UI/PlayHud/Crosshair.visible = play.scope_amount() < 0.5 or not play.scope_lens
	if combat.current_weapon() != _icon_weapon:  # only on change: no resource lookup every frame
		_icon_weapon = combat.current_weapon()
		weapon_button.icon = load(ICON_DIR + WEAPON_ICONS[_icon_weapon] + ".svg")
	weapon_button.text = weapon_name.get_slice("(", 1).trim_suffix(")") if "(" in weapon_name else ""  # ammo count
	var dig_pct := int(play.character.play_dig_fraction() * 100) if play.character.body_mesh.action == "dig" else -1
	if dig_pct != _last_dig_pct and dig_pct >= 0:  # only on change: show_status makes a timer per call
		show_status("Đang đào… %d%%" % dig_pct, 0.6)
	_last_dig_pct = dig_pct

func _on_forage():
	var c := squad.send_forager()
	show_status("%s đi kiếm ăn" % c.stats.display_name if c else "Không ai rảnh để đi")

func show_status(text: String, seconds: float = 2.5):
	status_label.text = text
	_status_timer = get_tree().create_timer(seconds)
	var timer := _status_timer
	timer.timeout.connect(func(): if _status_timer == timer: status_label.text = "")

func _on_room_chosen(room_type: int):
	build_menu.visible = false
	build_button.visible = false
	play_button.visible = false  # the confirm bar takes their place at the bottom
	forage_button.visible = false
	rooms.begin_placement(room_type)
	confirm_button.disabled = true  # until a valid spot is tapped
	confirm_bar.visible = true

func _on_confirm_room():
	if rooms.confirm_placement():
		_end_placement()

func _end_placement():
	rooms.cancel_placement()
	confirm_bar.visible = false
	build_button.visible = true
	play_button.visible = true
	forage_button.visible = true

func _update_resource_label():
	var parts: PackedStringArray = []
	for key in GameManager.RESOURCE_NAMES:
		var label_name: String = GameManager.RESOURCE_NAMES[key]
		parts.append("%s %d" % [label_name[0].to_upper() + label_name.substr(1), GameManager.resources.get(key, 0)])
	resource_label.text = "  ·  ".join(parts)

func set_view_layer(layer: int):
	renderer.set_view_layer(layer)
	var shown := renderer.view_layer
	command_camera.set_focus_layer(shown)
	touch_input.view_layer = shown
	squad.view_layer = shown
	allies.view_layer = shown
	rooms.set_view_layer(shown)
	layer_label.text = "Mặt đất" if shown == 0 else "Tầng -%d" % shown
