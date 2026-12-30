extends Screen

## Credits, licences and project information.
##
## Turns the previous "fan recreation" framing into an honest statement of
## independent development: what this build is, what it is not, and where every
## asset came from.

const CREDITS := [
	["GAME", Branding.FULL_NAME],
	["VERSION", Branding.VERSION],
	["DESIGN & CODE", "Independently developed in Godot 4"],
	["CLASSIC EDITION", Ruleset.REFERENCE],
	["CHAMPIONS EDITION RULES", "Modern competitive standard (SRS, 7-bag, hold, T-spins)"],
	["IMPOSSIBLE EDITION", "Modern rules with 10× gravity, a 0.12 s lock delay, 4 lock resets and a rising garbage row every 10 s — 50 lines to win"],
	["POWER-UP", "Multiplayer-only mode with modern rules and a rotating power-up after every line clear — Slow Motion, Score Surge, Laser Sweep and Top-Out Shield grow stronger with your cleared lines. Race to 20–50 lines (40 by default); top out and you lose"],
	["MULTIPLAYER", "2–8 players, race to 20–50 lines (40 by default); top out and you lose. Pass & Play on one device in every build; LAN over Wi-Fi in the Windows and Android apps. Line clears never send garbage to opponents"],
	["TOURNAMENT", "2–8 players, single elimination: random draw into a knockout bracket, first-round byes for odd counts, 1v1 bouts (two runs each in Pass & Play, two devices in LAN) and winners advance until one champion remains. Top out and you lose the bout at once. Played as Pass & Play or over LAN; results never touch solo records"],
	["MUSIC & SOUND", "Original score rendered by tools/make_music.py — calm menu theme, a pumped-up menu remix for Champions and Power-Up, 8-bit chiptune for Classic, intense darksynth for Impossible. Sound effects generated at runtime; no licensed audio"],
	["ART", "Procedural — every block and icon is drawn in code"],
	["UI FONT", "Godot's built-in UI font (Open Sans) — SIL Open Font License 1.1"],
	["ENGINE", "Godot Engine 4 (GDScript)"],
	["WEB VERSION", Branding.WEB_URL],
]


func _build_content() -> void:
	var heading := Ui.title("CREDITS", 40)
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

	var left := Ui.vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)

	var credits_panel := Ui.panel()
	left.add_child(credits_panel)
	var credits_box := Ui.vbox(4)
	credits_panel.add_child(credits_box)
	for pair in CREDITS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		credits_box.add_child(row)
		var k := Ui.label(pair[0], 13, Ui.MUTED)
		k.custom_minimum_size = Vector2(210, 0)
		row.add_child(k)
		var v := Ui.label(pair[1], 14, Ui.TEXT)
		v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)

	left.add_child(Ui.wrapped(
		"blockblockgo is an independent production. It is not affiliated with, sponsored by or "
		+ "endorsed by any commercial publisher, including The Tetris Company, and it contains no "
		+ "code, art, music or other assets from commercial falling-block products. \"Tetris\" is a "
		+ "trademark of its owner and is used here only to name the genre's history.",
		13, Ui.MUTED))

	var right := Ui.vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)

	var info_panel := Ui.panel()
	right.add_child(info_panel)
	var info_box := Ui.vbox(6)
	info_panel.add_child(info_box)
	info_box.add_child(Ui.label("CLASSIC EDITION — HOW IT PLAYS", 14, Ui.GOLD))
	info_box.add_child(Ui.wrapped(
		"Classic Edition uses this game's own fixed-gravity rules, art and effects. It is "
		+ "inspired by the early years of the genre and is not a reproduction of any specific "
		+ "commercial release.",
		14, Ui.TEXT))

	for note in Ruleset.NOTES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		info_box.add_child(row)
		var dot := Ui.label("•", 14, Ui.GOLD)
		row.add_child(dot)
		var text := Ui.label(note, 13, Ui.MUTED)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)

	info_box.add_child(Ui.spacer(6))
	var play := Ui.button("PLAY THE CLASSIC EDITION", 17, false, 320)
	play.pressed.connect(func() -> void:
		GameScreen.start_mode = "classic"
		_scene("res://scenes/game.tscn"))
	info_box.add_child(play)
