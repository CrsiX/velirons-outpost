extends Node
## The balancing bot (docs/balance-bot-design.md): plays whole single-player
## games the way a player would (BalancePlayer) and writes one JSON line per
## game (BalanceRecorder) to a results file: for a map type, seed, difficulty
## and playing style, how many waves did the village survive, and everything
## the statistics know about how.
##
##   godot --headless --fixed-fps 60 --path . res://tools/balance_bot.tscn -- \
##       --map=temperate,coast --seeds=1-5 --difficulty=normal --policy=balanced \
##       --out=balance_runs/runs.jsonl
##
## Options (all `--name=value`; lists with commas, seeds also as a range 1-5,
## `all` for every map type in random (MapTypeData.in_random) / difficulty /
## policy):
##   --map, --seeds, --difficulty, --policy   the cases: their cross product
##   --max-waves, --max-game-seconds, --max-real-seconds, --speed
##                                            override BalanceConfig.BOT
##   --out=<file>      results, appended (default balance_runs/runs.jsonl)
##   --label=<text>    names the variant being tested (kept in every record)
##   --overrides=<text> what was changed in config (kept; tools/balance/variant.py)
##   --rev=<text>      the code revision to record (default: git, if there is one)
##   --shard=i/n       runs only every n-th case from i (to share a sweep)
##   --no-detail       leave the timeline and the per-wave rows out
##   --require-waves=N exit 1 unless every game survived at least N waves (CI's smoke test)
##   --save=<file>     save each game that reached the wave cap to this file (a
##                     .vsave the game can load; one case only; tools/bot_save.sh)
##   --load=<file>     play on from this .vsave instead of a new game (its map, seed
##                     and difficulty are the case; the game autosaves as usual)
##   --logs=<dir>      copy each game's game log (GameLog, every level) to
##                     <dir>/<run id>.log
##   --moves=<dir>     write each game's movement trace (BalanceMoveTrace: every
##                     path a unit is given, stuck units) to <dir>/<run id>.jsonl
## Exits 0 when every case ran (survived waves are the result, not a pass / fail,
## unless --require-waves says otherwise).

const SCHEMA := 2
## Every option the bot knows (unknown ones are refused); `_help` explains them.
const OPTIONS := {
	"--map=LIST": "", "--seeds=LIST": "", "--difficulty=LIST": "", "--policy=LIST": "",
	"--max-waves=N": "", "--max-game-seconds=S": "", "--max-real-seconds=S": "", "--speed=X": "",
	"--out=FILE": "", "--label=TEXT": "", "--overrides=TEXT": "", "--rev=TEXT": "", "--shard=I/N": "",
	"--no-detail": "", "--require-waves=N": "", "--save=FILE": "", "--load=FILE": "",
	"--logs=DIR": "", "--moves=DIR": "",
}

var _args := {}
var _out_path := ""
var _save_error := ""
## Results or game logs that could not be written (the run then exits 1).
var _io_failures := 0
var _load_body: Dictionary = {}


func _ready() -> void:
	call_deferred("_main")


func _main() -> void:
	var cli := CliArgs.parse("res://tools/balance_bot.tscn -- [options]", OPTIONS)
	cli.help = _help()
	_check_cases(cli)
	if cli.stop(get_tree()):
		return
	_args = cli.values()
	for key: String in ["out", "save", "load", "logs", "moves"]:
		if _args.has(key):
			_args[key] = ProjectSettings.globalize_path(str(_args[key]))
	if not ThrowawayUserDir.use(get_tree()):
		return
	if _args.has("load"):
		var err := _read_load()
		if err != "":
			push_error("--load: " + err)
			get_tree().quit(2)
			return
	var cases := _cases()
	if _args.has("save") and cases.size() != 1:
		push_error("--save needs exactly one case (got %d)" % cases.size())
		get_tree().quit(2)
		return
	_out_path = _abs(str(_args.get("out", "balance_runs/runs.jsonl")))
	DirAccess.make_dir_recursive_absolute(_out_path.get_base_dir())
	print("balance bot: %d case(s) -> %s" % [cases.size(), _out_path])
	var failed := 0
	var short: Array[String] = []
	var required := int(_args.get("require-waves", 0))
	for i in cases.size():
		var c: Dictionary = cases[i]
		print("case %d/%d: map=%s seed=%d difficulty=%s policy=%s" % [i + 1, cases.size(), c["map"], c["seed"], c["difficulty"], c["policy"]])
		var rec := await _play(c)
		if rec.is_empty():
			failed += 1
			continue
		_append(rec)
		var r: Dictionary = rec["result"]
		if int(r["waves_survived"]) < required:
			short.append("%s: %d of %d waves (%s)" % [rec["run_id"], r["waves_survived"], required, r["ended_by"]])
		print("  -> survived %d waves (%s%s) in %.0f game s, %.0f real s" % [r["waves_survived"], r["ended_by"], ", censored" if r["censored"] else "", r["game_seconds"], r["real_seconds"]])
	print("BALANCE DONE: %d run(s), %d failed" % [cases.size() - failed, failed])
	for line in short:
		print("BALANCE FAIL: " + line)
	if _io_failures > 0:
		print("BALANCE FAIL: %d file(s) could not be written" % _io_failures)
	get_tree().quit(1 if failed > 0 or not short.is_empty() or _save_error != "" or _io_failures > 0 else 0)


func _help() -> String:
	var b: Dictionary = BalanceConfig.BOT
	var lines: Array[String] = [
		"Balancing bot: plays whole games and appends one JSON line per game to --out.",
		"",
		"  godot --headless --fixed-fps 60 --path . res://tools/balance_bot.tscn -- [options]",
		"",
		"Cases (the cross product of these is played; lists with commas, `all` = every value):",
		"  --map=LIST         map types: %s, random   (default temperate; all: those in random)"
			% ", ".join(MapTypeData.keys()),
		"  --seeds=LIST       map seeds: 1,2,3 or a range 1-10 or both 1-5,9   (default 1)",
		"  --difficulty=LIST  %s   (default normal)" % ", ".join(_difficulties()),
		"  --policy=LIST      the playing style (BalanceConfig.PROFILES; default balanced):",
	]
	for name: String in BalanceConfig.PROFILES:
		lines.append("                       %s: %s" % [name, BalanceConfig.PROFILES[name]["desc"]])
	lines.append_array([
		"",
		"Limits (defaults from BalanceConfig.BOT; a run hitting one ends 'censored'):",
		"  --max-waves=N          stop after N survived waves (default %d, 0 = never)" % int(b["max_waves"]),
		"  --max-game-seconds=S   game time cap (default %d)" % int(b["max_game_seconds"]),
		"  --max-real-seconds=S   wall clock cap per game (default %d)" % int(b["max_real_seconds"]),
		"  --speed=X              Engine.time_scale (default %s; the game's fastest speed is 4)" % str(b["speed"]),
		"",
		"Output and bookkeeping:",
		"  --out=FILE         results, appended (default balance_runs/runs.jsonl)",
		"  --label=TEXT       names the variant being tested (default base)",
		"  --overrides=TEXT   what was changed in config (kept in the record; tools/balance/sweep.py sets it)",
		"  --rev=TEXT         code revision to record (default: git's, if any)",
		"  --shard=I/N        play only every N-th case from I (to split a sweep over processes)",
		"  --no-detail        leave out the per-wave rows and the timeline (much smaller files)",
		"  --require-waves=N  exit 1 unless every game survived at least N waves (a smoke test)",
		"  --save=FILE        save the game to FILE once it reaches --max-waves (one case only;",
		"                     exit 1 if it ended otherwise). Loadable from the game's save folder",
		"  --load=FILE        play on from this save (its map, seed and difficulty replace the cases)",
		"  --logs=DIR         copy each game's game log (every level) to DIR/<run id>.log",
		"  --moves=DIR        each game's movement trace (every path a unit is given, stuck",
		"                     units) to DIR/<run id>.jsonl; tools/balance/moves.py reads them",
		"  --help             this text",
		"",
		"Many cases at once, and config variants: python3 tools/balance/sweep.py --help",
		"Results to tables and charts:            python3 tools/balance/report.py --help",
		"More: docs/balance-bot-design.md",
	])
	return "\n".join(lines)


# --- arguments --------------------------------------------------------------------------------------

## --load: reads the save and makes its map, seed and difficulty the one case; "" or why not.
func _read_load() -> String:
	var path := str(_args["load"])
	if not path.is_absolute_path():
		path = ProjectSettings.globalize_path("res://").path_join(path)
	var r := SaveGame.read(path)
	if str(r["error"]) != "":
		return "%s: %s" % [path, r["error"]]
	var h: Dictionary = r["header"]
	if bool(h.get("coop", false)):
		return "%s is a co-op save" % path
	_load_body = r["body"]
	_args["map"] = str(h["map_type"])
	_args["seeds"] = str(h["seed"])
	_args["difficulty"] = str(Settings.NAMES[int(h["difficulty"])]).to_lower()
	return ""


func _list(key: String, all: Array, default: Array) -> Array:
	var raw := str(_args.get(key, ""))
	if raw == "":
		return default
	if raw == "all":
		return all
	return Array(raw.split(",", false))


## Refuses an unknown map type, difficulty or policy: the game would quietly
## play some other map type or difficulty under the name asked for.
func _check_cases(cli: CliArgs) -> void:
	var maps := MapTypeData.keys()
	maps.append(MapTypeData.RANDOM)
	cli.check_list("map", maps)
	cli.check_list("difficulty", _difficulties())
	cli.check_list("policy", BalanceConfig.PROFILES.keys())


## Every difficulty as the command line writes it (Settings.difficulty_of reads it back).
func _difficulties() -> Array:
	return Settings.NAMES.values().map(func(n: String) -> String: return n.to_lower())


func _seeds() -> Array:
	var out := []
	for part in str(_args.get("seeds", "1")).split(",", false):
		if "-" in part.substr(1):
			var ab := part.split("-", false)
			for s in range(int(ab[0]), int(ab[1]) + 1):
				out.append(s)
		else:
			out.append(int(part))
	return out


func _cases() -> Array:
	var maps := _list("map", MapTypeData.random_keys(), ["temperate"])
	var diffs := _list("difficulty", _difficulties(), ["normal"])
	var policies := _list("policy", BalanceConfig.PROFILES.keys(), ["balanced"])
	var cases := []
	for p in policies:
		for m in maps:
			for d in diffs:
				for s in _seeds():
					cases.append({"map": str(m), "seed": int(s), "difficulty": str(d), "policy": str(p)})
	var shard := str(_args.get("shard", "0/1")).split("/")
	var si := int(shard[0])
	var sn := maxi(int(shard[1]), 1) if shard.size() > 1 else 1
	var mine := []
	for i in cases.size():
		if i % sn == si:
			mine.append(cases[i])
	return mine


## A path from the command line: relative ones are taken from the project.
func _abs(path: String) -> String:
	return path if path.is_absolute_path() else ProjectSettings.globalize_path("res://").path_join(path)


func _run_id(c: Dictionary) -> String:
	return "%s-%s-%d-%s-%s" % [str(_args.get("label", "base")), c["map"], c["seed"], c["difficulty"], c["policy"]]


func _param(key: String, arg: String) -> float:
	return float(_args[arg]) if _args.has(arg) else float(BalanceConfig.BOT[key])


# --- one game ----------------------------------------------------------------------------------------

func _play(c: Dictionary) -> Dictionary:
	var started := Time.get_ticks_msec()
	var difficulty := Settings.difficulty_of(c["difficulty"])
	Settings.difficulty = difficulty
	Settings.map_type = c["map"]
	Settings.map_seed = int(c["seed"])
	Settings.custom_map = null
	Settings.pending_save = _load_body.duplicate(true)
	var run_seed := hash("%s/%d/%s/%s" % [c["map"], c["seed"], c["difficulty"], c["policy"]])
	seed(run_seed)
	var scene: PackedScene = load("res://scenes/main.tscn")
	var game: Game = scene.instantiate()
	game.map_seed = int(c["seed"])
	game.map_type = Settings.resolve_map_type(c["map"], int(c["seed"]))  # (the game only does this without a seed)
	add_child(game)
	var ready := false
	for i in 600:
		await get_tree().process_frame
		if game.stats != null and game.stats.enabled and game.hud != null and game.hud.end_screen != null:
			ready = true
			break
	if not ready:
		push_error("the game did not come up")
		game.queue_free()
		return {}
	game.waves._rng.seed = run_seed  # (the waves' dice: same game, same waves)
	_seed_dice(game, run_seed)
	var player := BalancePlayer.new()
	player.name = "BalancePlayer"
	add_child(player)
	player.setup(game, c["policy"])
	var recorder := BalanceRecorder.new()
	recorder.name = "BalanceRecorder"
	add_child(recorder)
	recorder.setup(game, player)
	var moves: BalanceMoveTrace = null
	if _args.has("moves"):
		moves = BalanceMoveTrace.new()
		moves.name = "BalanceMoveTrace"
		add_child(moves)
		moves.setup(game, _abs(str(_args["moves"])).path_join(_run_id(c) + ".jsonl"), c)
	var history: Array = []
	game.events.logged.connect(func(level: int, text: String) -> void: history.append([level, text]))
	var limits := {
		"waves": int(_param("max_waves", "max-waves")), "game": _param("max_game_seconds", "max-game-seconds"),
		"real": _param("max_real_seconds", "max-real-seconds"), "wave": float(BalanceConfig.BOT["max_wave_seconds"]),
	}
	var speed := _param("speed", "speed")
	var ended_by := ""
	var frames := 0
	while ended_by == "":
		Engine.time_scale = speed
		await get_tree().process_frame
		frames += 1
		if game.game_over:
			ended_by = "defeat"
		elif int(limits["waves"]) > 0 and recorder.waves_finished >= int(limits["waves"]):
			ended_by = "wave_cap"
		elif game.stats.time >= float(limits["game"]):
			ended_by = "game_time_cap"
		elif (Time.get_ticks_msec() - started) / 1000.0 >= float(limits["real"]):
			ended_by = "real_time_cap"
		elif game.waves.in_progress() and not recorder.waves.is_empty() and game.stats.time - float(recorder.waves[-1]["t_start"]) >= float(limits["wave"]):
			ended_by = "stalled"
	Engine.time_scale = 1.0
	if moves != null:
		moves.finish()
		print("  moves: %d decisions, %d stuck" % [moves.decisions, moves.episodes])
		moves.queue_free()
	if _args.has("logs"):
		_copy_log(game, _abs(str(_args["logs"])).path_join(_run_id(c) + ".log"))
	if _args.has("save"):
		await _save(game, ended_by)
	recorder.finish(ended_by == "defeat")
	var rec := _record(c, game, player, recorder, ended_by, history, frames, (Time.get_ticks_msec() - started) / 1000.0, speed)
	player.queue_free()
	recorder.queue_free()
	game.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	return rec


## The dice the game rolls anew each time: those of the wrathwoods and the
## rats, and which camp guards carry an item (rolled again here; a loaded
## game's guards keep what they had). Lairs, a market's offers and an enemy
## finding its road again make generators of their own, out of reach from here.
func _seed_dice(game: Game, run_seed: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = run_seed
	game.wrathwoods._rng.seed = dice.randi()
	for o in game.world.map_objects:
		var camp := o as MonsterCamp
		if camp == null or not _load_body.is_empty():
			continue
		for e in camp.monsters:
			e.carried_item = &""
			e.fx.erase(Enemy.FX_GLINT)
		if not camp.monsters.is_empty():
			ItemDrops.maybe_carrier(game, camp.monsters, Config.ITEM_SOURCES_CAMP, dice)
	game.world.objects.child_entered_tree.connect(func(n: Node) -> void:
		if n is Enemy and (n as Enemy).behavior is RatBehavior:
			((n as Enemy).behavior as RatBehavior)._rng.seed = dice.randi())


## --logs: the game's own log file (user://game_logs) to `to`.
func _copy_log(game: Game, to: String) -> void:
	if game.game_log == null or not game.game_log.active() or game.game_log.path == "":
		push_warning("no game log to copy")
		return
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	var err := DirAccess.copy_absolute(ProjectSettings.globalize_path(game.game_log.path), to)
	if err != OK:
		push_error("can't copy the game log to %s (%s)" % [to, error_string(err)])
		_io_failures += 1


## --save: writes the game to the file once it has reached the wave cap (the
## game saves only between waves; the last wave's end may need a frame).
func _save(game: Game, ended_by: String) -> void:
	_save_error = "the game ended by %s, not at the wave cap" % ended_by
	if ended_by == "wave_cap":
		for i in 30:
			_save_error = game.save_error()
			if _save_error == "":
				break
			await get_tree().process_frame
	if _save_error == "":
		var path := str(_args["save"])
		if not path.is_absolute_path():
			path = ProjectSettings.globalize_path("res://").path_join(path)
		var n := path.get_file().get_basename()
		_save_error = SaveGame.write(path, SaveGame.header(game, n, false), SaveGame.capture(game))
		if _save_error == "":
			print("BALANCE SAVED: wave %d -> %s" % [game.waves.wave, path])
	if _save_error != "":
		print("BALANCE SAVE FAILED: " + _save_error)


func _record(c: Dictionary, game: Game, player: BalancePlayer, rec: BalanceRecorder, ended_by: String, history: Array, frames: int, real_seconds: float, speed: float) -> Dictionary:
	var village := game.player_village
	var survived := rec.waves_finished
	var cap_like := ended_by != "defeat"
	var important: Array = []
	for h: Array in history:
		if int(h[0]) == EventLog.Level.IMPORTANT:
			important.append(h[1])
	var result := {
		"waves_survived": survived, "wave_reached": game.waves.wave, "ended_by": ended_by, "censored": cap_like,
		"game_seconds": snappedf(game.stats.time, 0.01), "real_seconds": snappedf(real_seconds, 0.1), "frames": frames,
		"defeat": "" if ended_by != "defeat" else ("no_villagers" if village.population.count() == 0 else "no_huts"),
	}
	var out := {
		"schema": SCHEMA,
		"run_id": _run_id(c),
		"label": str(_args.get("label", "base")),
		"overrides": str(_args.get("overrides", "")),
		"rev": str(_args.get("rev", _git_rev())),
		"config_hash": _config_hash(),
		"headline": _headline(),
		"when": Time.get_datetime_string_from_system(true),
		"case": {"map_type": game.map.map_type, "map_requested": c["map"], "seed": c["seed"], "difficulty": c["difficulty"], "policy": c["policy"], "speed": speed},
		"result": result,
		"counters": game.stats.villages[0]["c"],
		"final": rec.state_snapshot(),
		"actions": player.commands_sent,
		"refusals": player.refusals,
		"army_gold": player.army_gold,
		"early_calls": player.early_calls,
		"buildings": player.ledger.buildings(),
		"hero": player.ledger.hero(),
		"important_log": important.slice(maxi(important.size() - 12, 0)),
		"decisions": player.decisions,
		"purchases": player.purchases,
		"research": _research_record(player),
		"market": _market_record(player),
		"items": _items_record(player),
	}
	if not _args.has("no-detail"):
		out["waves"] = rec.waves
		out["timeline"] = rec.timeline
		var series := {}
		for k: String in StatsSample.keys():
			series[k] = Array(game.stats.series(0, k))
		series["t"] = Array(game.stats.times)
		out["stats_series"] = series
	return out


## What the town hall researched (the picks and starts: a "research" policy's).
func _research_record(player: BalancePlayer) -> Dictionary:
	var v := player.village
	var hall := v.town_hall()
	var out := {"hall_level": hall.level if hall != null else 0, "done": Array(v.research.done)}
	if player.research != null:
		out["picks"] = player.research.picks
		out["started"] = player.research.started
	return out


func _market_record(player: BalancePlayer) -> Dictionary:
	var m := player.village.market()
	var bm := player.market
	return {
		"built": m != null and m.complete, "put_up": bm.put_up, "lots_sold": m.sold if m != null else 0,
		"lots_bought": m.bought if m != null else 0, "relics": bm.relics,
		"trader_hires": bm.trader_hires, "trader_retires": bm.trader_retires,
	}


## What the hero wore at the end, and (an "equipment" policy) what she put on and bought.
func _items_record(player: BalancePlayer) -> Dictionary:
	var h := player.village.hero
	var worn := {}  # slot id ("weapon") -> item id
	if is_instance_valid(h):
		for slot: ItemData.Slot in h.equipped:
			worn[ItemData.slot_id(slot)] = String(h.equipped[slot])
	var out := {"worn": worn, "relics": Array(player.village.relics)}
	if player.items != null:
		out["put_on"] = player.items.worn
		out["bought"] = player.items.bought
	return out


func _append(rec: Dictionary) -> void:
	var f := FileAccess.open(_out_path, FileAccess.READ_WRITE if FileAccess.file_exists(_out_path) else FileAccess.WRITE)
	if f == null:
		push_error("can't write %s (%s)" % [_out_path, error_string(FileAccess.get_open_error())])
		_io_failures += 1
		return
	f.seek_end()
	f.store_line(JSON.stringify(rec))
	if f.get_error() != OK:
		push_error("can't write %s (%s)" % [_out_path, error_string(f.get_error())])
		_io_failures += 1
	f.close()


func _git_rev() -> String:
	var out := []
	if OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "rev-parse", "--short", "HEAD"], out) == 0 and not out.is_empty():
		return str(out[0]).strip_edges()
	return ""


## Identifies the numbers a game is played with: two records with the same
## hash were balanced the same.
func _config_hash() -> String:
	var all := {
		"enemies": _data_values(EnemyData.table()), "military": _data_values(MilitaryData.table()), "summons": _data_values(SummonData.table()), "summon": [Config.SUMMON_ATTACK_COOLDOWN, Config.SUMMON_ATTACK_RANGE, Config.SUMMON_SIGHT, Config.SUMMON_LEASH, Config.SUMMON_REGEN_DELAY], "buildings": _data_values(BuildingData.table()),
		"civilians": _data_values(CivilianData.table()), "hero": _props(HeroData.instance()), "advancements": _data_values(AdvancementData.table()), "items": _data_values(ItemData.table()),
		"item_sources": [Config.ITEM_SOURCES_CAMP, Config.ITEM_SOURCES_LAIR, Config.ITEM_SOURCES_LAIR_LOOT, Config.ITEM_SOURCES_WAVE_FROM, Config.ITEM_SOURCES_WAVE, Config.ITEM_SOURCES_TREASURE, Config.ITEM_SOURCES_TREASURE_MAX, Config.ITEM_SOURCES_TREASURE_GOLD, Config.ITEM_SOURCES_DROP_RADIUS],
		"start": [Config.START_GOLD, Config.START_FOOD, Config.START_MATERIALS],
		"scalars": [Config.WAVE_HP_GROWTH, Config.FIRST_WAVE_DELAY, Config.WAVE_BUFFER, Config.FARM_RATE, Config.FOOD_UPKEEP,
			Config.MINE_GOLD_RATE, Config.CIVILIAN_HP, Config.UNIT_REGEN,
			Config.TREE_STAGE_WOOD, _data_values(PlantData.table()),
			Config.EMERGENCY_TRADE_AMOUNT, Config.EMERGENCY_TRADE_GOLD, Config.EMERGENCY_TRADE_BUNDLES,
			Config.EARLY_CALL_GOLD_PER_SECOND, Config.WAVE_MIX_CAP, Config.TEARDOWN_REFUND, Config.DIFFICULTY_MULTIPLIERS, Config.DIFFICULTY_SPEED_MULTIPLIERS,
			Config.MOUNTED_APPROACH, Config.MOUNTED_RING, Config.MOUNTED_CIRCLE_TIME, Config.MOUNTED_HUNT_RADIUS, Config.MOUNTED_CHASE, Config.MOUNTED_ESCORT_RADIUS, Config.MOUNTED_CHARGE_DISTANCE, Config.MOUNTED_CHARGE_X, Config.MOUNTED_HALT_TIME],
		"bot": [BalanceConfig.BOT, BalanceConfig.ECONOMY, BalanceConfig.HERO, BalanceConfig.PROFILES],
	}
	return "%08x" % absi(var_to_str(all).hash())


## A table's values as plain data, by id (a resource built into a file by its
## properties), for the hash.
static func _data_values(t: DataTable) -> Dictionary:
	var out := {}
	for id in t.ids():
		out[id] = _props(t.find(id))
	return out


static func _props(r: Resource) -> Dictionary:
	var out := {}
	for p in r.get_property_list():
		var key: String = p["name"]
		if p["usage"] & PROPERTY_USAGE_STORAGE and key != "resource_path" and key != "script":
			var v: Variant = r.get(key)
			out[key] = _value(v)
	return out


## `v` as plain data: a script by its path (its properties hold its source, no
## number of the balance), another resource by its properties, an array of them
## each so.
static func _value(v: Variant) -> Variant:
	if v is Script:
		return (v as Script).resource_path
	if v is Resource:
		return _props(v)
	if v is Array:
		var out := []
		for x: Variant in v:
			out.append(_value(x))
		return out
	return v


## A few numbers that tell which balance a record was made with at a glance.
func _headline() -> Dictionary:
	return {
		"wave_hp_growth": Config.WAVE_HP_GROWTH, "goblin_hp": EnemyData.find(&"goblin").hp, "goblin_damage": EnemyData.find(&"goblin").damage,
		"archer_hp": [MilitaryData.find(&"archer").hp.x, MilitaryData.find(&"archer").hp.y],
		"archer_damage": [MilitaryData.find(&"archer").damage.x, MilitaryData.find(&"archer").damage.y],
		"archer_cost": MilitaryData.find(&"archer").cost.gold, "start": {"gold": Config.START_GOLD, "food": Config.START_FOOD, "materials": Config.START_MATERIALS}, "wave_buffer": Config.WAVE_BUFFER,
	}
