class_name VillagePage
extends DockPage
## The dock's Village tab: an entry per villager role that can be recruited
## (CivilianData.order; the priest and the princess come with their
## scenarios), its count in the title and what it is doing in the text; in
## co-op also *Send resources...* (help for another village).

## *Send resources...* was pressed (the Hud opens the send dialog).
signal send_requested

## Role -> its entry.
var entries: Dictionary[StringName, DockEntry] = {}
## Co-op: *Send resources* (hidden with one village).
var send_entry: DockEntry

@onready var grid: GridContainer = %Grid


func set_columns(n: int) -> void:
	grid.columns = n


func _build() -> void:
	for role in CivilianData.ids():
		var spec := CivilianData.find(role)
		if not spec.recruitable:
			continue
		var e := _entry(grid)
		e.set_data(Art.tex("unit_" + String(role)), spec.display_name, spec.description, "Recruit  (%s)" % spec.cost.icons())
		e.pressed.connect(_recruit.bind(role))
		entries[role] = e
	send_entry = _entry(grid)
	send_entry.set_data(Art.tex("unit_caravan"), "Send resources", "Gold, food or material by caravan to another village, minus a tax that grows with the number of players.", "Send resources...")
	send_entry.pressed.connect(func() -> void: send_requested.emit())
	send_entry.visible = game.villages.size() > 1


func _refresh() -> void:
	var pop := village.population
	for role: StringName in entries:
		var e := entries[role]
		var spec := CivilianData.find(role)
		var desc := spec.description
		e.title_label.text = "%s  ×%d" % [spec.display_name, pop.count(role)]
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


func _recruit(role: StringName) -> void:
	var r := game.command("recruit_villager", {"role": String(role)})
	if not r["ok"]:
		failed.emit(str(r["error"]))
