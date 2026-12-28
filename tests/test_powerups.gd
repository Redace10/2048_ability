extends SceneTree
## Comprehensive tests for Phase 5: all 5 powerups, targeting state machine,
## BoardModel mutations, edge-case guards, and Main UI/save integration.

const TEST_SAVE_PATH := "user://test_phase5_save.json"

var _passed := 0
var _failed := 0


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Running Phase 5 Powerup Tests ===")
	_test_board_swap_rows()
	_test_board_delete_value_and_empty_guard()
	_test_board_delete_row_and_col()
	_test_board_move_tile()
	_test_powerup_manager_targeting_flows()
	await _test_main_all_powerups_and_save()

	SaveManager.delete_save(TEST_SAVE_PATH)
	print("=== Results: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _assert(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + message)
		print("  [FAIL] " + message)


func _test_board_swap_rows() -> void:
	var board := BoardModel.new()
	board.load_values_matrix([
		[2, 4, 0, 0],
		[0, 0, 0, 0],
		[8, 0, 16, 0],
		[0, 0, 0, 0],
	])

	var same := board.swap_rows(0, 0)
	_assert(not bool(same["applied"]), "swapping a row with itself must fail")

	var both_empty := board.swap_rows(1, 3)
	_assert(not bool(both_empty["applied"]), "swapping two empty rows must fail")

	var ok := board.swap_rows(0, 2)
	_assert(bool(ok["applied"]), "swapping row 0 and row 2 should succeed")
	_assert((ok["movements"] as Array).size() == 4, "4 tiles moved between row 0 and row 2")
	_assert(board.get_values_matrix() == [
		[8, 0, 16, 0],
		[0, 0, 0, 0],
		[2, 4, 0, 0],
		[0, 0, 0, 0],
	], "row 0 and row 2 tiles should be swapped")
	_assert(board.get_tile(0, 0).row == 0 and board.get_tile(2, 0).row == 2, "BoardTile.row should update after swap")


func _test_board_delete_value_and_empty_guard() -> void:
	var board := BoardModel.new()
	board.set_seed(11)
	board.load_values_matrix([
		[2, 4, 2, 0],
		[0, 2, 8, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])

	var missing := board.delete_tiles_with_value(64, true)
	_assert(not bool(missing["applied"]), "deleting absent value should fail")

	var res := board.delete_tiles_with_value(2, true)
	_assert(bool(res["applied"]), "deleting 2s should succeed")
	_assert((res["removed_ids"] as Array).size() == 3, "should remove all three 2 tiles")
	_assert(res["spawned_tile"] == null, "board still has tiles so no fallback spawn needed")
	_assert(board.get_values_matrix() == [
		[0, 4, 0, 0],
		[0, 0, 8, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	], "only 2s should be removed")

	# Deleting the sole value on the board must spawn 1 tile so board is never empty.
	board.load_values_matrix([
		[4, 4, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	var wipe := board.delete_tiles_with_value(4, true)
	_assert(bool(wipe["applied"]), "wiping all 4s should succeed")
	_assert(wipe["spawned_tile"] != null, "empty-board guard must spawn 1 replacement tile")
	_assert(board.get_all_tiles().size() == 1, "board should have 1 tile after empty-board guard")


func _test_board_delete_row_and_col() -> void:
	var board := BoardModel.new()
	board.set_seed(17)
	board.load_values_matrix([
		[2, 4, 8, 16],
		[0, 0, 0, 0],
		[0, 32, 0, 0],
		[0, 64, 0, 0],
	])

	_assert(not bool(board.delete_row(1)["applied"]), "deleting empty row must fail")
	_assert(not bool(board.delete_col(2)["applied"]) == false, "col 2 has 8 so delete_col(2) succeeds")

	board.load_values_matrix([
		[2, 4, 8, 16],
		[0, 0, 0, 0],
		[0, 32, 0, 0],
		[0, 64, 0, 0],
	])
	var r_del := board.delete_row(0, true)
	_assert(bool(r_del["applied"]) and (r_del["removed_ids"] as Array).size() == 4, "delete_row(0) removes 4 tiles")
	_assert(board.is_row_empty(0), "row 0 should now be empty")

	var c_del := board.delete_col(1, true)
	_assert(bool(c_del["applied"]) and (c_del["removed_ids"] as Array).size() == 2, "delete_col(1) removes remaining 2 tiles")
	_assert(c_del["spawned_tile"] != null and board.get_all_tiles().size() == 1, "emptying board via col delete spawns 1 tile")


func _test_board_move_tile() -> void:
	var board := BoardModel.new()
	board.load_values_matrix([
		[2, 4, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])

	_assert(not bool(board.move_tile_to_empty(0, 0, 0, 1)["applied"]), "cannot move onto occupied cell")
	_assert(not bool(board.move_tile_to_empty(2, 2, 3, 3)["applied"]), "cannot move from empty cell")

	var moved_id := board.get_tile(0, 0).id
	var res := board.move_tile_to_empty(0, 0, 3, 3)
	_assert(bool(res["applied"]), "moving (0,0) to empty (3,3) should succeed")
	_assert(board.get_tile(0, 0) == null, "source cell should now be empty")
	_assert(board.get_tile(3, 3) != null and board.get_tile(3, 3).id == moved_id, "destination cell holds original tile ID")
	_assert(board.get_tile(3, 3).row == 3 and board.get_tile(3, 3).col == 3, "tile coords updated")


func _test_powerup_manager_targeting_flows() -> void:
	var board := BoardModel.new()
	var history := UndoHistory.new()
	var mgr := PowerupManager.new()

	board.load_values_matrix([
		[2, 4, 2, 0],
		[0, 8, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])

	# Swap rows: select row 0 -> tap row 0 again to deselect -> pick row 0 then row 1 -> execute.
	var start_swap := mgr.begin_targeting(PowerupTypes.Type.SWAP_ROWS, board, history)
	_assert(start_swap["status"] == "targeting", "SWAP_ROWS enters targeting")
	mgr.handle_cell_click(0, 0, board)
	_assert(mgr.target_mode == PowerupManager.TargetMode.SWAP_ROW_2 and mgr.selected_row == 0, "first click selects row 0")
	mgr.handle_cell_click(0, 2, board)
	_assert(mgr.target_mode == PowerupManager.TargetMode.SWAP_ROW_1 and mgr.selected_row == -1, "tapping same row deselects")
	mgr.handle_cell_click(0, 0, board)
	var swap_exec := mgr.handle_cell_click(1, 1, board)
	_assert(swap_exec["action"] == "execute" and int(swap_exec["row_a"]) == 0 and int(swap_exec["row_b"]) == 1, "second row click emits execute")
	_assert(not mgr.is_targeting(), "targeting clears after emitting execute")
	_assert(mgr.get_count(PowerupTypes.Type.SWAP_ROWS) == 1, "manager itself does not deduct before execution")

	# Delete value: tap 4 -> preview 4 -> tap 2 -> switch preview to 2 -> tap another 2 -> execute.
	mgr.begin_targeting(PowerupTypes.Type.DELETE_VALUE, board, history)
	mgr.handle_cell_click(0, 1, board)
	_assert(mgr.selected_value == 4, "first click previews value 4")
	mgr.handle_cell_click(0, 0, board)
	_assert(mgr.selected_value == 2, "clicking another value switches preview to 2")
	var del_exec := mgr.handle_cell_click(0, 2, board)
	_assert(del_exec["action"] == "execute" and int(del_exec["value"]) == 2, "tapping matching value confirms delete")

	# Delete row/col: empty row rejected, non-empty col accepted.
	mgr.begin_targeting(PowerupTypes.Type.DELETE_ROW_COL, board, history)
	var empty_row := mgr.handle_line_click(true, 3, board)
	_assert(empty_row["action"] == "invalid", "empty row click is rejected")
	var valid_col := mgr.handle_line_click(false, 1, board)
	_assert(valid_col["action"] == "execute" and not bool(valid_col["is_row"]) and int(valid_col["index"]) == 1, "non-empty col click executes")

	# Move tile: disabled on full board.
	var full_board := BoardModel.new()
	full_board.load_values_matrix([
		[2, 4, 2, 4],
		[4, 2, 4, 2],
		[2, 4, 2, 4],
		[4, 2, 4, 2],
	])
	_assert(not mgr.can_activate(PowerupTypes.Type.MOVE_TILE, full_board, history), "MOVE_TILE unavailable when board has 0 empty cells")

	# Move tile on board with empty cells.
	mgr.begin_targeting(PowerupTypes.Type.MOVE_TILE, board, history)
	mgr.handle_cell_click(0, 0, board)
	_assert(mgr.selected_source == Vector2i(0, 0), "source tile selected")
	var move_exec := mgr.handle_cell_click(3, 3, board)
	_assert(move_exec["action"] == "execute" and int(move_exec["to_row"]) == 3 and int(move_exec["to_col"]) == 3, "empty cell tap executes move")


func _test_main_all_powerups_and_save() -> void:
	SaveManager.delete_save(TEST_SAVE_PATH)
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main := main_scene.instantiate()
	main.save_path = TEST_SAVE_PATH
	main.auto_load_on_ready = true
	root.add_child(main)
	await process_frame

	# Verify starting kit = 1 of each powerup.
	for p_type in PowerupTypes.ALL_TYPES:
		_assert(main.powerup_manager.get_count(p_type) == 1, "starting kit has 1 charge for %s" % PowerupTypes.get_display_name(p_type))

	# Controlled board to exercise all 5 powerups through Main.
	main.board.set_seed(3)
	main.board.load_values_matrix([
		[2, 4, 2, 0],
		[8, 0, 16, 0],
		[0, 32, 0, 0],
		[0, 0, 0, 64],
	])
	main.get_node("SafeMargin/CenterVBox/BoardFrame/BoardView").sync_from_model(main.board, false)

	# 1) Swap Rows (row 0 <-> row 1)
	_assert(main.activate_powerup(PowerupTypes.Type.SWAP_ROWS), "activate SWAP_ROWS")
	var step_a: Dictionary = main.powerup_manager.handle_cell_click(0, 0, main.board)
	_assert(step_a["action"] == "updated", "row 0 selected")
	var step_b: Dictionary = main.powerup_manager.handle_cell_click(1, 0, main.board)
	_assert(await main.execute_powerup_action(step_b, false), "SWAP_ROWS executed")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.SWAP_ROWS) == 0, "SWAP_ROWS charge consumed")
	_assert(main.board.get_tile(0, 0).value == 8 and main.board.get_tile(1, 0).value == 2, "rows swapped on Main board")

	# 2) Undo via Undo powerup: reverts swap WITHOUT refunding SWAP_ROWS!
	_assert(main.activate_powerup(PowerupTypes.Type.UNDO), "activate UNDO powerup")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.UNDO) == 0, "UNDO charge consumed")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.SWAP_ROWS) == 0, "UNDO must NOT refund spent powerups")
	_assert(main.board.get_tile(0, 0).value == 2 and main.board.get_tile(1, 0).value == 8, "UNDO reverted the row swap")

	# 3) Delete Value X (clear all 2s)
	_assert(await main.execute_powerup_action({"type": PowerupTypes.Type.DELETE_VALUE, "value": 2}, false), "DELETE_VALUE executed")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.DELETE_VALUE) == 0, "DELETE_VALUE charge consumed")
	_assert(main.board.get_tile(0, 0) == null and main.board.get_tile(0, 2) == null, "both 2s removed")

	# 4) Delete Row/Col (clear row 1)
	_assert(await main.execute_powerup_action({"type": PowerupTypes.Type.DELETE_ROW_COL, "is_row": true, "index": 1}, false), "DELETE_ROW_COL executed")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.DELETE_ROW_COL) == 0, "DELETE_ROW_COL charge consumed")
	_assert(main.board.is_row_empty(1), "row 1 cleared")

	# 5) Move Tile (move 64 from (3,3) to (0,0))
	_assert(await main.execute_powerup_action({
		"type": PowerupTypes.Type.MOVE_TILE,
		"from_row": 3, "from_col": 3,
		"to_row": 0, "to_col": 0,
	}, false), "MOVE_TILE executed")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.MOVE_TILE) == 0, "MOVE_TILE charge consumed")
	_assert(main.board.get_tile(0, 0) != null and main.board.get_tile(0, 0).value == 64, "64 moved to (0,0)")

	# Give custom charges, save, reboot Main, and verify powerup charges persist!
	main.powerup_manager.set_count(PowerupTypes.Type.SWAP_ROWS, 3)
	main.powerup_manager.set_count(PowerupTypes.Type.MOVE_TILE, 2)
	main.save_current_state()
	main.queue_free()
	await process_frame

	var main2 := main_scene.instantiate()
	main2.save_path = TEST_SAVE_PATH
	main2.auto_load_on_ready = true
	root.add_child(main2)
	await process_frame

	_assert(main2.powerup_manager.get_count(PowerupTypes.Type.SWAP_ROWS) == 3, "saved SWAP_ROWS count restored")
	_assert(main2.powerup_manager.get_count(PowerupTypes.Type.MOVE_TILE) == 2, "saved MOVE_TILE count restored")
	_assert(main2.powerup_manager.get_count(PowerupTypes.Type.UNDO) == 0, "saved UNDO=0 count restored")
	main2.queue_free()
