class_name GridRenderer
extends TileMapLayer

@export var tile_grid: TileGrid

const ATLAS_TERRAIN: int = 0

# Atlas coords for each soil type
const TILE_COORDS: Dictionary = {
	Constants.SoilType.SKY:       Vector2i(0, 0),
	Constants.SoilType.SURFACE:   Vector2i(1, 0),
	Constants.SoilType.SOFT:      Vector2i(2, 0),
	Constants.SoilType.LATERITE:  Vector2i(3, 0),
	Constants.SoilType.CLAY:      Vector2i(4, 0),
	Constants.SoilType.ROCK:      Vector2i(5, 0),
	Constants.SoilType.ROOT:      Vector2i(6, 0),
	Constants.SoilType.TUNNEL:    Vector2i(7, 0),
	Constants.SoilType.EMPTY:     Vector2i(7, 0),
}

# Placeholder colors (plan section 9), index = atlas x
const PLACEHOLDER_COLORS: Array[Color] = [
	Color("#87CEEB"),  # sky
	Color("#228B22"),  # surface
	Color("#DEB887"),  # soft
	Color("#CD5C5C"),  # laterite
	Color("#A0522D"),  # clay
	Color("#696969"),  # rock
	Color("#6B8E23"),  # root
	Color("#1A1A1A"),  # tunnel
]

func _ready():
	tile_set = _build_placeholder_tileset()
	EventBus.tile_dug.connect(_on_tile_dug)
	EventBus.room_built.connect(_on_room_built)
	# render_full_grid() is called by GameWorld after tile_grid.generate()

# shortcut: colored squares built at runtime instead of a PNG atlas; replace with a real tileset in the Phase 9 art pass
func _build_placeholder_tileset() -> TileSet:
	var size := Constants.TILE_SIZE
	var img := Image.create(size * PLACEHOLDER_COLORS.size(), size, false, Image.FORMAT_RGBA8)
	for i in PLACEHOLDER_COLORS.size():
		img.fill_rect(Rect2i(i * size, 0, size, size), PLACEHOLDER_COLORS[i])
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(img)
	source.texture_region_size = Vector2i(size, size)
	for i in PLACEHOLDER_COLORS.size():
		source.create_tile(Vector2i(i, 0))
	var ts := TileSet.new()
	ts.tile_size = Vector2i(size, size)
	ts.add_source(source, ATLAS_TERRAIN)
	return ts

func render_full_grid():
	for x in range(tile_grid.width):
		for y in range(tile_grid.height):
			_set_tile_visual(Vector2i(x, y), tile_grid.grid[x][y])

func _set_tile_visual(pos: Vector2i, tile: TileGrid.TileInfo):
	# Render by soil_type only: sky tiles are is_dug=true but must stay sky, not tunnel
	set_cell(pos, ATLAS_TERRAIN, TILE_COORDS[tile.soil_type])

func _on_tile_dug(pos: Vector2i, _soil_type: int):
	_set_tile_visual(pos, tile_grid.get_tile(pos))

func _on_room_built(_pos: Vector2i, _room_type: int):
	pass  # Room rendering handled by room sprites (Phase 3)
