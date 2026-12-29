extends Control
## Root game controller connecting BoardModel (pure logic), UndoHistory,
## PowerupManager, SaveManager, BoardView (visuals/input), GameHUD, and PowerupDock.

const DEV_TOOLS_SCRIPT := preload("res://scripts/ui/dev_tools_overlay.gd")
const SHARE_SERVICE_SCRIPT := preload("res://scripts/services/share_service.gd")
const AD_SERVICE_SCRIPT := preload("res://scripts/services/ad_service.gd")
const PRIVACY_POLICY_SCRIPT := preload("res://scripts/ui/privacy_policy_overlay.gd")

var board: BoardModel = BoardModel.new()
var undo_history: UndoHistory = UndoHistory.new()
var powerup_manager: PowerupManager = PowerupManager.new()
var max_score_this_run: int = 0
var has_used_ad_revive: bool = false
var last_shared_text: String = ""
var last_shared_image_path: String = ""
var ad_service: Node = null

var save_path: String = SaveManager.DEFAULT_SAVE_PATH
var auto_load_on_ready: bool = true

@onready var _ad_banner_slot: PanelContainer = $AdBannerSlot
@onready var _ad_banner_label: Label = $AdBannerSlot/AdBannerLabel
@onready var _safe_margin: MarginContainer = $SafeMargin
@onready var _hud: GameHUD = $SafeMargin/CenterVBox/HUD
@onready var _board_view: BoardView = $SafeMargin/CenterVBox/BoardFrame/BoardView
@onready var _game_over_overlay: PanelContainer = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay
@onready var _game_over_score_label: Label = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/FinalScoreLabel
@onready var _game_over_undo_button: Button = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/ReviveButtons/UndoReviveButton
@onready var _game_over_ad_revive_button: Button = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/ReviveButtons/WatchAdReviveButton
@onready var _game_over_ad_used_label: Label = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/ReviveButtons/AdUsedLabel
@onready var _game_over_share_button: Button = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/ButtonRow/ShareButton
@onready var _retry_button: Button = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/ButtonRow/RetryButton
@onready var _game_over_share_feedback: Label = $SafeMargin/CenterVBox/BoardFrame/GameOverOverlay/Margin/VBox/ShareFeedbackLabel
@onready var _new_game_confirm_overlay: PanelContainer = $SafeMargin/CenterVBox/BoardFrame/NewGameConfirmOverlay
@onready var _new_game_cancel_button: Button = $SafeMargin/CenterVBox/BoardFrame/NewGameConfirmOverlay/Margin/VBox/ButtonRow/CancelButton
@onready var _new_game_confirm_button: Button = $SafeMargin/CenterVBox/BoardFrame/NewGameConfirmOverlay/Margin/VBox/ButtonRow/ConfirmButton
@onready var _powerup_dock: PowerupDock = $SafeMargin/CenterVBox/PowerupDock
@onready var _privacy_button: Button = $SafeMargin/CenterVBox/PrivacyPolicyButton

var _has_queued_move: bool = false
var _queued_direction: BoardModel.Direction = BoardModel.Direction.LEFT
var _is_game_over: bool = false
var _is_confirming_new_game: bool = false
var _is_dev_panel_open: bool = false
var _is_privacy_open: bool = false
var _is_sharing: bool = false
var _is_watching_revive_ad: bool = false
var _privacy_overlay: Control = null
var _dev_overlay: Control = null
var _game_over_share_icon_rect: TextureRect = null


func _ready() -> void:
	_setup_ad_service()
	_setup_privacy_policy()
	_apply_overlay_styles()
	_hud.new_game_requested.connect(request_new_game)
	_hud.share_requested.connect(share_current_run)
	_board_view.move_requested.connect(_on_move_requested)
	_board_view.cell_clicked.connect(_on_cell_clicked)
	_board_view.line_delete_clicked.connect(_on_line_delete_clicked)
	_game_over_undo_button.pressed.connect(_on_game_over_undo_pressed)
	_game_over_ad_revive_button.pressed.connect(_on_watch_ad_revive_pressed)
	_game_over_share_button.pressed.connect(share_current_run)
	_retry_button.pressed.connect(start_new_game)
	_new_game_cancel_button.pressed.connect(cancel_new_game_confirmation)
	_new_game_confirm_button.pressed.connect(_on_new_game_confirmed)
	_powerup_dock.powerup_pressed.connect(activate_powerup)
	_powerup_dock.cancel_pressed.connect(cancel_powerup_targeting)
	_powerup_dock.confirm_pressed.connect(_on_powerup_confirm_pressed)
	_privacy_button.pressed.connect(open_privacy_policy)

	if OS.is_debug_build():
		_hud.dev_tools_requested.connect(toggle_dev_tools)
		_setup_dev_tools()

	if auto_load_on_ready and load_saved_state():
		return
	start_new_game()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			if key_event.keycode == KEY_F12 and OS.is_debug_build():
				get_viewport().set_input_as_handled()
				toggle_dev_tools()
			elif key_event.keycode == KEY_ESCAPE:
				if _is_dev_panel_open:
					get_viewport().set_input_as_handled()
					close_dev_tools()
				elif _is_privacy_open:
					get_viewport().set_input_as_handled()
					close_privacy_policy()
				elif _is_confirming_new_game:
					get_viewport().set_input_as_handled()
					cancel_new_game_confirmation()
				elif powerup_manager.is_targeting():
					get_viewport().set_input_as_handled()
					cancel_powerup_targeting()
				elif _powerup_dock.is_info_visible():
					get_viewport().set_input_as_handled()
					_powerup_dock.hide_info()
			elif key_event.keycode == KEY_Z or key_event.keycode == KEY_BACKSPACE:
				if not _is_dev_panel_open and not _is_privacy_open and not _is_confirming_new_game and not _board_view.is_animating and powerup_manager.can_activate(PowerupTypes.Type.UNDO, board, undo_history):
					get_viewport().set_input_as_handled()
					activate_powerup(PowerupTypes.Type.UNDO)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_current_state()


func request_new_game() -> void:
	if _board_view.is_animating or _is_dev_panel_open or _is_privacy_open:
		return
	if _is_confirming_new_game:
		cancel_new_game_confirmation()
		return
	_is_confirming_new_game = true
	_has_queued_move = false
	_powerup_dock.hide_info()
	_board_view.input_enabled = false
	_new_game_confirm_overlay.visible = true
	_refresh_powerup_ui()


func cancel_new_game_confirmation() -> void:
	if not _is_confirming_new_game:
		return
	_is_confirming_new_game = false
	_new_game_confirm_overlay.visible = false
	_board_view.input_enabled = not _is_game_over
	_refresh_powerup_ui()


func _on_new_game_confirmed() -> void:
	_is_confirming_new_game = false
	_new_game_confirm_overlay.visible = false
	start_new_game()


func start_new_game() -> void:
	_has_queued_move = false
	_is_game_over = false
	_is_confirming_new_game = false
	_is_watching_revive_ad = false
	has_used_ad_revive = false
	_game_over_overlay.visible = false
	_game_over_share_feedback.visible = false
	_new_game_confirm_overlay.visible = false
	_board_view.input_enabled = true

	undo_history.clear()
	powerup_manager.reset_starting_kit()
	max_score_this_run = 0
	board.reset(true)

	_board_view.is_targeting_mode = false
	_board_view.clear_highlights()
	_board_view.sync_from_model(board, true)
	_powerup_dock.hide_info()
	_hud.update_scores(board.score, board.best_score)
	_hud.set_status("Swipe or use Arrow Keys / WASD")
	_refresh_powerup_ui()
	save_current_state()


func perform_move(direction: BoardModel.Direction, animate: bool = true) -> MoveResult:
	if _is_game_over or _is_confirming_new_game or _is_dev_panel_open or _is_privacy_open or powerup_manager.is_targeting():
		return MoveResult.new()

	var pre_move_snapshot := board.to_dict()
	var result := board.move(direction, true)
	if not result.moved:
		return result

	_powerup_dock.hide_info()
	max_score_this_run = maxi(max_score_this_run, board.score)

	var earned_powerups: Array[PowerupTypes.Type] = []
	if not result.merges.is_empty():
		earned_powerups = powerup_manager.award_charges_for_merges(result.merges)

	# Record which powerups were actually gained on this move so Undo can revoke them.
	var earned_keys: Array[String] = []
	for p_type in earned_powerups:
		earned_keys.append(PowerupTypes.get_key(p_type))
	pre_move_snapshot["earned_powerups"] = earned_keys
	undo_history.push_snapshot(pre_move_snapshot)

	_hud.update_scores(board.score, board.best_score, result.score_gained)
	if not earned_powerups.is_empty():
		var reward_names: PackedStringArray = []
		for p_type in earned_powerups:
			reward_names.append(PowerupTypes.get_display_name(p_type))
		if result.reached_2048:
			_hud.set_status("2048! Earned +1: %s!" % ", ".join(reward_names))
		else:
			_hud.set_status("Earned +1: %s!" % ", ".join(reward_names))
	elif result.reached_2048:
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

	var popped_snapshots: Array[Dictionary] = []
	var count := maxi(1, steps)
	var snapshot: Dictionary = {}
	for _i in range(count):
		var s := undo_history.pop_snapshot()
		if s.is_empty():
			break
		popped_snapshots.append(s)
		snapshot = s
	if snapshot.is_empty():
		return false

	if consume_charge:
		powerup_manager.consume_charge(PowerupTypes.Type.UNDO)

	# Revoke any powerups that were earned on the undone move(s).
	# Spent powerup actions store no earned_powerups, so Undo never refunds spent powerups.
	for popped in popped_snapshots:
		var earned_raw: Variant = popped.get("earned_powerups", [])
		if earned_raw is Array:
			for raw_key in earned_raw:
				var key_str := String(raw_key)
				for p_type in PowerupTypes.ALL_TYPES:
					if PowerupTypes.get_key(p_type) == key_str:
						powerup_manager.revoke_charge(p_type, 1)
						break

	# Always clear targeting mode on both manager and BoardView so swiping works immediately.
	powerup_manager.cancel_targeting()
	_board_view.is_targeting_mode = false
	_board_view.clear_highlights()

	var preserved_best := board.best_score
	board.load_from_dict(snapshot)
	# Keep best_score and max_score_this_run monotonic so Undo cannot reset highs.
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
	if _is_game_over or _is_confirming_new_game or _is_dev_panel_open or _is_privacy_open or _board_view.is_animating:
		return false

	_powerup_dock.hide_info()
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
	var was_targeting := powerup_manager.is_targeting() or _board_view.is_targeting_mode
	powerup_manager.cancel_targeting()
	_board_view.is_targeting_mode = false
	_board_view.clear_highlights()
	if not was_targeting:
		return
	if not _is_game_over:
		_hud.set_status("Swipe or use Arrow Keys / WASD")
	_refresh_powerup_ui()


func execute_powerup_action(action_data: Dictionary, animate: bool = true) -> bool:
	var p_type: PowerupTypes.Type = action_data.get("type", PowerupTypes.Type.UNDO)
	if not powerup_manager.has_charge(p_type):
		return false

	if p_type == PowerupTypes.Type.UNDO:
		return perform_undo(1, true)

	var pre_snapshot := board.to_dict()
	var applied := false
	var status_msg := ""

	match p_type:
		PowerupTypes.Type.SWAP_TILES:
			var row_a := int(action_data.get("row_a", -1))
			var col_a := int(action_data.get("col_a", -1))
			var row_b := int(action_data.get("row_b", -1))
			var col_b := int(action_data.get("col_b", -1))
			var swap_res := board.swap_tiles(row_a, col_a, row_b, col_b)
			applied = bool(swap_res.get("applied", false))
			if applied:
				powerup_manager.consume_charge(p_type)
				undo_history.push_snapshot(pre_snapshot)
				status_msg = "Swapped two tiles!"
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
				status_msg = "Deleted %d tile(s) of %d!" % [removed_ids.size(), target_val]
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

		PowerupTypes.Type.DELETE_SQUARE_2X2:
			var top_row := int(action_data.get("top_row", -1))
			var left_col := int(action_data.get("left_col", -1))
			var sq_res := board.delete_square_2x2(top_row, left_col, true)
			applied = bool(sq_res.get("applied", false))
			if applied:
				powerup_manager.consume_charge(p_type)
				undo_history.push_snapshot(pre_snapshot)
				var sq_removed: Array = sq_res["removed_ids"]
				status_msg = "Cleared %d tile(s) in 2x2 square!" % sq_removed.size()
				_board_view.is_targeting_mode = false
				_board_view.clear_highlights()
				if animate:
					await _board_view.animate_tile_deletions(sq_removed, sq_res["spawned_tile"])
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
		"has_used_ad_revive": has_used_ad_revive,
		"board": board.to_dict(),
		"undo_history": undo_history.to_array(),
		"powerups": powerup_manager.to_dict(),
		"powerups_used": powerup_manager.used_to_dict(),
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

	var powerups_used_data: Variant = data.get("powerups_used", {})
	if powerups_used_data is Dictionary:
		powerup_manager.load_used_from_dict(powerups_used_data)
	else:
		powerup_manager.load_used_from_dict({})

	var progression: Variant = data.get("progression", {})
	if progression is Dictionary:
		max_score_this_run = maxi(board.score, int(progression.get("max_score_this_run", board.score)))
	else:
		max_score_this_run = board.score

	_has_queued_move = false
	_is_confirming_new_game = false
	_is_watching_revive_ad = false
	has_used_ad_revive = bool(data.get("has_used_ad_revive", false))
	_new_game_confirm_overlay.visible = false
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
	if _is_game_over or _is_confirming_new_game or _is_dev_panel_open or _is_privacy_open or powerup_manager.is_targeting():
		return
	if _board_view.is_animating:
		_has_queued_move = true
		_queued_direction = direction
		return
	perform_move(direction, true)


func _on_cell_clicked(row: int, col: int) -> void:
	if _is_game_over or _is_confirming_new_game or _is_dev_panel_open or _board_view.is_animating or not powerup_manager.is_targeting():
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
	if _is_game_over or _is_confirming_new_game or _is_dev_panel_open or _board_view.is_animating or not powerup_manager.is_targeting():
		return

	var step := powerup_manager.handle_line_click(is_row, index, board)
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


func _on_powerup_confirm_pressed() -> void:
	if _is_game_over or _is_confirming_new_game or _is_dev_panel_open or _board_view.is_animating or not powerup_manager.is_targeting():
		return

	var step := powerup_manager.confirm_current_target(board)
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
		PowerupManager.TargetMode.SWAP_TILE_2:
			var src := powerup_manager.selected_source
			var tile := board.get_tile(src.y, src.x)
			if tile != null:
				_board_view.highlight_tiles(
					[tile.id],
					PowerupTypes.get_accent_color(PowerupTypes.Type.SWAP_TILES)
				)
		PowerupManager.TargetMode.SWAP_TILE_CONFIRM:
			var swap_ids: Array[int] = []
			var t1 := board.get_tile(powerup_manager.selected_source.y, powerup_manager.selected_source.x)
			var t2 := board.get_tile(powerup_manager.selected_dest.y, powerup_manager.selected_dest.x)
			if t1 != null:
				swap_ids.append(t1.id)
			if t2 != null:
				swap_ids.append(t2.id)
			_board_view.highlight_tiles(
				swap_ids,
				PowerupTypes.get_accent_color(PowerupTypes.Type.SWAP_TILES)
			)
		PowerupManager.TargetMode.DELETE_VALUE_CONFIRM:
			var ids := powerup_manager.get_matching_tile_ids(board, powerup_manager.selected_value)
			_board_view.highlight_tiles(
				ids,
				PowerupTypes.get_accent_color(PowerupTypes.Type.DELETE_VALUE)
			)
		PowerupManager.TargetMode.DELETE_ROW_OR_COL, PowerupManager.TargetMode.DELETE_ROW_COL_CONFIRM:
			var non_empty_rows: Array[bool] = []
			var non_empty_cols: Array[bool] = []
			for i in range(BoardModel.GRID_SIZE):
				non_empty_rows.append(not board.is_row_empty(i))
				non_empty_cols.append(not board.is_col_empty(i))
			_board_view.show_line_selectors(non_empty_rows, non_empty_cols)
			if powerup_manager.target_mode == PowerupManager.TargetMode.DELETE_ROW_COL_CONFIRM:
				var line_accent := PowerupTypes.get_accent_color(PowerupTypes.Type.DELETE_ROW_COL)
				if powerup_manager.selected_line_is_row:
					_board_view.highlight_row(powerup_manager.selected_line_index, line_accent)
				else:
					_board_view.highlight_col(powerup_manager.selected_line_index, line_accent)
				_board_view.highlight_tiles(
					powerup_manager.get_line_tile_ids(board, powerup_manager.selected_line_is_row, powerup_manager.selected_line_index),
					line_accent
				)
		PowerupManager.TargetMode.MOVE_PICK_DEST, PowerupManager.TargetMode.MOVE_CONFIRM:
			var src := powerup_manager.selected_source
			var tile := board.get_tile(src.y, src.x)
			if tile != null:
				_board_view.highlight_tiles([tile.id], Color("#f1c40f"))
			if powerup_manager.target_mode == PowerupManager.TargetMode.MOVE_CONFIRM:
				var dst := powerup_manager.selected_dest
				_board_view.highlight_cells([dst], PowerupTypes.get_accent_color(PowerupTypes.Type.MOVE_TILE))
			else:
				_board_view.highlight_cells(
					board.get_empty_cells(),
					PowerupTypes.get_accent_color(PowerupTypes.Type.MOVE_TILE)
				)
		PowerupManager.TargetMode.DELETE_SQUARE_CONFIRM:
			var sq := powerup_manager.selected_square
			var accent := PowerupTypes.get_accent_color(PowerupTypes.Type.DELETE_SQUARE_2X2)
			_board_view.highlight_square_2x2(sq.y, sq.x, accent)
			_board_view.highlight_tiles(
				board.get_square_2x2_tile_ids(sq.y, sq.x),
				accent
			)


func share_current_run() -> Dictionary:
	if _is_sharing:
		return {"shared": false}
	_is_sharing = true
	var result: Dictionary = await SHARE_SERVICE_SCRIPT.share_run_with_image(board, _is_game_over, self, powerup_manager)
	_is_sharing = false
	last_shared_text = String(result.get("text", ""))
	last_shared_image_path = String(result.get("image_path", ""))
	var feedback: String
	if String(result.get("method", "")) == "native_sheet":
		feedback = "Opened share sheet!"
	elif not last_shared_image_path.is_empty():
		feedback = "Copied score & saved board image!"
	else:
		feedback = "Copied score to clipboard!"
	_hud.set_status(feedback)
	if _is_game_over:
		_game_over_share_feedback.text = feedback
		_game_over_share_feedback.visible = true
	return result


func _show_game_over() -> void:
	_is_game_over = true
	_is_confirming_new_game = false
	_new_game_confirm_overlay.visible = false
	_has_queued_move = false
	powerup_manager.cancel_targeting()
	_powerup_dock.hide_info()
	_board_view.is_targeting_mode = false
	_board_view.clear_highlights()
	_board_view.input_enabled = false
	_game_over_score_label.text = "Score: %d  |  Best: %d\nPowerups Used: %d" % [
		board.score,
		board.best_score,
		powerup_manager.get_total_used(),
	]
	_game_over_share_feedback.visible = false
	if ad_service != null:
		ad_service.refresh_wifi_status()
		ad_service.preload_rewarded_if_needed()
	_refresh_game_over_revive_ui()
	_game_over_overlay.visible = true
	_hud.set_status("No moves left!")
	_refresh_powerup_ui()


func _setup_ad_service() -> void:
	ad_service = AD_SERVICE_SCRIPT.new()
	ad_service.name = "AdService"
	add_child(ad_service)
	ad_service.rewarded_ad_completed.connect(_on_rewarded_ad_completed)
	ad_service.rewarded_ad_ready_changed.connect(_on_rewarded_ad_ready_changed)
	ad_service.wifi_status_changed.connect(_on_wifi_status_changed)
	_refresh_banner_slot_visibility()


func _on_rewarded_ad_ready_changed(_is_ready: bool) -> void:
	if _is_game_over:
		_refresh_game_over_revive_ui()


func _on_wifi_status_changed(_is_wifi: bool) -> void:
	_refresh_banner_slot_visibility()
	if _is_game_over:
		_refresh_game_over_revive_ui()


func _refresh_banner_slot_visibility() -> void:
	if not is_node_ready() or ad_service == null:
		return
	var wifi_on: bool = bool(ad_service.is_wifi_connected())
	var native_ads: bool = bool(ad_service.is_native_admob_available())

	# Reserve top space for the banner ONLY when connected to Wi-Fi.
	_safe_margin.add_theme_constant_override("margin_top", 120 if wifi_on else 48)

	# Show a subtle placeholder bar only in dev builds on Wi-Fi when native AdMob isn't active.
	var show_dev_placeholder: bool = wifi_on and OS.is_debug_build() and not native_ads
	_ad_banner_slot.visible = show_dev_placeholder
	if show_dev_placeholder:
		_ad_banner_label.text = "AD BANNER SLOT (TOP - WI-FI DEV TEST)"
		_ad_banner_slot.add_theme_stylebox_override(
			"panel",
			TileTheme.make_rounded_style(Color("#f3e5d8"), 0, 1, TileTheme.COLOR_CARD_BORDER)
		)


func _refresh_game_over_revive_ui() -> void:
	if not is_node_ready():
		return
	var wifi_on: bool = ad_service != null and bool(ad_service.is_wifi_connected())
	var can_undo_revive := powerup_manager.has_charge(PowerupTypes.Type.UNDO) and undo_history.can_undo()
	_game_over_undo_button.visible = can_undo_revive
	_game_over_undo_button.disabled = _is_watching_revive_ad
	_game_over_undo_button.text = "Undo Last Move (%d)" % powerup_manager.get_count(PowerupTypes.Type.UNDO)

	# Watch Ad (+1 All) is available once per game whenever connected to Wi-Fi.
	# Keep the button clickable even while the ad finishes preloading (tapping queues auto-show).
	_game_over_ad_revive_button.visible = wifi_on and (not has_used_ad_revive)
	var can_request: bool = ad_service != null and bool(ad_service.can_request_rewarded_ad())
	_game_over_ad_revive_button.disabled = _is_watching_revive_ad or not can_request
	_game_over_ad_revive_button.text = "Loading Ad..." if _is_watching_revive_ad else "Watch Ad: +1 All & Continue"
	_game_over_ad_used_label.visible = has_used_ad_revive

	_retry_button.disabled = _is_watching_revive_ad
	_game_over_share_button.disabled = _is_watching_revive_ad


func _on_game_over_undo_pressed() -> void:
	if not _is_game_over or _is_watching_revive_ad:
		return
	perform_undo(1, true)


func _on_watch_ad_revive_pressed() -> void:
	if not _is_game_over or has_used_ad_revive or _is_watching_revive_ad or ad_service == null:
		return
	if not bool(ad_service.refresh_wifi_status()):
		_refresh_game_over_revive_ui()
		return
	_is_watching_revive_ad = true
	_game_over_share_feedback.visible = false
	_refresh_game_over_revive_ui()
	ad_service.show_rewarded_ad()


func _on_rewarded_ad_completed(earned_reward: bool) -> void:
	_is_watching_revive_ad = false
	if not earned_reward:
		_game_over_share_feedback.text = "Ad not completed — tap Watch Ad to try again."
		_game_over_share_feedback.visible = true
		_refresh_game_over_revive_ui()
		return

	has_used_ad_revive = true
	powerup_manager.add_all_charges(1)
	_is_game_over = false
	_game_over_overlay.visible = false
	_board_view.input_enabled = true
	_refresh_powerup_ui()
	save_current_state()


func _refresh_powerup_ui() -> void:
	if is_node_ready():
		_powerup_dock.refresh(
			powerup_manager,
			board,
			undo_history,
			not _is_game_over and not _is_confirming_new_game and not _is_dev_panel_open and not _is_privacy_open
		)
	if _dev_overlay != null and _dev_overlay.visible:
		_dev_overlay.refresh_counts(powerup_manager)
	if _is_game_over:
		_refresh_game_over_revive_ui()


func get_privacy_overlay() -> Control:
	return _privacy_overlay


func open_privacy_policy() -> void:
	if _privacy_overlay == null or _is_privacy_open:
		return
	_is_privacy_open = true
	_has_queued_move = false
	_powerup_dock.hide_info()
	_board_view.input_enabled = false
	_privacy_overlay.open_panel()
	_refresh_powerup_ui()


func close_privacy_policy() -> void:
	if _privacy_overlay == null or not _is_privacy_open:
		return
	_is_privacy_open = false
	_privacy_overlay.close_panel()
	_board_view.input_enabled = not _is_game_over and not _is_confirming_new_game and not _is_dev_panel_open
	_refresh_powerup_ui()


func _setup_privacy_policy() -> void:
	_privacy_overlay = PRIVACY_POLICY_SCRIPT.new()
	_privacy_overlay.name = "PrivacyPolicyOverlay"
	add_child(_privacy_overlay)
	_privacy_overlay.closed.connect(_on_privacy_overlay_closed)


func _on_privacy_overlay_closed() -> void:
	if _is_privacy_open:
		_is_privacy_open = false
		_board_view.input_enabled = not _is_game_over and not _is_confirming_new_game and not _is_dev_panel_open
		_refresh_powerup_ui()


func get_dev_overlay() -> Control:
	return _dev_overlay


func toggle_dev_tools() -> void:
	if not OS.is_debug_build() or _dev_overlay == null:
		return
	if _is_dev_panel_open:
		close_dev_tools()
	else:
		open_dev_tools()


func open_dev_tools() -> void:
	if not OS.is_debug_build() or _dev_overlay == null or _board_view.is_animating:
		return
	_is_dev_panel_open = true
	_has_queued_move = false
	_powerup_dock.hide_info()
	_board_view.input_enabled = false
	_dev_overlay.open_panel(powerup_manager)
	_refresh_powerup_ui()


func close_dev_tools() -> void:
	if _dev_overlay == null or not _is_dev_panel_open:
		return
	_is_dev_panel_open = false
	_dev_overlay.close_panel()
	_board_view.input_enabled = not _is_game_over and not _is_confirming_new_game
	_refresh_powerup_ui()


func _setup_dev_tools() -> void:
	if not OS.is_debug_build():
		return
	_dev_overlay = DEV_TOOLS_SCRIPT.new()
	_dev_overlay.name = "DevToolsOverlay"
	add_child(_dev_overlay)
	_dev_overlay.closed.connect(_on_dev_overlay_closed)
	_dev_overlay.trigger_game_over_requested.connect(_dev_trigger_game_over)
	_dev_overlay.hide_game_over_requested.connect(_dev_hide_game_over)
	_dev_overlay.add_all_powerups_requested.connect(_dev_add_all_powerups)
	_dev_overlay.clear_all_powerups_requested.connect(_dev_clear_all_powerups)
	_dev_overlay.add_powerup_requested.connect(_dev_add_powerup)
	_dev_overlay.add_score_requested.connect(_dev_add_score)
	_dev_overlay.set_max_score_requested.connect(_dev_set_max_score)
	_dev_overlay.reset_high_score_requested.connect(_dev_reset_high_score)
	_dev_overlay.load_preset_requested.connect(_dev_load_preset)
	_dev_overlay.clear_save_requested.connect(_dev_clear_save)


func _on_dev_overlay_closed() -> void:
	if _is_dev_panel_open:
		_is_dev_panel_open = false
		_board_view.input_enabled = not _is_game_over and not _is_confirming_new_game
		_refresh_powerup_ui()


func _dev_trigger_game_over() -> void:
	if not OS.is_debug_build():
		return
	close_dev_tools()
	_show_game_over()
	save_current_state()


func _dev_hide_game_over() -> void:
	if not OS.is_debug_build():
		return
	_is_game_over = false
	_game_over_overlay.visible = false
	_hud.set_status("Dev: Dismissed Game Over")
	if _dev_overlay != null:
		_dev_overlay.set_feedback("Game Over screen hidden.")
	_refresh_powerup_ui()
	save_current_state()


func _dev_add_all_powerups(amount: int) -> void:
	if not OS.is_debug_build():
		return
	powerup_manager.add_all_charges(amount)
	_refresh_powerup_ui()
	if _dev_overlay != null:
		_dev_overlay.set_feedback("Added +%d to all powerups." % amount)
	save_current_state()


func _dev_clear_all_powerups() -> void:
	if not OS.is_debug_build():
		return
	powerup_manager.cancel_targeting()
	_board_view.is_targeting_mode = false
	_board_view.clear_highlights()
	for p_type in PowerupTypes.ALL_TYPES:
		powerup_manager.set_count(p_type, 0)
	_refresh_powerup_ui()
	if _dev_overlay != null:
		_dev_overlay.set_feedback("Set all powerup charges to 0.")
	save_current_state()


func _dev_add_powerup(p_type: PowerupTypes.Type, amount: int) -> void:
	if not OS.is_debug_build():
		return
	powerup_manager.add_charge(p_type, amount)
	_refresh_powerup_ui()
	if _dev_overlay != null:
		_dev_overlay.set_feedback("Added +%d %s." % [amount, PowerupTypes.get_display_name(p_type)])
	save_current_state()


func _dev_add_score(amount: int) -> void:
	if not OS.is_debug_build():
		return
	board.score += amount
	board.best_score = maxi(board.best_score, board.score)
	max_score_this_run = maxi(max_score_this_run, board.score)
	_hud.update_scores(board.score, board.best_score)
	if _dev_overlay != null:
		_dev_overlay.set_feedback("Added +%d score (now %d)." % [amount, board.score])
	save_current_state()


func _dev_set_max_score() -> void:
	if not OS.is_debug_build():
		return
	var target_max: int = DEV_TOOLS_SCRIPT.MAX_THEORETICAL_SCORE
	var pre_final_score := target_max - 8
	var preserved_best := board.best_score
	board.load_values_matrix([
		[131072, 65536, 32768, 16384],
		[1024, 2048, 4096, 8192],
		[512, 256, 128, 64],
		[4, 4, 16, 32],
	])
	board.score = pre_final_score
	board.best_score = maxi(preserved_best, pre_final_score)
	max_score_this_run = maxi(max_score_this_run, pre_final_score)

	_is_game_over = false
	_game_over_overlay.visible = false
	powerup_manager.cancel_targeting()
	_board_view.is_targeting_mode = false
	_board_view.clear_highlights()
	_board_view.sync_from_model(board, false)
	_hud.update_scores(board.score, board.best_score)
	_hud.set_status("Dev: Swipe LEFT or RIGHT to hit 3,932,100!")
	close_dev_tools()
	save_current_state()


func _dev_reset_high_score() -> void:
	if not OS.is_debug_build():
		return
	board.best_score = 0
	_hud.update_scores(board.score, board.best_score)
	if _dev_overlay != null:
		_dev_overlay.set_feedback("High score reset to 0.")
	save_current_state()


func _dev_load_preset(preset_name: String) -> void:
	if not OS.is_debug_build():
		return
	var preserved_best := board.best_score
	var preserved_score := board.score
	match preset_name:
		"near_2048":
			board.load_values_matrix([
				[1024, 1024, 0, 0],
				[512, 256, 128, 64],
				[0, 0, 0, 0],
				[0, 0, 0, 0],
			])
			_hud.set_status("Dev: Swipe LEFT to merge 2048!")
		"showcase":
			board.load_values_matrix([
				[2, 4, 8, 16],
				[32, 64, 128, 256],
				[512, 1024, 2048, 4096],
				[2, 4, 8, 0],
			])
			_hud.set_status("Dev: Loaded tile showcase board")
		"near_game_over":
			board.load_values_matrix([
				[8, 16, 32, 64],
				[16, 32, 64, 128],
				[32, 64, 128, 256],
				[0, 128, 256, 512],
			])
			_hud.set_status("Dev: Swipe LEFT to trigger Game Over")
		_:
			return

	board.score = preserved_score
	board.best_score = maxi(preserved_best, board.score)
	_is_game_over = false
	_game_over_overlay.visible = false
	powerup_manager.cancel_targeting()
	_board_view.is_targeting_mode = false
	_board_view.clear_highlights()
	_board_view.sync_from_model(board, false)
	_hud.update_scores(board.score, board.best_score)
	close_dev_tools()
	save_current_state()


func _dev_clear_save() -> void:
	if not OS.is_debug_build():
		return
	if not save_path.is_empty():
		SaveManager.delete_save(save_path)
	if _dev_overlay != null:
		_dev_overlay.set_feedback("Deleted saved game file.")


func _apply_overlay_styles() -> void:
	var overlay_style := TileTheme.make_rounded_style(
		Color(0.992157, 0.964706, 0.933333, 0.90),
		24,
		3,
		TileTheme.COLOR_BOARD_BORDER
	)
	_game_over_overlay.add_theme_stylebox_override("panel", overlay_style)
	var confirm_overlay_style := TileTheme.make_rounded_style(
		Color(0.992157, 0.964706, 0.933333, 0.95),
		24,
		3,
		TileTheme.COLOR_BOARD_BORDER
	)
	_new_game_confirm_overlay.add_theme_stylebox_override("panel", confirm_overlay_style)

	_game_over_undo_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(Color("#2e86ab"), Color("#1f5e78"), 16, 6))
	_game_over_undo_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(Color("#3a99c2"), Color("#1f5e78"), 16, 6))
	_game_over_undo_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(Color("#236b8a"), Color("#17495e"), 16, 2))
	_game_over_undo_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(Color("#3a99c2"), Color("#1f5e78"), 16, 6))
	_game_over_undo_button.add_theme_stylebox_override("disabled", TileTheme.make_rounded_style(Color("#e6d5c7"), 16, 2, Color("#d4bfb0")))
	_game_over_undo_button.add_theme_color_override("font_color", Color("#fffaf5"))
	_game_over_undo_button.add_theme_color_override("font_hover_color", Color.WHITE)
	_game_over_undo_button.add_theme_color_override("font_pressed_color", Color.WHITE)
	_game_over_undo_button.add_theme_color_override("font_disabled_color", Color("#5c4749"))

	_game_over_ad_revive_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(Color("#3d9970"), Color("#296b4e"), 16, 6))
	_game_over_ad_revive_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(Color("#4bad81"), Color("#296b4e"), 16, 6))
	_game_over_ad_revive_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(Color("#2f7a58"), Color("#1e523b"), 16, 2))
	_game_over_ad_revive_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(Color("#4bad81"), Color("#296b4e"), 16, 6))
	_game_over_ad_revive_button.add_theme_stylebox_override("disabled", TileTheme.make_rounded_style(Color("#e6d5c7"), 16, 2, Color("#d4bfb0")))
	_game_over_ad_revive_button.add_theme_color_override("font_color", Color("#fffaf5"))
	_game_over_ad_revive_button.add_theme_color_override("font_hover_color", Color.WHITE)
	_game_over_ad_revive_button.add_theme_color_override("font_pressed_color", Color.WHITE)
	_game_over_ad_revive_button.add_theme_color_override("font_disabled_color", Color("#5c4749"))

	_game_over_share_button.text = ""
	_game_over_share_button.icon = null
	_game_over_share_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(Color("#2e86ab"), Color("#1f5e78"), 16, 6))
	_game_over_share_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(Color("#3a99c2"), Color("#1f5e78"), 16, 6))
	_game_over_share_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(Color("#236b8a"), Color("#17495e"), 16, 2))
	_game_over_share_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(Color("#3a99c2"), Color("#1f5e78"), 16, 6))
	if _game_over_share_icon_rect == null:
		var share_center := CenterContainer.new()
		share_center.set_anchors_preset(Control.PRESET_FULL_RECT)
		share_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_game_over_share_button.add_child(share_center)

		_game_over_share_icon_rect = TextureRect.new()
		_game_over_share_icon_rect.name = "IconRect"
		_game_over_share_icon_rect.custom_minimum_size = Vector2(40, 40)
		_game_over_share_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_game_over_share_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_game_over_share_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_game_over_share_icon_rect.texture = SHARE_SERVICE_SCRIPT.load_share_icon()
		_game_over_share_icon_rect.modulate = Color("#fffaf5")
		share_center.add_child(_game_over_share_icon_rect)

	_retry_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_BG, Color("#b34a34"), 16, 6))
	_retry_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_HOVER, Color("#c45840"), 16, 6))
	_retry_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_PRESSED, Color("#963b28"), 16, 2))
	_retry_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(TileTheme.COLOR_BUTTON_HOVER, Color("#b34a34"), 16, 6))

	_new_game_cancel_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(TileTheme.COLOR_CARD_BG, TileTheme.COLOR_CARD_BORDER, 16, 6))
	_new_game_cancel_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(Color("#ebd9c7"), Color("#ccb39b"), 16, 6))
	_new_game_cancel_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(Color("#dec7b2"), Color("#b89d84"), 16, 2))
	_new_game_cancel_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(Color("#ebd9c7"), Color("#ccb39b"), 16, 6))
	_new_game_cancel_button.add_theme_color_override("font_color", TileTheme.COLOR_TEXT_DARK)
	_new_game_cancel_button.add_theme_color_override("font_hover_color", TileTheme.COLOR_TEXT_DARK)
	_new_game_cancel_button.add_theme_color_override("font_pressed_color", TileTheme.COLOR_TEXT_DARK)

	_new_game_confirm_button.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(Color("#d94e5a"), Color("#a3303b"), 16, 6))
	_new_game_confirm_button.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(Color("#e6626d"), Color("#b83945"), 16, 6))
	_new_game_confirm_button.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(Color("#b83945"), Color("#87242e"), 16, 2))
	_new_game_confirm_button.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(Color("#e6626d"), Color("#a3303b"), 16, 6))
