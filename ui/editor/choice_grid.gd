class_name ChoiceGrid
extends GridContainer
## A grid of choices (the map editor's tool options, the inspector's fields, New
## and Play): one button each, the current one framed; `picked` gets the
## value of the one pressed.

signal picked(value: Variant)

const ButtonScene := preload("res://ui/editor/choice_button.tscn")

var buttons: Array[ChoiceButton] = []


## Shows `items` ([value, words] pairs) in `p_columns` columns; `current` is framed.
func set_items(items: Array, current: Variant, p_columns: int) -> void:
	columns = maxi(p_columns, 1)
	for b in buttons:
		remove_child(b)
		b.queue_free()
	buttons.clear()
	for it: Array in items:
		var b: ChoiceButton = ButtonScene.instantiate()
		add_child(b)
		b.set_data(it[0], str(it[1]), same(it[0], current))
		b.pressed.connect(func() -> void: picked.emit(b.value))
		buttons.append(b)


## Whether `a` and `b` are the same value (numbers of either type compare as numbers).
static func same(a: Variant, b: Variant) -> bool:
	var num := [TYPE_INT, TYPE_FLOAT]
	if typeof(a) in num and typeof(b) in num:
		return float(a) == float(b)
	return typeof(a) == typeof(b) and a == b
