class_name BalanceMoveTrace
extends Node
## The balancing bot's movement trace (`--moves`, docs/balance-bot-design.md §9):
## every movement decision of one game, one JSON line each, to a file per run,
## to debug movement and find stuck units. A movement decision is a new path
## given to a unit (`Unit.follow`, which every walker's own logic goes through;
## it calls `Unit.follow_watch`). Movers that step without a path (a camp guard
## closing in, a ghost's glide, being pushed or pulled) make no decisions. It
## only looks, it never changes the game.
##
## Lines (`t` game seconds, `w` the wave counter, `u` the unit's number in this
## run, one per body: a soldier's every sortie is a new one; `k` what it is,
## `s` its state or mode; positions in grid tiles):
##   start   the case, and the stuck thresholds (BalanceConfig.MOVE_TRACE)
##   move    a new path: `at` where it stands, `to` the path's end (null: an
##           empty path, no way found), `n` waypoints left (0 with a `to`: it
##           stands there already), `len` tiles to walk,
##           `by` the code that chose it (file:line function < its caller)
##   stuck   it has not got `stuck_tiles` away since `since`: `why` "halted"
##           (a path left, not walking it) or "replanning" (`d` new paths in
##           the window, going nowhere: paths to where it stands don't count);
##           `to` and `by` of its last decision
##   unstuck it got going again after `after` seconds: `how` "moved", "settled"
##           (no path left and quiet), "held" (pushed, pulled or grabbed) or "gone"
##   end     the totals, then a `still_stuck` line for each unit stuck at the end

var game: Game
var decisions := 0
var episodes := 0
var _file: FileAccess
var _cfg: Dictionary = BalanceConfig.MOVE_TRACE
## Instance id -> what is known of the unit (see _track).
var _units: Dictionary = {}
var _next_id := 1
## Instance id -> [line, tries] pairs of a unit given paths before it entered
## the tree, written by _flush once it does.
var _pending: Dictionary = {}
var _next_check := 0.0
## Script -> {enum value: name} of its State enum (or {} when it has none).
var _state_names: Dictionary = {}


## "file.gd:123 function < caller.gd:45 function": who called Unit.follow.
static func _caller() -> String:
	# [0] here, [1] _on_follow, [2] Unit.follow, [3] the decision and [4] its caller
	var stack := get_stack()
	var parts: Array[String] = []
	for i in range(3, mini(stack.size(), 5)):
		var f: Dictionary = stack[i]
		parts.append("%s:%d %s" % [str(f["source"]).get_file(), int(f["line"]), f["function"]])
	return " < ".join(parts)


static func _xy(p: Vector2) -> Array:
	return [snappedf(p.x, 0.01), snappedf(p.y, 0.01)]


func _process(_delta: float) -> void:
	if _file == null or game == null or game.stats == null:
		return
	var t := _now()
	if t < _next_check:
		return
	_next_check = t + float(_cfg["check_interval"])
	for id: int in _units.keys():
		_check(id, t)


func _exit_tree() -> void:
	finish()


## Starts the file at `path` and listens to every new path.
func setup(p_game: Game, path: String, case: Dictionary) -> bool:
	game = p_game
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		push_error("can't write %s" % path)
		return false
	_line({"e": "start", "case": case, "map_type": game.map.map_type, "thresholds": _cfg})
	Unit.follow_watch = _on_follow
	return true


## Writes the units still stuck and the totals, and stops listening.
func finish() -> void:
	if Unit.follow_watch == _on_follow:
		Unit.follow_watch = Callable()
	if _file == null:
		return
	var t := _now()
	var still := 0
	for id: int in _units:
		var tr: Dictionary = _units[id]
		if str(tr["stuck"]) == "":
			continue
		still += 1
		var u := tr["ref"].get_ref() as Unit
		_line({"e": "still_stuck", "u": id, "k": tr["k"], "why": tr["stuck"], "for": snappedf(t - float(tr["anchor_t"]), 0.1),
			"at": _xy(u.grid_pos) if is_instance_valid(u) else null, "to": tr["to"], "by": tr["by"]})
	_line({"e": "end", "decisions": decisions, "units": _next_id - 1, "stuck_episodes": episodes, "still_stuck": still})
	_file.close()
	_file = null


func _now() -> float:
	return game.stats.time if game != null and game.stats != null else 0.0


## What is kept per unit: its number and kind, where and when it last got
## going (the anchor), when it chose its recent paths, and the stuck episode.
## `k` is read again at each look: an enemy's number is only given once it is
## made (Waves._add, after Enemy.setup), and a raider's goblin gets a new one.
func _track(u: Unit) -> Dictionary:
	var key := u.get_instance_id()
	if not _units.has(key):
		_units[key] = {
			"id": _next_id, "ref": weakref(u), "k": "", "anchor": u.grid_pos, "anchor_t": _now(),
			"recent": [], "stuck": "", "to": null, "by": "",
		}
		_next_id += 1
	var tr: Dictionary = _units[key]
	tr["k"] = _kind(u)
	return tr


## One look at a unit: has it got anywhere since its anchor, or should it have?
func _check(key: int, t: float) -> void:
	var tr: Dictionary = _units[key]
	var u := tr["ref"].get_ref() as Unit
	if not is_instance_valid(u) or not u.is_inside_tree() or (u is Enemy and (u as Enemy).dead):
		_unstuck(tr, t, "gone")
		_units.erase(key)
		return
	tr["k"] = _kind(u)
	var recent: Array = tr["recent"]
	var window := float(_cfg["stuck_seconds"])
	while not recent.is_empty() and float(recent[0]) < t - window:
		recent.pop_front()
	var near := float(_cfg["stuck_tiles"])
	# Standing at the end of its path, it has arrived, whatever is left of it.
	var has_path := u.path_index < u.path.size() and u.grid_pos.distance_to(u.path[u.path.size() - 1]) >= near
	var how := ""
	if u.grid_pos.distance_to(tr["anchor"]) >= near:
		how = "moved"
	elif u.is_forced() or u.held_by != null:
		how = "held"
	elif not has_path and recent.size() < int(_cfg["replans"]):
		how = "settled"
	if how != "":
		_unstuck(tr, t, how)
		tr["anchor"] = u.grid_pos
		tr["anchor_t"] = t
		return
	if str(tr["stuck"]) != "" or t - float(tr["anchor_t"]) < window:
		return
	tr["stuck"] = "replanning" if recent.size() >= int(_cfg["replans"]) else "halted"
	episodes += 1
	_line({"t": snappedf(t, 0.01), "w": game.waves.wave, "e": "stuck", "u": tr["id"], "k": tr["k"], "s": _state(u),
		"why": tr["stuck"], "at": _xy(u.grid_pos), "since": snappedf(float(tr["anchor_t"]), 0.01),
		"n": maxi(u.path.size() - u.path_index, 0), "d": recent.size(), "to": tr["to"], "by": tr["by"]})


func _unstuck(tr: Dictionary, t: float, how: String) -> void:
	if str(tr["stuck"]) == "":
		return
	_line({"t": snappedf(t, 0.01), "w": game.waves.wave, "e": "unstuck", "u": tr["id"], "k": tr["k"], "how": how,
		"after": snappedf(t - float(tr["anchor_t"]), 0.1)})
	tr["stuck"] = ""


## "Enemy/goblin#12", "Soldier/archer#3", "Gatherer/gatherer", "Hero/hero".
func _kind(u: Unit) -> String:
	var cls := str(u.get_script().get_global_name())
	if u is Enemy:
		return "%s/%s#%d" % [cls, (u as Enemy).kind, (u as Enemy).uid]
	if u is Soldier and (u as Soldier).unit != null:
		var m := (u as Soldier).unit
		return "%s/%s#%d" % [cls, m.kind, m.uid]
	if u is Summon:
		return "%s/%s#%d" % [cls, (u as Summon).summon, (u as Summon).uid]
	if u is Civilian and (u as Civilian).role != &"":
		return "%s/%s" % [cls, (u as Civilian).role]
	return cls


## The unit's state, mode or course by name ("" when it has none).
func _state(u: Unit) -> String:
	if u is Enemy:
		return str(Enemy.Course.keys()[(u as Enemy).course])
	if u is Hero:
		return str(Hero.Mode.keys()[(u as Hero).mode])
	if u is Soldier:
		var s := u as Soldier
		var mode := str(Soldier.Mode.keys()[s.mode])
		return mode if s.unit == null else "%s %s" % [mode, MilitaryUnit.State.keys()[s.unit.state]]
	var v: Variant = u.get("state")
	if not v is int:
		return ""
	var job: Variant = u.get("job")
	for o: Variant in [u, job]:
		if o is Object and (o as Object).get_script() != null:
			var names := _names_of((o as Object).get_script())
			if names.has(v):
				return str(names[v])
	return str(v)


## A script's State enum (its own or a base script's) as value -> name.
func _names_of(script: Script) -> Dictionary:
	if _state_names.has(script):
		return _state_names[script]
	var out := {}
	var s := script
	while s != null and out.is_empty():
		var e: Variant = s.get_script_constant_map().get("State")
		if e is Dictionary:
			for name: String in e:
				out[e[name]] = name
		s = s.get_base_script()
	_state_names[script] = out
	return out


func _line(d: Dictionary) -> void:
	if _file != null:
		_file.store_line(JSON.stringify(d))


## A new path for `u`. A unit given its first path while it is being made
## (Enemy.setup walks its road before the spawner numbers it and puts it on
## the map) is written once it enters the tree, so its line names its number.
func _on_follow(u: Unit) -> void:
	if _file == null or u.game != game:
		return
	var left := maxi(u.path.size() - u.path_index, 0)
	var length := 0.0
	var from := u.grid_pos
	for i in range(u.path_index, u.path.size()):
		length += from.distance_to(u.path[i])
		from = u.path[i]
	var to: Variant = _xy(u.path[u.path.size() - 1]) if not u.path.is_empty() else null
	var d := {"t": snappedf(_now(), 0.01), "w": game.waves.wave, "e": "move", "s": _state(u),
		"at": _xy(u.grid_pos), "to": to, "n": left, "len": snappedf(length, 0.01), "by": _caller()}
	# Already standing at the path's end is no try to get anywhere.
	var tries := left > 0 or u.path.is_empty()
	if u.is_inside_tree():
		_record(u, d, tries)
		return
	# One connection per unit: a second bound _record would count as the same
	# callable and fail as "already connected".
	var id := u.get_instance_id()
	if not _pending.has(id):
		_pending[id] = []
		u.tree_entered.connect(_flush.bind(u), CONNECT_ONE_SHOT)
	_pending[id].append([d, tries])


## Writes the lines `u` got before it entered the tree, in order.
func _flush(u: Unit) -> void:
	var lines: Array = _pending.get(u.get_instance_id(), [])
	_pending.erase(u.get_instance_id())
	for l: Array in lines:
		_record(u, l[0], l[1])


## Writes the move line `d` of `u` (filling in its number and kind) and
## remembers the decision.
func _record(u: Unit, d: Dictionary, tries: bool) -> void:
	if _file == null:
		return
	var tr := _track(u)
	if tries:
		tr["recent"].append(float(d["t"]))
	tr["to"] = d["to"]
	tr["by"] = d["by"]
	decisions += 1
	d["u"] = tr["id"]
	d["k"] = tr["k"]
	_line(d)
