class_name CampaignPin
extends Control
## A place on the campaign map (Campaign.places()): its pin, which a tap chooses, its name and
## the numbers of its open scenarios under it, and a wax seal once all of them are completed.
## Stands on its place's point (its position); the map moves it with the view.

## The pin was tapped.
signal chosen(id: String)

## How far a pulse grows and shrinks the pin (a share of its size).
const PULSE_SWING := 0.1
## Seconds from one pulse to the next.
const PULSE_TIME := TAU / 4.0

## Its place (a key of Campaign.places()).
var place_id := ""

var _pulse: Tween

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


## Lets the pin pulse (the next place to play), or puts it at rest at its plain size.
func set_pulsing(on: bool) -> void:
	if _pulse:
		_pulse.kill()
	button.scale = Vector2.ONE
	if on:
		# Real time: the title's backdrop may run slower.
		_pulse = create_tween().set_ignore_time_scale(true).set_loops()
		_pulse.tween_method(_swing, 0.0, TAU, PULSE_TIME)


## The pin's size at `phase` (0..TAU) of a pulse.
func _swing(phase: float) -> void:
	button.scale = Vector2.ONE * (1.0 + PULSE_SWING * sin(phase))
