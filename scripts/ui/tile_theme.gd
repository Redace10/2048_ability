class_name TileTheme
extends RefCounted
## Midnight Arcade visual theme: deep slate surfaces, jewel-toned 3D beveled tiles,
## glowing high-tier accents, and distinct color-coded powerup buttons.

const COLOR_BG := Color("#0f172a")
const COLOR_BOARD_BG := Color("#1e293b")
const COLOR_BOARD_BORDER := Color("#334155")
const COLOR_EMPTY_CELL := Color("#0f172a")
const COLOR_EMPTY_CELL_BORDER := Color("#26354d")

const COLOR_TEXT_PRIMARY := Color("#f8fafc")
const COLOR_TEXT_MUTED := Color("#94a3b8")
const COLOR_TEXT_ACCENT := Color("#38bdf8")
const COLOR_TEXT_DARK := Color("#0f172a")
const COLOR_TEXT_LIGHT := Color("#f8fafc")

const COLOR_CARD_BG := Color("#1e293b")
const COLOR_CARD_BORDER := Color("#334155")
const COLOR_BEST_ACCENT := Color("#fbbf24")
const COLOR_DOCK_BG := Color("#162033")

const COLOR_BUTTON_BG := Color("#2563eb")
const COLOR_BUTTON_HOVER := Color("#3b82f6")
const COLOR_BUTTON_PRESSED := Color("#1d4ed8")

const TILE_COLORS := {
	2: Color("#334155"),
	4: Color("#1d4ed8"),
	8: Color("#0891b2"),
	16: Color("#059669"),
	32: Color("#65a30d"),
	64: Color("#d97706"),
	128: Color("#ea580c"),
	256: Color("#e11d48"),
	512: Color("#c026d3"),
	1024: Color("#7c3aed"),
	2048: Color("#facc15"),
}
const SUPER_TILE_COLOR := Color("#0b1120")
const SUPER_TILE_BORDER := Color("#38bdf8")


static func get_tile_bg_color(value: int) -> Color:
	if TILE_COLORS.has(value):
		return TILE_COLORS[value]
	return SUPER_TILE_COLOR


static func get_tile_text_color(value: int) -> Color:
	if value == 2048:
		return COLOR_TEXT_DARK
	return COLOR_TEXT_LIGHT


static func get_tile_font_size(value: int) -> int:
	if value < 100:
		return 84
	elif value < 1000:
		return 70
	elif value < 10000:
		return 56
	else:
		return 44


static func make_tile_style(value: int) -> StyleBoxFlat:
	var bg := get_tile_bg_color(value)
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(18)

	# Crisp 3D arcade keycap bevel: subtle top/side rim + deeper bottom edge.
	if value > 2048:
		style.set_border_width_all(4)
		style.border_width_bottom = 8
		style.border_color = SUPER_TILE_BORDER
		style.shadow_color = Color(0.219608, 0.741176, 0.972549, 0.45)
		style.shadow_size = 14
		style.shadow_offset = Vector2(0, 4)
	elif value == 2048:
		style.set_border_width_all(3)
		style.border_width_bottom = 8
		style.border_color = Color("#ca8a04")
		style.shadow_color = Color(0.980392, 0.8, 0.082353, 0.45)
		style.shadow_size = 16
		style.shadow_offset = Vector2(0, 4)
	else:
		style.border_width_left = 2
		style.border_width_top = 2
		style.border_width_right = 2
		style.border_width_bottom = 8
		style.border_color = bg.darkened(0.32)
		if value >= 128:
			style.shadow_color = Color(bg.r, bg.g, bg.b, 0.35)
			style.shadow_size = 10
			style.shadow_offset = Vector2(0, 3)
		else:
			style.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
			style.shadow_size = 5
			style.shadow_offset = Vector2(0, 3)

	return style


static func make_beveled_button_style(bg: Color, border_color: Color = Color.TRANSPARENT, radius: int = 16, bottom_bevel: int = 5) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.set_corner_radius_all(radius)
	var edge := border_color if border_color.a > 0.0 else bg.darkened(0.30)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = bottom_bevel
	style.border_color = edge
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.25)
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
