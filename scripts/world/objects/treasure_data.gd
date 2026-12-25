class_name TreasureData
extends Resource
## One treasure kind (docs/world-objects-design.md §9.2; Treasure): where the
## generator puts it and what it holds. The id ("shipwreck") is what saves and
## map files name, and its art. Values in data/treasures/<id>.tres: the numbers
## of every table are in data/, single tunable values in config.gd. Never
## written at runtime.

## What the player calls it ("Buried chest").
@export var display_name := ""
## What the library says of it.
@export var description := ""
## The zones it is found in (none: anywhere); "beach" and "hills" are the
## generator's beaches and high ground. Today's generator places by these
## until it reads `placement`.
@export var zones: Array[StringName] = []
## Where it may stand (docs/map-model-design.md §14.1, §14.2); null for a
## campaign place, which only its map file puts.
@export var placement: ObjectPlacement = null
## How often the generator picks it among the kinds that fit a spot; 0: never
## (a kind the generator doesn't place yet).
@export var weight := 0.0
## The lowest tier of the spots it is found at (§14.2: an item-giving kind
## only at tier 2 and 3).
@export var min_tier := 1
## How long the hero loots it, in seconds.
@export var loot_time := 0.0
## What it holds, rolled in this order (Config.TREASURE_TIER_SCALE scales it).
@export var loot: Array[TreasureLoot] = []
## Held instead of `loot` half the time, if there is any (the shrine heals).
@export var alt_loot: Array[TreasureLoot] = []
## A tier-2 or -3 one may hold a relic instead (Config.RELIC_MAX a map).
@export var may_hold_relic := false
## It holds one ordinary item for the hero from `item_slot` and nothing else,
## never a relic (§14.2: the frozen warrior, the lost weapon). That is the rule
## the generator will follow once it places these kinds: their item then counts
## toward Config.ITEM_SOURCES_TREASURE_MAX. A placed treasure's `equipment`
## reward pays gold where items are off (Treasure.setup_object).
@export var holds_item := false
## The slot its item is from; only where `holds_item`.
@export var item_slot := ItemData.Slot.WEAPON
## A campaign place, put by its map file: never generated, not in the library.
@export var campaign := false
## What its panel says if it is a landmark, never looted (the throne hall);
## "": a treasure.
@export var landmark := ""
## Its place in lists (the library, the editor; the generator's pick).
@export var order := 0

static var _table: DataTable


## Whether today's generator places it: not a campaign place, and picked at
## all (`weight`).
func generated() -> bool:
	return not campaign and weight > 0.0


## The range of `kind` in its loot (ZERO if it holds none).
func loot_range(kind: TreasureLoot.Kind) -> Vector2i:
	for l in loot:
		if l.kind == kind:
			return l.amount
	return Vector2i.ZERO


## A reward rolled with `rng` (the generator's) and scaled by `scale` (the
## tier's), keyed as Treasure.pay takes it: its alt_loot half the time.
func roll(rng: RandomNumberGenerator, scale: float) -> Dictionary:
	var src := loot
	if not alt_loot.is_empty() and rng.randf() < 0.5:
		src = alt_loot
	var out := {}
	for l in src:
		var base := rng.randi_range(l.amount.x, l.amount.y)
		out[l.key()] = base if l.kind == TreasureLoot.Kind.HEAL_UNITS else roundi(base * scale)
	return out


## The table of every treasure kind (data/treasures/).
static func table() -> DataTable:
	if _table == null:
		_table = DataTable.of("res://data/treasures")
	return _table


## Treasure kind `id`'s data, null if there is no such kind.
static func find(id: StringName) -> TreasureData:
	return table().find(id) as TreasureData


static func exists(id: StringName) -> bool:
	return table().has(id)


## Every treasure kind's id, in order.
static func ids() -> Array[StringName]:
	return table().ids()
