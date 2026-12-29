class_name PowerupDock
extends PanelContainer
## Bottom powerup action bar displaying all 6 tactical powerups as icon buttons
## with charge count badges, unlock tile hints, and per-powerup info ("i") buttons.
## Uses a fixed-height BottomTray below the icons so toggling info or targeting
## (Confirm / Cancel) never shifts or rearranges the layout.

signal powerup_pressed(p_type: PowerupTypes.Type)
signal cancel_pressed
signal confirm_pressed
signal info_toggled(p_type: PowerupTypes.Type, shown: bool)

@onready var _button_grid: GridContainer = $Margin/VBox/ButtonGrid
@onready var _bottom_tray: Control = $Margin/VBox/BottomTray
@onready var _idle_hint_panel: PanelContainer = $Margin/VBox/BottomTray/IdleHintPanel

@onready var _info_panel: PanelContainer = $Margin/VBox/BottomTray/InfoPanel
@onready var _info_icon_badge: PanelContainer = $Margin/VBox/BottomTray/InfoPanel/Margin/HBox/IconBadge
@onready var _info_icon_rect: TextureRect = $Margin/VBox/BottomTray/InfoPanel/Margin/HBox/IconBadge/Center/IconRect
@onready var _info_title_label: Label = $Margin/VBox/BottomTray/InfoPanel/Margin/HBox/TextVBox/TitleLabel
@onready var _info_desc_label: Label = $Margin/VBox/BottomTray/InfoPanel/Margin/HBox/TextVBox/DescLabel
@onready var _info_earn_label: Label = $Margin/VBox/BottomTray/InfoPanel/Margin/HBox/TextVBox/EarnLabel
@onready var _info_close_button: Button = $Margin/VBox/BottomTray/InfoPanel/Margin/HBox/CloseButton

@onready var _targeting_panel: PanelContainer = $Margin/VBox/BottomTray/TargetingPanel
@onready var _prompt_label: Label = $Margin/VBox/BottomTray/TargetingPanel/Margin/TargetingBar/PromptLabel
@onready var _confirm_button: Button = $Margin/VBox/BottomTray/TargetingPanel/Margin/TargetingBar/ConfirmButton
@onready var _cancel_button: Button = $Margin/VBox/BottomTray/TargetingPanel/Margin/TargetingBar/CancelButton

var _buttons: Dictionary = {} # PowerupTypes.Type -> Button
var _icon_rects: Dictionary = {} # PowerupTypes.Type -> TextureRect
var _charge_bars: Dictionary = {} # PowerupTypes.Type -> Array[Panel]
var _unlock_labels: Dictionary = {} # PowerupTypes.Type -> Label
var _info_buttons: Dictionary = {} # PowerupTypes.Type -> Button
var _info_icon_rects: Dictionary = {} # PowerupTypes.Type -> TextureRect

var _has_active_info: bool = false
var _active_info_type: PowerupTypes.Type = PowerupTypes.Type.UNDO
var _is_targeting_state: bool = false


func _ready() -> void:
	add_theme_stylebox_override(
		"panel",
		TileTheme.make_rounded_style(TileTheme.COLOR_DOCK_BG, 22, 2, TileTheme.COLOR_CARD_BORDER)
	)
	_idle_hint_panel.add_theme_stylebox_override(
		"panel",
		TileTheme.make_rounded_style(Color("#faefe4"), 16, 2, TileTheme.COLOR_CARD_BORDER)
	)
	_style_targeting_buttons()
	_style_info_close_button()
	_confirm_button.pressed.connect(func() -> void: confirm_pressed.emit())
	_cancel_button.pressed.connect(func() -> void: cancel_pressed.emit())
	_info_close_button.pressed.connect(hide_info)
	_build_powerup_buttons()
	_sync_bottom_tray()


func refresh(manager: PowerupManager, board: BoardModel, undo_history: UndoHistory, allow_interaction: bool) -> void:
	if not is_node_ready():
		return

	_is_targeting_state = manager.is_targeting()
	if _is_targeting_state:
		_prompt_label.text = manager.get_status_prompt(board)
		_confirm_button.visible = true
		_confirm_button.disabled = (not allow_interaction) or (not manager.can_confirm_target())
		_cancel_button.disabled = not allow_interaction
		var active_accent := Color("#8f7a66")
		for t in PowerupTypes.ALL_TYPES:
			if int(t) == manager.active_type:
				active_accent = PowerupTypes.get_accent_color(t)
				break
		_targeting_panel.add_theme_stylebox_override(
			"panel",
			TileTheme.make_rounded_style(Color("#fffaf5"), 16, 3, active_accent)
		)

	_sync_bottom_tray()

	for p_type in PowerupTypes.ALL_TYPES:
		var btn := _buttons.get(p_type) as Button
		if btn == null:
			continue

		var count := manager.get_count(p_type)
		var is_active := _is_targeting_state and manager.active_type == int(p_type)
		var usable := allow_interaction and (is_active or manager.can_activate(p_type, board, undo_history))

		btn.disabled = not usable
		_apply_button_style(btn, p_type, is_active, usable, count)
		_apply_info_button_style(p_type, _has_active_info and _active_info_type == p_type)


func set_prompt_override(message: String) -> void:
	if is_node_ready() and _is_targeting_state:
		_prompt_label.text = message


func show_info(p_type: PowerupTypes.Type) -> void:
	if not is_node_ready():
		return
	_has_active_info = true
	_active_info_type = p_type
	var accent := PowerupTypes.get_accent_color(p_type)
	_info_panel.add_theme_stylebox_override(
		"panel",
		TileTheme.make_rounded_style(Color("#fffaf5"), 16, 3, accent)
	)
	_info_icon_badge.add_theme_stylebox_override(
		"panel",
		TileTheme.make_rounded_style(accent, 14)
	)
	_info_icon_rect.texture = PowerupTypes.load_icon(p_type)
	_info_icon_rect.modulate = Color("#fffaf5")
	_info_title_label.text = PowerupTypes.get_display_name(p_type)
	_info_title_label.add_theme_color_override("font_color", accent.darkened(0.12))
	_info_desc_label.text = PowerupTypes.get_description(p_type)
	_info_earn_label.text = PowerupTypes.get_earn_instruction(p_type)
	_info_earn_label.add_theme_color_override("font_color", accent.darkened(0.15))
	_sync_bottom_tray()

	for t in PowerupTypes.ALL_TYPES:
		_apply_info_button_style(t, _has_active_info and _active_info_type == t)
	info_toggled.emit(p_type, true)


func hide_info() -> void:
	if not is_node_ready() or not _has_active_info:
		return
	var prev_type := _active_info_type
	_has_active_info = false
	_sync_bottom_tray()
	for t in PowerupTypes.ALL_TYPES:
		_apply_info_button_style(t, false)
	info_toggled.emit(prev_type, false)


func toggle_info(p_type: PowerupTypes.Type) -> void:
	if _has_active_info and _active_info_type == p_type:
		hide_info()
	else:
		show_info(p_type)


func get_active_info_type() -> int:
	return int(_active_info_type) if _has_active_info else -1


func is_info_visible() -> bool:
	return is_node_ready() and _info_panel.visible


func is_targeting_panel_visible() -> bool:
	return is_node_ready() and _targeting_panel.visible


func get_info_earn_text() -> String:
	return _info_earn_label.text if is_node_ready() else ""


func get_powerup_button(p_type: PowerupTypes.Type) -> Button:
	return _buttons.get(p_type) as Button


func get_info_button(p_type: PowerupTypes.Type) -> Button:
	return _info_buttons.get(p_type) as Button


func get_confirm_button() -> Button:
	return _confirm_button


func get_powerup_icon_rect(p_type: PowerupTypes.Type) -> TextureRect:
	return _icon_rects.get(p_type) as TextureRect


func get_charge_bars(p_type: PowerupTypes.Type) -> Array:
	return _charge_bars.get(p_type, []) as Array


func _sync_bottom_tray() -> void:
	if not is_node_ready():
		return
	_info_panel.visible = _has_active_info
	_targeting_panel.visible = (not _has_active_info) and _is_targeting_state
	_idle_hint_panel.visible = (not _has_active_info) and (not _is_targeting_state)


func _build_powerup_buttons() -> void:
	for child in _button_grid.get_children():
		child.queue_free()
	_buttons.clear()
	_icon_rects.clear()
	_charge_bars.clear()
	_unlock_labels.clear()
	_info_buttons.clear()
	_info_icon_rects.clear()

	var info_tex := PowerupTypes.load_info_icon()

	for p_type in PowerupTypes.ALL_TYPES:
		var slot := HBoxContainer.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.add_theme_constant_override("separation", 8)

		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 98)
		btn.text = ""
		btn.tooltip_text = "%s — %s (%s)" % [
			PowerupTypes.get_display_name(p_type),
			PowerupTypes.get_description(p_type),
			PowerupTypes.get_earn_instruction(p_type),
		]
		btn.pressed.connect(_on_powerup_button_pressed.bind(p_type))

		# Upper-center icon container (leaves clean bottom strip for the 3 charge bars).
		var icon_center := CenterContainer.new()
		icon_center.anchor_left = 0.0
		icon_center.anchor_right = 1.0
		icon_center.anchor_top = 0.0
		icon_center.anchor_bottom = 0.0
		icon_center.offset_top = 8.0
		icon_center.offset_bottom = 66.0
		icon_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(icon_center)

		var icon_rect := TextureRect.new()
		icon_rect.custom_minimum_size = Vector2(46, 46)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.texture = PowerupTypes.load_icon(p_type)
		icon_center.add_child(icon_rect)

		# Top-left subtle unlock target hint (128 / 256 / 512).
		var unlock_val := PowerupTypes.get_unlock_tile_value(p_type)
		var unlock_lbl := Label.new()
		unlock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		unlock_lbl.text = str(unlock_val) if unlock_val > 0 else ""
		unlock_lbl.anchor_left = 0.0
		unlock_lbl.anchor_right = 0.0
		unlock_lbl.anchor_top = 0.0
		unlock_lbl.anchor_bottom = 0.0
		unlock_lbl.offset_left = 10.0
		unlock_lbl.offset_top = 6.0
		unlock_lbl.offset_right = 64.0
		unlock_lbl.offset_bottom = 28.0
		unlock_lbl.add_theme_font_size_override("font_size", 16)
		btn.add_child(unlock_lbl)

		# Bottom 3-bar charge meter (filled bars = remaining uses, capped at MAX_CHARGES = 3).
		var bar_row := HBoxContainer.new()
		bar_row.name = "ChargeBars"
		bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_row.anchor_left = 0.0
		bar_row.anchor_right = 1.0
		bar_row.anchor_top = 1.0
		bar_row.anchor_bottom = 1.0
		bar_row.offset_left = 16.0
		bar_row.offset_right = -16.0
		bar_row.offset_top = -24.0
		bar_row.offset_bottom = -12.0
		bar_row.add_theme_constant_override("separation", 8)
		btn.add_child(bar_row)

		var bars: Array[Panel] = []
		for _i in range(PowerupManager.MAX_CHARGES):
			var bar := Panel.new()
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.custom_minimum_size = Vector2(0, 12)
			bar_row.add_child(bar)
			bars.append(bar)

		slot.add_child(btn)

		var info_btn := Button.new()
		info_btn.custom_minimum_size = Vector2(50, 50)
		info_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info_btn.text = ""
		info_btn.tooltip_text = "Info: %s" % PowerupTypes.get_display_name(p_type)
		info_btn.pressed.connect(toggle_info.bind(p_type))

		var info_center := CenterContainer.new()
		info_center.set_anchors_preset(Control.PRESET_FULL_RECT)
		info_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_btn.add_child(info_center)

		var info_rect := TextureRect.new()
		info_rect.custom_minimum_size = Vector2(26, 26)
		info_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		info_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		info_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_rect.texture = info_tex
		info_center.add_child(info_rect)

		slot.add_child(info_btn)
		_button_grid.add_child(slot)

		_buttons[p_type] = btn
		_icon_rects[p_type] = icon_rect
		_charge_bars[p_type] = bars
		_unlock_labels[p_type] = unlock_lbl
		_info_buttons[p_type] = info_btn
		_info_icon_rects[p_type] = info_rect

		_apply_button_style(btn, p_type, false, false, 0)
		_apply_info_button_style(p_type, false)


func _on_powerup_button_pressed(p_type: PowerupTypes.Type) -> void:
	hide_info()
	powerup_pressed.emit(p_type)


func _apply_button_style(btn: Button, p_type: PowerupTypes.Type, is_active: bool, usable: bool, count: int) -> void:
	var accent := PowerupTypes.get_accent_color(p_type)
	var warm_white := Color("#fffaf5")
	var base_color := accent if is_active else Color(
		lerpf(warm_white.r, accent.r, 0.12),
		lerpf(warm_white.g, accent.g, 0.12),
		lerpf(warm_white.b, accent.b, 0.12),
		1.0
	)
	var hover_color := accent.lightened(0.08) if is_active else Color(
		lerpf(warm_white.r, accent.r, 0.24),
		lerpf(warm_white.g, accent.g, 0.24),
		lerpf(warm_white.b, accent.b, 0.24),
		1.0
	)
	var pressed_color := accent.darkened(0.14)
	var disabled_color := Color("#ebdace")

	var border_normal := accent.darkened(0.25) if is_active else accent
	var border_hover := accent.darkened(0.20) if is_active else accent.darkened(0.12)

	btn.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(base_color, border_normal, 16, 6))
	btn.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(hover_color, border_hover, 16, 6))
	btn.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(pressed_color, accent.darkened(0.30), 16, 2))
	btn.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(hover_color, border_hover, 16, 6))
	btn.add_theme_stylebox_override("disabled", TileTheme.make_rounded_style(disabled_color, 16, 2, Color("#dcc7b8")))

	var icon_rect := _icon_rects.get(p_type) as TextureRect
	if icon_rect != null:
		if is_active:
			icon_rect.modulate = TileTheme.COLOR_TEXT_LIGHT
		elif usable:
			icon_rect.modulate = accent.darkened(0.12)
		else:
			icon_rect.modulate = Color(0.478431, 0.372549, 0.380392, 0.42)

	var unlock_lbl := _unlock_labels.get(p_type) as Label
	if unlock_lbl != null:
		if is_active:
			unlock_lbl.add_theme_color_override("font_color", Color(1.0, 0.98, 0.96, 0.85))
		elif usable:
			unlock_lbl.add_theme_color_override("font_color", accent.darkened(0.15))
		else:
			unlock_lbl.add_theme_color_override("font_color", Color(0.478431, 0.372549, 0.380392, 0.58))

	var bars: Array = _charge_bars.get(p_type, [])
	var filled_style: StyleBoxFlat
	var empty_style: StyleBoxFlat
	if is_active:
		filled_style = TileTheme.make_rounded_style(warm_white, 6)
		empty_style = TileTheme.make_rounded_style(Color(1.0, 1.0, 1.0, 0.28), 6)
	elif usable:
		filled_style = TileTheme.make_rounded_style(accent, 6, 1, accent.darkened(0.22))
		empty_style = TileTheme.make_rounded_style(Color("#e6d7ca"), 6, 1, Color("#cbb6a4"))
	else:
		var muted_fill := Color(
			lerpf(warm_white.r, accent.r, 0.45),
			lerpf(warm_white.g, accent.g, 0.45),
			lerpf(warm_white.b, accent.b, 0.45),
			0.75
		)
		filled_style = TileTheme.make_rounded_style(muted_fill, 6, 1, Color("#c7b2a1"))
		empty_style = TileTheme.make_rounded_style(Color("#dfd0c3"), 6, 1, Color("#cbb6a4"))

	for i in range(bars.size()):
		var bar := bars[i] as Panel
		if bar != null:
			bar.add_theme_stylebox_override("panel", filled_style if i < count else empty_style)


func _apply_info_button_style(p_type: PowerupTypes.Type, is_open: bool) -> void:
	var info_btn := _info_buttons.get(p_type) as Button
	var info_rect := _info_icon_rects.get(p_type) as TextureRect
	if info_btn == null:
		return

	var accent := PowerupTypes.get_accent_color(p_type)
	var warm_white := Color("#fffaf5")
	if is_open:
		info_btn.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(accent, accent.darkened(0.25), 25, 4))
		info_btn.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(accent.lightened(0.08), accent.darkened(0.20), 25, 4))
		info_btn.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(accent.darkened(0.15), accent.darkened(0.30), 25, 2))
		info_btn.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(accent.lightened(0.08), accent.darkened(0.20), 25, 4))
		if info_rect != null:
			info_rect.modulate = warm_white
	else:
		var bg := Color("#faefe4")
		var hover_bg := Color(
			lerpf(warm_white.r, accent.r, 0.16),
			lerpf(warm_white.g, accent.g, 0.16),
			lerpf(warm_white.b, accent.b, 0.16),
			1.0
		)
		info_btn.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(bg, TileTheme.COLOR_CARD_BORDER, 25, 4))
		info_btn.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(hover_bg, accent, 25, 4))
		info_btn.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(accent, accent.darkened(0.25), 25, 2))
		info_btn.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(hover_bg, accent, 25, 4))
		if info_rect != null:
			info_rect.modulate = TileTheme.COLOR_TEXT_MUTED


func _style_targeting_buttons() -> void:
	_confirm_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(Color("#3d9970"), Color("#296b4e"), 14, 5))
	_confirm_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(Color("#4bad81"), Color("#327d5b"), 14, 5))
	_confirm_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(Color("#2f7a58"), Color("#20543d"), 14, 2))
	_confirm_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(Color("#4bad81"), Color("#296b4e"), 14, 5))
	_confirm_button.add_theme_stylebox_override("disabled", TileTheme.make_rounded_style(Color("#e6d5c7"), 14, 2, Color("#d4bfb0")))
	_confirm_button.add_theme_color_override("font_color", Color.WHITE)
	_confirm_button.add_theme_color_override("font_disabled_color", Color(0.478431, 0.372549, 0.380392, 0.55))

	_cancel_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(Color("#d94e5a"), Color("#a3303b"), 14, 5))
	_cancel_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(Color("#e6626d"), Color("#b83945"), 14, 5))
	_cancel_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(Color("#b83945"), Color("#87242e"), 14, 2))
	_cancel_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(Color("#e6626d"), Color("#a3303b"), 14, 5))
	_cancel_button.add_theme_stylebox_override("disabled", TileTheme.make_rounded_style(Color("#e6d5c7"), 14, 2, Color("#d4bfb0")))


func _style_info_close_button() -> void:
	_info_close_button.add_theme_stylebox_override("normal", TileTheme.make_rounded_style(Color("#f3e5d8"), 12, 2, TileTheme.COLOR_CARD_BORDER))
	_info_close_button.add_theme_stylebox_override("hover", TileTheme.make_rounded_style(Color("#e8d3c1"), 12, 2, TileTheme.COLOR_TEXT_MUTED))
	_info_close_button.add_theme_stylebox_override("pressed", TileTheme.make_rounded_style(Color("#d9bfaa"), 12, 2, TileTheme.COLOR_TEXT_MUTED))
	_info_close_button.add_theme_stylebox_override("focus", TileTheme.make_rounded_style(Color("#e8d3c1"), 12, 2, TileTheme.COLOR_TEXT_MUTED))
	_info_close_button.add_theme_color_override("font_color", TileTheme.COLOR_TEXT_DARK)
	_info_close_button.add_theme_color_override("font_hover_color", TileTheme.COLOR_TEXT_DARK)
	_info_close_button.add_theme_color_override("font_pressed_color", TileTheme.COLOR_TEXT_DARK)
