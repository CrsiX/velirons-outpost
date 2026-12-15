class_name DataTable
extends RefCounted
## One table of kinds read from its folder in data/ (data/relics/, ...): one
## Resource file per kind, the kind's id its file name (data/relics/hawkeye.tres
## is &"hawkeye"), so adding a kind is adding a file. Each data class keeps one
## (RelicData.table()) and gives typed access to it. Kinds come in their
## `order` field's order where the class has one, else by id. The data is only
## read, never written at runtime (.claude/rules/gdscript-gotchas.md).

var dir: String
var _by_id: Dictionary[StringName, Resource] = {}
var _ids: Array[StringName] = []


## `ids` (StringNames) as plain strings, in an untyped Array: how saves,
## snapshots and command arguments hold a list of ids (var_to_bytes keeps a
## StringName's type; .claude/rules/gdscript-gotchas.md).
static func plain(ids: Array) -> Array:
	return ids.map(func(id: Variant) -> String: return str(id))


func _init(p_dir: String) -> void:
	dir = p_dir
	# (list_directory gives the names as in the editor, also from an exported
	# pack, where the files are remapped to binary ones.)
	for file in ResourceLoader.list_directory(dir):
		if file.ends_with("/"):
			continue
		var res := load(dir.path_join(file))
		assert(res != null, "%s: can't load %s" % [dir, file])
		var id := StringName(file.get_basename())
		_by_id[id] = res
		_ids.append(id)
	assert(not _ids.is_empty(), "%s: no data (is the folder in the export?)" % dir)
	_ids.sort_custom(_before)


func _before(a: StringName, b: StringName) -> bool:
	var oa: Variant = _by_id[a].get(&"order")
	var ob: Variant = _by_id[b].get(&"order")
	if oa != null and ob != null and oa != ob:
		return int(oa) < int(ob)
	return String(a) < String(b)


func has(id: StringName) -> bool:
	return _by_id.has(id)


## The kind's data, null if there is none.
func find(id: StringName) -> Resource:
	return _by_id.get(id)


## Every id, in order.
func ids() -> Array[StringName]:
	return _ids.duplicate()
