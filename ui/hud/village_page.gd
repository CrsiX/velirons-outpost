class_name VillagePage
extends DockPage
## The dock's Village tab: an entry per villager role that can be recruited
## (Config.CIVILIAN_ORDER; the priest and the princess come with their
## scenarios), its count in the title and what it is doing in the text; in
## co-op also *Send resources...* (help for another village).

## *Send resources...* was pressed (the Hud opens the send dialog).
signal send_requested

## Role -> its entry.
var entries := {}
## Co-op: *Send resources* (hidden with one village).
var send_entry: DockEntry

@onready var grid: GridContainer = %Grid


func set_columns(n: int) -> void:
	grid.columns = n


func _build() -> void:
	for role: String in Config.CIVILIAN_ORDER:
		var spec: Dictionary = Config.CIVILIANS[role]
		if not spec.get("recruit", true):
			continue
		var e := _entry(grid)
		e.set_data(Art.tex("unit_" + role), spec["name"], spec["desc"], "Recruit  (%s)" % Config.cost_icons(spec["cost"]))
		e.pressed.connect(_recruit.bind(role))
		entries[role] = e
	send_entry = _entry(grid)
	send_entry.set_data(Art.tex("unit_caravan"), "Send resources", "Gold, food or material by caravan to another village, minus a tax that grows with the number of players.", "Send resources...")
	send_entry.pressed.connect(func() -> void: send_requested.emit())
	send_entry.visible = game.villages.size() > 1


func _refresh() -> void:
	var pop := village.population
	for role: String in entries:
		var e: DockEntry = entries[role]
		var desc: String = Config.CIVILIANS[role]["desc"]
		e.title_label.text = "%s  ×%d" % [Config.CIVILIANS[role]["name"], pop.count(role)]
		e.button.disabled = pop.recruit_error(role) != ""
		e.visible = game.available(role)
		match role:
			"farmer":
				e.desc_label.text = "%s\nWithout a farm: %d" % [desc, pop.free_farmers().size()]
			"forester":
				e.desc_label.text = "%s\nWithout a camp: %d" % [desc, pop.free_foresters().size()]
			"miner":
				var idle := pop.free_workers("miner").size()
				e.desc_label.text = "%s\nIdle: %d, working: %d" % [desc, idle, pop.count("miner") - idle]
			"gatherer":
				e.desc_label.text = "%s\nCorpses lying around: %d" % [desc, game.corpses.count()]


func _recruit(role: String) -> void:
	var r := game.command("recruit_villager", {"role": role})
	if not r["ok"]:
		failed.emit(str(r["error"]))
