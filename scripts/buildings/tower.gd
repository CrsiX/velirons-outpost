class_name Tower
extends MilitaryPost
## A tower that holds one military unit of any kind. The plain Tower is the
## village's wall tower (a piece of the defence ring: its BarrierPart); the
## player's watchtower is a Watchtower, the town hall a TownHall. The tower
## never acts itself: its unit's behavior does, using the tower's range.
## Towers level up (for building material and a builder's time) to extend that
## range; they keep working while being upgraded. Its art is its data's `art`
## (with "_<level>", "_front" and "_ruin" forms) in its material.

var _spell_glow: Sprite2D
## Seconds the stationed unit stays enchanted by a witch (does nothing meanwhile).
var enchanted := 0.0
var _glow_t := 0.0
var _front: Sprite2D
var _site_sprite: Sprite2D
## Manual targeting (an advancement): the rule its unit and its elementals
## follow (Config.TARGETING_MANUAL; "default": nearest the village centre).
var targeting: StringName = &"default"
## The garrison's recoil still running; a new shot replaces it rather than stacking tweens.
var _recoil_tween: Tween


## Only a manned tower processes; from then on refresh() keeps it so.
func _ready() -> void:
	set_process(garrison != null)


func _art() -> String:
	var base := building_data().art
	return material_art(base if level == 1 else "%s_%d" % [base, level])


## What it looks like now: its ruin while devastated.
func _look() -> String:
	return material_art(building_data().art + "_ruin") if devastated else _art()


func has_ruin_art() -> bool:
	return true


func _front_art() -> String:
	var base := building_data().art + "_front"
	return material_art(base if level == 1 else "%s_%d" % [base, level])


## Its top level: Config.PIECE_BASE_MAX_LEVEL, higher with the Fortifications advancements.
func max_level() -> int:
	return mini(building_data().level_count(), village.max_piece_level() if village else Config.PIECE_BASE_MAX_LEVEL)


## Range of the stationed unit: tower base range plus the level bonus.
func range_tiles() -> float:
	var r := (building_data() as TowerData).range_at(level)
	return r * village.tower_range_factor() if village else r


func is_upgradable() -> bool:
	return true


func can_upgrade() -> bool:
	return free_for_work() and level < max_level()


## Its price plus the upgrades paid for (tear-down refund).
func materials_spent() -> int:
	var n := super.materials_spent()
	for i in range(1, level):
		n += material().scaled_cost(building_data().at_level(i + 1).cost).materials
	return n


func upgrade_cost() -> Cost:
	return material().scaled_cost(building_data().at_level(level + 1).cost) if level < max_level() else Cost.new()


func start_upgrade() -> void:
	upgrading = true
	upgrade_progress = 0.0
	upgrade_time = building_data().at_level(level + 1).work_time * material_factor()
	queue_redraw()


func pending_upgrade_cost() -> Cost:
	return upgrade_cost() if upgrading else Cost.new()


func finish_upgrade() -> void:
	super.finish_upgrade()
	gain_level()
	refresh()
	var tw := create_tween()
	scale = Vector2(1.06, 0.94)
	tw.tween_property(self, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build_visuals() -> void:
	sprite = Sprite2D.new()
	sprite.show_behind_parent = true
	add_child(sprite)
	_unit_sprite = Sprite2D.new()
	_unit_sprite.show_behind_parent = true
	add_child(_unit_sprite)
	# A High Priest's blessing.
	UnitFx.add_halo(_unit_sprite, game, func() -> Vector2: return act_center() if garrison == null or garrison.data().blessable else Vector2.INF)
	# A warrior's war cry.
	UnitFx.add_cry_mark(_unit_sprite, game, func() -> Haste: return garrison.cry if garrison != null else null)
	UnitFx.add_hunger_mark(_unit_sprite, game, func() -> MilitaryUnit: return garrison)  # (out of food)
	_spell_glow = Art.sprite("spell_glow")
	_spell_glow.show_behind_parent = true
	_spell_glow.visible = false
	add_child(_spell_glow)
	_front = Sprite2D.new()
	_front.show_behind_parent = true
	add_child(_front)
	_site_sprite = Art.sprite("site")
	_site_sprite.show_behind_parent = true
	add_child(_site_sprite)


func refresh() -> void:
	Art.apply(sprite, _look(), banner_tint())
	Art.apply(_front, _front_art(), banner_tint())
	sprite.visible = complete
	_front.visible = complete and not devastated
	_site_sprite.visible = not complete
	_unit_sprite.visible = complete and garrison != null and not devastated
	if garrison:
		UnitFx.show_unit(_unit_sprite, garrison.kind)
		_unit_sprite.position = _unit_spot()
		_spell_glow.position = _unit_sprite.position + Vector2(0, -36)
	else:
		_spell_glow.visible = false
	# Whatever changes who mans it (set_slot, a co-op client's snapshot) refreshes it.
	set_process(garrison != null)
	queue_redraw()


## Every finished tower watches like a building; manned ones watch their range.
func sight_radius() -> float:
	if devastated:
		return 0.0
	var r := super.sight_radius()
	if complete and garrison != null:
		r = maxf(r, range_tiles() + Config.TOWER_SIGHT_BONUS)
	return r


## A manned tower explores everything it watches, so nothing it sees is black.
func explore_radius() -> float:
	return sight_radius() if complete and not devastated and garrison != null else 0.0


func set_slot(i: int, unit: MilitaryUnit) -> void:
	if garrison != null and unit != garrison:
		garrison.behavior.on_leave(self, garrison)
	enchanted = 0.0
	_spell_glow.visible = false
	super.set_slot(i, unit)


## Behaviors act from here (see MilitaryBehavior): the tower's tile and range.
func act_center() -> Vector2:
	return Vector2(tile)


func act_range() -> float:
	return range_tiles()


func _exit_tree() -> void:
	if garrison:
		garrison.behavior.on_leave(self, garrison)


func _process(delta: float) -> void:
	if game.is_client:  # the host runs the unit; we only show the witch's glow
		_spell_glow.visible = is_enchanted()
		if _spell_glow.visible:
			_pulse_glow(delta)
		return
	if enchanted > 0.0:
		if garrison != null:
			var off := minf(delta, enchanted)
			game.stats.count(village, Stats.WITCH_DISABLED_S, off)
			game.stats.count(village, Stats.WITCH_DISABLED_S + "." + garrison.kind, off)
		enchanted -= delta
		_pulse_glow(delta)
		_spell_glow.visible = is_enchanted()
		return  # an enchanted unit neither shoots nor summons
	if working() and garrison != null:
		garrison.behavior.tick(self, garrison, delta)


## A witch's spell: the unit on this tower stops acting for `seconds`
## (existing summons are not affected; the unit takes no damage).
func enchant(seconds: float) -> void:
	if garrison == null:
		return
	game.stats.count(village, Stats.WITCH_BEWITCHED)
	garrison.behavior.interrupt(self, garrison)
	enchanted = maxf(enchanted, seconds)
	_spell_glow.visible = true


func is_enchanted() -> bool:
	return enchanted > 0.0 and garrison != null


func _pulse_glow(delta: float) -> void:
	_glow_t += delta
	_spell_glow.modulate.a = 0.6 + 0.3 * sin(_glow_t * 10.0)


# --- helpers for behaviors -------------------------------------------------------

## Where the stationed unit stands: on the platform.
func _unit_spot() -> Vector2:
	return Vector2(0, -Art.info(_art())["platform"] + 2.0)


func face(grid_target: Vector2) -> void:
	_unit_sprite.flip_h = Iso.to_world(grid_target).x < position.x


## Walkable tile next to the tower, outside the village walls if possible
## (where summons appear).
func outer_tile() -> Vector2i:
	var best := work_tile()
	var best_d := -1.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var t := tile + Vector2i(dx, dy)
			if t == tile or game.map.in_village(t) or not game.world.pathing.is_walkable(t):
				continue
			if not game.world.pathing.can_reach(village.center, t):
				continue  # (a pocket cut off by trees: summons would be stuck there)
			var d := Vector2(t).distance_to(Vector2(village.center))
			if d > best_d:
				best_d = d
				best = t
	return best


func muzzle_position() -> Vector2:
	return to_global(_unit_sprite.position + Vector2(0, -24))


func recoil() -> void:
	if _recoil_tween != null:
		_recoil_tween.kill()
	_recoil_tween = create_tween()
	var tw := _recoil_tween
	var base := _unit_spot()
	tw.tween_property(_unit_sprite, "position", base + Vector2(3.0 if _unit_sprite.flip_h else -3.0, 0), 0.05)
	tw.tween_property(_unit_sprite, "position", base, 0.12)
	if garrison:
		UnitFx.cast(_unit_sprite, garrison.kind)


# --- UI ---------------------------------------------------------------------------

func info() -> Dictionary:
	var d := super.info()
	var lines: Array[String] = d["lines"]
	var actions: Array[Dictionary] = d["actions"]
	if not working():
		return d
	d["title"] = "%s  ·  Level %d/%d" % [display_name(), level, max_level()]
	lines.append("Tower level %d of %d: range %.1f tiles" % [level, max_level(), range_tiles()])
	if upgrading:
		lines.append("Upgrading to level %d: %d%% (%s)" % [level + 1, int(100.0 * work_fraction()), _builder_crew_text().to_lower()])
		add_cancel_action(lines, actions, "Cancel upgrade")
	elif level < max_level() and not repairing:
		var bonus := (building_data().at_level(level + 1) as TowerLevelData).range_bonus - (building_data().at_level(level) as TowerLevelData).range_bonus
		actions.append({
			"label": "Upgrade tower (%s)" % upgrade_cost().icons(),
			"disabled": not village.economy.can_afford_cost(upgrade_cost()),
			"action": func() -> void: game.command("upgrade_tower", {"building": nid}),
		})
		lines.append("Next level: +%.1f range, {hp} %d" % [bonus, roundi(hp_at(level + 1))])
	if garrison:
		lines.append("%s, level %d%s" % [garrison.display_name(), garrison.level + 1, "  (bewitched!)" if is_enchanted() else ""])
		lines.append_array(garrison.behavior.info_lines(garrison))
		lines.append_array(garrison.food_lines())
		var g := garrison
		if not g.upgrade_options().is_empty():
			actions.append({"label": "Upgrade %s..." % g.display_name().to_lower(), "action": func() -> void: game.hud.open_upgrade(g)})
		actions.append({"label": "Withdraw", "action": func() -> void: game.command("withdraw_unit", {"unit": g.nid})})
	elif incoming:
		lines.append("%s marching here." % incoming.display_name())
		actions.append({"label": "Withdraw", "action": func() -> void: game.command("withdraw_unit", {"unit": incoming.nid})})
	else:
		lines.append("Unmanned. Drag a unit from the Army tab onto this tower.")
	add_targeting_info(lines, actions)
	return d


## With Manual targeting: its switch (a line, and a button to the next rule).
func add_targeting_info(lines: Array[String], actions: Array[Dictionary]) -> void:
	if village == null or village.targeting() != "manual":
		return
	var modes := Config.TARGETING_MANUAL
	var next: String = modes[(modes.find(targeting) + 1) % modes.size()]
	lines.append("Targets: %s" % Config.TARGETING_NAMES[targeting])
	actions.append({"label": "Target: %s" % str(Config.TARGETING_NAMES[next]).to_lower(),
		"action": func() -> void: game.command("set_targeting", {"building": nid, "mode": next})})


func _bar_y() -> float:
	return -Art.info(_art())["platform"] - 50.0
