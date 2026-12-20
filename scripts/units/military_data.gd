class_name MilitaryData
extends Resource
## One military unit kind (MilitaryUnit; docs/military-design.md): archer,
## shield bearer, the mages, ... and their specialisations. The id ("archer")
## is what saves, commands, the co-op messages, scenarios (`units`,
## `unlocked`) and the statistics name, and its art (unit_<id>,
## unit_card_<id>). Kinds with fields of their own are subclasses
## (SummonerData, HealerData, SupportData, WarriorData, BerserkerData,
## InquisitorData, DeathPriestData). Values in data/military/<id>.tres: the numbers of every
## table are in data/, single tunable values in config.gd (MAX_UNIT_LEVEL,
## BRANCH_MIN_LEVEL, MILITARY_UPKEEP_*, ...). Never written at runtime.
##
## Every stat that grows with the level is a Vector2: level 1 (x) and level
## MAX_UNIT_LEVEL (y); the levels between follow the curve (t = 0 at level 1
## .. 1 at the top, value = x + (y - x) * t^curve). A stat a kind doesn't have
## is (0, 0). A specialisation's level 1 is never weaker than its base unit's
## level BRANCH_MIN_LEVEL (HP, DPS, summons), and its top level is stronger
## than the base unit's top level (tests/military_bot.gd).

## What a unit does. RANGED: towers or barracks, its own field_range in the
## field (never upgraded, always below the smallest tower range). MELEE:
## barracks only. SUMMONER: summons elementals, no attack of its own. HEALER:
## heals allies around it. SUPPORT: the High Priest's aura
## (docs/acolyte-design.md).
enum Role { RANGED, MELEE, SUMMONER, HEALER, SUPPORT }

## The stats that grow with the level (stat_at). Each is a field of the same
## name (in lower case) of this class or of a subclass.
enum Stat {
	HP, DAMAGE, COOLDOWN, SPLASH, SLOW, SLOW_TIME, PUSH,
	INTERVAL, MAX_SUMMONS, SUMMON_HP, SUMMON_DAMAGE, ROOT,
	HEAL, RADIUS, AURA, REVIVE, CRY, CRY_TIME, RAGE, LIFESTEAL,
	RAY_START, RAY_TOP,
}

## What the player calls it ("Archer").
@export var display_name := ""
## The line in the Army tab and the library.
@export_multiline var description := ""
## A specialisation's few words on its upgrade dialog card (what it does;
## written by hand, the behaviour itself is code).
@export var short_description: Array[String] = []
## Its place in the tech tree (base unit, then its specialisations): the
## library's order, and the Army tab's for the recruitable ones.
@export var order := 0
@export var role := Role.RANGED
## The post kinds it can serve on (MilitaryPost.post_kind: "tower",
## "barracks", "grove" for a druids' grove; training grounds take anyone:
## MilitaryUnit.fits).
@export var posts: Array[StringName] = []
## Recruitable in the Army tab (the base units); specialisations come only
## from upgrades.
@export var recruit := false
## What recruiting one costs (base units).
@export var cost: Cost = Cost.new()
## It has to be found first (docs/world-design.md §9.4): an unlock site's
## hero visit unlocks it for every village (UnlockSiteData.unlocks names it).
@export var locked := false
## A specialisation: the base unit it branches from ("" for a base unit), from
## its level BRANCH_MIN_LEVEL on, for branch_cost.
@export var branch_of := &""
@export var branch_cost: Cost = Cost.new()
## Walking speed, in tiles per second.
@export var speed := 0.0
## Its blow or shot (an AttackData id in data/attacks/; "" for a summoner).
@export var attack: StringName = &""
## A ranged unit's own range out in the field; a melee unit's reach (0: the
## usual UNIT_MELEE_RANGE); the High Priest's aura out on a sortie.
@export var field_range := 0.0
## Its bolts pierce (for shielded enemies, later: nothing reads it yet).
@export var pierce := false
## A soft pulsing light behind the figure (UnitFx; alpha 0: none).
@export var glow := Color(0, 0, 0, 0)
## Sprite shown for a moment on every attack ("" none).
@export var cast_art := ""
## Allied holy sources work on it: a High Priest's aura (damage, reviving, the
## shield from a siren's song). Not on the Death Priest.
@export var blessable := true
## Its rule under Better targeting (Targeting; docs/advancements-design.md §5).
@export_enum("default", "weakest", "strongest", "fastest", "group", "pushable", "unholy", "support", "frost") var targeting_better := "default"

@export_group("Melee")
## A melee unit that can go for flyers (the halberdier).
@export var hits_flyers := false
## Its damage factor against a mount, never the rider (docs/enemies-design.md §10.12).
@export var vs_mounted := 1.0
## A charge on it gives no bonus; its blow halts a mount for
## Config.MOUNTED_HALT_TIME s and spends its charge.
@export var breaks_charge := false

@export_group("Levels")
## The exponent of the curve of all its stats (1: a straight line), and of
## upgrade_gold and train_xp.
@export var curve := 1.0
## Gold to reach level 2 (x) and the top level (y), along the curve.
@export var upgrade_gold := Vector2.ZERO
## Hero XP at the training grounds to reach level 2 (x) and the top level (y).
@export var train_xp := Vector2.ZERO

@export_group("Stats")
@export var hp := Vector2.ZERO
## Its blow's or shot's damage.
@export var damage := Vector2.ZERO
## Seconds between attacks (or heals).
@export var cooldown := Vector2.ZERO
## A shot that bursts: the tiles the burst reaches (a fireball's splash
## damage, an ice mage's frost blast: AttackData).
@export var splash := Vector2.ZERO
## The enemy hit is slowed to this share of its speed for slow_time seconds
## (with "splash": everyone in the blast, weaker towards its edge).
@export var slow := Vector2.ZERO
@export var slow_time := Vector2.ZERO
## The enemy hit is thrown back along its road this many tiles.
@export var push := Vector2.ZERO

static var _table: DataTable


## The table of every military unit kind (data/military/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.new("res://data/military")
	return _table


## Kind `id`'s data, null if there is no such kind.
static func find(id: StringName) -> MilitaryData:
	return table().find(id) as MilitaryData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every kind's id, in tech-tree order.
static func ids() -> Array[StringName]:
	return table().ids()


## The kinds the Army tab recruits, in order.
static func recruitable() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(ids().filter(func(id: StringName) -> bool: return find(id).recruit))
	return out


## The specialisations `kind` branches into, in order.
static func branches_of(kind: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	if kind != &"":
		out.assign(ids().filter(func(id: StringName) -> bool: return find(id).branch_of == kind))
	return out


## The level-1 (x) and top-level (y) values of `s`; (0, 0): it hasn't the stat.
## A subclass adds its own stats.
func range_of(s: Stat) -> Vector2:
	match s:
		Stat.HP:
			return hp
		Stat.DAMAGE:
			return damage
		Stat.COOLDOWN:
			return cooldown
		Stat.SPLASH:
			return splash
		Stat.SLOW:
			return slow
		Stat.SLOW_TIME:
			return slow_time
		Stat.PUSH:
			return push
	return Vector2.ZERO


## The exponent of `s`'s curve (a subclass may give a stat its own).
func curve_of(_s: Stat) -> float:
	return curve


func has_stat(s: Stat) -> bool:
	return range_of(s) != Vector2.ZERO


## Every stat it has, in Stat order.
func stats() -> Array[Stat]:
	var out: Array[Stat] = []
	for s: Stat in Stat.values():
		if has_stat(s):
			out.append(s)
	return out


## A stat at `level` (0-based: 0 = level 1), from its curve.
func stat_at(s: Stat, level: int) -> float:
	var r := range_of(s)
	return _curve(r.x, r.y, clampi(level, 0, Config.MAX_UNIT_LEVEL - 1), Config.MAX_UNIT_LEVEL, curve_of(s))


## Is it a specialisation (it eats more: MILITARY_UPKEEP_SPEC)?
func is_branch() -> bool:
	return branch_of != &""


## Food per second one at `level` (0-based) eats (MILITARY_UPKEEP_BASE ...).
func upkeep_at(level: int) -> float:
	var spec_x := Config.MILITARY_UPKEEP_SPEC if is_branch() else 1.0
	return Config.MILITARY_UPKEEP_BASE * (1.0 + Config.MILITARY_UPKEEP_PER_LEVEL * level) * spec_x


## Gold to go from `level` to the next one (0-based); nothing at the top.
func upgrade_cost_at(level: int) -> Cost:
	if level >= Config.MAX_UNIT_LEVEL - 1:
		return Cost.new()
	var v := _curve(upgrade_gold.x, upgrade_gold.y, level, Config.MAX_UNIT_LEVEL - 1, curve)
	return Cost.make(roundi(v / 5.0) * 5)


## Hero XP for the next level at the training grounds (before the difficulty factor).
func train_xp_at(level: int) -> float:
	if level >= Config.MAX_UNIT_LEVEL - 1:
		return 0.0
	return roundf(_curve(train_xp.x, train_xp.y, level, Config.MAX_UNIT_LEVEL - 1, curve))


## Value `i` of `n` steps from `first` to `last` (t^curve; 1 = linear).
static func _curve(first: float, last: float, i: int, n: int, p_curve: float) -> float:
	if n <= 1:
		return last
	return lerpf(first, last, pow(float(i) / float(n - 1), p_curve))
