extends Node

## Autoload: LAN multiplayer for 2–4 players (Windows and Android builds).
##
## Architecture:
##  * One player hosts an ENet server on PORT; the others connect to the host.
##  * The host owns the lobby roster (names, ready flags) and broadcasts it.
##  * During a match every player runs their own game locally and only sends
##    progress (lines, score, elapsed) and the final result to the host, which
##    relays it. There is no garbage/attack packet: line clears can never touch
##    another player's board.
##  * The first player to reach the line goal wins. A player who tops out is
##    eliminated; if only one player is left, that player wins.
##  * Hosts advertise the lobby over UDP broadcast so nearby devices can find
##    each other without typing an address (DISCOVERY_PORT).
##
## Browsers cannot open raw sockets, so LAN play is unavailable on the web
## build (Pass & Play is the browser multiplayer). `lan_available()` reports
## that and every network entry point is a safe no-op when it is false.

const PORT := 47800
const DISCOVERY_PORT := 47801
const DISCOVERY_MAGIC := "BBGLOBBY"
const DISCOVERY_VERSION := "1"
const DISCOVERY_TIMEOUT_MS := 3500
const MIN_PLAYERS := MatchRules.MIN_PLAYERS
const MAX_PLAYERS := MatchRules.MAX_PLAYERS
const PROGRESS_INTERVAL := 0.2

signal lobby_changed
signal match_started
signal progress_changed
signal match_ended
signal returned_to_lobby
signal session_ended(reason: String)
signal discovered_changed
signal notice(text: String, bad: bool)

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

var _peer: ENetMultiplayerPeer
var _beacon: PacketPeerUDP
var _listener: PacketPeerUDP
var _beacon_timer := 0.0
var _pending_name := ""
var _want_listen := false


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


func _reset_match_state() -> void:
	match_running = false
	match_over = false
	winner_id = 0
	final_standings = []
	local_finished = false
	local_won = false


func _reset_session() -> void:
	session_active = false
	is_host = false
	host_address = ""
	players = {}
	order = []
	_pending_name = ""
	_reset_match_state()


# ------------------------------------------------------------------- lobby

func host_game(pname: String, mode_id: String = "versus") -> bool:
	if not lan_available():
		notice.emit("LAN play is only available in the Windows and Android apps.", true)
		return false
	leave(true)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		notice.emit("Could not host a LAN game (UDP port %d is unavailable)." % PORT, true)
		return false
	_peer = peer
	multiplayer.multiplayer_peer = peer
	is_host = true
	session_active = true
	host_address = ""
	match_mode = _clean_mode(mode_id)
	goal = MatchRules.GOAL
	seed_value = (randi() & 0x7fffffff) | 1
	_reset_match_state()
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
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(target, PORT)
	if err != OK:
		notice.emit("Could not start a LAN connection to %s." % target, true)
		return false
	_peer = peer
	multiplayer.multiplayer_peer = peer
	is_host = false
	session_active = true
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
	_reset_match_state()
	match_running = true
	rpc("_cli_start", match_mode, goal, seed_value, order.duplicate(), players.duplicate(true))
	_stop_beacon()
	match_started.emit()
	return true


func return_to_lobby() -> void:
	if not is_host or not session_active:
		return
	_reset_match_state()
	for id in order:
		if players.has(id):
			var previous: Dictionary = players[id]
			players[id] = _new_player(id, str(previous.get("name", "PLAYER")), bool(previous.get("ready", true)))
	rpc("_cli_back_to_lobby", _lobby_state())
	_start_beacon()
	returned_to_lobby.emit()


func leave(silent: bool = false) -> void:
	var had_session := session_active
	_stop_beacon()
	if _peer != null:
		if multiplayer.multiplayer_peer == _peer:
			multiplayer.multiplayer_peer = null
		_peer.close()
		_peer = null
	_reset_session()
	if had_session and not silent:
		lobby_changed.emit()


func _lobby_state() -> Dictionary:
	return {"order": order.duplicate(), "players": players.duplicate(true),
		"running": match_running, "mode": match_mode}


func _apply_lobby_state(state: Dictionary) -> void:
	if state.has("mode"):
		match_mode = _clean_mode(str(state["mode"]))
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


func _on_peer_connected(_id: int) -> void:
	# The client introduces itself with _srv_hello; nothing to do until then.
	pass


func _on_peer_disconnected(id: int) -> void:
	if is_host and session_active:
		_host_remove_peer(id)


func _on_connected_to_server() -> void:
	if not session_active or is_host:
		return
	rpc_id(1, "_srv_hello", _pending_name)


func _on_connection_failed() -> void:
	if not session_active or is_host:
		return
	var target := host_address
	_abort_client("Could not reach the host at %s." % target)


func _on_server_disconnected() -> void:
	if not session_active or is_host:
		return
	_abort_client("The host closed the LAN game.")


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
		_host_apply_finish(id, pseudo)
		rpc("_cli_finish", id, pseudo)
	players.erase(id)
	order.erase(id)
	if match_running and not match_over and order.is_empty():
		_reset_match_state()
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
			reason = "That match has already started."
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


@rpc("authority", "call_remote", "reliable")
func _cli_start(mode_id: String, match_goal: int, match_seed: int, match_order: Array, roster: Dictionary) -> void:
	if is_host or not session_active:
		return
	match_mode = _clean_mode(mode_id)
	goal = match_goal if match_goal > 0 else MatchRules.GOAL
	seed_value = match_seed
	order = []
	for value in match_order:
		order.append(int(value))
	_apply_lobby_state({"order": order, "players": roster})
	for id in order:
		if players.has(id):
			var p: Dictionary = players[id]
			for key in ["lines", "score", "elapsed", "over", "finished", "won", "left"]:
				p[key] = false if key in ["over", "finished", "won", "left"] else (0.0 if key == "elapsed" else 0)
	_reset_match_state()
	match_running = true
	match_started.emit()


@rpc("any_peer", "call_remote", "reliable")
func _srv_progress(progress_lines: int, progress_score: int, over_now: bool, elapsed_now: float) -> void:
	if not is_host or not session_active or not match_running:
		return
	var id := multiplayer.get_remote_sender_id()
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
	if is_host:
		_apply_progress(1, progress_lines, progress_score, over_now, elapsed_now)
		rpc("_cli_progress", 1, progress_lines, progress_score, over_now, elapsed_now)
	else:
		rpc_id(1, "_srv_progress", progress_lines, progress_score, over_now, elapsed_now)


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
	var clean := _sanitize_result(result)
	local_finished = true
	local_won = bool(clean["won"])
	if is_host:
		_host_apply_finish(1, clean)
		rpc("_cli_finish", 1, clean)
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
	_host_apply_finish(id, clean)
	rpc("_cli_finish", id, clean)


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
	if bool(result.get("won", false)):
		_finish_match(id)
		return
	var remaining: Array[int] = []
	for pid in order:
		if players.has(pid) and not bool((players[pid] as Dictionary).get("finished", false)):
			remaining.append(pid)
	if remaining.size() == 1 and players.size() >= 2:
		_finish_match(remaining[0])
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
	local_won = local_finished and winner_id == local_id()
	match_ended.emit()


@rpc("authority", "call_remote", "reliable")
func _cli_back_to_lobby(state: Dictionary) -> void:
	if is_host or not session_active:
		return
	_apply_lobby_state(state)
	_reset_match_state()
	returned_to_lobby.emit()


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
