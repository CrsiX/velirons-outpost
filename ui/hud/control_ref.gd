class_name ControlRef
extends RefCounted
## A control of the HUD that a tutorial step or a scenario card points at:
## which kind of control, and which one of that kind. Hud.control_for finds it.

## BUILDING, RECRUIT and VILLAGER are the dock's entries for the building, unit
## or civilian role `id`, DOCK_TAB the tab `tab`, DOCK_BUTTON what opens and
## folds the dock, RESERVE its cards of waiting units, CALL Call now, HERO the
## top bar's hero button, HERO_MODE the hero panel's button for `mode`,
## HERO_LEVEL that panel's level-up button.
enum Kind {
	BUILDING,
	RECRUIT,
	VILLAGER,
	DOCK_TAB,
	DOCK_BUTTON,
	RESERVE,
	CALL,
	HERO,
	HERO_MODE,
	HERO_LEVEL,
}

var kind: Kind
var id := &""
var tab := Dock.Tab.BUILD
var mode := Hero.Mode.PROTECT


static func dock_tab(p_tab: Dock.Tab) -> ControlRef:
	var ref := ControlRef.new(Kind.DOCK_TAB)
	ref.tab = p_tab
	return ref


static func hero_mode(p_mode: Hero.Mode) -> ControlRef:
	var ref := ControlRef.new(Kind.HERO_MODE)
	ref.mode = p_mode
	return ref


## The way to something on the dock's page `p_tab`, for a step's "hud" list:
## `target` once it shows, else the page's tab, else the folded dock's button.
static func in_dock(p_tab: Dock.Tab, target: ControlRef = null) -> Array[ControlRef]:
	var refs: Array[ControlRef] = [dock_tab(p_tab), ControlRef.new(Kind.DOCK_BUTTON)]
	if target:
		refs.push_front(target)
	return refs


## The way to the hero panel's button for `p_mode`: it, else the hero button.
static func in_hero_panel(p_mode: Hero.Mode) -> Array[ControlRef]:
	return [hero_mode(p_mode), ControlRef.new(Kind.HERO)]


func _init(p_kind: Kind, p_id := &"") -> void:
	kind = p_kind
	id = p_id
