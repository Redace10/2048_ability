class_name DevToolsOverlay
extends Control
## Developer-only tools modal for testing Game Over, powerups, score, board presets,
## and save state. Strictly gated behind OS.is_debug_build() so it is never created
## or visible in production/release builds.

signal closed
signal trigger_game_over_requested
signal hide_game_over_requested
signal add_all_powerups_requested(amount: int)
signal clear_all_powerups_requested
signal add_powerup_requested(p_type: PowerupTypes.Type, amount: int)
signal add_score_requested(amount: int)
signal set_max_score_requested
signal reset_high_score_requested
signal load_preset_requested(preset_name: String)
signal clear_save_requested

const MAX_THEORETICAL_SCORE := 3932100

var _card: PanelContainer
var _status_label: Label
var _powerup_count_labels: Dictionary = {} # PowerupTypes.Type -> Label


static func is_dev_mode() -> bool:
	return OS.is_debug_build()


func _ready() -> void:
	if not is_dev_mode():
		visible = false
		queue_free()
		return

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func open_panel(manager: PowerupManager) -> void:
	if not is_dev_mode():
		return
	refresh_counts(manager)
	set_feedback("")
	visible = true


func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func refresh_counts(manager: PowerupManager) -> void:
	if manager == null:
		return
	for p_type in PowerupTypes.ALL_TYPES:
		var lbl := _powerup_count_labels.get(p_type) as Label
		if lbl != null:
			lbl.text = "x%d" % manager.get_count(p_type)


func set_feedback(message: String) -> void:
	if _status_label == null:
		return
	_status_label.text = message
	_status_label.visible = not message.is_empty()


func _build_ui() -> void:
	# Dimmed backdrop — clicking outside the card closes the panel.
	var backdrop := Button.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.flat = true
	backdrop.focus_mode = Control.FOCUS_NONE
	var backdrop_style := StyleBoxFlat.new()
	backdrop_style.bg_color = Color(0.18, 0.12, 0.13, 0.58)
	backdrop.add_theme_stylebox_override("normal", backdrop_style)
	backdrop.add_theme_stylebox_override("hover", backdrop_style)
	backdrop.add_theme_stylebox_override("pressed", backdrop_style)
	backdrop.pressed.connect(close_panel)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(860, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override(
		"panel",
		TileTheme.make_rounded_style(Color("#fdf6ee"), 24, 4, Color("#4f4478"))
	)
	center.add_child(_card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	_card.add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 18)
	margin.add_child(root_vbox)

	# Header row
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root_vbox.add_child(header)

	var title := Label.new()
	title.text = "Developer Options"
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", TileTheme.COLOR_TEXT_PRIMARY)
	header.add_child(title)

	var badge_panel := PanelContainer.new()
	badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge_panel.add_theme_stylebox_override("panel", TileTheme.make_rounded_style(Color("#4f4478"), 10))
	var badge_margin := MarginContainer.new()
	badge_margin.add_theme_constant_override("margin_left", 12)
	badge_margin.add_theme_constant_override("margin_right", 12)
	badge_margin.add_theme_constant_override("margin_top", 4)
	badge_margin.add_theme_constant_override("margin_bottom", 4)
	badge_panel.add_child(badge_margin)
	var badge_lbl := Label.new()
	badge_lbl.text = "DEV ONLY"
	badge_lbl.add_theme_font_size_override("font_size", 20)
	badge_lbl.add_theme_color_override("font_color", Color("#fffaf5"))
	badge_margin.add_child(badge_lbl)
	header.add_child(badge_panel)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var close_btn := _make_action_button("Close", Color("#7a5f61"), Color("#594144"), 120, 56)
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	# Feedback banner
	_status_label = Label.new()
	_status_label.text = ""
	_status_label.visible = false
	_status_label.add_theme_font_size_override("font_size", 24)
	_status_label.add_theme_color_override("font_color", Color("#2e86ab"))
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_vbox.add_child(_status_label)

	# Section 1: Screens & Flow
	root_vbox.add_child(_make_section_label("SCREENS & FLOW"))
	var screen_row := HBoxContainer.new()
	screen_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(screen_row)

	var game_over_btn := _make_action_button("Show Game Over", Color("#d94e5a"), Color("#a3303b"))
	game_over_btn.name = "TriggerGameOverButton"
	game_over_btn.pressed.connect(func() -> void: trigger_game_over_requested.emit())
	screen_row.add_child(game_over_btn)

	var hide_over_btn := _make_action_button("Hide Game Over", Color("#3d9970"), Color("#296b4e"))
	hide_over_btn.name = "HideGameOverButton"
	hide_over_btn.pressed.connect(func() -> void: hide_game_over_requested.emit())
	screen_row.add_child(hide_over_btn)

	# Section 2: Powerups
	root_vbox.add_child(_make_section_label("POWERUPS"))
	var bulk_row := HBoxContainer.new()
	bulk_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(bulk_row)

	var add1_btn := _make_action_button("+1 All", Color("#2e86ab"), Color("#1f5e78"))
	add1_btn.name = "AddOneAllButton"
	add1_btn.pressed.connect(func() -> void: add_all_powerups_requested.emit(1))
	bulk_row.add_child(add1_btn)

	var add5_btn := _make_action_button("Fill All (3)", Color("#4f4478"), Color("#362e54"))
	add5_btn.name = "AddFiveAllButton"
	add5_btn.pressed.connect(func() -> void: add_all_powerups_requested.emit(PowerupManager.MAX_CHARGES))
	bulk_row.add_child(add5_btn)

	var clear_pw_btn := _make_action_button("Zero All", Color("#8f7a66"), Color("#695848"))
	clear_pw_btn.name = "ZeroAllPowerupsButton"
	clear_pw_btn.pressed.connect(func() -> void: clear_all_powerups_requested.emit())
	bulk_row.add_child(clear_pw_btn)

	var single_grid := GridContainer.new()
	single_grid.columns = 3
	single_grid.add_theme_constant_override("h_separation", 12)
	single_grid.add_theme_constant_override("v_separation", 10)
	root_vbox.add_child(single_grid)

	for p_type in PowerupTypes.ALL_TYPES:
		var accent := PowerupTypes.get_accent_color(p_type)
		var p_btn := Button.new()
		p_btn.name = "Add_%s" % PowerupTypes.get_key(p_type)
		p_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p_btn.custom_minimum_size = Vector2(0, 64)
		p_btn.text = ""
		p_btn.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(Color("#fffaf5"), accent, 14, 4))
		p_btn.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(Color(lerpf(1.0, accent.r, 0.14), lerpf(0.98, accent.g, 0.14), lerpf(0.96, accent.b, 0.14), 1.0), accent.darkened(0.15), 14, 4))
		p_btn.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(accent, accent.darkened(0.25), 14, 2))
		p_btn.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(Color("#fffaf5"), accent, 14, 4))
		p_btn.pressed.connect(_on_add_single_powerup.bind(p_type))

		var inner_margin := MarginContainer.new()
		inner_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		inner_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner_margin.add_theme_constant_override("margin_left", 12)
		inner_margin.add_theme_constant_override("margin_right", 12)
		p_btn.add_child(inner_margin)

		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		inner_margin.add_child(row)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(30, 30)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = PowerupTypes.load_icon(p_type)
		icon.modulate = accent.darkened(0.10)
		row.add_child(icon)

		var plus_lbl := Label.new()
		plus_lbl.text = "+1"
		plus_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plus_lbl.add_theme_font_size_override("font_size", 24)
		plus_lbl.add_theme_color_override("font_color", TileTheme.COLOR_TEXT_DARK)
		row.add_child(plus_lbl)

		var cnt_lbl := Label.new()
		cnt_lbl.text = "x1"
		cnt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cnt_lbl.add_theme_font_size_override("font_size", 22)
		cnt_lbl.add_theme_color_override("font_color", accent.darkened(0.10))
		row.add_child(cnt_lbl)

		_powerup_count_labels[p_type] = cnt_lbl
		single_grid.add_child(p_btn)

	# Section 3: Board & Score Presets
	root_vbox.add_child(_make_section_label("BOARD, SCORE & SAVE"))
	var board_grid := GridContainer.new()
	board_grid.columns = 2
	board_grid.add_theme_constant_override("h_separation", 12)
	board_grid.add_theme_constant_override("v_separation", 12)
	root_vbox.add_child(board_grid)

	var score_btn := _make_action_button("+1,000 Score", Color("#df7a3b"), Color("#a85522"))
	score_btn.name = "AddScoreButton"
	score_btn.pressed.connect(func() -> void: add_score_requested.emit(1000))
	board_grid.add_child(score_btn)

	var max_score_btn := _make_action_button("Max Score (3,932,100)", Color("#c98c12"), Color("#8f6208"))
	max_score_btn.name = "MaxScoreButton"
	max_score_btn.pressed.connect(func() -> void: set_max_score_requested.emit())
	board_grid.add_child(max_score_btn)

	var near_2048_btn := _make_action_button("Setup 1024 + 1024", Color("#2e86ab"), Color("#1f5e78"))
	near_2048_btn.name = "Near2048Button"
	near_2048_btn.pressed.connect(func() -> void: load_preset_requested.emit("near_2048"))
	board_grid.add_child(near_2048_btn)

	var showcase_btn := _make_action_button("Tile Showcase Board", Color("#8e4a7c"), Color("#633056"))
	showcase_btn.name = "ShowcaseBoardButton"
	showcase_btn.pressed.connect(func() -> void: load_preset_requested.emit("showcase"))
	board_grid.add_child(showcase_btn)

	var near_over_btn := _make_action_button("1 Move to Game Over", Color("#e06d53"), Color("#ad4831"))
	near_over_btn.name = "NearGameOverButton"
	near_over_btn.pressed.connect(func() -> void: load_preset_requested.emit("near_game_over"))
	board_grid.add_child(near_over_btn)

	var reset_best_btn := _make_action_button("Reset High Score", Color("#b84a54"), Color("#873038"))
	reset_best_btn.name = "ResetHighScoreButton"
	reset_best_btn.pressed.connect(func() -> void: reset_high_score_requested.emit())
	board_grid.add_child(reset_best_btn)

	var clear_save_btn := _make_action_button("Delete Saved Game File", Color("#594144"), Color("#3d2c2e"))
	clear_save_btn.name = "ClearSaveButton"
	clear_save_btn.pressed.connect(func() -> void: clear_save_requested.emit())
	root_vbox.add_child(clear_save_btn)


func _on_add_single_powerup(p_type: PowerupTypes.Type) -> void:
	add_powerup_requested.emit(p_type, 1)


func _make_section_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.add_theme_color_override("font_color", TileTheme.COLOR_TEXT_MUTED)
	return lbl


func _make_action_button(label_text: String, bg: Color, border: Color, min_w: int = 0, min_h: int = 64) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL if min_w == 0 else Control.SIZE_SHRINK_CENTER
	btn.custom_minimum_size = Vector2(min_w, min_h)
	btn.add_theme_font_size_override("font_size", 25)
	btn.add_theme_color_override("font_color", Color("#fffaf5"))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(bg, border, 14, 5))
	btn.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(bg.lightened(0.08), border, 14, 5))
	btn.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(bg.darkened(0.14), border.darkened(0.15), 14, 2))
	btn.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(bg.lightened(0.08), border, 14, 5))
	return btn
