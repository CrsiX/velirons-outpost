class_name Larder
extends Workplace
## A building with a stock rats eat (glossary: Larder): the farm, the
## merchant's stall and the marketplace. A larder is a food store; the stall's
## stock is goods, but to the rats it is the same: they go for it, eat from
## `stored`, and nothing refills while they are on it (RatBehavior). Each kind
## fills its own stock (a farm grows food, the stall and the market are
## restocked) and keeps `since_gain` up to date as it does.

## The stock rats eat (a farm's food, the stall's goods, the guild's food).
var stored := 0.0
## Rats eating here right now (enemy -> true): the stock doesn't refill.
var rats: Dictionary = {}
## Seconds since the stock last grew (rats give up on empty, barren larders).
var since_gain := 0.0


## Nothing stored and nothing gained for `seconds`: nothing left for rats.
func barren(seconds: float) -> bool:
	return stored <= 0.001 and since_gain >= seconds


func add_rat(rat: Node) -> void:
	rats[rat] = true


func remove_rat(rat: Node) -> void:
	rats.erase(rat)


## Any rat (still alive) on it?
func has_rats() -> bool:
	for r in rats.keys():
		if not is_instance_valid(r) or r.dead:
			rats.erase(r)
	return not rats.is_empty()


## Takes the whole units of the stock out (a farmer carrying the food home).
func take_food() -> int:
	var amount := int(stored)
	stored -= amount
	return amount


func info() -> Dictionary:
	var d := super.info()
	if working():
		_work_info(d)
	return d


## A working larder's own lines and actions in its panel; each kind has its own.
func _work_info(_d: Dictionary) -> void:
	pass
