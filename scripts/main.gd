extends Control
## Root game controller connecting BoardModel (pure logic), UndoHistory,
## PowerupManager, SaveManager, BoardView (visuals/input), GameHUD, and PowerupDock.

var board: BoardModel = BoardModel.new()
var undo_history: UndoHistory = UndoHistory.new()
var powerup_manager: PowerupManager = PowerupManager.new()
var max_score_this_run: int = 0

var save_path: String = SaveManager.DEFAULT_SAVE_PATH
var auto_load_on_ready: bool = true

@onready var _hud: GameHUD = $SafeMargin/CenterVBox/HUD
@onready var _board_view: BoardView = $SafeMargin/CenterVBox/BoardFrame/BoardView
@onready var _game_over_overlay: PanelContainer = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay
@onready var _game_over_score_label: Label = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/FinalScoreLabel
@onready var _retry_button: Button = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/RetryButton
@onready var _powerup_dock: PowerupDock = $SafeMargin/CenterVBox/PowerupDock

var _has_queued_move: bool = false
var _queued_direction: BoardModel.Direction = BoardModel.Direction.LEFT
var _is_game_over: bool = false


func _ready() -> void:
	_apply_overlay_styles()
	_hud.new_game_requested.connect(start_new_game)
	_board_view.move_requested.connect(_on_move_requested)
	_board_view.cell_clicked.connect(_on_cell_clicked)
	_board_view.line_delete_clicked.connect(_on_line_delete_clicked)
	_retry_button.pressed.connect(start_new_game)
	_powerup_dock.powerup_pressed.connect(activate_powerup)
	_powerup_dock.cancel_pressed.connect(cancel_powerup_targeting)

	if auto_load_on_ready and load_saved_state():
		return
	start_new_game()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_ESCAPE and powerup_manager.is_targeting():
				get_viewport().set_input_as_handled()
				cancel_powerup_targeting()
			elif key_event.keycode == KEY_Z or key_event.keycode == KEY_BACKSPACE:
				if not _board_view.is_animating and powerup_manager.can_activate(PowerupTypes.Type.UNDO, board, undo_history):
					get_viewport().set_input_as_handled()
					activate_powerup(PowerupTypes.Type.UNDO)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_current_state()


func start_new_game() -> void:
	_has_queued_move = false
	_is_game_over = false
	_game_over_overlay.visible = false
	_board_view.input_enabled = true

	undo_history.clear()
	powerup_manager.reset_starting_kit()
	max_score_this_run = 0
	board.reset(true)

	_board_view.is_targeting_mode = false
	_board_view.clear_highlights()
	_board_view.sync_from_model(board, true)
	_hud.update_scores(board.score, board.best_score)
	_hud.set_status("Swipe or use Arrow Keys / WASD")
	_refresh_powerup_ui()
	save_current_state()


func perform_move(direction: BoardModel.Direction, animate: bool = true) -> MoveResult:
	if _is_game_over or powerup_manager.is_targeting():
		return MoveResult.new()

	var pre_move_snapshot := board.to_dict()
	var result := board.move(direction, true)
	if not result.moved:
		return result

	undo_history.push_snapshot(pre_move_snapshot)
	max_score_this_run = maxi(max_score_this_run, board.score)

	_hud.update_scores(board.score, board.best_score, result.score_gained)
	if result.reached_2048:
		_hud.set_status("You reached 2048! Keep going!")
	_refresh_powerup_ui()

	if animate:
		await _board_view.animate_move(result)
	else:
		_board_view.sync_from_model(board, false)

	if result.is_game_over:
		_show_game_over()

	_refresh_powerup_ui()
	save_current_state()

	if not _is_game_over and _has_queued_move:
		var next_dir := _queued_direction
		_has_queued_move = false
		perform_move(next_dir, animate)

	return result


func perform_undo(steps: int = 1, consume_charge: bool = false) -> bool:
	if not undo_history.can_undo() or _board_view.is_animating:
		return false
	if consume_charge and not powerup_manager.has_charge(PowerupTypes.Type.UNDO):
		return false

	var snapshot := undo_history.pop_steps(steps) if steps > 1 else undo_history.pop_snapshot()
	if snapshot.is_empty():
		return false

	if consume_charge:
		powerup_manager.consume_charge(PowerupTypes.Type.UNDO)

	cancel_powerup_targeting()

	var preserved_best := board.best_score
	board.load_from_dict(snapshot)
	# Keep best_score and max_score_this_run monotonic so Undo cannot reset highs or farm milestones.
	board.best_score = maxi(board.best_score, preserved_best)

	_has_queued_move = false
	_is_game_over = board.is_game_over()
	_game_over_overlay.visible = _is_game_over
	_board_view.input_enabled = not _is_game_over

	_board_view.sync_from_model(board, false)
	_hud.update_scores(board.score, board.best_score)
	_hud.set_status("Undid last move")
	_refresh_powerup_ui()
	save_current_state()
	return true


func activate_powerup(p_type: PowerupTypes.Type) -> bool:
	if _is_game_over or _board_view.is_animating:
		return false

	var res := powerup_manager.begin_targeting(p_type, board, undo_history)
	match String(res.get("status", "")):
		"instant_undo":
			return perform_undo(1, true)
		"targeting":
			_has_queued_move = false
			_board_view.is_targeting_mode = true
			_hud.set_status(String(res.get("prompt", "")))
			_refresh_targeting_visuals()
			_refresh_powerup_ui()
			return true
		"cancelled":
			_board_view.is_targeting_mode = false
			_board_view.clear_highlights()
			_hud.set_status("Cancelled powerup")
			_refresh_powerup_ui()
			return false
	return false


func cancel_powerup_targeting() -> void:
	if not powerup_manager.is_targeting():
		return
	powerup_manager.cancel_targeting()
	_board_view.is_targeting_mode = false
	_board_view.clear_highlights()
	if not _is_game_over:
		_hud.set_status("Swipe or use Arrow Keys / WASD")
	_refresh_powerup_ui()


func execute_powerup_action(action_data: Dictionary, animate: bool = true) -> bool:
	var p_type: PowerupTypes.Type = action_data.get("type", PowerupTypes.Type.UNDO)
	if not powerup_manager.has_charge(p_type):
		return false

	var pre_snapshot := board.to_dict()
	var applied := false
	var status_msg := ""

	match p_type:
		PowerupTypes.Type.SWAP_ROWS:
			var row_a := int(action_data.get("row_a", -1))
			var row_b := int(action_data.get("row_b", -1))
			var swap_res := board.swap_rows(row_a, row_b)
			applied = bool(swap_res.get("applied", false))
			if applied:
				powerup_manager.consume_charge(p_type)
				undo_history.push_snapshot(pre_snapshot)
				status_msg = "Swapped Row %d & Row %d!" % [row_a + 1, row_b + 1]
				_board_view.is_targeting_mode = false
				_board_view.clear_highlights()
				if animate:
					await _board_view.animate_tile_movements(swap_res["movements"])
				else:
					_board_view.sync_from_model(board, false)

		PowerupTypes.Type.DELETE_VALUE:
			var target_val := int(action_data.get("value", 0))
			var del_res := board.delete_tiles_with_value(target_val, true)
			applied = bool(del_res.get("applied", false))
			if applied:
				powerup_manager.consume_charge(p_type)
				undo_history.push_snapshot(pre_snapshot)
				var removed_ids: Array = del_res["removed_ids"]
				status_msg = "Cleared %d tile(s) of %d!" % [removed_ids.size(), target_val]
				_board_view.is_targeting_mode = false
				_board_view.clear_highlights()
				if animate:
					await _board_view.animate_tile_deletions(removed_ids, del_res["spawned_tile"])
				else:
					_board_view.sync_from_model(board, false)

		PowerupTypes.Type.DELETE_ROW_COL:
			var is_row := bool(action_data.get("is_row", true))
			var index := int(action_data.get("index", -1))
			var line_res := board.delete_row(index, true) if is_row else board.delete_col(index, true)
			applied = bool(line_res.get("applied", false))
			if applied:
				powerup_manager.consume_charge(p_type)
				undo_history.push_snapshot(pre_snapshot)
				status_msg = "Cleared %s %d!" % ["Row" if is_row else "Column", index + 1]
				_board_view.is_targeting_mode = false
				_board_view.clear_highlights()
				if animate:
					await _board_view.animate_tile_deletions(line_res["removed_ids"], line_res["spawned_tile"])
				else:
					_board_view.sync_from_model(board, false)

		PowerupTypes.Type.MOVE_TILE:
			var from_row := int(action_data.get("from_row", -1))
			var from_col := int(action_data.get("from_col", -1))
			var to_row := int(action_data.get("to_row", -1))
			var to_col := int(action_data.get("to_col", -1))
			var move_res := board.move_tile_to_empty(from_row, from_col, to_row, to_col)
			applied = bool(move_res.get("applied", false))
			if applied:
				powerup_manager.consume_charge(p_type)
				undo_history.push_snapshot(pre_snapshot)
				status_msg = "Moved tile!"
				_board_view.is_targeting_mode = false
				_board_view.clear_highlights()
				if animate:
					await _board_view.animate_tile_movements([move_res["movement"]])
				else:
					_board_view.sync_from_model(board, false)

	if not applied:
		return false

	_hud.set_status(status_msg)
	if board.is_game_over():
		_show_game_over()
	_refresh_powerup_ui()
	save_current_state()
	return true


func save_current_state() -> Error:
	if save_path.is_empty():
		return OK

	var payload := {
		"best_score": board.best_score,
		"has_active_run": true,
		"is_game_over": _is_game_over,
		"board": board.to_dict(),
		"undo_history": undo_history.to_array(),
		"powerups": powerup_manager.to_dict(),
		"progression": {
			"max_score_this_run": max_score_this_run,
		},
	}
	return SaveManager.save_game(payload, save_path)


func load_saved_state() -> bool:
	if save_path.is_empty():
		return false

	var data := SaveManager.load_game(save_path)
	if data.is_empty() or not bool(data.get("has_active_run", false)):
		return false

	var board_data: Variant = data.get("board", null)
	if not (board_data is Dictionary):
		return false

	board.load_from_dict(board_data)
	board.best_score = maxi(board.best_score, int(data.get("best_score", 0)))

	var history_data: Variant = data.get("undo_history", [])
	if history_data is Array:
		undo_history.load_from_array(history_data)
	else:
		undo_history.clear()

	var powerups_data: Variant = data.get("powerups", {})
	if powerups_data is Dictionary:
		powerup_manager.load_from_dict(powerups_data)
	else:
		powerup_manager.reset_starting_kit()

	var progression: Variant = data.get("progression", {})
	if progression is Dictionary:
		max_score_this_run = maxi(board.score, int(progression.get("max_score_this_run", board.score)))
	else:
		max_score_this_run = board.score

	_has_queued_move = false
	_is_game_over = bool(data.get("is_game_over", false)) or board.is_game_over()
	_board_view.is_targeting_mode = false
	_board_view.clear_highlights()
	_board_view.sync_from_model(board, false)
	_hud.update_scores(board.score, board.best_score)

	if _is_game_over:
		_show_game_over()
	else:
		_game_over_overlay.visible = false
		_board_view.input_enabled = true
		_hud.set_status("Resumed saved game")

	_refresh_powerup_ui()
	return true


func _on_move_requested(direction: BoardModel.Direction) -> void:
	if _is_game_over or powerup_manager.is_targeting():
		return
	if _board_view.is_animating:
		_has_queued_move = true
		_queued_direction = direction
		return
	perform_move(direction, true)


func _on_cell_clicked(row: int, col: int) -> void:
	if _is_game_over or _board_view.is_animating or not powerup_manager.is_targeting():
		return

	var step := powerup_manager.handle_cell_click(row, col, board)
	match String(step.get("action", "none")):
		"updated":
			var prompt := String(step.get("prompt", ""))
			_hud.set_status(prompt)
			_refresh_targeting_visuals()
			_refresh_powerup_ui()
		"invalid":
			var prompt := String(step.get("prompt", ""))
			_hud.set_status(prompt)
			_powerup_dock.set_prompt_override(prompt)
		"execute":
			execute_powerup_action(step, true)


func _on_line_delete_clicked(is_row: bool, index: int) -> void:
	if _is_game_over or _board_view.is_animating or not powerup_manager.is_targeting():
		return

	var step := powerup_manager.handle_line_click(is_row, index, board)
	match String(step.get("action", "none")):
		"invalid":
			var prompt := String(step.get("prompt", ""))
			_hud.set_status(prompt)
			_powerup_dock.set_prompt_override(prompt)
		"execute":
			execute_powerup_action(step, true)


func _refresh_targeting_visuals() -> void:
	_board_view.clear_highlights()
	if not powerup_manager.is_targeting():
		return

	match powerup_manager.target_mode:
		PowerupManager.TargetMode.SWAP_ROW_2:
			_board_view.highlight_row(
				powerup_manager.selected_row,
				PowerupTypes.get_accent_color(PowerupTypes.Type.SWAP_ROWS)
			)
		PowerupManager.TargetMode.DELETE_VALUE_CONFIRM:
			var ids := powerup_manager.get_matching_tile_ids(board, powerup_manager.selected_value)
			_board_view.highlight_tiles(
				ids,
				PowerupTypes.get_accent_color(PowerupTypes.Type.DELETE_VALUE)
			)
		PowerupManager.TargetMode.DELETE_ROW_OR_COL:
			var non_empty_rows: Array[bool] = []
			var non_empty_cols: Array[bool] = []
			for i in range(BoardModel.GRID_SIZE):
				non_empty_rows.append(not board.is_row_empty(i))
				non_empty_cols.append(not board.is_col_empty(i))
			_board_view.show_line_selectors(non_empty_rows, non_empty_cols)
		PowerupManager.TargetMode.MOVE_PICK_DEST:
			var src := powerup_manager.selected_source
			var tile := board.get_tile(src.y, src.x)
			if tile != null:
				_board_view.highlight_tiles([tile.id], Color("#f1c40f"))
			_board_view.highlight_cells(
				board.get_empty_cells(),
				PowerupTypes.get_accent_color(PowerupTypes.Type.MOVE_TILE)
			)


func _show_game_over() -> void:
	_is_game_over = true
	_has_queued_move = false
	powerup_manager.cancel_targeting()
	_board_view.is_targeting_mode = false
	_board_view.clear_highlights()
	_board_view.input_enabled = false
	_game_over_score_label.text = "Score: %d  |  Best: %d" % [board.score, board.best_score]
	_game_over_overlay.visible = true
	_hud.set_status("No moves left!")
	_refresh_powerup_ui()


func _refresh_powerup_ui() -> void:
	if is_node_ready():
		_powerup_dock.refresh(powerup_manager, board, undo_history, not _is_game_over)


func _apply_overlay_styles() -> void:
	var overlay_style := TileTheme.make_rounded_style(
		Color(0.0588235, 0.0901961, 0.164706, 0.88),
		24,
		3,
		Color(0.219608, 0.741176, 0.972549, 0.45)
	)
	_game_over_overlay.add_theme_stylebox_override("panel", overlay_style)

	_retry_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_BG, Color("#1e40af"), 16, 6))
	_retry_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_HOVER, Color("#1d4ed8"), 16, 6))
	_retry_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_PRESSED, Color("#1e3a8a"), 16, 2))
	_retry_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_HOVER, Color("#93c5fd"), 16, 6))
