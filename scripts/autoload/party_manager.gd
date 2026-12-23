extends Node

## Autoload: Pass & Play party state.
##
## 2–4 players take turns on one device. Each turn runs in its own GameScreen
## instance against the same goal (40 lines) and the same seeded piece
## sequence; finishing a turn stores the result here and reloads the scene for
## the next player. Nothing is written to the local leaderboard or statistics —
## party runs are their own thing.

const MIN_PLAYERS := MatchRules.MIN_PLAYERS
const MAX_PLAYERS := MatchRules.MAX_PLAYERS

var active := false
var mode := "versus"
var goal := MatchRules.GOAL
var seed_value := 1
var players: Array[String] = []
var turn := 0
var results: Array = []


func start_party(match_mode: String, match_goal: int, names: Array) -> void:
	active = true
	mode = match_mode if match_mode in MatchRules.MODES else "versus"
	goal = match_goal if match_goal > 0 else MatchRules.GOAL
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
	seed_value = (randi() & 0x7fffffff) | 1


func reset_results() -> void:
	turn = 0
	results = []
	results.resize(players.size())


func clear() -> void:
	active = false
	players.clear()
	results.clear()
	turn = 0


func current_player() -> String:
	if turn >= 0 and turn < players.size():
		return players[turn]
	return "PLAYER"


func record_result(result: Dictionary) -> void:
	if not active or turn < 0 or turn >= players.size():
		return
	if results.size() != players.size():
		results.resize(players.size())
	var clean := result.duplicate(true)
	clean["name"] = players[turn]
	results[turn] = clean


func advance() -> void:
	if turn < players.size():
		turn += 1


func is_last_turn() -> bool:
	return turn >= players.size() - 1


## True when this player's turn is recorded and at least the next player is not
## the current one (used by the finish overlay).
func has_result(index: int) -> bool:
	return index >= 0 and index < results.size() and typeof(results[index]) == TYPE_DICTIONARY \
		and not (results[index] as Dictionary).is_empty()


## Ranked standings for the whole party. Players whose turn has not been played
## yet appear at the bottom with zeroes and "pending": true.
func standings() -> Array:
	var entries: Array = []
	for i in range(players.size()):
		if has_result(i):
			var entry: Dictionary = (results[i] as Dictionary).duplicate(true)
			entry["id"] = i
			entry["name"] = players[i]
			entries.append(entry)
		else:
			entries.append({
				"id": i, "name": players[i], "lines": 0, "score": 0,
				"elapsed": 0.0, "won": false, "eliminated": false, "pending": true,
			})
	return MatchRules.rank_entries(entries)
