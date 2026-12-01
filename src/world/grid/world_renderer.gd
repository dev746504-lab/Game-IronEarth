class_name WorldRenderer
extends Node3D

# Builds the earth as meshes from WorldGrid: only faces that are actually exposed (tunnel walls, floors,
# ceilings, the map edge, and each layer's top "cap"). Every face is a 3×3 grid whose vertices are pushed
# around by noise sampled at their world position — shared vertices move identically, so the surface
# stays watertight while tunnels look hand-dug instead of boxy. Collision uses the same meshes.
#
# Per layer, per 8×8-cell chunk: a "walls" mesh (tunnels + edge, always shown for layers at/below the
# cutaway) and a "caps" mesh (tops of solid cells under solid ground, shown only for the cutaway layer;
# layer 0's caps are the ground surface). Digging rebuilds only the chunks around the cell.

@export var world_grid: WorldGrid

# CC0 PBR textures from Poly Haven (see assets/textures/CREDITS.md), mapped in world space (triplanar)
const TEXTURE_DIR: String = "res://assets/textures/polyhaven/"
const SOIL_TEXTURES: Dictionary = {
	Constants.SoilType.SURFACE:  "leafy_grass",
	Constants.SoilType.SOFT:     "excavated_soil_wall",
	Constants.SoilType.LATERITE: "red_laterite_soil_stones",
	Constants.SoilType.CLAY:     "brown_mud_dry",
	Constants.SoilType.ROCK:     "rock_05",
	Constants.SoilType.ROOT:     "forest_floor",
}
const TEXTURE_REPEAT_METRES: float = 4.0
const CHUNK: int = 8               # cells per chunk side
const SUBDIV: int = 3              # face grid resolution (must be the same for every face: no cracks)
const DISPLACE_H: float = 0.22     # metres of horizontal roughness
const DISPLACE_V: float = 0.06     # vertical roughness (kept small: floors stay walkable/flat enough)
const NOISE_FREQUENCY: float = 0.45

# Face directions in grid terms (grid y grows downward): outward normal, then world-space U, V with
# U × V = the world-space outward normal (Godot front faces are clockwise; see _add_face)
const FACES: Array = [
	[Vector3i(1, 0, 0),  Vector3(0, 1, 0), Vector3(0, 0, 1)],
	[Vector3i(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3i(0, 0, 1),  Vector3(1, 0, 0), Vector3(0, 1, 0)],
	[Vector3i(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
	[Vector3i(0, -1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],  # top
	[Vector3i(0, 1, 0),  Vector3(1, 0, 0), Vector3(0, 0, 1)],  # bottom
]

var view_layer: int = 0
# Deepest layer drawn below the cutaway: tunnels are enclosed in earth, so layers far below the one you
# look at (or stand in) can't be seen — skipping them saves most of the earth's draw calls.
const LAYERS_BELOW_VISIBLE: int = 2
var focus_layer: int = -1   # Play mode: the player's layer (−1 = command cutaway rules)
var _materials: Dictionary = {}       # soil -> material
var _noise := FastNoiseLite.new()
var _displacement: Dictionary = {}    # lattice point -> Vector3 (cache)
var _walls: Dictionary = {}           # Vector3i(chunk_x, layer, chunk_z) -> MeshInstance3D
var _caps: Dictionary = {}            # same key -> MeshInstance3D (built lazily)
var _bodies: Dictionary = {}          # same key -> StaticBody3D (walls, + caps on layer 0)

func _ready():
	EventBus.cell_dug.connect(_on_cell_dug)
	for soil in SOIL_TEXTURES:
		_materials[soil] = make_soil_material(SOIL_TEXTURES[soil])
	_materials[Constants.SoilType.SURFACE] = SurfaceScenery.ground_material()  # the zone's ground

static func make_soil_material(texture_id: String) -> StandardMaterial3D:
	var path := TEXTURE_DIR + texture_id + "/" + texture_id
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path + "_diff_1k.jpg")
	if not GameManager.low_spec:  # 3 triplanar lookups per map: normal + roughness triple the per-pixel cost
		m.normal_enabled = true
		m.normal_texture = load(path + "_nor_gl_1k.jpg")
		m.roughness_texture = load(path + "_rough_1k.jpg")
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / TEXTURE_REPEAT_METRES
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

# Called by GameWorld after world_grid.generate() (and after restoring a save)
func render_full_grid():
	_noise.seed = world_grid.map_seed
	_noise.frequency = NOISE_FREQUENCY
	_noise.fractal_octaves = 2
	_displacement.clear()
	for key in _walls.keys() + _caps.keys():
		_free_chunk(key)
	for y in world_grid.layers:
		for cz in _chunks_z():
			for cx in _chunks_x():
				_build(Vector3i(cx, y, cz), false)
	set_view_layer(view_layer)

func set_view_layer(layer: int):
	view_layer = clampi(layer, 0, world_grid.layers - 1)
	for cz in _chunks_z():
		for cx in _chunks_x():
			for y in [0, view_layer]:  # layer 0 caps = the ground (always needed for collision)
				if not _caps.has(Vector3i(cx, y, cz)):
					_build(Vector3i(cx, y, cz), true)
	var lo := view_layer
	var hi := view_layer + LAYERS_BELOW_VISIBLE
	if focus_layer >= 0:  # walking around: the player's layer and its neighbours (surface = layers 0–1)
		lo = maxi(0, focus_layer - 1)
		hi = focus_layer + 1
	for key in _walls:
		_walls[key].visible = key.y >= lo and key.y <= hi
	for key in _caps:
		_caps[key].visible = key.y == view_layer

# Play mode: follow the player's depth (call when it changes)
func set_focus_layer(layer: int):
	if layer != focus_layer:
		focus_layer = layer
		set_view_layer(view_layer)

func _on_cell_dug(pos: Vector3i, _soil_type: int):
	var keys := {}
	for p in [pos] + world_grid.get_neighbors(pos):
		keys[Vector3i(p.x / CHUNK, p.y, p.z / CHUNK)] = true
	for key in keys:
		_build(key, false)
		if _caps.has(key):
			_build(key, true)
	set_view_layer(view_layer)

# --- Building ---

func _build(key: Vector3i, caps: bool):
	var tools := {}  # soil -> SurfaceTool
	var y := key.y
	for z in range(key.z * CHUNK, mini((key.z + 1) * CHUNK, world_grid.length)):
		for x in range(key.x * CHUNK, mini((key.x + 1) * CHUNK, world_grid.width)):
			var pos := Vector3i(x, y, z)
			var soil: int = world_grid.get_cell(pos).soil_type
			if not SOIL_TEXTURES.has(soil):  # dug: no faces of its own…
				if not caps:
					_edge_faces(tools, pos)  # …except where there's no earth cell beyond to close it off
				continue
			for face in FACES:
				var kind := _face_kind(pos, face[0])
				if kind == "" or (kind == "cap") != caps: continue
				if not tools.has(soil):
					tools[soil] = SurfaceTool.new()
					tools[soil].begin(Mesh.PRIMITIVE_TRIANGLES)
				_add_face(tools[soil], pos, face)
	var mesh := ArrayMesh.new()
	for soil in tools:
		var st: SurfaceTool = tools[soil]
		st.index()
		st.generate_normals()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _materials[soil])
	var store := _caps if caps else _walls
	if store.has(key):
		store[key].queue_free()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if caps and y > 0:  # cutaway caps are just the cut surface: no need to cast shadows (saves draw calls)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	store[key] = mi
	if not caps or y == 0:
		_rebuild_body(key)

# "wall" = always-visible surface (tunnel faces, map edge), "cap" = top of a solid cell under solid
# ground (only seen in the cutaway; layer 0's caps are the ground), "" = hidden.
func _face_kind(pos: Vector3i, dir: Vector3i) -> String:
	var n := pos + dir
	if dir.y == -1:  # top
		if pos.y == 0 or not world_grid.is_walkable(n): return "cap"
		return "wall"  # floor of the tunnel above
	if dir.y == 1:   # bottom
		return "wall" if world_grid.is_walkable(n) else ""
	if not world_grid.is_valid(n) or world_grid.is_walkable(n): return "wall"
	return ""

# A dug cell on the map's side or bottom edge: the earth past the edge isn't a grid cell, so nothing
# else would draw (or collide) there — add the face that imaginary cell would show, facing inwards.
func _edge_faces(tools: Dictionary, pos: Vector3i):
	for face in FACES:
		var dir: Vector3i = face[0]
		if dir.y == -1: continue  # above stays open (sky, or the shaft)
		var n := pos + dir
		if world_grid.is_valid(n): continue
		var soil := Constants.SoilType.SOFT
		if not tools.has(soil):
			tools[soil] = SurfaceTool.new()
			tools[soil].begin(Mesh.PRIMITIVE_TRIANGLES)
		for inward in FACES:
			if inward[0] == -dir:
				_add_face(tools[soil], n, inward)

func _add_face(st: SurfaceTool, pos: Vector3i, face: Array):
	var c := Constants.CELL_SIZE
	var dir: Vector3i = face[0]
	var u: Vector3 = face[1] * c
	var v: Vector3 = face[2] * c
	# Cell spans world x [x·c, (x+1)·c], y [−(y+1)·c, −y·c], z [z·c, (z+1)·c]
	var origin := Vector3(pos.x * c, -(pos.y + 1) * c, pos.z * c)
	if dir.x == 1: origin.x += c
	if dir.z == 1: origin.z += c
	if dir.y == -1: origin.y += c  # top face sits at the cell's upper bound
	var grid: Array[Vector3] = []
	for j in SUBDIV + 1:
		for i in SUBDIV + 1:
			grid.append(_displaced(origin + u * (float(i) / SUBDIV) + v * (float(j) / SUBDIV)))
	var w := SUBDIV + 1
	for j in SUBDIV:
		for i in SUBDIV:
			var p00 := grid[j * w + i]
			var p10 := grid[j * w + i + 1]
			var p01 := grid[(j + 1) * w + i]
			var p11 := grid[(j + 1) * w + i + 1]
			# U × V points outward, so (p00, p10, p11) is counter-clockwise from outside: emit reversed
			st.add_vertex(p00)
			st.add_vertex(p11)
			st.add_vertex(p10)
			st.add_vertex(p00)
			st.add_vertex(p01)
			st.add_vertex(p11)

func _displaced(p: Vector3) -> Vector3:
	var s := Constants.CELL_SIZE / SUBDIV
	var lattice := Vector3i(roundi(p.x / s), roundi(p.y / s), roundi(p.z / s))
	if not _displacement.has(lattice):
		var q := Vector3(lattice) * s
		var on_border := lattice.x <= 0 or lattice.z <= 0 \
			or lattice.x >= world_grid.width * SUBDIV or lattice.z >= world_grid.length * SUBDIV
		if lattice.y == 0 and on_border:  # ground edge meets the flat slabs around the grid: no seam
			_displacement[lattice] = Vector3.ZERO
			return q
		_displacement[lattice] = Vector3(
			_noise.get_noise_3d(q.x, q.y, q.z) * DISPLACE_H,
			_noise.get_noise_3d(q.x - 11.3, q.y + 51.7, q.z + 7.1) * DISPLACE_V,
			_noise.get_noise_3d(q.x + 31.7, q.y - 3.9, q.z - 17.3) * DISPLACE_H)
	return Vector3(lattice) * s + _displacement[lattice]

func _rebuild_body(key: Vector3i):
	if _bodies.has(key):
		_bodies[key].queue_free()
		_bodies.erase(key)
	var faces := PackedVector3Array()
	if _walls.has(key):
		faces.append_array(_walls[key].mesh.get_faces())
	if key.y == 0 and _caps.has(key):
		faces.append_array(_caps[key].mesh.get_faces())
	if faces.is_empty(): return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	add_child(body)
	_bodies[key] = body

func _free_chunk(key: Vector3i):
	for store in [_walls, _caps, _bodies]:
		if store.has(key):
			store[key].queue_free()
			store.erase(key)

func _chunks_x() -> int:
	return ceili(world_grid.width / float(CHUNK))

func _chunks_z() -> int:
	return ceili(world_grid.length / float(CHUNK))
