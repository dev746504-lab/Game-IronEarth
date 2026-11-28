extends Node

# One save slot as JSON. GameWorld builds/applies the data; this only does safe file IO.
# Writes go to a temp file first, then rename, so a crash mid-save never corrupts the existing save.
# Only games started from the main menu save (`enabled`), so tests and scenes run on their own never
# overwrite the player's save.

const SAVE_VERSION: int = 1

var enabled: bool = false
var save_path: String = "user://save.json"

func has_save() -> bool:
	return not load_game().is_empty()

func save_game(data: Dictionary) -> bool:
	if not enabled: return false
	data["version"] = SAVE_VERSION
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Save failed: %s" % FileAccess.get_open_error())
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(save_path)) == OK

# {} when there is no usable save (missing, corrupt, or from another version).
# NOTE: JSON numbers load as float — wrap ints with int().
func load_game() -> Dictionary:
	if not FileAccess.file_exists(save_path): return {}
	var json := JSON.new()  # not JSON.parse_string: a corrupt file is expected sometimes, don't log an error
	if json.parse(FileAccess.get_file_as_string(save_path)) != OK: return {}
	var data = json.data
	if typeof(data) != TYPE_DICTIONARY or int(data.get("version", 0)) != SAVE_VERSION:
		return {}
	return data

func delete_save():
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
