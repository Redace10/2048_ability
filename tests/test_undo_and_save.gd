extends SceneTree
## Headless tests for UndoHistory, SaveManager, and Main undo/save-resume integration.

const TEST_SAVE_PATH := "user://test_phase4_save.json"
const CORRUPT_SAVE_PATH := "user://test_phase4_corrupt.json"

var _passed := 0
var _failed := 0


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("=== Running Phase 4 Undo & Save Tests ===")
	_test_undo_history_basic_and_capacity()
	_test_undo_history_deep_copy_and_steps()
	_test_save_manager_round_trip_and_errors()
	await _test_main_undo_and_persistence()

	SaveManager.delete_save(TEST_SAVE_PATH)
	SaveManager.delete_save(CORRUPT_SAVE_PATH)

	print("=== Results: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _assert(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		push_error("FAIL: " + message)
		print("  [FAIL] " + message)


func _test_undo_history_basic_and_capacity() -> void:
	var history := UndoHistory.new(3)
	_assert(not history.can_undo(), "empty history cannot undo")
	_assert(history.pop_snapshot().is_empty(), "popping empty history returns empty dict")

	history.push_snapshot({"step": 1})
	history.push_snapshot({"step": 2})
	history.push_snapshot({"step": 3})
	history.push_snapshot({"step": 4})

	_assert(history.size() == 3, "history should cap at max_entries=3")
	_assert(int(history.pop_snapshot().get("step", 0)) == 4, "LIFO pop returns step 4")
	_assert(int(history.pop_snapshot().get("step", 0)) == 3, "LIFO pop returns step 3")
	_assert(int(history.pop_snapshot().get("step", 0)) == 2, "oldest entry (step 1) was evicted")
	_assert(not history.can_undo(), "history should now be empty")


func _test_undo_history_deep_copy_and_steps() -> void:
	var history := UndoHistory.new(10)
	var snap := {"score": 10, "nested": {"x": 1}}
	history.push_snapshot(snap)
	snap["score"] = 999
	snap["nested"]["x"] = 42

	var peeked := history.peek_snapshot()
	_assert(int(peeked["score"]) == 10 and int(peeked["nested"]["x"]) == 1, "push_snapshot must deep-copy data")

	history.push_snapshot({"score": 20})
	history.push_snapshot({"score": 30})

	# Round-trip serialization.
	var serialized := history.to_array()
	var restored := UndoHistory.new(10)
	restored.load_from_array(serialized)
	_assert(restored.size() == 3, "restored history should have 3 snapshots")

	var two_back := restored.pop_steps(2)
	_assert(int(two_back["score"]) == 20, "pop_steps(2) should jump back 2 entries")
	_assert(restored.size() == 1, "1 entry should remain after popping 2 of 3")


func _test_save_manager_round_trip_and_errors() -> void:
	SaveManager.delete_save(TEST_SAVE_PATH)
	_assert(not SaveManager.has_save(TEST_SAVE_PATH), "deleted test save should not exist")
	_assert(SaveManager.load_game(TEST_SAVE_PATH).is_empty(), "loading missing save returns empty dict")

	var payload := {"best_score": 2048, "has_active_run": true}
	var err := SaveManager.save_game(payload, TEST_SAVE_PATH)
	_assert(err == OK, "save_game should succeed")
	_assert(SaveManager.has_save(TEST_SAVE_PATH), "save file should exist after save")

	var loaded := SaveManager.load_game(TEST_SAVE_PATH)
	_assert(int(loaded.get("best_score", 0)) == 2048, "loaded best_score should match")
	_assert(int(loaded.get("version", 0)) == SaveManager.SAVE_VERSION, "version tag should be saved")

	# Corrupt file should not crash.
	var f := FileAccess.open(CORRUPT_SAVE_PATH, FileAccess.WRITE)
	f.store_string("{not valid json")
	f.close()
	_assert(SaveManager.load_game(CORRUPT_SAVE_PATH).is_empty(), "corrupt JSON should safely return empty dict")


func _test_main_undo_and_persistence() -> void:
	SaveManager.delete_save(TEST_SAVE_PATH)
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var main := main_scene.instantiate()
	main.save_path = TEST_SAVE_PATH
	main.auto_load_on_ready = true
	root.add_child(main)
	await process_frame

	# Set deterministic board and test valid move + invalid move + undo.
	main.board.set_seed(5)
	main.board.load_values_matrix([
		[2, 2, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	main.undo_history.clear()
	main.max_score_this_run = 0
	var before_matrix: Array = main.board.get_values_matrix()

	await main.perform_move(BoardModel.Direction.LEFT, false)
	_assert(main.undo_history.size() == 1, "valid move should push 1 undo snapshot")
	_assert(main.board.score == 4, "score should be 4 after merge")
	_assert(main.max_score_this_run == 4, "max_score_this_run should advance to 4")

	# Invalid move (pushing into already-full left edge) should not add duplicate undo snapshot.
	main.board.load_values_matrix([
		[2, 4, 8, 16],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	main.board.score = 16
	main.board.best_score = 16
	main.max_score_this_run = 16
	var history_before_noop: int = main.undo_history.size()
	await main.perform_move(BoardModel.Direction.LEFT, false)
	_assert(main.undo_history.size() == history_before_noop, "no-op move must NOT push undo snapshot")

	# Undo restores original board & score while keeping best_score and max_score_this_run monotonic.
	var undid: bool = main.perform_undo()
	_assert(undid, "perform_undo should succeed")
	_assert(main.board.get_values_matrix() == before_matrix, "undo should restore exact pre-move matrix")
	_assert(main.board.score == 0, "undo should restore pre-move score (0)")
	_assert(main.board.best_score == 16, "undo must preserve best_score (16)")
	_assert(main.max_score_this_run == 16, "undo must NOT reduce max_score_this_run (anti-farming)")

	# Trigger Game Over via a move, then verify Undo escapes Game Over cleanly.
	main.board.load_values_matrix([
		[8, 16, 32, 64],
		[16, 32, 64, 128],
		[32, 64, 128, 256],
		[0, 128, 256, 512],
	])
	main.undo_history.clear()
	await main.perform_move(BoardModel.Direction.LEFT, false)
	var overlay := main.get_node("SafeMargin/CenterVBox/BoardFrame/GameOverOverlay") as Control
	var board_view := main.get_node("SafeMargin/CenterVBox/BoardFrame/BoardView") as BoardView
	_assert(overlay.visible, "GameOverOverlay should be visible after dead-end move")

	_assert(main.perform_undo(), "Undo should work even from Game Over")
	_assert(not overlay.visible, "Undo from Game Over should hide overlay")
	_assert(board_view.input_enabled, "Undo from Game Over should re-enable input")

	# Perform a fresh move so save file has a known board + undo history, then "restart" Main.
	main.board.load_values_matrix([
		[4, 4, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
		[0, 0, 0, 0],
	])
	main.undo_history.clear()
	await main.perform_move(BoardModel.Direction.LEFT, false)
	var saved_matrix: Array = main.board.get_values_matrix()
	var saved_score: int = main.board.score
	var saved_best: int = main.board.best_score
	var saved_max: int = main.max_score_this_run
	main.queue_free()
	await process_frame

	# Boot a second Main instance and verify it auto-resumes from disk.
	var main2 := main_scene.instantiate()
	main2.save_path = TEST_SAVE_PATH
	main2.auto_load_on_ready = true
	root.add_child(main2)
	await process_frame

	_assert(main2.board.get_values_matrix() == saved_matrix, "restarted Main should restore exact saved matrix")
	_assert(main2.board.score == saved_score, "restarted Main should restore saved score")
	_assert(main2.board.best_score == saved_best, "restarted Main should restore saved best_score")
	_assert(main2.max_score_this_run == saved_max, "restarted Main should restore max_score_this_run")
	_assert(main2.undo_history.size() == 1, "restarted Main should restore saved undo history")
	main2.queue_free()
