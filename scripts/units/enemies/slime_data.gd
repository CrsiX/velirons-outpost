class_name SlimeData
extends EnemyData
## A slime (docs/enemies-design.md): each level its own kind; one that dies
## splits into split_count of split_into (none: it just dies). A spawned slime
## rolls one of `colors` (equal chances; EnemyLook.color, sprite
## unit_<art>_<color>); its halves keep it.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var level := 0
@export var split_into := &""
@export var split_count := 0
@export var colors: Array[String] = []
