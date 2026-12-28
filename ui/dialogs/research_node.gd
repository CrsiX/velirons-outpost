class_name ResearchNode
extends Button
## One advancement in the research dialog's tree (ResearchTree): its badge
## (grey while not yet within reach or locked for good), a tick once
## researched, a lock once locked, the gold frame while selected.

## How far the advancement is: NOT_YET (a condition isn't met), READY (can be
## researched, or only lacks the price), CURRENT (under way), RESEARCHED,
## LOCKED (for good).
enum State { NOT_YET, READY, CURRENT, RESEARCHED, LOCKED }

const CHECK := preload("res://art/icon_check.svg")
const LOCK := preload("res://art/icon_lock.svg")
const GREY := preload("res://ui/dialogs/research_grey.gdshader")

## The badge's inset from the button's edge, and the mark's share of the badge.
@export var icon_inset := 5.0
@export var mark_share := 0.42
## The room around the badge (the selection frame).
@export var frame := 10.0

var id := &""

static var _grey: ShaderMaterial

@onready var icon_rect: TextureRect = %Icon
@onready var mark: TextureRect = %Mark


## Shows advancement `p_id` at badge size `side`; `state` is ResearchTree.node_state's.
func set_data(p_id: StringName, state: State, selected: bool, side: float) -> void:
	id = p_id
	name = "Adv_" + String(id)
	tooltip_text = AdvancementData.find(id).display_name
	custom_minimum_size = Vector2(side + frame, side + frame)
	size = custom_minimum_size
	theme_type_variation = &"ResearchNodeSelected" if selected else &"ResearchNode"
	icon_rect.texture = Art.tex(Config.advancement_icon(id))
	icon_rect.offset_left = icon_inset
	icon_rect.offset_top = icon_inset
	icon_rect.offset_right = -icon_inset
	icon_rect.offset_bottom = -icon_inset
	if state == State.NOT_YET or state == State.LOCKED:
		if _grey == null:
			_grey = ShaderMaterial.new()
			_grey.shader = GREY
		icon_rect.material = _grey
	else:
		icon_rect.material = null
	mark.visible = state == State.RESEARCHED or state == State.LOCKED
	mark.texture = CHECK if state == State.RESEARCHED else LOCK
	var m_side := roundf(side * mark_share)
	mark.offset_left = -m_side
	mark.offset_top = -m_side
