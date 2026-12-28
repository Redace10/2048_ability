class_name PowerupTypes
extends RefCounted
## Definitions and metadata for all 5 tactical powerups.

enum Type {
	UNDO,
	SWAP_ROWS,
	DELETE_VALUE,
	DELETE_ROW_COL,
	MOVE_TILE,
}

const ALL_TYPES: Array[Type] = [
	Type.UNDO,
	Type.SWAP_ROWS,
	Type.DELETE_VALUE,
	Type.DELETE_ROW_COL,
	Type.MOVE_TILE,
]

const KEYS := {
	Type.UNDO: "undo",
	Type.SWAP_ROWS: "swap_rows",
	Type.DELETE_VALUE: "delete_value",
	Type.DELETE_ROW_COL: "delete_row_col",
	Type.MOVE_TILE: "move_tile",
}

const DISPLAY_NAMES := {
	Type.UNDO: "Undo",
	Type.SWAP_ROWS: "Swap Rows",
	Type.DELETE_VALUE: "Clear X",
	Type.DELETE_ROW_COL: "Row / Col",
	Type.MOVE_TILE: "Move Tile",
}

const BUTTON_LABELS := {
	Type.UNDO: "Undo",
	Type.SWAP_ROWS: "Swap\nRows",
	Type.DELETE_VALUE: "Clear\nNumber",
	Type.DELETE_ROW_COL: "Clear\nRow/Col",
	Type.MOVE_TILE: "Move\nTile",
}

const ACCENT_COLORS := {
	Type.UNDO: Color("#3498db"),
	Type.SWAP_ROWS: Color("#9b59b6"),
	Type.DELETE_VALUE: Color("#e74c3c"),
	Type.DELETE_ROW_COL: Color("#e67e22"),
	Type.MOVE_TILE: Color("#27ae60"),
}


static func get_key(p_type: Type) -> String:
	return String(KEYS.get(p_type, "unknown"))


static func get_display_name(p_type: Type) -> String:
	return String(DISPLAY_NAMES.get(p_type, "Powerup"))


static func get_button_label(p_type: Type) -> String:
	return String(BUTTON_LABELS.get(p_type, "Powerup"))


static func get_accent_color(p_type: Type) -> Color:
	return ACCENT_COLORS.get(p_type, Color("#8f7a66")) as Color
