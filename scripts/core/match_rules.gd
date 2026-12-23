class_name MatchRules
extends RefCounted

## Pure rules shared by Pass & Play and LAN multiplayer.
##
## Both multiplayer modes are races to `GOAL` lines. Line clears never send
## garbage to another player: there is no attack packet and no garbage field in
## the match state. Power-Up multiplayer uses the same Powerups catalogue as
## the single-player Power-Up Edition.

const GOAL := 40
const MIN_PLAYERS := 2
const MAX_PLAYERS := 4
const MAX_NAME_LENGTH := 16
const MODES: Array[String] = ["versus", "powerup"]


static func clean_name(raw: String, fallback: String = "PLAYER") -> String:
	var text := raw.replace("\n", " ").replace("\r", " ").replace("\t", " ")
	text = text.replace("|", "/").strip_edges()
	if text.is_empty():
		text = fallback
	return text.left(MAX_NAME_LENGTH)


static func mode_title(mode: String) -> String:
	if mode == "powerup":
		return "POWER-UP"
	return "VERSUS"


static func mode_rules(mode: String) -> String:
	if mode == "powerup":
		return "First to %d lines. Every line clear grants the next power-up in a rotating set — " \
			% GOAL + "each one grows stronger as your cleared-line total rises. No garbage is ever sent."
	return "First to %d lines. Pure stack speed — line clears never send garbage to anyone." % GOAL


## Ranks players for a finished match or a Pass & Play party.
## Entry keys: id, name, lines, score, elapsed, won, eliminated (optional).
## Returns a new array, best first, with a 1-based "rank" added.
static func rank_entries(entries: Array) -> Array:
	var decorated: Array = []
	for index in range(entries.size()):
		var entry: Dictionary = (entries[index] as Dictionary).duplicate(true)
		entry["_order"] = index
		decorated.append(entry)
	decorated.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var aw := bool(a.get("won", false))
		var bw := bool(b.get("won", false))
		if aw != bw:
			return aw
		if aw:
			var at := int(a.get("elapsed", 0))
			var bt := int(b.get("elapsed", 0))
			if at != bt:
				return at < bt
		var al := int(a.get("lines", 0))
		var bl := int(b.get("lines", 0))
		if al != bl:
			return al > bl
		var asc := int(a.get("score", 0))
		var bsc := int(b.get("score", 0))
		if asc != bsc:
			return asc > bsc
		var ae := int(a.get("elapsed", 0))
		var be := int(b.get("elapsed", 0))
		if ae != be:
			return ae < be
		return int(a.get("_order", 0)) < int(b.get("_order", 0))
	)
	for i in range(decorated.size()):
		decorated[i]["rank"] = i + 1
		decorated[i].erase("_order")
	return decorated
