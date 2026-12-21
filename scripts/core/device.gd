class_name Device
extends RefCounted

## Platform and input-mode detection.
##
## The same build logic ships to Windows and Android. Only the control layer
## and layout differ, and the rules never do: both platforms run the identical
## gameplay scripts.

## Player preference stored in the save file: "auto", "touch" or "keyboard".
const PREF_KEY := "touch_controls"


static func is_mobile() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("mobile")


static func has_touchscreen() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if DisplayServer.is_touchscreen_available():
		return true
	return is_mobile()


## True when the on-screen control layer should be shown.
static func touch_ui() -> bool:
	var pref := "auto"
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		var sm := tree.root.get_node_or_null("SaveManager")
		if sm != null:
			pref = str(sm.call("setting", PREF_KEY, "auto"))
	if pref == "touch":
		return true
	if pref == "keyboard":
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
