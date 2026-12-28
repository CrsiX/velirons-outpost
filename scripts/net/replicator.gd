class_name Replicator
extends Node
## Keeps clients' worlds in step with the host's (docs/multiplayer-design.md §8.4).
##
## Host: SEND_INTERVAL times a second (real time) builds one snapshot per
## client with only what that player may know:
##   - entities: their own always; others' units, enemies and corpses only
##     where their village has surveillance; others' buildings once explored,
##     with live state only while watched (or public: the huts and the town
##     hall inside the walls, which everybody sees),
##   - their village: economy, army, its last stand, and everyone's standing / fallen,
##   - the wave, the game speed, game over,
##   - their log lines, toasts and sounds (their own village's, and the few
##     everyone hears: Game.sound_all), floating texts and arrows they can see,
##     newly explored tiles and warning lights,
##   - trees felled since the game began (to everyone: the map is shared).
## Only changes since the last snapshot are sent.
## Client: creates, updates and removes the matching entities, which don't
## simulate (Game.is_client); units glide to their new positions.

const SEND_INTERVAL := 0.1
const ENEMY_SCRIPT := preload("res://scripts/units/enemy.gd")
const SOLDIER_SCRIPT := preload("res://scripts/units/soldier.gd")
const SUMMON_SCRIPT := preload("res://scripts/units/summon.gd")
const CORPSE_SCRIPT := preload("res://scripts/units/corpse.gd")
const CARAVAN_SCRIPT := preload("res://scripts/units/caravan.gd")
const TRADE_CARAVAN_SCRIPT := preload("res://scripts/units/trade_caravan.gd")

## Deliberate debug output: with the NET_DEBUG environment variable set, the host prints
## each snapshot's size and the client how long applying one took. Read once, when the
## script loads, not on every snapshot.
static var _debug := OS.has_environment("NET_DEBUG")

var game: Game
var hosting := false
var _timer := 0.0
## Host, per peer id: {"known": {nid: state}, "ev": [], "to": [], "ft": [], "fx": [], "sn": [],
## "ex": PackedInt32Array, "full": bool, "vd": last village data}
var _peers: Dictionary = {}
## Host: every tree felled since the game began (map indices). A client that
## (re)loads gets them all (its map may be older); after that only new ones.
var _felled := PackedInt32Array()
## Client: the heroes (by nid) it has had a state of. A hero out of sight stays
## in it: she is the same node when she is seen again.
var _seen_heroes: Dictionary[int, bool] = {}
## Client: the Death Priests' rays, by the nid of their post (a Tower or a Soldier).
var _death_rays: Dictionary[int, DeathRay] = {}


func setup(p_game: Game, p_hosting: bool) -> void:
	game = p_game
	hosting = p_hosting
	process_mode = Node.PROCESS_MODE_ALWAYS
	if hosting:
		for v in game.villages:
			v.events.logged.connect(_on_logged.bind(v.id))
		game.fog.explored_changed.connect(_on_explored)
		game.world.tree_felled.connect(_on_tree_felled)
		game.world.tree_woke.connect(_on_tree_woke)


# --- host ------------------------------------------------------------------------------

## A client just (re)loaded the level: send it everything next time.
func reset_peer(id: int) -> void:
	_peers[id] = {
		"known": {},
		"ev": [],
		"to": [],
		"ft": [],
		"fx": [],
		"sn": [],
		"ex": PackedInt32Array(),
		"full": true,
		"vd": {},
		"tf": _felled.duplicate(),
		"tw": PackedInt32Array(),
	}


## A client dropped out: nothing more is queued for it. Coming back it has a new
## peer id, and starts over with reset_peer.
func forget_peer(id: int) -> void:
	_peers.erase(id)


## Whether the host keeps state and queues news for peer `id`.
func is_tracking(id: int) -> bool:
	return _peers.has(id)


func _peers_of(vid: int) -> Array[int]:
	var out: Array[int] = []
	for id in _peers:
		var v := Net.village_of_peer(id)
		if v and v.id == vid:
			out.append(id)
	return out


func _on_logged(level: EventLog.Level, text: String, vid: int) -> void:
	for id in _peers_of(vid):
		_peers[id]["ev"].append([level, text])


func _on_explored(vid: int, tiles: Array[Vector2i]) -> void:
	for id in _peers_of(vid):
		var ex: PackedInt32Array = _peers[id]["ex"]
		for t in tiles:
			ex.append(game.map.index(t))
		_peers[id]["ex"] = ex


## A tree woke up as a wrathwood: gone without falling (a client joining
## later just gets it among the felled ones).
func _on_tree_woke(t: Vector2i) -> void:
	var i := game.map.index(t)
	_felled.append(i)
	for id in _peers:
		var tw: PackedInt32Array = _peers[id]["tw"]
		tw.append(i)
		_peers[id]["tw"] = tw


func _on_tree_felled(t: Vector2i) -> void:
	var i := game.map.index(t)
	_felled.append(i)
	for id in _peers:
		var tf: PackedInt32Array = _peers[id]["tf"]
		tf.append(i)
		_peers[id]["tf"] = tf


## A toast for village `vid`'s player (Village.toast on the host).
func toast(vid: int, text: String, col: Color) -> void:
	for id in _peers_of(vid):
		_peers[id]["to"].append([text, col])


## A sound for village `vid`'s player (Village.sound on the host).
func sound(vid: int, sound_name: String, pitch_jitter: float) -> void:
	for id in _peers_of(vid):
		_peers[id]["sn"].append([sound_name, pitch_jitter])


## A sound for every player but village `except_vid`'s (-1: everyone; Game.sound_all).
func sound_all(sound_name: String, pitch_jitter: float, except_vid: int) -> void:
	for id in _peers:
		var v := Net.village_of_peer(id)
		if v and v.id != except_vid:
			_peers[id]["sn"].append([sound_name, pitch_jitter])


## A floating text at world position `pos`, for every player who watches it.
func float_text(text: String, pos: Vector2, col: Color) -> void:
	var t := Iso.to_tile(pos)
	for id in _peers:
		var v := Net.village_of_peer(id)
		if v and game.fog.is_watched_by(v.id, t):
			_peers[id]["ft"].append([text, pos, col])


## A unit's shot (an AttackData id) from `from` to `to`, for those who watch it.
func shot(attack: String, from: Vector2, to: Vector2) -> void:
	_fx_for(to, ["shot", attack, from, to])


## An effect (explosion, heal ring, warp) at `at`, for those who watch it.
func burst(kind: String, at: Vector2, radius: float, angle := 0.0) -> void:
	_fx_for(at, ["burst", kind, at, radius, angle])


## A hero's swing for her arm on the clients who watch her (HeroLook):
## [weapon, seconds into it, haste, facing left], or [] when its wind-up went back.
func hero_swing(h: Hero, swing: Array) -> void:
	_fx_for(h.position, ["swing", h.nid, swing])


func _fx_for(at: Vector2, fx: Array) -> void:
	var t := Iso.to_tile(at)
	for id in _peers:
		var v := Net.village_of_peer(id)
		if v and game.fog.is_watched_by(v.id, t):
			_peers[id]["fx"].append(fx)


func _process(delta: float) -> void:
	if not hosting:
		return
	_timer -= delta / maxf(Engine.time_scale, 0.001)
	if _timer > 0.0:
		return
	_timer = SEND_INTERVAL
	var peers := Net.client_peers()
	if peers.is_empty():
		return
	# Every entity's state once, then each client's share of it.
	# Each: [nid, type, spawn, state, tile, owner vid, public].
	var all: Array[Array] = []
	for b in game.world.buildings:
		# A hall's bench travels in its hall's state; World.buildings holds no freed building.
		if b.nid > 0 and not b is HallBench:
			all.append([
				b.nid,
				"b",
				_building_spawn(b),
				_building_state(b),
				b.tile,
				b.village.id if b.village else -1,
				b is Hut or b is TownHall,
			])
	for n in get_tree().get_nodes_in_group(Groups.REPLICATED):
		if not is_instance_valid(n) or n is Building or n.is_queued_for_deletion():
			continue
		var d := _describe(n)
		if not d.is_empty():
			all.append(d)
	for id in peers:
		if not _peers.has(id):
			reset_peer(id)
		var snap := _snapshot_for(id, all)
		if _debug:
			print("snapshot to %d: %d bytes, %d spawns" % [id, var_to_bytes(snap).size(), (snap["sp"] as Array).size()])
		Net.send_snapshot(id, snap)


func _snapshot_for(id: int, all: Array[Array]) -> Dictionary:
	var p: Dictionary = _peers[id]
	var v := Net.village_of_peer(id)
	var vid := v.id
	var known: Dictionary = p["known"]
	var seen := {}
	var sp := []
	var up := {}
	for e in all:
		var nid: int = e[0]
		var type: String = e[1]
		var own: bool = e[5] == vid
		var tile: Vector2i = e[4]
		var state: Dictionary = e[3]
		if type == "b":
			if not own and not game.fog.is_explored_by(vid, tile):
				continue
			if not own and not e[6] and not game.fog.is_watched_by(vid, tile):
				# Others' buildings: only what they looked like.
				var look := {"c": state["c"]}
				for k in ["l", "dv"]:
					if state.has(k):
						look[k] = state[k]
				state = look
		elif not own and not game.fog.is_watched_by(vid, tile):
			continue
		seen[nid] = true
		if not known.has(nid):
			sp.append([nid, type, e[2], state])
			known[nid] = state
		elif known[nid] != state:
			up[nid] = state
			known[nid] = state
	var de := []
	for nid in known.keys():
		if not seen.has(nid):
			var o: Object = game.entity(nid)
			# Buildings stay as last seen while out of sight; gone ones are removed.
			if o is Building and is_instance_valid(o) and not (o as Node).is_queued_for_deletion():
				continue
			de.append(nid)
			known.erase(nid)
	var out := {"sp": sp, "up": up, "de": de}
	var vd := _village_data(v)
	if vd != p["vd"]:
		out["vd"] = vd
		p["vd"] = vd
	for k in ["ev", "to", "ft", "fx", "sn"]:
		if not p[k].is_empty():
			out[k] = p[k]
			p[k] = []
	if p["full"]:
		out["exa"] = game.fog.explored_of[vid]
		p["full"] = false
		p["ex"] = PackedInt32Array()
	elif not p["ex"].is_empty():
		out["ex"] = p["ex"]
		p["ex"] = PackedInt32Array()
	if not p["tf"].is_empty():
		out["tf"] = p["tf"]
		p["tf"] = PackedInt32Array()
	if not p["tw"].is_empty():
		out["tw"] = p["tw"]
		p["tw"] = PackedInt32Array()
	out["wl"] = game.world.warnings.compute_spots(vid) if game.world.warnings.enabled() else []
	return out


func _village_data(v: Village) -> Dictionary:
	var army := []
	for u in v.army.units:
		army.append([
			u.nid,
			String(u.kind),
			u.level,
			u.state,
			game.id_of(u.post),
			u.train_xp,
			u.uid,
			u.travel_to.id if u.travel_to else -1,
			snappedf(u.hp, 0.5),
			ceilf(u.revive_left),
			u.slot,
			u.out,
			u.revive_at_post,
		])
	var w := game.waves
	# Map objects' states (docs/world-design.md §9), global unlocks, relics.
	var objs := []
	var sacks := []
	for o in game.world.map_objects:
		if o.data.get("sack", false):
			sacks.append([o.index, o.tile, (o as Treasure).reward().has("equipment")])  # (an item's sack: unnamed)
		else:
			objs.append([o.index] + o.net_state())
	return {
		"objs": objs,
		"sacks": sacks,
		"unl": DataTable.plain(game.unlocks.keys()),
		"rel": DataTable.plain(v.relics),
		"arm": DataTable.plain(v.armoury.items),
		"armr": v.armoury.reserved,
		"offers": Market.offers_for(v),
		"eco": [v.economy.amount("gold"), v.economy.amount("food"), v.economy.amount("materials")],
		"starve": [v.population.starving, snappedf(v.population.starve_timer, 0.1)],
		"stand": [snappedf(v.last_stand, 0.1), v.stand_unpaid, v.hall_lost],
		"res": [
			DataTable.plain(v.research.done),
			String(v.research.current),
			snappedf(v.research.progress, 0.1),
			DataTable.plain(v.research.locked),
			v.research.paid.to_dict(),
		],
		"army": army,
		"fallen": game.villages.map(func(o: Village) -> bool: return o.fallen),
		"wave": [w.wave, snappedf(w.countdown, 0.1), w.in_progress(), w.enemies_left(), w.can_call()],
		"speed": game.speed_index,
		"paused": get_tree().paused,
		"over": game.game_over,
	}


func _building_spawn(b: Building) -> Dictionary:
	var s := {
		"k": String(b.kind),
		"t": b.tile,
		"v": b.village.id if b.village else -1,
		"f": b is StaticPiece and (b as StaticPiece).flip,
		"u": b.uid,
	}
	if b.made_of != &"stone":
		s["m"] = String(b.made_of)
	return s


func _building_state(b: Building) -> Dictionary:
	var st := {"c": b.complete, "p": snappedf(b.progress, 0.1), "g": 0}
	if b.paid_share != 1.0:
		st["ps"] = b.paid_share  # (a restored ruin: cheaper, so less of a refund)
	if b.upgrading:
		st["u"] = snappedf(b.upgrade_progress, 0.1)
	if b.tearing_down:
		st["td"] = snappedf(b.teardown_progress, 0.1)
	if b.repairing:
		st["rp"] = snappedf(b.repair_progress, 0.1)
		st["rpt"] = b.repair_time
	if b.level != 1:
		st["l"] = b.level
	if b.hp < b.max_hp():
		st["hp"] = ceilf(b.hp)
	if b.devastated:
		st["dv"] = true
	if b is Tower:
		st["en"] = b.enchanted > 0.0
		if (b as Tower).targeting != &"default":
			st["tg"] = String((b as Tower).targeting)
		var ray: Array = (b as Tower).garrison.behavior.net_state() if (b as Tower).garrison != null else []
		if not ray.is_empty():
			st["ray"] = ray
	if b is MilitaryPost:
		# Every slot: [unit id, kind, level, train xp, out, downed]; and who's marching in.
		var sl := []
		var inc := []
		for i in b.slots.size():
			var g: MilitaryUnit = b.slots[i]
			sl.append([g.nid, String(g.kind), g.level, snappedf(g.train_xp, 1.0), g.out, g.is_downed()] if g else [])
			inc.append(b.incoming_slots[i].nid if b.incoming_slots[i] else 0)
		st["sl"] = sl
		st["in"] = inc
	if b is TownHall and (b as TownHall).bench != null:
		var be := (b as TownHall).bench
		var bu: MilitaryUnit = be.slots[0]
		st["bn"] = be.nid
		if bu:
			st["bsl"] = [bu.nid, String(bu.kind), bu.level, snappedf(bu.train_xp, 1.0), bu.out, bu.is_downed()]
		else:
			st["bsl"] = []
		st["bin"] = be.incoming_slots[0].nid if be.incoming_slots[0] else 0
	if b is Hut:
		st["r"] = b.ruined
		st["res"] = game.id_of(b.resident)
	if b is Workplace:
		st["w"] = game.id_of(b.worker)
	if b is Larder:
		st["fs"] = int(b.stored)
	if b is Market:
		st["mk"] = (b as Market).net_state()
	if b is TrainingGrounds:
		st["th"] = game.id_of(b.trainee_hero)
	return st


## [nid, type, spawn, state, tile, owner village id, public]
func _describe(n: Node) -> Array:
	var vid := -1
	var v := n.get("village") as Village
	if v != null:
		vid = v.id
	if n is Hero:
		var h := n as Hero
		# Her XP rounded down: clients only show it.
		return [
			h.nid,
			"h",
			{"v": vid},
			_unit_state(h).merged({
				"h": h.at_home,
				"m": h.mode,
				"xp": floorf(h.xp),
				"lv": h.level,
				"hp": snappedf(h.hp, 0.5),
				"mhp": h.max_hp(),
				"d": h.dead,
				"st": h.support_target.id if h.support_target else -1,
				"s": h.status_text(),
				"ih": h.in_hall,
				"eq": h.equipped_plain(),
				"hm": h.hammering(),
			}),
			h.current_tile(),
			vid,
			false,
		]
	if n is Civilian:
		var c := n as Civilian
		if c.dead:
			return []
		return [
			c.nid,
			"c",
			{"r": String(c.role), "v": vid, "u": c.uid},
			_unit_state(c).merged({
				"h": c.at_home,
				"s": c.status_text(),
				"hut": game.id_of(c.home_building()),
				"hp": snappedf(c.hp, 0.5),
			}),
			c.current_tile(),
			vid,
			false,
		]
	if n is Enemy:
		var e := n as Enemy
		var thief := e.behavior as ThiefBehavior
		var necro := e.behavior as NecromancerBehavior
		var vulture := e.behavior as VultureBehavior
		var egg := e.behavior as EggBehavior
		# A hatched egg's shell stays a while.
		if e.dead and not e.stays_when_dead():
			return []
		return [
			e.nid,
			"e",
			{
				"k": String(e.kind),
				"u": e.uid,
				"v": e.target_village.id if is_instance_valid(e.target_village) else -1,
				"c": e.look.color,
			},
			_unit_state(e).merged({
				"hp": snappedf(e.hp, 0.5),
				"mhp": e.max_hp,
				"lg": thief.loot_gold if thief != null else 0,
				"lc": thief != null and thief.loot_cargo != null,
				"rz": e.is_raised(),
				"ud": e.is_undead(),
				"sh": egg != null and egg.shell,
				"air": e.flight != null and e.flight.is_bat(),
				"ld": e.flight != null and e.flight.is_landed(),
				"fd": vulture.meals if vulture != null else 0,
				"fa": e.is_faded(),
				"ch": necro.channel_to if necro != null and necro.channel_to != Vector2.INF else null,
				"dv": int(e.water.state) if e.water != null else 0,
				"efx": e.fx,
				"k": String(e.kind),
				"u": e.uid,
				"mt": String(e.mount.animal) if e.mount != null else "",
				"mh": snappedf(e.mount_hp(), 0.5),
				"mm": e.mount.max_hp if e.mount != null else 0.0,
				"cg": e.mount != null and e.mount.charge_ready,
			}),
			e.current_tile(),
			-1,
			false,
		]
	if n is Soldier:
		var s := n as Soldier
		vid = s.unit.village.id if s.unit.village else -1
		var sst := _unit_state(s).merged({
			"hp": snappedf(s.unit.hp, 0.5),
			"l": s.unit.level,
			"k": String(s.unit.kind),
		})
		var ray := s.unit.behavior.net_state()
		if not ray.is_empty():
			sst["ray"] = ray
		return [
			s.nid,
			"s",
			{"k": String(s.unit.kind), "n": s.unit.nid, "v": vid},
			sst,
			s.current_tile(),
			vid,
			false,
		]
	if n is Summon:
		var el := n as Summon
		if el.dead:
			return []
		return [
			el.nid,
			"el",
			{"v": vid, "u": el.uid, "sm": el.summon},
			_unit_state(el).merged({"hp": snappedf(el.hp, 0.5), "mhp": el.max_hp}),
			el.current_tile(),
			vid,
			false,
		]
	if n is TradeCaravan:
		var tc := n as TradeCaravan
		if tc.dead:
			return []
		return [
			tc.nid,
			"tc",
			{"tr": int(tc.trip), "v": tc.village.id if tc.village else -1, "u": tc.uid},
			_unit_state(tc).merged({"hp": snappedf(tc.hp, 0.5)}),
			tc.current_tile(),
			vid,
			false,
		]
	if n is Caravan:
		var ca := n as Caravan
		return [
			ca.nid,
			"ca",
			{"from": ca.from.id, "to": ca.to.id, "u": ca.uid},
			_unit_state(ca),
			ca.current_tile(),
			vid,
			false,
		]
	if n is Corpse:
		var co := n as Corpse
		return [
			co.nid,
			"co",
			{"k": String(co.kind), "u": co.uid, "p": co.grid_pos},
			{"a": snappedf(co.modulate.a, 0.1), "dn": co.downed},
			co.tile(),
			-1,
			false,
		]
	return []


func _unit_state(u: Unit) -> Dictionary:
	return {
		"p": u.grid_pos.snapped(Vector2(0.01, 0.01)),
		"fx": u.sprite.flip_h,
		"vis": u.visible,
		"rot": snappedf(u.sprite.rotation + u.rig.rotation, 0.05),
		"po": Poison.of(u) != null,
	}


# --- client -------------------------------------------------------------------------------

func apply(d: Dictionary) -> void:
	var t0 := Time.get_ticks_msec()
	_apply(d)
	if _debug:
		print("applied snapshot in %d ms (%d spawns)" % [Time.get_ticks_msec() - t0, (d.get("sp", []) as Array).size()])


## Client: the ray shown on the post (a Tower or a Soldier) with id `nid`, or null.
func death_ray_of(nid: int) -> DeathRay:
	var ray: Variant = _death_rays.get(nid)
	return ray if is_instance_valid(ray) else null


func _apply(d: Dictionary) -> void:
	if d.has("vd"):
		_apply_village(d["vd"])
	if d.has("exa"):
		var e: PackedByteArray = d["exa"]
		var tiles: Array[Vector2i] = []
		for i in e.size():
			if e[i] == 1:
				tiles.append(Vector2i(i % game.map.size, i / game.map.size))
		game.fog.explore_tiles(tiles, game.player_village.id)
	if d.has("ex"):
		var tiles: Array[Vector2i] = []
		for i in (d["ex"] as PackedInt32Array):
			tiles.append(Vector2i(i % game.map.size, i / game.map.size))
		game.fog.explore_tiles(tiles, game.player_village.id)
	for i in (d.get("tf", PackedInt32Array()) as PackedInt32Array):
		var t := Vector2i(i % game.map.size, i / game.map.size)
		if game.world.is_tree(t):
			game.world.remove_tree(t)
	for i in (d.get("tw", PackedInt32Array()) as PackedInt32Array):
		var t := Vector2i(i % game.map.size, i / game.map.size)
		if game.world.is_tree(t):
			game.world.remove_tree(t, false)
	# Buildings first: units refer to them (huts, posts).
	var sp: Array = d.get("sp", [])
	for s in sp:
		if s[1] == "b":
			_spawn(s[0], s[1], s[2], s[3])
	for s in sp:
		if s[1] != "b":
			_spawn(s[0], s[1], s[2], s[3])
	var up: Dictionary = d.get("up", {})
	for nid in up:
		var o: Object = game.entity(nid)
		if o != null:
			_apply_state(o, up[nid])
	for nid in d.get("de", []):
		_despawn(nid)
	for e in d.get("ev", []):
		game.player_village.events.add(e[0], e[1])
	for t in d.get("to", []):
		game.hud.toast(t[0], t[1])
	for f in d.get("ft", []):
		game.world.float_text(f[0], f[1], f[2])
	for s in d.get("sn", []):
		Sfx.play(s[0], s[1])
	for f in d.get("fx", []):
		match f[0]:
			"shot":
				var sh := Shot.new()
				game.world.effects.add_child(sh)
				sh.fly(AttackData.find(StringName(str(f[1]))), f[2], f[3])
			"burst":
				var b: Node2D = Combat.BURST_SCRIPT.new()
				b.setup(f[1], f[3], float(f[4]) if f.size() > 4 else 0.0)
				b.position = f[2]
				game.world.effects.add_child(b)
			"swing":
				var sh_hero := game.entity(f[1]) as Hero
				if sh_hero != null:
					sh_hero.look.net_swing(f[2])
	game.world.warnings.show_net(d.get("wl", []))


func _apply_village(vd: Dictionary) -> void:
	var v := game.player_village
	for e in vd.get("objs", []):
		var o := game.world.map_object(int(e[0]))
		if o:
			o.apply_net_state((e as Array).slice(1))
	for k in vd.get("unl", []):
		var key := StringName(str(k))
		if not game.unlocks.has(key):
			game.unlocks[key] = true
			game.world.on_unlocked(key)
			game.hud.refresh_soon()
	v.relics.assign(vd.get("rel", []))
	v.armoury.reserved = int(vd.get("armr", 0))
	v.net_offers.assign(vd.get("offers", []))
	if vd.get("arm", []) != DataTable.plain(v.armoury.items):
		v.armoury.set_items(vd.get("arm", []))
	game.world.sync_net_sacks(vd.get("sacks", []))
	var eco: Array = vd["eco"]
	v.economy.set_amounts({"gold": eco[0], "food": eco[1], "materials": eco[2]})
	var starve: Array = vd["starve"]
	v.population.starving = starve[0]
	v.population.starve_timer = starve[1]
	var stand: Array = vd.get("stand", [-1.0, false, false])
	v.last_stand = stand[0]
	v.stand_unpaid = stand[1]
	v.hall_lost = stand[2]
	var res: Array = vd.get("res", [[], "", 0.0, [], 0])
	var r := v.research
	var newly := (res[0] as Array).size() != r.done.size()
	r.done.assign(res[0])
	r.current = StringName(str(res[1]))
	r.progress = res[2]
	r.locked.assign(res[3])
	r.paid = Cost.from_dict(res[4])
	if newly:
		r.reapply()  # (what is already in play: walking speeds, shared vision)
		r.changed.emit()
	# Army: keep our MilitaryUnit objects, keyed by id.
	var keep := {}
	for a in vd["army"]:
		var u := game.entity(a[0]) as MilitaryUnit
		if u == null:
			u = MilitaryUnit.new(a[1])
			u.nid = a[0]
			u.village = v
			game.register_as(u, a[0])
		if u.kind != a[1]:
			u.set_kind(a[1])  # specialised
		u.level = a[2]
		u.state = a[3]
		u.post = game.entity(a[4]) as MilitaryPost
		u.train_xp = a[5]
		u.uid = a[6]
		u.travel_to = game.villages[a[7]] if a[7] >= 0 else null
		u.hp = a[8]
		u.revive_left = a[9]
		u.slot = a[10]
		u.out = a[11]
		u.revive_at_post = a[12]
		keep[u] = true
	var units: Array[MilitaryUnit] = []
	for u in keep:
		units.append(u)
	# Units that left the army (sent to another village) are not ours to name any more.
	for u in v.army.units:
		if not keep.has(u):
			game.unregister(u.nid)
	v.army.units = units
	v.army.changed.emit()
	var fallen: Array = vd["fallen"]
	var fell := false
	for i in mini(fallen.size(), game.villages.size()):
		if game.villages[i].fallen != fallen[i]:
			game.villages[i].fallen = fallen[i]
			fell = true
	if fell:
		game.world.refresh_village_labels()
	var w: Array = vd["wave"]
	game.waves.set_net_state(w[0], w[1], w[2], w[3], w[4])
	if vd["speed"] != game.speed_index:
		game.speed_index = vd["speed"]
		Engine.time_scale = maxf(Game.SPEEDS[vd["speed"]], 1.0)
		game.events.debug("game speed: %s" % Game.speed_name(Game.SPEEDS[vd["speed"]]))
		game.speed_changed.emit(vd["speed"])
	game.hud.set_host_paused(vd["paused"] or Game.SPEEDS[vd["speed"]] == 0.0)
	if vd["over"] and not game.game_over:
		game.game_over = true
		game.hud.show_game_over(
				"The outposts have fallen",
				"Every village has fallen.\nYou held out for %d waves." % maxi(game.waves.wave - 1, 0),
		)


func _spawn(nid: int, type: String, s: Dictionary, st: Dictionary) -> void:
	if game.entity(nid) != null:
		_apply_state(game.entity(nid), st)
		return
	var o: Node = null
	match type:
		"b":
			var kind := StringName(str(s["k"]))
			var b := BuildingData.find(kind).new_building()
			if b is StaticPiece:
				(b as StaticPiece).flip = s["f"]
			b.made_of = StringName(str(s.get("m", "stone")))
			b.village = game.villages[s["v"]] if int(s["v"]) >= 0 else null
			# A village of the map nobody plays.
			b.abandoned = b.village == null and BuildingData.placed_by_map(kind)
			b.nid = nid
			b.uid = s["u"]
			game.register_as(b, nid)
			b.setup(game, kind, s["t"], st["c"])
			game.world.add_building(b)
			o = b
		"h":
			var hv := game.villages[s["v"]]
			o = hv.hero
			o.nid = nid
			game.register_as(o, nid)
		"c":
			var cv := game.villages[s["v"]]
			var role := StringName(str(s["r"]))
			var c: Civilian = Population.ROLE_SCRIPTS[role].new()
			c.village = cv
			c.uid = s["u"]
			c.setup(game, role)
			c.nid = nid
			game.register_as(c, nid)
			game.world.objects.add_child(c)
			if cv == game.player_village:
				cv.population.civilians.append(c)
				cv.population.changed.emit()
			o = c
		"e":
			var e: Enemy = ENEMY_SCRIPT.new()
			e.setup(game, [Vector2i(Vector2(st["p"]).round())] as Array[Vector2i], 1.0, s["k"])
			e.look.set_color(s.get("c", ""))
			e.uid = s["u"]
			# -1: a wild one, no village.
			e.target_village = game.villages[s["v"]] if int(s["v"]) >= 0 else null
			e.nid = nid
			game.register_as(e, nid)
			game.world.objects.add_child(e)
			o = e
		"s":
			var u := game.entity(s["n"]) as MilitaryUnit
			if u == null:
				u = MilitaryUnit.new(s["k"])
				u.village = game.villages[s["v"]] if s["v"] >= 0 else null
			var so: Soldier = SOLDIER_SCRIPT.new()
			so.setup(game, u, Vector2i(Vector2(st["p"]).round()))
			so.nid = nid
			game.register_as(so, nid)
			game.world.objects.add_child(so)
			o = so
		"el":
			var el: Summon = SUMMON_SCRIPT.new()
			el.village = game.villages[s["v"]] if s["v"] >= 0 else null
			var t := Vector2i(Vector2(st["p"]).round())
			el.setup(game, t, t, st["mhp"], 0.0, s.get("sm", "earth"))
			el.uid = s["u"]
			el.nid = nid
			game.register_as(el, nid)
			game.world.objects.add_child(el)
			o = el
		"ca":
			var ca: Caravan = CARAVAN_SCRIPT.new()
			ca.setup(game, game.villages[s["from"]], game.villages[s["to"]], {}, 0.0)
			ca.uid = s["u"]
			ca.nid = nid
			game.register_as(ca, nid)
			game.world.objects.add_child(ca)
			o = ca
		"tc":
			var tc: TradeCaravan = TRADE_CARAVAN_SCRIPT.new()
			tc.init_cart(
					game,
					null,
					int(s["tr"]) as TradeCaravan.Trip,
					{},
					game.villages[s["v"]] if s["v"] >= 0 else null,
			)
			tc.uid = s["u"]
			tc.nid = nid
			game.register_as(tc, nid)
			game.world.objects.add_child(tc)
			o = tc
		"co":
			var co: Corpse = CORPSE_SCRIPT.new()
			co.setup(game, s["k"], 0, s["p"])
			co.uid = s["u"]
			co.nid = nid
			game.register_as(co, nid)
			game.world.decals.add_child(co)
			game.corpses.corpses.append(co)
			game.corpses.changed.emit()
			o = co
	if o:
		_apply_state(o, st, true)


func _apply_state(o: Object, st: Dictionary, first: bool = false) -> void:
	if o is Building:
		_apply_building(o as Building, st)
		return
	if o is Corpse:
		(o as Corpse).modulate.a = st.get("a", 1.0)
		(o as Corpse).net_downed(bool(st.get("dn", false)))
		return
	if o is Unit:
		var u := o as Unit
		u.net_move(st["p"], first)
		u.sprite.flip_h = st["fx"]
		# The host's walk sway and blow tilt (Unit.rig) together, in one number:
		# the client runs no blow tweens of its own.
		u.sprite.rotation = st.get("rot", 0.0)
		# The host's "vis" is its own fog's; an enemy follows ours (Enemy._process).
		if not (u is Enemy):
			u.visible = st["vis"]
		Poison.show_on(u, st.get("po", false))
	if o is TradeCaravan:
		(o as TradeCaravan).hp = float(st.get("hp", (o as TradeCaravan).hp))
		(o as TradeCaravan).queue_redraw()
	if o is Civilian:
		var c := o as Civilian
		c.at_home = st.get("h", c.at_home)
		c.net_status = st.get("s", "")
		var home: Object = game.entity(st.get("hut", 0))
		if home is Hut:
			c.hut = home as Hut
		elif home is TownHall:
			(home as TownHall).resident = c
		if st.has("hp") and not (c is Hero):
			c.hp = st["hp"]
			c.queue_redraw()
	if o is Hero:
		var h := o as Hero
		h.mode = st["m"]
		h.xp = float(st["xp"])
		# Not for the level she already had when we joined.
		if _seen_heroes.has(h.nid) and int(st.get("lv", 0)) > h.level and h.visible:
			h.play_level_up_fx()
		_seen_heroes[h.nid] = true
		h.level = st.get("lv", 0)
		h.hp = st["hp"]
		h.base_max_hp = st["mhp"]
		h.dead = st["d"]
		h.support_target = game.villages[st["st"]] if st["st"] >= 0 else null
		h.in_hall = st.get("ih", false)
		h.look.net_hammering = st.get("hm", false)
		var eqd: Dictionary = st.get("eq", {})
		if eqd != h.equipped_plain():
			h.equipped.assign(eqd)
			h.apply_equipment()
		h.queue_redraw()
		h.changed.emit()
	if o is Soldier:
		var so := o as Soldier
		if so.unit.nid == 0 or game.entity(so.unit.nid) != so.unit:  # someone else's unit: keep its stand-in up to date
			if so.unit.kind != st.get("k", so.unit.kind):
				so.unit.set_kind(st["k"])
			so.unit.level = st.get("l", 0)
		if so.sprite.get_meta("unit_kind", so.unit.kind) != so.unit.kind:  # specialised while out
			so.refresh_kind()
		so.unit.hp = st.get("hp", so.unit.hp)
		_show_ray(so.nid, so, so.unit, st.get("ray", []))
		so.queue_redraw()
	if o is Enemy or o is Summon:
		o.hp = st["hp"]
		o.max_hp = st["mhp"]
		(o as CanvasItem).queue_redraw()
	if o is Enemy:
		var en := o as Enemy
		var thief := en.behavior as ThiefBehavior
		if thief != null:
			if bool(st.get("lc", false)) == (thief.loot_cargo == null):
				# Only whether it carries one is sent: an empty haul shows the sack.
				thief.set_cargo(en, TradeCaravan.Haul.new() if st.get("lc", false) else null)
			if int(st.get("lg", 0)) != thief.loot_gold:
				thief.set_loot(en, int(st.get("lg", 0)))
		if st.get("rz", false) and not en.is_raised():
			en.undeath = Enemy.Undeath.RAISED
			en.modulate = Color(0.7, 1.0, 0.75, 0.8)
		if st.get("ud", false) and not en.is_undead():
			en.make_undead(null)
		var egg := en.behavior as EggBehavior
		if st.get("sh", false) and egg != null:
			egg.net_shell(en)
		if bool(st.get("air", false)) != (en.flight != null and en.flight.is_bat()):
			en.set_airborne(bool(st.get("air", false)))
		if bool(st.get("ld", false)) != (en.flight != null and en.flight.is_landed()):
			en.set_landed(bool(st.get("ld", false)))
		var ghost := en.behavior as GhostBehavior
		if ghost != null and bool(st.get("fa", false)) != ghost.faded:
			ghost.set_faded(en, bool(st.get("fa", false)))
		var vulture := en.behavior as VultureBehavior
		if vulture != null and int(st.get("fd", 0)) != vulture.meals:
			vulture.set_meals(en, int(st.get("fd", 0)))
		var ch: Variant = st.get("ch")
		var necro := en.behavior as NecromancerBehavior
		if necro != null:
			necro.channel_to = Vector2(ch) if ch != null else Vector2.INF
		if en.water != null:
			en.water.net_dive(int(st.get("dv", 0)))
		en.fx = st.get("efx", {})
		# A rider that lost its mount has a new number on the host; the host's rules.
		en.uid = int(st.get("u", en.uid))
		en.net_mount(
				StringName(str(st.get("k", en.kind))),
				StringName(str(st.get("mt", ""))),
				float(st.get("mh", 0.0)),
				float(st.get("mm", 0.0)),
				bool(st.get("cg", false)),
		)


func _apply_building(b: Building, st: Dictionary) -> void:
	var was_complete := b.complete
	b.complete = st["c"]
	b.progress = st.get("p", b.progress)
	b.paid_share = st.get("ps", 1.0)
	b.upgrading = st.has("u")
	b.upgrade_progress = st.get("u", 0.0)
	if st.has("td") != b.tearing_down:
		b.set_tearing_down(st.has("td"))
	b.teardown_progress = st.get("td", 0.0)
	b.level = st.get("l", 1)
	b.hp = st.get("hp", b.max_hp())
	b.repairing = st.has("rp")
	b.repair_progress = st.get("rp", 0.0)
	b.repair_time = st.get("rpt", 1.0)
	if st.get("dv", false) != b.devastated:
		b.set_devastated(st.get("dv", false))
	if b is Tower:
		b.enchanted = 1.0 if st.get("en", false) else 0.0
		(b as Tower).targeting = st.get("tg", "default")
	if b is MilitaryPost:
		b.fit_slots()
		var sl: Array = st.get("sl", [])
		var inc: Array = st.get("in", [])
		for i in b.slots.size():
			b.slots[i] = _garrison_for(b, i, sl[i] if i < sl.size() else [])
			b.incoming_slots[i] = game.entity(inc[i]) as MilitaryUnit if i < inc.size() else null
	if b is Tower:
		_show_ray(b.nid, b, (b as Tower).garrison, st.get("ray", []))
	if b is TownHall and (b as TownHall).bench != null and st.has("bn"):
		var be := (b as TownHall).bench
		if be.nid != int(st["bn"]):
			be.nid = int(st["bn"])
			game.register_as(be, be.nid)  # (the host's id for it: units name it as their post)
		be.fit_slots()
		be.slots[0] = _garrison_for(be, 0, st.get("bsl", []))
		be.incoming_slots[0] = game.entity(st.get("bin", 0)) as MilitaryUnit
		be.refresh()
	if b is Hut:
		b.ruined = st.get("r", false)
		b.resident = game.entity(st.get("res", 0)) as Civilian
	if b is Workplace:
		b.worker = game.entity(st.get("w", 0)) as Civilian
	if b is Larder:
		b.stored = st.get("fs", 0)
	if b is Market and st.has("mk"):
		(b as Market).apply_net_state(st["mk"])
	if b is TrainingGrounds:
		b.trainee_hero = game.entity(st.get("th", 0)) as Hero
	b.refresh()
	b.queue_redraw()
	if was_complete != b.complete:
		game.world.refresh_building(b)


## The ray of `unit` on `post`, whose id is `nid`, as the host says.
func _show_ray(nid: int, post: Node2D, unit: MilitaryUnit, state: Array) -> void:
	var ray := DeathRay.show_net(death_ray_of(nid), game, post, unit, state)
	if ray != null:
		_death_rays[nid] = ray
	else:
		_death_rays.erase(nid)


## The unit in slot `i` of a post: ours from our army, or a stand-in for
## someone else's. `s` = [unit id, kind, level, train xp, out, downed] or [].
func _garrison_for(b: MilitaryPost, i: int, s: Array) -> MilitaryUnit:
	if s.is_empty():
		return null
	var u := game.entity(s[0]) as MilitaryUnit
	if u != null:
		return u
	# The slot keeps its stand-in (nid 0), so it goes with the building.
	var f := b.slots[i]
	if f == null or f.nid != 0 or f.kind != s[1]:
		f = MilitaryUnit.new(s[1])
		f.village = b.village
	f.level = s[2]
	f.train_xp = s[3]
	f.out = s[4]
	f.state = MilitaryUnit.State.DOWNED if s[5] else MilitaryUnit.State.STATIONED
	f.post = b
	f.slot = i
	return f


func _despawn(nid: int) -> void:
	var o: Object = game.entity(nid)
	game.unregister(nid)
	# The ray itself goes with its post.
	_death_rays.erase(nid)
	if o == null:
		return
	if o is Building:
		game.world.remove_building(o as Building)
		return
	if o is Hero:
		(o as Hero).visible = false
		return
	if o is Civilian:
		game.player_village.population.civilians.erase(o)
		game.player_village.population.changed.emit()
	if o is Corpse:
		game.corpses.corpses.erase(o)
		game.corpses.changed.emit()
	if o is Node:
		(o as Node).queue_free()
