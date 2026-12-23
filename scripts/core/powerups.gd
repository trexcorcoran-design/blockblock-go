class_name Powerups
extends RefCounted

## Power-Up Edition catalogue.
##
## Every line clear earns the next power-up in a fixed rotating order, so two
## clears in a row never give the same one. A power-up's tier grows with the
## player's total cleared lines (one tier per 10 lines) and multi-line clears
## add a small bonus, so the same power-up keeps getting stronger all run.
##
## The effects are pure helper functions so the headless logic tests can check
## every tier without booting the game scene.

const ORDER: Array[String] = ["slow", "double", "laser", "shield"]

## Lines of total progress needed for one tier.
const LINES_PER_TIER := 10
const MAX_TIER := 99
const MAX_SHIELDS := 3

const NAMES := {
	"slow": "SLOW MOTION",
	"double": "SCORE SURGE",
	"laser": "LASER SWEEP",
	"shield": "TOP-OUT SHIELD",
}

const SHORT := {
	"slow": "SLOW",
	"double": "SURGE",
	"laser": "LASER",
	"shield": "SHIELD",
}

const COLORS := {
	"slow": Color("38bdf8"),
	"double": Color("fbbf24"),
	"laser": Color("fb923c"),
	"shield": Color("4ade80"),
}

const RULES := {
	"slow": "Slows gravity for a while. Higher tiers slow it more and last longer.",
	"double": "Multiplies line-clear points. Higher tiers raise the multiplier and duration.",
	"laser": "Sweeps the bottom rows away. Higher tiers sweep more rows.",
	"shield": "Blocks one top-out and clears bottom rows. Higher tiers store more charges and clear more rows.",
}


## Tier of the power-up earned by a clear worth `lines_cleared` lines, when the
## player's total (after the clear) is `total_lines`.
static func tier_for(total_lines: int, lines_cleared: int = 1) -> int:
	var bonus := maxi(0, lines_cleared - 1) / 2
	var tier := 1 + maxi(0, total_lines) / LINES_PER_TIER + bonus
	return clampi(tier, 1, MAX_TIER)


## Gravity multiplier while SLOW is active. Tier 1 = 0.62x, falling to 0.28x.
static func slow_factor(tier: int) -> float:
	return clampf(0.62 - 0.06 * float(maxi(1, tier) - 1), 0.28, 0.62)


## Duration in seconds of SLOW: 8 s at tier 1, +2 s per tier.
static func slow_duration(tier: int) -> float:
	return 6.0 + 2.0 * float(maxi(1, tier))


## Line-clear point multiplier while SCORE SURGE is active: x2 at tier 1.
static func score_multiplier(tier: int) -> int:
	return 1 + maxi(1, tier)


## Duration in seconds of SCORE SURGE: 13 s at tier 1, +3 s per tier.
static func score_duration(tier: int) -> float:
	return 10.0 + 3.0 * float(maxi(1, tier))


## Bottom rows removed by LASER: 1 at tier 1, up to 5 at tier 9+.
static func laser_rows(tier: int) -> int:
	return clampi(1 + (maxi(1, tier) - 1) / 2, 1, 5)


## Charges stored by SHIELD per pickup: 1, then 2 from tier 4, 3 from tier 7.
static func shield_charges(tier: int) -> int:
	return clampi(1 + (maxi(1, tier) - 1) / 3, 1, 3)


## Bottom rows cleared when a SHIELD absorbs a top-out: 4 at tier 1, up to 10.
static func shield_rows(tier: int) -> int:
	return clampi(4 + (maxi(1, tier) - 1) / 2, 4, 10)


## Rotating power-up id for the `clear_index`-th line clear (0-based).
static func pick(clear_index: int) -> String:
	return ORDER[posmod(clear_index, ORDER.size())]


## Short one-line description of the concrete effect at a given tier.
static func describe(id: String, tier: int, lines_cleared: int = 1) -> String:
	match id:
		"slow":
			return "Gravity x%.2f for %ds" % [slow_factor(tier), int(round(slow_duration(tier)))]
		"double":
			return "Line-clear score x%d for %ds" % [score_multiplier(tier), int(round(score_duration(tier)))]
		"laser":
			return "Sweeps the bottom %d row%s" % [laser_rows(tier), "" if laser_rows(tier) == 1 else "s"]
		"shield":
			return "Blocks a top-out, clears %d bottom rows, stores %d charge%s" % [
				shield_rows(tier), shield_charges(tier), "" if shield_charges(tier) == 1 else "s"]
	return "Power-up (tier %d)" % tier
