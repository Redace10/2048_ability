extends SceneTree
## Headless integration test verifying Main, BoardView, TileView, and GameHUD wiring.

var _passed := 0
var _failed := 0


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Running Main Scene Integration Tests ===")
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	_assert(main_scene != null, "main.tscn should load cleanly")

	var main := main_scene.instantiate()
	main.save_path = ""
	main.auto_load_on_ready = false
	root.add_child(main)
	await process_frame

	var board_view := main.get_node("SafeMargin/CenterVBox/BoardFrame/BoardView") as BoardView
	var game_over_overlay := main.get_node("SafeMargin/CenterVBox/BoardFrame/GameOverOverlay") as Control
	var score_label := main.get_node("SafeMargin/CenterVBox/HUD/TopRow/ScoreGroup/ScoreCard/Margin/VBox/ScoreValue") as Label

	_assert(board_view != null, "BoardView node should exist")
	_assert(board_view.get_tile_node_count() == 2, "Initial game should render 2 TileView nodes")
	_assert(not game_over_overlay.visible, "GameOverOverlay should be hidden at start")

	# Load a controlled board, perform a move, verify tile count & score HUD update.
	main.board.set_seed(7)
	main.board.load_values_matrix([
		[2, 2, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	board_view.sync_from_model(main.board, false)
	_assert(board_view.get_tile_node_count() == 2, "Synced board should have 2 tiles")

	await main.perform_move(BoardModel.Direction.LEFT, false)
	_assert(main.board.score == 4, "Score should be 4 after merging 2+2")
	_assert(score_label.text == "4", "HUD Score label should display '4'")
	_assert(board_view.get_tile_node_count() == 2, "1 merged tile + 1 spawned tile = 2 tiles")

	# Verify animated move completes cleanly and syncs tile count.
	main.board.load_values_matrix([
		[4, 4, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	board_view.sync_from_model(main.board, false)
	await main.perform_move(BoardModel.Direction.LEFT, true)
	_assert(not board_view.is_animating, "BoardView should finish animating")
	_assert(board_view.get_tile_node_count() == 2, "Animated merge + spawn should leave 2 tile views")

	# Verify game over triggers overlay when a move fills the last slot with no merges.
	main.board.load_values_matrix([
		[4, 2, 4, 2],
		[2, 4, 2, 4],
		[4, 2, 4, 2],
		[2, 4, 8, 8],
	])
	board_view.sync_from_model(main.board, false)
	# Force deterministic game-over state check via non-spawning or full check:
	main.board.load_values_matrix([
		[4, 2, 4, 2],
		[2, 4, 2, 4],
		[4, 2, 4, 2],
		[0, 2, 4, 2],
	])
	# After sliding LEFT, row 3 becomes [2,4,2,0], spawned tile at (3,3) could be 2 or 4.
	# Test _show_game_over directly via a guaranteed dead-end move:
	main.board.load_values_matrix([
		[8, 16, 32, 64],
		[16, 32, 64, 128],
		[32, 64, 128, 256],
		[0, 128, 256, 512],
	])
	board_view.sync_from_model(main.board, false)
	await main.perform_move(BoardModel.Direction.LEFT, false)
	_assert(game_over_overlay.visible, "GameOverOverlay should appear when no moves remain")
	_assert(not board_view.input_enabled, "Board input should disable on game over")

	# Verify New Game resets everything cleanly.
	main.start_new_game()
	_assert(not game_over_overlay.visible, "start_new_game should hide GameOverOverlay")
	_assert(board_view.input_enabled, "start_new_game should re-enable input")
	_assert(board_view.get_tile_node_count() == 2, "start_new_game should render 2 fresh tiles")
	_assert(score_label.text == "0", "start_new_game should reset score HUD to '0'")

	main.queue_free()
	print("=== Results: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _assert(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + message)
		print("  [FAIL] " + message)
