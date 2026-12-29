class_name GameHUD
extends VBoxContainer
## Top HUD showing game title, Score/Best cards, New Game button, and status banner.

signal new_game_requested
signal share_requested
signal dev_tools_requested

const SHARE_SERVICE_SCRIPT := preload("res://scripts/services/share_service.gd")

@onready var _score_card: PanelContainer = $TopRow/ScoreGroup/ScoreCard
@onready var _best_card: PanelContainer = $TopRow/ScoreGroup/BestCard
@onready var _score_value_label: Label = $TopRow/ScoreGroup/ScoreCard/Margin/VBox/ScoreValue
@onready var _best_value_label: Label = $TopRow/ScoreGroup/BestCard/Margin/VBox/BestValue
@onready var _action_row: HBoxContainer = $ActionRow
@onready var _share_button: Button = $ActionRow/ShareButton
@onready var _new_game_button: Button = $ActionRow/NewGameButton

var _dev_button: Button = null
var _share_icon_rect: TextureRect = null


func _ready() -> void:
	_apply_styles()
	_share_button.pressed.connect(func() -> void: share_requested.emit())
	_new_game_button.pressed.connect(func() -> void: new_game_requested.emit())
	if OS.is_debug_build():
		_build_dev_button()
	update_scores(0, 0)


func get_share_button() -> Button:
	return _share_button


func get_share_icon_rect() -> TextureRect:
	return _share_icon_rect


func get_dev_button() -> Button:
	return _dev_button


func update_scores(score: int, best_score: int, _score_delta: int = 0) -> void:
	if not is_node_ready():
		return
	var score_str := str(score)
	var best_str := str(best_score)
	_score_value_label.text = score_str
	_best_value_label.text = best_str
	_score_value_label.add_theme_font_size_override("font_size", _score_font_size_for(score_str))
	_best_value_label.add_theme_font_size_override("font_size", _score_font_size_for(best_str))


func _score_font_size_for(value_str: String) -> int:
	var length := value_str.length()
	if length <= 6:
		return 46
	if length == 7:
		return 38
	if length <= 9:
		return 32
	return 26


func set_status(_message: String) -> void:
	pass


func _apply_styles() -> void:
	var score_style := TileTheme.make_rounded_style(TileTheme.COLOR_CARD_BG, 16, 2, TileTheme.COLOR_CARD_BORDER)
	var best_style := TileTheme.make_rounded_style(TileTheme.COLOR_BEST_BG, 16, 2, TileTheme.COLOR_BEST_BORDER)
	_score_card.add_theme_stylebox_override("panel", score_style)
	_best_card.add_theme_stylebox_override("panel", best_style)

	_share_button.text = ""
	_share_button.icon = null
	_share_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(Color("#2e86ab"), Color("#1f5e78"), 16, 5))
	_share_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(Color("#3a99c2"), Color("#1f5e78"), 16, 5))
	_share_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(Color("#236b8a"), Color("#17495e"), 16, 2))
	_share_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(Color("#3a99c2"), Color("#1f5e78"), 16, 5))
	if _share_icon_rect == null:
		var share_center := CenterContainer.new()
		share_center.set_anchors_preset(Control.PRESET_FULL_RECT)
		share_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_share_button.add_child(share_center)

		_share_icon_rect = TextureRect.new()
		_share_icon_rect.name = "IconRect"
		_share_icon_rect.custom_minimum_size = Vector2(34, 34)
		_share_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_share_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_share_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_share_icon_rect.texture = SHARE_SERVICE_SCRIPT.load_share_icon()
		_share_icon_rect.modulate = Color("#fffaf5")
		share_center.add_child(_share_icon_rect)

	_new_game_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_BG, Color("#b34a34"), 16, 5))
	_new_game_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_HOVER, Color("#c45840"), 16, 5))
	_new_game_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_PRESSED, Color("#963b28"), 16, 2))
	_new_game_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_HOVER, Color("#b34a34"), 16, 5))


func _build_dev_button() -> void:
	_dev_button = Button.new()
	_dev_button.name = "DevToolsButton"
	_dev_button.text = "DEV"
	_dev_button.custom_minimum_size = Vector2(96, 74)
	_dev_button.add_theme_font_size_override("font_size", 26)
	_dev_button.add_theme_color_override("font_color", Color("#fffaf5"))
	_dev_button.add_theme_color_override("font_hover_color", Color.WHITE)
	_dev_button.add_theme_color_override("font_pressed_color", Color.WHITE)
	_dev_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(Color("#4f4478"), Color("#362e54"), 16, 5))
	_dev_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(Color("#625691"), Color("#362e54"), 16, 5))
	_dev_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(Color("#3b325c"), Color("#27203d"), 16, 2))
	_dev_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(Color("#625691"), Color("#362e54"), 16, 5))
	_dev_button.pressed.connect(func() -> void: dev_tools_requested.emit())
	_action_row.add_child(_dev_button)
	_action_row.move_child(_dev_button, _share_button.get_index())
