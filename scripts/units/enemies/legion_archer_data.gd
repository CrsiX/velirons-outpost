class_name LegionArcherData
extends EnemyData
## A Legion archer (LegionArcherBehavior): it stops to shoot our people
## out in the open within shoot_range (looking for the nearest every
## scan_every s); its arrows fly arrow_speed tiles/s.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var shoot_range := 0.0
@export var arrow_speed := 0.0
@export var scan_every := 0.0
