class_name MountedData
extends EnemyData
## A rider (MountedBehavior; docs/enemies-design.md §10.12): it rides `mount`
## (an enemy kind: its corpse and resist) with mount_hp HP (scaled like hp;
## every hit lands on it while it lives, none carries over to the rider), and
## once the mount falls it is `rider`. It hunts anything of ours outside
## or melee fighters only (`hunts`); with `escort` it keeps near the
## Legion's soldiers on foot. Its speed is the mounted speed, siege its blows
## on walls while mounted, gold_on_kill is paid when the mount falls (the
## rider pays its own). How riders ride: the MOUNTED_* consts. Values in
## data/enemies/<id>.tres (see EnemyData).

## Whom it hunts (`hunts`).
enum Hunts {
	## Melee fighters only: the hero, melee soldiers, summons.
	MELEE,
	## Anyone of ours outside: also villagers out of shelter.
	ALL,
}

@export var mount := &""
@export var mount_hp := 0.0
@export var rider := &""
@export var hunts := Hunts.MELEE
