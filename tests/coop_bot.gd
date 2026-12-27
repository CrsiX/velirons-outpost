extends "res://tests/bot_base.gd"
## Headless test of the co-op groundwork (milestone 3 of docs/multiplayer-design.md):
## the multi-village map generator, and a game with several villages on one device (Game.test_villages)
## on one device: ownership, switching villages, waves per village, rerouting
## when a village falls, standing again, whose log an enemy's lines go to,
## the commands the host refuses, a miner's orders. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/coop_bot.tscn
## Exits 0 when every check passes.

const SEEDS: Array[int] = [20260926, 777]
const NetScript := preload("res://scripts/net/net.gd")
## Where _test_silent_peers hosts: not the game's own port, which may be in use.
const TEST_PORT := 47311
## The number arguments of commands that name something a village owns (a
## market's `seller` is the other way round: never the buyer itself).
const OWNED_ARGS: Array[String] = ["building", "civilian", "unit", "other", "post", "seller", "ruin"]
## The rest: amounts, choices, villages and what nobody owns (a mine is its
## miner's: _test_miner_orders).
const PLAIN_ARGS: Array[String] = [
	"amount", "bundles", "camp", "food", "gold", "index", "materials", "mine", "mode", "price", "sale", "slot",
	"target",
]
## The arguments a command does without.
const OPTIONAL_ARGS: Dictionary[String, Array] = {
	"upgrade_unit": ["to"],
	"send_caravan": ["food", "materials"],
	"debug": ["kind"],
}
## The commands whose result gives the id of what they made.
const MAKES_SOMETHING: Array[String] = [
	"place_building", "recruit_unit", "recruit_villager", "restore_ruin", "send_caravan",
]


func _run() -> void:
	_test_join_address()
	await _test_session_end()
	await _test_lobby_broadcasts()
	await _test_silent_peers()
	_test_generator()
	await _test_villages()
	await _test_help()
	_test_command_args()
	_test_enemy_notes()
	await _test_refused_commands()
	finish()


# --- join addresses --------------------------------------------------------------------------

## A typed join address: IPv6 (bare or in brackets) keeps its colons, and a bad
## port is refused with a clear reason before anything connects (NET-15).
func _test_join_address() -> void:
	var dp := Net.GAME_PORT
	var cases := {
		"192.168.1.5": ["192.168.1.5", dp], " host : 1234 ": ["host", 1234],
		"::1": ["::1", dp], "fe80::1:2": ["fe80::1:2", dp],
		"[::1]": ["::1", dp], "[fe80::1]:5000": ["fe80::1", 5000], "h:65535": ["h", 65535],
	}
	for a: String in cases:
		var r := Net.parse_address(a, dp)
		check(r["error"] == "" and r["host"] == cases[a][0] and r["port"] == cases[a][1],
				"join address %s reads as %s (got %s)" % [a, cases[a], r])
	var bad: Array[String] = ["host:abc", "host:0", "host:65536", "host:-5", "host:", ":1234", "", "[::1",
			"[::1]5000", "[::1]:", "[]:5000", "[]", "a:b:c", "::1:47111x", "host:12345678901234567890"]
	for a: String in bad:
		var r := Net.parse_address(a, dp)
		check(r["error"] != "", "join address \"%s\" is refused" % a)
	check(str(Net.parse_address("[]", dp)["error"]).contains("host's address"), "an empty bracket asks for the host's address")
	check(str(Net.parse_address("a:b:c", dp)["error"]).contains("brackets"), "a colon-filled non-IPv6 address suggests brackets")
	var why := Net.join("localhost:abc", "Tester", 0)
	check(why.contains("port") and Net.role == Net.Role.NONE, "joining at a typo port says why and stays offline (%s)" % why)
	for host: String in ["127.0.0.1", "::1"]:
		var back := Net.parse_address(Net.join_address(host, 5000), dp)
		check(back["host"] == host and back["port"] == 5000, "a listed game's address %s reads back" % host)


## A client whose host is gone has left the session by the time it hears
## `session_ended`, so whatever reacts sees it offline (NET-17).
func _test_session_end() -> void:
	var seen: Array[Dictionary] = []
	var hear := func(reason: String) -> void:
		seen.append({"reason": reason, "online": Net.is_online(), "in_game": Net.in_game})
	Net.session_ended.connect(hear)
	Net.role = Net.Role.CLIENT
	Net.in_game = true
	Net.multiplayer.server_disconnected.emit()  # (what the multiplayer API does when the host goes)
	await frames(2)
	Net.session_ended.disconnect(hear)
	check(seen.size() == 1 and seen[0]["reason"] == "The host left the game",
			"the host leaving mid-game ends the session once, saying so (%s)" % str(seen))
	check(seen.size() == 1 and not seen[0]["online"] and not seen[0]["in_game"],
			"the session is over (offline, out of the game) when its end is heard (%s)" % str(seen))
	check(not Net.is_online() and not Net.in_game, "afterwards the client is offline")
	Net.leave()  # (whatever happened, the tests after this start offline)


# --- lobby broadcasts --------------------------------------------------------------------

## One lobby change is one lobby broadcast: going from a map file back to a
## generated map tells the lobby once, not once per thing it undoes (NET-16).
## (A host on an offline peer: what it sends goes nowhere.)
func _test_lobby_broadcasts() -> void:
	var m: MapData = MapLibrary.load_file("res://data/maps/capital.json")["map"]
	var was_type := Settings.map_type
	var was_seed := Settings.map_seed
	var was_net_type := Net.map_type
	var was_net_seed := Net.map_seed
	Net.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	Net.role = Net.Role.HOST
	Net.players = {1: {"name": "Tester", "color": 0, "ready": true, "village": 0, "slot": 0, "online": true, "loaded": true}}
	var heard: Array[int] = [0]
	var hear := func() -> void: heard[0] += 1
	Net.lobby_changed.connect(hear)
	Net.set_custom_map(m)
	check(Net.custom_map == m and heard[0] == 1, "picking a map file is one lobby change (%d)" % heard[0])
	heard[0] = 0
	Net.set_map("temperate", 4242)
	check(Net.custom_map == null and Net.map_type == "temperate" and Net.map_seed == 4242 and heard[0] == 1,
			"a generated map instead of the map file is one lobby change (%d)" % heard[0])
	heard[0] = 0
	Net.set_map("temperate", 4243)
	check(heard[0] == 1, "a new seed alone is one lobby change too (%d)" % heard[0])
	heard[0] = 0
	Net.set_map("temperate", 4243)
	check(heard[0] == 0, "the same map and seed again is no lobby change (%d)" % heard[0])
	check(Settings.map_type == was_type and Settings.map_seed == was_seed,
			"the lobby's map leaves the title's as it was (%s, %d)" % [Settings.map_type, Settings.map_seed])
	Net.lobby_changed.disconnect(hear)
	Net.leave()
	Settings.map_type = was_type
	Settings.map_seed = was_seed
	Net.map_type = was_net_type
	Net.map_seed = was_net_seed
	await _test_row_before_slots()


## A client hears a new save just before the players' new villages: a player
## still on village 7 of the old map file, in a save of two, shows a plain
## number until the new slots come (no index past the save's villages).
func _test_row_before_slots() -> void:
	Net.resume = {"villages": [{"name": "Ashford", "color": "#ff0000"}, {"name": "Brennan", "color": "#00ff00"}]}
	var row: LobbyPlayerRow = load("res://ui/title/lobby_player_row.tscn").instantiate()
	add_child(row)
	await frames(1)
	row.set_data(2, {"name": "Tester", "color": 0, "ready": false, "slot": 6})
	check(row.village_button.text == "Village 7" and row.village_button.disabled and row.state_label.text == "not ready",
			"a slot past the save's villages is drawn as a plain number (%s)" % row.village_button.text)
	row.set_data(2, {"name": "Tester", "color": 0, "ready": false, "slot": 1})
	check(row.village_button.text == "Brennan", "a slot of the save shows its saved village (%s)" % row.village_button.text)
	row.queue_free()
	Net.leave()


# --- peers that aren't players ---------------------------------------------------------------

## Devices that connect and never say hello hear nothing of the lobby or the
## game and are dropped after Config.HELLO_TIMEOUT, which frees their places;
## an honest client beside them hears everything and stays; a refused one is
## told why before it is dropped. The other devices are more Nets in this
## process, each with a multiplayer API of its own.
func _test_silent_peers() -> void:
	var was_port := Net.game_port
	var was_discovery_port := Net.discovery_port
	Net.game_port = TEST_PORT
	Net.discovery_port = TEST_PORT - 1
	# ENet runs on the wall clock, which these frames outrun.
	var pace := func() -> void: OS.delay_msec(10)
	get_tree().process_frame.connect(pace)
	check(Net.host("Tester", 0) == "", "hosting a lobby for silent and honest devices")
	var honest := _device(NetScript.new(), "Honest")
	check(await wait_until(func() -> bool: return honest.players.size() == 2, 5.0), "an honest client joins")
	var silent: Array[NetScript] = []
	for i in Config.MAX_PLAYERS - 2:
		silent.append(_device(SilentNet.new(), "Silent %d" % i))
		# Dropped in one frame, they make the engine tell one that is gone of another.
		await wait(0.1)
	var full := await wait_until(func() -> bool:
		return Net.multiplayer.get_peers().size() == Config.MAX_PLAYERS - 1, 5.0)
	check(full and Net.players.size() == 2, "silent devices take every place left, and are no players")
	# Everything the host tells everyone, with the honest client still loading.
	# The bar's progress, the start and the way back would stir this process's
	# own start screen; they go to the same Net.player_peers.
	Net.set_custom_map(MapGenerator.generate(SEEDS[0], 3))
	Net.set_difficulty(Settings.Difficulty.EASY)
	Net.send_go()
	Net.game = _bare_game()
	for device: NetScript in silent + [honest]:
		device.game = _bare_game()
		device.request_stats()
	var told := await wait_until(func() -> bool:
		return honest.go_received and honest.custom_map != null and honest.game.stats.received, 12.0)
	check(told and honest.difficulty == Settings.Difficulty.EASY and not Net.players[honest.my_id()]["loaded"],
			"the honest client hears it all, though it hasn't loaded (go %s, map %s, statistics %s, %s)" % [
				honest.go_received, honest.custom_map != null, honest.game.stats.received,
				Settings.NAMES[honest.difficulty],
			])
	await wait(0.5)
	check(silent.all(func(d: NetScript) -> bool: return d.players.is_empty() and d.custom_map == null),
			"a silent device gets no lobby state and no map")
	check(silent.all(func(d: NetScript) -> bool: return not d.go_received and not d.game.stats.received),
			"nor the go, nor the statistics it asks for")
	for device: NetScript in silent + [honest, Net]:
		device.game.stats.free()
		device.game.free()
		device.game = null
	var dropped := await wait_until(func() -> bool:
		return Array(Net.multiplayer.get_peers()) == [honest.my_id()], Config.HELLO_TIMEOUT + 2.0)
	check(dropped and silent.all(func(d: NetScript) -> bool: return not d.is_online()),
			"the silent devices are dropped, the honest client stays (%s)" % str(Net.multiplayer.get_peers()))
	var refused := _device(NetScript.new(), "Tester")
	var why: Array[String] = []
	refused.lobby_message.connect(func(text: String) -> void: why.append(text))
	var out := await wait_until(func() -> bool: return not refused.is_online(), 5.0)
	check(out and why.size() == 1 and "taken" in why[0],
			"a client with a taken name is told so before it is out %s" % str(why))
	var late := _device(NetScript.new(), "Late")
	check(await wait_until(func() -> bool: return late.players.size() == 3, 5.0),
			"a freed place lets another client in")
	get_tree().process_frame.disconnect(pace)
	await wait(Config.HELLO_TIMEOUT + 1.0)
	check(Net.players.size() == 3 and honest.is_online() and late.is_online(),
			"and both are still in after the time limit")
	for device: NetScript in silent + [honest, refused, late]:
		device.leave()
		var root := device.get_parent()
		get_tree().set_multiplayer(null, root.get_path())
		root.queue_free()
	Net.leave()
	Net.game_port = was_port
	Net.discovery_port = was_discovery_port
	await frames(2)


## Another device: `net` with a multiplayer API of its own, joining our lobby as `p_name`.
func _device(net: NetScript, p_name: String) -> NetScript:
	var root := Node.new()
	add_child(root)
	get_tree().set_multiplayer(SceneMultiplayer.new(), root.get_path())
	# The path the host's RPCs name, from this API's root.
	net.name = "Net"
	root.add_child(net)
	var err := net.join("127.0.0.1:%d" % TEST_PORT, p_name, 1)
	check(err == "", "%s connects %s" % [p_name, err])
	return net


## A game that isn't running, with only its statistics.
func _bare_game() -> Game:
	var g := Game.new()
	g.stats = Stats.new()
	return g


# --- map generator --------------------------------------------------------------------------

func _test_generator() -> void:
	var table := {1: 75, 2: 75, 3: 100, 4: 100, 5: 125, 6: 125, 7: 150, 8: 150}
	var sizes_ok := true
	for p in table:
		sizes_ok = sizes_ok and Config.map_size(p) == table[p]
	check(sizes_ok, "map size follows the table: 75 / 75 / 100 / 100 / 125 / 125 / 150 / 150")
	check(is_equal_approx(Config.help_tax(1), 0.0) and is_equal_approx(Config.help_tax(2), 0.1) and is_equal_approx(Config.help_tax(3), 0.2) and is_equal_approx(Config.help_tax(6), 0.5) and is_equal_approx(Config.help_tax(8), 0.5), "help tax: 0 / 10 / 20 ... capped at 50 %")
	for p in range(1, Config.MAX_PLAYERS + 1):
		for sd in SEEDS:
			_check_map(p, sd)


func _check_map(p: int, sd: int) -> void:
	var m := MapGenerator.generate(sd, p)
	var tag := "P=%d seed %d" % [p, sd]
	var errs: Array[String] = []
	if m.size != Config.map_size(p):
		errs.append("size %d" % m.size)
	if m.villages.size() != p:
		errs.append("%d villages" % m.villages.size())
	var mid := Vector2(m.size - 1, m.size - 1) / 2.0
	if p == 1 and Vector2(m.villages[0]["center"]).distance_to(mid) > Config.VILLAGE_CENTER_RADIUS + 0.01:
		errs.append("single player village not near the middle")
	var pathing := Pathing.new(m)
	var min_d := 14.0
	for i in m.villages.size():
		var v: Dictionary = m.villages[i]
		var c: Vector2i = v["center"]
		if mini(c.x, c.y) < Config.VILLAGE_MAP_MARGIN or maxi(c.x, c.y) > m.size - 1 - Config.VILLAGE_MAP_MARGIN:
			errs.append("village %d too close to the edge" % i)
		for j in range(i + 1, m.villages.size()):
			if Vector2(c).distance_to(Vector2(m.villages[j]["center"])) < min_d:
				errs.append("villages %d and %d too close" % [i, j])
		# At least two gates lead somewhere (co-op: the ring road joins them all).
		var open_gates := (v["gates"] as Array).filter(func(g: Vector2i) -> bool: return m.is_road(g + (g - c).sign()))
		if open_gates.size() < (4 if p > 1 else 2):
			errs.append("village %d: only %d gates with a road" % [i, open_gates.size()])
		# Home spawns: its own, and its wave's route ends at its own gate.
		var homes: Array = v["home_spawns"]
		if homes.is_empty():
			errs.append("village %d has no home spawn" % i)
		for sp: Vector2i in homes:
			if p > 1 and m.slice_of[m.index(sp)] != int(v["slice"]):
				errs.append("village %d home spawn %s is outside its slice" % [i, sp])
			var route := pathing.enemy_route(sp, RandomNumberGenerator.new(), i if p > 1 else -1)
			if not (v["gates"] as Array).has(route[-1]):
				errs.append("village %d: route from %s doesn't reach its gate" % [i, sp])
		# Villagers can walk to every other village.
		for j in m.villages.size():
			if j != i and pathing.find_path(c, m.villages[j]["center"]).is_empty():
				errs.append("no walking path from village %d to %d" % [i, j])
		# Roads join every village to every other.
		for j in m.villages.size():
			if j != i and pathing.enemy_distance(v["gates"][0], j) >= Pathing.UNREACHABLE:
				errs.append("no road from village %d to %d" % [i, j])
	if p > 1:
		var degree := PackedInt32Array()
		degree.resize(p)
		for l in m.village_links:
			degree[l.x] += 1
			degree[l.y] += 1
		for i in p:
			if degree[i] < mini(Config.VILLAGE_MIN_LINKS, p - 1):
				errs.append("village %d has only %d link(s)" % [i, degree[i]])
	for t in m.props:
		if m.is_road(t):
			errs.append("prop on a road at %s" % t)
			break
	var m2 := MapGenerator.generate(sd, p)
	if m2.terrain != m.terrain or m2.props != m.props:
		errs.append("same seed, different map")
	check(errs.is_empty(), "%s: %dx%d, %d village(s), %d link(s), %d edge spawns %s" % [tag, m.size, m.size, m.villages.size(), m.village_links.size(), m.land_spawns().size(), str(errs.slice(0, 4)) if not errs.is_empty() else ""])


# --- several villages on one device (Game.test_villages) --------------------------------

## Plays village `v` from here on (what a LAN player of that village does).
func _play_as(v: Village) -> void:
	game.cancel_mode()
	game.player_village = v
	game.fog.set_local(v.id)
	game.world.refresh_props()
	game.hud.bind_village(v)
	game.world.refresh_village_labels()


## Village.buildings follows every building that comes, goes or changes owner.
func _test_building_lists(vs: Array[Village]) -> void:
	var v := vs[0]
	var n := v.buildings().size()
	check(village_lists_right(), "every village lists its own buildings, in the world's order")
	var site := v.construction.place("watchtower", find_spot("watchtower", v.center))
	check(site != null and v.buildings().size() == n + 1 and village_lists_right(),
			"a new site is in its village's list")
	var held := v.buildings()
	site.village = vs[1]
	check(vs[1].buildings().has(site) and village_lists_right(), "a building that changes owner changes lists")
	site.village = v
	check(village_lists_right(), "and back, at its old place in the list")
	v.construction.cancel(site)
	check(v.buildings().size() == n and village_lists_right(), "a cancelled site is gone from it")
	check(held.size() == n + 1, "a list taken before stays as it was")
	held.clear()
	v.buildings().clear()
	check(village_lists_right(), "and emptying it changes nothing for the village")


func _test_villages() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = SEEDS[0]
	game.test_villages = 3
	game.disable_fog = false
	add_child(game)
	for k in Game.locked_kinds():
		game.unlocks[k] = true  # (this test predates unit unlocks: tests/world_bot.gd)
	await frames(3)
	var hud := game.hud
	var vs := game.villages
	# What the player at this device hears (docs/multiplayer-design.md §6, Sounds).
	var heard: Array[String] = []
	Sfx.played.connect(func(s: String) -> void: heard.append(s))
	game.waves.countdown = 99999.0
	game.waves.hold = true
	_test_visit_tile(vs)
	_test_net_level_up(vs[1])
	Engine.time_scale = 4.0

	check(vs.size() == 3 and game.map.size == Config.map_size(3), "3 villages on a %dx%d map" % [game.map.size, game.map.size])
	check(vs.all(func(v: Village) -> bool: return v.village_name == Config.VILLAGE_NAMES[v.id] and v.color == Config.VILLAGE_COLORS[v.id]), "each village has its name and colour")
	var own_ok := true
	for v in vs:
		for b in v.buildings():
			own_ok = own_ok and (not game.map.in_village(b.tile) or game.map.village_at(b.tile) == v.id)
		own_ok = own_ok and v.population.count() == Config.START_CIVILIANS.size() and v.hero.grid_pos.distance_to(Vector2(v.center)) < 0.1
		own_ok = own_ok and v.population.civilians.all(func(c: Civilian) -> bool: return c.village == v and c.hut.village == v)
		var start := v.buildings().filter(func(b: Building) -> bool: return b is Workplace)
		own_ok = own_ok and start.size() == 2 and start.all(func(b: Building) -> bool: return b.complete and b.worker != null and Vector2(b.tile).distance_to(Vector2(v.center)) < 10.0)
	check(own_ok, "every village has its own walls, villagers, hero, and a staffed farm and camp nearby")
	_test_building_lists(vs)
	var flags := banner_flags(vs)
	check(flags["shown"] > 0 and flags["wrong"] == 0 and flags["missing"] == 0, "every piece with banner cloth flies its village's colour (%s)" % str(flags))
	game.build_kind = "watchtower"
	game._preview(vs[0].center + Vector2i(9, 0))
	var ghost_flag := Art.flag_of(game.world.overlay._ghost)
	game.build_kind = ""
	check(ghost_flag != null and ghost_flag.visible and ghost_flag.modulate == game.player_village.color, "the placement preview flies the player's colour")
	game.world.overlay.clear()
	var dock_flag := hud.build_page.entries["watchtower"].find_children("Flag", "TextureRect", true, false)
	check(dock_flag.size() == 1 and (dock_flag[0] as TextureRect).modulate == game.player_village.color, "the build dock's watchtower flies the player's colour")
	var labels: Dictionary = game.world._village_labels
	check(labels.size() == 3 and not labels[0].visible and labels[1].visible and labels[1].text == vs[1].village_name and labels[2].get_theme_color("font_color") == vs[2].color, "the other villages' names float over them in their colour")

	# Playing another village: the HUD follows.
	vs[1].economy.add("gold", 777 - vs[1].economy.amount("gold"))
	_play_as(vs[1])
	await frames(3)
	check(hud.top_bar.gold_label.text == "777" and not labels[1].visible and labels[0].visible, "playing village 1: the HUD shows its resources, and the labels follow")
	heard.clear()
	var r := game.command("recruit_unit", {"kind": "archer"})
	check(r["ok"] and vs[1].army.units.size() == 1 and vs[0].army.units.is_empty(), "commands act for the current village")
	check(heard.has("recruit"), "the player hears their own village's recruit %s" % str(heard))
	heard.clear()
	vs[2].sound("recruit")
	vs[0].sound("build")
	check(heard.is_empty(), "but not other villages' sounds %s" % str(heard))
	var foreign_tower: Tower = vs[0].buildings().filter(func(b: Building) -> bool: return b is Tower)[0]
	var r2 := game.command("station_unit", {"unit": vs[1].army.units[0].nid, "post": foreign_tower.nid})
	check(not r2["ok"] and r2["error"] == "That isn't your tower", "a village can't station units on another village's tower")
	_play_as(vs[0])
	await frames(2)

	# Waves: one share per village plus the extra.
	var ws := Config.wave_size(1)
	var want := 3 * ws + roundi(ws * Config.WAVE_EXTRA_PER_PLAYER * 3)
	heard.clear()
	check(game.command("call_wave")["ok"] and game.waves._queue.size() == want, "a wave for 3 villages is 3 shares + the extra: %d enemies (one village's wave: %d)" % [game.waves._queue.size(), ws])
	var per_village := {}
	var edge := game.map.spawn_tiles(MapData.SPAWN_LAND)
	for q in game.waves._queue:
		var tv = q["village"]
		var k: int = tv.id if tv else -1
		per_village[k] = per_village.get(k, 0) + 1
		if tv and not (edge.has(q["spawn"]) and game.map.slice_at(q["spawn"]) == int(game.map.villages[k]["slice"])):
			per_village["bad"] = true
	check(per_village.get(0, 0) == ws and per_village.get(1, 0) == ws and per_village.get(2, 0) == ws and per_village.get(-1, 0) == want - 3 * ws and not per_village.has("bad"), "each village's share spawns on its own home edge (%s)" % str(per_village))
	check(logged_all("Wave 1 begins"), "every village's log hears about the wave")
	check(heard.has("horn"), "everyone hears the horn when a wave begins %s" % str(heard))
	# Let them all spawn, frozen in place.
	await require_until(func() -> bool: return game.waves._queue.is_empty(), 60.0)
	await frames(2)
	var enemies := _enemies()
	for e in enemies:
		e.speed = 0.0
	var routes_ok := enemies.size() == want
	for e in enemies:
		routes_ok = routes_ok and e.target_village != null and e.target_village.gates.has(Vector2i(e.path[-1].round()))
	check(routes_ok, "every enemy's road ends at a gate of the village it was sent against (%d enemies)" % enemies.size())
	# Gold for a kill goes to whoever made it.
	var t1: Tower = vs[1].buildings().filter(func(b: Building) -> bool: return b is Tower)[0]
	game.army.recruit("archer")  # (an archer of village 0: a tower needs a unit to count as its village's)
	var archer1: MilitaryUnit = vs[1].army.units[0]
	t1.set_garrison(archer1)
	archer1.state = MilitaryUnit.State.STATIONED
	var g0 := vs[0].economy.amount("gold")
	var g1 := vs[1].economy.amount("gold")
	heard.clear()
	enemies[0].take_damage(1e9, t1)
	check(vs[1].economy.amount("gold") > g1 and vs[0].economy.amount("gold") == g0, "gold for a kill goes to the killer's village")
	check(not heard.has("coin"), "another village's kill gold makes no sound here %s" % str(heard))
	# A raid hits the village it attacked, nobody else.
	var huts_before := vs.map(func(v: Village) -> int: return v.intact_huts().size())
	var raider := _enemies().filter(func(e: Enemy) -> bool: return e.target_village == vs[1])[0] as Enemy
	heard.clear()
	game.on_enemy_reached_gate(raider)
	check(not heard.has("raid"), "another village's raid makes no sound here %s" % str(heard))
	var huts_after := vs.map(func(v: Village) -> int: return v.intact_huts().size())
	check(huts_after[1] == huts_before[1] - 1 and huts_after[0] == huts_before[0] and huts_after[2] == huts_before[2], "a raid burns a hut of the village it attacked only")

	# A village falls: its enemies turn to the nearest standing one.
	var v2 := vs[2]
	var bound_for_2 := _enemies().filter(func(e: Enemy) -> bool: return e.target_village == v2)
	heard.clear()
	for c in v2.population.civilians.duplicate():
		v2.population.kill(c, "in a test")
	await frames(2)
	check(v2.fallen and not game.game_over, "a village without villagers has fallen, the game goes on")
	check(heard.count("fallen") == 1 and not heard.has("death"), "the others hear it fall (a bell), not its villagers dying %s" % str(heard))
	check(vs[0].events.entries.any(func(e: Dictionary) -> bool: return e["text"] == "%s has fallen" % v2.village_name and e["level"] == EventLog.Level.IMPORTANT), "everyone hears that %s has fallen" % v2.village_name)
	check(labels[2].text.ends_with("(fallen)"), "its label shows it has fallen")
	var turned := not bound_for_2.is_empty()
	for e in bound_for_2:
		turned = turned and e.target_village != v2 and not e.target_village.fallen and e.target_village.gates.has(Vector2i(e.path[-1].round()))
	check(turned, "its %d enemies turn to a standing village, along the roads" % bound_for_2.size())
	game.waves._spawn({"kind": "goblin", "spawn": game.map.land_spawns(v2.id)[0], "hp_scale": 1.0, "village": v2})
	var late: Enemy = _enemies().back()
	late.speed = 0.0
	check(late.target_village != v2 and not late.target_village.fallen, "its share of the wave goes to the nearest standing village")
	# Its hero still comes back after the wave.
	v2.hero.take_damage(1e9)
	check(v2.hero.dead, "(the fallen village's hero is down)")
	game.waves.wave_finished.emit(game.waves.wave)
	await frames(2)
	check(not v2.hero.dead and v2.hero.grid_pos.distance_to(Vector2(v2.center)) < 0.1, "the fallen village's hero revives in its centre after the wave")
	# Standing again with one villager in an intact hut.
	check(v2.population.spawn("builder") != null, "(a new villager moves in)")
	await require_until(func() -> bool: return not v2.fallen, 3.0)
	check(not v2.fallen and vs[0].events.entries.any(func(e: Dictionary) -> bool: return e["text"] == "%s stands again" % v2.village_name), "with a villager in an intact hut it stands again")
	check(not labels[2].text.ends_with("(fallen)"), "its label is back to normal")
	game.waves._spawn({"kind": "goblin", "spawn": game.map.land_spawns(v2.id)[0], "hp_scale": 1.0, "village": v2})
	late = _enemies().back()
	late.speed = 0.0
	check(late.target_village == v2, "and its wave comes for it again")

	await _test_last_stand(vs, v2)

	# Lost only when every village has fallen.
	heard.clear()
	for v in [vs[0], vs[1]]:
		for c in v.population.civilians.duplicate():
			v.population.kill(c, "in a test")
	await frames(2)
	check(vs[0].fallen and vs[1].fallen and not v2.fallen and not game.game_over, "two villages down, one standing: not lost yet")
	check(heard.count("fallen") == 1 and heard.has("death"), "our own village falling has no bell for us (only %s's has); our villagers' deaths sound %s" % [vs[1].village_name, str(heard)])
	for c in v2.population.civilians.duplicate():
		v2.population.kill(c, "in a test")
	await frames(2)
	check(game.game_over, "when the last village falls, the game is lost")


## Where a village's people walk to for an object nobody can stand on: the tile
## around it nearest on foot from their own village, never one closed in.
func _test_visit_tile(vs: Array[Village]) -> void:
	var pathing := game.world.pathing
	var at := _open_spot_between(vs[0].center, vs[2].center)
	check(at.x >= 0, "open ground for the visit check")
	if at.x < 0:
		return
	var sack := game.world.add_dropped_loot(at, {"gold": 5})
	check(sack.visit_tile(vs[0]) == at, "a sack one can stand on is walked onto")
	pathing.set_solid(at, true)
	var around := _around(at)
	for v in vs:
		var dist := game.world.village_distance(v)
		var nearest := Pathing.UNREACHABLE
		for t in around:
			nearest = mini(nearest, dist[game.map.index(t)])
		var got := sack.visit_tile(v)
		check(around.has(got) and dist[game.map.index(got)] == nearest,
				"%s's people walk to its side nearest them (%s, sack at %s)" % [v.village_name, got, at])
	# The side facing the first village, closed in by solid tiles.
	var pocket := around[0]
	var centre := Vector2(vs[0].center)
	for t in around:
		if Vector2(t).distance_to(centre) < Vector2(pocket).distance_to(centre):
			pocket = t
	var walls := _around(pocket)
	for t in walls:
		pathing.set_solid(t, true)
	for v in vs:
		var got := sack.visit_tile(v)
		check(pathing.is_walkable(pocket) and got != pocket and pathing.can_reach(v.center, got),
				"%s's people don't head for the closed-in side (%s, closed in: %s)" % [v.village_name, got, pocket])
	for t in walls:
		pathing.set_solid(t, false)
	game.world.remove_map_object(sack)


## A co-op client plays a hero's level-up glow only for a level she gains after
## its first news of her, one gained out of its sight included.
func _test_net_level_up(v: Village) -> void:
	var h := v.hero
	var was_level := h.level
	var was_max := h.base_max_hp
	var was_visible := h.visible
	var rep := Replicator.new()
	rep.game = game
	var state := {
		"p": h.grid_pos, "fx": h.sprite.flip_h, "vis": true, "h": h.at_home, "m": h.mode, "xp": h.xp,
		"lv": h.level + 1, "hp": h.hp, "mhp": was_max, "d": h.dead, "st": -1, "ih": h.in_hall,
		"eq": h.equipped_plain(),
	}
	# Whether she glows; the glow is taken away, so the next one shows on its own.
	var glowed := func() -> bool:
		var fx := h.get_node_or_null(^"LevelUpFx")
		if fx == null:
			return false
		fx.free()
		return true
	rep.apply({"up": {h.nid: state}})
	check(h.level == was_level + 1 and not glowed.call(), "no glow for the level a joining client first sees")
	state["lv"] += 1
	rep.apply({"up": {h.nid: state}})
	check(glowed.call(), "a level gained in its sight glows")
	rep.apply({"de": [h.nid]})
	state["lv"] += 1
	rep.apply({"sp": [[h.nid, "h", {"v": v.id}, state]]})
	check(glowed.call(), "so does one gained out of its sight, when she is seen again")
	rep.free()
	h.level = was_level
	h.base_max_hp = was_max
	h.visible = was_visible


## The middle of 5x5 free tiles that can be walked to, as much between `a` and
## `b` as there is (so their sides of it differ), or (-1, -1).
func _open_spot_between(a: Vector2i, b: Vector2i) -> Vector2i:
	var map := game.map
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in range(2, map.size - 2):
		for x in range(2, map.size - 2):
			var t := Vector2i(x, y)
			var d := Vector2(t).distance_to(Vector2(a)) + Vector2(t).distance_to(Vector2(b))
			if d < best_d and Building.footprint(t, 5).all(func(p: Vector2i) -> bool:
					return game.world.pathing.can_reach(a, p) and map.building_at(p) == null and not map.in_village(p)):
				best_d = d
				best = t
	return best


## The eight tiles around `t`.
func _around(t: Vector2i) -> Array[Vector2i]:
	var out := Building.footprint(t, 3)
	out.erase(t)
	return out


## The town hall's last stand in co-op (docs/village-design.md §3b): the others
## hear of it; run out, the village falls with no second chance while its
## people live; emptied and given a villager again, a longer one; failed too,
## none until the hall is whole again.
func _test_last_stand(vs: Array[Village], v2: Village) -> void:
	var h := v2.town_hall()
	var mat := v2.economy.amount("materials")
	v2.economy.add("materials", -mat)  # (no repair can be paid: nobody saves it here)
	h.take_damage(1e9)
	var normal := TownHallData.instance().last_stand(Settings.difficulty)
	check(h.devastated and is_equal_approx(v2.last_stand_left(), normal) and not v2.fallen, "a devastated town hall: the last stand starts, the village still stands")
	check(vs[0].events.entries.any(func(e: Dictionary) -> bool: return e["text"].begins_with("Town %s falls in" % v2.village_name) and e["level"] == EventLog.Level.IMPORTANT), "the other players hear: Town %s falls in x s" % v2.village_name)
	v2.last_stand = 0.2
	await require_until(func() -> bool: return v2.fallen, 5.0)
	await wait(0.5)
	check(v2.fallen and v2.hall_lost and v2.last_stand_left() < 0.0 and not game.game_over, "run out: it has fallen, with no new countdown while its people live")
	for c in v2.population.civilians.duplicate():
		v2.population.kill(c, "in a test")
	await frames(3)
	v2.population.spawn("builder")
	await frames(3)
	var want := normal * TownHallData.instance().retry_factor
	check(absf(v2.last_stand_left() - want) < 1.0 and v2.fallen, "emptied and given a villager again: a second chance, %s x as long (%.1f of %.1f s)" % [str(TownHallData.instance().retry_factor), v2.last_stand_left(), want])
	v2.last_stand = 0.2
	await wait(0.6)
	for c in v2.population.civilians.duplicate():
		v2.population.kill(c, "in a test")
	await frames(3)
	v2.population.spawn("builder")
	await wait(0.5)
	check(v2.fallen and v2.no_more_stands and v2.last_stand_left() < 0.0, "that one failed too: no new countdown, even with a villager again")
	h.set_devastated(false)
	h.hp = h.max_hp()
	await require_until(func() -> bool: return not v2.fallen, 3.0)
	check(not v2.fallen and not v2.hall_lost, "its hall whole again (and a villager): it stands")
	v2.economy.add("materials", mat)


## Live wave enemies (not the monsters standing by their camps).
func _enemies() -> Array:
	return get_tree().get_nodes_in_group(Groups.ENEMIES).filter(func(e) -> bool:
		return is_instance_valid(e) and not e.dead and not e.behavior is CampBehavior)


func logged_all(part: String) -> bool:
	return game.villages.all(func(v: Village) -> bool: return v.events.entries.any(func(e: Dictionary) -> bool: return part in e["text"]))


func _tap(c: Control) -> void:
	if game and game.hud.dock.scroll.is_ancestor_of(c):
		game.hud.dock.scroll.ensure_control_visible(c)  # (scroll to it, as a player would)
		await frames(2)
	var pos := c.get_global_rect().get_center()
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		get_viewport().push_input(e, true)
		await frames(1)


# --- sending help (milestone 4) ------------------------------------------------------------

func _test_help() -> void:
	game.queue_free()
	await frames(2)
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = SEEDS[1]
	game.test_villages = 2
	add_child(game)
	for k in Game.locked_kinds():
		game.unlocks[k] = true  # (this test predates unit unlocks: tests/world_bot.gd)
	await frames(3)
	var hud := game.hud
	var v0 := game.villages[0]
	var v1 := game.villages[1]
	game.waves.countdown = 99999.0
	game.waves.hold = true
	Engine.time_scale = 8.0
	var tax := Config.help_tax(2)

	# Resources by caravan, through the Village tab.
	hud.dock.select_tab(Dock.Tab.VILLAGE)
	hud.dock.set_sheet_open(true)
	await frames(3)
	var entry: Button = hud.village_page.send_entry.button
	check(hud.village_page.send_entry.is_visible_in_tree(), "co-op: the Village tab offers Send resources")
	await _tap(entry)
	await frames(2)
	check(hud.send_dialog.visible and v1.village_name in hud.send_dialog.target_button.text, "it opens the send dialog, addressed to the other village")
	v0.economy.add("gold", 500)
	var plus_50: Button = hud.send_dialog.rows["gold"].step_buttons[50]
	await _tap(plus_50)
	await _tap(plus_50)
	await _tap(hud.send_dialog.rows["food"].step_buttons[10])
	check(hud.send_dialog.amounts["gold"] == 100 and hud.send_dialog.amounts["food"] == 10 and "Tax 10 %" in hud.send_dialog.tax_label.text and "90 gold" in hud.send_dialog.tax_label.text and "9 food" in hud.send_dialog.tax_label.text, "picking amounts shows what arrives after the %d %% tax (%s)" % [roundi(tax * 100), hud.send_dialog.tax_label.text])
	var g0 := v0.economy.amount("gold")
	var f0 := v0.economy.amount("food")
	var g1 := v1.economy.amount("gold")
	await _tap(hud.send_dialog.send_button)
	await frames(2)
	var caravans := game.world.objects.get_children().filter(func(n) -> bool: return n is Caravan)
	check(caravans.size() == 1 and absf(v0.economy.amount("gold") - (g0 - 100)) < 1.0 and absf(v0.economy.amount("food") - (f0 - 10)) < 2.0 and not hud.send_dialog.visible, "Send: the sender pays at once and a caravan sets off (gold %d -> %d)" % [g0, v0.economy.amount("gold")])
	var cv: Caravan = caravans[0] if not caravans.is_empty() else null
	check(
			cv != null and not cv.is_in_group(Groups.MELEE_DEFENDERS) and not cv.is_in_group(Groups.ENEMIES),
			"enemies can't attack caravans (nothing targets them)")
	var arrived := await wait_until(when_gone(cv, func(_x: Object) -> bool: return v1.economy.amount("gold") >= g1 + 90), 60.0)
	var got_line := v1.events.entries.any(func(e: Dictionary) -> bool: return e["text"] == "Caravan from %s arrived: +90 gold, +9 food" % v0.village_name)
	check(arrived and got_line and v1.economy.amount("gold") >= g1 + 90 - 1.0, "on arrival the receiver gets the cargo minus the tax (+90 gold, +9 food; gold %d -> %d)" % [g1, v1.economy.amount("gold")])
	check(v1.events.entries.any(func(e: Dictionary) -> bool: return e["text"].begins_with("Caravan from %s arrived" % v0.village_name)) and v0.events.entries.any(func(e: Dictionary) -> bool: return e["text"].begins_with("Your caravan reached")), "both villages' logs hear about it")
	check(not game.command("send_caravan", {"target": 1, "gold": 999999})["ok"] and not game.command("send_caravan", {"target": 0, "gold": 1})["ok"] and not game.command("send_caravan", {"target": 1})["ok"], "can't send more than you have, to yourself, or nothing")

	# A reserve unit to the other village.
	hud.dock.select_tab(Dock.Tab.ARMY)
	await frames(2)
	var r := game.command("recruit_unit", {"kind": "archer"})
	var u: MilitaryUnit = game.entity(r["id"])
	hud.army_page.selected_unit = u
	hud.army_page.refresh()
	await frames(3)
	check(hud.army_page.send_button.is_visible_in_tree(), "a Send... button sits next to Upgrade selected")
	await _tap(hud.army_page.send_button)
	check(hud.send_unit_dialog.visible and v1.village_name in hud.send_unit_dialog.target_button.text, "it asks where to send the unit")
	await _tap(hud.send_unit_dialog.go_button)
	await frames(2)
	check(u.state == MilitaryUnit.State.TRAVELLING and not v0.army.reserve().has(u) and v0.army.walking().has(u), "the archer leaves the reserve and walks off")
	var own_tower: Tower = v0.buildings().filter(func(b: Building) -> bool: return b is Tower)[0]
	var no1 := game.command("station_unit", {"unit": u.nid, "post": own_tower.nid})
	var no2 := game.command("upgrade_unit", {"unit": u.nid})
	var no3 := game.command("withdraw_unit", {"unit": u.nid})
	var no4 := game.commands.submit(v1, "upgrade_unit", {"unit": u.nid})
	check(not no1["ok"] and not no2["ok"] and not no3["ok"] and not no4["ok"], "on the way it can't be recalled or given orders, by either village")
	var joined := await wait_until(func() -> bool: return u.village == v1, 60.0)
	check(joined and v1.army.reserve().has(u) and not v0.army.units.has(u) and u.original_owner == v0 and u.state == MilitaryUnit.State.RESERVE, "entering the other village it joins that village's reserve (the original owner is only remembered)")
	check(v1.events.entries.any(func(e: Dictionary) -> bool: return e["text"] == "Archer arrived from %s" % v0.village_name), "the receiver's log says it arrived")
	var t1: Tower = v1.buildings().filter(func(b: Building) -> bool: return b is Tower)[0]
	check(game.commands.submit(v1, "station_unit", {"unit": u.nid, "post": t1.nid})["ok"], "the new owner can station it like any of its own units")

	# The hero supports the other village (no camp guard on her way to spoil it).
	await clear_enemies()
	var hero := v0.hero
	await _tap(hud.top_bar.hero_button)
	check(not hud.hero_panel.support_button.is_visible_in_tree(), "(Protect: no support toggle)")
	check(game.command("hero_mode", {"mode": Hero.Mode.SUPPORT})["ok"] and hero.support_target == v1, "Support mode picks the other village")
	hud.hero_panel.refresh()
	await frames(2)
	check(hud.hero_panel.support_button.is_visible_in_tree() and v1.village_name in hud.hero_panel.support_button.text and "protects it" in hud.hero_panel.mode_hint.text and hud.hero_panel.mode_word.text == "supporting" and hud.hero_panel.mode_buttons[Hero.Mode.SUPPORT].visible, "the panel shows a second toggle with the village she supports (\"Hero: supporting\", Support icon shown in co-op)")
	_play_as(v1)
	hud.hero_panel.visible = true
	hud.hero_panel.refresh()
	check(v1.hero.mode != hero.mode and hud.hero_panel.mode_word.text == HeroModeData.of(v1.hero.mode).word and hud.hero_panel.mode_hint.text == HeroModeData.of(v1.hero.mode).hint, "playing the other village, the panel shows that village's hero")
	_play_as(v0)
	hud.hero_panel.visible = true
	hud.hero_panel.refresh()
	check(hud.hero_panel.mode_word.text == "supporting", "back in the first village, it shows her again")
	var walk := {"ok": true, "last": hero.grid_pos}
	var there := await wait_until(func() -> bool:
		walk["ok"] = walk["ok"] and hero.grid_pos.distance_to(walk["last"]) < 1.0
		walk["last"] = hero.grid_pos
		return hero.at_home and hero.grid_pos.distance_to(Vector2(v1.center)) < 0.3, 90.0)
	check(there and walk["ok"] and ("protecting %s" % v1.village_name) in hero.status(), "she walks to %s and stands guard there (%s)" % [v1.village_name, hero.status()])
	var own_mode := v1.hero.mode
	check(game.commands.submit(v1, "hero_mode", {"mode": Hero.Mode.REST})["ok"] and hero.mode == Hero.Mode.SUPPORT and v1.hero.mode == Hero.Mode.REST, "the supported village's orders go to its own hero, never to her")
	game.commands.submit(v1, "hero_mode", {"mode": own_mode})
	var g: Vector2i = v1.gates[0]
	var foe_at := Vector2(game.world.pathing.nearest_road(g + (g - v1.center).sign() * 3))
	game.waves._spawn({"kind": "goblin", "spawn": game.map.land_spawns()[0], "hp_scale": 1000.0, "village": v1})
	var foe: Enemy = _enemies().back()
	foe.speed = 0.0
	foe.set_grid_pos(foe_at)
	var xp0 := hero.xp
	var fights := await wait_until(func() -> bool: return hero.target == foe and hero.xp > xp0, 30.0)
	check(fights, "an enemy at %s's gate: she goes out and fights it, earning XP" % v1.village_name)
	foe.take_damage(1e9)
	hero.hp = hero.max_hp() * 0.5
	var back := await wait_until(func() -> bool: return hero.at_home and hero.grid_pos.distance_to(Vector2(v1.center)) < 0.3, 60.0)
	var hp_b := hero.hp
	await require_until(func() -> bool: return hero.hp > hp_b + 1.0, HeroData.instance().rest_delay + 6.0)
	check(back and hero.hp > hp_b, "back at %s's centre she rests and heals there" % v1.village_name)
	hero.take_damage(1e9)
	game.waves.wave_finished.emit(game.waves.wave)
	await frames(3)
	check(not hero.dead and hero.mode == Hero.Mode.SUPPORT and hero.grid_pos.distance_to(Vector2(v0.center)) < 3.0, "downed, she revives at home, still in Support mode")
	var d0 := hero.grid_pos.distance_to(Vector2(v1.center))
	await require_until(func() -> bool: return hero.grid_pos.distance_to(Vector2(v1.center)) < d0 - 3.0, 20.0)
	check(hero.grid_pos.distance_to(Vector2(v1.center)) < d0 - 3.0, "and heads back to %s" % v1.village_name)
	game.command("hero_mode", {"mode": Hero.Mode.PROTECT})
	var home := await wait_until(func() -> bool: return hero.at_home and hero.grid_pos.distance_to(Vector2(v0.center)) < 0.3, 90.0)
	check(home, "back in Protect mode she walks home")


# --- what a client may send as a command's arguments -------------------------------------------

## Every command has its own handler (Commands.handlers) and says which
## arguments it takes (Commands.ARGS), and one of another type is refused
## before anything looks at it, whoever sent it. Honest callers' other forms
## of a number or an id pass. Plays in _test_help's game.
func _test_command_args() -> void:
	var types: Array = Commands.CATEGORIES.keys()
	var described: Array = Commands.ARGS.keys()
	types.sort()
	described.sort()
	check(types == described, "every command says which arguments it takes")
	var handled: Array = game.commands.handlers.keys()
	handled.sort()
	check(types == handled, "every command has a handler")
	var crossed := handled.filter(
			func(type: String) -> bool: return game.commands.handlers[type].get_method() != "_" + type)
	check(crossed.is_empty(), "and it is the command's own (not: %s)" % str(crossed))
	check(
			Commands.ARGS["send_caravan"].keys() == ["target"] + Economy.RESOURCES,
			"a caravan takes an amount of every resource")
	# Never right, not even inside a list or a dictionary.
	var never: Array = [null, true, NAN, INF, Vector2(1, 1), [1], ["farm"], {"gold": 1}, PackedByteArray([1])]
	var wrong := {
		TYPE_INT: never + ["1"],
		TYPE_STRING: never + [1, Vector2i.ONE],
		TYPE_VECTOR2I: never + [1, "here"],
	}
	var village := game.villages[1]
	var before := _game_state()
	var accepted: Array[String] = []
	for type: String in Commands.ARGS:
		var takes: Dictionary = Commands.ARGS[type]
		for key: String in takes:
			for value: Variant in wrong[takes[key]]:
				var r := game.commands.submit(village, type, {key: value})
				if r.get("error", "") != "Can't read that order's %s" % key:
					accepted.append("%s %s = %s" % [type, key, str(value)])
		for key: Variant in ["nonsense", 1, [1]]:
			if game.commands.submit(village, type, {key: 1}).get("ok", true):
				accepted.append("%s with %s" % [type, str(key)])
	check(accepted.is_empty(), "arguments of the wrong type are refused (not: %s)" % str(accepted))
	check(_game_state() == before, "and they change nothing")
	check(
			Commands.args_error("market_sell", {&"building": 1, "good": &"food", "amount": 5.0}) == ""
			and Commands.args_error("market_sell", {}) == "",
			"a whole number as a float, an id as a StringName and missing arguments are no mistake")


# --- one enemy's debug lines ------------------------------------------------------------------

## What a necromancer or a vampire does (EnemyBehavior.note) is logged to its
## target village only, not to every village. Plays in _test_help's game.
func _test_enemy_notes() -> void:
	var lines: Array[PackedStringArray] = [PackedStringArray(), PackedStringArray()]
	for i in 2:
		game.villages[i].events.logged.connect(func(_level: int, text: String) -> void: lines[i].append(text))
	var tile := game.map.land_spawns()[0]
	var nec := game.waves.spawn_at(&"necromancer", tile, game.villages[1], 1)
	var c := game.corpses.spawn(&"goblin", 0, nec.grid_pos)
	nec.behavior.tick(nec, 0.0)
	game.corpses.remove(c)
	nec.behavior.tick(nec, 0.0)
	var vampire := game.waves.spawn_at(&"vampire", tile, game.villages[1], 1)
	vampire.take_damage(1e9)
	vampire.behavior.on_path_end(vampire)
	vampire.behavior.tick(vampire, (vampire.data() as VampireData).bat_time)
	var notes: Array[String] = [
		"%s starts raising %s (goblin)" % [nec.label(), c.label()],
		"%s loses its spell" % nec.label(),
		"%s turns into a bat" % vampire.label(),
		"%s reaches a gate as a bat and flies off again" % vampire.label(),
		"%s lands again" % vampire.label(),
	]
	for note in notes:
		check(
				lines[1].count(note) == 1 and not lines[0].has(note),
				"only the target village's log says: %s" % note)
	nec.queue_free()
	vampire.queue_free()


# --- refused commands change nothing ------------------------------------------------------------

## Every command, with arguments that work: refused, and nothing in the game
## changed, with one of them missing or naming the other village's own; then
## it is carried out as it is, so that none was refused for another reason.
func _test_refused_commands() -> void:
	game.queue_free()
	await frames(2)
	game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = SEEDS[1]
	game.test_villages = 2
	game.disable_fog = true
	add_child(game)
	for kind in Game.locked_kinds():
		game.unlocks[kind] = true
	await frames(3)
	game.waves.countdown = 99999.0
	game.waves.hold = true
	Engine.time_scale = 8.0
	var own := game.villages[0]
	var foreign := game.villages[1]
	await _test_miner_orders(own, foreign)
	for v: Village in [own, foreign]:
		_furnish(v)
	var tended := await wait_until(func() -> bool:
		return [own, foreign].all(func(v: Village) -> bool: return v.market().is_open() and _stall(v).is_open()), 60.0)
	check(tended, "both villages' markets and stalls are open")

	_test_refusal_reasons(own)
	var before := _game_state()
	check(not game.commands.submit(own, "launch_rockets", {"building": own.town_hall().nid})["ok"]
			and _game_state() == before, "an unknown command is refused and changes nothing")
	var unsorted: Array[String] = []
	var untold: Array[String] = []
	var accepted: Array[String] = []
	var changed: Array[String] = []
	var failed: Array[String] = []
	var unseen: Array[String] = []
	var nameless: Array[String] = []
	for type: String in Commands.ARGS:
		# The own one last: both may need the same mine.
		var theirs := _order(type, foreign)
		var args := _order(type, own)
		var bad: Dictionary[String, Dictionary] = {}
		for key: String in Commands.ARGS[type]:
			if Commands.ARGS[type][key] == TYPE_INT and OWNED_ARGS.has(key) == PLAIN_ARGS.has(key):
				unsorted.append("%s %s" % [type, key])
			if (OPTIONAL_ARGS.get(type, []) as Array).has(key):
				continue
			if not args.has(key):
				untold.append("%s %s" % [type, key])
				continue
			bad["%s without %s" % [type, key]] = args.duplicate()
			bad["%s without %s" % [type, key]].erase(key)
			if OWNED_ARGS.has(key):
				bad["%s with a foreign %s" % [type, key]] = args.merged({key: theirs[key]}, true)
		before = _game_state()
		for what in bad:
			if game.commands.submit(own, type, bad[what])["ok"]:
				accepted.append(what)
			var after := _game_state()
			if after != before:
				changed.append(what)
				before = after
		var r := game.commands.submit(own, type, args)
		if not r["ok"]:
			failed.append("%s: %s" % [type, r["error"]])
		elif _game_state() == before:
			unseen.append(type)
		if type in MAKES_SOMETHING and game.entity(int(r.get("id", 0))) == null:
			nameless.append(type)
	check(unsorted.is_empty(), "every number a command takes is in OWNED_ARGS or PLAIN_ARGS (not: %s)" % str(unsorted))
	check(untold.is_empty(), "every command has an order that works, with all its arguments (not: %s)" % str(untold))
	check(accepted.is_empty(), "missing arguments and foreign ids are refused (not: %s)" % str(accepted))
	check(changed.is_empty(), "and change nothing (but: %s)" % str(changed))
	check(failed.is_empty(), "the same orders, whole and the village's own, are carried out (not: %s)" % str(failed))
	check(unseen.is_empty(), "and each changes the game (not: %s)" % str(unseen))
	check(nameless.is_empty(), "what an order makes is found by the id in its result (not: %s)" % str(nameless))


## A mine is worked by order: only one the village has found, by one miner at a
## time, whom only his own village calls home.
func _test_miner_orders(own: Village, foreign: Village) -> void:
	var mine: Mine = null
	for o in game.world.map_objects:
		if o is Mine:
			mine = o
			o.found_by.clear()
	check(mine != null, "a mine for the miners")
	if mine == null:
		return
	for v: Village in [own, foreign]:
		_villager(v, &"miner")
	var args := {"mine": mine.nid}
	_refused(own, "assign_miner", args, "to a mine the village hasn't found")
	for v: Village in [own, foreign]:
		mine.on_found(v.id, true)
	_refused(own, "unassign_miner", args, "from a mine nobody works")
	var r := game.commands.submit(own, "assign_miner", args)
	var miner := _villager(own, &"miner") as Miner
	check(r["ok"] and miner.mine == mine, "an idle miner is sent to the mine (%s)" % r.get("error", ""))
	check(await wait_until(func() -> bool: return mine.worker == miner, 120.0), "he works it")
	_refused(foreign, "assign_miner", args, "to a mine that is taken")
	_refused(foreign, "unassign_miner", args, "from another village's mine")
	r = game.commands.submit(own, "unassign_miner", args)
	check(r["ok"] and mine.is_free() and miner.mine == null and miner.state == Miner.State.RETURNING,
			"called home, he leaves the mine free (%s)" % r.get("error", ""))


## A refusal names what is really in the way.
func _test_refusal_reasons(v: Village) -> void:
	_refused(v, "recruit_unit", {"kind": "crossbowman"}, "of a specialisation", "Can't be recruited")
	var hut := v.intact_huts().back() as Hut
	_refused(v, "rebuild_hut", {"building": hut.nid}, "of an intact hut", "Can't rebuild that now")
	hut.destroy("a test")
	v.economy.set_amounts({"gold": 0.0, "food": 0.0, "materials": 0.0})
	_refused(v, "recruit_unit", {"kind": "archer"}, "without gold", "Not enough gold")
	_refused(v, "rebuild_hut", {"building": hut.nid}, "without material", "Not enough building material")
	v.economy.set_amounts({"gold": 20000.0, "food": 20000.0, "materials": 20000.0})
	_refused(v, "cancel_site", {"building": v.town_hall().nid}, "of a building nobody works on", "Nothing to cancel")
	var waves := game.waves
	waves.call_locked = true
	_refused(v, "call_wave", {}, "while the next one is locked", "Not yet")
	waves.call_locked = false
	var wave := waves.wave
	waves.wave = 1
	waves.last_wave = 1
	_refused(v, "call_wave", {}, "after the last one", "No more waves")
	waves.wave = wave
	waves.last_wave = 0


## Checks that `type` with `args` is refused, for the reason `why` if given,
## and changes nothing.
func _refused(v: Village, type: String, args: Dictionary, what: String, why: String = "") -> void:
	var before := _game_state()
	var r := game.commands.submit(v, type, args)
	var refused: bool = not r["ok"] and (why == "" or r["error"] == why)
	check(refused and _game_state() == before, "%s %s is refused (%s)" % [type, what, r.get("error", "accepted")])


## All that a save keeps, and what a command may change beside it.
func _game_state() -> PackedByteArray:
	var asked := game.villages.map(func(v: Village) -> float: return v.demand_at)
	return var_to_bytes([SaveGame.capture(game), game.speed_index, asked])


## Gives `v` what the orders of _order need and that takes time.
func _furnish(v: Village) -> void:
	v.economy.set_amounts({"gold": 20000.0, "food": 20000.0, "materials": 20000.0})
	v.town_hall().restore_level(Config.ADVANCEMENT_TIERS[2])
	v.research.done.append(&"manual_targeting")
	for kind: StringName in [&"market", &"stall"]:
		var b := v.construction.place(kind, _spot_near(v, kind))
		b.finish()
		v.construction.queue.erase(b)
	(_stall(v) as Stall).stored = _stall(v).capacity()
	_villager(v, &"trader")
	_villager(v, &"merchant")
	for o in game.world.map_objects:
		if o is MonsterCamp:
			o.on_found(v.id, true)


## Arguments with which `v` can give the order `type` now, made possible first.
func _order(type: String, v: Village) -> Dictionary:
	match type:
		"place_building":
			return {"kind": "farm", "tile": _spot_near(v, &"farm")}
		"cancel_site":
			return {"building": v.construction.place(&"watchtower", _spot_near(v, &"watchtower")).nid}
		"tear_down":
			return {"building": _workplace(v).nid}
		"stop_tear_down":
			var place := _workplace(v)
			if not place.tearing_down:
				v.construction.order_tear_down(place)
			return {"building": place.nid}
		"rebuild_hut", "rebuild_all_huts":
			var hut := v.intact_huts().back() as Hut
			hut.destroy("a test")
			return {"building": hut.nid} if type == "rebuild_hut" else {}
		"upgrade_tower":
			return {"building": _tower(v).nid}
		"repair", "repair_all":
			var piece: StaticPiece = v.buildings().filter(
					func(b: Building) -> bool: return b is StaticPiece and not b.repairing)[0]
			piece.hp = piece.max_hp() * 0.5
			return {"building": piece.nid} if type == "repair" else {}
		"research", "cancel_research":
			var ids := v.research.offered().filter(func(id: StringName) -> bool: return v.research.error(id) == "")
			if type == "research":
				return {"id": String(ids[0])}
			if v.research.current == &"":
				v.research.start(ids[0])
			return {}
		"set_targeting":
			return {"building": _tower(v).nid, "mode": "weakest"}
		"recruit_villager":
			_make_home(v)
			return {"role": "gatherer"}
		"retire_villager":
			return {"civilian": _villager(v, &"gatherer").nid}
		"assign_worker", "unassign_worker":
			var place := _workplace(v)
			if type == "assign_worker":
				v.population.unassign_worker(place)
			elif place.worker == null:
				v.population.assign_worker(place)
			return {"building": place.nid}
		"debug":
			return {"what": "gold"}
		"assign_miner", "unassign_miner":
			return _mine_order(type, v)
	if Commands.category(type) == Commands.Category.TRADE:
		return _trade_order(type, v)
	if Commands.category(type) == Commands.Category.ARMY:
		return _army_order(type, v)
	return _hero_order(type, v)


func _mine_order(type: String, v: Village) -> Dictionary:
	var mine: Mine = game.world.map_objects.filter(
			func(o: MapObject) -> bool: return o is Mine and o.is_found_by(v))[0]
	if type == "unassign_miner":
		mine.worker = _villager(v, &"miner")
	return {"mine": mine.nid}


func _army_order(type: String, v: Village) -> Dictionary:
	# The towers are free again.
	for unit in v.army.posted() + v.army.walking():
		v.army.unstation(unit)
	match type:
		"recruit_unit":
			return {"kind": "archer"}
		"upgrade_unit":
			return {"unit": v.army.recruit(&"archer").nid}
		"station_unit":
			return {"unit": v.army.recruit(&"archer").nid, "post": _tower(v).nid}
		"withdraw_unit":
			return {"unit": _stationed(v).nid}
		"move_unit":
			return {"unit": _stationed(v).nid, "post": _tower(v).nid}
		"swap_units":
			return {"unit": _stationed(v).nid, "other": _stationed(v).nid}
		"send_unit":
			return {"unit": v.army.recruit(&"archer").nid, "target": 1 - v.id}
	return {}


func _trade_order(type: String, v: Village) -> Dictionary:
	var market := v.market()
	var item := ItemDrops.pool(game)[0]
	match type:
		"emergency_buy":
			return {"good": "food", "bundles": 1}
		"trade":
			return {"building": _stall(v).nid, "good": "food"}
		"market_buy":
			return {"building": market.nid, "good": "food"}
		"market_buy_item":
			market.item_offer.assign([item])
			return {"building": market.nid, "item": String(item)}
		"market_sell":
			return {"building": market.nid, "good": "food", "amount": 5}
		"market_take_back":
			market.put_up("food", 5)
			return {"building": market.nid, "good": "food", "amount": 5}
		"market_sell_item":
			v.armoury.add(item)
			return {"building": market.nid, "item": String(item), "price": 5}
		"market_take_back_item":
			v.armoury.add(item)
			return {"building": market.nid, "sale": market.sell_item(item, 5)}
		"market_buy_sale":
			var seller := game.villages[1 - v.id]
			seller.armoury.add(item)
			return {
				"building": market.nid,
				"seller": seller.market().nid,
				"sale": seller.market().sell_item(item, 5),
			}
		"post_demand":
			return {"good": "food", "amount": 5}
		"send_caravan":
			return {"target": 1 - v.id, "gold": 10}
	return {}


func _hero_order(type: String, v: Village) -> Dictionary:
	var item := ItemDrops.pool(game)[0]
	match type:
		"hero_mode":
			return {"mode": Hero.Mode.REST}
		"hero_level_up":
			v.hero.add_xp(v.hero.level_up_cost())
		"equip":
			v.armoury.add(item)
			return {"item": String(item)}
		"unequip":
			v.armoury.add(item)
			v.hero.equip(item)
			return {"slot": ItemData.find(item).slot}
		"hero_support":
			return {"target": 1 - v.id}
		"attack_camp":
			var camp: MonsterCamp = game.world.map_objects.filter(
					func(o: MapObject) -> bool: return o is MonsterCamp and o.attackable())[0]
			return {"camp": camp.nid}
		"restore_ruin":
			var ruin: RuinedTower = game.world.map_objects.filter(
					func(o: MapObject) -> bool: return o is RuinedTower and o.village == null)[0]
			ruin.claim(v)
			return {"ruin": ruin.nid}
		"set_speed":
			return {"index": 1}
	return {}


## The free tile nearest to `v` for a `kind`.
func _spot_near(v: Village, kind: StringName) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := 16.0
	for y in game.map.size:
		for x in game.map.size:
			var t := Vector2i(x, y)
			var d := Vector2(t).distance_to(Vector2(v.center))
			if d < best_d and v.construction.placement_error(kind, t) == "":
				best_d = d
				best = t
	return best


func _stall(v: Village) -> Stall:
	return v.buildings().filter(func(b: Building) -> bool: return b is Stall)[0]


## The camp `v` started with (not every village has room for a farm).
func _workplace(v: Village) -> Workplace:
	return v.buildings().filter(func(b: Building) -> bool: return b is WorkerCamp)[0]


## A wall tower of `v` with nobody on it and nothing under way.
func _tower(v: Village) -> Tower:
	return v.buildings().filter(func(b: Building) -> bool:
		return b is Tower and not b is TownHall and b.free_for_work() and b.free_slot() >= 0)[0]


## A new archer of `v` on a tower.
func _stationed(v: Village) -> MilitaryUnit:
	var unit := v.army.recruit(&"archer")
	var tower := _tower(v)
	unit.post = tower
	unit.state = MilitaryUnit.State.STATIONED
	tower.set_garrison(unit)
	return unit


## A villager of `v` with that role, a new one if there is none.
func _villager(v: Village, role: StringName) -> Civilian:
	for c in v.population.civilians:
		if c.role == role:
			return c
	_make_home(v)
	return v.population.spawn(role)


## A free home in `v`: someone no order needs leaves if there is none.
func _make_home(v: Village) -> void:
	while v.population.free_homes().is_empty():
		v.population.retire(v.population.civilians.filter(
				func(c: Civilian) -> bool: return c.role in [&"explorer", &"builder", &"gatherer"])[0])


## A device that connects but never introduces itself.
class SilentNet extends NetScript:
	func _on_connected() -> void:
		pass
