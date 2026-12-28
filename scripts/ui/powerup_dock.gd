class_name PowerupDock
extends PanelContainer
## Bottom powerup action bar displaying all 5 tactical powerups, their charge
## counts, active targeting highlight, and an inline Cancel targeting bar.

signal powerup_pressed(p_type: PowerupTypes.Type)
signal cancel_pressed

@onready var _targeting_bar: HBoxContainer = $Margin/VBox/TargetingBar
@onready var _prompt_label: Label = $Margin/VBox/TargetingBar/PromptLabel
@onready var _cancel_button: Button = $Margin/VBox/TargetingBar/CancelButton
@onready var _button_row: HBoxContainer = $Margin/VBox/ButtonRow

var _buttons: Dictionary = {} # PowerupTypes.Type -> Button


func _ready() -> void:
	add_theme_stylebox_override(
		"panel",
		TileTheme.make_rounded_style(TileTheme.COLOR_DOCK_BG, 22, 2, TileTheme.COLOR_BOARD_BORDER)
	)
	_style_cancel_button()
	_cancel_button.pressed.connect(func() -> void: cancel_pressed.emit())
	_build_powerup_buttons()
	_targeting_bar.visible = false


func refresh(manager: PowerupManager, board: BoardModel, undo_history: UndoHistory, allow_interaction: bool) -> void:
	if not is_node_ready():
		return

	var targeting := manager.is_targeting()
	_targeting_bar.visible = targeting
	if targeting:
		_prompt_label.text = manager.get_status_prompt(board)

	for p_type in PowerupTypes.ALL_TYPES:
		var btn := _buttons.get(p_type) as Button
		if btn == null:
			continue

		var count := manager.get_count(p_type)
		var is_active := targeting and manager.active_type == int(p_type)
		var usable := allow_interaction and (is_active or manager.can_activate(p_type, board, undo_history))

		btn.disabled = not usable
		btn.text = "%s\n(%d)" % [PowerupTypes.get_button_label(p_type), count]
		_apply_button_style(btn, p_type, is_active)


func set_prompt_override(message: String) -> void:
	if is_node_ready() and _targeting_bar.visible:
		_prompt_label.text = message


func get_powerup_button(p_type: PowerupTypes.Type) -> Button:
	return _buttons.get(p_type) as Button


func _build_powerup_buttons() -> void:
	for child in _button_row.get_children():
		child.queue_free()
	_buttons.clear()

	for p_type in PowerupTypes.ALL_TYPES:
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 118)
		btn.add_theme_font_size_override("font_size", 24)
		btn.add_theme_color_override("font_color", Color("#f9f6f2"))
		btn.add_theme_color_override("font_disabled_color", Color(0.976471, 0.964706, 0.94902, 0.55))
		btn.pressed.connect(func() -> void: powerup_pressed.emit(p_type))
		_button_row.add_child(btn)
		_buttons[p_type] = btn
		_apply_button_style(btn, p_type, false)


func _apply_button_style(btn: Button, p_type: PowerupTypes.Type, is_active: bool) -> void:
	var accent := PowerupTypes.get_accent_color(p_type)
	var base_color := accent if is_active else Color(
		lerpf(TileTheme.COLOR_CARD_BG.r, accent.r, 0.16),
		lerpf(TileTheme.COLOR_CARD_BG.g, accent.g, 0.16),
		lerpf(TileTheme.COLOR_CARD_BG.b, accent.b, 0.16),
		1.0
	)
	var hover_color := accent.lightened(0.10) if is_active else Color(
		lerpf(TileTheme.COLOR_CARD_BG.r, accent.r, 0.32),
		lerpf(TileTheme.COLOR_CARD_BG.g, accent.g, 0.32),
		lerpf(TileTheme.COLOR_CARD_BG.b, accent.b, 0.32),
		1.0
	)
	var pressed_color := accent.darkened(0.18)
	var disabled_color := Color("#162033")

	var border_normal := Color.WHITE if is_active else accent
	var border_hover := Color.WHITE if is_active else accent.lightened(0.2)
	var text_col := TileTheme.COLOR_TEXT_DARK if is_active else TileTheme.COLOR_TEXT_LIGHT
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(0.580392, 0.639216, 0.721569, 0.42))

	btn.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(base_color, border_normal, 16, 6))
	btn.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(hover_color, border_hover, 16, 6))
	btn.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(pressed_color, accent, 16, 2))
	btn.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(hover_color, border_hover, 16, 6))
	btn.add_theme_stylebox_override("disabled", TileTheme.make_rounded_style(disabled_color, 16, 2, Color("#243247")))


func _style_cancel_button() -> void:
	_cancel_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(Color("#e11d48"), Color("#9f1239"), 12, 4))
	_cancel_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(Color("#f43f5e"), Color("#be123c"), 12, 4))
	_cancel_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(Color("#be123c"), Color("#881337"), 12, 2))
	_cancel_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(Color("#f43f5e"), Color("#fda4af"), 12, 4))
