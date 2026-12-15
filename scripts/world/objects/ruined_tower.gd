class_name RuinedTower
extends MapObject
## A ruined watchtower (docs/world-design.md §9.5), or a ruined barracks (the
## map file's "building": "barracks", 2x2; the campaign's Wardline). The
## explorer (or anyone) can find it; only a hero can claim it (Explore mode
## goes for it before new land), first come first served, in any slice. The
## claiming village then owns the ruin; restoring it is an explicit order
## ("Restore (half cost)"): it becomes a devastated building of that kind of
## that village, and a builder repairs it like any other (docs/siege-design.md §4).

## The hero on her way to claim it.
var claimed_by: Node = null


## What it was, and becomes again: "watchtower" or "barracks".
func building() -> StringName:
	return StringName(str(data.get("building", "watchtower")))


## The art of a ruined `building` (its art's ruin form), "" for no building kind.
static func art_of(building_kind: StringName) -> String:
	var d := BuildingData.find(building_kind)
	return d.art + "_ruin" if d else ""


func art() -> String:
	return art_of(building())


func display_name() -> String:
	return "Ruined %s" % BuildingData.find(building()).display_name.to_lower()


func claimable() -> bool:
	return village == null and (claimed_by == null or not is_instance_valid(claimed_by))


## Half the price of a `kind` (rounded up): the repair of a devastated one
## (docs/siege-design.md §4).
static func restore_cost(kind: StringName = &"watchtower") -> Cost:
	return BuildingData.find(kind).cost.share_up(Config.REPAIR_SHARE)


func claim(v: Village) -> void:
	village = v
	claimed_by = null
	_update_tint()
	refresh()


## Tinted in the colour of the village that claimed it.
func tint() -> Color:
	var c := super.tint()
	return c * Color.WHITE.lerp(village.color, 0.25) if village != null else c


func found_message(_v: Village) -> String:
	if village != null:
		return ""
	return "Found a %s. The hero can claim it (Explore mode)." % display_name().to_lower()


func info() -> Dictionary:
	var d := super.info()
	var lines: Array[String] = d["lines"]
	var actions: Array[Dictionary] = d["actions"]
	if village == null:
		lines.append("Nobody's. The hero can claim it (Explore mode).")
	elif village == game.player_village:
		lines.append("Yours. A builder can restore it into a %s." % BuildingData.find(building()).display_name.to_lower())
		var cost := restore_cost(building())
		actions.append({
			"label": "Restore (%s)" % cost.icons(),
			"disabled": not village.economy.can_afford_cost(cost),
			"action": func() -> void: game.command("restore_ruin", {"ruin": nid}),
		})
	else:
		lines.append("Claimed by %s." % village.village_name)
	return d


func net_state() -> Array:
	return [village.id if village else -1]


func apply_net_state(s: Array) -> void:
	var vid := int(s[0]) if s.size() > 0 else -1
	var v: Village = game.villages[vid] if vid >= 0 and vid < game.villages.size() else null
	if v != village:
		if v:
			claim(v)
		else:
			village = null
			_update_tint()
