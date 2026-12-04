class_name Constants
extends RefCounted  # never instanced; accessed statically as Constants.X

# Grid (3D). Cell (x, y, z): x/z horizontal, y = depth layer (0 = surface layer, grows downward)
const GRID_WIDTH: int = 32       # x
const GRID_LENGTH: int = 32      # z
const GRID_LAYERS: int = 6       # y
const CELL_SIZE: float = 2.0     # metres per cell edge

# Soil types
enum SoilType { EMPTY, SOFT, LATERITE, CLAY, ROCK, ROOT, TUNNEL, SURFACE }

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
enum WeaponType { SPEAR, SKS, GRENADE, AK, MOSIN }  # append only: saves store these values

# range / aoe in metres (3D)
const GUNS: Array[int] = [WeaponType.SKS, WeaponType.AK, WeaponType.MOSIN]  # the rifle carried (Cài đặt)
const WEAPON_DATA: Dictionary = {
	# interval = seconds between shots; spread = radians of random aim error (×0.35 when aiming);
	# zoom_fov / scope = what the "Ngắm" button gives (scope = the black-ringed lens overlay)
	WeaponType.SPEAR:   { "damage": 15, "range": 2.2, "ammo_cost": 0, "noise": 0, "name": "Giáo tre", "interval": 0.6 },
	WeaponType.SKS:     { "damage": 40, "range": 45.0, "ammo_cost": 1, "noise": 60, "name": "SKS", "interval": 0.35, "spread": 0.012, "recoil": 0.025, "zoom_fov": 22.0, "scope": true },
	WeaponType.GRENADE: { "damage": 80, "range": 16.0, "ammo_cost": 1, "noise": 90, "name": "Lựu đạn", "aoe": 4.0, "interval": 1.2 },
	WeaponType.AK:      { "damage": 30, "range": 40.0, "ammo_cost": 1, "noise": 70, "name": "AK-47", "interval": 0.11, "spread": 0.035, "recoil": 0.015, "auto": true, "zoom_fov": 45.0, "scope": false },
	WeaponType.MOSIN:   { "damage": 100, "range": 90.0, "ammo_cost": 1, "noise": 75, "name": "Mosin bắn tỉa", "interval": 1.5, "spread": 0.0, "recoil": 0.06, "zoom_fov": 9.0, "scope": true },
}

# Enemies
enum EnemyType { INFANTRY, SCOUT_DOG, FLAMETHROWER, SNIPER, TANK }

const ENEMY_DATA: Dictionary = {
	# speed in m/s, range = firing range in metres, detect_range in cells
	EnemyType.INFANTRY:     { "hp": 30, "damage": 15, "speed": 2.0, "range": 28.0, "appear_day": 1, "name": "Lính bộ binh", "color": Color("#6b6a3a") },
	EnemyType.SCOUT_DOG:    { "hp": 25, "damage": 10, "speed": 3.0, "range": 20.0, "appear_day": 5, "detect_range": 5, "name": "Trinh sát + chó", "color": Color("#8a8455") },
	EnemyType.FLAMETHROWER: { "hp": 50, "damage": 30, "speed": 1.5, "range": 7.0, "appear_day": 8, "name": "Lính phun lửa", "color": Color("#5a4a3a") },
	# Xạ thủ: sees far, takes 2 s to aim, one slow shot that usually hits, never moves while it fights
	EnemyType.SNIPER:       { "hp": 25, "damage": 50, "speed": 1.2, "range": 70.0, "appear_day": 6, "name": "Xạ thủ bắn tỉa", "color": Color("#3d4a2c"),
		"sight_mult": 1.8, "aim": 2.0, "cooldown": 4.0, "accuracy": 0.75, "hold": true },
	# Xe tăng: rifles and spears do 10 %; grenades, mines and the tripwire grenade do full damage
	EnemyType.TANK:         { "hp": 300, "damage": 40, "speed": 1.4, "range": 45.0, "appear_day": 11, "name": "Xe tăng", "color": Color("#4a5230"),
		"aim": 1.5, "cooldown": 3.0, "accuracy": 0.6, "armor": 0.9, "vehicle": true, "hold": true },
}

# Traps
enum TrapType { PUNJI, TRIPWIRE, MINE }

const TRAP_DATA: Dictionary = {
	TrapType.PUNJI:    { "damage": 30, "cost": {"bamboo": 10}, "detection": 0.1, "effect": "bleed", "name": "Hố chông" },
	TrapType.TRIPWIRE: { "damage": 80, "cost": {"grenade": 1, "wire": 5}, "detection": 0.1, "name": "Bẫy lựu đạn" },
	TrapType.MINE:     { "damage": 250, "cost": {"gunpowder": 4, "metal": 3}, "detection": 0.1, "name": "Mìn" },
}

# Resources (named ResourceType: `Resource` is a built-in Godot class)
enum ResourceType { WOOD, BAMBOO, METAL, CLAY, CLOTH, WIRE, GUNPOWDER, FOOD_RAW, WATER_RAW }
