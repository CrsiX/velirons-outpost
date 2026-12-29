extends Node
## Autoload "Net": the LAN multiplayer session (docs/multiplayer-design.md §3, §8).
##
## Host-authoritative: the host runs the only simulation. Clients send
## commands (the same dictionaries as Game.command) and draw what the host's
## Replicator sends them. Everything goes through Godot's MultiplayerPeer, so
## a WebSocket / WebRTC transport can replace ENet later without touching the
## game.
##
## Lobby: players pick a unique village name and colour, tick "ready", and the
## host starts. The host generates the map and sends it (not a seed) to
## everyone. No late joining: once started, only a player who dropped can come
## back, by joining with the same village name.

signal lobby_changed
## Something the multiplayer screen should show (name taken, version mismatch...).
signal lobby_message(text: String)
## The session is over (host left, connection lost, refused); back to the title.
## Emitted once the session has been left (offline, `in_game` false).
signal session_ended(reason: String)
## A command this client sent without a `done` callback was refused by the
## host (Game.command).
signal command_refused(type: String, error: String)
## Client: the host says everyone starts now (the start screen fades in).
signal go

enum Role { NONE, HOST, CLIENT }

const GAME_ID := "velirons-outpost"
const PROTOCOL := 5
const GAME_PORT := 47111
const DISCOVERY_PORT := 47110
## The valid UDP port numbers (a join address's port must be one).
const PORT_FIRST := 1
const PORT_LAST := 65535
## ENet peer timeout (ms): generous, because host and clients each stop
## answering for a few seconds while the level is built / loaded.
const TIMEOUT_MIN := 15000
const TIMEOUT_MAX := 60000

## The ports in use (tests pick their own: --port=N, discovery on N - 1).
var game_port := GAME_PORT
var discovery_port := DISCOVERY_PORT
var role := Role.NONE
## peer id -> {"name", "color", "ready", "village", "slot", "online", "loaded"}
var players: Dictionary = {}
## The lobby's difficulty (the host's choice, or the save's), not the player's
## own (Settings.difficulty): Game plays on it from `setup`.
var difficulty := Settings.Difficulty.NORMAL
## The lobby's map type (or "random") and seed (0: random), the host's choice.
## A new lobby starts on the title's (Settings.map_type, map_seed), which stay
## as they are; Game gets the lobby's from `setup`.
var map_type := "temperate"
var map_seed := 0
## A map from a file instead of a generated one (docs/map-editor-design.md §8):
## the host's pick, which every client gets a copy of in the lobby (for its
## name and preview). Each player then has a village of it ("slot" in
## `players`), assigned by the host.
var custom_map: MapData = null
## A co-op save to resume instead (docs/save-design.md §6): the host's pick.
## Everyone has its header (the villages' names and colours, the wave) and
## map (`resume_map`, for the preview); each player has one of its villages
## ("slot" in `players`), assigned by the host. The lobby needs exactly as
## many players as it has villages.
var resume: Dictionary = {}
var resume_map: MapData = null
## Its explored land (every village's fog together): all its preview shows.
var resume_seen := PackedByteArray()
## Host: the save's body, for the level scene (Game takes it).
var resume_body: Dictionary = {}
var _resume_path := ""
var in_game := false
## Set for the level scene: {"seed", "villages": [{"name", "color", "peer"}], "difficulty",
## "local", "map_type"}. (A client before the game: {"name", "color"}.)
var setup: Dictionary = {}
## Client: the map the host sent (MapData), for the level scene.
var map: MapData
## The running game (set by Game on the host and on clients).
var game: Game
var discovery: LanDiscovery
## Client: the host's "go" came (it may come before this client's level is built).
var go_received := false
## Host: "go" was sent; a client that loads later gets it at once.
var _gone := false
var _peer: MultiplayerPeer
var _last_address := ""
## Client: the number of the last command sent (send_command).
var _next_seq := 0
## Client: the callbacks of sent commands waiting for the host's reply, by
## number. Cleared when the session ends (leave).
var _pending: Dictionary[int, Callable] = {}
## Client: the host's answers waiting for the next snapshot (_command_result).
var _answers: Array[CommandAnswer] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			game_port = int(a.trim_prefix("--port="))
			discovery_port = game_port - 1
	discovery = LanDiscovery.new()
	discovery.name = "Discovery"
	add_child(discovery)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func is_online() -> bool:
	return role != Role.NONE


func is_host() -> bool:
	return role == Role.HOST


func is_client() -> bool:
	return role == Role.CLIENT


func my_id() -> int:
	return multiplayer.get_unique_id() if is_online() else 1


# --- hosting and joining ---------------------------------------------------------------

## Opens a lobby on this device. Returns "" or why it failed.
func host(p_name: String, color: int) -> String:
	var err := Settings.name_error(p_name)
	if err != "":
		return err
	leave()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(game_port, Config.MAX_PLAYERS - 1) != OK:
		return "Can't host: port %d is in use" % game_port
	_peer = peer
	multiplayer.multiplayer_peer = peer
	role = Role.HOST
	in_game = false
	difficulty = Settings.Difficulty.NORMAL
	map_type = Settings.map_type
	map_seed = Settings.map_seed
	players = {
		1: {
			"name": p_name.strip_edges(),
			"color": color,
			"ready": true,
			"village": 0,
			"slot": 0,
			"online": true,
			"loaded": true,
		},
	}
	custom_map = null
	discovery.start_announcing(_announcement)
	lobby_changed.emit()
	return ""


## Connects to a host at `address`; the lobby follows when it accepts.
func join(address: String, p_name: String, color: int) -> String:
	var err := Settings.name_error(p_name)
	if err != "":
		return err
	var target := parse_address(address, game_port)
	if target["error"] != "":
		return target["error"]
	leave()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(target["host"], target["port"]) != OK:
		return "Can't connect to %s" % address
	_peer = peer
	multiplayer.multiplayer_peer = peer
	role = Role.CLIENT
	in_game = false
	players = {}
	setup = {"name": p_name.strip_edges(), "color": color}
	_last_address = address
	lobby_changed.emit()
	return ""


## Splits a typed join address into {"host", "port", "error"} ("" or why it
## can't be used, for the player). Forms: "host", "host:port", a bare IPv6
## address (more than one ":", so no port) and "[IPv6]" or "[IPv6]:port".
## Without a port it is `default_port`.
func parse_address(address: String, default_port: int) -> Dictionary:
	var a := address.strip_edges()
	var host := a
	var port_text := ""
	var has_port := false
	if a.begins_with("["):
		var close := a.find("]")
		if close < 0:
			return _address_error("Close the bracket: [address]:port")
		host = a.substr(1, close - 1).strip_edges()
		var rest := a.substr(close + 1).strip_edges()
		if rest != "":
			if not rest.begins_with(":"):
				return _address_error("Only a port can follow the bracket: [address]:port")
			port_text = rest.substr(1).strip_edges()
			has_port = true
	elif a.count(":") == 1:
		host = a.get_slice(":", 0).strip_edges()
		port_text = a.get_slice(":", 1).strip_edges()
		has_port = true
	elif a.count(":") > 1 and not a.is_valid_ip_address():
		return _address_error("That isn't a valid IPv6 address. With a port, put it in brackets: [address]:port")
	if host == "":
		return _address_error("Type the host's address, or pick a game from the list")
	var port := default_port
	if has_port:
		if port_text == "":
			return _address_error("Type the port after the \":\", or leave both out")
		var too_long := port_text.length() > str(PORT_LAST).length()
		if too_long or not port_text.is_valid_int() or int(port_text) < PORT_FIRST or int(port_text) > PORT_LAST:
			return _address_error("The port must be a number from %d to %d" % [PORT_FIRST, PORT_LAST])
		port = int(port_text)
	return {"host": host, "port": port, "error": ""}


## Where to join a host at `host` and `port`, as `parse_address` reads it back
## (an IPv6 address in brackets).
func join_address(host: String, port: int) -> String:
	return ("[%s]:%d" if host.contains(":") else "%s:%d") % [host, port]


func _address_error(why: String) -> Dictionary:
	return {"host": "", "port": 0, "error": why}


## Leaves the session (and the game, if one is running).
func leave() -> void:
	discovery.stop_announcing()
	if _peer:
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = null
	role = Role.NONE
	players = {}
	in_game = false
	game = null
	custom_map = null
	resume = {}
	resume_map = null
	resume_seen = PackedByteArray()
	resume_body = {}
	_resume_path = ""
	go_received = false
	_gone = false
	_pending.clear()
	_answers.clear()
	if Loading.active:
		Loading.cancel()
	lobby_changed.emit()


## What the host announces on the network (docs/multiplayer-design.md §8.2):
## the lobby; a running game only while a player is missing, so they can find
## it again and rejoin ("running", the wave, who is missing); nothing ({})
## while everyone is in or once the game is over.
func _announcement() -> Dictionary:
	var a := {
		"game": GAME_ID, "proto": PROTOCOL, "name": players[1]["name"] if players.has(1) else "?",
		"players": players.size(), "max": max_players(), "port": game_port,
		"difficulty": Settings.NAMES[difficulty],
	}
	if in_game:
		var missing := missing_players()
		if missing.is_empty() or (game != null and game.game_over):
			return {}
		a["running"] = true
		a["missing"] = missing
		a["wave"] = game.waves.wave if game != null else 0
		a["players"] = players.size() - missing.size()
	return a


## Host, in a running game: the names of the players who dropped out.
func missing_players() -> Array[String]:
	var out: Array[String] = []
	for id in players:
		if not players[id]["online"]:
			out.append(str(players[id]["name"]))
	out.sort()
	return out


func _patient(id: int) -> void:
	if _peer is ENetMultiplayerPeer:
		var pp := (_peer as ENetMultiplayerPeer).get_peer(id)
		if pp:
			pp.set_timeout(32, TIMEOUT_MIN, TIMEOUT_MAX)


func _on_connected() -> void:
	_patient(1)
	_hello.rpc_id(1, PROTOCOL, setup.get("name", ""), int(setup.get("color", 0)))


func _on_connection_failed() -> void:
	leave()
	lobby_message.emit("Couldn't reach the host")


func _on_server_disconnected() -> void:
	# (deferred: the peer is not closed inside its own poll)
	_end_session.call_deferred("The host left the game" if in_game else "The host closed the lobby")


## Client: the host is gone. Leaves first, so whoever hears `session_ended`
## already sees the session over (offline, not in a game).
func _end_session(reason: String) -> void:
	leave()
	session_ended.emit(reason)


func _on_peer_connected(id: int) -> void:
	if is_host():
		_patient(id)
		# An honest client says _hello as soon as it is connected.
		@warning_ignore("missing_await")
		_kick_later(id, Config.HELLO_TIMEOUT)


func _on_peer_disconnected(id: int) -> void:
	if not is_host() or not players.has(id):
		return
	if in_game:
		players[id]["online"] = false
		if game:
			game.replicator.forget_peer(id)
			game.log_all(EventLog.Level.INFO, "%s left the game" % players[id]["name"])
			game.sound_all("left", 0.0, village_of_peer(id))
	else:
		players.erase(id)
		_broadcast_lobby()


# --- lobby (host decides) -------------------------------------------------------------------

## What the host does with a player who says hello: "" = welcome, else why not.
## (A player rejoining with the name of one who dropped is let back in.)
func join_decision(proto: int, p_name: String) -> String:
	if proto != PROTOCOL:
		return "Different game version (host %d, you %d)" % [PROTOCOL, proto]
	var err := Settings.name_error(p_name)
	if err != "":
		return err
	var taken := _player_named(p_name)
	if in_game:
		if taken >= 0 and not players[taken]["online"]:
			return ""  # rejoin
		return "The game has already started"
	if taken >= 0:
		return "The village name '%s' is taken" % p_name.strip_edges()
	if players.size() >= max_players():
		return "The game is full"
	return ""


## How many can play: Config.MAX_PLAYERS, a custom map's villages, or a save's.
func max_players() -> int:
	if not resume.is_empty():
		return resume_villages()
	return custom_map.villages.size() if custom_map else Config.MAX_PLAYERS


## The villages of the save to resume (0: none).
func resume_villages() -> int:
	return (resume.get("villages", []) as Array).size()


## Villages players are assigned to (a map file's, or a save's; 0: none: a generated map).
func slot_count() -> int:
	if not resume.is_empty():
		return resume_villages()
	return custom_map.villages.size() if custom_map else 0


func _player_named(p_name: String) -> int:
	for id in players:
		if str(players[id]["name"]).to_lower() == p_name.strip_edges().to_lower():
			return id
	return -1


func _free_color(wanted: int, except: int = -1) -> int:
	var used := {}
	for id in players:
		if id != except:
			used[int(players[id]["color"])] = true
	if not used.has(wanted):
		return wanted
	for c in Config.VILLAGE_COLORS.size():
		if not used.has(c):
			return c
	return wanted


@rpc("any_peer", "reliable")
func _hello(proto: int, p_name: String, color: int) -> void:
	if not is_host():
		return
	var id := multiplayer.get_remote_sender_id()
	var why := join_decision(proto, p_name)
	if why != "":
		_refused.rpc_id(id, why)
		@warning_ignore("missing_await")
		_kick_later(id, Config.REFUSED_KICK_DELAY)
		return
	var old := _player_named(p_name)
	if in_game and old >= 0:  # a dropped player comes back
		var p: Dictionary = players[old]
		players.erase(old)
		p["online"] = true
		p["loaded"] = false
		players[id] = p
		if game == null:
			# The level is still being built: the start screen, as everyone
			# has it; host_game_ready sends the map.
			_starting.rpc_id(id, Loading.value() >= 0.0)
			return
		game.log_all(EventLog.Level.INFO, "%s is back" % p["name"])
		game.sound_all("joined", 0.0, village_of_peer(id))
		_send_start(id)
		return
	var c := _free_color(clampi(color, 0, Config.VILLAGE_COLORS.size() - 1))
	players[id] = {
		"name": p_name.strip_edges(),
		"color": c,
		"ready": false,
		"village": -1,
		"slot": _free_slot(),
		"online": true,
		"loaded": false,
	}
	if c != color:
		_message.rpc_id(id, "That colour was taken: you got another one")
	if custom_map:
		_lobby_map.rpc_id(id, custom_map.to_bytes())
	if not resume.is_empty():
		_lobby_resume.rpc_id(id, resume, resume_map.to_bytes(), resume_seen)
	_broadcast_lobby()


## Host: disconnects peer `id` after `wait` real seconds, unless it is a player
## by then or has left by itself.
func _kick_later(id: int, wait: float) -> void:
	await get_tree().create_timer(wait, true, false, true).timeout
	if _peer is ENetMultiplayerPeer and is_host() and not players.has(id) and id in multiplayer.get_peers():
		(_peer as ENetMultiplayerPeer).disconnect_peer(id)


## Lobby: change your village name / colour (before ticking ready).
func set_identity(p_name: String, color: int) -> void:
	if is_host():
		_apply_identity(1, p_name, color)
	elif is_client():
		_set_identity.rpc_id(1, p_name, color)


@rpc("any_peer", "reliable")
func _set_identity(p_name: String, color: int) -> void:
	if is_host():
		_apply_identity(multiplayer.get_remote_sender_id(), p_name, color)


func _apply_identity(id: int, p_name: String, color: int) -> void:
	if not players.has(id) or in_game:
		return
	var err := Settings.name_error(p_name)
	var other := _player_named(p_name)
	if err == "" and other >= 0 and other != id:
		err = "The village name '%s' is taken" % p_name.strip_edges()
	if err != "":
		_tell(id, err)
		return
	players[id]["name"] = p_name.strip_edges()
	var c := _free_color(clampi(color, 0, Config.VILLAGE_COLORS.size() - 1), id)
	if c != color:
		_tell(id, "That colour is taken")
	players[id]["color"] = c
	_broadcast_lobby()


func set_ready(v: bool) -> void:
	if is_host():
		return  # the host starts the game instead
	_set_ready.rpc_id(1, v)


@rpc("any_peer", "reliable")
func _set_ready(v: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if is_host() and players.has(id) and not in_game:
		players[id]["ready"] = v
		_broadcast_lobby()


func set_difficulty(d: int) -> void:
	if is_host() and not in_game:
		difficulty = d as Settings.Difficulty
		_broadcast_lobby()


func set_map(p_type: String, p_seed: int) -> void:
	if is_host() and not in_game:
		if resume.is_empty() and custom_map == null and p_type == map_type and p_seed == map_seed:
			return  # (nothing changes: the seed field losing focus, say)
		_clear_resume()
		_clear_custom_map()
		map_type = p_type
		map_seed = p_seed
		_broadcast_lobby()


## Host: play the map `m` from a file (null: a generated map again). Every
## player gets a village of it (in join order); clients get a copy.
func set_custom_map(m: MapData) -> void:
	if not is_host() or in_game:
		return
	if m != null and players.size() > m.villages.size():
		_tell(1, "That map has room for %d players, the lobby has %d" % [m.villages.size(), players.size()])
		return
	if m == null:
		_clear_custom_map()
		_broadcast_lobby()
		return
	_clear_resume()
	custom_map = m
	var ids := players.keys()
	ids.sort()
	for i in ids.size():
		players[ids[i]]["slot"] = i
	var bytes := m.to_bytes()
	for id in player_peers():
		_lobby_map.rpc_id(id, bytes)
	_broadcast_lobby()


## Host: back to no map file, telling the clients; the lobby state is the
## caller's to broadcast (so one change sends it once).
func _clear_custom_map() -> void:
	if custom_map == null:
		return
	custom_map = null
	for id in player_peers():
		_lobby_map.rpc_id(id, PackedByteArray())


@rpc("authority", "reliable")
func _lobby_map(bytes: PackedByteArray) -> void:
	custom_map = MapData.from_bytes(bytes) if not bytes.is_empty() else null
	lobby_changed.emit()


## Host: resume the co-op save at `path` ("": none, a new game again). Each
## player gets one of its villages: the one with their name if there is one,
## else the free ones in join order. Returns "" or why not.
func set_resume(path: String) -> String:
	if not is_host() or in_game:
		return "Only the host picks the game"
	if path == "":
		_clear_resume()
		_broadcast_lobby()
		return ""
	var r := SaveGame.read(path)
	if r["error"] != "":
		return str(r["error"])
	var h: Dictionary = r["header"]
	var n := (h.get("villages", []) as Array).size()
	if n < 2:
		return "That isn't a co-op save"
	if players.size() > n:
		return "That save has %d villages, the lobby has %d players" % [n, players.size()]
	_clear_custom_map()
	resume = h
	resume_map = SaveGame.saved_map(r["body"])
	resume_seen = SaveGame.seen(r["body"])
	_resume_path = path
	var saved_difficulty := clampi(int(h.get("difficulty", difficulty)), 0, Settings.Difficulty.size() - 1)
	difficulty = saved_difficulty as Settings.Difficulty
	# Villages by name first (the same players as before), then in join order.
	var ids := players.keys()
	ids.sort()
	for id in ids:
		players[id]["slot"] = -1
	for id in ids:
		for s in n:
			if str(h["villages"][s]["name"]).to_lower() == str(players[id]["name"]).to_lower():
				players[id]["slot"] = s
	for id in ids:
		if int(players[id]["slot"]) < 0:
			players[id]["slot"] = _free_slot()
	var map_bytes := resume_map.to_bytes()
	for id in player_peers():
		_lobby_resume.rpc_id(id, resume, map_bytes, resume_seen)
	_broadcast_lobby()
	return ""


## Host: back to a new game, telling the clients; the lobby state is the
## caller's to broadcast (so one change sends it once).
func _clear_resume() -> void:
	if resume.is_empty():
		return
	resume = {}
	resume_map = null
	resume_seen = PackedByteArray()
	_resume_path = ""
	for id in player_peers():
		_lobby_resume.rpc_id(id, {}, PackedByteArray(), PackedByteArray())


@rpc("authority", "reliable")
func _lobby_resume(header: Dictionary, map_bytes: PackedByteArray, seen_bytes: PackedByteArray) -> void:
	resume = header
	resume_map = MapData.from_bytes(map_bytes) if not map_bytes.is_empty() else null
	resume_seen = seen_bytes
	lobby_changed.emit()


## Host: player `id` plays village `slot` of the custom map or the save
## (whoever had it swaps with them).
func set_slot(id: int, slot: int) -> void:
	if not is_host() or in_game or slot_count() == 0 or not players.has(id) or slot < 0 or slot >= slot_count():
		return
	var old := int(players[id].get("slot", -1))
	for other in players:
		if other != id and int(players[other].get("slot", -1)) == slot:
			players[other]["slot"] = old
	players[id]["slot"] = slot
	_broadcast_lobby()


## The first village of the custom map nobody has yet (-1: none, or no custom map).
func _free_slot() -> int:
	for s in slot_count():
		if not players.values().any(func(p: Dictionary) -> bool: return int(p.get("slot", -1)) == s):
			return s
	return -1


func can_start() -> bool:
	if not is_host() or in_game or not players.values().all(func(p: Dictionary) -> bool: return p["ready"]):
		return false
	if not resume.is_empty() and players.size() != resume_villages():
		return false
	if slot_count() > 0:
		var slots := {}
		for p in players.values():
			var s := int(p.get("slot", -1))
			if s < 0 or s >= slot_count() or slots.has(s):
				return false
			slots[s] = true
	return true


func _tell(id: int, text: String) -> void:
	if id == 1:
		lobby_message.emit(text)
	else:
		_message.rpc_id(id, text)


func _broadcast_lobby() -> void:
	lobby_changed.emit()
	if is_host():
		for id in player_peers():
			_lobby_state.rpc_id(id, players, difficulty, map_type, map_seed)


@rpc("authority", "reliable")
func _lobby_state(p_players: Dictionary, p_difficulty: int, p_map_type: String, p_seed: int) -> void:
	players = p_players
	difficulty = p_difficulty as Settings.Difficulty
	map_type = p_map_type
	map_seed = p_seed
	lobby_changed.emit()


@rpc("authority", "reliable")
func _message(text: String) -> void:
	lobby_message.emit(text)


@rpc("authority", "reliable")
func _refused(reason: String) -> void:
	leave.call_deferred()
	lobby_message.emit(reason)


# --- starting the game ---------------------------------------------------------------------

## Host: everyone is ready. Villages go in join order (the host's is 0).
func start_game() -> bool:
	if not can_start():
		return false
	if not resume.is_empty():
		return _start_resumed()
	in_game = true  # (still announced while a player is missing: _announcement)
	var ids := players.keys()
	ids.sort()
	# Untyped: it goes to the clients in `setup`, and a typed array would send its type too.
	var villages: Array = []
	for i in ids.size():
		players[ids[i]]["village"] = i
		villages.append({
			"name": players[ids[i]]["name"],
			"color": players[ids[i]]["color"],
			"peer": ids[i],
			"slot": int(players[ids[i]].get("slot", i)),
		})
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var s := map_seed if map_seed != 0 else rng.randi()
	setup = {
		"seed": s,
		"map_type": Settings.resolve_map_type(map_type, s),
		"villages": villages,
		"difficulty": difficulty,
		"local": 0,
	}
	if custom_map:
		setup["seed"] = custom_map.seed_value
		setup["map_type"] = custom_map.map_type
		setup["map_name"] = MapJson.map_name(custom_map)
	_begin_start(custom_map == null)
	return true


## Host: black for everyone (the start screen, docs/ui-design.md §2a), with the
## generator's bar when a map is made; then the level scene.
func _begin_start(bar: bool) -> void:
	_gone = false
	for id in player_peers():
		_starting.rpc_id(id, bar)
	Loading.start_game(bar)


@rpc("authority", "reliable")
func _starting(bar: bool) -> void:
	go_received = false
	Loading.begin(bar)


## Host: the generator's progress, for the clients' bars.
func send_progress(f: float) -> void:
	for id in player_peers():
		_progress.rpc_id(id, f)


@rpc("authority", "unreliable_ordered")
func _progress(f: float) -> void:
	Loading.progress(f)


## Host: whether every connected client has built the level.
func clients_loaded() -> bool:
	for id in players:
		if id != 1 and players[id]["online"] and not players[id]["loaded"]:
			return false
	return true


## Host: everyone starts (clients still loading get it when they are done).
func send_go() -> void:
	_gone = true
	for id in player_peers():
		_go.rpc_id(id)


@rpc("authority", "reliable")
func _go() -> void:
	go_received = true
	go.emit()


## Host: the map couldn't be made (Game.give_up_start). Everyone goes back to
## the lobby with `text` and presses Ready again.
func back_to_lobby(text: String) -> void:
	in_game = false
	game = null
	for id in players.keys():
		if not players[id]["online"]:
			players.erase(id)
			continue
		players[id]["ready"] = id == 1
		players[id]["loaded"] = id == 1
	for id in player_peers():
		_back.rpc_id(id, text)
	_broadcast_lobby()
	SceneRouter.to_title(get_tree())


@rpc("authority", "reliable")
func _back(text: String) -> void:
	in_game = false
	Loading.cancel()
	lobby_message.emit(text)


## Host: the save goes on with these players (docs/save-design.md §6.2):
## village i of the save is played by whoever has slot i, under their name,
## in the save's colour.
func _start_resumed() -> bool:
	var r := SaveGame.read(_resume_path)
	if r["error"] != "":
		_tell(1, str(r["error"]))
		return false
	in_game = true
	resume_body = r["body"]
	var saved: Array = resume["villages"]
	# Untyped: it goes to the clients in `setup`, and a typed array would send its type too.
	var villages: Array = []
	for s in saved.size():
		for id in players:
			if int(players[id]["slot"]) == s:
				players[id]["village"] = s
				var col := Config.VILLAGE_COLORS.find(Color(str(saved[s]["color"])))
				villages.append({
					"name": players[id]["name"],
					"color": col if col >= 0 else s % Config.VILLAGE_COLORS.size(),
					"peer": id,
					"slot": s,
				})
	var mine := int(players[1]["village"])
	setup = {
		"seed": int(resume.get("seed", 0)),
		"map_type": str(resume.get("map_type", "temperate")),
		"villages": villages,
		"difficulty": difficulty,
		"local": mine,
		"host": mine,
		"resumed": true,
	}
	if resume.has("map_name"):
		setup["map_name"] = resume["map_name"]
	_begin_start(false)
	return true


## Host: the level is built (called by Game). Sends everyone the map.
func host_game_ready(p_game: Game) -> void:
	game = p_game
	for id in player_peers():
		_send_start(id)


func _send_start(id: int) -> void:
	var s := setup.duplicate(true)
	s["local"] = players[id]["village"]
	_start.rpc_id(id, s, game.map.to_bytes())


@rpc("authority", "reliable")
func _start(p_setup: Dictionary, map_bytes: PackedByteArray) -> void:
	setup = p_setup
	map = MapData.from_bytes(map_bytes)
	if map == null:
		# (a generated map would differ from the host's custom or saved one)
		leave.call_deferred()
		lobby_message.emit("The host's map arrived broken")
		return
	in_game = true
	if not Loading.active:
		# A client rejoining a running game: no _starting came.
		Loading.begin(false)
	SceneRouter.to_game(get_tree())


## Client: the level is built; ask the host for the full picture.
func client_game_ready(p_game: Game) -> void:
	game = p_game
	_loaded.rpc_id(1)


@rpc("any_peer", "reliable")
func _loaded() -> void:
	var id := multiplayer.get_remote_sender_id()
	if is_host() and players.has(id) and game and game.replicator:
		players[id]["loaded"] = true
		game.replicator.reset_peer(id)
		if _gone:
			_go.rpc_id(id)  # (loaded after the others started)


## The village a peer plays (host side).
func village_of_peer(id: int) -> Village:
	if game == null or not players.has(id):
		return null
	var vid: int = players[id]["village"]
	return game.villages[vid] if vid >= 0 and vid < game.villages.size() else null


## The connected clients that are players, still loading or not (host side).
## Whatever goes to everyone goes to these, never to every connected peer: one
## that hasn't said _hello, or was refused, must hear nothing of the game.
func player_peers() -> Array[int]:
	var out: Array[int] = []
	for id in players:
		if id != 1 and players[id]["online"]:
			out.append(id)
	return out


## Those that have built the level (host side).
func client_peers() -> Array[int]:
	var out: Array[int] = []
	for id in player_peers():
		if players[id]["loaded"]:
			out.append(id)
	return out


# --- in the game: commands up, snapshots down -------------------------------------------------

## Client: send a player action to the host, numbered. The host answers every
## command with its result (docs/multiplayer-design.md §8.3). The answer is
## held until the next snapshot has been applied, so the world here shows
## the command's effect by then; it goes to `done` if that is still valid,
## else, for a refusal, to `command_refused`.
func send_command(type: String, args: Dictionary, done: Callable = Callable()) -> void:
	_next_seq += 1
	if done.is_valid():
		_pending[_next_seq] = done
	_command.rpc_id(1, _next_seq, type, args)


## Client: how many sent commands with a callback still wait for their answer.
func pending_count() -> int:
	return _pending.size()


@rpc("any_peer", "reliable")
func _command(seq: int, type: String, args: Dictionary) -> void:
	if not is_host() or game == null:
		return
	var id := multiplayer.get_remote_sender_id()
	if not players.has(id):
		return
	var v := village_of_peer(id)
	var r := game.commands.submit(v, type, args) if v != null else Commands.fail("You have no village")
	if not r["ok"]:
		game.game_log.note_refused(id, v, type, str(r["error"]))
	_command_result.rpc_id(id, seq, type, r)


## The host's answer to command `seq` of `type`: its result `r`. It comes
## before the snapshot that carries the command's effect (one reliable
## channel, in order), so it waits for that snapshot (_deliver_answers).
@rpc("authority", "reliable")
func _command_result(seq: int, type: String, r: Dictionary) -> void:
	_answers.append(CommandAnswer.new(seq, type, r))


## Client: hands the answers that arrived before the snapshot just applied to
## their callbacks (or, refusals without one, to `command_refused`).
func _deliver_answers() -> void:
	var due := _answers
	_answers = []
	for a in due:
		var done: Callable = _pending.get(a.seq, Callable())
		_pending.erase(a.seq)
		if done.is_valid():
			done.call(a.result)
		elif not a.result.get("ok", false):
			command_refused.emit(a.type, str(a.result.get("error", "")))


## Host -> one client: what it may know now (see Replicator).
func send_snapshot(id: int, data: Dictionary) -> void:
	_snapshot.rpc_id(id, data)


@rpc("authority", "reliable")
func _snapshot(data: Dictionary) -> void:
	if game and game.replicator:
		game.replicator.apply(data)
	_deliver_answers()


# --- statistics (docs/statistics-design.md) ----------------------------------------------------

## Client: ask the host for the statistics (the screen is open).
func request_stats() -> void:
	_stats_request.rpc_id(1)


@rpc("any_peer", "reliable")
func _stats_request() -> void:
	var id := multiplayer.get_remote_sender_id()
	if is_host() and players.has(id) and game != null and game.stats != null:
		_stats_data.rpc_id(id, game.stats.to_net())


## Host -> every client: the final numbers at game over.
func broadcast_stats(data: Dictionary) -> void:
	for id in client_peers():
		_stats_data.rpc_id(id, data)


@rpc("authority", "reliable")
func _stats_data(data: Dictionary) -> void:
	if game and game.stats:
		game.stats.from_net(data)


## The host's answer to one command a client sent (Net._command_result).
class CommandAnswer:
	## The command's number (Net.send_command).
	var seq: int
	## The command's type, for `command_refused`.
	var type: String
	## Its result, as Commands.submit returned it on the host.
	var result: Dictionary

	func _init(p_seq: int, p_type: String, p_result: Dictionary) -> void:
		seq = p_seq
		type = p_type
		result = p_result
