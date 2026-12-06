class_name MarketGood
extends Resource
## One good the marketplace trades (MarketData.goods): what the guild sells a
## lot of it for, and pays for one.

@export var good := Economy.Res.FOOD
## A lot bought from the guild: `amount` of the good for `gold`.
@export var amount := 0
@export var gold := 0
## Gold the guild pays at the map edge for MarketData.lot of it, before its tax.
@export var sell_gold := 0
