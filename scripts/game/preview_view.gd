class_name PreviewView
extends Control

## Draws one tetromino inside a small preview box (next / hold display).

const COLORS := [
	Color("22d3ee"),
	Color("3b82f6"),
	Color("f97316"),
	Color("facc15"),
	Color("4ade80"),
	Color("a855f7"),
	Color("f87171"),
]

var piece_type := ""
var cell := 18
var dim := false


func _init(box: Vector2 = Vector2(118, 88), cell_size: int = 18) -> void:
	custom_minimum_size = box
	cell = cell_size


const BG := Color("0a1020")
const FRAME := Color(1, 1, 1, 0.08)


func set_piece(type: String, is_dim := false) -> void:
	if type == piece_type and is_dim == dim:
		return
	piece_type = type
	dim = is_dim
	queue_redraw()


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_rect(rect, BG)
	draw_rect(rect, FRAME, false, 1.5)
	if piece_type == "":
		return

	var blocks := Tetromino.blocks(piece_type, 0)
	# Bounds of the shape so it can be centred.
	var min_x := 99
	var max_x := -99
	var min_y := 99
	var max_y := -99
	for b in blocks:
		min_x = mini(min_x, b.x)
		max_x = maxi(max_x, b.x)
		min_y = mini(min_y, b.y)
		max_y = maxi(max_y, b.y)
	var shape_w := (max_x - min_x + 1) * cell
	var shape_h := (max_y - min_y + 1) * cell
	var origin := Vector2((size.x - shape_w) * 0.5, (size.y - shape_h) * 0.5)
	var base: Color = COLORS[Tetromino.color_index(piece_type)]
	if dim:
		base = base.darkened(0.45)
	var top: Color = base.lightened(0.35)
	var bottom: Color = base.darkened(0.35)
	for b in blocks:
		var pos := origin + Vector2((b.x - min_x) * cell, (b.y - min_y) * cell)
		draw_rect(Rect2(pos, Vector2(cell - 1, cell - 1)), base)
		draw_rect(Rect2(pos, Vector2(cell - 1, 3)), top)
		draw_rect(Rect2(pos + Vector2(0, cell - 4), Vector2(cell - 1, 3)), bottom)
