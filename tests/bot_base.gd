extends Node
## Shared harness of the headless test bots (tests/*_bot.gd): each one runs
## `_run()`, calls check() for every expectation and ends with finish(). A script
## error ends the bot at once, as a failure (ScriptErrorWatch). It runs on an
## empty user:// of its own (ThrowawayUserDir).

## Game time a frame covers: at 1x and 4x game speed, at 60 and 30 fps each.
const FRAME_STEPS: Array[float] = [1.0 / 60.0, 1.0 / 30.0, 4.0 / 60.0, 4.0 / 30.0]

var failures: Array[String] = []
var checks := 0
var game: Game


## Ends a bot: normal speed, not paused, the CHECKS / FAILURES line (read by
## tests/summarize.py) with every failure below it, and exit code 0 when
## everything passed, else 1. Static for net_bot, which isn't a bot_base.
static func end_bot(tree: SceneTree, check_count: int, failed: Array[String]) -> void:
	Engine.time_scale = 1.0
	tree.paused = false
	print("CHECKS: %d  FAILURES: %d" % [check_count, failed.size()])
	for f in failed:
		print("  - " + f)
	tree.quit(0 if failed.is_empty() else 1)


## What require_until reports: how long it waited and the lines that called it.
## Taken before its first await, since only the innermost function is on the
## stack after one. The last line may be of a helper that had just ended.
static func timeout_text(timeout: float) -> String:
	var lines: Array[String] = []
	for f in get_stack():
		if f["function"] not in ["timeout_text", "require_until", "wait_until"]:
			lines.append("%s:%d %s" % [str(f["source"]).get_file(), f["line"], f["function"]])
	var where := ", at " + " < ".join(lines) if lines else ""
	return "a wait timed out after %.1f s%s" % [timeout, where]


func _ready() -> void:
	OS.add_logger(ScriptErrorWatch.new(_on_script_error))
	if not ThrowawayUserDir.use(get_tree()):
		return
	call_deferred("_run")


## The last call of every `_run()`.
func finish() -> void:
	end_bot(get_tree(), checks, failures)


func check(cond: bool, msg: String) -> void:
	checks += 1
	print(("  ok   " if cond else "  FAIL ") + msg)
	if not cond:
		failures.append(msg)


## The data files (data/**.tres) whose loaded, shared copy differs from the
## file: data is never written at runtime (gdscript-gotchas), so this stays
## empty. Each as "<path>: <property>". Only what was loaded is compared.
func data_changed(dir := "res://data") -> Array[String]:
	var out: Array[String] = []
	for f in ResourceLoader.list_directory(dir):
		var path := dir.path_join(f)
		if f.ends_with("/"):
			out.append_array(data_changed(path))
		elif f.ends_with(".tres") and ResourceLoader.has_cached(path):
			var disk := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
			_data_diff(load(path), disk, path, out)
	return out


func _data_diff(live: Object, disk: Object, where: String, out: Array[String]) -> void:
	for p in live.get_property_list():
		var key: String = p["name"]
		if p["usage"] & PROPERTY_USAGE_STORAGE and key != "resource_path" and not _data_same(live.get(key), disk.get(key)):
			out.append("%s: %s" % [where, key])


## Equal by value; a resource built into the file (no path of its own) by its
## properties, one from another file by identity (both come from the cache).
func _data_same(a: Variant, b: Variant) -> bool:
	if typeof(a) != typeof(b):
		return false
	if a is Resource and b is Resource and a != b and ((a as Resource).resource_path.is_empty() or "::" in (a as Resource).resource_path):
		var inner: Array[String] = []
		_data_diff(a, b, "", inner)
		return inner.is_empty()
	if a is Array:
		var x: Array = a
		var y: Array = b
		if x.size() != y.size():
			return false
		for i in x.size():
			if not _data_same(x[i], y[i]):
				return false
		return true
	if a is Dictionary:
		var x: Dictionary = a
		var y: Dictionary = b
		if x.size() != y.size():
			return false
		for k: Variant in x:
			if not y.has(k) or not _data_same(x[k], y[k]):
				return false
		return true
	return a == b


## Does every village list exactly its buildings of the world, in the world's order?
func village_lists_right() -> bool:
	return game.villages.all(func(v: Village) -> bool:
		return v.buildings() == game.world.buildings.filter(func(b: Building) -> bool: return b.village == v))


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()


## Waits until `cond` holds: false if it didn't within `timeout` seconds. The
## caller has to use the answer (lint checks it); else see the next two.
func wait_until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while not cond.call():
		await get_tree().process_frame
		t += get_process_delta_time()
		if t > timeout:
			return false
	return true


## wait_until for what the next steps rely on: a timeout is a failure of its
## own, which names the calling line.
func require_until(cond: Callable, timeout: float) -> void:
	var text := timeout_text(timeout)
	var done := await wait_until(cond, timeout)
	if not done:
		check(false, text)


## wait_until for a wait that only paces the bot or watches something: running
## out of time is fine.
func try_until(cond: Callable, timeout: float) -> void:
	await wait_until(cond, timeout)


## The controls under `n` that stop a drag though they don't need it themselves.
func drag_stoppers(n: Node) -> Array[String]:
	var out: Array[String] = []
	for k in n.get_children():
		if k is Control and not (k is Range or k is LineEdit) and k.mouse_filter == Control.MOUSE_FILTER_STOP:
			out.append(str(n.get_path_to(k)))
		out.append_array(drag_stoppers(k))
	return out


## Holds `key` down for a few frames through Input, as a player would (the
## event goes through the UI first), then lets go: whether `cam`'s view moved.
## `ctrl` is Cmd on a Mac, as in the shortcuts.
func key_pans(key: Key, cam: CameraController = game.camera, ctrl: bool = false, shift: bool = false) -> bool:
	cam.focus(cam.bounds.get_center())
	var from := cam.position
	var e := InputEventKey.new()
	e.keycode = key
	e.unicode = key + 32 if key >= KEY_A and key <= KEY_Z else 0  # (a letter types itself)
	e.command_or_control_autoremap = ctrl
	e.shift_pressed = shift
	e.pressed = true
	Input.parse_input_event(e)
	await frames(3)
	var up := e.duplicate() as InputEventKey
	up.pressed = false
	Input.parse_input_event(up)
	await frames(2)
	return cam.position != from


## Seconds between two attacks, on average over a minute of frames of `step` s:
## `attacks` runs one frame's tick and says whether an attack came in it.
func mean_interval(attacks: Callable, step: float) -> float:
	var first := -1.0
	var last := -1.0
	var count := 0
	for i in roundi(60.0 / step):
		if not attacks.call(step):
			continue
		last = i * step
		if count == 0:
			first = last
		count += 1
	return (last - first) / (count - 1) if count > 1 else INF


## A wait_until condition on `o`, which may be freed meanwhile: true once it is
## gone, or once `also` says so of it. (Calling a lambda whose captured object
## was freed is an engine error, so never capture `o` itself: this holds only a
## weak reference.)
func when_gone(o: Object, also: Callable = Callable()) -> Callable:
	if o == null:
		return func() -> bool: return true
	var ref: WeakRef = weakref(o)
	return func() -> bool:
		var x: Object = ref.get_ref()
		return x == null or (also.is_valid() and also.call(x))


func find_spot(kind: String, near: Vector2i) -> Vector2i:
	var cands: Array = []
	for y in game.map.size:
		for x in game.map.size:
			var t := Vector2i(x, y)
			if game.construction.placement_error(kind, t) == "" and not game.map.in_village(t):  # (outside: the free tiles inside are tested on their own)
				cands.append([Vector2(t).distance_to(Vector2(near)), t])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for c in cands:
		var t: Vector2i = c[1]
		for nb in [t, t + Vector2i(1, 0), t + Vector2i(-1, 0), t + Vector2i(0, 1), t + Vector2i(0, -1)]:
			if game.world.pathing.is_walkable(nb) and not game.world.pathing.find_path(game.player_village.center, nb).is_empty():
				return t
	return Vector2i(-1, -1)


func _bench_hero(on: bool) -> void:
	var h := game.hero
	h.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	if on:
		h.remove_from_group(Groups.MELEE_DEFENDERS)
	else:
		h.add_to_group(Groups.MELEE_DEFENDERS)


## Orders the hero to attack the map's first monster camp; null if there is none.
func order_camp() -> MonsterCamp:
	for o in game.world.map_objects:
		if o is MonsterCamp:
			game.hero.attack_camp(o as MonsterCamp)
			return o
	return null


## Ends the hero's order against `camp` as clearing it does; the camp stays as it was.
func end_camp_order(camp: MonsterCamp) -> void:
	var was := camp.cleared
	camp.cleared = true
	await frames(2)
	camp.cleared = was


func clear_enemies() -> void:
	for e in get_tree().get_nodes_in_group(Groups.ENEMIES):
		kill(e)
	await frames(3)


## Kills `e` for sure (a vampire survives the first deadly blow as a bat).
func kill(e: Enemy, source: Node = null) -> void:
	for k in 3:
		if not is_instance_valid(e) or e.dead:
			return
		e.take_damage(1e9, source)


## Banner cloth (docs/village-design.md §12) on `vs`' buildings: "shown" pieces
## flying a tinted flag, "wrong" ones whose tint isn't Village.banner_tint,
## "missing" ones whose art has cloth but shows no flag where a tint is due.
func banner_flags(vs: Array[Village]) -> Dictionary:
	var out := {"shown": 0, "wrong": 0, "missing": 0}
	for v in vs:
		for b in v.buildings():
			if b.sprite == null or b.sprite.texture == null or not b.sprite.visible:
				continue
			var f := Art.flag_of(b.sprite)
			var shown := f != null and f.visible
			if shown:
				out["shown"] += 1
				if f.modulate != v.banner_tint():
					out["wrong"] += 1
			elif v.banner_tint().a > 0.0 and Art.has_flag(b.sprite.texture.resource_path.get_file().get_basename()):
				out["missing"] += 1
	return out


func _on_script_error() -> void:
	check(false, "a script error ends the bot here")
	finish()


## Calls `on_first` once, on the main thread, after the first script error while
## it is added (OS.add_logger). An error stops the function it happens in: a bot's
## _run() would never reach its finish() and the bot would idle until its timeout.
class ScriptErrorWatch extends Logger:
	var _on_first: Callable
	var _reported := false

	func _init(on_first: Callable) -> void:
		_on_first = on_first

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			_report.call_deferred()

	func _report() -> void:
		if not _reported:
			_reported = true
			_on_first.call()


## Collects the engine's and scripts' errors while it is added (OS.add_logger;
## a logger may be called from any thread).
class ErrorLog extends Logger:
	var seen: Array[String] = []
	var _lock := Mutex.new()

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		_lock.lock()
		seen.append(code + (": " + rationale if rationale != "" else ""))
		_lock.unlock()
