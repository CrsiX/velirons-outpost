class_name DockEntry
extends PanelContainer
## One entry of a dock page (BuildPage, VillagePage, ArmyPage): an icon, a
## title, a description and an action button (Place..., Recruit..., with icon
## costs). The page sets it up and says what the button does.

## The action button was pressed.
signal pressed
## The action button went down (a Build entry may then be dragged onto the map).
signal button_down

@onready var icon: TextureRect = %Icon
@onready var title_label: Label = %Title
@onready var desc_label: Label = %Desc
@onready var button: RichButton = %Action


func _ready() -> void:
	button.pressed.connect(func() -> void: pressed.emit())
	button.button_down.connect(func() -> void: button_down.emit())


## `art`: the icon's art name, when its banner cloth wears the player's
## colour `tint` (Art.tint_rect).
func set_data(tex: Texture2D, title: String, desc: String, action: String, art := "", tint := Color(0, 0, 0, 0)) -> void:
	icon.texture = tex
	if art != "":
		Art.tint_rect(icon, art, tint)
	title_label.text = title
	desc_label.text = desc
	button.rich_text = action
