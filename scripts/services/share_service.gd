class_name ShareService
extends RefCounted
## Renders a clean PNG share card (score + 4x4 grid + powerup icons with per-powerup
## and total usage counts) and opens the phone's standard native Share Sheet (Android
## Intent.ACTION_SEND via AndroidRuntime + JavaClassWrapper + MediaStore, or an
## installed Share plugin), with clipboard + PNG fallback on desktop.

const SHARE_ICON_PATH := "res://assets/icons/share.svg"
const SHARE_IMAGE_RES_PATH := "user://share_board.png"
const PLAY_STORE_URL := "https://play.google.com/store/apps/details?id=com.redace10.ability2048"
const SHARE_CAPTION := "Free to play on Google Play: " + PLAY_STORE_URL
const BOARD_SCENE: PackedScene = preload("res://scenes/board.tscn")

const SHARE_SHORT_NAMES := {
	PowerupTypes.Type.UNDO: "Undo",
	PowerupTypes.Type.SWAP_TILES: "Swap",
	PowerupTypes.Type.DELETE_VALUE: "Delete #",
	PowerupTypes.Type.DELETE_ROW_COL: "Row/Col",
	PowerupTypes.Type.MOVE_TILE: "Move",
	PowerupTypes.Type.DELETE_SQUARE_2X2: "2x2",
}


static func format_number(value: int) -> String:
	var negative := value < 0
	var digits := str(absi(value))
	var parts: PackedStringArray = []
	var idx := digits.length()
	while idx > 0:
		var start := maxi(0, idx - 3)
		parts.insert(0, digits.substr(start, idx - start))
		idx = start
	var formatted := ",".join(parts)
	return "-" + formatted if negative else formatted


static func build_powerup_usage_summary(powerup_manager: PowerupManager) -> String:
	var total := powerup_manager.get_total_used() if powerup_manager != null else 0
	var parts: PackedStringArray = []
	for p_type in PowerupTypes.ALL_TYPES:
		var label := String(SHARE_SHORT_NAMES.get(p_type, PowerupTypes.get_display_name(p_type)))
		var used := powerup_manager.get_used_count(p_type) if powerup_manager != null else 0
		parts.append("%s x%d" % [label, used])
	return "Powerups Used: %d (%s)" % [total, ", ".join(parts)]


static func build_share_text(_board: BoardModel, _is_game_over: bool, _powerup_manager: PowerupManager = null) -> String:
	return SHARE_CAPTION


## Renders an offscreen 1000x1310 PNG showing the game header, Score/Best cards,
## live 4x4 board grid, and bottom Powerups Used strip with each powerup icon,
## individual usage count, and total count.
## Returns {"path": String, "png_bytes": PackedByteArray}.
static func capture_share_card(board: BoardModel, is_game_over: bool, host_node: Node, powerup_manager: PowerupManager = null, save_path: String = SHARE_IMAGE_RES_PATH) -> Dictionary:
	var empty_result := {"path": "", "png_bytes": PackedByteArray()}
	if host_node == null or not host_node.is_inside_tree():
		return empty_result
	if DisplayServer.get_name() == "headless":
		return empty_result

	var viewport := SubViewport.new()
	viewport.size = Vector2i(1000, 1310)
	viewport.transparent_bg = false
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.gui_disable_input = true

	var card := _build_share_card_ui(board, is_game_over, powerup_manager)
	viewport.add_child(card)
	host_node.add_child(viewport)

	var board_view := card.get_node("Margin/VBox/BoardView") as BoardView
	if board_view != null:
		board_view.input_enabled = false
		board_view.sync_from_model(board, false)

	await host_node.get_tree().process_frame
	await RenderingServer.frame_post_draw

	var saved_path := ""
	var png_bytes := PackedByteArray()
	var tex := viewport.get_texture()
	if tex != null:
		var img := tex.get_image()
		if img != null and not img.is_empty():
			png_bytes = img.save_png_to_buffer()
			if img.save_png(save_path) == OK:
				saved_path = save_path

	viewport.queue_free()
	return {"path": saved_path, "png_bytes": png_bytes}


static func share_run_with_image(board: BoardModel, is_game_over: bool, host_node: Node, powerup_manager: PowerupManager = null) -> Dictionary:
	var capture := await capture_share_card(board, is_game_over, host_node, powerup_manager)
	return share_run(
		board,
		is_game_over,
		powerup_manager,
		String(capture.get("path", "")),
		host_node,
		capture.get("png_bytes", PackedByteArray()) as PackedByteArray
	)


static func share_run(
	board: BoardModel,
	is_game_over: bool,
	powerup_manager: PowerupManager = null,
	image_res_path: String = "",
	host_node: Node = null,
	png_bytes: PackedByteArray = PackedByteArray()
) -> Dictionary:
	var text := build_share_text(board, is_game_over, powerup_manager)
	var title := "2048 Ability"
	var subject := "My 2048 Ability Score"
	var abs_image_path := ProjectSettings.globalize_path(image_res_path) if not image_res_path.is_empty() else ""

	# 1) Optional Share node from cengiz-pz's Godot Share Plugin if present.
	if host_node != null and host_node.has_node("Share"):
		var share_node := host_node.get_node("Share")
		if not abs_image_path.is_empty() and share_node.has_method("share_image"):
			share_node.call("share_image", abs_image_path, title, subject, text)
			return {"shared": true, "method": "native_sheet", "has_image": true, "text": text, "image_path": image_res_path}
		elif share_node.has_method("share_text"):
			share_node.call("share_text", title, subject, text)
			return {"shared": true, "method": "native_sheet", "has_image": false, "text": text, "image_path": image_res_path}

	# 2) Direct SharePlugin native singleton (Android / iOS plugin if enabled).
	if Engine.has_singleton("SharePlugin"):
		var plugin := Engine.get_singleton("SharePlugin")
		if plugin != null and plugin.has_method("share"):
			var payload := {
				"title": title,
				"subject": subject,
				"content": text,
				"text": text,
				"mime_type": "image/png" if not abs_image_path.is_empty() else "text/plain",
			}
			if not abs_image_path.is_empty():
				payload["file_path"] = abs_image_path
				payload["file"] = abs_image_path
			plugin.call("share", payload)
			return {"shared": true, "method": "native_sheet", "has_image": not abs_image_path.is_empty(), "text": text, "image_path": image_res_path}

	# 3) Legacy GodotShare Android singleton if enabled.
	if Engine.has_singleton("GodotShare"):
		var legacy := Engine.get_singleton("GodotShare")
		if legacy != null:
			if not abs_image_path.is_empty() and legacy.has_method("sharePic"):
				legacy.call("sharePic", abs_image_path, title, subject, text)
				return {"shared": true, "method": "native_sheet", "has_image": true, "text": text, "image_path": image_res_path}
			elif legacy.has_method("shareText"):
				legacy.call("shareText", title, subject, text)
				return {"shared": true, "method": "native_sheet", "has_image": false, "text": text, "image_path": image_res_path}

	# 4) Built-in native Android Share Sheet (Intent.ACTION_SEND + MediaStore content:// URI)
	#    using Godot 4's AndroidRuntime + JavaClassWrapper — requires NO external plugin!
	if OS.get_name() == "Android":
		var native_res := _share_via_android_intent(title, subject, text, png_bytes)
		if bool(native_res.get("shared", false)):
			return {
				"shared": true,
				"method": "native_sheet",
				"has_image": bool(native_res.get("has_image", false)),
				"text": text,
				"image_path": image_res_path,
			}

	# 5) Desktop fallback: copy text to clipboard (and keep saved PNG image).
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(text)

	return {
		"shared": true,
		"method": "clipboard",
		"has_image": not image_res_path.is_empty(),
		"text": text,
		"image_path": image_res_path,
	}


static func _share_via_android_intent(title: String, subject: String, text: String, png_bytes: PackedByteArray) -> Dictionary:
	if not Engine.has_singleton("AndroidRuntime"):
		return {"shared": false, "has_image": false}

	var android_runtime := Engine.get_singleton("AndroidRuntime")
	if android_runtime == null:
		return {"shared": false, "has_image": false}

	var activity: Variant = android_runtime.getActivity()
	if activity == null:
		return {"shared": false, "has_image": false}

	var Intent: Variant = JavaClassWrapper.wrap("android.content.Intent")
	if Intent == null:
		return {"shared": false, "has_image": false}

	var image_uri: Variant = null
	if not png_bytes.is_empty():
		image_uri = _insert_png_into_android_mediastore(activity, png_bytes)

	var share_intent: Variant = Intent.Intent()
	share_intent.setAction(Intent.ACTION_SEND)
	share_intent.putExtra(Intent.EXTRA_SUBJECT, subject)
	share_intent.putExtra(Intent.EXTRA_TEXT, text)

	if image_uri != null:
		share_intent.setType("image/png")
		share_intent.putExtra(Intent.EXTRA_STREAM, image_uri)
		share_intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
		var ClipData: Variant = JavaClassWrapper.wrap("android.content.ClipData")
		if ClipData != null:
			share_intent.setClipData(ClipData.newRawUri(title, image_uri))
	else:
		share_intent.setType("text/plain")

	var chooser: Variant = Intent.createChooser(share_intent, "Share " + title)
	if image_uri != null:
		chooser.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
	activity.startActivity(chooser)
	return {"shared": true, "has_image": image_uri != null}


static func _insert_png_into_android_mediastore(activity: Variant, png_bytes: PackedByteArray) -> Variant:
	var BuildVersion: Variant = JavaClassWrapper.wrap("android.os.Build$VERSION")
	if BuildVersion == null or int(BuildVersion.SDK_INT) < 29:
		return null

	var ContentValues: Variant = JavaClassWrapper.wrap("android.content.ContentValues")
	var Uri: Variant = JavaClassWrapper.wrap("android.net.Uri")
	if ContentValues == null or Uri == null:
		return null

	var MediaStoreImages: Variant = JavaClassWrapper.wrap("android.provider.MediaStore$Images$Media")
	var collection_uri: Variant = null
	if MediaStoreImages != null:
		collection_uri = MediaStoreImages.EXTERNAL_CONTENT_URI
	if collection_uri == null:
		collection_uri = Uri.parse("content://media/external/images/media")
	if collection_uri == null:
		return null

	var values: Variant = ContentValues.ContentValues()
	values.put("_display_name", "2048_ability_%d.png" % Time.get_unix_time_from_system())
	values.put("mime_type", "image/png")
	values.put("relative_path", "Pictures/2048Ability")

	var resolver: Variant = activity.getContentResolver()
	if resolver == null:
		return null

	var image_uri: Variant = resolver.insert(collection_uri, values)
	if image_uri == null:
		return null

	var stream: Variant = resolver.openOutputStream(image_uri)
	if stream == null:
		return null

	stream.write(png_bytes)
	stream.flush()
	stream.close()
	return image_uri


static func load_share_icon() -> Texture2D:
	return PowerupTypes.load_svg_texture(SHARE_ICON_PATH, 2.0)


static func _build_share_card_ui(board: BoardModel, is_game_over: bool, powerup_manager: PowerupManager = null) -> Control:
	var root := Control.new()
	root.size = Vector2(1000, 1310)

	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = TileTheme.COLOR_BG
	root.add_child(bg)

	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 40)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_right", 40)
	margin.add_theme_constant_override("margin_bottom", 34)
	root.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.name = "VBox"
	vbox.add_theme_constant_override("separation", 22)
	margin.add_child(vbox)

	# Header: Title + Score / Best cards
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 20)
	vbox.add_child(top_row)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 2)
	top_row.add_child(title_box)

	var title_lbl := Label.new()
	title_lbl.text = "2048"
	title_lbl.add_theme_font_size_override("font_size", 82)
	title_lbl.add_theme_color_override("font_color", TileTheme.COLOR_TEXT_PRIMARY)
	title_box.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "GAME OVER" if is_game_over else "ABILITY EDITION"
	sub_lbl.add_theme_font_size_override("font_size", 24)
	sub_lbl.add_theme_color_override("font_color", Color("#d94e5a") if is_game_over else TileTheme.COLOR_TEXT_ACCENT)
	title_box.add_child(sub_lbl)

	var score_group := HBoxContainer.new()
	score_group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	score_group.add_theme_constant_override("separation", 16)
	top_row.add_child(score_group)

	score_group.add_child(_make_stat_card("SCORE", str(board.score), TileTheme.COLOR_CARD_BG, TileTheme.COLOR_CARD_BORDER, Color("#8a6c6e"), TileTheme.COLOR_TEXT_PRIMARY))
	score_group.add_child(_make_stat_card("BEST", str(board.best_score), TileTheme.COLOR_BEST_BG, TileTheme.COLOR_BEST_BORDER, Color("#b37424"), Color("#7a4a0c")))

	# 4x4 Board grid
	var board_view := BOARD_SCENE.instantiate() as BoardView
	board_view.name = "BoardView"
	board_view.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(board_view)

	# Bottom strip: Powerups Used (icons + per-powerup count + total count)
	vbox.add_child(_make_powerup_usage_strip(powerup_manager))

	return root


static func _make_powerup_usage_strip(powerup_manager: PowerupManager) -> PanelContainer:
	var total_used := powerup_manager.get_total_used() if powerup_manager != null else 0

	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override(
		"panel",
		TileTheme.make_rounded_style(TileTheme.COLOR_DOCK_BG, 20, 2, TileTheme.COLOR_CARD_BORDER)
	)

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 18)
	m.add_theme_constant_override("margin_right", 18)
	m.add_theme_constant_override("margin_top", 14)
	m.add_theme_constant_override("margin_bottom", 14)
	strip.add_child(m)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	m.add_child(vb)

	# Header row with "POWERUPS USED" and "TOTAL: N" pill
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vb.add_child(header)

	var title := Label.new()
	title.text = "POWERUPS USED"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", TileTheme.COLOR_TEXT_MUTED)
	header.add_child(title)

	var total_pill := PanelContainer.new()
	total_pill.add_theme_stylebox_override(
		"panel",
		TileTheme.make_rounded_style(Color("#3d2c2e"), 12)
	)
	var pill_margin := MarginContainer.new()
	pill_margin.add_theme_constant_override("margin_left", 14)
	pill_margin.add_theme_constant_override("margin_right", 14)
	pill_margin.add_theme_constant_override("margin_top", 4)
	pill_margin.add_theme_constant_override("margin_bottom", 4)
	total_pill.add_child(pill_margin)

	var total_lbl := Label.new()
	total_lbl.text = "TOTAL: %d" % total_used
	total_lbl.add_theme_font_size_override("font_size", 20)
	total_lbl.add_theme_color_override("font_color", Color("#fffaf5"))
	pill_margin.add_child(total_lbl)
	header.add_child(total_pill)

	# Row of all 6 powerup icons + their individual usage counts
	var icon_row := HBoxContainer.new()
	icon_row.add_theme_constant_override("separation", 10)
	vb.add_child(icon_row)

	var warm_white := Color("#fffaf5")
	for p_type in PowerupTypes.ALL_TYPES:
		var used := powerup_manager.get_used_count(p_type) if powerup_manager != null else 0
		var accent := PowerupTypes.get_accent_color(p_type)
		var pill_bg := Color(
			lerpf(warm_white.r, accent.r, 0.14),
			lerpf(warm_white.g, accent.g, 0.14),
			lerpf(warm_white.b, accent.b, 0.14),
			1.0
		) if used > 0 else Color("#faefe4")
		var pill_border := accent if used > 0 else TileTheme.COLOR_CARD_BORDER

		var item := PanelContainer.new()
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.custom_minimum_size = Vector2(0, 58)
		item.add_theme_stylebox_override("panel", TileTheme.make_rounded_style(pill_bg, 14, 2, pill_border))
		icon_row.add_child(item)

		var item_margin := MarginContainer.new()
		item_margin.add_theme_constant_override("margin_left", 10)
		item_margin.add_theme_constant_override("margin_right", 10)
		item.add_child(item_margin)

		var hb := HBoxContainer.new()
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_theme_constant_override("separation", 8)
		item_margin.add_child(hb)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(30, 30)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = PowerupTypes.load_icon(p_type)
		icon.modulate = accent.darkened(0.10) if used > 0 else Color(0.478431, 0.372549, 0.380392, 0.50)
		hb.add_child(icon)

		var cnt := Label.new()
		cnt.text = "x%d" % used
		cnt.add_theme_font_size_override("font_size", 24)
		cnt.add_theme_color_override(
			"font_color",
			TileTheme.COLOR_TEXT_DARK if used > 0 else Color(0.478431, 0.372549, 0.380392, 0.65)
		)
		hb.add_child(cnt)

	return strip


static func _make_stat_card(caption: String, value_str: String, bg: Color, border: Color, caption_col: Color, value_col: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(210, 120)
	panel.add_theme_stylebox_override("panel", TileTheme.make_rounded_style(bg, 16, 2, border))

	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", 16)
	m.add_theme_constant_override("margin_right", 16)
	m.add_theme_constant_override("margin_top", 10)
	m.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(m)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	m.add_child(vb)

	var cap := Label.new()
	cap.text = caption
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_font_size_override("font_size", 22)
	cap.add_theme_color_override("font_color", caption_col)
	vb.add_child(cap)

	var val := Label.new()
	val.text = value_str
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var fsize := 46 if value_str.length() <= 6 else (38 if value_str.length() == 7 else 30)
	val.add_theme_font_size_override("font_size", fsize)
	val.add_theme_color_override("font_color", value_col)
	vb.add_child(val)

	return panel
