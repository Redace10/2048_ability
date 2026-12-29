class_name PowerupTypes
extends RefCounted
## Definitions, metadata, descriptions, and SVG icon loading for all 6 tactical powerups.

enum Type {
	UNDO,
	SWAP_TILES,
	DELETE_VALUE,
	DELETE_ROW_COL,
	MOVE_TILE,
	DELETE_SQUARE_2X2,
}

const ALL_TYPES: Array[Type] = [
	Type.UNDO,
	Type.SWAP_TILES,
	Type.MOVE_TILE,
	Type.DELETE_VALUE,
	Type.DELETE_ROW_COL,
	Type.DELETE_SQUARE_2X2,
]

## Combining tiles into this number grants +1 charge of the corresponding powerup(s).
const UNLOCK_TILE_VALUES := {
	Type.UNDO: 128,
	Type.SWAP_TILES: 256,
	Type.MOVE_TILE: 256,
	Type.DELETE_VALUE: 512,
	Type.DELETE_ROW_COL: 512,
	Type.DELETE_SQUARE_2X2: 512,
}

const KEYS := {
	Type.UNDO: "undo",
	Type.SWAP_TILES: "swap_tiles",
	Type.DELETE_VALUE: "delete_value",
	Type.DELETE_ROW_COL: "delete_row_col",
	Type.MOVE_TILE: "move_tile",
	Type.DELETE_SQUARE_2X2: "delete_square_2x2",
}

const DISPLAY_NAMES := {
	Type.UNDO: "Undo",
	Type.SWAP_TILES: "Swap Tiles",
	Type.DELETE_VALUE: "Delete Number",
	Type.DELETE_ROW_COL: "Clear Row / Col",
	Type.MOVE_TILE: "Move Tile",
	Type.DELETE_SQUARE_2X2: "Clear 2x2 Square",
}

const BUTTON_LABELS := {
	Type.UNDO: "Undo",
	Type.SWAP_TILES: "Swap\nTiles",
	Type.DELETE_VALUE: "Delete\nNumber",
	Type.DELETE_ROW_COL: "Clear\nRow/Col",
	Type.MOVE_TILE: "Move\nTile",
	Type.DELETE_SQUARE_2X2: "Clear\n2x2",
}

const DESCRIPTIONS := {
	Type.UNDO: "Reverts your last move or powerup action back one step.",
	Type.SWAP_TILES: "Pick any two tiles on the board to swap their positions.",
	Type.MOVE_TILE: "Pick any tile on the board and move it to any empty spot.",
	Type.DELETE_VALUE: "Deletes every tile on the board matching your chosen number.",
	Type.DELETE_ROW_COL: "Clears every tile along any single row or column.",
	Type.DELETE_SQUARE_2X2: "Removes all tiles inside any 2x2 square area on the board.",
}

const EARN_INSTRUCTIONS := {
	Type.UNDO: "Get +1: Combine two 64 tiles into 128 (Max 3)",
	Type.SWAP_TILES: "Get +1: Combine into 256 — least-owned of Swap/Move first (Max 3)",
	Type.MOVE_TILE: "Get +1: Combine into 256 — least-owned of Swap/Move first (Max 3)",
	Type.DELETE_VALUE: "Get +1: Combine into 512 — least-owned of Delete/Row-Col/2x2 first (Max 3)",
	Type.DELETE_ROW_COL: "Get +1: Combine into 512 — least-owned of Delete/Row-Col/2x2 first (Max 3)",
	Type.DELETE_SQUARE_2X2: "Get +1: Combine into 512 — least-owned of Delete/Row-Col/2x2 first (Max 3)",
}

const ICON_PATHS := {
	Type.UNDO: "res://assets/icons/undo.svg",
	Type.SWAP_TILES: "res://assets/icons/swap_tiles.svg",
	Type.DELETE_VALUE: "res://assets/icons/delete_number.svg",
	Type.DELETE_ROW_COL: "res://assets/icons/clear_row_col.svg",
	Type.MOVE_TILE: "res://assets/icons/move_tile.svg",
	Type.DELETE_SQUARE_2X2: "res://assets/icons/delete_square_2x2.svg",
}

const INFO_ICON_PATH := "res://assets/icons/info.svg"

const ACCENT_COLORS := {
	Type.UNDO: Color("#2e86ab"),
	Type.SWAP_TILES: Color("#8e4a7c"),
	Type.DELETE_VALUE: Color("#d94e5a"),
	Type.DELETE_ROW_COL: Color("#df7a3b"),
	Type.MOVE_TILE: Color("#3d9970"),
	Type.DELETE_SQUARE_2X2: Color("#5c548f"),
}

static var _icon_cache: Dictionary = {}


static func get_key(p_type: Type) -> String:
	return String(KEYS.get(p_type, "unknown"))


static func get_display_name(p_type: Type) -> String:
	return String(DISPLAY_NAMES.get(p_type, "Powerup"))


static func get_button_label(p_type: Type) -> String:
	return String(BUTTON_LABELS.get(p_type, "Powerup"))


static func get_description(p_type: Type) -> String:
	return String(DESCRIPTIONS.get(p_type, ""))


static func get_earn_instruction(p_type: Type) -> String:
	return String(EARN_INSTRUCTIONS.get(p_type, ""))


static func get_unlock_tile_value(p_type: Type) -> int:
	return int(UNLOCK_TILE_VALUES.get(p_type, 0))


static func has_powerup_for_merge_value(merged_value: int) -> bool:
	return not get_powerups_for_merge_value(merged_value).is_empty()


static func get_powerups_for_merge_value(merged_value: int) -> Array[Type]:
	match merged_value:
		128:
			return [Type.UNDO]
		256:
			return [Type.SWAP_TILES, Type.MOVE_TILE]
		512:
			return [Type.DELETE_VALUE, Type.DELETE_ROW_COL, Type.DELETE_SQUARE_2X2]
	return []


static func get_icon_path(p_type: Type) -> String:
	return String(ICON_PATHS.get(p_type, ""))


static func get_accent_color(p_type: Type) -> Color:
	return ACCENT_COLORS.get(p_type, Color("#8f7a66")) as Color


static func load_icon(p_type: Type) -> Texture2D:
	return load_svg_texture(get_icon_path(p_type), 2.0)


static func load_info_icon() -> Texture2D:
	return load_svg_texture(INFO_ICON_PATH, 2.0)


static func load_svg_texture(path: String, svg_scale: float = 2.0) -> Texture2D:
	if path.is_empty():
		return null
	if _icon_cache.has(path):
		return _icon_cache[path] as Texture2D

	var tex: Texture2D = null
	if ResourceLoader.exists(path, "Texture2D"):
		tex = load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var svg_text := FileAccess.get_file_as_string(path)
		if not svg_text.is_empty():
			var img := Image.new()
			if img.load_svg_from_string(svg_text, svg_scale) == OK:
				tex = ImageTexture.create_from_image(img)

	if tex != null:
		_icon_cache[path] = tex
	return tex
