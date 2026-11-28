# Địa Đạo: Iron Earth — Technical Implementation Plan
# For Claude Code / AI Coding Agent

> ⚠️ **SUPERSEDED (2026-11-28)** by [dia-dao-3d-plan.md](dia-dao-3d-plan.md): the game moved to 3D.
> Game rules/data below still apply; 2D rendering, camera, input and pixel-art parts do not.

> **Purpose**: This document is the single source of truth for building the MVP.
> Read it top-to-bottom before writing any code. Follow the phase order strictly.
> Each section contains exact file paths, class designs, and implementation details.

---

## 1. Project Overview

- **Game**: Địa Đạo: Iron Earth — 2D side-view survival game
- **Engine**: Godot 4.3+ with GDScript
- **Platform**: Android (MVP), iOS (post-MVP)
- **Resolution**: 360×640 base (portrait), scale mode `canvas_items`, aspect `keep_width`
- **Target**: 60 FPS on mid-range Android, APK < 50 MB
- **Save**: JSON file via `FileAccess` (local, offline, no plugin)

---

## 2. Project Structure

```
dia-dao/
├── project.godot
├── export_presets.cfg
├── assets/
│   ├── sprites/
│   │   ├── tiles/                  # 16×16 terrain tiles
│   │   │   ├── soil_soft.png
│   │   │   ├── soil_laterite.png
│   │   │   ├── soil_clay.png
│   │   │   ├── soil_rock.png
│   │   │   ├── soil_root.png
│   │   │   ├── tunnel_floor.png
│   │   │   ├── tunnel_wall.png
│   │   │   ├── tunnel_reinforced.png
│   │   │   └── surface_grass.png
│   │   ├── characters/             # 32×32 character sprites
│   │   │   ├── ba_muoi.png         # spritesheet: idle(4), walk(6), dig(4), shoot(3), die(4)
│   │   │   ├── chi_tu.png
│   │   │   └── hai_lua.png
│   │   ├── enemies/                # 32×32 enemy sprites
│   │   │   ├── infantry.png
│   │   │   ├── scout_dog.png
│   │   │   └── flamethrower.png
│   │   ├── rooms/                  # Room object sprites
│   │   │   ├── kitchen.png
│   │   │   ├── storage.png
│   │   │   └── sleeping.png
│   │   ├── traps/
│   │   │   ├── punji.png
│   │   │   └── tripwire.png
│   │   ├── weapons/
│   │   │   ├── spear.png
│   │   │   ├── sks.png
│   │   │   └── grenade.png
│   │   ├── effects/
│   │   │   ├── dig_particles.png
│   │   │   ├── muzzle_flash.png
│   │   │   ├── explosion.png
│   │   │   └── blood.png
│   │   └── ui/
│   │       ├── icons/              # 16×16 stat icons
│   │       ├── buttons/
│   │       └── backgrounds/
│   ├── audio/
│   │   ├── sfx/
│   │   │   ├── dig_soft.wav
│   │   │   ├── dig_rock.wav
│   │   │   ├── gunshot_sks.wav
│   │   │   ├── explosion.wav
│   │   │   └── footstep.wav
│   │   └── music/
│   │       └── menu_theme.ogg
│   └── fonts/
│       └── pixel_font.tres         # Vietnamese-compatible pixel font
├── src/
│   ├── autoload/                   # Godot autoload singletons
│   │   ├── game_manager.gd         # Global game state
│   │   ├── save_manager.gd         # JSON save/load
│   │   ├── event_bus.gd            # Global signal bus
│   │   └── constants.gd            # All game constants (class_name, NOT an autoload)
│   ├── world/
│   │   ├── grid/
│   │   │   ├── tile_grid.gd        # Core grid data structure
│   │   │   └── grid_renderer.gd    # TileMapLayer rendering
│   │   ├── rooms/
│   │   │   ├── room_manager.gd     # Room placement logic
│   │   │   └── room_data.gd        # Room type definitions
│   │   └── world_generator.gd      # Initial map generation
│   ├── characters/
│   │   ├── character.gd            # Base character class
│   │   ├── character_data.gd       # Stats resource
│   │   ├── squad_manager.gd        # Squad management
│   │   └── ai/
│   │       └── character_ai.gd     # Character task AI
│   ├── enemies/
│   │   ├── enemy.gd                # Base enemy class
│   │   ├── enemy_data.gd           # Enemy type resource
│   │   ├── enemy_spawner.gd        # Wave/patrol spawning
│   │   └── ai/
│   │       ├── patrol_ai.gd        # Patrol behavior
│   │       ├── investigate_ai.gd   # Noise investigation
│   │       └── pursuit_ai.gd       # Chase behavior
│   ├── combat/
│   │   ├── combat_manager.gd       # Combat state machine
│   │   ├── weapon.gd               # Weapon base class
│   │   ├── projectile.gd           # Bullet/grenade
│   │   └── trap.gd                 # Trap placement + trigger
│   ├── survival/
│   │   ├── survival_manager.gd     # Stat drain/replenish
│   │   ├── day_night_cycle.gd      # Time progression
│   │   ├── exposure_manager.gd     # Detection mechanic
│   │   └── random_events.gd        # Event triggers
│   ├── ui/
│   │   ├── hud/
│   │   │   ├── hud.gd              # Main HUD controller
│   │   │   ├── stat_bar.gd         # Individual stat display
│   │   │   ├── day_indicator.gd    # Day counter + phase
│   │   │   └── action_buttons.gd   # Context-sensitive actions
│   │   ├── menus/
│   │   │   ├── main_menu.gd
│   │   │   ├── pause_menu.gd
│   │   │   ├── squad_screen.gd
│   │   │   ├── build_menu.gd
│   │   │   ├── craft_menu.gd
│   │   │   └── game_over_screen.gd
│   │   └── tutorial/
│   │       └── tutorial_manager.gd
│   └── input/
│       ├── touch_input.gd          # Touch gesture detection
│       └── camera_controller.gd    # Pinch zoom + pan
├── scenes/
│   ├── main.tscn                   # Entry scene
│   ├── game/
│   │   ├── game_world.tscn         # Main gameplay scene
│   │   ├── surface_layer.tscn      # Above-ground scene
│   │   └── tunnel_layer.tscn       # Underground scene
│   ├── characters/
│   │   ├── character.tscn
│   │   └── enemy.tscn
│   ├── ui/
│   │   ├── hud.tscn
│   │   ├── main_menu.tscn
│   │   ├── pause_menu.tscn
│   │   └── game_over.tscn
│   └── effects/
│       ├── dig_effect.tscn
│       └── explosion_effect.tscn
└── data/
    ├── soil_types.tres             # Resource file
    ├── room_types.tres
    ├── weapon_types.tres
    ├── trap_types.tres
    ├── enemy_types.tres
    └── character_definitions.tres
```

---

## 3. Godot Project Settings

Set these in `project.godot`:

```ini
[application]

config/name="Địa Đạo: Iron Earth"
; Phase 1–5: game_world.tscn. Phase 6 switches to res://scenes/main.tscn (needs main menu).
run/main_scene="res://scenes/game/game_world.tscn"
config/features=PackedStringArray("4.7")

[autoload]

; Constants is NOT an autoload (class_name).
; GameManager (Phase 3) and SaveManager (Phase 7) are added when their scripts exist.
EventBus="*res://src/autoload/event_bus.gd"

[display]

window/size/viewport_width=360
window/size/viewport_height=640
window/stretch/mode="canvas_items"
window/stretch/aspect="keep_width"
; 1 = portrait (this setting is an int enum in Godot 4)
window/handheld/orientation=1

[input_devices]

pointing/emulate_touch_from_mouse=true

[rendering]

renderer/rendering_method="mobile"
; 0 = Nearest (pixel art)
textures/canvas_textures/default_texture_filter=0
```

---

## 4. Constants (src/autoload/constants.gd — `class_name`, not registered as autoload)

```gdscript
class_name Constants
extends RefCounted  # never instanced; accessed statically as Constants.X

# Grid
const GRID_WIDTH: int = 32       # MVP: 32, Full: 64
const GRID_HEIGHT: int = 32
const TILE_SIZE: int = 16        # pixels
const SURFACE_Y: int = 6         # surface starts at row 6

# Soil types
enum SoilType { EMPTY, SOFT, LATERITE, CLAY, ROCK, ROOT, TUNNEL, SURFACE, SKY }

const SOIL_DATA: Dictionary = {
    SoilType.SURFACE:  { "dig_time": 1.0, "stability": 1, "name": "Mặt đất" },  # digging it creates an entrance
    SoilType.SOFT:     { "dig_time": 1.0, "stability": 1, "name": "Đất mềm" },
    SoilType.LATERITE: { "dig_time": 3.0, "stability": 4, "name": "Đất đỏ" },
    SoilType.CLAY:     { "dig_time": 2.0, "stability": 2, "name": "Đất sét" },
    SoilType.ROCK:     { "dig_time": 5.0, "stability": 5, "name": "Đá" },
    SoilType.ROOT:     { "dig_time": 2.0, "stability": 2, "name": "Rễ cây" },
}

# Room types
enum RoomType { KITCHEN, STORAGE, SLEEPING, INFIRMARY, AMMO, AIR_VENT, TRAP_WORKSHOP, COMMAND }

const ROOM_DATA: Dictionary = {
    RoomType.KITCHEN:  { "size": Vector2i(3, 3), "cost": {"wood": 50, "clay": 30}, "name": "Bếp Hoàng Cầm", "effect": "hide_smoke" },
    RoomType.STORAGE:  { "size": Vector2i(3, 3), "cost": {"wood": 30}, "name": "Kho gạo", "effect": "food_capacity_plus_50" },
    RoomType.SLEEPING: { "size": Vector2i(3, 3), "cost": {"wood": 20, "cloth": 10}, "name": "Phòng ngủ", "effect": "stamina_restore" },
}

# Survival stats
enum Stat { FOOD, WATER, AIR, AMMO, MORALE, EXPOSURE }

const STAT_DRAIN: Dictionary = {
    Stat.FOOD:     -10.0,  # per day per character
    Stat.WATER:    -15.0,
    Stat.AIR:      -5.0,   # per in-game hour in sealed tunnel (1 hour = DAY_DURATION_SECONDS / 24)
    Stat.MORALE:   -5.0,   # per day base
}

const STAT_DEATH_THRESHOLD: Dictionary = {
    Stat.FOOD:  0,    # starvation in 2 days
    Stat.WATER: 0,    # dehydration in 1 day
    Stat.AIR:   20,   # suffocation damage below 20%
}

# Day/Night
const DAY_DURATION_SECONDS: float = 120.0   # 2 min real = 1 day
const DAY_PHASE_RATIO: float = 0.5          # 50% day, 50% night
const MAX_DAYS_MVP: int = 15

# Combat
const AMBUSH_WINDOW_SECONDS: float = 5.0
const AMBUSH_DAMAGE_MULTIPLIER: float = 2.0

# Weapons
enum WeaponType { SPEAR, SKS, GRENADE }

const WEAPON_DATA: Dictionary = {
    WeaponType.SPEAR:   { "damage": 15, "range": 1, "ammo_cost": 0, "noise": 0, "name": "Giáo tre" },
    WeaponType.SKS:     { "damage": 40, "range": 8, "ammo_cost": 1, "noise": 60, "name": "SKS" },
    WeaponType.GRENADE: { "damage": 80, "range": 4, "ammo_cost": 1, "noise": 90, "name": "Lựu đạn", "aoe": 2 },
}

# Enemies
enum EnemyType { INFANTRY, SCOUT_DOG, FLAMETHROWER }

const ENEMY_DATA: Dictionary = {
    EnemyType.INFANTRY:     { "hp": 30, "damage": 15, "speed": 40.0, "appear_day": 1, "name": "Lính bộ binh" },
    EnemyType.SCOUT_DOG:    { "hp": 25, "damage": 10, "speed": 60.0, "appear_day": 5, "detect_range": 5, "name": "Trinh sát + chó" },
    EnemyType.FLAMETHROWER: { "hp": 50, "damage": 30, "speed": 30.0, "appear_day": 8, "name": "Lính phun lửa" },
}

# Traps
enum TrapType { PUNJI, TRIPWIRE }

const TRAP_DATA: Dictionary = {
    TrapType.PUNJI:    { "damage": 30, "cost": {"bamboo": 10}, "detection": 0.1, "effect": "bleed", "name": "Hố chông" },
    TrapType.TRIPWIRE: { "damage": 80, "cost": {"grenade": 1, "wire": 5}, "detection": 0.1, "name": "Bẫy lựu đạn" },
}

# Resources (named ResourceType: `Resource` is a built-in Godot class)
enum ResourceType { WOOD, BAMBOO, METAL, CLAY, CLOTH, WIRE, GUNPOWDER, FOOD_RAW, WATER_RAW }
```

---

## 5. Event Bus (src/autoload/event_bus.gd)

```gdscript
extends Node

# Grid events
signal tile_dug(position: Vector2i, soil_type: int)
signal tile_reinforced(position: Vector2i)
signal room_built(position: Vector2i, room_type: int)
# NOTE: tile_dug carries the ORIGINAL soil type (before it became TUNNEL)

# Character events
signal character_selected(character: Node2D)
signal character_died(character: Node2D)
signal character_task_completed(character: Node2D, task: String)

# Combat events
signal ambush_started()
signal ambush_ended()
signal enemy_killed(enemy: Node2D)
signal trap_triggered(trap: Node2D, enemy: Node2D)

# Survival events
signal stat_changed(stat: int, old_value: float, new_value: float)
signal stat_critical(stat: int)  # below 20%
signal day_changed(day: int)
signal phase_changed(is_night: bool)
signal exposure_raid_triggered()

# UI events
signal action_mode_changed(mode: String)  # "dig", "build", "fight", "none"
signal build_menu_opened()
signal build_menu_closed()

# Game state
signal game_started()
signal game_over(won: bool)
signal game_paused()
signal game_resumed()
```

---

## 6. Core Systems — Detailed Design

### 6.1 Tile Grid System (src/world/grid/tile_grid.gd)

The grid is the foundation. Everything else sits on top of it.

```gdscript
class_name TileGrid
extends Node2D

# Internal data: 2D array of TileInfo
var grid: Array[Array] = []  # grid[x][y] -> TileInfo
var width: int = Constants.GRID_WIDTH
var height: int = Constants.GRID_HEIGHT
var map_seed: int = 0              # saved, so undug soil regenerates identically on load
var astar := AStarGrid2D.new()     # pathfinding over walkable tiles

# Named TileInfo, not TileData: TileData is a built-in Godot class.
class TileInfo:
    var soil_type: int = Constants.SoilType.SOFT
    var is_dug: bool = false
    var is_reinforced: bool = false
    var reinforcement_days: int = 0  # days until collapse if unreinforced
    var room_type: int = -1          # -1 = no room
    var room_origin: Vector2i = Vector2i(-1, -1)  # top-left of room this tile belongs to
    var has_trap: int = -1           # TrapType or -1
    var oxygen_level: float = 100.0
    var is_entrance: bool = false
    var is_flooded: bool = false

# Called by GameWorld (not _ready): children's _ready runs before the parent's,
# and the seed must be known first (new game: randi(), load: saved seed).
func generate(seed_value: int):
    map_seed = seed_value
    var rng := RandomNumberGenerator.new()
    rng.seed = seed_value
    grid.resize(width)
    for x in range(width):
        grid[x] = []
        grid[x].resize(height)
        for y in range(height):
            var tile = TileInfo.new()
            if y < Constants.SURFACE_Y:
                tile.soil_type = Constants.SoilType.SKY
                tile.is_dug = true
            elif y == Constants.SURFACE_Y:
                tile.soil_type = Constants.SoilType.SURFACE
            else:
                tile.soil_type = _random_soil_for_depth(y, rng.randf())
            grid[x][y] = tile
    _setup_astar()

func _random_soil_for_depth(y: int, roll: float) -> int:
    var depth = y - Constants.SURFACE_Y
    # Shallow: more soft earth
    # Deep: more laterite and rock
    if depth < 5:
        if roll < 0.5: return Constants.SoilType.SOFT
        if roll < 0.75: return Constants.SoilType.CLAY
        if roll < 0.9: return Constants.SoilType.ROOT
        return Constants.SoilType.LATERITE
    elif depth < 15:
        if roll < 0.3: return Constants.SoilType.SOFT
        if roll < 0.6: return Constants.SoilType.LATERITE
        if roll < 0.8: return Constants.SoilType.CLAY
        return Constants.SoilType.ROCK
    else:
        if roll < 0.4: return Constants.SoilType.LATERITE
        if roll < 0.7: return Constants.SoilType.ROCK
        return Constants.SoilType.CLAY

# --- Pathfinding (AStarGrid2D, no navmesh baking) ---

func _setup_astar():
    astar.region = Rect2i(0, 0, width, height)
    astar.cell_size = Vector2(Constants.TILE_SIZE, Constants.TILE_SIZE)
    astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
    astar.update()
    for x in range(width):
        for y in range(height):
            var pos = Vector2i(x, y)
            astar.set_point_solid(pos, not is_walkable(pos))

# Walkable = dug tunnel, or the air row directly on top of the surface
# (side view: characters must not walk through the sky).
func is_walkable(pos: Vector2i) -> bool:
    if not _is_valid(pos): return false
    return grid[pos.x][pos.y].soil_type == Constants.SoilType.TUNNEL or pos.y == Constants.SURFACE_Y - 1

func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
    if not is_walkable(from) or not is_walkable(to): return []
    return astar.get_id_path(from, to)

# --- Digging (two steps: query time, then complete after the character's timer) ---

func get_dig_time(pos: Vector2i) -> float:
    """Returns dig time in seconds, or -1 if not diggable. Does not modify the tile."""
    if not _is_valid(pos): return -1.0
    var tile = grid[pos.x][pos.y]
    if tile.is_dug or not Constants.SOIL_DATA.has(tile.soil_type): return -1.0
    return Constants.SOIL_DATA[tile.soil_type]["dig_time"]

func dig_tile(pos: Vector2i) -> bool:
    """Call when the dig timer finishes. Returns false if the tile is no longer diggable."""
    if get_dig_time(pos) < 0: return false
    var tile = grid[pos.x][pos.y]
    var original_soil = tile.soil_type
    tile.is_dug = true
    tile.soil_type = Constants.SoilType.TUNNEL
    tile.is_entrance = original_soil == Constants.SoilType.SURFACE

    # Collapse timer for soft earth (check the ORIGINAL soil, not TUNNEL)
    if original_soil == Constants.SoilType.SOFT and not tile.is_reinforced:
        tile.reinforcement_days = 5

    astar.set_point_solid(pos, false)
    EventBus.tile_dug.emit(pos, original_soil)  # original soil → per-soil dig sound
    return true

func can_build_room(pos: Vector2i, room_type: int) -> bool:
    var room = Constants.ROOM_DATA[room_type]
    var size = room["size"]
    for x in range(pos.x, pos.x + size.x):
        for y in range(pos.y, pos.y + size.y):
            if not _is_valid(Vector2i(x, y)): return false
            if grid[x][y].soil_type != Constants.SoilType.TUNNEL: return false
            if grid[x][y].room_type != -1: return false
    return true

func build_room(pos: Vector2i, room_type: int) -> bool:
    if not can_build_room(pos, room_type): return false
    var room = Constants.ROOM_DATA[room_type]
    var size = room["size"]
    for x in range(pos.x, pos.x + size.x):
        for y in range(pos.y, pos.y + size.y):
            grid[x][y].room_type = room_type
            grid[x][y].room_origin = pos
    EventBus.room_built.emit(pos, room_type)
    return true

func get_tile(pos: Vector2i) -> TileInfo:
    if not _is_valid(pos): return null
    return grid[pos.x][pos.y]

func _is_valid(pos: Vector2i) -> bool:
    return pos.x >= 0 and pos.x < width and pos.y >= 0 and pos.y < height

func get_dug_tiles() -> Array[Vector2i]:
    var result: Array[Vector2i] = []
    for x in range(width):
        for y in range(height):
            if grid[x][y].soil_type == Constants.SoilType.TUNNEL:
                result.append(Vector2i(x, y))
    return result

func get_neighbors(pos: Vector2i) -> Array[Vector2i]:
    var neighbors: Array[Vector2i] = []
    for offset in [Vector2i(0,-1), Vector2i(0,1), Vector2i(-1,0), Vector2i(1,0)]:
        var neighbor = pos + offset
        if _is_valid(neighbor):
            neighbors.append(neighbor)
    return neighbors
```

### 6.2 Grid Renderer (src/world/grid/grid_renderer.gd)

```gdscript
class_name GridRenderer
extends TileMapLayer

@export var tile_grid: TileGrid

# TileSet atlas ID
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

# One PNG per tile, in atlas-x order. Phase 9 art pass just replaces these files.
const TILE_TEXTURES: Array[String] = [
    "res://assets/sprites/tiles/sky.png",
    "res://assets/sprites/tiles/surface_grass.png",
    "res://assets/sprites/tiles/soil_soft.png",
    "res://assets/sprites/tiles/soil_laterite.png",
    "res://assets/sprites/tiles/soil_clay.png",
    "res://assets/sprites/tiles/soil_rock.png",
    "res://assets/sprites/tiles/soil_root.png",
    "res://assets/sprites/tiles/tunnel_floor.png",
]

func _ready():
    tile_set = _build_tileset()
    EventBus.tile_dug.connect(_on_tile_dug)
    EventBus.room_built.connect(_on_room_built)
    # render_full_grid() is called by GameWorld after tile_grid.generate()

# Stitches the per-tile PNGs into one atlas, so no TileSet needs configuring in the editor.
func _build_tileset() -> TileSet:
    var size := Constants.TILE_SIZE
    var atlas := Image.create_empty(size * TILE_TEXTURES.size(), size, false, Image.FORMAT_RGBA8)
    for i in TILE_TEXTURES.size():
        var img: Image = load(TILE_TEXTURES[i]).get_image()
        img.convert(Image.FORMAT_RGBA8)
        atlas.blit_rect(img, Rect2i(0, 0, size, size), Vector2i(i * size, 0))
    var source := TileSetAtlasSource.new()
    source.texture = ImageTexture.create_from_image(atlas)
    source.texture_region_size = Vector2i(size, size)
    for i in TILE_TEXTURES.size():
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
```

### 6.3 Character System (src/characters/character.gd)

`src/characters/character_data.gd` — stats must be a `Resource` (an inner class cannot be `@export`ed):

```gdscript
class_name CharacterStats
extends Resource

@export var id: String
@export var display_name: String
@export var hp: float = 100.0
@export var max_hp: float = 100.0
@export var stamina: float = 100.0
@export var max_stamina: float = 100.0
@export_range(1, 5) var dig_speed: int = 1
@export_range(1, 5) var combat_skill: int = 1
@export_range(1, 5) var stealth: int = 1
@export var equipped_weapon: int = Constants.WeaponType.SPEAR
```

`src/characters/character.gd` — moves along an `AStarGrid2D` path from `TileGrid` (no physics body, no NavigationAgent2D):

```gdscript
class_name GameCharacter
extends Node2D

signal died(character: GameCharacter)

const MOVE_SPEED: float = 80.0  # pixels/sec

@export var char_data: CharacterStats
var tile_grid: TileGrid  # set by SquadManager when spawning

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

var current_task: String = "idle"  # idle, move, dig, fight, dead
var target_tile: Vector2i = Vector2i(-1, -1)
var path: Array[Vector2i] = []
var dig_remaining: float = -1.0    # -1 = dig not started yet
var is_alive: bool = true

func _ready():
    add_to_group("characters")

func _physics_process(delta: float):
    if not is_alive: return
    match current_task:
        "idle": sprite.play("idle")
        "move", "dig": _process_path(delta)
        "fight": sprite.play("shoot")

func get_grid_pos() -> Vector2i:
    return Vector2i(position / Constants.TILE_SIZE)

func assign_task(task: String, target: Vector2i = Vector2i(-1, -1)) -> bool:
    """Returns false if the target is unreachable / not diggable."""
    var goal = target
    if task == "dig":
        if tile_grid.get_dig_time(target) < 0: return false
        goal = _reachable_neighbor(target)  # stand next to the tile, not inside it
        if goal == Vector2i(-1, -1): return false
    var new_path = tile_grid.find_path(get_grid_pos(), goal)
    if new_path.is_empty(): return false
    path = new_path
    current_task = task
    target_tile = target
    dig_remaining = -1.0
    return true

func _reachable_neighbor(tile: Vector2i) -> Vector2i:
    for n in tile_grid.get_neighbors(tile):
        if not tile_grid.find_path(get_grid_pos(), n).is_empty():
            return n
    return Vector2i(-1, -1)

func _process_path(delta: float):
    if not path.is_empty():
        var next_world = Vector2(path[0] * Constants.TILE_SIZE) + Vector2.ONE * Constants.TILE_SIZE / 2.0
        sprite.play("walk")
        sprite.flip_h = next_world.x < position.x
        position = position.move_toward(next_world, MOVE_SPEED * delta)
        if position == next_world:
            path.remove_at(0)
        return

    if current_task == "move":
        _finish_task("move")
        return

    # Arrived next to dig target: run the dig timer, then complete the dig
    if dig_remaining < 0:
        dig_remaining = tile_grid.get_dig_time(target_tile)
        if dig_remaining < 0:  # already dug by someone else
            _finish_task("dig")
            return
    sprite.play("dig")
    dig_remaining -= delta
    if dig_remaining <= 0:
        tile_grid.dig_tile(target_tile)
        _finish_task("dig")

func _finish_task(task: String):
    current_task = "idle"
    dig_remaining = -1.0
    EventBus.character_task_completed.emit(self, task)

func take_damage(amount: float):
    char_data.hp -= amount
    if char_data.hp <= 0:
        _die()

func _die():
    if not is_alive: return
    is_alive = false
    sprite.play("die")
    current_task = "dead"
    died.emit(self)
    EventBus.character_died.emit(self)
    # Drop inventory at position
    await sprite.animation_finished
    queue_free()

func heal(amount: float):
    char_data.hp = min(char_data.hp + amount, char_data.max_hp)

func use_stamina(amount: float) -> bool:
    if char_data.stamina < amount: return false
    char_data.stamina -= amount
    return true
```

### 6.4 Day/Night Cycle (src/survival/day_night_cycle.gd)

```gdscript
class_name DayNightCycle
extends Node

var current_day: int = 1
var time_in_day: float = 0.0  # 0.0 → 1.0
var is_night: bool = false
var is_paused: bool = false

func _process(delta: float):
    if is_paused: return

    time_in_day += delta / Constants.DAY_DURATION_SECONDS

    var was_night = is_night
    is_night = time_in_day >= Constants.DAY_PHASE_RATIO

    if is_night != was_night:
        EventBus.phase_changed.emit(is_night)

    if time_in_day >= 1.0:
        time_in_day = 0.0
        current_day += 1
        is_night = false
        EventBus.day_changed.emit(current_day)

        if current_day > Constants.MAX_DAYS_MVP:
            EventBus.game_over.emit(true)  # WIN

func get_day_progress() -> float:
    return time_in_day

func get_phase_string() -> String:
    return "Đêm" if is_night else "Ngày"
```

### 6.5 Survival Manager (src/survival/survival_manager.gd)

```gdscript
class_name SurvivalManager
extends Node

var stats: Dictionary = {
    Constants.Stat.FOOD:     80.0,
    Constants.Stat.WATER:    80.0,
    Constants.Stat.AIR:      100.0,
    Constants.Stat.AMMO:     30.0,
    Constants.Stat.MORALE:   70.0,
    Constants.Stat.EXPOSURE: 0.0,
}

var squad_manager: SquadManager

func _ready():
    EventBus.day_changed.connect(_on_day_changed)
    EventBus.enemy_killed.connect(_on_enemy_killed)
    EventBus.character_died.connect(_on_character_died)

func _on_day_changed(_day: int):
    var alive_count = squad_manager.get_alive_count()

    # Daily drain
    _modify_stat(Constants.Stat.FOOD, Constants.STAT_DRAIN[Constants.Stat.FOOD] * alive_count)
    _modify_stat(Constants.Stat.WATER, Constants.STAT_DRAIN[Constants.Stat.WATER] * alive_count)
    _modify_stat(Constants.Stat.MORALE, Constants.STAT_DRAIN[Constants.Stat.MORALE])

    # Exposure slowly decays underground
    _modify_stat(Constants.Stat.EXPOSURE, -5.0)

    # Check death conditions
    _check_starvation()

func _modify_stat(stat: int, amount: float):
    var old = stats[stat]
    stats[stat] = clamp(stats[stat] + amount, 0.0, 100.0)
    EventBus.stat_changed.emit(stat, old, stats[stat])

    if stats[stat] <= 20.0 and old > 20.0:
        EventBus.stat_critical.emit(stat)

    # Exposure triggers raid at 100
    if stat == Constants.Stat.EXPOSURE and stats[stat] >= 100.0:
        EventBus.exposure_raid_triggered.emit()
        stats[stat] = 40.0  # reset after raid
        EventBus.stat_changed.emit(stat, 100.0, 40.0)  # keep HUD in sync

func add_exposure(amount: float):
    _modify_stat(Constants.Stat.EXPOSURE, amount)

func consume_food(amount: float):
    _modify_stat(Constants.Stat.FOOD, amount)

func consume_ammo(amount: int):
    _modify_stat(Constants.Stat.AMMO, -float(amount))

func _on_enemy_killed(_enemy):
    _modify_stat(Constants.Stat.MORALE, 15.0)

func _on_character_died(_character):
    _modify_stat(Constants.Stat.MORALE, -20.0)

func _check_starvation():
    if stats[Constants.Stat.FOOD] <= 0:
        # Deal starvation damage to all characters
        for c in squad_manager.get_alive_characters():
            c.take_damage(10.0)
    if stats[Constants.Stat.WATER] <= 0:
        for c in squad_manager.get_alive_characters():
            c.take_damage(20.0)
```

### 6.6 Enemy Spawner (src/enemies/enemy_spawner.gd)

```gdscript
class_name EnemySpawner
extends Node2D

var day_night_cycle: DayNightCycle
var active_enemies: Array[Node2D] = []

const ESCALATION: Array[Dictionary] = [
    { "day_range": [1, 7],   "types": [Constants.EnemyType.INFANTRY], "count_range": [2, 4], "phase": "Recon" },
    { "day_range": [5, 14],  "types": [Constants.EnemyType.INFANTRY, Constants.EnemyType.SCOUT_DOG], "count_range": [4, 8], "phase": "Search" },
    { "day_range": [8, 15],  "types": [Constants.EnemyType.INFANTRY, Constants.EnemyType.SCOUT_DOG, Constants.EnemyType.FLAMETHROWER], "count_range": [6, 12], "phase": "Assault" },
]

func _ready():
    EventBus.day_changed.connect(_on_day_changed)
    EventBus.phase_changed.connect(_on_phase_changed)

func _on_day_changed(day: int):
    _despawn_all()
    _spawn_for_day(day)

func _on_phase_changed(is_night: bool):
    # Enemies patrol more during day, less at night
    for enemy in active_enemies:
        if is_instance_valid(enemy):
            enemy.set_alert_level(0.5 if is_night else 1.0)

func _spawn_for_day(day: int):
    for phase in ESCALATION:
        if day >= phase["day_range"][0] and day <= phase["day_range"][1]:
            var count = randi_range(phase["count_range"][0], phase["count_range"][1])
            for i in range(count):
                var type = phase["types"].pick_random()
                _spawn_enemy(type)

func _spawn_enemy(type: int):
    var enemy_scene = preload("res://scenes/characters/enemy.tscn")
    var enemy = enemy_scene.instantiate()
    var data = Constants.ENEMY_DATA[type]
    enemy.setup(type, data)
    # Spawn at random x along surface
    enemy.position = Vector2(
        randf_range(0, Constants.GRID_WIDTH * Constants.TILE_SIZE),
        Constants.SURFACE_Y * Constants.TILE_SIZE - 16
    )
    add_child(enemy)
    active_enemies.append(enemy)
    enemy.tree_exiting.connect(func(): active_enemies.erase(enemy))

func _despawn_all():
    for enemy in active_enemies:
        if is_instance_valid(enemy):
            enemy.queue_free()
    active_enemies.clear()
```

### 6.7 Touch Input + Camera (src/input/camera_controller.gd)

```gdscript
class_name CameraController
extends Camera2D

const MIN_ZOOM: float = 0.5
const MAX_ZOOM: float = 3.0
const PAN_SPEED: float = 1.0

var _touch_points: Dictionary = {}  # finger_index -> position
var _last_pinch_distance: float = 0.0
var _is_panning: bool = false
var _pan_start: Vector2 = Vector2.ZERO

func _ready():
    zoom = Vector2(2.0, 2.0)  # Start zoomed in
    # Center on initial tunnel area
    position = Vector2(
        Constants.GRID_WIDTH * Constants.TILE_SIZE / 2,
        (Constants.SURFACE_Y + 5) * Constants.TILE_SIZE
    )

func _unhandled_input(event: InputEvent):
    if event is InputEventScreenTouch:
        _handle_touch(event)
    elif event is InputEventScreenDrag:
        _handle_drag(event)

func _handle_touch(event: InputEventScreenTouch):
    if event.pressed:
        _touch_points[event.index] = event.position
    else:
        _touch_points.erase(event.index)
        _is_panning = false

    if _touch_points.size() == 2:
        var points = _touch_points.values()
        _last_pinch_distance = points[0].distance_to(points[1])

func _handle_drag(event: InputEventScreenDrag):
    _touch_points[event.index] = event.position

    if _touch_points.size() == 1:
        # Pan
        position -= event.relative / zoom
        _clamp_position()
    elif _touch_points.size() == 2:
        # Pinch zoom
        var points = _touch_points.values()
        var current_distance = points[0].distance_to(points[1])
        if _last_pinch_distance > 0:
            var zoom_factor = current_distance / _last_pinch_distance
            zoom *= zoom_factor
            zoom = zoom.clamp(Vector2(MIN_ZOOM, MIN_ZOOM), Vector2(MAX_ZOOM, MAX_ZOOM))
            _clamp_position()
        _last_pinch_distance = current_distance

func _clamp_position():
    var half_view = get_viewport_rect().size / zoom / 2.0
    var world_size = Vector2(
        Constants.GRID_WIDTH * Constants.TILE_SIZE,
        Constants.GRID_HEIGHT * Constants.TILE_SIZE
    )
    # When zoomed out past the world size, max() keeps min <= max so clamp stays valid
    position = position.clamp(half_view, (world_size - half_view).max(half_view))
```

### 6.8 Touch Input Handler (src/input/touch_input.gd)

```gdscript
class_name TouchInput
extends Node

signal tile_tapped(grid_pos: Vector2i)
signal tile_long_pressed(grid_pos: Vector2i)
# character_tapped(character: GameCharacter) is added in Phase 2, when GameCharacter exists

const LONG_PRESS_DURATION: float = 0.5
const TAP_MAX_DISTANCE: float = 10.0

var _press_start_time: float = 0.0
var _press_position: Vector2 = Vector2.ZERO
var _is_pressing: bool = false

func _unhandled_input(event: InputEvent):
    if not event is InputEventScreenTouch: return
    if event.index != 0:
        _is_pressing = false  # a second finger means pinch, not a tap
        return
    if event.pressed:
        _press_start_time = Time.get_ticks_msec() / 1000.0
        _press_position = event.position
        _is_pressing = true
        return
    if not _is_pressing: return
    _is_pressing = false
    if event.position.distance_to(_press_position) >= TAP_MAX_DISTANCE: return  # it was a pan

    var grid_pos = screen_to_grid(event.position)
    if Time.get_ticks_msec() / 1000.0 - _press_start_time >= LONG_PRESS_DURATION:
        tile_long_pressed.emit(grid_pos)
    else:
        tile_tapped.emit(grid_pos)

# Uses the touch position itself (camera.get_global_mouse_position() ignores it on multi-touch)
func screen_to_grid(screen_pos: Vector2) -> Vector2i:
    var world_pos = get_viewport().get_canvas_transform().affine_inverse() * screen_pos
    return Vector2i((world_pos / Constants.TILE_SIZE).floor())
```

### 6.9 HUD (src/ui/hud/hud.gd)

```gdscript
class_name HUD
extends CanvasLayer

@onready var day_label: Label = $TopBar/DayLabel
@onready var phase_icon: TextureRect = $TopBar/PhaseIcon
@onready var stat_bars: Dictionary = {
    Constants.Stat.FOOD:     $StatsBar/Food,
    Constants.Stat.WATER:    $StatsBar/Water,
    Constants.Stat.AIR:      $StatsBar/Air,
    Constants.Stat.AMMO:     $StatsBar/Ammo,
    Constants.Stat.MORALE:   $StatsBar/Morale,
    Constants.Stat.EXPOSURE: $StatsBar/Exposure,
}
@onready var action_buttons: HBoxContainer = $ActionBar

var current_mode: String = "none"

func _ready():
    EventBus.day_changed.connect(_on_day_changed)
    EventBus.phase_changed.connect(_on_phase_changed)
    EventBus.stat_changed.connect(_on_stat_changed)
    _setup_action_buttons()

func _on_day_changed(day: int):
    day_label.text = "Ngày %d" % day

func _on_phase_changed(is_night: bool):
    # Swap icon: sun ↔ moon
    pass

func _on_stat_changed(stat: int, _old: float, new_value: float):
    if stat in stat_bars:
        stat_bars[stat].value = new_value
        # Flash red if critical
        if new_value <= 20.0:
            stat_bars[stat].modulate = Color.RED
        else:
            stat_bars[stat].modulate = Color.WHITE

func _setup_action_buttons():
    var modes = ["dig", "build", "fight", "craft", "map", "squad"]
    for mode in modes:
        var btn = Button.new()
        btn.text = mode.capitalize()
        btn.pressed.connect(func(): _set_mode(mode))
        action_buttons.add_child(btn)

func _set_mode(mode: String):
    if current_mode == mode:
        current_mode = "none"
    else:
        current_mode = mode
    EventBus.action_mode_changed.emit(current_mode)
```

### 6.10 Save Manager (src/autoload/save_manager.gd)

Single save slot → a JSON file is enough (no native plugin to ship on Android). Writes go to a temp file first, then rename, so a crash mid-save never corrupts the existing save.

```gdscript
extends Node

const SAVE_PATH: String = "user://save.json"
const TMP_NAME: String = "save.json.tmp"
const SAVE_VERSION: int = 1

func save_game(game_state: Dictionary, grid: TileGrid, characters: Array) -> bool:
    # game_state: { day, time, food, water, air, ammo, morale, exposure }
    var state = game_state.duplicate()
    state["map_seed"] = grid.map_seed  # undug soil is regenerated from the seed

    # Only tiles that differ from freshly generated ones (dug / room / trap)
    var tiles: Array = []
    for x in range(grid.width):
        for y in range(grid.height):
            var t = grid.grid[x][y]
            if t.soil_type == Constants.SoilType.TUNNEL or t.room_type != -1 or t.has_trap != -1:
                tiles.append({
                    "x": x, "y": y, "soil_type": t.soil_type, "is_dug": t.is_dug,
                    "is_reinforced": t.is_reinforced, "reinforcement_days": t.reinforcement_days,
                    "room_type": t.room_type, "room_origin": [t.room_origin.x, t.room_origin.y],
                    "has_trap": t.has_trap, "is_entrance": t.is_entrance,
                })

    var chars: Array = []
    for c in characters:
        var d = c.char_data
        chars.append({
            "id": d.id, "display_name": d.display_name, "hp": d.hp, "stamina": d.stamina,
            "dig_speed": d.dig_speed, "combat_skill": d.combat_skill, "stealth": d.stealth,
            "equipped_weapon": d.equipped_weapon,
            "pos_x": c.position.x, "pos_y": c.position.y, "is_alive": c.is_alive,
        })

    var data = { "version": SAVE_VERSION, "state": state, "tiles": tiles, "characters": chars }

    var f = FileAccess.open("user://" + TMP_NAME, FileAccess.WRITE)
    if f == null:
        push_error("Save failed: %s" % FileAccess.get_open_error())
        return false
    f.store_string(JSON.stringify(data))
    f.close()
    return DirAccess.open("user://").rename(TMP_NAME, "save.json") == OK

func load_game() -> Dictionary:
    """Returns {} if there is no valid save. NOTE: JSON numbers load as float — wrap ints with int()."""
    if not has_save(): return {}
    var data = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
    if typeof(data) != TYPE_DICTIONARY or not data.has("state"):
        push_error("Save file is corrupt")
        return {}
    return data

func has_save() -> bool:
    return FileAccess.file_exists(SAVE_PATH)

func delete_save():
    if has_save():
        DirAccess.open("user://").remove("save.json")
```

### 6.11 Game World — Main Scene (src/world/game_world.gd)

This is the scene tree for `game_world.tscn`:

```
GameWorld (Node2D) [game_world.gd]
├── CameraController (Camera2D) [camera_controller.gd]
├── TileGrid (Node2D) [tile_grid.gd]
│   └── GridRenderer (TileMapLayer) [grid_renderer.gd]
├── Entities (Node2D)
│   ├── Characters (Node2D) [squad_manager.gd]
│   └── Enemies (Node2D) [enemy_spawner.gd]
├── Effects (Node2D)
├── DayNightCycle (Node) [day_night_cycle.gd]
├── SurvivalManager (Node) [survival_manager.gd]
├── ExposureManager (Node) [exposure_manager.gd]
├── CombatManager (Node) [combat_manager.gd]
├── TouchInput (Node) [touch_input.gd]
└── UI (CanvasLayer)
    ├── HUD [hud.tscn]
    ├── BuildMenu [build_menu.tscn]
    ├── PauseMenu [pause_menu.tscn]
    └── GameOverScreen [game_over.tscn]
```

No NavigationRegion2D: pathfinding is `TileGrid.astar` (AStarGrid2D).

```gdscript
# game_world.gd
extends Node2D

var load_from_save: bool = false

@onready var tile_grid: TileGrid = $TileGrid
@onready var grid_renderer: GridRenderer = $TileGrid/GridRenderer

func _ready():
    var save = SaveManager.load_game() if load_from_save else {}
    # Same seed → same undug soil; saved tiles/characters/stats are applied on top (Phase 7)
    tile_grid.generate(int(save["state"]["map_seed"]) if not save.is_empty() else randi())
    grid_renderer.render_full_grid()
```

---

## 7. Scene Tree for main.tscn

```
Main (Node) [main.gd]
└── (loads MainMenu or GameWorld based on state)
```

```gdscript
# main.gd
extends Node

func _ready():
    _show_main_menu()

func _show_main_menu():
    var menu = preload("res://scenes/ui/main_menu.tscn").instantiate()
    menu.start_game.connect(_start_game)
    menu.continue_game.connect(_continue_game)
    add_child(menu)

func _start_game():
    _clear_children()
    SaveManager.delete_save()
    var world = preload("res://scenes/game/game_world.tscn").instantiate()
    add_child(world)

func _continue_game():
    _clear_children()
    var world = preload("res://scenes/game/game_world.tscn").instantiate()
    world.load_from_save = true
    add_child(world)

func _clear_children():
    for child in get_children():
        child.queue_free()
```

---

## 8. Implementation Phases — Build Order

**CRITICAL: Follow this order exactly. Each phase builds on the previous.**

### Phase 1: Foundation (Week 1-2)

Build in this exact order:

1. **Create Godot project** with settings from Section 3
2. **Create `constants.gd`** — copy Section 4 exactly
3. **Create `event_bus.gd`** — copy Section 5 exactly
4. **Create `tile_grid.gd`** — the grid data structure
5. **Create placeholder tileset** — one 16×16 PNG per soil type in `assets/sprites/tiles/` (sky.png, surface_grass.png, soil_*.png, tunnel_floor.png); GridRenderer stitches them into an atlas at runtime:
   - Sky = light blue
   - Surface = green
   - Soft = light brown
   - Laterite = red-brown
   - Clay = gray-brown
   - Rock = dark gray
   - Root = green-brown
   - Tunnel = black
6. **Create `grid_renderer.gd`** — renders grid using TileMapLayer
7. **Create `camera_controller.gd`** — pinch zoom + pan
8. **Create `touch_input.gd`** — tap/long-press detection
9. **Wire up `game_world.tscn`** — TileGrid + GridRenderer + Camera + TouchInput
10. **Test**: launch on Android, see grid, pan and zoom works

### Phase 2: Digging (Week 2-3)

1. **Connect TouchInput → TileGrid**: tap a tile → dig it
2. **Add dig animation**: simple particle effect on tile removal
3. **Add dig time**: show progress bar over tile being dug
4. **Create character scene** (`character.tscn`):
   - Node2D root + AnimatedSprite2D (placeholder rectangles)
5. **Create `character_data.gd` + `character.gd`** — movement + dig task
6. **Create `squad_manager.gd`** — manages 3 starting characters, sets `tile_grid` on each
7. **Implement pathfinding**: `TileGrid.find_path()` (AStarGrid2D) → character walks next to tapped tile, then digs
8. **Test**: tap tile → character walks there → digs → tile becomes tunnel

### Phase 3: Rooms + Resources (Week 3-4)

1. **Create `room_manager.gd`** — room placement validation
2. **Create build menu UI** — shows available rooms + costs
3. **Implement resource inventory** (simple Dictionary in GameManager)
4. **Long-press tile → context menu** (build, reinforce, place trap)
5. **Room placement**: select room type → ghost preview → confirm
6. **Room sprites**: placeholder colored rectangles for kitchen, storage, sleeping
7. **Test**: dig area → build kitchen → see room sprite

### Phase 4: Survival Stats (Week 4-5)

1. **Create `day_night_cycle.gd`** — 2-min days, day/night toggle
2. **Create `survival_manager.gd`** — 6 stats with drain/replenish
3. **Create HUD** — top bar (day/phase) + stat icons bar + action buttons
4. **Day change triggers**: stat drain, enemy refresh
5. **Screen tint**: warm during day, blue at night
6. **Forage action** (night phase): send character to surface → random resource gain
7. **Test**: watch stats drain over days, forage to replenish

### Phase 5: Enemies + Combat (Week 5-7)

1. **Create `enemy.gd`** — movement, patrol AI
2. **Create `enemy_spawner.gd`** — day-based escalation
3. **Create `patrol_ai.gd`** — walk fixed route on surface
4. **Create `combat_manager.gd`** — ambush window + firefight
5. **Weapons**: implement spear (melee), SKS (ranged), grenade (AoE)
6. **Traps**: punji pit, tripwire — place on surface tiles
7. **Exposure meter**: surface actions raise it, raids at 100%
8. **Ambush flow**: night → go surface → shoot → 5s window → retreat to tunnel
9. **Test**: enemies patrol, set traps, ambush sequence works

### Phase 6: Permadeath + Win/Lose (Week 7-8)

1. **Character death**: remove from squad, drop inventory
2. **Game over check**: all characters dead = lose
3. **Day 15 survival** = win screen
4. **Memorial wall**: list of fallen characters
5. **Main menu**: New Game, Continue, Memorial

### Phase 7: Save/Load (Week 8-9)

1. **Create `save_manager.gd`** — JSON save of seed, changed tiles, characters, stats
2. **Apply loaded save** in `game_world.gd`: tiles over the regenerated grid (also `astar.set_point_solid(pos, false)` for tunnels), characters, stats — cast JSON floats back with `int()`
3. **Auto-save**: every day change
4. **Continue button**: loads last save
5. **Test**: play 5 days → close app → reopen → continue from day 5

### Phase 8: Tutorial + Polish (Week 9-10)

1. **Tutorial overlay**: Day 1-2 guided (dig first tunnel, build kitchen)
2. **Haptic feedback**: vibrate on dig, explosion, enemy detect
3. **Sound effects**: dig sounds per soil type, gunshots, explosions
4. **UI polish**: animated stat bars, button feedback
5. **Performance**: profile on Android, optimize draw calls

### Phase 9: Art Pass (Week 10-12)

1. **Replace all placeholder sprites** with pixel art
2. **Character animations**: idle, walk, dig, shoot, die
3. **Tile variants**: add visual variation to same soil type
4. **Particle effects**: dig dust, muzzle flash, explosion
5. **UI skin**: aged paper theme, Vietnamese-style icons

### Phase 10: Release (Week 12-14)

1. **APK size optimization**: compress assets, remove unused
2. **60 FPS verification** on target devices
3. **Crash testing**: monkey test, edge cases
4. **GitHub Actions**: CI pipeline for APK builds
5. **Google Play internal testing track upload

---

## 9. Placeholder Art Specification

For Phase 1-8, use colored rectangles so development isn't blocked by art.

| Asset | Size | Color | Label |
|---|---|---|---|
| Sky tile | 16×16 | #87CEEB | — |
| Surface tile | 16×16 | #228B22 | — |
| Soft earth | 16×16 | #DEB887 | — |
| Laterite | 16×16 | #CD5C5C | — |
| Clay | 16×16 | #A0522D | — |
| Rock | 16×16 | #696969 | — |
| Root | 16×16 | #6B8E23 | — |
| Tunnel (dug) | 16×16 | #1A1A1A | — |
| Ba Mười | 32×32 | #FF4444 | "BM" |
| Chị Tư | 32×32 | #44FF44 | "CT" |
| Hai Lúa | 32×32 | #4444FF | "HL" |
| Infantry | 32×32 | #FFD700 | "INF" |
| Scout+Dog | 32×32 | #FFA500 | "SCT" |
| Flamethrower | 32×32 | #FF6600 | "FLM" |
| Kitchen | 48×48 | #FF8C00 | "K" |
| Storage | 48×48 | #8B4513 | "S" |
| Sleeping | 48×48 | #4169E1 | "Z" |

Create these as simple PNG files using ImageMagick or a script:
```bash
# Example: generate placeholder tiles
convert -size 16x16 xc:'#DEB887' assets/sprites/tiles/soil_soft.png
convert -size 32x32 xc:'#FF4444' -gravity center -pointsize 12 -annotate 0 "BM" assets/sprites/characters/ba_muoi.png
```

---

## 10. Testing Checklist per Phase

### Phase 1 ✓ Checklist
- [ ] Godot project opens without errors
- [ ] Grid renders 32×32 tiles with correct colors
- [ ] Camera pans with single-finger drag
- [ ] Camera zooms with pinch gesture
- [ ] Runs on Android emulator at 60 FPS

### Phase 2 ✓ Checklist
- [ ] Tapping undug tile starts dig animation
- [ ] Character walks to tapped tile via pathfinding
- [ ] Different soil types take different dig times
- [ ] Dug tiles change to tunnel visual
- [ ] Can dig complex tunnel shapes (L-shape, T-junction)

### Phase 3 ✓ Checklist
- [ ] Build menu shows room options with costs
- [ ] Can place kitchen in dug 3×3 area
- [ ] Cannot place room in undug area
- [ ] Cannot overlap rooms
- [ ] Room sprite appears after building

### Phase 4 ✓ Checklist
- [ ] Day counter advances every 2 minutes
- [ ] Day/night visual tint changes
- [ ] Stats drain each day
- [ ] Critical stat warning at 20%
- [ ] Forage action replenishes food/water

### Phase 5 ✓ Checklist
- [ ] Enemies spawn on surface and patrol
- [ ] Enemy count increases with day number
- [ ] Can ambush enemy at night with 2× damage
- [ ] Traps trigger when enemy walks over them
- [ ] Exposure rises from surface actions
- [ ] Raid triggers at 100% exposure

### Phase 6 ✓ Checklist
- [ ] Character death is permanent
- [ ] All dead = game over screen
- [ ] Survive day 15 = win screen
- [ ] Memorial wall shows fallen characters

### Phase 7 ✓ Checklist
- [ ] Game auto-saves each day
- [ ] Closing and reopening continues from last save
- [ ] New Game clears old save
- [ ] Save file < 1 MB

---

## 11. Known Gotchas & Notes for Claude Code

1. **Godot 4 GDScript syntax**: Use `@onready`, `@export`, typed arrays `Array[Type]`, `signal name(params)` declaration syntax. No `yield` — use `await`.

2. **TileMapLayer** (not TileMap): Godot 4.3+ deprecated TileMap in favor of TileMapLayer. Use `TileMapLayer` node.

3. **Pathfinding**: use `AStarGrid2D` (in `TileGrid`), not NavigationAgent2D. When a tile is dug, `astar.set_point_solid(pos, false)` — no navmesh baking.

4. **Save**: plain JSON via `FileAccess`, no SQLite plugin. Write to a temp file then rename. JSON numbers come back as `float`.

4b. **Name clashes with built-in classes**: never name a class/enum `TileData`, `Resource`, etc. (hence `TileInfo`, `ResourceType`). `Constants` uses `class_name` instead of autoload so its values work inside other scripts' `const`.

4c. **`_ready` order**: children run `_ready` before their parent — don't let a child read parent data in `_ready` (hence `GameWorld` calls `generate()` then `render_full_grid()`).

5. **Android export**: Needs Android export template installed in Godot. Debug keystore auto-generated. Set minimum SDK to 24 (Android 7.0).

6. **Pixel art rendering**: Set `default_texture_filter = 0` (Nearest) in Project Settings → Rendering → Textures. Also set on each Sprite2D and AnimatedSprite2D.

7. **Vietnamese font**: The default Godot font doesn't support Vietnamese diacritics. Use a pixel font that includes Vietnamese characters (e.g., modify m5x7 or use Pixellari). Set as default theme font.

8. **Portrait orientation**: Set in Project Settings AND in export preset. Test that UI doesn't break on different aspect ratios (16:9, 18:9, 20:9).

9. **Performance on mobile**: Keep draw calls under 100. Use `CanvasGroup` for batch rendering. Profile with Godot's built-in profiler.

10. **File naming**: All lowercase, snake_case. No spaces, no Vietnamese characters in file names.

---

## 12. Post-MVP Features (DO NOT BUILD YET)

These are documented here so the architecture doesn't block them, but they are NOT part of MVP:

- 3 depth levels (need layer system in grid)
- Recruitable characters (Day 5+ events)
- All 9 enemy types (only 3 in MVP)
- All 6 weapon types (only 3 in MVP)
- All 6 trap types (only 2 in MVP)
- 30-day campaign (MVP is 15 days)
- Endless mode
- iOS build
- English localization
- Online leaderboard (NestJS + MongoDB)
- FMOD audio
- Multiple maps
