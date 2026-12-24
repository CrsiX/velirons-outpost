class_name NecromancerData
extends EnemyData
## A necromancer (NecromancerBehavior): a corpse within raise_range gets
## cast_time s of channelling, then rises with raise_hp of its max HP,
## draining to 0 over raise_decay s; killed, a raised enemy pays raise_gold of
## its kind's kill gold (rounded down). What it raises takes raised_holy x
## holy damage, raised_poison x poison and raised_death x death damage (on top
## of its kind's own factor). It looks for a fighter of ours near it every
## ally_scan s and for a corpse to raise every corpse_scan s.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var cast_time := 0.0
@export var raise_range := 0.0
@export var raise_hp := 0.0
@export var raise_decay := 0.0
@export var raise_gold := 0.0
@export var raised_holy := 1.0
@export var raised_poison := 1.0
@export var raised_death := 1.0
@export var ally_scan := 0.0
@export var corpse_scan := 0.0
