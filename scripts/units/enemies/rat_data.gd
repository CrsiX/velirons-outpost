class_name RatData
extends EnemyData
## A rat (RatBehavior): on the road it looks for a farm within farm_search;
## there it eats farm_eat stored food per second. Villagers and units within
## bite_range get bitten. Through a gate it eats max(gate_eat,
## gate_eat_share x the village's food) and is gone. On a farm it vanishes
## after vanish_after s without being attacked. An empty farm that grew
## nothing for give_up_after s: every give_up_check s each rat on it gives it
## up with give_up_chance. It thinks again (farm, victim, gate) every
## think_every s, and chasing a victim finds its way again every repath s.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var farm_search := 0.0
@export var bite_range := 0.0
@export var farm_eat := 0.0
@export var gate_eat := 0
@export var gate_eat_share := 0.0
@export var vanish_after := 0.0
@export var give_up_after := 0.0
@export var give_up_check := 0.0
@export var give_up_chance := 0.0
@export var think_every := 0.0
@export var repath := 0.0
