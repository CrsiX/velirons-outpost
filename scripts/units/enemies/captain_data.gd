class_name CaptainData
extends EnemyData
## A Legion captain (CaptainBehavior): never killed; below retreat_below of its
## HP it falls back (untargetable, retreat_speed x as fast) and is gone.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var retreat_below := 0.0
