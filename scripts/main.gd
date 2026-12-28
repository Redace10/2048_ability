extends Control
## Root game controller connecting BoardModel (pure logic), BoardView (visuals/input),
## and GameHUD (scores & controls).

var board: BoardModel = BoardModel.new()

@onready var _hud: GameHUD = $SafeMargin/CenterVBox/HUD
@onready var _board_view: BoardView = $SafeMargin/CenterVBox/BoardFrame/BoardView
@onready var _game_over_overlay: PanelContainer = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay
@onready var _game_over_score_label: Label = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/FinalScoreLabel
@onready var _retry_button: Button = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/RetryButton
@onready var _powerup_dock: PanelContainer = $SafeMargin/CenterVBox/PowerupDock

var _has_queued_move: bool = false
var _queued_direction: BoardModel.Direction = BoardModel.Direction.LEFT
var _is_game_over: bool = false


func _ready() -> void:
	_apply_overlay_styles()
	_hud.new_game_requested.connect(start_new_game)
	_board_view.move_requested.connect(_on_move_requested)
	_retry_button.pressed.connect(start_new_game)
	start_new_game()


func start_new_game() -> void:
	_has_queued_move = false
	_is_game_over = false
	_game_over_overlay.visible = false
	_board_view.input_enabled = true

	board.reset(true)
	_board_view.sync_from_model(board, true)
	_hud.update_scores(board.score, board.best_score)
	_hud.set_status("Swipe or use Arrow Keys / WASD")


func perform_move(direction: BoardModel.Direction, animate: bool = true) -> MoveResult:
	if _is_game_over:
		return MoveResult.new()

	var result := board.move(direction, true)
	if not result.moved:
		return result

	_hud.update_scores(board.score, board.best_score, result.score_gained)
	if result.reached_2048:
		_hud.set_status("You reached 2048! Keep going!")

	if animate:
		await _board_view.animate_move(result)
	else:
		_board_view.sync_from_model(board, false)

	if result.is_game_over:
		_show_game_over()
	elif _has_queued_move:
		var next_dir := _queued_direction
		_has_queued_move = false
		perform_move(next_dir, animate)

	return result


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


func _apply_overlay_styles() -> void:
	var overlay_style := TileTheme.make_rounded_style(Color(0.933333, 0.894118, 0.854902, 0.86), 20)
	_game_over_overlay.add_theme_stylebox_override("panel", overlay_style)

	_retry_button.add_theme_stylebox_override("normal", TileTheme.make_rounded_style(TileTheme.COLOR_BUTTON_BG, 14))
	_retry_button.add_theme_stylebox_override("hover", TileTheme.make_rounded_style(TileTheme.COLOR_BUTTON_HOVER, 14))
	_retry_button.add_theme_stylebox_override("pressed", TileTheme.make_rounded_style(TileTheme.COLOR_BUTTON_PRESSED, 14))
	_retry_button.add_theme_stylebox_override("focus", TileTheme.make_rounded_style(TileTheme.COLOR_BUTTON_HOVER, 14))

	var dock_style := TileTheme.make_rounded_style(Color(0.733333, 0.678431, 0.627451, 0.35), 20)
	_powerup_dock.add_theme_stylebox_override("panel", dock_style)
