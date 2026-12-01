class_name SurfaceScenery
extends Node3D

# Everything above ground outside the dig grid: ground to the horizon, a flooded rice paddy to the east,
# a tree line around the clearing, and invisible walls so the player can't walk off the world.
# Rice and canopies are crossed alpha cards with textures painted at startup and a wind-sway shader.
# shortcut: procedural cards instead of modelled plants (free scanned plants are millions of polygons);
# swap the card textures/meshes for authored ones later

const EXTENT: float = 120.0       # ground reaches this far beyond the grid
const WALK_LIMIT: float = 50.0    # invisible walls this far beyond the grid
const PADDY_WIDTH: float = 36.0   # east of the grid
const RICE_SPACING: float = 0.8
const RICE_TILE: float = 8.0         # metres; one MultiMesh per tile so off-screen tiles are culled
const RICE_VISIBLE_RANGE: float = 45.0
const TREE_COUNT: int = 260
const FOLIAGE_SHADER := preload("res://assets/shaders/foliage.gdshader")

var _grid_size: Vector2
var cover: SurfaceCover  # grass, hiding places and solid cover on the open ground

func _ready():
	_grid_size = Vector2(Constants.GRID_WIDTH, Constants.GRID_LENGTH) * Constants.CELL_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = 7  # fixed scenery
	_build_ground()
	if not GameManager.low_spec:  # foliage cards are the costliest thing on a software renderer
		_build_paddy(rng)
		_build_trees(rng)
	cover = SurfaceCover.new()
	cover.scenery = self
	add_child(cover)
	cover.build(GameManager.quality() != "high")  # the short-grass carpet only on high
	_build_walls()

func _build_ground():
	var w := _grid_size.x
	var l := _grid_size.y
	var grass := WorldRenderer.make_soil_material("leafy_grass")
	# Four slabs around the grid (top at y = 0), leaving the grid itself to the GridMaps
	var slabs := [
		Rect2(-EXTENT, -EXTENT, w + 2 * EXTENT, EXTENT),  # north (x, z, size x, size z)
		Rect2(-EXTENT, l, w + 2 * EXTENT, EXTENT),        # south
		Rect2(-EXTENT, 0, EXTENT, l),                     # west
		Rect2(w, 0, EXTENT, l),                           # east
	]
	for r in slabs:
		_add_box(Vector3(r.position.x + r.size.x / 2, -1.0, r.position.y + r.size.y / 2),
			Vector3(r.size.x, 2.0, r.size.y), grass, true)

func _build_paddy(rng: RandomNumberGenerator):
	var x0 := _grid_size.x + 4.0
	var area := Vector2(PADDY_WIDTH, _grid_size.y)
	# Shallow water: dark, glossy surface just above the ground
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.09, 0.11, 0.09)
	water.roughness = 0.08
	water.metallic_specular = 0.9
	_add_box(Vector3(x0 + area.x / 2, 0.02, area.y / 2), Vector3(area.x, 0.04, area.y), water, false)
	# Rice clumps in rows: crossed cards with painted blades
	var clump := _cross_cards(0.9, 0.85, 2)
	clump.surface_set_material(0, _foliage_material(_paint_blades(), Color(0.85, 1.0, 0.75), 0.1))
	var tiles := {}  # Vector2i -> Array[Transform3D]
	var x := x0 + 0.5
	while x < x0 + area.x - 0.5:
		var z := 0.5
		while z < area.y - 0.5:
			var jitter := Vector3(rng.randf_range(-0.12, 0.12), 0.0, rng.randf_range(-0.12, 0.12))
			var s := rng.randf_range(0.8, 1.2)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s))
			var tile := Vector2i(int((x - x0) / RICE_TILE), int(z / RICE_TILE))
			if not tiles.has(tile):
				tiles[tile] = [] as Array[Transform3D]
			tiles[tile].append(Transform3D(basis, Vector3(x, 0.0, z) + jitter))
			z += RICE_SPACING
		x += RICE_SPACING
	for tile in tiles:
		_add_multimesh(clump, tiles[tile]).visibility_range_end = RICE_VISIBLE_RANGE

func _build_trees(rng: RandomNumberGenerator):
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.3
	trunk.height = 7.0
	trunk.radial_segments = 6
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color(0.25, 0.2, 0.15)
	trunk.material = bark
	var canopy := _cross_cards(6.0, 4.5, 3)
	canopy.surface_set_material(0, _foliage_material(_paint_leaves(), Color(0.75, 0.9, 0.7), 0.25))
	var trunks: Array[Transform3D] = []
	var crowns: Array[Transform3D] = []
	var centre := _grid_size / 2
	for i in TREE_COUNT:
		# Ring around the clearing; the paddy side (east) starts further out
		var angle := rng.randf() * TAU
		var dir := Vector2(cos(angle), sin(angle))
		var min_r := centre.x + (PADDY_WIDTH + 10.0 if dir.x > 0.3 else 8.0)
		var r := rng.randf_range(min_r, centre.x + WALK_LIMIT + 10.0)
		var p := centre + dir * r
		var s := rng.randf_range(0.8, 1.3)
		trunks.append(Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(p.x, 3.5 * s, p.y)))
		crowns.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(p.x, 5.2 * s, p.y)))
	_add_multimesh(trunk, trunks)
	_add_multimesh(canopy, crowns)

# `count` vertical quads crossing at the centre, base at y = 0; UV.y = 1 at the base
func _cross_cards(width: float, height: float, count: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in count:
		var a := PI * k / count
		var d := Vector3(cos(a), 0, sin(a)) * width / 2.0
		var corners := [[-d, Vector2(0, 1)], [d, Vector2(1, 1)], [d + Vector3(0, height, 0), Vector2(1, 0)], [-d + Vector3(0, height, 0), Vector2(0, 0)]]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)  # soft, even lighting on thin cards
			st.set_uv(corners[i][1])
			st.add_vertex(corners[i][0])
	return st.commit()

func _foliage_material(texture: Texture2D, tint: Color, sway: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FOLIAGE_SHADER
	m.set_shader_parameter("card_texture", texture)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("sway", sway)
	return m

# Rice blades: thin tapering strokes from the base, darker at the bottom
func _paint_blades() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var size := 128
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for b in 22:
		var base_x := rng.randf_range(44, 84)
		var tip_x := base_x + rng.randf_range(-40, 40)
		var top := rng.randf_range(0, 40)
		var width := rng.randf_range(2.0, 3.5)
		for y in range(int(top), size):
			var t := (size - y) / (size - top)  # 0 at base, 1 at tip
			var cx := lerpf(base_x, tip_x, t * t)
			var half := width * (1.0 - t * 0.85)
			var shade := lerpf(0.55, 1.0, t)
			for x in range(int(cx - half), int(cx + half) + 1):
				if x >= 0 and x < size:
					img.set_pixel(x, y, Color(0.36 * shade, 0.55 * shade, 0.16 * shade, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# Canopy: clusters of leaf blobs, a little lighter at the top
func _paint_leaves() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var size := 256
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for b in 420:
		var c := Vector2(rng.randf_range(20, 236), rng.randf_range(10, 200))
		if c.distance_to(Vector2(128, 100)) > 118: continue
		var r := Vector2(rng.randf_range(5, 10), rng.randf_range(2.5, 4.5)).rotated(0)
		var angle := rng.randf() * PI
		var shade := lerpf(0.65, 1.1, 1.0 - c.y / 210.0) * rng.randf_range(0.8, 1.1)
		var col := Color(0.16 * shade, 0.3 * shade, 0.1 * shade, 1.0)
		for y in range(int(c.y - 10), int(c.y + 11)):
			for x in range(int(c.x - 10), int(c.x + 11)):
				if x < 0 or y < 0 or x >= size or y >= size: continue
				var q := (Vector2(x, y) - c).rotated(-angle)
				if (q.x * q.x) / (r.x * r.x) + (q.y * q.y) / (r.y * r.y) <= 1.0:
					img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _build_walls():
	var w := _grid_size.x
	var l := _grid_size.y
	var m := WALK_LIMIT
	for r in [Rect2(-m, -m - 1, w + 2 * m, 1), Rect2(-m, l + m, w + 2 * m, 1), Rect2(-m - 1, -m, 1, l + 2 * m), Rect2(w + m, -m, 1, l + 2 * m)]:
		_add_box(Vector3(r.position.x + r.size.x / 2, 5.0, r.position.y + r.size.y / 2), Vector3(r.size.x, 10.0, r.size.y), null, true)

func _add_box(centre: Vector3, size: Vector3, material: Material, solid: bool):
	if material:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		box.material = material
		mesh.mesh = box
		mesh.position = centre
		add_child(mesh)
	if solid:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		shape.shape = box_shape
		body.position = centre
		body.add_child(shape)
		add_child(body)

func _add_multimesh(mesh: Mesh, transforms: Array[Transform3D]) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	add_child(node)
	return node
