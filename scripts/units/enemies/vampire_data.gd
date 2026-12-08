class_name VampireData
extends EnemyData
## A vampire (VampireBehavior): it gets back `drain` of the HP it really takes
## from what it hits. Once, at bat_below of its max HP, it turns into a bat for
## bat_time s (flying at bat_speed); a bat at a gate gains bat_gate_heal of
## its max HP and flies back.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var drain := 0.0
@export var bat_below := 0.0
@export var bat_time := 0.0
@export var bat_speed := 0.0
@export var bat_gate_heal := 0.0
