class_name LeviathanData
extends EnemyData
## A leviathan (LeviathanBehavior; docs/aquatic-design.md): it surfaces near
## our people for surface_min..surface_max s and channels a water blast
## (blast_windup s, then spell_damage per s for blast_time s) at someone
## within blast_range, every blast_cooldown s. Losing flee_share of its max
## HP in one surfacing makes it dive early; then it stays up at least
## flee_min_up s the next time. It moves on at least move_on tiles after each
## dive; with nobody to blast it still comes up every idle_surface s. Under
## water it picks the spot to swim to again every replan s.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var blast_range := 0.0
@export var blast_windup := 0.0
@export var blast_time := 0.0
@export var blast_cooldown := 0.0
@export var surface_min := 0.0
@export var surface_max := 0.0
@export var idle_surface := 0.0
@export var flee_share := 0.0
@export var flee_min_up := 0.0
@export var move_on := 0.0
@export var replan := 0.0
