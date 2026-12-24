class_name SpiderMotherData
extends EnemyData
## A spider mother (SpiderMotherBehavior; docs/enemies-design.md §10.9):
## lays clutches of clutch.x..clutch.y `lays` eggs (lay_spread tiles around
## her), the first within lay_near tiles of a manned post of ours (or when
## first alarmed), then every lay_every s, at most max_clutches. Alarmed
## (a fighter within alarm_range, a tower, a hit) while fewer than
## guard_count of her young are within guard_radius, she stops, lays and
## waits for the hatch; then not again for alarm_cooldown s. She looks for
## an alarm every alarm_scan s.
## Values in data/enemies/<id>.tres (see EnemyData).

@export var lays := &""
@export var clutch := Vector2i.ZERO
@export var lay_spread := 0.0
@export var lay_near := 0.0
@export var lay_every := 0.0
@export var max_clutches := 0
@export var alarm_range := 0.0
@export var guard_radius := 0.0
@export var guard_count := 0
@export var alarm_cooldown := 0.0
@export var alarm_scan := 0.0
