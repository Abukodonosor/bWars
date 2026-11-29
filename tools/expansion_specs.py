"""Specs for the expansion maps (tools/gen_expansion_map.py).

Everything is in cells, as offsets from the map centre, in base 0's frame; the symmetry group stamps
it for every other base (c2: half turn, c4: quarter turns, d4: all eight square symmetries; element k
maps base 0 to base k). sites[0] is the main base; the rest are expansions, nearest first. Layout ids
come from data/maps/site_layouts.json. Feature lists: plateaus (centre, radius, [(ramp angle deg,
ramp width)]), ridges and rivers (polylines), bridges (segments), ponds (centre, radius), lanes
(extra polylines kept free of blocking props). props: cluster density per family.
"""

from __future__ import annotations

import math

from map_compact import compact


def polar(r: float, deg: float) -> tuple:
    a = math.radians(deg)
    return round(r * math.cos(a), 2), round(r * math.sin(a), 2)


def _toward(a, b) -> float:
    return math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))


MEADOW = {"stones": 1.0, "mushrooms": 0.6, "plants": 1.2, "litter": 0.9}

_DUEL_MAIN, _DUEL_NAT = (-46, -46), (-44, -20)
_QUAD_MAIN, _QUAD_NAT = (-56, -56), (-56, -30)
_G_MAIN, _G_NAT, _G_3RD, _G_IN = polar(92, 202.5), polar(78, 187.5), polar(98, 216.5), polar(56, 202.5)
_HR_MAIN, _HR_NAT, _HR_3RD = (-50, -40), (-50, -14), (-22, -46)
_MF_MAIN, _MF_NAT = (-46, -46), (-46, -20)

MAPS = [
    dict(id="expanse_duel", name="Expanse Duel", players=2, width=144, height=144, group="c2", seed=8101,
         description="An open meadow with sixteen base sites. Mains sit on high ground with one ramp; rich patches lie toward the middle, and two gold patches are guarded.",
         sites=[(*_DUEL_MAIN, "main"), (*_DUEL_NAT, "natural"), (-18, -46, "standard"), (-20, -14, "rich"),
                (-54, 8, "standard"), (6, -56, "standard"), (-34, 30, "rich"), (-12, 14, "gold")],
         plateaus=[(_DUEL_MAIN, 12, [(_toward(_DUEL_MAIN, _DUEL_NAT), 7)])],
         ridges=[[(-32, -2), (-24, 4)], [(-2, -32), (4, -24)]], ponds=[((0, 0), 5)], props=MEADOW),
    dict(id="expanse_quad", name="Expanse Quad", players=4, width=160, height=160, group="c4", seed=8202,
         description="Four corners and twenty-four sites. Edge sites are shared with your neighbour; gold patches near the middle are guarded.",
         sites=[(*_QUAD_MAIN, "main"), (*_QUAD_NAT, "natural"), (-30, -58, "standard"), (-32, -4, "rich"),
                (-64, 0, "standard"), (-26, -26, "gold")],
         plateaus=[(_QUAD_MAIN, 12, [(_toward(_QUAD_MAIN, _QUAD_NAT), 7)])],
         ponds=[((-44, -44), 3)], props=MEADOW),
    dict(id="expanse_grand", name="Expanse Grand", players=8, width=224, height=224, group="d4", seed=8303,
         description="Eight players, thirty-two sites, a high-ground plateau in the middle with four ramps.",
         sites=[(*_G_MAIN, "main"), (*_G_NAT, "natural"), (*_G_3RD, "standard"), (*_G_IN, "rich")],
         plateaus=[(_G_MAIN, 12, [(_toward(_G_MAIN, _G_NAT), 7)]), ((0, 0), 14, [(0.0, 7)])],
         props=MEADOW),
    dict(id="highland_ridges", name="Highland Ridges", players=2, compact=0.75, width=144, height=128, group="c2", seed=8404,
         description="Rocky ridges cut the meadow into lanes. Mains and thirds sit on high ground; ramps and gaps make the chokepoints.",
         sites=[(*_HR_MAIN, "main"), (*_HR_NAT, "natural"), (*_HR_3RD, "standard"), (-24, -16, "rich"),
                (-56, 14, "standard"), (4, -48, "rich"), (-10, 12, "gold")],
         plateaus=[(_HR_MAIN, 13, [(_toward(_HR_MAIN, _HR_NAT), 7)]),
                   (_HR_3RD, 10, [(_toward(_HR_3RD, _HR_MAIN), 6), (90.0, 6)])],
         ridges=[[(-70, 0), (-38, -2)], [(-34, -30), (-14, -32), (-2, -28)], [(-36, 22), (-22, 32)], [(-6, -10), (6, -2)]],
         props={"stones": 1.6, "mushrooms": 0.3, "plants": 0.9, "litter": 0.7}),
    dict(id="river_delta", name="River Delta", players=4, width=160, height=160, group="c4", seed=8505,
         description="Four streams run from a central pool to the map edge between the bases. Leaf bridges are the crossings; twenty sites.",
         sites=[(*_QUAD_MAIN, "main"), (*_QUAD_NAT, "natural"), (-30, -58, "standard"), (-14, -44, "rich"),
                (-26, -26, "gold")],
         plateaus=[(_QUAD_MAIN, 12, [(_toward(_QUAD_MAIN, _QUAD_NAT), 7)])],
         rivers=[[(0, -8), (6, -30), (-4, -52), (2, -80)]],
         bridges=[[(-6, -31), (16, -29)], [(-13, -62), (9, -62)]],
         ponds=[((0, 0), 8)], props={"stones": 0.8, "mushrooms": 0.5, "plants": 1.5, "litter": 1.1}),
    dict(id="mushroom_forest", name="Mushroom Forest", players=2, width=136, height=136, group="c2", seed=8606,
         description="Giant mushrooms stand so close that the open ground forms lanes. Fifteen sites, with a guarded gold patch in the middle clearing.",
         sites=[(*_MF_MAIN, "main"), (*_MF_NAT, "natural"), (-20, -48, "standard"), (-22, -18, "rich"),
                (-54, 10, "standard"), (8, -54, "standard"), (-30, 28, "rich"), (0, 0, "gold")],
         plateaus=[(_MF_MAIN, 12, [(_toward(_MF_MAIN, _MF_NAT), 7)])],
         lanes=[[(-46, -20), (-22, -18), (0, 0)], [(-20, -48), (-22, -18)], [(-54, 10), (-30, 28), (-8, 54)],
                [(8, -54), (30, -28)], [(-46, -20), (-54, 10)]],
         forest=0.55, forest_step=4, props={"stones": 0.5, "mushrooms": 1.4, "plants": 0.8, "litter": 0.8}),
]


# Compact maps: shorter distances between bases (tools/map_compact.py).
MAPS = [compact(m) for m in MAPS]
