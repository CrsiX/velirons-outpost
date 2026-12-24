class_name Research
extends Node
## One village's advancements (docs/advancements-design.md): researched at its
## town hall, one at a time, for its price (gold, food, material) and research
## time (AdvancementData, data/advancements/),
## lasting for this game only. Tier 1 opens with the hall at level
## ADVANCEMENT_TIERS[1], tier 2 at [2]; a devastated hall pauses the research.
## Researching one half of an exclusive pair locks the other for good. The
## effects are read where they apply (Village.adv_bonus and its helpers); the
## few that change something already in play are applied here (`_apply`).

signal changed

var village: Village
var game: Game
## Researched, in order.
var done: Array[StringName] = []
## Under research ("": nothing), its seconds of research so far and what was paid
## for it (as saves and snapshots keep it: {"gold": n, "food": n, ...}, only
## what is more than 0).
var current := &""
var progress := 0.0
var paid := {}
## Exclusive halves locked for good by the choice of the other half.
var locked: Array[StringName] = []


func setup(p_village: Village) -> void:
	village = p_village
	game = village.game


## Are advancements in this game at all? Not in the title backdrop, and in
## the campaign only where the scenario switches them on and has a town hall.
func enabled() -> bool:
	return game.backdrop == null and (game.scenario == null or (game.scenario.spec.advancements and game.scenario.spec.town_hall))


func has(id: StringName) -> bool:
	return done.has(id)


## The sum of share `effect` (an AdvancementData effect field: "food",
## "drill"...) over what was researched.
func bonus(effect: StringName) -> float:
	assert(AdvancementData.is_effect(effect), "no advancement share %s" % effect)
	var sum := 0.0
	for a in researched():
		sum += float(a.get(effect))
	return sum


## The first researched advancement that has effect `effect` (an AdvancementData
## field set), else null.
func first_with(effect: StringName) -> AdvancementData:
	assert(AdvancementData.is_field(effect), "no advancement effect %s" % effect)
	for a in researched():
		if a.has_effect(effect):
			return a
	return null


## The data of everything researched, in order.
func researched() -> Array[AdvancementData]:
	var out: Array[AdvancementData] = []
	for id in done:
		out.append(AdvancementData.find(id))
	return out


## Advancements a save may still name under an id that is gone: what each
## became (same place in the tree). SaveGame reads ids through `renamed`.
const RENAMED := {"extra_caravan": "camouflaged_carts"}


static func renamed(ids: Array) -> Array[StringName]:
	var out: Array[StringName] = []
	for id in ids:
		out.append(StringName(str(RENAMED.get(str(id), str(id)))))
	return out


## Every advancement this game offers (the co-op ones only with several
## villages, the market's only where a marketplace can be built), tier by tier.
func offered() -> Array[StringName]:
	var out: Array[StringName] = []
	for tier in [1, 2]:
		for id in AdvancementData.ids():
			if AdvancementData.find(id).tier == tier and _available(id):
				out.append(id)
	return out


## Does this game have advancement `id` at all?
func _available(id: StringName) -> bool:
	var a := AdvancementData.find(id)
	if a.coop and game.villages.size() < 2:
		return false
	return not a.is_market() or game.allows_building("market")


## A `needs` list as groups, each met by any one of its advancements: both
## halves of an exclusive pair named together are one group (either will do,
## since both can never be had: the tree's upside-down T); every other one is
## a group of its own. In the list's order.
static func needs_groups(needs: Array[StringName]) -> Array[Array]:
	var out: Array[Array] = []
	var seen := {}
	for n: StringName in needs:
		if seen.has(n):
			continue
		seen[n] = true
		var other := AdvancementData.find(n).excludes
		if other != &"" and needs.has(other):
			seen[other] = true
			out.append([n, other])
		else:
			out.append([n])
	return out


## Every advancement of `category` this game offers, tier by tier.
func offered_in(category: AdvancementData.Category) -> Array[StringName]:
	var out: Array[StringName] = []
	for id in offered():
		if AdvancementData.find(id).category == category:
			out.append(id)
	return out


## Its unlock conditions: [[text, met]], in the panel's order.
func conditions(id: StringName) -> Array[Array]:
	var a := AdvancementData.find(id)
	var out: Array[Array] = []
	var hall := village.town_hall()
	var need_level: int = Config.ADVANCEMENT_TIERS[a.tier]
	out.append(["Town hall level %d" % need_level, hall != null and hall.level >= need_level])
	if a.wave > 0:
		out.append(["Wave %d" % a.wave, game.waves.wave >= a.wave])
	for group in needs_groups(a.needs):
		var names: Array = group.map(func(n: StringName) -> String: return AdvancementData.find(n).display_name)
		out.append([" or ".join(names), group.any(func(n: StringName) -> bool: return has(n))])
	if a.deed_stat != "":
		var n := game.stats.value(village.id, a.deed_stat)
		out.append(["%d %s (%d so far)" % [a.deed_count, a.deed_text, int(n)], n >= float(a.deed_count)])
	return out


## Why `id` can't be started now ("" when it can). The commands refuse with
## it, the research dialog shows it.
func error(id: StringName) -> String:
	if not AdvancementData.exists(id):
		return "No such advancement"
	if not enabled():
		return "There are no advancements here"
	var a := AdvancementData.find(id)
	if has(id):
		return "Already researched"
	if locked.has(id):
		return "Locked for good: you chose %s" % AdvancementData.find(a.excludes).display_name
	if a.coop and game.villages.size() < 2:
		return "Only with other villages"
	if not _available(id):
		return "There is no marketplace here"
	if current != &"":
		return _researching_error(current)
	var hall := village.town_hall()
	if hall == null or not hall.working():
		return _hall_error(hall)
	for c in conditions(id):
		if not c[1]:
			return _needs_error(str(c[0]))
	if not village.economy.can_afford_cost(a.cost):
		return _price_error(a.cost, true)
	return ""


## Every refusal `error` could give an offered `id` that is neither under
## research, researched nor locked (those show no reason), whatever the village
## has now: the research dialog keeps room for the longest, so its size never
## jumps.
func possible_errors(id: StringName) -> Array[String]:
	var out: Array[String] = [_hall_error(village.town_hall())]
	for other in offered():
		if other != id:
			out.append(_researching_error(other))
	for c in conditions(id):
		out.append(_needs_error(str(c[0])))
	out.append(_price_error(AdvancementData.find(id).cost, false))
	return out


## Starts researching `id`: its price is paid now.
func start(id: StringName) -> bool:
	if error(id) != "":
		return false
	var a := AdvancementData.find(id)
	paid = a.cost.to_dict()
	village.economy.spend_cost(a.cost, "research")
	current = id
	progress = 0.0
	village.events.info("Research of %s begins (%s, %d s)" % [a.display_name, a.cost.text(), int(a.time)])
	village.sound("place")
	changed.emit()
	return true


## What cancelling now gives back (a cost, only what is more than 0): all of
## the price before any research, then less of each part as the research goes
## on (as for a construction site).
func cancel_refund() -> Dictionary:
	var out := {}
	if current == &"":
		return out
	var share := 1.0 - clampf(progress / AdvancementData.find(current).time, 0.0, 1.0)
	for res in paid:
		var back := floori(float(paid[res]) * share)
		if back > 0:
			out[res] = back
	return out


func cancel() -> void:
	if current == &"":
		return
	var back := cancel_refund()
	if not back.is_empty():
		village.economy.refund(back, "research")
	village.events.info("Research of %s called off: %s back" % [AdvancementData.find(current).display_name, Cost.dict_text(back) if not back.is_empty() else "nothing"])
	current = &""
	progress = 0.0
	paid = {}
	changed.emit()


## Seconds of research left on the current one.
func time_left() -> float:
	return maxf(AdvancementData.find(current).time - progress, 0.0) if current != &"" else 0.0


## The research runs while the town hall works (a devastated one pauses it); host only.
func _process(delta: float) -> void:
	if game == null or game.is_client or current == &"" or game.game_over:
		return
	var hall := village.town_hall()
	if hall == null or not hall.working():
		return
	progress += delta
	if progress >= AdvancementData.find(current).time:
		_finish()


func _finish() -> void:
	var id := current
	var a := AdvancementData.find(id)
	done.append(id)
	current = &""
	progress = 0.0
	paid = {}
	if a.excludes != &"" and not locked.has(a.excludes):
		locked.append(a.excludes)
	game.stats.count(village, "advancements")
	village.events.important("Research done: %s" % a.display_name)
	village.toast("Researched: %s" % a.display_name, UiTheme.GOLD)
	village.sound("build")
	_apply(id)
	changed.emit()


## What researching `id` changes in what is already in play (the rest is read
## where it applies).
func _apply(id: StringName) -> void:
	var a := AdvancementData.find(id)
	if not a.walk.is_empty():
		for c in village.population.civilians:
			c.speed = c.walk_speed()
	if a.shared_vision:
		game.fog.shared_vision[village.id] = true


## After a load: what _apply does, for everything researched.
func reapply() -> void:
	for id in done:
		_apply(id)


func _researching_error(other: StringName) -> String:
	return "Already researching %s" % AdvancementData.find(other).display_name


## `hall` doesn't work (or there is none).
func _hall_error(hall: TownHall) -> String:
	return "The %s is devastated" % hall.name_in_text() if hall != null else "No town hall"


func _needs_error(condition: String) -> String:
	return "Needs: %s" % condition


## The price can't be paid: what of `cost` the village lacks now ("gold",
## "gold and food"), or with `lacking_only` false every part of it.
func _price_error(cost: Cost, lacking_only: bool) -> String:
	var out := PackedStringArray()
	for i in Economy.RESOURCES.size():
		var res := Economy.RESOURCES[i]
		var need := cost.amount(i as Economy.Res)
		if need > 0 and (not lacking_only or village.economy.amount(res) < float(need)):
			out.append("building material" if res == "materials" else res)
	return "Not enough %s" % " and ".join(out)
