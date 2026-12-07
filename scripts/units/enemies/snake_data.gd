class_name SnakeData
extends EnemyData
## A snake (SnakeBehavior; docs/enemies-design.md §10.14): it goes for
## anyone of ours outside within hunt_radius tiles.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var hunt_radius := 0.0
