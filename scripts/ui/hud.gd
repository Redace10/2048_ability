class_name GameHUD
extends VBoxContainer
## Top HUD showing game title, Score/Best cards, New Game button, and status banner.

signal new_game_requested

@onready var _score_card: PanelContainer = $TopRow/ScoreGroup/ScoreCard
@onready var _best_card: PanelContainer = $TopRow/ScoreGroup/BestCard
@onready var _score_value_label: Label = $TopRow/ScoreGroup/ScoreCard/Margin/VBox/ScoreValue
@onready var _best_value_label: Label = $TopRow/ScoreGroup/BestCard/Margin/VBox/BestValue
@onready var _new_game_button: Button = $ActionRow/NewGameButton
@onready var _status_label: Label = $ActionRow/StatusLabel


func _ready() -> void:
	_apply_styles()
	_new_game_button.pressed.connect(func() -> void: new_game_requested.emit())
	update_scores(0, 0)
	set_status("Swipe or use Arrow Keys / WASD")


func update_scores(score: int, best_score: int, score_delta: int = 0) -> void:
	if not is_node_ready():
		return
	_score_value_label.text = str(score)
	_best_value_label.text = str(best_score)
	if score_delta > 0:
		set_status("+%d pts!" % score_delta)


func set_status(message: String) -> void:
	if is_node_ready():
		_status_label.text = message


func _apply_styles() -> void:
	var score_style := TileTheme.make_rounded_style(TileTheme.COLOR_CARD_BG, 16, 2, TileTheme.COLOR_CARD_BORDER)
	var best_style := TileTheme.make_rounded_style(TileTheme.COLOR_CARD_BG, 16, 2, Color(0.984314, 0.74902, 0.141176, 0.55))
	_score_card.add_theme_stylebox_override("panel", score_style)
	_best_card.add_theme_stylebox_override("panel", best_style)

	_new_game_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_BG, Color("#1e40af"), 16, 5))
	_new_game_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_HOVER, Color("#1d4ed8"), 16, 5))
	_new_game_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_PRESSED, Color("#1e3a8a"), 16, 2))
	_new_game_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_HOVER, Color("#93c5fd"), 16, 5))
