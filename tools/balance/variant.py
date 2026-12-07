#!/usr/bin/env python3
"""Makes a copy of the project with some numbers of scripts/core/config.gd, of
the balancing bot's own tables or of the data files in data/ changed, so a
balance idea can be played by the bot without touching the real ones (docs/balance-bot-design.md §6).

    variant.py --src . --dst /tmp/v1 --set relics/hawkeye.tower_range=0.2 --set 'WAVE_HP_GROWTH*=0.9'
    variant.py --src . --dry --set "military/archer.hp=Vector2(40, 120)"
    variant.py --src . --dry --set BalanceConfig.BOT.speed=2.0

A --set is PATH=VALUE (the literal, put in as written) or PATH*=FACTOR
(multiplies a number, or every number of a flat array). PATH is either
- a table's data file and one of its properties, <table>/<id>.<property>:
  relics/hawkeye.tower_range is the property tower_range of
  data/relics/hawkeye.tres (the names are the data class's fields), and more
  for a resource built into the file: defense_classes/wood_defense.resist.fire
  (a Resistances field; one the file doesn't store yet is added, with its
  class's defaults for the fields not set); an element of a list by its
  index: buildings/gate.hp[1], building_levels/tower.levels[1].cost.materials; or
- a constant of config.gd, then keys of its dictionaries and indexes of its
  arrays, with dots: TREE_CHOP_TIME.tree_oak; an enum key by its value's name:
  EMERGENCY_TRADE_GOLD.FOOD (Economy.Res.FOOD), DIFFICULTY_SPEED_MULTIPLIERS.HARD; or
- the same in another script that holds constants (CONST_FILES), named by its
  class first: BalanceConfig.PROFILES.balanced.training is the balancing
  bot's (tools/balance/balance_config.gd).
A constant whose table has moved to data/ (MIGRATED) or to another script
(MOVED), that was split into others (SPLIT), or a settings bag flattened into
prefixed constants (FLATTENED: FLEE.clear_radius is now FLEE_CLEAR_RADIUS), is
refused with the new path. Exits 1 and says why when a path isn't
found, so a typo never plays as "no change".
"""
import argparse
import re
import shutil
import subprocess
import sys
from pathlib import Path

CONFIG = "scripts/core/config.gd"
# The config.gd tables that are now data files, one per kind, in data/<folder>/
# (docs/data-refactor-plan.md): a path to the old constant is refused.
MIGRATED = {"RELICS": "relics", "DAMAGE_INFO": "damage_categories", "DEFENSE_CLASSES": "defense_classes",
            "ENEMY_FAMILIES": "enemy_families", "LAIR_THEMES": "lair_themes", "MAP_TYPES": "map_types",
            "PIECE_MATERIAL_BY_MAP_TYPE": "map_types", "TREASURES": "treasures", "ATTACKS": "attacks",
            "PIECE_MATERIALS": "piece_materials", "ZONES": "zones", "BRIDGE_STYLES": "zones", "ZONE_ORDER": "zones",
            "UNLOCK_SITES": "unlock_sites", "CIVILIANS": "civilians", "SUMMONS": "summons",
            "ADVANCEMENTS": "advancements", "MILITARY": "military", "ITEMS": "items", "BUILDINGS": "buildings",
            "ENEMIES": "enemies"}
# Scripts other than config.gd whose constants a --set may change, by class name.
CONST_FILES = {"BalanceConfig": "tools/balance/balance_config.gd"}
# Former config.gd constants that are now in one of CONST_FILES: old name -> new path.
MOVED = {"BALANCE_BOT": "BalanceConfig.BOT", "BALANCE_ECONOMY": "BalanceConfig.ECONOMY",
         "BALANCE_HERO": "BalanceConfig.HERO", "BALANCE_PROFILES": "BalanceConfig.PROFILES"}
# Former config.gd constants split into other constants: old name -> what to use.
SPLIT = {"START_RESOURCES": "START_GOLD, START_FOOD, START_MATERIALS",
         "EMERGENCY_TRADE": "EMERGENCY_TRADE_AMOUNT.<FOOD|MATERIALS>, EMERGENCY_TRADE_GOLD.<FOOD|MATERIALS>, "
                            "EMERGENCY_TRADE_BUNDLES",
         "ENEMY_FAMILY_ORDER": "enemy_families/<id>.order",
         "PIECE_MATERIAL_ORDER": "piece_materials/<id>.order",
         "CIVILIAN_ORDER": "civilians/<id>.order",
         # the hero: one data file, data/hero/hero.tres
         "HERO": "hero/hero.<property> (hp and damage: hero/hero.hp_levels, hero/hero.damage_levels)",
         "HERO_LEVELS": "hero/hero.hp_levels, hero/hero.damage_levels, hero/hero.level_costs "
                        "(each a Vector2(level 1, last level))",
         "HERO_MAX_LEVEL": "hero/hero.max_level",
         "HERO_XP_PER_ACTION": "hero/hero.xp_<action> (hero/hero.xp_kill)",
         "HERO_LOOK": "hero/hero.look.<property>",
         # military units: data/military/<kind>.tres (MilitaryData and its subclasses)
         "LOCKED": "military/<kind>.locked, civilians/<role>.locked (which site unlocks it: "
                   "unlock_sites/<id>.unlocks)",
         "TARGETING_BETTER": "military/<kind>.targeting_better, summons/<id>.targeting_better",
         "MILITARY_ORDER": "military/<kind>.recruit and military/<kind>.order",
         "MILITARY_TREE": "military/<kind>.order",
         # the hero's equipment: data/items/<id>.tres (ItemData; list-valued effects became
         # named fields: items/mace.behind_share, items/great_axe.circle_radius, items/net.net_time)
         "ITEM_DEFAULTS": "items/<id>.slot_default",
         # buildings: data/buildings/<kind>.tres (BuildingData and its subclasses), their
         # upgrade levels data/building_levels/<name>.tres (a list: levels[0] is level 1)
         "TOWER_RANGE": "buildings/<tower|wall_tower>.base_range",
         "BUILDING_HP": "buildings/<kind>.hp (a list: buildings/<kind>.hp[0] is level 1)",
         "PIECE_PRICES": "buildings/<kind>.cost.<resource>, buildings/<kind>.build_time",
         "PIECE_MATERIAL_SCALED": "buildings/<kind>.material_scaled",
         "PIECE_LEVELS": "building_levels/<gate|wall>.levels[<i>].<property> (cost.materials, work_time)",
         "TOWER_LEVELS": "building_levels/tower.levels[<i>].<property> (range_bonus, cost.materials, work_time)",
         "BARRACKS_LEVELS": "building_levels/barracks.levels[<i>].<property> (slots, turn_out_range, cost.materials, "
                            "work_time)",
         "STALL_LEVELS": "building_levels/stall.levels[<i>].<property> (stock, refill, lots[<j>].amount, "
                         "lots[<j>].gold)",
         "WAREHOUSE": "buildings/warehouse.raid_damage",
         "TOWN_HALL": "buildings/town_hall.<property> (last_stand_easy, last_stand_normal, last_stand_hard, "
                      "retry_factor, post_from, ...; its levels: building_levels/town_hall.levels[<i>].<property>)",
         # the marketplace: data/buildings/market.tres (MarketData), its levels data/building_levels/market.tres
         "MARKET": "buildings/market.<property> (lot, restock_every, relic_after, ...; hp, speed, load: caravan_hp, "
                   "caravan_speed, caravan_load; buy and sell: goods[<i>].amount, goods[<i>].gold, goods[<i>].sell_gold, "
                   "goods[0] food, goods[1] materials; levels: building_levels/market.levels[<i>].<property> (stock, "
                   "caravans, tax, cost.materials, work_time); price_steps, dialog_items: MARKET_PRICE_STEPS, "
                   "MARKET_DIALOG_ITEMS)",
         # enemies: data/enemies/<kind>.tres (EnemyData and its subclasses); the side tables
         # became fields (or sub-resources) of the kind's own file
         "WAVE_MIX": "enemies/<kind>.wave_mix.<property> (from_wave, share, growth, max_share, needs_water, "
                     "max_count, max_count_every, chance)",
         "PACKS": "enemies/<kind>.packs.<property> (from_wave, chance, count, more_every, size, gap)",
         "AQUA_FIRST": "enemies/<kind>.aqua_first",
         "GHOST": "enemies/ghost.<property>",
         "VULTURES": "enemies/vulture.<property> (pack, gap: enemies/vulture.birds, enemies/vulture.bird_gap)",
         "WRATHWOOD": "enemies/wrathwood.<property> (the enemy's reach: enemies/wrathwood.strike_reach)",
         "SLIME_COLORS": "enemies/<slime1|slime2|slime3>.colors",
         "DIFFICULTY_SCALED": "DIFFICULTY_MULTIPLIERS, DIFFICULTY_SPEED_MULTIPLIERS (what scales is the scaled_* getters "
                              "of EnemyData)"}
# Constants that kept their name but whose keys changed: name -> the paths to use.
RESHAPED = {"DIFFICULTY_MULTIPLIERS": "DIFFICULTY_MULTIPLIERS.<EASY|NORMAL|HARD> (Settings.Difficulty; speed: "
                                     "DIFFICULTY_SPEED_MULTIPLIERS.<EASY|NORMAL|HARD>)",
            "TRAIN_XP_DIFFICULTY": "TRAIN_XP_DIFFICULTY.<EASY|NORMAL|HARD> (Settings.Difficulty)"}
# Former config.gd settings bags, flattened into one constant per key named
# BAG_KEY (FLEE.clear_radius is now FLEE_CLEAR_RADIUS): old name -> {key: what
# to use instead, where that isn't BAG_KEY or the value changed shape}.
TITLE_SCENE = "data/title_scenes/<id>.tres (each scene its own; not a --set path, edit the file)"
FLATTENED = {
    "ZONE_FAIR_WOODS": {}, "LOADING": {}, "AQUA": {}, "EXPLORE": {}, "FLEE": {}, "POISON": {},
    "FALLEN": {}, "SPIKES_FX": {}, "ARMOURY": {}, "MILITARY_UPKEEP": {}, "SIEGE": {},
    "LURK": {"stretch": "LURK_STRETCH (now a Vector2(from, to))", "rest": "LURK_REST (now a Vector2(from, to))"},
    "BUILD_QUEUE": {"buckets": "data/build_queue/build_queue.tres (a list of BuildBucket resources: "
                               "not a --set path, edit the file)"},
    "UI_SCALE": {}, "PICK": {}, "TACTICAL_MAP": {}, "EDITOR": {}, "SCREENSHOT": {}, "SAVE": {}, "GAME_LOG": {},
    "STATS": {}, "SUMMON": {}, "ITEM_SOURCES": {}, "ZONE_FAIR_MIN": {},
    "MOUNTED": {"mounts": "enemies/horse.ridden_hp, enemies/horse.ridden_speed"},
    "TUTORIAL": {"resources": "TUTORIAL_GOLD, TUTORIAL_FOOD, TUTORIAL_MATERIALS"},
    "TITLE_BACKDROP": {"resources": "TITLE_BACKDROP_GOLD, TITLE_BACKDROP_FOOD, TITLE_BACKDROP_MATERIALS",
                       **{k: TITLE_SCENE for k in ("scenes", "map_type", "seed", "speed", "hero", "civilians",
                                                   "buildings")}},
}
SKIP = {".git", "balance_runs", "exports", "maps", "venv", "bin"}


def git_ignored(src, names):
    """The top-level names git ignores (local work folders, report zips: the
    game doesn't need them, and they can be big). Empty without git."""
    try:
        out = subprocess.run(["git", "-C", str(src), "check-ignore", "--", *names],
                             capture_output=True, text=True, check=False).stdout
    except OSError:
        return set()
    return {Path(n).name for n in out.split()}


def skip_string(t, i):
    """Index after the string literal starting at t[i] (a quote)."""
    q = t[i]
    i += 1
    while i < len(t) and t[i] != q:
        i += 2 if t[i] == "\\" else 1
    return i + 1


def value_end(t, i, stop_at_newline):
    """End of the expression starting at t[i]: up to a comma / closing bracket
    at depth 0 (or the end of the line for a constant's value)."""
    depth = 0
    while i < len(t):
        c = t[i]
        if c in "\"'":
            i = skip_string(t, i)
            continue
        if c == "#" and depth == 0:
            break
        if c in "{[(":
            depth += 1
        elif c in "}])":
            if depth == 0:
                break
            depth -= 1
        elif c == "," and depth == 0:
            break
        elif c == "\n" and depth == 0 and stop_at_newline:
            break
        i += 1
    while i > 0 and t[i - 1] in " \t":
        i -= 1
    return i


def children(t, start, end):
    """The direct children of the container t[start:end] (starting at its
    bracket): [(key or index, value_start, value_end)]."""
    out = []
    i = start + 1
    is_dict = t[start] == "{"
    idx = 0
    while i < end - 1:
        while i < end and t[i] in " \t\r\n,":
            i += 1
        if i >= end - 1:
            break
        if t[i] == "#":
            while i < end and t[i] != "\n":
                i += 1
            continue
        key = idx
        if is_dict:
            ks = i
            if t[i] in "\"'":
                i = skip_string(t, i)
                key = t[ks + 1:i - 1]
            else:
                while i < end and t[i] not in ":":
                    i += 1
                key = t[ks:i].strip()
            while t[i] != ":":
                i += 1
            i += 1
            while t[i] in " \t\r\n":
                i += 1
        vs = i
        ve = value_end(t, vs, False)
        out.append((key, vs, ve))
        idx += 1
        i = ve
    return out


def find(text, path):
    """(start, end) of the value at `path` (a constant, then keys) in a
    script's text."""
    name, *keys = path.split(".")
    if name in MOVED:
        raise KeyError("%s is no longer in config.gd: use %s" % (name, ".".join([MOVED[name], *keys])))
    if name in SPLIT:
        raise KeyError("%s is no longer in config.gd: use %s" % (name, SPLIT[name]))
    if name in FLATTENED:
        if not keys:
            raise KeyError("%s is no longer in config.gd: it is one constant per key now, %s_<KEY>" % (name, name))
        new = FLATTENED[name].get(keys[0]) or ".".join(["%s_%s" % (name, keys[0].upper()), *keys[1:]])
        raise KeyError("%s.%s is no longer in config.gd: use %s" % (name, keys[0], new))
    if name in MIGRATED:
        new = "%s/%s.%s" % (MIGRATED[name], keys[0], ".".join(keys[1:]) or "<property>") if keys else \
            "%s/<id>.<property>" % MIGRATED[name]
        raise KeyError("%s is no longer in config.gd but in data/%s/, one file per kind: use %s "
                       "(the property names are the data class's fields)" % (name, MIGRATED[name], new))
    m = re.search(r"^const %s\b[^=\n]*=[ \t]*" % re.escape(name), text, re.M)
    if not m:
        raise KeyError("no constant %s" % name)
    s = m.end()
    e = value_end(text, s, True)
    for k in keys:
        if text[s] not in "{[":
            raise KeyError("%s: %r is not a dictionary or array" % (path, text[s:e][:30]))
        found = None
        for key, vs, ve in children(text, s, e):
            if str(key) == k or str(key).endswith("." + k):
                found = (vs, ve)
                break
        if found is None:
            hint = ": use %s" % RESHAPED[name] if name in RESHAPED else ""
            raise KeyError("%s: no key %s%s" % (path, k, hint))
        s, e = found
    return s, e


def scale(literal, factor):
    """`literal` (a number, a flat array of them, or a Vector2/Vector2i, a
    range) with every number times `factor` (a Vector2i's rounded)."""
    def mul(m):
        v = float(m.group(0)) * factor
        return repr(round(v, 6)) if "." in m.group(0) or v != int(v) else str(int(v))
    typed = re.match(r"^(Array\[\w+\])\((.*)\)$", literal.strip(), re.S)
    if typed:
        return "%s(%s)" % (typed.group(1), scale(typed.group(2), factor))
    vec = re.match(r"^(Vector2i?)\((.*)\)$", literal.strip(), re.S)
    if vec:
        inner = scale(vec.group(2), factor)
        if vec.group(1) == "Vector2i":
            inner = re.sub(r"-?\d+\.\d*", lambda m: str(round(float(m.group(0)))), inner)
        return "%s(%s)" % (vec.group(1), inner)
    if re.search(r"[A-Za-z_\"]", literal):
        raise ValueError("can't scale %r (not just numbers)" % literal)
    return re.sub(r"-?\d+\.?\d*", mul, literal)


def class_script(src, text, start, end):
    """The path of the data class script of the section text[start:end] (its
    `script = ExtResource(...)` line)."""
    script = re.compile(r'^script = ExtResource\("([^"]+)"\)', re.M).search(text, start, end)
    ext = script and re.search(r'^\[ext_resource type="Script"[^\n]*path="res://([^"]+)" id="%s"\]'
                               % re.escape(script.group(1)), text, re.M)
    if not ext:
        raise KeyError("no data class script")
    return src / ext.group(1)


def class_default(src, script, prop):
    """The literal `prop` has by default in the data class `script` or a class it
    extends; KeyError if no class declares it."""
    while script is not None:
        code = script.read_text()
        m = re.search(r"^@export\S*(?:\([^)]*\))?\s+var %s\b\s*(?::\s*[\w.\[\]]*\s*)?:?=\s*(.*?)\s*(?:#.*)?$"
                      % re.escape(prop), code, re.M)
        if m:
            return m.group(1)
        if re.search(r"^@export\S*(?:\([^)]*\))?\s+var %s\b" % re.escape(prop), code, re.M):
            raise KeyError("%s has no default in %s" % (prop, script.name))
        parent = re.search(r"^extends\s+(\w+)", code, re.M)
        script = None
        if parent and parent.group(1) != "Resource":
            for f in (src / "scripts").rglob("*.gd"):
                if re.search(r"^class_name\s+%s\b" % parent.group(1), f.read_text(), re.M):
                    script = f
                    break
    raise KeyError("no property %s" % prop)


def section(text, header):
    """The start and end of the section after the line starting with `header`
    ("[resource]", '[sub_resource type="Resource" id="X"]'): from its first
    property to the next section or the end."""
    h = re.compile(r"^%s" % re.escape(header), re.M).search(text)
    if not h:
        raise KeyError("no %s section" % header)
    s = text.index("\n", h.end()) + 1
    n = re.compile(r"^\[", re.M).search(text, s)
    return s, n.start() if n else len(text)


def class_file(src, name):
    """The script declaring `class_name name`, or None."""
    for f in (src / "scripts").rglob("*.gd"):
        if re.search(r"^class_name\s+%s\b" % re.escape(name), f.read_text(), re.M):
            return f
    return None


def add_sub_resource(src, text, prop):
    """`text` (a data file) with property `prop` of its [resource] stored as a
    new resource built into it, as the data class makes it by default
    (`@export var cost: Cost = Cost.new()`): its own fields then take their
    class defaults. KeyError if `prop` isn't such a field."""
    s, e = section(text, "[resource]")
    default = class_default(src, class_script(src, text, s, e), prop)
    m = re.match(r"^(\w+)\.new\(\)$", default)
    script = m and class_file(src, m.group(1))
    if not script:
        raise KeyError("%s is not a resource built into the data file (its default is %s)" % (prop, default))
    res_path = "res://" + script.relative_to(src).as_posix()
    ext = re.search(r'^\[ext_resource type="Script"[^\n]*path="%s" id="([^"]+)"\]' % re.escape(res_path), text, re.M)
    if ext:
        ext_id = ext.group(1)
    else:
        ext_id = "variant_%s" % m.group(1).lower()
        uid_file = script.with_name(script.name + ".uid")
        uid = ' uid="%s"' % uid_file.read_text().strip() if uid_file.is_file() else ""
        last = list(re.finditer(r"^\[ext_resource [^\n]*\]\n", text, re.M))
        at = last[-1].end() if last else text.index("\n\n") + 1
        line = '[ext_resource type="Script"%s path="%s" id="%s"]\n' % (uid, res_path, ext_id)
        text = text[:at] + ("" if last else "\n") + line + text[at:]
    sub_id = "Resource_variant_%s" % prop
    h = re.compile(r"^\[resource\]", re.M).search(text)
    text = text[:h.start()] + '[sub_resource type="Resource" id="%s"]\nscript = ExtResource("%s")\n\n' % (sub_id, ext_id) \
        + text[h.start():]
    s, e = section(text, "[resource]")
    return text[:e].rstrip("\n") + '\n%s = SubResource("%s")\n' % (prop, sub_id) + ("\n" if e < len(text) else "") \
        + text[e:]


SEGMENT = re.compile(r"^([a-z_][a-z0-9_]*)(?:\[(\d+)\])?$")


def array_items(text, s, e):
    """The elements of the array literal text[s:e] (`[...]`, or a typed
    `Array[float]([...])`): [(start, end)]."""
    b = text.index("([", s) + 1 if text.startswith("Array[", s) else text.index("[", s)
    return [(vs, ve) for _, vs, ve in children(text, b, value_end(text, b, False))]


def patch_data(src, files, path, mult, val):
    """A --set on a data file: data/<table>/<id>.tres, a property of it, of a
    resource built into it, or an element of an array, one step per dot
    (relics/hawkeye.tower_range, defense_classes/wood_defense.resist.fire,
    buildings/gate.hp[1], building_levels/tower.levels[1].cost.materials).
    `files` holds the texts changed so far (by project path)."""
    m = re.match(r"^([a-z0-9_]+)/([a-z0-9_]+)\.(.+)$", path)
    segs = m and [SEGMENT.match(x) for x in m.group(3).split(".")]
    if not m or not all(segs):
        raise ValueError("bad data path %r (<table>/<id>.<property>[.<property>], a list element as "
                         "<property>[<index>], e.g. relics/hawkeye.tower_range)" % path)
    table, kind = m.group(1), m.group(2)
    rel = "data/%s/%s.tres" % (table, kind)
    if rel not in files:
        if not (src / rel).is_file():
            raise KeyError("%s: no %s" % (path, rel))
        files[rel] = (src / rel).read_text()
    text = files[rel]
    s, e = section(text, "[resource]")
    for depth, seg in enumerate(segs[:-1]):
        prop, idx = seg.group(1), seg.group(2)
        line = re.compile(r"^%s = " % re.escape(prop), re.M).search(text, s, e)
        if idx is None:
            sub = line and re.match(r'SubResource\("([^"]+)"\)', text[line.end():])
            if not line and depth == 0:
                try:
                    text = add_sub_resource(src, text, prop)
                except KeyError as ex:
                    raise KeyError("%s: %s" % (path, ex.args[0])) from None
                s, e = section(text, "[resource]")
                line = re.compile(r"^%s = " % re.escape(prop), re.M).search(text, s, e)
                sub = re.match(r'SubResource\("([^"]+)"\)', text[line.end():])
            if not sub:
                raise KeyError("%s: %s is not a resource built into %s" % (path, prop, rel))
        else:
            if not line:
                raise KeyError("%s: %s has no list %s" % (path, rel, prop))
            items = array_items(text, line.end(), value_end(text, line.end(), True))
            if int(idx) >= len(items):
                raise KeyError("%s: %s has %d entries" % (path, prop, len(items)))
            sub = re.match(r'SubResource\("([^"]+)"\)', text[items[int(idx)][0]:])
            if not sub:
                raise KeyError("%s: %s[%s] is not a resource built into %s" % (path, prop, idx, rel))
        s, e = section(text, '[sub_resource type="Resource" id="%s"]' % sub.group(1))
    prop, idx = segs[-1].group(1), segs[-1].group(2)
    try:
        script_path = class_script(src, text, s, e)
    except KeyError as ex:
        raise KeyError("%s: %s" % (path, ex.args[0])) from None
    try:
        default = class_default(src, script_path, prop)
    except KeyError as ex:
        raise KeyError("%s: %s" % (path, ex.args[0])) from None
    line = re.compile(r"^%s = " % re.escape(prop), re.M).search(text, s, e)
    if idx is not None:
        if not line:
            raise KeyError("%s: %s has no list %s" % (path, rel, prop))
        items = array_items(text, line.end(), value_end(text, line.end(), True))
        if int(idx) >= len(items):
            raise KeyError("%s: %s has %d entries" % (path, prop, len(items)))
        ls, le = items[int(idx)]
        old = text[ls:le]
    elif line:
        ls = line.end()
        le = value_end(text, ls, True)
        old = text[ls:le]
    else:
        old = default
    new = scale(old, float(val)) if mult else val
    if line:
        text = text[:ls] + new + text[le:]
    else:
        text = text[:e].rstrip("\n") + "\n%s = %s\n" % (prop, new) + ("\n" if e < len(text) else "") + text[e:]
    files[rel] = text
    return "%s: %s -> %s" % (path, old, new)


def patch(src, files, spec):
    """Applies one --set to `files` (changed texts by project path); returns
    the line saying what changed."""
    m = re.match(r"^([\w./\[\]]+?)(\*?)=(.*)$", spec)
    if not m:
        raise ValueError("bad --set %r (PATH=VALUE or PATH*=FACTOR)" % spec)
    path, mult, val = m.groups()
    if "/" in path:
        return patch_data(src, files, path, mult, val)
    rel, const_path = CONFIG, path
    head = path.split(".", 1)
    if head[0] in CONST_FILES:
        if len(head) < 2:
            raise KeyError("%s: no constant named (%s.<CONST>.<key>...)" % (path, head[0]))
        rel, const_path = CONST_FILES[head[0]], head[1]
        if rel not in files:
            files[rel] = (src / rel).read_text()
    text = files[rel]
    try:
        s, e = find(text, const_path)
    except KeyError as ex:
        if rel == CONFIG:
            raise
        msg = ex.args[0]
        msg = path + msg[len(const_path):] if msg.startswith(const_path) else msg
        raise KeyError("%s (in %s)" % (msg, rel)) from None
    old = text[s:e]
    new = scale(old, float(val)) if mult else val
    files[rel] = text[:s] + new + text[e:]
    return "%s: %s -> %s" % (path, old, new)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--src", default=".")
    ap.add_argument("--dst")
    ap.add_argument("--set", action="append", default=[], dest="sets")
    ap.add_argument("--dry", action="store_true", help="only show what would change")
    a = ap.parse_args()
    src = Path(a.src).resolve()
    files = {CONFIG: (src / CONFIG).read_text()}
    for spec in a.sets:
        try:
            line = patch(src, files, spec)
        except (KeyError, ValueError) as ex:
            sys.exit("error: %s" % ex)
        print(line)
    if a.dry or not a.dst:
        return
    dst = Path(a.dst).resolve()
    if dst.exists():
        shutil.rmtree(dst)
    # (no dot-files but the import cache .godot: editor and tool settings aren't the game's;
    # at the top nothing git ignores but that cache)
    skip = SKIP | (git_ignored(src, [n.name for n in src.iterdir()]) - {".godot"})

    def ignore(d, names):
        top = Path(d) == src
        return [n for n in names if (n.startswith(".") and n != ".godot") or (top and n in skip)]
    shutil.copytree(src, dst, ignore=ignore)
    for rel, text in files.items():
        (dst / rel).write_text(text)


if __name__ == "__main__":
    main()
