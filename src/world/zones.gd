class_name Zones

# The battle zones (đặc khu) to choose from at "Chơi mới". Each is a look (ground, the water to the east,
# trees, fog) and a few rule changes (soil, enemy numbers, sweeps, bombing). The chosen one is
# GameManager.zone_id, saved with the game; scenery, grid and spawner read Zones.current().

const ZONES: Dictionary = {
	"cu_chi": {
		"name": "Củ Chi", "region": "Sài Gòn – Gia Định",
		"blurb": "Đất đỏ, ruộng lúa và rừng lá rộng. Địa đạo kinh điển: lớp đá ong giữ hầm vững.",
		"traits": "Cân bằng",
		"ground": "leafy_grass", "ground_tint": Color(1, 1, 1),
		"water": "paddy", "water_name": "Ruộng lúa", "water_color": Color(0.09, 0.11, 0.09), "water_walkable": true,
		"trees": "broadleaf", "tree_tint": Color(0.75, 0.9, 0.7),
		"grass_tint": Color(1, 1, 1), "fog": Color(0.7, 0.68, 0.6), "fog_density": 0.0,
		"soil_remap": {},
		"patrol_mult": 1.0, "sweep_every": 3, "sight_mult": 1.0, "daily_bombing": 0,
	},
	"rung_sac": {
		"name": "Rừng Sác", "region": "Cần Giờ",
		"blurb": "Rừng đước ngập mặn, rạch nước lợ, sương mù. Đặc công nước luồn trong rễ đước.",
		"traits": "Đất bùn dễ đào · địch thấy kém hơn 20% · càn 2 ngày một lần",
		"ground": "brown_mud_dry", "ground_tint": Color(0.75, 0.72, 0.62),
		"water": "swamp", "water_name": "Rạch lầy", "water_color": Color(0.12, 0.11, 0.07), "water_walkable": true,
		"trees": "mangrove", "tree_tint": Color(0.62, 0.78, 0.55),
		"grass_tint": Color(0.85, 0.9, 0.7), "fog": Color(0.55, 0.6, 0.52), "fog_density": 0.012,
		"soil_remap": { Constants.SoilType.LATERITE: Constants.SoilType.CLAY, Constants.SoilType.ROCK: Constants.SoilType.CLAY },
		"patrol_mult": 1.0, "sweep_every": 2, "sight_mult": 0.8, "daily_bombing": 0,
	},
	"vinh_moc": {
		"name": "Vịnh Mốc", "region": "Vĩnh Linh",
		"blurb": "Làng ven biển dưới mưa bom. Đồi cát, rừng phi lao, đất đỏ bazan cứng — phải đào sâu mà sống.",
		"traits": "Đất cứng, đào chậm · máy bay rải bom mỗi trưa · tuần tra ít hơn",
		"ground": "brown_mud_dry", "ground_tint": Color(1.35, 1.2, 0.9),
		"water": "sea", "water_name": "Biển", "water_color": Color(0.08, 0.2, 0.3), "water_walkable": false,
		"trees": "casuarina", "tree_tint": Color(0.6, 0.72, 0.62),
		"grass_tint": Color(1.15, 1.05, 0.75), "fog": Color(0.72, 0.76, 0.8), "fog_density": 0.0,
		"soil_remap": { Constants.SoilType.SOFT: Constants.SoilType.LATERITE, Constants.SoilType.CLAY: Constants.SoilType.ROCK },
		"patrol_mult": 0.7, "sweep_every": 3, "sight_mult": 1.0, "daily_bombing": 5,
	},
	"ben_tre": {
		"name": "Bến Tre", "region": "Đồng bằng sông Cửu Long",
		"blurb": "Vườn dừa, kênh rạch chằng chịt giữa ruộng. Quê hương Đồng Khởi — địch đóng dày.",
		"traits": "Đất mềm nhiều rễ · tuần tra đông hơn 20%",
		"ground": "leafy_grass", "ground_tint": Color(0.85, 1.0, 0.8),
		"water": "canal", "water_name": "Kênh rạch & ruộng", "water_color": Color(0.1, 0.14, 0.11), "water_walkable": true,
		"trees": "coconut", "tree_tint": Color(0.8, 0.95, 0.65),
		"grass_tint": Color(0.9, 1.1, 0.85), "fog": Color(0.7, 0.72, 0.62), "fog_density": 0.0,
		"soil_remap": { Constants.SoilType.LATERITE: Constants.SoilType.SOFT, Constants.SoilType.ROCK: Constants.SoilType.ROOT },
		"patrol_mult": 1.2, "sweep_every": 3, "sight_mult": 1.0, "daily_bombing": 0,
	},
}
const ORDER: Array[String] = ["cu_chi", "rung_sac", "vinh_moc", "ben_tre"]

static func current() -> Dictionary:
	return ZONES.get(GameManager.zone_id, ZONES["cu_chi"])
