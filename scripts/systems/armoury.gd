class_name Armoury
extends Node
## The town hall's armoury (docs/items-design.md §4): one village's equipment
## items that the hero isn't wearing (item ids, data/items/, duplicates allowed),
## at most Config.ARMOURY_CAP together with the village's village-wide and map-wide
## relics (Village.relics, kept here too). Taken-off items go here; nothing is
## lost by swapping. A devastated town hall closes it: no swaps until it is
## repaired; the relics keep working.

signal changed

var village: Village
var items: Array[StringName] = []
## Slots kept for items bought from other players that are still on the road
## (docs/market-design.md §8.1): they count as taken until the item arrives.
var reserved := 0
## The order items and relics arrived in (newest: highest), for the market
## dialog's "newest first": id -> number. Not saved: after a load the lists'
## order stands in (both only ever grow at the end).
var _arrived := {}
var _seen := {}  # id -> copies held when last looked
var _seq := 0


func _ready() -> void:
	changed.connect(note_arrivals)


## Gives what came in since the last look (more copies than then) the next
## number. On every change; a co-op client's lists are set without one, so the
## market dialog looks too.
func note_arrivals() -> void:
	var now := {}
	for id in items:
		now[id] = int(now.get(id, 0)) + 1
	if village:
		for id in village.relics:
			now[id] = int(now.get(id, 0)) + 1
	for id: StringName in now:
		if int(now[id]) > int(_seen.get(id, 0)):
			_seq += 1
			_arrived[id] = _seq
	_seen = now


## When item or relic `id` last arrived (higher: newer; 0: never seen).
func arrival(id: StringName) -> int:
	return int(_arrived.get(id, 0))


func cap() -> int:
	return Config.ARMOURY_CAP


## Items and relics it holds, and the slots reserved for items on the way.
func count() -> int:
	return items.size() + (village.relics.size() if village else 0) + reserved


## A reserved slot is no longer needed (the item arrived or the order was lost).
func release() -> void:
	reserved = maxi(reserved - 1, 0)
	changed.emit()


func full() -> bool:
	return count() >= cap()


func has(id: StringName) -> bool:
	return items.has(id)


## Swaps need it open: its town hall stands and isn't devastated.
func is_open() -> bool:
	var h := village.town_hall() if village else null
	return is_instance_valid(h) and not h.devastated


## Puts `id` in (false when full, or not an item it can hold: never a
## default or a campaign item, ItemData.ordinary).
func add(id: StringName) -> bool:
	if full() or not ItemData.ordinary(id):
		return false
	items.append(id)
	changed.emit()
	return true


## Puts relic `id` among the village's relics (false when full).
func add_relic(id: StringName) -> bool:
	if full():
		return false
	village.relics.append(id)
	changed.emit()
	return true


## Takes one `id` out (false if there is none).
func take(id: StringName) -> bool:
	var i := items.find(id)
	if i < 0:
		return false
	items.remove_at(i)
	changed.emit()
	return true


## Its items for `slot`, in the items' order (ItemData.ids), one entry per copy.
func for_slot(slot: ItemData.Slot) -> Array[StringName]:
	var out: Array[StringName] = []
	for id in ItemData.ids():
		if ItemData.find(id).slot == slot:
			for k in items.count(id):
				out.append(id)
	return out


## Co-op client and loading: the whole list at once.
func set_items(list: Array) -> void:
	items.assign(list)
	changed.emit()
