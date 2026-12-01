class_name WorldGrid
extends Node3D

# Cell (x, y, z): x/z horizontal, y = depth layer (0 = surface layer, grows downward).
const INVALID_CELL := Vector3i(-1, -1, -1)
const NEIGHBOR_OFFSETS: Array[Vector3i] = [
	Vector3i(1, 0, 0), Vector3i(-1, 0, 0),
	Vector3i(0, 1, 0), Vector3i(0, -1, 0),
	Vector3i(0, 0, 1), Vector3i(0, 0, -1),
]

var width: int = Constants.GRID_WIDTH     # x
var length: int = Constants.GRID_LENGTH   # z
var layers: int = Constants.GRID_LAYERS   # y
var cells: Array = []                     # flat, index = _index(pos) -> CellInfo
var map_seed: int = 0                     # saved, so undug soil regenerates identically on load
var astar := AStar3D.new()                # underground pathfinding over dug cells
var underground_dug_count: int = 0        # dug cells on layers >= 1 (air needs 1 opening per 10)
var entrances: Array[Vector3i] = []       # dug layer-0 cells = openings to the surface

class CellInfo:
	var soil_type: int = Constants.SoilType.SOFT
	var is_reinforced: bool = false
	var reinforcement_days: int = 0  # days until collapse if unreinforced
	var room_type: int = -1          # -1 = no room
	var room_origin: Vector3i = Vector3i(-1, -1, -1)
	var has_trap: int = -1           # TrapType or -1
	var oxygen_level: float = 100.0
	var is_entrance: bool = false
	var is_flooded: bool = false

# Called by GameWorld (not _ready): the seed must be known first (new game: randi(), load: saved seed).
func generate(seed_value: int):
	map_seed = seed_value
	# Two noise fields: `vein` picks the secondary soil, `pocket` places rare pockets (rock, laterite)
	var vein := FastNoiseLite.new()
	vein.seed = seed_value
	vein.frequency = 0.09
	var pocket := FastNoiseLite.new()
	pocket.seed = seed_value + 1
	pocket.frequency = 0.14
	var remap: Dictionary = Zones.current()["soil_remap"]
	cells.resize(width * length * layers)
	astar.clear()
	underground_dug_count = 0
	entrances.clear()
	for y in layers:
		for z in length:
			for x in width:
				var cell := CellInfo.new()
				if y == 0:
					cell.soil_type = Constants.SoilType.SURFACE
				else:
					cell.soil_type = _soil_for(y, vein.get_noise_3d(x, y * 4, z), pocket.get_noise_3d(x, y * 4, z))
					cell.soil_type = remap.get(cell.soil_type, cell.soil_type)  # the zone's ground (mud, basalt…)
				cells[_index(Vector3i(x, y, z))] = cell

# Noise values are in [-1, 1]. Shallow = soft earth with clay veins and roots; middle = laterite
# (the real Củ Chi advantage) with clay/soft veins; deep = laterite and rock.
func _soil_for(depth: int, vein: float, pocket: float) -> int:
	if depth <= 2:
		if depth == 1 and vein < -0.35: return Constants.SoilType.ROOT
		if pocket > 0.45: return Constants.SoilType.LATERITE
		if vein > 0.25: return Constants.SoilType.CLAY
		return Constants.SoilType.SOFT
	elif depth <= 4:
		if pocket > 0.45: return Constants.SoilType.ROCK
		if vein > 0.3: return Constants.SoilType.CLAY
		if vein < -0.35: return Constants.SoilType.SOFT
		return Constants.SoilType.LATERITE
	else:
		if vein > 0.1: return Constants.SoilType.ROCK
		if pocket > 0.5: return Constants.SoilType.CLAY
		return Constants.SoilType.LATERITE

func _index(pos: Vector3i) -> int:
	return pos.x + pos.z * width + pos.y * width * length

func is_valid(pos: Vector3i) -> bool:
	return pos.x >= 0 and pos.x < width and pos.z >= 0 and pos.z < length and pos.y >= 0 and pos.y < layers

func get_cell(pos: Vector3i) -> CellInfo:
	if not is_valid(pos): return null
	return cells[_index(pos)]

func get_neighbors(pos: Vector3i) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	for offset in NEIGHBOR_OFFSETS:
		if is_valid(pos + offset):
			result.append(pos + offset)
	return result

# World-space centre of a cell. The surface layer's top face sits at world y = 0.
func cell_to_world(pos: Vector3i) -> Vector3:
	var c := Constants.CELL_SIZE
	return Vector3((pos.x + 0.5) * c, -(pos.y + 0.5) * c, (pos.z + 0.5) * c)

# Cell containing a world point. Above ground gives layer -1 (not a valid cell).
func world_to_cell(p: Vector3) -> Vector3i:
	var c := Constants.CELL_SIZE
	return Vector3i(floori(p.x / c), floori(-p.y / c), floori(p.z / c))

func get_dug_cells() -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	for y in layers:
		for z in length:
			for x in width:
				var pos := Vector3i(x, y, z)
				if is_walkable(pos):
					result.append(pos)
	return result

# --- Pathfinding (underground only; surface movement uses physics/navmesh in later phases) ---

func is_walkable(pos: Vector3i) -> bool:
	return is_valid(pos) and cells[_index(pos)].soil_type == Constants.SoilType.TUNNEL

func find_path(from: Vector3i, to: Vector3i) -> Array[Vector3i]:
	var result: Array[Vector3i] = []
	if not is_walkable(from) or not is_walkable(to): return result
	for p in astar.get_point_path(_index(from), _index(to)):
		result.append(Vector3i(p))
	return result

# --- Digging (two steps: query time, then complete after the character's timer) ---

func get_dig_time(pos: Vector3i) -> float:
	"""Returns dig time in seconds, or -1 if not diggable. Does not modify the cell."""
	var cell := get_cell(pos)
	if cell == null or not Constants.SOIL_DATA.has(cell.soil_type): return -1.0
	return Constants.SOIL_DATA[cell.soil_type]["dig_time"]

func dig_cell(pos: Vector3i) -> bool:
	"""Call when the dig timer finishes. Returns false if the cell is no longer diggable."""
	if get_dig_time(pos) < 0: return false
	var cell := get_cell(pos)
	var original_soil := cell.soil_type
	if original_soil == Constants.SoilType.SOFT and not cell.is_reinforced:
		cell.reinforcement_days = 5
	_open_cell(pos, original_soil == Constants.SoilType.SURFACE)
	EventBus.cell_dug.emit(pos, original_soil)  # original soil → per-soil dig sound
	return true

# Loading a save: re-open a dug cell silently (no signal, no dig yield). Call before rendering.
func restore_dug_cell(pos: Vector3i, is_entrance: bool, is_reinforced: bool, reinforcement_days: int):
	var cell := get_cell(pos)
	if cell == null or cell.soil_type == Constants.SoilType.TUNNEL: return
	cell.is_reinforced = is_reinforced
	cell.reinforcement_days = reinforcement_days
	_open_cell(pos, is_entrance)

func _open_cell(pos: Vector3i, is_entrance: bool):
	var cell := get_cell(pos)
	cell.soil_type = Constants.SoilType.TUNNEL
	cell.is_entrance = is_entrance
	if is_entrance:
		entrances.append(pos)
	else:
		underground_dug_count += 1
	var id := _index(pos)
	astar.add_point(id, Vector3(pos))
	for n in get_neighbors(pos):
		if is_walkable(n):
			astar.connect_points(id, _index(n))

# --- Rooms (footprint on x/z, one layer) ---

func can_build_room(pos: Vector3i, room_type: int) -> bool:
	var size: Vector2i = Constants.ROOM_DATA[room_type]["size"]
	for x in range(pos.x, pos.x + size.x):
		for z in range(pos.z, pos.z + size.y):
			var cell := get_cell(Vector3i(x, pos.y, z))
			if cell == null or cell.soil_type != Constants.SoilType.TUNNEL or cell.room_type != -1:
				return false
	return true

func build_room(pos: Vector3i, room_type: int) -> bool:
	if not can_build_room(pos, room_type): return false
	var size: Vector2i = Constants.ROOM_DATA[room_type]["size"]
	for x in range(pos.x, pos.x + size.x):
		for z in range(pos.z, pos.z + size.y):
			var cell := get_cell(Vector3i(x, pos.y, z))
			cell.room_type = room_type
			cell.room_origin = pos
	EventBus.room_built.emit(pos, room_type)
	return true
