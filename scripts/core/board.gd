class_name Board
extends RefCounted

## The playfield grid. Cells store -1 for empty, or a tetromino colour index.

var width: int
var height: int
var cells: Array = []


func _init(w: int = 10, h: int = 20) -> void:
	width = w
	height = h
	reset()


func reset() -> void:
	cells.clear()
	for _y in range(height):
		var row: Array = []
		row.resize(width)
		row.fill(-1)
		cells.append(row)


## A cell is free when it is inside the columns, above or inside the field,
## and empty. Rows below the floor are never free.
func is_free(x: int, y: int) -> bool:
	if x < 0 or x >= width:
		return false
	if y >= height:
		return false
	if y < 0:
		return true
	return cells[y][x] == -1


func can_place(blocks: Array, pos: Vector2i) -> bool:
	for b in blocks:
		if not is_free(b.x + pos.x, b.y + pos.y):
			return false
	return true


## Stamps the piece into the grid. Returns true if any block was above the
## visible field (lock out — the piece would spawn blocked).
func place(blocks: Array, pos: Vector2i, color: int) -> bool:
	var above := false
	for b in blocks:
		var x: int = b.x + pos.x
		var y: int = b.y + pos.y
		if y < 0:
			above = true
			continue
		cells[y][x] = color
	return above


func full_rows() -> Array[int]:
	var rows: Array[int] = []
	for y in range(height):
		var full := true
		for x in range(width):
			if cells[y][x] == -1:
				full = false
				break
		if full:
			rows.append(y)
	return rows


## Removes the given rows and pushes blank rows in from the top.
## Rows are removed first (descending), then blanks are prepended, so indices
## captured before the call stay valid for the whole loop.
func clear_rows(rows: Array) -> void:
	var sorted := rows.duplicate()
	sorted.sort()
	sorted.reverse()
	for y in sorted:
		cells.remove_at(y)
	for _i in range(rows.size()):
		var row: Array = []
		row.resize(width)
		row.fill(-1)
		cells.push_front(row)


## How far a piece can fall from its current position.
func drop_distance(blocks: Array, pos: Vector2i) -> int:
	var d := 0
	while can_place(blocks, Vector2i(pos.x, pos.y + d + 1)):
		d += 1
		if d > height + 4:
			break
	return d


## Total height of the stack's highest occupied row (for stats/debug).
func stack_height() -> int:
	for y in range(height):
		for x in range(width):
			if cells[y][x] != -1:
				return height - y
	return 0


## Cheap fingerprint of the whole grid. Views compare it between ticks so a
## static stack is only re-rasterised when a cell actually changed.
func cell_signature() -> int:
	var sig := 2166136261
	for y in range(height):
		var row: Array = cells[y]
		for x in range(width):
			sig = ((sig ^ (int(row[x]) + 2)) * 16777619) & 0x7FFFFFFF
	return sig
