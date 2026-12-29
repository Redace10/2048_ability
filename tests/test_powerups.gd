extends SceneTree
## Comprehensive tests for all 6 powerups, SVG icon loading, PowerupDock info
## buttons/panel, targeting state machine, BoardModel mutations, edge-case
## guards, and Main UI/save integration.

const TEST_SAVE_PATH := "user://test_phase5_save.json"

var _passed := 0
var _failed := 0


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Running Powerup Tests (All 6 Powerups + Icons + Info) ===")
	_test_board_swap_tiles()
	_test_board_delete_value_and_empty_guard()
	_test_board_delete_row_and_col()
	_test_board_move_tile()
	_test_board_delete_square_2x2()
	_test_powerup_manager_targeting_flows()
	_test_tile_theme_distinct_colors_up_to_131072()
	_test_legacy_swap_rows_save_migration()
	await _test_main_merge_unlocks_and_anti_farming()
	await _test_main_all_powerups_icons_info_and_save()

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


func _test_board_swap_tiles() -> void:
	var board := BoardModel.new()
	board.load_values_matrix([
		[2, 4, 0, 0],
		[0, 0, 0, 0],
		[8, 0, 16, 0],
		[0, 0, 0, 0],
	])

	var same := board.swap_tiles(0, 0, 0, 0)
	_assert(not bool(same["applied"]), "swapping a tile with itself must fail")

	var with_empty := board.swap_tiles(0, 0, 1, 1)
	_assert(not bool(with_empty["applied"]), "swapping a tile with an empty cell must fail")

	var both_empty := board.swap_tiles(1, 0, 3, 3)
	_assert(not bool(both_empty["applied"]), "swapping two empty cells must fail")

	var id_a := board.get_tile(0, 0).id
	var id_b := board.get_tile(2, 2).id
	var ok := board.swap_tiles(0, 0, 2, 2)
	_assert(bool(ok["applied"]), "swapping (0,0) and (2,2) should succeed")
	_assert((ok["movements"] as Array).size() == 2, "2 tiles moved during swap_tiles")
	_assert(board.get_tile(0, 0).value == 16 and board.get_tile(0, 0).id == id_b, "(0,0) now holds tile 16")
	_assert(board.get_tile(2, 2).value == 2 and board.get_tile(2, 2).id == id_a, "(2,2) now holds tile 2")
	_assert(board.get_tile(0, 0).row == 0 and board.get_tile(0, 0).col == 0, "swapped tile A coords updated")
	_assert(board.get_tile(2, 2).row == 2 and board.get_tile(2, 2).col == 2, "swapped tile B coords updated")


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
	_assert(bool(board.delete_col(2)["applied"]), "col 2 has 8 so delete_col(2) succeeds")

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


func _test_board_delete_square_2x2() -> void:
	var board := BoardModel.new()
	board.set_seed(23)
	board.load_values_matrix([
		[2, 4, 0, 0],
		[8, 16, 0, 0],
		[0, 0, 32, 0],
		[0, 0, 0, 0],
	])

	_assert(not bool(board.delete_square_2x2(3, 0)["applied"]), "out-of-bounds 2x2 origin (3,0) must fail")
	_assert(not bool(board.delete_square_2x2(0, 2)["applied"]), "empty 2x2 square at (0,2) must fail")

	var res := board.delete_square_2x2(0, 0, true)
	_assert(bool(res["applied"]), "deleting non-empty top-left 2x2 should succeed")
	_assert((res["removed_ids"] as Array).size() == 4, "top-left 2x2 should remove all 4 tiles")
	_assert(res["spawned_tile"] == null, "tile at (2,2) remains so no fallback spawn")
	_assert(board.get_values_matrix() == [
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 32, 0],
		[0, 0, 0, 0],
	], "only the 2x2 region should be cleared")

	# Clearing the final remaining tile inside a 2x2 triggers the empty-board guard.
	var wipe := board.delete_square_2x2(2, 2, true)
	_assert(bool(wipe["applied"]) and (wipe["removed_ids"] as Array).size() == 1, "clearing bottom-right 2x2 removes 32")
	_assert(wipe["spawned_tile"] != null and board.get_all_tiles().size() == 1, "empty-board guard spawns 1 tile after 2x2 wipe")


func _test_powerup_manager_targeting_flows() -> void:
	var board := BoardModel.new()
	var history := UndoHistory.new()
	var mgr := PowerupManager.new()
	mgr.add_all_charges(1)

	# Swap tiles requires at least 2 tiles.
	board.load_values_matrix([
		[2, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	_assert(not mgr.can_activate(PowerupTypes.Type.SWAP_TILES, board, history), "SWAP_TILES unavailable with only 1 tile")

	board.load_values_matrix([
		[2, 4, 2, 0],
		[0, 8, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])

	# Swap tiles: empty cell rejected -> select (0,0) -> tap same to deselect -> pick (0,0) then (1,1) -> Confirm -> execute.
	var start_swap := mgr.begin_targeting(PowerupTypes.Type.SWAP_TILES, board, history)
	_assert(start_swap["status"] == "targeting" and not mgr.can_confirm_target(), "SWAP_TILES enters targeting with confirm disabled initially")
	var empty_swap := mgr.handle_cell_click(3, 3, board)
	_assert(empty_swap["action"] == "invalid", "tapping empty cell in SWAP_TILE_1 is rejected")
	mgr.handle_cell_click(0, 0, board)
	_assert(mgr.target_mode == PowerupManager.TargetMode.SWAP_TILE_2 and mgr.selected_source == Vector2i(0, 0), "first click selects tile (0,0)")
	mgr.handle_cell_click(0, 0, board)
	_assert(mgr.target_mode == PowerupManager.TargetMode.SWAP_TILE_1 and mgr.selected_source == Vector2i(-1, -1), "tapping same tile deselects")
	mgr.handle_cell_click(0, 0, board)
	var empty_second := mgr.handle_cell_click(2, 2, board)
	_assert(empty_second["action"] == "invalid", "tapping empty cell in SWAP_TILE_2 is rejected")
	var swap_preview := mgr.handle_cell_click(1, 1, board)
	_assert(swap_preview["action"] == "updated" and mgr.target_mode == PowerupManager.TargetMode.SWAP_TILE_CONFIRM and mgr.can_confirm_target(), "second tile click enters SWAP_TILE_CONFIRM")
	var swap_exec := mgr.confirm_current_target(board)
	_assert(
		swap_exec["action"] == "execute"
		and int(swap_exec["row_a"]) == 0 and int(swap_exec["col_a"]) == 0
		and int(swap_exec["row_b"]) == 1 and int(swap_exec["col_b"]) == 1,
		"Confirm emits SWAP_TILES execute"
	)
	_assert(not mgr.is_targeting(), "targeting clears after emitting execute")
	_assert(mgr.get_count(PowerupTypes.Type.SWAP_TILES) == 1, "manager itself does not deduct before execution")

	# Delete value: tap 4 -> preview 4 -> tap 2 -> switch preview to 2 -> Confirm -> execute.
	mgr.begin_targeting(PowerupTypes.Type.DELETE_VALUE, board, history)
	mgr.handle_cell_click(0, 1, board)
	_assert(mgr.selected_value == 4 and mgr.can_confirm_target(), "first click previews value 4 and enables confirm")
	mgr.handle_cell_click(0, 0, board)
	_assert(mgr.selected_value == 2, "clicking another value switches preview to 2")
	var del_exec := mgr.confirm_current_target(board)
	_assert(del_exec["action"] == "execute" and int(del_exec["value"]) == 2, "Confirm executes DELETE_VALUE")

	# Delete row/col: empty row rejected, non-empty col enters confirm -> Confirm -> execute.
	mgr.begin_targeting(PowerupTypes.Type.DELETE_ROW_COL, board, history)
	var empty_row := mgr.handle_line_click(true, 3, board)
	_assert(empty_row["action"] == "invalid", "empty row click is rejected")
	var col_preview := mgr.handle_line_click(false, 1, board)
	_assert(col_preview["action"] == "updated" and mgr.can_confirm_target(), "non-empty col click enters confirm state")
	var valid_col := mgr.confirm_current_target(board)
	_assert(valid_col["action"] == "execute" and not bool(valid_col["is_row"]) and int(valid_col["index"]) == 1, "Confirm executes DELETE_ROW_COL")

	# Move tile: disabled on full board.
	var full_board := BoardModel.new()
	full_board.load_values_matrix([
		[2, 4, 2, 4],
		[4, 2, 4, 2],
		[2, 4, 2, 4],
		[4, 2, 4, 2],
	])
	_assert(not mgr.can_activate(PowerupTypes.Type.MOVE_TILE, full_board, history), "MOVE_TILE unavailable when board has 0 empty cells")

	# Move tile on board with empty cells: source -> dest preview -> Confirm -> execute.
	mgr.begin_targeting(PowerupTypes.Type.MOVE_TILE, board, history)
	mgr.handle_cell_click(0, 0, board)
	_assert(mgr.selected_source == Vector2i(0, 0) and not mgr.can_confirm_target(), "source tile selected")
	var move_preview := mgr.handle_cell_click(3, 3, board)
	_assert(move_preview["action"] == "updated" and mgr.can_confirm_target(), "empty cell tap enters MOVE_CONFIRM")
	var move_exec := mgr.confirm_current_target(board)
	_assert(move_exec["action"] == "execute" and int(move_exec["to_row"]) == 3 and int(move_exec["to_col"]) == 3, "Confirm executes MOVE_TILE")

	# Delete 2x2 square: empty bottom-right rejected; top-left previews; right edge clamps; Confirm executes.
	mgr.begin_targeting(PowerupTypes.Type.DELETE_SQUARE_2X2, board, history)
	var empty_sq := mgr.handle_cell_click(3, 3, board)
	_assert(empty_sq["action"] == "invalid", "empty 2x2 square at clamped (2,2) is rejected")
	var preview_sq := mgr.handle_cell_click(0, 0, board)
	_assert(preview_sq["action"] == "updated" and mgr.selected_square == Vector2i(0, 0) and mgr.can_confirm_target(), "tapping (0,0) previews top-left 2x2")
	mgr.handle_cell_click(0, 3, board) # clamps to (top_row=0, left_col=2) which contains (0,2)=2
	_assert(mgr.selected_square == Vector2i(2, 0), "tapping right edge (0,3) clamps to 2x2 origin (left_col=2, top_row=0)")
	var confirm_exec := mgr.confirm_current_target(board)
	_assert(
		confirm_exec["action"] == "execute"
		and int(confirm_exec["top_row"]) == 0 and int(confirm_exec["left_col"]) == 2,
		"confirm_current_target executes selected 2x2 square"
	)

	# Undo enters UNDO_CONFIRM with Confirm enabled immediately.
	history.push_snapshot(board.to_dict())
	var undo_start := mgr.begin_targeting(PowerupTypes.Type.UNDO, board, history)
	_assert(undo_start["status"] == "targeting" and mgr.can_confirm_target(), "UNDO enters UNDO_CONFIRM with Confirm enabled")
	var undo_exec := mgr.confirm_current_target(board)
	_assert(undo_exec["action"] == "execute" and undo_exec["type"] == PowerupTypes.Type.UNDO, "Confirm executes UNDO")


func _test_tile_theme_distinct_colors_up_to_131072() -> void:
	var values := [2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384, 32768, 65536, 131072]
	var seen: Dictionary = {}
	for v in values:
		var col := TileTheme.get_tile_bg_color(v)
		var key := col.to_html(false)
		_assert(not seen.has(key), "tile %d color %s must be unique (not shared with %s)" % [v, key, str(seen.get(key, ""))])
		seen[key] = v

	var c131072 := TileTheme.get_tile_bg_color(131072)
	_assert(c131072 == TileTheme.SUPER_TILE_COLOR, "131072 must use the existing darkest color (#2c1e22)")
	for v in values:
		if v != 131072:
			_assert(c131072.get_luminance() < TileTheme.get_tile_bg_color(v).get_luminance(), "131072 should be darker than tile %d" % v)


func _test_legacy_swap_rows_save_migration() -> void:
	var mgr := PowerupManager.new()
	mgr.load_from_dict({
		"undo": 2,
		"swap_rows": 4,
		"delete_value": 0,
		"delete_row_col": 1,
		"move_tile": 3,
	})
	_assert(mgr.get_count(PowerupTypes.Type.SWAP_TILES) == 3, "legacy swap_rows charge migrates to SWAP_TILES and clamps to MAX_CHARGES=3")
	_assert(mgr.get_count(PowerupTypes.Type.DELETE_SQUARE_2X2) == 0, "new DELETE_SQUARE_2X2 defaults to starting charge 0")


func _test_main_merge_unlocks_and_anti_farming() -> void:
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main := main_scene.instantiate()
	main.save_path = ""
	main.auto_load_on_ready = false
	root.add_child(main)
	await process_frame

	# All powerups start locked at 0 until earned by combining tiles.
	for p_type in PowerupTypes.ALL_TYPES:
		_assert(main.powerup_manager.get_count(p_type) == 0, "fresh game starts with 0 charges for %s" % PowerupTypes.get_display_name(p_type))

	# Test each unlock tier with least-owned tiebreaker priority:
	# 128 -> Undo
	var board_view := main.get_node("SafeMargin/CenterVBox/BoardFrame/BoardView") as BoardView
	main.board.load_values_matrix([
		[64, 64, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	board_view.sync_from_model(main.board, false)
	await main.perform_move(BoardModel.Direction.LEFT, false)
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.UNDO) == 1, "combining 64+64 -> 128 grants +1 Undo")

	# 256 tier (Swap Tiles / Move Tile): grants +1 to whichever has fewer charges.
	main.powerup_manager.set_count(PowerupTypes.Type.SWAP_TILES, 2)
	main.powerup_manager.set_count(PowerupTypes.Type.MOVE_TILE, 0)
	main.board.load_values_matrix([
		[128, 128, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	board_view.sync_from_model(main.board, false)
	await main.perform_move(BoardModel.Direction.LEFT, false)
	_assert(
		main.powerup_manager.get_count(PowerupTypes.Type.MOVE_TILE) == 1 and main.powerup_manager.get_count(PowerupTypes.Type.SWAP_TILES) == 2,
		"256 merge prioritizes Move Tile when Move (0) < Swap (2)"
	)

	# 512 tier (Delete # / Row-Col / 2x2): prioritizes the one with the fewest charges.
	main.powerup_manager.set_count(PowerupTypes.Type.DELETE_VALUE, 2)
	main.powerup_manager.set_count(PowerupTypes.Type.DELETE_ROW_COL, 1)
	main.powerup_manager.set_count(PowerupTypes.Type.DELETE_SQUARE_2X2, 0)
	main.board.load_values_matrix([
		[256, 256, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	board_view.sync_from_model(main.board, false)
	await main.perform_move(BoardModel.Direction.LEFT, false)
	_assert(
		main.powerup_manager.get_count(PowerupTypes.Type.DELETE_SQUARE_2X2) == 1
		and main.powerup_manager.get_count(PowerupTypes.Type.DELETE_ROW_COL) == 1
		and main.powerup_manager.get_count(PowerupTypes.Type.DELETE_VALUE) == 2,
		"512 merge prioritizes Clear 2x2 when 2x2 (0) < Row/Col (1) < Delete # (2)"
	)

	# Verify powerups cap at MAX_CHARGES = 3.
	main.powerup_manager.add_charge(PowerupTypes.Type.UNDO, 10)
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.UNDO) == 3, "powerups must be capped at 3")

	# Undoing a 256 merge revokes the earned powerup AND allows swiping right after!
	main.powerup_manager.set_count(PowerupTypes.Type.UNDO, 2)
	main.powerup_manager.set_count(PowerupTypes.Type.SWAP_TILES, 1)
	main.powerup_manager.set_count(PowerupTypes.Type.MOVE_TILE, 0)
	main.board.load_values_matrix([
		[128, 128, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	board_view.sync_from_model(main.board, false)
	await main.perform_move(BoardModel.Direction.LEFT, false)
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.SWAP_TILES) == 1 and main.powerup_manager.get_count(PowerupTypes.Type.MOVE_TILE) == 1, "merging 256 prioritizes least-owned Move Tile (0 -> 1)")

	_assert(main.activate_powerup(PowerupTypes.Type.UNDO), "select UNDO powerup")
	_assert(board_view.is_targeting_mode, "UNDO enters targeting mode on BoardView")
	var undo_step: Dictionary = main.powerup_manager.confirm_current_target(main.board)
	_assert(await main.execute_powerup_action(undo_step, false), "confirm UNDO to revert 256 merge")
	_assert(not board_view.is_targeting_mode and board_view.input_enabled, "BoardView targeting mode must clear after Undo so swiping works immediately")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.UNDO) == 1, "UNDO spent 1 charge (2 -> 1)")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.SWAP_TILES) == 1 and main.powerup_manager.get_count(PowerupTypes.Type.MOVE_TILE) == 0, "Undoing 256 merge revokes only the earned Move Tile (1 -> 0) and leaves Swap at 1")

	# Verify swiping / moving works immediately after Undo!
	var post_undo_move: MoveResult = await main.perform_move(BoardModel.Direction.LEFT, false)
	_assert(post_undo_move.moved, "Player must be able to move/swipe immediately after Undo")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.MOVE_TILE) == 1, "Re-making 256 after undoing legitimately re-earns Move Tile")

	# Capped tier edge case: if both 256 powerups are already at 3, merging 256 awards nothing and Undo keeps both at 3.
	main.powerup_manager.set_count(PowerupTypes.Type.UNDO, 1)
	main.powerup_manager.set_count(PowerupTypes.Type.SWAP_TILES, 3)
	main.powerup_manager.set_count(PowerupTypes.Type.MOVE_TILE, 3)
	main.board.load_values_matrix([
		[128, 128, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	board_view.sync_from_model(main.board, false)
	await main.perform_move(BoardModel.Direction.LEFT, false)
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.SWAP_TILES) == 3 and main.powerup_manager.get_count(PowerupTypes.Type.MOVE_TILE) == 3, "both stay capped at 3")
	_assert(main.activate_powerup(PowerupTypes.Type.UNDO), "select UNDO for capped-tier test")
	var undo_capped: Dictionary = main.powerup_manager.confirm_current_target(main.board)
	_assert(await main.execute_powerup_action(undo_capped, false), "confirm UNDO on capped merge")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.SWAP_TILES) == 3 and main.powerup_manager.get_count(PowerupTypes.Type.MOVE_TILE) == 3, "capped powerups remain 3 on undo")

	main.queue_free()
	await process_frame


func _test_main_all_powerups_icons_info_and_save() -> void:
	SaveManager.delete_save(TEST_SAVE_PATH)
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main := main_scene.instantiate()
	main.save_path = TEST_SAVE_PATH
	main.auto_load_on_ready = true
	root.add_child(main)
	await process_frame

	var dock := main.get_node("SafeMargin/CenterVBox/PowerupDock") as PowerupDock
	_assert(dock != null, "PowerupDock exists in main scene")

	# Verify starting charges = 0 for all 6 powerups, icons loaded, and info buttons present.
	_assert(PowerupTypes.ALL_TYPES.size() == 6, "there should be exactly 6 powerups")
	for p_type in PowerupTypes.ALL_TYPES:
		_assert(main.powerup_manager.get_count(p_type) == 0, "fresh game starts with 0 charges for %s" % PowerupTypes.get_display_name(p_type))
		var p_btn := dock.get_powerup_button(p_type)
		var icon_rect := dock.get_powerup_icon_rect(p_type)
		var info_btn := dock.get_info_button(p_type)
		_assert(p_btn != null and p_btn.text == "", "powerup button uses icon rather than text for %s" % PowerupTypes.get_display_name(p_type))
		_assert(icon_rect != null and icon_rect.texture != null, "powerup SVG icon loaded for %s" % PowerupTypes.get_display_name(p_type))
		_assert(dock.get_charge_bars(p_type).size() == 3, "each powerup button renders 3 charge bars for %s" % PowerupTypes.get_display_name(p_type))
		_assert(info_btn != null and not info_btn.disabled, "info button exists and is enabled for %s" % PowerupTypes.get_display_name(p_type))

	# Grant 1 of each powerup to exercise all 6 execution flows through Main.
	main.powerup_manager.add_all_charges(1)

	# Verify info button opens bottom InfoPanel with earn instructions and zero layout shift.
	var dock_height_idle: float = dock.size.y
	_assert(not dock.is_info_visible(), "info panel hidden initially")
	dock.get_info_button(PowerupTypes.Type.DELETE_SQUARE_2X2).pressed.emit()
	await process_frame
	_assert(dock.is_info_visible() and dock.get_active_info_type() == int(PowerupTypes.Type.DELETE_SQUARE_2X2), "info button opens info panel for DELETE_SQUARE_2X2")
	_assert(dock.get_info_earn_text().contains("512"), "info panel explains combining into 512 earns +1")
	_assert(is_equal_approx(dock.size.y, dock_height_idle), "opening info panel must NOT change dock height")
	dock.get_info_button(PowerupTypes.Type.SWAP_TILES).pressed.emit()
	await process_frame
	_assert(dock.is_info_visible() and dock.get_active_info_type() == int(PowerupTypes.Type.SWAP_TILES), "info button switches info panel to SWAP_TILES")
	_assert(dock.get_info_earn_text().contains("256"), "info panel explains combining into 256 earns +1")
	dock.get_info_button(PowerupTypes.Type.SWAP_TILES).pressed.emit()
	await process_frame
	_assert(not dock.is_info_visible() and dock.get_active_info_type() == -1, "pressing same info button again closes info panel")
	_assert(is_equal_approx(dock.size.y, dock_height_idle), "closing info panel keeps dock height constant")

	# Controlled board to exercise all 6 powerups through Main with Confirm button flow.
	main.board.set_seed(3)
	main.board.load_values_matrix([
		[2, 4, 2, 0],
		[8, 0, 16, 0],
		[0, 32, 128, 0],
		[0, 0, 256, 64],
	])
	main.get_node("SafeMargin/CenterVBox/BoardFrame/BoardView").sync_from_model(main.board, false)

	# 1) Swap Tiles ((0,0)=2 <-> (1,0)=8) via bottom Confirm button
	_assert(main.activate_powerup(PowerupTypes.Type.SWAP_TILES), "activate SWAP_TILES")
	_assert(dock.is_targeting_panel_visible() and dock.get_confirm_button().visible and dock.get_confirm_button().disabled, "Confirm button visible at bottom (disabled until 2 tiles picked)")
	_assert(is_equal_approx(dock.size.y, dock_height_idle), "entering targeting keeps dock height constant")
	var step_a: Dictionary = main.powerup_manager.handle_cell_click(0, 0, main.board)
	_assert(step_a["action"] == "updated", "tile (0,0) selected")
	var step_b: Dictionary = main.powerup_manager.handle_cell_click(1, 0, main.board)
	_assert(step_b["action"] == "updated" and main.powerup_manager.can_confirm_target(), "second tile enters SWAP_TILE_CONFIRM")
	var swap_confirmed: Dictionary = main.powerup_manager.confirm_current_target(main.board)
	_assert(await main.execute_powerup_action(swap_confirmed, false), "SWAP_TILES executed via Confirm")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.SWAP_TILES) == 0, "SWAP_TILES charge consumed")
	_assert(main.board.get_tile(0, 0).value == 8 and main.board.get_tile(1, 0).value == 2, "tiles swapped on Main board")

	# 2) Undo via Undo powerup + Confirm: reverts swap WITHOUT refunding SWAP_TILES!
	_assert(main.activate_powerup(PowerupTypes.Type.UNDO), "activate UNDO powerup")
	_assert(dock.is_targeting_panel_visible() and not dock.get_confirm_button().disabled, "UNDO enables Confirm button immediately")
	var undo_confirmed: Dictionary = main.powerup_manager.confirm_current_target(main.board)
	_assert(await main.execute_powerup_action(undo_confirmed, false), "UNDO executed via Confirm")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.UNDO) == 0, "UNDO charge consumed")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.SWAP_TILES) == 0, "UNDO must NOT refund spent powerups")
	_assert(main.board.get_tile(0, 0).value == 2 and main.board.get_tile(1, 0).value == 8, "UNDO reverted the tile swap")

	# 3) Delete Number (clear all 2s)
	_assert(await main.execute_powerup_action({"type": PowerupTypes.Type.DELETE_VALUE, "value": 2}, false), "DELETE_VALUE executed")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.DELETE_VALUE) == 0, "DELETE_VALUE charge consumed")
	_assert(main.board.get_tile(0, 0) == null and main.board.get_tile(0, 2) == null, "both 2s removed")

	# 4) Clear Row/Col (clear row 1)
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

	# 6) Delete Square of 2x2 (clear bottom-right 2x2 covering (2,2)=128 and (3,2)=256)
	_assert(await main.execute_powerup_action({
		"type": PowerupTypes.Type.DELETE_SQUARE_2X2,
		"top_row": 2, "left_col": 2,
	}, false), "DELETE_SQUARE_2X2 executed")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.DELETE_SQUARE_2X2) == 0, "DELETE_SQUARE_2X2 charge consumed")
	_assert(main.board.is_square_2x2_empty(2, 2), "bottom-right 2x2 square cleared")
	_assert(main.board.get_tile(0, 0) != null and main.board.get_tile(0, 0).value == 64, "tiles outside 2x2 remain intact")
	_assert(main.powerup_manager.get_total_used() == 6, "total powerups used should be 6 after using all 6 powerups")
	_assert(main.powerup_manager.get_used_count(PowerupTypes.Type.SWAP_TILES) == 1, "SWAP_TILES used count should be 1")
	_assert(main.powerup_manager.get_used_count(PowerupTypes.Type.DELETE_SQUARE_2X2) == 1, "DELETE_SQUARE_2X2 used count should be 1")

	# Info buttons remain clickable even when charges are 0.
	_assert(not dock.get_info_button(PowerupTypes.Type.UNDO).disabled, "info button remains enabled at 0 charges")

	# Give custom charges (capped at 3), save, reboot Main, and verify powerup charges persist!
	main.powerup_manager.set_count(PowerupTypes.Type.SWAP_TILES, 3)
	main.powerup_manager.set_count(PowerupTypes.Type.MOVE_TILE, 2)
	main.powerup_manager.set_count(PowerupTypes.Type.DELETE_SQUARE_2X2, 5)
	main.save_current_state()
	main.queue_free()
	await process_frame

	var main2 := main_scene.instantiate()
	main2.save_path = TEST_SAVE_PATH
	main2.auto_load_on_ready = true
	root.add_child(main2)
	await process_frame

	_assert(main2.powerup_manager.get_count(PowerupTypes.Type.SWAP_TILES) == 3, "saved SWAP_TILES count restored")
	_assert(main2.powerup_manager.get_count(PowerupTypes.Type.MOVE_TILE) == 2, "saved MOVE_TILE count restored")
	_assert(main2.powerup_manager.get_count(PowerupTypes.Type.DELETE_SQUARE_2X2) == 3, "saved DELETE_SQUARE_2X2 count capped and restored to 3")
	_assert(main2.powerup_manager.get_count(PowerupTypes.Type.UNDO) == 0, "saved UNDO=0 count restored")
	_assert(main2.powerup_manager.get_total_used() == 6, "saved total powerups used restored to 6")
	main2.queue_free()
