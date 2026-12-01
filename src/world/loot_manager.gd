class_name LootManager
extends Node3D

# Supplies lying on the ground in Play mode ("Nhặt" within PICKUP_RANGE): rice sacks, water jars, scrap,
# ammo crates, first-aid bags, grenade boxes, bamboo bundles, dud bombs to strip for explosive, fallen
# parachutes. A fresh set every morning — some of it close to the enemy strongholds still standing (ammo
# and grenades mostly: rich and dangerous) — and a killed soldier sometimes leaves his ammo behind.
# Each kind has its own small prop; names show only up close (night: no glowing markers).

const SPOTS_PER_DAY: int = 12
const NEAR_CAMPS: float = 0.33       # share of the daily spots placed around open enemy camps
const DROP_CHANCE: float = 0.4       # a killed soldier leaves an ammo crate
const PICKUP_RANGE: float = 1.8
const LABEL_RANGE: float = 8.0
const PICKUP_EXPOSURE: float = 3.0
const MEDKIT_HEAL: float = 35.0
const KINDS: Dictionary = {
	"food":    { "name": "Bao gạo",          "weight": 3 },
	"water":   { "name": "Lu nước",          "weight": 3 },
	"scrap":   { "name": "Phế liệu",         "weight": 2 },
	"ammo":    { "name": "Hòm đạn",          "weight": 2 },
	"medkit":  { "name": "Túi cứu thương",   "weight": 1 },
	"grenade": { "name": "Hòm lựu đạn",      "weight": 1 },
	"bamboo":  { "name": "Bó tre",           "weight": 2 },
	"dud":     { "name": "Bom lép",          "weight": 1, "exposure": 6.0 },  # banging it open is loud
	"cloth":   { "name": "Dù rơi",           "weight": 1 },
}
const CAMP_KINDS: Array[String] = ["ammo", "ammo", "grenade", "medkit", "food"]

var world_grid: WorldGrid
var cover: SurfaceCover
var survival: SurvivalManager
var camps: EnemyCamps
var spots: Array[Node3D] = []

func _ready():
	EventBus.day_changed.connect(func(_d): respawn())
	EventBus.enemy_killed.connect(func(e):
		if e.global_position.y > -0.5 and randf() < DROP_CHANCE:
			_spawn(Vector3(e.global_position.x, 0.0, e.global_position.z), "ammo"))

func respawn():
	for s in spots:
		s.queue_free()
	spots.clear()
	var max_x := Constants.GRID_WIDTH * Constants.CELL_SIZE + (SurfaceScenery.PADDY_WIDTH if Zones.current()["water_walkable"] else 0.0)
	var max_z := Constants.GRID_LENGTH * Constants.CELL_SIZE
	var open_camps: Array[Vector3] = []
	if camps:
		for i in EnemyCamps.CAMPS.size():
			if not camps.captured[i]:
				open_camps.append(EnemyCamps.CAMPS[i]["pos"])
	var near_camps := roundi(SPOTS_PER_DAY * NEAR_CAMPS) if not open_camps.is_empty() else 0
	var tries := 0
	while spots.size() < SPOTS_PER_DAY and tries < 400:
		tries += 1
		var by_camp := spots.size() < near_camps
		var p: Vector3
		if by_camp:  # outside the sandbags, within sight of them
			var a := randf() * TAU
			p = open_camps.pick_random() + Vector3(cos(a), 0, sin(a)) * randf_range(11.0, 22.0)
		else:
			p = Vector3(randf_range(2.0, max_x), 0.0, randf_range(2.0, max_z - 2.0))
		if world_grid.is_walkable(world_grid.world_to_cell(p - Vector3(0, 0.1, 0))):
			continue  # not on top of an entrance hole
		if cover and cover.blocked(p):
			continue  # not inside a rock / hut / bush
		_spawn(p, CAMP_KINDS.pick_random() if by_camp else _random_kind())

func _random_kind() -> String:
	var total := 0
	for k in KINDS: total += KINDS[k]["weight"]
	var roll := randi() % total
	for k in KINDS:
		roll -= KINDS[k]["weight"]
		if roll < 0: return k
	return "food"

func _spawn(p: Vector3, kind: String):
	var spot := Node3D.new()
	spot.position = p
	spot.rotation.y = randf() * TAU
	spot.set_meta("kind", kind)
	spot.add_child(_prop(kind))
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
	spot.set_meta("label", label)
	add_child(spot)
	spots.append(spot)

# Labels show only when the player is near (it's dark; no glowing markers)
func update_labels(player_pos: Vector3):
	for s in spots:
		s.get_meta("label").visible = s.position.distance_to(player_pos) < LABEL_RANGE

func nearest_in_range(player_pos: Vector3) -> Node3D:
	var best: Node3D = null
	for s in spots:
		var d := s.position.distance_to(player_pos)
		if d < PICKUP_RANGE and (best == null or d < best.position.distance_to(player_pos)):
			best = s
	return best

# Returns a short description of what was found. `who` = the one picking it up (first aid).
func collect(spot: Node3D, who: GameCharacter = null) -> String:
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
		"ammo":
			var n := randi_range(8, 15)
			survival.modify(Constants.Stat.AMMO, n)
			text = "+%d đạn" % n
		"medkit":
			if who:
				who.heal(MEDKIT_HEAL)
			text = "+%d máu (%s)" % [MEDKIT_HEAL, who.stats.display_name if who else "đội"]
		"grenade":
			var n := randi_range(1, 2)
			GameManager.add("grenade", n)
			text = "+%d lựu đạn" % n
		"bamboo":
			var b := randi_range(4, 8)
			var w := randi_range(2, 4)
			GameManager.add("bamboo", b)
			GameManager.add("wood", w)
			text = "+%d tre, +%d gỗ" % [b, w]
		"dud":
			var g := randi_range(3, 5)
			GameManager.add("gunpowder", g)
			GameManager.add("metal", 2)
			text = "Tháo bom lép: +%d thuốc nổ, +2 kim loại" % g
		"cloth":
			var c := randi_range(3, 6)
			GameManager.add("cloth", c)
			GameManager.add("wire", 2)
			text = "+%d vải dù, +2 dây" % c
	survival.modify(Constants.Stat.EXPOSURE, KINDS[kind].get("exposure", PICKUP_EXPOSURE))
	spots.erase(spot)
	spot.queue_free()
	return text

# --- Props (simple shapes, real materials) ---

func _prop(kind: String) -> Node3D:
	var root := Node3D.new()
	match kind:
		"food":  # rice sack, tied at the neck
			_capsule(root, 0.22, 0.6, Vector3(0, 0.22, 0), Basis(Vector3.FORWARD, PI / 2), _mat(Color(0.78, 0.7, 0.52)))
			_cyl(root, 0.05, 0.05, 0.08, Vector3(0.33, 0.24, 0), Basis(Vector3.FORWARD, PI / 2), _mat(Color(0.5, 0.42, 0.3)))
		"water":  # glazed earthenware jar
			var jar := SphereMesh.new()
			jar.radius = 0.24
			jar.height = 0.5
			_mesh(root, jar, Vector3(0, 0.25, 0), Basis(), _mat(Color(0.33, 0.24, 0.17), 0.35))
			_cyl(root, 0.11, 0.13, 0.08, Vector3(0, 0.52, 0), Basis(), _mat(Color(0.3, 0.22, 0.15), 0.35))
		"scrap":  # twisted sheet metal and a broken frame
			var steel := _mat(Color(0.38, 0.36, 0.34), 0.6, 0.7)
			var rust := _mat(Color(0.45, 0.26, 0.14), 0.9)
			_box(root, Vector3(0.6, 0.04, 0.4), Vector3(0, 0.05, 0), Basis(Vector3.RIGHT, 0.2), steel)
			_box(root, Vector3(0.35, 0.05, 0.3), Vector3(0.1, 0.14, 0.05), Basis(Vector3.FORWARD, 0.5), rust)
			_cyl(root, 0.025, 0.025, 0.7, Vector3(-0.1, 0.1, -0.1), Basis(Vector3.FORWARD, 1.3), steel)
		"ammo":  # olive wooden crate with metal bands
			var olive := _mat(Color(0.3, 0.32, 0.18))
			var band := _mat(Color(0.2, 0.2, 0.2), 0.5, 0.6)
			_box(root, Vector3(0.6, 0.3, 0.35), Vector3(0, 0.15, 0), Basis(), olive)
			for x in [-0.2, 0.2]:
				_box(root, Vector3(0.04, 0.31, 0.36), Vector3(x, 0.15, 0), Basis(), band)
		"medkit":  # white canvas bag with a red cross
			_box(root, Vector3(0.4, 0.22, 0.28), Vector3(0, 0.11, 0), Basis(), _mat(Color(0.85, 0.84, 0.78)))
			_box(root, Vector3(0.16, 0.01, 0.05), Vector3(0, 0.226, 0), Basis(), _mat(Color(0.75, 0.08, 0.06)))
			_box(root, Vector3(0.05, 0.01, 0.16), Vector3(0, 0.226, 0), Basis(), _mat(Color(0.75, 0.08, 0.06)))
		"grenade":  # small box, a couple of grenades on the lid
			_box(root, Vector3(0.4, 0.22, 0.3), Vector3(0, 0.11, 0), Basis(), _mat(Color(0.35, 0.3, 0.18)))
			for x in [-0.08, 0.08]:
				var g := SphereMesh.new()
				g.radius = 0.05
				g.height = 0.12
				_mesh(root, g, Vector3(x, 0.28, 0), Basis(), _mat(Color(0.2, 0.24, 0.15)))
		"bamboo":  # bundle of cut bamboo, tied
			var green := _mat(Color(0.48, 0.55, 0.25))
			for k in 7:
				var off := Vector3(0, 0.06 + (k % 3) * 0.08, (k - 3) * 0.075)
				_cyl(root, 0.035, 0.035, 1.6, off, Basis(Vector3.FORWARD, PI / 2), green)
			_cyl(root, 0.17, 0.17, 0.05, Vector3(0.4, 0.14, 0), Basis(Vector3.FORWARD, PI / 2), _mat(Color(0.4, 0.3, 0.18)))
		"dud":  # an unexploded bomb half in the dirt, tail fins up
			var shell := _mat(Color(0.3, 0.32, 0.28), 0.5, 0.5)
			_capsule(root, 0.17, 0.9, Vector3(0, 0.12, 0), Basis(Vector3.FORWARD, PI / 2 - 0.25), shell)
			for k in 4:
				_box(root, Vector3(0.02, 0.18, 0.18), Vector3(0.5, 0.25, 0), Basis(Vector3.RIGHT, PI / 4 * k), shell)
		"cloth":  # a parachute lying crumpled, cords trailing
			var silk := _mat(Color(0.78, 0.8, 0.72))
			var dome := SphereMesh.new()
			dome.radius = 0.8
			dome.height = 0.18  # slumped flat
			dome.is_hemisphere = true
			_mesh(root, dome, Vector3.ZERO, Basis(), silk)
			for k in 4:
				_cyl(root, 0.006, 0.006, 1.2, Vector3(1.4, 0.02, (k - 1.5) * 0.15), Basis(Vector3.FORWARD, PI / 2), _mat(Color(0.3, 0.3, 0.28)))
	return root

static func _mat(color: Color, roughness: float = 0.9, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m

static func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, basis: Basis, material: Material):
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.transform = Transform3D(basis, at)
	parent.add_child(mi)

static func _box(parent: Node3D, size: Vector3, at: Vector3, basis: Basis, material: Material):
	var b := BoxMesh.new()
	b.size = size
	_mesh(parent, b, at, basis, material)

static func _cyl(parent: Node3D, top: float, bottom: float, height: float, at: Vector3, basis: Basis, material: Material):
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = 8
	_mesh(parent, c, at, basis, material)

static func _capsule(parent: Node3D, radius: float, height: float, at: Vector3, basis: Basis, material: Material):
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = height
	c.radial_segments = 10
	c.rings = 3
	_mesh(parent, c, at, basis, material)
