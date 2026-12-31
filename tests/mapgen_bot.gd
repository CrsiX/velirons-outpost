extends "res://tests/bot_base.gd"
## Headless unit tests of map generation (scripts/world/map_generator.gd and
## scripts/world/gen/*), without a Game or a World behind them: the building
## blocks every stage draws from (GenContext's seeded random helpers), what
## MapData promises about its tiles and its save format, determinism, and
## Pathing on a freshly generated map. Then a sweep over many seeds that makes
## one attempt per map -- no MAP_TRIES retries -- so the numbers are the
## generator's own hit rate and not what the retry loop hides. Every map of
## the sweep is printed as a MAPGEN line for tests/summarize.py, and the bot
## prints the same as tables at the end. Run with:
##   godot --headless --fixed-fps 60 --path . res://tests/mapgen_bot.tscn
## Env (all optional):
##   MAPGEN_SEEDS            seeds per map type and player count (6)
##   MAPGEN_TYPES            "coast,desert", or empty for every type in random
##   MAPGEN_PLAYERS          "1,2,4"
##   MAPGEN_BUDGET_MS        stop the sweep after this long (240000)
##   MAPGEN_MAX_FAIL_SHARE   seeds that may miss on the first attempt (0.25)
##   GEN_PROFILE=1           the generator prints its own per stage timings
## Exits 0 when every check passes.

const LayerRules := preload("res://tests/map_layer_rules.gd")
const ModelCases := preload("res://tests/map_model_cases.gd")

## The terrain names of LegacyMap.Terrain, in its order.
const TERRAIN_NAMES: Array[String] = ["grass", "road", "forest", "desert", "mountain", "water", "shallow", "lava"]
## Everything to_bytes()/from_bytes() carries (the co-op host sends it), the
## villages apart (VILLAGE_KEYS).
const SAVED_FIELDS: Array[String] = [
	"size", "village_rect", "gates", "slice_of", "slices", "spawns", "objects", "map_type", "seed_value",
	"meta", "played", "levels", "grounds", "ground_variants", "plants", "plant_stages", "plant_variants",
	"fluids", "fluid_depths", "structures", "structure_variants", "roads", "decorations", "decoration_variants",
]
## What it carries of each village (not its old home_spawns).
const VILLAGE_KEYS: Array[String] = ["center", "rect", "gates", "slice", "buildings"]
## ... the fields that only ever exist in a running game.
const RUNTIME_FIELDS: Array[String] = ["explored", "watched", "buildings"]
## ... and the fields derived from the layers (MapData.derive_crossings).
const DERIVED_FIELDS: Array[String] = ["fords", "bridge_grounds"]

## Promises the sweep's maps broke: what -> [how many maps, the first one].
var faults := {}
## One row per map the sweep made.
var rows: Array[Dictionary] = []


func _run() -> void:
	_test_context()
	_test_ground_and_fluid_tables()
	_test_plant_table()
	_test_structure_table()
	_test_decoration_table()
	_test_charred_looks()
	_test_object_placements()
	_test_treasure_and_lair_kinds()
	_test_camp_rosters()
	_test_map_types()
	_test_map_model_tunables()
	_test_map_data()
	_test_model_checks()
	_test_layers()
	_test_movement_rules()
	_test_farm_rules()
	_test_determinism()
	_test_pathing()
	_test_sizes()
	_sweep()
	finish()


# --- the generator's building blocks ------------------------------------------------------------

## The ground and fluid tables (docs/map-model-design.md §2, §3.1, §4, §6, §12.3): every kind the doc
## names loads (map files refer to these ids), every art they name exists, the layer indices are
## 0..count()-1, and the rules the doc states about grounds and fluids hold. Per-kind values (fertility,
## arts, walk, ...) are the data's to hold (data/ is their one source, CLAUDE.md) and are not copied
## here; only the variants §4 names are checked by name.
func _test_ground_and_fluid_tables() -> void:
	var grounds: Array[StringName] = [
		&"grassland", &"river_soil", &"dry_soil", &"heath", &"mud", &"peat", &"tundra",
		&"packed_earth", &"red_earth", &"sand", &"gravel", &"bare_rock", &"coral", &"salt_flat",
		&"cracked_clay", &"ash", &"cooled_lava", &"molten_rock", &"volcanic_soil", &"cinder",
		&"sulfur_crust", &"snow", &"ice", &"cobbles", &"flagstones",
	]
	for id in grounds:
		check(GroundData.exists(id), "ground %s (§4) is in data/grounds/" % id)
	check(_orders_unique(GroundData.table()), "no two grounds share an order (the data sets the list order)")
	check(GroundData.index_of("no_such_kind") == -1, "an unknown ground has no layer index")
	var ground_indices: Array[int] = []
	# Short lists the spec states as rules: a firm bed (fords) exactly on sand, gravel, bare rock (§2);
	# not buildable exactly on ice and molten rock (§4, §12.3); only ice is slippery (§12.3).
	var firm: Array[StringName] = [&"sand", &"gravel", &"bare_rock"]
	var unbuildable: Array[StringName] = [&"ice", &"molten_rock"]
	for id in GroundData.ids():
		var g := GroundData.find(id)
		check(g.display_name != "", "ground %s: has a display name" % id)
		check(g.fertility >= 0.0 and g.fertility <= 1.0, "ground %s: fertility within 0 to 1" % id)
		check(_arts_exist(g.arts), "ground %s: its arts exist" % id)
		check(_arts_exist([g.road_art]), "ground %s: its road art exists (a road's look comes from its ground)" % id)
		check(g.mountain_arts.is_empty() or _arts_exist(g.mountain_arts), "ground %s: its mountain arts exist" % id)
		check(g.plan_color.a == 1.0, "ground %s: has a plan colour" % id)
		var named := g.variant_names.is_empty() or g.variant_names.size() == g.arts.size()
		check(named, "ground %s: a name for each variant, or none" % id)
		for axis in ["x", "y"]:
			var bridge := "bridge_%s_%s" % [g.bridge_style, axis]
			check(ArtManifest.SPRITES.has(bridge), "ground %s: its bridge style has %s art" % [id, axis])
		ground_indices.append(GroundData.index_of(String(id)))
		check(g.firm_bed == (id in firm), "ground %s: a firm bed exactly on sand, gravel, bare rock (§2)" % id)
		check(g.buildable != (id in unbuildable), "ground %s: not buildable exactly on ice, molten rock (§4)" % id)
		check(g.slippery == (id == &"ice"), "ground %s: only ice is slippery (§12.3)" % id)
		check(g.no_fluid == (id == &"ice"), "ground %s: only ice is never a fluid's bed (§12.3)" % id)
		if g.slippery:
			# §12.3: a unit speeds up slowly, drifts less than half a tile (never leaving its tile route)
			# and is carried further by forced movement.
			var slip_ok := g.slip_speed_up_time > 0.0 and g.slip_drift >= 0.0 and g.slip_drift < 0.5
			check(slip_ok and g.slip_push_factor > 1.0, "ground %s: slippery, with momentum and a push factor" % id)
		else:
			var plain := g.slip_speed_up_time == 0.0 and g.slip_drift == 0.0 and g.slip_push_factor == 1.0
			check(plain, "ground %s: not slippery, its slip values left as they are" % id)
	check(_indices_ok(ground_indices, GroundData.count()), "the grounds' layer indices are 0..count()-1, each once")
	# A mountain on a ground without mountain art of its own is drawn as bare rock (§3.1).
	var rocks := GroundData.ids().filter(func(id: StringName) -> bool: return GroundData.find(id).under_mountains)
	check(rocks == [&"bare_rock"], "exactly one ground, bare rock, is the mountain rock: %s" % [rocks])
	check(GroundData.mountain_rock().has_mountain_art(), "the mountain rock (bare rock) has mountain art (§3.1)")
	# The variants §4 names exist by name; today's forest floors are grassland variants (§4, §15.2).
	var variants: Dictionary[StringName, Array] = {
		&"gravel": ["shingle"],
		&"bare_rock": ["limestone", "mossy", "sandstone"],
		&"cooled_lava": ["obsidian"],
	}
	for id in variants:
		var names := GroundData.find(id).variant_names
		for v: String in variants[id]:
			check(v in names, "ground %s: has the variant %s (§4)" % [id, v])
	var floors := Array(GroundData.find(&"grassland").variant_names).filter(
			func(v: String) -> bool: return v.ends_with("_floor"))
	check(floors.size() >= 1, "grassland has a named forest-floor variant (§4, §15.2)")

	var fluids: Array[StringName] = [&"water", &"salt_water", &"sulfur_water", &"hot_spring", &"lava", &"tar"]
	for id in fluids:
		check(FluidData.exists(id), "fluid %s (§6) is in data/fluids/" % id)
	check(FluidData.DEPTHS.size() == 2, "every fluid has two depths")
	check(_orders_unique(FluidData.table()), "no two fluids share an order (the data sets the list order)")
	check(FluidData.index_of("no_such_kind") == -1, "an unknown fluid has no layer index")
	var fluid_indices: Array[int] = []
	# No water lilies on a hot spring or lava (§5.1, §6): exactly these two are hot.
	var hot: Array[StringName] = [&"hot_spring", &"lava"]
	for id in FluidData.ids():
		var f := FluidData.find(id)
		check(f.display_name != "", "fluid %s: has a display name" % id)
		check(f.hot == (id in hot), "fluid %s: hot exactly if a hot spring or lava (§5.1, §6)" % id)
		var share_ok := f.burn_share == 0.0
		if f.burns:
			share_ok = f.burn_share > 0.0 and f.burn_share <= 1.0
		check(share_ok, "fluid %s: a burn share of max HP per second in (0, 1] exactly if it burns (§6)" % id)
		for depth in FluidData.DEPTHS.size():
			check(_arts_exist(f.arts(depth)), "fluid %s: its %s arts exist" % [id, FluidData.DEPTHS[depth]])
			check(f.plan_color(depth).a == 1.0, "fluid %s: has a %s plan colour" % [id, FluidData.DEPTHS[depth]])
		fluid_indices.append(FluidData.index_of(String(id)))
	check(_indices_ok(fluid_indices, FluidData.count()), "the fluids' layer indices are 0..count()-1, each once")
	var lava := FluidData.find(&"lava")
	check(lava.burns and not lava.passable(0) and not lava.passable(1), "lava burns and is impassable at both depths")


## The plant table (docs/map-model-design.md §5 and every map type's plants): every species and low
## plant the doc names (map files refer to these ids), their grounds are in data/grounds/, their arts
## exist, and the rules of §5 hold: the tree stages, what blocks at each, giants, where no tree grows.
## Which grounds, group, chop time or art each kind has is the data's (data/plants/), not copied here.
func _test_plant_table() -> void:
	var trees: Array[StringName] = [
		&"oak", &"beech", &"birch", &"willow", &"wild_apple", &"pine", &"spruce", &"larch", &"rowan", &"fir",
		&"dwarf_birch", &"date_palm", &"desert_ironwood", &"coconut_palm", &"casuarina", &"mangrove",
	]
	var lows: Array[StringName] = [
		&"meadow", &"flower_field", &"scrub", &"cactus", &"reeds", &"desert_grass", &"sulfur_grass",
		&"frost_grass", &"heather", &"bracken", &"bilberry", &"cotton_grass", &"thistles", &"moss", &"ferns",
		&"fireweed", &"lava_moss", &"sea_purslane", &"beach_naupaka", &"beach_morning_glory", &"dune_grass",
		&"lichen", &"arctic_moss", &"crowberry", &"dwarf_willow",
	]
	for id in trees:
		check(PlantData.exists(id) and PlantData.find(id).is_tree, "tree %s (§5) is in data/plants/" % id)
	for id in lows:
		check(PlantData.exists(id) and not PlantData.find(id).is_tree, "low plant %s (§5) is in data/plants/" % id)
	check(_orders_unique(PlantData.table()), "no two plants share an order (the data sets the list order)")
	check(PlantData.index_of("no_such_kind") == -1, "an unknown plant has no layer index")
	var stages: Array[StringName] = [
		&"sapling", &"young", &"grown", &"ancient", &"gigantic", &"felled_gigantic", &"dead", &"felled",
	]
	check(PlantData.STAGES == stages, "the tree stages of §1, in order")
	check(Config.TREE_STAGE_WOOD.keys() == Array(stages), "every tree stage has its wood share in Config")
	# chop_time is defined as a grown tree's, so a grown tree's share must be whole.
	check(Config.TREE_STAGE_WOOD[&"grown"] == 1.0, "a grown tree takes its species' chop time")
	_check_stage_wood()
	check(2 in PlantData.find(&"oak").giant_sizes, "the oak can be a 2x2 giant (§5's giant oak)")
	# The §15.2 conversion targets can stand where the conversion puts them.
	var targets: Dictionary[StringName, Array] = {
		&"pine": [&"ash", &"heath"], &"desert_ironwood": [&"sand"], &"willow": [&"mud"],
	}
	for id in targets:
		for ground: StringName in targets[id]:
			check(PlantData.find(id).grows_on(ground), "tree %s: grows on %s (§15.2's conversion)" % [id, ground])
	var plant_indices: Array[int] = []
	for id in PlantData.ids():
		var p := PlantData.find(id)
		check(p.display_name != "", "plant %s: has a display name" % id)
		check(not p.grounds.is_empty(), "plant %s: lists its grounds" % id)
		var known := p.grounds.all(func(g: StringName) -> bool: return GroundData.exists(g))
		check(known, "plant %s: its grounds are in data/grounds/" % id)
		var named := p.variant_names.is_empty() or p.variant_names.size() == p.variants()
		check(named, "plant %s: a name for each variant, or none" % id)
		plant_indices.append(PlantData.index_of(String(id)))
		# A 1x1 giant is an error (§5).
		var giants_ok := p.giant_sizes.all(func(n: int) -> bool: return n >= 2)
		check(giants_ok, "plant %s: every giant size is 2 or more" % id)
		if not p.is_tree:
			check(_arts_exist(p.arts), "low plant %s: its arts exist" % id)
			var tiles := p.arts.all(func(a: String) -> bool: return a.begins_with("tile_"))
			check(p.drawn_as_tile == tiles, "low plant %s: drawn as a tile exactly when its arts are tiles" % id)
			check(p.walk > 0.0 and p.walk <= 1.0, "low plant %s: walkable" % id)
			check(not p.blocks(0), "low plant %s: never blocks" % id)
			continue
		check(p.group in PlantData.GROUPS or p.group == &"", "tree %s: its group is one of GROUPS" % id)
		check(p.chop_time > 0.0, "tree %s: has a chop time" % id)
		check(not p.drawn_as_tile, "tree %s: drawn as a sprite" % id)
		# Any species can be dead, and a dead tree never stands on lava, molten rock or bare rock (§5).
		check(not p.grows_on(&"bare_rock"), "tree %s: never on bare rock (§5)" % id)
		check(not p.grows_on(&"molten_rock"), "tree %s: never on molten rock (§5)" % id)
		var own := p.stand_in_stages.all(func(s: StringName) -> bool: return p.stage_arts.has(s))
		check(own, "tree %s: stand-ins only for its stages" % id)
		# Any species can be dead (§5); only a species with giant sizes can be gigantic.
		check(p.allows_stage(PlantData.stage_index(&"dead")), "tree %s: can be dead (§5)" % id)
		var gigantic := p.allows_stage(PlantData.stage_index(&"gigantic"))
		var has_sizes := not p.giant_sizes.is_empty()
		check(gigantic == has_sizes, "tree %s: gigantic exactly when it has giant sizes (§5)" % id)
		for s in PlantData.STAGES.size():
			var stage := PlantData.STAGES[s]
			check(p.blocks(s) == (stage != &"sapling"), "tree %s: blocks at %s as §5's table says" % [id, stage])
			if p.allows_stage(s):
				var arts: Array[String] = []
				arts.assign(p.stage_arts.get(stage, PackedStringArray()))
				check(_arts_exist(arts), "tree %s: its %s arts exist" % [id, stage])
			else:
				check(not p.stage_arts.has(stage), "tree %s: no arts for the %s stage it can't have" % [id, stage])
	check(_indices_ok(plant_indices, PlantData.count()), "the plants' layer indices are 0..count()-1, each once")


## The structure table (docs/map-model-design.md §4.2 and every map type's structures): every kind the doc
## names loads (map files refer to these ids; landmarks are structures, in the same table), their grounds
## are in data/grounds/, their arts exist, and the rules of §4.2 hold: what blocks, which kinds cover
## several tiles, the levels the doc ties to a kind. Which grounds or art each kind has is the data's
## (data/structures/), not copied here.
func _test_structure_table() -> void:
	var kinds: Array[StringName] = [
		&"house", &"ruined_house", &"city_wall", &"well", &"statue", &"fountain", &"market_stall", &"cart",
		&"ruined_fishing_hut", &"ruined_croft", &"ruined_stone_hut", &"ruined_farmstead", &"abandoned_stable",
		&"volcano", &"lighthouse_ruin", &"hill_fort_ruin", &"ruined_watermill", &"ice_locked_ship",
	]
	for id in kinds:
		check(StructureData.exists(id), "structure %s (§4.2) is in data/structures/" % id)
	check(_orders_unique(StructureData.table()), "no two structures share an order (the data sets the list order)")
	check(StructureData.index_of("no_such_kind") == -1, "an unknown structure has no layer index")
	# Short lists the spec states as rules (§4.2): only the market stall and the cart don't block; the
	# kinds of several tiles (landmarks) are exactly these.
	var open: Array[StringName] = [&"market_stall", &"cart"]
	var landmarks: Array[StringName] = [
		&"volcano", &"lighthouse_ruin", &"hill_fort_ruin", &"ruined_watermill", &"ice_locked_ship",
	]
	# §4.2 ties a level to the volcano (+2 only) and the hill fort (upland only); every other kind stands
	# on any walkable level (-1 to +1).
	var walkable: Array[int] = [-1, 0, 1]
	var tied: Dictionary[StringName, int] = {&"volcano": 2, &"hill_fort_ruin": 1}
	var indices: Array[int] = []
	for id in StructureData.ids():
		var s := StructureData.find(id)
		check(s.display_name != "", "structure %s: has a display name" % id)
		check(not s.grounds.is_empty(), "structure %s: lists its grounds" % id)
		var known := s.grounds.all(func(g: StringName) -> bool: return GroundData.exists(g))
		check(known, "structure %s: its grounds are in data/grounds/" % id)
		check(_arts_exist(s.arts), "structure %s: its arts exist" % id)
		check(s.footprint.x >= 1 and s.footprint.y >= 1, "structure %s: covers at least one tile" % id)
		check(s.blocks != (id in open), "structure %s: blocks unless it is a market stall or a cart (§4.2)" % id)
		check(s.is_landmark() == (id in landmarks), "structure %s: covers several tiles as §4.2 says" % id)
		for level in range(-2, 3):
			var allowed: bool = level == tied[id] if tied.has(id) else level in walkable
			check(s.allows_level(level) == allowed, "structure %s: level %d allowed as §4.2 says" % [id, level])
		indices.append(StructureData.index_of(String(id)))
	check(_indices_ok(indices, StructureData.count()), "the structures' layer indices are 0..count()-1, each once")
	# The §15.2 conversion: a city's houses become houses on level-0 cobbles; today's volcanoes, each
	# covering 3x3 tiles (LegacyMap.volcanoes), become volcano structures.
	var house := StructureData.find(&"house")
	check(house.stands_on(&"cobbles") and house.allows_level(0), "a house can stand on level-0 cobbles (§15.2)")
	check(StructureData.find(&"volcano").footprint == Vector2i(3, 3), "a volcano covers 3x3 tiles, as today's")


## The decoration table (docs/map-model-design.md §5.1 and every map type's decorations): every kind the
## doc names loads (map files' `decor` layer refers to these ids), their grounds are in data/grounds/,
## their arts exist, and the rules of §5.1 hold: the boulder on any ground, the stumps where trees may
## stand, the large stump's squares, only the water lilies on a fluid. Which grounds or art each kind has
## is the data's (data/decorations/), not copied here.
func _test_decoration_table() -> void:
	var kinds: Array[StringName] = [
		&"boulder", &"pebbles", &"bones", &"animal_skull", &"lava_rock", &"fumarole", &"stump", &"large_stump",
		&"rubble", &"shells", &"driftwood", &"coconuts", &"starfish", &"wreck_debris", &"fallen_branches",
		&"mushrooms", &"cairn", &"snowdrift", &"ice_shards", &"icicle_rocks", &"frozen_bones", &"mammoth_tusks",
		&"water_lilies",
	]
	for id in kinds:
		check(DecorationData.exists(id), "decoration %s (§5.1) is in data/decorations/" % id)
	check(_orders_unique(DecorationData.table()), "no two decorations share an order (the data sets the list order)")
	check(DecorationData.index_of("no_such_kind") == -1, "an unknown decoration has no layer index")
	var indices: Array[int] = []
	for id in DecorationData.ids():
		var d := DecorationData.find(id)
		check(d.display_name != "", "decoration %s: has a display name" % id)
		check(d.any_ground or d.tree_grounds or not d.grounds.is_empty(), "decoration %s: lists its grounds" % id)
		var known := d.grounds.all(func(g: StringName) -> bool: return GroundData.exists(g))
		check(known, "decoration %s: its grounds are in data/grounds/" % id)
		check(_arts_exist(d.arts), "decoration %s: its arts exist" % id)
		check(d.on_fluid == (id == &"water_lilies"), "decoration %s: only the water lilies lie on a fluid (§5.1)" % id)
		check(d.forms_squares == (id == &"large_stump"), "decoration %s: only the large stump forms squares" % id)
		indices.append(DecorationData.index_of(String(id)))
	check(_indices_ok(indices, DecorationData.count()), "the decorations' layer indices are 0..count()-1, each once")
	# A stump lies on any ground a tree may stand on, and nowhere else; a large stump as a stump; a
	# boulder on any ground (§5.1).
	var tree_ground: Dictionary[StringName, bool] = {}
	for id in PlantData.ids():
		var p := PlantData.find(id)
		if p.is_tree:
			for g in p.grounds:
				tree_ground[g] = true
	var stump := DecorationData.find(&"stump")
	var large := DecorationData.find(&"large_stump")
	var boulder := DecorationData.find(&"boulder")
	for g in GroundData.ids():
		check(stump.lies_on(g) == tree_ground.has(g), "a stump lies on %s exactly if a tree may (§5.1)" % g)
		check(large.lies_on(g) == stump.lies_on(g), "a large stump lies on %s as a stump does (§5.1)" % g)
		check(boulder.lies_on(g), "a boulder lies on %s, as on any ground (§5.1)" % g)
	# The §15.2 conversion: boulders, lava rock, charred stumps (ash land) and city rubble become
	# decorations where they lie today.
	check(DecorationData.find(&"lava_rock").lies_on(&"ash"), "lava rock lies on ash (§15.2)")
	check(stump.lies_on(&"ash"), "a stump lies on ash, as today's charred stumps (§15.2)")
	check(DecorationData.find(&"rubble").lies_on(&"cobbles"), "rubble lies on cobbles, as today's city rubble (§15.2)")


## The charred looks (docs/map-model-design.md §4.2, §5 "Burnt", §5.1): some ground chars what stands on it
## (GroundData.chars), and every kind the doc draws charred can show it: the ruined house and the stumps
## have charred arts and may stand on a ground that chars, and every tree species that may stand on such
## a ground has charred arts for each charred stage. Every charred art named exists. Which ground chars
## and which art is drawn is the data's.
func _test_charred_looks() -> void:
	var charring: Array[StringName] = []
	for id in GroundData.ids():
		if GroundData.find(id).chars:
			charring.append(id)
	check(not charring.is_empty(), "some ground chars what stands on it (§5: ash)")
	var house := StructureData.find(&"ruined_house")
	check(_arts_exist(house.charred_arts), "the ruined house has charred arts that exist (§4.2)")
	check(charring.any(house.stands_on), "a ruined house may stand on a ground that chars (§4.2)")
	for id: StringName in [&"stump", &"large_stump"]:
		var d := DecorationData.find(id)
		check(_arts_exist(d.charred_arts), "decoration %s: has charred arts that exist (§5.1)" % id)
		check(charring.any(d.lies_on), "decoration %s: may lie on a ground that chars (§5.1)" % id)
	for id in StructureData.ids():
		var s := StructureData.find(id)
		check(s.charred_arts.is_empty() or _arts_exist(s.charred_arts), "structure %s: its charred arts exist" % id)
	for id in DecorationData.ids():
		var d := DecorationData.find(id)
		check(d.charred_arts.is_empty() or _arts_exist(d.charred_arts), "decoration %s: its charred arts exist" % id)
	for id in PlantData.ids():
		var p := PlantData.find(id)
		var on_charring := p.is_tree and charring.any(p.grows_on)
		check(p.is_tree or p.charred_arts.is_empty(), "plant %s: a low plant has no charred arts (§5)" % id)
		for stage in PlantData.CHARRED_STAGES:
			var arts: Array[String] = []
			arts.assign(p.charred_arts.get(stage, PackedStringArray()))
			var ok := _arts_exist(arts) if on_charring else arts.is_empty() or _arts_exist(arts)
			check(ok, "plant %s: charred %s arts exist where it may stand on a ground that chars (§5)" % [id, stage])
		var stages_ok := p.charred_arts.keys().all(func(st: StringName) -> bool: return st in PlantData.CHARRED_STAGES)
		check(stages_ok, "plant %s: charred arts only for the charred stages (§5)" % id)


## The map objects' placement (docs/map-model-design.md §14): every object kind has an ObjectPlacement (a
## treasure kind, a lair theme and an unlock site kind in their data, the mine, the ruined watchtower and
## the camp in data/object_placements/, by their map object kind), whose grounds are in data/grounds/,
## whose levels are walkable (the mine stands on its mountain, +2, as today), and whose near clauses are never empty and name only
## ObjectPlacement.NEARS. Unlock sites stand only on buildable ground (§14.4). Which grounds and what near
## each kind has is the data's, not copied here.
func _test_object_placements() -> void:
	var placements: Dictionary[String, ObjectPlacement] = {}
	for id in TreasureData.ids():
		var t := TreasureData.find(id)
		if not t.campaign:
			placements["treasure %s" % id] = t.placement
	for id in LairThemeData.ids():
		placements["lair theme %s" % id] = LairThemeData.find(id).placement
	for id in UnlockSiteData.ids():
		placements["unlock site %s" % id] = UnlockSiteData.find(id).placement
	for id: StringName in [MapJson.MINE, MapJson.RUIN, MapJson.CAMP]:
		check(ObjectPlacement.exists(id), "the %s's placement is in data/object_placements/ (§14.1)" % id)
		placements[String(id)] = ObjectPlacement.find(id)
	var walkable: Array[int] = [-1, 0, 1]
	for what in placements:
		var p := placements[what]
		check(p != null, "%s: has a placement (§14.1)" % what)
		if p == null:
			continue
		var known := p.grounds.all(func(g: StringName) -> bool: return GroundData.exists(g))
		check(known, "%s: its grounds are in data/grounds/" % what)
		check(not p.levels.is_empty(), "%s: stands on some level" % what)
		var levels_ok := p.levels.all(func(l: int) -> bool: return l in walkable)
		if what == "mine":
			levels_ok = p.levels == [2]
		check(levels_ok, "%s: stands on walkable levels (a mine on its mountain, +2)" % what)
		var clauses_ok := true
		for clause in p.near:
			var values_ok := Array(clause).all(func(v: String) -> bool: return StringName(v) in ObjectPlacement.NEARS)
			clauses_ok = clauses_ok and not clause.is_empty() and values_ok
		check(clauses_ok, "%s: every near clause names one or more of ObjectPlacement.NEARS" % what)
	for id in UnlockSiteData.ids():
		var p := UnlockSiteData.find(id).placement
		var only_buildable := true
		for g in GroundData.ids():
			if p != null and p.stands_on(g) and not GroundData.find(g).buildable:
				only_buildable = false
		check(only_buildable, "unlock site %s: only on buildable ground (§14.4)" % id)


## The treasure kinds and lair themes (docs/map-model-design.md §14.2, §14.3, §12.6): every kind the doc
## names loads (map files name these ids), the kinds §14.2 adds stay inactive (weight 0) while the
## generator doesn't place them, the item-giving ones hold one item and never a relic, only at tiers 2
## and 3, and every kind's art exists: a treasure's id and its looted look, a lair theme's at every size it
## lists (and no lair art at a size no theme lists). The ice cave stays out of generation until the
## Frozen map type generates.
func _test_treasure_and_lair_kinds() -> void:
	var old: Array[StringName] = [&"chest", &"ruins", &"shrine", &"standing_stones", &"shipwreck", &"dragon_bones"]
	var added: Array[StringName] = [
		&"caravan_wreck", &"ancient_forge", &"buried_gems", &"mammoth_corpse", &"hermits_hut", &"frozen_warrior",
		&"smugglers_cache", &"lost_weapon",
	]
	for id in old + added:
		check(TreasureData.exists(id), "treasure %s (§14.2) is in data/treasures/" % id)
	for id in added:
		var t := TreasureData.find(id)
		check(t != null and t.weight == 0.0, "treasure %s: inactive (weight 0) until the generator places it" % id)
	# §14.2: the frozen warrior holds an armour item, the lost weapon a weapon; nothing else holds one.
	var items: Dictionary[StringName, ItemData.Slot] = {
		&"frozen_warrior": ItemData.Slot.ARMOUR,
		&"lost_weapon": ItemData.Slot.WEAPON,
	}
	for id in TreasureData.ids():
		var t := TreasureData.find(id)
		check(t.holds_item == items.has(id), "treasure %s: holds an item exactly if §14.2 says so" % id)
		if t.holds_item:
			check(t.item_slot == items.get(id), "treasure %s: its item is from the slot §14.2 names" % id)
			var only_item := not t.may_hold_relic and t.loot.is_empty() and t.alt_loot.is_empty()
			check(only_item, "treasure %s: one item, never a relic (§14.2)" % id)
			check(t.min_tier == 2, "treasure %s: only at tier 2 and 3 (§14.2)" % id)
		else:
			check(t.min_tier == 1, "treasure %s: at every tier" % id)
		if not t.campaign:
			var arts: Array[String] = [String(id), String(id) + "_looted"]
			check(_arts_exist(arts), "treasure %s: its art and its looted art exist" % id)
	var themes: Array[StringName] = [
		&"lair_cave", &"lair_tree", &"lair_ruin", &"lair_pit", &"lair_crypt", &"lair_ice_cave",
	]
	for id in themes:
		check(LairThemeData.exists(id), "lair theme %s (§14.3, §12.6) is in data/lair_themes/" % id)
	var lair_arts: Array[String] = []
	for id in LairThemeData.ids():
		var arts: Array[String] = []
		for size in LairThemeData.find(id).sizes:
			arts.append(LairThemeData.art_of(id, size))
		check(_arts_exist(arts), "lair theme %s: comes in a size, and has its art at every size it lists %s"
				% [id, str(arts)])
		lair_arts.append_array(arts)
	var unlisted: Array = ArtManifest.SPRITES.keys().filter(
			func(a: String) -> bool: return a.begins_with("lair_") and not a in lair_arts)
	check(unlisted.is_empty(), "every lair art is a theme's at a size it lists (unlisted: %s)" % str(unlisted))
	var ice_generated := "lair_ice_cave" in Config.LAIRS.values()
	check(not ice_generated, "the ice cave isn't generated until the Frozen map type is (Config.LAIRS)")


## Camp rosters (docs/map-model-design.md §14.4): every map type's data has a camp roster for each tier
## (Config.CAMP_CHANCE), none empty, naming only enemy kinds in data/enemies/.
func _test_camp_rosters() -> void:
	for id in MapTypeData.ids():
		var t := MapTypeData.find(id)
		check(t.camp_rosters.size() == Config.CAMP_CHANCE.size(), "map type %s: a camp roster for each tier" % id)
		for tier in t.camp_rosters.size():
			var roster := t.camp_rosters[tier]
			var known := Array(roster).all(func(k: String) -> bool: return EnemyData.exists(StringName(k)))
			check(not roster.is_empty() and known, "map type %s: its tier-%d camp names enemy kinds" % [id, tier + 1])


## Map types (docs/world-design.md §8): every type generates when asked for by name, but only those in
## random (MapTypeData.in_random) are picked by "random", cycled by the Map buttons (the title's and the
## lobby's, Settings.next_map_type) and played by the sweeps; an unknown id makes the default type.
func _test_map_types() -> void:
	var in_random := MapTypeData.random_keys()
	var out := MapTypeData.keys().filter(func(k: String) -> bool: return not k in in_random)
	check(not in_random.is_empty() and MapTypeData.first() in in_random, "the default map type is in random")
	var resolved: Dictionary[String, bool] = {}
	for s in in_random.size() * 4:
		resolved[Settings.resolve_map_type(MapTypeData.RANDOM, s)] = true
	var only_random := resolved.keys().all(func(k: String) -> bool: return k in in_random)
	var every := in_random.all(func(k: String) -> bool: return resolved.has(k))
	check(only_random and every, "\"random\" picks every type in random, and no other")
	var known := MapTypeData.keys().all(func(k: String) -> bool: return Settings.resolve_map_type(k, 3) == k)
	check(known, "a map type asked for by name is played as it is, in random or not")
	var unknown := "no_such_type"
	check(Settings.resolve_map_type(unknown, 3) == MapTypeData.first(), "an unknown map type plays the default type")
	var made := GenContext.new(7, 1, unknown).type_key
	check(made == MapTypeData.first(), "and the generator makes the default type for it")
	var picked := GenContext.new(7, 1, MapTypeData.RANDOM).type_key
	var by_settings := Settings.resolve_map_type(MapTypeData.RANDOM, 7)
	check(picked == by_settings, "the generator resolves \"random\" as Settings does")

	var cycle: Array[String] = []
	var at := MapTypeData.first()
	for n in in_random.size() + 1:
		at = Settings.next_map_type(at)
		cycle.append(at)
	var cycled_ok := cycle.all(func(k: String) -> bool: return k == MapTypeData.RANDOM or k in in_random)
	var cycled_all := in_random.all(func(k: String) -> bool: return cycle.has(k)) and cycle.has(MapTypeData.RANDOM)
	check(
			cycled_ok and cycled_all and cycle[-1] == MapTypeData.first(),
			"the Map cycle visits every type in random and Random, no other (%s)" % ", ".join(cycle)
	)
	for k: String in out:
		var next := Settings.next_map_type(k)
		check(next in in_random, "the Map cycle from %s (not in random) goes to a type in random" % k)

	# A type out of random isn't swept: one small map each, made twice, shows it generates by its seed
	# (the seed _test_sizes uses at that size).
	var small: int = Config.MAP_SIZES.min()
	for k: String in out:
		var a := MapGenerator.generate(1000 + small, 1, k, small)
		var b := MapGenerator.generate(1000 + small, 1, k, small)
		var errs := MapChecks.errors(MapChecks.run(a))
		check(a.map_type == k and errs.is_empty(), "%s (not in random) generates a playable map of its type" % k)
		check(a.to_bytes() == b.to_bytes(), "%s: the same seed gives the same map twice" % k)


## The map model's tunables (docs/map-model-design.md §3.4, §3.5, §4.1) within what the doc's rules allow.
## The slip and burn values are the grounds' and fluids' (_test_ground_and_fluid_tables).
func _test_map_model_tunables() -> void:
	check(Config.SIGHT_STEP_PER_LEVEL > 0.0, "sight: a watcher sees further looking down, less looking up (§3.5)")
	var good := Config.FARM_FERTILITY_GOOD
	var poor := Config.FARM_FERTILITY_POOR
	check(
			0.0 < poor and poor < good and good <= 1.0,
			"farm highlight: 0 < poor < good <= 1, on the fertility scale (§4.1)"
	)
	check(Config.CHASM_BRIDGE_MAX_SPAN >= 1, "a chasm bridge spans at least one chasm tile (§3.4)")


func _arts_exist(arts: Array[String]) -> bool:
	return not arts.is_empty() and arts.all(func(a: String) -> bool: return ArtManifest.SPRITES.has(a))


## Whether no two kinds of `table` share an `order` (its entries need an `order` field). DataTable breaks
## a tie in `order` by id, so the layer indices are deterministic either way: this makes sure the list
## order is the data's choice, not the id tie-break.
func _orders_unique(table: DataTable) -> bool:
	var seen: Dictionary[int, bool] = {}
	var ids := table.ids()
	for id in ids:
		seen[int(table.find(id).get(&"order"))] = true
	return seen.size() == ids.size()


## Whether `indices` are exactly 0..count-1, each once.
func _indices_ok(indices: Array[int], count: int) -> bool:
	var sorted := indices.duplicate()
	sorted.sort()
	var expected: Array[int] = []
	expected.assign(range(count))
	return sorted == expected


## §5's stage table as relations on the wood shares (Config.TREE_STAGE_WOOD), whatever their values.
func _check_stage_wood() -> void:
	var w := Config.TREE_STAGE_WOOD
	check(w[&"sapling"] == 0.0, "a sapling gives no wood (§5)")
	check(0.0 < w[&"young"] and w[&"young"] < w[&"grown"], "a young tree gives less than a grown one (§5)")
	check(0.0 < w[&"dead"] and w[&"dead"] < w[&"grown"], "a dead tree gives less than a grown one (§5)")
	var one_tile: Array[float] = []
	for s: StringName in [&"young", &"grown", &"ancient", &"dead"]:
		one_tile.append(w[s])
	var most: bool = w[&"ancient"] > w[&"grown"] and w[&"ancient"] == one_tile.max()
	check(most, "an ancient tree gives the most of the one-tile stages (§5)")
	for id in PlantData.ids():
		for n in PlantData.find(id).giant_sizes:
			var more := w[&"gigantic"] * n * n > w[&"ancient"]
			check(more, "a %dx%d giant gives more than an ancient tree (§5)" % [n, n])
	# A felled tree or a fallen log still has wood left (§5).
	check(0.0 < w[&"felled"], "a felled tree has wood left (§5)")
	check(0.0 < w[&"felled_gigantic"], "a felled giant has wood left (§5)")
	check(w[&"felled_gigantic"] < w[&"gigantic"], "a felled giant gives less per tile than a standing one (§5)")


## GenContext's seeded helpers. Every stage draws from them, so a change here
## changes every map: they are worth checking on their own, away from a map.
func _test_context() -> void:
	var c := GenContext.new(7, 2, "temperate")
	check(c.m != null and c.m.size == Config.map_size(2), "a 2 player context starts on a %dx%d map" % [Config.map_size(2), Config.map_size(2)])
	check(c.m.map_type == "temperate" and c.type == MapTypeData.find(&"temperate"), "with its map type's settings")
	check(GenContext.new(7, 99, "temperate").players == Config.MAX_PLAYERS, "more players than %d are clamped" % Config.MAX_PLAYERS)
	var fallback := GenContext.new(7, 1, "nonsense").type_key
	check(fallback == MapTypeData.first(), "and an unknown map type falls back to the default type")
	check(MapTypeData.ids().all(func(t: StringName) -> bool: return PieceMaterialData.exists(StringName(MapTypeData.find(t).piece_material))), "every map type builds its villages of a material in data/piece_materials/")

	# pick(): weighted, only ever a key it was given, never one weighted 0.
	var weights := {"a": 3.0, "b": 1.0, "c": 0.0}
	var seen := {}
	for n in 2000:
		var k := c.pick(weights)
		seen[k] = int(seen.get(k, 0)) + 1
	check(seen.keys().all(func(k: Variant) -> bool: return weights.has(k)), "pick() only returns keys it was given (%s)" % ", ".join(PackedStringArray(seen.keys())))
	check(not seen.has("c"), "and never one weighted 0")
	var share := float(seen.get("a", 0)) / 2000.0
	check(share > 0.70 and share < 0.80, "weight 3 against 1 comes up %.0f%% of the time" % (share * 100.0))
	check(c.pick({}) == "", "an empty table gives an empty string")

	# count_in(): inside its range, scaled.
	var lo := 999
	var hi := -1
	for n in 2000:
		var v := c.count_in(Vector2i(3, 7))
		lo = mini(lo, v)
		hi = maxi(hi, v)
	check(lo == 3 and hi == 7, "count_in((3, 7)) stays in 3..7 and uses all of it (saw %d..%d)" % [lo, hi])
	check(c.count_in(Vector2i(0, 0)) == 0, "count_in((0, 0)) is 0")
	var scaled := c.count_in(Vector2i(10, 10), 2.0)
	check(scaled == 20 or scaled == 21, "and a scale of 2 doubles it (%d)" % scaled)

	# shuffle(): a permutation, the same one for the same seed.
	var a := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
	var b := a.duplicate()
	GenContext.new(99, 1, "temperate").shuffle(a)
	GenContext.new(99, 1, "temperate").shuffle(b)
	check(a == b, "shuffle() gives the same order for the same seed")
	check(a != [0, 1, 2, 3, 4, 5, 6, 7, 8, 9], "and does move things (%s)" % str(a))
	var back := a.duplicate()
	back.sort()
	check(back == [0, 1, 2, 3, 4, 5, 6, 7, 8, 9], "and keeps every element (it is a permutation)")

	# distance_to(): plain breadth-first steps, no terrain in the way.
	var d4 := c.distance_to(func(t: Vector2i) -> bool: return t == Vector2i.ZERO)
	var d8 := c.distance_to(func(t: Vector2i) -> bool: return t == Vector2i.ZERO, true)
	var ok4 := true
	var ok8 := true
	for y in range(0, c.m.size, 7):
		for x in range(0, c.m.size, 7):
			ok4 = ok4 and d4[c.i(Vector2i(x, y))] == x + y
			ok8 = ok8 and d8[c.i(Vector2i(x, y))] == maxi(x, y)
	check(ok4, "distance_to() counts 4 direction steps to the nearest source")
	check(ok8, "and 8 direction steps with `diagonal`")
	var none := c.distance_to(func(_t: Vector2i) -> bool: return false)
	check(none[0] > c.m.size * c.m.size, "with no source at all every tile stays far away")


# --- MapData ------------------------------------------------------------------------------------

## What MapData promises about its tiles, and the save format co-op sends.
func _test_map_data() -> void:
	var m := MapGenerator.generate(20260101, 2, "coast")
	check(m != null and m.size == Config.map_size(2), "generate() gives a map of the size its player count asks for")
	check(m.seed_value == 20260101, "that remembers the seed it was asked for, not the one a retry used")
	check(m.map_type == "coast", "and its map type")

	# index() and the terrain helpers, over every tile.
	var bad_index := Vector2i(-1, -1)
	var bad_pass := Vector2i(-1, -1)
	var bad_zone := Vector2i(-1, -1)
	var slowest := 1.0
	for y in m.size:
		for x in m.size:
			var t := Vector2i(x, y)
			if m.index(t) != y * m.size + x and bad_index.x < 0:
				bad_index = t
			var v := m.get_terrain(t)
			var passable := v != LegacyMap.Terrain.FOREST and v != LegacyMap.Terrain.MOUNTAIN \
				and v != LegacyMap.Terrain.WATER and v != LegacyMap.Terrain.LAVA
			if m.is_passable(t) != passable and bad_pass.x < 0:
				bad_pass = t
			if not ZoneData.exists(m.zone(t)) and bad_zone.x < 0:
				bad_zone = t
			slowest = minf(slowest, m.walk_factor(t))
	check(bad_index.x < 0, "index() runs row by row over every tile")
	check(bad_pass.x < 0, "is_passable() lets through exactly what the terrain allows")
	check(bad_zone.x < 0, "every tile has a zone the game knows")
	check(slowest > 0.0 and slowest <= 1.0, "and a walking factor in 0..1 (slowest %.2f)" % slowest)
	check(not m.in_bounds(Vector2i(-1, 0)) and not m.in_bounds(Vector2i(m.size, 0)) and not m.in_bounds(Vector2i(0, m.size)), "in_bounds() stops at the edges")
	check(not m.is_passable(Vector2i(-1, 0)) and not m.is_road(Vector2i(-1, 0)) and not m.is_water(Vector2i(-1, 0)) and not m.is_mountain(Vector2i(-1, 0)), "and the tile helpers all say no outside the map")
	check(m.is_edge(Vector2i(0, 5)) and m.is_edge(Vector2i(m.size - 1, 5)) and not m.is_edge(Vector2i(1, 5)), "is_edge() is the outermost ring")
	check(m.count_terrain(LegacyMap.Terrain.ROAD) == _count_terrain(m, LegacyMap.Terrain.ROAD),
			"count_terrain() counts what is on the map")
	var rect := MapData.rect_tiles(Rect2i(2, 3, 4, 5))
	check(rect.size() == 20 and rect[0] == Vector2i(2, 3) and rect[19] == Vector2i(5, 7), "rect_tiles() walks the whole rect, row by row")
	var nb := MapData.neighbors4(Vector2i(5, 5))
	check(nb.size() == 4 and not nb.has(Vector2i(5, 5)) and nb.has(Vector2i(6, 5)) and nb.has(Vector2i(5, 4)), "neighbors4() gives the 4 tiles around one")

	# village_at() and in_village() are asked the same question in two ways.
	var mismatch := Vector2i(-1, -1)
	for y in m.size:
		for x in m.size:
			var t := Vector2i(x, y)
			if (m.village_at(t) >= 0) != m.in_village(t) and mismatch.x < 0:
				mismatch = t
	check(mismatch.x < 0, "village_at() and in_village() agree on every tile")

	# The save format: what the host sends comes back the same.
	var copy := MapData.from_bytes(m.to_bytes())
	var lost: Array[String] = []
	for f in SAVED_FIELDS:
		if var_to_bytes(copy.get(f)) != var_to_bytes(m.get(f)):
			lost.append(f)
	for i in m.villages.size():
		for key in VILLAGE_KEYS:
			if var_to_bytes(copy.villages[i].get(key)) != var_to_bytes(m.villages[i].get(key)):
				lost.append("village %d's %s" % [i, key])
	check(lost.is_empty(), "every saved field survives to_bytes()/from_bytes() (lost: %s)" % ", ".join(lost))
	check(copy.fords == m.fords and copy.bridge_grounds == m.bridge_grounds, "and the crossings are derived again")
	check(copy.to_bytes() == m.to_bytes(), "and the map that comes back saves to the same bytes again")
	var known := SAVED_FIELDS.duplicate()
	known.append_array(RUNTIME_FIELDS)
	known.append_array(DERIVED_FIELDS)
	known.append("villages")
	var unknown: Array[String] = []
	for p in copy.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE and not known.has(str(p["name"])):
			unknown.append(str(p["name"]))
	check(unknown.is_empty(), (
		"every field of MapData is either saved, derived or runtime only (new: %s -- put it in "
		+ "to_bytes()/from_bytes() too, or co-op clients get a different map)"
	) % ", ".join(unknown))


# --- the map model's layers -------------------------------------------------------------------

## MapModelChecks on small hand-built maps (tests/map_model_cases.gd): each
## breaking one rule gives exactly that rule, one of what the rules allow gives
## none. And coral lies only under shallow salt water (§4), the one ground the
## doc ties to a fluid; the fields naming it name a fluid and a depth.
func _test_model_checks() -> void:
	for case: Array in ModelCases.run():
		check(case[0], "MapModelChecks: " + str(case[1]))
	for case: Array in LayerRules.buildable_cases():
		check(case[0], "MapData.buildable_at: " + str(case[1]))
	for id in GroundData.ids():
		var g := GroundData.find(id)
		if g.only_under_fluid != &"":
			var named := FluidData.exists(g.only_under_fluid) and g.only_under_depth in FluidData.DEPTHS
			check(named, "ground %s: lies only under a fluid and depth that exist" % id)
	var coral := GroundData.find(&"coral")
	check(coral.only_under_fluid == &"salt_water" and coral.only_under_depth == &"shallow",
		"coral lies only under shallow salt water (§4)")


## LegacyMap fills the map model's layers from the old fields
## (docs/map-model-design.md §15.2): its tables name only kinds that exist, and
## every generated map of every map type (by name, the Frozen too, though it is
## out of random) keeps every model rule (MapModelChecks) and LegacyMap's own
## promises, with the same layers from the same map. The rules the bots only
## report for now (MapModelChecks.REPORTED_ONLY) are printed.
func _test_layers() -> void:
	_test_legacy_tables()
	var reports: Array[String] = []
	check(MapTypeData.keys().has("frozen"), "the Frozen is among the map types checked")
	for type in MapTypeData.keys():
		for spec: Array in [[1, 75], [2, 100]]:
			var m := MapGenerator.generate(808 + int(spec[1]), int(spec[0]), type, int(spec[1]))
			var what := "%s %dx%d" % [type, spec[1], spec[1]]
			for line: String in _check_layers(m, what):
				reports.append("%s: %s" % [what, line])
	var report := "; ".join(reports) if not reports.is_empty() else "none"
	print("  REPORT model rules generated maps break, not asserted yet: %s" % report)


## LegacyMap's tables name only kinds and arts that exist, and every zone.
func _test_legacy_tables() -> void:
	var missing: Array[String] = []
	for z in ZoneData.keys():
		if not LegacyMap.ZONE_GROUNDS.has(StringName(z)) or not LegacyMap.ZONE_DEAD_SPECIES.has(StringName(z)):
			missing.append("zone %s has no ground or dead species" % z)
	for id: StringName in LegacyMap.ZONE_GROUNDS.values() + [LegacyMap.BEACH_GROUND]:
		if not GroundData.exists(id):
			missing.append("ground " + id)
	var plant_tables: Array[Dictionary] = [
		LegacyMap.ZONE_LOW_PLANTS, LegacyMap.ZONE_DEAD_SPECIES, LegacyMap.TREE_ARTS, LegacyMap.LOW_PLANT_ARTS,
	]
	for table in plant_tables:
		for id: StringName in table.values():
			if not PlantData.exists(id):
				missing.append("plant " + id)
	for id: StringName in LegacyMap.ZONE_DEAD_SPECIES.values() + LegacyMap.TREE_ARTS.values():
		if PlantData.exists(id) and not PlantData.find(id).is_tree:
			missing.append("tree %s is no tree" % id)
	for id: StringName in LegacyMap.DECORATION_ARTS.values():
		if not DecorationData.exists(id):
			missing.append("decoration " + id)
	for id: StringName in LegacyMap.STRUCTURE_ARTS.values() + [LegacyMap.VOLCANO]:
		if not StructureData.exists(id):
			missing.append("structure " + id)
	for id: StringName in [LegacyMap.WATER, LegacyMap.LAVA]:
		if not FluidData.exists(id):
			missing.append("fluid " + id)
	var tables := "LegacyMap's tables name only kinds that exist, a ground and a dead species for every zone"
	check(missing.is_empty(), "%s (%s)" % [tables, ", ".join(missing)])
	var arts: Array[String] = []
	arts.assign(
		LegacyMap.TREE_ARTS.keys() + LegacyMap.DEAD_TREE_ARTS + LegacyMap.DECORATION_ARTS.keys()
		+ LegacyMap.LOW_PLANT_ARTS.keys() + LegacyMap.STRUCTURE_ARTS.keys() + [LegacyMap.VOLCANO_ART]
	)
	var unknown_arts := arts.filter(func(a: String) -> bool: return not ArtManifest.SPRITES.has(a))
	check(unknown_arts.is_empty(), "and only old arts that exist (%s)" % str(unknown_arts))


## Generated map `m`'s layers (`what` names it): every model rule but those
## only reported (returned, one line per rule), LegacyMap's own promises, the
## same layers again.
func _check_layers(m: LegacyMap, what: String) -> Array[String]:
	var found := LayerRules.model_problems(m)
	var broken: Array[String] = found[0]
	check(broken.is_empty(), "%s: keeps every rule of the map model (%s)" % [what, "; ".join(broken)])
	if not broken.is_empty():
		return found[1]
	var promises := LayerRules.conversion_problems(m)
	var kept := "variants within their kinds, no named one but forest floors on old forest tiles"
	check(promises.is_empty(), "%s: %s (%s)" % [what, kept, "; ".join(promises)])
	var unconverted := m.unconverted_arts()
	check(unconverted.is_empty(), "%s: every old prop and decoration converts (%s)" % [what, str(unconverted)])
	var before := LayerRules.layers_of(m)
	m.fill()
	check(LayerRules.layers_of(m) == before, "%s: converting the same map again gives the same layers" % what)
	var packed := MapData.from_bytes(m.to_bytes())
	check(LayerRules.layers_of(packed) == before, "%s: and so does the packed map (saves, co-op, title maps)" % what)
	var forest := 0
	var trees := 0
	for k in m.size * m.size:
		forest += 1 if m.terrain[k] == LegacyMap.Terrain.FOREST else 0
		trees += 1 if m.plants[k] != MapData.EMPTY and PlantData.at(m.plants[k]).is_tree else 0
	check(trees == forest, "%s: the woods are trees, the ash land's charred stumps too (%d trees, %d forest)" % [
		what, trees, forest])
	var moving := LayerRules.movement_problems(m)
	check(moving.is_empty(), "%s: walkable as the old terrain, fords and bridges as §2 says (%s)" % [
		what, "; ".join(moving)])
	var asked := LayerRules.query_problems(m)
	var same := "building, trees, roads and crossings read from the layers as from the old fields"
	check(asked.is_empty(), "%s: %s (%s)" % [what, same, "; ".join(asked)])
	var lists := LayerRules.list_problems(m)
	check(lists.is_empty(), "%s: spawns and buildings as the old fields say (%s)" % [what, "; ".join(lists)])
	var looks := LayerRules.look_problems(m)
	check(looks.is_empty(), "%s: drawn from the layers, bridges in their ends' look (%s)" % [what, "; ".join(looks)])
	var mountains := m.count_terrain(LegacyMap.Terrain.MOUNTAIN)
	var high := m.levels.count(MapData.LEVEL_OFFSET + 2)
	check(high == mountains, "%s: mountains are +2 (%d of %d)" % [what, high, mountains])
	var roads := m.count_terrain(LegacyMap.Terrain.ROAD)
	check(m.roads.count(1) == roads, "%s: road tiles are road (%d of %d)" % [what, m.roads.count(1), roads])
	_check_lava_rim(m, what)
	return found[1]


## Old lava (crossings over it too) is lava, shallow exactly where one of the
## tile's four sides on the map holds no lava, deep elsewhere.
func _check_lava_rim(m: LegacyMap, what: String) -> void:
	var old_lava := {}
	for y in m.size:
		for x in m.size:
			var t := Vector2i(x, y)
			var crossing: Array = m.crossings.get(t, [])
			var under_lava := not crossing.is_empty() and int(crossing[1]) == LegacyMap.Terrain.LAVA
			if m.get_terrain(t) == LegacyMap.Terrain.LAVA or under_lava:
				old_lava[t] = true
	var lava := FluidData.find(LegacyMap.LAVA)
	var shallow := FluidData.DEPTHS.find(LegacyMap.SHALLOW)
	var deep := FluidData.DEPTHS.find(LegacyMap.DEEP)
	var bad := Vector2i(-1, -1)
	var rim := 0
	for t: Vector2i in old_lava:
		var open := false
		for nb in MapData.neighbors4(t):
			open = open or (m.in_bounds(nb) and not old_lava.has(nb))
		rim += 1 if open else 0
		var want := shallow if open else deep
		if (m.fluid_at(t) != lava or m.fluid_depth_at(t) != want) and bad.x < 0:
			bad = t
	check(bad.x < 0, "%s: lava is shallow on its rim, deep inside (%d lava tiles, %d rim; first wrong at %s)" % [
		what, old_lava.size(), rim, str(bad)])


# --- moving on the layers -------------------------------------------------------------------------

## The moving queries' rules on a small hand-built map (docs/map-model-design.md
## §2, §5, §6): what blocks, what slows, fords and bridges. Its kinds are picked
## from the tables by their fields; skipped if a table has none such.
func _test_movement_rules() -> void:
	var firm := _first_of(GroundData.count(), func(i: int) -> bool:
		return GroundData.at(i).firm_bed and is_equal_approx(GroundData.at(i).walk, 1.0))
	var soft := _first_of(GroundData.count(), func(i: int) -> bool:
		return not GroundData.at(i).firm_bed and is_equal_approx(GroundData.at(i).walk, 1.0))
	var slow_ground := _first_of(GroundData.count(), func(i: int) -> bool: return GroundData.at(i).walk < 1.0)
	var tree := _first_of(PlantData.count(), func(i: int) -> bool: return PlantData.at(i).is_tree)
	var slow_plant := _first_of(PlantData.count(), func(i: int) -> bool:
		return not PlantData.at(i).is_tree and PlantData.at(i).walk < 1.0)
	var blocking := _first_of(StructureData.count(), func(i: int) -> bool: return StructureData.at(i).blocks)
	var open := _first_of(StructureData.count(), func(i: int) -> bool: return not StructureData.at(i).blocks)
	var water := _first_of(FluidData.count(), func(i: int) -> bool:
		var f := FluidData.at(i)
		var wadable := f.shallow_passable and f.shallow_walk < 1.0 and not f.deep_passable
		return f.is_water() and wadable and f.has_monsters(FluidData.DEEP))
	var lava := _first_of(FluidData.count(), func(i: int) -> bool: return FluidData.at(i).burns)
	var kinds := [firm, soft, slow_ground, tree, slow_plant, blocking, open, water, lava]
	if kinds.has(-1):
		print("  skip the moving rules: a table has no kind to show one (%s)" % str(kinds))
		return
	var m := MapData.new(12)
	m.grounds.fill(soft)
	var tiles := {}
	var at := func(name: String, x: int, y: int) -> int:
		tiles[name] = Vector2i(x, y)
		return m.index(Vector2i(x, y))
	m.plants[at.call("grown tree", 1, 1)] = tree
	m.plant_stages[m.index(tiles["grown tree"])] = PlantData.stage_index(&"grown")
	m.plants[at.call("sapling", 2, 1)] = tree
	m.plant_stages[m.index(tiles["sapling"])] = PlantData.stage_index(&"sapling")
	m.plants[at.call("slow plant", 3, 1)] = slow_plant
	m.structures[at.call("blocking", 4, 1)] = blocking
	m.structures[at.call("open", 5, 1)] = open
	m.levels[at.call("mountain", 6, 1)] = MapData.LEVEL_OFFSET + 2
	m.grounds[at.call("slow ground", 7, 1)] = slow_ground
	var deep := FluidData.DEEP
	var shallow := FluidData.SHALLOW
	m.fluids[at.call("deep water", 1, 3)] = water
	m.fluid_depths[m.index(tiles["deep water"])] = deep
	m.fluids[at.call("shallow water", 2, 3)] = water
	m.fluid_depths[m.index(tiles["shallow water"])] = shallow
	m.fluids[at.call("shallow lava", 3, 3)] = lava
	m.fluid_depths[m.index(tiles["shallow lava"])] = shallow
	# Crossings, each run along a row: a ford on a firm bed; a run of firm and
	# soft beds (a bridge all the way); a bridge over deep water.
	for x in [1, 2]:
		var k: int = at.call("ford %d" % x, x, 5)
		m.grounds[k] = firm
		m.fluids[k] = water
		m.fluid_depths[k] = shallow
		m.roads[k] = 1
	for x in [1, 2, 3]:
		var k: int = at.call("mixed %d" % x, x, 7)
		m.grounds[k] = firm if x != 2 else soft
		m.fluids[k] = water
		m.fluid_depths[k] = shallow
		m.roads[k] = 1
	var bk: int = at.call("bridge", 1, 9)
	m.fluids[bk] = water
	m.fluid_depths[bk] = deep
	m.roads[bk] = 1
	var lk: int = at.call("lava ford?", 3, 9)
	m.grounds[lk] = firm
	m.fluids[lk] = lava
	m.fluid_depths[lk] = shallow
	m.roads[lk] = 1
	m.derive_crossings()
	var t: Dictionary = tiles
	var p := func(name: String) -> bool: return m.is_passable(t[name])
	var w := func(name: String) -> float: return m.walk_factor(t[name])
	check(not p.call("grown tree") and p.call("sapling"), "a grown tree blocks the way, a sapling doesn't (§5)")
	check(not p.call("blocking") and p.call("open"), "a structure blocks unless its kind says it doesn't (§4.2)")
	check(not p.call("mountain"), "a mountain (+2) blocks")
	var plant_walk := PlantData.at(slow_plant).walk
	var plant_slows: bool = p.call("slow plant") and is_equal_approx(w.call("slow plant"), plant_walk)
	check(plant_slows, "a low plant slows by its own walk")
	check(is_equal_approx(w.call("slow ground"), GroundData.at(slow_ground).walk), "a slow ground slows off the road")
	var wade := FluidData.at(water).shallow_walk
	var waded: bool = p.call("shallow water") and is_equal_approx(w.call("shallow water"), wade)
	check(not p.call("deep water") and waded, "deep water blocks; shallow water is waded at its shallow walk")
	check(not p.call("shallow lava"), "a burning fluid blocks even where shallow (§6)")
	var ford := func(n: String) -> bool: return m.crossing_is_ford(t[n]) and is_equal_approx(w.call(n), wade)
	var bridge := func(n: String) -> bool: return not m.crossing_is_ford(t[n]) and is_equal_approx(w.call(n), 1.0)
	var fords := ["ford 1", "ford 2"].all(ford)
	check(fords and p.call("ford 1"), "road over shallow water on a firm bed is a ford, waded at its shallow walk")
	var mixed := ["mixed 1", "mixed 2", "mixed 3"].all(bridge)
	check(mixed and p.call("mixed 1"), "a run with one soft bed is a bridge all the way, at full speed (§2)")
	check(p.call("bridge") and bridge.call("bridge"), "road over deep water is a bridge: walkable at full speed")
	var lava_bridge: bool = p.call("lava ford?") and not m.crossing_is_ford(t["lava ford?"])
	check(lava_bridge, "road over a burning fluid is a bridge, never a ford, even shallow on a firm bed")
	var b: Vector2i = t["bridge"]
	var f: Vector2i = t["ford 1"]
	var under := m.is_bridge(b) and m.is_wet(b) and m.is_deep_water(b)
	var land := not m.is_deep(b) and not m.in_water(b)
	check(under and land, "a bridge: water monsters pass under it, never come up there; on it is land")
	check(not m.is_bridge(f) and m.in_water(f) and m.is_wet(f) and not m.is_water(f), "a ford: in the water, no bridge")
	var dw: Vector2i = t["deep water"]
	var sl: Vector2i = t["shallow lava"]
	check(m.is_deep(dw) and m.is_water(dw), "deep water is where water monsters dive")
	check(not m.is_wet(sl) and not m.is_water(sl), "a burning fluid is no water")


## A farm's soil (docs/map-model-design.md §4.1): it yields by the mean fertility of its tiles, needs
## Config.FARM_FERTILE_TILES_MIN fertile ones, gets the water bonus only beside fresh water, and its
## placement highlight goes by Config.FARM_FERTILITY_GOOD / POOR.
func _test_farm_rules() -> void:
	var fertile := func(i: int) -> bool: return GroundData.at(i).buildable and GroundData.at(i).fertility > 0.0
	var rich := _first_of(GroundData.count(), fertile)
	var poorer := _first_of(GroundData.count(), func(i: int) -> bool:
		return fertile.call(i) and GroundData.at(i).fertility < GroundData.at(rich).fertility)
	var barren := _first_of(GroundData.count(), func(i: int) -> bool:
		return GroundData.at(i).buildable and GroundData.at(i).fertility == 0.0)
	var fresh := _first_of(FluidData.count(), func(i: int) -> bool: return FluidData.at(i).fresh)
	var salt := _first_of(FluidData.count(), func(i: int) -> bool:
		return FluidData.at(i).is_water() and not FluidData.at(i).fresh)
	var other := _first_of(FluidData.count(), func(i: int) -> bool: return not FluidData.at(i).is_water())
	var kinds := [rich, poorer, barren, fresh, salt, other]
	if kinds.has(-1):
		print("  skip the farm rules: a table has no kind to show one (%s)" % str(kinds))
		return
	var m := MapData.new(10)
	var foot := Building.footprint(Vector2i(4, 4), BuildingData.find(&"farm").size)
	var f_rich := GroundData.at(rich).fertility
	var refused_right := true
	var mean_right := true
	for k in foot.size() + 1:
		m.grounds.fill(rich)
		for j in k:
			m.grounds[m.index(foot[j])] = barren
		var fertile_tiles := foot.size() - k
		var allowed := Farm.soil_error(m, foot) == ""
		refused_right = refused_right and allowed == (fertile_tiles >= Config.FARM_FERTILE_TILES_MIN)
		mean_right = mean_right and is_equal_approx(Farm.fertility(m, foot), f_rich * fertile_tiles / foot.size())
	check(refused_right, "a farm is refused with fewer than FARM_FERTILE_TILES_MIN fertile tiles, never with as many")
	check(mean_right, "a farm's fertility is the mean of its tiles' grounds, barren ones counting 0")
	m.grounds.fill(rich)
	m.grounds[m.index(foot[0])] = poorer
	var mixed := (f_rich * (foot.size() - 1) + GroundData.at(poorer).fertility) / foot.size()
	check(is_equal_approx(Farm.fertility(m, foot), mixed), "a poorer ground lowers the mean by its own fertility")
	var bonus := func(fluid: int) -> float:
		m.fluids.fill(MapData.EMPTY)
		var beside := foot[0] + Vector2i(-1, 0)
		if fluid >= 0:
			m.fluids[m.index(beside)] = fluid
			m.fluid_depths[m.index(beside)] = FluidData.SHALLOW
		return Farm.water_bonus(m, foot)
	check(is_equal_approx(bonus.call(fresh), Config.FARM_WATER_BONUS), "fresh water beside a farm: FARM_WATER_BONUS")
	var dry: bool = bonus.call(-1) == 0.0 and bonus.call(salt) == 0.0 and bonus.call(other) == 0.0
	check(dry, "no water bonus without fresh water: none for salt water or any other fluid (§4.1)")
	var good := Config.FARM_FERTILITY_GOOD
	var poor := Config.FARM_FERTILITY_POOR
	var colours := [
		WorldOverlay.farm_color(good), WorldOverlay.farm_color(good - 0.01),
		WorldOverlay.farm_color(poor), WorldOverlay.farm_color(poor - 0.01),
	]
	var expected := [WorldOverlay.OK_COLOR, WorldOverlay.FAIR_COLOR, WorldOverlay.FAIR_COLOR, WorldOverlay.POOR_COLOR]
	check(colours == expected, "farm highlight: good from FARM_FERTILITY_GOOD, fair below, poor below the POOR one")
	var distinct := {}
	for c: Color in [WorldOverlay.OK_COLOR, WorldOverlay.FAIR_COLOR, WorldOverlay.POOR_COLOR, WorldOverlay.BAD_COLOR]:
		distinct[c] = true
	check(distinct.size() == 4, "the highlight's good, fair, poor and refused colours differ")


## The first index below `count` that `pick` takes, -1 if none.
func _first_of(count: int, pick: Callable) -> int:
	for i in count:
		if pick.call(i):
			return i
	return -1


# --- determinism --------------------------------------------------------------------------------

## A seed has to give the same map every time: the title screen's baked maps
## (data/title_maps/) and tools/map_shot.sh both rely on it.
func _test_determinism() -> void:
	for type in MapTypeData.random_keys():
		var a := MapGenerator.generate(555, 2, type)
		var b := MapGenerator.generate(555, 2, type)
		check(a.to_bytes() == b.to_bytes(), "%s: the same seed gives the same map twice" % type)
		check(MapGenerator.generate(556, 2, type).to_bytes() != a.to_bytes(), "%s: and the next seed a different one" % type)


# --- pathing on a generated map -------------------------------------------------------------------

## Pathing is built from the map alone, so it can be checked here, with no
## World around it: what the generator calls passable is what units walk on.
func _test_pathing() -> void:
	var m := MapGenerator.generate(31337, 2, "highlands")
	var p := Pathing.new(m)
	var bad := Vector2i(-1, -1)
	var walkable := 0
	for y in m.size:
		for x in m.size:
			var t := Vector2i(x, y)
			if p.is_walkable(t) != m.is_passable(t) and bad.x < 0:
				bad = t
			walkable += 1 if p.is_walkable(t) else 0
	check(bad.x < 0, "pathing walks exactly the tiles the map calls passable (%d of %d)" % [walkable, m.size * m.size])

	var centre: Vector2i = m.villages[0]["center"]
	check(p.is_walkable(centre), "the village centre is walkable")
	var unreachable: Array[String] = []
	for i in m.villages.size():
		var v: Dictionary = m.villages[i]
		for g: Vector2i in v["gates"]:
			if not p.can_reach(v["center"], g):
				unreachable.append("village %d's gate %s" % [i, str(g)])
		if not p.can_reach(centre, v["center"]):
			unreachable.append("village %d from village 0" % i)
	check(unreachable.is_empty(), "every village reaches its own gates and all the others (%s)" % ", ".join(unreachable))

	var field := p.reach_from(centre)
	var reached := 0
	for i in field.size():
		reached += 1 if field[i] < Pathing.UNREACHABLE else 0
	check(reached > walkable / 2, "%.0f%% of the walkable tiles can be walked to from the village" % (100.0 * reached / maxi(1, walkable)))

	var gate: Vector2i = m.villages[0]["gates"][0]
	var path := p.find_path(centre, gate)
	var steps_ok := not path.is_empty() and Vector2i(path[path.size() - 1]) == gate
	for k in range(1, path.size()):
		var step := Vector2i(path[k]) - Vector2i(path[k - 1])
		steps_ok = steps_ok and p.is_walkable(Vector2i(path[k])) and absi(step.x) <= 1 and absi(step.y) <= 1 and step != Vector2i.ZERO
	check(steps_ok, "a path from the village centre to a gate steps one tile at a time (%d steps)" % path.size())
	check(p.find_path(centre, Vector2i(-5, -5)).is_empty(), "and there is no path to a tile outside the map")
	check(p.is_walkable(p.nearest_walkable(centre)) and p.is_walkable(p.nearest_walkable(Vector2i(0, 0))), "nearest_walkable() gives back a walkable tile")

	var disagree := 0
	for k in 60:
		var t := Vector2i((k * 7919) % m.size, (k * 104729) % m.size)
		if not p.is_walkable(t):
			continue
		if p.can_reach(centre, t) != (not p.find_path(centre, t).is_empty()):
			disagree += 1
	check(disagree == 0, "can_reach() and find_path() say the same thing about 60 sample tiles")


# --- the sweep ----------------------------------------------------------------------------------

## Makes many maps, one attempt each, and collects what came out.
## Every map size (Config.MAP_SIZES; the map editor makes any of them): every
## map type at one village, and the most villages the size holds. Each map
## passes the checks a map file must pass (MapChecks: no errors) and has
## treasures and the unlock sites.
func _test_sizes() -> void:
	var t0 := Time.get_ticks_msec()
	for n in Config.MAP_SIZES:
		var specs: Array = []
		for type in MapTypeData.random_keys():
			specs.append([type, 1])
		var most := int(Config.MAP_SIZE_SLOTS[n])
		if most > 1:
			specs.append(["temperate", most])
		var bad: Array[String] = []
		for s in specs:
			var m := MapGenerator.generate(1000 + n, int(s[1]), str(s[0]), n)
			var errs := MapChecks.errors(MapChecks.run(m)).map(func(p: Dictionary) -> String: return p["text"])
			var treasures := m.objects.filter(func(o: Dictionary) -> bool: return o["kind"] == "treasure").size()
			var sites := {}
			for o in m.objects:
				if o["kind"] == "unlock":
					sites[o["site"]] = true
			if m.size != n or not errs.is_empty() or treasures < m.villages.size() or sites.size() < UnlockSiteData.ids().size():
				bad.append("%s/%d: size %d, %d treasures, %d sites, %s" % [s[0], s[1], m.size, treasures, sites.size(), str(errs.slice(0, 2))])
		check(bad.is_empty(), "%dx%d maps (every type at 1 village%s): playable, with treasures and every unlock site %s" % [n, n, (", and %d" % most) if most > 1 else "", "; ".join(bad)])
	print("  (sizes: %.1f s)" % ((Time.get_ticks_msec() - t0) / 1000.0))


func _sweep() -> void:
	var seeds := maxi(1, int(_env("MAPGEN_SEEDS", "6")))
	var budget := maxi(1000, int(_env("MAPGEN_BUDGET_MS", "240000")))
	var max_fail := clampf(float(_env("MAPGEN_MAX_FAIL_SHARE", "0.25")), 0.0, 1.0)
	var types: Array[String] = []
	for t in _env("MAPGEN_TYPES", "").split(",", false):
		if MapTypeData.exists(StringName(t.strip_edges())):
			types.append(t.strip_edges())
	if types.is_empty():
		types.assign(MapTypeData.random_keys())
	var counts: Array[int] = []
	for s in _env("MAPGEN_PLAYERS", "1,2,4").split(",", false):
		counts.append(clampi(int(s.strip_edges()), 1, Config.MAX_PLAYERS))

	# Seed by seed, so a sweep that runs out of budget still saw every case.
	var t0 := Time.get_ticks_msec()
	var skipped := 0
	for n in seeds:
		for type in types:
			for players in counts:
				if Time.get_ticks_msec() - t0 > budget:
					skipped += 1
					continue
				_one(1000 + n * 7919, players, type)
	check(not rows.is_empty(), "the sweep made %d maps in %d ms" % [rows.size(), Time.get_ticks_msec() - t0])
	if skipped > 0:
		print("  (%d maps left out: the %d ms budget of MAPGEN_BUDGET_MS ran out)" % [skipped, budget])

	# One check per promise the maps broke, so each one reads on its own.
	if faults.is_empty():
		check(true, "all %d maps keep the structure the game relies on" % rows.size())
	for what: String in faults:
		check(false, "%d of %d maps broke it: %s (first on %s)" % [faults[what][0], rows.size(), what, faults[what][1]])

	var missed := 0
	var warned := 0
	var slowest := 0
	var all_cases := {}
	var good_cases := {}
	for r in rows:
		missed += 1 if not (r["hard"] as Array).is_empty() else 0
		warned += 1 if not (r["soft"] as Array).is_empty() else 0
		slowest = maxi(slowest, int(r["ms"]))
		var key := "%s with %d players" % [r["type"], r["players"]]
		all_cases[key] = true
		if (r["hard"] as Array).is_empty():
			good_cases[key] = true
	var share := float(missed) / maxf(1.0, float(rows.size()))
	check(share <= max_fail, "the generator meets its own checks on the first attempt for %.0f%% of seeds (%d of %d missed, %.0f%% allowed; MAP_TRIES = %d hides the rest from players, at the price of making the map again)"
		% [100.0 * (1.0 - share), missed, rows.size(), 100.0 * max_fail, Config.MAP_TRIES])
	var never: Array[String] = []
	for key: String in all_cases:
		if not good_cases.has(key):
			never.append(key)
	check(never.is_empty(), "every map type and player count made at least one map that passed first time (never: %s)" % ", ".join(never))
	check(slowest < 30000, "no single map took longer than 30 s to make (slowest %d ms, %d of %d maps had soft warnings)" % [slowest, warned, rows.size()])
	_report()


## One map: one attempt, no retry, then everything worth knowing about it.
func _one(seed_value: int, players: int, type: String) -> void:
	var c := GenContext.new(seed_value, players, type)
	var t0 := Time.get_ticks_msec()
	MapGenerator.run(c)
	var ms := Time.get_ticks_msec() - t0
	var m := c.m
	var row := {
		"seed": seed_value, "players": players, "type": type, "ms": ms,
		"hard": c.failures.duplicate(), "soft": c.soft.duplicate(),
		"shares": _shares(m), "objects": _objects(m),
	}
	row["faults"] = _structure(m, players, type, seed_value)
	rows.append(row)
	var shares: Dictionary = row["shares"]
	var terrain_bits: Array[String] = []
	for name in TERRAIN_NAMES:
		terrain_bits.append("%s:%.3f" % [name, shares[name]])
	var zone_bits: Array[String] = []
	for z in ZoneData.keys():
		zone_bits.append("%s:%.3f" % [z, shares["zone_" + z]])
	var object_bits: Array[String] = []
	for kind: String in row["objects"]:
		object_bits.append("%s:%d" % [kind, row["objects"][kind]])
	object_bits.sort()
	print("MAPGEN type=%s players=%d seed=%d size=%d ms=%d hard=%d soft=%d faults=%d villages=%d gates=%d spawns=%d links=%d crossings=%d volcanoes=%d props=%d terrain=%s zones=%s objects=%s" % [
		type, players, seed_value, m.size, ms, (row["hard"] as Array).size(), (row["soft"] as Array).size(), row["faults"],
		m.villages.size(), m.gates.size(), _home_spawns(m).size(), m.village_links.size(), m.crossings.size(),
		m.volcanoes.size(), m.props.size(), ",".join(terrain_bits), ",".join(zone_bits), ",".join(object_bits)])
	for why in c.failures:
		print("MAPGEN-FAIL type=%s players=%d seed=%d | %s" % [type, players, seed_value, why])
	for why in c.soft:
		print("MAPGEN-SOFT type=%s players=%d seed=%d | %s" % [type, players, seed_value, why])


## Terrain and zone shares of `m`, by tile.
func _shares(m: LegacyMap) -> Dictionary:
	var area := float(maxi(1, m.size * m.size))
	var out := {}
	for v in TERRAIN_NAMES.size():
		out[TERRAIN_NAMES[v]] = m.count_terrain(v) / area
	var per_zone := PackedInt32Array()
	per_zone.resize(ZoneData.count())
	for i in m.zones.size():
		var z := int(m.zones[i])
		if z >= 0 and z < per_zone.size():
			per_zone[z] += 1
	for z in ZoneData.count():
		out["zone_" + ZoneData.id_at(z)] = per_zone[z] / area
	return out


## How many of each kind of special object `m` has.
func _objects(m: LegacyMap) -> Dictionary:
	var out := {}
	for o in m.objects:
		var kind := str(o.get("kind", "?"))
		out[kind] = int(out.get(kind, 0)) + 1
	return out


## The promises that hold for every map, whatever the generator's own checks
## make of it: no broken enum, nothing outside the map, a village per player,
## the map model's rules (but those only reported, MapModelChecks.REPORTED_ONLY).
## They are collected over the whole sweep and reported once, by kind.
func _structure(m: LegacyMap, players: int, type: String, seed_value: int) -> int:
	var where := "%s, %d players, seed %d" % [type, players, seed_value]
	var n := 0
	var tiles := m.size * m.size
	n += _fault(m.size == Config.map_size(players), "the map has the size its player count asks for", where)
	n += _fault(m.map_type == type, "the map remembers its map type", where)
	n += _fault(m.terrain.size() == tiles and m.zones.size() == tiles and m.slice_of.size() == tiles,
		"terrain, zones and slices cover every tile", where)
	var bad_terrain := 0
	var bad_zone := 0
	var bad_slice := 0
	for i in mini(tiles, mini(m.terrain.size(), mini(m.zones.size(), m.slice_of.size()))):
		bad_terrain += 1 if m.terrain[i] >= TERRAIN_NAMES.size() else 0
		bad_zone += 1 if m.zones[i] >= ZoneData.count() else 0
		bad_slice += 1 if m.slice_of[i] >= players else 0
	n += _fault(bad_terrain == 0, "every tile has a terrain the game knows", where)
	n += _fault(bad_zone == 0, "every tile has a zone the game knows", where)
	n += _fault(bad_slice == 0, "every tile belongs to one of the players' slices", where)
	n += _fault(m.villages.size() == players and m.slices.size() == players, "there is one village and one slice per player", where)
	for v in m.villages:
		var rect: Rect2i = v["rect"]
		n += _fault(m.in_bounds(rect.position) and m.in_bounds(rect.end - Vector2i.ONE), "every village is inside the map", where)
		n += _fault(rect.has_point(v["center"]), "and its centre inside its own walls", where)
		n += _fault(not (v["gates"] as Array).is_empty(), "and has at least one gate", where)
		for g: Vector2i in v["gates"]:
			n += _fault(m.is_road(g), "every gate is a road tile", where)
	var spawns := _home_spawns(m)
	n += _fault(not spawns.is_empty(), "enemies have somewhere to come from", where)
	for t in spawns:
		n += _fault(m.is_edge(t), "and they only ever come in at the map edge", where)
	for o in m.objects:
		n += _fault(m.in_bounds(o["position"]), "every special object sits on a tile of the map", where)
	for t in m.volcanoes:
		n += _fault(m.in_bounds(t), "every volcano sits on a tile of the map", where)
	for t: Vector2i in m.props:
		n += _fault(m.in_bounds(t), "every prop sits on a tile of the map", where)
	for t: Vector2i in m.crossings:
		var under := int((m.crossings[t] as Array)[1])
		n += _fault(m.is_road(t), "every bridge and ford is a road tile", where)
		n += _fault(under in [LegacyMap.Terrain.WATER, LegacyMap.Terrain.SHALLOW, LegacyMap.Terrain.LAVA],
			"and remembers water or lava underneath it", where)
	# The map model's rules (MapModelChecks), asserted on every attempt (not only
	# the map that would be kept) on the layers LegacyMap gives it.
	m.fill()
	for line: String in LayerRules.model_problems(m)[0]:
		n += _fault(false, "the map keeps the map model's rule " + line.get_slice(":", 0), where)
	return n


## Counts a broken promise, and prints the first map that broke it.
func _fault(ok: bool, what: String, where: String) -> int:
	if ok:
		return 0
	if not faults.has(what):
		faults[what] = [0, where]
		print("MAPGEN-FAULT %s | %s" % [where, what])
	faults[what][0] = int(faults[what][0]) + 1
	return 1


# --- the report ---------------------------------------------------------------------------------

## The sweep's numbers as tables, so the log reads on its own. tests/summarize.py
## builds the same thing (and more) out of the MAPGEN lines above.
func _report() -> void:
	var keys: Array[String] = []
	var by_case := {}
	for r in rows:
		var key := "%s %d" % [r["type"], r["players"]]
		if not by_case.has(key):
			by_case[key] = []
			keys.append(key)
		(by_case[key] as Array).append(r)
	print("")
	print("--- map generation: %d maps, one attempt each (no MAP_TRIES retries) ---" % rows.size())
	print("  %-10s %7s %5s %10s %6s %7s %7s %6s" % ["type", "players", "maps", "first try", "soft", "ms p50", "ms p95", "tiles"])
	for key in keys:
		var g: Array = by_case[key]
		var ms: Array = []
		var missed := 0
		var warned := 0
		for r in g:
			ms.append(r["ms"])
			missed += 1 if not (r["hard"] as Array).is_empty() else 0
			warned += 1 if not (r["soft"] as Array).is_empty() else 0
		var parts := key.split(" ")
		print("  %-10s %7s %5d %9.0f%% %6d %7d %7d %6d" % [parts[0], parts[1], g.size(),
			100.0 * (g.size() - missed) / maxi(1, g.size()), warned, _pct(ms, 0.5), _pct(ms, 0.95), int(g[0]["players"])])
	_reasons("what the generator's own checks caught on the first attempt", "hard")
	_reasons("soft warnings (retried once, then the best map is kept)", "soft")
	_makeup()
	if OS.has_environment("GEN_PROFILE"):
		print("  per stage timings are in the lines above, one per attempt (GEN_PROFILE is set)")


## The failure texts of the sweep, numbers taken out, most common first.
func _reasons(title: String, field: String) -> void:
	var digits := RegEx.create_from_string("[0-9]+([.,][0-9]+)?")
	var counts := {}
	var first := {}
	for r in rows:
		for why: String in r[field]:
			var key := digits.sub(why, "#", true)
			counts[key] = int(counts.get(key, 0)) + 1
			if not first.has(key):
				first[key] = "%s, %d players, seed %d" % [r["type"], r["players"], r["seed"]]
	if counts.is_empty():
		print("  %s: none" % title)
		return
	var order: Array = counts.keys()
	order.sort_custom(func(a: Variant, b: Variant) -> bool: return int(counts[a]) > int(counts[b]))
	print("  %s:" % title)
	for key: String in order:
		print("    %4dx  %s  (e.g. %s)" % [counts[key], key, first[key]])


## What the maps are made of and what is on them, per map type.
func _makeup() -> void:
	var types: Array[String] = []
	var by_type := {}
	for r in rows:
		var key: String = r["type"]
		if not by_type.has(key):
			by_type[key] = []
			types.append(key)
		(by_type[key] as Array).append(r)
	print("  what the maps are made of (mean share of their tiles):")
	for key in types:
		var g: Array = by_type[key]
		var terrain_bits: Array[String] = []
		for name in TERRAIN_NAMES:
			var sum := 0.0
			for r in g:
				sum += float((r["shares"] as Dictionary)[name])
			if sum / g.size() >= 0.001:
				terrain_bits.append("%s %.2f" % [name, sum / g.size()])
		var zone_bits: Array[String] = []
		for z in ZoneData.keys():
			var sum := 0.0
			for r in g:
				sum += float((r["shares"] as Dictionary)["zone_" + z])
			if sum / g.size() >= 0.001:
				zone_bits.append("%s %.2f" % [z, sum / g.size()])
		print("    %-10s %s" % [key, ", ".join(terrain_bits)])
		print("    %-10s zones: %s" % ["", ", ".join(zone_bits)])
	print("  what is on them (mean per map):")
	for key in types:
		var g: Array = by_type[key]
		var totals := {}
		for r in g:
			for kind: String in r["objects"]:
				totals[kind] = float(totals.get(kind, 0.0)) + float((r["objects"] as Dictionary)[kind])
		var names: Array = totals.keys()
		names.sort()
		var bits: Array[String] = []
		for kind: String in names:
			bits.append("%s %.1f" % [kind, float(totals[kind]) / g.size()])
		print("    %-10s %s" % [key, ", ".join(bits) if not bits.is_empty() else "nothing"])


# --- small helpers ------------------------------------------------------------------------------

func _env(name: String, fallback: String) -> String:
	var v := OS.get_environment(name)
	return v if v != "" else fallback


## The `q` quantile of `values` (0.5 is the median), nearest rank.
func _pct(values: Array, q: float) -> int:
	if values.is_empty():
		return 0
	var v := values.duplicate()
	v.sort()
	return int(v[clampi(roundi(q * (v.size() - 1)), 0, v.size() - 1)])


func _count_terrain(m: LegacyMap, v: int) -> int:
	var n := 0
	for y in m.size:
		for x in m.size:
			n += 1 if m.get_terrain(Vector2i(x, y)) == v else 0
	return n


## Every village's home spawns: the generator's own output (MapGenerator.run
## leaves the map model's lists to LegacyMap).
static func _home_spawns(m: LegacyMap) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for v in m.villages:
		out.append_array(v["home_spawns"])
	return out
