"""Default icon specs for data ids the hand-made catalog (catalog.py) does not list yet.

The picture comes from the data: the creature family (faction, tags, id words) for units and
heroes, the role for buildings, and the first effect for abilities, drawn with the `marked`
glyph (that family glyph plus a dot code) so every id still gets its own silhouette. Hand-made
catalog entries always win. Defaults ship only the normal state; the client derives hover,
pressed and disabled at runtime (icon_library.gd)."""

from __future__ import annotations

from glyphs_marked import BITS


def _p(d: dict) -> tuple:
    return tuple(sorted(d.items()))


def _has(id_: str, tags: list, *words: str) -> bool:
    return any(w in id_ or w in tags for w in words)


def creature_glyph(id_: str, faction: str, tags: list) -> tuple[str, dict, str]:
    """(glyph, params, creature palette) for a unit or hero of this look."""
    if faction == "bees" or _has(id_, tags, "bee", "wasp", "hornet", "fly", "moth", "dragonfly", "flyer"):
        return "bee", {"pose": "stinger"}, "bee"
    if _has(id_, tags, "beetle", "scarab", "ladybug", "stag", "hercules", "weevil"):
        return "beetle_front", {"horn": "rhino"}, "beetle"
    if faction == "spiders" or _has(id_, tags, "spider", "tarantula", "widow", "weaver", "mite", "tick"):
        return "spider_face", {}, "spider"
    if _has(id_, tags, "centipede", "millipede", "worm", "leech", "slug", "plant", "fungus", "toad"):
        return "ant_side", {"legs": "run", "length": 1.3}, "ant"
    creature = "red_ant" if id_.startswith("red_") else "yellow_ant" if id_.startswith("yellow_") else "ant"
    return "ant_head", {}, creature


BUILDING_GLYPH = {"base": "hive", "supply": "fungus_garden", "economy": "feeder", "mutation": "chitin_forge",
                  "upgrade": "spire", "defense": "spitter_tower", "utility": "obelisk"}

# First effect type -> (aura emblem, school).
EFFECT = {
    "stat_mod": ("damage_up", "physical"), "damage": ("burn", "physical"), "dot": ("poison", "poison"),
    "heal": ("regen_up", "heal"), "heal_zone": ("regen_up", "heal"), "hot": ("regen_up", "heal"),
    "dash": ("haste", "physical"), "knockback": ("haste", "physical"), "stun": ("stun", "silk"),
    "root": ("root", "silk"), "spawn_eggs": ("brood", "earth"), "summon": ("brood", "earth"),
    "burrow": ("burrowed", "earth"), "reveal": ("reveal", "shadow"), "stealth": ("stealth", "shadow"),
    "ground_flyer": ("grounded", "silk"), "barrage": ("damage_up", "fire"), "mana": ("jelly", "heal"),
    "aggro_pull": ("howl", "silk"), "load": ("haste", "silk"), "unload": ("grounded", "earth"),
}


def ability_look(a: dict) -> tuple[str, str]:
    effects = a.get("effects") or [{}]
    emblem, school = EFFECT.get(effects[0].get("type", ""), ("eye", "shadow"))
    id_ = a["id"]
    if a.get("ignites") or any(w in id_ for w in ("fire", "burn", "ember", "flame")):
        school = "fire"
    elif "acid" in id_:
        school = "acid"
    return emblem, school


class Codes:
    """Hands out a distinct dot code per base glyph, in call order (callers iterate ids in a
    sorted order, so the result is deterministic)."""

    def __init__(self, start: int = 1) -> None:
        self._next: dict[tuple, int] = {}
        self._start = start

    def take(self, base: str, params: dict, id_: str) -> dict:
        key = (base, _p(params))
        code = self._next.get(key, self._start)
        if code >= 2 ** BITS:
            raise ValueError(f"defaults: more than {2 ** BITS - 1} icons share the {base} glyph")
        self._next[key] = code + 1
        return {"base": base, "base_params": repr(_p(params)), "code": code, "of": id_}
