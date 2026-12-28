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
		TileTheme.make_rounded_style(Color(0.733333, 0.678431, 0.627451, 0.35), 20)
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
	var base_color := accent if is_active else TileTheme.COLOR_BUTTON_BG
	var hover_color := accent.lightened(0.12) if is_active else accent.darkened(0.08)
	var pressed_color := accent.darkened(0.15)
	var disabled_color := Color(0.733333, 0.678431, 0.627451, 0.65)
	var border_w := 4 if is_active else 0
	var border_col := Color.WHITE if is_active else Color.TRANSPARENT

	btn.add_theme_stylebox_override("normal", TileTheme.make_rounded_style(base_color, 14, border_w, border_col))
	btn.add_theme_stylebox_override("hover", TileTheme.make_rounded_style(hover_color, 14, border_w, border_col))
	btn.add_theme_stylebox_override("pressed", TileTheme.make_rounded_style(pressed_color, 14, border_w, border_col))
	btn.add_theme_stylebox_override("focus", TileTheme.make_rounded_style(hover_color, 14, border_w, border_col))
	btn.add_theme_stylebox_override("disabled", TileTheme.make_rounded_style(disabled_color, 14))


func _style_cancel_button() -> void:
	_cancel_button.add_theme_stylebox_override("normal", TileTheme.make_rounded_style(Color("#c0392b"), 12))
	_cancel_button.add_theme_stylebox_override("hover", TileTheme.make_rounded_style(Color("#e74c3c"), 12))
	_cancel_button.add_theme_stylebox_override("pressed", TileTheme.make_rounded_style(Color("#96281b"), 12))
	_cancel_button.add_theme_stylebox_override("focus", TileTheme.make_rounded_style(Color("#e74c3c"), 12))
