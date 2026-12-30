extends Node

## Autoload: LAN multiplayer for 2–8 players (Windows and Android builds).
##
## Architecture:
##  * One player hosts an ENet server on PORT; the others connect to the host.
##  * The host owns the lobby roster (names, ready flags), the match format
##    (all-play race or knockout tournament) and broadcasts them.
##  * During a match every player runs their own game locally and only sends
##    progress (lines, score, elapsed) and the final result to the host, which
##    relays it. There is no garbage/attack packet: line clears can never touch
##    another player's board.
##  * ALL-PLAY RACE — the first player to reach the line goal wins. Topping out
##    means losing: a topped-out player is eliminated; if only one player is
##    left running, that player wins, and if nobody reaches the goal and nobody
##    is left running there is no winner.
##  * TOURNAMENT — the host draws a single-elimination bracket
##    (MatchRules.build_bracket) with random seeding and first-round byes for
##    odd counts. Every round pairs players into 1v1 bouts that run at the same
##    time on each pair's devices; everyone else waits on the round overlay.
##    Reaching the line goal wins a bout at once (the opponent is eliminated
##    even if still playing). Topping out loses the bout at once too: the
##    opponent advances even if still mid-run, and if both players have topped
##    out the bout is closed with nobody advancing. The host advances winners,
##    starts the next round and ends the tournament when one champion remains.
##    Waiting and eliminated players can watch the live bout through small
##    board snapshots.
##  * Hosts advertise the lobby over UDP broadcast so nearby devices can find
##    each other without typing an address (DISCOVERY_PORT).
##
## Browsers cannot open raw sockets, so LAN play is unavailable on the web
## build (Pass & Play and Tournament on one device are the browser
## multiplayer). `lan_available()` reports that and every network entry point
## is a safe no-op when it is false.

const PORT := 47800
const DISCOVERY_PORT := 47801
const DISCOVERY_MAGIC := "BBGLOBBY"
const DISCOVERY_VERSION := "1"
const DISCOVERY_TIMEOUT_MS := 3500
const MIN_PLAYERS := MatchRules.MIN_PLAYERS
const MAX_PLAYERS := MatchRules.MAX_PLAYERS
const PROGRESS_INTERVAL := 0.2
## How often a live tournament player publishes a miniature board snapshot so
## waiting and eliminated players can watch the match in progress.
const SPECTATE_INTERVAL := 0.15
const SPECTATE_CELLS := 200
## ENet's stock peer timeout drops a silent peer after roughly 5–8 seconds
## (32 retries with a 5 s floor, 30 s ceiling). Family Wi-Fi and a laptop
## briefly stalling or sleeping need more room: keep a silent peer connected
## for about 20–40 seconds, then still drop it in bounded time.
const PEER_TIMEOUT_LIMIT := 64
const PEER_TIMEOUT_MIN_MS := 20000
const PEER_TIMEOUT_MAX_MS := 45000
## How long a leaving host keeps the old socket open after sending its
## "host left" notice, so clients process the notice before the disconnect.
const HOST_NOTICE_GRACE := 0.5

signal lobby_changed
signal match_started
signal progress_changed
signal match_ended
signal returned_to_lobby
signal session_ended(reason: String)
signal discovered_changed
signal notice(text: String, bad: bool)
## Emitted on the host and on every client when a new tournament round's
## pairings go live (not emitted for the opening round: that arrives with
## match_started).
signal tour_round_started(round_index: int)
## Emitted whenever a player's live board snapshot is stored or cleared.
signal spectate_changed

var session_active := false
var is_host := false
var host_address := ""
var players: Dictionary = {}
var order: Array[int] = []
var match_mode := "versus"
var goal := MatchRules.GOAL
var seed_value := 1
var match_running := false
var match_over := false
var winner_id := 0
var final_standings: Array = []
var local_finished := false
var local_won := false
var discovered: Dictionary = {}

# Tournament state. `tournament` doubles as the lobby's format toggle on the
# host (and is mirrored to clients in the lobby state and at match start).
# `bracket_order` maps bracket player indices to peer ids and never changes
# once the tournament starts; a peer that leaves simply resolves to id 0.
var tournament := false
var bracket: Dictionary = {}
var bracket_order: Array[int] = []
var tour_round := 0
var champion_id := 0
## Latest live board snapshot per peer id, used by the tournament spectator
## view. Snapshots are tiny and replaced in place; `spectate_rev` lets views
## notice a change without rebuilding the overlay.
var spectate: Dictionary = {}
var spectate_rev := 0

var _peer: ENetMultiplayerPeer
var _beacon: PacketPeerUDP
var _listener: PacketPeerUDP
var _beacon_timer := 0.0
var _pending_name := ""
var _want_listen := false
var _keep_awake := false
var _retiring_peers: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


## LAN play needs raw UDP sockets, which the browser sandbox does not provide.
static func lan_available() -> bool:
	return not OS.has_feature("web")


## Best LAN IPv4 address other devices on the same Wi-Fi can use to reach this
## machine, or "" when no private address is available. It is only a hint shown
## in the host lobby: players can also pick the host from the discovered list.
static func local_address() -> String:
	var preferred: Array[String] = []
	var fallback: Array[String] = []
	for raw in IP.get_local_addresses():
		var addr := str(raw)
		if addr.contains(":") or addr == "127.0.0.1" or addr.begins_with("169.254."):
			continue
		var parts := addr.split(".")
		if parts.size() != 4:
			continue
		var a := int(parts[0])
		var b := int(parts[1])
		if a == 10 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b <= 31):
			preferred.append(addr)
		elif a > 0 and a < 224 and addr != "0.0.0.0":
			fallback.append(addr)
	preferred.append_array(fallback)
	if preferred.is_empty():
		return ""
	return preferred[0]


func local_id() -> int:
	if is_host:
		return 1
	if session_active and multiplayer != null and multiplayer.multiplayer_peer != null:
		return multiplayer.get_unique_id()
	return 1


func local_player_name() -> String:
	var id := local_id()
	if players.has(id):
		return str((players[id] as Dictionary).get("name", "PLAYER"))
	return "PLAYER"


func player_count() -> int:
	return players.size()


func is_ready_to_start() -> bool:
	if not is_host or not session_active or match_running:
		return false
	if players.size() < MIN_PLAYERS:
		return false
	for id in order:
		if id != 1 and players.has(id) and not bool((players[id] as Dictionary).get("ready", false)):
			return false
	return true


func _new_player(id: int, pname: String, ready: bool) -> Dictionary:
	return {
		"id": id, "name": pname, "ready": ready, "lines": 0, "score": 0, "elapsed": 0.0,
		"over": false, "finished": false, "won": false, "left": false,
		"level": 0, "pieces": 0, "tetrises": 0, "tspins": 0,
	}


func _clean_mode(value: String) -> String:
	return value if value in MatchRules.MODES else "versus"


func _clean_goal(value: int) -> int:
	return MatchRules.clean_goal(value)


func _reset_match_state() -> void:
	match_running = false
	match_over = false
	winner_id = 0
	final_standings = []
	local_finished = false
	local_won = false
	tournament = false
	bracket = {}
	bracket_order = []
	tour_round = 0
	champion_id = 0
	spectate = {}
	spectate_rev += 1


func _reset_session() -> void:
	_set_keep_awake(false)
	session_active = false
	is_host = false
	host_address = ""
	players = {}
	order = []
	_pending_name = ""
	goal = MatchRules.GOAL
	_reset_match_state()


## Keeps the display and system awake for the whole LAN session (lobby, match
## and standings) so an idle host or player is never dropped because a laptop
## or phone went to sleep. Headless test runs have no display to keep on.
func _set_keep_awake(on: bool) -> void:
	if _keep_awake == on:
		return
	_keep_awake = on
	if not lan_available():
		return
	var server := DisplayServer.get_name()
	if server == "headless" or server == "headless_display" or server == "web":
		return
	DisplayServer.screen_set_keep_on(on)


## Settles how long a LAN peer may go silent before ENet drops it.
func _tune_peer(id: int) -> void:
	if _peer == null or (not is_host and id != 1):
		return
	var ep := _peer.get_peer(id)
	if ep != null:
		ep.set_timeout(PEER_TIMEOUT_LIMIT, PEER_TIMEOUT_MIN_MS, PEER_TIMEOUT_MAX_MS)


# ------------------------------------------------------------------- lobby

func host_game(pname: String, mode_id: String = "versus", tournament_mode := false,
		match_goal: int = MatchRules.GOAL) -> bool:
	if not lan_available():
		notice.emit("LAN play is only available in the Windows and Android apps.", true)
		return false
	leave(true)
	_close_retiring_peers()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		notice.emit("Could not host a LAN game (UDP port %d is unavailable)." % PORT, true)
		return false
	_peer = peer
	multiplayer.multiplayer_peer = peer
	is_host = true
	session_active = true
	_set_keep_awake(true)
	host_address = ""
	match_mode = _clean_mode(mode_id)
	goal = _clean_goal(match_goal)
	seed_value = (randi() & 0x7fffffff) | 1
	_reset_match_state()
	tournament = tournament_mode
	players = {1: _new_player(1, MatchRules.clean_name(pname, "HOST"), true)}
	order = [1]
	_start_beacon()
	lobby_changed.emit()
	return true


func join_game(address: String, pname: String) -> bool:
	if not lan_available():
		notice.emit("LAN play is only available in the Windows and Android apps.", true)
		return false
	var target := address.strip_edges()
	if target.is_empty():
		notice.emit("Enter the host's address or pick a game from the list.", true)
		return false
	# Accept "host:port" as well as a plain address.
	if target.contains(":"):
		target = target.get_slice(":", 0)
	leave(true)
	_close_retiring_peers()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(target, PORT)
	if err != OK:
		notice.emit("Could not start a LAN connection to %s." % target, true)
		return false
	_peer = peer
	multiplayer.multiplayer_peer = peer
	is_host = false
	session_active = true
	_set_keep_awake(true)
	host_address = target
	_pending_name = MatchRules.clean_name(pname, "PLAYER")
	players = {}
	order = []
	_reset_match_state()
	notice.emit("Connecting to %s…" % target, false)
	lobby_changed.emit()
	return true


func set_local_ready(ready: bool) -> void:
	if not session_active or match_running:
		return
	if is_host:
		# The host is always ready.
		return
	rpc_id(1, "_srv_set_ready", ready)


func start_match() -> bool:
	if not is_host or not session_active or match_running:
		return false
	if players.size() < MIN_PLAYERS:
		notice.emit("At least %d players are needed for a LAN match." % MIN_PLAYERS, true)
		return false
	for id in order:
		if id != 1 and players.has(id) and not bool((players[id] as Dictionary).get("ready", false)):
			notice.emit("Waiting for every player to press READY.", true)
			return false
	seed_value = (randi() & 0x7fffffff) | 1
	var roster: Dictionary = {}
	for id in order:
		if players.has(id):
			roster[id] = _new_player(id, str((players[id] as Dictionary)["name"]), true)
	players = roster
	var want_tournament := tournament
	_reset_match_state()
	tournament = want_tournament
	if tournament:
		bracket_order = order.duplicate()
		bracket = MatchRules.build_bracket(order.size(), seed_value)
		tour_round = 0
		champion_id = 0
	match_running = true
	rpc("_cli_start", match_mode, goal, seed_value, order.duplicate(), players.duplicate(true),
		tournament, bracket.duplicate(true), bracket_order.duplicate(), tour_round)
	_stop_beacon()
	match_started.emit()
	return true


func return_to_lobby() -> void:
	if not is_host or not session_active:
		return
	# The host's chosen format (race / tournament) and line goal survive going
	# back to the lobby; everything about the finished bracket is dropped.
	var keep_tournament := tournament
	_reset_match_state()
	tournament = keep_tournament
	for id in order:
		if players.has(id):
			var previous: Dictionary = players[id]
			players[id] = _new_player(id, str(previous.get("name", "PLAYER")), bool(previous.get("ready", true)))
	rpc("_cli_back_to_lobby", _lobby_state())
	_start_beacon()
	returned_to_lobby.emit()


func leave(silent: bool = false) -> void:
	var had_session := session_active
	var retire_host_peer := false
	if had_session and is_host and _peer != null:
		# Best effort: tell every client the host is closing the session so
		# they see why, instead of a generic lost-connection message. The RPC
		# flushes immediately; a lost packet falls back to that message.
		rpc("_cli_host_closed", _host_closed_reason())
		retire_host_peer = _host_peer_has_clients(_peer)
	_stop_beacon()
	# Mark the session over BEFORE detaching the peer: detaching can deliver a
	# pending peer_disconnected in the same poll, and that must not be handled
	# as a guest leaving a live lobby (the peer is gone by then).
	_reset_session()
	if _peer != null:
		if multiplayer.multiplayer_peer == _peer:
			multiplayer.multiplayer_peer = null
		if retire_host_peer:
			# Hold the socket for a moment so the notice is handled before the
			# disconnect packets arrive in the same poll.
			_retire_peer(_peer)
		else:
			_peer.close()
		_peer = null
	if had_session and not silent:
		lobby_changed.emit()


func _host_peer_has_clients(peer: ENetMultiplayerPeer) -> bool:
	if peer == null:
		return false
	var host := peer.get_host()
	if host == null:
		return false
	for raw in host.get_peers():
		var ep := raw as ENetPacketPeer
		if ep != null and ep.is_active():
			return true
	return false


## Closes the old host socket after a short grace period. The host's notice
## travels as its own UDP datagram; a disconnect sent right behind it would be
## processed in the same client poll and hide the notice.
func _retire_peer(peer: ENetMultiplayerPeer) -> void:
	if not _host_peer_has_clients(peer):
		peer.close()
		return
	_retiring_peers.append({"peer": peer, "left": HOST_NOTICE_GRACE})


func _close_retiring_peers() -> void:
	for raw in _retiring_peers:
		var peer: ENetMultiplayerPeer = (raw as Dictionary).get("peer")
		if peer != null:
			peer.close()
	_retiring_peers.clear()


## Closes each retired host socket once its notice grace period has elapsed.
func _tick_retiring_peers(delta: float) -> void:
	if _retiring_peers.is_empty():
		return
	var keep: Array = []
	for raw in _retiring_peers:
		var entry: Dictionary = raw
		entry["left"] = float(entry.get("left", 0.0)) - delta
		var peer: ENetMultiplayerPeer = entry.get("peer")
		if peer == null:
			continue
		if float(entry["left"]) <= 0.0:
			peer.close()
		else:
			keep.append(entry)
	_retiring_peers = keep


func _lobby_state() -> Dictionary:
	return {"order": order.duplicate(), "players": players.duplicate(true),
		"running": match_running, "mode": match_mode, "tournament": tournament,
		"goal": goal}


## Why the host is closing the session, phrased for the other players' screens.
func _host_closed_reason() -> String:
	if match_running and not match_over:
		return "The host ended the LAN match."
	return "The host closed the LAN lobby."


func _apply_lobby_state(state: Dictionary) -> void:
	if state.has("mode"):
		match_mode = _clean_mode(str(state["mode"]))
	if state.has("tournament"):
		tournament = bool(state["tournament"])
	if state.has("goal"):
		goal = _clean_goal(int(state["goal"]))
	order = []
	for value in state.get("order", []):
		order.append(int(value))
	players = {}
	var raw: Variant = state.get("players", {})
	if typeof(raw) == TYPE_DICTIONARY:
		for key in (raw as Dictionary).keys():
			var entry: Variant = (raw as Dictionary)[key]
			if typeof(entry) == TYPE_DICTIONARY:
				players[int(key)] = (entry as Dictionary).duplicate(true)


func _broadcast_lobby() -> void:
	rpc("_cli_lobby", _lobby_state())


func _host_lobby_changed() -> void:
	_broadcast_lobby()
	lobby_changed.emit()


func _name_taken(candidate: String) -> bool:
	for id in players.keys():
		if str((players[id] as Dictionary).get("name", "")).to_lower() == candidate.to_lower():
			return true
	return false


func _unique_name(raw: String, fallback: String) -> String:
	var base := MatchRules.clean_name(raw, fallback)
	var candidate := base
	var suffix := 2
	while _name_taken(candidate):
		var tail := " %d" % suffix
		candidate = base.left(maxi(1, MatchRules.MAX_NAME_LENGTH - tail.length())) + tail
		suffix += 1
	return candidate


func _on_peer_connected(id: int) -> void:
	# The client introduces itself with _srv_hello; nothing to do until then.
	# The host tunes every guest; a client only ever talks to peer 1 (the host).
	if is_host or id == 1:
		_tune_peer(id)


func _on_peer_disconnected(id: int) -> void:
	if is_host and session_active:
		_host_remove_peer(id)


func _on_connected_to_server() -> void:
	if not session_active or is_host:
		return
	_tune_peer(1)
	rpc_id(1, "_srv_hello", _pending_name)


func _on_connection_failed() -> void:
	if not session_active or is_host:
		return
	var target := host_address
	_abort_client("Could not reach the host at %s. Make sure the host is still in the LAN lobby and both devices are on the same Wi-Fi." % target)


func _on_server_disconnected() -> void:
	if not session_active or is_host:
		return
	# No host-closed notice arrived first: the link died (host asleep, app
	# killed, Wi-Fi dropped) or ENet timed the peer out.
	_abort_client("Lost connection to the host. The host may have quit, or their device went to sleep or left the Wi-Fi.")


func _abort_client(reason: String) -> void:
	_stop_beacon()
	if _peer != null:
		if multiplayer.multiplayer_peer == _peer:
			multiplayer.multiplayer_peer = null
		_peer.close()
		_peer = null
	var was_session := session_active
	_reset_session()
	notice.emit(reason, true)
	if was_session:
		session_ended.emit(reason)
	lobby_changed.emit()


func _host_remove_peer(id: int) -> void:
	if not players.has(id):
		return
	var was_running := match_running and not match_over
	var p: Dictionary = players[id]
	if was_running and not bool(p.get("finished", false)):
		var pseudo := {
			"lines": int(p.get("lines", 0)), "score": int(p.get("score", 0)),
			"elapsed": float(p.get("elapsed", 0.0)), "won": false, "over": true,
			"left": true, "level": int(p.get("level", 0)), "pieces": int(p.get("pieces", 0)),
		}
		# Relay the leaving result BEFORE resolving it: resolving can end the
		# race or open the next tournament round, and those must reach clients
		# after the stale finish for the roster it belongs to.
		rpc("_cli_finish", id, pseudo)
		_host_apply_finish(id, pseudo)
	players.erase(id)
	order.erase(id)
	if match_running and not match_over and order.is_empty():
		_reset_match_state()
	elif tournament and match_running and not match_over:
		# The peer is gone now: their bout (if any) becomes a walkover and the
		# tournament keeps moving for everyone else.
		_host_tour_check_round()
	_broadcast_lobby()
	lobby_changed.emit()


# --------------------------------------------------------------------- RPC

@rpc("any_peer", "call_remote", "reliable")
func _srv_hello(pname: String) -> void:
	if not is_host or not session_active:
		return
	var id := multiplayer.get_remote_sender_id()
	if match_running or players.size() >= MAX_PLAYERS:
		var reason := "The lobby is full."
		if match_running:
			reason = "That match has already started. Ask the host to return everyone to the LAN lobby."
		rpc_id(id, "_cli_reject", reason)
		return
	if not players.has(id):
		order.append(id)
		players[id] = _new_player(id, _unique_name(pname, "PLAYER %d" % (players.size() + 1)), false)
	_host_lobby_changed()


@rpc("any_peer", "call_remote", "reliable")
func _srv_set_ready(ready: bool) -> void:
	if not is_host or not session_active or match_running:
		return
	var id := multiplayer.get_remote_sender_id()
	if players.has(id) and id != 1:
		(players[id] as Dictionary)["ready"] = ready
		_host_lobby_changed()


@rpc("authority", "call_remote", "reliable")
func _cli_lobby(state: Dictionary) -> void:
	if is_host or not session_active:
		return
	_apply_lobby_state(state)
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _cli_reject(reason: String) -> void:
	if is_host or not session_active:
		return
	_abort_client(reason)


## Sent by the host just before it closes the session (leaving the match,
## returning to the menu or closing the lobby), so clients can tell a
## deliberate end from a lost link.
@rpc("authority", "call_remote", "reliable")
func _cli_host_closed(reason: String) -> void:
	if is_host or not session_active:
		return
	_abort_client(reason)


@rpc("authority", "call_remote", "reliable")
func _cli_start(mode_id: String, match_goal: int, match_seed: int, match_order: Array,
		roster: Dictionary, is_tournament: bool = false, bracket_data: Dictionary = {},
		bracket_order_ids: Array = [], round_index: int = 0) -> void:
	if is_host or not session_active:
		return
	match_mode = _clean_mode(mode_id)
	goal = _clean_goal(match_goal)
	seed_value = match_seed
	order = []
	for value in match_order:
		order.append(int(value))
	_apply_lobby_state({"order": order, "players": roster, "tournament": is_tournament})
	for id in order:
		if players.has(id):
			var p: Dictionary = players[id]
			for key in ["lines", "score", "elapsed", "over", "finished", "won", "left"]:
				p[key] = false if key in ["over", "finished", "won", "left"] else (0.0 if key == "elapsed" else 0)
	_reset_match_state()
	tournament = is_tournament
	if tournament:
		bracket = bracket_data.duplicate(true)
		bracket_order = []
		for value in bracket_order_ids:
			bracket_order.append(int(value))
		tour_round = int(round_index)
		champion_id = 0
	match_running = true
	match_started.emit()


@rpc("any_peer", "call_remote", "reliable")
func _srv_progress(progress_lines: int, progress_score: int, over_now: bool, elapsed_now: float) -> void:
	if not is_host or not session_active or not match_running:
		return
	var id := multiplayer.get_remote_sender_id()
	if tournament and not is_player_playing(id):
		return
	if _apply_progress(id, progress_lines, progress_score, over_now, elapsed_now):
		rpc("_cli_progress", id, progress_lines, progress_score, over_now, elapsed_now)


@rpc("authority", "call_remote", "reliable")
func _cli_progress(id: int, progress_lines: int, progress_score: int, over_now: bool, elapsed_now: float) -> void:
	if is_host or not session_active:
		return
	_apply_progress(int(id), progress_lines, progress_score, over_now, elapsed_now)


func _apply_progress(id: int, progress_lines: int, progress_score: int, over_now: bool, elapsed_now: float) -> bool:
	if not players.has(id):
		return false
	var p: Dictionary = players[id]
	if bool(p.get("finished", false)):
		return false
	var changed := false
	var clean_lines := maxi(0, progress_lines)
	var clean_score := maxi(0, progress_score)
	var clean_elapsed := maxf(0.0, elapsed_now)
	if int(p.get("lines", 0)) != clean_lines:
		p["lines"] = clean_lines
		changed = true
	if int(p.get("score", 0)) != clean_score:
		p["score"] = clean_score
		changed = true
	if clean_elapsed > float(p.get("elapsed", 0.0)):
		p["elapsed"] = clean_elapsed
		changed = true
	if over_now and not bool(p.get("over", false)):
		p["over"] = true
		changed = true
	if changed:
		progress_changed.emit()
	return changed


func push_progress(progress_lines: int, progress_score: int, over_now: bool, elapsed_now: float) -> void:
	if not session_active or not match_running or match_over or local_finished:
		return
	if tournament and not is_player_playing(local_id()):
		return
	if is_host:
		_apply_progress(1, progress_lines, progress_score, over_now, elapsed_now)
		rpc("_cli_progress", 1, progress_lines, progress_score, over_now, elapsed_now)
	else:
		rpc_id(1, "_srv_progress", progress_lines, progress_score, over_now, elapsed_now)


## Keeps a live board snapshot small and well-formed before it is stored or
## relayed. `cells` is a 10x20 grid (0 empty, 1..7 colour index + 1); `piece`
## holds x,y pairs for the active piece.
func _sanitize_spectate(snapshot: Dictionary) -> Dictionary:
	var cells := PackedByteArray()
	var raw_cells: Variant = snapshot.get("cells", PackedByteArray())
	if typeof(raw_cells) == TYPE_PACKED_BYTE_ARRAY:
		cells = (raw_cells as PackedByteArray).duplicate()
	if cells.size() != SPECTATE_CELLS:
		cells.resize(SPECTATE_CELLS)
	var piece := PackedInt32Array()
	var raw_piece: Variant = snapshot.get("piece", PackedInt32Array())
	if typeof(raw_piece) == TYPE_PACKED_INT32_ARRAY:
		piece = (raw_piece as PackedInt32Array).duplicate()
	if piece.size() % 2 != 0:
		piece.resize(piece.size() - 1)
	if piece.size() > 16:
		piece.resize(16)
	return {
		"cells": cells, "piece": piece,
		"piece_color": clampi(int(snapshot.get("piece_color", -1)), -1, 6),
		"lines": maxi(0, int(snapshot.get("lines", 0))),
		"score": maxi(0, int(snapshot.get("score", 0))),
		"elapsed": maxf(0.0, float(snapshot.get("elapsed", 0.0))),
		"finished": bool(snapshot.get("finished", false)),
		"won": bool(snapshot.get("won", false)),
	}


func _store_spectate(id: int, snapshot: Dictionary) -> void:
	spectate[id] = snapshot
	spectate_rev += 1
	spectate_changed.emit()


## Publishes this player's live board while they are playing a tournament bout.
## Snapshots travel unreliable-ordered: a lost frame is replaced 0.15 s later
## and never delays progress or finish packets.
func publish_spectate(snapshot: Dictionary) -> void:
	if not session_active or not match_running or match_over or not tournament:
		return
	if not is_player_playing(local_id()):
		return
	var clean := _sanitize_spectate(snapshot)
	if is_host:
		_store_spectate(1, clean)
		rpc("_cli_spectate", 1, clean)
	else:
		rpc_id(1, "_srv_spectate", clean)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _srv_spectate(snapshot: Dictionary) -> void:
	if not is_host or not session_active or not match_running or match_over:
		return
	var id := multiplayer.get_remote_sender_id()
	if not tournament or not is_player_playing(id):
		return
	var clean := _sanitize_spectate(snapshot)
	_store_spectate(id, clean)
	# Relay to everyone except the sender, whose own card never shows itself.
	for peer_id in multiplayer.get_peers():
		if int(peer_id) != id:
			rpc_id(int(peer_id), "_cli_spectate", id, clean)


@rpc("authority", "call_remote", "unreliable_ordered")
func _cli_spectate(id: int, snapshot: Dictionary) -> void:
	if is_host or not session_active or not match_running:
		return
	if not players.has(int(id)):
		return
	_store_spectate(int(id), _sanitize_spectate(snapshot))


func _sanitize_result(result: Dictionary) -> Dictionary:
	return {
		"won": bool(result.get("won", false)),
		"lines": maxi(0, int(result.get("lines", 0))),
		"score": maxi(0, int(result.get("score", 0))),
		"elapsed": maxf(0.0, float(result.get("elapsed", 0.0))),
		"level": maxi(0, int(result.get("level", 0))),
		"pieces": maxi(0, int(result.get("pieces", 0))),
		"tetrises": maxi(0, int(result.get("tetrises", 0))),
		"tspins": maxi(0, int(result.get("tspins", 0))),
		"left": bool(result.get("left", false)),
	}


func report_finish(result: Dictionary) -> void:
	if not session_active or not match_running or local_finished:
		return
	if tournament and not is_player_playing(local_id()):
		return
	var clean := _sanitize_result(result)
	local_finished = true
	local_won = bool(clean["won"])
	if is_host:
		# Relay the result to the clients BEFORE the host resolves it: resolving
		# can open the next tournament round with a fresh roster, and the stale
		# finish must land on the roster it belongs to.
		rpc("_cli_finish", 1, clean)
		_host_apply_finish(1, clean)
	else:
		rpc_id(1, "_srv_finish", clean)


@rpc("any_peer", "call_remote", "reliable")
func _srv_finish(result: Dictionary) -> void:
	if not is_host or not session_active or not match_running:
		return
	var id := multiplayer.get_remote_sender_id()
	var clean := _sanitize_result(result)
	if not players.has(id) or bool((players[id] as Dictionary).get("finished", false)):
		return
	if tournament and not is_player_playing(id):
		return
	# Relay first, resolve second (see report_finish): a result that completes
	# a tournament round must not reach clients after the next round's roster.
	rpc("_cli_finish", id, clean)
	_host_apply_finish(id, clean)


@rpc("authority", "call_remote", "reliable")
func _cli_finish(id: int, result: Dictionary) -> void:
	if is_host or not session_active:
		return
	_apply_finished_to_roster(int(id), _sanitize_result(result))
	progress_changed.emit()


func _apply_finished_to_roster(id: int, result: Dictionary) -> void:
	if not players.has(id):
		return
	var p: Dictionary = players[id]
	p["finished"] = true
	p["over"] = true
	p["won"] = bool(result.get("won", false))
	p["left"] = bool(result.get("left", false))
	p["lines"] = maxi(int(p.get("lines", 0)), int(result.get("lines", 0)))
	p["score"] = maxi(int(p.get("score", 0)), int(result.get("score", 0)))
	p["elapsed"] = maxf(float(p.get("elapsed", 0.0)), float(result.get("elapsed", 0.0)))
	p["level"] = int(result.get("level", p.get("level", 0)))
	p["pieces"] = int(result.get("pieces", p.get("pieces", 0)))
	p["tetrises"] = int(result.get("tetrises", p.get("tetrises", 0)))
	p["tspins"] = int(result.get("tspins", p.get("tspins", 0)))


func _host_apply_finish(id: int, result: Dictionary) -> void:
	if not players.has(id):
		return
	_apply_finished_to_roster(id, result)
	if match_over:
		progress_changed.emit()
		return
	if tournament:
		# Tournament bouts resolve per match: a goal reached wins the bout at
		# once, and a top-out loses it at once for the player who topped out.
		_host_tour_check_round()
		return
	if bool(result.get("won", false)):
		_finish_match(id)
		return
	var remaining: Array[int] = []
	for pid in order:
		if players.has(pid) and not bool((players[pid] as Dictionary).get("finished", false)):
			remaining.append(pid)
	if remaining.size() == 1 and players.size() >= 2:
		# Everyone else topped out or left: the last player standing wins.
		_finish_match(remaining[0])
		return
	if remaining.is_empty():
		# Nobody reached the goal and nobody is left running: no winner.
		_finish_match(0)
		return
	progress_changed.emit()


func _finish_match(winner: int) -> void:
	if match_over:
		return
	match_over = true
	winner_id = winner
	var entries: Array = []
	for pid in order:
		if not players.has(pid):
			continue
		var p: Dictionary = players[pid]
		entries.append({
			"id": pid, "name": str(p.get("name", "PLAYER")),
			"lines": int(p.get("lines", 0)), "score": int(p.get("score", 0)),
			"elapsed": float(p.get("elapsed", 0.0)), "won": pid == winner,
			"eliminated": pid != winner,
		})
	final_standings = MatchRules.rank_entries(entries)
	for entry in final_standings:
		var pid := int((entry as Dictionary).get("id", 0))
		if players.has(pid):
			(players[pid] as Dictionary)["rank"] = int((entry as Dictionary).get("rank", 0))
	local_won = winner == local_id()
	rpc("_cli_match_over", winner, final_standings)
	match_ended.emit()


@rpc("authority", "call_remote", "reliable")
func _cli_match_over(winner: int, standings: Array) -> void:
	if is_host or not session_active:
		return
	match_over = true
	winner_id = int(winner)
	final_standings = []
	for raw in standings:
		if typeof(raw) == TYPE_DICTIONARY:
			final_standings.append((raw as Dictionary).duplicate(true))
	for entry in final_standings:
		var pid := int((entry as Dictionary).get("id", 0))
		if players.has(pid):
			(players[pid] as Dictionary)["rank"] = int((entry as Dictionary).get("rank", 0))
	if tournament:
		local_won = champion_id > 0 and champion_id == local_id()
	else:
		# The winner may still have been mid-run when everyone else topped out
		# (last player standing), so `local_finished` is not required here.
		local_won = winner_id > 0 and winner_id == local_id()
	match_ended.emit()


@rpc("authority", "call_remote", "reliable")
func _cli_back_to_lobby(state: Dictionary) -> void:
	if is_host or not session_active:
		return
	_reset_match_state()
	_apply_lobby_state(state)
	returned_to_lobby.emit()


# --------------------------------------------------------------- tournament

func _bracket_display_name(index: int) -> String:
	if index < 0:
		return "BYE"
	var pid := bracket_pid(index)
	if pid > 0 and players.has(pid):
		return str((players[pid] as Dictionary).get("name", "PLAYER"))
	return "—"


## Peer id occupying a bracket index, or 0 when that slot is empty or the peer
## has left the lobby.
func bracket_pid(index: int) -> int:
	if index < 0 or index >= bracket_order.size():
		return 0
	var pid := bracket_order[index]
	if players.has(pid):
		return pid
	return 0


func bracket_index_of(pid: int) -> int:
	return bracket_order.find(pid)


func tournament_round_name() -> String:
	if not tournament or bracket.is_empty():
		return ""
	var rounds: Array = bracket.get("rounds", [])
	return MatchRules.bracket_round_name(tour_round, rounds.size())


func champion_name() -> String:
	return player_name_of(champion_id)


func player_name_of(pid: int) -> String:
	if pid <= 0 or not players.has(pid):
		return ""
	return str((players[pid] as Dictionary).get("name", "PLAYER"))


## Display names in bracket-index order, for MatchRules.bracket_lines().
func bracket_names() -> Array:
	var names: Array = []
	for i in range(bracket_order.size()):
		names.append(_bracket_display_name(i))
	return names


## Human-readable bracket, one line per round ("SEMIFINAL: Alice vs Bob · …").
func bracket_lines() -> Array[String]:
	if not tournament or bracket.is_empty():
		return []
	return MatchRules.bracket_lines(bracket, bracket_names())


## Everything the local player's UI needs to know about their tournament bout
## in the current round. Returns {} when the player is not in the bracket (or
## the session is not a tournament). Keys: round, match, a, b, a_name, b_name,
## opponent, opponent_name, done, winner, playing, bye, won_match, lost_match.
func tournament_match_for(pid: int) -> Dictionary:
	if not tournament or bracket.is_empty() or pid <= 0:
		return {}
	var idx := bracket_index_of(pid)
	if idx < 0:
		return {}
	var loc := MatchRules.bracket_locate(bracket, tour_round, idx)
	if loc.is_empty():
		return {}
	var mi := int(loc.get("match", -1))
	var m := MatchRules.bracket_match(bracket, tour_round, mi)
	if m.is_empty():
		return {}
	var a_idx := int(m.get("a", -1))
	var b_idx := int(m.get("b", -1))
	var a_pid := bracket_pid(a_idx)
	var b_pid := bracket_pid(b_idx)
	var done := bool(m.get("done", false))
	var winner_idx := int(m.get("winner", -1)) if done else -1
	var winner_pid := bracket_pid(winner_idx) if winner_idx >= 0 else 0
	var mine := (idx == a_idx) or (idx == b_idx)
	var opp_idx := b_idx if idx == a_idx else a_idx
	var both_present := a_pid > 0 and b_pid > 0
	var playing := (not done) and mine and both_present and not match_over
	var won_match := done and winner_pid == pid
	var opponent_pid := bracket_pid(opp_idx) if mine else 0
	return {
		"round": tour_round, "match": mi, "a": a_pid, "b": b_pid,
		"a_name": _bracket_display_name(a_idx), "b_name": _bracket_display_name(b_idx),
		"opponent": opponent_pid if playing else 0,
		"opponent_name": _bracket_display_name(opp_idx) if mine else "",
		"done": done, "winner": winner_pid, "playing": playing,
		"bye": done and mine and winner_idx == idx and (a_idx < 0 or b_idx < 0),
		"won_match": won_match,
		"lost_match": done and mine and not won_match,
	}


func is_player_playing(pid: int) -> bool:
	return bool(tournament_match_for(pid).get("playing", false))


## True when the player has been knocked out of the tournament.
func is_player_eliminated(pid: int) -> bool:
	if not tournament or bracket.is_empty() or pid <= 0:
		return false
	if bracket_index_of(pid) < 0:
		return false
	if match_over:
		return champion_id != pid
	if pid == champion_id:
		return false
	var info := tournament_match_for(pid)
	if info.is_empty():
		return true
	return bool(info.get("done", false)) and int(info.get("winner", 0)) != pid


## Resolves one match of `round_index` on the host when it is ready: a player
## reached the line goal (wins at once, even if the opponent is still running),
## a player topped out (loses at once, so the opponent advances even if still
## running; two topped-out players leave the bout with no winner), or one/both
## players have left (walkover). Returns true when the bracket changed.
func _host_tour_resolve_match(round_index: int, match_index: int) -> bool:
	var m := MatchRules.bracket_match(bracket, round_index, match_index)
	if m.is_empty() or bool(m.get("done", false)):
		return false
	var a_idx := int(m.get("a", -1))
	var b_idx := int(m.get("b", -1))
	if a_idx < 0 and b_idx < 0:
		return false
	var a_pid := bracket_pid(a_idx)
	var b_pid := bracket_pid(b_idx)
	var a_present := a_idx >= 0 and a_pid > 0
	var b_present := b_idx >= 0 and b_pid > 0
	var winner_idx := -1
	if a_present and b_present:
		var pa: Dictionary = players[a_pid]
		var pb: Dictionary = players[b_pid]
		# A peer that left mid-bout is a walkover for the player still here,
		# even if that player had already topped out.
		var a_left := bool(pa.get("left", false))
		var b_left := bool(pb.get("left", false))
		if a_left or b_left:
			if a_left and b_left:
				winner_idx = -1
			elif a_left:
				winner_idx = b_idx
			else:
				winner_idx = a_idx
		else:
			var a_finished := bool(pa.get("finished", false))
			var b_finished := bool(pb.get("finished", false))
			var a_won := a_finished and bool(pa.get("won", false))
			var b_won := b_finished and bool(pb.get("won", false))
			if a_won or b_won:
				# Reaching the line goal ends the bout at once: the opponent
				# loses even if they are still playing on their own device.
				if a_won and b_won:
					var first := {
						"won": true, "lines": int(pa.get("lines", 0)),
						"score": int(pa.get("score", 0)), "elapsed": float(pa.get("elapsed", 0.0)),
					}
					var second := {
						"won": true, "lines": int(pb.get("lines", 0)),
						"score": int(pb.get("score", 0)), "elapsed": float(pb.get("elapsed", 0.0)),
					}
					winner_idx = a_idx if MatchRules.bout_winner(first, second) == 0 else b_idx
				else:
					winner_idx = a_idx if a_won else b_idx
			elif a_finished and b_finished:
				# Topping out loses: if both players have topped out there is
				# no winner. Lines and score never rescue a topped-out run.
				winner_idx = -1
			elif a_finished or b_finished:
				# One player topped out: the opponent advances at once, even
				# while still mid-run on their own device.
				winner_idx = b_idx if a_finished else a_idx
			else:
				return false
	elif a_present:
		winner_idx = a_idx
	elif b_present:
		winner_idx = b_idx
	else:
		winner_idx = -1
	return MatchRules.bracket_record_winner(bracket, round_index, match_index, winner_idx)


## Host only: settles finished bouts in the current round, then either starts
## the next round or ends the tournament.
func _host_tour_check_round() -> void:
	if not is_host or not tournament or not match_running or match_over:
		return
	var rounds: Array = bracket.get("rounds", [])
	if tour_round < 0 or tour_round >= rounds.size():
		return
	var changed := false
	var list: Array = rounds[tour_round]
	for mi in range(list.size()):
		var m: Dictionary = list[mi]
		if bool(m.get("done", false)):
			continue
		if _host_tour_resolve_match(tour_round, mi):
			changed = true
	if not changed:
		progress_changed.emit()
		return
	if MatchRules.bracket_is_complete(bracket):
		_finish_tournament()
		return
	if MatchRules.bracket_round_complete(bracket, tour_round):
		tour_round += 1
		_host_begin_tour_round()
		return
	rpc("_cli_tour_sync", tour_round, bracket.duplicate(true), champion_id)
	progress_changed.emit()


## Host only: starts the round currently set in `tour_round`. Rounds that are
## already settled (walkovers, empty brackets) are skipped, and the tournament
## ends as soon as the final is decided.
func _host_begin_tour_round() -> void:
	# Fresh run stats for every player this round (names stay). This happens
	# before resolving anything so that results from the previous round can
	# never be mistaken for results of this one; walkovers only depend on who
	# is still in the roster.
	for id in order:
		if players.has(id):
			var previous: Dictionary = players[id]
			players[id] = _new_player(id, str(previous.get("name", "PLAYER")), true)
	local_finished = false
	local_won = false
	winner_id = 0
	final_standings = []
	spectate = {}
	spectate_rev += 1
	var guard := 0
	while guard < 16:
		guard += 1
		var rounds: Array = bracket.get("rounds", [])
		if tour_round < 0 or tour_round >= rounds.size():
			break
		var list: Array = rounds[tour_round]
		for mi in range(list.size()):
			var m: Dictionary = list[mi]
			if bool(m.get("done", false)):
				continue
			_host_tour_resolve_match(tour_round, mi)
		if MatchRules.bracket_is_complete(bracket):
			_finish_tournament()
			return
		if MatchRules.bracket_round_complete(bracket, tour_round):
			tour_round += 1
			continue
		break
	if MatchRules.bracket_is_complete(bracket):
		_finish_tournament()
		return
	rpc("_cli_tour_round", tour_round, bracket.duplicate(true), players.duplicate(true))
	tour_round_started.emit(tour_round)
	progress_changed.emit()


func _tournament_standings() -> Array:
	var entrants: Array = []
	for idx in range(bracket_order.size()):
		var pid := bracket_order[idx]
		if not players.has(pid):
			continue
		var p: Dictionary = players[pid]
		entrants.append({
			"id": pid, "name": str(p.get("name", "PLAYER")),
			"lines": int(p.get("lines", 0)), "score": int(p.get("score", 0)),
			"elapsed": float(p.get("elapsed", 0.0)),
			"won": champion_id > 0 and pid == champion_id,
			"exit": MatchRules.bracket_exit_round(bracket, idx),
			"_order": idx,
		})
	entrants.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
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
		return int(a.get("_order", 0)) < int(b.get("_order", 0))
	)
	var out: Array = []
	for i in range(entrants.size()):
		var entry: Dictionary = entrants[i]
		entry.erase("_order")
		entry["rank"] = i + 1
		out.append(entry)
	return out


func _finish_tournament() -> void:
	if match_over:
		return
	var champion_idx := MatchRules.bracket_champion(bracket)
	champion_id = bracket_pid(champion_idx) if champion_idx >= 0 else 0
	match_over = true
	winner_id = champion_id
	final_standings = _tournament_standings()
	local_won = champion_id > 0 and champion_id == local_id()
	spectate = {}
	spectate_rev += 1
	rpc("_cli_tour_sync", tour_round, bracket.duplicate(true), champion_id)
	rpc("_cli_match_over", winner_id, final_standings)
	match_ended.emit()


@rpc("authority", "call_remote", "reliable")
func _cli_tour_sync(round_index: int, bracket_data: Dictionary, champion: int) -> void:
	if is_host or not session_active:
		return
	tour_round = maxi(0, int(round_index))
	bracket = bracket_data.duplicate(true)
	champion_id = int(champion)
	progress_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _cli_tour_round(round_index: int, bracket_data: Dictionary, roster: Dictionary) -> void:
	if is_host or not session_active:
		return
	tour_round = maxi(0, int(round_index))
	bracket = bracket_data.duplicate(true)
	champion_id = 0
	local_finished = false
	local_won = false
	match_over = false
	winner_id = 0
	final_standings = []
	spectate = {}
	spectate_rev += 1
	var raw: Variant = roster
	if typeof(raw) == TYPE_DICTIONARY:
		players = {}
		for key in (raw as Dictionary).keys():
			var entry: Variant = (raw as Dictionary)[key]
			if typeof(entry) == TYPE_DICTIONARY:
				players[int(key)] = (entry as Dictionary).duplicate(true)
	tour_round_started.emit(tour_round)
	progress_changed.emit()


# --------------------------------------------------------------- discovery

## Builds the small UDP broadcast payload a host sends once a second.
## Format: MAGIC|VERSION|host name|player count|game port|in match (0/1)
static func make_discovery_packet(host_name: String, count: int, in_match: bool) -> String:
	return "%s|%s|%s|%d|%d|%d" % [
		DISCOVERY_MAGIC, DISCOVERY_VERSION, MatchRules.clean_name(host_name, "HOST"),
		clampi(count, 1, MAX_PLAYERS), PORT, 1 if in_match else 0]


## Parses a discovery payload. Returns {} for anything that is not a valid
## BBGLOBBY beacon this version understands.
static func parse_discovery_packet(text: String) -> Dictionary:
	var parts := text.split("|")
	if parts.size() < 6 or parts[0] != DISCOVERY_MAGIC or parts[1] != DISCOVERY_VERSION:
		return {}
	if not parts[3].is_valid_int() or not parts[4].is_valid_int():
		return {}
	var port := int(parts[4])
	if port <= 0 or port > 65535:
		return {}
	return {
		"name": MatchRules.clean_name(parts[2], "HOST"),
		"count": clampi(int(parts[3]), 1, MAX_PLAYERS),
		"port": port,
		"in_match": parts[5] == "1",
	}


func _start_beacon() -> void:
	if not lan_available():
		return
	if _beacon == null and is_host:
		_beacon = PacketPeerUDP.new()
		_beacon.set_broadcast_enabled(true)
		_beacon.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_beacon_timer = 0.0


func _stop_beacon() -> void:
	if _beacon != null:
		_beacon.close()
		_beacon = null
	_beacon_timer = 0.0


func _send_beacon() -> void:
	if _beacon == null or not is_host or not session_active:
		return
	var host_name := ""
	if players.has(1):
		host_name = str((players[1] as Dictionary).get("name", "HOST"))
	var payload := make_discovery_packet(host_name, players.size(), match_running)
	_beacon.put_packet(payload.to_utf8_buffer())


## Starts listening for LAN hosts advertising themselves on the local network.
func start_listening() -> bool:
	if not lan_available():
		return false
	if _listener == null:
		var udp := PacketPeerUDP.new()
		var err := udp.bind(DISCOVERY_PORT)
		if err != OK:
			notice.emit("Could not search for LAN games on this network.", true)
			return false
		_listener = udp
	_want_listen = true
	return true


func stop_listening() -> void:
	_want_listen = false
	if _listener != null:
		_listener.close()
		_listener = null
	if not discovered.is_empty():
		discovered.clear()
		discovered_changed.emit()


func _parse_beacon(text: String, ip: String) -> bool:
	var info := parse_discovery_packet(text)
	if info.is_empty():
		return false
	var host_name := str(info["name"])
	var count := int(info["count"])
	var port := int(info["port"])
	var in_match := bool(info["in_match"])
	var now := Time.get_ticks_msec()
	var previous: Variant = discovered.get(ip)
	if typeof(previous) == TYPE_DICTIONARY:
		var p: Dictionary = previous
		if str(p.get("name", "")) == host_name and int(p.get("players", -1)) == count \
				and bool(p.get("in_match", false)) == in_match:
			p["stamp"] = now
			return false
	discovered[ip] = {
		"ip": ip, "name": host_name, "players": count, "port": port,
		"in_match": in_match, "stamp": now,
	}
	return true


func _process(delta: float) -> void:
	_tick_retiring_peers(delta)
	if session_active and is_host:
		_beacon_timer -= delta
		if _beacon_timer <= 0.0:
			_beacon_timer = 1.0
			_send_beacon()
	if _listener == null or not _want_listen:
		return
	var changed := false
	for _i in range(32):
		if _listener.get_available_packet_count() <= 0:
			break
		var packet := _listener.get_packet()
		var ip := _listener.get_packet_ip()
		if _parse_beacon(packet.get_string_from_utf8(), ip):
			changed = true
	var now := Time.get_ticks_msec()
	for ip in discovered.keys():
		var entry: Dictionary = discovered[ip]
		if now - int(entry.get("stamp", 0)) > DISCOVERY_TIMEOUT_MS:
			discovered.erase(ip)
			changed = true
	if changed:
		discovered_changed.emit()
