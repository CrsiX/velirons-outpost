class_name DeathPriestData
extends MilitaryData
## A kind that burns one enemy with a steady ray (the Death Priest;
## DeathRayBehavior, docs/acolyte-design.md §8). While it stays on the same
## enemy (the focus) the ray climbs one step every step_time s, up to `steps`:
## its damage per second is ray_start + (ray_top - ray_start) x
## (step / steps)^ray_curve, dealt every tick_time s. When the focus ends, the
## steps are lost and it waits `cooldown` s. Both ray stats grow with the level.
## The last tithe_steps share of the steps feeds the unholy near the target.
## Values in data/military/<id>.tres (see MilitaryData).

@export_group("Ray")
## Seconds on the same enemy for one step.
@export var step_time := 1.0
## Steps up to the cap.
@export var steps := 1
## The exponent of the climb (1: every step adds the same).
@export var ray_curve := 1.0
## Seconds between two hits of the ray.
@export var tick_time := 0.25

@export_group("Tithe")
## The share of the steps, from the top, at which the ray feeds the unholy.
@export var tithe_steps := 0.0
## How near the target (tiles) an unholy enemy gets its part.
@export var tithe_radius := 0.0
## The share of the HP the ray really takes that they get, split evenly.
@export var tithe_share := 0.0

@export_group("Self-heal")
## The share of the HP the ray really takes that it gets back itself.
@export var self_heal := 0.0
## At most this share of its max HP per second.
@export var self_heal_cap := 0.0

@export_group("Stats")
## Damage per second as the ray starts.
@export var ray_start := Vector2.ZERO
## Damage per second at the top step.
@export var ray_top := Vector2.ZERO


func range_of(s: Stat) -> Vector2:
	match s:
		Stat.RAY_START:
			return ray_start
		Stat.RAY_TOP:
			return ray_top
	return super(s)


## The step after `held` seconds on the same enemy (0 .. steps).
func step_at(held: float) -> int:
	return clampi(floori(held / step_time), 0, steps)


## How far up the climb `step` is (0: ray_start, 1: ray_top).
func climb(step: int) -> float:
	return pow(float(step) / float(steps), ray_curve)


## The first step that feeds the unholy.
func tithe_from() -> int:
	return steps + 1 - roundi(steps * tithe_steps)


## Damage per second averaged over one full climb, from the first step to the
## top one, for a ray from `start` to `top`: what the specialisation rule and
## the balancing bot compare (docs/military-design.md §3).
func average_dps(start: float, top: float) -> float:
	var sum := 0.0
	for i in steps + 1:
		sum += lerpf(start, top, climb(i))
	return sum / (steps + 1)
