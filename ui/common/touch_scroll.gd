class_name TouchScroll
extends RefCounted
## Lets a finger scroll a ScrollContainer from anywhere on its entries (the
## dock, the map editor's side panels), not only from the gaps between them.


## Lets drags on `n` and everything below it reach the scroll around it: boxes
## let the touch through, buttons (and anything with a tooltip) pass it on,
## sliders and text fields keep theirs. A box does the same for what is added
## to it later, deferred so that an entry's tooltip and children are set by then.
## `n` is a Variant because a deferred call may get a freed node.
static func pass_drags(n: Variant) -> void:
	if not is_instance_valid(n) or not n is Control:
		return
	var c := n as Control
	# These need the drag themselves.
	var keeps_drag := c is Range or c is LineEdit or c is TextEdit or c is ScrollContainer
	if not keeps_drag:
		var passes := c is BaseButton or c.tooltip_text != ""
		c.mouse_filter = Control.MOUSE_FILTER_PASS if passes else Control.MOUSE_FILTER_IGNORE
	if c is Container and not c.child_entered_tree.is_connected(pass_drags):
		c.child_entered_tree.connect(pass_drags, CONNECT_DEFERRED)
	for k in c.get_children():
		pass_drags(k)
