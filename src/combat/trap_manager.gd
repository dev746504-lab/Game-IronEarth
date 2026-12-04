class_name TrapManager
extends Node3D

# Surface traps placed in Play mode, triggered when an enemy steps within reach.
# Punji pit: damage + bleeding. Tripwire grenade: explosion.
# shortcut: flat placeholder meshes; Phase 9 replaces with real props

const PLACE_DISTANCE: float = 1.4   # in front of the player
const TRIGGER_RADIUS: float = 1.0
const BLEED_SECONDS: float = 4.0
const TRIPWIRE_RADIUS: float = 3.5
const MINE_RADIUS: float = 3.0

var spawner: EnemySpawner
var combat: CombatManager
var world_grid: WorldGrid
var traps: Array[Node3D] = []

# Returns a status message.
func place(type: int, player: GameCharacter, forward: Vector3) -> String:
	var data: Dictionary = Constants.TRAP_DATA[type]
	if not player.is_on_surface(): return "Chỉ đặt bẫy trên mặt đất"
	var pos := player.global_position + Vector3(forward.x, 0, forward.z).normalized() * PLACE_DISTANCE
	pos.y = 0.0
	if world_grid.is_walkable(world_grid.world_to_cell(pos - Vector3(0, 0.1, 0))):
		return "Không đặt bẫy trên cửa hầm"
	if not GameManager.spend(data["cost"]):
		return "Cần %s" % GameManager.cost_text(data["cost"])
	_spawn(type, pos)
	return "Đã đặt %s" % data["name"]

# [[type, x, y, z], ...]
func get_save_data() -> Array:
	var result := []
	for t in traps:
		result.append([t.get_meta("type"), t.position.x, t.position.y, t.position.z])
	return result

func _spawn(type: int, pos: Vector3):
	var trap := Node3D.new()
	trap.position = pos
	trap.set_meta("type", type)
	var mesh := MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	var material := StandardMaterial3D.new()
	if type == Constants.TrapType.MINE:
		var disc := CylinderMesh.new()  # a buried disc: just its top shows
		disc.top_radius = 0.3
		disc.bottom_radius = 0.3
		disc.height = 0.06
		material.albedo_color = Color(0.2, 0.22, 0.14)
		disc.material = material
		box = null
		mesh.mesh = disc
	elif type == Constants.TrapType.PUNJI:
		box.size = Vector3(1.0, 0.04, 1.0)  # covered pit: a slightly darker patch
		material.albedo_color = Color(0.22, 0.18, 0.12)
	else:
		box.size = Vector3(1.6, 0.03, 0.03)  # wire between two stakes
		material.albedo_color = Color(0.5, 0.5, 0.45)
	if box:
		box.material = material
		mesh.mesh = box
	mesh.position.y = 0.03 if type != Constants.TrapType.TRIPWIRE else 0.15
	trap.add_child(mesh)
	add_child(trap)
	traps.append(trap)

func _physics_process(_delta: float):
	for trap in traps.duplicate():
		for e in spawner.enemies:
			var d := Vector2(e.global_position.x - trap.position.x, e.global_position.z - trap.position.z).length()
			if d < TRIGGER_RADIUS:
				_trigger(trap, e)
				break

func _trigger(trap: Node3D, e: Enemy):
	var type: int = trap.get_meta("type")
	var data: Dictionary = Constants.TRAP_DATA[type]
	traps.erase(trap)
	EventBus.trap_triggered.emit(trap, e)
	if type == Constants.TrapType.PUNJI:
		e.apply_bleed(BLEED_SECONDS)
		e.take_damage(data["damage"])
	elif type == Constants.TrapType.MINE:
		combat.explode(trap.position, data["damage"], MINE_RADIUS)
	else:
		combat.explode(trap.position, data["damage"], TRIPWIRE_RADIUS)
	trap.queue_free()
