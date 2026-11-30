class_name SquadManager
extends Node3D

const CHARACTER_SCENE: PackedScene = preload("res://scenes/characters/character.tscn")

# Starting squad from the English GDD (placeholder colours from the 2D plan's section 9)
const STARTING_SQUAD: Array[Dictionary] = [
	{ "id": "ba_muoi", "name": "Ba Mười", "max_hp": 100.0, "dig": 1, "combat": 5, "stealth": 3, "color": Color("#ff4444") },
	{ "id": "chi_tu",  "name": "Chị Tư",  "max_hp": 70.0,  "dig": 5, "combat": 1, "stealth": 2, "color": Color("#44ff44") },
	{ "id": "hai_lua", "name": "Hai Lúa", "max_hp": 100.0, "dig": 2, "combat": 2, "stealth": 5, "color": Color("#4444ff") },
]

var world_grid: WorldGrid
var view_layer: int = 0  # characters on layers above the cutaway are hidden
var characters: Array[GameCharacter] = []

signal leader_changed(new_leader: GameCharacter)

func _ready():
	EventBus.character_died.connect(_on_character_died)

func _on_character_died(character):
	if character.is_leader:
		_promote_leader()
	if get_alive_characters().is_empty():
		EventBus.game_over.emit(false)  # LOSE — screen comes in Phase 7

func spawn_squad(grid: WorldGrid, start_cells: Array[Vector3i]):
	world_grid = grid
	for i in STARTING_SQUAD.size():
		var d: Dictionary = STARTING_SQUAD[i]
		var stats := CharacterStats.new()
		stats.id = d["id"]
		stats.display_name = d["name"]
		stats.max_hp = d["max_hp"]
		stats.hp = d["max_hp"]
		stats.dig_speed = d["dig"]
		stats.combat_skill = d["combat"]
		stats.stealth = d["stealth"]
		var c: GameCharacter = CHARACTER_SCENE.instantiate()
		add_child(c)
		c.setup(stats, grid, start_cells[i], d["color"])
		characters.append(c)
	characters[0].is_leader = true  # Ba Mười leads

# GDD: the next highest combat skill takes over
func _promote_leader():
	var best: GameCharacter = null
	for c in get_alive_characters():
		c.is_leader = false
		if best == null or c.stats.combat_skill > best.stats.combat_skill:
			best = c
	if best:
		best.is_leader = true
		leader_changed.emit(best)

func command_cell(target: Vector3i) -> bool:
	"""Command-mode tap: dig an undug cell, or walk to a dug one, using the idle
	character with the shortest path. Returns false if nobody can do it."""
	if _is_reserved(target): return false
	var digging := world_grid.get_dig_time(target) >= 0
	if not digging and not world_grid.is_walkable(target): return false

	var best: GameCharacter = null
	var best_path: Array[Vector3i] = []
	for c in characters:
		if not c.is_idle(): continue
		var p := c.plan_dig_path(target) if digging else world_grid.find_path(c.cell, target)
		if not p.is_empty() and (best == null or p.size() < best_path.size()):
			best = c
			best_path = p
	if best == null: return false
	best.start_task("dig" if digging else "move", target, best_path)
	return true

# Night action: the idle character with the shortest path to an entrance goes out to forage.
# Returns that character, or null if nobody can go.
func send_forager() -> GameCharacter:
	var best: GameCharacter = null
	var best_path: Array[Vector3i] = []
	for c in characters:
		if not c.is_idle(): continue
		for entrance in world_grid.entrances:
			var p := world_grid.find_path(c.cell, entrance)
			if not p.is_empty() and (best == null or p.size() < best_path.size()):
				best = c
				best_path = p
	if best:
		best.start_task("forage", best_path[-1], best_path)
	return best

func get_alive_characters() -> Array[GameCharacter]:
	var alive: Array[GameCharacter] = []
	for c in characters:
		if c.is_alive:
			alive.append(c)
	return alive

func _is_reserved(target: Vector3i) -> bool:
	for c in characters:
		if c.current_task == "dig" and c.target_cell == target:
			return true
	return false

func _process(_delta: float):
	for c in characters:
		c.visible = (c.is_alive or c.show_corpse) and not c.is_away and (c.is_player_controlled or c.cell.y >= view_layer)
