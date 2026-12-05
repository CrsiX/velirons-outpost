class_name AwardCard
extends PanelContainer
## An award on the statistics' Awards tab (StatsScreen.awards): its picture,
## title, who won it and how. Nothing in it takes the mouse.

## The award's title.
var award_title := ""

@onready var picture: TextureRect = %Picture
@onready var title_label: Label = %AwardTitle
@onready var text_label: Label = %Text
@onready var detail_label: Label = %Detail


## Shows award `a` ({"title", "art", "text", "detail", "tint" (optional: the
## picture's banner cloth)}).
func set_data(a: Dictionary) -> void:
	award_title = str(a["title"])
	title_label.text = award_title
	var art := str(a["art"])
	picture.texture = null
	if HeroLook.is_body(art):
		HeroLook.dress_rect(picture, art)  # (put together from her pieces)
	elif art != "" and ResourceLoader.exists("res://art/%s.svg" % art):
		picture.texture = Art.tex(art)
	Art.tint_rect(picture, art, a.get("tint", Color.TRANSPARENT))
	text_label.text = str(a["text"])
	detail_label.text = str(a["detail"])
	detail_label.visible = detail_label.text != ""
