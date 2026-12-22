class_name ClassicView
extends Control

## Original retro-space renderer for Classic Edition.
##
## This is NOT a reproduction of any commercial game's screen. It uses its own
## layout, palette, block bevels and background so the mode has a distinct
## visual identity while keeping the classic-inspired rules (no hold, no wall
## kicks, fixed gravity table, six-digit score).
##
## Everything is drawn procedurally at 256 x 240 and scaled up by SCALE, so the
## game needs no image assets.

const W := 256
const H := 240
const SCALE := 3

const PF_X := 88
const PF_Y := 30
const PF_W := 80
const PF_H := 160
const CELL := 8

## Original piece palette (independent of any existing commercial game).
const PIECE_COLORS := {
	"I": Color("22d3ee"),
	"J": Color("6366f1"),
	"L": Color("f59e0b"),
	"O": Color("a3e635"),
	"S": Color("ec4899"),
	"T": Color("a78bfa"),
	"Z": Color("fb7185"),
}

const BG := Color("070b16")
const GRID := Color("131d33")
const PANEL := Color("0d1526")
const PANEL_EDGE := Color("223354")
const TEXT := Color("e8eef7")
const MUTED := Color("93a2b8")
const ACCENT := Color("38bdf8")
const GOLD := Color("fbbf24")
const DANGER := Color("f87171")

## 7-pixel-tall pixel font. The same generic glyphs are used everywhere.
const FONT_MAIN := {
	"A": ["0111110", "1100011", "1100011", "1111111", "1100011", "1100011", "1100011"],
	"B": ["1111110", "1100011", "1100011", "1111110", "1100011", "1100011", "1111110"],
	"C": ["0111110", "1100011", "1100000", "1100000", "1100000", "1100011", "0111110"],
	"D": ["1111110", "1100011", "1100011", "1100011", "1100011", "1100011", "1111110"],
	"E": ["1111111", "1100000", "1100000", "1111110", "1100000", "1100000", "1111111"],
	"F": ["1111111", "1100000", "1100000", "1111110", "1100000", "1100000", "1100000"],
	"G": ["0111110", "1100011", "1100000", "1101111", "1100011", "1100011", "0111110"],
	"H": ["1100011", "1100011", "1100011", "1111111", "1100011", "1100011", "1100011"],
	"I": ["111111", "001100", "001100", "001100", "001100", "001100", "111111"],
	"J": ["0011111", "0000110", "0000110", "0000110", "1100110", "1100110", "0111100"],
	"K": ["1100011", "1100110", "1101100", "1111000", "1101100", "1100110", "1100011"],
	"L": ["1100000", "1100000", "1100000", "1100000", "1100000", "1100000", "1111111"],
	"M": ["1100011", "1110111", "1111111", "1111111", "1101011", "1100011", "1100011"],
	"N": ["1100011", "1110011", "1111011", "1111111", "1101111", "1100111", "1100011"],
	"O": ["0111110", "1100011", "1100011", "1100011", "1100011", "1100011", "0111110"],
	"P": ["1111110", "1100011", "1100011", "1111110", "1100000", "1100000", "1100000"],
	"Q": ["0111110", "1100011", "1100011", "1100011", "1101011", "1100110", "0111101"],
	"R": ["1111110", "1100011", "1100011", "1111110", "1101100", "1100110", "1100011"],
	"S": ["0111110", "1100011", "1100000", "0111110", "0000011", "1100011", "0111110"],
	"T": ["1111111", "0111110", "0011100", "0011100", "0011100", "0011100", "0011100"],
	"U": ["1100011", "1100011", "1100011", "1100011", "1100011", "1100011", "0111110"],
	"V": ["1100011", "1100011", "1100011", "1100011", "1100011", "0111110", "0011100"],
	"W": ["1100011", "1100011", "1101011", "1111111", "1111111", "1110111", "1100011"],
	"X": ["1100011", "1100011", "0111110", "0011100", "0111110", "1100011", "1100011"],
	"Y": ["1100011", "1100011", "0111110", "0011100", "0011100", "0011100", "0011100"],
	"Z": ["1111111", "0000111", "0001110", "0011100", "0111000", "1110000", "1111111"],
	"0": ["0111110", "1100011", "1100111", "1101011", "1110011", "1100011", "0111110"],
	"1": ["0011100", "0111100", "0011100", "0011100", "0011100", "0011100", "0111110"],
	"2": ["0111110", "1100011", "0000011", "0001110", "0111000", "1100000", "1111111"],
	"3": ["1111110", "0000111", "0000111", "0111110", "0000111", "0000111", "1111110"],
	"4": ["0001110", "0011110", "0110110", "1100110", "1111111", "0000110", "0000110"],
	"5": ["1111111", "1100000", "1111110", "0000011", "0000011", "1100011", "0111110"],
	"6": ["0111110", "1100000", "1100000", "1111110", "1100011", "1100011", "0111110"],
	"7": ["1111111", "0000011", "0000110", "0001100", "0011000", "0011000", "0011000"],
	"8": ["0111110", "1100011", "1100011", "0111110", "1100011", "1100011", "0111110"],
	"9": ["0111110", "1100011", "1100011", "0111111", "0000011", "0000011", "0111110"],
	"-": ["0000", "0000", "0000", "1111", "1111", "0000", "0000"],
	"+": ["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
	".": ["00", "00", "00", "00", "00", "00", "11"],
	":": ["00", "11", "11", "00", "11", "11", "00"],
	"/": ["0000011", "0000110", "0001100", "0011000", "0110000", "1100000", "1000000"],
	"!": ["11", "11", "11", "11", "11", "00", "11"],
	">": ["1000000", "1100000", "1110000", "1111000", "1110000", "1100000", "1000000"],
	"%": ["1100011", "1100110", "0001100", "0011000", "0110000", "1100110", "0000011"],
}

## Smaller 5-pixel heading font for secondary labels.
const FONT_SMALL := {
	"A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
	"B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
	"C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
	"D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
	"E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
	"F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
	"H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
	"I": ["111", "010", "010", "010", "010", "010", "111"],
	"L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
	"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
	"N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
	"R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
	"V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
	"Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
}

# State supplied by GameScreen each frame.
var board: Board
var piece_blocks: Array[Vector2i] = []
var piece_type := ""
var next_type := ""
var level := 0
var lines := 0
var score := 0
var best_score := 10000
var stats: Dictionary = {}
var clearing_rows: Array[int] = []
var clear_pass := -1
var curtain_row := -1
var flash := false

## Overflow glitch state (the classic "beyond the limit" spectacle, rendered
## in this game's own visual language).
var crash := false
var crash_frame := 0

## Cached layers: the background never changes, the stack only changes on a
## lock/clear, the HUD only on stats/score changes and the active piece only
## when it moves. This keeps the browser canvas cheap on classic too.
var _c: CanvasItem
var _bg_layer: _Layer
var _stack_layer: _Layer
var _piece_layer: _Layer
var _hud_layer: _Layer
var _fx_layer: _Layer
var _block_colors: Dictionary = {}
var _first_sync := true
var _sig_board := -1
var _sig_clear_pass := -2
var _sig_clearing: Array = []
var _sig_piece_type := "\u0000"
var _sig_piece_blocks: Array = []
var _sig_next := "\u0000"
var _sig_level := -1
var _sig_lines := -1
var _sig_score := -1
var _sig_best := -1
var _sig_stats: Dictionary = {}
var _sig_flash := false
var _sig_curtain := -2
var _sig_crash := false
var _sig_crash_frame := -1


class _Layer extends Control:
	var view
	var kind := 0

	func _draw() -> void:
		if view != null:
			view._paint(self, kind)


func _ready() -> void:
	custom_minimum_size = Vector2(W * SCALE, H * SCALE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_c = self
	for piece in PIECE_COLORS.keys():
		var color: Color = PIECE_COLORS[piece]
		_block_colors[piece] = [
			color.darkened(0.5), color, color.lightened(0.45), color.darkened(0.28)
		]
	_bg_layer = _add_layer(0)
	_stack_layer = _add_layer(1)
	_piece_layer = _add_layer(2)
	_hud_layer = _add_layer(3)
	_fx_layer = _add_layer(4)


func _add_layer(kind: int) -> _Layer:
	var layer := _Layer.new()
	layer.view = self
	layer.kind = kind
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.position = Vector2.ZERO
	layer.size = Vector2(W * SCALE, H * SCALE)
	add_child(layer)
	return layer


## Called after GameScreen has filled in the state fields. Each layer is only
## queued for redraw when its own slice of state changed.
func sync() -> void:
	if _bg_layer == null:
		return
	var first := _first_sync
	_first_sync = false
	if first:
		_bg_layer.queue_redraw()

	var board_sig := board.cell_signature() if board != null else 0
	if first or board_sig != _sig_board or clear_pass != _sig_clear_pass \
			or clearing_rows != _sig_clearing:
		_sig_board = board_sig
		_sig_clear_pass = clear_pass
		_sig_clearing = clearing_rows.duplicate()
		_stack_layer.queue_redraw()

	if first or piece_type != _sig_piece_type or piece_blocks != _sig_piece_blocks:
		_sig_piece_type = piece_type
		_sig_piece_blocks = piece_blocks.duplicate()
		_piece_layer.queue_redraw()

	var stats_changed: bool = first or stats != _sig_stats
	if first or next_type != _sig_next or level != _sig_level or lines != _sig_lines \
			or score != _sig_score or best_score != _sig_best or stats_changed:
		_sig_next = next_type
		_sig_level = level
		_sig_lines = lines
		_sig_score = score
		_sig_best = best_score
		if stats_changed:
			_sig_stats = stats.duplicate()
		_hud_layer.queue_redraw()

	if first or flash != _sig_flash or curtain_row != _sig_curtain \
			or crash != _sig_crash or crash_frame != _sig_crash_frame:
		_sig_flash = flash
		_sig_curtain = curtain_row
		_sig_crash = crash
		_sig_crash_frame = crash_frame
		_fx_layer.queue_redraw()


func _paint(layer: CanvasItem, kind: int) -> void:
	_c = layer
	match kind:
		0:
			_draw_background()
		1:
			_draw_stack()
		2:
			_draw_piece()
		3:
			_draw_hud()
		_:
			_draw_fx()


func _draw_fx() -> void:
	if flash:
		_rect(0, 0, W, H, Color(1, 1, 1, 0.72))
	if curtain_row > 0:
		_draw_curtain()
	if crash:
		_draw_crash()


# --------------------------------------------------------------- primitives

func _rect(x: float, y: float, w: float, h: float, color: Color) -> void:
	_c.draw_rect(Rect2(x * SCALE, y * SCALE, w * SCALE, h * SCALE), color)


func _rect_color(rect: Rect2, color: Color) -> void:
	_c.draw_rect(Rect2(rect.position * SCALE, rect.size * SCALE), color)


# ------------------------------------------------------------------- text

func _text_width(text: String, small: bool) -> int:
	var glyphs: Dictionary = FONT_SMALL if small else FONT_MAIN
	var w := 0
	for i in range(text.length()):
		var ch := text[i]
		if ch == " ":
			w += 3 if small else 4
			continue
		if not glyphs.has(ch):
			continue
		w += (glyphs[ch] as Array)[0].length() + 1
	return maxi(w - 1, 0)


func _draw_glyph(x: int, y: int, rows: Array, color: Color) -> void:
	for ry in range(rows.size()):
		var row: String = rows[ry]
		var rx := 0
		while rx < row.length():
			if row[rx] == "1":
				var run := 0
				while rx + run < row.length() and row[rx + run] == "1":
					run += 1
				_rect(x + rx, y + ry, run, 1, color)
				rx += run
			else:
				rx += 1


func _text(x: float, y: float, text: String, color: Color, small := false, align := HORIZONTAL_ALIGNMENT_LEFT, box_width := -1.0) -> void:
	var tw := _text_width(text, small)
	var px := x
	if box_width > 0.0 and align == HORIZONTAL_ALIGNMENT_CENTER:
		px = x + (box_width - tw) * 0.5
	elif box_width > 0.0 and align == HORIZONTAL_ALIGNMENT_RIGHT:
		px = x + box_width - tw
	var glyphs: Dictionary = FONT_SMALL if small else FONT_MAIN
	var cx := int(round(px))
	for i in range(text.length()):
		var ch := text[i]
		if ch == " ":
			cx += 3 if small else 4
			continue
		if not glyphs.has(ch):
			continue
		var rows: Array = glyphs[ch]
		_draw_glyph(cx, int(y), rows, color)
		cx += rows[0].length() + 1


# ------------------------------------------------------------------ sprites

## Original beveled block: dark outline, body colour, light top-left edge and
## shaded bottom-right edge. Cells sit flush so stacks read as solid shapes.
## Colours are precomputed once in _ready so drawing never calls lightened().
func _draw_block(x: float, y: float, piece: String, pitch: float = CELL) -> void:
	var shades: Array = _block_colors.get(piece, [])
	var dark: Color
	var c: Color
	var light: Color
	var shade: Color
	if shades.is_empty():
		c = Color("94a3b8")
		dark = c.darkened(0.5)
		light = c.lightened(0.45)
		shade = c.darkened(0.28)
	else:
		dark = shades[0]
		c = shades[1]
		light = shades[2]
		shade = shades[3]
	var size := pitch
	_rect(x, y, size, size, dark)
	_rect(x + 1, y + 1, size - 2, size - 2, c)
	_rect(x + 1, y + 1, size - 2, 1, light)
	_rect(x + 1, y + 1, 1, size - 2, light)
	_rect(x + 1, y + size - 2, size - 2, 1, shade)
	_rect(x + size - 2, y + 1, 1, size - 2, shade)


func _draw_piece_icon(origin: Vector2, orientation: int, pitch: float, type_override := "") -> void:
	var offsets := Tetromino.nes_blocks(orientation)
	var type := type_override if type_override != "" else Tetromino.nes_type(orientation)
	var min_x := 99
	var max_x := -99
	var min_y := 99
	var max_y := -99
	for b in offsets:
		min_x = mini(min_x, b.x)
		max_x = maxi(max_x, b.x)
		min_y = mini(min_y, b.y)
		max_y = maxi(max_y, b.y)
	var pw := (max_x - min_x + 1) * pitch
	var ph := (max_y - min_y + 1) * pitch
	var ox := origin.x - pw * 0.5
	var oy := origin.y - ph * 0.5
	for b in offsets:
		_draw_block(ox + (b.x - min_x) * pitch, oy + (b.y - min_y) * pitch, type, pitch)


# ------------------------------------------------------------------- layers

func _draw_background() -> void:
	_rect(0, 0, W, H, BG)

	# Subtle vertical grid.
	for gx in range(0, W + 1, 16):
		_rect(gx, 0, 1, H, GRID)
	for gy in range(0, H + 1, 16):
		_rect(0, gy, W, 1, GRID.darkened(0.35))

	# Deterministic starfield.
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xB10C4F
	for i in range(70):
		var sx := rng.randi_range(0, W - 1)
		var sy := rng.randi_range(0, H - 1)
		var bright := rng.randf()
		var c := Color(0.6, 0.75, 1.0, 0.18 + bright * 0.45)
		_rect(sx, sy, 1, 1, c)

	# Soft glow behind the field.
	_rect(PF_X - 10, PF_Y - 14, PF_W + 20, PF_H + 28, Color(0.22, 0.74, 0.97, 0.05))


func _draw_stack() -> void:
	# Frame: 1px dark outline, 2px accent border, 1px dark inset.
	_rect(PF_X - 4, PF_Y - 4, PF_W + 8, PF_H + 8, Color("050810"))
	_rect(PF_X - 3, PF_Y - 3, PF_W + 6, PF_H + 6, ACCENT.darkened(0.35))
	_rect(PF_X - 1, PF_Y - 1, PF_W + 2, PF_H + 2, Color("050810"))
	_rect(PF_X, PF_Y, PF_W, PF_H, Color("050a14"))

	if board == null:
		return

	# Subtle column guides inside the otherwise empty field.
	for gx in range(1, board.width):
		_rect(PF_X + gx * CELL, PF_Y, 1, PF_H, Color(1, 1, 1, 0.03))

	for y in range(board.height):
		var is_clearing := y in clearing_rows and clear_pass >= 0
		for x in range(board.width):
			if is_clearing and mini(x, board.width - 1 - x) >= 4 - clear_pass:
				continue
			var c: int = board.cells[y][x]
			if c >= 0:
				_draw_block(PF_X + x * CELL, PF_Y + y * CELL, Tetromino.type_from_color(c))

	if clear_pass >= 0:
		# Bright sweep over the rows being cleared, so the animation reads as
		# an energy discharge rather than a grid being wiped.
		for row in clearing_rows:
			var py := PF_Y + int(row) * CELL
			var pulse := 0.25 + 0.2 * float(clear_pass % 2)
			_rect(PF_X, py, PF_W, CELL, Color(1, 1, 1, pulse))


func _draw_piece() -> void:
	if board == null or piece_type == "":
		return
	for b in piece_blocks:
		if b.y >= 0 and b.y < board.height and b.x >= 0 and b.x < board.width:
			_draw_block(PF_X + b.x * CELL, PF_Y + b.y * CELL, piece_type)


func _draw_hud() -> void:
	# Mode banner above the field.
	_panel(88, 8, 80, 16)
	_text(88, 12, "CLASSIC", GOLD, false, HORIZONTAL_ALIGNMENT_CENTER, 80)

	# LINES bar below the field.
	_panel(88, 196, 80, 18)
	_text(92, 200, "LINES", MUTED, true)
	_text(168, 200, "%03d" % mini(maxi(lines, 0), 999), TEXT, true, HORIZONTAL_ALIGNMENT_RIGHT)

	# Left column: score, best, level.
	_panel(6, 30, 74, 160)
	_text(10, 36, "SCORE", MUTED, true)
	_text(10, 44, "%06d" % clampi(score, 0, 999999), GOLD)
	_text(10, 66, "BEST", MUTED, true)
	_text(10, 74, "%06d" % clampi(best_score, 0, 999999), TEXT)
	_text(10, 96, "LEVEL", MUTED, true)
	_text(10, 104, "%02d" % maxi(level, 0), ACCENT)

	# Right column: next piece.
	_panel(176, 30, 74, 62)
	_text(180, 36, "NEXT", MUTED, true)
	if next_type != "":
		_draw_piece_icon(Vector2(213, 64), int(Tetromino.NES_SPAWN_ID.get(next_type, 2)), 7.0, next_type)

	# Right column: piece statistics.
	_panel(176, 98, 74, 114)
	_text(180, 104, "PIECES", MUTED, true)
	var row := 0
	for type in Tetromino.NES_STAT_ORDER:
		var oid := int(Tetromino.NES_SPAWN_ID[type])
		_draw_piece_icon(Vector2(193, 122 + row * 12), oid, 4.0, type)
		var count := int(stats.get(type, 0))
		_text(238, 119 + row * 12, "%03d" % mini(maxi(count, 0), 999), TEXT, true, HORIZONTAL_ALIGNMENT_RIGHT)
		row += 1


func _panel(x: float, y: float, w: float, h: float) -> void:
	_rect(x, y, w, h, Color("050810"))
	_rect(x + 1, y + 1, w - 2, h - 2, PANEL)
	_rect(x + 1, y + 1, w - 2, 1, PANEL_EDGE)
	_rect(x + 1, y + 1, 1, h - 2, PANEL_EDGE)


## Curtain wipe for the end of a run. Uses the panel colour with a bright
## leading edge instead of copying any existing game's transition.
func _draw_curtain() -> void:
	var rows := mini(curtain_row, 20)
	var height := float(CELL) * rows
	_rect(PF_X, PF_Y, PF_W, height, Color(0.05, 0.08, 0.14, 0.96))
	if rows > 0 and rows < 20:
		_rect(PF_X, PF_Y + height - 1, PF_W, 1, ACCENT)


## Overflow glitch: the run has outlived the game's counter. This is this
## game's own visual effect, not a copy of any specific machine's failure.
func _draw_crash() -> void:
	var phase := int(crash_frame / 5)
	var colors: Array[Color] = [
		PIECE_COLORS["I"], PIECE_COLORS["T"], PIECE_COLORS["Z"],
		PIECE_COLORS["O"], GOLD, ACCENT,
	]
	if crash_frame < 90:
		for i in range(24):
			var h: int = int(hash(Vector2i(i * 13 + 5, phase)))
			var bx: int = abs(h) % 32
			var by: int = abs(h >> 7) % 30
			var bw: int = 1 + abs(h >> 15) % 4
			var bh: int = 1 + abs(h >> 19) % 3
			_rect(bx * 8, by * 8, bw, bh, colors[abs(h >> 11) % colors.size()])
		if crash_frame % 12 < 6:
			_text(70, 112, "OVERFLOW", DANGER, false)
	elif crash_frame < 150:
		_rect(0, 0, W, H, Color("050810"))
		for i in range(5):
			var y := (int(hash(Vector2i(i, phase))) % H + H) % H
			_rect(0, y, W, 2, colors[i % colors.size()])
		_text(88, 112, "SIGNAL LOST", MUTED, true)
	else:
		_rect(0, 0, W, H, Color("050810"))
