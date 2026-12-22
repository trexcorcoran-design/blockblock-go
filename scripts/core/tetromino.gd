class_name Tetromino
extends RefCounted

## The seven tetrominoes and their SRS rotation states.
##
## Shapes are written as rows of characters: '#' is a block, '.' is empty.
## Each piece has four rotation states (0 = spawn, 1 = clockwise, ...).

const TYPES: Array[String] = ["I", "J", "L", "O", "S", "T", "Z"]

## Colour index used by the board (0..6) for each piece type.
const COLOR_INDEX := {"I": 0, "J": 1, "L": 2, "O": 3, "S": 4, "T": 5, "Z": 6}

const SHAPES := {
	"I": [
		["....", "####", "....", "...."],
		["..#.", "..#.", "..#.", "..#."],
		["....", "....", "####", "...."],
		[".#..", ".#..", ".#..", ".#.."],
	],
	"J": [
		["#..", "###", "..."],
		[".##", ".#.", ".#."],
		["...", "###", "..#"],
		[".#.", ".#.", "##."],
	],
	"L": [
		["..#", "###", "..."],
		[".#.", ".#.", ".##"],
		["...", "###", "#.."],
		["##.", ".#.", ".#."],
	],
	"O": [
		["##", "##"],
		["##", "##"],
		["##", "##"],
		["##", "##"],
	],
	"S": [
		[".##", "##.", "..."],
		[".#.", ".##", "..#"],
		["...", ".##", "##."],
		["#..", "##.", ".#."],
	],
	"T": [
		[".#.", "###", "..."],
		[".#.", ".##", ".#."],
		["...", "###", ".#."],
		[".#.", "##.", ".#."],
	],
	"Z": [
		["##.", ".##", "..."],
		["..#", ".##", ".#."],
		["...", "##.", ".##"],
		[".#.", "##.", "#.."],
	],
}

## SRS wall-kick offsets, already converted to screen coordinates (y down).
## Key format: "<from rotation>><to rotation>".
const KICKS_JLSTZ := {
	"0>1": [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, 2), Vector2i(-1, 2)],
	"1>0": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, -2), Vector2i(1, -2)],
	"1>2": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, -2), Vector2i(1, -2)],
	"2>1": [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, 2), Vector2i(-1, 2)],
	"2>3": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, 2), Vector2i(1, 2)],
	"3>2": [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, -2), Vector2i(-1, -2)],
	"3>0": [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, -2), Vector2i(-1, -2)],
	"0>3": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, 2), Vector2i(1, 2)],
}

const KICKS_I := {
	"0>1": [Vector2i(0, 0), Vector2i(-2, 0), Vector2i(1, 0), Vector2i(-2, 1), Vector2i(1, -2)],
	"1>0": [Vector2i(0, 0), Vector2i(2, 0), Vector2i(-1, 0), Vector2i(2, -1), Vector2i(-1, 2)],
	"1>2": [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(2, 0), Vector2i(-1, -2), Vector2i(2, 1)],
	"2>1": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-2, 0), Vector2i(1, 2), Vector2i(-2, -1)],
	"2>3": [Vector2i(0, 0), Vector2i(2, 0), Vector2i(-1, 0), Vector2i(2, -1), Vector2i(-1, 2)],
	"3>2": [Vector2i(0, 0), Vector2i(-2, 0), Vector2i(1, 0), Vector2i(-2, 1), Vector2i(1, -2)],
	"3>0": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-2, 0), Vector2i(1, 2), Vector2i(-2, -1)],
	"0>3": [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(2, 0), Vector2i(-1, -2), Vector2i(2, 1)],
}


## Cached block offsets per piece and rotation. The arrays are shared and
## read-only; callers that need offsets in board space build their own array.
static var _blocks_cache: Dictionary = {}
static var _nes_blocks_cache: Array = []


## Returns the four block offsets (in the piece's local grid) for a state.
static func blocks(type: String, rot: int) -> Array[Vector2i]:
	var r := posmod(rot, 4)
	var key := type + str(r)
	var cached: Variant = _blocks_cache.get(key)
	if cached != null:
		return cached
	var rows: Array = SHAPES[type][r]
	var out: Array[Vector2i] = []
	for y in range(rows.size()):
		var row: String = rows[y]
		for x in range(row.length()):
			if row[x] == "#":
				out.append(Vector2i(x, y))
	_blocks_cache[key] = out
	return out


## Wall-kick candidates for a rotation step. O never kicks.
## The tables are plain dictionaries, so this returns an untyped Array.
static func kicks(type: String, from_rot: int, to_rot: int) -> Array:
	if type == "O":
		return [Vector2i.ZERO]
	var key := "%d>%d" % [posmod(from_rot, 4), posmod(to_rot, 4)]
	if type == "I":
		return KICKS_I.get(key, [Vector2i.ZERO])
	return KICKS_JLSTZ.get(key, [Vector2i.ZERO])


## Where a freshly spawned piece appears. I and O sit centred like the
## Guideline; y = -1 leaves a little hidden buffer above the field.
static func spawn_position(type: String) -> Vector2i:
	if type == "I":
		return Vector2i(3, -1)
	if type == "O":
		return Vector2i(4, -1)
	return Vector2i(3, -1)


static func color_index(type: String) -> int:
	return COLOR_INDEX.get(type, 0)


# ---------------------------------------------------------------------------
# Classic Edition orientation data (19 fixed orientations across the pieces).
# ---------------------------------------------------------------------------
## The NES does not use SRS. It has 19 fixed orientations, each described as
## four (x, y) offsets relative to the piece origin. Negative y is above the
## top of the visible field. These tables are transcribed from the original
## ROM's orientation table at $8A9C.

const NES_ORIENTATIONS := [
	[Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, -1)],   # 00 T up
	[Vector2i(0, -1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)],     # 01 T right
	[Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)],     # 02 T down (spawn)
	[Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(0, 1)],    # 03 T left
	[Vector2i(0, -1), Vector2i(0, 0), Vector2i(-1, 1), Vector2i(0, 1)],    # 04 J left
	[Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0)],   # 05 J up
	[Vector2i(0, -1), Vector2i(1, -1), Vector2i(0, 0), Vector2i(0, 1)],    # 06 J right
	[Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)],     # 07 J down (spawn)
	[Vector2i(-1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)],     # 08 Z horizontal (spawn)
	[Vector2i(1, -1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)],     # 09 Z vertical
	[Vector2i(-1, 0), Vector2i(0, 0), Vector2i(-1, 1), Vector2i(0, 1)],    # 0A O (spawn)
	[Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1)],     # 0B S horizontal (spawn)
	[Vector2i(0, -1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)],     # 0C S vertical
	[Vector2i(0, -1), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)],     # 0D L right
	[Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 1)],    # 0E L down (spawn)
	[Vector2i(-1, -1), Vector2i(0, -1), Vector2i(0, 0), Vector2i(0, 1)],   # 0F L left
	[Vector2i(1, -1), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0)],    # 10 L up
	[Vector2i(0, -2), Vector2i(0, -1), Vector2i(0, 0), Vector2i(0, 1)],    # 11 I vertical
	[Vector2i(-2, 0), Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0)],    # 12 I horizontal (spawn)
]

## Orientation ID that results from a rotation. Index = orientation ID.
const NES_CW := [1, 2, 3, 0, 5, 6, 7, 4, 9, 8, 10, 12, 11, 14, 15, 16, 13, 18, 17]
const NES_CCW := [3, 0, 1, 2, 7, 4, 5, 6, 9, 8, 10, 12, 11, 16, 13, 14, 15, 18, 17]

## Spawn orientation ID for each piece type.
const NES_SPAWN_ID := {"T": 2, "J": 7, "Z": 8, "O": 10, "S": 11, "L": 14, "I": 18}

## Spawn orientation IDs indexed by randomiser type index (T, J, Z, O, S, L, I).
const NES_SPAWN_TABLE := [2, 7, 8, 10, 11, 14, 18]

## Piece type for each orientation ID.
const NES_TYPE_BY_ORIENTATION := [
	"T", "T", "T", "T",
	"J", "J", "J", "J",
	"Z", "Z",
	"O",
	"S", "S",
	"L", "L", "L", "L",
	"I", "I",
]

## Order used by the NES statistics panel (T, J, Z, O, S, L, I).
const NES_STAT_ORDER := ["T", "J", "Z", "O", "S", "L", "I"]

## Palette slot used for a piece's border. The NES uses palette index 3 for
## most pieces (tiles $7B/$7D) and index 2 for Z and L (tile $7C).
const NES_BORDER_SLOT := {"T": 3, "J": 3, "Z": 2, "O": 3, "S": 3, "L": 2, "I": 3}


static func nes_blocks(orientation: int) -> Array[Vector2i]:
	var o := posmod(orientation, NES_ORIENTATIONS.size())
	if _nes_blocks_cache.is_empty():
		_nes_blocks_cache.resize(NES_ORIENTATIONS.size())
	var cached: Variant = _nes_blocks_cache[o]
	if cached != null:
		return cached
	var out: Array[Vector2i] = []
	for b in NES_ORIENTATIONS[o]:
		out.append(b)
	_nes_blocks_cache[o] = out
	return out


static func nes_rotate(orientation: int, direction: int) -> int:
	var o := posmod(orientation, NES_ORIENTATIONS.size())
	return NES_CW[o] if direction > 0 else NES_CCW[o]


static func nes_type(orientation: int) -> String:
	return NES_TYPE_BY_ORIENTATION[posmod(orientation, NES_TYPE_BY_ORIENTATION.size())]


## Maps a board colour index (0..6, used by Board.cells) back to a piece type.
static func type_from_color(index: int) -> String:
	for type in COLOR_INDEX.keys():
		if COLOR_INDEX[type] == index:
			return type
	return ""
