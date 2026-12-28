class_name ResearchDialog
extends Dialog
## The town hall's research dialog (docs/advancements-design.md §8.3): a tab per
## advancement category (AdvancementData.Category, ResearchTab) beside the
## X, the category's tree (ResearchTree), and the selected advancement's
## details (ResearchDetails) with its one button (Research, or Cancel under the
## progress bar of the research under way). The details are below the tree in
## portrait and beside it in landscape. Keys: arrows move between nodes, Tab /
## Shift+Tab switch tabs, Enter presses the button (Esc closes it, the popup
## stack's). It follows its village's research and resources itself.

## A command was refused (the Hud shows a toast).
signal failed(error: String)
## A research was started or called off (the rest of the HUD may show new prices).
signal acted

const TabScene := preload("res://ui/dialogs/research_tab.tscn")
const DetailsScene := preload("res://ui/dialogs/research_details.tscn")

## The details' width beside the tree (landscape), and the dialog's width in
## portrait at most.
@export var details_width := 300.0
@export var portrait_width := 560.0
## Tabs show their names while all fit in this much room each, else emblems only.
@export var tab_names_min := 128.0

## The category shown, and the advancement selected in it ("": none).
var tab := AdvancementData.Category.ARMS
var selected := &""
## The tab last open in this game (not saved); -1 before the first time.
var last_tab := -1
## Category -> its ResearchTab.
var tabs: Dictionary[AdvancementData.Category, ResearchTab] = {}

var _game: Game
var _village: Village
var _confirm: ConfirmDialog
var _shown := ""  # what the tree and details were built from (_state)
## Seconds until it next looks at what the research shows while open (a hall
## devastated, a deed done: nothing signals those).
var _tick := 0.0

@onready var tabs_box: HBoxContainer = %Tabs
## The selected tab's name, under the bar while the tabs show emblems only.
@onready var tab_name: Label = %TabName
## The tree beside the details (landscape) or over them (portrait).
@onready var columns: OrientationBox = %Columns
@onready var tree_scroll: ScrollContainer = %TreeScroll
@onready var tree: ResearchTree = %Tree
@onready var details: ResearchDetails = %Details


func _ready() -> void:
	super()
	tree_scroll.get_h_scroll_bar().theme_type_variation = &"FingerHScrollBar"  # (finger-sized)
	for c in tabs_box.get_children():
		tabs_box.remove_child(c)
		c.free()  # (the scene's sample)
	for cat: AdvancementData.Category in Config.ADVANCEMENT_CATEGORIES:
		var b: ResearchTab = TabScene.instantiate()
		tabs_box.add_child(b)
		b.set_data(cat)
		b.pressed.connect(show_tab.bind(cat))
		tabs[cat] = b
	tree.node_pressed.connect(select)
	details.action_pressed.connect(_on_action)
	Layout.changed.connect(func(_p: bool) -> void: refit())


func bind(game: Game, confirm: ConfirmDialog) -> void:
	_game = game
	_confirm = confirm


## Shows `v`'s research (the local player's village).
func bind_village(v: Village) -> void:
	if _village:
		_village.research.changed.disconnect(refresh)
		_village.economy.changed.disconnect(refresh)
	_village = v
	v.research.changed.connect(refresh)
	v.economy.changed.connect(refresh)
	close()


func research() -> Research:
	return _village.research


## Opens on the research under way (its tab), else on the tab last open in
## this game, else Arms.
func open() -> void:
	var r := research()
	var cat: AdvancementData.Category = last_tab as AdvancementData.Category if last_tab >= 0 else AdvancementData.Category.ARMS
	if r.current != &"":
		cat = AdvancementData.find(r.current).category
	if _pick_tab(cat):
		open_dialog()


func close() -> void:
	_shown = ""
	super()


## Shows category `cat` (the first one with anything offered, if it has
## nothing), selecting the research under way, else its first that can be
## researched, else its first.
func show_tab(cat: AdvancementData.Category) -> void:
	if _pick_tab(cat):
		_shown = ""
		refresh()


## The categories with anything offered in this game, in their order.
func shown_tabs() -> Array[AdvancementData.Category]:
	var out: Array[AdvancementData.Category] = []
	for cat: AdvancementData.Category in Config.ADVANCEMENT_CATEGORIES:
		if not research().offered_in(cat).is_empty():
			out.append(cat)
	return out


func select(id: StringName) -> void:
	selected = id
	refresh()


## Follows the research and the resources: rebuilt when anything shown changed.
func refresh() -> void:
	if not visible or _village == null:
		return
	var state := _state()
	if state == _shown:
		return
	_shown = state
	_rebuild()


## Built for the screen again (the screen or the UI size changed).
func refit() -> void:
	if visible:
		_shown = ""
		refresh()


## Presses the details' button (Enter), as a click would.
func press_button() -> void:
	if not details.action_button.disabled:
		details.action_button.pressed.emit()


## The arrows (ResearchTree.step_from) from the one selected.
func step(dir: Vector2) -> void:
	var id := tree.step_from(selected, dir)
	if id != &"":
		select(id)


## Tab and Shift+Tab: the next or the previous category shown, round.
func next_tab(by: int) -> void:
	var shown := shown_tabs()
	var i := shown.find(tab)
	show_tab(shown[posmod(i + by, shown.size())])


func _process(delta: float) -> void:
	if not visible:
		return
	details.update_bar(research())
	_tick -= delta
	if _tick <= 0.0:
		_tick = Config.UI_REFRESH
		refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event.is_pressed():
		return
	if PopupStack.top() != self:
		swallow_arrows(event)  # (a question or F1 over it: they still don't pan the map)
		return
	if event.is_action_pressed(&"ui_left", true):
		step(Vector2.LEFT)
	elif event.is_action_pressed(&"ui_right", true):
		step(Vector2.RIGHT)
	elif event.is_action_pressed(&"ui_up", true):
		step(Vector2.UP)
	elif event.is_action_pressed(&"ui_down", true):
		step(Vector2.DOWN)
	elif event.is_action(&"next_tab"):  # (Shift+Tab too: an action matches with Shift held)
		if not event.is_echo():
			next_tab(-1 if event.is_action(&"previous_tab") else 1)
	elif event.is_action(&"confirm"):
		if not event.is_echo():
			press_button()
	else:
		return
	get_viewport().set_input_as_handled()


## Sets `tab` and `selected` for category `cat`; false with nothing offered.
func _pick_tab(cat: AdvancementData.Category) -> bool:
	var shown := shown_tabs()
	if shown.is_empty():
		return false
	if not shown.has(cat):
		cat = shown[0]
	tab = cat
	last_tab = cat
	var r := research()
	var ids := r.offered_in(cat)
	selected = ids[0]
	if ids.has(r.current):
		selected = r.current
	else:
		for id in ids:
			if r.error(id) == "":
				selected = id
				break
	return true


## (Not the resources themselves: what they change shows in the errors, so a
## trickle of gold doesn't rebuild the buttons under a finger. The Cancel
## button's refund follows in ResearchDetails.update_bar.)
func _state() -> String:
	var r := research()
	var parts: Array[String] = [str(tab), selected, r.current, str(r.done), str(r.locked), str(Layout.portrait), str(get_parent_area_size())]
	for id in r.offered():
		parts.append(r.error(id))
	return "|".join(parts)


func _rebuild() -> void:
	var portrait := Layout.portrait
	var r := research()
	var shown := shown_tabs()
	var space := room()
	# The tabs: names while they fit, else emblems with the selected one's name below.
	var width := minf(portrait_width, space.x) if portrait else space.x
	var close_w := close_button.get_combined_minimum_size().x + (tabs_box.get_parent() as Control).get_theme_constant("separation")
	var names := width - close_w >= shown.size() * tab_names_min
	for cat: AdvancementData.Category in tabs:
		var b := tabs[cat]
		b.visible = shown.has(cat)
		b.show_state(names, cat == tab)
	tab_name.text = Config.ADVANCEMENT_CATEGORIES[tab]
	tab_name.visible = not names
	# The tree's size: the widest tab's, so switching tabs keeps the dialog still.
	var slots := 1.0
	for cat in shown:
		slots = maxf(slots, float(ResearchTree.layout(r.offered_in(cat), tree.gap())["width"]))
	var between := columns.get_theme_constant("separation")
	var tree_room := (width if portrait else space.x - details_width - between) - 2.0 * tree.pad
	tree.fit(tree_room, slots)
	tree.build(r, r.offered_in(tab), slots, selected)
	var tree_size := tree.custom_minimum_size
	var view_w := minf(tree_size.x, maxf(tree_room + 2.0 * tree.pad, tree.slot + 2.0 * tree.pad))
	var scrolls := view_w < tree_size.x - 0.5
	tree_scroll.custom_minimum_size = Vector2(view_w, tree_size.y + (tree_scroll.get_h_scroll_bar().get_combined_minimum_size().y + 4.0 if scrolls else 0.0))
	tree_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if scrolls else ScrollContainer.SCROLL_MODE_DISABLED
	tree_scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if portrait else Control.SIZE_FILL
	var details_w := width - 8.0 if portrait else details_width
	details.set_data(r, selected, details_w, true)
	var details_h := _details_height(details_w)
	details.custom_minimum_size = Vector2(details_w, details_h if portrait else maxf(details_h, tree_size.y))
	_fit()
	_fit.call_deferred()  # (again once the wrapped texts are laid out)


## The details' height: the most any advancement offered needs (every tab),
## so the dialog keeps its size while you click through them.
func _details_height(w: float) -> float:
	var most := 0.0
	for id in research().offered():
		var box: ResearchDetails = DetailsScene.instantiate()
		box.visible = false
		tree.add_child(box)  # (in the tree for its fonts; hidden, and the tree lays nothing out)
		box.set_data(research(), id, w, false)
		most = maxf(most, box.get_combined_minimum_size().y)
		tree.remove_child(box)
		box.free()
	return most


func _on_action(id: StringName) -> void:
	if research().current == id:
		_command("cancel_research")
	else:
		_start(id)


## Starts a research; an exclusive one asks first, saying what it locks for good.
func _start(id: StringName) -> void:
	var a := AdvancementData.find(id)
	if a.excludes == &"":
		_command("research", {"id": String(id)})
		return
	var other := AdvancementData.find(a.excludes).display_name
	var question := (
			"Researching %s locks %s for the rest of this game. This can't be undone. Research it?"
			% [a.display_name, other]
	)
	var yes_text := "Research %s  (%s)" % [a.display_name, a.cost.icons()]
	var request := ConfirmRequest.new("A final choice", question, yes_text, func() -> void:
		var asked := _confirm.request
		_command("research", {"id": String(id)}, func(ok: bool) -> void: _confirm.answered(asked, ok)))
	request.can_confirm = func() -> bool: return research().error(id) == ""
	_confirm.ask(request)


## Runs a command; when it is answered (a co-op client waits for the host),
## a refusal is told, the dialog refreshes and `answered` (optional) gets
## whether it went through.
func _command(type: String, args: Dictionary = {}, answered := Callable()) -> void:
	_game.command(type, args, func(res: Dictionary) -> void:
		if answered.is_valid():
			answered.call(res["ok"])
		if not res["ok"]:
			failed.emit(str(res["error"]))
			return
		_shown = ""
		refresh()
		acted.emit())
