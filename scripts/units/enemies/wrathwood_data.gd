class_name WrathwoodData
extends EnemyData
## The wrathwood (WrathwoodBehavior, Wrathwoods; docs/enemies-design.md §10.10):
## never in a wave, a tree a forester starts on may wake up as one. After its
## forester (chase), then his worker camp, then it wanders wander_time s
## within wander_radius, walks home to its old tile and guards it for good:
## anyone of ours within territory tiles is attacked, chased no farther than
## leash tiles from home. A ready blow goes at what is within strike_reach as
## it passes. Within regrow_radius of a tree it heals regrow x its max HP per
## s, x home_boost for home_boost_time s once back home. Root grip: every
## grip_every s, with one of ours on the ground within grip_radius, it stops
## grip_cast s and holds them all in place for grip_time s. It wakes over
## wake_time s. Values in data/enemies/<id>.tres (see EnemyData).

@export var wake_time := 0.0
## How far its blows reach (tiles).
@export var strike_reach := 0.0
@export var regrow := 0.0
@export var regrow_radius := 0.0
@export var home_boost := 1.0
@export var home_boost_time := 0.0
@export var wander_time := 0.0
@export var wander_radius := 0.0
@export var territory := 0.0
@export var leash := 0.0
@export var grip_every := 0.0
@export var grip_radius := 0.0
@export var grip_cast := 0.0
@export var grip_time := 0.0
## The share of a grip in which the roots grow up round a leg, and the share
## at its end in which they sink back (WrathwoodBehavior draws them so). One
## nothing holds (Unit.immovable: the hero in heavy steel boots) sees them
## grow on and, fully grown, sink back at once: no hold.
@export var roots_grow := 0.0
@export var roots_sink := 0.0
## With nobody to grip it tries again after grip_retry s. It looks for trees
## about it every tree_scan s and, guarding, for anyone in its territory every
## guard_scan s. Walking, it finds its way again every chase_replan s after
## its forester or a foe, every camp_replan s to the camp, and every
## walk_replan s wandering and going home (and whenever its goal changes or
## the way ends; its walk_replan is longer than any wander or walk home, so it
## means never on a timer).
@export var grip_retry := 0.0
@export var tree_scan := 0.0
@export var guard_scan := 0.0
@export var chase_replan := 0.0
@export var camp_replan := 0.0
@export var walk_replan := 0.0

@export_group("Waking")
## When a tree wakes up as one (Wrathwoods), rolled once per tree at a
## forester's first blow on it: the chance by tree kind (a prop in
## Config.TREE_CHOP_TIME; missing or 0: never), plus `remember` for every tree
## that village's foresters felled so far (only for kinds with a chance), never
## above max_chance. None before from_wave has begun, nor for quiet_waves
## waves after the village's last one died. A village has one at most at a
## time; never in the tutorial or the title backdrop (Game.wrathwoods).
@export var wake_chance: Dictionary[String, float] = {}
@export var remember := 0.0
@export var max_chance := 0.0
@export var from_wave := 0
@export var quiet_waves := 0
