class_name EggData
extends EnemyData
## A spider egg (EggBehavior): after hatch_time s it hatches into
## hatch_into (as strong as its mother's wave); it wobbles for the last
## wobble_time s; the broken shell stays shell_time s.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var hatch_into := &""
@export var hatch_time := 0.0
@export var wobble_time := 0.0
@export var shell_time := 0.0
