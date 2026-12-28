class_name SaveManager
extends RefCounted
## Handles atomic-style JSON persistence of active game state, best score,
## undo history, and future progression/powerup data under user://.

const DEFAULT_SAVE_PATH := "user://save_game.json"
const SAVE_VERSION := 1


static func save_game(payload: Dictionary, path: String = DEFAULT_SAVE_PATH) -> Error:
	var data := payload.duplicate(true)
	data["version"] = SAVE_VERSION

	var json_text := JSON.stringify(data, "\t")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()

	file.store_string(json_text)
	file.flush()
	file.close()
	return OK


static func load_game(path: String = DEFAULT_SAVE_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}

	var content := file.get_as_text()
	file.close()
	if content.strip_edges().is_empty():
		return {}

	var json := JSON.new()
	if json.parse(content) != OK:
		return {}
	var parsed: Variant = json.data
	if not (parsed is Dictionary):
		return {}

	var dict: Dictionary = parsed
	if int(dict.get("version", 0)) != SAVE_VERSION:
		return {}

	return dict


static func has_save(path: String = DEFAULT_SAVE_PATH) -> bool:
	return FileAccess.file_exists(path)


static func delete_save(path: String = DEFAULT_SAVE_PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
