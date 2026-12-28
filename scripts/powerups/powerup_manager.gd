class_name PowerupManager
extends RefCounted
## Manages powerup charge inventory and the multi-step interactive targeting
## state machine for all 5 powerups. Charges are never consumed until an action
## actually executes.

enum TargetMode {
	NONE,
	SWAP_ROW_1,
	SWAP_ROW_2,
	DELETE_VALUE_PICK,
	DELETE_VALUE_CONFIRM,
	DELETE_ROW_OR_COL,
	MOVE_PICK_SOURCE,
	MOVE_PICK_DEST,
}

const STARTING_CHARGES := {
	PowerupTypes.Type.UNDO: 1,
	PowerupTypes.Type.SWAP_ROWS: 1,
	PowerupTypes.Type.DELETE_VALUE: 1,
	PowerupTypes.Type.DELETE_ROW_COL: 1,
	PowerupTypes.Type.MOVE_TILE: 1,
}

var _charges: Dictionary = {}

var active_type: int = -1
var target_mode: TargetMode = TargetMode.NONE
var selected_row: int = -1
var selected_value: int = 0
var selected_source: Vector2i = Vector2i(-1, -1) # (col, row)


func _init() -> void:
	reset_starting_kit()


func reset_starting_kit() -> void:
	_charges.clear()
	for p_type in PowerupTypes.ALL_TYPES:
		_charges[p_type] = int(STARTING_CHARGES.get(p_type, 0))
	cancel_targeting()


func get_count(p_type: PowerupTypes.Type) -> int:
	return int(_charges.get(p_type, 0))


func set_count(p_type: PowerupTypes.Type, value: int) -> void:
	_charges[p_type] = maxi(0, value)


func has_charge(p_type: PowerupTypes.Type) -> bool:
	return get_count(p_type) > 0


func add_charge(p_type: PowerupTypes.Type, amount: int = 1) -> void:
	if amount <= 0:
		return
	_charges[p_type] = get_count(p_type) + amount


func add_all_charges(amount: int = 1) -> void:
	if amount <= 0:
		return
	for p_type in PowerupTypes.ALL_TYPES:
		add_charge(p_type, amount)


func consume_charge(p_type: PowerupTypes.Type) -> bool:
	if not has_charge(p_type):
		return false
	_charges[p_type] = get_count(p_type) - 1
	return true


func is_targeting() -> bool:
	return target_mode != TargetMode.NONE


func can_activate(p_type: PowerupTypes.Type, board: BoardModel, undo_history: UndoHistory) -> bool:
	if not has_charge(p_type):
		return false

	match p_type:
		PowerupTypes.Type.UNDO:
			return undo_history != null and undo_history.can_undo()
		PowerupTypes.Type.SWAP_ROWS:
			return not board.get_all_tiles().is_empty()
		PowerupTypes.Type.DELETE_VALUE:
			return not board.get_all_tiles().is_empty()
		PowerupTypes.Type.DELETE_ROW_COL:
			return not board.get_all_tiles().is_empty()
		PowerupTypes.Type.MOVE_TILE:
			return not board.get_all_tiles().is_empty() and not board.get_empty_cells().is_empty()
	return false


func begin_targeting(p_type: PowerupTypes.Type, board: BoardModel, undo_history: UndoHistory) -> Dictionary:
	# Tapping the already-active powerup cancels targeting cleanly.
	if is_targeting() and active_type == int(p_type):
		cancel_targeting()
		return {"status": "cancelled"}

	if not can_activate(p_type, board, undo_history):
		return {"status": "unavailable"}

	cancel_targeting()

	if p_type == PowerupTypes.Type.UNDO:
		return {"status": "instant_undo"}

	active_type = int(p_type)
	match p_type:
		PowerupTypes.Type.SWAP_ROWS:
			target_mode = TargetMode.SWAP_ROW_1
		PowerupTypes.Type.DELETE_VALUE:
			target_mode = TargetMode.DELETE_VALUE_PICK
		PowerupTypes.Type.DELETE_ROW_COL:
			target_mode = TargetMode.DELETE_ROW_OR_COL
		PowerupTypes.Type.MOVE_TILE:
			target_mode = TargetMode.MOVE_PICK_SOURCE

	return {
		"status": "targeting",
		"prompt": get_status_prompt(board),
	}


func cancel_targeting() -> void:
	active_type = -1
	target_mode = TargetMode.NONE
	selected_row = -1
	selected_value = 0
	selected_source = Vector2i(-1, -1)


func handle_cell_click(row: int, col: int, board: BoardModel) -> Dictionary:
	if not is_targeting() or not board.is_valid_cell(row, col):
		return {"action": "none"}

	match target_mode:
		TargetMode.SWAP_ROW_1:
			selected_row = row
			target_mode = TargetMode.SWAP_ROW_2
			return {"action": "updated", "prompt": get_status_prompt(board)}

		TargetMode.SWAP_ROW_2:
			if row == selected_row:
				selected_row = -1
				target_mode = TargetMode.SWAP_ROW_1
				return {"action": "updated", "prompt": get_status_prompt(board)}
			if board.is_row_empty(selected_row) and board.is_row_empty(row):
				return {"action": "invalid", "prompt": "Both rows are empty — pick a row with tiles"}
			var row_a := selected_row
			var row_b := row
			cancel_targeting()
			return {
				"action": "execute",
				"type": PowerupTypes.Type.SWAP_ROWS,
				"row_a": row_a,
				"row_b": row_b,
			}

		TargetMode.DELETE_VALUE_PICK, TargetMode.DELETE_VALUE_CONFIRM:
			var tile := board.get_tile(row, col)
			if tile == null:
				return {"action": "invalid", "prompt": "Tap a tile with a number to clear"}
			if target_mode == TargetMode.DELETE_VALUE_CONFIRM and tile.value == selected_value:
				var value_to_delete := selected_value
				cancel_targeting()
				return {
					"action": "execute",
					"type": PowerupTypes.Type.DELETE_VALUE,
					"value": value_to_delete,
				}
			selected_value = tile.value
			target_mode = TargetMode.DELETE_VALUE_CONFIRM
			return {"action": "updated", "prompt": get_status_prompt(board)}

		TargetMode.MOVE_PICK_SOURCE:
			var tile := board.get_tile(row, col)
			if tile == null:
				return {"action": "invalid", "prompt": "Tap a tile first, then tap an empty cell"}
			selected_source = Vector2i(col, row)
			target_mode = TargetMode.MOVE_PICK_DEST
			return {"action": "updated", "prompt": get_status_prompt(board)}

		TargetMode.MOVE_PICK_DEST:
			var tapped := Vector2i(col, row)
			if tapped == selected_source:
				selected_source = Vector2i(-1, -1)
				target_mode = TargetMode.MOVE_PICK_SOURCE
				return {"action": "updated", "prompt": get_status_prompt(board)}
			var existing := board.get_tile(row, col)
			if existing != null:
				# Switching selected source tile makes targeting smoother.
				selected_source = tapped
				return {"action": "updated", "prompt": get_status_prompt(board)}
			var src := selected_source
			cancel_targeting()
			return {
				"action": "execute",
				"type": PowerupTypes.Type.MOVE_TILE,
				"from_row": src.y,
				"from_col": src.x,
				"to_row": row,
				"to_col": col,
			}

	return {"action": "none"}


func handle_line_click(is_row: bool, index: int, board: BoardModel) -> Dictionary:
	if target_mode != TargetMode.DELETE_ROW_OR_COL:
		return {"action": "none"}
	if index < 0 or index >= BoardModel.GRID_SIZE:
		return {"action": "invalid", "prompt": "Invalid row or column"}
	if is_row and board.is_row_empty(index):
		return {"action": "invalid", "prompt": "That row is already empty"}
	if (not is_row) and board.is_col_empty(index):
		return {"action": "invalid", "prompt": "That column is already empty"}

	cancel_targeting()
	return {
		"action": "execute",
		"type": PowerupTypes.Type.DELETE_ROW_COL,
		"is_row": is_row,
		"index": index,
	}


func get_status_prompt(board: BoardModel) -> String:
	match target_mode:
		TargetMode.SWAP_ROW_1:
			return "Swap Rows: Tap the first row"
		TargetMode.SWAP_ROW_2:
			return "Swap Rows: Row %d selected — tap another row" % (selected_row + 1)
		TargetMode.DELETE_VALUE_PICK:
			return "Clear Number: Tap any tile to preview"
		TargetMode.DELETE_VALUE_CONFIRM:
			var count := _count_tiles_with_value(board, selected_value)
			return "Clear Number: Tap any %d again to remove %d tile(s)" % [selected_value, count]
		TargetMode.DELETE_ROW_OR_COL:
			return "Clear Row/Col: Tap an X button along the edge"
		TargetMode.MOVE_PICK_SOURCE:
			return "Move Tile: Tap any tile to pick it up"
		TargetMode.MOVE_PICK_DEST:
			return "Move Tile: Tap any green empty cell to drop it"
	return ""


func get_matching_tile_ids(board: BoardModel, value: int) -> Array[int]:
	var ids: Array[int] = []
	for tile in board.get_all_tiles():
		if tile.value == value:
			ids.append(tile.id)
	return ids


func to_dict() -> Dictionary:
	var data: Dictionary = {}
	for p_type in PowerupTypes.ALL_TYPES:
		data[PowerupTypes.get_key(p_type)] = get_count(p_type)
	return data


func load_from_dict(data: Dictionary) -> void:
	cancel_targeting()
	for p_type in PowerupTypes.ALL_TYPES:
		var key := PowerupTypes.get_key(p_type)
		if data.has(key):
			set_count(p_type, int(data[key]))
		else:
			set_count(p_type, int(STARTING_CHARGES.get(p_type, 0)))


func _count_tiles_with_value(board: BoardModel, value: int) -> int:
	var count := 0
	for tile in board.get_all_tiles():
		if tile.value == value:
			count += 1
	return count
