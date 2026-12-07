class_name ThiefData
extends EnemyData
## A thief (ThiefBehavior): at a gate it steals max(a random whole number
## from wave to 2 x wave, steal_share of the gold) and runs back; a trade
## caravan within rob_reach is robbed instead.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var steal_share := 0.0
@export var rob_reach := 0.0
