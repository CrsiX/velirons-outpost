class_name DataTable
extends RefCounted
## One table of kinds read from its folder in data/ (data/relics/, ...): one
## Resource file per kind, the kind's id its file name (data/relics/hawkeye.tres
## is &"hawkeye"), so adding a kind is adding a file. A folder's table is made
## once and shared (DataTable.of); each data class keeps its own and gives
## typed access to it (RelicData.table(), RelicData.find). Kinds come in their `order` field's
## order where the class has one, else by id. The data is only read, never
## written at runtime (.claude/rules/gdscript-gotchas.md).

## Every table made so far, by folder.
static var _tables: Dictionary[String, DataTable] = {}

var dir: String
var _by_id: Dictionary[StringName, Resource] = {}
## Read-only: ids() hands it out as it is.
var _ids: Array[StringName] = []
## Each kind's `order` field, for the classes that have one.
var _order: Dictionary[StringName, int] = {}


## The table of folder `p_dir` ("res://data/relics"), read the first time it
## is asked for.
static func of(p_dir: String) -> DataTable:
	var t: DataTable = _tables.get(p_dir)
	if t == null:
		t = DataTable.new(p_dir)
		_tables[p_dir] = t
	return t


## Every table of the game, each read now if it wasn't yet: a real game calls
## it as it starts, behind the loading bar, so no table is read mid-game (the
## title backdrop has no bar and reads its tables when first asked). A new
## data class with a table is added here; the title's own (TitleSceneData) is
## not, as core names no UI class.
static func every() -> Array[DataTable]:
	return [
		AdvancementData.table(), AttackData.table(), BuildingData.table(), CivilianData.table(),
		DamageCategoryData.table(), DecorationData.table(), DefenseClassData.table(), EnemyData.table(),
		EnemyFamilyData.table(), FluidData.table(), GroundData.table(), HeroModeData.table(), ItemData.table(),
		LairThemeData.table(), MapTypeData.table(), MilitaryData.table(), ObjectPlacement.table(),
		PieceMaterialData.table(), PlantData.table(), RelicData.table(), StructureData.table(), SummonData.table(),
		TreasureData.table(), UnlockSiteData.table(), ZoneData.table(),
	]


## `ids` (StringNames) as plain strings, in an untyped Array: how saves,
## snapshots and command arguments hold a list of ids (var_to_bytes keeps a
## StringName's type; .claude/rules/gdscript-gotchas.md).
static func plain(ids: Array) -> Array:
	return ids.map(func(id: Variant) -> String: return str(id))


func _init(p_dir: String) -> void:
	dir = p_dir
	# (list_directory gives the names as in the editor, also from an exported
	# pack, where the files are remapped to binary ones.) A file that doesn't
	# load is left out with an error, also in a release build (no asserts there).
	for file in ResourceLoader.list_directory(dir):
		if file.ends_with("/"):
			continue
		var res := load(dir.path_join(file))
		if res == null:
			push_error("%s: can't load %s" % [dir, file])
			continue
		var id := StringName(file.get_basename())
		_by_id[id] = res
		_ids.append(id)
		if &"order" in res:
			_order[id] = int(res.get(&"order"))
	if _ids.is_empty():
		push_error("%s: no data (is the folder in the export?)" % dir)
	_ids.sort_custom(_before)
	_ids.make_read_only()


func _before(a: StringName, b: StringName) -> bool:
	var oa: int = _order.get(a, 0)
	var ob: int = _order.get(b, 0)
	if oa != ob:
		return oa < ob
	return String(a) < String(b)


func has(id: StringName) -> bool:
	return _by_id.has(id)


## The kind's data, null if there is none.
func find(id: StringName) -> Resource:
	return _by_id.get(id)


## Every id, in order. Read-only (the table's own list, not a copy): a caller
## that wants to change it duplicates it.
func ids() -> Array[StringName]:
	return _ids
