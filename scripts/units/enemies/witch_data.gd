class_name WitchData
extends EnemyData
## A witch (WitchBehavior, SpellBolt): no melee; she stops at manned towers
## within spell_range and bewitches their unit (it stops for enchant_ratio x
## her spell_cooldown); her bolt (spell_speed tiles/s) does spell_damage to
## elementals, the hero, units and villagers outside. After
## spell_ignore_after casts at the same target she ignores it, unless it
## attacks her again.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var spell_range := 0.0
@export var spell_cooldown := 0.0
@export var enchant_ratio := 0.0
@export var spell_speed := 0.0
@export var spell_ignore_after := 0
