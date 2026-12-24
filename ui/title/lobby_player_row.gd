class_name LobbyPlayerRow
extends HBoxContainer
## A player in the lobby (docs/multiplayer-design.md §3): their colour, their
## village's name in it, which village of the map file or the saved game
## they play (the host picks it), and whether they are ready.

var _id := 0
var _slot := -1

@onready var chip: ColorRect = %Chip
@onready var name_label: Label = %NameLabel
@onready var village_button: Button = %VillageButton
@onready var state_label: Label = %StateLabel


func _ready() -> void:
	village_button.pressed.connect(func() -> void: Net.set_slot(_id, (_slot + 1) % Net.slot_count()))


## Shows player `id` (`p`: their entry in Net.players).
func set_data(id: int, p: Dictionary) -> void:
	_id = id
	var col := Config.VILLAGE_COLORS[int(p["color"])]
	chip.color = col
	name_label.text = "%s%s" % [p["name"], "  (you)" if id == Net.my_id() else ""]
	name_label.add_theme_color_override("font_color", col)
	village_button.visible = Net.slot_count() > 0
	if village_button.visible:
		_slot = int(p.get("slot", -1))
		village_button.text = "Village %d" % (_slot + 1) if _slot >= 0 else "No village"
		# (a client hears a new save just before the new slots: a slot past its villages is a plain number)
		if _slot >= 0 and _slot < Net.resume_villages():
			var sv: Dictionary = Net.resume["villages"][_slot]
			village_button.text = str(sv["name"])
			village_button.add_theme_color_override("font_color", Color(str(sv["color"])))
			village_button.add_theme_color_override("font_disabled_color", Color(str(sv["color"])))
			village_button.tooltip_text = "The saved village this player plays (under the player's name, in this colour). The host picks."
		village_button.disabled = not Net.is_host()
	var ok: bool = id == 1 or p["ready"]
	state_label.text = "host" if id == 1 else ("ready" if p["ready"] else "not ready")
	state_label.add_theme_color_override("font_color", UiTheme.GOOD if ok else UiTheme.MUTED)
