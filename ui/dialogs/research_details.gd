class_name ResearchDetails
extends VBoxContainer
## The research dialog's details of one advancement (docs/advancements-design.md
## §8.3): its badge, name, category and tier, what it does and its conditions
## (ResearchCondition rows), then at the bottom the reason it can't start, the
## progress bar of the research under way and its one button (Research,
## Cancel, Researched, Locked). The dialog also fills a hidden one to measure
## the room every advancement's details need (`live` false).

## The button was pressed on `id` (Research or Cancel: the dialog decides).
signal action_pressed(id: String)

const ConditionScene := preload("res://ui/dialogs/research_condition.tscn")
## The longest refusal Research.error gives for the price: room kept for it.
const LONGEST_PRICE := "Not enough gold and food and building material"

## The advancement shown ("": none).
var id := ""
## The button works (the dialog's own details), else only measured.
var live := true

var _cancel_label := ""

@onready var badge: TextureRect = %Badge
@onready var name_label: Label = %Name
@onready var sub_label: Label = %Sub
@onready var desc_label: Label = %Desc
@onready var conditions: VBoxContainer = %Conditions
@onready var note_label: Label = %Note
@onready var reason_label: Label = %Reason
@onready var progress: ProgressBar = %Progress
@onready var action_button: RichButton = %Action


func _ready() -> void:
	action_button.pressed.connect(func() -> void:
		if live:
			action_pressed.emit(id))


## A label wrapping at `w`, its size set now so its height is right before
## any layout (the dialog measures with it). (Setting the size caches the
## minimum size at the old width: dropped again once the width is right.)
static func wrap_label(l: Label, w: float) -> void:
	l.custom_minimum_size.x = w
	l.size.x = w
	l.update_minimum_size()


## Shows advancement `p_id` of `r`'s village at width `w`. Not `live`: for
## measuring, with the longest reason it could show.
func set_data(r: Research, p_id: String, w: float, p_live: bool) -> void:
	id = p_id
	live = p_live
	var a: Dictionary = Config.ADVANCEMENTS[id]
	badge.texture = Art.tex(Config.advancement_icon(id))
	name_label.text = str(a["name"])
	wrap_label(name_label, w - badge.custom_minimum_size.x - (badge.get_parent() as BoxContainer).get_theme_constant("separation"))
	sub_label.text = "%s, tier %d" % [Config.ADVANCEMENT_CATEGORIES[a["category"]], int(a["tier"])]
	desc_label.text = str(a["desc"])
	wrap_label(desc_label, w)
	for c in conditions.get_children():
		if c is ResearchCondition:
			conditions.remove_child(c)
			c.queue_free()
	for c in r.conditions(id):
		var row: ResearchCondition = ConditionScene.instantiate()
		conditions.add_child(row)
		conditions.move_child(row, note_label.get_index())
		row.set_data(str(c[0]), c[1], w)
	note_label.visible = a.has("excludes")
	if a.has("excludes"):
		note_label.text = "A final choice: researching it locks %s for good." % Config.ADVANCEMENTS[str(a["excludes"])]["name"]
		wrap_label(note_label, w)
	var why := r.error(id) if live and r.current != id and not r.has(id) and not r.locked.has(id) else ""
	reason_label.text = why if live else _longest_reason(r)
	reason_label.visible = not live or why != ""
	wrap_label(reason_label, w)
	progress.visible = live and r.current == id
	action_button.theme_type_variation = &""
	action_button.disabled = false
	_cancel_label = ""
	if not live:
		action_button.rich_text = "Research"
	elif r.current == id:
		update_bar(r)
	elif r.has(id):
		action_button.rich_text = "Researched"
		action_button.disabled = true
	elif r.locked.has(id):
		action_button.rich_text = "Locked by %s" % Config.ADVANCEMENTS[str(a["excludes"])]["name"]
		action_button.disabled = true
	else:
		action_button.rich_text = "Research  (%s, %d s)" % [Config.cost_icons(a["cost"]), int(a["time"])]
		action_button.disabled = why != ""
		if a.has("excludes") and why == "":
			action_button.theme_type_variation = &"PrimaryButton"


## The research under way: its progress, time left and what Cancel gives back.
func update_bar(r: Research) -> void:
	if r.current == "" or r.current != id or not progress.visible:
		return
	progress.value = r.progress / float(Config.ADVANCEMENTS[r.current]["time"])
	progress.tooltip_text = "%d s left" % ceili(r.time_left())
	var back := r.cancel_refund()
	var label := "Cancel  (+%s)" % Config.cost_icons(back) if not back.is_empty() else "Cancel"
	if label != _cancel_label:
		_cancel_label = label
		action_button.rich_text = label


## The longest reason this advancement could be refused with (Research.error):
## what the details keep room for above the button, whatever it says now.
## (The progress bar of the research under way is shorter.)
func _longest_reason(r: Research) -> String:
	var out := LONGEST_PRICE
	var cands: Array[String] = ["The Town Hall is devastated"]
	for c in r.conditions(id):
		cands.append("Needs: %s" % c[0])
	for other in r.offered():
		cands.append("Already researching %s" % Config.ADVANCEMENTS[other]["name"])
	for t in cands:
		if t.length() > out.length():
			out = t
	return out
