class_name TileGrid
extends Node2D

# Internal data: 2D array of TileInfo
var grid: Array[Array] = []  # grid[x][y] -> TileInfo
var width: int = Constants.GRID_WIDTH
var height: int = Constants.GRID_HEIGHT
var map_seed: int = 0              # saved, so undug soil regenerates identically on load
var astar := AStarGrid2D.new()     # pathfinding over walkable tiles

# Named TileInfo, not TileData: TileData is a built-in Godot class.
class TileInfo:
	var soil_type: int = Constants.SoilType.SOFT
	var is_dug: bool = false
	var is_reinforced: bool = false
	var reinforcement_days: int = 0  # days until collapse if unreinforced
	var room_type: int = -1          # -1 = no room
	var room_origin: Vector2i = Vector2i(-1, -1)  # top-left of room this tile belongs to
	var has_trap: int = -1           # TrapType or -1
	var oxygen_level: float = 100.0
	var is_entrance: bool = false
	var is_flooded: bool = false

# Called by GameWorld (not _ready): children's _ready runs before the parent's,
# and the seed must be known first (new game: randi(), load: saved seed).
func generate(seed_value: int):
	map_seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	grid.resize(width)
	for x in range(width):
		grid[x] = []
		grid[x].resize(height)
		for y in range(height):
			var tile = TileInfo.new()
			if y < Constants.SURFACE_Y:
				tile.soil_type = Constants.SoilType.SKY
				tile.is_dug = true
			elif y == Constants.SURFACE_Y:
				tile.soil_type = Constants.SoilType.SURFACE
			else:
				tile.soil_type = _random_soil_for_depth(y, rng.randf())
			grid[x][y] = tile
	_setup_astar()

func _random_soil_for_depth(y: int, roll: float) -> int:
	var depth = y - Constants.SURFACE_Y
	# Shallow: more soft earth
	# Deep: more laterite and rock
	if depth < 5:
		if roll < 0.5: return Constants.SoilType.SOFT
		if roll < 0.75: return Constants.SoilType.CLAY
		if roll < 0.9: return Constants.SoilType.ROOT
		return Constants.SoilType.LATERITE
	elif depth < 15:
		if roll < 0.3: return Constants.SoilType.SOFT
		if roll < 0.6: return Constants.SoilType.LATERITE
		if roll < 0.8: return Constants.SoilType.CLAY
		return Constants.SoilType.ROCK
	else:
		if roll < 0.4: return Constants.SoilType.LATERITE
		if roll < 0.7: return Constants.SoilType.ROCK
		return Constants.SoilType.CLAY

# --- Pathfinding (AStarGrid2D, no navmesh baking) ---

func _setup_astar():
	astar.region = Rect2i(0, 0, width, height)
	astar.cell_size = Vector2(Constants.TILE_SIZE, Constants.TILE_SIZE)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.update()
	for x in range(width):
		for y in range(height):
			var pos = Vector2i(x, y)
			astar.set_point_solid(pos, not is_walkable(pos))

# Walkable = dug tunnel, or the air row directly on top of the surface
# (side view: characters must not walk through the sky).
func is_walkable(pos: Vector2i) -> bool:
	if not _is_valid(pos): return false
	return grid[pos.x][pos.y].soil_type == Constants.SoilType.TUNNEL or pos.y == Constants.SURFACE_Y - 1

func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if not is_walkable(from) or not is_walkable(to): return []
	return astar.get_id_path(from, to)

# --- Digging (two steps: query time, then complete after the character's timer) ---

func get_dig_time(pos: Vector2i) -> float:
	"""Returns dig time in seconds, or -1 if not diggable. Does not modify the tile."""
	if not _is_valid(pos): return -1.0
	var tile = grid[pos.x][pos.y]
	if tile.is_dug or not Constants.SOIL_DATA.has(tile.soil_type): return -1.0
	return Constants.SOIL_DATA[tile.soil_type]["dig_time"]

func dig_tile(pos: Vector2i) -> bool:
	"""Call when the dig timer finishes. Returns false if the tile is no longer diggable."""
	if get_dig_time(pos) < 0: return false
	var tile = grid[pos.x][pos.y]
	var original_soil = tile.soil_type
	tile.is_dug = true
	tile.soil_type = Constants.SoilType.TUNNEL
	tile.is_entrance = original_soil == Constants.SoilType.SURFACE

	# Collapse timer for soft earth (check the ORIGINAL soil, not TUNNEL)
	if original_soil == Constants.SoilType.SOFT and not tile.is_reinforced:
		tile.reinforcement_days = 5

	astar.set_point_solid(pos, false)
	EventBus.tile_dug.emit(pos, original_soil)  # original soil → per-soil dig sound
	return true

func can_build_room(pos: Vector2i, room_type: int) -> bool:
	var room = Constants.ROOM_DATA[room_type]
	var size = room["size"]
	for x in range(pos.x, pos.x + size.x):
		for y in range(pos.y, pos.y + size.y):
			if not _is_valid(Vector2i(x, y)): return false
			if grid[x][y].soil_type != Constants.SoilType.TUNNEL: return false
			if grid[x][y].room_type != -1: return false
	return true

func build_room(pos: Vector2i, room_type: int) -> bool:
	if not can_build_room(pos, room_type): return false
	var room = Constants.ROOM_DATA[room_type]
	var size = room["size"]
	for x in range(pos.x, pos.x + size.x):
		for y in range(pos.y, pos.y + size.y):
			grid[x][y].room_type = room_type
			grid[x][y].room_origin = pos
	EventBus.room_built.emit(pos, room_type)
	return true

func get_tile(pos: Vector2i) -> TileInfo:
	if not _is_valid(pos): return null
	return grid[pos.x][pos.y]

func _is_valid(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < width and pos.y >= 0 and pos.y < height

func get_dug_tiles() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for x in range(width):
		for y in range(height):
			if grid[x][y].soil_type == Constants.SoilType.TUNNEL:
				result.append(Vector2i(x, y))
	return result

func get_neighbors(pos: Vector2i) -> Array[Vector2i]:
	var neighbors: Array[Vector2i] = []
	for offset in [Vector2i(0,-1), Vector2i(0,1), Vector2i(-1,0), Vector2i(1,0)]:
		var neighbor = pos + offset
		if _is_valid(neighbor):
			neighbors.append(neighbor)
	return neighbors
