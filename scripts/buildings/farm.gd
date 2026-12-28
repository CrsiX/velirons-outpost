class_name Farm
extends Larder
## 3x3 field outside the walls. Grows food while a farmer is assigned; the
## farmer carries the stored food home. Its stock is a Larder's: rats eat it.

## How good a farm's soil is, by its mean fertility (soil_band): what its
## placement highlight shows (WorldOverlay.farm_color) and the start farm prefers.
enum Soil { POOR, FAIR, GOOD }

## Its ground's share of FARM_RATE and its fresh-water bonus (fertility,
## water_bonus), read once in setup: a farm never moves and the ground doesn't change.
var _fertility := 0.0
var _water_bonus := 0.0
var _field: Sprite2D
var _shed: Sprite2D
var _site_sprite: Sprite2D


## The mean fertility of the grounds under `foot`, tiles on the map
## (GroundData.fertility; docs/map-model-design.md §4.1): the share of
## FARM_RATE a farm there grows.
static func fertility(map: MapData, foot: Array[Vector2i]) -> float:
	var sum := 0.0
	for t in foot:
		sum += map.ground_at(t).fertility
	return sum / foot.size()


## The Soil band of a farm whose tiles' mean fertility is `mean` (fertility):
## GOOD from Config.FARM_FERTILITY_GOOD, FAIR from FARM_FERTILITY_POOR, else POOR.
static func soil_band(mean: float) -> Soil:
	if mean >= Config.FARM_FERTILITY_GOOD:
		return Soil.GOOD
	return Soil.FAIR if mean >= Config.FARM_FERTILITY_POOR else Soil.POOR


## Why a farm can't stand on `foot` (tiles on the map) for its soil, "" if
## it can: fewer than Config.FARM_FERTILE_TILES_MIN of its tiles have
## fertile ground (§4.1).
static func soil_error(map: MapData, foot: Array[Vector2i]) -> String:
	var fertile := foot.filter(func(t: Vector2i) -> bool: return map.ground_at(t).fertility > 0.0).size()
	return "" if fertile >= Config.FARM_FERTILE_TILES_MIN else "Too little fertile ground here"


## Config.FARM_WATER_BONUS where fresh water (FluidData.fresh) lies beside
## `foot`, else 0 (§4.1: salt water, hot springs and the like give none).
static func water_bonus(map: MapData, foot: Array[Vector2i]) -> float:
	for t in foot:
		for nb in MapData.neighbors4(t):
			var fluid := map.fluid_at(nb)
			if fluid and fluid.fresh:
				return Config.FARM_WATER_BONUS
	return 0.0


func setup(p_game: Game, p_kind: StringName, p_tile: Vector2i, p_complete: bool) -> void:
	super(p_game, p_kind, p_tile, p_complete)
	_fertility = fertility(game.map, tiles())
	_water_bonus = water_bonus(game.map, tiles())


func _build_visuals() -> void:
	# The field is flat, so it lives on the decal layer (under units);
	# the shed on the back tile is a normal y-sorted sprite.
	_field = Sprite2D.new()
	_field.position = position
	game.world.decals.add_child(_field)
	_shed = Art.sprite("farm_shed")
	_shed.show_behind_parent = true
	_shed.position = Iso.to_world(Vector2(-1, -1))
	add_child(_shed)
	_site_sprite = Art.sprite("site")
	_site_sprite.show_behind_parent = true
	add_child(_site_sprite)
	# Sort by the back tile so units on the field are drawn in front of the shed.
	position = Iso.tile_to_world(tile + Vector2i(-1, -1))
	_shed.position = Vector2.ZERO
	_site_sprite.position = Iso.to_world(Vector2(1, 1))


func refresh() -> void:
	Art.apply(_field, "farm_field" if complete else "farm_site")
	_shed.visible = complete
	_site_sprite.visible = not complete
	_field.modulate = Color.WHITE if (worker != null or not complete) else Color(0.7, 0.7, 0.7)
	if tearing_down:
		_field.modulate.a = 0.6
	queue_redraw()


func _exit_tree() -> void:
	if is_instance_valid(_field):
		_field.queue_free()


func _process(delta: float) -> void:
	if game.is_client:
		return
	var before := stored
	if working() and worker != null and not has_rats():
		stored = minf(stored + rate() * delta, Config.FARM_CAPACITY)
	since_gain = 0.0 if stored > before else since_gain + delta


## Food per second while worked: FARM_RATE times the mean fertility of its
## tiles, + its bonuses (_bonus).
func rate() -> float:
	return Config.FARM_RATE * _fertility * (1.0 + _bonus())


## The share added to its yield: fresh water beside it, a relic's (Harvest
## idol) and Crop rotation's.
func _bonus() -> float:
	return _water_bonus + (village.relic_bonus("food") + village.adv_bonus("food") if village else 0.0)


## A working farm's own lines and actions in its panel.
func _work_info(d: Dictionary) -> void:
	var lines: Array[String] = d["lines"]
	var actions: Array[Dictionary] = d["actions"]
	lines.append("Stored food: %d / %d" % [int(stored), int(Config.FARM_CAPACITY)])
	lines.append("Soil fertility: %d %%" % roundi(_fertility * 100.0))
	if has_rats():
		lines.append("%d rat%s eating the crops: nothing grows!" % [rats.size(), "" if rats.size() == 1 else "s"])
	if worker:
		lines.append("Worked by a farmer (+%.2f food/s)" % rate())
		if _bonus() > 0.001:
			lines.append("Food bonus: +%d %%" % roundi(_bonus() * 100.0))
		actions.append({"label": "Unassign farmer", "action": func() -> void: game.command("unassign_worker", {"building": nid})})
	else:
		lines.append("Idle: assign a farmer to grow food.")
		var free := village.population.free_farmers()
		actions.append({
			"label": "Assign farmer" if not free.is_empty() else "No free farmer",
			"disabled": free.is_empty(),
			"action": func() -> void: game.command("assign_worker", {"building": nid}),
		})


## The bars sit over the field centre, not over the back tile the farm is
## anchored on.
func _bar_y() -> float:
	return Iso.to_world(Vector2(1, 1)).y - 70.0
