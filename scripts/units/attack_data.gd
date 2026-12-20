class_name AttackData
extends Resource
## One attack (docs/military-design.md): what a unit's or the hero's weapon's
## blow or shot looks like and does (Combat, Shot). Units (MilitaryData.attack),
## the hero's weapons (ITEMS "attack") and the co-op shot messages name it by
## its id ("fireball"). How hard it hits and how far it reaches are the
## unit's stats or the item's. Values in data/attacks/<id>.tres: the numbers
## of every table are in data/, single tunable values in config.gd. Never
## written at runtime.
## Effects: splash (damage to others within the unit's "splash" radius, times
## splash_share), slow (the unit's "slow" speed factor for "slow_time" s; with
## a "splash" radius too, a blast slowing everyone in it, weaker towards the
## edge by slow_edge_share: docs/military-design.md §3c),
## push (thrown back the unit's "push" tiles along its road, once per
## push_immunity s), heal (heals allies within the unit's "radius").

## The shot's art; "": no shot, the blow lands at once.
@export var projectile := ""
## The shot flies on an arc (arrows).
@export var arc := false
## The shot spins (orbs, fireballs, axes).
@export var whirl := false
## The shot's speed, in pixels per second.
@export var speed := 0.0
## What a unit with "splash" deals to the others around, as a share of the hit.
@export var splash_share := 0.0
## A slowing blast (a unit with "slow" and "splash"): the share of the
## slowdown (1 - the speed factor) left at the edge of the radius; it falls
## linearly from the full slow on the enemy hit. 1: no falloff.
@export var slow_edge_share := 1.0
## An explosion is shown where it hits.
@export var explode := false
## Seconds an enemy pushed back can't be pushed again.
@export var push_immunity := 0.0
## The sound of the blow or shot (Sfx).
@export var sound := ""
## What its hits do.
@export var category := Damage.Category.PURE
## An effect played on the target with every hit (a Burst kind), sized to
## the unit's "splash" radius if it has one; "": none.
@export var burst := ""

static var _table: DataTable


## The table of every attack (data/attacks/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.new("res://data/attacks")
	return _table


## Attack `id`'s data, null if there is no such attack.
static func find(id: StringName) -> AttackData:
	return table().find(id) as AttackData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every attack's id, by id.
static func ids() -> Array[StringName]:
	return table().ids()
