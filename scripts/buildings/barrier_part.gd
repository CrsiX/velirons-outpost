class_name BarrierPart
extends Node
## What makes a building a piece of its village's defence ring (glossary:
## Barrier): the gate, the walls and the wall towers, whose data says
## `barrier` (docs/siege-design.md §5). They share no base class (the wall
## tower is a Tower), so this is a component: Building.setup adds one as a
## child and keeps it in Building.barrier, null for every other building.
## The siege field counts what it costs to break, enemies take no raid
## target from it, feather boots walk over it, and Murder holes strike back
## from it.

## The building it is part of, given when it is made.
var building: Building


func _init(p_building: Building) -> void:
	building = p_building
	name = "BarrierPart"


## How wide Murder holes' stakes come up under `foe` (Config.SPIKES_FX_*): by its
## size on screen, so they fit a rat as well as a rider.
static func spikes_radius(foe: Enemy) -> float:
	var f := 1.0
	if foe.sprite != null and foe.sprite.texture != null:
		var size := foe.sprite.get_rect().size * foe.sprite.scale.abs()
		f = clampf(maxf(size.x, size.y) / Config.SPIKES_FX_REF_SIZE, Config.SPIKES_FX_MIN, Config.SPIKES_FX_MAX)
	return Config.SPIKES_FX_RADIUS * f


## Standing in the way: finished and not devastated.
func holds() -> bool:
	return building.complete and not building.devastated


## Murder holes (AdvancementData spikes_chance, spikes_share): struck in melee
## by `source`, it may cost the attacker a share of its max HP; spikes of wood
## shoot up under it. The kill is the building's (kill_by.fortifications).
func strike_back(source: Node) -> void:
	if not source is Enemy:
		return
	var foe := source as Enemy
	var s := building.village.adv_with(&"spikes_chance")
	if foe.dead or s == null or randf() >= s.spikes_chance:
		return
	Combat.burst(building.game, "spikes", foe.position, spikes_radius(foe))
	foe.take_damage(foe.max_hp * s.spikes_share, building, Damage.Category.PURE)


## The village's "under attack" toast and log line, for the first blow on its
## ring in a wave (Siege.on_damaged decides when).
func warn(source: Node) -> void:
	var v := building.village
	var by := building.game.who(source) if source else "enemies"
	v.toast("The %s is under attack!" % building.noun(), Color("ff9a6a"))
	v.events.info("%s is under attack by %s" % [building.label().capitalize(), by])
