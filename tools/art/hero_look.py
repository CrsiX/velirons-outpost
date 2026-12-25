"""The hero's figure in pieces (docs/items-design.md §6.1): her shadow (hero_shadow) and an arm
holding what she wields, one picture per frame (hero_arm_<weapon>_walk_<n>,
hero_arm_<weapon>_swing_<n>, hero_arm_hammer_<n>). The body (unit_hero, unit_hero_c<i>) is
in units.py. Every piece is drawn on the same canvas (HERO_CANVAS, even about her feet), so
they line up on top of each other whichever way she faces; the frame counts are read from
the hero's look in data/hero/hero.tres (HeroLookData), the weapons from data/items/ (ItemData)."""

import math
import os
import re

from .core import Art, GOLD, GOLD_D, INK, ROOT, WOOD, WOOD_D, WOOD_L

# (min x, min y, max x, max y) around her feet, the same for every piece: even about x = 0.
HERO_CANVAS = (-48, -70, 48, 8)
SHOULDER = (3.0, -23.0)
ARM = 8.0  # shoulder to hand
STEEL, STEEL_L, STEEL_D = "#c4c9d2", "#ffffff", "#6a7a8e"
IRON = "#5a5650"


def _look_counts():
    """The frame counts of the hero's look: the section of data/hero/hero.tres
    built from scripts/units/hero_look_data.gd."""
    with open(os.path.join(ROOT, "data", "hero", "hero.tres")) as f:
        tres = f.read()
    ext = re.search(r'^\[ext_resource type="Script"[^\n]*path="res://scripts/units/hero_look_data.gd" id="([^"]+)"\]',
                    tres, re.M)
    if not ext:
        raise SystemExit("gen_art: data/hero/hero.tres has no HeroLookData")
    at = tres.index(f'script = ExtResource("{ext.group(1)}")')
    block = tres[at:]
    block = block[:block.index("\n\n")] if "\n\n" in block else block
    out = {}
    for key in ("walk_frames", "swing_frames", "strike_frame", "hammer_frames"):
        m = re.search(rf"^{key} = (\d+)$", block, re.M)
        if not m:
            raise SystemExit(f"gen_art: data/hero/hero.tres's look has no {key}")
        out[key] = int(m.group(1))
    return out


def _weapons():
    """Every weapon's id: an item in data/items/ whose slot is the weapon slot
    (ItemData.Slot.WEAPON, 0: the default, so not written in the file)."""
    folder = os.path.join(ROOT, "data", "items")
    out = []
    for name in sorted(os.listdir(folder)):
        if not name.endswith(".tres"):
            continue
        with open(os.path.join(folder, name)) as f:
            tres = f.read()
        m = re.search(r"^slot = (\d+)$", tres[tres.index("[resource]"):], re.M)
        if m is None or m.group(1) == "0":
            out.append(name[:-len(".tres")])
    return out


# --- the weapons, drawn along their own axis -----------------------------------------------
# Each gets `at(u, v)`: u along the weapon from the hand (+u: towards the business end), v
# across it; and `empty`: nothing in the hand (a thrown axe just let go).

def _sword(blade, edge, guard, pommel, length=18.0, width=1.6, extra=None):
    def draw(a, at):
        a.line([at(-3.5, 0), at(0, 0)], INK, 2.6)  # grip
        a.line([at(-3.5, 0), at(0, 0)], WOOD_D, 1.3)
        a.ellipse(*at(-4, 0), 1.3, 1.3, pommel, INK, 0.8)
        a.poly([at(0.5, -width), at(length - 3, -width), at(length, 0), at(length - 3, width),
                at(0.5, width)], blade, INK, 1)
        a.line([at(1.5, 0), at(length - 3, 0)], edge, 0.6)
        a.line([at(0, -3.4), at(0, 3.4)], INK, 2.6)  # guard
        a.line([at(0, -3.4), at(0, 3.4)], guard, 1.3)
        if extra:
            extra(a, at, length)
    return draw


def _flames(a, at, length):
    for u, side in ((5, 1), (9, -1), (13, 1), (16, -1)):
        a.poly([at(u - 1.6, side * 1.4), at(u + 2.5, side * 4.2), at(u + 1.2, side * 1.4)], "#ffb43a", "#a8380e", 0.6)


def _drips(a, at, length):
    for u in (6.0, 12.0):
        a.ellipse(*at(u, 2.4), 0.9, 1.2, "#7ccf4a", "#2e5a18", 0.5)


def _kings_marks(a, at, length):
    a.line([at(0, -4.6), at(0, 4.6)], INK, 2.8)  # a broader golden cross-guard
    a.line([at(0, -4.6), at(0, 4.6)], GOLD, 1.5)
    a.ellipse(*at(0, 0), 1.2, 1.2, "#b0202e", INK, 0.6)  # a red stone
    a.line([at(2, 0), at(length - 4, 0)], GOLD_D, 0.7)  # a gilded fuller


def _cleaver(a, at):
    a.line([at(-4, 0), at(1, 0)], INK, 2.8)
    a.line([at(-4, 0), at(1, 0)], WOOD, 1.4)
    a.poly([at(1, -1.2), at(12, -1.2), at(12.5, 6.5), at(2, 5)], STEEL, INK, 1)
    a.line([at(2.5, 4.2), at(12, 5.6)], STEEL_L, 0.7)
    a.ellipse(*at(10.5, 0.6), 0.7, 0.7, INK)


def _mace(a, at):
    a.line([at(-3, 0), at(12, 0)], INK, 3)
    a.line([at(-3, 0), at(12, 0)], WOOD_L, 1.6)
    for k in range(4):
        ang = k * math.pi / 2 + math.pi / 4
        a.poly([at(12.5, 0), at(14.5 + 2.4 * math.cos(ang), 3.6 * math.sin(ang)), at(16.5, 0)], "#8a8a8a", INK, 0.8)
    a.ellipse(*at(14.5, 0), 2.6, 2.6, IRON, INK, 1)
    a.ellipse(*at(14, -0.8), 0.8, 0.8, "#9a968e")


def _lance(a, at):
    a.line([at(-7, 0), at(20, 0)], INK, 3)
    a.line([at(-7, 0), at(20, 0)], "#a07a4a", 1.7)
    a.poly([at(20, -1.6), at(26, 0), at(20, 1.6)], STEEL, INK, 0.9)
    a.poly([at(1.5, -3.6), at(4.5, -1.2), at(4.5, 1.2), at(1.5, 3.6)], "#8a96a6", INK, 0.9)  # vamplate
    a.poly([at(8, -1.4), at(11, -4.8), at(12, -1.4)], "#d8d0bc", INK, 0.6)  # a pennon


def _great_axe(a, at):
    a.line([at(-5, 0), at(21, 0)], INK, 3.2)
    a.line([at(-5, 0), at(21, 0)], WOOD_L, 1.8)
    for side in (1, -1):
        a.poly([at(15, side * 1.2), at(13.5, side * 7.5), at(17.5, side * 9), at(21.5, side * 7.5),
                at(20, side * 1.2)], STEEL, INK, 1)
        a.line([at(14, side * 7.6), at(21, side * 7.6)], STEEL_L, 0.6)


def _hatchet(a, at):
    a.line([at(-3, 0), at(8, 0)], INK, 2.8)
    a.line([at(-3, 0), at(8, 0)], WOOD_L, 1.5)
    a.poly([at(5, 1.6), at(9, 1.6), at(9.5, -2.2), at(11.5, -5.5), at(4, -6), at(5.8, -2.2)], "#b4bcc6", INK, 1)


def _hammer(a, at):
    a.line([at(-2.5, 0), at(9, 0)], INK, 2.8)
    a.line([at(-2.5, 0), at(9, 0)], WOOD_L, 1.5)
    a.poly([at(8, -3.4), at(11, -3.4), at(11, 3.4), at(8, 3.4)], "#8a8a8a", INK, 1)


WEAPONS = {
    "longsword": _sword("#d0d4dc", STEEL_L, GOLD, GOLD),
    "flame_sword": _sword("#e0662a", "#ffd27a", GOLD, "#a8380e", extra=_flames),
    "poison_sword": _sword("#a9c7a0", "#e4f4dc", "#5a7a3a", "#3e5a26", extra=_drips),
    "cleaver": _cleaver,
    "mace": _mace,
    "lance": _lance,
    "great_axe": _great_axe,
    "blessed_blade": _sword("#f4eccc", "#ffffff", GOLD, GOLD),
    "throwing_axes": _hatchet,
    "first_kings_hand": _sword("#dfe3ea", STEEL_L, GOLD, GOLD, length=20.0, width=1.8, extra=_kings_marks),
}

# How each weapon is held and swung: per pose (arm angle, weapon angle, push), angles in
# degrees anticlockwise from straight ahead, push: px the shoulder moves forward (a thrust).
# "empty": swing frames with nothing in the hand.
SWORD = {
    "walk": [(40, 65, 0), (30, 56, 0), (50, 74, 0)],
    "swing": [(80, 120, 0), (100, 150, -1), (5, -15, 1), (-20, -45, 1), (5, 15, 0), (28, 48, 0)],
}
POSES = {
    "sword": SWORD,
    "mace": {
        "walk": [(25, 105, 0), (18, 98, 0), (32, 112, 0)],
        "swing": [(85, 140, -1), (105, 172, -1.5), (10, -10, 1), (-15, -40, 1), (5, 40, 0), (18, 85, 0)],
    },
    "lance": {
        "walk": [(-12, 8, 0), (-14, 5, 1), (-10, 11, -1)],
        "swing": [(-8, 6, -4), (-6, 5, -7), (-2, 3, 9), (-5, 4, 6), (-9, 6, 2), (-11, 7, 0)],
    },
    "great_axe": {
        "walk": [(25, 95, 0), (20, 90, 0), (30, 100, 0)],
        "swing": [(60, 150, -1), (35, 175, -1), (0, 0, 2), (-12, -30, 1), (8, 45, 0), (20, 80, 0)],
    },
    "throw": {
        "walk": [(-30, 60, 0), (-38, 55, 0), (-22, 65, 0)],
        "swing": [(110, 160, -1), (130, 190, -2), (10, 0, 2), (-20, 0, 1), (-35, 45, 0),
                  (-30, 58, 0)], "empty": [2, 3],
    },
}
HELD = {"mace": "mace", "lance": "lance", "great_axe": "great_axe", "throwing_axes": "throw"}
HAMMER = [(70, 130, 0), (40, 60, 0), (-10, -30, 1), (30, 40, 0)]
STREAK_FROM = 1  # the frame before the strike: the strike frame's motion streak starts there


def _hand(pose):
    arm, _, push = pose
    sx, sy = SHOULDER[0] + push, SHOULDER[1]
    r = math.radians(arm)
    return (sx, sy), (sx + ARM * math.cos(r), sy - ARM * math.sin(r))


def _along(pose):
    """at(u, v) for the weapon held in `pose`."""
    _, hand = _hand(pose)
    r = math.radians(pose[1])
    d = (math.cos(r), -math.sin(r))
    n = (-d[1], d[0])

    def at(u, v):
        return (hand[0] + u * d[0] + v * n[0], hand[1] + u * d[1] + v * n[1])
    return at


def _arm(a, pose):
    shoulder, hand = _hand(pose)
    a.line([shoulder, hand], INK, 4)
    a.line([shoulder, hand], STEEL_D, 2.4)
    a.ellipse(hand[0], hand[1], 1.6, 1.6, "#4a5666", INK, 0.8)  # gauntlet


def _streak(a, before, at_strike, reach, thrust):
    """A faint trail of the blow on the strike frame: an arc round the shoulder from where
    the weapon's tip was a frame before (a thrust: a short straight line behind the tip)."""
    if thrust:
        tip = _along(at_strike)(reach, 0)
        a.line([(tip[0] - 9, tip[1] + 0.5), (tip[0] - 2, tip[1])], "#ffffff", 1.2, opacity=0.45)
        return
    sh, _ = _hand(at_strike)
    t0 = _along(before)(reach, 0)
    t1 = _along(at_strike)(reach, 0)
    r = math.dist(sh, t1)
    a0 = math.atan2(-(t0[1] - sh[1]), t0[0] - sh[0])
    a1 = math.atan2(-(t1[1] - sh[1]), t1[0] - sh[0])
    if a1 > a0:
        a1 -= 2 * math.pi
    pts = [(sh[0] + r * math.cos(a0 + (a1 - a0) * k / 10),
            sh[1] - r * math.sin(a0 + (a1 - a0) * k / 10)) for k in range(11)]
    a.line(pts[5:], "#ffffff", 2.2, opacity=0.18)  # (its last half: the blow coming down)
    a.line(pts[7:], "#ffffff", 1.2, opacity=0.4)


REACH = {"lance": 26, "great_axe": 21, "mace": 16.5, "throw": 11, "sword": 18, "hammer": 11}


def _piece(name, pose, draw, streak=None):
    a = Art()
    if streak:
        _streak(a, *streak)
    _arm(a, pose)
    if draw:
        draw(a, _along(pose))
    a.save(name, fixed=HERO_CANVAS)


def hero_shadow():
    a = Art()
    a.shadow(11, 4.5, opacity=0.4)
    a.save("hero_shadow", fixed=HERO_CANVAS)


def hero_arms():
    """Every weapon's arm frames and the hammer's; stops if a weapon in data/items/ has none."""
    n = _look_counts()
    missing = [w for w in _weapons() if w not in WEAPONS]
    if missing:
        weapons = ", ".join(missing)
        raise SystemExit(f"gen_art: no hero arm drawn for the weapon(s) {weapons} (tools/art/hero_look.py)")
    for weapon, draw in WEAPONS.items():
        held = HELD.get(weapon, "sword")
        poses = POSES[held]
        if len(poses["walk"]) != n["walk_frames"] or len(poses["swing"]) != n["swing_frames"]:
            raise SystemExit(f"gen_art: {weapon}'s arm poses don't match the frame counts in data/hero/hero.tres")
        for i, pose in enumerate(poses["walk"]):
            _piece(f"hero_arm_{weapon}_walk_{i}", pose, draw)
        s = n["strike_frame"]
        for i, pose in enumerate(poses["swing"]):
            streak = (poses["swing"][s - 1], pose, REACH[held], held == "lance") if i == s and held != "throw" else None
            _piece(f"hero_arm_{weapon}_swing_{i}", pose, None if i in poses.get("empty", []) else draw, streak)
    if len(HAMMER) != n["hammer_frames"]:
        raise SystemExit("gen_art: the hammer's poses don't match hammer_frames in data/hero/hero.tres")
    for i, pose in enumerate(HAMMER):
        _piece(f"hero_arm_hammer_{i}", pose, _hammer)
