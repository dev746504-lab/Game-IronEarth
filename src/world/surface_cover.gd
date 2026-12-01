class_name SurfaceCover
extends Node3D

# The open ground around the tunnels, made to be fought over: short grass everywhere, tall cogon-grass
# patches and bushes to hide in (crouched inside one, enemies see you at a third of the range —
# conceals()), and solid cover that stops bullets and sight: rocks, fallen logs, bomb-crater rims,
# sandbag emplacements, ruined huts, haystacks, lone trees. Fixed, seeded layout.
# A dug surface cell clears its plants, and solid cover on it or next to it (so entrances stay
# climbable): clear_cell(), on EventBus.cell_dug and via sync() after a world is generated/loaded.

const AREA := Rect2(-30, -30, 124, 124)   # x, z: the walkable surface the player sees up close
const PADDY := Rect2(66, -2, 40, 68)      # flooded, stays open
const GRASS_SPACING: float = 0.6
const TILE: float = 16.0                  # one MultiMesh per tile so off-screen grass is culled
const GRASS_RANGE: float = 40.0
const TALL_RANGE: float = 70.0
const CONCEAL_SIGHT_FACTOR: float = 0.35  # crouched inside tall grass / a bush

var scenery: SurfaceScenery
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _taken: Array[Vector3] = []     # footprints (x, z, radius) of everything placed
var _patches: Array[Vector3] = []   # concealment circles (x, z, radius)
var _cell_instances := {}           # Vector2i grid cell -> Array of [MultiMesh, index]
var _cell_props := {}               # Vector2i grid cell -> Array[Node3D] (solid cover)
var _cell_patches := {}             # Vector2i grid cell -> Array[Vector3]
var _bark: StandardMaterial3D
var _straw: StandardMaterial3D

func _ready():
	EventBus.cell_dug.connect(func(pos: Vector3i, _soil: int): clear_cell(pos))

func build(low_spec: bool):
	_rng.seed = 21
	_noise.seed = 5
	_noise.frequency = 0.06
	_bark = StandardMaterial3D.new()
	_bark.albedo_color = Color(0.27, 0.21, 0.15)
	_bark.roughness = 1.0
	_straw = StandardMaterial3D.new()
	_straw.albedo_color = Color(0.62, 0.5, 0.27)
	_straw.roughness = 1.0
	# Solid cover first (grass keeps out of its footprint), then the soft hiding places
	for i in 4: _hut()
	for i in 9: _crater()
	for i in 6: _sandbags()
	for i in 28: _rock()
	for i in 12: _log()
	for i in 8: _haystack()
	for i in 30: _tree()
	_bushes(90)
	_tall_grass(35)
	if not low_spec:
		_short_grass()

# --- Queries ---

func conceals(p: Vector3) -> bool:
	for q in _patches:
		if Vector2(p.x - q.x, p.z - q.y).length() < q.z:
			return true
	return false

func blocked(p: Vector3) -> bool:
	for t in _taken:
		if Vector2(p.x - t.x, p.z - t.y).length() < t.z:
			return true
	return false

# --- Digging clears the ground ---

func sync(grid: WorldGrid):
	for z in grid.length:
		for x in grid.width:
			if grid.is_walkable(Vector3i(x, 0, z)):
				clear_cell(Vector3i(x, 0, z))

func clear_cell(c: Vector3i):
	if c.y != 0: return
	var k := Vector2i(c.x, c.z)
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0))
	for e in _cell_instances.get(k, []):
		e[0].set_instance_transform(e[1], gone)
	_cell_instances.erase(k)
	for p in _cell_patches.get(k, []):
		_patches.erase(p)
	_cell_patches.erase(k)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for n in _cell_props.get(k + Vector2i(dx, dz), []):
				if is_instance_valid(n):
					n.queue_free()
			_cell_props.erase(k + Vector2i(dx, dz))

static func _cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / Constants.CELL_SIZE), floori(z / Constants.CELL_SIZE))

static func _in_grid(k: Vector2i) -> bool:
	return k.x >= 0 and k.y >= 0 and k.x < Constants.GRID_WIDTH and k.y < Constants.GRID_LENGTH

# --- Placement ---

func _spot(radius: float, region: Rect2 = AREA) -> Vector2:
	for i in 60:
		var p := Vector2(_rng.randf_range(region.position.x, region.end.x), _rng.randf_range(region.position.y, region.end.y))
		if _clear(p, radius):
			return p
	return Vector2.INF

func _clear(p: Vector2, radius: float) -> bool:
	if not AREA.grow(-radius).has_point(p) or PADDY.grow(radius).has_point(p): return false
	# Enemies walk in from just outside the grid's west / north / south edges (EnemySpawner.edge_point)
	if absf(p.x + 6.0) < radius + 2.0 and p.y > -8.0 and p.y < 72.0: return false
	if absf(p.y + 6.0) < radius + 2.0 and p.x > -8.0 and p.x < 72.0: return false
	if absf(p.y - 70.0) < radius + 2.0 and p.x > -8.0 and p.x < 72.0: return false
	for c in EnemyCamps.CAMPS:  # the strongholds' ground stays clear
		if p.distance_to(Vector2(c["pos"].x, c["pos"].z)) < radius + 10.0: return false
	for t in _taken:
		if p.distance_to(Vector2(t.x, t.y)) < radius + t.z + 0.8: return false
	return true

# Adds a solid prop at p (ground level) and records the grid cells its footprint touches
func _place(node: Node3D, p: Vector2, radius: float):
	node.position = Vector3(p.x, node.position.y, p.y)
	add_child(node)
	_taken.append(Vector3(p.x, p.y, radius))
	var a := _cell_of(p.x - radius, p.y - radius)
	var b := _cell_of(p.x + radius, p.y + radius)
	for z in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			var k := Vector2i(x, z)
			if _in_grid(k):
				if not _cell_props.has(k): _cell_props[k] = []
				_cell_props[k].append(node)

func _add_patch(p: Vector2, radius: float):
	var q := Vector3(p.x, p.y, radius)
	_patches.append(q)
	_taken.append(q)
	var k := _cell_of(p.x, p.y)
	if _in_grid(k):
		if not _cell_patches.has(k): _cell_patches[k] = []
		_cell_patches[k].append(q)

static func _mesh(parent: Node3D, mesh: Mesh, material: Material, xform := Transform3D()) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = material
	m.transform = xform
	parent.add_child(m)
	return m

static func _shape(body: StaticBody3D, shape: Shape3D, xform := Transform3D()):
	var s := CollisionShape3D.new()
	s.shape = shape
	s.transform = xform
	body.add_child(s)

static func _box(size: Vector3) -> BoxShape3D:
	var b := BoxShape3D.new()
	b.size = size
	return b

# Copies a primitive with its vertices transformed (bakes non-uniform scale, so collision can match)
static func _bake(mesh: PrimitiveMesh, xform: Transform3D) -> ArrayMesh:
	var arrays := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		verts[i] = xform * verts[i]
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = null
	arrays[Mesh.ARRAY_TANGENT] = null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var st := SurfaceTool.new()
	st.create_from(am, 0)
	st.generate_normals()
	return st.commit()

# --- Solid cover ---

func _rock():
	var r := _rng.randf_range(0.6, 1.5)
	var p := _spot(r)
	if p == Vector2.INF: return
	var sphere := SphereMesh.new()
	sphere.radius = r
	sphere.height = r * 1.5
	sphere.radial_segments = 12
	sphere.rings = 7
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var off := _rng.randf() * 1000.0
	for i in verts.size():  # lumpy boulder: displace by position, so seam vertices stay together
		var v := verts[i]
		verts[i] = v * (1.0 + 0.32 * _noise.get_noise_3d(v.x * 9.0 + off, v.y * 9.0, v.z * 9.0) * 2.0)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = null
	arrays[Mesh.ARRAY_TANGENT] = null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var st := SurfaceTool.new()
	st.create_from(am, 0)
	st.generate_normals()
	var mesh := st.commit()
	var body := StaticBody3D.new()
	body.position.y = r * 0.35  # partly buried
	body.rotation.y = _rng.randf() * TAU
	_mesh(body, mesh, WorldRenderer.make_soil_material("rock_05"))
	_shape(body, mesh.create_convex_shape())
	_place(body, p, r)

func _log():
	var r := _rng.randf_range(0.28, 0.4)
	var length := _rng.randf_range(3.0, 5.0)
	var p := _spot(length / 2.0)
	if p == Vector2.INF: return
	var cyl := CylinderMesh.new()
	cyl.top_radius = r * 0.85
	cyl.bottom_radius = r
	cyl.height = length
	cyl.radial_segments = 8
	var body := StaticBody3D.new()
	body.position.y = r * 0.9
	body.rotation.y = _rng.randf() * TAU
	var lying := Transform3D(Basis(Vector3.FORWARD, PI / 2), Vector3.ZERO)
	_mesh(body, cyl, _bark, lying)
	var shape := CylinderShape3D.new()
	shape.radius = r
	shape.height = length
	_shape(body, shape, lying)
	_place(body, p, length / 2.0)

# Old bomb crater: a raised ring of thrown-up earth around scorched ground — a crouched player inside is hidden
func _crater():
	var p := _spot(3.4)
	if p == Vector2.INF: return
	var torus := TorusMesh.new()
	torus.inner_radius = 1.2
	torus.outer_radius = 3.4
	torus.rings = 20
	torus.ring_segments = 8
	var rim := _bake(torus, Transform3D(Basis.from_scale(Vector3(1.0, 0.75, 1.0)), Vector3.ZERO))
	var body := StaticBody3D.new()
	_mesh(body, rim, WorldRenderer.make_soil_material("brown_mud_dry"))
	_shape(body, rim.create_trimesh_shape())
	var floor_disc := CylinderMesh.new()
	floor_disc.top_radius = 2.4
	floor_disc.bottom_radius = 2.4
	floor_disc.height = 0.04
	_mesh(body, floor_disc, WorldRenderer.make_soil_material("forest_floor"), Transform3D(Basis(), Vector3(0, 0.02, 0)))
	_place(body, p, 3.4)

# U of stacked sandbags, open on one side, about waist high when crouched
func _sandbags():
	var p := _spot(2.2)
	if p == Vector2.INF: return
	var bag := CapsuleMesh.new()
	bag.radius = 0.17
	bag.height = 0.6
	bag.radial_segments = 8
	bag.rings = 2
	var bag_mesh := _bake(bag, Transform3D(Basis(Vector3.FORWARD, PI / 2).scaled(Vector3(1.0, 0.55, 1.0)), Vector3.ZERO))
	var cloth := WorldRenderer.make_soil_material("brown_mud_dry")
	cloth.albedo_color = Color(1.25, 1.15, 0.9)
	var body := StaticBody3D.new()
	body.position.y = 0.0
	body.rotation.y = _rng.randf() * TAU
	var xforms: Array[Transform3D] = []
	var side := 3.2
	for wall in 3:  # back, left, right
		var along := Vector3.RIGHT if wall == 0 else Vector3.BACK
		var centre := Vector3(0, 0, -side / 2) if wall == 0 else Vector3((-1 if wall == 1 else 1) * side / 2, 0, 0)
		var wall_basis := Basis() if wall == 0 else Basis(Vector3.UP, PI / 2)
		for row in 5:
			var n := 6
			for i in n:
				var t := (i + 0.5 + (0.5 if row % 2 else 0.0)) / n - 0.5
				if t > 0.5: continue
				var pos := centre + along * t * side + Vector3(0, 0.1 + row * 0.18, 0)
				xforms.append(Transform3D(wall_basis.rotated(Vector3.UP, _rng.randf_range(-0.08, 0.08)), pos))
		_shape(body, _box(Vector3(side, 0.95, 0.4)), Transform3D(wall_basis, centre + Vector3(0, 0.48, 0)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bag_mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = cloth
	body.add_child(mmi)
	_place(body, p, 2.4)

# Bombed-out farmhouse: broken mud walls (a door gap, one side mostly gone) and the thatch roof slumped against them
func _hut():
	var p := _spot(3.4)
	if p == Vector2.INF: return
	var mud := WorldRenderer.make_soil_material("brown_mud_dry")
	mud.albedo_color = Color(1.35, 1.15, 0.85)  # sun-dried daub, lighter than the ground
	var body := StaticBody3D.new()
	body.rotation.y = _rng.randf() * TAU
	var w := 4.0
	var l := 5.0
	var t := 0.3
	var walls := [  # centre, length, along x?
		[Vector3(0, 0, -l / 2), w, true], [Vector3(0, 0, l / 2), w, true],
		[Vector3(-w / 2, 0, 0), l, false], [Vector3(w / 2, 0, 0), l, false]]
	var broken := _rng.randi() % 4
	for wi in walls.size():
		var centre: Vector3 = walls[wi][0]
		var length: float = walls[wi][1]
		var along_x: bool = walls[wi][2]
		var pieces := 3
		for k in pieces:
			if wi == 1 and k == 1: continue  # door gap
			var h := _rng.randf_range(0.5, 0.9) if wi == broken else _rng.randf_range(1.1, 2.0)
			var seg := length / pieces
			var off := (k + 0.5) * seg - length / 2
			var size := Vector3(seg, h, t) if along_x else Vector3(t, h, seg)
			var pos := centre + (Vector3(off, 0, 0) if along_x else Vector3(0, 0, off)) + Vector3(0, h / 2, 0)
			var box := BoxMesh.new()
			box.size = size
			_mesh(body, box, mud, Transform3D(Basis(), pos))
			_shape(body, _box(size), Transform3D(Basis(), pos))
	# Corner posts, some snapped
	for cx in [-1, 1]:
		for cz in [-1, 1]:
			var h := _rng.randf_range(1.0, 2.6)
			var post := CylinderMesh.new()
			post.top_radius = 0.09
			post.bottom_radius = 0.11
			post.height = h
			post.radial_segments = 6
			_mesh(body, post, _bark, Transform3D(Basis(), Vector3(cx * w / 2, h / 2, cz * l / 2)))
	# Slumped roof: one edge on the ground, the other resting on a wall top
	var roof_size := Vector3(w + 0.6, 0.25, 3.2)
	var roof_xf := Transform3D(Basis(Vector3.RIGHT, 0.45), Vector3(0, 0.75, 1.0))
	var roof := BoxMesh.new()
	roof.size = roof_size
	_mesh(body, roof, _straw, roof_xf)
	_shape(body, _box(roof_size), roof_xf)
	_place(body, p, 3.4)

func _haystack():
	var p := _spot(1.4, Rect2(40, -10, 26, 84))  # by the paddy
	if p == Vector2.INF: return
	var stack := CylinderMesh.new()
	stack.top_radius = 0.25
	stack.bottom_radius = 1.3
	stack.height = 2.3
	stack.radial_segments = 10
	stack.rings = 3
	var body := StaticBody3D.new()
	body.position.y = 1.15
	_mesh(body, stack, _straw)
	var shape := CylinderShape3D.new()
	shape.radius = 1.0
	shape.height = 2.3
	_shape(body, shape)
	_place(body, p, 1.4)

func _tree():
	var p := _spot(1.0)
	if p == Vector2.INF: return
	var s := _rng.randf_range(0.7, 1.2)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.15 * s
	trunk.bottom_radius = 0.28 * s
	trunk.height = 7.0 * s
	trunk.radial_segments = 6
	var body := StaticBody3D.new()
	_mesh(body, trunk, _bark, Transform3D(Basis(), Vector3(0, 3.5 * s, 0)))
	var shape := CylinderShape3D.new()
	shape.radius = 0.25 * s
	shape.height = 7.0 * s
	_shape(body, shape, Transform3D(Basis(), Vector3(0, 3.5 * s, 0)))
	var canopy := _canopy_mesh()
	_mesh(body, canopy, null, Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(0, 4.8 * s, 0)))
	_place(body, p, 0.6)

var _canopy: ArrayMesh
func _canopy_mesh() -> ArrayMesh:
	if _canopy == null:
		_canopy = scenery._cross_cards(6.0, 4.5, 3)
		_canopy.surface_set_material(0, scenery._foliage_material(scenery._paint_leaves(), Color(0.75, 0.9, 0.7), 0.25))
	return _canopy

# --- Plants (MultiMesh per tile; instances on a dug cell are hidden) ---

func _scatter(mesh: Mesh, xforms: Array[Transform3D], range_end: float):
	var tiles := {}
	for t in xforms:
		var key := Vector2i(floori(t.origin.x / TILE), floori(t.origin.z / TILE))
		if not tiles.has(key):
			tiles[key] = [] as Array[Transform3D]
		tiles[key].append(t)
	for key in tiles:
		var node := scenery._add_multimesh(mesh, tiles[key])
		node.visibility_range_end = range_end
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if range_end <= GRASS_RANGE else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var list: Array[Transform3D] = tiles[key]
		for i in list.size():
			var k := _cell_of(list[i].origin.x, list[i].origin.z)
			if _in_grid(k):
				if not _cell_instances.has(k): _cell_instances[k] = []
				_cell_instances[k].append([node.multimesh, i])

func _bushes(count: int):
	var mesh := scenery._cross_cards(1.8, 1.5, 3)
	mesh.surface_set_material(0, scenery._foliage_material(scenery._paint_leaves(), Color(0.85, 1.0, 0.75), 0.06))
	var xforms: Array[Transform3D] = []
	for i in count:
		var s := _rng.randf_range(0.8, 1.3)
		var p := _spot(0.9 * s)
		if p == Vector2.INF: continue
		xforms.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, -0.1, p.y)))
		_add_patch(p, 0.9 * s)
	_scatter(mesh, xforms, TALL_RANGE)

# Cogon grass (cỏ tranh): head-high when crouched, in patches a few metres across
func _tall_grass(count: int):
	var mesh := scenery._cross_cards(1.1, 1.5, 3)
	mesh.surface_set_material(0, scenery._foliage_material(scenery._paint_blades(), Color(1.0, 0.95, 0.6), 0.14))
	var xforms: Array[Transform3D] = []
	for i in count:
		var radius := _rng.randf_range(2.0, 4.5)
		var p := _spot(radius)
		if p == Vector2.INF: continue
		_add_patch(p, radius)
		var x := -radius
		while x <= radius:
			var z := -radius
			while z <= radius:
				var q := Vector2(x, z) + Vector2(_rng.randf_range(-0.2, 0.2), _rng.randf_range(-0.2, 0.2))
				if q.length() < radius:
					var s := _rng.randf_range(0.8, 1.25)
					xforms.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x + q.x, 0.0, p.y + q.y)))
				z += 0.6
			x += 0.6
	_scatter(mesh, xforms, TALL_RANGE)

func _short_grass():
	var mesh := scenery._cross_cards(1.0, 0.38, 2)
	mesh.surface_set_material(0, scenery._foliage_material(_paint_grass(), Color.WHITE, 0.06))
	var xforms: Array[Transform3D] = []
	var x := AREA.position.x
	while x < AREA.end.x:
		var z := AREA.position.y
		while z < AREA.end.y:
			var p := Vector2(x + _rng.randf_range(-0.35, 0.35), z + _rng.randf_range(-0.35, 0.35))
			if _noise.get_noise_2d(p.x, p.y) > -0.25 and not PADDY.has_point(p) and not blocked(Vector3(p.x, 0, p.y)):
				var s := _rng.randf_range(0.7, 1.3)
				xforms.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, 0.0, p.y)))
			z += GRASS_SPACING
		x += GRASS_SPACING
	_scatter(mesh, xforms, GRASS_RANGE)

# Wild grass: many thin blades across the whole card, yellow-green, little dark at the base
static func _paint_grass() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for b in 70:
		var base_x := rng.randf_range(6, 122)
		var tip_x := base_x + rng.randf_range(-18, 18)
		var top := rng.randf_range(10, 80)
		var col := Color(0.34, 0.47, 0.16).lerp(Color(0.55, 0.55, 0.25), rng.randf() * 0.6)
		for y in range(int(top), size):
			var t := (size - y) / (size - top)
			var cx := lerpf(base_x, tip_x, t * t)
			var shade := lerpf(0.75, 1.05, t)
			for x in range(int(cx - 1.2 * (1.0 - t * 0.7)), int(cx + 1.2 * (1.0 - t * 0.7)) + 1):
				if x >= 0 and x < size:
					img.set_pixel(x, y, Color(col.r * shade, col.g * shade, col.b * shade, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
