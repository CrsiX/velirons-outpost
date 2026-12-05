class_name StatsScreen
extends Control
## The statistics screen (docs/statistics-design.md §6): tabs Summary (the
## counters, a column per village), Timeline (StatsTimeline: a line graph of
## the samples) and Awards. Filled from Game.stats whenever it opens or the
## numbers change; its rows: StatsSectionButton, StatsRowName, StatsValue,
## StatsVillageLabel, AwardCard (the Timeline's legend: StatsLegendEntry); the
## metric picker is MetricPicker. Opened by the HUD (bar-chart icon in the top
## bar, T, the game-over screen); it pauses single player itself while open
## (GamePause), the game grey behind it.

signal closed

const SectionScene := preload("res://ui/stats/stats_section_button.tscn")
const GridScene := preload("res://ui/stats/stats_grid.tscn")
const RowNameScene := preload("res://ui/stats/stats_row_name.tscn")
const ValueScene := preload("res://ui/stats/stats_value.tscn")
const VillageLabelScene := preload("res://ui/stats/stats_village_label.tscn")
const AwardScene := preload("res://ui/stats/award_card.tscn")

const TABS: Array[String] = ["summary", "timeline", "awards"]
## Timeline metrics: [name, series key ("army_hp" is computed), icon].
const METRICS: Array = [
	["Gold", "gold", "icon_gold"], ["Food", "food", "icon_food"], ["Material", "materials", "icon_materials"],
	["Villagers", "villagers", "icon_population"], ["Huts", "huts", "hut"], ["Army", "units", "icon_army"],
	["Army HP %", "army_hp", "icon_hp_army"], ["Buildings", "buildings", "watchtower"], ["Explored", "explored", "mode_explore"],
	["Enemies", "enemies", "icon_enemies"], ["Corpses", "corpses", "mode_gather"],
	["Hero XP", "hero_xp", "icon_xp"], ["Hero level", "hero_level", "icon_hero"], ["Hero HP", "hero_hp", "icon_hp"],
]
const SOURCE_NAMES := {
	"kills": "kills", "corpses": "corpses", "mines": "mines", "treasure": "treasure", "call": "calling waves early",
	"caravans": "caravans received", "farms": "farms", "foresters": "foresters", "trade": "trade",
	"teardown": "tear-down refunds", "salvage": "salvage finder's fees",
}
const SPENT_NAMES := {
	"buildings": "buildings", "units": "units", "upgrades": "upgrades", "villagers": "villagers",
	"trade": "trade", "caravans": "caravans sent", "repairs": "repairs",
	"upkeep_villagers": "feeding the villagers", "upkeep_army": "feeding the army",
}
const RES_ICONS := {"gold": "icon_gold", "food": "icon_food", "materials": "icon_materials"}
const RES_NAMES := {"gold": "Gold", "food": "Food", "materials": "Material"}
const FOUND_NAMES := {
	"treasure": "treasures", "ruin": "ruined watchtowers", "mine": "mines", "camp": "monster camps",
	"lair": "monster lairs", "unlock": "unlock sites",
}
const LOST_NAMES := {"enemies": "killed by enemies", "starved": "starved", "hut": "hut burned", "hall": "town hall devastated", "other": "other causes"}

static var _last_tab := "summary"
## The Timeline's metric (an index into METRICS), kept while the game runs.
static var last_metric := 0
## Folded Summary sections (by title), kept while the game runs.
static var _folded := {}

## The panel's largest size; on a smaller screen it keeps `margin` from each edge.
@export var max_size := Vector2(960, 780)
@export var margin := 12.0

var game: Game
var tab := ""
## Its tabs by key (TABS).
var tab_buttons := {}
var _pause := GamePause.new()
var _next_refresh := 0

## Greys the game behind it while it pauses it.
@onready var gray: ColorRect = %Gray
@onready var dim: ColorRect = %Dim
@onready var panel: PanelContainer = %Panel
@onready var close_button: Button = %CloseButton
## "Loading…" until a co-op client has the host's numbers.
@onready var loading: Label = %Loading
@onready var scroll: ScrollContainer = %Scroll
## The Summary tab: the village names (co-op), then per section a
## StatsSectionButton and a grid of StatsRowName and StatsValue cells.
@onready var summary: VBoxContainer = %Summary
@onready var timeline: StatsTimeline = %Timeline
## The Awards tab: an AwardCard per award.
@onready var awards_box: HFlowContainer = %Awards
@onready var picker: MetricPicker = %Picker


func _ready() -> void:
	visible = false  # (shown in the editor; closed until opened)
	Layout.bleed(dim)  # (in a game it sits in the HUD's safe area: dim the whole screen)
	Layout.bleed(gray)
	close_button.pressed.connect(close)
	tab_buttons = {"summary": %SummaryTab, "timeline": %TimelineTab, "awards": %AwardsTab}
	for key: String in tab_buttons:
		(tab_buttons[key] as Button).pressed.connect(show_tab.bind(key))
	timeline.pick_pressed.connect(func() -> void: picker.open(timeline.pick_button.get_global_rect(), last_metric))
	picker.picked.connect(select_metric)
	get_viewport().size_changed.connect(_fit)
	_fit()


## Shows the numbers of `p_game` (after add_child).
func bind(p_game: Game) -> void:
	game = p_game
	game.stats.updated.connect(func() -> void:
		if visible:
			_rebuild())


## Shows the screen on `p_tab` (empty: the tab shown last).
func open(p_tab := "") -> void:
	if not visible:
		if not game.networked and not game.game_over:
			_pause.hold(game)
		gray.visible = _pause.active
		game.events.debug("open statistics" + (" (game paused)" if _pause.active else ""))
	visible = true
	tab = p_tab if p_tab in TABS else _last_tab
	_rebuild()
	_next_refresh = Time.get_ticks_msec() + int(float(Config.STATS["client_refresh"]) * 1000.0)
	game.stats.request()
	_fit()


func close() -> void:
	if not visible:
		return
	picker.close()
	visible = false
	game.events.debug("close statistics")
	_pause.release()
	closed.emit()


func show_tab(key: String) -> void:
	tab = key
	_last_tab = key
	scroll.scroll_vertical = 0
	scroll.scroll_horizontal = 0
	_rebuild()


## While it's open and the game goes on (co-op, or after a resume), the
## numbers are fetched again now and then (a client asks the host).
func _process(_delta: float) -> void:
	if not visible or game.stats.ended or get_tree().paused:
		return
	if Time.get_ticks_msec() >= _next_refresh:
		_next_refresh = Time.get_ticks_msec() + int(float(Config.STATS["client_refresh"]) * 1000.0)
		game.stats.request()


func _rebuild() -> void:
	for k: String in tab_buttons:
		UiTheme.style_selected(tab_buttons[k], k == tab)
	var keep := Vector2i(scroll.scroll_horizontal, scroll.scroll_vertical)
	for box: Container in [summary, awards_box]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if tab == "summary" else ScrollContainer.SCROLL_MODE_DISABLED
	var can_show := game.stats.ready_to_show()
	loading.visible = not can_show
	summary.visible = can_show and tab == "summary"
	timeline.visible = can_show and tab == "timeline"
	awards_box.visible = can_show and tab == "awards"
	if not can_show:
		return
	match tab:
		"summary":
			_build_summary()
		"timeline":
			timeline.set_data(last_metric, timeline_data(last_metric), game.stats.villages)
		"awards":
			_build_awards()
	scroll.set_deferred("scroll_horizontal", keep.x)
	scroll.set_deferred("scroll_vertical", keep.y)


## Up to max_size, `margin` from the edges on small screens; centred.
func _fit() -> void:
	var vp := size if size.x > 0.0 else get_viewport_rect().size  # (in a game: the safe area)
	var s := Vector2(minf(vp.x - 2.0 * margin, max_size.x), minf(vp.y - 2.0 * margin, max_size.y))
	panel.size = s
	panel.position = ((vp - s) / 2.0).floor()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed():
		return
	if event.is_action(&"toggle_fullscreen"):
		return  # (fullscreen still works)
	if event.is_action_pressed(&"ui_cancel") and picker.visible:
		picker.close()
	elif event.is_action_pressed(&"ui_cancel") or event.is_action_pressed(&"open_stats"):
		close()
	get_viewport().set_input_as_handled()  # (modal: no Space, Tab, Enter behind it)


# --- Summary ------------------------------------------------------------------------------

## The Summary's sections: {"title", "rows": [{"name", "icon", "key" or
## "get": Callable(vid) -> float, "fmt": "n" / "time" / "wave", "rank":
## "high" / "low" / "", "sub": a sub-row (shown only where some village has it)}]}.
func summary_sections() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var mil: Array = [_row("Enemies killed", "kills", "high", "icon_enemies")]
	for k: String in Config.STATS["kill_kinds"]:
		mil.append(_sub(str(Config.ENEMIES[k].get("plural", Config.ENEMIES[k]["name"] + "s")), "kill." + k, "high"))
	mil.append(_sub("Raised dead", "kill.raised", "high"))
	mil.append(_sub("Others", "kill.other", "high"))
	for by in [["by towers", "tower"], ["by barracks units", "units"], ["by summons", "summons"], ["by the hero", "hero"], ["by fortifications", "fortifications"]]:
		mil.append(_sub(by[0], "kill_by." + by[1], "high"))
	mil.append(_row("Ghouls that got up again", "ghoul.rises", "low"))
	mil.append(_row("Ghouls laid to rest by holy light", "ghoul.laid_to_rest", "high"))
	mil.append(_row("Got into the village", "gate", "low"))
	mil.append(_row("Huts burned", "huts_burned", "low", "hut_ruin"))
	mil.append(_row("Waves survived", "waves", "high"))
	var big := _row("Biggest wave (enemies)", "biggest_wave", "high")
	big["fmt"] = "wave"
	big["wave_key"] = "biggest_wave_n"
	mil.append(big)
	var fast := _row("Fastest wave cleared", "fastest_wave", "low", "icon_fastest")
	fast["fmt"] = "time"
	fast["wave_key"] = "fastest_wave_n"
	mil.append(fast)
	mil.append(_row("Units recruited", "units_recruited", "high", "icon_army"))
	mil.append(_row("Unit levels bought", "units_upgraded", "high"))
	mil.append(_row("Units specialised", "units_specialised", "high"))
	mil.append(_row("Unit levels trained", "units_trained", "high"))
	mil.append(_row("Units downed", "units_downed", "low"))
	out.append({"title": "Military", "rows": mil})

	var eco: Array = []
	for res in ["gold", "food", "materials"]:
		eco.append(_row(RES_NAMES[res] + " earned", "earn." + res, "high", RES_ICONS[res]))
		for src: String in SOURCE_NAMES:
			eco.append(_sub("from " + SOURCE_NAMES[src], "earn.%s.%s" % [res, src], "high"))
	for res in ["gold", "food", "materials"]:
		eco.append(_row(RES_NAMES[res] + " spent", "spend." + res, "", RES_ICONS[res]))
		for what: String in SPENT_NAMES:
			eco.append(_sub("on " + SPENT_NAMES[what], "spend.%s.%s" % [res, what], ""))
	eco.append(_row("Gold stolen by thieves", "stolen", "low", "icon_gold"))
	eco.append(_row("Food eaten by rats at the gates", "rat_food_gate", "low", "icon_food"))
	eco.append(_row("Food eaten by rats on farms", "rat_food_farm", "low", "icon_food"))
	var hungry := _row("Time out of food (the army hungry)", "hungry_time", "low", "icon_food")
	hungry["fmt"] = "time"
	eco.append(hungry)
	out.append({"title": "Economy", "rows": eco})

	if game.market_enabled():
		var trade: Array = [_row("Purchases at the market", "trade.bought", "", "market")]
		trade.append(_row("Sales delivered", "trade.sold", "high"))
		trade.append(_sub("of them items and relics", "trade.items_sold", "high"))
		trade.append(_row("Guild tax paid", "trade.tax", "low", "icon_gold"))
		trade.append(_row("Salvage brought back", "trade.salvage", "high"))
		out.append({"title": "Trade", "rows": trade})

	var vil: Array = [_row("Villagers recruited", "_recruited", "high", "icon_population")]
	vil[0]["get"] = func(vid: int) -> float: return _sum_prefix(vid, "recruit.")
	for role: String in Config.CIVILIANS:
		vil.append(_sub(Config.CIVILIANS[role]["name"] + "s", "recruit." + role, "high"))
	vil.append(_row("Villagers lost", "_lost", "low"))
	vil[-1]["get"] = func(vid: int) -> float: return _sum_prefix(vid, "lost.")
	for cause: String in LOST_NAMES:
		vil.append(_sub(LOST_NAMES[cause], "lost." + cause, "low"))
	vil.append(_row("Buildings built", "built", "high", "watchtower"))
	vil.append(_row("Buildings torn down", "torn_down", ""))
	vil.append(_row("Buildings lost (huts burned)", "huts_burned", "low", "hut_ruin"))
	vil.append(_row("Huts rebuilt", "huts_rebuilt", "", "hut"))
	vil.append(_row("Damage taken by buildings", "building_damage", "low"))
	vil.append(_row("Buildings devastated", "devastated", "low", "wall_ruin"))
	vil.append(_row("Repairs done", "repairs", ""))
	vil.append(_row("Tiles explored", "explored", "high", "mode_explore"))
	vil.append(_row("Special objects found", "_found", "high"))
	vil[-1]["get"] = func(vid: int) -> float: return _sum_prefix(vid, "found.")
	for kind: String in FOUND_NAMES:
		vil.append(_sub(FOUND_NAMES[kind], "found." + kind, "high"))
	out.append({"title": "Village", "rows": vil})

	var hero: Array = [
		_row("Kills", "hero.kills", "high", "icon_enemies"),
		_row("XP earned", "hero.xp", "high", "icon_xp"),
		_row("Highest level", "hero.level", "high", "icon_hero"),
		_row("Times downed", "hero.downed", "low"),
	]
	var streak := _row("Longest time without being downed", "hero.streak", "high")
	streak["fmt"] = "time"
	hero.append(streak)
	out.append({"title": "Hero", "rows": hero})

	if game.stats.villages.size() > 1:
		var coop: Array = [_row("Caravans sent", "caravans_sent", "high", "unit_caravan")]
		for res in ["gold", "food", "materials"]:
			coop.append(_sub(RES_NAMES[res] + " sent", "caravan_sent." + res, "high"))
		for res in ["gold", "food", "materials"]:
			coop.append(_row(RES_NAMES[res] + " received (after tax)", "caravan_got." + res, "", RES_ICONS[res]))
		coop.append(_row("Units sent", "units_sent", "high", "icon_army"))
		coop.append(_row("Units received", "units_got", ""))
		var sup := _row("Hero's time in Support mode", "hero.support_time", "high", "icon_hero")
		sup["fmt"] = "time"
		coop.append(sup)
		coop.append(_row("Hero's kills in Support mode", "hero.support_kills", "high"))
		out.append({"title": "Co-op", "rows": coop})
	return out


func _row(p_name: String, key: String, rank: String, icon := "") -> Dictionary:
	return {"name": p_name, "key": key, "rank": rank, "icon": icon, "fmt": "n", "sub": false}


func _sub(p_name: String, key: String, rank: String) -> Dictionary:
	var r := _row(p_name, key, rank)
	r["sub"] = true
	return r


func _sum_prefix(vid: int, prefix: String) -> float:
	var total := 0.0
	var c: Dictionary = game.stats.villages[vid]["c"]
	for k: String in c:
		if k.begins_with(prefix):
			total += float(c[k])
	return total


## Row `r`'s number for village `vid`, and whether it has one at all.
func row_value(r: Dictionary, vid: int) -> float:
	if r.has("get"):
		return (r["get"] as Callable).call(vid)
	return game.stats.value(vid, r["key"])


func _row_has(r: Dictionary, vid: int) -> bool:
	if r.has("get"):
		return true
	if r["fmt"] == "time" or r["fmt"] == "wave":
		return game.stats.has_value(vid, r["key"])
	return true


func _build_summary() -> void:
	var n := game.stats.villages.size()
	if n > 1:
		var head: GridContainer = GridScene.instantiate()
		head.columns = n + 1
		summary.add_child(head)
		var corner: StatsVillageLabel = VillageLabelScene.instantiate()
		head.add_child(corner)
		corner.set_data("", Color.TRANSPARENT)
		for vid in n:
			var l: StatsVillageLabel = VillageLabelScene.instantiate()
			head.add_child(l)
			l.set_data(str(game.stats.villages[vid]["name"]), game.stats.villages[vid]["color"])
	for sec in summary_sections():
		var title: String = sec["title"]
		var folded := bool(_folded.get(title, false))
		var b: StatsSectionButton = SectionScene.instantiate()
		summary.add_child(b)
		b.set_data(title, folded)
		b.pressed.connect(func() -> void:
			_folded[title] = not bool(_folded.get(title, false))
			_rebuild())
		if folded:
			continue
		var grid: GridContainer = GridScene.instantiate()
		grid.columns = n + 1
		summary.add_child(grid)
		for r: Dictionary in sec["rows"]:
			var vals: Array[float] = []
			var any := false
			for vid in n:
				vals.append(row_value(r, vid))
				if vals[vid] != 0.0 and _row_has(r, vid):
					any = true
			if r["sub"] and not any:
				continue  # (sub-rows only where something happened)
			var row_name: StatsRowName = RowNameScene.instantiate()
			grid.add_child(row_name)
			row_name.set_data(r)
			var best := _best(r, vals) if n > 1 else -1
			for vid in n:
				var cell: StatsValue = ValueScene.instantiate()
				grid.add_child(cell)
				cell.set_data(_format(r, vid, vals[vid]), r["sub"], vid == best)


## Co-op: the village with the best value in the row (-1: no rank, a tie, or nothing yet).
func _best(r: Dictionary, vals: Array[float]) -> int:
	if r["rank"] == "":
		return -1
	var best := -1
	var tie := false
	for vid in vals.size():
		if not _row_has(r, vid):
			continue
		if best < 0:
			best = vid
			continue
		var better: bool = vals[vid] > vals[best] if r["rank"] == "high" else vals[vid] < vals[best]
		if better:
			best = vid
			tie = false
		elif vals[vid] == vals[best]:
			tie = true
	if best < 0 or tie:
		return -1
	if r["rank"] == "high" and vals[best] <= 0.0:
		return -1
	return best


func _format(r: Dictionary, vid: int, v: float) -> String:
	if not _row_has(r, vid):
		return "–"
	match r["fmt"]:
		"time":
			var s := format_time(v)
			if r.has("wave_key"):
				s += "  (wave %d)" % int(game.stats.value(vid, r["wave_key"]))
			return s
		"wave":
			return "%d  (wave %d)" % [int(v), int(game.stats.value(vid, r["wave_key"]))]
	return format_number(v)


static func format_number(v: float) -> String:
	if absf(v - roundf(v)) < 0.05 or absf(v) >= 100.0:
		return str(int(roundf(v)))
	return "%.1f" % v


## "1:05", "1:02:03".
static func format_time(seconds: float) -> String:
	var s := int(seconds)
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return "%d:%02d" % [s / 60, s % 60]


# --- Timeline -----------------------------------------------------------------------------

## The Timeline shows metric `i` (StatsTimeline; the picker closes).
func select_metric(i: int) -> void:
	last_metric = i
	picker.close()
	_rebuild()


## What the graph shows for metric `i`: {"name", "times", "marks", "lines": [{"name", "color", "values"}]}.
func timeline_data(i: int) -> Dictionary:
	var key: String = METRICS[i][1]
	var lines: Array = []
	for vid in game.stats.villages.size():
		var vals := PackedFloat32Array()
		if key == "army_hp":
			var hp := game.stats.series(vid, "units_hp")
			var mx := game.stats.series(vid, "units_max_hp")
			for k in hp.size():
				vals.append(hp[k] / mx[k] * 100.0 if mx[k] > 0.0 else 0.0)
		else:
			vals = game.stats.series(vid, key)
		lines.append({"name": game.stats.villages[vid]["name"], "color": game.stats.villages[vid]["color"], "values": vals})
	return {"name": METRICS[i][0], "times": game.stats.times, "marks": game.stats.wave_marks, "lines": lines}


# --- Awards -------------------------------------------------------------------------------

## The award cards: {"title", "art", "text", "detail"} (one per award that has a winner).
func awards() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var st := game.stats
	var coop := st.villages.size() > 1
	# Deadliest tower.
	var best: Array = []
	var best_v := -1
	for vid in st.villages.size():
		for nid in st.villages[vid]["towers"]:
			var row: Array = st.villages[vid]["towers"][nid]
			if best.is_empty() or int(row[1]) > int(best[1]):
				best = row
				best_v = vid
	if not best.is_empty():
		var detail := "Level %d tower" % int(best[2])
		if str(best[3]) != "":
			detail += ", %s" % best[3]
		# (its banner in its village's colour with several villages, as Village.banner_tint)
		out.append({"title": "Deadliest tower", "art": "watchtower" if int(best[2]) <= 1 else "watchtower_%d" % mini(int(best[2]), 3),
			"tint": st.villages[best_v]["color"] if st.villages.size() > 1 else Color.TRANSPARENT,
			"text": "%s%s: %d kills" % [str(best[0]).capitalize(), _of(best_v, coop), int(best[1])], "detail": detail})
	var g := _top(st, "gatherers")
	if not g.is_empty():
		out.append({"title": "Busiest gatherer", "art": "unit_gatherer",
			"text": "%s%s" % [str(g[0]).capitalize(), _of(g[2], coop)], "detail": "%d corpses brought home" % int(g[1])})
	var e := _top(st, "explorers")
	if not e.is_empty():
		out.append({"title": "Best explorer", "art": "unit_explorer",
			"text": "%s%s" % [str(e[0]).capitalize(), _of(e[2], coop)], "detail": "%d tiles uncovered" % int(e[1])})
	var hw_best := 0
	var hw_wave := 0
	var hw_v := -1
	for vid in st.villages.size():
		var hw: Dictionary = st.villages[vid]["hero_waves"]
		for w in hw:
			if int(hw[w]) > hw_best:
				hw_best = int(hw[w])
				hw_wave = int(w)
				hw_v = vid
	if hw_best > 0:
		out.append({"title": "Hero's finest wave", "art": Hero.art_name(st.villages[hw_v]["color"], st.villages.size()),
			"text": "Wave %d%s" % [hw_wave, _of(hw_v, coop)], "detail": "%d kills by the hero" % hw_best})
	var cc_v := -1
	var cc: Array = []
	var burned := 0.0
	for vid in st.villages.size():
		burned += st.value(vid, "huts_burned")
		var c := st.closest_call(vid)
		if not c.is_empty() and (cc.is_empty() or c[0] < cc[0]):
			cc = c
			cc_v = vid
	if cc_v >= 0:
		var left: int = cc[0]
		out.append({"title": "Closest call", "art": "hut_ruin",
			"text": "%d intact hut%s left%s" % [left, "" if left == 1 else "s", _of(cc_v, coop)],
			"detail": "in wave %d" % cc[1]})
	elif burned == 0.0:  # (huts burned only in a wave the village fell in: no card)
		out.append({"title": "Closest call", "art": "hut", "text": "Not a single hut burned", "detail": ""})
	if coop:
		var nb_v := -1
		var nb := 0.0
		for vid in st.villages.size():
			var sent := _sum_prefix(vid, "caravan_sent.") + st.value(vid, "units_sent") * float(Config.STATS["unit_sent_value"])
			if sent > nb:
				nb = sent
				nb_v = vid
		if nb_v >= 0:
			out.append({"title": "Best neighbour", "art": "unit_caravan", "text": str(st.villages[nb_v]["name"]),
				"detail": "%d resources and %d units sent" % [int(_sum_prefix(nb_v, "caravan_sent.")), int(st.value(nb_v, "units_sent"))]})
	return out


## The best entry of award table `table` over every village: [name, amount, village id] (empty: none).
func _top(st: Stats, table: String) -> Array:
	var out: Array = []
	for vid in st.villages.size():
		var t: Dictionary = st.villages[vid][table]
		for who in t:
			if out.is_empty() or float(t[who]) > float(out[1]):
				out = [who, t[who], vid]
	return out


func _of(vid: int, coop: bool) -> String:
	return " (%s)" % game.stats.villages[vid]["name"] if coop and vid >= 0 else ""


func _build_awards() -> void:
	for a in awards():
		var card: AwardCard = AwardScene.instantiate()
		awards_box.add_child(card)
		card.set_data(a)
