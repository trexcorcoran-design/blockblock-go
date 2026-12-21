class_name PlayfieldView
extends Control

## Draws the playfield, stack, active piece, ghost piece and line-clear flash.
## Gameplay logic lives in game_screen.gd; this node only renders.

const CELL := 30

const CHAMPION_COLORS := [
	Color("22d3ee"), # I
	Color("3b82f6"), # J
	Color("f97316"), # L
	Color("facc15"), # O
	Color("4ade80"), # S
	Color("a855f7"), # T
	Color("f87171"), # Z
]

const ORIGINAL_COLORS := [
	Color("3aa0c8"),
	Color("2f5fa8"),
	Color("b8763a"),
	Color("c8b23a"),
	Color("4f9e4f"),
	Color("8a5aa8"),
	Color("b04a4a"),
]

var board: Board
var mode := "champions"
var piece_blocks: Array[Vector2i] = []
var piece_type := ""
var ghost_blocks: Array[Vector2i] = []
var show_ghost := true
var flash_rows: Array = []


func setup(b: Board, m: String) -> void:
	board = b
	mode = m
	custom_minimum_size = Vector2(board.width * CELL, board.height * CELL)
	queue_redraw()


func _draw() -> void:
	if board == null:
		return
	var w: int = board.width * CELL
	var h: int = board.height * CELL
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color("070b16"))

	# Faint grid.
	var grid_color := Color(1, 1, 1, 0.085)
	for x in range(1, board.width):
		draw_line(Vector2(x * CELL, 0), Vector2(x * CELL, h), grid_color, 1.0)
	for y in range(1, board.height):
		draw_line(Vector2(0, y * CELL), Vector2(w, y * CELL), grid_color, 1.0)

	# Stacked blocks.
	for y in range(board.height):
		for x in range(board.width):
			var c: int = board.cells[y][x]
			if c >= 0:
				_block(Vector2(x * CELL, y * CELL), _color(c), 1.0)

	# Ghost preview.
	if show_ghost:
		var ghost_color := _color(Tetromino.color_index(piece_type))
		for b in ghost_blocks:
			if b.y >= 0:
				var r := Rect2(Vector2(b.x * CELL + 2, b.y * CELL + 2), Vector2(CELL - 4, CELL - 4))
				draw_rect(r, Color(ghost_color.r, ghost_color.g, ghost_color.b, 0.16))
				draw_rect(r, Color(ghost_color.r, ghost_color.g, ghost_color.b, 0.5), false, 2.0)

	# Active piece.
	var color := _color(Tetromino.color_index(piece_type))
	for b in piece_blocks:
		if b.y >= 0:
			_block(Vector2(b.x * CELL, b.y * CELL), color, 1.0)

	# Line-clear flash.
	for row in flash_rows:
		var y: int = int(row)
		if y >= 0 and y < board.height:
			draw_rect(Rect2(0, y * CELL, w, CELL), Color(1, 1, 1, 0.82))

	# Frame.
	draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(1, 1, 1, 0.22), false, 2.0)


func _color(index: int) -> Color:
	# Champions and Impossible share the modern palette; Classic keeps the NES tones.
	var palette: Array = ORIGINAL_COLORS if mode == "classic" else CHAMPION_COLORS
	if index < 0 or index >= palette.size():
		return Color.MAGENTA
	return palette[index]


func _block(pos: Vector2, color: Color, alpha: float) -> void:
	var size := Vector2(CELL - 1, CELL - 1)
	draw_rect(Rect2(pos, size), Color(color.r, color.g, color.b, alpha))
	# Bevel highlights give the classic arcade block look.
	draw_rect(Rect2(pos, Vector2(CELL - 1, 4)), Color(color.lightened(0.38), alpha))
	draw_rect(Rect2(pos + Vector2(0, CELL - 5), Vector2(CELL - 1, 4)), Color(color.darkened(0.42), alpha))
	draw_rect(Rect2(pos + Vector2(CELL - 5, 0), Vector2(4, CELL - 1)), Color(color.darkened(0.22), alpha))
	draw_rect(Rect2(pos + Vector2(4, 4), Vector2(CELL - 9, CELL - 9)), Color(color.darkened(0.06), alpha), false, 1.0)
