extends Node

# Global game state: resource inventory (MVP). Day/stats arrive in Phase 4.

signal resources_changed()

const RESOURCE_NAMES: Dictionary = {
	"wood": "gỗ", "bamboo": "tre", "metal": "kim loại", "clay": "đất sét",
	"cloth": "vải", "wire": "dây", "gunpowder": "thuốc nổ", "grenade": "lựu đạn",
}
# Enough for a storage room or sleeping quarters; the kitchen needs clay from digging first.
const STARTING_RESOURCES: Dictionary = {
	"wood": 80, "bamboo": 20, "metal": 10, "clay": 20, "cloth": 10, "wire": 0, "gunpowder": 0, "grenade": 2,
}
# Digging some soils yields material (GDD: clay "can be used to craft items")
const DIG_YIELD: Dictionary = {
	Constants.SoilType.CLAY: { "clay": 2 },
}

var resources: Dictionary = {}
var mesh_cache: Dictionary = {}  # Humanoid meshes by look + colour (built once per kind)

# Low-spec mode: on when the GPU is a software renderer (e.g. the iOS Simulator's OpenGL), or forced
# with the DIADAO_LOW_SPEC=1 environment variable. Turns off shadows, glow, the HDR sky and foliage,
# and renders 3D at half resolution — ugly, but playable where full quality can't render at all.
var low_spec: bool = false

# Memorial wall: fallen fighters across all playthroughs (GDD). Only games started from the main menu
# record (so tests and scenes run on their own don't write to the player's memorial).
var record_memorial: bool = false
var memorial_path: String = "user://memorial.json"

func _ready():
	low_spec = RenderingServer.get_video_adapter_name().contains("Software") \
		or OS.get_environment("DIADAO_LOW_SPEC") == "1"
	if low_spec:
		print("Low-spec mode on (%s)" % RenderingServer.get_video_adapter_name())
	reset()
	EventBus.cell_dug.connect(_on_cell_dug)

func reset():
	resources = STARTING_RESOURCES.duplicate()
	resources_changed.emit()

func can_afford(cost: Dictionary) -> bool:
	for key in cost:
		if resources.get(key, 0) < cost[key]:
			return false
	return true

func spend(cost: Dictionary) -> bool:
	if not can_afford(cost): return false
	for key in cost:
		resources[key] -= cost[key]
	resources_changed.emit()
	return true

func add(key: String, amount: int):
	resources[key] = resources.get(key, 0) + amount
	resources_changed.emit()

func cost_text(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for key in cost:
		parts.append("%d %s" % [cost[key], RESOURCE_NAMES.get(key, key)])
	return ", ".join(parts)

func load_memorial() -> Array:
	if not FileAccess.file_exists(memorial_path): return []
	var data = JSON.parse_string(FileAccess.get_file_as_string(memorial_path))
	return data if data is Array else []

# Appends one fallen fighter. Written to a temp file then renamed, so a crash can't wipe the wall.
func add_fallen(entry: Dictionary):
	if not record_memorial: return
	var wall := load_memorial()
	wall.append(entry)
	var tmp := memorial_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Memorial write failed: %s" % FileAccess.get_open_error())
		return
	f.store_string(JSON.stringify(wall))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(memorial_path))

func _on_cell_dug(_pos: Vector3i, soil_type: int):
	var gain: Dictionary = DIG_YIELD.get(soil_type, {})
	for key in gain:
		add(key, gain[key])
