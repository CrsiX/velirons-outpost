class_name OctopusData
extends EnemyData
## The gigantic octopus (OctopusBehavior; docs/aquatic-design.md): `arms`
## arms each reach arm_range (a reaching tip moves arm_reach_speed tiles/s),
## one target each; a hooked unit is pulled at arm_pull tiles/s and takes
## spell_damage per s. An arm (an enemy of kind arm_kind) at 0 HP is gone for
## arm_respawn s; after a grapple an arm waits arm_cooldown s; the arms start
## arm_stagger s apart. With nobody in reach an arm smashes a building
## within arm_range: arm_smash HP every smash_cooldown s (docs/siege-design.md
## §5.5). After a hurt dive it can't dive again for dive_lockout s.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var arms := 0
@export var arm_kind := &""
@export var arm_range := 0.0
@export var arm_cooldown := 0.0
@export var arm_stagger := 0.0
@export var arm_reach_speed := 0.0
@export var arm_pull := 0.0
@export var arm_respawn := 0.0
@export var arm_smash := 0.0
@export var smash_cooldown := 0.0
@export var dive_lockout := 0.0
