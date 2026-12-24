class_name SirenData
extends EnemyData
## A siren (SirenBehavior; docs/aquatic-design.md): she keeps hold_range from
## the nearest of ours and sings (song_radius; strength s = 1 - d /
## song_radius): mobile units of ours are pulled towards her at song_pull x s
## tiles/s, and every unit's timers run 1 - song_slow x s as fast. After
## patience s without luring anyone, or max_hold s of holding in all, she
## walks to the gate. Every scan_every s she looks about her and notes her
## HP (for a hurt dive).
## Values in data/enemies/<id>.tres (see EnemyData).

@export var song_radius := 0.0
@export var song_pull := 0.0
@export var song_slow := 0.0
@export var hold_range := 0.0
@export var patience := 0.0
@export var max_hold := 0.0
@export var scan_every := 0.0
