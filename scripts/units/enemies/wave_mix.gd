class_name WaveMix
extends Resource
## A kind's share of the normal waves (EnemyData.wave_mix; Config.wave_composition):
## it joins from from_wave; its share of the wave starts at `share` and grows
## by `growth` per wave, up to max_share. Config.WAVE_FILLER makes up the rest.
## Part of the kind's data file; never written at runtime.

## Where it comes in the mix's order (the order the shares are worked out in).
@export var order := 0
@export var from_wave := 0
@export var share := 0.0
@export var growth := 0.0
@export var max_share := 0.0
## Only for a village its water monsters can reach (see Aqua); elsewhere the
## filler takes its share.
@export var needs_water := false
## At most this many per wave and village (0: no cap; the rest go to the
## filler); with max_count_every it grows by 1 every that many waves after
## from_wave.
@export var max_count := 0
@export var max_count_every := 0
## It comes in a wave only with this chance, rolled per wave and village by
## Waves (1: always, no roll).
@export var chance := 1.0


## The most of it in wave `n` (per village); -1 without a cap.
func max_count_at(n: int) -> int:
	if max_count <= 0:
		return -1
	var more := maxi(n - from_wave, 0) / max_count_every if max_count_every > 0 else 0
	return max_count + more
