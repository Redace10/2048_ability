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

	# Verify a touch swipe starting OUTSIDE the board grid does NOT move tiles.
	var outside_pos := board_view.get_global_transform_with_canvas() * Vector2(board_view.size.x * 0.5, -60.0)
	var out_down := InputEventScreenTouch.new()
	out_down.index = 0
	out_down.pressed = true
	out_down.position = outside_pos
	root.push_input(out_down)

	var out_drag := InputEventScreenDrag.new()
	out_drag.index = 0
	out_drag.position = outside_pos + Vector2(-120.0, 0.0)
	out_drag.relative = Vector2(-120.0, 0.0)
	root.push_input(out_drag)

	var out_up := InputEventScreenTouch.new()
	out_up.index = 0
	out_up.pressed = false
	out_up.position = outside_pos + Vector2(-120.0, 0.0)
	root.push_input(out_up)

	await process_frame
	_assert(main.board.score == 0, "Touch swipe starting outside the grid must NOT move tiles")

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

	# Verify Share button while playing (HUD) and on Game Over screen.
	var hud_node := main.get_node("SafeMargin/CenterVBox/HUD") as GameHUD
	var hud_share_btn := hud_node.get_share_button()
	var hud_share_icon := hud_node.get_share_icon_rect()
	var game_over_share_btn := main.get_node("SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/ButtonRow/ShareButton") as Button
	var game_over_share_feedback := main.get_node("SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/ShareFeedbackLabel") as Label
	_assert(hud_share_btn != null and hud_share_btn.text == "" and hud_share_icon != null and hud_share_icon.texture != null, "HUD Share button should be icon-only with share SVG loaded")
	_assert(game_over_share_btn != null and game_over_share_btn.text == "", "Game Over Share button should be icon-only")

	hud_share_btn.pressed.emit()
	await process_frame
	_assert(main.last_shared_text.contains("Free to play"), "HUD Share caption says Free to play")
	_assert(main.last_shared_text.contains("https://play.google.com/store/apps/details?id=com.ability2048"), "HUD Share caption includes placeholder Google Play Store link")
	_assert(not main.last_shared_text.contains("Score:"), "HUD Share caption omits redundant score stats text")

	# Verify New Game button asks for confirmation before resetting.
	var new_game_btn := main.get_node("SafeMargin/CenterVBox/HUD/ActionRow/NewGameButton") as Button
	var confirm_overlay := main.get_node("SafeMargin/CenterVBox/BoardFrame/NewGameConfirmOverlay") as Control
	var cancel_btn := main.get_node("SafeMargin/CenterVBox/BoardFrame/NewGameConfirmOverlay/Margin/VBox/ButtonRow/CancelButton") as Button
	var confirm_btn := main.get_node("SafeMargin/CenterVBox/BoardFrame/NewGameConfirmOverlay/Margin/VBox/ButtonRow/ConfirmButton") as Button
	_assert(not confirm_overlay.visible, "NewGameConfirmOverlay should be hidden initially")

	new_game_btn.pressed.emit()
	_assert(confirm_overlay.visible, "Pressing New Game should show confirmation overlay")
	_assert(main.board.score == 4, "Board score must not reset before confirmation")
	_assert(not board_view.input_enabled, "Board input should pause while confirming New Game")

	cancel_btn.pressed.emit()
	_assert(not confirm_overlay.visible, "Cancel should dismiss New Game confirmation")
	_assert(main.board.score == 4, "Cancel must preserve current score and board")
	_assert(board_view.input_enabled, "Cancel should re-enable board input")

	new_game_btn.pressed.emit()
	confirm_btn.pressed.emit()
	_assert(not confirm_overlay.visible, "Confirming New Game should hide confirmation overlay")
	_assert(main.board.score == 0, "Confirming New Game should reset score to 0")
	_assert(board_view.input_enabled, "Confirming New Game should keep board input enabled")

	# Verify Developer Options (available only when OS.is_debug_build() is true).
	var hud := main.get_node("SafeMargin/CenterVBox/HUD") as GameHUD
	var dev_btn := hud.get_dev_button()
	var dev_overlay: Control = main.get_dev_overlay()
	if OS.is_debug_build():
		_assert(dev_btn != null, "DEV button should exist in debug builds")
		_assert(dev_overlay != null and not dev_overlay.visible, "DevToolsOverlay should exist and start hidden")

		dev_btn.pressed.emit()
		_assert(dev_overlay.visible, "Clicking DEV opens DevToolsOverlay")
		_assert(not board_view.input_enabled, "Opening DevToolsOverlay pauses board input")

		dev_overlay.add_all_powerups_requested.emit(2)
		_assert(main.powerup_manager.get_count(PowerupTypes.Type.UNDO) == 2, "Dev +2 all powerups increments UNDO from 0 to 2")
		_assert(main.powerup_manager.get_count(PowerupTypes.Type.DELETE_SQUARE_2X2) == 2, "Dev +2 all powerups increments 2x2 from 0 to 2")

		dev_overlay.clear_all_powerups_requested.emit()
		_assert(main.powerup_manager.get_count(PowerupTypes.Type.UNDO) == 0, "Dev zero all powerups sets charges to 0")

		dev_overlay.add_powerup_requested.emit(PowerupTypes.Type.SWAP_TILES, 1)
		_assert(main.powerup_manager.get_count(PowerupTypes.Type.SWAP_TILES) == 1, "Dev single powerup +1 adds 1 charge")

		dev_overlay.add_score_requested.emit(1000)
		_assert(main.board.score == 1000 and score_label.text == "1000", "Dev +1000 score updates board and HUD")

		var best_label := main.get_node("SafeMargin/CenterVBox/HUD/TopRow/ScoreGroup/BestCard/Margin/VBox/BestValue") as Label
		dev_overlay.set_max_score_requested.emit()
		_assert(not dev_overlay.visible and board_view.input_enabled, "Dev Max Score closes menu so player can make the final move")
		_assert(main.board.score == 3932092 and main.board.get_tile(0, 0).value == 131072, "Dev Max Score loads max board minus 1 move (score 3932092, tile 131072)")
		await main.perform_move(BoardModel.Direction.RIGHT, false)
		_assert(main.board.score == 3932100 and main.board.best_score == 3932100, "1 swipe RIGHT reaches exact theoretical max score 3932100")
		_assert(score_label.text == "3932100" and best_label.text == "3932100", "HUD displays max score 3932100")
		_assert(game_over_overlay.visible, "Final merge on max board triggers natural Game Over")

		game_over_share_btn.pressed.emit()
		await process_frame
		_assert(main.last_shared_text.contains("Free to play"), "Game Over Share caption says Free to play")
		_assert(main.last_shared_text.contains("https://play.google.com/store/apps/details?id=com.ability2048"), "Game Over Share caption includes placeholder Google Play Store link")
		_assert(game_over_share_feedback.visible, "Game Over Share shows confirmation feedback")

		dev_btn.pressed.emit()
		dev_overlay.reset_high_score_requested.emit()
		_assert(main.board.best_score == 0 and best_label.text == "0", "Dev Reset High Score resets best_score and HUD BEST to 0")

		dev_overlay.trigger_game_over_requested.emit()
		_assert(not dev_overlay.visible and game_over_overlay.visible, "Dev Show Game Over closes dev menu and shows GameOverOverlay")

		dev_btn.pressed.emit()
		dev_overlay.hide_game_over_requested.emit()
		_assert(not game_over_overlay.visible, "Dev Hide Game Over dismisses GameOverOverlay")

		dev_overlay.load_preset_requested.emit("near_2048")
		_assert(not dev_overlay.visible and board_view.input_enabled, "Dev preset closes menu and re-enables board input")
		_assert(main.board.get_tile(0, 0).value == 1024 and main.board.get_tile(0, 1).value == 1024, "near_2048 preset places two 1024 tiles")
	else:
		_assert(dev_btn == null and dev_overlay == null, "Dev tools must not exist in production/release builds")

	# Verify Game Over Undo button (only shown when Undo charges remain) and once-per-game Watch Ad Revive.
	var go_undo_btn := main.get_node("SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/ReviveButtons/UndoReviveButton") as Button
	var go_ad_btn := main.get_node("SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/ReviveButtons/WatchAdReviveButton") as Button
	var go_ad_used_lbl := main.get_node("SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/ReviveButtons/AdUsedLabel") as Label
	main.ad_service.instant_mock_ads = true

	# Trigger a dead-end move with 0 Undo charges -> Undo button hidden, Watch Ad visible.
	main.start_new_game()
	main.board.load_values_matrix([
		[8, 16, 32, 64],
		[16, 32, 64, 128],
		[32, 64, 128, 256],
		[0, 128, 256, 512],
	])
	board_view.sync_from_model(main.board, false)
	await main.perform_move(BoardModel.Direction.LEFT, false)
	_assert(game_over_overlay.visible, "GameOverOverlay should appear on deadlock")
	_assert(not go_undo_btn.visible, "Game Over Undo button must be hidden when 0 Undo charges remain")
	_assert(go_ad_btn.visible and not go_ad_used_lbl.visible, "Watch Ad Revive button should be visible once per game")

	# Verify Wi-Fi gating: without Wi-Fi, top banner and Watch Ad Revive button are hidden.
	var safe_margin := main.get_node("SafeMargin") as MarginContainer
	var ad_banner_slot := main.get_node("AdBannerSlot") as Control
	main.ad_service.set_wifi_override(0)
	_assert(not ad_banner_slot.visible, "Top ad banner must be hidden when not connected to Wi-Fi")
	_assert(safe_margin.get_theme_constant("margin_top") == 48, "Top margin collapses cleanly when banner is hidden")
	_assert(not go_ad_btn.visible, "Watch Ad Revive button must be hidden when not connected to Wi-Fi")

	# Re-enable Wi-Fi -> top banner slot and Watch Ad Revive button reappear.
	main.ad_service.set_wifi_override(1)
	_assert(safe_margin.get_theme_constant("margin_top") == 120, "Top margin reserves space for banner on Wi-Fi")
	_assert(go_ad_btn.visible and not go_ad_used_lbl.visible, "Watch Ad Revive button reappears when connected to Wi-Fi")

	# Incomplete ad does not consume revive or grant powerups, and Watch Ad button stays readable & clickable.
	main.ad_service.mock_reward_succeeds = false
	go_ad_btn.pressed.emit()
	_assert(game_over_overlay.visible and not main.has_used_ad_revive, "Incomplete ad must NOT consume revive or dismiss Game Over")
	_assert(go_ad_btn.visible and not go_ad_btn.disabled and not go_ad_btn.text.is_empty(), "Watch Ad button stays visible, enabled, and labeled after incomplete ad")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.UNDO) == 0, "Incomplete ad must NOT grant powerups")

	# Simulating closing & re-entering the game on Game Over preserves the Watch Ad button cleanly.
	var reenter_save := "user://test_reenter_gameover_save.json"
	SaveManager.delete_save(reenter_save)
	main.save_path = reenter_save
	main.save_current_state()
	var main_reenter := main_scene.instantiate()
	main_reenter.save_path = reenter_save
	main_reenter.auto_load_on_ready = true
	root.add_child(main_reenter)
	await process_frame
	var reenter_go_overlay := main_reenter.get_node("SafeMargin/CenterVBox/BoardFrame/GameOverOverlay") as Control
	var reenter_ad_btn := main_reenter.get_node("SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/ReviveButtons/WatchAdReviveButton") as Button
	_assert(reenter_go_overlay.visible, "Re-entering saved Game Over restores GameOverOverlay")
	_assert(reenter_ad_btn.visible and not reenter_ad_btn.disabled and reenter_ad_btn.text.contains("Watch Ad"), "Watch Ad button is visible, labeled, and clickable immediately after re-entering")
	main_reenter.queue_free()
	SaveManager.delete_save(reenter_save)
	main.save_path = ""
	await process_frame

	# Completed ad revives, grants +1 to every powerup, and marks revive used for this run.
	main.ad_service.mock_reward_succeeds = true
	go_ad_btn.pressed.emit()
	_assert(not game_over_overlay.visible and board_view.input_enabled, "Completed ad revive dismisses Game Over and re-enables gameplay")
	_assert(main.has_used_ad_revive, "Ad revive flag must be marked true after use")
	for p_type in PowerupTypes.ALL_TYPES:
		_assert(main.powerup_manager.get_count(p_type) == 1, "Ad revive grants +1 %s" % PowerupTypes.get_display_name(p_type))

	# Second Game Over in same run: Watch Ad button is hidden (once per game), Undo button IS visible (1 Undo remaining).
	main.board.load_values_matrix([
		[8, 16, 32, 64],
		[16, 32, 64, 128],
		[32, 64, 128, 256],
		[0, 128, 256, 512],
	])
	board_view.sync_from_model(main.board, false)
	await main.perform_move(BoardModel.Direction.LEFT, false)
	_assert(game_over_overlay.visible, "Second deadlock shows GameOverOverlay")
	_assert(not go_ad_btn.visible and go_ad_used_lbl.visible, "Watch Ad button must stay hidden after already used once this game")
	_assert(go_undo_btn.visible and go_undo_btn.text.contains("(1)"), "Game Over Undo button appears when Undo charge remains")

	# Clicking Game Over Undo spends 1 Undo, reverts dead-end move, and hides Game Over.
	go_undo_btn.pressed.emit()
	_assert(not game_over_overlay.visible and board_view.input_enabled, "Game Over Undo escapes Game Over cleanly")
	_assert(main.powerup_manager.get_count(PowerupTypes.Type.UNDO) == 0, "Game Over Undo consumes 1 Undo charge")
	_assert(main.board.get_tile(3, 0) == null, "Game Over Undo restored pre-deadlock board")

	# New Game resets ad revive availability.
	main.start_new_game()
	_assert(not main.has_used_ad_revive, "start_new_game resets once-per-game Ad Revive")

	# Verify Privacy Policy button opens in-app Privacy Policy viewer and pauses/resumes input cleanly.
	var privacy_btn := main.get_node("SafeMargin/CenterVBox/PrivacyPolicyButton") as Button
	var privacy_overlay: Control = main.get_privacy_overlay()
	_assert(privacy_btn != null and privacy_overlay != null and not privacy_overlay.visible, "Privacy Policy button and hidden overlay exist")
	privacy_btn.pressed.emit()
	_assert(privacy_overlay.visible and not board_view.input_enabled, "Clicking Privacy Policy opens modal and pauses board input")
	main.close_privacy_policy()
	_assert(not privacy_overlay.visible and board_view.input_enabled, "Closing Privacy Policy hides modal and re-enables board input")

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
