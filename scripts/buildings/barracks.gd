class_name Barracks
extends BenchPost
## 2x2 yard with a hut, benches, a table with food and drink and a straw
## puppet full of arrows (docs/military-design.md §5): the bench post the
## player builds. Units stationed here sit on the benches (one per level:
## BarracksLevelData), whose turn-out range grows with the level too. Upgrades
## (building material and a builder's time) add a bench and range.

## Where the benches' sitters are drawn (per bench, local coordinates).
const BENCH_SPOTS: Array[Vector2] = [Vector2(-0.35, 0.45), Vector2(0.45, 0.35), Vector2(0.1, -0.25)]

var _site_sprite: Sprite2D


func _build_visuals() -> void:
	sprite = Art.sprite("barracks")
	sprite.show_behind_parent = true
	add_child(sprite)
	for i in BENCH_SPOTS.size():
		var s := Sprite2D.new()
		s.show_behind_parent = true
		s.position = Iso.to_world(BENCH_SPOTS[i]) + Vector2(0, -4)
		s.visible = false
		add_child(s)
		_bench_sprites.append(s)
		var at := i
		UnitFx.add_hunger_mark(s, game, func() -> MilitaryUnit: return slots[at] if at < slots.size() else null)
	_site_sprite = Art.sprite("site")
	_site_sprite.show_behind_parent = true
	_site_sprite.scale *= 1.4
	add_child(_site_sprite)


func capacity() -> int:
	return _level_data(level).slots


func max_level() -> int:
	return building_data().level_count()


## Level `lv`'s benches and range.
func _level_data(lv: int) -> BarracksLevelData:
	return building_data().at_level(lv) as BarracksLevelData


func activation_range() -> float:
	return _level_data(level).turn_out_range


## The yard's middle.
func act_center() -> Vector2:
	return Vector2(tile) + Vector2(0.5, 0.5)


func refresh() -> void:
	fit_slots()
	Art.apply(sprite, _art(), banner_tint())
	sprite.visible = complete
	_site_sprite.visible = not complete
	_refresh_benches(complete and not devastated)
	queue_redraw()


func _art() -> String:
	return "barracks" if level == 1 else "barracks_%d" % level


# --- upgrades (like towers: building material and a builder's time) --------------------

func is_upgradable() -> bool:
	return true


func can_upgrade() -> bool:
	return free_for_work() and level < max_level()


## Its price plus the upgrades paid for (tear-down refund).
func materials_spent() -> int:
	var n := super.materials_spent()
	for i in range(1, level):
		n += building_data().at_level(i + 1).cost.materials
	return n


func upgrade_cost() -> Cost:
	return building_data().at_level(level + 1).cost if level < max_level() else Cost.new()


func start_upgrade() -> void:
	upgrading = true
	upgrade_progress = 0.0
	upgrade_time = building_data().at_level(level + 1).work_time
	queue_redraw()


func pending_upgrade_cost() -> Cost:
	return upgrade_cost() if upgrading else Cost.new()


func finish_upgrade() -> void:
	super.finish_upgrade()
	gain_level()
	refresh()


# --- panel --------------------------------------------------------------------------------

func info() -> Dictionary:
	var d := super.info()
	var lines: Array[String] = d["lines"]
	var actions: Array[Dictionary] = d["actions"]
	if not working():
		return d
	d["title"] = "%s  ·  Level %d/%d" % [display_name(), level, max_level()]
	lines.append("%d bench%s; turns out for enemies within %.1f tiles." % [capacity(), "" if capacity() == 1 else "es", activation_range()])
	for i in capacity():
		var u: MilitaryUnit = slots[i]
		var inc: MilitaryUnit = incoming_slots[i]
		if u:
			lines.append("Bench %d: %s, level %d: {hp} %d/%d, %s" % [
				i + 1, u.display_name(), u.level + 1, ceili(u.hp), ceili(u.max_hp()), u.state_text(),
			])
			if u.is_available() and not u.upgrade_options().is_empty():
				actions.append({
					"label": "Upgrade %s (bench %d)..." % [u.display_name().to_lower(), i + 1],
					"action": func() -> void: game.hud.open_upgrade(u),
				})
			if u.is_available() and not u.fixed():
				actions.append({
					"label": "Withdraw %s (bench %d)" % [u.display_name().to_lower(), i + 1],
					"action": func() -> void: game.command("withdraw_unit", {"unit": u.nid}),
				})
		elif inc:
			lines.append("Bench %d: %s marching here." % [i + 1, inc.display_name()])
		else:
			lines.append("Bench %d: free. Drag a unit from the Army tab here." % (i + 1))
	if upgrading:
		lines.append("Upgrading to level %d: %d%% (%s)" % [level + 1, int(100.0 * work_fraction()), _builder_crew_text().to_lower()])
		add_cancel_action(lines, actions, "Cancel upgrade")
	elif level < max_level() and not repairing:
		var nxt := _level_data(level + 1)
		lines.append("Next level: %d benches, range %.1f, {hp} %d." % [nxt.slots, nxt.turn_out_range, roundi(hp_at(level + 1))])
		actions.append({
			"label": "Upgrade barracks (%s)" % upgrade_cost().icons(),
			"disabled": not village.economy.can_afford_cost(upgrade_cost()),
			"action": func() -> void: game.command("upgrade_tower", {"building": nid}),
		})
	return d


func _bar_y() -> float:
	return -86.0
