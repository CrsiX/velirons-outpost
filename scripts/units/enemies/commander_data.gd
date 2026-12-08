class_name CommanderData
extends EnemyData
## A Legion commander (CommanderBehavior): every Legion soldier within
## command_radius (itself too) strikes and shoots 1 + command_haste times as
## fast and takes command_guard x the damage (Enemy.haste, Enemy.guard; the
## strongest commander counts). Every rally_every s while it lives it sends
## `rally` (one kind per soldier, in this order) for the wave from an edge
## spawn, the first after first_rally s. `downed`: at 0 HP it isn't killed:
## it keeps 1 HP and falls back (retreat_speed) and is gone.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var command_radius := 0.0
@export var command_haste := 0.0
@export var command_guard := 1.0
@export var rally_every := 0.0
@export var first_rally := 0.0
@export var rally: Array[StringName] = []
@export var downed := false
