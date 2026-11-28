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
