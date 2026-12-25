"""The treasure kinds of docs/map-model-design.md §14.2 (caravan wreck, ancient forge, buried gems,
mammoth corpse, hermit's hut, frozen warrior, smugglers' cache, lost weapon): simple sprites, each
with its looted look on the same canvas, as the older treasures in misc.py.

Part of the art generator: run `python3 tools/gen_art.py` (it calls map_model_treasures through
misc.biome_art). Needs only python3."""

import math
import random

from .core import (
    _arc, Art, BONE, BONE_D, _bone, diamond, DIRT, DIRT_DARK, GLOW, GOLD, INK, P, rand_in_diamond,
    _rock, _save_pair, WOOD, WOOD_D, WOOD_L,
)

SAND, SAND_D = "#bba671", "#a38f5e"
ICE, ICE_L, ICE_D = "#a9d4e4", "#d6eef6", "#7aaec4"
IRON, IRON_D = "#5c5c5e", "#3c3c3e"


def _sand_patch(a: Art, rng: random.Random, colour: str = SAND, ripples: str = SAND_D) -> None:
    a.poly(diamond(0.9), colour, stroke=None, opacity=0.45)
    a.poly(diamond(0.72), colour, stroke=None, opacity=0.8)
    for _ in range(3):
        x, y = rand_in_diamond(rng, 0.55)
        _arc(a, x, y, rng.uniform(12, 18), 4, ripples, 1.2, 0.7)


def _crate(a: Art, gx: float, gy: float, s: float, opened: bool = False) -> None:
    a.box(gx - s, gx + s, gy - s, gy + s, 0, 20 * s * 5, "#1a120c" if opened else WOOD_L, WOOD, WOOD_D, sw=1.2)
    top = 20 * s * 5
    for (p0, p1) in [(P(gx - s, gy + s, 0), P(gx + s, gy + s, top)), (P(gx + s, gy + s, 0), P(gx - s, gy + s, top))]:
        a.line([p0, p1], WOOD_D, 1.0)


def _wheel(a: Art, x: float, y: float, r: float, broken: bool = False) -> None:
    a.ellipse(x, y, r, r * 0.9, "none", INK, 3.2)
    a.ellipse(x, y, r, r * 0.9, "none", WOOD_L, 1.8)
    for k in range(3 if broken else 6):
        ang = k * math.pi / 3
        a.line([(x, y), (x + math.cos(ang) * r, y + math.sin(ang) * r * 0.9)], WOOD, 1.4)
    a.ellipse(x, y, 2, 1.8, WOOD_D, INK, 0.8)


def caravan_wreck(looted: bool = False) -> Art:
    rng = random.Random(650)
    a = Art()
    _sand_patch(a, rng)
    # the cart's bed, tipped onto one side, a wheel off beside it
    a.box(-0.3, 0.2, -0.12, 0.08, 2, 12, WOOD_L, WOOD, WOOD_D, sw=1.3)
    for gx in (-0.22, -0.05, 0.12):
        a.line([P(gx, 0.08, 2), P(gx, 0.08, 12)], WOOD_D, 1.0)
    x, y = P(0.3, 0.2, 6)
    _wheel(a, x, y, 9, broken=True)
    # the shaft in the sand
    a.line([P(-0.3, 0.0, 6), P(-0.5, 0.12, 0)], INK, 3)
    a.line([P(-0.3, 0.0, 6), P(-0.5, 0.12, 0)], WOOD, 1.6)
    if not looted:
        _crate(a, -0.12, 0.28, 0.07)
        x, y = P(-0.12, 0.28, 14)
        a.ellipse(x, y, 2.6, 1.3, GOLD, INK, 0.6)
        x, y = P(0.05, 0.32, 0)  # a grain sack
        a.ellipse(x, y - 5, 7, 6, "#a08a5a", INK, 1.1)
    else:
        _crate(a, -0.12, 0.28, 0.07, opened=True)
    return a


def ancient_forge(looted: bool = False) -> Art:
    rng = random.Random(660)
    a = Art()
    a.poly(diamond(0.8), "#2a2622", stroke=None, opacity=0.45)
    # the hearth: a low ring of dark stone, its coals cold or faintly glowing
    a.box(-0.32, -0.02, -0.22, 0.08, 0, 14, "#4a4642", "#3a3632", "#2c2926", sw=1.3)
    x, y = P(-0.17, -0.07, 14)
    a.ellipse(x, y, 11, 5, "#1a1614", INK, 1.0)
    if not looted:
        for _ in range(4):
            a.ellipse(x + rng.uniform(-6, 6), y + rng.uniform(-2, 2), 1.6, 1.0, GLOW, opacity=0.7)
    # the anvil on its stone block
    a.box(0.08, 0.26, 0.02, 0.18, 0, 10, "#5a5650", "#46423e", "#36332f", sw=1.2)
    a.box(0.04, 0.3, 0.06, 0.14, 10, 16, IRON, IRON_D, "#2a2a2c", sw=1.2)
    x, y = P(0.3, 0.1, 15)
    a.poly([(x, y - 2), (x + 9, y + 1), (x, y + 3)], IRON, INK, 1.0)  # the horn
    if not looted:
        for k in range(3):
            # ingots of old metal
            x, y = P(-0.1 + k * 0.08, 0.3)
            a.poly([(x - 5, y), (x + 3, y - 3), (x + 7, y - 1), (x - 1, y + 2)], GOLD, INK, 0.8)
    else:
        x, y = P(0.0, 0.3)
        a.line([(x - 6, y), (x + 6, y - 2)], IRON_D, 1.8)  # a broken tong
    return a


def buried_gems(looted: bool = False) -> Art:
    rng = random.Random(670)
    a = Art()
    a.poly(diamond(0.6), "#5c5a54", stroke=None, opacity=0.4)
    x, y = P(0, 0)
    if not looted:
        # a mound of gravel and earth
        a.ellipse(x, y - 3, 22, 9, DIRT, INK, 1.2)
        a.ellipse(x - 3, y - 6, 14, 5, "#7a6446", opacity=0.8)
        for colour in ("#c43a4a", "#3a8ac4", "#4ab46a", "#c4a83a"):
            gx, gy = x + rng.uniform(-14, 14), y + rng.uniform(-8, 1)
            a.poly([(gx, gy - 3), (gx + 2.5, gy), (gx, gy + 2), (gx - 2.5, gy)], colour, INK, 0.7)
            a.ellipse(gx - 0.6, gy - 1, 0.8, 0.6, "#ffffff", opacity=0.7)
    else:
        a.ellipse(x + 14, y + 2, 10, 4, DIRT, INK, 1.0)  # the dug-up earth
        a.ellipse(x, y, 16, 7, "#1c140e", INK, 1.1)
        a.ellipse(x, y - 1, 11, 4, "#0c0806")
    for _ in range(4):
        px, py = rand_in_diamond(rng, 0.5)
        a.ellipse(px, py, 1.6, 1.0, "#8a8680", INK, 0.5)
    return a


def mammoth_corpse(looted: bool = False) -> Art:
    rng = random.Random(680)
    a = Art()
    a.ellipse(0, 4, 52, 20, "#000", opacity=0.22)
    fur, fur_d = "#6a4a30", "#4a3220"
    if not looted:
        # the body lying on its side: a great hump of shaggy fur
        a.ellipse(4, -10, 38, 18, fur_d, INK, 1.4)
        a.ellipse(0, -14, 32, 13, fur, stroke=None)
        for _ in range(8):
            x, y = rng.uniform(-28, 30), rng.uniform(-24, -2)
            a.line([(x, y), (x + rng.uniform(-3, 3), y + 6)], fur_d, 1.2, opacity=0.8)
        a.ellipse(-34, -6, 12, 10, fur_d, INK, 1.3)  # the head
        a.ellipse(-38, -8, 1.4, 1.1, "#140e09")
    else:
        # picked clean: ribs and the skull
        for k in range(5):
            x = -14 + k * 9
            pts = [(x, -2), (x + 3, -16), (x + 8, -22)]
            a.line(pts, INK, 3.6)
            a.line(pts, BONE, 2.2)
        a.line([(-20, -2), (32, -4)], INK, 4)
        a.line([(-20, -2), (32, -4)], BONE_D, 2.4)
        a.ellipse(-30, -6, 9, 7, BONE, INK, 1.2)
    # the tusks, curling up from the head
    for (dx, dy) in ((0, 0), (5, 3)):
        pts = [(-38 + dx, -2 + dy), (-46 + dx, 4 + dy), (-54 + dx, 0 + dy), (-56 + dx, -8 + dy)]
        a.line(pts, INK, 4.6)
        a.line(pts, BONE, 3.0)
    if looted:
        _bone(a, 20, 8, 30, 6)
    return a


def hermits_hut(looted: bool = False) -> Art:
    rng = random.Random(690)
    a = Art()
    a.ellipse(0, 4, 38, 16, "#000", opacity=0.25)
    a.poly(diamond(0.7), "#2e3a24", stroke=None, opacity=0.5)
    # walls of rough logs and a sagging turf roof
    a.box(-0.2, 0.2, -0.16, 0.16, 0, 22, WOOD_L, WOOD, WOOD_D, sw=1.3)
    for z in (6, 12, 18):
        a.line([P(-0.2, 0.16, z), P(0.2, 0.16, z)], WOOD_D, 0.9)
        a.line([P(0.2, 0.16, z), P(0.2, -0.16, z)], WOOD_D, 0.9)
    ridge0, ridge1 = P(-0.22, 0, 38), P(0.22, 0, 36)
    a.poly([P(-0.24, 0.2, 20), P(0.24, 0.2, 20), ridge1, ridge0], "#4a5a30", INK, 1.3)
    a.poly([P(0.24, 0.2, 20), P(0.24, -0.2, 20), ridge1], "#3a4826", INK, 1.2)
    for _ in range(4):
        x, y = P(rng.uniform(-0.2, 0.2), 0.12, 26)
        a.ellipse(x, y, 3, 1.4, "#5a6e3a", opacity=0.8)
    # the door: shut, or hanging open
    x0, y0 = P(-0.05, 0.16, 0)
    x1, y1 = P(0.07, 0.16, 14)
    door = [(x0, y0), (x1, y0 - (y0 - y1) * 0.1), (x1, y1), (x0, y1 + (y0 - y1) * 0.1)]
    a.poly(door, "#120c08" if looted else WOOD_D, INK, 1.0)
    if not looted:
        # a small chest by the wall
        a.box(0.22, 0.32, 0.1, 0.2, 0, 6, WOOD_L, WOOD, WOOD_D, sw=1.0)
        x, y = P(0.27, 0.2, 5)
        a.ellipse(x, y, 1.2, 1.0, GOLD, INK, 0.5)
    return a


def frozen_warrior(looted: bool = False) -> Art:
    rng = random.Random(700)
    a = Art()
    a.ellipse(0, 4, 30, 12, "#000", opacity=0.2)
    a.poly(diamond(0.55), ICE_L, stroke=None, opacity=0.5)
    if not looted:
        # a pillar of ice with a dark armoured figure inside
        pts = [(-14, 2), (-16, -40), (-6, -54), (8, -52), (16, -38), (14, 4)]
        a.poly(pts, ICE, INK, 1.4, opacity=0.9)
        a.ellipse(0, -40, 5, 5, "#3a4450", opacity=0.85)  # the helm
        a.poly([(-7, -34), (7, -34), (6, -14), (-6, -14)], "#3a4450", stroke=None, opacity=0.85)
        a.line([(-3, -14), (-4, 0)], "#3a4450", 3, opacity=0.85)
        a.line([(3, -14), (4, 0)], "#3a4450", 3, opacity=0.85)
        a.line([(9, -30), (12, -4)], "#5a6470", 1.6, opacity=0.8)  # the sword
        a.poly([(-12, -40), (-6, -50), (-2, -46), (-9, -34)], ICE_L, stroke=None, opacity=0.7)
    else:
        # the pillar broken open: shards round an empty hollow
        a.ellipse(0, 0, 12, 5, ICE_D, INK, 1.0)
        for _ in range(6):
            x, y = rng.uniform(-22, 22), rng.uniform(-4, 6)
            h = rng.uniform(6, 14)
            a.poly([(x - 3, y), (x + rng.uniform(-2, 2), y - h), (x + 3, y)], ICE, INK, 1.0)
    return a


def _barrel(a: Art, x: float, y: float, lying: bool = False) -> None:
    if lying:
        a.ellipse(x, y - 5, 9, 5, WOOD, INK, 1.2)
        a.ellipse(x - 8, y - 5, 2.6, 5, "#1a120c", INK, 1.0)
        return
    a.poly([(x - 6, y), (x - 7, y - 8), (x - 6, y - 16), (x + 6, y - 16), (x + 7, y - 8), (x + 6, y)], WOOD_L, INK, 1.2)
    a.ellipse(x, y - 16, 6, 2.4, WOOD, INK, 1.0)
    for dy in (4, 12):
        a.line([(x - 6.6, y - dy), (x + 6.6, y - dy)], IRON_D, 1.2)


def smugglers_cache(looted: bool = False) -> Art:
    rng = random.Random(710)
    a = Art()
    a.ellipse(0, 4, 44, 18, "#000", opacity=0.22)
    _sand_patch(a, rng)
    _rock(a, rng, 10, -2, 22, h=26)
    if not looted:
        _barrel(a, -18, 8)
        _barrel(a, -4, 12)
        x, y = P(-0.3, 0.3)
        a.box(-0.36, -0.24, 0.24, 0.36, 0, 8, WOOD_L, WOOD, WOOD_D, sw=1.0)
        a.ellipse(x, y - 8, 2.2, 1.1, GOLD, INK, 0.5)
    else:
        _barrel(a, -14, 10, lying=True)
        a.line([(-24, 14), (-6, 18)], WOOD_D, 1.4)  # a smashed lid
    # an old rope tied round the rock
    a.line([(-6, -10), (4, -6), (18, -10)], "#8a7250", 1.2)
    return a


def lost_weapon(looted: bool = False) -> Art:
    rng = random.Random(720)
    a = Art()
    a.ellipse(0, 2, 22, 9, "#000", opacity=0.22)
    a.poly(diamond(0.45), DIRT_DARK, stroke=None, opacity=0.35)
    if not looted:
        # a sword driven into the ground, its hilt wrapped in a rag
        a.poly([(-1.6, 2), (-1.8, -30), (0, -34), (1.8, -30), (1.6, 2)], "#9a9ca0", INK, 1.1)
        a.line([(0, -32), (0, 0)], "#c4c6ca", 0.7)
        a.line([(-9, -32), (9, -33)], INK, 3.4)
        a.line([(-9, -32), (9, -33)], GOLD, 2)
        a.line([(0, -34), (0, -44)], INK, 3.4)
        a.line([(0, -34), (0, -44)], WOOD, 2)
        a.ellipse(0, -45, 2.4, 2, GOLD, INK, 0.8)
        a.poly([(1, -38), (7, -36), (5, -30), (1, -33)], "#6a3a2a", INK, 0.7)
    else:
        # the slit it stood in
        a.line([(-2, 0), (2, -1)], "#1a120c", 2.4)
    for _ in range(3):
        x, y = rand_in_diamond(rng, 0.4)
        a.ellipse(x, y, 1.4, 0.9, "#6e6a62", INK, 0.5)
    return a


def map_model_treasures() -> None:
    """Every §14.2 treasure kind, with its looted look (called from biome_art)."""
    for name, draw in [
        ("caravan_wreck", caravan_wreck), ("ancient_forge", ancient_forge), ("buried_gems", buried_gems),
        ("mammoth_corpse", mammoth_corpse), ("hermits_hut", hermits_hut), ("frozen_warrior", frozen_warrior),
        ("smugglers_cache", smugglers_cache), ("lost_weapon", lost_weapon),
    ]:
        _save_pair(draw(), draw(True), name, name + "_looted")
