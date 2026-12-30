extends Node

## Autoload: Pass & Play state (all-play race or knockout tournament).
##
## ALL-PLAY RACE — 2–8 players take turns on one device. Each turn runs in its
## own GameScreen instance against the same goal (40 lines by default, or the
## host's pick from MatchRules.GOALS) and the same seeded piece sequence;
## finishing a turn stores the result here and reloads the scene for the next
## player. Topping out loses: a topped-out player can never win the party, and
## when everyone tops out there is no winner.
##
## TOURNAMENT — 2–8 players, single elimination. The bracket is drawn at random
## (MatchRules.build_bracket). Each match is a 1v1 bout played on the same seed.
## The first player plays their run: reaching the goal sets the mark and hands
## the device to the opponent; topping out loses the bout at once and the
## opponent advances without running. In the second run, reaching the goal
## faster than the mark wins, while topping out loses. Winners meet in the next
## round until one champion remains.
##
## Nothing here is written to the local leaderboard or statistics — party and
## tournament runs are their own thing.

const MIN_PLAYERS := MatchRules.MIN_PLAYERS
const MAX_PLAYERS := MatchRules.MAX_PLAYERS

var active := false
var mode := "versus"
var goal := MatchRules.GOAL
var seed_value := 1
var players: Array[String] = []
var turn := 0
var results: Array = []

# Tournament state (empty/inactive during an all-play race).
var tournament := false
var bracket: Dictionary = {}
var round_index := 0
var match_index := 0
var leg := 0
var match_history: Array = []
var _first_leg: Variant = null


## Starts a Pass & Play session. `tournament_play` switches from the all-play
## race to a single-elimination bracket. `fixed_seed` is only for tests: 0
## picks a fresh random seed.
func start_party(match_mode: String, match_goal: int, names: Array, tournament_play := false,
		fixed_seed: int = 0) -> void:
	active = true
	mode = match_mode if match_mode in MatchRules.MODES else "versus"
	goal = MatchRules.clean_goal(match_goal)
	players.clear()
	for i in range(names.size()):
		players.append(MatchRules.clean_name(str(names[i]), "PLAYER %d" % (i + 1)))
	if players.size() < MIN_PLAYERS:
		players.append("PLAYER 2")
	if players.size() > MAX_PLAYERS:
		players.resize(MAX_PLAYERS)
	turn = 0
	results = []
	results.resize(players.size())
	if fixed_seed != 0:
		seed_value = fixed_seed
	else:
		seed_value = (randi() & 0x7fffffff) | 1
	tournament = tournament_play
	match_history = []
	if tournament:
		_init_bracket()
	else:
		bracket = {}
		round_index = 0
		match_index = 0
		leg = 0
		_first_leg = null


func reset_results() -> void:
	results = []
	results.resize(players.size())
	if tournament:
		seed_value = (randi() & 0x7fffffff) | 1
		match_history = []
		_init_bracket()
		return
	turn = 0


func clear() -> void:
	active = false
	players.clear()
	results.clear()
	turn = 0
	tournament = false
	bracket = {}
	round_index = 0
	match_index = 0
	leg = 0
	match_history = []
	_first_leg = null


func current_player() -> String:
	if turn >= 0 and turn < players.size():
		return players[turn]
	return "PLAYER"


func record_result(result: Dictionary) -> void:
	if not active:
		return
	if tournament:
		_record_tour_result(result)
		return
	if turn < 0 or turn >= players.size():
		return
	if results.size() != players.size():
		results.resize(players.size())
	var clean := result.duplicate(true)
	clean["name"] = players[turn]
	results[turn] = clean


func advance() -> void:
	if tournament:
		_advance_tour()
		return
	if turn < players.size():
		turn += 1


func is_last_turn() -> bool:
	if tournament:
		return tournament_complete()
	return turn >= players.size() - 1


## True when this player's turn is recorded and at least the next player is not
## the current one (used by the finish overlay).
func has_result(index: int) -> bool:
	return index >= 0 and index < results.size() and typeof(results[index]) == TYPE_DICTIONARY \
		and not (results[index] as Dictionary).is_empty()


## Ranked standings for the whole all-play party. Players whose turn has not
## been played yet appear at the bottom with zeroes and "pending": true.
## (Tournament sessions use the bracket and match_history instead.)
func standings() -> Array:
	var entries: Array = []
	for i in range(players.size()):
		if has_result(i):
			var entry: Dictionary = (results[i] as Dictionary).duplicate(true)
			entry["id"] = i
			entry["name"] = players[i]
			entry["eliminated"] = not bool(entry.get("won", false))
			entries.append(entry)
		else:
			entries.append({
				"id": i, "name": players[i], "lines": 0, "score": 0,
				"elapsed": 0.0, "won": false, "eliminated": false, "pending": true,
			})
	return MatchRules.rank_entries(entries)


# -------------------------------------------------------------- tournament

func _init_bracket() -> void:
	bracket = MatchRules.build_bracket(players.size(), seed_value)
	round_index = 0
	match_index = 0
	leg = 0
	_first_leg = null
	_seek_tour_match(0, 0)


## Moves the cursor to the next undecided match at or after
## (from_round, from_match). Returns false when the bracket is complete.
func _seek_tour_match(from_round: int, from_match: int) -> bool:
	var rounds: Array = bracket.get("rounds", [])
	for r in range(maxi(0, from_round), rounds.size()):
		var list: Array = rounds[r]
		var start := from_match if r == from_round else 0
		for mi in range(maxi(0, start), list.size()):
			var mt: Dictionary = list[mi]
			if bool(mt.get("done", false)):
				continue
			round_index = r
			match_index = mi
			leg = 0
			_first_leg = null
			turn = int(mt.get("a", 0))
			return true
	var champ := MatchRules.bracket_champion(bracket)
	if champ >= 0:
		turn = champ
	return false


func _record_tour_result(result: Dictionary) -> void:
	var mt := tournament_match()
	if mt.is_empty():
		return
	var clean := result.duplicate(true)
	var a_idx := int(mt.get("a", 0))
	var b_idx := int(mt.get("b", -1))
	if leg == 0:
		clean["name"] = players[a_idx]
		clean["player"] = a_idx
		_first_leg = clean
		if not bool(clean.get("won", false)) and b_idx >= 0:
			# Topping out loses the bout at once: the opponent advances
			# without having to play the second run.
			_resolve_tour_bout(a_idx, b_idx, b_idx, a_idx, clean, {})
		return
	if b_idx < 0:
		return
	clean["name"] = players[b_idx]
	clean["player"] = b_idx
	var first: Dictionary = _first_leg if typeof(_first_leg) == TYPE_DICTIONARY else {}
	var winner_slot := MatchRules.bout_winner(first, clean)
	if winner_slot < 0:
		_resolve_tour_bout(a_idx, b_idx, -1, -1, first, clean)
	elif winner_slot == 0:
		_resolve_tour_bout(a_idx, b_idx, a_idx, b_idx, first, clean)
	else:
		_resolve_tour_bout(a_idx, b_idx, b_idx, a_idx, first, clean)


## Closes the bout in progress: records it in match_history, carries the
## winner into the next round and leaves the cursor in the resolved state so
## advance() moves on to the next match (or the champion).
func _resolve_tour_bout(a_idx: int, b_idx: int, winner_idx: int, loser_idx: int,
		first: Dictionary, second: Dictionary) -> void:
	var winner_name := players[winner_idx] if winner_idx >= 0 and winner_idx < players.size() else ""
	var loser_name := players[loser_idx] if loser_idx >= 0 and loser_idx < players.size() else ""
	match_history.append({
		"round": round_index, "match": match_index,
		"round_name": MatchRules.bracket_round_name(round_index, bracket_rounds()),
		"a": a_idx, "b": b_idx, "winner": winner_idx, "loser": loser_idx,
		"winner_name": winner_name, "loser_name": loser_name,
		"first": first.duplicate(true), "second": second.duplicate(true),
		"skipped": second.is_empty(),
	})
	MatchRules.bracket_record_winner(bracket, round_index, match_index, winner_idx)
	_first_leg = null
	leg = 1


func _advance_tour() -> void:
	if tournament_complete():
		# Final decided: leave the cursor on the champion.
		var champ := champion_index()
		if champ >= 0:
			round_index = maxi(0, bracket_rounds() - 1)
			match_index = 0
			turn = champ
			leg = 1
		return
	var mt := tournament_match()
	if mt.is_empty():
		return
	if leg == 0 and int(mt.get("b", -1)) >= 0:
		leg = 1
		turn = int(mt.get("b", -1))
		return
	if _seek_tour_match(round_index, match_index + 1):
		return
	# Bracket finished: leave the cursor on the champion.
	var champ := MatchRules.bracket_champion(bracket)
	if champ >= 0:
		round_index = maxi(0, bracket_rounds() - 1)
		match_index = 0
		turn = champ
		leg = 1


func bracket_rounds() -> int:
	if bracket.is_empty():
		return 0
	return (bracket.get("rounds", []) as Array).size()


## The match currently being played ({} once the tournament is complete).
func tournament_match() -> Dictionary:
	if not tournament or bracket.is_empty() or tournament_complete():
		return {}
	return MatchRules.bracket_match(bracket, round_index, match_index)


## Result of the first run of the bout in progress (leg 1 only), or {}.
func first_leg_result() -> Dictionary:
	if typeof(_first_leg) == TYPE_DICTIONARY:
		return (_first_leg as Dictionary).duplicate(true)
	return {}


func tournament_opponent_index() -> int:
	var mt := tournament_match()
	if mt.is_empty():
		return -1
	if leg == 0:
		return int(mt.get("b", -1))
	return int(mt.get("a", -1))


func tournament_opponent_name() -> String:
	var idx := tournament_opponent_index()
	if idx >= 0 and idx < players.size():
		return players[idx]
	return ""


func tournament_round_name() -> String:
	if bracket.is_empty():
		return ""
	return MatchRules.bracket_round_name(round_index, bracket_rounds())


func tournament_match_label() -> String:
	var mt := tournament_match()
	if mt.is_empty():
		return tournament_round_name()
	var list: Array = (bracket.get("rounds", []) as Array)[round_index]
	return "%s · MATCH %d OF %d" % [tournament_round_name(), match_index + 1, list.size()]


## True when the match in progress has been decided (both runs recorded).
## Stays true on the final after the tournament is complete.
func bout_resolved() -> bool:
	if not tournament or bracket.is_empty():
		return false
	return bool(MatchRules.bracket_match(bracket, round_index, match_index).get("done", false))


func tournament_complete() -> bool:
	return tournament and not bracket.is_empty() and MatchRules.bracket_is_complete(bracket)


func champion_index() -> int:
	if not tournament or bracket.is_empty():
		return -1
	return MatchRules.bracket_champion(bracket)


func champion_name() -> String:
	var idx := champion_index()
	if idx >= 0 and idx < players.size():
		return players[idx]
	return ""


## What happens after advance(): the next player to take the device and their
## opponent. Empty when the tournament is complete.
func next_up_preview() -> Dictionary:
	if not tournament or tournament_complete() or bracket.is_empty():
		return {}
	var mt := tournament_match()
	if leg == 0 and not mt.is_empty() and not bool(mt.get("done", false)) \
			and int(mt.get("b", -1)) >= 0:
		return {"round": round_index, "match": match_index, "leg": 1,
			"player": int(mt.get("b", -1)), "opponent": int(mt.get("a", -1))}
	var rounds: Array = bracket.get("rounds", [])
	for r in range(round_index, rounds.size()):
		var list: Array = rounds[r]
		var start := match_index + 1 if r == round_index else 0
		for mi in range(start, list.size()):
			var m: Dictionary = list[mi]
			if not bool(m.get("done", false)):
				return {"round": r, "match": mi, "leg": 0,
					"player": int(m.get("a", -1)), "opponent": int(m.get("b", -1))}
	return {}


## Final standings for a tournament: champion first, then the round each
## player was knocked out in (later rounds rank higher), then total lines and
## score across all of that player's runs. Each entry carries a 1-based rank,
## the player's bracket index as id, and their totals.
func tournament_standings() -> Array:
	if not tournament or bracket.is_empty():
		return []
	var champ := champion_index()
	var entries: Array = []
	for i in range(players.size()):
		var total_lines := 0
		var total_score := 0
		var total_elapsed := 0.0
		for raw in match_history:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var rec: Dictionary = raw
			for key in ["first", "second"]:
				var run: Variant = rec.get(key, null)
				if typeof(run) == TYPE_DICTIONARY and int((run as Dictionary).get("player", -1)) == i:
					total_lines += int((run as Dictionary).get("lines", 0))
					total_score += int((run as Dictionary).get("score", 0))
					total_elapsed += float((run as Dictionary).get("elapsed", 0.0))
		entries.append({
			"id": i, "name": players[i], "lines": total_lines, "score": total_score,
			"elapsed": total_elapsed, "won": i == champ,
			"exit": MatchRules.bracket_exit_round(bracket, i),
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var aw := bool(a.get("won", false))
		var bw := bool(b.get("won", false))
		if aw != bw:
			return aw
		var ae := int(a.get("exit", -1))
		var be := int(b.get("exit", -1))
		if ae != be:
			return ae > be
		var al := int(a.get("lines", 0))
		var bl := int(b.get("lines", 0))
		if al != bl:
			return al > bl
		var asc := int(a.get("score", 0))
		var bsc := int(b.get("score", 0))
		if asc != bsc:
			return asc > bsc
		return int(a.get("id", 0)) < int(b.get("id", 0))
	)
	for i in range(entries.size()):
		(entries[i] as Dictionary)["rank"] = i + 1
	return entries


## One line per bracket round, for overlays and tests.
func bracket_lines() -> Array[String]:
	if bracket.is_empty():
		return []
	return MatchRules.bracket_lines(bracket, players)
