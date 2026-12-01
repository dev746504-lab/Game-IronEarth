class_name EnemyCamps
extends Node3D

# The enemy's strongholds at the tree line — west, north, south: where their patrols, sweeps and hunts
# come from. Each is a sandbag ring with a tent and a flag, held by a garrison topped up every morning.
# Capture: no enemy alive within CLEAR_RADIUS, and one of ours (the player or a squad mate) within
# HOLD_RADIUS of the flag for HOLD_SECONDS (progress drains while that isn't so). A captured camp is ours:
# the enemy no longer comes in from that side (EnemySpawner asks open_sides()), its stores go to the
# squad, the flag changes. All three captured = the whole area liberated: an early win.

const CAMPS: Array[Dictionary] = [
	{ "name": "Cứ điểm Tây", "side": "west", "pos": Vector3(-24, 0, 32) },
	{ "name": "Cứ điểm Bắc", "side": "north", "pos": Vector3(32, 0, -24) },
	{ "name": "Cứ điểm Nam", "side": "south", "pos": Vector3(32, 0, 88) },
]
const POST_RADIUS: float = 9.0      # garrison walks around inside this
const CLEAR_RADIUS: float = 15.0    # no living enemy this close to capture
const HOLD_RADIUS: float = 6.0
const HOLD_SECONDS: float = 8.0
const ZONE_RADIUS: float = 25.0     # shown as ours on the map once taken
const STORES := { "ammo": 20.0, "food": 15.0, "grenade": 1 }
const CAPTURE_MORALE: float = 20.0

var spawner: EnemySpawner
var squad: SquadManager
var survival: SurvivalManager
var captured: Array[bool] = [false, false, false]
var progress: Array[float] = [0.0, 0.0, 0.0]
var _flags: Array[MeshInstance3D] = []
var _red: StandardMaterial3D
var _enemy_flag: StandardMaterial3D

func _ready():
	_red = StandardMaterial3D.new()
	_red.albedo_color = Color(0.8, 0.08, 0.06)
	_enemy_flag = StandardMaterial3D.new()
	_enemy_flag.albedo_color = Color(0.3, 0.33, 0.2)
	for i in CAMPS.size():
		_build(i)

static func garrison_size(day: int) -> int:
	return 6 if day >= 8 else (5 if day >= 5 else 4)

func open_sides() -> Array[String]:
	var sides: Array[String] = []
	for i in CAMPS.size():
		if not captured[i]:
			sides.append(CAMPS[i]["side"])
	return sides

func all_captured() -> bool:
	return not captured.has(false)

# Within a held (uncaptured) camp's ground?
func camp_at(p: Vector3) -> int:
	for i in CAMPS.size():
		if _flat(p, CAMPS[i]["pos"]) < CLEAR_RADIUS:
			return i
	return -1

# Each morning: uncaptured camps are brought back up to strength
func reinforce(day: int):
	for i in CAMPS.size():
		if captured[i]: continue
		var have := spawner.enemies.filter(func(e): return e.hp > 0.0 and e.post_camp == i).size()
		for k in garrison_size(day) - have:
			if spawner.room_left() <= 0: return
			var a := randf() * TAU
			var e := spawner.spawn(Constants.EnemyType.INFANTRY, CAMPS[i]["pos"] + Vector3(cos(a), 0, sin(a)) * randf_range(2.0, POST_RADIUS) + Vector3(0, 0.1, 0))
			e.post_camp = i
			e.waypoint = e.pick_waypoint()

func _physics_process(delta: float):
	if spawner == null or squad == null: return
	for i in CAMPS.size():
		if captured[i]: continue
		var flag_at: Vector3 = CAMPS[i]["pos"]
		var defended := spawner.enemies.any(func(e): return e.hp > 0.0 and _flat(e.global_position, flag_at) < CLEAR_RADIUS)
		var held := false
		for c in squad.characters:
			if c.is_alive and not c.is_away and c.global_position.y > -0.5 and _flat(c.global_position, flag_at) < HOLD_RADIUS:
				held = true
		var before := progress[i]
		if held and not defended:
			progress[i] = minf(HOLD_SECONDS, progress[i] + delta)
		else:
			progress[i] = maxf(0.0, progress[i] - delta * 0.5)
		if progress[i] >= HOLD_SECONDS:
			capture(i)
		elif progress[i] > 0.0 and int(progress[i] * 4) != int(before * 4):
			EventBus.camp_progress.emit(i, progress[i] / HOLD_SECONDS)

func capture(i: int):
	if captured[i]: return
	captured[i] = true
	progress[i] = HOLD_SECONDS
	_raise_our_flag(i)
	if survival:
		survival.modify(Constants.Stat.AMMO, STORES["ammo"])
		survival.modify(Constants.Stat.FOOD, STORES["food"])
		survival.modify(Constants.Stat.MORALE, CAPTURE_MORALE)
	GameManager.add("grenade", STORES["grenade"])
	EventBus.camp_captured.emit(i)
	if all_captured():
		EventBus.game_over.emit(true)  # the whole area liberated

# Loading a save: taken camps without the rewards
func restore(flags: Array):
	for i in mini(flags.size(), CAMPS.size()):
		if flags[i]:
			captured[i] = true
			_raise_our_flag(i)

func _raise_our_flag(i: int):
	_flags[i].material_override = _red
	_flags[i].get_meta("star").visible = true

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

# --- Look: sandbag ring (gap towards the clearing), tent, flag pole ---

func _build(i: int):
	var camp := StaticBody3D.new()
	camp.position = CAMPS[i]["pos"]
	add_child(camp)
	var cloth := WorldRenderer.make_soil_material("brown_mud_dry")
	cloth.albedo_color = Color(1.25, 1.15, 0.9)
	var to_clearing := (Vector3(32, 0, 32) - camp.position).normalized()
	var gap := atan2(to_clearing.x, to_clearing.z)
	for k in 14:  # ring segments, leaving a gate facing the clearing
		var a := TAU * k / 14
		if absf(wrapf(a - gap, -PI, PI)) < 0.35: continue
		var seg := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(2.6, 0.9, 0.5)
		seg.mesh = box
		seg.material_override = cloth
		var at := Vector3(sin(a), 0, cos(a)) * 7.0 + Vector3(0, 0.45, 0)
		seg.transform = Transform3D(Basis(Vector3.UP, a + PI / 2), at)
		camp.add_child(seg)
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = box.size
		shape.shape = bs
		shape.transform = seg.transform
		camp.add_child(shape)
	var tent := MeshInstance3D.new()  # ridge tent: a prism
	var prism := PrismMesh.new()
	prism.size = Vector3(3.2, 1.9, 4.0)
	tent.mesh = prism
	var canvas := StandardMaterial3D.new()
	canvas.albedo_color = Color(0.32, 0.34, 0.22)
	canvas.roughness = 1.0
	tent.material_override = canvas
	tent.position = Vector3(-2.2, 0.95, -1.5)
	camp.add_child(tent)
	var tent_shape := CollisionShape3D.new()
	var tb := BoxShape3D.new()
	tb.size = Vector3(2.6, 1.6, 4.0)
	tent_shape.shape = tb
	tent_shape.position = Vector3(-2.2, 0.8, -1.5)
	camp.add_child(tent_shape)
	var pole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.04
	cyl.bottom_radius = 0.05
	cyl.height = 6.0
	pole.mesh = cyl
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.3, 0.25, 0.2)
	pole.material_override = wood
	pole.position = Vector3(1.5, 3.0, 1.0)
	camp.add_child(pole)
	var flag := MeshInstance3D.new()
	var cloth_flag := BoxMesh.new()
	cloth_flag.size = Vector3(1.5, 1.0, 0.03)
	flag.mesh = cloth_flag
	flag.material_override = _enemy_flag
	flag.position = Vector3(2.3, 5.4, 1.0)
	camp.add_child(flag)
	var star := MeshInstance3D.new()  # shown once the flag is ours
	var star_mesh := SphereMesh.new()
	star_mesh.radius = 0.17
	star_mesh.height = 0.05
	star.mesh = star_mesh
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.85, 0.1)
	gold.emission_enabled = true
	gold.emission = Color(0.5, 0.4, 0.0)
	star.material_override = gold
	star.rotation.x = PI / 2
	star.position = Vector3(0, 0, 0.03)
	flag.add_child(star)
	star.visible = false
	_flags.append(flag)
	flag.set_meta("star", star)
