class_name LootManager
extends Node3D

# Things to pick up on the surface in Play mode: rice sacks (food), water jars, scrap piles.
# A new set appears every morning.
# shortcut: coloured boxes; Phase 9 replaces with real props

const SPOTS_PER_DAY: int = 6
const PICKUP_RANGE: float = 1.8
const LABEL_RANGE: float = 8.0
const PICKUP_EXPOSURE: float = 3.0
const KINDS: Dictionary = {
	"food":  { "name": "Bao gạo",   "color": Color(0.75, 0.68, 0.5) },
	"water": { "name": "Lu nước",   "color": Color(0.35, 0.3, 0.25) },
	"scrap": { "name": "Phế liệu",  "color": Color(0.4, 0.42, 0.45) },
}

var world_grid: WorldGrid
var cover: SurfaceCover
var survival: SurvivalManager
var spots: Array[Node3D] = []

func _ready():
	EventBus.day_changed.connect(func(_d): respawn())

func respawn():
	for s in spots:
		s.queue_free()
	spots.clear()
	var max_x := Constants.GRID_WIDTH * Constants.CELL_SIZE + SurfaceScenery.PADDY_WIDTH
	var max_z := Constants.GRID_LENGTH * Constants.CELL_SIZE
	while spots.size() < SPOTS_PER_DAY:
		var p := Vector3(randf_range(2.0, max_x), 0.0, randf_range(2.0, max_z - 2.0))
		if world_grid.is_walkable(world_grid.world_to_cell(p - Vector3(0, 0.1, 0))):
			continue  # not on top of an entrance hole
		if cover and cover.blocked(p):
			continue  # not inside a rock / hut / bush
		_spawn(p, KINDS.keys()[spots.size() % KINDS.size()])

func _spawn(p: Vector3, kind: String):
	var spot := Node3D.new()
	spot.position = p
	spot.set_meta("kind", kind)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.55, 0.45, 0.4)
	var material := StandardMaterial3D.new()
	material.albedo_color = KINDS[kind]["color"]
	box.material = material
	mesh.mesh = box
	mesh.position.y = 0.225
	spot.add_child(mesh)
	var label := Label3D.new()
	label.text = KINDS[kind]["name"]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0006
	label.font_size = 40
	label.outline_size = 10
	label.position.y = 0.9
	label.visible = false
	spot.add_child(label)
	add_child(spot)
	spots.append(spot)

# Labels show only when the player is near (it's dark; no glowing markers)
func update_labels(player_pos: Vector3):
	for s in spots:
		s.get_child(1).visible = s.position.distance_to(player_pos) < LABEL_RANGE

func nearest_in_range(player_pos: Vector3) -> Node3D:
	var best: Node3D = null
	for s in spots:
		var d := s.position.distance_to(player_pos)
		if d < PICKUP_RANGE and (best == null or d < best.position.distance_to(player_pos)):
			best = s
	return best

# Returns a short description of what was found.
func collect(spot: Node3D) -> String:
	var kind: String = spot.get_meta("kind")
	var text := ""
	match kind:
		"food":
			var n := randf_range(12.0, 22.0)
			survival.modify(Constants.Stat.FOOD, n)
			text = "+%d lương thực" % n
		"water":
			var n := randf_range(18.0, 28.0)
			survival.modify(Constants.Stat.WATER, n)
			text = "+%d nước" % n
		"scrap":
			var metal := randi_range(2, 5)
			var wire := randi_range(1, 3)
			GameManager.add("metal", metal)
			GameManager.add("wire", wire)
			text = "+%d kim loại, +%d dây" % [metal, wire]
	survival.modify(Constants.Stat.EXPOSURE, PICKUP_EXPOSURE)
	spots.erase(spot)
	spot.queue_free()
	return text
