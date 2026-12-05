class_name CampaignPin
extends Control
## A place on the campaign map (Campaign.places()): its pin, which a tap chooses, its name and
## the numbers of its open scenarios under it, and a wax seal once all of them are completed.
## Stands on its place's point (its position); the map moves it with the view.

## The pin was tapped.
signal chosen(id: String)

## Its place (a key of Campaign.places()).
var place_id := ""

@onready var button: TextureButton = %Button
@onready var seal: TextureRect = %Seal
@onready var label: Label = %Label


func _ready() -> void:
	button.pressed.connect(func() -> void: chosen.emit(place_id))


func set_data(id: String, place: Dictionary) -> void:
	place_id = id
	name = "Pin_" + id
	button.texture_normal = Art.tex("pin_" + str(place["pin"]))
	button.tooltip_text = str(place["name"])


## Shown only where a scenario is open (`numbers`, in order), sealed when every one here is completed.
func show_progress(place_name: String, numbers: Array, sealed: bool) -> void:
	visible = not numbers.is_empty()
	seal.visible = visible and sealed
	label.text = "%s\n%s" % [place_name, " · ".join(numbers)]


## The pin's size, 1 at rest (the next place to play pulses).
func pulse(s: float) -> void:
	button.scale = Vector2.ONE * s
