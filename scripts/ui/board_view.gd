class_name BoardView
extends Control
## Renders the 4x4 2048 board, animates MoveResult and powerup transitions,
## displays targeting highlights/edge selectors, and emits swipe/key/tap signals.

signal move_requested(direction: BoardModel.Direction)
signal cell_clicked(row: int, col: int)
signal line_delete_clicked(is_row: bool, index: int)
signal animation_finished

const TILE_SCENE: PackedScene = preload("res://scenes/tile.tscn")

const GRID_SIZE := BoardModel.GRID_SIZE
const BOARD_SIZE := 920.0
const PADDING := 20.0
const GAP := 20.0
const CELL_SIZE := (BOARD_SIZE - PADDING * 2.0 - GAP * (GRID_SIZE - 1)) / float(GRID_SIZE)
const SLIDE_DURATION := 0.11
const POWERUP_MOVE_DURATION := 0.18
const DELETE_DURATION := 0.16
const SWIPE_THRESHOLD := 36.0

var input_enabled: bool = true
var is_targeting_mode: bool = false
var is_animating: bool = false

@onready var _board_panel: Panel = $BoardPanel
@onready var _cell_layer: Control = $CellBackgroundLayer
@onready var _tile_layer: Control = $TileLayer
@onready var _highlight_layer: Control = $HighlightLayer
@onready var _line_selector_layer: Control = $LineSelectorLayer

var _tile_nodes: Dictionary = {} # int (tile_id) -> TileView
var _cell_panels: Array = [] # 4x4 array of Panel nodes
var _row_delete_buttons: Array[Button] = []
var _col_delete_buttons: Array[Button] = []
var _active_tween: Tween = null

var _touch_active: bool = false
var _touch_index: int = -1
var _touch_start_pos: Vector2 = Vector2.ZERO
var _swipe_consumed: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(BOARD_SIZE, BOARD_SIZE)
	_board_panel.add_theme_stylebox_override(
		"panel",
		TileTheme.make_rounded_style(TileTheme.COLOR_BOARD_BG, 24, 3, TileTheme.COLOR_BOARD_BORDER)
	)
	_build_empty_cells()
	_build_line_selectors()


func get_cell_position(col: int, row: int) -> Vector2:
	return Vector2(
		PADDING + col * (CELL_SIZE + GAP),
		PADDING + row * (CELL_SIZE + GAP)
	)


func get_cell_from_local_pos(local_pos: Vector2) -> Vector2i:
	for r in range(GRID_SIZE):
		for c in range(GRID_SIZE):
			var rect := Rect2(get_cell_position(c, r), Vector2(CELL_SIZE, CELL_SIZE))
			if rect.has_point(local_pos):
				return Vector2i(c, r)
	return Vector2i(-1, -1)


func sync_from_model(board: BoardModel, animate_spawn: bool = false) -> void:
	_cancel_animation()
	_clear_all_tile_nodes()

	for tile in board.get_all_tiles():
		var view := _create_tile_node(tile)
		if animate_spawn:
			view.play_spawn_animation()


func animate_move(result: MoveResult) -> void:
	if not result.moved:
		return

	_cancel_animation()
	is_animating = true

	if not result.movements.is_empty():
		_active_tween = create_tween()
		_active_tween.set_parallel(true)
		for move_info in result.movements:
			var tile_id: int = move_info["tile_id"]
			var target: Vector2i = move_info["to"]
			var tile_view := _tile_nodes.get(tile_id) as TileView
			if tile_view != null:
				_active_tween.tween_property(
					tile_view,
					"position",
					get_cell_position(target.x, target.y),
					SLIDE_DURATION
				).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		await _active_tween.finished

	for merge_info in result.merges:
		var consumed_ids: Array = merge_info["consumed_ids"]
		for cid in consumed_ids:
			_remove_tile_node(int(cid))
		var result_tile := merge_info["result_tile"] as BoardTile
		if result_tile != null:
			var merged_view := _create_tile_node(result_tile)
			merged_view.play_merge_animation()

	if result.spawned_tile != null:
		var spawned_view := _create_tile_node(result.spawned_tile)
		spawned_view.play_spawn_animation()

	_active_tween = null
	is_animating = false
	animation_finished.emit()


func animate_tile_movements(movements: Array) -> void:
	if movements.is_empty():
		return

	_cancel_animation()
	is_animating = true
	_active_tween = create_tween()
	_active_tween.set_parallel(true)

	for move_info in movements:
		var tile_id: int = int(move_info["tile_id"])
		var target: Vector2i = move_info["to"]
		var tile_view := _tile_nodes.get(tile_id) as TileView
		if tile_view != null:
			_active_tween.tween_property(
				tile_view,
				"position",
				get_cell_position(target.x, target.y),
				POWERUP_MOVE_DURATION
			).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	await _active_tween.finished
	_active_tween = null
	is_animating = false
	animation_finished.emit()


func animate_tile_deletions(removed_ids: Array, spawned_tile: BoardTile = null) -> void:
	_cancel_animation()
	is_animating = true

	var views_to_remove: Array[TileView] = []
	for raw_id in removed_ids:
		var view := _tile_nodes.get(int(raw_id)) as TileView
		if view != null:
			views_to_remove.append(view)

	if not views_to_remove.is_empty():
		_active_tween = create_tween()
		_active_tween.set_parallel(true)
		for view in views_to_remove:
			view.pivot_offset = view.size * 0.5
			_active_tween.tween_property(view, "scale", Vector2(0.1, 0.1), DELETE_DURATION).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			_active_tween.tween_property(view, "modulate:a", 0.0, DELETE_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await _active_tween.finished

	for raw_id in removed_ids:
		_remove_tile_node(int(raw_id))

	if spawned_tile != null:
		var spawned_view := _create_tile_node(spawned_tile)
		spawned_view.play_spawn_animation()

	_active_tween = null
	is_animating = false
	animation_finished.emit()


func clear_highlights() -> void:
	for child in _highlight_layer.get_children():
		child.queue_free()
	for view in _tile_nodes.values():
		if is_instance_valid(view):
			(view as TileView).set_highlighted(false)
	hide_line_selectors()


func highlight_cells(cells: Array[Vector2i], border_color: Color) -> void:
	var fill := Color(border_color.r, border_color.g, border_color.b, 0.22)
	var style := TileTheme.make_rounded_style(fill, 14, 5, border_color)
	for cell in cells:
		var overlay := Panel.new()
		overlay.position = get_cell_position(cell.x, cell.y)
		overlay.size = Vector2(CELL_SIZE, CELL_SIZE)
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.add_theme_stylebox_override("panel", style)
		_highlight_layer.add_child(overlay)


func highlight_row(row: int, border_color: Color) -> void:
	var cells: Array[Vector2i] = []
	for c in range(GRID_SIZE):
		cells.append(Vector2i(c, row))
	highlight_cells(cells, border_color)


func highlight_col(col: int, border_color: Color) -> void:
	var cells: Array[Vector2i] = []
	for r in range(GRID_SIZE):
		cells.append(Vector2i(col, r))
	highlight_cells(cells, border_color)


func highlight_square_2x2(top_row: int, left_col: int, border_color: Color) -> void:
	if top_row < 0 or top_row > GRID_SIZE - 2 or left_col < 0 or left_col > GRID_SIZE - 2:
		return
	var fill := Color(border_color.r, border_color.g, border_color.b, 0.20)
	var style := TileTheme.make_rounded_style(fill, 22, 6, border_color)
	var frame := Panel.new()
	var top_left := get_cell_position(left_col, top_row)
	var span := CELL_SIZE * 2.0 + GAP
	frame.position = top_left - Vector2(6.0, 6.0)
	frame.size = Vector2(span + 12.0, span + 12.0)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", style)
	_highlight_layer.add_child(frame)


func highlight_tiles(tile_ids: Array[int], border_color: Color) -> void:
	for tid in tile_ids:
		var view := _tile_nodes.get(tid) as TileView
		if view != null:
			view.set_highlighted(true, border_color)


func show_line_selectors(non_empty_rows: Array[bool], non_empty_cols: Array[bool]) -> void:
	_line_selector_layer.visible = true
	for r in range(GRID_SIZE):
		var enabled := r < non_empty_rows.size() and non_empty_rows[r]
		_row_delete_buttons[r].visible = enabled
		_row_delete_buttons[r].disabled = not enabled
	for c in range(GRID_SIZE):
		var enabled := c < non_empty_cols.size() and non_empty_cols[c]
		_col_delete_buttons[c].visible = enabled
		_col_delete_buttons[c].disabled = not enabled


func hide_line_selectors() -> void:
	if _line_selector_layer != null:
		_line_selector_layer.visible = false


func get_tile_view(tile_id: int) -> TileView:
	return _tile_nodes.get(tile_id) as TileView


func get_tile_node_count() -> int:
	return _tile_nodes.size()


func _input(event: InputEvent) -> void:
	if not input_enabled or not is_visible_in_tree():
		return

	# Handle touch & swipe in _input() so full-screen Control layouts never
	# swallow InputEventScreenTouch/Drag on Android before BoardView sees them.
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.canceled:
			if _touch_active and touch.index == _touch_index:
				_reset_touch()
			return

		if touch.pressed:
			if not _touch_active and _is_point_inside_board(touch.position) and not _is_over_interactive_button(touch.position):
				_touch_active = true
				_touch_index = touch.index
				_touch_start_pos = touch.position
				_swipe_consumed = false
		elif _touch_active and touch.index == _touch_index:
			if is_targeting_mode:
				var local_pos := get_global_transform_with_canvas().affine_inverse() * touch.position
				var cell := get_cell_from_local_pos(local_pos)
				if cell.x >= 0 and cell.y >= 0:
					get_viewport().set_input_as_handled()
					cell_clicked.emit(cell.y, cell.x)
			elif not _swipe_consumed:
				var delta := touch.position - _touch_start_pos
				if delta.length() >= SWIPE_THRESHOLD:
					_emit_swipe_direction(delta)
				else:
					var local_pos := get_global_transform_with_canvas().affine_inverse() * touch.position
					var cell := get_cell_from_local_pos(local_pos)
					if cell.x >= 0 and cell.y >= 0:
						cell_clicked.emit(cell.y, cell.x)
			_reset_touch()
		return

	if event is InputEventScreenDrag:
		if is_targeting_mode:
			return
		var drag := event as InputEventScreenDrag
		if _touch_active and drag.index == _touch_index and not _swipe_consumed:
			var delta := drag.position - _touch_start_pos
			if delta.length() >= SWIPE_THRESHOLD:
				_swipe_consumed = true
				get_viewport().set_input_as_handled()
				_emit_swipe_direction(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not is_visible_in_tree():
		return

	if event is InputEventKey:
		if is_targeting_mode:
			return
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo:
			match key_event.keycode:
				KEY_UP, KEY_W:
					get_viewport().set_input_as_handled()
					move_requested.emit(BoardModel.Direction.UP)
				KEY_DOWN, KEY_S:
					get_viewport().set_input_as_handled()
					move_requested.emit(BoardModel.Direction.DOWN)
				KEY_LEFT, KEY_A:
					get_viewport().set_input_as_handled()
					move_requested.emit(BoardModel.Direction.LEFT)
				KEY_RIGHT, KEY_D:
					get_viewport().set_input_as_handled()
					move_requested.emit(BoardModel.Direction.RIGHT)


func _reset_touch() -> void:
	_touch_active = false
	_touch_index = -1
	_swipe_consumed = false


func _is_point_inside_board(viewport_pos: Vector2) -> bool:
	var local_pos := get_global_transform_with_canvas().affine_inverse() * viewport_pos
	return Rect2(Vector2.ZERO, size).has_point(local_pos)


func _is_over_interactive_button(viewport_pos: Vector2) -> bool:
	var root_node := get_tree().current_scene
	if root_node == null:
		root_node = get_parent()
	return _find_button_at_point(root_node, viewport_pos)


func _find_button_at_point(node: Node, viewport_pos: Vector2) -> bool:
	if node is Control:
		var ctrl := node as Control
		if not ctrl.is_visible_in_tree():
			return false
		if ctrl is BaseButton:
			var btn := ctrl as BaseButton
			if not btn.disabled:
				var local_pos := btn.get_global_transform_with_canvas().affine_inverse() * viewport_pos
				if Rect2(Vector2.ZERO, btn.size).has_point(local_pos):
					return true
	for child in node.get_children():
		if _find_button_at_point(child, viewport_pos):
			return true
	return false


func _emit_swipe_direction(delta: Vector2) -> void:
	if absf(delta.x) >= absf(delta.y):
		move_requested.emit(BoardModel.Direction.RIGHT if delta.x > 0.0 else BoardModel.Direction.LEFT)
	else:
		move_requested.emit(BoardModel.Direction.DOWN if delta.y > 0.0 else BoardModel.Direction.UP)


func _build_empty_cells() -> void:
	for child in _cell_layer.get_children():
		child.queue_free()
	_cell_panels.clear()

	var empty_style := TileTheme.make_rounded_style(
		TileTheme.COLOR_EMPTY_CELL,
		18,
		2,
		TileTheme.COLOR_EMPTY_CELL_BORDER
	)
	for r in range(GRID_SIZE):
		var row_panels: Array = []
		for c in range(GRID_SIZE):
			var cell := Panel.new()
			cell.position = get_cell_position(c, r)
			cell.size = Vector2(CELL_SIZE, CELL_SIZE)
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_theme_stylebox_override("panel", empty_style)
			_cell_layer.add_child(cell)
			row_panels.append(cell)
		_cell_panels.append(row_panels)


func _build_line_selectors() -> void:
	for child in _line_selector_layer.get_children():
		child.queue_free()
	_row_delete_buttons.clear()
	_col_delete_buttons.clear()

	var normal_style := TileTheme.make_beveled_button_style(Color("#df7a3b"), Color("#fff4e6"), 32, 4)
	var hover_style := TileTheme.make_beveled_button_style(Color("#eb8c50"), Color("#ffffff"), 32, 4)
	var pressed_style := TileTheme.make_beveled_button_style(Color("#b85d24"), Color("#fff4e6"), 32, 2)

	var btn_size := Vector2(64, 64)
	for r in range(GRID_SIZE):
		var btn := _make_line_button("R%d" % (r + 1), btn_size, normal_style, hover_style, pressed_style)
		var cell_pos := get_cell_position(0, r)
		btn.position = Vector2(-24.0, cell_pos.y + (CELL_SIZE - btn_size.y) * 0.5)
		btn.pressed.connect(func() -> void: line_delete_clicked.emit(true, r))
		_line_selector_layer.add_child(btn)
		_row_delete_buttons.append(btn)

	for c in range(GRID_SIZE):
		var btn := _make_line_button("C%d" % (c + 1), btn_size, normal_style, hover_style, pressed_style)
		var cell_pos := get_cell_position(c, 0)
		btn.position = Vector2(cell_pos.x + (CELL_SIZE - btn_size.x) * 0.5, -24.0)
		btn.pressed.connect(func() -> void: line_delete_clicked.emit(false, c))
		_line_selector_layer.add_child(btn)
		_col_delete_buttons.append(btn)

	_line_selector_layer.visible = false


func _make_line_button(label_text: String, btn_size: Vector2, normal: StyleBox, hover: StyleBox, pressed: StyleBox) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.size = btn_size
	btn.custom_minimum_size = btn_size
	btn.add_theme_font_size_override("font_size", 24)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	return btn


func _create_tile_node(tile: BoardTile) -> TileView:
	var view := TILE_SCENE.instantiate() as TileView
	_tile_layer.add_child(view)
	view.setup(tile.id, tile.value, CELL_SIZE)
	view.position = get_cell_position(tile.col, tile.row)
	_tile_nodes[tile.id] = view
	return view


func _remove_tile_node(tile_id: int) -> void:
	var view := _tile_nodes.get(tile_id) as TileView
	if view != null:
		view.queue_free()
		_tile_nodes.erase(tile_id)


func _clear_all_tile_nodes() -> void:
	for view in _tile_nodes.values():
		if is_instance_valid(view):
			view.queue_free()
	_tile_nodes.clear()


func _cancel_animation() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null
	is_animating = false
