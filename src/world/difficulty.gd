class_name Difficulty

# Dễ / Thường / Khó, chosen at "Chơi mới" next to the zone and saved with the game (GameManager.difficulty).
#   drain   — × the daily food and water loss      enemies — × the number of soldiers (patrols, sweeps)
#   sight   — × how far soldiers see                score   — × the final score

const LEVELS: Dictionary = {
	"easy":   { "name": "Dễ",    "drain": 0.7, "enemies": 0.75, "sight": 0.85, "score": 0.7 },
	"normal": { "name": "Thường", "drain": 1.0, "enemies": 1.0,  "sight": 1.0,  "score": 1.0 },
	"hard":   { "name": "Khó",   "drain": 1.2, "enemies": 1.3,  "sight": 1.15, "score": 1.5 },
}
const ORDER: Array[String] = ["easy", "normal", "hard"]

static func current() -> Dictionary:
	return LEVELS.get(GameManager.difficulty, LEVELS["normal"])
