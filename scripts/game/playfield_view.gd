class_name PlayfieldView
extends Control

## Draws the playfield, stack, active piece, ghost piece and line-clear flash.
## Gameplay logic lives in game_screen.gd; this node only renders.
##
## Rendering is split into three cached child layers so a moving piece never
## re-rasterises the static stack or grid:
##   0. background (base fill + grid)      — drawn once per setup
##   1. stack (locked blocks)              — drawn only when the board changes
##   2. top (ghost, active piece, flash)   — drawn only when the piece moves
## Every block is drawn with cached palette colours and four filled rectangles
## (base, top highlight, bottom shade, right shade), which batches cheaply in
## every renderer including the WebGL canvas used by the browser build.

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

const BG_COLOR := Color("070b16")
const GRID_COLOR := Color(1, 1, 1, 0.085)
const FRAME_COLOR := Color(1, 1, 1, 0.22)
const FLASH_COLOR := Color(1, 1, 1, 0.82)

var board: Board
var mode := "champions"
var piece_blocks: Array[Vector2i] = []
var piece_type := ""
var ghost_blocks: Array[Vector2i] = []
var show_ghost := true
var flash_rows: Array = []

var _bg_layer: _Layer
var _stack_layer: _Layer
var _top_layer: _Layer
var _pal_base: Array[Color] = []
var _pal_hi: Array[Color] = []
var _pal_lo: Array[Color] = []
var _pal_side: Array[Color] = []
var _ghost_fill: Array[Color] = []
var _ghost_edge: Array[Color] = []
var _stack_sig := -1
var _stack_dirty := true
var _top_dirty := true


## One cached drawing layer. `kind` selects which pass _paint() runs.
class _Layer extends Control:
	var view
	var kind := 0

	func _draw() -> void:
		if view != null:
			view._paint(self, kind)


func setup(b: Board, m: String) -> void:
	board = b
	mode = m
	_build_palette()
	custom_minimum_size = Vector2(board.width * CELL, board.height * CELL)
	_ensure_layers()
	_layout_layers()
	_stack_sig = -1
	_stack_dirty = true
	_top_dirty = true
	if _bg_layer != null:
		_bg_layer.queue_redraw()
	if _stack_layer != null:
		_stack_layer.queue_redraw()
	if _top_layer != null:
		_top_layer.queue_redraw()


func _ensure_layers() -> void:
	if _bg_layer != null:
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_layer = _add_layer(0)
	_stack_layer = _add_layer(1)
	_top_layer = _add_layer(2)


func _add_layer(kind: int) -> _Layer:
	var layer := _Layer.new()
	layer.view = self
	layer.kind = kind
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)
	return layer


func _layout_layers() -> void:
	if board == null or _bg_layer == null:
		return
	var area := Vector2(board.width * CELL, board.height * CELL)
	for layer in [_bg_layer, _stack_layer, _top_layer]:
		var control := layer as Control
		control.position = Vector2.ZERO
		control.size = area


## Updates the dynamic layer. Identical state is ignored, so standing still
## (lock delay, between gravity steps) costs no redraw at all.
func set_state(type: String, blocks: Array[Vector2i], ghost: Array[Vector2i], ghost_on: bool) -> void:
	var changed := _top_dirty
	if type != piece_type or ghost_on != show_ghost:
		changed = true
	if blocks != piece_blocks or ghost != ghost_blocks:
		changed = true
	piece_type = type
	piece_blocks = blocks
	ghost_blocks = ghost
	show_ghost = ghost_on
	_top_dirty = false
	if changed and _top_layer != null:
		_top_layer.queue_redraw()


## Sets the rows hidden by the line-clear flash.
func set_flash(rows: Array) -> void:
	if rows == flash_rows:
		return
	flash_rows = rows.duplicate()
	if _top_layer != null:
		_top_layer.queue_redraw()


## Redraws the locked stack only when the board grid actually changed.
func refresh_stack(force := false) -> void:
	if board == null or _stack_layer == null:
		return
	var sig := board.cell_signature()
	if not force and not _stack_dirty and sig == _stack_sig:
		return
	_stack_sig = sig
	_stack_dirty = false
	_stack_layer.queue_redraw()


## Kept for callers that used to trigger the single-pass renderer.
func _draw() -> void:
	pass


func _paint(layer: CanvasItem, kind: int) -> void:
	if board == null:
		return
	match kind:
		0:
			_paint_bg(layer)
		1:
			_paint_stack(layer)
		_:
			_paint_top(layer)


func _build_palette() -> void:
	_pal_base.clear()
	_pal_hi.clear()
	_pal_lo.clear()
	_pal_side.clear()
	_ghost_fill.clear()
	_ghost_edge.clear()
	var source: Array = ORIGINAL_COLORS if mode == "classic" else CHAMPION_COLORS
	for raw in source:
		var color: Color = raw
		_pal_base.append(color)
		_pal_hi.append(Color(color.lightened(0.38), 1.0))
		_pal_lo.append(Color(color.darkened(0.42), 1.0))
		_pal_side.append(Color(color.darkened(0.22), 1.0))
		_ghost_fill.append(Color(color.r, color.g, color.b, 0.16))
		_ghost_edge.append(Color(color.r, color.g, color.b, 0.5))


func _paint_bg(layer: CanvasItem) -> void:
	var w: int = board.width * CELL
	var h: int = board.height * CELL
	layer.draw_rect(Rect2(0, 0, w, h), BG_COLOR)
	for x in range(1, board.width):
		layer.draw_line(Vector2(x * CELL, 0), Vector2(x * CELL, h), GRID_COLOR, 1.0)
	for y in range(1, board.height):
		layer.draw_line(Vector2(0, y * CELL), Vector2(w, y * CELL), GRID_COLOR, 1.0)


func _paint_stack(layer: CanvasItem) -> void:
	for y in range(board.height):
		var row: Array = board.cells[y]
		for x in range(board.width):
			var c: int = row[x]
			if c >= 0:
				_draw_block(layer, Vector2(x * CELL, y * CELL), c)


func _paint_top(layer: CanvasItem) -> void:
	var w: int = board.width * CELL
	var h: int = board.height * CELL
	var index := _index(Tetromino.color_index(piece_type)) if piece_type != "" else -1

	# Ghost preview.
	if show_ghost and index >= 0:
		var fill: Color = _ghost_fill[index]
		var edge: Color = _ghost_edge[index]
		for b in ghost_blocks:
			if b.y >= 0 and b.y < board.height:
				var r := Rect2(Vector2(b.x * CELL + 2, b.y * CELL + 2), Vector2(CELL - 4, CELL - 4))
				layer.draw_rect(r, fill)
				layer.draw_rect(r, edge, false, 2.0)

	# Active piece.
	if index >= 0:
		for b in piece_blocks:
			if b.y >= 0 and b.y < board.height:
				_draw_block(layer, Vector2(b.x * CELL, b.y * CELL), index)

	# Line-clear flash.
	for row in flash_rows:
		var y: int = int(row)
		if y >= 0 and y < board.height:
			layer.draw_rect(Rect2(0, y * CELL, w, CELL), FLASH_COLOR)

	# Frame.
	layer.draw_rect(Rect2(0, 0, w, h), FRAME_COLOR, false, 2.0)


func _index(index: int) -> int:
	if index < 0 or index >= _pal_base.size():
		return -1
	return index


func _color(index: int) -> Color:
	# Champions and Impossible share the modern palette; Classic keeps the NES tones.
	var palette: Array = ORIGINAL_COLORS if mode == "classic" else CHAMPION_COLORS
	if index < 0 or index >= palette.size():
		return Color.MAGENTA
	return palette[index]


func _draw_block(layer: CanvasItem, pos: Vector2, index: int) -> void:
	var size := Vector2(CELL - 1, CELL - 1)
	if index < 0:
		layer.draw_rect(Rect2(pos, size), Color.MAGENTA)
		return
	layer.draw_rect(Rect2(pos, size), _pal_base[index])
	# Bevel highlights give the classic arcade block look.
	layer.draw_rect(Rect2(pos, Vector2(CELL - 1, 4)), _pal_hi[index])
	layer.draw_rect(Rect2(pos + Vector2(0, CELL - 5), Vector2(CELL - 1, 4)), _pal_lo[index])
	layer.draw_rect(Rect2(pos + Vector2(CELL - 5, 0), Vector2(4, CELL - 1)), _pal_side[index])
