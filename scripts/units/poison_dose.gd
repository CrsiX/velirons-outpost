class_name PoisonDose
extends Resource
## A poisoner's dose (EnemyData.poison; Poison): a tick at once, then one every
## `interval` s, each `decay` x the one before, until a tick would be below
## `cutoff`. A field left at 0 takes the usual (Config.POISON_DECAY,
## POISON_INTERVAL, POISON_CUTOFF). Part of the kind's data file; never
## written at runtime (Poison.params makes a new one).

@export var decay := 0.0
@export var interval := 0.0
@export var cutoff := 0.0
