extends SceneTree
## Headless unit test suite for BoardModel, BoardTile, and MoveResult.
## Run with:
##   Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_board_model.gd

var _passed := 0
var _failed := 0


func _init() -> void:
	print("=== Running BoardModel Unit Tests ===")
	_test_reset_spawns_two_tiles()
	_test_slide_all_four_directions()
	_test_basic_merge_and_score()
	_test_double_merge_in_one_line()
	_test_no_chain_merge_in_single_turn()
	_test_right_alignment_merge_order()
	_test_gap_merge()
	_test_invalid_move_does_not_spawn_or_score()
	_test_game_over_full_board_no_merges()
	_test_not_game_over_when_horizontal_merge_exists()
	_test_not_game_over_when_vertical_merge_exists()
	_test_movement_and_merge_animation_metadata()
	_test_reached_2048_flag_triggers_once()
	_test_serialization_round_trip()

	print("=== Results: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _assert(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + message)
		print("  [FAIL] " + message)


func _assert_matrix(board: BoardModel, expected: Array, label: String) -> void:
	var actual := board.get_values_matrix()
	if actual == expected:
		_passed += 1
	else:
		_failed += 1
		var msg := "%s\n    expected: %s\n    actual:   %s" % [label, str(expected), str(actual)]
		push_error("FAIL: " + msg)
		print("  [FAIL] " + msg)


func _test_reset_spawns_two_tiles() -> void:
	var board := BoardModel.new()
	board.set_seed(42)
	var spawned := board.reset(true)
	_assert(spawned.size() == 2, "reset(true) should spawn 2 tiles")
	_assert(board.get_all_tiles().size() == 2, "board should contain 2 tiles after reset")
	_assert(board.score == 0, "score should be 0 after reset")
	_assert(board.move_count == 0, "move_count should be 0 after reset")
	_assert(spawned[0].id != spawned[1].id, "spawned tiles should have distinct IDs")
	for tile in spawned:
		_assert(tile.value == 2 or tile.value == 4, "spawned tile value must be 2 or 4")


func _test_slide_all_four_directions() -> void:
	var board := BoardModel.new()
	board.load_values_matrix([
		[0, 0, 0, 0],
		[0, 2, 0, 0],
		[0, 0, 4, 0],
		[0, 0, 0, 0],
	])

	var r_left := board.move(BoardModel.Direction.LEFT, false)
	_assert(r_left.moved, "slide LEFT should report moved=true")
	_assert_matrix(board, [
		[0, 0, 0, 0],
		[2, 0, 0, 0],
		[4, 0, 0, 0],
		[0, 0, 0, 0],
	], "slide LEFT")

	var r_up := board.move(BoardModel.Direction.UP, false)
	_assert(r_up.moved, "slide UP should report moved=true")
	_assert_matrix(board, [
		[2, 0, 0, 0],
		[4, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	], "slide UP")

	var r_right := board.move(BoardModel.Direction.RIGHT, false)
	_assert(r_right.moved, "slide RIGHT should report moved=true")
	_assert_matrix(board, [
		[0, 0, 0, 2],
		[0, 0, 0, 4],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	], "slide RIGHT")

	var r_down := board.move(BoardModel.Direction.DOWN, false)
	_assert(r_down.moved, "slide DOWN should report moved=true")
	_assert_matrix(board, [
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 2],
		[0, 0, 0, 4],
	], "slide DOWN")


func _test_basic_merge_and_score() -> void:
	var board := BoardModel.new()
	board.load_values_matrix([
		[2, 2, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	var res := board.move(BoardModel.Direction.LEFT, false)
	_assert(res.moved, "basic merge should report moved=true")
	_assert(res.score_gained == 4, "merging 2+2 should gain 4 points")
	_assert(board.score == 4, "board score should update to 4")
	_assert(board.best_score == 4, "best_score should track score")
	_assert(board.highest_tile == 4, "highest_tile should update to 4")
	_assert_matrix(board, [
		[4, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	], "basic merge LEFT")


func _test_double_merge_in_one_line() -> void:
	var board := BoardModel.new()
	board.load_values_matrix([
		[2, 2, 2, 2],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	var res := board.move(BoardModel.Direction.LEFT, false)
	_assert(res.score_gained == 8, "[2,2,2,2] LEFT should gain 8 points")
	_assert(res.merges.size() == 2, "[2,2,2,2] LEFT should record 2 merges")
	_assert_matrix(board, [
		[4, 4, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	], "double merge [2,2,2,2] LEFT")


func _test_no_chain_merge_in_single_turn() -> void:
	var board := BoardModel.new()
	board.load_values_matrix([
		[2, 2, 4, 0],
		[4, 2, 2, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	var res := board.move(BoardModel.Direction.LEFT, false)
	_assert(res.score_gained == 8, "each row should only merge 2+2->4 without chaining into 8")
	_assert_matrix(board, [
		[4, 4, 0, 0],
		[4, 4, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	], "no chain merge in one turn")


func _test_right_alignment_merge_order() -> void:
	var board := BoardModel.new()
	board.load_values_matrix([
		[2, 2, 2, 0],
		[0, 2, 2, 4],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	var res := board.move(BoardModel.Direction.RIGHT, false)
	_assert(res.score_gained == 8, "RIGHT merge order should gain 8")
	_assert_matrix(board, [
		[0, 0, 2, 4],
		[0, 0, 4, 4],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	], "RIGHT merge alignment ([2,2,2,0] -> [0,0,2,4])")


func _test_gap_merge() -> void:
	var board := BoardModel.new()
	board.load_values_matrix([
		[2, 0, 0, 2],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	var res := board.move(BoardModel.Direction.LEFT, false)
	_assert(res.moved and res.score_gained == 4, "gap merge should succeed")
	_assert_matrix(board, [
		[4, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	], "gap merge [2,0,0,2] LEFT")


func _test_invalid_move_does_not_spawn_or_score() -> void:
	var board := BoardModel.new()
	board.set_seed(123)
	board.load_values_matrix([
		[2, 4, 8, 16],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	var res := board.move(BoardModel.Direction.LEFT, true)
	_assert(not res.moved, "blocked LEFT move should report moved=false")
	_assert(res.spawned_tile == null, "blocked move must NOT spawn a tile")
	_assert(board.get_all_tiles().size() == 4, "tile count must stay 4 after invalid move")
	_assert(board.move_count == 0, "move_count must stay 0 after invalid move")


func _test_game_over_full_board_no_merges() -> void:
	var board := BoardModel.new()
	board.load_values_matrix([
		[2, 4, 2, 4],
		[4, 2, 4, 2],
		[2, 4, 2, 4],
		[4, 2, 4, 2],
	])
	_assert(not board.can_move(), "checkerboard full board should have can_move() == false")
	_assert(board.is_game_over(), "checkerboard full board should be game over")


func _test_not_game_over_when_horizontal_merge_exists() -> void:
	var board := BoardModel.new()
	board.load_values_matrix([
		[2, 4, 2, 4],
		[4, 2, 4, 2],
		[2, 4, 8, 8],
		[4, 2, 4, 2],
	])
	_assert(board.can_move(), "full board with horizontal pair should allow moves")
	_assert(not board.is_game_over(), "full board with horizontal pair is not game over")


func _test_not_game_over_when_vertical_merge_exists() -> void:
	var board := BoardModel.new()
	board.load_values_matrix([
		[2, 4, 2, 4],
		[4, 2, 4, 2],
		[2, 4, 8, 4],
		[4, 2, 8, 2],
	])
	_assert(board.can_move(), "full board with vertical pair should allow moves")
	_assert(not board.is_game_over(), "full board with vertical pair is not game over")


func _test_movement_and_merge_animation_metadata() -> void:
	var board := BoardModel.new()
	board.reset(false)
	var t1 := board.place_tile(0, 1, 2)
	var t2 := board.place_tile(0, 3, 2)

	var res := board.move(BoardModel.Direction.LEFT, false)
	_assert(res.merges.size() == 1, "should emit 1 merge entry")
	var merge_info: Dictionary = res.merges[0]
	_assert(merge_info["consumed_ids"] == [t1.id, t2.id], "consumed_ids should list merged tile IDs")
	_assert(merge_info["at"] == Vector2i(0, 0), "merge target should be (col=0, row=0)")
	_assert(merge_info["value"] == 4, "merge value should be 4")
	_assert((merge_info["result_tile"] as BoardTile).id != t1.id, "merged tile gets a new unique ID")
	_assert(res.movements.size() == 2, "both source tiles slid to (0,0)")


func _test_reached_2048_flag_triggers_once() -> void:
	var board := BoardModel.new()
	board.load_values_matrix([
		[1024, 1024, 0, 0],
		[1024, 1024, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	var res1 := board.move(BoardModel.Direction.LEFT, false)
	_assert(res1.reached_2048, "first 2048 merge should set reached_2048=true")
	_assert(board.has_reached_2048, "board should remember has_reached_2048=true")

	board.place_tile(2, 0, 1024)
	board.place_tile(2, 1, 1024)
	var res2 := board.move(BoardModel.Direction.LEFT, false)
	_assert(not res2.reached_2048, "subsequent 2048 merge should not re-trigger reached_2048")


func _test_serialization_round_trip() -> void:
	var board := BoardModel.new()
	board.set_seed(99)
	board.reset(false)
	board.place_tile(0, 0, 2)
	board.place_tile(0, 1, 2)
	board.move(BoardModel.Direction.LEFT, true)

	var snapshot := board.to_dict()
	var restored := BoardModel.new()
	restored.load_from_dict(snapshot)

	_assert_matrix(restored, board.get_values_matrix(), "restored matrix matches original")
	_assert(restored.score == board.score, "restored score matches")
	_assert(restored.best_score == board.best_score, "restored best_score matches")
	_assert(restored.highest_tile == board.highest_tile, "restored highest_tile matches")
	_assert(restored.move_count == board.move_count, "restored move_count matches")
	_assert(restored.to_dict() == snapshot, "full dictionary round-trip matches exactly")
