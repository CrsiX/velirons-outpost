class_name StaticPiece
extends Building
## A village wall, and the base of the gate (Gate). They hold enemies back until devastated
## (docs/siege-design.md) and level up for more HP (their level_table in data/buildings/).

var flip := false


func _build_visuals() -> void:
	sprite = Art.sprite(_look())
	sprite.flip_h = flip
	sprite.show_behind_parent = true
	add_child(sprite)


func _look() -> String:
	if devastated:
		return material_art("%s_ruin" % kind)
	return material_art(String(kind) if level == 1 else "%s_%d" % [kind, level])


func has_ruin_art() -> bool:
	return true


func refresh() -> void:
	if sprite:
		sprite.flip_h = flip
		Art.apply(sprite, _look(), banner_tint())
	queue_redraw()


## Its top level: Config.PIECE_BASE_MAX_LEVEL, higher with the Fortifications advancements.
func max_level() -> int:
	return mini(building_data().level_count(), village.max_piece_level() if village else Config.PIECE_BASE_MAX_LEVEL)


func is_upgradable() -> bool:
	return true


func can_upgrade() -> bool:
	return village != null and free_for_work() and level < max_level()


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


## Its price plus the upgrades paid for: what repairs count.
func materials_spent() -> int:
	var n := super.materials_spent()
	for i in range(1, level):
		n += material().scaled_cost(building_data().at_level(i + 1).cost).materials
	return n


func info() -> Dictionary:
	var lines: Array[String] = []
	var actions: Array[Dictionary] = []
	var title := "%s  ·  Level %d/%d" % [display_name(), level, max_level()]
	if devastated:
		title = "Devastated %s" % noun()
		lines.append("Broken: enemies walk straight through.")
	else:
		lines.append(_hold_line())
	if upgrading:
		lines.append("Upgrading to level %d: %d%% (%s)" % [level + 1, int(100.0 * work_fraction()), _builder_crew_text().to_lower()])
		add_cancel_action(lines, actions, "Cancel upgrade")
	elif level < max_level() and village != null and not devastated and not repairing:
		lines.append("Next level: {hp} %d" % roundi(hp_at(level + 1)))
		actions.append({
			"label": "Upgrade %s (%s)" % [noun(), upgrade_cost().icons()],
			"disabled": not can_upgrade() or not village.economy.can_afford_cost(upgrade_cost()),
			"action": func() -> void: game.command("upgrade_tower", {"building": nid}),
		})
	return {"title": title, "lines": lines, "actions": actions}


## Its info line while it stands.
func _hold_line() -> String:
	return "Holds enemies back; they break it where it's weakest."
