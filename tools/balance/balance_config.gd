class_name BalanceConfig
extends RefCounted
## The balancing bot's tunables (tools/balance_bot.gd, docs/balance-bot-design.md).
## They tune a tool, not the game, so they live here and not in config.gd; they
## stay dictionaries ("like" inheritance between profiles has no Resource form).
## tools/balance/variant.py changes them as BalanceConfig.<CONST>.<key>.

## The balancing bot (tools/balance_bot.gd, docs/balance-bot-design.md): it
## plays whole single-player games the way a player would and records how far
## it got. Everything it decides on its own (how often, how far it looks, when
## it gives up) is here, the player's choices are in PROFILES.
##   "think_interval":  game seconds between two rounds of decisions;
##   "speed":           Engine.time_scale while it plays (the game's own
##                      fastest speed is 4; higher is quicker but coarser);
##   "max_waves":       a run that survives this many waves stops, "censored"
##                      (the true answer is higher). 0 = never stop;
##   "max_game_seconds", "max_real_seconds": the same, by game / wall clock;
##   "max_wave_seconds": a wave that has run this long without ending (an
##                      enemy that can't be reached, say) ends the run, "stalled";
##   "scan_radius":     tiles around the village centre where it looks for
##                      building spots;
##   "tower_spacing":   towers (and barracks) keep this far from each other;
##   "approach_steps":  road steps from a gate that count as "the approach"
##                      a tower should cover;
##   "queue_slack":     unfinished sites allowed per builder before it stops
##                      placing new ones;
##   "farm_road_gap":   a farm keeps this many tiles from any road (rats)
##                      where it can: a spot closer to one scores
##                      "farm_road_penalty" less (the same as that many tiles
##                      farther from home), so it is used only when no other fits;
##   "farm_yield_weight": tiles farther from home a farm spot may lie per unit
##                      of its yield's share of Config.FARM_RATE (mean fertility
##                      times the fresh-water bonus: Farm.fertility,
##                      Farm.water_bonus);
##   "min_food":        villagers are only recruited while this much food is left;
##   "gold_reserve":    gold it keeps back from upgrades (it still buys
##                      units for empty posts);
##   "sample_interval": game seconds between the army / economy snapshots of
##                      the timeline in the record (the game's own Stats
##                      samples are in the record as well);
##   "track_interval":  game seconds between looks at the enemies on the map;
##   "unit_dps_summon_life": seconds a summoner's elementals count as fighting
##                      in its nominal DPS;
##   "repair_below":    a building of ours below this share of its HP (or
##                      devastated) is repaired, before anything else;
##   "material_window": game seconds over which the foresters' material rate
##                      is measured (a profile's "material_rate");
##   "farm_efficiency": the share of a farm's food rate (Farm.rate: its soil,
##                      water and bonuses) it really brings in (harvest and
##                      carrying time): farms are built until their rates at
##                      this share feed the villagers and the army;
##   "economy_site_patience": game seconds a farm or camp site that is not built
##                      yet holds back the military's new buildings and upgrades
##                      (the game's build queue builds economy sites last);
##   "stuck_site_after": game seconds after which a construction site that no
##                      builder has started is cancelled and its tile avoided
##                      (the building is placed again elsewhere);
##   "farm_patience":  game seconds the bot goes without a farm (no spot) before
##                      it stops holding everything else back for one;
##   "barracks_support": towers and barracks work together: a barracks goes
##                      where towers (the higher the better) shoot over its
##                      fighting ground, towers don't shun a barracks' road,
##                      and towers over a barracks are upgraded first, the
##                      barracks only once every tower has its level (false:
##                      each sort covers the road the other doesn't).
const BOT := {
	"think_interval": 2.0,
	"speed": 4.0,
	"max_waves": 40,
	"max_game_seconds": 14400.0,
	"max_real_seconds": 3000.0,
	"max_wave_seconds": 900.0,
	"scan_radius": 18,
	"tower_spacing": 2.5,
	"approach_steps": 18,
	"queue_slack": 2,
	"farm_road_gap": 2,
	"farm_road_penalty": 30.0,
	"farm_yield_weight": 20.0,
	"repair_below": 0.9,
	"material_window": 180.0,
	"min_food": 20.0,
	"gold_reserve": 0.0,
	"sample_interval": 15.0,
	"track_interval": 0.25,
	"unit_dps_summon_life": 12.0,
	"barracks_support": true,
	"farm_efficiency": 0.75,
	"farm_patience": 240.0,
	"economy_site_patience": 150.0,
	"stuck_site_after": 240.0,
}

## The movement trace (`--moves`, BalanceMoveTrace): every path a unit is given
## goes to the run's trace file; these say when a unit counts as stuck. Never
## part of the game, so not in the config hash.
##   "check_interval": game seconds between two looks at every unit seen so far;
##   "stuck_seconds":  a unit that has not got "stuck_tiles" away from where it
##                     stood this long, while it still has a path to walk or
##                     keeps choosing new ones, is written down as stuck;
##   "stuck_tiles":    how far it has to get to count as moving again (and
##                     closer than this to its path's end, it has arrived);
##   "replans":        this many new paths within "stuck_seconds" without
##                     getting anywhere is "replanning" (going round in
##                     circles, or asking for a way it never finds); fewer, with
##                     a path left, is "halted".
const MOVE_TRACE := {
	"check_interval": 1.0,
	"stuck_seconds": 15.0,
	"stuck_tiles": 1.0,
	"replans": 4,
}

## The economy of the balancing bot's player: the same for every policy
## (tools/balance/balance_economy.gd). In this order of priority: repairs of
## gates, walls and wall towers, a working farm (one that stands, with a farmer
## on it), ruined huts rebuilt, every other repair, villagers, farms and camps.
##   "villagers":      role -> how many it wants (it recruits in "villager_order",
##                      a role's n-th entry is its n-th villager, and only once
##                      there is a workplace for them);
##   "farms":          [[from wave, farms], ...]: farms to build (more while
##                      the food runs out or upkeep outgrows them, see
##                      BOT "farm_efficiency"). There is always one:
##                      with none standing the farm comes before everything
##                      but the walls, and gold buys its material. A farm
##                      without its farmer gets one before any other recruit
##                      (a full village retires its explorer or a second
##                      gatherer to make room);
##   "camps":          [[from wave, camps], ...]: worker camps to build (one
##                      forester each); before wave 1 the camps the schedule
##                      wants come before any new defence building;
##   "material_rate", "max_camps": from wave 1, one more camp while the
##                      foresters bring in less than this much building
##                      material per minute, up to max_camps;
##   "retire_explorer_wave": from this wave the explorer retires, to free a hut
##                      (0 = never);
##   "buy_materials":  buys building material with gold, only for what
##                      can't wait: a repair, a ruined hut, the farm; and food
##                      below "buy_food_below" while the food runs out. At the
##                      marketplace when it sells and is cheaper, else by
##                      emergency trading (Config.EMERGENCY_TRADE_*);
##   "market":         builds a marketplace once the economy is steady: every
##                      farm and camp the schedule wants by now stands and is
##                      worked, nothing waits for material, the food has grown
##                      for "market_steady" s, and wave "market_from_wave" has
##                      come (false: never);
##   "keep_food_s", "keep_materials": what is never sold: this many seconds of
##                      food upkeep (at least "min_food"), this much material
##                      (plus what waits for it); the rest is sold in lots
##                      (MarketData.lot) while a trader works the market;
##   "relic_spare":    a relic on offer is bought with gold beyond this much
##                      (over BOT "gold_reserve" and the next unit);
##                      spare gold is also a reason to keep a trader (he brings
##                      the relics);
##   "trader_swap":    roles a full village lets go (first that has more than
##                      its "trader_keep") to make room for a trader; a trader
##                      with nothing to do for "trader_idle" s is let go again,
##                      and the economy recruits the missing role back.
## A second forester and farm in the first waves, a third forester soon after:
## the economy is what the late game is built on.
const ECONOMY := {
	"villagers": {"builder": 2, "farmer": 3, "forester": 4, "explorer": 1, "gatherer": 2, "miner": 1},
	"villager_order": ["builder", "builder", "forester", "forester", "farmer", "farmer", "gatherer", "forester", "gatherer", "forester", "miner", "farmer"],
	"farms": [[0, 1], [1, 2], [6, 3]],
	"camps": [[0, 1], [1, 2], [3, 3]],
	"max_camps": 4,
	"material_rate": 20.0,
	"retire_explorer_wave": 6,
	"buy_materials": true,
	"buy_food_below": 15.0,
	"market": true,
	"market_from_wave": 3,
	"market_steady": 60.0,
	"keep_food_s": 120.0,
	"keep_materials": 150,
	"relic_spare": 100.0,
	"trader_swap": ["gatherer", "explorer", "forester", "farmer"],
	"trader_keep": {"gatherer": 1, "explorer": 0, "forester": 2, "farmer": 2},
	"trader_idle": 60.0,
}

## The hero of the balancing bot's player: the same for every policy
## (tools/balance/balance_hero.gd). She spends her XP on levels at once.
##   "explore_waves": until this wave she explores between waves, and during
##                      them while no enemy is near the walls (then she trains,
##                      or protects); an awake unlock site a policy's units need
##                      draws her too;
##   "attack_camps":  from this hero level she is sent against known monster
##                      camps (0 = never);
##   "rest_below", "rest_until": below this share of her HP she is sent to rest
##                      (whatever her mode) until she has "rest_until" again;
##   "careful_xp", "careful_rest_below": with this much XP or more she would
##                      lose a lot by being downed (she loses all of it), so she
##                      rests below this higher share instead;
##   "bank_xp_from_level": from this hero level (as shown, 1-20) on, while there
##                      are training grounds and a unit that can still level
##                      up, she stops buying levels and keeps her XP for
##                      training; 0 = she always buys levels. A unit level from
##                      XP is worth more than one more hero level late in the
##                      game, the thought;
##   "train_levels":  a unit goes to the training grounds only when her XP
##                      covers this many of its levels completely (1: one
##                      whole level is enough; 2 is better: fewer trips). She
##                      trains only between waves, only once the unit stands
##                      there, and goes back to her earlier mode when the unit
##                      has gained that many levels (or her XP no longer covers
##                      the next one); the unit goes back to its post.
const HERO := {
	"explore_waves": 4,
	"attack_camps": 0,
	"rest_below": 0.15,
	"rest_until": 0.9,
	"careful_xp": 60,
	"careful_rest_below": 0.4,
	"bank_xp_from_level": 6,
	"train_levels": 2,
}

## The policies the balancing bot plays (--policy=<name>): the military
## differs, and what a policy adds on top of it (research, equipment); the
## economy and the hero are the same for all (see above), but for the hero
## keys a policy overrides. All counts are targets it works towards as
## resources allow:
##   "desc":           what the policy is;
##   "like":           another policy whose keys it takes, overriding some;
##   "research":       researches advancements (tools/balance/balance_research.gd):
##                      "hall_levels" [[from wave, level], ...] the town hall
##                      is upgraded to (once the economy is steady, as for
##                      the marketplace); it picks one of the advancements it
##                      can take now at random, waits until the gold covers it
##                      and "reserve" more (over BOT "gold_reserve" and
##                      the next unit), and picks again after each one and
##                      after each town hall level. Without it the town hall
##                      stays at level 1;
##   "equipment":      equips the hero (tools/balance/balance_items.gd): the
##                      first item for a slot still on its default goes on,
##                      then she keeps what she wears; equipment on offer at
##                      the marketplace for such a slot is bought with gold
##                      beyond "reserve";
##   "hero":           HERO keys this policy plays differently;
##   "towers":         [at start, more per wave, at most] watchtowers;
##   "tower_levels":   [[from wave, level], ...] the level every tower is
##                      upgraded to (wall towers too);
##   "barracks":       [[from wave, count], ...] barracks wanted;
##   "barracks_levels": [[from wave, level], ...] the same for their upgrades;
##   "training":       from this wave on: one training grounds (0 = never);
##   "tower_units":    unit kinds for the towers, in turn (kinds not unlocked
##                      yet are skipped; the first one is the fallback);
##   "wall_units":     the same for the wall towers (they take what the
##                      watchtowers take if empty);
##   "barracks_units": the same for the barracks' benches;
##   "branch":         unit kind -> specialisation it takes as soon as it can
##                      (Config.BRANCH_MIN_LEVEL); a kind not listed keeps levelling.
##                      "any" instead of the table: every specialisation there
##                      is (data/military/) that serves where the unit stands,
##                      the one the village has the fewest of first;
##   "upgrade_order":  which units get gold first: "lowest" level first;
##   "call_early":     calls the next wave as soon as everything is bought and
##                      manned (for the bonus gold; faster games);
##   "cheats":         debug commands run at the start ("unlock": every
##                      unit and role that has to be found, "gold": +1000...).
const PROFILES := {
	"balanced": {
		"desc": "Watchtowers with archers and (once the hero unlocks them) apprentices in turn, then barracks with shield bearers and archers, training grounds and upgrades; crossbowmen, fire mages, warriors. The default player.",
		"towers": [2, 1.0, 12], "tower_levels": [[3, 2], [8, 3]],
		"barracks": [[2, 1], [8, 2]], "barracks_levels": [[4, 2], [9, 3]],
		"training": 3,
		"tower_units": ["archer", "apprentice"], "wall_units": [], "barracks_units": ["shield_bearer", "archer"],
		"branch": {"archer": "crossbowman", "shield_bearer": "warrior", "apprentice": "fire_mage"},
		"upgrade_order": "lowest",
		"call_early": false, "cheats": [],
	},
	"archers": {
		"desc": "Towers only: every wall tower and watchtower gets an archer, tower upgrades, no barracks.",
		"towers": [3, 1.5, 16], "tower_levels": [[2, 2], [6, 3]],
		"barracks": [], "barracks_levels": [],
		"training": 3,
		"tower_units": ["archer"], "wall_units": ["archer"], "barracks_units": [],
		"branch": {"archer": "crossbowman"},
		"upgrade_order": "lowest",
		"call_early": false, "cheats": [],
	},
	"swift": {
		"desc": "Like archers, but every archer becomes a swiftbowman.",
		"towers": [3, 1.5, 16], "tower_levels": [[2, 2], [6, 3]],
		"barracks": [], "barracks_levels": [],
		"training": 3,
		"tower_units": ["archer"], "wall_units": ["archer"], "barracks_units": [],
		"branch": {"archer": "swiftbowman"},
		"upgrade_order": "lowest",
		"call_early": false, "cheats": [],
	},
	"melee": {
		"desc": "Archers on the first towers (the efficient start), then barracks with shield bearers who turn into warriors: tanks that stall enemies inside the towers' ranges (the towers do the damage).",
		"towers": [2, 0.8, 10], "tower_levels": [[3, 2], [8, 3]],
		"barracks": [[2, 1], [5, 2], [9, 3]], "barracks_levels": [[4, 2], [9, 3]],
		"training": 3,
		"tower_units": ["archer"], "wall_units": [], "barracks_units": ["shield_bearer"],
		"branch": {"archer": "crossbowman", "shield_bearer": "warrior"},
		"upgrade_order": "lowest",
		"call_early": false, "cheats": [],
	},
	"mages": {
		"desc": "Apprentices and summoners on the towers (everything unlocked at the start), fire mages and fire summoners.",
		"towers": [3, 1.5, 16], "tower_levels": [[2, 2], [6, 3]],
		"barracks": [], "barracks_levels": [],
		"training": 3,
		"tower_units": ["apprentice", "summoner"], "wall_units": ["apprentice", "summoner"], "barracks_units": [],
		"branch": {"apprentice": "fire_mage", "summoner": "fire_summoner"},
		"upgrade_order": "lowest",
		"call_early": false, "cheats": ["unlock"],
	},
	"holy": {
		"desc": "Acolytes in the barracks and on the towers (unlocked at the start), inquisitors and high priests.",
		"towers": [2, 1.0, 12], "tower_levels": [[3, 2], [8, 3]],
		"barracks": [[1, 1], [6, 2]], "barracks_levels": [[3, 2], [8, 3]],
		"training": 3,
		"tower_units": ["acolyte"], "wall_units": [], "barracks_units": ["acolyte"],
		"branch": {"acolyte": "inquisitor"},
		"upgrade_order": "lowest",
		"call_early": false, "cheats": ["unlock"],
	},
	"death_priests": {
		"desc": "Like holy, but every acolyte becomes a death priest (who can't hurt the unholy).",
		"like": "holy",
		"branch": {"acolyte": "death_priest"},
	},
	"every_unit": {
		"desc": "Every kind of unit (unlocked at the start) on towers and in barracks in turn, and every specialisation, evenly spread.",
		"like": "balanced",
		"tower_units": ["archer", "apprentice", "acolyte", "summoner"],
		"barracks_units": ["shield_bearer", "acolyte", "shield_bearer", "apprentice", "shield_bearer", "archer"],
		"branch": "any",
		"cheats": ["unlock"],
	},
	"research": {
		"desc": "The balanced military, and research at the town hall: it upgrades the hall and takes advancements picked at random.",
		"like": "balanced",
		"research": {"hall_levels": [[3, 2], [7, 3]], "reserve": 40.0},
	},
	"equipment": {
		"desc": "The balanced military, and a better-equipped hero who goes after monster camps for their items and buys equipment at the marketplace.",
		"like": "balanced",
		"equipment": {"reserve": 60.0},
		"hero": {"attack_camps": 5},
	},
}


## Policy `name` with what it takes from the one it is "like" filled in.
static func profile(name: String) -> Dictionary:
	var own: Dictionary = PROFILES[name]
	if not own.has("like"):
		return own
	var out: Dictionary = profile(str(own["like"])).duplicate(true)
	out.merge(own, true)
	return out
