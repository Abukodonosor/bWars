"""Per-theme terrain palettes and doodad sets for tools/gen_cave_map.py.

Order of every palette matches cave_carve's cell codes:
WALL, FLOOR, PACKED, MUD, WATER, CHASM, BRIDGE. Walls and chasms are not
ground (flyers still cross them); walls block vision; neither is liquid, so
the renderer draws no water sheet on them.
"""

from __future__ import annotations

# (id, name, colour) per cell code; flags are shared below.
PALETTES = {
    "cave": [("rock_wall", "Rock wall", "#2c2b2e"), ("wet_stone", "Wet stone", "#4a4f55"),
             ("packed_earth", "Packed earth", "#5e4b3a"), ("mud", "Mud", "#3d3328"),
             ("cave_pool", "Cave pool", "#1f4a5a"), ("chasm", "Chasm", "#0c0b0e"),
             ("stone_bridge", "Stone bridge", "#6a6460")],
    "nest": [("resin_wall", "Resin wall", "#3e2a18"), ("tunnel_earth", "Tunnel earth", "#6b4a2e"),
             ("chamber_floor", "Chamber floor", "#7a5636"), ("fungus_bed", "Fungus bed", "#5a5a3a"),
             ("nectar_pool", "Nectar pool", "#a8741c"), ("brood_pit", "Brood pit", "#1a0f08"),
             ("wax_bridge", "Wax bridge", "#c9a14a")],
    "tree": [("bark_wall", "Bark wall", "#3b2616"), ("heartwood", "Heartwood", "#8a6238"),
             ("growth_rings", "Growth rings", "#9c7444"), ("rotten_pulp", "Rotten pulp", "#5b4127"),
             ("sap_pool", "Sap pool", "#c77d1c"), ("hollow_drop", "Hollow drop", "#120a05"),
             ("root_bridge", "Root bridge", "#6e4a2a")],
    "log": [("mossy_bark", "Mossy bark", "#34402a"), ("soft_wood", "Soft wood", "#6e5232"),
            ("beetle_gallery", "Beetle gallery", "#7d6040"), ("decay", "Decay", "#4a3a24"),
            ("rain_puddle", "Rain puddle", "#34505a"), ("rot_hole", "Rot hole", "#0f0c08"),
            ("fallen_twig", "Fallen twig", "#8a6a40")],
    "anthill": [("soil_wall", "Soil wall", "#4a3424"), ("packed_soil", "Packed soil", "#7a5a3a"),
                ("chamber_soil", "Chamber soil", "#8a6845"), ("damp_soil", "Damp soil", "#5a4430"),
                ("seep", "Seep", "#3a4a50"), ("shaft", "Shaft", "#120c08"),
                ("pebble_span", "Pebble span", "#8f8a80")],
    "stone": [("stone", "Stone", "#5a5a58"), ("damp_soil", "Damp soil", "#4e3e2e"),
              ("firm_soil", "Firm soil", "#5f4c38"), ("wet_soil", "Wet soil", "#3c3024"),
              ("puddle", "Puddle", "#2e4652"), ("crack", "Crack", "#0c0c0c"),
              ("root_span", "Root span", "#6a5034")],
}

# pathing, speed, buildable, diggable, extra flags (by cell code)
FLAGS = [
    (["air"], 1.0, False, False, {"blocks_vision": True, "liquid": False}),
    (["ground", "air"], 1.0, True, True, {}),
    (["ground", "air"], 1.0, True, True, {}),
    (["ground", "air"], 0.7, False, True, {}),
    (["air"], 1.0, False, False, {}),
    (["air"], 1.0, False, False, {"liquid": False}),
    (["ground", "air"], 1.0, False, False, {}),
]

# Doodad kinds: along walls, scattered on open floor, next to minerals, next to food.
DOODADS = {
    "cave": {"edge": ["stalagmite", "boulder", "hanging_roots", "stalactite"], "floor": ["glow_fungus", "pebble", "boulder"],
             "minerals": ["crystal_teal", "crystal_amber"], "food": ["glow_fungus", "larva"]},
    "nest": {"edge": ["resin_blob", "wax_comb", "hanging_roots", "chewed_wood"], "floor": ["egg_cluster", "larva"],
             "minerals": ["crystal_amber"], "food": ["fungus_garden", "larva"]},
    "tree": {"edge": ["bark_chunk", "shelf_fungus", "sap_drip", "hanging_roots"], "floor": ["chewed_wood", "glow_fungus"],
             "minerals": ["crystal_amber"], "food": ["shelf_fungus", "fungus_garden"]},
    "log": {"edge": ["shelf_fungus", "bark_chunk", "damp_moss"], "floor": ["mushroom", "glow_fungus", "chewed_wood"],
            "minerals": ["crystal_teal"], "food": ["mushroom", "shelf_fungus"]},
    "anthill": {"edge": ["pebble", "boulder", "hanging_roots"], "floor": ["pebble", "egg_cluster", "larva"],
                "minerals": ["crystal_amber"], "food": ["larva", "fungus_garden"]},
    "stone": {"edge": ["hanging_roots", "damp_moss", "pebble"], "floor": ["pill_bug", "pebble", "damp_moss"],
              "minerals": ["crystal_teal"], "food": ["mushroom"]},
}


def terrain_types(theme: str) -> list[dict]:
    out = []
    for (tid, name, color), (pathing, speed, build, dig, extra) in zip(PALETTES[theme], FLAGS):
        t = {"id": tid, "name": name, "color": color, "pathing": pathing, "speed": speed,
             "buildable": build, "diggable": dig}
        t.update(extra)
        out.append(t)
    return out
