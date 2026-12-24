class_name Groups
extends RefCounted
## The scene-tree groups the game puts its nodes in, one StringName constant
## each, so a misspelt group is a parse error instead of a group nobody is in.
## Use these with add_to_group, is_in_group and get_nodes_in_group.

## Every living enemy (Enemy.setup; leaves it when it dies or is released).
const ENEMIES := &"enemies"
## Ours that enemies fight in the field: soldiers, summons, the hero while in
## play (Hero.IN_PLAY_GROUPS).
const MELEE_DEFENDERS := &"melee_defenders"
## Civilians and trade caravans: what enemies in reach may hurt.
const VILLAGERS := &"villagers"
## Whatever lifts the fog around it (buildings, units, the hero).
const OBSERVERS := &"observers"
## The heroes (every village's healing mages look for them).
const HEROES := &"heroes"
## Soldiers: a military unit walking the map (Soldier), not one in a tower.
const FIELD_UNITS := &"field_units"
## Summoned elementals.
const SUMMONS := &"summons"
## Trade caravans on the map.
const TRADE_CARAVANS := &"trade_caravans"
## Entities the host replicates to co-op clients.
const REPLICATED := &"replicated"
