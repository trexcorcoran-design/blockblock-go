class_name Screen
extends Control

## Common base for every menu screen: dark background, drifting tetromino
## silhouettes and a standard header/back-bar layout. Keeps the visual
## language consistent and saves each screen from re-implementing chrome.

var content: VBoxContainer
var _header_row: HBoxContainer


func _ready() -> void:
	Audio.set_music_context("menu")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_background()
	_build_layout()


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.color = Ui.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var falling := FallingBg.new()
	falling.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(falling)
	falling.populate(10)
	if not bool(SaveManager.setting("effects", true)):
		falling.speed_scale = 0.0

	var vignette := ColorRect.new()
	vignette.color = Color(0.02, 0.04, 0.09, 0.35)
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)


func _build_layout() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_right", 48)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)

	_header_row = HBoxContainer.new()
	_header_row.add_theme_constant_override("separation", 12)
	column.add_child(_header_row)

	var back := Ui.button("‹  BACK", 18, false, 150)
	back.custom_minimum_size = Vector2(150, 44)
	back.pressed.connect(_go_back)
	_header_row.add_child(back)

	var grow := Control.new()
	grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header_row.add_child(grow)

	var title := Ui.label(_screen_title(), 20, Ui.MUTED)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_header_row.add_child(title)

	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(content)

	_build_content()


## Override in each screen.
func _build_content() -> void:
	pass


## Override to change the small header caption.
func _screen_title() -> String:
	return Branding.FULL_NAME.to_upper()


func _go_back() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _scene(path: String) -> void:
	get_tree().change_scene_to_file(path)
