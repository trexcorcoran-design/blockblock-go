class_name LogoMark
extends Control

## Original logo mark for blockblockgo: a settling stack of slabs with one piece
## still falling. Drawn procedurally so the project ships no image assets and
## so the mark can be recoloured in one place.

const PITCH := 8.0
const COLS := 7
const ROWS := 6

const SLAB := Color("38bdf8")
const FALLING := Color("fbbf24")
const GHOST := Color(0.55, 0.72, 0.95, 0.16)


func _ready() -> void:
	custom_minimum_size = Vector2(COLS * PITCH, ROWS * PITCH)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	# Three settled rows, each skewed by one column so the stack reads as
	# sediment rather than a plain rectangle.
	_row(ROWS - 1, 0, 7, SLAB)
	_row(ROWS - 2, 1, 6, SLAB)
	_row(ROWS - 3, 2, 5, SLAB)

	# The piece that has not landed yet (an S-pair), in the accent colour.
	_block(4, 0, FALLING)
	_block(5, 0, FALLING)
	_block(3, 1, FALLING)
	_block(4, 1, FALLING)

	# A faint fall-guide under the falling piece.
	for row in range(2, ROWS - 3):
		_block(4, row, GHOST)


func _row(row: int, from_col: int, width: int, base: Color) -> void:
	for i in range(width):
		_block(from_col + i, row, base)


func _block(col: int, row: int, base: Color) -> void:
	var x := col * PITCH
	var y := row * PITCH
	draw_rect(Rect2(x, y, PITCH, PITCH), base)
	draw_rect(Rect2(x, y, PITCH, PITCH), base.darkened(0.55), false, 1.0)
	draw_rect(Rect2(x + 1, y + 1, PITCH - 2, 2), Color(1, 1, 1, 0.30))
	draw_rect(Rect2(x + 1, y + PITCH - 3, PITCH - 2, 2), Color(0, 0, 0, 0.22))
