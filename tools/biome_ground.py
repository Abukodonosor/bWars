"""Ground layers and dunes for the biome maps (tools/gen_biome_map.py). Stdlib only.

Repaints walkable cells (never cliffs, water or bridges) with the theme's ground layers (client/scripts/map_theme/ground_layers.gd):
a base layer, symmetric noise patches, grass (and a mud rim) near water, and a calm layer in site
rings so bases stay buildable. Desert maps also get dunes: low raised sand bands (a few height steps,
well under one vision level) away from the sites. Everything is a function of symmetric inputs
(orbit noise, distances to the symmetric water and site sets), so the terrain stays exactly fair.
"""

from __future__ import annotations

import math

from expansion_field import (CRACKED, DIRT, DRY, GRASS, GRAVEL, GROUND, LEAVES, MOSS, MUD, ROCK,
                             SAND, SCORCHED, WATER)

# theme -> base layer, [(noise threshold, layer)] patches (first match wins), site ring layer,
# site centre layer, water rim [(cells, layer)] nearest first.
RULES = {
    "desert": dict(base=SAND, patches=[(0.16, CRACKED), (0.30, DRY), (0.38, GRAVEL)], ring=DRY, centre=CRACKED,
                   rim=[(1.6, MUD), (5.0, GRASS)]),
    "canyon": dict(base=DRY, patches=[(0.18, CRACKED), (0.30, GRAVEL), (0.38, ROCK), (0.44, SCORCHED), (0.52, SAND)],
                   ring=GRAVEL, centre=DRY, rim=[(1.6, MUD), (4.0, GRASS)]),
    "swamp": dict(base=MOSS, patches=[(0.22, MUD), (0.40, GROUND), (0.50, LEAVES)], ring=GRASS, centre=DIRT,
                  rim=[(2.4, MUD), (6.0, GRASS)]),
    "grove": dict(base=MOSS, patches=[(0.20, LEAVES), (0.32, MUD), (0.48, GROUND)], ring=GRASS, centre=DIRT,
                  rim=[(1.6, MUD), (4.0, MOSS)]),
    "flats": dict(base=GRAVEL, patches=[(0.18, ROCK), (0.32, SAND), (0.42, CRACKED)], ring=GRASS, centre=DIRT,
                  rim=[(1.6, MUD), (5.0, GRASS)]),
}
SOFT = {MUD, LEAVES}   # slow layers kept out of site rings
DUNE_STEPS = 3         # dune crest height in height steps (vision level = 14)


def _water_dist(g) -> list:
    """Cells to the nearest water cell (multi-source BFS, 8-neighbour steps ~ Chebyshev)."""
    far = 10 ** 6
    dist = [far] * (g.w * g.h)
    q = [i for i, v in enumerate(g.cells) if v == WATER]
    for i in q:
        dist[i] = 0
    head = 0
    while head < len(q):
        i = q[head]
        head += 1
        x, y = i % g.w, i // g.w
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                nx, ny = x + dx, y + dy
                if 0 <= nx < g.w and 0 <= ny < g.h and dist[ny * g.w + nx] > dist[i] + 1:
                    dist[ny * g.w + nx] = dist[i] + 1
                    q.append(ny * g.w + nx)
    return dist


def paint(g, sp: dict, sites: list) -> None:
    rule = RULES[sp["ground_rule"]]
    wd = _water_dist(g)
    walk = {GROUND, DIRT, MUD, ROCK, MOSS, LEAVES, SAND, GRASS, DRY, CRACKED, GRAVEL, SCORCHED}
    for y in range(g.h):
        for x in range(g.w):
            i = y * g.w + x
            if g.cells[i] not in walk:
                continue
            n = g.noise(int((2 * x + 1 - g.w) / 7) * 7, int((2 * y + 1 - g.h) / 7) * 7, 41)
            code = rule["base"]
            for thr, layer in rule["patches"]:
                if n < thr:
                    code = layer
                    break
            for cells, layer in rule["rim"]:
                if wd[i] <= cells:
                    code = layer
                    break
            px, py = x + 0.5, y + 0.5
            for s in sites:
                d = math.hypot(px - s["x"], py - s["y"])
                if d < s["clear"]:
                    code = rule["centre"] if d < s["clear"] * 0.45 else rule["ring"]
                    break
                if d < s["clear"] + 2.5 and code in SOFT:
                    code = rule["ring"]
            g.cells[i] = code
    if sp.get("dunes"):
        dunes(g, sites, len(g.g))


def dunes(g, sites: list, order: int) -> None:
    """Raised sand bands: concentric ripples about the centre, bent by a cos(order * angle) term
    (order = symmetry group size, so the bands share the map's symmetry)."""
    cx, cy = g.w / 2, g.h / 2
    for y in range(g.h):
        for x in range(g.w):
            i = y * g.w + x
            if g.cells[i] != SAND or g.elev[i] != 0:
                continue
            px, py = x + 0.5, y + 0.5
            if any(math.hypot(px - s["x"], py - s["y"]) < s["clear"] + 4 for s in sites):
                continue
            r = math.hypot(px - cx, py - cy)
            a = math.atan2(py - cy, px - cx)
            wave = math.sin(r * 0.42 + 1.6 * math.cos(order * a))
            g.elev[i] = int(round(DUNE_STEPS * max(0.0, wave)))
