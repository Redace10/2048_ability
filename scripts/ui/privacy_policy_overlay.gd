class_name PrivacyPolicyOverlay
extends Control
## Scrollable in-app Privacy Policy modal matching the Warm Sunset theme.
## Always accessible offline, with an optional "Open Web Version" button once
## a hosted privacy policy URL is configured.

signal closed

# Replace with your hosted HTTPS URL (e.g. GitHub Pages docs/privacy-policy.html)
# before publishing on Google Play.
const PRIVACY_POLICY_URL := ""

const POLICY_TEXT := """Effective Date: December 29, 2026
App: 2048 Ability

1. LOCAL GAME DATA
We do not require accounts or collect personal information directly. Your board, score, best score, undo history, and power-up counts are stored locally on your device so you can resume your game. Clearing app data or uninstalling removes all local saves.

2. ADVERTISING (GOOGLE ADMOB)
When connected to Wi-Fi, 2048 Ability may display banner ads and optional rewarded ads via Google AdMob. Google and its ad partners may collect Advertising IDs, IP address, approximate location, and ad performance/diagnostics to serve and measure ads in accordance with Google's Privacy Policy (policies.google.com/privacy).

You can reset or delete your Advertising ID and manage ad personalization anytime in Android Settings -> Google -> Ads.

3. NETWORK STATE & SHARING
- Network State: Checked on-device only to limit ads to Wi-Fi connections.
- Share Button: Renders your board & score image locally and passes it to the Android system Share Sheet for the app you choose.

4. CHILDREN'S PRIVACY
This app is not directed to children under 13 (or the applicable digital consent age in your region), and we do not knowingly collect personal information from children.

5. CONTACT
For privacy questions, please reach out via the developer contact email listed on the Google Play Store page."""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()


func open_panel() -> void:
	visible = true


func close_panel() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _build_ui() -> void:
	var backdrop := Button.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.flat = true
	backdrop.focus_mode = Control.FOCUS_NONE
	var backdrop_style := StyleBoxFlat.new()
	backdrop_style.bg_color = Color(0.18, 0.12, 0.13, 0.60)
	backdrop.add_theme_stylebox_override("normal", backdrop_style)
	backdrop.add_theme_stylebox_override("hover", backdrop_style)
	backdrop.add_theme_stylebox_override("pressed", backdrop_style)
	backdrop.pressed.connect(close_panel)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(880, 1080)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override(
		"panel",
		TileTheme.make_rounded_style(TileTheme.COLOR_BG, 24, 4, TileTheme.COLOR_BOARD_BORDER)
	)
	center.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	var title := Label.new()
	title.text = "Privacy Policy"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 42)
	title.add_theme_color_override("font_color", TileTheme.COLOR_TEXT_PRIMARY)
	header.add_child(title)

	var close_btn := _make_button("Close", Color("#7a5f61"), Color("#594144"), 130, 56)
	close_btn.name = "ClosePrivacyButton"
	close_btn.pressed.connect(close_panel)
	header.add_child(close_btn)

	# Scrollable body
	var body_panel := PanelContainer.new()
	body_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_panel.add_theme_stylebox_override(
		"panel",
		TileTheme.make_rounded_style(Color("#fffaf5"), 16, 2, TileTheme.COLOR_CARD_BORDER)
	)
	vbox.add_child(body_panel)

	var body_margin := MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 20)
	body_margin.add_theme_constant_override("margin_top", 18)
	body_margin.add_theme_constant_override("margin_right", 20)
	body_margin.add_theme_constant_override("margin_bottom", 18)
	body_panel.add_child(body_margin)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_margin.add_child(scroll)

	var body_lbl := Label.new()
	body_lbl.name = "PolicyBodyLabel"
	body_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.text = POLICY_TEXT
	body_lbl.add_theme_font_size_override("font_size", 24)
	body_lbl.add_theme_color_override("font_color", TileTheme.COLOR_TEXT_DARK)
	scroll.add_child(body_lbl)

	# Footer action row
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 16)
	vbox.add_child(footer)

	if not PRIVACY_POLICY_URL.is_empty():
		var web_btn := _make_button("Open Web Policy", Color("#2e86ab"), Color("#1f5e78"), 280, 64)
		web_btn.pressed.connect(func() -> void: OS.shell_open(PRIVACY_POLICY_URL))
		footer.add_child(web_btn)

	var ok_btn := _make_button("Got It", TileTheme.COLOR_BUTTON_BG, Color("#b34a34"), 240, 64)
	ok_btn.name = "AcceptPrivacyButton"
	ok_btn.pressed.connect(close_panel)
	footer.add_child(ok_btn)


func _make_button(label_text: String, bg: Color, border: Color, min_w: int, min_h: int) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(min_w, min_h)
	btn.add_theme_font_size_override("font_size", 26)
	btn.add_theme_color_override("font_color", Color("#fffaf5"))
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_stylebox_override("normal", TileTheme.make_beveled_button_style(bg, border, 14, 5))
	btn.add_theme_stylebox_override("hover", TileTheme.make_beveled_button_style(bg.lightened(0.08), border, 14, 5))
	btn.add_theme_stylebox_override("pressed", TileTheme.make_beveled_button_style(bg.darkened(0.14), border.darkened(0.15), 14, 2))
	btn.add_theme_stylebox_override("focus", TileTheme.make_beveled_button_style(bg.lightened(0.08), border, 14, 5))
	return btn
