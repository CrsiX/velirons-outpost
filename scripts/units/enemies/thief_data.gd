class_name ThiefData
extends EnemyData
## A thief (ThiefBehavior): at a gate it steals max(a random whole number
## from wave to 2 x wave, steal_share of the gold) and runs back; a trade
## caravan within rob_reach is robbed instead: it looks for one every
## rob_scan_every s and, chasing one, finds its way to it again every
## rob_repath_every s (the cart moves on).
## Values in data/enemies/<id>.tres (see EnemyData).

@export var steal_share := 0.0
@export var rob_reach := 0.0
@export var rob_scan_every := 0.0
@export var rob_repath_every := 0.0
