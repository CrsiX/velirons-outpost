class_name LegionArcherData
extends EnemyData
## A Legion archer (LegionArcherBehavior): it stops to shoot our people
## out in the open within shoot_range; its arrows fly arrow_speed tiles/s.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var shoot_range := 0.0
@export var arrow_speed := 0.0
