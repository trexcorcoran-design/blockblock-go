extends Screen

## Settings: audio, visual effects, display, fully rebindable controls and
## local data. Every change is written to the save immediately.

const TOUCH_MODES: Array[String] = ["auto", "touch", "keyboard"]
const TOUCH_LABELS: Array[String] = ["Auto-detect (default)", "Always on", "Off (keyboard)"]
const LABEL_WIDTH := 160
const SIDE_CONTROL_WIDTH := 196

var _binding_action := ""
var _binding_buttons: Dictionary = {}
var _binding_status: Label
var _capture_hint: Label
var _fullscreen_check: CheckButton
var _music_options: Dictionary = {}
var _music_preview_buttons: Dictionary = {}
var _output_device_option: OptionButton
var _touch_option: OptionButton
var _touch_hint: Label
var _clear_status: Label
var _clear_overlay: Control
var _scroll: ScrollContainer


func _exit_tree() -> void:
	Audio.stop_preview()
	_close_clear_overlay()


func _build_content() -> void:
	var heading := Ui.title("SETTINGS", 40)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	content.add_child(heading)
	var subtitle := Ui.label("Audio, display, controls and local data — changes save automatically.", 14, Ui.MUTED)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	content.add_child(subtitle)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	_scroll = scroll

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(columns)

	var left := Ui.vbox(12)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)

	var right := Ui.vbox(12)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)

	_build_audio(left)
	_build_visual(left)
	_build_leaderboard_data(left)
	_build_display(right)
	_build_controls(right)


# ------------------------------------------------------------ build: panels

func _panel(parent: Container, title: String) -> VBoxContainer:
	var p := Ui.panel()
	parent.add_child(p)
	var box := Ui.vbox(10)
	p.add_child(box)
	box.add_child(Ui.section(title, 14))
	return box


func _hint(text: String) -> Label:
	var l := Ui.label(text, 12, Ui.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _divider(parent: Container) -> void:
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.08)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)


## Row whose label takes the remaining width, for right-aligned pickers.
func _row(parent: Container, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label := Ui.label(text, 15, Ui.TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	return row


## Row with a fixed-width label column so sliders, pickers and music rows all
## line up on the left edge.
func _fixed_row(parent: Container, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label := Ui.label(text, 15, Ui.TEXT)
	label.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	row.add_child(label)
	return row


## One shared visual style for every dropdown in Settings.
func _dropdown(min_width: int, font_size: int = 14, expand: bool = true) -> OptionButton:
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(min_width, 36)
	if expand:
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.add_theme_font_size_override("font_size", font_size)
	opt.clip_text = true
	opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	opt.add_theme_stylebox_override("normal", Ui.field_style(false, 8))
	opt.add_theme_stylebox_override("hover", Ui.style(Ui.PANEL_HOVER, 8, Color(1, 1, 1, 0.24), 1, 8))
	opt.add_theme_stylebox_override("focus", Ui.field_style(true, 8))
	opt.add_theme_stylebox_override("pressed", Ui.style(Ui.PANEL_HOVER, 8, Ui.ACCENT, 1, 8))
	opt.add_theme_stylebox_override("popup", Ui.style(Ui.PANEL, 8, Color(1, 1, 1, 0.14), 1, 8))
	return opt


# --------------------------------------------------------------- build: audio

func _build_audio(parent: Container) -> void:
	var box := _panel(parent, "AUDIO")
	_slider(box, "Music volume", "music")
	_slider(box, "Sound effects volume", "sfx")
	_output_device_row(box)
	_divider(box)

	if Audio.is_lite():
		_build_lite_music(box)
	else:
		box.add_child(Ui.section("MUSIC — PICK A TRACK FOR EACH PLACE", 13))
		for context in SaveManager.MUSIC_CONTEXTS:
			_music_row(box, context)
		Audio.preview_changed.connect(_refresh_music_buttons)
		_refresh_music_buttons()
		box.add_child(_hint("Every place has three on-theme tracks. Picking one saves it and plays it straight away; ▶ replays that place's choice for a few seconds."))

	_divider(box)
	var test_sound := Ui.button("TEST SOUND", 14, false, 170)
	test_sound.custom_minimum_size = Vector2(170, 36)
	test_sound.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	test_sound.pressed.connect(func() -> void: Audio.test_sound())
	box.add_child(test_sound)
	box.add_child(_hint("Press TEST SOUND to confirm your audio output. If you hear nothing, try another output device above, check the game isn't muted in the Windows Volume Mixer, and check the system volume."))


## Browser build: bare-bones music. Each place plays one fixed on-theme track
## and the track picker / preview buttons are not built at all.
func _build_lite_music(parent: Container) -> void:
	parent.add_child(Ui.section("MUSIC — ONE TRACK FOR EACH PLACE", 13))
	for context in SaveManager.MUSIC_CONTEXTS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		parent.add_child(row)
		var place := Ui.label(Audio.context_label(context), 15, Ui.TEXT)
		place.custom_minimum_size = Vector2(LABEL_WIDTH - 12, 0)
		row.add_child(place)
		var track := Ui.label(Audio.track_display(context, Audio.selected_index(context)), 13, Ui.MUTED)
		track.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		track.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(track)
	parent.add_child(_hint("The browser version keeps one fixed track for each place, so there is no track picker or preview here."))


## One row per place that plays music: a dropdown with that place's three
## on-theme tracks and a preview toggle. Picking an option saves it and plays
## it immediately; the preview button replays or stops it.
func _music_row(parent: Container, context: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var place := Ui.label(Audio.context_label(context), 15, Ui.TEXT)
	place.custom_minimum_size = Vector2(LABEL_WIDTH - 12, 0)
	row.add_child(place)
	var opt := _dropdown(0, 13)
	for i in range(Audio.track_count(context)):
		opt.add_item(Audio.track_display(context, i), i)
	opt.select(Audio.selected_index(context))
	opt.tooltip_text = "Choose the music for %s" % Audio.context_label(context).to_lower()
	opt.item_selected.connect(func(index: int) -> void:
		Audio.select_track(context, index))
	row.add_child(opt)
	_music_options[context] = opt
	var preview := Ui.button("▶", 15, false, 36)
	preview.custom_minimum_size = Vector2(36, 36)
	preview.tooltip_text = "Preview this track"
	preview.pressed.connect(func() -> void:
		if Audio.is_previewing(context):
			Audio.stop_preview()
		else:
			Audio.preview_track(context))
	row.add_child(preview)
	_music_preview_buttons[context] = preview


## Output device picker. "System default" follows Windows; picking another
## endpoint (for example "Speakers") routes the game's music and effects there
## and saves the choice. The list is refreshed whenever the popup opens so
## headphones plugged in while Settings is open show up straight away.
func _output_device_row(parent: Container) -> void:
	var row := _fixed_row(parent, "Output device")
	var opt := _dropdown(0)
	opt.tooltip_text = "Where the game sends its music and sound effects"
	row.add_child(opt)
	_output_device_option = opt
	_fill_output_devices()
	opt.item_selected.connect(func(index: int) -> void:
		var device := str(opt.get_item_metadata(index))
		SaveManager.set_setting("output_device", device))
	opt.get_popup().about_to_popup.connect(_fill_output_devices)


## Rebuilds the device dropdown from the driver's current list, keeping the
## saved choice selected.
func _fill_output_devices() -> void:
	var opt := _output_device_option
	if opt == null or not is_instance_valid(opt):
		return
	var devices := Audio.output_devices()
	var saved := Audio.saved_output_device()
	opt.clear()
	for i in range(devices.size()):
		var device := devices[i]
		opt.add_item("System default" if device == Audio.DEFAULT_OUTPUT_DEVICE else device, i)
		opt.set_item_metadata(i, device)
		if device == saved:
			opt.select(i)


# ---------------------------------------------------- build: visual and data

func _build_visual(parent: Container) -> void:
	var box := _panel(parent, "VISUAL EFFECTS")
	_toggle(box, "Background animation", "effects")


func _build_leaderboard_data(parent: Container) -> void:
	var box := _panel(parent, "LEADERBOARD")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var label := Ui.label("Local scores and personal bests", 15, Ui.TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var clear := Ui.danger_button("CLEAR LEADERBOARD", 13, 200)
	clear.custom_minimum_size = Vector2(200, 38)
	clear.tooltip_text = "Remove every local leaderboard score and personal best"
	clear.pressed.connect(_ask_clear_leaderboard)
	row.add_child(clear)
	box.add_child(_hint("Removes every leaderboard score and personal best from this device. Lifetime totals, milestones, saved names and settings are kept."))
	_clear_status = Ui.label("", 13, Ui.GOOD)
	_clear_status.visible = false
	box.add_child(_clear_status)


## Shows a confirmation card before anything is deleted. Focus starts on
## CANCEL so a stray Enter or gamepad press never wipes a leaderboard.
func _ask_clear_leaderboard() -> void:
	if _clear_overlay != null and is_instance_valid(_clear_overlay):
		return
	_clear_overlay = Control.new()
	_clear_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_clear_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_clear_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.04, 0.09, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_clear_overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_clear_overlay.add_child(center)
	var panel := Ui.panel(Color("111b30"), 16, 24)
	panel.add_theme_stylebox_override("panel", Ui.style(Color("111b30"), 16, Color(Ui.BAD, 0.45), 1, 24))
	panel.custom_minimum_size = Vector2(480, 0)
	center.add_child(panel)
	var box := Ui.vbox(12)
	panel.add_child(box)
	box.add_child(Ui.title("CLEAR LEADERBOARD?", 30, Ui.BAD))
	var body := _hint("Remove every score from the local leaderboards and reset the personal bests beside them? Lifetime totals, milestones, saved names and settings are kept. This cannot be undone.")
	body.add_theme_font_size_override("font_size", 15)
	body.add_theme_color_override("font_color", Ui.TEXT)
	box.add_child(body)
	box.add_child(Ui.spacer(4))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	var cancel := Ui.button("CANCEL", 15, false, 170)
	cancel.custom_minimum_size = Vector2(170, 44)
	cancel.pressed.connect(_close_clear_overlay)
	buttons.add_child(cancel)
	var confirm_button := Ui.danger_button("CLEAR LEADERBOARD", 15, 230)
	confirm_button.custom_minimum_size = Vector2(230, 44)
	confirm_button.pressed.connect(_confirm_clear_leaderboard)
	buttons.add_child(confirm_button)
	cancel.grab_focus()


func _close_clear_overlay() -> void:
	if _clear_overlay != null and is_instance_valid(_clear_overlay):
		_clear_overlay.queue_free()
	_clear_overlay = null


func _confirm_clear_leaderboard() -> void:
	var removed := SaveManager.clear_leaderboard()
	_close_clear_overlay()
	if _clear_status != null:
		_clear_status.visible = true
		if removed > 0:
			_clear_status.add_theme_color_override("font_color", Ui.GOOD)
			_clear_status.text = "Leaderboard cleared (%d score%s removed). Saved names, milestones and settings were kept." % [removed, "" if removed == 1 else "s"]
		else:
			_clear_status.add_theme_color_override("font_color", Ui.MUTED)
			_clear_status.text = "The leaderboard was already empty. Nothing was changed."


# ------------------------------------------------------------- build: display

func _build_display(parent: Container) -> void:
	var box := _panel(parent, "DISPLAY")
	_fullscreen_check = _toggle(box, "Fullscreen", "fullscreen")

	var row := _row(box, "Window size")
	var res_options := _dropdown(SIDE_CONTROL_WIDTH, 14, false)
	var current: Array = SaveManager.setting("resolution", [1280, 720])
	for i in range(SaveManager.RESOLUTIONS.size()):
		var r: Vector2i = SaveManager.RESOLUTIONS[i]
		res_options.add_item("%d × %d" % [r.x, r.y], i)
		if r.x == int(current[0]) and r.y == int(current[1]):
			res_options.select(i)
	res_options.item_selected.connect(func(index: int) -> void:
		var r: Vector2i = SaveManager.RESOLUTIONS[index]
		SaveManager.data["settings"]["fullscreen"] = false
		if _fullscreen_check:
			_fullscreen_check.set_pressed_no_signal(false)
		SaveManager.set_setting("resolution", [r.x, r.y]))
	row.add_child(res_options)


# ------------------------------------------------------------ build: controls

func _build_controls(parent: Container) -> void:
	var box := _panel(parent, "CONTROLS")

	var touch_row := _row(box, "On-screen controls")
	_touch_option = _dropdown(SIDE_CONTROL_WIDTH, 14, false)
	for i in range(TOUCH_MODES.size()):
		_touch_option.add_item(TOUCH_LABELS[i], i)
	var saved_pref := Device.normalized_pref(SaveManager.setting(Device.PREF_KEY, Device.PREF_AUTO))
	_touch_option.select(maxi(0, TOUCH_MODES.find(saved_pref)))
	_touch_option.tooltip_text = "Auto-detect shows the on-screen buttons only on touchscreens"
	_touch_option.item_selected.connect(func(index: int) -> void:
		var chosen: String = TOUCH_MODES[clampi(index, 0, TOUCH_MODES.size() - 1)]
		SaveManager.set_setting(Device.PREF_KEY, chosen)
		if _touch_hint != null:
			_touch_hint.text = _touch_hint_text(chosen))
	touch_row.add_child(_touch_option)
	_touch_hint = _hint(_touch_hint_text(saved_pref))
	box.add_child(_touch_hint)

	_divider(box)
	_capture_hint = Ui.label("Click a binding, then press any key or button.", 13, Ui.MUTED)
	box.add_child(_capture_hint)

	var bindings := GridContainer.new()
	bindings.columns = 2
	bindings.add_theme_constant_override("h_separation", 10)
	bindings.add_theme_constant_override("v_separation", 6)
	bindings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(bindings)
	for action in SaveManager.ACTIONS:
		var action_label := Ui.label(_action_label(action), 15, Ui.TEXT)
		action_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bindings.add_child(action_label)
		var b := Ui.button(SaveManager.control_label(action), 14, false, 150)
		b.custom_minimum_size = Vector2(150, 36)
		b.pressed.connect(_begin_binding.bind(action))
		bindings.add_child(b)
		_binding_buttons[action] = b

	_divider(box)
	var reset := Ui.button("RESTORE DEFAULT CONTROLS", 14, false, 0)
	reset.custom_minimum_size = Vector2(0, 38)
	reset.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset.pressed.connect(func() -> void:
		SaveManager.data["settings"]["controls"] = {}
		SaveManager.save()
		SaveManager.apply_controls()
		for action in _binding_buttons.keys():
			_binding_buttons[action].text = SaveManager.control_label(action))
	box.add_child(reset)

	_binding_status = Ui.label("", 13, Ui.GOOD)
	box.add_child(_binding_status)


func _touch_hint_text(pref: String) -> String:
	match pref:
		"touch":
			return "Always on: the on-screen buttons are shown everywhere. On desktop they respond to mouse clicks and drags, so the Android layout can be tested without a phone."
		"keyboard":
			return "Off: on-screen buttons are hidden. Play with the keyboard or a controller."
	if Device.has_touchscreen():
		return "Auto-detect: a touchscreen was found, so the on-screen buttons are shown."
	return "Auto-detect: no touchscreen found, so on-screen buttons stay hidden. Choose Always on to show them and test them with a mouse."


# ------------------------------------------------------------ shared controls

func _refresh_music_buttons() -> void:
	for context in _music_preview_buttons.keys():
		var b: Variant = _music_preview_buttons[context]
		if b is Button and is_instance_valid(b):
			(b as Button).text = "■" if Audio.is_previewing(context) else "▶"
		var opt: Variant = _music_options.get(context)
		if opt is OptionButton and is_instance_valid(opt):
			var index := Audio.selected_index(context)
			if (opt as OptionButton).selected != index:
				(opt as OptionButton).select(index)


func _action_label(action: String) -> String:
	return {
		"move_left": "Move left",
		"move_right": "Move right",
		"soft_drop": "Soft drop",
		"hard_drop": "Hard drop",
		"rotate_cw": "Rotate clockwise",
		"rotate_ccw": "Rotate counter-clockwise",
		"hold": "Hold piece",
		"pause": "Pause",
	}.get(action, action)


func _slider(parent: Container, text: String, key: String) -> void:
	var row := _fixed_row(parent, text)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = float(SaveManager.setting(key, 0.6))
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(0, 28)
	slider.value_changed.connect(func(v: float) -> void: SaveManager.set_setting(key, v))
	row.add_child(slider)
	var value := Ui.label("%d%%" % int(slider.value * 100.0), 14, Ui.MUTED)
	value.custom_minimum_size = Vector2(44, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	slider.value_changed.connect(func(v: float) -> void: value.text = "%d%%" % int(v * 100.0))


func _toggle(parent: Container, text: String, key: String) -> CheckButton:
	var row := _row(parent, text)
	var check := CheckButton.new()
	check.button_pressed = bool(SaveManager.setting(key, false))
	check.toggled.connect(func(on: bool) -> void: SaveManager.set_setting(key, on))
	row.add_child(check)
	return check


func _begin_binding(action: String) -> void:
	_binding_action = action
	_binding_status.text = ""
	_capture_hint.text = "Press a key, controller button or stick direction for “%s” — ESC cancels." % _action_label(action)
	_capture_hint.add_theme_color_override("font_color", Ui.ACCENT)
	if _binding_buttons.has(action):
		_binding_buttons[action].text = "PRESS…"


func _input(event: InputEvent) -> void:
	if _clear_overlay != null and is_instance_valid(_clear_overlay):
		if event is InputEventKey:
			var overlay_key := event as InputEventKey
			if overlay_key.pressed and not overlay_key.echo and overlay_key.keycode == KEY_ESCAPE:
				_close_clear_overlay()
				get_viewport().set_input_as_handled()
		return
	if _binding_action == "":
		return
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var key := event as InputEventKey
		if key.keycode == KEY_ESCAPE:
			_cancel_binding()
			get_viewport().set_input_as_handled()
			return
		SaveManager.set_control(_binding_action, key)
		_finish_binding()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.is_pressed():
		SaveManager.set_control(_binding_action, event as InputEventJoypadButton)
		_finish_binding()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		if absf(motion.axis_value) >= 0.6:
			SaveManager.set_control(_binding_action, motion)
			_finish_binding()
			get_viewport().set_input_as_handled()


func _finish_binding() -> void:
	var action := _binding_action
	_binding_action = ""
	_capture_hint.text = "Click a binding, then press any key or button."
	_capture_hint.add_theme_color_override("font_color", Ui.MUTED)
	if _binding_buttons.has(action):
		_binding_buttons[action].text = SaveManager.control_label(action)
	_binding_status.text = "%s rebound to %s." % [_action_label(action), SaveManager.control_label(action)]


func _cancel_binding() -> void:
	var action := _binding_action
	_binding_action = ""
	_capture_hint.text = "Click a binding, then press any key or button."
	_capture_hint.add_theme_color_override("font_color", Ui.MUTED)
	if _binding_buttons.has(action):
		_binding_buttons[action].text = SaveManager.control_label(action)
