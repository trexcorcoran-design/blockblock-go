extends Screen

## Main menu: logo, mode entry points and the supporting screens.
##
## All product naming comes from scripts/core/branding.gd, so the wordmark and
## footer stay consistent with the window title, exports and credits.

const MODE_SCENE := "res://scenes/game.tscn"


func _ready() -> void:
	super()
	_header_row.visible = false
	Updater.state_changed.connect(_refresh_update)
	_refresh_update()


func _build_content() -> void:
	var center := VBoxContainer.new()
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 8)
	content.add_child(center)

	# --------------------------------------------------------- logo mark
	var mark := LogoMark.new()
	mark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(mark)

	# ----------------------------------------------------------- wordmark
	var wordmark := HBoxContainer.new()
	wordmark.add_theme_constant_override("separation", 0)
	wordmark.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(wordmark)

	var head := Ui.title("BLOCK", 56, Ui.ACCENT)
	head.add_theme_color_override("font_shadow_color", Color(0.22, 0.74, 0.97, 0.32))
	head.add_theme_constant_override("shadow_offset_x", 0)
	head.add_theme_constant_override("shadow_offset_y", 5)
	wordmark.add_child(head)

	var mid := Ui.title("BLOCK", 56, Ui.TEXT)
	mid.add_theme_color_override("font_shadow_color", Color(0.22, 0.74, 0.97, 0.22))
	mid.add_theme_constant_override("shadow_offset_x", 0)
	mid.add_theme_constant_override("shadow_offset_y", 5)
	wordmark.add_child(mid)

	var tail := Ui.title("GO", 56, Ui.GOLD)
	tail.add_theme_color_override("font_shadow_color", Color(0.98, 0.75, 0.14, 0.32))
	tail.add_theme_constant_override("shadow_offset_x", 0)
	tail.add_theme_constant_override("shadow_offset_y", 5)
	wordmark.add_child(tail)

	var subtitle := Ui.title(Branding.SUBTITLE, 22, Ui.GOLD)
	subtitle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(subtitle)

	var underline := ColorRect.new()
	underline.color = Ui.ACCENT
	underline.custom_minimum_size = Vector2(320, 3)
	underline.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(underline)

	center.add_child(Ui.spacer(6))
	var tagline := Ui.label(Branding.TAGLINE, 13, Color(Ui.MUTED, 0.85))
	tagline.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(tagline)

	center.add_child(Ui.spacer(16))

	# ----------------------------------------------------------- buttons
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(buttons)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	top_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	buttons.add_child(top_row)

	var champions_btn := Ui.button("CHAMPIONS EDITION", 26, true, 380)
	champions_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	champions_btn.pressed.connect(_start.bind("champions"))
	top_row.add_child(champions_btn)

	var multiplayer := Ui.button("MULTIPLAYER", 24, false, 280)
	multiplayer.custom_minimum_size = Vector2(280, 52)
	multiplayer.add_theme_color_override("font_color", Ui.GOLD)
	multiplayer.add_theme_color_override("font_hover_color", Ui.GOLD)
	multiplayer.add_theme_color_override("font_pressed_color", Ui.GOLD)
	multiplayer.add_theme_color_override("font_focus_color", Ui.GOLD)
	multiplayer.add_theme_stylebox_override("normal", Ui.style(Color("2a2410"), 10, Color(Ui.GOLD, 0.6), 1, 12))
	multiplayer.add_theme_stylebox_override("hover", Ui.style(Color("3a2f12"), 10, Ui.GOLD, 1, 12))
	multiplayer.add_theme_stylebox_override("pressed", Ui.style(Color("1c1808"), 10, Ui.GOLD, 1, 12))
	multiplayer.add_theme_stylebox_override("focus", Ui.style(Color("2a2410"), 10, Color(1, 1, 1, 0.85), 2, 12))
	multiplayer.pressed.connect(_scene.bind("res://scenes/multiplayer.tscn"))
	top_row.add_child(multiplayer)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	mode_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(mode_row)

	var classic := Ui.button("CLASSIC EDITION", 20, false, 240)
	classic.custom_minimum_size = Vector2(240, 52)
	classic.pressed.connect(_start.bind("classic"))
	mode_row.add_child(classic)

	var powerup := Ui.button("POWER-UP EDITION", 20, false, 240)
	powerup.custom_minimum_size = Vector2(240, 52)
	powerup.add_theme_color_override("font_color", Ui.ORANGE)
	powerup.add_theme_color_override("font_hover_color", Ui.ORANGE)
	powerup.pressed.connect(_start.bind("powerup"))
	mode_row.add_child(powerup)

	var impossible := Ui.button("IMPOSSIBLE EDITION", 20, false, 240)
	impossible.custom_minimum_size = Vector2(240, 52)
	impossible.add_theme_color_override("font_color", Ui.BAD)
	impossible.add_theme_color_override("font_hover_color", Ui.BAD)
	impossible.pressed.connect(_start.bind("impossible"))
	mode_row.add_child(impossible)

	var hint := Ui.label(
		"Power-Up: 100-line goal, a new power-up every line clear · Impossible: 50 lines, rising garbage · "
		+ "Multiplayer: 2–4 players, no garbage attacks", 12, Ui.MUTED)
	hint.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(980, 0)
	center.add_child(hint)

	center.add_child(Ui.spacer(10))

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(row)

	var leaderboards := Ui.button("LEADERBOARDS", 18, false, 200)
	leaderboards.custom_minimum_size = Vector2(200, 46)
	leaderboards.pressed.connect(_scene.bind("res://scenes/leaderboards.tscn"))
	row.add_child(leaderboards)

	var profile := Ui.button("PROFILE", 18, false, 200)
	profile.custom_minimum_size = Vector2(200, 46)
	profile.pressed.connect(_scene.bind("res://scenes/profile.tscn"))
	row.add_child(profile)

	var statistics := Ui.button("STATISTICS", 18, false, 200)
	statistics.custom_minimum_size = Vector2(200, 46)
	statistics.pressed.connect(_scene.bind("res://scenes/statistics.tscn"))
	row.add_child(statistics)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	row2.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(row2)

	var settings := Ui.button("SETTINGS", 18, false, 200)
	settings.custom_minimum_size = Vector2(200, 46)
	settings.pressed.connect(_scene.bind("res://scenes/settings.tscn"))
	row2.add_child(settings)

	var credits := Ui.button("CREDITS", 18, false, 200)
	credits.custom_minimum_size = Vector2(200, 46)
	credits.pressed.connect(_scene.bind("res://scenes/credits.tscn"))
	row2.add_child(credits)

	# ------------------------------------------------------- footer strip
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(footer)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	_update_note = Ui.label("", 12, Ui.MUTED)
	_update_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(_update_note)

	var check_updates := Ui.button("CHECK FOR UPDATES", 12, false, 190)
	check_updates.custom_minimum_size = Vector2(190, 34)
	check_updates.pressed.connect(_on_check_updates)
	footer.add_child(check_updates)

	var version := Ui.label(Branding.VERSION_TAG, 13, Color(Ui.MUTED, 0.8))
	footer.add_child(version)

	var disclaimer := Ui.label(Branding.DISCLAIMER, 11, Color(Ui.MUTED, 0.55))
	disclaimer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	disclaimer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(disclaimer)

	champions_btn.grab_focus()


# ---------------------------------------------------------------- updates

var _update_note: Label
var _update_overlay: Control
var _update_title: Label
var _update_meta: Label
var _update_notes: Label
var _update_status: Label
var _update_progress: ProgressBar
var _update_primary: Button
var _update_release: Button
var _update_close: Button
var _last_offered := ""
var _open_after_check := false


func _on_check_updates() -> void:
	_open_after_check = true
	Updater.check(true)
	_refresh_update()


func _refresh_update() -> void:
	if _update_note == null:
		return
	_update_note.text = Updater.status_line()
	_update_note.add_theme_color_override("font_color",
		Ui.BAD if Updater.state == Updater.State.ERROR else Ui.MUTED)

	if Updater.state == Updater.State.AVAILABLE:
		_open_after_check = false
		if Updater.latest_version != _last_offered:
			_last_offered = Updater.latest_version
			call_deferred("_open_update_dialog")
	elif _open_after_check and Updater.state in [
			Updater.State.UP_TO_DATE, Updater.State.ERROR, Updater.State.NOT_CONFIGURED]:
		_open_after_check = false
		call_deferred("_open_update_dialog")

	if _update_overlay == null:
		return
	var busy := Updater.state in [Updater.State.DOWNLOADING, Updater.State.INSTALLING]
	match Updater.state:
		Updater.State.DOWNLOADING, Updater.State.INSTALLING:
			_update_title.text = "UPDATING BLOCKBLOCKGO"
		Updater.State.READY:
			_update_title.text = "UPDATE READY"
		Updater.State.ERROR:
			_update_title.text = "UPDATE FAILED"
		_:
			_update_title.text = "UPDATE AVAILABLE"
	_update_meta.text = _meta_text()
	_update_notes.text = Updater.release_notes if not Updater.release_notes.is_empty() else "No release notes were provided."

	match Updater.state:
		Updater.State.DOWNLOADING:
			var percent := int(round(Updater.progress * 100.0))
			if OS.has_feature("android"):
				_update_status.text = ("Downloading %s… %d%%. When it finishes, Android asks you to confirm the update." \
					% [_size_text(Updater.asset_size), percent])
			else:
				_update_status.text = ("Downloading %s… %d%%. Keep the game open — it closes, installs the update and reopens by itself." \
					% [_size_text(Updater.asset_size), percent])
		Updater.State.INSTALLING:
			_update_status.text = Updater.install_note
		Updater.State.READY:
			_update_status.text = Updater.install_note if not Updater.install_note.is_empty() \
				else ("Saved to %s" % Updater.download_path)
		Updater.State.ERROR:
			_update_status.text = Updater.error_text
		Updater.State.NOT_CONFIGURED:
			_update_status.text = "Publishing identifiers have not been filled in yet. This build makes no update requests."
		Updater.State.UP_TO_DATE:
			if OS.has_feature("web"):
				_update_status.text = "You're already running the newest version. Reload the page whenever you want to check for a newer hosted build."
			else:
				_update_status.text = "You're already running the newest version."
		_:
			_update_status.text = ""

	_update_status.add_theme_color_override("font_color",
		Ui.BAD if Updater.state == Updater.State.ERROR else Ui.MUTED)
	_update_progress.visible = Updater.state == Updater.State.DOWNLOADING
	_update_progress.value = Updater.progress * 100.0

	_update_primary.visible = true
	_update_primary.disabled = busy
	match Updater.state:
		Updater.State.AVAILABLE:
			if OS.has_feature("web"):
				# The hosted browser build has nothing to download: reloading
				# the page loads the newest files from the site.
				_update_primary.text = "RELOAD TO UPDATE"
				_update_primary.disabled = false
			else:
				var has_asset := not Updater.asset_url.is_empty()
				_update_primary.text = ("UPDATE NOW (%s)" % _size_text(Updater.asset_size)) if has_asset else "NO PACKAGE FOR THIS PLATFORM"
				_update_primary.disabled = not has_asset
		Updater.State.DOWNLOADING:
			_update_primary.text = "UPDATING… %d%%" % int(round(Updater.progress * 100.0))
		Updater.State.INSTALLING:
			_update_primary.text = "UPDATING…"
		Updater.State.READY:
			_update_primary.text = "INSTALL UPDATE" if OS.has_feature("android") else "SHOW DOWNLOADED FILE"
		Updater.State.ERROR:
			_update_primary.text = "TRY AGAIN"
		Updater.State.NOT_CONFIGURED:
			_update_primary.visible = false
		_:
			_update_primary.text = "CHECK AGAIN"
	_update_release.disabled = busy
	_update_release.visible = not Updater.release_url.is_empty() \
		or not Branding.releases_url().is_empty()
	_update_close.disabled = busy
	_update_close.text = "PLEASE WAIT…" if busy else "LATER"


func _meta_text() -> String:
	if Updater.latest_version.is_empty():
		return "Installed version %s" % Branding.VERSION_TAG
	return "Installed %s  →  latest %s" % [Branding.VERSION_TAG, "v" + Updater.latest_version]


func _size_text(bytes: int) -> String:
	if bytes <= 0:
		return "update"
	if bytes >= 1048576:
		return "%.1f MB" % (float(bytes) / 1048576.0)
	return "%.0f KB" % (float(bytes) / 1024.0)


func _open_update_dialog() -> void:
	if _update_overlay == null:
		_build_update_overlay()
	_update_overlay.visible = true
	_refresh_update()


func _close_update_dialog() -> void:
	# Once an update is on its way there is nothing left to cancel: the game
	# closes, replaces itself and reopens by itself.
	if Updater.state in [Updater.State.DOWNLOADING, Updater.State.INSTALLING]:
		return
	if _update_overlay != null:
		_update_overlay.visible = false


func _build_update_overlay() -> void:
	_update_overlay = Control.new()
	_update_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_update_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.09, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_update_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_update_overlay.add_child(center)

	var panel := Ui.panel(Color("111b30"), 16, 24)
	panel.custom_minimum_size = Vector2(600, 0)
	center.add_child(panel)
	var box := Ui.vbox(12)
	panel.add_child(box)

	_update_title = Ui.title("UPDATE", 32)
	box.add_child(_update_title)
	_update_meta = Ui.label("", 14, Ui.MUTED)
	box.add_child(_update_meta)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(540, 170)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_update_notes = Ui.wrapped("", 14, Ui.TEXT)
	_update_notes.custom_minimum_size = Vector2(520, 0)
	scroll.add_child(_update_notes)

	_update_progress = ProgressBar.new()
	_update_progress.custom_minimum_size = Vector2(540, 14)
	_update_progress.show_percentage = false
	_update_progress.max_value = 100.0
	_update_progress.add_theme_stylebox_override("background", Ui.style(Ui.PANEL_LIGHT, 7, Color(0, 0, 0, 0), 0, 0))
	_update_progress.add_theme_stylebox_override("fill", Ui.style(Ui.ACCENT, 7, Color(0, 0, 0, 0), 0, 0))
	box.add_child(_update_progress)

	_update_status = Ui.wrapped("", 13, Ui.MUTED)
	_update_status.custom_minimum_size = Vector2(540, 0)
	box.add_child(_update_status)

	var keep := Ui.label("Your scores, names and settings are kept.", 12, Color(Ui.MUTED, 0.85))
	box.add_child(keep)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	box.add_child(actions)

	_update_primary = Ui.button("UPDATE NOW", 17, true, 260)
	_update_primary.custom_minimum_size = Vector2(260, 46)
	_update_primary.pressed.connect(_on_update_primary)
	actions.add_child(_update_primary)

	_update_release = Ui.button("RELEASE PAGE", 15, false, 170)
	_update_release.custom_minimum_size = Vector2(170, 46)
	_update_release.pressed.connect(func() -> void: Updater.open_release_page())
	actions.add_child(_update_release)

	_update_close = Ui.button("LATER", 15, false, 150)
	_update_close.custom_minimum_size = Vector2(150, 46)
	_update_close.pressed.connect(_close_update_dialog)
	actions.add_child(_update_close)

	_update_overlay.visible = false


func _on_update_primary() -> void:
	match Updater.state:
		Updater.State.AVAILABLE:
			Updater.download()
		Updater.State.READY:
			Updater.install()
			_refresh_update()
		_:
			_on_check_updates()


func _unhandled_input(event: InputEvent) -> void:
	if _update_overlay != null and _update_overlay.visible and event.is_action_pressed("ui_cancel"):
		_close_update_dialog()
		get_viewport().set_input_as_handled()


func _start(mode: String) -> void:
	GameScreen.start_mode = mode
	_scene(MODE_SCENE)
