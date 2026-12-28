extends Control
## Root game controller connecting BoardModel (pure logic), UndoHistory,
## SaveManager, BoardView (visuals/input), and GameHUD (scores & controls).

var board: BoardModel = BoardModel.new()
var undo_history: UndoHistory = UndoHistory.new()
var max_score_this_run: int = 0

var save_path: String = SaveManager.DEFAULT_SAVE_PATH
var auto_load_on_ready: bool = true

@onready var _hud: GameHUD = $SafeMargin/CenterVBox/HUD
@onready var _board_view: BoardView = $SafeMargin/CenterVBox/BoardFrame/BoardView
@onready var _game_over_overlay: PanelContainer = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay
@onready var _game_over_score_label: Label = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/FinalScoreLabel
@onready var _retry_button: Button = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/RetryButton
@onready var _powerup_dock: PanelContainer = $SafeMargin/CenterVBox/PowerupDock
@onready var _undo_button: Button = $SafeMargin/CenterVBox/PowerupDock/Margin/HBox/UndoButton

var _has_queued_move: bool = false
var _queued_direction: BoardModel.Direction = BoardModel.Direction.LEFT
var _is_game_over: bool = false


func _ready() -> void:
	_apply_overlay_styles()
	_hud.new_game_requested.connect(start_new_game)
	_board_view.move_requested.connect(_on_move_requested)
	_retry_button.pressed.connect(start_new_game)
	_undo_button.pressed.connect(perform_undo)

	if auto_load_on_ready and load_saved_state():
		return
	start_new_game()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_Z or key_event.keycode == KEY_BACKSPACE:
				if undo_history.can_undo() and not _board_view.is_animating:
					get_viewport().set_input_as_handled()
					perform_undo()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_current_state()


func start_new_game() -> void:
	_has_queued_move = false
	_is_game_over = false
	_game_over_overlay.visible = false
	_board_view.input_enabled = true

	undo_history.clear()
	max_score_this_run = 0
	board.reset(true)
	_board_view.sync_from_model(board, true)
	_hud.update_scores(board.score, board.best_score)
	_hud.set_status("Swipe or use Arrow Keys / WASD")
	_refresh_undo_button()
	save_current_state()


func perform_move(direction: BoardModel.Direction, animate: bool = true) -> MoveResult:
	if _is_game_over:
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
	_refresh_undo_button()

	if animate:
		await _board_view.animate_move(result)
	else:
		_board_view.sync_from_model(board, false)

	if result.is_game_over:
		_show_game_over()

	save_current_state()

	if not _is_game_over and _has_queued_move:
		var next_dir := _queued_direction
		_has_queued_move = false
		perform_move(next_dir, animate)

	return result


func perform_undo(steps: int = 1) -> bool:
	if not undo_history.can_undo() or _board_view.is_animating:
		return false

	var snapshot := undo_history.pop_steps(steps) if steps > 1 else undo_history.pop_snapshot()
	if snapshot.is_empty():
		return false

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
	_refresh_undo_button()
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

	var progression: Variant = data.get("progression", {})
	if progression is Dictionary:
		max_score_this_run = maxi(board.score, int(progression.get("max_score_this_run", board.score)))
	else:
		max_score_this_run = board.score

	_has_queued_move = false
	_is_game_over = bool(data.get("is_game_over", false)) or board.is_game_over()
	_board_view.sync_from_model(board, false)
	_hud.update_scores(board.score, board.best_score)
	_refresh_undo_button()

	if _is_game_over:
		_show_game_over()
	else:
		_game_over_overlay.visible = false
		_board_view.input_enabled = true
		_hud.set_status("Resumed saved game")

	return true


func _on_move_requested(direction: BoardModel.Direction) -> void:
	if _is_game_over:
		return
	if _board_view.is_animating:
		_has_queued_move = true
		_queued_direction = direction
		return
	perform_move(direction, true)


func _show_game_over() -> void:
	_is_game_over = true
	_has_queued_move = false
	_board_view.input_enabled = false
	_game_over_score_label.text = "Score: %d  |  Best: %d" % [board.score, board.best_score]
	_game_over_overlay.visible = true
	_hud.set_status("No moves left!")


func _refresh_undo_button() -> void:
	if not is_node_ready():
		return
	var count := undo_history.size()
	_undo_button.disabled = count == 0
	_undo_button.text = "Undo (%d)" % count if count > 0 else "Undo"


func _apply_overlay_styles() -> void:
	var overlay_style := TileTheme.make_rounded_style(Color(0.933333, 0.894118, 0.854902, 0.86), 20)
	_game_over_overlay.add_theme_stylebox_override("panel", overlay_style)

	var btn_normal := TileTheme.make_rounded_style(TileTheme.COLOR_BUTTON_BG, 14)
	var btn_hover := TileTheme.make_rounded_style(TileTheme.COLOR_BUTTON_HOVER, 14)
	var btn_pressed := TileTheme.make_rounded_style(TileTheme.COLOR_BUTTON_PRESSED, 14)
	var btn_disabled := TileTheme.make_rounded_style(Color(0.733333, 0.678431, 0.627451, 0.7), 14)

	for btn in [_retry_button, _undo_button]:
		btn.add_theme_stylebox_override("normal", btn_normal)
		btn.add_theme_stylebox_override("hover", btn_hover)
		btn.add_theme_stylebox_override("pressed", btn_pressed)
		btn.add_theme_stylebox_override("focus", btn_hover)
		btn.add_theme_stylebox_override("disabled", btn_disabled)

	var dock_style := TileTheme.make_rounded_style(Color(0.733333, 0.678431, 0.627451, 0.35), 20)
	_powerup_dock.add_theme_stylebox_override("panel", dock_style)
