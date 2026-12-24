extends Node
## Bakes the title backdrop's maps (one per map type and seed its scenes use,
## data/title_scenes/) into data/title_maps/, so the title screen needn't
## generate them. Rerun after changing the map generator or the scenes' maps
## (tests/title_bot.gd fails when they are stale):
##   godot --headless --path . res://tools/bake_title_maps.tscn
## Exits 1 if a map can't be saved.


func _ready() -> void:
	var cli := CliArgs.parse("res://tools/bake_title_maps.tscn", {})
	if cli.stop(get_tree()):
		return
	var failed := 0
	for key: Array in maps():
		var m := MapGenerator.generate(int(key[1]), 1, str(key[0]))
		var res := BakedMap.new()
		res.bytes = m.to_bytes()
		var p := BakedMap.path(str(key[0]), int(key[1]))
		var err := ResourceSaver.save(res, p)
		if err == OK:
			print("%s: saved (%d bytes)" % [p, res.bytes.size()])
		else:
			printerr("%s: can't save (%s)" % [p, error_string(err)])
			failed += 1
	get_tree().quit(1 if failed > 0 else 0)


## [map type, seed] of every scene's map, each once.
static func maps() -> Array:
	var out: Array = []
	for id in TitleSceneData.ids():
		var sc := TitleSceneData.find(id)
		var key := [sc.map_type, sc.map_seed]
		if not key in out:
			out.append(key)
	return out
