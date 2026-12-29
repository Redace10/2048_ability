class_name TileTheme
extends RefCounted
## Warm Sunset / Cozy Coral visual theme: airy sandy-linen canvas, deep espresso
## board frame, sunset coral-to-plum-to-gold 3D beveled tiles, and warm keycap buttons.

const COLOR_BG := Color("#fdf6ee")
const COLOR_BOARD_BG := Color("#3d2c2e")
const COLOR_BOARD_BORDER := Color("#594144")
const COLOR_EMPTY_CELL := Color("#523c3f")
const COLOR_EMPTY_CELL_BORDER := Color("#664c50")

const COLOR_TEXT_PRIMARY := Color("#3d2c2e")
const COLOR_TEXT_MUTED := Color("#7a5f61")
const COLOR_TEXT_ACCENT := Color("#e06d53")
const COLOR_TEXT_DARK := Color("#3d2c2e")
const COLOR_TEXT_LIGHT := Color("#fffaf5")

const COLOR_CARD_BG := Color("#f3e5d8")
const COLOR_CARD_BORDER := Color("#e2cdb9")
const COLOR_BEST_BG := Color("#faead1")
const COLOR_BEST_BORDER := Color("#e6b86a")
const COLOR_DOCK_BG := Color("#f3e5d8")

const COLOR_BUTTON_BG := Color("#e06d53")
const COLOR_BUTTON_HOVER := Color("#eb7f66")
const COLOR_BUTTON_PRESSED := Color("#c45840")

const TILE_COLORS := {
	2: Color("#fff4e6"),
	4: Color("#ffd8b8"),
	8: Color("#ffad76"),
	16: Color("#f27d63"),
	32: Color("#e05a5d"),
	64: Color("#c84361"),
	128: Color("#9b446c"),
	256: Color("#733d6e"),
	512: Color("#4f4478"),
	1024: Color("#2e6f7e"),
	2048: Color("#f5b82e"),
	4096: Color("#2f9e6f"),
	8192: Color("#1d6fa5"),
	16384: Color("#a8551f"),
	32768: Color("#1b4d3e"),
	65536: Color("#232d54"),
	131072: Color("#2c1e22"),
}
const SUPER_TILE_COLOR := Color("#2c1e22")
const SUPER_TILE_BORDER := Color("#f5b82e")


static func get_tile_bg_color(value: int) -> Color:
	if TILE_COLORS.has(value):
		return TILE_COLORS[value]
	if value > 131072:
		# Deterministic distinct dark jewel tone for any theoretical tile beyond 131072.
		var steps := int(round(log(float(value) / 131072.0) / log(2.0)))
		var hue := fposmod(0.08 + float(steps) * 0.27, 1.0)
		return Color.from_hsv(hue, 0.52, 0.26, 1.0)
	return SUPER_TILE_COLOR


static func get_tile_text_color(value: int) -> Color:
	if value <= 8 or value == 2048:
		return COLOR_TEXT_DARK
	if value >= 32768:
		return Color("#fde08d")
	return COLOR_TEXT_LIGHT


static func get_tile_font_size(value: int) -> int:
	if value < 100:
		return 84
	elif value < 1000:
		return 70
	elif value < 10000:
		return 56
	elif value < 100000:
		return 44
	else:
		return 38


static func make_tile_style(value: int) -> StyleBoxFlat:
	var bg := get_tile_bg_color(value)
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(18)

	if value >= 131072:
		style.set_border_width_all(4)
		style.border_width_bottom = 8
		style.border_color = SUPER_TILE_BORDER
		style.shadow_color = Color(0.960784, 0.721569, 0.180392, 0.45)
		style.shadow_size = 16
		style.shadow_offset = Vector2(0, 4)
	elif value > 2048:
		style.set_border_width_all(3)
		style.border_width_bottom = 8
		style.border_color = SUPER_TILE_BORDER if value >= 32768 else bg.darkened(0.28)
		style.shadow_color = Color(0.960784, 0.721569, 0.180392, 0.30 if value >= 32768 else 0.18)
		style.shadow_size = 12 if value >= 32768 else 8
		style.shadow_offset = Vector2(0, 4)
	elif value == 2048:
		style.set_border_width_all(3)
		style.border_width_bottom = 8
		style.border_color = Color("#c98c12")
		style.shadow_color = Color(0.960784, 0.721569, 0.180392, 0.45)
		style.shadow_size = 16
		style.shadow_offset = Vector2(0, 4)
	else:
		style.border_width_left = 2
		style.border_width_top = 2
		style.border_width_right = 2
		style.border_width_bottom = 8
		style.border_color = bg.darkened(0.20 if value <= 8 else 0.28)
		style.shadow_color = Color(0.16, 0.08, 0.09, 0.24)
		style.shadow_size = 6 if value >= 128 else 4
		style.shadow_offset = Vector2(0, 3)

	return style


static func make_beveled_button_style(bg: Color, border_color: Color = Color.TRANSPARENT, radius: int = 16, bottom_bevel: int = 5) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	var edge := border_color if border_color.a > 0.0 else bg.darkened(0.26)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = bottom_bevel
	style.border_color = edge
	style.shadow_color = Color(0.24, 0.17, 0.18, 0.16)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0, 2)
	return style


static func make_rounded_style(color: Color, radius: int = 16, border_width: int = 0, border_color: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	if border_width > 0:
		style.set_border_width_all(border_width)
		style.border_color = border_color
	return style
