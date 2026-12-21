extends Screen

## Settings: audio, visual effects, display and fully rebindable controls.
## Every change is written to the save immediately.

var _binding_action := ""
var _binding_buttons: Dictionary = {}
var _binding_status: Label
var _capture_hint: Label
var _fullscreen_check: CheckButton
var _music_options: Dictionary = {}
var _music_preview_buttons: Dictionary = {}
var _output_device_option: OptionButton


func _exit_tree() -> void:
	Audio.stop_preview()


func _build_content() -> void:
	var heading := Ui.title("SETTINGS", 40)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	content.add_child(heading)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)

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

	# ------------------------------------------------------- player name
	var name_panel := Ui.panel()
	left.add_child(name_panel)
	var name_box := Ui.vbox(6)
	name_panel.add_child(name_box)
	name_box.add_child(Ui.label("PLAYER NAME", 14, Ui.MUTED))
	var name_edit := LineEdit.new()
	name_edit.text = SaveManager.player_name()
	name_edit.max_length = SaveManager.MAX_NAME_LENGTH
	name_edit.custom_minimum_size = Vector2(0, 40)
	name_edit.add_theme_font_size_override("font_size", 16)
	name_edit.add_theme_stylebox_override("normal", Ui.style(Ui.PANEL_LIGHT, 8, Color(1, 1, 1, 0.1), 1, 10))
	name_edit.add_theme_stylebox_override("focus", Ui.style(Ui.PANEL_LIGHT, 8, Ui.ACCENT, 1, 10))
	name_edit.text_submitted.connect(func(t: String) -> void: SaveManager.set_player_name(t))
	name_edit.focus_exited.connect(func() -> void: SaveManager.set_player_name(name_edit.text))
	name_box.add_child(name_edit)

	# ------------------------------------------------------------ audio
	var audio_panel := Ui.panel()
	left.add_child(audio_panel)
	var audio_box := Ui.vbox(8)
	audio_panel.add_child(audio_box)
	audio_box.add_child(Ui.label("AUDIO", 14, Ui.MUTED))
	_slider(audio_box, "Music volume", "music")
	_slider(audio_box, "Sound effects volume", "sfx")
	_output_device_row(audio_box)

	var music_heading := Ui.label("MUSIC — PICK A TRACK FOR EACH PLACE", 14, Ui.MUTED)
	audio_box.add_child(music_heading)
	for context in SaveManager.MUSIC_CONTEXTS:
		_music_row(audio_box, context)
	Audio.preview_changed.connect(_refresh_music_buttons)
	_refresh_music_buttons()
	var music_hint := Ui.label("Every place has three on-theme tracks. Picking one saves it and plays it straight away; ▶ replays that place's choice for a few seconds.", 12, Ui.MUTED)
	music_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	audio_box.add_child(music_hint)
	var test_sound := Ui.button("TEST SOUND", 14, false, 170)
	test_sound.custom_minimum_size = Vector2(170, 36)
	test_sound.pressed.connect(func() -> void: Audio.test_sound())
	audio_box.add_child(test_sound)
	var test_hint := Ui.label("Press TEST SOUND to confirm your audio output. If you hear nothing, try another output device above, check the game isn't muted in the Windows Volume Mixer, and check the system volume.", 12, Ui.MUTED)
	test_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	audio_box.add_child(test_hint)

	# ----------------------------------------------------------- visual
	var visual_panel := Ui.panel()
	left.add_child(visual_panel)
	var visual_box := Ui.vbox(8)
	visual_panel.add_child(visual_box)
	visual_box.add_child(Ui.label("VISUAL EFFECTS", 14, Ui.MUTED))
	_toggle(visual_box, "Background animation", "effects")

	# ---------------------------------------------------------- display
	var display_panel := Ui.panel()
	right.add_child(display_panel)
	var display_box := Ui.vbox(8)
	display_panel.add_child(display_box)
	display_box.add_child(Ui.label("DISPLAY", 14, Ui.MUTED))

	_toggle(display_box, "Fullscreen", "fullscreen")
	var fullscreen_toggle := display_box.get_child(display_box.get_child_count() - 1)
	for child in fullscreen_toggle.get_children():
		if child is CheckButton:
			_fullscreen_check = child

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 12)
	display_box.add_child(res_row)
	var res_label := Ui.label("Window size", 15, Ui.TEXT)
	res_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	res_row.add_child(res_label)
	var res_options := OptionButton.new()
	res_options.custom_minimum_size = Vector2(180, 38)
	res_options.add_theme_font_size_override("font_size", 15)
	res_options.add_theme_stylebox_override("normal", Ui.style(Ui.PANEL_LIGHT, 8, Color(1, 1, 1, 0.1), 1, 8))
	res_options.add_theme_stylebox_override("hover", Ui.style(Ui.PANEL_HOVER, 8, Color(1, 1, 1, 0.1), 1, 8))
	res_options.add_theme_stylebox_override("focus", Ui.style(Ui.PANEL_LIGHT, 8, Ui.ACCENT, 1, 8))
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
	res_row.add_child(res_options)

	# ---------------------------------------------------------- controls
	var controls_panel := Ui.panel()
	right.add_child(controls_panel)
	var controls_box := Ui.vbox(6)
	controls_panel.add_child(controls_box)
	controls_box.add_child(Ui.label("CONTROLS", 14, Ui.MUTED))

	var touch_row := HBoxContainer.new()
	touch_row.add_theme_constant_override("separation", 12)
	controls_box.add_child(touch_row)
	var touch_label := Ui.label("On-screen controls", 15, Ui.TEXT)
	touch_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	touch_row.add_child(touch_label)
	var touch_opt := OptionButton.new()
	touch_opt.custom_minimum_size = Vector2(180, 36)
	touch_opt.add_theme_font_size_override("font_size", 14)
	touch_opt.add_theme_stylebox_override("normal", Ui.style(Ui.PANEL_LIGHT, 8, Color(1, 1, 1, 0.1), 1, 8))
	touch_opt.add_theme_stylebox_override("hover", Ui.style(Ui.PANEL_HOVER, 8, Color(1, 1, 1, 0.1), 1, 8))
	touch_opt.add_theme_stylebox_override("focus", Ui.style(Ui.PANEL_LIGHT, 8, Ui.ACCENT, 1, 8))
	var touch_modes := ["auto", "touch", "keyboard"]
	for i in range(touch_modes.size()):
		touch_opt.add_item(["Auto (detect)", "Always on", "Off (keyboard)"][i], i)
	touch_opt.select(maxi(0, touch_modes.find(str(SaveManager.setting("touch_controls", "auto")))))
	touch_opt.item_selected.connect(func(index: int) -> void:
		SaveManager.set_setting("touch_controls", touch_modes[index]))
	touch_row.add_child(touch_opt)
	var touch_hint := Ui.label("Always on shows the Android button layout on desktop too — every button responds to mouse clicks and drags, so the touch controls can be tested without a phone.", 12, Ui.MUTED)
	touch_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	controls_box.add_child(touch_hint)

	_capture_hint = Ui.label("Click a binding, then press any key or button.", 13, Ui.MUTED)
	controls_box.add_child(_capture_hint)

	for action in SaveManager.ACTIONS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		controls_box.add_child(row)
		var action_label := Ui.label(_action_label(action), 15, Ui.TEXT)
		action_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(action_label)
		var b := Ui.button(SaveManager.control_label(action), 14, false, 150)
		b.custom_minimum_size = Vector2(150, 36)
		b.pressed.connect(_begin_binding.bind(action))
		row.add_child(b)
		_binding_buttons[action] = b

	var reset := Ui.button("RESTORE DEFAULT CONTROLS", 14, false, 300)
	reset.pressed.connect(func() -> void:
		SaveManager.data["settings"]["controls"] = {}
		SaveManager.save()
		SaveManager.apply_controls()
		for action in _binding_buttons.keys():
			_binding_buttons[action].text = SaveManager.control_label(action))
	controls_box.add_child(reset)

	_binding_status = Ui.label("", 13, Ui.GOOD)
	controls_box.add_child(_binding_status)


## One row per place that plays music: a dropdown with that place's three
## on-theme tracks and a preview toggle. Picking an option saves it and plays
## it immediately; the preview button replays or stops it.
func _music_row(parent: Container, context: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var place := Ui.label(Audio.context_label(context), 15, Ui.TEXT)
	place.custom_minimum_size = Vector2(104, 0)
	row.add_child(place)
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(220, 36)
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.add_theme_font_size_override("font_size", 13)
	opt.clip_text = true
	opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	opt.add_theme_stylebox_override("normal", Ui.style(Ui.PANEL_LIGHT, 8, Color(1, 1, 1, 0.1), 1, 8))
	opt.add_theme_stylebox_override("hover", Ui.style(Ui.PANEL_HOVER, 8, Color(1, 1, 1, 0.1), 1, 8))
	opt.add_theme_stylebox_override("focus", Ui.style(Ui.PANEL_LIGHT, 8, Ui.ACCENT, 1, 8))
	opt.add_theme_stylebox_override("pressed", Ui.style(Ui.PANEL_HOVER, 8, Ui.ACCENT, 1, 8))
	opt.add_theme_stylebox_override("popup", Ui.style(Ui.PANEL, 8, Color(1, 1, 1, 0.12), 1, 8))
	for i in range(Audio.track_count(context)):
		opt.add_item(Audio.track_display(context, i), i)
	opt.select(Audio.selected_index(context))
	opt.tooltip_text = "Choose the music for %s" % Audio.context_label(context).to_lower()
	opt.item_selected.connect(func(index: int) -> void:
		Audio.select_track(context, index))
	row.add_child(opt)
	_music_options[context] = opt
	var preview := Ui.button("▶", 15, false, 40)
	preview.custom_minimum_size = Vector2(40, 36)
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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label := Ui.label("Output device", 15, Ui.TEXT)
	label.custom_minimum_size = Vector2(180, 0)
	row.add_child(label)
	var opt := OptionButton.new()
	opt.custom_minimum_size = Vector2(0, 36)
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.add_theme_font_size_override("font_size", 13)
	opt.add_theme_stylebox_override("normal", Ui.style(Ui.PANEL_LIGHT, 8, Color(1, 1, 1, 0.1), 1, 8))
	opt.add_theme_stylebox_override("hover", Ui.style(Ui.PANEL_HOVER, 8, Color(1, 1, 1, 0.1), 1, 8))
	opt.add_theme_stylebox_override("focus", Ui.style(Ui.PANEL_LIGHT, 8, Ui.ACCENT, 1, 8))
	opt.add_theme_stylebox_override("pressed", Ui.style(Ui.PANEL_HOVER, 8, Ui.ACCENT, 1, 8))
	opt.add_theme_stylebox_override("popup", Ui.style(Ui.PANEL, 8, Color(1, 1, 1, 0.12), 1, 8))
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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label := Ui.label(text, 15, Ui.TEXT)
	label.custom_minimum_size = Vector2(180, 0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = float(SaveManager.setting(key, 0.6))
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size = Vector2(0, 28)
	slider.value_changed.connect(func(v: float) -> void: SaveManager.set_setting(key, v))
	row.add_child(slider)
	var value := Ui.label("%d%%" % int(slider.value * 100.0), 14, Ui.MUTED)
	value.custom_minimum_size = Vector2(48, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	slider.value_changed.connect(func(v: float) -> void: value.text = "%d%%" % int(v * 100.0))


func _toggle(parent: Container, text: String, key: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label := Ui.label(text, 15, Ui.TEXT)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var check := CheckButton.new()
	check.button_pressed = bool(SaveManager.setting(key, false))
	check.toggled.connect(func(on: bool) -> void: SaveManager.set_setting(key, on))
	row.add_child(check)


func _begin_binding(action: String) -> void:
	_binding_action = action
	_binding_status.text = ""
	_capture_hint.text = "Press a key, controller button or stick direction for “%s” — ESC cancels." % _action_label(action)
	_capture_hint.add_theme_color_override("font_color", Ui.ACCENT)
	if _binding_buttons.has(action):
		_binding_buttons[action].text = "PRESS…"


func _input(event: InputEvent) -> void:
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
