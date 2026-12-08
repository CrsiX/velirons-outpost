class_name MarketLevelData
extends BuildingLevelData
## A level of the marketplace (Market; data/building_levels/market.tres):
## higher levels hold more, send more caravans at once and pay the guild less.

## Goods of each kind the guild's buying stock and the for-sale pile hold at most.
@export var stock := 0
## The village's own trade caravans on the road at once (Market.caravan_cap adds advancements).
@export var caravans := 0
## The guild tax: the share taken from sales to the guild at the map edge
## (none between players; Market.tax cuts it).
@export var tax := 0.0
