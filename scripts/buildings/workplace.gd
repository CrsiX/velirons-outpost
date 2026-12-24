class_name Workplace
extends Building
## A building one villager works at: a farm (farmer), a worker camp (forester).
## Which role works where is set per role (CivilianData.works_at, data/civilians/).
## Population assigns workers automatically: a new villager of that role goes
## to a vacant workplace, and a finished workplace takes an idle one.

## The villager working here, or null.
var worker: Civilian = null
## What this workplace has brought home in all (food / building material;
## the balancing bot's ledger reads it).
var delivered := 0.0


## The civilian role that works here ("farmer" for a farm), or "".
func worker_role() -> StringName:
	return CivilianData.worker_role(kind)
