class_name TileView
extends Control
## Visual representation of a single 2048 tile with spawn, merge, and highlight animations.

var tile_id: int = 0
var value: int = 2

@onready var _background: Panel = $Background
@onready var _value_label: Label = $ValueLabel
@onready var _highlight: Panel = $HighlightOverlay

var _active_tween: Tween = null


func setup(p_tile_id: int, p_value: int, cell_size: float) -> void:
	tile_id = p_tile_id
	size = Vector2(cell_size, cell_size)
	custom_minimum_size = size
	pivot_offset = size * 0.5
	set_value(p_value)
	set_highlighted(false)


func set_value(p_value: int) -> void:
	value = p_value
	if not is_node_ready():
		return

	_value_label.text = str(value)
	_value_label.add_theme_color_override("font_color", TileTheme.get_tile_text_color(value))
	_value_label.add_theme_font_size_override("font_size", TileTheme.get_tile_font_size(value))
	_background.add_theme_stylebox_override(
		"panel",
		TileTheme.make_rounded_style(TileTheme.get_tile_bg_color(value), 14)
	)


func _ready() -> void:
	set_value(value)
	if _highlight != null:
		_highlight.visible = false


func play_spawn_animation() -> void:
	_kill_tween()
	pivot_offset = size * 0.5
	scale = Vector2(0.15, 0.15)
	modulate.a = 0.0
	_active_tween = create_tween()
	_active_tween.set_parallel(true)
	_active_tween.tween_property(self, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(self, "modulate:a", 1.0, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func play_merge_animation() -> void:
	_kill_tween()
	pivot_offset = size * 0.5
	scale = Vector2.ONE
	_active_tween = create_tween()
	_active_tween.tween_property(self, "scale", Vector2(1.16, 1.16), 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(self, "scale", Vector2.ONE, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_highlighted(active: bool, border_color: Color = Color("#2ecc71")) -> void:
	if _highlight == null:
		return
	_highlight.visible = active
	if active:
		var fill := Color(border_color.r, border_color.g, border_color.b, 0.18)
		_highlight.add_theme_stylebox_override(
			"panel",
			TileTheme.make_rounded_style(fill, 14, 6, border_color)
		)


func _kill_tween() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null
