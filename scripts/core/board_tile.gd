class_name BoardTile
extends RefCounted
## Immutable-style data representation of a single tile on the 2048 board.
## Storing a unique ID per tile allows the UI layer to animate slides, merges,
## swaps, and powerup moves cleanly.

var id: int
var value: int
var row: int
var col: int


func _init(p_id: int = 0, p_value: int = 2, p_row: int = 0, p_col: int = 0) -> void:
	id = p_id
	value = p_value
	row = p_row
	col = p_col


func duplicate_tile() -> BoardTile:
	return BoardTile.new(id, value, row, col)


func to_dict() -> Dictionary:
	return {
		"id": id,
		"value": value,
		"row": row,
		"col": col,
	}


static func from_dict(data: Dictionary) -> BoardTile:
	return BoardTile.new(
		int(data.get("id", 0)),
		int(data.get("value", 2)),
		int(data.get("row", 0)),
		int(data.get("col", 0))
	)
