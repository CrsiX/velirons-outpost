extends Node
## Two-process LAN co-op test (milestone 5 of docs/multiplayer-design.md).
## Start the host and a client, both headless, on the same machine:
##   godot --headless --path . res://tests/net_bot.tscn -- --role=host
##   godot --headless --path . res://tests/net_bot.tscn -- --role=client
## (tests/run_net_test.sh does both.) Each side prints its checks; exit code 0
## when all pass. The client finds the host by LAN discovery (loopback), joins
## the lobby, gets ready; the host starts; then both check the replicated game.
## With `--custom` the host picks a map file instead (three villages; the
## client gets village 3, village 2 stands empty: docs/map-editor-design.md §8).
## With `--resume` the host resumes a saved co-op game of two villages
## (docs/save-design.md §6): exactly two players, who swap villages; each
## plays its village under their own name in the saved colour.
## Both sides have a single-player difficulty of their own (OWN_DIFFICULTY),
## which the lobby and the game leave as it was.
## `--port=N` (read by Net) gives each run its own ports. Exits 2 on a bad
## option.

const BotBase := preload("res://tests/bot_base.gd")
const LayerRules := preload("res://tests/map_layer_rules.gd")
const HOST_NAME := "Hostwatch"
const CLIENT_NAME := "Clientvale"
const TIMEOUT := 60.0
## The lobby's map settings for this test (a coast map with a camp, a ruin, treasures).
const MAP_TYPE := "coast"
const MAP_SEED := 4240
## The title's single-player difficulty on both sides, and the one the host
## picks in the lobby (or its save has): both differ from a new lobby's Normal.
const OWN_DIFFICULTY := Settings.Difficulty.HARD
const GAME_DIFFICULTY := Settings.Difficulty.EASY
## The title's map type and seed on both sides: neither is what a game here is played on.
const OWN_MAP_TYPE := "desert"
const OWN_MAP_SEED := 99
## Where the Death Priests' orcs stand, from their towers, and the skeletons.
const RAY_FOE := Vector2(1.5, 0.0)
## From the orc.
const RAY_FED := Vector2(0.0, 1.0)
## How far from the barracks' door the orc stands at least that it turns out for.
const SORTIE_WALK := 3.0
## Steps of a ray the client may miss when this machine stalls.
const MISSED_STEPS := 2
## Seconds the host's raider rides before its wolf falls, and goes on as a goblin, for the client to see each.
const RIDER_WAIT := 6.0
## A camp's guard put by the raider, for the client to see that a wild
## monster heads for no village there either (its kind is in no other check).
const WILD_KIND := &"witch"
const WILD_FOE := Vector2(0.0, 1.0)
## How many commands of wrong-typed arguments the client sends at once.
const MALFORMED := 30
const OPTIONS := {
	"--role=host|client": "which side this process plays (needed)",
	"--custom": "the host picks a map file (three villages)",
	"--resume": "the host resumes a saved co-op game",
	"--port=N": "the game's port, discovery on N - 1 (read by Net)",
}

var role := ""
var custom := false
var resume := false
const SAVE_DIR := "user://net_bot_saves"
var failures: Array[String] = []
var checks := 0


func _ready() -> void:
	OS.add_logger(BotBase.ScriptErrorWatch.new(_on_script_error))
	var cli := CliArgs.parse("res://tests/net_bot.tscn -- --role=host|client [options]", OPTIONS)
	role = cli.choice("role", ["host", "client"], "")
	custom = cli.has("custom")
	resume = cli.has("resume")
	var port := cli.int_value("port", Net.GAME_PORT)
	if port < 2 or port > 65535:
		cli.fail("--port must be between 2 and 65535")
	if role == "" and not cli.has("role"):
		cli.fail("--role=host|client is needed")
	if custom and resume:
		cli.fail("--custom and --resume don't go together")
	if cli.stop(get_tree()):
		return
	if not ThrowawayUserDir.use(get_tree()):
		return
	# Survive the switch into the level: another node becomes the "current scene".
	var stand_in := Node.new()
	stand_in.name = "StandIn"
	get_tree().root.add_child.call_deferred(stand_in)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().current_scene = stand_in
	Settings.difficulty = OWN_DIFFICULTY
	Settings.map_type = OWN_MAP_TYPE
	Settings.map_seed = OWN_MAP_SEED
	if role == "host" and resume:
		await _host_resume()
	elif role == "client" and resume:
		await _client_resume()
	elif role == "host" and custom:
		await _host_custom()
	elif role == "host":
		await _host()
	elif role == "client" and custom:
		await _client_custom()
	else:
		await _client()
	await _check_own_choices()
	_finish()


func check(cond: bool, msg: String) -> void:
	checks += 1
	var line := "[%s] %s" % [role, msg]
	print(("  ok   " if cond else "  FAIL ") + line)
	if not cond:
		failures.append(line)


func wait_until(cond: Callable, timeout: float = TIMEOUT) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call():
		await get_tree().process_frame
		if Time.get_ticks_msec() - t0 > timeout * 1000.0:
			return false
	return true


## As in bot_base: a timeout is a failure of its own.
func require_until(cond: Callable, timeout: float = TIMEOUT) -> void:
	var text := BotBase.timeout_text(timeout)
	var done := await wait_until(cond, timeout)
	if not done:
		check(false, text)


func seconds(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _finish() -> void:
	BotBase.end_bot(get_tree(), checks, failures)
	Net.leave()


## In the lobby: its difficulty is `want`, the player's own is untouched.
func _check_lobby_difficulty(want: Settings.Difficulty) -> void:
	check(Net.difficulty == want and Settings.difficulty == OWN_DIFFICULTY,
			"the lobby is on %s, our own difficulty stays %s (%s, %s)" % [
				Settings.NAMES[want], Settings.NAMES[OWN_DIFFICULTY],
				Settings.NAMES[Net.difficulty], Settings.difficulty_name(),
			])


## In the game: it plays, and would be saved, on `want`.
func _check_game_difficulty(want: Settings.Difficulty) -> void:
	var saved := int(SaveGame.header(Net.game, "", false)["difficulty"])
	check(Net.game.difficulty == want and Settings.difficulty == want and saved == want,
			"the game plays and saves on the lobby's %s (%s, %s, %d)" % [
				Settings.NAMES[want], Settings.NAMES[Net.game.difficulty], Settings.difficulty_name(), saved,
			])


## Leaves the session and the game: the player's own difficulty is back, and
## the title's map type and seed were never changed.
func _check_own_choices() -> void:
	Net.leave()
	get_tree().current_scene.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	check(Settings.difficulty == OWN_DIFFICULTY,
			"out of the game our own difficulty is as it was (%s)" % Settings.difficulty_name())
	check(Settings.map_type == OWN_MAP_TYPE and Settings.map_seed == OWN_MAP_SEED,
			"and so are the title's map type and seed (%s, %d)" % [Settings.map_type, Settings.map_seed])


func _client_id() -> int:
	for id in Net.players:
		if id != 1:
			return id
	return -1


# --- host ---------------------------------------------------------------------------------

func _host() -> void:
	check(Net.host(HOST_NAME, 0) == "" and Net.is_host(), "hosting a lobby")
	_check_lobby_difficulty(Settings.Difficulty.NORMAL)
	Net.set_difficulty(GAME_DIFFICULTY)
	_check_lobby_difficulty(GAME_DIFFICULTY)
	check(Net.join_decision(Net.PROTOCOL + 1, "Other") != "" and Net.join_decision(Net.PROTOCOL, HOST_NAME) != "", "the host turns away another version and a taken name")
	var joined := await wait_until(func() -> bool: return _client_id() > 0)
	check(joined, "a client joins the lobby")
	if not joined:
		return
	var cid := _client_id()
	check(Net.players[cid]["name"] == CLIENT_NAME and int(Net.players[cid]["color"]) != 0, "it has its name, and another colour than the host's")
	Net.set_map(MAP_TYPE, MAP_SEED)
	var ready := await wait_until(func() -> bool: return Net.players.has(cid) and Net.players[cid]["ready"])
	check(ready and Net.can_start(), "it gets ready: the host can start")
	check(Net.start_game(), "the host starts the game")
	check(Net.join_decision(Net.PROTOCOL, "Latecomer") == "The game has already started", "no late joining once started")
	# The client drops out while we build the level, and comes back at once.
	var back := await wait_until(func() -> bool: return _client_id() not in [-1, cid])
	check(back and Net.game == null, "the client is back before our level is built")
	if not back:
		return
	cid = _client_id()
	var loaded := await wait_until(func() -> bool: return Net.game != null and Net.players[cid]["loaded"])
	check(loaded, "the client loaded the level")
	if not loaded:
		return
	check(Net.game.replicator.is_tracking(cid), "the host queues news for the client")
	check(await wait_until(func() -> bool: return not Loading.active and not get_tree().paused, 30.0), "everyone has the level: the host's start screen fades in, the game runs")
	var game := Net.game
	_check_game_difficulty(GAME_DIFFICULTY)
	var v0 := game.villages[0]
	var v1 := game.villages[1]
	check(Net._announcement().is_empty(), "while everyone is in, the running game isn't announced")
	check(game.villages.size() == 2 and v0.village_name == HOST_NAME and v1.village_name == CLIENT_NAME and not game.is_client, "two villages, named after the players")
	# (a tile 3 beyond the client's walls, on the far side from the host's village)
	var dir := Vector2(v1.center - v0.center).normalized()
	var behind := v1.center
	while Rect2i(v1.rect).has_point(behind) and game.map.in_bounds(behind):
		behind = v1.center + Vector2i((dir * (Vector2(behind - v1.center).length() + 1.0)).round())
	behind = v1.center + Vector2i((dir * (Vector2(behind - v1.center).length() + 3.0)).round())
	check(game.fog.is_explored_by(0, v1.center) and not game.fog.is_explored_by(0, behind) and game.fog.is_explored_by(1, behind), "each village has its own fog (the other's walls are known, nothing around them) [%s %s %s, behind %s, centers %s %s]" % [game.fog.is_explored_by(0, v1.center), game.fog.is_explored_by(0, behind), game.fog.is_explored_by(1, behind), behind, v0.center, v1.center])
	var their_start := v1.buildings().filter(func(b: Building) -> bool: return not Rect2i(v1.rect).has_point(b.tile) and not (b is StaticPiece))
	check(not their_start.is_empty() and their_start.all(func(b: Building) -> bool: return not game.fog.is_explored_by(0, b.tile)), "the client's starting farm and camp aren't in our fog (%d buildings)" % their_start.size())
	# The world (docs/world-design.md): the lobby's map, objects, unlocks.
	check(game.map.map_type == MAP_TYPE and game.map.seed_value == MAP_SEED and not game.world.map_objects.is_empty(), "the lobby's map type and seed are used (%s, %d, %d objects)" % [game.map.map_type, game.map.seed_value, game.world.map_objects.size()])
	var camp: MonsterCamp = null
	var ruin: RuinedTower = null
	var loot: Treasure = null
	for o in game.world.map_objects:
		if o is MonsterCamp and camp == null:
			camp = o
		elif o is RuinedTower and ruin == null:
			ruin = o
		elif o is Treasure and loot == null and o.guard() == null:
			loot = o
	check(camp != null and camp.alive().size() > 0 and ruin != null and loot != null, "the host runs the objects: a camp with its monsters, a ruin, a treasure")
	game.fog.reveal(Vector2(camp.tile), 2.5, v1.id)  # (the client's village finds the camp)
	game.unlock("summoner", v0, v0.hero)
	ruin.claim(v0)
	loot.mark_looted()
	game.world.remove_tree(_tree_near(game.map, v1.center))  # (as a forester does: the client should see it gone)
	v1.hero.base_max_hp = 5000.0
	v1.hero.hp = 5000.0
	# Two of the client's pieces damaged, and material to mend them, for its
	# repair-all (_client).
	var hurt := v1.buildings().filter(func(b: Building) -> bool: return b is StaticPiece and b.complete and not b.devastated).slice(0, 2)
	for b: Building in hurt:
		b.hp = b.max_hp() * 0.5
	v1.economy.add("materials", 200)
	check(hurt.size() == 2 and hurt.all(func(b: Building) -> bool: return b.can_repair()), "two of the client's pieces are damaged")
	var heard: Array[String] = []
	Sfx.played.connect(func(sn: String) -> void: heard.append(sn))
	var ordered := await wait_until(func() -> bool: return v1.hero.camp_target == camp, 60.0)
	check(ordered, "the client's order: its hero sets off to attack the camp")
	var recruited := await wait_until(func() -> bool: return v1.army.units.size() >= 1)
	check(recruited and v1.army.units[0].original_owner == v1 and v0.army.units.is_empty(), "the client's command recruits an archer in its own village")
	check(not heard.has("recruit"), "we don't hear the client's recruit (docs/multiplayer-design.md §6, Sounds) %s" % str(heard))
	var caravan := await wait_until(func() -> bool: return v0.events.entries.any(func(e: Dictionary) -> bool: return str(e["text"]).begins_with("Caravan from %s arrived" % CLIENT_NAME)), 120.0)
	check(caravan, "the client's caravan arrives at the host's village")
	check(game.speed_index == 0, "the client couldn't change the speed")
	_check_refusals_logged(game, cid)
	await _host_rays(game, false)
	await _host_rays(game, true)
	await _host_rider(game)
	await _host_sent_unit(game)
	# Pause for a moment: the client should notice.
	game.command("set_speed", {"index": 3})
	# The HUD turns grey in its own frame, which may come after ours.
	await require_until(func() -> bool: return game.hud.pause_veil.gray.visible, 2.0)
	check(game.hud.pause_veil.gray.visible and game.hud.pause_veil.gray.offset_top >= game.hud.top_bar.get_global_rect().end.y - 0.5, "paused: our game turns grey, except the top bar")
	await seconds(3.0)
	game.command("set_speed", {"index": 0})
	var left := await wait_until(func() -> bool: return not Net.players.has(cid) or not Net.players[cid]["online"])
	check(left and v0.events.entries.any(func(e: Dictionary) -> bool: return e["text"] == "%s left the game" % CLIENT_NAME), "when the client leaves, its village stays and everyone is told")
	# Now it is announced again, as running, for the missing player to rejoin
	# (we hear ourselves through 127.0.0.1; docs/multiplayer-design.md §8.2).
	check(Net.discovery.start_listening() == "", "the host listens for games too")
	var ours := {}
	var heard_run := await wait_until(func() -> bool:
		for g in Net.discovery.games():
			if g["name"] == HOST_NAME and g["running"]:
				ours.merge(g)
				return true
		return false, 10.0)
	check(heard_run and ours["missing"] == [CLIENT_NAME] and ours["wave"] == game.waves.wave and ours["players"] == 1, "with a player missing the running game announces itself: running, wave %d, missing %s" % [int(ours.get("wave", -1)), str(ours.get("missing", []))])
	Net.discovery.stop_listening()
	check(not game.replicator.is_tracking(cid), "nothing is queued for the client that left while the game runs on")


## Two Death Priests (docs/acolyte-design.md §8), one in each village, both in
## the client's sight, each with an orc to burn and a skeleton to feed: on
## towers, or (`out`) from barracks on a sortie. The client checks what it
## shows of them (_client_rays).
func _host_rays(game: Game, out: bool) -> void:
	game.waves.hold = true
	# The client's village sees the host's posts; researched, so that the client knows.
	var research := game.villages[1].research
	if not research.done.has(&"shared_vision"):
		research.done.append(&"shared_vision")
		research.reapply()
	game.unlocks["acolyte"] = true
	var priests: Array[MilitaryUnit] = []
	var foes: Array[Enemy] = []
	for v in game.villages:
		var post: MilitaryPost = _barracks_for(game, v) if out else _tower_of(game, v)
		check(post != null, "a post for village %d's Death Priest" % v.id)
		if post == null:
			return
		v.economy.add("gold", 2000)
		var u := v.army.recruit("acolyte")
		u.level = Config.BRANCH_MIN_LEVEL - 1
		v.army.upgrade(u, "death_priest")
		u.state = MilitaryUnit.State.STATIONED
		u.post = post
		var at: Vector2 = post.act_center() + RAY_FOE
		if out:
			at = _foe_spot(game, post as BenchPost)
			check(at.is_finite(), "a spot for its orc that he can walk to")
		for e: Enemy in [_still(game, v, "orc", at), _still(game, v, "skeleton", at + RAY_FED)]:
			foes.append(e)
		post.set_slot(0, u)
		priests.append(u)
	var d := MilitaryData.find(&"death_priest") as DeathPriestData
	var top := await wait_until(func() -> bool: return priests.all(func(u: MilitaryUnit) -> bool:
		var st := u.behavior.net_state()
		return u.out == out and st.size() == 3 and st[1] == 1.0), d.steps * d.step_time + 100.0)
	check(top, "two Death Priests, one in each village, burn at their top step %s" % ("out on a sortie" if out else "on their towers"))
	await seconds(3.0)
	for e in foes:
		if is_instance_valid(e) and not e.dead:
			e.take_damage(1e9, null, Damage.Category.PURE)
	await seconds(3.0)
	# A timer ends after the frame's work: the HUD would lag one behind.
	await get_tree().process_frame


## A goblin raider by the client's tower, its wolf slain after a while: the
## goblin gets a new number, which the client must take over (_client_rider).
## Beside it a camp's guard, standing still: a wild monster, with no village
## (killed with the rider).
func _host_rider(game: Game) -> void:
	var v := game.villages[1]
	var tower := _tower_of(game, v)
	var rider := _still(game, v, "goblin_raider", tower.act_center() + RAY_FOE)
	var camps := game.world.map_objects.filter(func(o: MapObject) -> bool: return o is MonsterCamp)
	var wild := (camps[0] as MonsterCamp).add_guard(WILD_KIND, 1000.0)
	wild.set_process(false)
	wild.set_grid_pos(rider.grid_pos + WILD_FOE)
	check(wild.target_village == null, "a camp's guard heads for no village")
	await seconds(RIDER_WAIT)
	var before := rider.uid
	rider.dismount(null, true)
	check(rider.kind == &"goblin" and rider.uid != before, "the raider's wolf is slain: a goblin with a new number")
	await seconds(RIDER_WAIT)
	rider.take_damage(1e9, null, Damage.Category.PURE)
	if is_instance_valid(wild) and not wild.dead:
		wild.take_damage(1e9, null, Damage.Category.PURE)  # (so the client's hero isn't drawn to it)
	await seconds(1.0)


## The archer the client sends us (_client_sent_unit) joins our army, gains a
## level and goes on our tower, in the client's sight.
func _host_sent_unit(game: Game) -> void:
	var ours := game.villages[0]
	var theirs := game.villages[1]
	var sent: Array[MilitaryUnit] = []
	var left := await wait_until(func() -> bool:
		sent.assign(theirs.army.units.filter(func(u: MilitaryUnit) -> bool: return u.travel_to == ours))
		return not sent.is_empty(), 60.0)
	check(left, "the client's archer sets off to our village")
	if not left:
		return
	var archer := sent[0]
	# The long way is spared: it is at our centre at once.
	var body := archer.walker as Soldier
	body.set_grid_pos(Vector2(ours.center))
	body.walk_to(ours.center)
	var joined := await wait_until(func() -> bool: return archer.village == ours, 30.0)
	check(joined, "it joins our army")
	if not joined:
		return
	var tower := _tower_of(game, ours)
	ours.economy.add("gold", 500)
	check(ours.army.upgrade(archer) and ours.army.station(archer, tower), "it gains a level and is sent to our tower")
	check(await wait_until(func() -> bool: return tower.garrison == archer, 60.0), "it takes up its post there")
	await seconds(3.0)


func _tower_of(game: Game, v: Village) -> Tower:
	var tower: Tower = game.world.towers().filter(func(t: Tower) -> bool: return t.village == v and t.can_garrison())[0]
	if tower.garrison != null:
		v.army.unstation(tower.garrison)
	return tower


func _barracks_for(game: Game, v: Village) -> MilitaryPost:
	# One builds only on explored land.
	game.fog.reveal(Vector2(v.center), 18.0, v.id)
	v.economy.add("gold", 500)
	v.economy.add("materials", 500)
	for r in range(5, 16):
		for k in range(-r, r + 1):
			for t: Vector2i in [v.center + Vector2i(r, k), v.center + Vector2i(-r, k), v.center + Vector2i(k, r), v.center + Vector2i(k, -r)]:
				if v.construction.placement_error("barracks", t) == "":
					var b := v.construction.place("barracks", t)
					v.construction.complete(b)
					return b as MilitaryPost
	return null


## A tile the units of `post` can walk to, near enough that they turn out for
## it, too far to burn it from their door (INF: none).
func _foe_spot(game: Game, post: BenchPost) -> Vector2:
	var c := post.act_center()
	var r := floori(post.activation_range())
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var t := Vector2i(c.round()) + Vector2i(dx, dy)
			var away := Vector2(t).distance_to(c)
			if away > post.activation_range() - 0.2 or Vector2(t).distance_to(Vector2(post.work_tile())) < SORTIE_WALK or not game.world.pathing.is_walkable(t):
				continue
			var path := game.world.pathing.find_path(post.work_tile(), t)
			if not path.is_empty() and path.size() <= 10:
				return Vector2(t)
	return Vector2.INF


## An enemy with plenty of HP that does nothing.
func _still(game: Game, v: Village, kind: String, at: Vector2) -> Enemy:
	game.waves._spawn({"kind": kind, "spawn": game.map.land_spawns()[0], "hp_scale": 1000.0, "village": v})
	var e: Enemy = get_tree().get_nodes_in_group(Groups.ENEMIES).back()
	e.set_process(false)
	e.set_grid_pos(at)
	return e


## The map file the custom session plays: three villages on a 100x100 map.
static func custom_map() -> MapData:
	var g := MapGenerator.generate(77, 3, "temperate", 100)
	g.meta = {"name": "Net bot map", "origin": {"generator_seed": 77, "edited": false, "game_version": ""}}
	return MapJson.read(MapJson.write(g))["map"]


func _host_custom() -> void:
	check(Net.host(HOST_NAME, 0) == "" and Net.is_host(), "custom: hosting a lobby")
	var m := custom_map()
	Net.set_custom_map(m)
	check(Net.custom_map == m and Net.max_players() == 3 and int(Net.players[1]["slot"]) == 0, "a map file with three villages: at most 3 players, the host on village 1")
	var joined := await wait_until(func() -> bool: return _client_id() > 0)
	check(joined, "a client joins")
	if not joined:
		return
	var cid := _client_id()
	check(int(Net.players[cid]["slot"]) == 1, "the client gets the first free village (2)")
	Net.set_slot(cid, 2)
	check(int(Net.players[cid]["slot"]) == 2, "the host gives it village 3")
	Net.set_slot(cid, 0)
	check(int(Net.players[cid]["slot"]) == 0 and int(Net.players[1]["slot"]) == 2, "taking the host's village swaps the two")
	Net.set_slot(1, 0)
	check(int(Net.players[1]["slot"]) == 0 and int(Net.players[cid]["slot"]) == 2, "and back")
	var ready := await wait_until(func() -> bool: return Net.players.has(cid) and Net.players[cid]["ready"])
	check(ready and Net.can_start() and Net.start_game(), "it gets ready; the host starts")
	var loaded := await wait_until(func() -> bool: return Net.game != null and Net.players[cid]["loaded"])
	check(loaded, "the client loaded the level")
	if not loaded:
		return
	var game := Net.game
	check(game.villages.size() == 2 and game.villages[0].center == m.villages[0]["center"] and game.villages[1].center == m.villages[2]["center"], "two villages, on the map's villages 1 and 3")
	check(game.map.played == 2 and game.map.villages[2]["center"] == m.villages[1]["center"], "village 2 is nobody's")
	var ruins := game.world.buildings.filter(func(b: Building) -> bool: return b.abandoned)
	var pieces := _pieces()
	check(ruins.size() == pieces and ruins.all(func(b: Building) -> bool: return b.village == null), "it stands as ruins (%d of %d pieces)" % [ruins.size(), pieces])
	await seconds(4.0)


## Pieces of a village (Config.VILLAGE_LAYOUT): walls, gates, towers, huts
## and the town hall (one piece on its four "X" tiles).
static func _pieces() -> int:
	var n := 0
	for row in Config.VILLAGE_LAYOUT:
		for ch in row:
			if Config.VILLAGE_LAYOUT_KINDS.has(ch):
				n += 1
	return n - 3


func _client_custom() -> void:
	check(Net.discovery.start_listening() == "", "custom: listening")
	var found := await wait_until(func() -> bool: return Net.discovery.games().any(func(g: Dictionary) -> bool: return g["name"] == HOST_NAME), 30.0)
	check(found, "the host's game shows up")
	if not found:
		return
	var g: Dictionary = Net.discovery.games().filter(func(x: Dictionary) -> bool: return x["name"] == HOST_NAME)[0]
	check(g["max"] == 3, "it says 3 players at most (the map's villages)")
	check(Net.join("%s:%d" % [g["address"], g["port"]], CLIENT_NAME, 0) == "", "joining it")
	var got_map := await wait_until(func() -> bool: return Net.custom_map != null and Net.players.size() == 2)
	check(got_map and MapJson.map_name(Net.custom_map) == "Net bot map" and Net.custom_map.villages.size() == 3, "the lobby shows us the host's map file (its name, three villages)")
	var me := Net.my_id()
	var mine_slot := await wait_until(func() -> bool: return int(Net.players[me].get("slot", -1)) == 2, 20.0)
	check(mine_slot, "and that we play its village 3")
	Net.set_ready(true)
	var started := await wait_until(func() -> bool: return Net.game != null and Net.game.is_client)
	check(started, "the host starts")
	if not started:
		return
	var game := Net.game
	var mine := game.player_village
	var want := custom_map()
	await require_until(func() -> bool: return mine.buildings().size() >= 26 and mine.buildings().any(func(b: Building) -> bool: return b is WorkerCamp))
	check(mine.id == 1 and mine.center == want.villages[2]["center"], "we play village 3 of the map")
	check(game.map.played == 2 and game.map.is_abandoned(2) and game.map.meta.get("name") == "Net bot map", "we got the host's map, village 2 abandoned")
	var ruins := await wait_until(func() -> bool: return game.world.buildings.filter(func(b: Building) -> bool: return b.abandoned).size() == _pieces(), 30.0)
	check(ruins, "its ruins reach us, nobody's")
	var huts := game.world.buildings.filter(func(b: Building) -> bool: return b.abandoned and b is Hut)
	check(huts.size() == 9 and huts.all(func(h: Hut) -> bool: return h.village == null and not h.is_intact()), "every hut of it a ruin")
	check(game.building_info(huts[0])["actions"].is_empty(), "and no actions on them")


# --- resuming a saved co-op game ---------------------------------------------------------------

## A game of two villages made here (no network) and saved: village 1 has an
## extra watchtower, village 2 a farm more. Returns the save's path.
func _make_save() -> String:
	SaveGame.dir_override = SAVE_DIR
	Settings.difficulty = GAME_DIFFICULTY
	var game: Game = load("res://scenes/main.tscn").instantiate()
	game.map_seed = 5
	game.test_villages = 2
	get_tree().root.add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	for v in game.villages:
		v.economy.add("materials", 500)
		var kind := "watchtower" if v.id == 0 else "farm"
		for r in range(4, 12):
			var t := v.center + Vector2i(r, r % 3)
			if v.construction.placement_error(kind, t) == "":
				v.construction.complete(v.construction.place(kind, t))
				break
	var h := SaveGame.header(game, "Net bot co-op", false)
	var path := SaveGame.path_for("Net bot co-op")
	var err := SaveGame.write(path, h, SaveGame.capture(game))
	check(err == "" and h["coop"], "a co-op game of two villages is saved (%s)" % err)
	game.queue_free()
	await get_tree().process_frame
	Settings.difficulty = OWN_DIFFICULTY
	return path


func _host_resume() -> void:
	var path := await _make_save()
	var saved: Array = SaveGame.read(path, false)["header"]["villages"]
	check(Net.host(HOST_NAME, 0) == "" and Net.is_host(), "resume: hosting a lobby")
	check(Net.set_resume(path) == "" and Net.resume_villages() == 2 and Net.max_players() == 2, "the host picks the save: two villages, two players at most")
	_check_lobby_difficulty(GAME_DIFFICULTY)
	check(not Net.can_start(), "alone it can't start: the save needs two players")
	var joined := await wait_until(func() -> bool: return _client_id() > 0)
	check(joined, "a client joins")
	if not joined:
		return
	var cid := _client_id()
	check(int(Net.players[1]["slot"]) == 0 and int(Net.players[cid]["slot"]) == 1, "the players get the saved villages in join order")
	check(Net.join_decision(Net.PROTOCOL, "Thirdhold") == "The game is full", "a third player is turned away")
	Net.set_slot(cid, 0)
	check(int(Net.players[cid]["slot"]) == 0 and int(Net.players[1]["slot"]) == 1, "the host gives the client village 1: they swap")
	var ready := await wait_until(func() -> bool: return Net.players.has(cid) and Net.players[cid]["ready"])
	check(ready and Net.can_start() and Net.start_game(), "it gets ready; the host starts")
	var loaded := await wait_until(func() -> bool: return Net.game != null and Net.players[cid]["loaded"])
	check(loaded, "the client loaded the level")
	if not loaded:
		return
	var game := Net.game
	_check_game_difficulty(GAME_DIFFICULTY)
	var mine := game.player_village
	check(game.loaded and mine.id == 1 and game.host_village() == mine and game.is_host_player(), "the host plays saved village 2 and runs the game")
	check(mine.village_name == HOST_NAME and game.villages[0].village_name == CLIENT_NAME, "each village takes its new player's name")
	check(mine.color == Color(str(saved[1]["color"])) and game.villages[0].color == Color(str(saved[0]["color"])), "and keeps its saved colour")
	check(mine.buildings().any(func(b: Building) -> bool: return b is Farm and b.complete) and game.villages[0].buildings().filter(func(b: Building) -> bool: return b.kind == "watchtower").size() == 1,
		"the saved buildings stand in their villages")
	var lines: Array = mine.events.entries.map(func(e: Dictionary) -> String: return str(e["text"]))
	check(lines.has("Village %s is now played as %s" % [saved[1]["name"], HOST_NAME]), "the log says who plays which village now")
	check(game.camera.position.distance_to(Iso.tile_to_world(mine.center)) < 1.0, "the host's view starts on its village")
	await seconds(4.0)
	SaveGame.delete(path)
	SaveGame.dir_override = ""


func _client_resume() -> void:
	check(Net.discovery.start_listening() == "", "resume: listening")
	var found := await wait_until(func() -> bool: return Net.discovery.games().any(func(g: Dictionary) -> bool: return g["name"] == HOST_NAME and g["max"] == 2), 60.0)
	check(found, "the host's game shows up, for two players")
	if not found:
		return
	var g: Dictionary = Net.discovery.games().filter(func(x: Dictionary) -> bool: return x["name"] == HOST_NAME)[0]
	check(Net.join("%s:%d" % [g["address"], g["port"]], CLIENT_NAME, 0) == "", "joining it")
	var got := await wait_until(func() -> bool: return not Net.resume.is_empty() and Net.resume_map != null and Net.players.size() == 2)
	check(got and Net.resume_villages() == 2 and str(Net.resume.get("name", "")) == "Net bot co-op", "the lobby shows us the saved game")
	var seen := Net.resume_seen
	check(seen.size() == Net.resume_map.size * Net.resume_map.size and seen.count(1) > 0 and seen.count(0) > 0, "its preview's map only shows explored land (%d of %d tiles)" % [seen.count(1), seen.size()])
	var saved: Array = Net.resume.get("villages", [])
	var me := Net.my_id()
	var mine_slot := await wait_until(func() -> bool: return int(Net.players[me].get("slot", -1)) == 0, 20.0)
	check(mine_slot, "the host gives us the save's village 1")
	_check_lobby_difficulty(GAME_DIFFICULTY)
	Net.set_ready(true)
	var started := await wait_until(func() -> bool: return Net.game != null and Net.game.is_client)
	check(started, "the host starts")
	if not started:
		return
	var game := Net.game
	_check_game_difficulty(GAME_DIFFICULTY)
	var mine := game.player_village
	check(mine.id == 0 and mine.village_name == CLIENT_NAME and mine.color == Color(str(saved[0]["color"])), "we play village 1 under our name, in its saved colour")
	var tower := await wait_until(func() -> bool: return mine.buildings().filter(func(b: Building) -> bool: return b.kind == "watchtower").size() == 1, 30.0)
	check(tower, "with its saved watchtower")
	var lines: Array = mine.events.entries.map(func(e: Dictionary) -> String: return str(e["text"]))
	check(lines.has("Village %s is now played as %s" % [saved[0]["name"], CLIENT_NAME]), "the log says who plays which village now")
	check(game.camera.position.distance_to(Iso.tile_to_world(mine.center)) < 1.0, "our view starts on our village")


## The tree nearest `c` on `map` (the same tile on host and client: the
## host's map at the start, the client's generated again).
func _tree_near(map: MapData, c: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for t in map.all_tiles():
		var d := Vector2(t).distance_squared_to(Vector2(c)) + map.index(t) * 1e-6
		if map.has_tree(t) and d < best_d:
			best_d = d
			best = t
	return best


## `map`'s layers (tests/map_layer_rules.gd), tile `t` blanked in those a
## felled tree changes: its plant's and the ground's variant (made again for
## the tile while the game still rewrites it from the old fields).
func _layers_but(map: MapData, t: Vector2i) -> Array[PackedByteArray]:
	var out: Array[PackedByteArray] = []
	var layers := LayerRules.layers_of(map)
	for i in layers.size():
		var kept := layers[i].duplicate()
		if LayerRules.LAYER_NAMES[i] in ["plants", "plant_stages", "plant_variants", "ground_variants"]:
			kept[map.index(t)] = 0
		out.append(kept)
	return out


## Both Death Priests' rays, ours and the host's, look here as they do on the
## host: the same target and whom they feed, every step's strength, one by one.
## `out`: those of soldiers on a sortie, else those of towers.
func _client_rays(game: Game, out: bool) -> void:
	var d := MilitaryData.find(&"death_priest") as DeathPriestData
	var where := "on a sortie" if out else "on a tower"
	# All by village id: the strengths seen, in order; [strength at the first
	# feeding, whom it feeds]; was it drawn from its priest to its orc in reach.
	var strengths := {}
	var fed := {}
	var shown := {}
	var panel := []  # the steps our own priest's panel named
	await require_until(func() -> bool:
		for post in _ray_posts(game, out):
			var ray := game.replicator.death_ray_of(post.nid)
			var unit: MilitaryUnit = (post as Soldier).unit if out else (post as Tower).garrison
			if ray == null or unit == null:
				continue
			var vid := unit.village.id
			var seen: Array = strengths.get_or_add(vid, [])
			if seen.is_empty() or seen.back() != ray.strength:
				seen.append(ray.strength)
			if vid == 1:
				for line in unit.behavior.info_lines(unit):
					if line.begins_with("On ") and not panel.has(line):
						panel.append(line)
			var foe := ray.target()
			# A soldier's body glides after the host's.
			var reach: float = d.field_range + 0.3 if out else RAY_FOE.length() + 0.05
			if ray.visible and foe != null and foe.kind == &"orc" and foe.grid_pos.distance_to(post.act_center()) <= reach:
				shown[vid] = true
			if not ray.fed_nids().is_empty() and not fed.has(vid):
				fed[vid] = [ray.strength, (game.entity(ray.fed_nids()[0]) as Enemy).kind]
		return strengths.size() == 2 and strengths.values().all(func(s: Array) -> bool: return s.back() == 1.0) and fed.size() == 2, 240.0 if not out else 150.0)
	var want: Array = range(d.steps + 1).map(func(i: int) -> float: return snappedf(float(i) / d.steps, 0.01))
	for vid in 2:
		var whose := "%s priest's ray %s" % ["our" if vid == 1 else "the host's", where]
		check(shown.has(vid), "%s is drawn here, from him to his orc" % whose)
		check(_climbs(strengths.get(vid, []), want), "%s: the strength of its steps reaches us, in order %s" % [whose, str(strengths.get(vid))])
		check(fed.has(vid) and is_equal_approx(fed[vid][0], float(d.tithe_from()) / d.steps) and fed[vid][1] == &"skeleton", "%s: feeding the skeleton starts at the same step %s" % [whose, str(fed.get(vid))])
	check(panel.size() >= d.steps + 1 - MISSED_STEPS and "step %d of %d" % [d.steps, d.steps] in panel.back(), "our own priest's panel counts the steps along (%d lines, the last: %s)" % [panel.size(), str(panel.back()) if not panel.is_empty() else "-"])
	var ended := await wait_until(func() -> bool: return _ray_posts(game, out).is_empty(), 30.0)
	check(ended, "both rays %s end here when their orcs die" % where)


## The host's raider (_host_rider) is seen mounted, then as a goblin: with
## the host's new number, not the raider's.
## Dropping a reserve unit beside every post, or on a building that is no
## post, is refused on the client itself, nothing goes to the host and
## nothing is selected (it used to end in a null or a wrong-type argument).
func _client_bad_drops(game: Game, mine: Village) -> void:
	var archer: MilitaryUnit = mine.army.units[0]
	var empty := Vector2.INF
	var other := Vector2.INF
	for dy in range(-12, 13):
		for dx in range(-12, 13):
			var w := Iso.tile_to_world(mine.center + Vector2i(dx, dy))
			var b := game.world.pick_post(w)
			if b == null and empty == Vector2.INF:
				empty = w
			elif b != null and not b is MilitaryPost and other == Vector2.INF:
				other = w
	check(empty != Vector2.INF and other != Vector2.INF, "found empty ground and a building that is no post near our village")
	var refused := []
	var on_refused := func(t: String, e: String) -> void: refused.append([t, e])
	Net.command_refused.connect(on_refused)
	game.deselect()
	for w: Vector2 in [empty, other]:
		if w == Vector2.INF:
			continue
		var went := game.drop_unit(archer, game.camera.world_to_screen(w))
		check(not went and game.selected == null, "a drop at %s that the host would refuse is refused here, nothing selected" % Iso.to_tile(w))
	await seconds(1.0)
	check(refused.is_empty() and archer.state == MilitaryUnit.State.RESERVE, "nothing went to the host: no refusal comes back %s, the archer stays in the reserve" % str(refused))
	Net.command_refused.disconnect(on_refused)


## Dropping a reserve unit on a post it can go to: the drop is taken at once,
## but the post is selected and the toast shown only when the host's answer
## comes, and by then the unit is on its way here too.
func _client_good_drop(game: Game, mine: Village) -> void:
	var archer: MilitaryUnit = mine.army.units[0]
	var at := Vector2.INF
	var post: MilitaryPost = null
	for dy in range(-12, 13):
		for dx in range(-12, 13):
			var w := Iso.tile_to_world(mine.center + Vector2i(dx, dy))
			var p := game.post_for(archer, game.world.pick_post(w)) as MilitaryPost
			if p != null and at == Vector2.INF and game.army.station_error(archer, p) == "":
				at = w
				post = p
	check(post != null, "found a post near our village the archer can go to")
	if post == null:
		return
	game.deselect()
	var went := game.drop_unit(archer, game.camera.world_to_screen(at))
	check(went and game.selected == null, "a good drop is taken at once; nothing is selected before the host answers")
	var shown: Building = (post as HallBench).hall if post is HallBench else post
	var picked := await wait_until(func() -> bool: return game.selected == shown, 10.0)
	check(picked and archer.state != MilitaryUnit.State.RESERVE, "the answer selects the post, and the archer has left the reserve by then")


func _client_rider() -> void:
	var seen: Array[Enemy] = []
	var found := await wait_until(func() -> bool:
		for e: Enemy in get_tree().get_nodes_in_group(Groups.ENEMIES):
			if e.kind == &"goblin_raider" and e.is_mounted():
				seen.append(e)
				return true
		return false, 150.0)
	check(found, "the host's raider on its wolf is seen here")
	if not found:
		return
	var rider := seen[0]
	var number := rider.uid
	var id := rider.nid
	# The camp's guard beside it (_host_rider) is wild here too, not the first village's.
	var at := rider.grid_pos + WILD_FOE
	var aims: Array = []
	var wild := await wait_until(func() -> bool:
		for e: Enemy in get_tree().get_nodes_in_group(Groups.ENEMIES):
			if e.kind == WILD_KIND and e.grid_pos.distance_to(at) < 1.0:
				aims.append(e.target_village.id if e.target_village != null else -1)
				return true
		return false, 10.0)
	check(wild and aims[0] == -1, "a camp's guard heads for no village here either (village %s)" % str(aims))
	# The client frees it when it dies: the lambdas ask a weak reference, not a captured node.
	var ref: WeakRef = weakref(rider)
	var foot := await wait_until(func() -> bool:
		var r := ref.get_ref() as Enemy
		return r != null and r.kind == &"goblin" and not r.is_mounted(), 60.0)
	check(foot, "its wolf slain, it is a goblin on foot here too")
	var renumbered := await wait_until(func() -> bool:
		var r := ref.get_ref() as Enemy
		return r != null and r.uid != number, 5.0)
	var now := ref.get_ref() as Enemy
	check(foot and renumbered and now != null and now.nid == id and now.label() == "goblin %d" % now.uid, "the goblin has the host's new number, not the raider's %d (%s)" % [number, now.label() if now != null else "gone"])
	await require_until(func() -> bool:
		var r := ref.get_ref() as Enemy
		return r == null or r.dead, 30.0)


## Commands with arguments of the wrong type, as a broken client may send them:
## the host answers each like any refusal. Paused before, so that the first is
## written down in the host's log, and before the last, which then tells how
## many were left out (_check_refusals_logged).
func _client_malformed(game: Game) -> void:
	var answers: Array[Dictionary] = []
	var done := func(r: Dictionary) -> void: answers.append(r)
	await seconds(Config.GAME_LOG_REFUSED_PAUSE + 0.5)
	for i in MALFORMED:
		game.command("place_building", {"kind": "farm", "tile": "here"}, done)
	await seconds(Config.GAME_LOG_REFUSED_PAUSE + 0.5)
	game.command("upgrade_unit", {"unit": [1]}, done)
	await require_until(func() -> bool: return answers.size() > MALFORMED, 10.0)
	check(
			answers.size() == MALFORMED + 1
			and answers.all(func(r: Dictionary) -> bool: return not r["ok"] and str(r["error"]) != ""),
			"arguments of the wrong type are refused, each with an answer (%d)" % answers.size())


## The host's log file names the client whose malformed commands it refused
## (_client_malformed), in few lines however many there were.
func _check_refusals_logged(game: Game, cid: int) -> void:
	var lines := Array(FileAccess.get_file_as_string(game.game_log.path).split("\n")).filter(
			func(l: String) -> bool: return "from peer %d" % cid in l and "Can't read" in l)
	check(
			lines.any(func(l: String) -> bool: return "place_building" in l)
			and lines.any(func(l: String) -> bool: return "upgrade_unit" in l and "left out" in l),
			"the log names the client whose malformed commands were refused %s" % str(lines))
	check(lines.size() < MALFORMED / 2, "a flood of them leaves only a few lines (%d)" % lines.size())


## An archer sent to the host's village is no unit of ours once it arrives: its
## id names nothing here, and on the host's tower stands a stand-in, up to date.
func _client_sent_unit(game: Game, mine: Village) -> void:
	var answer := {}
	game.command("recruit_unit", {"kind": "archer"}, func(r: Dictionary) -> void: answer.merge(r))
	await require_until(func() -> bool: return not answer.is_empty(), 10.0)
	var id := int(answer.get("id", 0))
	var archer := game.entity(id) as MilitaryUnit
	check(archer != null and mine.army.units.has(archer), "a second archer is recruited")
	game.command("send_unit", {"unit": id, "target": 0})
	var gone := await wait_until(func() -> bool: return not mine.army.units.has(archer), 90.0)
	check(gone and game.entity(id) == null, "sent to the host's village, it left our army and its id names nothing")
	var stands := func(u: MilitaryUnit) -> bool:
		return u != null and u != archer and u.kind == &"archer" and u.level == 1 and u.village == game.villages[0]
	var shown := await wait_until(func() -> bool:
		return game.world.towers().any(func(t: Tower) -> bool: return stands.call(t.garrison)), 90.0)
	check(shown, "on the host's tower it is shown as the host's, with the level it gained there")


## Did the strengths `seen` climb from the first of `want` to its last, none but
## those, in order? A slow machine may miss a few between two snapshots.
func _climbs(seen: Array, want: Array) -> bool:
	if seen.is_empty() or seen[0] != want[0] or seen.back() != want.back() or seen.size() < want.size() - MISSED_STEPS:
		return false
	var at := -1
	for x: float in seen:
		var i := want.find(x)
		if i <= at:
			return false
		at = i
	return true


## The towers, or the soldiers out on a sortie, that show a ray here.
func _ray_posts(game: Game, out: bool) -> Array:
	var all: Array = get_tree().get_nodes_in_group(Groups.REPLICATED).filter(func(n: Node) -> bool: return n is Soldier) if out else game.world.towers()
	return all.filter(func(n: Node2D) -> bool:
		var nid: int = n.get("nid")
		return game.replicator.death_ray_of(nid) != null and not n.is_queued_for_deletion())


# --- client --------------------------------------------------------------------------------

func _client() -> void:
	var err := Net.discovery.start_listening()
	check(err == "", "listening for games on the network %s" % err)
	var found := await wait_until(func() -> bool: return Net.discovery.games().any(func(g: Dictionary) -> bool: return g["name"] == HOST_NAME), 30.0)
	check(found, "the host's game shows up by LAN discovery")
	if not found:
		return
	var g: Dictionary = Net.discovery.games().filter(func(x: Dictionary) -> bool: return x["name"] == HOST_NAME)[0]
	check(g["players"] == 1 and g["max"] == Config.MAX_PLAYERS and g["proto"] == Net.PROTOCOL, "with its player count and version")
	var messages: Array[String] = []
	Net.lobby_message.connect(func(t: String) -> void: messages.append(t))
	check(Net.join("%s:%d" % [g["address"], g["port"]], CLIENT_NAME, 0) == "", "joining it")
	var in_lobby := await wait_until(func() -> bool: return Net.players.size() == 2)
	check(in_lobby, "in the lobby with the host")
	if not in_lobby:
		return
	var me := Net.my_id()
	check(int(Net.players[me]["color"]) != 0 and messages.any(func(t: String) -> bool: return "colour" in t), "the host's colour was taken: we got another one, and were told")
	Net.set_identity(HOST_NAME, 3)
	var told := await wait_until(func() -> bool: return messages.any(func(t: String) -> bool: return "taken" in t and "name" in t), 10.0)
	check(told and Net.players[me]["name"] == CLIENT_NAME, "the host's village name can't be taken")
	var lobby_map := await wait_until(func() -> bool: return Net.map_type == MAP_TYPE and Net.map_seed == MAP_SEED, 20.0)
	check(lobby_map, "the host's map settings show in our lobby (%s, %d)" % [Net.map_type, Net.map_seed])
	_check_lobby_difficulty(GAME_DIFFICULTY)
	var bar := [0.0]
	var watch := func() -> void: bar[0] = maxf(bar[0], Loading.value() if Loading.active else 0.0)
	get_tree().process_frame.connect(watch)
	Net.set_ready(true)
	check(await wait_until(func() -> bool: return Loading.active), "the host starts: our start screen shows")
	# Out and back in while the host still builds its level.
	Net.leave()
	bar[0] = 0.0
	check(Net.join("%s:%d" % [g["address"], g["port"]], CLIENT_NAME, 0) == "", "dropped out, joining again")
	var held := await wait_until(func() -> bool: return Loading.active)
	check(held and Net.game == null and not Net.in_game, "let back in: the start screen again, until the host has the map")
	var started := await wait_until(func() -> bool: return Net.game != null and Net.game.is_client)
	check(started, "the host has built its level: we get the map and the level")
	if not started:
		return
	check(await wait_until(func() -> bool: return Net.go_received and not Loading.active, 30.0), "the host says go: our start screen fades in too")
	get_tree().process_frame.disconnect(watch)
	check(bar[0] >= 0.5, "our bar showed the host's generator (up to %.2f)" % bar[0])
	var game := Net.game
	_check_game_difficulty(GAME_DIFFICULTY)
	var mine := game.player_village
	# (the village's pieces and the starting camp; the starting farm only where it fits)
	var synced := await wait_until(func() -> bool: return mine.buildings().size() >= 26 and mine.buildings().any(func(b: Building) -> bool: return b is WorkerCamp) and mine.population.count() == Config.START_CIVILIANS.size() and mine.hero.nid > 0)
	check(synced, "our village arrives from the host: %d buildings, %d villagers, the hero" % [mine.buildings().size(), mine.population.count()])
	check(mine.id == 1 and mine.village_name == CLIENT_NAME and game.villages[0].village_name == HOST_NAME, "we play the second village")
	# The world: the host's map exactly, its objects' states, the unlocks.
	var same := MapGenerator.generate(MAP_SEED, 2, MAP_TYPE)
	var felled := _tree_near(same, mine.center)
	# (the host fells it: checked below)
	var same_layers := _layers_but(game.map, felled) == _layers_but(same, felled)
	check(game.map.map_type == MAP_TYPE and same_layers and game.map.objects.size() == same.objects.size() and game.world.map_objects.size() == same.objects.size(), "we get the host's map: %s, seed %d, the same layers and %d objects" % [game.map.map_type, game.map.seed_value, game.world.map_objects.size()])
	var unl := await wait_until(func() -> bool: return game.is_unlocked("summoner"), 30.0)
	check(unl, "an unlock on the host reaches us (the summoner)")
	var states := await wait_until(func() -> bool:
		return game.world.map_objects.any(func(o: MapObject) -> bool: return o is RuinedTower and o.village == game.villages[0]) and game.world.map_objects.any(func(o: MapObject) -> bool: return o is Treasure and o.looted), 30.0)
	check(states, "object states reach us: the host's claimed ruin, a looted treasure")
	var camp: MonsterCamp = null
	for o in game.world.map_objects:
		if o is MonsterCamp:
			camp = o
			break
	var found_camp := await wait_until(func() -> bool: return camp != null and game.fog.is_explored_by(mine.id, camp.tile), 30.0)
	check(found_camp and camp.info()["actions"].any(func(a: Dictionary) -> bool: return a["label"] == "Attack with the hero"), "a camp we found offers Attack with the hero")
	var gone := await wait_until(func() -> bool: return not game.world.is_tree(felled) and not game.world._props.has(felled), 30.0)
	check(gone and game.world.pathing.is_walkable(felled), "a tree the host fells is gone for us too (%s)" % felled)
	game.command("attack_camp", {"camp": camp.nid})
	check(is_equal_approx(mine.economy.amount("gold"), Config.START_GOLD), "with our own starting gold")
	var host_huts := game.villages[0].huts()
	var host_civs := get_tree().get_nodes_in_group(Groups.REPLICATED).filter(func(n) -> bool: return n is Civilian and not (n is Hero) and n.village == game.villages[0])
	check(host_huts.size() == 9 and host_civs.is_empty(), "the host's huts are public, its villagers stay unseen")
	check(game.fog.is_explored_by(1, mine.center) and game.fog.is_explored_by(1, game.villages[0].center) and not game.fog.is_explored_by(1, game.villages[0].center + Vector2i(5, 0)), "our fog: our land, and only the walls of the other village")
	check(game.fog.local == mine.id and game.fog.map.explored == game.fog.explored_of[mine.id] and game.fog.map.explored[game.map.index(mine.center + Vector2i(4, 0))] == 1, "the fog drawn is our village's, our start area included")
	var props: Dictionary = game.world._props
	var wrong := props.keys().filter(func(t: Vector2i) -> bool: return props[t].visible != (game.fog.map.explored[game.map.index(t)] == 1))
	check(wrong.is_empty(), "trees show exactly on our explored tiles (%d wrong of %d)" % [wrong.size(), props.size()])
	var heard: Array[String] = []
	Sfx.played.connect(func(sn: String) -> void: heard.append(sn))
	# The host answers every command; the answer waits for the snapshot that
	# shows its effect (docs/multiplayer-design.md §8.3).
	var recruit_answer := {}
	var marker := game.command("recruit_unit", {"kind": "archer"}, func(r: Dictionary) -> void:
		recruit_answer.merge(r)
		recruit_answer["here"] = mine.army.units.any(func(u: MilitaryUnit) -> bool: return u.nid == int(r.get("id", 0))))
	check(marker.has("sent") and recruit_answer.is_empty() and Net.pending_count() == 1, "a command returns at once and waits for the host's answer")
	var got := await wait_until(func() -> bool: return mine.army.units.size() == 1)
	var answered := await wait_until(func() -> bool: return not recruit_answer.is_empty(), 10.0)
	check(answered and recruit_answer.get("ok", false) and int(recruit_answer.get("id", 0)) > 0 and recruit_answer.get("here", false) and Net.pending_count() == 0, "the answer reaches done with the new archer's id, and the archer is already here then %s" % str(recruit_answer))
	var rang := await wait_until(func() -> bool: return heard.has("recruit"), 10.0)
	check(rang, "the host sends us our own village's sounds: the recruit %s" % str(heard))
	check(got and is_equal_approx(mine.economy.amount("gold"), Config.START_GOLD - MilitaryData.find(&"archer").cost.gold), "a command goes to the host; the new archer and the gold come back")
	await _client_bad_drops(game, mine)
	await _client_good_drop(game, mine)
	var refused := []
	Net.command_refused.connect(func(t: String, e: String) -> void: refused.append([t, e]))
	game.command("set_speed", {"index": 1})
	var no := await wait_until(func() -> bool: return refused.any(func(r: Array) -> bool: return r[0] == "set_speed" and r[1] == "The host sets the speed"), 10.0)
	check(no and game.hud.top_bar.speed_button.disabled, "only the host sets the speed (our speed button is off)")
	var speed_answer := []
	var refusals := refused.size()
	game.command("set_speed", {"index": 2}, func(r: Dictionary) -> void: speed_answer.append(r))
	var speed_told := await wait_until(func() -> bool: return not speed_answer.is_empty(), 10.0)
	await seconds(0.5)
	check(speed_told and not speed_answer[0]["ok"] and speed_answer[0]["error"] == "The host sets the speed" and refused.size() == refusals, "a refusal goes to done, and no second toast comes %s" % str(speed_answer))
	await _client_malformed(game)
	game.command("send_caravan", {"target": 0, "gold": 50})
	var paid := await wait_until(func() -> bool: return mine.economy.amount("gold") <= Config.START_GOLD - MilitaryData.find(&"archer").cost.gold - 50 + 0.5, 10.0)
	check(paid, "sending a caravan to the host's village")
	# Repair-all is one command: its answer counts what was queued.
	var repair_answer := []
	game.command("repair_all", {}, func(r: Dictionary) -> void: repair_answer.append(r))
	var repaired := await wait_until(func() -> bool: return not repair_answer.is_empty(), 10.0)
	var queued := int(repair_answer[0].get("queued", 0)) if repaired else 0
	check(repaired and repair_answer[0]["ok"] and queued >= 2 and int(repair_answer[0].get("left", -1)) == 0, "repair-all's answer counts the repairs the host queued %s" % str(repair_answer))
	game.hud.open_settings()
	check(game.hud.settings.visible and not get_tree().paused and not game.hud.settings.gray.visible and game.hud.settings.title_button.text == "Leave game", "our settings don't pause the game (it keeps running)")
	game.hud.close_settings()
	await _client_rays(game, false)
	await _client_rays(game, true)
	await _client_rider()
	await _client_sent_unit(game, mine)
	var saw_pause := await wait_until(func() -> bool: return game.hud.pause_veil.banner.visible, 150.0)
	check(saw_pause, "when the host pauses, we see it")
	await seconds(1.0)
	var hud: Hud = game.hud
	check(hud.pause_veil.gray.visible and hud.pause_veil.gray.offset_top >= hud.top_bar.get_global_rect().end.y - 0.5 and hud.pause_veil.banner.get_index() > hud.pause_veil.gray.get_index(), "while paused the game is grey below the top bar (top bar and banner stay in colour)")
	# The host is gone: one way out, not two.
	hud.show_session_ended("The host left the game")
	await get_tree().process_frame
	var outs := hud.end_screen.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree())
	check(outs.size() == 1 and outs[0].text == "Main menu" and not hud.pause_veil.gray.visible, "the session-ended dialog has a single Main menu button (%s)" % str(outs.map(func(b: Button) -> String: return b.text)))
	# Leaving forgets the commands still waiting for an answer.
	game.command("hero_mode", {"mode": 0}, func(_r: Dictionary) -> void: pass)
	var waiting := Net.pending_count()
	Net.leave()
	check(waiting == 1 and Net.pending_count() == 0, "leaving the session forgets the commands still waiting for an answer (%d waited)" % waiting)


func _on_script_error() -> void:
	check(false, "a script error ends the bot here")
	_finish()
