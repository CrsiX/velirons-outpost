class_name BenchPost
extends MilitaryPost
## A post whose units sit on benches (glossary: Bench post): the barracks
## (and the druids' grove, a barracks) and the town hall's bench. When an
## enemy comes within its turn-out range (`activation_range`, from
## `act_center`), everyone on the benches turns out and fights (Soldier
## sortie), and walks back once no enemy is left; they also go after rats on
## a larder near it. Units heal on the benches; a downed one revives on its
## bench and shows a clock until it is back (golden while a High Priest's aura
## speeds it up, Combat.revive_rate). Each kind makes its bench sprites in
## `_build_visuals` (one per bench, in `_bench_sprites`) and says its range.

## One sprite per bench, where its sitter is drawn (made by the subclass).
var _bench_sprites: Array[Sprite2D] = []
var _scan := 0.0
## A sitter's HP bar was drawn (redrawn until it is gone).
var _bars_shown := false


## Enemies near? Everyone who's sitting on a bench (and not downed) goes out.
func _process(delta: float) -> void:
	if _hurt_on_bench() or _bars_shown:
		# their HP bars while they heal, the clocks of the downed
		queue_redraw()
	if game.is_client or not working():
		return
	_scan -= delta
	if _scan > 0.0:
		return
	_scan = 0.3
	if units().is_empty():
		return
	var farm: Larder = null
	if not enemy_near():
		farm = _farm_with_rats()
		if farm == null:
			return
	for u in units():
		if u.state == MilitaryUnit.State.STATIONED and not u.out:
			village.army.sortie(u, farm)


## The bars, an HP bar over every hurt sitter (as over a soldier out) until it
## has healed, and a clock over every downed one until it is back.
func _draw() -> void:
	super._draw()
	_bars_shown = false
	for i in mini(_bench_sprites.size(), slots.size()):
		var u: MilitaryUnit = slots[i]
		var spr := _bench_sprites[i]
		if u == null or not spr.visible or u.hp >= u.max_hp():
			continue
		_bars_shown = true
		if u.is_downed():
			_draw_revive_clock(u, spr.position + Vector2(0.0, -46.0))
			continue
		var r := Rect2(spr.position + Vector2(-13.0, -50.0), Vector2(26.0, 4.0))
		draw_rect(r.grow(1.5), Color("15110d"))
		draw_rect(r, Color("3a2a10"))
		draw_rect(Rect2(r.position, Vector2(26.0 * clampf(u.hp / u.max_hp(), 0.0, 1.0), 4.0)), Color("e0c050"))


## Units that serve on benches (MilitaryUnit.fits).
func post_kind() -> StringName:
	return &"barracks"


func where_text() -> String:
	return "in barracks"


## Enemies this close (tiles from act_center) make everyone turn out.
func activation_range() -> float:
	return 0.0


## Where its units turn out from (grid): its tile.
func act_center() -> Vector2:
	return Vector2(tile)


## With a unit on its benches it explores its turn-out area (it watches only
## as a building; the units watch for themselves when they turn out).
func explore_radius() -> float:
	return activation_range() if working() and not units().is_empty() else 0.0


func explore_center() -> Vector2:
	return act_center()


## Tiles from grid point `p` to the nearest point of its ground (0 inside).
func yard_distance(p: Vector2) -> float:
	var lo := Vector2(tile) - Vector2(0.5, 0.5)
	var hi := lo + Vector2(size, size)
	return p.distance_to(Vector2(clampf(p.x, lo.x, hi.x), clampf(p.y, lo.y, hi.y)))


## Where `unit`'s bench is (grid position: where its sitter is drawn), or
## Vector2.INF if it has none here.
func bench_point(unit: MilitaryUnit) -> Vector2:
	var i := slots.find(unit)
	if i < 0 or i >= _bench_sprites.size():
		return Vector2.INF
	return Iso.to_grid(position + _bench_sprites[i].position)


## An enemy the bench can fight within the activation range? (Soldiers
## guarding a farm drop it for this.)
func enemy_near() -> bool:
	var here := units()
	if here.is_empty():
		return false
	var c := act_center()
	var r := activation_range()
	var no_flyers := not here.any(func(u: MilitaryUnit) -> bool: return u.hits_flyers())
	var only_melee := here.all(func(u: MilitaryUnit) -> bool: return u.role() == MilitaryData.Role.MELEE)
	for node in get_tree().get_nodes_in_group(Groups.ENEMIES):
		var e := node as Enemy
		# The cheapest test, and the one most enemies fail, comes first.
		if e.grid_pos.distance_to(c) > r:
			continue
		if not e.targetable() or (e.flies() and no_flyers):
			continue  # (only melee on the benches, no halberdier: they can't go for flyers)
		if not here.any(func(u: MilitaryUnit) -> bool: return u.can_face(e)):
			continue  # (a ghost: nothing on the benches can hurt it)
		# Out in deep water, or a siren in the water: blades can't reach it.
		if not only_melee or e.melee_ok(c):
			return true
	return false


# --- picking units on the benches ---------------------------------------------------------

func unit_at(local: Vector2) -> MilitaryUnit:
	for i in _bench_sprites.size():
		var s := _bench_sprites[i]
		if s.visible and i < slots.size() and slots[i] != null and slots[i].state == MilitaryUnit.State.STATIONED and sprite_rect(s).has_point(local):
			return slots[i]
	return null


func unit_pick_rect() -> Rect2:
	return Rect2()  # (several benches: see unit_at)


func unit_rect(unit: MilitaryUnit) -> Rect2:
	for i in mini(_bench_sprites.size(), slots.size()):
		if unit != null and slots[i] == unit and unit.state == MilitaryUnit.State.STATIONED and _bench_sprites[i].visible:
			return sprite_rect(_bench_sprites[i])
	return Rect2()


func set_unit_ghosted(on: bool, unit: MilitaryUnit = null) -> void:
	for i in _bench_sprites.size():
		if unit == null or (i < slots.size() and slots[i] == unit):
			_bench_sprites[i].modulate.a = 0.35 if on else 1.0


## Shows each bench's sitter while `shown` (and it is not out), dimmed while downed.
func _refresh_benches(shown: bool) -> void:
	for i in _bench_sprites.size():
		var u: MilitaryUnit = slots[i] if i < slots.size() else null
		var s := _bench_sprites[i]
		s.visible = shown and u != null and not u.out
		if s.visible:
			UnitFx.show_unit(s, u.kind)
			s.modulate = Color(1, 1, 1, 0.35) if u.is_downed() else Color.WHITE


## One of our larders (farm, stall, market) with rats on it, within
## BARRACKS_FARM_RANGE_FACTOR x range.
func _farm_with_rats() -> Larder:
	var c := act_center()
	var r := activation_range() * Config.BARRACKS_FARM_RANGE_FACTOR
	for b in game.world.buildings:
		if b is Larder and b.village == village and b.has_rats() and Vector2(b.tile).distance_to(c) <= r:
			return b
	return null


## A unit on a bench (shown) with less than full HP, or downed.
func _hurt_on_bench() -> bool:
	for i in mini(_bench_sprites.size(), slots.size()):
		var u: MilitaryUnit = slots[i]
		if u != null and _bench_sprites[i].visible and u.hp < u.max_hp():
			return true
	return false


## A downed sitter's clock: the share of its revive time gone fills clockwise
## from the top; golden (with a rim) while a High Priest's aura speeds it up.
func _draw_revive_clock(u: MilitaryUnit, at: Vector2) -> void:
	var total := u.village.army.revive_time(u)
	var done := clampf(1.0 - u.revive_left / total, 0.0, 1.0) if total > 0.0 else 1.0
	var blessed := Combat.revive_rate(game, self, u) > 1.0
	var r := 7.0
	draw_circle(at, r + 1.5, Color("15110d"))
	draw_circle(at, r, Color("3a3530"))
	if done > 0.0:
		var pts := PackedVector2Array([at])
		var steps := maxi(2, ceili(24.0 * done))
		for k in steps + 1:
			var ang := -PI / 2.0 + TAU * done * k / steps
			pts.append(at + Vector2(cos(ang), sin(ang)) * r)
		draw_colored_polygon(pts, Color("f0d060") if blessed else Color("c8c0b0"))
	if blessed:
		draw_arc(at, r + 1.0, 0.0, TAU, 24, Color("fff2c0"), 1.2, true)
