class_name Device
extends RefCounted

## Platform and input-mode detection.
##
## The same build logic ships to Windows and Android. Only the control layer
## and layout differ, and the rules never do: both platforms run the identical
## gameplay scripts.

## Player preference stored in the save file: "auto", "touch" or "keyboard".
## "auto" is the default: show the on-screen layer only when a touchscreen is
## detected, so phones get buttons and desktops stay clean until asked.
const PREF_KEY := "touch_controls"
const PREF_AUTO := "auto"
const PREF_TOUCH := "touch"
const PREF_KEYBOARD := "keyboard"
const PREFS: Array[String] = [PREF_AUTO, PREF_TOUCH, PREF_KEYBOARD]


## Clamps any stored preference value to a known mode; missing or junk values
## fall back to auto-detection.
static func normalized_pref(value: Variant) -> String:
	var text := str(value) if typeof(value) == TYPE_STRING else ""
	if PREFS.has(text):
		return text
	return PREF_AUTO


static func is_mobile() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("mobile")


## Browser touch probe result cached after the first call: hardware does not
## change mid-session, and the JavaScript round-trip is far too costly to run
## from layout/HUD code every frame.
static var _web_touch_cache := -1


static func has_touchscreen() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if DisplayServer.is_touchscreen_available():
		return true
	if is_mobile():
		return true
	# In a browser the engine does not report a phone/tablet as "mobile", so ask
	# the browser whether the device has touch input (phones, tablets, touch
	# laptops) or a coarse primary pointer. Desktops with a mouse answer false.
	if OS.has_feature("web") and Engine.has_singleton("JavaScriptBridge"):
		if _web_touch_cache >= 0:
			return _web_touch_cache == 1
		var bridge := Engine.get_singleton("JavaScriptBridge")
		var answer: Variant = bridge.call("eval",
			"(navigator.maxTouchPoints || 0) > 0 || 'ontouchstart' in window || "
			+ "(window.matchMedia && window.matchMedia('(pointer: coarse)').matches)")
		var found := false
		if typeof(answer) == TYPE_BOOL:
			found = bool(answer)
		elif typeof(answer) == TYPE_INT or typeof(answer) == TYPE_FLOAT:
			found = float(answer) != 0.0
		_web_touch_cache = 1 if found else 0
		return found
	return false


## True when the on-screen control layer should be shown.
static func touch_ui() -> bool:
	var pref := PREF_AUTO
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		var sm := tree.root.get_node_or_null("SaveManager")
		if sm != null:
			pref = normalized_pref(sm.call("setting", PREF_KEY, PREF_AUTO))
	if pref == PREF_TOUCH:
		return true
	if pref == PREF_KEYBOARD:
		return false
	return has_touchscreen()


static func short_platform() -> String:
	if OS.has_feature("android"):
		return "Android"
	if OS.has_feature("ios"):
		return "iOS"
	if OS.has_feature("windows"):
		return "Windows"
	if OS.has_feature("linux"):
		return "Linux"
	if OS.has_feature("macos"):
		return "macOS"
	if OS.has_feature("web"):
		return "Web"
	return "Desktop"
