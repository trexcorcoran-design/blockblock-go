class_name Ruleset
extends RefCounted

## Player-facing description of the Classic Edition rules.
##
## Classic Edition is this game's own fixed-gravity mode. It is inspired by the
## early history of falling-block puzzle games, but it is an original
## implementation with its own presentation, art and audio. It is not a
## reproduction of any commercial release.

const REFERENCE := "Classic Edition rule set (original implementation)"

const NOTES := [
	"A 10 × 20 field with a single next-piece preview and no hold slot.",
	"Controls are left, right, soft drop and rotate — there is no hard drop.",
	"Rotation cycles through fixed orientations and never kicks off walls.",
	"A piece locks when the next automatic drop would collide, so lock delay equals the gravity delay.",
	"Horizontal auto-shift: immediate step, 16-frame delay, then one step every 6 frames.",
	"Soft drop: three frames for the first step, then one row every other frame.",
	"Scoring: 40 / 100 / 300 / 1200 × (level + 1), capped at 999,999.",
	"Levels advance every 10 lines and follow a fixed frames-per-row gravity table.",
	"Piece selection uses a repeat-avoiding Fibonacci linear-feedback shift register.",
	"Line clears animate in five passes of four frames each.",
	"Gravity stops getting faster at level 29, but the level counter keeps climbing.",
	"Past a few hundred levels the display deliberately distorts — a nod to the era of fixed palettes.",
	"The score routine can fall behind at extreme line counts; the run ends in a signal-loss effect.",
]

## Historical context shown as optional reading, clearly separated from the
## rules above. These are documented facts about games the genre grew out of.
const HISTORY := [
	"Falling-block puzzle games were popularised in the mid-1980s by Alexey Pajitnov's design, which spread from Soviet research computers to home systems.",
	"The NES release of 1989 became the reference point for competitive classic play, and its speed tiers still shape tournament formats.",
	"The Classic Tetris World Championship began in 2010, helping turn endurance play into a spectator sport.",
]
