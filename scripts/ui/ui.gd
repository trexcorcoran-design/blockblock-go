class_name Ui
extends RefCounted

## Shared visual language: palette, styled panels, labels and buttons.
## Keeping this in one place makes the whole game look consistent and lets
## future skins be introduced by editing a single file.

const BG := Color("0b1020")
const BG_DEEP := Color("070b16")
const PANEL := Color("131b2e")
const PANEL_LIGHT := Color("1b2740")
const PANEL_HOVER := Color("223354")
const TEXT := Color("e8eef7")
const MUTED := Color("a9b8cf")
const SECTION := Color("7dd3fc")
const ACCENT := Color("38bdf8")
const ACCENT_DARK := Color("0e7490")
const GOLD := Color("fbbf24")
const GOOD := Color("4ade80")
const BAD := Color("f87171")
const PURPLE := Color("a78bfa")
const ORANGE := Color("fb923c")


static func style(bg: Color, radius: int = 10, border: Color = Color(0, 0, 0, 0), border_width: int = 0, margin: int = 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin
	sb.content_margin_bottom = margin
	if border_width > 0:
		sb.border_width_left = border_width
		sb.border_width_right = border_width
		sb.border_width_top = border_width
		sb.border_width_bottom = border_width
		sb.border_color = border
	return sb


static func panel(bg: Color = PANEL, radius: int = 12, margin: int = 14) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(bg, radius, Color(1, 1, 1, 0.08), 1, margin))
	return p


## Input-field style shared by text boxes and dropdowns so focus is obvious.
static func field_style(focus: bool = false, margin: int = 10) -> StyleBoxFlat:
	if focus:
		return style(PANEL_LIGHT, 8, ACCENT, 2, margin)
	return style(PANEL_LIGHT, 8, Color(1, 1, 1, 0.24), 1, margin)


static func label(text: String, size: int = 20, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Small uppercase caption used above groups of controls or rows.
static func section(text: String, size: int = 13) -> Label:
	return label(text, size, SECTION)


static func wrapped(text: String, size: int = 18, color: Color = MUTED) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(520, 0)
	return l


static func button(text: String, size: int = 22, primary: bool = true, min_width: int = 340) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_width, 52)
	b.add_theme_font_size_override("font_size", size)
	if primary:
		b.add_theme_color_override("font_color", Color("04121a"))
		b.add_theme_color_override("font_hover_color", Color("04121a"))
		b.add_theme_color_override("font_pressed_color", Color("04121a"))
		b.add_theme_color_override("font_focus_color", Color("04121a"))
		b.add_theme_stylebox_override("normal", style(ACCENT, 10, Color(1, 1, 1, 0.35), 1, 12))
		b.add_theme_stylebox_override("hover", style(ACCENT.lightened(0.18), 10, Color(1, 1, 1, 0.6), 1, 12))
		b.add_theme_stylebox_override("pressed", style(ACCENT.darkened(0.15), 10, Color(0, 0, 0, 0.25), 1, 12))
		b.add_theme_stylebox_override("focus", style(ACCENT, 10, Color(1, 1, 1, 0.85), 2, 12))
	else:
		b.add_theme_color_override("font_color", TEXT)
		b.add_theme_color_override("font_hover_color", TEXT)
		b.add_theme_color_override("font_pressed_color", TEXT)
		b.add_theme_color_override("font_focus_color", TEXT)
		b.add_theme_stylebox_override("normal", style(PANEL_LIGHT, 10, Color(1, 1, 1, 0.16), 1, 12))
		b.add_theme_stylebox_override("hover", style(PANEL_HOVER, 10, SECTION, 1, 12))
		b.add_theme_stylebox_override("pressed", style(PANEL, 10, ACCENT, 1, 12))
		b.add_theme_stylebox_override("focus", style(PANEL_LIGHT, 10, ACCENT, 2, 12))
	return b


## Destructive action button (clearing data and the like): red-outlined, never
## styled as the primary action on a screen.
static func danger_button(text: String, size: int = 16, min_width: int = 220) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_width, 40)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", BAD)
	b.add_theme_color_override("font_hover_color", Color("fecaca"))
	b.add_theme_color_override("font_pressed_color", BAD)
	b.add_theme_color_override("font_focus_color", BAD)
	b.add_theme_stylebox_override("normal", style(Color("2a1520"), 10, Color(BAD, 0.45), 1, 10))
	b.add_theme_stylebox_override("hover", style(Color("3d1c29"), 10, BAD, 1, 10))
	b.add_theme_stylebox_override("pressed", style(Color("1f1018"), 10, BAD, 1, 10))
	b.add_theme_stylebox_override("focus", style(Color("2a1520"), 10, Color("fecaca"), 2, 10))
	return b


static func vbox(separation: int = 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", separation)
	return v


static func hbox(separation: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", separation)
	return h


static func spacer(height: int = 12) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	return c


static func title(text: String, size: int = 54, color: Color = TEXT) -> Label:
	var l := label(text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## 1234567 -> "1,234,567"
static func fmt(n: int) -> String:
	var s := str(maxi(n, 0))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return out


## Seconds -> "01:23" or "1:02:03".
static func clock(seconds: float) -> String:
	var total := maxi(int(seconds), 0)
	var h := total / 3600
	var m := (total % 3600) / 60
	var s := total % 60
	if h > 0:
		return "%d:%02d:%02d" % [h, m, s]
	return "%02d:%02d" % [m, s]


static func stat_row(parent: Container, key: String, value: String, value_color: Color = TEXT) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var k := label(key, 16, MUTED)
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(k)
	var v := label(value, 16, value_color)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
