class_name FallingBg
extends Control

## Decorative background: slow tetromino silhouettes drifting downward behind
## the menus. Purely visual; ignores the mouse.

const TYPES := ["I", "J", "L", "O", "S", "T", "Z"]
const COLORS := [
	Color("22d3ee"), Color("3b82f6"), Color("f97316"), Color("facc15"),
	Color("4ade80"), Color("a855f7"), Color("f87171"),
]

var speed_scale := 1.0
var _pieces: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)


func _process(delta: float) -> void:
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


func _draw() -> void:
	# Vertical gradient backdrop.
	draw_rect(Rect2(Vector2.ZERO, size), Color("070b16"))
	var bands := 24
	for i in range(bands):
		var t := float(i) / float(bands)
		var c := Color("0b1020").lerp(Color("101a33"), t)
		c.a = 0.5
		draw_rect(Rect2(0, size.y * t, size.x, size.y / bands + 1), c)

	for p in _pieces:
		var type: String = p["type"]
		var blocks := Tetromino.blocks(type, 0)
		var cell: float = 26.0 * float(p["scale"])
		var base: Color = COLORS[Tetromino.color_index(type)]
		var center := Vector2(p["x"], p["y"])
		var rot: float = p["rot"]
		for b in blocks:
			var local := Vector2(b.x - 1.5, b.y - 1.0) * cell
			var pos := center + local.rotated(rot)
			draw_rect(Rect2(pos, Vector2(cell - 2, cell - 2)), Color(base.r, base.g, base.b, 0.06))
			draw_rect(Rect2(pos, Vector2(cell - 2, 3)), Color(base.r, base.g, base.b, 0.09))
