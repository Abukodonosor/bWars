"""Specs for the biome maps (tools/gen_biome_map.py): the expansion-map layout approach
(tools/expansion_specs.py: cells as offsets from the centre in base 0's frame, stamped by the
symmetry group) plus a theme, a ground rule (tools/biome_ground.py) and prop cluster recipes.

RECIPES: cluster -> [(prop id, min, max)], the first entry is the anchor (placed near the cluster
centre). Prop ids, sizes and footprints come from client/scripts/props/prop_table.gd.
"""

from __future__ import annotations

import biome_ground
import biome_props
from expansion_field import EXTRA_LAYERS, TERRAIN_TYPES
from expansion_specs import _toward, polar
from map_compact import compact
from prop_table import terrain_types

RECIPES = {
    "cactus_stand": [("cactus_saguaro", 1, 2), ("cactus_barrel", 0, 2), ("cactus_pear", 1, 3), ("cactus_bloom", 0, 2),
                     ("decal_clods", 0, 1)],
    "bone_yard": [("bones_bleached", 1, 2), ("bush_dry", 1, 2), ("decal_cracks", 1, 2), ("pebbles", 0, 2)],
    "desert_rock": [("stone_egg", 1, 1), ("rock_arch", 0, 1), ("stone_small", 1, 3), ("decal_cracks", 1, 2)],
    "mesa_top": [("mesa", 1, 1), ("hoodoo", 0, 2), ("stone_small", 2, 4), ("decal_gravel", 1, 2)],
    "hoodoo_field": [("hoodoo", 1, 3), ("slate_slab", 1, 2), ("decal_cracks", 1, 2), ("decal_scorch", 0, 1)],
    "scrub": [("bush_dry", 1, 3), ("cactus_pear", 0, 2), ("bones_bleached", 0, 1), ("decal_gravel", 0, 1)],
    "crystal_rock": [("boulder_crystal", 1, 2), ("river_pebbles", 1, 2), ("decal_gravel", 1, 2)],
    "reed_bed": [("cattail", 2, 5), ("reed", 2, 4), ("decal_tuft", 1, 3)],
    "mangrove": [("mangrove_root", 1, 1), ("boulder_mossy", 0, 1), ("bracket_fungus", 1, 2), ("moss_patch", 1, 2)],
    "lily_pond": [("lily_pad", 3, 6)],
    "swamp_fungus": [("cap_glow_amber", 0, 1), ("coral_fungus", 1, 2), ("decal_clods", 1, 2)],
    "agaric_stand": [("fly_agaric", 1, 2), ("parasol_tall", 0, 2), ("mushroom_cluster", 2, 4), ("fairy_ring", 0, 1)],
    "glow_patch": [("cap_glow_blue", 1, 2), ("cap_glow_amber", 0, 2), ("coral_fungus", 1, 3), ("moss_patch", 1, 2)],
    "fungal_log": [("log_fallen", 0, 1), ("bracket_fungus", 1, 3), ("decal_tuft", 1, 2), ("leaf_fallen", 1, 3)],
    "mossy_rock": [("boulder_mossy", 1, 1), ("fern", 1, 2), ("decal_tuft", 0, 2)],
    "frost_rock": [("rock_snowcap", 1, 1), ("icicle_cluster", 1, 2), ("pebble_frozen", 2, 3)],
    "egg_nest": [("stone_egg", 1, 2), ("slate_slab", 1, 2), ("coral_fungus", 0, 2)],
}

_LAYERS = terrain_types(EXTRA_LAYERS, TERRAIN_TYPES)
_COMMON = dict(terrain_types=_LAYERS, ground=biome_ground.paint, place=biome_props.place)

_D_MAIN, _D_NAT = (-46, -46), (-44, -20)
_Q_MAIN, _Q_NAT = (-56, -56), (-56, -30)
_C_MAIN, _C_NAT, _C_3RD = (-50, -40), (-50, -14), (-22, -46)
_G_MAIN, _G_NAT, _G_3RD, _G_IN = polar(92, 202.5), polar(78, 187.5), polar(98, 216.5), polar(56, 202.5)

MAPS = [
    dict(_COMMON, id="desert_oasis", name="Desert Oasis", players=2, width=144, height=144, group="c2", seed=9101,
         theme="desert", ground_rule="desert", dunes=True,
         description="Sand, dunes and giant cacti around a green oasis in the middle. Fourteen base sites; the gold patch by the water is guarded.",
         sites=[(*_D_MAIN, "main"), (*_D_NAT, "natural"), (-18, -46, "standard"), (-20, -14, "rich"),
                (-54, 8, "standard"), (6, -56, "standard"), (-12, 14, "gold")],
         plateaus=[(_D_MAIN, 12, [(_toward(_D_MAIN, _D_NAT), 7)])], ponds=[((0, 0), 7)],
         props={"cactus_stand": 1.4, "bone_yard": 0.6, "desert_rock": 0.6, "scrub": 0.6}),
    dict(_COMMON, id="dune_sea", name="Dune Sea", players=4, width=160, height=160, group="c4", seed=9202,
         theme="desert", ground_rule="desert", dunes=True,
         description="Four players on rolling dunes. Few landmarks: stone eggs, bones and lone cacti; small wells near each natural.",
         sites=[(*_Q_MAIN, "main"), (*_Q_NAT, "natural"), (-30, -58, "standard"), (-32, -4, "rich"),
                (-64, 0, "standard"), (-26, -26, "gold")],
         plateaus=[(_Q_MAIN, 12, [(_toward(_Q_MAIN, _Q_NAT), 7)])], ponds=[((-44, -44), 3)],
         props={"cactus_stand": 0.7, "bone_yard": 0.8, "desert_rock": 0.7, "scrub": 0.5}),
    dict(_COMMON, id="canyon_run", name="Canyon Run", players=2, compact=0.75, width=144, height=128, group="c2", seed=9303,
         theme="canyon", ground_rule="canyon",
         description="A red rock canyon: mesas and hoodoos, mains on high ground, cliff walls that cut the floor into runs.",
         sites=[(*_C_MAIN, "main"), (*_C_NAT, "natural"), (*_C_3RD, "standard"), (-24, -16, "rich"),
                (-56, 14, "standard"), (4, -48, "rich"), (-10, 12, "gold")],
         plateaus=[(_C_MAIN, 13, [(_toward(_C_MAIN, _C_NAT), 7)]), (_C_3RD, 10, [(_toward(_C_3RD, _C_MAIN), 6), (90.0, 6)])],
         ridges=[[(-70, 0), (-38, -2)], [(-34, -30), (-14, -32), (-2, -28)], [(-36, 22), (-22, 32)], [(-6, -10), (6, -2)]],
         props={"mesa_top": 0.7, "hoodoo_field": 1.0, "scrub": 0.8, "crystal_rock": 0.3}),
    dict(_COMMON, id="swamp_basin", name="Swamp Basin", players=4, width=160, height=160, group="c4", seed=9404,
         theme="swamp", ground_rule="swamp",
         description="Streams and pools between four bases; mud slows the wet ground, reeds and mangrove roots crowd the banks.",
         sites=[(*_Q_MAIN, "main"), (*_Q_NAT, "natural"), (-30, -58, "standard"), (-14, -44, "rich"), (-26, -26, "gold")],
         plateaus=[(_Q_MAIN, 12, [(_toward(_Q_MAIN, _Q_NAT), 7)])],
         rivers=[[(0, -8), (6, -30), (-4, -52), (2, -80)]],
         bridges=[[(-6, -31), (16, -29)], [(-13, -62), (9, -62)]], ponds=[((0, 0), 9), ((-36, -10), 3)],
         props={"reed_bed": 1.4, "mangrove": 0.8, "lily_pond": 1.2, "swamp_fungus": 0.7}),
    dict(_COMMON, id="mushroom_grove", name="Mushroom Grove", players=2, width=136, height=136, group="c2", seed=9505,
         theme="grove", ground_rule="grove",
         description="A glowing fungal forest: blue and amber caps light the lanes between giant fly agarics and parasols.",
         sites=[(*_D_MAIN, "main"), (-46, -20, "natural"), (-20, -48, "standard"), (-22, -18, "rich"),
                (-54, 10, "standard"), (8, -54, "standard"), (-30, 28, "rich"), (0, 0, "gold")],
         plateaus=[(_D_MAIN, 12, [(_toward(_D_MAIN, (-46, -20)), 7)])],
         lanes=[[(-46, -20), (-22, -18), (0, 0)], [(-20, -48), (-22, -18)], [(-54, 10), (-30, 28), (-8, 54)],
                [(8, -54), (30, -28)], [(-46, -20), (-54, 10)]],
         forest=0.35, forest_step=5,
         props={"agaric_stand": 1.2, "glow_patch": 1.3, "fungal_log": 0.8, "mossy_rock": 0.5}),
    dict(_COMMON, id="crystal_flats", name="Crystal Flats", players=8, width=224, height=224, group="d4", seed=9606,
         theme="flats", ground_rule="flats",
         description="Eight players on cold gravel flats: crystal boulders, frosted rocks and stone eggs; a high plateau in the middle.",
         sites=[(*_G_MAIN, "main"), (*_G_NAT, "natural"), (*_G_3RD, "standard"), (*_G_IN, "rich")],
         plateaus=[(_G_MAIN, 12, [(_toward(_G_MAIN, _G_NAT), 7)]), ((0, 0), 14, [(0.0, 7)])],
         props={"crystal_rock": 1.2, "frost_rock": 0.8, "egg_nest": 0.7}),
]


# Compact maps: shorter distances between bases (tools/map_compact.py).
MAPS = [compact(m) for m in MAPS]
