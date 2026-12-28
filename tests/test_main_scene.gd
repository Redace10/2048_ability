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

	# Verify real ScreenTouch + ScreenDrag swipe pipeline moves tiles.
	main.board.set_seed(9)
	main.board.load_values_matrix([
		[0, 0, 2, 2],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	board_view.sync_from_model(main.board, false)
	var board_center := board_view.get_global_transform_with_canvas() * (board_view.size * 0.5)

	var touch_down := InputEventScreenTouch.new()
	touch_down.index = 0
	touch_down.pressed = true
	touch_down.position = board_center
	root.push_input(touch_down)

	var drag_left := InputEventScreenDrag.new()
	drag_left.index = 0
	drag_left.position = board_center + Vector2(-120.0, 0.0)
	drag_left.relative = Vector2(-120.0, 0.0)
	root.push_input(drag_left)

	var touch_up := InputEventScreenTouch.new()
	touch_up.index = 0
	touch_up.pressed = false
	touch_up.position = board_center + Vector2(-120.0, 0.0)
	root.push_input(touch_up)

	await process_frame
	_assert(main.board.score == 4, "Touch swipe LEFT should merge [0,0,2,2] into score 4")
	_assert(main.board.get_tile(0, 0) != null and main.board.get_tile(0, 0).value == 4, "Touch swipe LEFT should place 4 at (0,0)")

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
