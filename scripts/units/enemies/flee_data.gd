class_name FleeData
extends EnemyData
## The undead horse (FleeBehavior): it bolts to the quietest spot within
## flee_search tiles (again every flee_every s); an unraised one vanishes
## after flee_time s.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var flee_search := 0.0
@export var flee_every := 0.0
@export var flee_time := 0.0
