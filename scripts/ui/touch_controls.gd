class_name TouchControls
extends Control

## On-screen control layer for touch devices.
##
## Design notes:
##  * Multi-touch is tracked by hand (InputEventScreenTouch index → button)
##    instead of relying on Control mouse emulation, so holding "left" while
##    tapping "rotate" works.
##  * Mouse clicks and drags drive the same buttons, so the Android layout can
##    be tested on a desktop (Settings → On-screen controls → Always on).
##  * Buttons drive the normal input actions, so gameplay, rebinding and the
##    Classic/Champions rule differences are untouched.
##  * One-shot actions are held for a short window. Pressing and releasing in
##    the same event would make `is_action_just_pressed()` false.
##  * Rects are recomputed from the control size, so the layout follows the
##    viewport in both portrait and landscape.

signal pause_pressed

const PAD := 14.0
const GAP := 10.0
const HOLD_TIME := 0.08
## Mouse input shares the touch bookkeeping under a fixed pseudo-index.
const MOUSE_ID := -1

const FILL := Color(0.06, 0.10, 0.19, 0.58)
const FILL_DOWN := Color(0.14, 0.55, 0.78, 0.72)
const EDGE := Color(1, 1, 1, 0.16)
const EDGE_DOWN := Color(0.55, 0.90, 1.0, 0.95)
const INK := Color(0.86, 0.92, 1.0, 0.92)
const INK_DOWN := Color(1, 1, 1, 1.0)

var mode := "champions"

var _buttons: Array = []
var _active := {}          # touch index -> action
var _down := {}            # action -> true while a finger holds it
var _tap_timers := {}      # action -> seconds until release
var _font: Font
var _layout_size := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 10
	# The project ships no custom font; glyphs come from the engine's built-in
	# UI font so there is no third-party media asset to license or miss.
	_font = get_theme_default_font()
	if _font == null:
		_font = ThemeDB.fallback_font
	resized.connect(_on_resized)
	call_deferred("_build_layout")
	set_process(true)


func _on_resized() -> void:
	_build_layout()
	queue_redraw()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT,
			NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_VISIBILITY_CHANGED]:
		release_all()


func release_all() -> void:
	for action in _down.keys():
		Input.action_release(action)
	for action in _tap_timers.keys():
		Input.action_release(action)
	_down.clear()
	_tap_timers.clear()
	_active.clear()
	queue_redraw()


# ------------------------------------------------------------------ layout

func _btn(action: String, rect: Rect2, glyph: String) -> Dictionary:
	return {"action": action, "rect": rect, "glyph": glyph}


func _build_layout() -> void:
	if _layout_size == size and not _buttons.is_empty():
		return
	_layout_size = size
	_buttons.clear()
	var s := size
	var b := clampf(minf(s.x, s.y) * 0.125, 62.0, 118.0)
	var wide_h := b * 0.66
	var bottom := s.y - PAD - 6.0

	# Left cluster: move + soft drop.
	var lx := PAD + 6.0
	var low_y := bottom - b
	_buttons.append(_btn("move_left", Rect2(lx, low_y, b, b), "left"))
	_buttons.append(_btn("move_right", Rect2(lx + b + GAP, low_y, b, b), "right"))
	_buttons.append(_btn("soft_drop",
		Rect2(lx, low_y - wide_h - GAP, b * 2.0 + GAP, wide_h),
		"hard" if mode == "impossible" else "soft"))

	# Right cluster: rotate, plus hold/hard drop in Champions only.
	var rx := s.x - PAD - 6.0 - b
	_buttons.append(_btn("rotate_cw", Rect2(rx, low_y, b, b), "rotate"))
	if mode != "classic":
		_buttons.append(_btn("hold", Rect2(rx - b - GAP, low_y, b, b), "hold"))
		_buttons.append(_btn("hard_drop",
			Rect2(rx - b - GAP, low_y - wide_h - GAP, b * 2.0 + GAP, wide_h), "hard"))

	# Pause, top-right, always reachable.
	var pb := clampf(b * 0.52, 40.0, 56.0)
	_buttons.append(_btn("pause", Rect2(s.x - PAD - pb, PAD, pb, pb), "pause"))
	queue_redraw()


func _process(delta: float) -> void:
	if _tap_timers.is_empty():
		return
	for action in _tap_timers.keys():
		_tap_timers[action] -= delta
		if _tap_timers[action] <= 0.0:
			Input.action_release(action)
			_tap_timers.erase(action)
			_down.erase(action)
	queue_redraw()


func _hit(pos: Vector2) -> Dictionary:
	for b in _buttons:
		if (b["rect"] as Rect2).has_point(pos):
			return b
	return {}


# ------------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_press_at(touch.index, touch.position)
		else:
			_release_at(touch.index)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		_drag_to(drag.index, drag.position)
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index != MOUSE_BUTTON_LEFT:
			return
		# Android may emulate mouse events from touches; the touch branch above
		# already owns those, so only react to a real mouse here.
		if mouse.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if mouse.pressed:
			_press_at(MOUSE_ID, mouse.position)
		else:
			_release_at(MOUSE_ID)
	elif event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if motion.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if not (motion.button_mask & MOUSE_BUTTON_MASK_LEFT):
			return
		_drag_to(MOUSE_ID, motion.position)


func _press_at(index: int, global_pos: Vector2) -> void:
	var b := _hit(_to_local(global_pos))
	if b.is_empty():
		return
	_active[index] = str(b["action"])
	_press(str(b["action"]))
	get_viewport().set_input_as_handled()
	queue_redraw()


func _release_at(index: int) -> void:
	if not _active.has(index):
		return
	var action := str(_active[index])
	_active.erase(index)
	_release(action)
	get_viewport().set_input_as_handled()
	queue_redraw()


func _drag_to(index: int, global_pos: Vector2) -> void:
	if not _active.has(index):
		return
	var current := str(_active[index])
	var b := _hit(_to_local(global_pos))
	var wanted := str(b.get("action", ""))
	if wanted == current or not _is_move_action(current) or not _is_move_action(wanted):
		return
	# Sliding a thumb (or a held mouse button) from one arrow to the other
	# swaps direction.
	_active[index] = wanted
	_release(current)
	_press(wanted)
	get_viewport().set_input_as_handled()
	queue_redraw()


func _to_local(pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * pos


func _is_move_action(action: String) -> bool:
	return action == "move_left" or action == "move_right"


func _is_tap(action: String) -> bool:
	return action == "rotate_cw" or action == "rotate_ccw" or action == "hard_drop" \
		or action == "hold" or action == "pause"


func _press(action: String) -> void:
	if action == "pause":
		# The pause button drives the screen directly. Pressing the input action
		# as well would toggle the game twice in the same frame.
		_down[action] = true
		_tap_timers[action] = HOLD_TIME
		pause_pressed.emit()
		return
	if _is_tap(action):
		_down[action] = true
		_tap_timers[action] = HOLD_TIME
		Input.action_press(action)
		return
	_down[action] = true
	Input.action_press(action)


func _release(action: String) -> void:
	_down.erase(action)
	if _tap_timers.has(action):
		return  # the timer owns the release
	Input.action_release(action)


# ------------------------------------------------------------------- paint

func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	_build_layout()
	for b in _buttons:
		var action := str(b["action"])
		_draw_button(b["rect"] as Rect2, str(b["glyph"]), _down.has(action))


func _draw_button(rect: Rect2, glyph: String, down: bool) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = FILL_DOWN if down else FILL
	style.border_color = EDGE_DOWN if down else EDGE
	style.set_border_width_all(2)
	var radius := int(minf(rect.size.x, rect.size.y) * 0.24)
	style.set_corner_radius_all(radius)
	draw_style_box(style, rect)

	var ink := INK_DOWN if down else INK
	var c := rect.get_center()
	var u := minf(rect.size.x, rect.size.y) * 0.26
	match glyph:
		"left":
			_arrow(c + Vector2(u * 0.35, 0), u, "left", ink)
		"right":
			_arrow(c + Vector2(-u * 0.35, 0), u, "right", ink)
		"soft":
			_arrow(c + Vector2(0, -u * 0.25), u * 0.9, "down", ink)
			draw_rect(Rect2(c.x - u * 1.1, c.y + u * 0.95, u * 2.2, u * 0.28), ink)
		"hard":
			_arrow(c + Vector2(0, -u * 0.85), u * 0.72, "down", ink)
			_arrow(c + Vector2(0, -u * 0.05), u * 0.72, "down", ink)
			draw_rect(Rect2(c.x - u * 1.15, c.y + u * 0.75, u * 2.3, u * 0.32), ink)
		"rotate":
			_rotate_icon(c, u, ink)
		"hold":
			_text(rect, "HOLD", 11 if rect.size.x < 90 else 13, ink)
		"pause":
			draw_rect(Rect2(c.x - u * 0.55, c.y - u, u * 0.38, u * 2.0), ink)
			draw_rect(Rect2(c.x + u * 0.17, c.y - u, u * 0.38, u * 2.0), ink)
		_:
			_text(rect, glyph.to_upper(), 12, ink)


func _arrow(tip: Vector2, size_u: float, dir: String, ink: Color) -> void:
	var points := PackedVector2Array()
	match dir:
		"left":
			points = PackedVector2Array([
				tip + Vector2(-size_u, 0),
				tip + Vector2(size_u * 0.75, -size_u),
				tip + Vector2(size_u * 0.75, size_u),
			])
		"right":
			points = PackedVector2Array([
				tip + Vector2(size_u, 0),
				tip + Vector2(-size_u * 0.75, -size_u),
				tip + Vector2(-size_u * 0.75, size_u),
			])
		_:
			points = PackedVector2Array([
				tip + Vector2(0, size_u),
				tip + Vector2(-size_u, -size_u * 0.75),
				tip + Vector2(size_u, -size_u * 0.75),
			])
	draw_colored_polygon(points, ink)


func _rotate_icon(c: Vector2, u: float, ink: Color) -> void:
	var radius := u * 1.05
	draw_arc(c, radius, deg_to_rad(40), deg_to_rad(320), 24, ink, maxf(2.0, u * 0.26))
	# Arrow head at the open end of the arc.
	var tip := c + Vector2(cos(deg_to_rad(40)), sin(deg_to_rad(40))) * radius
	var tangent := Vector2(-sin(deg_to_rad(40)), cos(deg_to_rad(40)))
	var normal := Vector2(cos(deg_to_rad(40)), sin(deg_to_rad(40)))
	draw_colored_polygon(PackedVector2Array([
		tip + tangent * u * 0.30,
		tip - tangent * u * 0.30 + normal * u * 0.55,
		tip - tangent * u * 0.30 - normal * u * 0.55,
	]), ink)


func _text(rect: Rect2, text: String, font_size: int, ink: Color) -> void:
	if _font == null:
		return
	var baseline := rect.position.y + rect.size.y * 0.5 + float(font_size) * 0.36
	draw_string(_font, Vector2(rect.position.x, baseline), text,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, font_size, ink)
