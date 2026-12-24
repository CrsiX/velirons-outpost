class_name GhostData
extends EnemyData
## A ghost (docs/enemies-design.md §10.13; GhostBehavior, Pathing.ghost_path).
## At its spawn it picks one living villager of its village and hunts it:
##   road_share ..... it follows its road until it has covered this share of it,
##                    then flies (ghost_path) towards where its target is now
##   replan ......... seconds between plotting that flight again
##   detour_chance .. per replan, the flight may take a detour first ...
##   detour_length .. ... to a point this many tiles off (flavour)
##   solid_margin ... hunting, it turns solid within melee range
##                    (SUMMON_ATTACK_RANGE) plus this many tiles of its target, else faded
##   faded_alpha .... how it is drawn faded (its opacity)
##   phase_time ..... seconds its look takes to change between faded and solid
##   enrage_after ... hunting for this long in all, its speed is multiplied by ...
##   enrage_speed ... ... this for good, so a hunt can't stall
##   retreats ....... each time its target flees home it lurks faded and strolls
##                    (lurk_step: each leg x..y tiles from where it stands, within
##                    lurk_leash tiles of its target) until they come out again;
##                    after this many retreats it gives up
##   lurk_max ....... ... and after lurking this many seconds in all
##   roam_time ...... its target gone, it roams faded this long and then vanishes
##   roam_leg ....... each leg of its roaming is about this many tiles
##   light_scan ..... seconds between its looks at whether it stands revealed
## Values in data/enemies/<id>.tres (see EnemyData).

@export var road_share := 0.0
@export var replan := 0.0
@export var detour_chance := 0.0
@export var detour_length := 0.0
@export var solid_margin := 0.0
@export var faded_alpha := 0.0
@export var phase_time := 0.0
@export var enrage_after := 0.0
@export var enrage_speed := 1.0
@export var retreats := 0
@export var lurk_max := 0.0
@export var lurk_step := Vector2.ZERO
@export var lurk_leash := 0.0
@export var roam_time := 0.0
@export var roam_leg := 0.0
@export var light_scan := 0.0
