class_name TileTheme
extends RefCounted
## Visual color palette, font sizing, and StyleBox helpers for 2048 tiles and board UI.

const COLOR_BG := Color("#faf8ef")
const COLOR_BOARD_BG := Color("#bbada0")
const COLOR_EMPTY_CELL := Color("#cdc1b4")
const COLOR_TEXT_DARK := Color("#776e65")
const COLOR_TEXT_LIGHT := Color("#f9f6f2")
const COLOR_CARD_BG := Color("#bbada0")
const COLOR_BUTTON_BG := Color("#8f7a66")
const COLOR_BUTTON_HOVER := Color("#9f8b77")
const COLOR_BUTTON_PRESSED := Color("#7c6855")

const TILE_COLORS := {
	2: Color("#eee4da"),
	4: Color("#ede0c8"),
	8: Color("#f2b179"),
	16: Color("#f59563"),
	32: Color("#f67c5f"),
	64: Color("#f65e3b"),
	128: Color("#edcf72"),
	256: Color("#edcc61"),
	512: Color("#edc850"),
	1024: Color("#edc53f"),
	2048: Color("#edc22e"),
}
const SUPER_TILE_COLOR := Color("#3c3a32")


static func get_tile_bg_color(value: int) -> Color:
	if TILE_COLORS.has(value):
		return TILE_COLORS[value]
	return SUPER_TILE_COLOR


static func get_tile_text_color(value: int) -> Color:
	return COLOR_TEXT_DARK if value <= 4 else COLOR_TEXT_LIGHT


static func get_tile_font_size(value: int) -> int:
	if value < 100:
		return 84
	elif value < 1000:
		return 72
	elif value < 10000:
		return 56
	else:
		return 44


static func make_rounded_style(color: Color, radius: int = 16, border_width: int = 0, border_color: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_right = radius
	style.corner_radius_bottom_left = radius
	if border_width > 0:
		style.set_border_width_all(border_width)
		style.border_color = border_color
	return style
