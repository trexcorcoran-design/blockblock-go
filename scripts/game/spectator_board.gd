class_name SpectatorBoard
extends VBoxContainer

## Read-only live view of one LAN tournament player's board. Waiting and
## eliminated players see these side by side to watch the match in progress.
## The card polls the latest snapshot from NetPlay; no gameplay logic lives
## here and nothing it draws can affect the watched player's run.

const COLS := 10
const ROWS := 20
## Small enough that the waiting panel (two boards, live caption, bracket and
## buttons) fits a 720p screen without scrolling even with a full 8-player
## bracket; the overlay still scrolls if a smaller window clips it.
const CELL := 11
const BG_COLOR := Color("070b16")
const GRID_COLOR := Color(1, 1, 1, 0.085)
const FRAME_COLOR := Color(1, 1, 1, 0.22)
const COLORS := [
	Color("22d3ee"), Color("3b82f6"), Color("f97316"), Color("facc15"),
	Color("4ade80"), Color("a855f7"), Color("f87171"),
]

var peer_id := 0
var _rev := -1
var _snapshot: Dictionary = {}
var _board: _Board
var _name_label: Label
var _stats_label: Label


## Inner drawing surface so the card can stack a name, the board and a live
## line/score caption in a normal VBoxContainer.
class _Board extends Control:
	var card

	func _draw() -> void:
		if card != null:
			card._paint(self)


func setup(pid: int, display_name: String) -> void:
	peer_id = pid
	add_theme_constant_override("separation", 3)
	alignment = BoxContainer.ALIGNMENT_CENTER
	_name_label = Ui.label(display_name.left(16), 14, Ui.GOLD)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_name_label)
	_board = _Board.new()
	_board.card = self
	_board.custom_minimum_size = Vector2(COLS * CELL, ROWS * CELL)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_board)
	_stats_label = Ui.label("waiting for board...", 12, Ui.MUTED)
	_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_stats_label)
	_rev = -1
	set_process(true)


func _process(_delta: float) -> void:
	if peer_id <= 0:
		return
	if _rev == NetPlay.spectate_rev:
		return
	_rev = NetPlay.spectate_rev
	var raw: Variant = NetPlay.spectate.get(peer_id)
	_snapshot = raw if typeof(raw) == TYPE_DICTIONARY else {}
	if _stats_label != null:
		if _snapshot.is_empty():
			_stats_label.text = "waiting for board..."
		else:
			var target := NetPlay.goal if NetPlay.goal > 0 else MatchRules.GOAL
			_stats_label.text = "%d/%d lines - %s" % [
				int(_snapshot.get("lines", 0)), target,
				Ui.fmt(int(_snapshot.get("score", 0)))]
	if _board != null:
		_board.queue_redraw()


func _paint(canvas: CanvasItem) -> void:
	var w := COLS * CELL
	var h := ROWS * CELL
	canvas.draw_rect(Rect2(0, 0, w, h), BG_COLOR)
	for x in range(1, COLS):
		canvas.draw_line(Vector2(x * CELL, 0), Vector2(x * CELL, h), GRID_COLOR, 1.0)
	for y in range(1, ROWS):
		canvas.draw_line(Vector2(0, y * CELL), Vector2(w, y * CELL), GRID_COLOR, 1.0)
	if not _snapshot.is_empty():
		var cells: PackedByteArray = _snapshot.get("cells", PackedByteArray())
		for y in range(ROWS):
			for x in range(COLS):
				var i := y * COLS + x
				if i >= cells.size():
					break
				var value := int(cells[i])
				if value > 0:
					_draw_block(canvas, Vector2(x * CELL, y * CELL), value - 1)
		var color_idx := int(_snapshot.get("piece_color", -1))
		var piece: PackedInt32Array = _snapshot.get("piece", PackedInt32Array())
		if color_idx >= 0:
			var i := 0
			while i + 1 < piece.size():
				var px := int(piece[i])
				var py := int(piece[i + 1])
				if py >= 0 and py < ROWS and px >= 0 and px < COLS:
					_draw_block(canvas, Vector2(px * CELL, py * CELL), color_idx)
				i += 2
	canvas.draw_rect(Rect2(0, 0, w, h), FRAME_COLOR, false, 2.0)


func _draw_block(canvas: CanvasItem, pos: Vector2, index: int) -> void:
	var color: Color = COLORS[clampi(index, 0, COLORS.size() - 1)]
	var size := Vector2(CELL - 1, CELL - 1)
	canvas.draw_rect(Rect2(pos, size), color)
	canvas.draw_rect(Rect2(pos, Vector2(CELL - 1, 2)), color.lightened(0.38))
	canvas.draw_rect(Rect2(pos + Vector2(0, CELL - 3), Vector2(CELL - 1, 2)), color.darkened(0.42))
