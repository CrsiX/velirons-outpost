extends Node
## The popup stack (autoload `PopupStack`): every dialog and panel that Esc
## closes. A registered popup goes on top when it is shown; Esc closes the
## newest one open, as its Close / Cancel would (docs/ui-design.md §0).
## The base dialog (ui/common/dialog.gd) joins by itself; other panels call
## register().

## A registered popup was shown (it is now the newest).
signal opened(popup: Control)

## Instance ids of the shown popups, oldest first.
var _stack: Array[int] = []
## Instance id -> what closes it like its Close / Cancel button.
var _close: Dictionary[int, Callable] = {}


## `c` counts as a popup from now on, whenever it is in the tree: shown, it
## goes on top of the stack; close_top() calls `close` while it is the newest
## one open. Call it once per control: one that leaves the tree and comes back
## joins again by itself.
func register(c: Control, close: Callable) -> void:
	var id := c.get_instance_id()
	c.visibility_changed.connect(_on_visibility_changed.bind(id))
	c.tree_entered.connect(_join.bind(c, close))
	c.tree_exiting.connect(_forget.bind(id))
	if c.is_inside_tree():
		_join(c, close)


## The newest open popup, or null.
func top() -> Control:
	for i in range(_stack.size() - 1, -1, -1):
		var c := instance_from_id(_stack[i]) as Control
		if c and c.is_visible_in_tree():
			return c
	return null


## Closes the newest open popup; false if none is open.
func close_top() -> bool:
	var c := top()
	if c == null:
		return false
	_close[c.get_instance_id()].call()
	return true


func _join(c: Control, close: Callable) -> void:
	var id := c.get_instance_id()
	_close[id] = close
	if c.visible:
		_stack.append(id)


func _forget(id: int) -> void:
	_stack.erase(id)
	_close.erase(id)


func _on_visibility_changed(id: int) -> void:
	# out of the tree: _join looks at it when it comes back
	if not _close.has(id):
		return
	_stack.erase(id)
	var c := instance_from_id(id) as Control
	if c and c.visible:
		_stack.append(id)
		opened.emit(c)
