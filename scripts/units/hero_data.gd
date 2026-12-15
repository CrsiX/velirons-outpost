class_name HeroData
extends Resource
## The hero (docs/hero-design.md): a fighter who can also do a little of every
## villager job. She has no hut, eats nothing and doesn't count as a villager.
## There is one hero kind, so one file: data/hero/hero.tres (HeroData.instance());
## the numbers of every table are in data/, single tunable values in
## config.gd. Never written at runtime.

const PATH := "res://data/hero/hero.tres"

## What earns her XP (`Hero.on_action`); training earns none. Its id (`xp_id`,
## "build_second") names it in the statistics ("hero.xp.build_second").
enum XpAction { HIT, KILL, BUILD_SECOND, EXPLORE, CORPSE, LOOT, SALVAGE }

@export var display_name := ""
## Tiles per second.
@export var speed := 0.0
## Train: after a unit levels up she waits this many real seconds (whatever the
## game speed) before training on, so her mode can be changed to keep her XP.
@export var train_pause := 0.0
@export var attack_cooldown := 0.0
@export var attack_range := 0.0
## Her sword's damage.
@export var category := Damage.Category.PURE
## Surveillance while outside.
@export var sight := 0.0
## Protect: enemies this close to the village's walls (the whole wall ring,
## measured from its rect) draw her out.
@export var alert_radius := 0.0
## Protect: she won't chase farther than this from the centre.
@export var leash := 0.0
## Protect, picking a target (Hero._target_cost, in tiles of walking): every
## other enemy within pick_group_radius tiles of one makes it worth this many
## tiles more.
@export var pick_group_tiles := 0.0
@export var pick_group_radius := 0.0
## She leaves the target she has only for one this many tiles better.
@export var switch_margin := 0.0
## Chasing: a new path because the target moved only once it is chase_drift
## tiles from where it stood at the last plan, and at most every
## chase_replan_every seconds (a walked path or a new target: at once).
@export var chase_replan_every := 0.0
@export var chase_drift := 0.0
## "A little" of each job: a share of a builder's speed.
@export var build_efficiency := 0.0
## Her Explore job's reveal radius.
@export var explore_reveal := 0.0
## What she carries in Gather mode.
@export var gather_capacity := 0
## XP per second passed on at the training grounds.
@export var train_rate := 0.0
## HP per second while idle in the village centre.
@export var rest_regen := 0.0
## Resting (Rest mode) inside the town hall: max(max HP x hall_regen_share,
## hall_regen_min) per second; a devastated hall: the centre's rate.
@export var hall_regen_share := 0.0
@export var hall_regen_min := 0.0
## Seconds of idling there before the HP starts coming back.
@export var rest_delay := 0.0
## Seconds with none of an ordered camp's monsters she can get to: she gives
## the order up.
@export var camp_give_up := 0.0
## Fighting hurt: below this share of her max HP her HIT and KILL XP is
## multiplied, rising in a straight line from x1 at the share to
## low_hp_xp_top at 0 HP (her HP as the blow lands, before any healing from it).
@export var low_hp_xp_below := 0.0
@export var low_hp_xp_top := 1.0

@export_group("Levels")
## Levels run from 1 to max_level; the hero spends her own XP on them (the
## level-up button in her panel). Being downed loses her unspent XP, never her
## levels.
@export var max_level := 1
## Max HP at level 1 (x) to max_level (y), in a straight line.
@export var hp_levels := Vector2.ZERO
## Sword damage at level 1 (x) to max_level (y), in a straight line.
@export var damage_levels := Vector2.ZERO
## XP from level 1 to 2 (x) ... up to the last level (y), in a straight line.
@export var level_costs := Vector2.ZERO

@export_group("XP per action")
## XP per action. Her XP is a float: fractions add up, and it is always shown
## as whole XP rounded down.
## A hit in combat (more when she is hurt: low_hp_xp_below).
@export var xp_hit := 0.0
## Extra, for the blow that kills the enemy (on top of its HIT).
@export var xp_kill := 0.0
## Each second of building work (construction, upgrade, tear-down, repair).
@export var xp_build_second := 0.0
## Each exploring step that uncovers new tiles.
@export var xp_explore := 0.0
## Each corpse picked up.
@export var xp_corpse := 0.0
## Each treasure looted (not for picking up dropped loot).
@export var xp_loot := 0.0
## Each load of salvage brought back to the market.
@export var xp_salvage := 0.0

@export_group("")
## How she looks as she walks, fights and builds (HeroLook).
@export var look: HeroLookData = HeroLookData.new()

static var _data: HeroData


## The hero's data (data/hero/hero.tres).
static func instance() -> HeroData:
	if _data == null:
		_data = load(PATH)
	return _data


## Her max HP at `level` (0-based).
func hp_at(level: int) -> float:
	return _at(hp_levels, level)


## Her sword's damage at `level` (0-based), before what she wears.
func damage_at(level: int) -> float:
	return _at(damage_levels, level)


## XP to go from `level` (0-based) to the next one, or 0 at the top.
func level_cost(level: int) -> int:
	if level >= max_level - 1:
		return 0
	return roundi(lerpf(level_costs.x, level_costs.y, float(level) / maxf(max_level - 2, 1)))


func _at(r: Vector2, level: int) -> float:
	return lerpf(r.x, r.y, float(clampi(level, 0, max_level - 1)) / maxf(max_level - 1, 1))


## The XP one `action` pays (library_bot checks every action is covered).
func xp_for(action: XpAction) -> float:
	match action:
		XpAction.HIT:
			return xp_hit
		XpAction.KILL:
			return xp_kill
		XpAction.BUILD_SECOND:
			return xp_build_second
		XpAction.EXPLORE:
			return xp_explore
		XpAction.CORPSE:
			return xp_corpse
		XpAction.LOOT:
			return xp_loot
		XpAction.SALVAGE:
			return xp_salvage
	return 0.0


## The action's id, "build_second" (its field is xp_<id>; statistics keys).
static func xp_id(action: XpAction) -> String:
	var key: String = XpAction.keys()[action]
	return key.to_lower()
