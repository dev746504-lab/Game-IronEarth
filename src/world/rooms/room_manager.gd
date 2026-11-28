class_name RoomManager
extends Node3D

# Room placement: pick a type → tap to move a ghost (green = OK, red = not) → confirm.

@export var world_grid: WorldGrid

# shortcut: one coloured block + name per room; Phase 9 replaces with real props (stove, rice sacks, hammocks)
const ROOM_COLORS: Dictionary = {
	Constants.RoomType.KITCHEN:  Color("#b5652e"),
	Constants.RoomType.STORAGE:  Color("#8b6a3e"),
	Constants.RoomType.SLEEPING: Color("#556b3a"),
}

var view_layer: int = 0
var placing_type: int = -1   # -1 = not placing
var ghost_origin: Vector3i = WorldGrid.INVALID_CELL
var _ghost: MeshInstance3D
var _ghost_material: StandardMaterial3D
var _room_visuals: Array[Node3D] = []

func _ready():
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_material.no_depth_test = true  # stay visible when the spot is still solid soil
	_ghost = MeshInstance3D.new()
	_ghost.mesh = BoxMesh.new()
	_ghost.material_override = _ghost_material
	_ghost.visible = false
	add_child(_ghost)

func can_place(origin: Vector3i, room_type: int) -> bool:
	# Rooms are underground only: a dug layer-0 area is an open pit, not a room
	return origin.y >= 1 \
		and world_grid.can_build_room(origin, room_type) \
		and GameManager.can_afford(Constants.ROOM_DATA[room_type]["cost"])

func place(origin: Vector3i, room_type: int) -> bool:
	if not can_place(origin, room_type): return false
	GameManager.spend(Constants.ROOM_DATA[room_type]["cost"])
	world_grid.build_room(origin, room_type)
	_spawn_visual(origin, room_type)
	return true

# Loading a save: no cost, no checks beyond the grid's own.
func restore_room(origin: Vector3i, room_type: int):
	if world_grid.build_room(origin, room_type):
		_spawn_visual(origin, room_type)

# [[x, y, z, type], ...]
func get_save_data() -> Array:
	var result := []
	for v in _room_visuals:
		var o: Vector3i = v.get_meta("origin")
		result.append([o.x, o.y, o.z, v.get_meta("room_type")])
	return result

func begin_placement(room_type: int):
	placing_type = room_type
	ghost_origin = WorldGrid.INVALID_CELL
	_ghost.visible = false

func cancel_placement():
	placing_type = -1
	ghost_origin = WorldGrid.INVALID_CELL
	_ghost.visible = false

func is_placing() -> bool:
	return placing_type != -1

# Centres the ghost on the tapped cell. Returns whether the room could be placed there.
func preview_at(cell: Vector3i) -> bool:
	var size: Vector2i = Constants.ROOM_DATA[placing_type]["size"]
	ghost_origin = cell - Vector3i(size.x / 2, 0, size.y / 2)
	var c := Constants.CELL_SIZE
	(_ghost.mesh as BoxMesh).size = Vector3(size.x * c, c, size.y * c) * 0.98
	_ghost.position = _footprint_centre(ghost_origin, size)
	var ok := can_place(ghost_origin, placing_type)
	_ghost_material.albedo_color = Color(0.2, 0.9, 0.3, 0.35) if ok else Color(0.9, 0.2, 0.2, 0.35)
	_ghost.visible = true
	return ok

func confirm_placement() -> bool:
	if not is_placing() or ghost_origin == WorldGrid.INVALID_CELL: return false
	if not place(ghost_origin, placing_type): return false
	cancel_placement()
	return true

func set_view_layer(layer: int):
	view_layer = layer
	for v in _room_visuals:
		v.visible = v.get_meta("layer") >= layer

func _footprint_centre(origin: Vector3i, size: Vector2i) -> Vector3:
	var c := Constants.CELL_SIZE
	return world_grid.cell_to_world(origin) + Vector3((size.x - 1) * c / 2.0, 0, (size.y - 1) * c / 2.0)

func _spawn_visual(origin: Vector3i, room_type: int):
	var data: Dictionary = Constants.ROOM_DATA[room_type]
	var size: Vector2i = data["size"]
	var c := Constants.CELL_SIZE
	var root := Node3D.new()
	root.position = _footprint_centre(origin, size) - Vector3(0, c / 2.0, 0)  # floor level
	root.set_meta("layer", origin.y)
	root.set_meta("room_type", room_type)
	root.set_meta("origin", origin)

	var block := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(size.x * c * 0.5, 0.5, size.y * c * 0.5)
	var material := StandardMaterial3D.new()
	material.albedo_color = ROOM_COLORS[room_type]
	box.material = material
	block.mesh = box
	block.position.y = 0.25
	root.add_child(block)

	var label := Label3D.new()
	label.text = data["name"]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0006
	label.font_size = 44
	label.outline_size = 10
	label.modulate = Color(1.0, 0.85, 0.4)  # rooms in amber, people in white
	label.position.y = 0.75
	root.add_child(label)

	add_child(root)
	_room_visuals.append(root)
	root.visible = origin.y >= view_layer

func get_room_count() -> int:
	return _room_visuals.size()

func count_rooms(room_type: int) -> int:
	var n := 0
	for v in _room_visuals:
		if v.get_meta("room_type") == room_type:
			n += 1
	return n
