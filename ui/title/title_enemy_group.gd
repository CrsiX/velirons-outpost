class_name TitleEnemyGroup
extends Resource
## A group of enemies coming down the road in a title backdrop scene
## (TitleSceneData.enemies). Times are game seconds. Never written at runtime.

## Its enemies' kinds, one entry per enemy, in the order they come.
@export var kinds: Array[StringName] = []
## Road tiles before the gate where they come from.
@export var from_road := 0
## First, game seconds after the start.
@export var at := 0.0
## Again and again this often; 0: once.
@export var every := 0.0
## Seconds between two of the group.
@export var gap := 0.0
## Their strength, as in that wave.
@export var wave := 1
## Water monsters: from the deep water nearest the village in the body of its
## nearest water spawn (Aqua.eligibility); without one, down the road.
@export var water := false
