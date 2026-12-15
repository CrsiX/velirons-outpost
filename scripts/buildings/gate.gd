class_name Gate
extends StaticPiece
## A village gate: a barrier like the wall, but villagers walk through it,
## it keeps watch though nobody mans it, and "slip" enemies at the end of
## their road are held up at it (Enemy, Config.SIEGE_SLIP_TIME).


## Gates always keep watch as far as their data's `sight`, even though nobody
## mans them (until devastated).
func sight_radius() -> float:
	if devastated:
		return 0.0
	return building_data().sight


func _hold_line() -> String:
	return "Holds enemies back until they break it."
