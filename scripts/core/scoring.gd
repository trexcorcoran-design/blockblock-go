class_name Scoring
extends RefCounted

## Scoring rules for both editions.
##
## CLASSIC EDITION — fixed-gravity scoring:
##   single 40, double 100, triple 300, four-line 1200, all × (level + 1).
##   Soft drop is scored separately (handled by the game loop).
##
## CHAMPIONS EDITION — modern Guideline-style scoring:
##   100 / 300 / 500 / 800 × level, T-spins 400..1600 × level,
##   back-to-back ×1.5, combo bonus 50 × combo × level.

const NES_LINES := {1: 40, 2: 100, 3: 300, 4: 1200}
const CHAMPIONS_LINES := {1: 100, 2: 300, 3: 500, 4: 800}

const TSPIN_ZERO := 400
const TSPIN_MINI_SINGLE := 200
const TSPIN_SINGLE := 800
const TSPIN_DOUBLE := 1200
const TSPIN_TRIPLE := 1600

const NES_MAX_SCORE := 999999


static func nes_clear(lines: int, level: int) -> int:
	if not NES_LINES.has(lines):
		return 0
	return NES_LINES[lines] * (level + 1)


## `combo` is the combo counter (0 means no active combo, 1+ is the chain).
static func champions_clear(lines: int, tspin: bool, mini: bool, b2b: bool, combo: int, level: int) -> int:
	var base := 0
	if tspin:
		if lines == 0:
			base = 100 if mini else TSPIN_ZERO
		elif mini and lines == 1:
			base = TSPIN_MINI_SINGLE
		else:
			base = {1: TSPIN_SINGLE, 2: TSPIN_DOUBLE, 3: TSPIN_TRIPLE}.get(lines, TSPIN_SINGLE)
	else:
		base = CHAMPIONS_LINES.get(lines, 0)

	var pts := base * maxi(level, 1)
	var difficult := lines == 4 or (tspin and lines > 0)
	if difficult and b2b:
		pts = int(pts * 1.5)
	if combo > 0 and lines > 0:
		pts += 50 * combo * maxi(level, 1)
	return pts


## NES soft-drop scoring: 1 point per 2 rows through level 9, 1 per row
## from level 10 upward.
static func nes_soft_drop_points(rows: int, level: int) -> int:
	if level <= 9:
		return rows / 2
	return rows
