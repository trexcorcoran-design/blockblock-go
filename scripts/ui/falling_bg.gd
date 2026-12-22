class_name FallingBg
extends Control

## Decorative background: slow tetromino silhouettes drifting downward behind
## the menus. Purely visual; ignores the mouse.
##
## The gradient backdrop lives in a cached child layer (drawn once per resize)
## and piece shapes/colours are looked up from caches, so each frame only
## submits the silhouette rectangles.

const TYPES := ["I", "J", "L", "O", "S", "T", "Z"]
const COLORS := [
	Color("22d3ee"), Color("3b82f6"), Color("f97316"), Color("facc15"),
	Color("4ade80"), Color("a855f7"), Color("f87171"),
]
const BANDS := 24
const BG := Color("070b16")
const BAND_TOP := Color("0b1020")
const BAND_BOTTOM := Color("101a33")

var speed_scale := 1.0
var _pieces: Array = []
var _bg_layer: _Layer
var _band_colors: Array[Color] = []
var _blocks: Dictionary = {}
var _fills: Dictionary = {}
var _edges: Dictionary = {}


class _Layer extends Control:
	var view

	func _draw() -> void:
		if view != null:
			view._draw_gradient(self)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band_colors.clear()
	for i in range(BANDS):
		var t := float(i) / float(BANDS)
		var c := BAND_TOP.lerp(BAND_BOTTOM, t)
		c.a = 0.5
		_band_colors.append(c)
	for type in TYPES:
		_blocks[type] = Tetromino.blocks(type, 0)
		var base: Color = COLORS[Tetromino.color_index(type)]
		_fills[type] = Color(base.r, base.g, base.b, 0.06)
		_edges[type] = Color(base.r, base.g, base.b, 0.09)
	_bg_layer = _Layer.new()
	_bg_layer.view = self
	_bg_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_layer.show_behind_parent = true
	add_child(_bg_layer)
	_sync_layer()
	set_process(true)


func _sync_layer() -> void:
	if _bg_layer == null:
		return
	if _bg_layer.position != Vector2.ZERO:
		_bg_layer.position = Vector2.ZERO
	if _bg_layer.size != size:
		_bg_layer.size = size
		_bg_layer.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_sync_layer()


func _process(delta: float) -> void:
	if speed_scale <= 0.0:
		return
	var h := size.y
	if h <= 0:
		return
	for p in _pieces:
		p["y"] += p["speed"] * speed_scale * delta
		p["rot"] += p["spin"] * delta
		if p["y"] > h + 80:
			_respawn(p, true)
	queue_redraw()


func _respawn(p: Dictionary, below: bool) -> void:
	p["type"] = TYPES[randi() % TYPES.size()]
	p["y"] = size.y + randf_range(20, 300) if below else randf_range(-260, -40)
	p["x"] = randf_range(-40, size.x - 20)
	p["speed"] = randf_range(18.0, 52.0)
	p["spin"] = randf_range(-0.25, 0.25)
	p["rot"] = randf_range(0.0, TAU)
	p["scale"] = randf_range(0.75, 1.35)


func populate(count: int = 16) -> void:
	_pieces.clear()
	for i in range(count):
		var p := {
			"type": TYPES[randi() % TYPES.size()],
			"x": 0.0,
			"y": 0.0,
			"speed": 0.0,
			"spin": 0.0,
			"rot": 0.0,
			"scale": 1.0,
		}
		_respawn(p, false)
		# Spread pieces vertically on first placement.
		p["y"] = randf_range(-200, size.y if size.y > 0 else 720)
		_pieces.append(p)
	queue_redraw()


func _draw_gradient(layer: CanvasItem) -> void:
	layer.draw_rect(Rect2(Vector2.ZERO, size), BG)
	var band_h := size.y / float(BANDS) + 1.0
	for i in range(BANDS):
		layer.draw_rect(Rect2(0.0, size.y * float(i) / float(BANDS), size.x, band_h), _band_colors[i])


func _draw() -> void:
	for p in _pieces:
		var type: String = p["type"]
		var blocks: Array = _blocks.get(type, Tetromino.blocks(type, 0))
		var cell: float = 26.0 * float(p["scale"])
		var fill: Color = _fills.get(type, Color(1, 1, 1, 0.06))
		var edge: Color = _edges.get(type, Color(1, 1, 1, 0.09))
		var center := Vector2(p["x"], p["y"])
		var rot: float = p["rot"]
		var block_size := Vector2(cell - 2.0, cell - 2.0)
		var edge_size := Vector2(cell - 2.0, 3.0)
		for b in blocks:
			var local := Vector2(b.x - 1.5, b.y - 1.0) * cell
			var pos := center + local.rotated(rot)
			draw_rect(Rect2(pos, block_size), fill)
			draw_rect(Rect2(pos, edge_size), edge)
