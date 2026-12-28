class_name Haste
extends RefCounted
## A war cry's haste on one of ours (`cry` on MilitaryUnit, Hero and Summon;
## docs/military-design.md §3a): its timers run 1 + `bonus` times as fast until
## Game.clock reaches `until`. Read through Combat.haste, which adds a siren's
## song.

var bonus := 0.0
var until := -1.0


## One haste per holder, never stacked: a cry at least as strong as the one it
## has refills it (the stronger value, the later end); a weaker cry counts only
## once the stronger one has run out. `now` is Game.clock.
func refresh(now: float, p_bonus: float, duration: float) -> void:
	if now >= until or p_bonus > bonus + 0.0001:
		bonus = p_bonus
		until = now + duration
	elif p_bonus >= bonus - 0.0001:
		until = maxf(until, now + duration)


## How many times as fast its timers run at `now` (1 = no haste).
func rate(now: float) -> float:
	return 1.0 if now >= until else 1.0 + bonus


## For a save: [bonus, until].
func capture() -> Array:
	return [bonus, until]


## From a save: `d` from capture.
func restore(d: Array) -> void:
	bonus = float(d[0])
	until = float(d[1])
