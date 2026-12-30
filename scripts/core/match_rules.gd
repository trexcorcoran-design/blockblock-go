class_name MatchRules
extends RefCounted

## Pure rules shared by Pass & Play, Tournament and LAN multiplayer.
##
## Multiplayer bouts are races to a line goal: 40 lines by default, or any
## value a host picks from `GOALS` (20, 25, 30, 35, 40 or 50). Topping out means
## losing: a topped-out player can never win a race or a bout. Line clears never
## send garbage to another player: there is no attack packet and no garbage
## field in the match state. Power-Up is a multiplayer-only mode: every line
## clear grants the next power-up in a rotating set (see Powerups).
##
## TOURNAMENT is single elimination for 2–8 players: a random draw fills a
## power-of-two bracket, players left over when the count is not 2/4/8 receive
## a first-round bye, and every match is a 1v1 bout (two runs in Pass & Play,
## two devices in LAN). Topping out loses the bout at once; reaching the goal
## wins it (two goal runs go to the faster time). Winners advance round by
## round until one champion is left. All bracket state is plain dictionaries
## so it can be copied for the UI and sent over RPC.

const GOAL := 40
## The line goals a host can choose from (20, 25, 30, 35, 40 or 50).
const GOALS: Array[int] = [20, 25, 30, 35, 40, 50]
const MIN_PLAYERS := 2
const MAX_PLAYERS := 8
const MAX_NAME_LENGTH := 16
const MODES: Array[String] = ["versus", "powerup"]


## Returns `value` when it is one of the selectable line goals, otherwise the
## default 40-line goal.
static func clean_goal(value: int) -> int:
	return value if value in GOALS else GOAL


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


static func mode_rules(mode: String, goal: int = GOAL) -> String:
	var target := clean_goal(goal)
	if mode == "powerup":
		return "First to %d lines — top out and you lose. Every line clear grants the next power-up in a rotating set — " \
			% target + "each one grows stronger as your cleared-line total rises. No garbage is ever sent."
	return "First to %d lines — top out and you lose. Pure stack speed: line clears never send garbage to anyone." % target


static func tournament_rules(mode: String, goal: int = GOAL) -> String:
	var target := clean_goal(goal)
	return ("Single-elimination knockout for %d–%d players: random draw, 1v1 races to %d lines, " \
		+ "first-round byes when the count is not 2, 4 or 8. Top out and you lose the bout at once. Winners advance until one champion is left. ") \
		% [MIN_PLAYERS, MAX_PLAYERS, target] + mode_rules(mode, target)


# ------------------------------------------------------------------ tournament

## Decides a 1v1 bout from two recorded runs. Returns 0 when the first run's
## player advances, 1 when the second run's player advances, or -1 when
## nobody does (both players topped out).
## Rules: topping out loses, so a goal run beats a top-out from either slot;
## two goal runs go to the faster time, and a dead heat goes to the
## first-listed player; two topped-out runs have no winner.
static func bout_winner(first: Dictionary, second: Dictionary) -> int:
	var aw := bool(first.get("won", false))
	var bw := bool(second.get("won", false))
	if aw and not bw:
		return 0
	if bw and not aw:
		return 1
	if not aw and not bw:
		return -1
	var ae := float(first.get("elapsed", 0.0))
	var be := float(second.get("elapsed", 0.0))
	if ae != be:
		return 0 if ae < be else 1
	return 0


## Number of rounds in a bracket for the given player count (2–8 players).
static func bracket_rounds(player_count: int) -> int:
	var size := _bracket_size(player_count)
	var rounds := 0
	while size > 1:
		size /= 2
		rounds += 1
	return maxi(rounds, 1)


static func _bracket_size(player_count: int) -> int:
	var n := clampi(player_count, MIN_PLAYERS, MAX_PLAYERS)
	var size := 1
	while size < n:
		size *= 2
	return size


static func _bracket_blank_match() -> Dictionary:
	return {"a": -1, "b": -1, "winner": -1, "done": false}


## Builds a single-elimination bracket for `player_count` players (2–8).
## Player indices 0..player_count-1 are shuffled with `shuffle_seed`, which
## makes the random draw reproducible for tests and shared by every device.
## Returns {size, player_count, rounds} where each round is an array of
## {a, b, winner, done}; -1 in a slot means empty, and round-0 matches with an
## empty second slot are byes that are already decided and carried forward.
static func build_bracket(player_count: int, shuffle_seed: int) -> Dictionary:
	var n := clampi(player_count, MIN_PLAYERS, MAX_PLAYERS)
	var size := _bracket_size(n)
	var total := bracket_rounds(n)
	var rounds: Array = []
	var match_count := size / 2
	for _r in range(total):
		var list: Array = []
		for _m in range(match_count):
			list.append(_bracket_blank_match())
		rounds.append(list)
		match_count = maxi(1, match_count / 2)
	var order: Array[int] = []
	for i in range(n):
		order.append(i)
	var rng := RandomNumberGenerator.new()
	rng.seed = shuffle_seed if shuffle_seed != 0 else 1
	for i in range(n - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := order[i]
		order[i] = order[j]
		order[j] = tmp
	var byes := size - n
	var first: Array = rounds[0]
	var cursor := 0
	for m in range(first.size()):
		var mt: Dictionary = first[m]
		if m < byes:
			mt["a"] = order[cursor]
			cursor += 1
		else:
			mt["a"] = order[cursor]
			mt["b"] = order[cursor + 1]
			cursor += 2
	_settle_byes(rounds)
	return {"size": size, "player_count": n, "rounds": rounds}


## Copies a winner into the next round's match (even match index fills slot
## "a", odd fills slot "b"). Does nothing for the final.
static func _propagate(rounds: Array, round_index: int, match_index: int, winner_index: int) -> void:
	if round_index + 1 >= rounds.size():
		return
	var next_list: Array = rounds[round_index + 1]
	var nm: Dictionary = next_list[match_index / 2]
	if match_index % 2 == 0:
		nm["a"] = winner_index
	else:
		nm["b"] = winner_index


## Auto-decides matches that only have one possible player: first-round byes
## and later walkovers caused by an empty feeder. A round is only examined
## once every match feeding it is decided, so an undecided slot is never
## mistaken for a bye. Returns true when anything changed.
static func _settle_byes(rounds: Array) -> bool:
	var changed := false
	for r in range(rounds.size()):
		if r > 0:
			var fed := true
			for pm in rounds[r - 1]:
				if not bool((pm as Dictionary).get("done", false)):
					fed = false
					break
			if not fed:
				break
		var list: Array = rounds[r]
		for m in range(list.size()):
			var mt: Dictionary = list[m]
			if bool(mt.get("done", false)):
				continue
			var a := int(mt.get("a", -1))
			var b := int(mt.get("b", -1))
			if a < 0 and b < 0:
				# Both feeders ended without a winner (everyone left). Only
				# settle once the previous round is actually decided, so an
				# untouched later round is never mistaken for a dead match.
				if r > 0:
					mt["winner"] = -1
					mt["done"] = true
					_propagate(rounds, r, m, -1)
					changed = true
				continue
			if a >= 0 and b < 0:
				mt["winner"] = a
				mt["done"] = true
				_propagate(rounds, r, m, a)
				changed = true
			elif b >= 0 and a < 0:
				mt["winner"] = b
				mt["done"] = true
				_propagate(rounds, r, m, b)
				changed = true
	return changed


## Records the winner of a bracket match and carries them into the next round.
## `winner_index` -1 marks a dead match (nobody left to advance). Returns false
## when the match does not exist, is already decided, or the winner is not one
## of its two players.
static func bracket_record_winner(bracket: Dictionary, round_index: int, match_index: int,
		winner_index: int) -> bool:
	var raw_rounds: Variant = bracket.get("rounds", null)
	if typeof(raw_rounds) != TYPE_ARRAY:
		return false
	var rounds: Array = raw_rounds
	if round_index < 0 or round_index >= rounds.size():
		return false
	var raw_list: Variant = rounds[round_index]
	if typeof(raw_list) != TYPE_ARRAY:
		return false
	var list: Array = raw_list
	if match_index < 0 or match_index >= list.size():
		return false
	var raw_match: Variant = list[match_index]
	if typeof(raw_match) != TYPE_DICTIONARY:
		return false
	var mt: Dictionary = raw_match
	if bool(mt.get("done", false)):
		return false
	var a := int(mt.get("a", -1))
	var b := int(mt.get("b", -1))
	if a < 0 and b < 0:
		return false
	if winner_index >= 0 and winner_index != a and winner_index != b:
		return false
	mt["winner"] = winner_index
	mt["done"] = true
	_propagate(rounds, round_index, match_index, winner_index)
	var guard := 0
	while _settle_byes(rounds) and guard < 16:
		guard += 1
	return true


static func bracket_match(bracket: Dictionary, round_index: int, match_index: int) -> Dictionary:
	var rounds: Variant = bracket.get("rounds", [])
	if typeof(rounds) != TYPE_ARRAY or round_index < 0 or round_index >= (rounds as Array).size():
		return {}
	var list: Variant = (rounds as Array)[round_index]
	if typeof(list) != TYPE_ARRAY or match_index < 0 or match_index >= (list as Array).size():
		return {}
	var m: Variant = (list as Array)[match_index]
	return m if typeof(m) == TYPE_DICTIONARY else {}


static func bracket_round_name(round_index: int, total_rounds: int) -> String:
	var remaining := total_rounds - round_index
	if remaining <= 1:
		return "FINAL"
	if remaining == 2:
		return "SEMIFINAL"
	if remaining == 3:
		return "QUARTERFINAL"
	return "ROUND %d" % (round_index + 1)


static func bracket_is_complete(bracket: Dictionary) -> bool:
	var rounds: Variant = bracket.get("rounds", [])
	if typeof(rounds) != TYPE_ARRAY or (rounds as Array).is_empty():
		return false
	var last_list: Variant = (rounds as Array)[(rounds as Array).size() - 1]
	if typeof(last_list) != TYPE_ARRAY or (last_list as Array).is_empty():
		return false
	var last: Variant = (last_list as Array)[(last_list as Array).size() - 1]
	return typeof(last) == TYPE_DICTIONARY and bool((last as Dictionary).get("done", false))


## Player index of the champion, or -1 while the final is undecided (or when
## the final ended without a winner because everyone left).
static func bracket_champion(bracket: Dictionary) -> int:
	if not bracket_is_complete(bracket):
		return -1
	var rounds: Array = bracket["rounds"]
	var last_list: Array = rounds[rounds.size() - 1]
	return int((last_list[last_list.size() - 1] as Dictionary).get("winner", -1))


static func bracket_round_complete(bracket: Dictionary, round_index: int) -> bool:
	var rounds: Variant = bracket.get("rounds", [])
	if typeof(rounds) != TYPE_ARRAY or round_index < 0 or round_index >= (rounds as Array).size():
		return false
	for raw in ((rounds as Array)[round_index] as Array):
		if typeof(raw) != TYPE_DICTIONARY or not bool((raw as Dictionary).get("done", false)):
			return false
	return true


## Finds the match a player index appears in for one round.
## Returns {"match": match_index, "slot": "a"|"b"} or {} when the player is not
## in that round (eliminated, or the round has not been reached yet).
static func bracket_locate(bracket: Dictionary, round_index: int, player_index: int) -> Dictionary:
	if player_index < 0:
		return {}
	var rounds: Variant = bracket.get("rounds", [])
	if typeof(rounds) != TYPE_ARRAY or round_index < 0 or round_index >= (rounds as Array).size():
		return {}
	var list: Variant = (rounds as Array)[round_index]
	if typeof(list) != TYPE_ARRAY:
		return {}
	for m in range((list as Array).size()):
		var raw: Variant = (list as Array)[m]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var mt: Dictionary = raw
		if int(mt.get("a", -1)) == player_index:
			return {"match": m, "slot": "a"}
		if int(mt.get("b", -1)) == player_index:
			return {"match": m, "slot": "b"}
	return {}


## Round in which a player was knocked out (the last round they appear in),
## or -1 when they are not in the bracket at all.
static func bracket_exit_round(bracket: Dictionary, player_index: int) -> int:
	if player_index < 0:
		return -1
	var rounds: Variant = bracket.get("rounds", [])
	if typeof(rounds) != TYPE_ARRAY:
		return -1
	var exit_round := -1
	for r in range((rounds as Array).size()):
		if not bracket_locate(bracket, r, player_index).is_empty():
			exit_round = r
	return exit_round


static func _slot_name(names: Array, index: int) -> String:
	if index >= 0 and index < names.size():
		return str(names[index])
	return "—"


## Short human-readable lines for a bracket, one per round:
## "QUARTERFINAL: Alice def. Bob · Cara — bye". Used by every bracket overlay.
static func bracket_lines(bracket: Dictionary, names: Array) -> Array[String]:
	var lines: Array[String] = []
	var rounds: Variant = bracket.get("rounds", [])
	if typeof(rounds) != TYPE_ARRAY:
		return lines
	var total := (rounds as Array).size()
	for r in range(total):
		var list: Array = (rounds as Array)[r]
		var seg: Array[String] = []
		for m in range(list.size()):
			var mt: Dictionary = list[m]
			var a := int(mt.get("a", -1))
			var b := int(mt.get("b", -1))
			if a < 0 and b < 0:
				continue
			var done := bool(mt.get("done", false))
			var winner := int(mt.get("winner", -1))
			if a < 0 or b < 0:
				var solo := _slot_name(names, a if a >= 0 else b)
				if done:
					seg.append("%s — bye" % solo if winner >= 0 else "%s — no result" % solo)
				else:
					seg.append("%s — awaiting opponent" % solo)
				continue
			var an := _slot_name(names, a)
			var bn := _slot_name(names, b)
			if done:
				if winner == a:
					seg.append("%s def. %s" % [an, bn])
				elif winner == b:
					seg.append("%s def. %s" % [bn, an])
				else:
					seg.append("%s vs %s — no result" % [an, bn])
			else:
				seg.append("%s vs %s" % [an, bn])
		lines.append("%s: %s" % [bracket_round_name(r, total), " · ".join(seg) if not seg.is_empty() else "—"])
	return lines


## Ranks players for a finished match or a Pass & Play party. Topping out
## means losing: entries that reached the goal (or won the match) always rank
## above topped-out entries, and a player who is still running ranks above one
## who already topped out. Unplayed turns ("pending") always sit at the bottom.
## Entry keys: id, name, lines, score, elapsed, won, eliminated (optional),
## pending (optional). Returns a new array, best first, with a 1-based "rank".
static func rank_entries(entries: Array) -> Array:
	var decorated: Array = []
	for index in range(entries.size()):
		var entry: Dictionary = (entries[index] as Dictionary).duplicate(true)
		entry["_order"] = index
		entry["_group"] = _rank_group(entry)
		decorated.append(entry)
	decorated.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ag := int(a.get("_group", 2))
		var bg := int(b.get("_group", 2))
		if ag != bg:
			return ag < bg
		if ag == 0:
			var at0 := int(a.get("elapsed", 0))
			var bt0 := int(b.get("elapsed", 0))
			if at0 != bt0:
				return at0 < bt0
		if ag == 3:
			return int(a.get("_order", 0)) < int(b.get("_order", 0))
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
		decorated[i].erase("_group")
	return decorated


## Ranking bucket for one entry: 0 = reached the goal / won the match,
## 1 = still running, 2 = topped out (lost), 3 = turn not played yet.
static func _rank_group(entry: Dictionary) -> int:
	if bool(entry.get("won", false)):
		return 0
	if bool(entry.get("pending", false)):
		return 3
	if entry.has("eliminated"):
		return 2 if bool(entry.get("eliminated", false)) else 1
	return 2
