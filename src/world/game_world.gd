extends Node2D

var load_from_save: bool = false  # used from Phase 7

@onready var tile_grid: TileGrid = $TileGrid
@onready var grid_renderer: GridRenderer = $TileGrid/GridRenderer
@onready var touch_input: TouchInput = $TouchInput

func _ready():
	tile_grid.generate(randi())  # Phase 7: use the saved seed when load_from_save
	grid_renderer.render_full_grid()
	# Phase 1 debug only; Phase 2 replaces this with "character walks there and digs"
	touch_input.tile_tapped.connect(func(pos: Vector2i): print("tap ", pos))
	touch_input.tile_long_pressed.connect(func(pos: Vector2i): print("long press ", pos))
