class_name BoardModel
extends RefCounted
## Pure 2048 game logic and board state (no Godot SceneTree / UI dependencies).
## Grid coordinates use grid[row][col] where row is 0..3 (top->bottom)
## and col is 0..3 (left->right).

const GRID_SIZE := 4
const SPAWN_FOUR_CHANCE := 0.1

enum Direction {
	UP,
	DOWN,
	LEFT,
	RIGHT,
}

var grid: Array = []
var score: int = 0
var best_score: int = 0
var highest_tile: int = 0
var move_count: int = 0
var has_reached_2048: bool = false

var _next_tile_id: int = 1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	_init_empty_grid()


func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


func _init_empty_grid() -> void:
	grid.clear()
	for r in range(GRID_SIZE):
		var row_arr: Array = []
		row_arr.resize(GRID_SIZE)
		for c in range(GRID_SIZE):
			row_arr[c] = null
		grid.append(row_arr)


func reset(spawn_initial: bool = true) -> Array[BoardTile]:
	_init_empty_grid()
	score = 0
	highest_tile = 0
	move_count = 0
	has_reached_2048 = false
	_next_tile_id = 1

	var spawned: Array[BoardTile] = []
	if spawn_initial:
		for _i in range(2):
			var tile := spawn_random_tile()
			if tile != null:
				spawned.append(tile)
	return spawned


func is_valid_cell(row: int, col: int) -> bool:
	return row >= 0 and row < GRID_SIZE and col >= 0 and col < GRID_SIZE


func get_tile(row: int, col: int) -> BoardTile:
	if not is_valid_cell(row, col):
		return null
	return grid[row][col] as BoardTile


func place_tile(row: int, col: int, value: int, tile_id: int = -1) -> BoardTile:
	assert(is_valid_cell(row, col), "Invalid cell coordinates: (%d, %d)" % [row, col])
	var assigned_id := tile_id
	if assigned_id <= 0:
		assigned_id = _allocate_tile_id()
	elif assigned_id >= _next_tile_id:
		_next_tile_id = assigned_id + 1

	var tile := BoardTile.new(assigned_id, value, row, col)
	grid[row][col] = tile
	if value > highest_tile:
		highest_tile = value
	if value >= 2048:
		has_reached_2048 = true
	return tile


func clear_cell(row: int, col: int) -> BoardTile:
	if not is_valid_cell(row, col):
		return null
	var removed := grid[row][col] as BoardTile
	grid[row][col] = null
	return removed


func get_empty_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for r in range(GRID_SIZE):
		for c in range(GRID_SIZE):
			if grid[r][c] == null:
				cells.append(Vector2i(c, r))
	return cells


func get_all_tiles() -> Array[BoardTile]:
	var tiles: Array[BoardTile] = []
	for r in range(GRID_SIZE):
		for c in range(GRID_SIZE):
			var tile := grid[r][c] as BoardTile
			if tile != null:
				tiles.append(tile)
	return tiles


func spawn_random_tile() -> BoardTile:
	var empty_cells := get_empty_cells()
	if empty_cells.is_empty():
		return null

	var chosen: Vector2i = empty_cells[_rng.randi_range(0, empty_cells.size() - 1)]
	var value := 4 if _rng.randf() < SPAWN_FOUR_CHANCE else 2
	return place_tile(chosen.y, chosen.x, value)


func move(direction: Direction, auto_spawn: bool = true) -> MoveResult:
	var result := MoveResult.new()
	var lines := _get_line_coords(direction)

	for coords in lines:
		_process_line(coords, result)

	if not result.moved:
		result.is_game_over = is_game_over()
		return result

	score += result.score_gained
	if score > best_score:
		best_score = score
	move_count += 1

	if auto_spawn:
		result.spawned_tile = spawn_random_tile()

	result.is_game_over = is_game_over()
	return result


func can_move() -> bool:
	for r in range(GRID_SIZE):
		for c in range(GRID_SIZE):
			var tile := grid[r][c] as BoardTile
			if tile == null:
				return true
			if c + 1 < GRID_SIZE:
				var right_tile := grid[r][c + 1] as BoardTile
				if right_tile != null and right_tile.value == tile.value:
					return true
			if r + 1 < GRID_SIZE:
				var down_tile := grid[r + 1][c] as BoardTile
				if down_tile != null and down_tile.value == tile.value:
					return true
	return false


func is_game_over() -> bool:
	return not can_move()


func recalculate_highest_tile() -> int:
	var max_val := 0
	for tile in get_all_tiles():
		if tile.value > max_val:
			max_val = tile.value
	highest_tile = max_val
	return highest_tile


func is_row_empty(row: int) -> bool:
	if row < 0 or row >= GRID_SIZE:
		return true
	for c in range(GRID_SIZE):
		if grid[row][c] != null:
			return false
	return true


func is_col_empty(col: int) -> bool:
	if col < 0 or col >= GRID_SIZE:
		return true
	for r in range(GRID_SIZE):
		if grid[r][col] != null:
			return false
	return true


func is_square_2x2_valid(top_row: int, left_col: int) -> bool:
	return top_row >= 0 and top_row <= GRID_SIZE - 2 and left_col >= 0 and left_col <= GRID_SIZE - 2


func get_square_2x2_cells(top_row: int, left_col: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if not is_square_2x2_valid(top_row, left_col):
		return cells
	for r in range(top_row, top_row + 2):
		for c in range(left_col, left_col + 2):
			cells.append(Vector2i(c, r))
	return cells


func is_square_2x2_empty(top_row: int, left_col: int) -> bool:
	if not is_square_2x2_valid(top_row, left_col):
		return true
	for r in range(top_row, top_row + 2):
		for c in range(left_col, left_col + 2):
			if grid[r][c] != null:
				return false
	return true


func get_square_2x2_tile_ids(top_row: int, left_col: int) -> Array[int]:
	var ids: Array[int] = []
	if not is_square_2x2_valid(top_row, left_col):
		return ids
	for r in range(top_row, top_row + 2):
		for c in range(left_col, left_col + 2):
			var tile := grid[r][c] as BoardTile
			if tile != null:
				ids.append(tile.id)
	return ids


func swap_tiles(row_a: int, col_a: int, row_b: int, col_b: int) -> Dictionary:
	if not is_valid_cell(row_a, col_a) or not is_valid_cell(row_b, col_b):
		return {"applied": false, "movements": []}
	if row_a == row_b and col_a == col_b:
		return {"applied": false, "movements": []}

	var tile_a := grid[row_a][col_a] as BoardTile
	var tile_b := grid[row_b][col_b] as BoardTile
	if tile_a == null or tile_b == null:
		return {"applied": false, "movements": []}

	grid[row_a][col_a] = tile_b
	grid[row_b][col_b] = tile_a
	tile_a.row = row_b
	tile_a.col = col_b
	tile_b.row = row_a
	tile_b.col = col_a

	var movements: Array[Dictionary] = [
		{
			"tile_id": tile_a.id,
			"from": Vector2i(col_a, row_a),
			"to": Vector2i(col_b, row_b),
			"value": tile_a.value,
		},
		{
			"tile_id": tile_b.id,
			"from": Vector2i(col_b, row_b),
			"to": Vector2i(col_a, row_a),
			"value": tile_b.value,
		},
	]
	return {"applied": true, "movements": movements}


func delete_square_2x2(top_row: int, left_col: int, spawn_if_empty: bool = true) -> Dictionary:
	if not is_square_2x2_valid(top_row, left_col) or is_square_2x2_empty(top_row, left_col):
		return {"applied": false, "removed_ids": [], "spawned_tile": null}

	var removed_ids: Array[int] = []
	for r in range(top_row, top_row + 2):
		for c in range(left_col, left_col + 2):
			var tile := grid[r][c] as BoardTile
			if tile != null:
				removed_ids.append(tile.id)
				grid[r][c] = null

	var spawned: BoardTile = null
	if spawn_if_empty and get_all_tiles().is_empty():
		spawned = spawn_random_tile()

	recalculate_highest_tile()
	return {"applied": true, "removed_ids": removed_ids, "spawned_tile": spawned}


func swap_rows(row_a: int, row_b: int) -> Dictionary:
	if row_a < 0 or row_a >= GRID_SIZE or row_b < 0 or row_b >= GRID_SIZE:
		return {"applied": false, "movements": []}
	if row_a == row_b:
		return {"applied": false, "movements": []}
	if is_row_empty(row_a) and is_row_empty(row_b):
		return {"applied": false, "movements": []}

	var movements: Array[Dictionary] = []
	for c in range(GRID_SIZE):
		var tile_a := grid[row_a][c] as BoardTile
		var tile_b := grid[row_b][c] as BoardTile
		grid[row_a][c] = tile_b
		grid[row_b][c] = tile_a

		if tile_a != null:
			tile_a.row = row_b
			tile_a.col = c
			movements.append({
				"tile_id": tile_a.id,
				"from": Vector2i(c, row_a),
				"to": Vector2i(c, row_b),
				"value": tile_a.value,
			})
		if tile_b != null:
			tile_b.row = row_a
			tile_b.col = c
			movements.append({
				"tile_id": tile_b.id,
				"from": Vector2i(c, row_b),
				"to": Vector2i(c, row_a),
				"value": tile_b.value,
			})

	return {"applied": true, "movements": movements}


func delete_tiles_with_value(target_value: int, spawn_if_empty: bool = true) -> Dictionary:
	if target_value <= 0:
		return {"applied": false, "removed_ids": [], "spawned_tile": null}

	var removed_ids: Array[int] = []
	for r in range(GRID_SIZE):
		for c in range(GRID_SIZE):
			var tile := grid[r][c] as BoardTile
			if tile != null and tile.value == target_value:
				removed_ids.append(tile.id)
				grid[r][c] = null

	if removed_ids.is_empty():
		return {"applied": false, "removed_ids": [], "spawned_tile": null}

	var spawned: BoardTile = null
	if spawn_if_empty and get_all_tiles().is_empty():
		spawned = spawn_random_tile()

	recalculate_highest_tile()
	return {"applied": true, "removed_ids": removed_ids, "spawned_tile": spawned}


func delete_row(row: int, spawn_if_empty: bool = true) -> Dictionary:
	if row < 0 or row >= GRID_SIZE or is_row_empty(row):
		return {"applied": false, "removed_ids": [], "spawned_tile": null}

	var removed_ids: Array[int] = []
	for c in range(GRID_SIZE):
		var tile := grid[row][c] as BoardTile
		if tile != null:
			removed_ids.append(tile.id)
			grid[row][c] = null

	var spawned: BoardTile = null
	if spawn_if_empty and get_all_tiles().is_empty():
		spawned = spawn_random_tile()

	recalculate_highest_tile()
	return {"applied": true, "removed_ids": removed_ids, "spawned_tile": spawned}


func delete_col(col: int, spawn_if_empty: bool = true) -> Dictionary:
	if col < 0 or col >= GRID_SIZE or is_col_empty(col):
		return {"applied": false, "removed_ids": [], "spawned_tile": null}

	var removed_ids: Array[int] = []
	for r in range(GRID_SIZE):
		var tile := grid[r][col] as BoardTile
		if tile != null:
			removed_ids.append(tile.id)
			grid[r][col] = null

	var spawned: BoardTile = null
	if spawn_if_empty and get_all_tiles().is_empty():
		spawned = spawn_random_tile()

	recalculate_highest_tile()
	return {"applied": true, "removed_ids": removed_ids, "spawned_tile": spawned}


func move_tile_to_empty(from_row: int, from_col: int, to_row: int, to_col: int) -> Dictionary:
	if not is_valid_cell(from_row, from_col) or not is_valid_cell(to_row, to_col):
		return {"applied": false, "movement": {}}
	if from_row == to_row and from_col == to_col:
		return {"applied": false, "movement": {}}

	var tile := grid[from_row][from_col] as BoardTile
	if tile == null or grid[to_row][to_col] != null:
		return {"applied": false, "movement": {}}

	grid[from_row][from_col] = null
	tile.row = to_row
	tile.col = to_col
	grid[to_row][to_col] = tile

	return {
		"applied": true,
		"movement": {
			"tile_id": tile.id,
			"from": Vector2i(from_col, from_row),
			"to": Vector2i(to_col, to_row),
			"value": tile.value,
		},
	}


func get_values_matrix() -> Array:
	var matrix: Array = []
	for r in range(GRID_SIZE):
		var row_vals: Array[int] = []
		for c in range(GRID_SIZE):
			var tile := grid[r][c] as BoardTile
			row_vals.append(tile.value if tile != null else 0)
		matrix.append(row_vals)
	return matrix


func load_values_matrix(matrix: Array) -> void:
	reset(false)
	for r in range(mini(matrix.size(), GRID_SIZE)):
		var row_vals: Array = matrix[r]
		for c in range(mini(row_vals.size(), GRID_SIZE)):
			var val := int(row_vals[c])
			if val > 0:
				place_tile(r, c, val)


func to_dict() -> Dictionary:
	var tiles_data: Array[Dictionary] = []
	for tile in get_all_tiles():
		tiles_data.append(tile.to_dict())
	return {
		"score": score,
		"best_score": best_score,
		"highest_tile": highest_tile,
		"move_count": move_count,
		"has_reached_2048": has_reached_2048,
		"next_tile_id": _next_tile_id,
		"tiles": tiles_data,
	}


func load_from_dict(data: Dictionary) -> void:
	_init_empty_grid()
	score = int(data.get("score", 0))
	best_score = int(data.get("best_score", 0))
	highest_tile = int(data.get("highest_tile", 0))
	move_count = int(data.get("move_count", 0))
	has_reached_2048 = bool(data.get("has_reached_2048", false))
	_next_tile_id = int(data.get("next_tile_id", 1))

	var tiles_data: Array = data.get("tiles", [])
	for entry in tiles_data:
		if entry is Dictionary:
			var tile := BoardTile.from_dict(entry)
			if is_valid_cell(tile.row, tile.col):
				grid[tile.row][tile.col] = tile
				if tile.id >= _next_tile_id:
					_next_tile_id = tile.id + 1


func _allocate_tile_id() -> int:
	var id := _next_tile_id
	_next_tile_id += 1
	return id


## Returns 4 lines of cell coordinates (Vector2i(col, row)) ordered from the
## destination edge toward the trailing edge for the given slide direction.
func _get_line_coords(direction: Direction) -> Array:
	var lines: Array = []
	match direction:
		Direction.LEFT:
			for r in range(GRID_SIZE):
				var line: Array[Vector2i] = []
				for c in range(GRID_SIZE):
					line.append(Vector2i(c, r))
				lines.append(line)
		Direction.RIGHT:
			for r in range(GRID_SIZE):
				var line: Array[Vector2i] = []
				for c in range(GRID_SIZE - 1, -1, -1):
					line.append(Vector2i(c, r))
				lines.append(line)
		Direction.UP:
			for c in range(GRID_SIZE):
				var line: Array[Vector2i] = []
				for r in range(GRID_SIZE):
					line.append(Vector2i(c, r))
				lines.append(line)
		Direction.DOWN:
			for c in range(GRID_SIZE):
				var line: Array[Vector2i] = []
				for r in range(GRID_SIZE - 1, -1, -1):
					line.append(Vector2i(c, r))
				lines.append(line)
	return lines


func _process_line(coords: Array[Vector2i], result: MoveResult) -> void:
	# Collect existing tiles in slide order (leading -> trailing).
	var existing: Array[BoardTile] = []
	for pos in coords:
		var tile := grid[pos.y][pos.x] as BoardTile
		if tile != null:
			existing.append(tile)

	if existing.is_empty():
		return

	# Clear line cells before writing compacted/merged results.
	for pos in coords:
		grid[pos.y][pos.x] = null

	var write_idx := 0
	var read_idx := 0
	while read_idx < existing.size():
		var target_pos: Vector2i = coords[write_idx]
		var first: BoardTile = existing[read_idx]
		var first_from := Vector2i(first.col, first.row)

		# Merge with next tile if values match (each tile can merge at most once per turn).
		if read_idx + 1 < existing.size() and existing[read_idx + 1].value == first.value:
			var second: BoardTile = existing[read_idx + 1]
			var second_from := Vector2i(second.col, second.row)
			var merged_value := first.value * 2
			var merged_tile := BoardTile.new(
				_allocate_tile_id(),
				merged_value,
				target_pos.y,
				target_pos.x
			)

			grid[target_pos.y][target_pos.x] = merged_tile
			result.moved = true
			result.score_gained += merged_value

			if first_from != target_pos:
				result.movements.append({
					"tile_id": first.id,
					"from": first_from,
					"to": target_pos,
					"value": first.value,
				})
			result.movements.append({
				"tile_id": second.id,
				"from": second_from,
				"to": target_pos,
				"value": second.value,
			})
			result.merges.append({
				"consumed_ids": [first.id, second.id],
				"result_tile": merged_tile,
				"at": target_pos,
				"value": merged_value,
			})

			if merged_value > highest_tile:
				highest_tile = merged_value
			if merged_value >= 2048 and not has_reached_2048:
				has_reached_2048 = true
				result.reached_2048 = true

			read_idx += 2
		else:
			first.row = target_pos.y
			first.col = target_pos.x
			grid[target_pos.y][target_pos.x] = first

			if first_from != target_pos:
				result.moved = true
				result.movements.append({
					"tile_id": first.id,
					"from": first_from,
					"to": target_pos,
					"value": first.value,
				})

			read_idx += 1

		write_idx += 1
