class_name BoardView
extends Control
## Renders the 4x4 2048 board, animates MoveResult transitions, and emits
## directional swipe/keyboard move requests and cell taps.

signal move_requested(direction: BoardModel.Direction)
signal cell_clicked(row: int, col: int)
signal animation_finished

const TILE_SCENE: PackedScene = preload("res://scenes/tile.tscn")

const GRID_SIZE := BoardModel.GRID_SIZE
const BOARD_SIZE := 920.0
const PADDING := 20.0
const GAP := 20.0
const CELL_SIZE := (BOARD_SIZE - PADDING * 2.0 - GAP * (GRID_SIZE - 1)) / float(GRID_SIZE)
const SLIDE_DURATION := 0.11
const SWIPE_THRESHOLD := 48.0

var input_enabled: bool = true
var is_animating: bool = false

@onready var _board_panel: Panel = $BoardPanel
@onready var _cell_layer: Control = $CellBackgroundLayer
@onready var _tile_layer: Control = $TileLayer

var _tile_nodes: Dictionary = {} # int (tile_id) -> TileView
var _cell_panels: Array = [] # 4x4 array of Panel nodes
var _slide_tween: Tween = null

var _touch_active: bool = false
var _touch_index: int = -1
var _touch_start_pos: Vector2 = Vector2.ZERO
var _swipe_consumed: bool = false


func _ready() -> void:
	custom_minimum_size = Vector2(BOARD_SIZE, BOARD_SIZE)
	_board_panel.add_theme_stylebox_override(
		"panel",
		TileTheme.make_rounded_style(TileTheme.COLOR_BOARD_BG, 20)
	)
	_build_empty_cells()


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
		_slide_tween = create_tween()
		_slide_tween.set_parallel(true)
		for move_info in result.movements:
			var tile_id: int = move_info["tile_id"]
			var target: Vector2i = move_info["to"]
			var tile_view := _tile_nodes.get(tile_id) as TileView
			if tile_view != null:
				_slide_tween.tween_property(
					tile_view,
					"position",
					get_cell_position(target.x, target.y),
					SLIDE_DURATION
				).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		await _slide_tween.finished

	# Apply merges after sliding finishes.
	for merge_info in result.merges:
		var consumed_ids: Array = merge_info["consumed_ids"]
		for cid in consumed_ids:
			_remove_tile_node(int(cid))
		var result_tile := merge_info["result_tile"] as BoardTile
		if result_tile != null:
			var merged_view := _create_tile_node(result_tile)
			merged_view.play_merge_animation()

	# Spawn new tile.
	if result.spawned_tile != null:
		var spawned_view := _create_tile_node(result.spawned_tile)
		spawned_view.play_spawn_animation()

	_slide_tween = null
	is_animating = false
	animation_finished.emit()


func get_tile_view(tile_id: int) -> TileView:
	return _tile_nodes.get(tile_id) as TileView


func get_tile_node_count() -> int:
	return _tile_nodes.size()


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return

	if event is InputEventKey:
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
		return

	# Uses ScreenTouch/ScreenDrag for both mobile touch and mouse (via emulate_touch_from_mouse).
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if not _touch_active:
				_touch_active = true
				_touch_index = touch.index
				_touch_start_pos = touch.position
				_swipe_consumed = false
		elif _touch_active and touch.index == _touch_index:
			if not _swipe_consumed:
				var delta := touch.position - _touch_start_pos
				if delta.length() >= SWIPE_THRESHOLD:
					_emit_swipe_direction(delta)
				else:
					var local_pos := get_global_transform_with_canvas().affine_inverse() * touch.position
					var cell := get_cell_from_local_pos(local_pos)
					if cell.x >= 0 and cell.y >= 0:
						cell_clicked.emit(cell.y, cell.x)
			_touch_active = false
			_touch_index = -1
			_swipe_consumed = false
		return

	if event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if _touch_active and drag.index == _touch_index and not _swipe_consumed:
			var delta := drag.position - _touch_start_pos
			if delta.length() >= SWIPE_THRESHOLD:
				_swipe_consumed = true
				_emit_swipe_direction(delta)


func _emit_swipe_direction(delta: Vector2) -> void:
	if absf(delta.x) >= absf(delta.y):
		move_requested.emit(BoardModel.Direction.RIGHT if delta.x > 0.0 else BoardModel.Direction.LEFT)
	else:
		move_requested.emit(BoardModel.Direction.DOWN if delta.y > 0.0 else BoardModel.Direction.UP)


func _build_empty_cells() -> void:
	for child in _cell_layer.get_children():
		child.queue_free()
	_cell_panels.clear()

	var empty_style := TileTheme.make_rounded_style(TileTheme.COLOR_EMPTY_CELL, 14)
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
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	_slide_tween = null
	is_animating = false
