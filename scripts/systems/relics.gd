class_name Relics
## Relics (docs/items-design.md §7): special finds whose static effect works
## just by a village having one, never worn. Their data is RelicData
## (data/relics/). Village-wide relics (RelicData.Reach.VILLAGE) work for the
## village that has them (Village.relics, duplicates kept, room in the
## armoury), map-wide ones (MAP) for everyone while any standing village has
## one. A duplicate counts once. Every relic source (generated treasures, lairs,
## the market's relic offer) picks through `pool`; whatever brings one home
## goes through `bring_home`.


static func is_relic(id: StringName) -> bool:
	return RelicData.exists(id)


static func name_of(id: StringName) -> String:
	var r := RelicData.find(id)
	return r.display_name if r != null else String(id)


static func desc_of(id: StringName) -> String:
	var r := RelicData.find(id)
	return r.description if r != null else ""


## Its description (a phrase, for "Found the X: ...!") with a capital first
## letter, as a list line or a fact.
static func capitalised(id: StringName) -> String:
	var t := desc_of(id)
	return t.substr(0, 1).to_upper() + t.substr(1)


## Its description as a sentence: capitalised, with a full stop (a row's text).
## An unknown id gives just ".".
static func sentence(id: StringName) -> String:
	return capitalised(id) + "."


static func reach(id: StringName) -> RelicData.Reach:
	var r := RelicData.find(id)
	return r.reach if r != null else RelicData.Reach.VILLAGE


## Its icon's text token (IconTokens.bbcode).
static func token(id: StringName) -> String:
	return "{relic:%s}" % id


## The relics a source may give in a game of `players` villages (a "coop" one
## only with two villages or more).
static func pool_for(players: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for k in RelicData.ids():
		if not RelicData.find(k).coop or players > 1:
			out.append(k)
	return out


static func pool(game: Game) -> Array[StringName]:
	return pool_for(game.villages.size())


## A random relic from the pool, preferring one `v` doesn't have yet (v null:
## any). "" if the pool is empty.
static func random(game: Game, rng: RandomNumberGenerator, v: Village = null) -> StringName:
	var p := pool(game)
	if v != null:
		var fresh: Array[StringName] = []
		fresh.assign(p.filter(func(k: StringName) -> bool: return not has_relic(v, k)))
		if not fresh.is_empty():
			p = fresh
	return p[rng.randi() % p.size()] if not p.is_empty() else &""


## A relic this game can't use (a co-op one alone) turns into one it can,
## picked by `n` (so every machine agrees).
static func usable(game: Game, id: StringName, n: int) -> StringName:
	var p := pool(game)
	if p.has(id) or p.is_empty():
		return id
	var local := p.filter(func(k: StringName) -> bool: return reach(k) == RelicData.Reach.VILLAGE)
	return local[absi(n) % local.size()] if not local.is_empty() else p[absi(n) % p.size()]


## Does `v` have relic `id`?
static func has_relic(v: Village, id: StringName) -> bool:
	return v.relics.has(id)


## The sum of effect `effect` (a RelicData effect field) over `v`'s
## village-wide relics, each kind once. A name that is no effect is reported and
## gives 0.
static func bonus(v: Village, effect: StringName) -> float:
	if not RelicData.is_effect(effect):
		push_error("Relics: no relic effect \"%s\"" % effect)
		return 0.0
	var sum := 0.0
	var seen := {}
	for id in v.relics:
		var r := RelicData.find(id)
		if seen.has(id) or r == null or r.reach != RelicData.Reach.VILLAGE:
			continue
		seen[id] = true
		sum += float(r.get(effect))
	return sum


## The sum of map-wide effect `effect` (a RelicData effect field) over the
## map-wide relics any standing village has, each kind once however many have it.
## A name that is no effect is reported and gives 0.
static func map_bonus(game: Game, effect: StringName) -> float:
	if not RelicData.is_effect(effect):
		push_error("Relics: no relic effect \"%s\"" % effect)
		return 0.0
	if game == null:
		return 0.0
	var sum := 0.0
	var seen := {}
	for v: Village in game.villages:
		if v.fallen:
			continue
		for id in v.relics:
			var r := RelicData.find(id)
			if seen.has(id) or r == null or r.reach != RelicData.Reach.MAP:
				continue
			seen[id] = true
			sum += float(r.get(effect))
	return sum


## The tax on help sent between villages (Config.help_tax, the Peace ribbon applied).
static func help_tax(game: Game) -> float:
	return Config.help_tax(game.villages.size()) * maxf(0.0, 1.0 - map_bonus(game, "help_tax"))


## A siren's or an octopus's dive when hurt, in seconds (the Stormglass applied).
static func dive_time(game: Game, base: float) -> float:
	return base * maxf(0.0, 1.0 - map_bonus(game, "dive"))


## Relic `id` brought home (Treasure.pay): among the village's relics; a full
## armoury leaves it in a sack by the town hall. Returns the floating text's
## part ("" if it waits).
static func bring_home(v: Village, id: StringName) -> String:
	var dup := v.relics.has(id)
	if v.armoury.add_relic(id):
		if dup:
			v.events.important("Found another %s: a second one does nothing more." % name_of(id))
		else:
			v.events.important("Found the %s: %s!" % [name_of(id), desc_of(id)])
		return "%s %s" % [token(id), name_of(id)]
	var hall := v.town_hall()
	var sack: Treasure = null
	var t := ItemDrops.free_tile(v.game, hall.tile if hall != null else v.center)
	if t.x >= 0:
		sack = v.game.world.add_dropped_loot(t, {"relic": String(id)})
	if sack != null:
		v.events.info("The armoury is full: the %s waits by the %s." % [name_of(id), v.hall_text()])
	else:
		v.events.info("The armoury is full: the %s is lost." % name_of(id))
	return ""
