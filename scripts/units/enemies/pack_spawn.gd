class_name PackSpawn
extends Resource
## Packs of a kind that join a wave besides its mix (EnemyData.packs;
## docs/enemies-design.md §1): from from_wave, a wave gets them with chance
## `chance` (rolled per kind): `count` packs (x..y, more every more_every
## waves), each of `size` (x..y), all of a pack from one spawn, `gap` seconds
## apart. Rats go for the farms; ghouls need each other to rise again. Part
## of the kind's data file; never written at runtime.

## Where it comes in the order the kinds' packs are rolled in.
@export var order := 0
@export var from_wave := 0
@export var chance := 0.0
@export var count := Vector2i.ZERO
@export var more_every := 0
@export var size := Vector2i.ZERO
@export var gap := 0.0
