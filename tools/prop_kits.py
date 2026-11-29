"""Theme mixes of the big prop kit for tools/prop_walls.py (docs/MAPS.md, "Big props as boundaries").

Each kit names weighted prop ids from client/scripts/props/prop_table.gd:
- ring:   pieces of a base enclosure (thick, round footprints, so the ring has no leaks)
- line:   pieces of a rock or root wall along an authored line (old ridges)
- mass:   pieces of the wall masses that fill the ground between lanes
- single: lone big props in the open middle field, to flank around
- cross:  long props laid across lanes with a walkable gap (log crossings, root arches)
- filler: small decoration tucked round wall pieces ("detail": thinned on Low)
`fill` is the share of the free ground between lanes that becomes wall mass.
"""

from __future__ import annotations

_FILL_MEADOW = [("mushroom_cluster", 2), ("stone_small", 2), ("grass_wall", 2), ("fern", 1), ("moss_patch", 1)]

KITS = {
    "meadow": dict(
        ring=[("boulder_huge", 3), ("boulder_huge_mossy", 2)],
        line=[("boulder_huge", 3), ("boulder_huge_cracked", 1), ("boulder_huge_mossy", 2)],
        mass=[("boulder_huge", 3), ("boulder_huge_mossy", 2), ("toadstool_giant", 3), ("parasol_giant", 2),
              ("bramble_wall", 1), ("stalk_tower", 1)],
        single=[("toadstool_giant", 2), ("standing_stone", 1), ("boulder_huge_mossy", 1)],
        cross=["log_crossing", "root_arch_giant"], filler=_FILL_MEADOW, fill=0.62),
    "forest": dict(
        ring=[("bracket_giant", 2), ("boulder_huge_mossy", 2)],
        line=[("boulder_huge_mossy", 2), ("bracket_giant", 1)],
        mass=[("toadstool_giant", 3), ("parasol_giant", 3), ("stalk_tower", 2), ("bracket_giant", 2), ("glowcap_giant", 1)],
        single=[("toadstool_giant", 2), ("parasol_giant", 1)],
        cross=["log_crossing", "root_arch_giant"], filler=[("mushroom_cluster", 3), ("fairy_ring", 1), ("leaf_giant", 1)],
        fill=0.85),
    "grove": dict(
        ring=[("bracket_giant", 2), ("boulder_huge_mossy", 2)],
        line=[("boulder_huge_mossy", 2), ("bracket_giant", 1)],
        mass=[("glowcap_giant", 3), ("toadstool_giant", 2), ("stalk_tower", 2), ("bracket_giant", 1), ("parasol_giant", 1)],
        single=[("glowcap_giant", 2), ("stalk_tower", 1)],
        cross=["root_arch_giant", "log_crossing"], filler=[("coral_fungus", 2), ("mushroom_cluster", 2), ("moss_patch", 1)],
        fill=0.72),
    "desert": dict(
        ring=[("mesa_sandstone", 2), ("boulder_huge_cracked", 2)],
        line=[("boulder_huge_cracked", 2), ("mesa_sandstone", 1)],
        mass=[("cactus_giant", 3), ("mesa_sandstone", 2), ("boulder_huge_cracked", 2), ("bones_giant", 1)],
        single=[("cactus_giant", 2), ("bones_giant", 1)],
        cross=[], filler=[("bush_dry", 2), ("stone_small", 2), ("cactus_pear", 1), ("bones_bleached", 1)], fill=0.5),
    "canyon": dict(
        ring=[("mesa_sandstone", 3), ("boulder_huge_cracked", 2)],
        line=[("mesa_sandstone", 2), ("boulder_huge_cracked", 2), ("standing_stone", 1)],
        mass=[("mesa_sandstone", 3), ("boulder_huge_cracked", 2), ("standing_stone", 1), ("cactus_giant", 1)],
        single=[("standing_stone", 2), ("bones_giant", 1)],
        cross=[], filler=[("stone_small", 2), ("bush_dry", 1), ("slate_slab", 1)], fill=0.62),
    "swamp": dict(
        ring=[("boulder_huge_mossy", 3), ("bracket_giant", 1)],
        line=[("boulder_huge_mossy", 2), ("bramble_wall", 1)],
        mass=[("boulder_huge_mossy", 2), ("bramble_wall", 2), ("bracket_giant", 2), ("toadstool_giant", 1),
              ("glowcap_giant", 1)],
        single=[("bracket_giant", 1), ("boulder_huge_mossy", 1)],
        cross=["root_arch_giant", "log_crossing"], filler=[("cattail", 2), ("reed", 2), ("grass_wall", 1)], fill=0.55),
    "flats": dict(
        ring=[("boulder_huge_cracked", 2), ("boulder_huge", 2)],
        line=[("boulder_huge", 2), ("standing_stone", 1), ("crystal_giant", 1)],
        mass=[("crystal_giant", 3), ("boulder_huge", 2), ("boulder_huge_cracked", 2), ("standing_stone", 1)],
        single=[("crystal_giant", 2), ("standing_stone", 1)],
        cross=[], filler=[("pebble_frozen", 2), ("icicle_cluster", 1), ("decal_gravel", 1)], fill=0.5),
}


def kit_for(sp: dict) -> dict:
    return KITS[sp.get("kit") or sp.get("theme") or "meadow"]
