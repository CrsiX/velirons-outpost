class_name MilitaryUnit
extends RefCounted
## A military unit owned by the army (any kind: archer, shield bearer, mages...;
## see MilitaryData and docs/military-design.md). Not a scene node itself:
## it waits in the reserve (sidebar), walks as a `Soldier` node, sits on a
## post (tower, training grounds, a barracks bench), or is out on a barracks
## sortie (a Soldier again). On a tower its behavior acts through the tower.
##
## Units have HP. On towers they can't be hurt; outside (walking, on a sortie)
## they can. At 0 HP they're downed and revive after a while: on their bench
## if they belong to barracks, otherwise in the reserve. While downed nothing
## can be done with them. They heal on benches and unused in the reserve.

const BEHAVIORS := {
	MilitaryData.Role.RANGED: preload("res://scripts/units/military/ranged_behavior.gd"),
	MilitaryData.Role.SUMMONER: preload("res://scripts/units/military/summoner_behavior.gd"),
	MilitaryData.Role.HEALER: preload("res://scripts/units/military/healer_behavior.gd"),
	MilitaryData.Role.MELEE: preload("res://scripts/units/military/military_behavior.gd"),
	MilitaryData.Role.SUPPORT: preload("res://scripts/units/military/support_behavior.gd"),
}

enum State { RESERVE, MARCHING, STATIONED, RETURNING, TRAVELLING, DOWNED }

static var _next_id := 1

var id := 0
var kind: StringName = &""
## Takes no orders (fixed()): set by a scenario (scenario 7's grove druids).
var bound := false
## 0-based: 0 = level 1 ... Config.MAX_UNIT_LEVEL - 1.
var level := 0
var state := State.RESERVE
## Post it is marching to or stationed on (tower, training grounds, barracks).
var post: MilitaryPost = null
## Which of the post's slots (barracks benches) it holds.
var slot := 0
## STATIONED at barracks: out fighting (its `walker` is the body outside).
var out := false
var hp := 1.0
## DOWNED: seconds until it's back, and whether on its barracks bench.
var revive_left := 0.0
var revive_at_post := false
## XP passed on by the hero at the training grounds towards the next level.
var train_xp := 0.0
## Body outside: walking (MARCHING, RETURNING, TRAVELLING) or on a sortie.
var walker: Node = null
var behavior: MilitaryBehavior
## Number within its kind (see label()), given by Army.recruit.
var uid := 0
## The village it belongs to (whose army it's in).
var village: Village
## Id that commands use to name this unit (Game.register).
var nid := 0
## The village that recruited it (kept when it's sent to another village;
## statistics only, never shown).
var original_owner: Village
## TRAVELLING: the village it walks to, which becomes its owner on arrival.
var travel_to: Village
## A warrior's war cry: how much faster its timers run, until Game.clock
## reaches cry_until (Combat.war_cry).
var cry_bonus := 0.0
var cry_until := -1.0


func _init(p_kind: StringName) -> void:
	id = _next_id
	_next_id += 1
	set_kind(p_kind)
	hp = max_hp()


## Becomes `p_kind` (recruiting, or specialising), with that kind's behavior.
func set_kind(p_kind: StringName) -> void:
	kind = p_kind
	behavior = DeathRayBehavior.new() if data() is DeathPriestData else BEHAVIORS[role()].new()


## Its kind's data (data/military/<kind>.tres).
func data() -> MilitaryData:
	return MilitaryData.find(kind)


## Its attack's data (MilitaryData.attack); only for a unit that has one.
func attack_data() -> AttackData:
	return AttackData.find(data().attack)


func display_name() -> String:
	return data().display_name


## Log name, numbered per kind: "archer 5".
func label() -> String:
	return "%s %d" % [display_name().to_lower(), uid]


## Takes no orders (`bound`: scenario 7's grove druids): it can't be moved,
## withdrawn, upgraded or sent; it stays on its post.
func fixed() -> bool:
	return bound


func role() -> MilitaryData.Role:
	return data().role


## Can it serve on `post`? Its data's `posts` name the post kinds it serves
## on (MilitaryPost.post_kind); the training grounds take anyone.
func fits(post: MilitaryPost) -> bool:
	return post.takes_anyone() or data().posts.has(post.post_kind())


func state_text() -> String:
	match state:
		State.MARCHING: return "marching to its post"
		State.STATIONED: return "out fighting" if out else "on duty"
		State.RETURNING: return "returning to the village"
		State.TRAVELLING: return "on the way to %s" % (travel_to.village_name if travel_to else "another village")
		State.DOWNED: return "downed: back in %d s" % ceili(revive_left)
	return "in reserve"


## A stat of the current level (DAMAGE, COOLDOWN, INTERVAL, ...); its
## damage with what its village's advancements add (More damage).
func stat(s: MilitaryData.Stat) -> float:
	var v := data().stat_at(s, level)
	if s in DAMAGE_STATS and village != null:
		v *= 1.0 + village.adv_bonus("damage")
	return v


## The stats More damage raises (its own blows or ray, and its summons').
const DAMAGE_STATS: Array[MilitaryData.Stat] = [
	MilitaryData.Stat.DAMAGE, MilitaryData.Stat.SUMMON_DAMAGE, MilitaryData.Stat.RAY_START, MilitaryData.Stat.RAY_TOP,
]


func has_stat(s: MilitaryData.Stat) -> bool:
	return data().has_stat(s)


func max_hp() -> float:
	return stat(MilitaryData.Stat.HP)


## Food per second it eats (MilitaryData.upkeep_at, scaled by a scenario's
## army_upkeep; Population.army_upkeep sums them).
func upkeep() -> float:
	return data().upkeep_at(level) * upkeep_factor(village.game if village else null)


## A scenario's army_upkeep (1 in a free game).
static func upkeep_factor(game: Game) -> float:
	return game.scenario.spec.army_upkeep if game != null and game.scenario != null else 1.0


## Its panel lines about food: what it eats, and how hunger weakens it.
func food_lines() -> Array[String]:
	var lines: Array[String] = []
	if upkeep() > 0.0:
		lines.append("Eats {food} %.1f per minute" % (upkeep() * 60.0))
	if hungry():
		var pct := roundi(100.0 * Config.HUNGER_PENALTY)
		lines.append("Hungry (no food): %d%% slower, %d%% more damage taken" % [pct, pct])
	return lines


## Its village is out of food (Population.starving): it moves, acts and
## shrugs off hits Config.HUNGER_PENALTY worse.
func hungry() -> bool:
	return village != null and village.population != null and village.population.starving


## Its timers' factor from hunger (1 = fed).
func hunger_rate() -> float:
	return 1.0 - Config.HUNGER_PENALTY if hungry() else 1.0


## How fast its attack, summon and heal timers run (1 = normal): a war cry's
## haste, a siren's song at `pos` (grid; where it acts from), hunger, and a
## berserker's rage (the more HP it has lost, the faster).
func rate(game: Game, pos := Vector2.INF) -> float:
	var r := Combat.haste(game, self, pos) * hunger_rate()
	if village != null:
		r *= 1.0 + village.adv_bonus("attack_rate")  # (Faster attacks)
		if post is Tower and state == State.STATIONED:
			r *= 1.0 + village.relic_bonus("tower_attack")  # (the Old kings' banner)
	if has_stat(MilitaryData.Stat.RAGE):
		var missing := clampf(1.0 - hp / max_hp(), 0.0, 1.0)
		r /= maxf(1.0 - stat(MilitaryData.Stat.RAGE) * missing, 0.05)
	return r


## Can it go for flyers? Every unit that shoots or casts; of the melee units
## only those with hits_flyers (the halberdier).
func hits_flyers() -> bool:
	return role() != MilitaryData.Role.MELEE or data().hits_flyers


## The kind of damage it deals: its attack's, or its summons' for a summoner.
## Only for a unit that fights().
func damage_category() -> Damage.Category:
	if data() is SummonerData:
		return SummonData.find((data() as SummonerData).summon).category
	return attack_data().category


## Is `e` worth turning out for: does its damage hurt it at all (a ghost takes no
## melee or projectile damage)? A healer or a High Priest deals none, and goes
## all the same (its aura or heal helps the others).
func can_face(e: Enemy) -> bool:
	return not fights() or e.hurt_by(damage_category())


## Does it fight at all? Not a Healing Mage or a High Priest (no attack); a
## summoner does (its elementals).
func fights() -> bool:
	return role() not in [MilitaryData.Role.HEALER, MilitaryData.Role.SUPPORT]


## Can it hurt `e` at all? Not a unit that doesn't fight, nor one whose damage
## `e` is immune to (a Death Priest and the unholy).
func can_hurt(e: Enemy) -> bool:
	return fights() and can_face(e)


## Own range out in the field (ranged units; never upgraded; a melee unit's reach).
func field_range() -> float:
	return data().field_range if data().field_range > 0.0 else Config.UNIT_MELEE_RANGE


func is_downed() -> bool:
	return state == State.DOWNED


## Available for orders (not downed, not on its way to another village).
func is_available() -> bool:
	return state != State.DOWNED and state != State.TRAVELLING


## Where it is seen (world position): its body while it is out (a sortie),
## else its figure on its post. Only for a unit on a post.
func seen_position() -> Vector2:
	if out and is_instance_valid(walker) and walker is Node2D:
		return (walker as Node2D).position
	var r := post.unit_rect(self)
	return post.position + (r.get_center() if r.has_area() else Vector2.ZERO)


func heal(amount: float) -> void:
	if not is_downed():
		hp = minf(max_hp(), hp + amount)


func can_train() -> bool:
	return level < Config.MAX_UNIT_LEVEL - 1 and not is_downed()


## XP needed for the next level via training (grows by level and difficulty).
func train_xp_needed() -> float:
	if level >= Config.MAX_UNIT_LEVEL - 1:
		return 0.0
	return data().train_xp_at(level) * Config.TRAIN_XP_DIFFICULTY[Settings.difficulty] * drill_factor()


## What its village's Drill advancements leave of a level-up's gold and XP (1: all).
func drill_factor() -> float:
	return maxf(1.0 - (village.adv_bonus("drill") if village else 0.0), 0.0)


func can_upgrade() -> bool:
	return level < Config.MAX_UNIT_LEVEL - 1


## Gold for the next level, less what training has already paid for
## (`trained_share` × TRAIN_GOLD_DISCOUNT of it; at least 1 gold).
func upgrade_cost() -> Cost:
	var cost := data().upgrade_cost_at(level).scaled(drill_factor())
	var off := trained_share() * Config.TRAIN_GOLD_DISCOUNT
	if cost.gold > 0 and off > 0.0:
		cost = Cost.make(maxi(1, roundi(cost.gold * (1.0 - clampf(off, 0.0, 1.0)))), cost.food, cost.materials)
	return cost


## How far its training towards the next level has come (0-1).
func trained_share() -> float:
	var need := train_xp_needed()
	return clampf(train_xp / need, 0.0, 1.0) if need > 0.0 else 0.0


## Every way to upgrade it now: the next level of its own kind; from
## BRANCH_MIN_LEVEL on, level 1 of each specialisation it branches into.
## [{"to": kind, "level": 0-based, "cost": Cost}]
func upgrade_options() -> Array[Dictionary]:
	var out_opts: Array[Dictionary] = []
	if fixed():
		return out_opts
	if can_upgrade():
		out_opts.append({"to": kind, "level": level + 1, "cost": upgrade_cost()})
	if level + 1 >= Config.BRANCH_MIN_LEVEL and (village == null or village.game.allows_branches()):
		for b in MilitaryData.branches_of(kind):
			var branch := MilitaryData.find(b).branch_cost.scaled(1.0 - (village.adv_bonus("branch_cost") if village else 0.0))
			out_opts.append({"to": b, "level": 0, "cost": branch})
	return out_opts


## The specialisations it will be offered once it reaches BRANCH_MIN_LEVEL
## (none from there on, and none where the game allows no branches).
func locked_branches() -> Array[StringName]:
	if fixed() or level + 1 >= Config.BRANCH_MIN_LEVEL or (village != null and not village.game.allows_branches()):
		return []
	return MilitaryData.branches_of(kind)
