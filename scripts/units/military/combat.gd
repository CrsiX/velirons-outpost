class_name Combat
extends RefCounted
## How military units' attacks play out (AttackData), the same from a
## tower and out in the field: the shot, then the hit's damage and effect
## (splash, slow, push back, a berserker's lifesteal), and healing for
## healers. Also the High Priests' holy auras (docs/acolyte-design.md §6):
## allies in one deal more damage, necromancers raise slower; the
## warriors' war cries (docs/military-design.md §3a): allies attack faster;
## and the sirens' songs (docs/aquatic-design.md §6): allies attack slower.

const SHOT_SCRIPT := preload("res://scripts/units/shot.gd")
const BURST_SCRIPT := preload("res://scripts/units/military/burst.gd")


## `unit` attacks `target` from world position `from`. `source` is who the
## enemy sees as the attacker (a tower, or the unit's body outside).
static func attack(game: Game, unit: MilitaryUnit, from: Vector2, target: Enemy, source: Node) -> void:
	var a := unit.attack_data()
	var dmg := unit.stat(MilitaryData.Stat.DAMAGE) if unit.has_stat(MilitaryData.Stat.DAMAGE) else 0.0
	if is_instance_valid(source) and source.has_method("act_center"):
		dmg *= 1.0 + holy_bonus(game, source.act_center())
	unit.village.sound(a.sound, 0.15)
	if a.projectile == "":  # a melee strike lands at once
		if unit.role() == MilitaryData.Role.MELEE:
			dmg *= critical(game, unit.village, target)
		hit(game, unit, target, dmg, source, target.hit_point())
		return
	var shot: Shot = SHOT_SCRIPT.new()
	shot.source = source
	game.world.effects.add_child(shot)
	# The source may be freed while the shot flies (downed, back on its bench,
	# its tower destroyed), and calling a lambda whose capture was freed is an
	# engine error (gdscript-gotchas): the lambda holds its id, not the node.
	var source_id := source.get_instance_id() if is_instance_valid(source) else 0
	shot.launch(a, from, target, func(t, at: Vector2) -> void:
		hit(game, unit, t, dmg, instance_from_id(source_id) as Node, at))
	if game.replicator and game.replicator.hosting:
		game.replicator.shot(String(unit.data().attack), from, target.hit_point())


## A melee blow's damage factor by `v`'s Eye for vital points: its crit_factor
## with its crit_chance (shown over `target`), else 1.
static func critical(game: Game, v: Village, target: Node) -> float:
	var c: AdvancementData = v.crit() if v != null else null
	if c == null or randf() >= c.crit_chance:
		return 1.0
	if is_instance_valid(target) and target is Node2D:
		game.world.float_text("Critical!", (target as Node2D).position + Vector2(0, -60), UiTheme.CRITICAL)
	return c.crit_factor


## The hit: damage, then the unit's effect. `t` is untyped: the target may
## have been freed while the shot was flying. `source` is null if it was.
static func hit(game: Game, unit: MilitaryUnit, t, dmg: float, source: Node, at: Vector2) -> void:
	var a := unit.attack_data()
	if is_instance_valid(t) and not t.dead and not (t as Enemy).targetable():
		return  # it dived meanwhile: the shot fizzles
	var center := Iso.to_grid(at)
	if is_instance_valid(t) and not t.dead:
		var e := t as Enemy
		center = e.grid_pos
		var before := e.hp + e.mount_hp()
		var rider := e.is_mounted()
		if rider:  # (a halberdier's blow on a mount: docs/enemies-design.md §10.12)
			dmg *= unit.data().vs_mounted
		e.take_damage(dmg, source if is_instance_valid(source) else null, a.category)
		if unit.has_stat(MilitaryData.Stat.LIFESTEAL):
			_lifesteal(unit, before - maxf(e.hp, 0.0) - maxf(e.mount_hp(), 0.0))
		# the mount may be gone after the blow: ask again
		if rider and e.mount != null and unit.data().breaks_charge:
			e.mount.halt(Config.MOUNTED_HALT_TIME)
			e.mount.spend_charge()
		if not e.dead:
			if unit.has_stat(MilitaryData.Stat.SLOW):
				e.slow(unit.stat(MilitaryData.Stat.SLOW), unit.stat(MilitaryData.Stat.SLOW_TIME))
			if unit.has_stat(MilitaryData.Stat.PUSH):
				e.push_back(unit.stat(MilitaryData.Stat.PUSH), a.push_immunity)
	var splash := unit.has_stat(MilitaryData.Stat.SPLASH)
	var r := unit.stat(MilitaryData.Stat.SPLASH) if splash else 1.0
	# The acolyte's beam from above, the inquisitor's flash, the ice mage's frost.
	if a.burst != "":
		burst(game, a.burst, Iso.to_world(center), r)
	if splash:
		# The fireball's splash damage, the frost blast's slow (docs/military-design.md §3c).
		# targetable() leaves out the dead, divers under water and faded ghosts.
		var slows := unit.has_stat(MilitaryData.Stat.SLOW)
		var full := unit.stat(MilitaryData.Stat.SLOW) if slows else 1.0
		var secs := unit.stat(MilitaryData.Stat.SLOW_TIME) if slows else 0.0
		var by: Node = source if is_instance_valid(source) else null
		for node in game.get_tree().get_nodes_in_group(Groups.ENEMIES):
			var o := node as Enemy
			var d := o.grid_pos.distance_to(center)
			if d > r or o == t or not o.targetable():
				continue
			if a.splash_share > 0.0:
				o.take_damage(dmg * a.splash_share, by, a.category)
			if slows and not o.dead:
				o.slow(frost_at(full, a.slow_edge_share, r, d), secs)
	if a.explode:
		burst(game, "explosion", Iso.to_world(center) + Vector2(0, -16), r)


## The speed factor `unit`'s slow leaves an enemy `d` tiles from the enemy
## it hit (frost_at with its stats). 1: it doesn't slow, or `d` is outside.
static func frost_factor(unit: MilitaryUnit, d: float) -> float:
	if not unit.has_stat(MilitaryData.Stat.SLOW):
		return 1.0
	var r := unit.stat(MilitaryData.Stat.SPLASH) if unit.has_stat(MilitaryData.Stat.SPLASH) else 0.0
	return frost_at(unit.stat(MilitaryData.Stat.SLOW), unit.attack_data().slow_edge_share, r, d)


## The speed factor a slow of `full` leaves `d` tiles from the enemy hit: all
## of it there, the slowdown (1 - the factor) falling linearly to
## `edge_share` of it at radius `r` (docs/military-design.md §3c); 1 beyond.
static func frost_at(full: float, edge_share: float, r: float, d: float) -> float:
	if d > r:
		return 1.0
	var share := lerpf(1.0, edge_share, d / r) if r > 0.0 else 1.0
	return 1.0 - (1.0 - full) * share


## A berserker below lifesteal_below of its max HP gets back "lifesteal" x
## the HP its blow really took (`dealt`), never above its max.
static func _lifesteal(unit: MilitaryUnit, dealt: float) -> void:
	if dealt <= 0.0 or unit.hp >= unit.max_hp() * (unit.data() as BerserkerData).lifesteal_below:
		return
	unit.heal(dealt * unit.stat(MilitaryData.Stat.LIFESTEAL))
	if is_instance_valid(unit.walker):
		unit.walker.queue_redraw()


## The effect on this machine only (each player plays it, e.g. a vampire
## changing shape, which every client sees happen by itself).
static func local_burst(game: Game, kind: String, at: Vector2, radius: float, angle := 0.0) -> void:
	var b: Node2D = BURST_SCRIPT.new()
	b.setup(kind, radius, angle)
	b.position = at
	game.world.effects.add_child(b)


## Heals every allied unit outside (any village's) and every hero within
## `radius` tiles of `center` (grid) by `amount`; summons aren't healed.
## Returns how many were hurt and got healed.
static func heal_around(game: Game, center: Vector2, radius: float, amount: float) -> int:
	var n := 0
	for s in game.get_tree().get_nodes_in_group(Groups.FIELD_UNITS):
		var so := s as Soldier
		if so.unit.is_downed() or so.grid_pos.distance_to(center) > radius or so.unit.hp >= so.unit.max_hp():
			continue
		so.unit.heal(amount)
		so.queue_redraw()
		n += 1
	for h in game.get_tree().get_nodes_in_group(Groups.HEROES):
		var hero := h as Hero
		if hero.dead or hero.grid_pos.distance_to(center) > radius or hero.hp >= hero.max_hp():
			continue
		hero.hp = minf(hero.max_hp(), hero.hp + amount)
		hero.queue_redraw()
		hero.changed.emit()
		n += 1
	if n > 0:
		burst(game, "heal", Iso.to_world(center), radius)
	return n


## A short visual effect ("explosion", "heal", "warp") at world position `at`;
## `angle`: which way it points, for the kinds that do (a lance's thrust).
static func burst(game: Game, kind: String, at: Vector2, radius: float, angle := 0.0) -> void:
	local_burst(game, kind, at, radius, angle)
	if game.replicator and game.replicator.hosting:
		game.replicator.burst(kind, at, radius, angle)


# --- holy auras (High Priests) -------------------------------------------------------

## Every High Priest's aura right now: on a tower (as far as the tower
## reaches), on a bench (BenchPost; its own range from the post's act_center) or out
## on a sortie (its own range). Not on the training grounds or walking.
## [{"c": grid centre, "r": radius, "bonus": damage share, "slow": necromancer
## factor, "revive": how many times as fast units downed on a bench in it
## revive}], made once per frame.
static var _auras: Array[Dictionary] = []
static var _auras_frame := -1
static var _auras_game := 0


static func holy_auras(game: Game) -> Array[Dictionary]:
	var frame := Engine.get_process_frames()
	if frame == _auras_frame and _auras_game == game.get_instance_id():
		return _auras
	_auras_frame = frame
	_auras_game = game.get_instance_id()
	_auras = []
	for b in game.world.towers():
		var t := b as Tower
		var u := t.garrison
		if t.working() and u != null and u.role() == MilitaryData.Role.SUPPORT and u.state == MilitaryUnit.State.STATIONED:
			_auras.append(_aura(u, t.act_center(), t.act_range()))
	for b in game.world.buildings:
		var br := b as BenchPost
		if br != null and br.working():
			for u in br.units():
				if u.role() == MilitaryData.Role.SUPPORT and u.state == MilitaryUnit.State.STATIONED and not u.out:
					_auras.append(_aura(u, br.act_center(), u.field_range()))
	for node in game.get_tree().get_nodes_in_group(Groups.FIELD_UNITS):
		var so := node as Soldier
		if not so.dead and so.unit.role() == MilitaryData.Role.SUPPORT and so.unit.out:
			_auras.append(_aura(so.unit, so.grid_pos, so.unit.field_range()))
	return _auras


static func _aura(u: MilitaryUnit, c: Vector2, r: float) -> Dictionary:
	return {"c": c, "r": r, "bonus": u.stat(MilitaryData.Stat.AURA), "slow": (u.data() as SupportData).necro_slow, "revive": u.stat(MilitaryData.Stat.REVIVE)}


## How many times as fast units downed on a bench of `post` revive: the
## strongest aura reaching any of its ground (no stacking); 1 outside any, and
## for a `unit` (null: anyone) no aura blesses.
static func revive_rate(game: Game, post: BenchPost, unit: MilitaryUnit = null) -> float:
	var best := 1.0
	if unit != null and not unit.data().blessable:
		return best
	for a in holy_auras(game):
		if post.yard_distance(a["c"]) <= a["r"]:
			best = maxf(best, a["revive"])
	return best


## The damage bonus (share) of the strongest aura over `pos` (grid); 0 outside.
## Auras never stack.
static func holy_bonus(game: Game, pos: Vector2) -> float:
	var best := 0.0
	for a in holy_auras(game):
		if pos.distance_to(a["c"]) <= a["r"]:
			best = maxf(best, a["bonus"])
	return best


## Is `pos` (grid) in a High Priest's aura? (The hook for revealing invisible
## enemies, once there are any.)
static func in_holy_aura(game: Game, pos: Vector2) -> bool:
	for a in holy_auras(game):
		if pos.distance_to(a["c"]) <= a["r"]:
			return true
	return false


## How many times as long a necromancer's raise takes at `pos` (grid): 1 outside
## any aura.
static func necro_slow(game: Game, pos: Vector2) -> float:
	var best := 1.0
	for a in holy_auras(game):
		if pos.distance_to(a["c"]) <= a["r"]:
			best = maxf(best, a["slow"])
	return best


# --- war cries (warriors) ------------------------------------------------------------

## How fast `holder`'s attack, summon and heal timers run (1 = normal): 1 + its
## war-cry haste while that lasts, times a siren's slow at `pos` (grid; INF:
## none). `holder`: a MilitaryUnit, Hero or Summon (each has
## cry_bonus / cry_until), or null.
static func haste(game: Game, holder: Object, pos := Vector2.INF) -> float:
	var unit := holder as MilitaryUnit
	var song := song_rate(game, pos, unit == null or unit.data().blessable) if pos != Vector2.INF else 1.0
	if holder == null or not is_instance_valid(game) or game.clock >= float(holder.get("cry_until")):
		return song
	return (1.0 + float(holder.get("cry_bonus"))) * song


## A warrior's war cry at `center` (grid): every ally within `radius` tiles,
## of any village (units out on a sortie, tower units by their tower's tile,
## summons, heroes) is hasted by `bonus` for `duration` s. Returns how many.
static func war_cry(game: Game, village: Village, center: Vector2, radius: float, bonus: float, duration: float) -> int:
	var holders: Array[Object] = []
	for b in game.world.towers():
		var t := b as Tower
		var u := t.garrison
		if t.working() and u != null and u.state == MilitaryUnit.State.STATIONED and t.act_center().distance_to(center) <= radius:
			holders.append(u)
	for node in game.get_tree().get_nodes_in_group(Groups.FIELD_UNITS):
		var so := node as Soldier
		if not so.dead and so.out_fighting() and so.grid_pos.distance_to(center) <= radius:
			holders.append(so.unit)
	for node in game.get_tree().get_nodes_in_group(Groups.HEROES):
		var h := node as Hero
		if not h.dead and h.grid_pos.distance_to(center) <= radius:
			holders.append(h)
	for node in game.get_tree().get_nodes_in_group(Groups.SUMMONS):
		var e := node as Summon
		if not e.dead and e.grid_pos.distance_to(center) <= radius:
			holders.append(e)
	for h in holders:
		_hasten(game, h, bonus, duration)
	burst(game, "war_cry", Iso.to_world(center), radius)
	village.sound("recruit", 0.15)
	return holders.size()


## One haste per holder, never stacked: a cry at least as strong as the one it
## has refills it (the stronger value, the later end); a weaker cry counts only
## once the stronger one has run out.
static func _hasten(game: Game, h: Object, bonus: float, duration: float) -> void:
	var now := game.clock
	var until: float = h.get("cry_until")
	var cur: float = h.get("cry_bonus")
	if now >= until or bonus > cur + 0.0001:
		h.set("cry_bonus", bonus)
		h.set("cry_until", now + duration)
	elif bonus >= cur - 0.0001:
		h.set("cry_until", maxf(until, now + duration))


# --- siren songs (docs/aquatic-design.md §6) ---------------------------------------------

## Every singing siren right now: [{"e": the siren, "c": grid centre, "r":
## radius, "slow", "pull"}], made once per frame.
static var _songs: Array[Dictionary] = []
static var _songs_frame := -1
static var _songs_game := 0


static func songs(game: Game) -> Array[Dictionary]:
	var frame := Engine.get_process_frames()
	if frame == _songs_frame and _songs_game == game.get_instance_id():
		return _songs
	_songs_frame = frame
	_songs_game = game.get_instance_id()
	_songs = []
	for node in game.get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		if e.dead or not e.fx.has(Enemy.FX_SONG):
			continue
		var sp := e.data() as SirenData
		_songs.append({"e": e, "c": e.grid_pos, "r": float(e.fx[Enemy.FX_SONG]), "slow": sp.song_slow if sp else 0.0, "pull": sp.song_pull if sp else 0.0})
	return _songs


## The strongest song over `pos` (grid): [strength 0..1 (1 - d / radius), its
## song entry]; [0, {}] outside every song or inside a High Priest's aura
## (which shields no one who isn't `blessable`).
static func song_at(game: Game, pos: Vector2, blessable := true) -> Array:
	var best := 0.0
	var which := {}
	for s in songs(game):
		var k := 1.0 - pos.distance_to(s["c"]) / maxf(s["r"], 0.01)
		if k > best:
			best = k
			which = s
	if best > 0.0 and blessable and in_holy_aura(game, pos):
		return [0.0, {}]
	return [best, which]


## How fast timers run at `pos` under the strongest song: 1 - slow x strength.
static func song_rate(game: Game, pos: Vector2, blessable := true) -> float:
	if not is_instance_valid(game) or game.world == null:
		return 1.0
	var s := song_at(game, pos, blessable)
	if float(s[0]) <= 0.0:
		return 1.0
	return maxf(1.0 - float(s[1]["slow"]) * float(s[0]), 0.05)
