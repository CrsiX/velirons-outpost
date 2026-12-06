class_name MarketData
extends BuildingData
## The marketplace (Market; docs/market-design.md): one per village, touching
## a road; gold is the only currency. Its numbers are one file,
## data/buildings/market.tres (MarketData.instance()); its levels (stock,
## caravans, the guild tax, upgrade cost and time) are MarketLevelData in
## data/building_levels/market.tres. Never written at runtime.

## The goods it trades, in the order the market dialog shows them. A lot
## bought is filled from other players' for-sale piles first, then the
## guild's stock.
@export var goods: Array[MarketGood] = []
## Goods put up for sale (or taken back) per order; MarketGood.sell_gold is per lot.
@export var lot := 0
## A new market's guild stock: this share of its level's stock, of each good.
@export var start_stock := 0.0
@export_group("The guild's caravans")
## Seconds between the guild's caravans (one at a time, while the stock has room).
@export var restock_every := 0.0
## Each brings this share of the level's stock, of each good (up to the room left).
@export var restock := 0.0
@export_group("The trader and trade caravans")
## Goods per second the trader packs into a load.
@export var pack_rate := 0.0
## Goods a load holds at most; it leaves when full or when the pile is empty.
@export var caravan_load := 0
## A trade caravan's HP and speed (tiles per second).
@export var caravan_hp := 0.0
@export var caravan_speed := 0.0
## On the road a caravan turns back when a visible enemy is within this many
## tiles of the way ahead; none sets off while one is that close to its route.
@export var blocked_radius := 0.0
## Waypoints of the way ahead a caravan on the road looks at.
@export var look_ahead := 0
## Gold for salvage of the guild's goods brought back, as a share of what the
## goods cost to buy.
@export var finder_fee := 0.0
@export_group("Equipment and relics")
## Random items on offer (only where Game.items_enabled), rolled anew by each
## guild caravan that arrives; buying one needs no trader, only room in the armoury.
@export var item_offer := 0
## What an item on offer costs (gold).
@export var item_gold := 0
## Every this many seconds of a trader tending the market (it pauses while
## he is away) he brings a new relic for sale; one not bought by then is gone.
@export var relic_after := 0.0
## What a relic on offer costs (gold).
@export var relic_gold := 0
## Selling an item or relic (a trader needed): the guild pays this share of
## its buying price (item_gold, relic_gold), minus the guild tax, on arrival.
@export var item_sell := 0.0
## Co-op: an item sold at or below the guild's price waits this many seconds
## of the trader's time for another player, then the guild buys it.
@export var edge_delay := 0.0
## Seconds the trader packs an item sold (a load of its own).
@export var item_pack_time := 0.0
@export_group("Co-op demands")
## A demand (*Ask the others*) asks for this many lots of a good.
@export var demand_lots := 0
## At most one demand per player every this many seconds of game time
## (another meanwhile does nothing: it keeps the other players' logs readable).
@export var demand_cooldown := 0.0


## What the guild trades of `good` (a resource id), null if it doesn't trade it.
func good_of(good: String) -> MarketGood:
	for g in goods:
		if Economy.id(g.good) == good:
			return g
	return null


## The ids of the goods it trades, in order ("food", "materials").
func good_ids() -> Array[String]:
	var out: Array[String] = []
	for g in goods:
		out.append(Economy.id(g.good))
	return out


## Level `lv`'s entry (1-based; clamped to the levels there are).
func level(lv: int) -> MarketLevelData:
	return at_level(clampi(lv, 1, level_count())) as MarketLevelData


## The marketplace's data (data/buildings/market.tres).
static func instance() -> MarketData:
	return find(&"market") as MarketData
