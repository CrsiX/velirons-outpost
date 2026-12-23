class_name UpgradeDialog
extends Dialog
## The upgrade dialog of a military unit (docs/ui-design.md §7, docs/military-design.md §7):
## one card (UpgradeCard) per upgrade option (MilitaryUnit.upgrade_options), the
## level-up first, then the specialisations, and the ones not reached yet
## (locked_branches) greyed out under a lock. Side by side in landscape, stacked
## in portrait; a scrollbar only when they don't fit. After an upgrade it shows
## the unit as it is now and stays open while something more can be bought at once.

## The player asked for the library on `tab` ("?" on a card).
signal library_requested(tab: String)
## A picked upgrade was refused: `error` says why.
signal failed(error: String)
## A picked upgrade went through (the rest of the HUD may want to show it).
signal upgraded

const CardScene := preload("res://ui/dialogs/upgrade_card.tscn")
## How often (game seconds) it looks at the unit while open.
const TICK := 0.25

## A portrait card's width at most.
@export var portrait_width := 520.0

var game: Game
## The unit it is open for (null: closed).
var unit: MilitaryUnit
## One per upgrade option, in order.
var cards: Array[UpgradeCard] = []

var _shown := ""  # what the cards were built from (_state)
## An upgrade was picked and waits for its answer: the buttons are off.
var _picked := false
var _tick := 0.0
var _economy: Economy
var _refresh_queued := false

@onready var scroll: ScrollContainer = %Scroll
## The cards' box: a row in landscape, a column in portrait.
@onready var list: OrientationBox = %List


func _ready() -> void:
	super()
	# (thick enough to grab with a finger; the bars are the scroll container's
	# own, so the scene can't name their variation)
	scroll.get_h_scroll_bar().theme_type_variation = &"FingerHScrollBar"
	scroll.get_v_scroll_bar().theme_type_variation = &"FingerVScrollBar"
	Layout.changed.connect(_on_layout_changed)


func bind(p_game: Game) -> void:
	game = p_game


func open(u: MilitaryUnit) -> void:
	unit = u
	_picked = false
	_watch(u.village.economy)
	visible = true
	_rebuild()


func close() -> void:
	unit = null
	_shown = ""
	_watch(null)
	super()


## Follows the unit and the resources: rebuilt when the unit changed (a level,
## a kind, downed or back, its training), the buttons when only the gold did.
## After a picked upgrade went through, it closes if nothing more can be bought.
func refresh() -> void:
	if not visible:
		return
	if not is_instance_valid(unit) or unit.village != game.player_village or (unit.upgrade_options().is_empty() and unit.locked_branches().is_empty()):
		close()
		return
	if _state() != _shown:
		var picked := _picked
		_picked = false
		_rebuild()
		if picked and not _anything_buyable():
			close()
		return
	_refresh_buttons()


func _process(delta: float) -> void:
	if not visible:
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		refresh()  # (a unit back on its feet, a co-op client's news of an upgrade)


## The facts on the card for option `opt` of a unit of `from_kind` at
## `from_level` (0-based): a level-up as the change, a specialisation as its
## level 1. {"stats": its numbers, "food": what it eats ("" if nothing to
## say), "desc": its short description}, all with icon tokens. `factor`: the
## game's upkeep_factor.
static func facts(from_kind: StringName, from_level: int, opt: Dictionary, factor := 1.0) -> Dictionary:
	var k: StringName = opt["to"]
	var lv: int = opt["level"]
	var change := k == from_kind
	var md := MilitaryData.find(k)
	var stats: Array[String] = []
	var was := from_level
	if md.has_stat(MilitaryData.Stat.AURA):  # (its damage is only a counter-strike)
		_fact(stats, change, "buffs allies %s {dmg}" if change else "buffs allies +%s {dmg}", 100.0 * md.stat_at(MilitaryData.Stat.AURA, lv), 100.0 * md.stat_at(MilitaryData.Stat.AURA, was), "%")
	elif md.has_stat(MilitaryData.Stat.DAMAGE):
		_fact(stats, change, "%s {dmg}/hit", md.stat_at(MilitaryData.Stat.DAMAGE, lv), md.stat_at(MilitaryData.Stat.DAMAGE, was))
		_fact(stats, change, "%s {dmg}/s", _per_s(md, MilitaryData.Stat.DAMAGE, lv), _per_s(md, MilitaryData.Stat.DAMAGE, was))
	if md.has_stat(MilitaryData.Stat.RAY_TOP):
		_fact(stats, change, "ray from %s {dmg}/s", md.stat_at(MilitaryData.Stat.RAY_START, lv), md.stat_at(MilitaryData.Stat.RAY_START, was))
		_fact(stats, change, "ray up to %s {dmg}/s", md.stat_at(MilitaryData.Stat.RAY_TOP, lv), md.stat_at(MilitaryData.Stat.RAY_TOP, was))
	if md.has_stat(MilitaryData.Stat.HEAL):
		_fact(stats, change, "heals allies +%s {hp}/s", _per_s(md, MilitaryData.Stat.HEAL, lv), _per_s(md, MilitaryData.Stat.HEAL, was))
	_fact(stats, change, "%s {hp}", md.stat_at(MilitaryData.Stat.HP, lv), md.stat_at(MilitaryData.Stat.HP, was))
	if md.has_stat(MilitaryData.Stat.MAX_SUMMONS):
		_fact(stats, change, "%s summons" if change else "up to %s summons", roundf(md.stat_at(MilitaryData.Stat.MAX_SUMMONS, lv)), roundf(md.stat_at(MilitaryData.Stat.MAX_SUMMONS, was)))
	if md.has_stat(MilitaryData.Stat.CRY):
		_fact(stats, change, "war cry %s", 100.0 * md.stat_at(MilitaryData.Stat.CRY, lv), 100.0 * md.stat_at(MilitaryData.Stat.CRY, was), "%")
	if md.has_stat(MilitaryData.Stat.RAGE):
		_fact(stats, change, "rage %s" if change else "rage up to %s", _rage(md, lv), _rage(md, was), "x")
	var food: Array[String] = []
	if factor > 0.0:
		_fact(food, change, "%s {food}/min", md.upkeep_at(lv) * factor * 60.0, md.upkeep_at(was) * factor * 60.0)
	var desc: Array[String] = []
	if not change:
		desc.assign(md.short_description)
	return {"stats": stats, "food": food[0] if not food.is_empty() else "", "desc": desc}


## The facts one per line (a landscape card's).
static func fact_lines(f: Dictionary) -> Array[String]:
	var out: Array[String] = []
	out.assign(f["stats"])
	if f["food"] != "":
		out.append(f["food"])
	out.append_array(f["desc"])
	return out


## One fact: `now`, or (`change`) its difference to `before`, signed; a change
## that rounds to nothing is left out.
static func _fact(out: Array[String], change: bool, fmt: String, now: float, before: float, suffix := "") -> void:
	var x := now - before if change else now
	var t := _num(absf(x))
	if change:
		if t == "0":
			return
		t = ("+" if x >= 0.0 else "-") + t
	out.append(fmt % (t + suffix))


## Stat `s` (damage or heal) of `md` per second at `level`.
static func _per_s(md: MilitaryData, s: MilitaryData.Stat, level: int) -> float:
	return md.stat_at(s, level) / md.stat_at(MilitaryData.Stat.COOLDOWN, level)


## How much faster rage makes it at most (a berserker).
static func _rage(md: MilitaryData, level: int) -> float:
	return 1.0 / maxf(1.0 - md.stat_at(MilitaryData.Stat.RAGE, level), 0.05)


## The buy button's words: a level-up "+1 {lvl}  -120 {gold}", a specialisation
## "-100 {gold}", one not reached yet "After level 3".
static func price_text(opt: Dictionary, level_up: bool) -> String:
	if opt.get("locked", false):
		return "After level %d" % Config.BRANCH_MIN_LEVEL
	var parts: PackedStringArray = []
	var cost: Cost = opt["cost"]
	for i in Economy.RESOURCES.size():
		if cost.amount(i as Economy.Res) != 0:
			parts.append("-%d {%s}" % [cost.amount(i as Economy.Res), Economy.RESOURCES[i]])
	return ("+1 {lvl}  " if level_up else "") + "  ".join(parts)


## The title: the unit as it is now ("Archer 5"), and why it can't be upgraded now.
static func title_text(u: MilitaryUnit) -> String:
	var t := "%s %d" % [u.display_name(), u.level + 1]
	if u.is_downed():
		return "Downed: " + t
	return t if u.is_available() else "Unavailable: " + t


# --- building ------------------------------------------------------------------------------

func _rebuild() -> void:
	_shown = _state()
	var keep := Vector2(scroll.scroll_horizontal, scroll.scroll_vertical)
	title.text = title_text(unit)
	for c in cards:
		list.remove_child(c)
		c.queue_free()
	cards.clear()
	var portrait := Layout.portrait
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if portrait else ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if portrait else ScrollContainer.SCROLL_MODE_DISABLED
	var opts := unit.upgrade_options()
	for b in unit.locked_branches():
		opts.append({"to": b, "level": 0, "cost": Cost.new(), "locked": true})
	var factor := MilitaryUnit.upkeep_factor(game)
	for i in opts.size():
		var card: UpgradeCard = CardScene.instantiate()
		list.add_child(card)
		card.set_data(unit, opts[i], factor, i == 0, _card_width())
		card.picked.connect(_pick)
		card.help_requested.connect(library_requested.emit.bind("units"))
		cards.append(card)
	_refresh_buttons()
	_fit()
	_fit.call_deferred()  # (again once the wrapped texts are laid out)
	scroll.set_deferred("scroll_horizontal", int(keep.x))
	scroll.set_deferred("scroll_vertical", int(keep.y))


## A portrait card's width.
func _card_width() -> float:
	return minf(portrait_width, room().x - 40.0)


func _on_layout_changed(_portrait: bool) -> void:
	if visible:
		_rebuild()


## The dialog at its content's size, with a scrollbar where that is more than
## the screen has room for; centred.
func _fit() -> void:
	if not visible or cards.is_empty():
		return
	var space := room()
	list.custom_minimum_size.x = _card_width() if Layout.portrait else 0.0
	_same_size()
	var content := list.get_combined_minimum_size()
	scroll.custom_minimum_size = content
	var over := get_combined_minimum_size() - space
	if Layout.portrait:
		if over.y > 0.0:
			scroll.custom_minimum_size.y = maxf(content.y - over.y, 120.0)
			scroll.custom_minimum_size.x = content.x + scroll.get_v_scroll_bar().get_combined_minimum_size().x + 4.0
	elif over.x > 0.0:
		scroll.custom_minimum_size.x = maxf(content.x - over.x, cards[0].card_width)
		scroll.custom_minimum_size.y = content.y + scroll.get_h_scroll_bar().get_combined_minimum_size().y + 4.0
	super()


## Every card as big as the biggest one: the longest name or facts set the
## width (landscape) or the height (portrait) for all, the rest is room.
func _same_size() -> void:
	var biggest := Vector2.ZERO
	for c in cards:
		c.content.custom_minimum_size = Vector2(0.0 if Layout.portrait else c.card_width, 0.0)
		biggest = biggest.max(c.content.get_combined_minimum_size())
	for c in cards:
		c.content.custom_minimum_size = biggest


# --- state ---------------------------------------------------------------------------------

## What the cards show, besides the gold.
func _state() -> String:
	if not is_instance_valid(unit):
		return ""
	var kinds: Array = unit.upgrade_options().map(func(o: Dictionary) -> String: return String(o["to"]))
	return "|".join([unit.kind, str(unit.level), str(unit.state), str(snappedf(unit.trained_share(), 0.01)), str(unit.locked_branches()), str(kinds), str(Layout.portrait)])


## Follows the resources of `economy` (null: none) while open.
func _watch(economy: Economy) -> void:
	if _economy and _economy.changed.is_connected(_on_economy_changed):
		_economy.changed.disconnect(_on_economy_changed)
	_economy = economy
	if _economy:
		_economy.changed.connect(_on_economy_changed)


func _on_economy_changed() -> void:
	if not _refresh_queued:
		_refresh_queued = true
		_refresh_once.call_deferred()


func _refresh_once() -> void:
	_refresh_queued = false
	refresh()


func _refresh_buttons() -> void:
	var ok_unit := unit.is_available() and not _picked
	for c in cards:
		c.set_state(ok_unit, unit.village.economy.can_afford_cost(c.cost))


func _anything_buyable() -> bool:
	if not unit.is_available():
		return false
	for c in cards:
		if not c.locked and unit.village.economy.can_afford_cost(c.cost):
			return true
	return false


func _pick(to: StringName) -> void:
	if not is_instance_valid(unit) or _picked:
		return
	_picked = true
	_refresh_buttons()
	var nid := unit.nid
	game.command("upgrade_unit", {"unit": nid, "to": String(to)}, _on_pick_answered.bind(nid))


## A number for a card: whole from 10 on, else with one decimal ("4.5", "12").
static func _num(x: float) -> String:
	if absf(x) >= 10.0:
		return str(roundi(x))
	var s := "%.1f" % x
	return s.trim_suffix(".0")


## The answer to an upgrade picked for the unit with id `nid` (the unit has
## changed by then, on a co-op client too): a refusal is told; a success
## shows the unit as it is now, or closes if nothing more can be bought.
## Either way the buttons work again.
func _on_pick_answered(r: Dictionary, nid: int) -> void:
	if not r["ok"]:
		failed.emit(str(r["error"]))
	else:
		upgraded.emit()
	if not visible or not is_instance_valid(unit) or unit.nid != nid:
		return
	refresh()
	_picked = false
	if visible and is_instance_valid(unit):
		_refresh_buttons()
