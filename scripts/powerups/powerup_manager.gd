class_name PowerupManager
extends RefCounted
## Manages powerup charge inventory, per-run usage counts, merge rewards, and the
## multi-step interactive targeting + confirmation state machine for all 6 powerups.
## Charges are never consumed until an action actually executes.

enum TargetMode {
	NONE,
	UNDO_CONFIRM,
	SWAP_TILE_1,
	SWAP_TILE_2,
	SWAP_TILE_CONFIRM,
	DELETE_VALUE_PICK,
	DELETE_VALUE_CONFIRM,
	DELETE_ROW_OR_COL,
	DELETE_ROW_COL_CONFIRM,
	MOVE_PICK_SOURCE,
	MOVE_PICK_DEST,
	MOVE_CONFIRM,
	DELETE_SQUARE_PICK,
	DELETE_SQUARE_CONFIRM,
}

const MAX_CHARGES := 3

const STARTING_CHARGES := {
	PowerupTypes.Type.UNDO: 0,
	PowerupTypes.Type.SWAP_TILES: 0,
	PowerupTypes.Type.MOVE_TILE: 0,
	PowerupTypes.Type.DELETE_VALUE: 0,
	PowerupTypes.Type.DELETE_ROW_COL: 0,
	PowerupTypes.Type.DELETE_SQUARE_2X2: 0,
}

var _charges: Dictionary = {}
var _used_counts: Dictionary = {}

var active_type: int = -1
var target_mode: TargetMode = TargetMode.NONE
var selected_value: int = 0
var selected_source: Vector2i = Vector2i(-1, -1) # (col, row) for swap tile 1 / move source
var selected_dest: Vector2i = Vector2i(-1, -1) # (col, row) for swap tile 2 / move destination
var selected_line_is_row: bool = true
var selected_line_index: int = -1
var selected_square: Vector2i = Vector2i(-1, -1) # (left_col, top_row) for 2x2 square


func _init() -> void:
	reset_starting_kit()


func reset_starting_kit() -> void:
	_charges.clear()
	_used_counts.clear()
	for p_type in PowerupTypes.ALL_TYPES:
		_charges[p_type] = int(STARTING_CHARGES.get(p_type, 0))
		_used_counts[p_type] = 0
	cancel_targeting()


func get_used_count(p_type: PowerupTypes.Type) -> int:
	return int(_used_counts.get(p_type, 0))


func get_total_used() -> int:
	var total := 0
	for p_type in PowerupTypes.ALL_TYPES:
		total += get_used_count(p_type)
	return total


func get_count(p_type: PowerupTypes.Type) -> int:
	return int(_charges.get(p_type, 0))


func set_count(p_type: PowerupTypes.Type, value: int) -> void:
	_charges[p_type] = clampi(value, 0, MAX_CHARGES)


func has_charge(p_type: PowerupTypes.Type) -> bool:
	return get_count(p_type) > 0


func add_charge(p_type: PowerupTypes.Type, amount: int = 1) -> int:
	if amount <= 0:
		return 0
	var before := get_count(p_type)
	var after := clampi(before + amount, 0, MAX_CHARGES)
	_charges[p_type] = after
	return after - before


func revoke_charge(p_type: PowerupTypes.Type, amount: int = 1) -> int:
	if amount <= 0:
		return 0
	var before := get_count(p_type)
	var after := maxi(0, before - amount)
	_charges[p_type] = after
	return before - after


func add_all_charges(amount: int = 1) -> void:
	if amount <= 0:
		return
	for p_type in PowerupTypes.ALL_TYPES:
		add_charge(p_type, amount)


## Picks the powerup from `candidates` that currently has the fewest charges
## (strictly below MAX_CHARGES), returning -1 if every candidate is already full.
func pick_least_owned_powerup(candidates: Array[PowerupTypes.Type]) -> int:
	var best_type: int = -1
	var best_count: int = MAX_CHARGES
	for p_type in candidates:
		var c := get_count(p_type)
		if c < best_count:
			best_count = c
			best_type = int(p_type)
	return best_type


## Grants +1 charge (up to MAX_CHARGES) per qualifying merge, prioritizing
## whichever powerup in that merge's tier currently has the fewest charges:
## 128 -> Undo | 256 -> Swap Tiles or Move Tile | 512 -> Delete #, Row/Col, or 2x2.
## Returns the list of PowerupTypes.Type entries whose charge actually increased.
func award_charges_for_merges(merges: Array) -> Array[PowerupTypes.Type]:
	var awarded: Array[PowerupTypes.Type] = []
	for merge_info in merges:
		if not (merge_info is Dictionary):
			continue
		var merged_val := int(merge_info.get("value", 0))
		var candidates := PowerupTypes.get_powerups_for_merge_value(merged_val)
		if candidates.is_empty():
			continue
		var chosen_int := pick_least_owned_powerup(candidates)
		if chosen_int == -1:
			continue
		for p_type in candidates:
			if int(p_type) == chosen_int:
				if add_charge(p_type, 1) > 0:
					awarded.append(p_type)
				break
	return awarded


func consume_charge(p_type: PowerupTypes.Type) -> bool:
	if not has_charge(p_type):
		return false
	_charges[p_type] = get_count(p_type) - 1
	_used_counts[p_type] = get_used_count(p_type) + 1
	return true


func is_targeting() -> bool:
	return target_mode != TargetMode.NONE


func can_confirm_target() -> bool:
	match target_mode:
		TargetMode.UNDO_CONFIRM, \
		TargetMode.SWAP_TILE_CONFIRM, \
		TargetMode.DELETE_VALUE_CONFIRM, \
		TargetMode.DELETE_ROW_COL_CONFIRM, \
		TargetMode.MOVE_CONFIRM, \
		TargetMode.DELETE_SQUARE_CONFIRM:
			return true
	return false


func can_activate(p_type: PowerupTypes.Type, board: BoardModel, undo_history: UndoHistory) -> bool:
	if not has_charge(p_type):
		return false

	match p_type:
		PowerupTypes.Type.UNDO:
			return undo_history != null and undo_history.can_undo()
		PowerupTypes.Type.SWAP_TILES:
			return board.get_all_tiles().size() >= 2
		PowerupTypes.Type.DELETE_VALUE:
			return not board.get_all_tiles().is_empty()
		PowerupTypes.Type.DELETE_ROW_COL:
			return not board.get_all_tiles().is_empty()
		PowerupTypes.Type.MOVE_TILE:
			return not board.get_all_tiles().is_empty() and not board.get_empty_cells().is_empty()
		PowerupTypes.Type.DELETE_SQUARE_2X2:
			return not board.get_all_tiles().is_empty()
	return false


func begin_targeting(p_type: PowerupTypes.Type, board: BoardModel, undo_history: UndoHistory) -> Dictionary:
	# Tapping the already-active powerup cancels targeting cleanly.
	if is_targeting() and active_type == int(p_type):
		cancel_targeting()
		return {"status": "cancelled"}

	if not can_activate(p_type, board, undo_history):
		return {"status": "unavailable"}

	cancel_targeting()
	active_type = int(p_type)

	match p_type:
		PowerupTypes.Type.UNDO:
			target_mode = TargetMode.UNDO_CONFIRM
		PowerupTypes.Type.SWAP_TILES:
			target_mode = TargetMode.SWAP_TILE_1
		PowerupTypes.Type.DELETE_VALUE:
			target_mode = TargetMode.DELETE_VALUE_PICK
		PowerupTypes.Type.DELETE_ROW_COL:
			target_mode = TargetMode.DELETE_ROW_OR_COL
		PowerupTypes.Type.MOVE_TILE:
			target_mode = TargetMode.MOVE_PICK_SOURCE
		PowerupTypes.Type.DELETE_SQUARE_2X2:
			target_mode = TargetMode.DELETE_SQUARE_PICK

	return {
		"status": "targeting",
		"prompt": get_status_prompt(board),
	}


func cancel_targeting() -> void:
	active_type = -1
	target_mode = TargetMode.NONE
	selected_value = 0
	selected_source = Vector2i(-1, -1)
	selected_dest = Vector2i(-1, -1)
	selected_line_is_row = true
	selected_line_index = -1
	selected_square = Vector2i(-1, -1)


func handle_cell_click(row: int, col: int, board: BoardModel) -> Dictionary:
	if not is_targeting() or not board.is_valid_cell(row, col):
		return {"action": "none"}

	match target_mode:
		TargetMode.UNDO_CONFIRM:
			return {"action": "none"}

		TargetMode.SWAP_TILE_1:
			var tile := board.get_tile(row, col)
			if tile == null:
				return {"action": "invalid", "prompt": "Tap a tile to swap"}
			selected_source = Vector2i(col, row)
			selected_dest = Vector2i(-1, -1)
			target_mode = TargetMode.SWAP_TILE_2
			return {"action": "updated", "prompt": get_status_prompt(board)}

		TargetMode.SWAP_TILE_2:
			var tapped := Vector2i(col, row)
			if tapped == selected_source:
				selected_source = Vector2i(-1, -1)
				target_mode = TargetMode.SWAP_TILE_1
				return {"action": "updated", "prompt": get_status_prompt(board)}
			var tile_b := board.get_tile(row, col)
			if tile_b == null:
				return {"action": "invalid", "prompt": "Tap another tile to swap with"}
			selected_dest = tapped
			target_mode = TargetMode.SWAP_TILE_CONFIRM
			return {"action": "updated", "prompt": get_status_prompt(board)}

		TargetMode.SWAP_TILE_CONFIRM:
			var tapped := Vector2i(col, row)
			if tapped == selected_dest:
				selected_dest = Vector2i(-1, -1)
				target_mode = TargetMode.SWAP_TILE_2
				return {"action": "updated", "prompt": get_status_prompt(board)}
			if tapped == selected_source:
				selected_source = selected_dest
				selected_dest = Vector2i(-1, -1)
				target_mode = TargetMode.SWAP_TILE_2
				return {"action": "updated", "prompt": get_status_prompt(board)}
			var tile_new := board.get_tile(row, col)
			if tile_new == null:
				return {"action": "invalid", "prompt": "Tap another tile or press Confirm"}
			selected_dest = tapped
			return {"action": "updated", "prompt": get_status_prompt(board)}

		TargetMode.DELETE_VALUE_PICK, TargetMode.DELETE_VALUE_CONFIRM:
			var tile := board.get_tile(row, col)
			if tile == null:
				return {"action": "invalid", "prompt": "Tap a tile with a number to delete"}
			selected_value = tile.value
			target_mode = TargetMode.DELETE_VALUE_CONFIRM
			return {"action": "updated", "prompt": get_status_prompt(board)}

		TargetMode.MOVE_PICK_SOURCE:
			var tile := board.get_tile(row, col)
			if tile == null:
				return {"action": "invalid", "prompt": "Tap a tile first, then tap an empty spot"}
			selected_source = Vector2i(col, row)
			selected_dest = Vector2i(-1, -1)
			target_mode = TargetMode.MOVE_PICK_DEST
			return {"action": "updated", "prompt": get_status_prompt(board)}

		TargetMode.MOVE_PICK_DEST, TargetMode.MOVE_CONFIRM:
			var tapped := Vector2i(col, row)
			if tapped == selected_source:
				selected_source = Vector2i(-1, -1)
				selected_dest = Vector2i(-1, -1)
				target_mode = TargetMode.MOVE_PICK_SOURCE
				return {"action": "updated", "prompt": get_status_prompt(board)}
			var existing := board.get_tile(row, col)
			if existing != null:
				selected_source = tapped
				selected_dest = Vector2i(-1, -1)
				target_mode = TargetMode.MOVE_PICK_DEST
				return {"action": "updated", "prompt": get_status_prompt(board)}
			selected_dest = tapped
			target_mode = TargetMode.MOVE_CONFIRM
			return {"action": "updated", "prompt": get_status_prompt(board)}

		TargetMode.DELETE_SQUARE_PICK, TargetMode.DELETE_SQUARE_CONFIRM:
			var top_row := clampi(row, 0, BoardModel.GRID_SIZE - 2)
			var left_col := clampi(col, 0, BoardModel.GRID_SIZE - 2)
			var origin := Vector2i(left_col, top_row)
			if board.is_square_2x2_empty(top_row, left_col):
				return {"action": "invalid", "prompt": "That 2x2 square is empty — pick an area with tiles"}
			selected_square = origin
			target_mode = TargetMode.DELETE_SQUARE_CONFIRM
			return {"action": "updated", "prompt": get_status_prompt(board)}

	return {"action": "none"}


func handle_line_click(is_row: bool, index: int, board: BoardModel) -> Dictionary:
	if target_mode != TargetMode.DELETE_ROW_OR_COL and target_mode != TargetMode.DELETE_ROW_COL_CONFIRM:
		return {"action": "none"}
	if index < 0 or index >= BoardModel.GRID_SIZE:
		return {"action": "invalid", "prompt": "Invalid row or column"}
	if is_row and board.is_row_empty(index):
		return {"action": "invalid", "prompt": "That row is already empty"}
	if (not is_row) and board.is_col_empty(index):
		return {"action": "invalid", "prompt": "That column is already empty"}

	selected_line_is_row = is_row
	selected_line_index = index
	target_mode = TargetMode.DELETE_ROW_COL_CONFIRM
	return {"action": "updated", "prompt": get_status_prompt(board)}


func confirm_current_target(board: BoardModel) -> Dictionary:
	match target_mode:
		TargetMode.UNDO_CONFIRM:
			cancel_targeting()
			return {
				"action": "execute",
				"type": PowerupTypes.Type.UNDO,
			}

		TargetMode.SWAP_TILE_CONFIRM:
			var src := selected_source
			var dst := selected_dest
			if board.get_tile(src.y, src.x) == null or board.get_tile(dst.y, dst.x) == null or src == dst:
				return {"action": "invalid", "prompt": "Pick two tiles to swap first"}
			cancel_targeting()
			return {
				"action": "execute",
				"type": PowerupTypes.Type.SWAP_TILES,
				"row_a": src.y,
				"col_a": src.x,
				"row_b": dst.y,
				"col_b": dst.x,
			}

		TargetMode.DELETE_VALUE_CONFIRM:
			if selected_value <= 0 or _count_tiles_with_value(board, selected_value) == 0:
				return {"action": "invalid", "prompt": "Pick a tile with a number first"}
			var value_to_delete := selected_value
			cancel_targeting()
			return {
				"action": "execute",
				"type": PowerupTypes.Type.DELETE_VALUE,
				"value": value_to_delete,
			}

		TargetMode.DELETE_ROW_COL_CONFIRM:
			var is_row := selected_line_is_row
			var idx := selected_line_index
			if idx < 0 or idx >= BoardModel.GRID_SIZE:
				return {"action": "invalid", "prompt": "Pick a row or column first"}
			if (is_row and board.is_row_empty(idx)) or ((not is_row) and board.is_col_empty(idx)):
				return {"action": "invalid", "prompt": "That line is empty — pick another"}
			cancel_targeting()
			return {
				"action": "execute",
				"type": PowerupTypes.Type.DELETE_ROW_COL,
				"is_row": is_row,
				"index": idx,
			}

		TargetMode.MOVE_CONFIRM:
			var src := selected_source
			var dst := selected_dest
			if board.get_tile(src.y, src.x) == null or board.get_tile(dst.y, dst.x) != null:
				return {"action": "invalid", "prompt": "Pick a tile and an empty spot first"}
			cancel_targeting()
			return {
				"action": "execute",
				"type": PowerupTypes.Type.MOVE_TILE,
				"from_row": src.y,
				"from_col": src.x,
				"to_row": dst.y,
				"to_col": dst.x,
			}

		TargetMode.DELETE_SQUARE_CONFIRM:
			var top_row := selected_square.y
			var left_col := selected_square.x
			if board.is_square_2x2_empty(top_row, left_col):
				return {"action": "invalid", "prompt": "That 2x2 square is empty — pick an area with tiles"}
			cancel_targeting()
			return {
				"action": "execute",
				"type": PowerupTypes.Type.DELETE_SQUARE_2X2,
				"top_row": top_row,
				"left_col": left_col,
			}

	return {"action": "none"}


func get_status_prompt(board: BoardModel) -> String:
	match target_mode:
		TargetMode.UNDO_CONFIRM:
			return "Undo: Press Confirm to revert your last move"
		TargetMode.SWAP_TILE_1:
			return "Swap Tiles: Tap the first tile"
		TargetMode.SWAP_TILE_2:
			var tile := board.get_tile(selected_source.y, selected_source.x)
			if tile != null:
				return "Swap Tiles: %d selected — tap a second tile" % tile.value
			return "Swap Tiles: Tap a second tile to swap"
		TargetMode.SWAP_TILE_CONFIRM:
			var t1 := board.get_tile(selected_source.y, selected_source.x)
			var t2 := board.get_tile(selected_dest.y, selected_dest.x)
			if t1 != null and t2 != null:
				return "Swap Tiles: Press Confirm to swap %d & %d" % [t1.value, t2.value]
			return "Swap Tiles: Press Confirm to swap tiles"
		TargetMode.DELETE_VALUE_PICK:
			return "Delete Number: Tap any tile to preview"
		TargetMode.DELETE_VALUE_CONFIRM:
			var count := _count_tiles_with_value(board, selected_value)
			return "Delete Number: Press Confirm to delete %d tile(s) of %d" % [count, selected_value]
		TargetMode.DELETE_ROW_OR_COL:
			return "Clear Row/Col: Tap a row or column button along the edge"
		TargetMode.DELETE_ROW_COL_CONFIRM:
			var line_name := "Row" if selected_line_is_row else "Column"
			var line_count := _count_tiles_in_line(board, selected_line_is_row, selected_line_index)
			return "Clear %s %d: Press Confirm to remove %d tile(s)" % [line_name, selected_line_index + 1, line_count]
		TargetMode.MOVE_PICK_SOURCE:
			return "Move Tile: Tap any tile to pick it up"
		TargetMode.MOVE_PICK_DEST:
			return "Move Tile: Tap any green empty spot"
		TargetMode.MOVE_CONFIRM:
			var src_tile := board.get_tile(selected_source.y, selected_source.x)
			if src_tile != null:
				return "Move Tile: Press Confirm to move %d here" % src_tile.value
			return "Move Tile: Press Confirm to move tile"
		TargetMode.DELETE_SQUARE_PICK:
			return "Clear 2x2: Tap the board to select a 2x2 square"
		TargetMode.DELETE_SQUARE_CONFIRM:
			var sq_count := board.get_square_2x2_tile_ids(selected_square.y, selected_square.x).size()
			return "Clear 2x2: Press Confirm to remove %d tile(s)" % sq_count
	return ""


func get_matching_tile_ids(board: BoardModel, value: int) -> Array[int]:
	var ids: Array[int] = []
	for tile in board.get_all_tiles():
		if tile.value == value:
			ids.append(tile.id)
	return ids


func get_line_tile_ids(board: BoardModel, is_row: bool, index: int) -> Array[int]:
	var ids: Array[int] = []
	if index < 0 or index >= BoardModel.GRID_SIZE:
		return ids
	for i in range(BoardModel.GRID_SIZE):
		var tile := board.get_tile(index, i) if is_row else board.get_tile(i, index)
		if tile != null:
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
		elif p_type == PowerupTypes.Type.SWAP_TILES and data.has("swap_rows"):
			set_count(p_type, int(data["swap_rows"]))
		else:
			set_count(p_type, int(STARTING_CHARGES.get(p_type, 0)))


func used_to_dict() -> Dictionary:
	var data: Dictionary = {}
	for p_type in PowerupTypes.ALL_TYPES:
		data[PowerupTypes.get_key(p_type)] = get_used_count(p_type)
	return data


func load_used_from_dict(data: Dictionary) -> void:
	_used_counts.clear()
	for p_type in PowerupTypes.ALL_TYPES:
		var key := PowerupTypes.get_key(p_type)
		if data.has(key):
			_used_counts[p_type] = maxi(0, int(data[key]))
		elif p_type == PowerupTypes.Type.SWAP_TILES and data.has("swap_rows"):
			_used_counts[p_type] = maxi(0, int(data["swap_rows"]))
		else:
			_used_counts[p_type] = 0


func _count_tiles_with_value(board: BoardModel, value: int) -> int:
	var count := 0
	for tile in board.get_all_tiles():
		if tile.value == value:
			count += 1
	return count


func _count_tiles_in_line(board: BoardModel, is_row: bool, index: int) -> int:
	return get_line_tile_ids(board, is_row, index).size()
