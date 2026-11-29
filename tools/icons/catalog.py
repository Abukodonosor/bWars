"""What to draw for every id: glyph + parameters + palette + background.

Data ids (units, buildings, heroes and their forms, abilities, mutations)
come from data/; orders, resources, buffs and UI marks are listed here. A
data id with no entry is an error: the generator fails loudly so a new unit
never ships with a blank button (the game's icon_library still has a
procedural fallback for ids added after the last generator run)."""

from __future__ import annotations

import json
from dataclasses import dataclass
from pathlib import Path

import catalog_race_buildings
import catalog_combos
import catalog_parasites
import catalog_races
import catalog_termites
import defaults


@dataclass(frozen=True)
class Spec:
    id: str
    kind: str            # output folder: units, buildings, heroes, abilities, ...
    glyph: str           # glyph function name (glyphs_*.py)
    params: tuple        # sorted (name, value) pairs passed to the glyph
    creature: str | None  # creature palette (style.CREATURES) or None
    faction: str         # accent colour key (style.FACTIONS)
    school: str | None = None  # ability school / buff polarity ("good" | "bad")
    name: str = ""
    minimap: bool = False
    default: bool = False  # from defaults.py: normal state only

    @property
    def signature(self) -> tuple:
        """What makes a silhouette: two icons may never share it."""
        return (self.glyph, self.params)


def _p(d: dict | None) -> tuple:
    return tuple(sorted((d or {}).items()))


UNITS = {
    "ant_worker": ("ant_head", {"mandibles": "small", "prop": "crumb"}),
    "ant_soldier": ("ant_head", {"mandibles": "big", "crest": True}),
    "ant_major": ("ant_head", {"mandibles": "huge", "spikes": 3, "crest": True}),
    "ant_broodling": ("ant_head", {"mandibles": "tiny", "size": 0.72, "prop": "eggshell"}),
    "ant_spitter": ("ant_side", {"gaster": "acid"}),
    "red_fire_spitter": ("ant_side", {"gaster": "fire"}),
    "yellow_runner": ("ant_side", {"legs": "run", "length": 1.3}),
    "ant_rhino_beetle": ("beetle_front", {}),
    "spider_spiderling": ("spider_face", {"size": 0.82, "eye": 7.0, "prop": "silkball"}),
    "spider_hatchling": ("spider_face", {"size": 0.6, "eye": 7.5, "prop": "eggshell"}),
    "spider_weaver": ("spider_top", {"marking": "chevrons", "thread": True, "slim": True}),
    "spider_widow": ("spider_top", {"marking": "hourglass", "legs_len": 1.1}),
    "spider_trapdoor": ("trapdoor_peek", {}),
    "spider_giant_tarantula": ("spider_face", {"fangs": "huge", "fur": True, "bands": True}),
    "ant_nurse": ("ant_head", {"mandibles": "small", "prop": "nursedrop"}),
    "ant_jelly_carrier": ("ant_side", {"gaster": "jelly"}),
    "spider_silk_healer": ("spider_top", {"marking": "cross"}),
    "spider_cocoon_tender": ("spider_face", {"size": 0.9, "prop": "cocoon"}),
}

UNIT_CREATURE = {
    "ant_rhino_beetle": "beetle", "spider_widow": "widow", "spider_giant_tarantula": "tarantula",
    "spider_weaver": "weaver", "spider_silk_healer": "weaver",
}

# Termites (catalog_termites.py): own palettes, distinct parameters.
UNITS.update({k: (g, prm) for k, (g, prm, _c) in catalog_termites.UNITS.items()})
UNIT_CREATURE.update({k: c for k, (_g, _prm, c) in catalog_termites.UNITS.items()})
# Centipedes and wasps (catalog_races.py), the same way.
UNITS.update({k: (g, prm) for k, (g, prm, _c) in catalog_races.UNITS.items()})
UNIT_CREATURE.update({k: c for k, (_g, _prm, c) in catalog_races.UNITS.items()})
# Parasites (catalog_parasites.py), own pool.
UNITS.update({k: (g, prm) for k, (g, prm, _c) in catalog_parasites.UNITS.items()})
UNIT_CREATURE.update({k: c for k, (_g, _prm, c) in catalog_parasites.UNITS.items()})

BUILDINGS = {
    "ant_hive": ("hive", {}),
    "ant_house": ("fungus_garden", {}),
    "ant_feeder": ("feeder", {"style": "ant"}),
    "ant_chitin_forge": ("chitin_forge", {}),
    "ant_venom_nest": ("nest_mound", {"emblem": "acid"}),
    "red_ember_nest": ("nest_mound", {"emblem": "fire"}),
    "ant_caste_chamber": ("caste_chamber", {}),
    "ant_beetle_pen": ("beetle_pen", {}),
    "ant_royal_altar": ("royal_altar", {"style": "ant"}),
    "ant_upgrade_spire": ("spire", {"style": "ant"}),
    "ant_spitter_mound": ("spitter_tower", {}),
    "ant_tunnel_entrance": ("tunnel", {"style": "plain"}),
    "yellow_tunnel_mouth": ("tunnel", {"style": "mouth"}),
    "yellow_tunnel_network": ("tunnel", {"style": "network"}),
    "neutral_burrow_entrance": ("tunnel", {"style": "stone"}),
    "spider_nest": ("web_nest", {}),
    "spider_house": ("cocoon_larder", {}),
    "spider_silk_loom": ("silk_loom", {}),
    "spider_venom_den": ("venom_den", {}),
    "spider_ambush_burrow": ("ambush_burrow", {}),
    "spider_brood_throne": ("brood_throne", {}),
    "spider_shrine": ("obelisk", {}),
    "spider_upgrade_spire": ("spire", {"style": "spider"}),
    "spider_silk_tunnel": ("tunnel", {"style": "silk"}),
    "spider_web_trap": ("web_trap", {}),
}

# Race buildings (docs/building_identity.md): race backdrop + role prop.
BUILDINGS.update(catalog_race_buildings.BUILDINGS)

HERO_GLYPH = {"hero_queen_ant": ("queen", "ant"), "hero_matriarch_spider": ("matriarch", "spider")}

# id -> (glyph, params, school)
ABILITIES = {
    "ant_beetle_charge": ("charge", {"horn": True}, "physical"),
    "ant_major_shield_wall": ("shield_wall", {}, "physical"),
    "ant_soldier_charge": ("charge", {"horn": False}, "physical"),
    "ant_spitter_acid_arc": ("acid_arc", {}, "acid"),
    "bee_stinger_burst": ("stinger_burst", {}, "physical"),
    "matriarch_ambush_aura": ("aura", {"emblem": "eye"}, "shadow"),
    "matriarch_cocoon": ("cocoon", {}, "silk"),
    "matriarch_egg_sac": ("egg_sac", {"brood": "spiderling"}, "earth"),
    "matriarch_great_web": ("great_web", {}, "silk"),
    "matriarch_hunting_call": ("aura", {"emblem": "howl"}, "shadow"),
    "matriarch_silk_venom": ("silk_venom", {}, "poison"),
    "matriarch_trapdoor_sac": ("egg_sac", {"brood": "trapdoor"}, "earth"),
    "matriarch_venom_fang": ("venom_fang", {}, "poison"),
    "matriarch_web_skin": ("aura", {"emblem": "webplate"}, "silk"),
    "matriarch_web_snare": ("web_snare", {}, "silk"),
    "matriarch_widow_sac": ("egg_sac", {"brood": "widow"}, "poison"),
    "queen_colony_aura": ("aura", {"emblem": "brood"}, "heal"),
    "queen_elite_egg": ("egg_clutch", {"brood": "elite"}, "earth"),
    "queen_empress_roar": ("roar", {}, "physical"),
    "queen_formic_spray": ("spray", {}, "acid"),
    "queen_lay_eggs": ("egg_clutch", {"brood": "broodling"}, "earth"),
    "queen_pheromone_trail": ("aura", {"emblem": "trail"}, "heal"),
    "queen_regal_carapace": ("aura", {"emblem": "carapace"}, "physical"),
    "queen_royal_jelly": ("royal_jelly", {}, "heal"),
    "queen_soldier_egg": ("egg_clutch", {"brood": "soldier"}, "earth"),
    "queen_spitter_egg": ("egg_clutch", {"brood": "spitter"}, "acid"),
    "queen_swarm_call": ("swarm_call", {}, "shadow"),
    "queen_wing_buffet": ("wing_buffet", {}, "physical"),
    "red_burning_venom": ("burning_venom", {}, "fire"),
    "spider_burrow": ("dig", {"way": "down", "who": "spider"}, "earth"),
    "spider_neurotoxin": ("neurotoxin", {}, "poison"),
    "spider_tarantula_stomp": ("stomp", {}, "earth"),
    "spider_web_shot": ("web_shot", {}, "silk"),
    "ant_healing_spit": ("heal_spit", {"strength": "small"}, "heal"),
    "ant_nurse_spit": ("heal_spit", {"strength": "strong"}, "heal"),
    "ant_jelly_pulse": ("aura", {"emblem": "jelly"}, "heal"),
    "spider_regen_cocoon": ("cocoon_zone", {}, "heal"),
    "spider_silk_patch": ("silk_patch", {}, "silk"),
    "spider_silk_wrap": ("silk_wrap", {}, "heal"),
}

ABILITY_CREATURE = {"ant_beetle_charge": "beetle", "bee_stinger_burst": "bee", "spider_tarantula_stomp": "tarantula"}

# Command card orders: the action ids used by client/scripts/ui/command_card.gd.
ORDERS = {
    "move": ("order", {"what": "move"}),
    "stop": ("order", {"what": "stop"}),
    "hold": ("order", {"what": "hold"}),
    "attack": ("order", {"what": "attack"}),
    "patrol": ("order", {"what": "patrol"}),
    "gather": ("order", {"what": "gather"}),
    "build_page": ("order", {"what": "build"}),
    "mutate_page": ("order", {"what": "mutate"}),
    "burrow": ("dig", {"way": "down", "who": "order"}),
    "unburrow": ("dig", {"way": "up", "who": "order"}),
    "rally": ("order", {"what": "rally"}),
    "spellbook_page": ("order", {"what": "spellbook"}),
    "learn_page": ("order", {"what": "learn"}),
    "back": ("order", {"what": "back"}),
    "cancel": ("order", {"what": "cancel"}),
}

RESOURCES = ("food", "minerals", "supply", "time")

# Buff icons keyed by effect: see icon_library.gd buff_icon_id().
BUFFS = {
    "armor_up": "good", "armor_down": "bad", "attack_speed_up": "good", "attack_speed_down": "bad",
    "damage_up": "good", "damage_down": "bad", "regen_up": "good", "regen_down": "bad", "haste": "good",
    "slow": "bad", "stun": "bad", "root": "bad", "poison": "bad", "burn": "bad", "grounded": "bad",
    "reveal": "bad", "stealth": "good", "burrowed": "good",
}

UI = ("lock", "learn", "skill_point", "autocast", "empty", "unknown")


def _accent_for(id_: str, faction: str) -> str:
    if id_.startswith("red_"):
        return "red_ants"
    if id_.startswith("yellow_"):
        return "yellow_ants"
    return faction or "none"


def _ability_faction(id_: str) -> str:
    if catalog_parasites.ability_faction(id_):
        return "parasites"
    if catalog_races.ability_faction(id_):
        return catalog_races.ability_faction(id_)
    if catalog_termites.owns(id_):
        return "termites"
    if id_.startswith("red_"):
        return "red_ants"
    if id_.startswith(("queen_", "ant_")):
        return "ants"
    if id_.startswith(("matriarch_", "spider_")):
        return "spiders"
    return "none"


def _ant_creature(id_: str) -> str:
    if id_.startswith("red_"):
        return "red_ant"
    if id_.startswith("yellow_"):
        return "yellow_ant"
    return "ant"


def _load(data: Path, sub: str) -> list[dict]:
    out = []
    paths = sorted((data / sub).rglob("*.json")) + sorted((data / "neutral" / sub).rglob("*.json"))
    for path in paths:
        obj = json.loads(path.read_text())
        out.extend(obj if isinstance(obj, list) else [obj])
    return out


class MissingIcon(Exception):
    pass


def build(data: Path) -> list[Spec]:
    specs: list[Spec] = []
    missing: list[str] = []
    units = {u["id"]: u for u in _load(data, "units")}

    shared, own, races = defaults.Codes(), defaults.Codes(), defaults.Codes()
    combos = defaults.Codes(catalog_combos.POOL_START)
    parasites = defaults.Codes(catalog_parasites.POOL_START)

    class _Pick:
        @staticmethod
        def take(g, params, id_):
            if catalog_combos.owns(id_):
                return combos.take(g, params, id_)
            if catalog_parasites.owns(id_):
                return parasites.take(g, params, id_)
            if catalog_races.owns(id_):
                return races.take(g, params, id_)
            return (own if catalog_termites.owns(id_) else shared).take(g, params, id_)

    codes = _Pick()

    def unit_spec(uid: str, kind="units") -> Spec | None:
        u = units.get(uid, {})
        fac = u.get("faction", "none")
        if uid not in UNITS:
            if uid not in units:
                missing.append(f"units/{uid}")
                return None
            g, params, creature = defaults.creature_glyph(uid, fac, u.get("tags", []))
            return Spec(uid, kind, "marked", _p(codes.take(g, params, uid)), creature, _accent_for(uid, fac),
                        name=u.get("name", uid), minimap=True, default=True)
        g, params = UNITS[uid]
        creature = UNIT_CREATURE.get(uid) or ("spider" if fac == "spiders" else _ant_creature(uid))
        return Spec(uid, kind, g, _p(params), creature, _accent_for(uid, fac), name=u.get("name", uid), minimap=True)

    for uid in sorted(units):
        s = unit_spec(uid)
        if s:
            specs.append(s)

    for b in sorted(_load(data, "buildings"), key=lambda x: x["id"]):
        fac = b.get("faction", "none")
        if b["id"] not in BUILDINGS:
            g = defaults.BUILDING_GLYPH.get(b.get("role", ""), "obelisk")
            specs.append(Spec(b["id"], "buildings", "marked", _p(codes.take(g, {}, b["id"])),
                              "spider" if fac == "spiders" else "ant", _accent_for(b["id"], fac),
                              name=b.get("name", b["id"]), minimap=True, default=True))
            continue
        g, params = BUILDINGS[b["id"]]
        creature = "spider" if fac == "spiders" else "ant"
        specs.append(Spec(b["id"], "buildings", g, _p(params), creature, _accent_for(b["id"], fac),
                          name=b.get("name", b["id"]), minimap=True))

    for h in sorted(_load(data, "heroes"), key=lambda x: x["id"]):
        if h["id"] not in HERO_GLYPH:
            fac = h.get("faction", "none")
            g, params, creature = defaults.creature_glyph(h["id"], fac, h.get("tags", []))
            for i, hid in enumerate([h["id"]] + [x["id"] for x in h.get("forms", [])]):
                nm = h["name"] if i == 0 else h["forms"][i - 1].get("name", "")
                specs.append(Spec(hid, "heroes", "marked", _p(codes.take(g, params, hid)), creature,
                                  _accent_for(hid, fac), name=nm, minimap=i == 0, default=True))
            continue
        g, creature = HERO_GLYPH[h["id"]]
        fac = h.get("faction", "none")
        specs.append(Spec(h["id"], "heroes", g, _p({"form": "base"}), creature, fac, name=h["name"], minimap=True))
        forms = h.get("forms", [])
        for form, kind in zip(forms, ("hybrid", "apex")):
            specs.append(Spec(form["id"], "heroes", g, _p({"form": kind}), creature, fac, name=form.get("name", "")))
        if len(forms) > 2:
            missing.extend(f"heroes/{x['id']}" for x in forms[2:])

    # Loot items load as abilities too (sim/data_loader.gd).
    for a in sorted(_load(data, "abilities") + _load(data, "loot"), key=lambda x: x["id"]):
        if a["id"] not in ABILITIES:
            emblem, school = defaults.ability_look(a)
            fac = _ability_faction(a["id"])
            specs.append(Spec(a["id"], "abilities", "marked", _p(codes.take("aura", {"emblem": emblem}, a["id"])),
                              "spider" if fac == "spiders" else _ant_creature(a["id"]), fac, school,
                              name=a.get("name", ""), default=True))
            continue
        g, params, school = ABILITIES[a["id"]]
        fac = _ability_faction(a["id"])
        creature = ABILITY_CREATURE.get(a["id"]) or ("spider" if fac == "spiders" else _ant_creature(a["id"]))
        specs.append(Spec(a["id"], "abilities", g, _p(params), creature, fac, school, name=a.get("name", "")))

    for m in sorted(_load(data, "mutations"), key=lambda x: x["id"]):
        # Fusions name outputs and inputs instead of to_unit / from_unit.
        target = unit_spec(m.get("to_unit") or m["outputs"][0]["unit"])
        if target is None:
            continue
        # A species route (yellow_worker_to_...) shows the species' chitin and accent.
        species = _accent_for(m["id"].removeprefix("mut_"), target.faction)
        params = {"to": target.glyph, "glyph_params": repr(target.params), "from_unit": m.get("from_unit") or m["inputs"][0]["match"],
                  "species": species}
        creature = target.creature
        if species in ("red_ants", "yellow_ants") and creature in ("ant", "red_ant", "yellow_ant"):
            creature = "red_ant" if species == "red_ants" else "yellow_ant"
        specs.append(Spec(m["id"], "mutations", "mutation", _p(params), creature, species,
                          name=f"Mutate into {target.name}", default=target.default))

    for oid, (g, params) in ORDERS.items():
        specs.append(Spec(oid, "orders", g, _p(params), "ant", "none", name=oid.replace("_page", "").title()))
    for r in RESOURCES:
        specs.append(Spec(r, "resources", "resource", _p({"what": r}), None, "none", name=r.title()))
    for bid, pol in BUFFS.items():
        specs.append(Spec(bid, "buffs", "buff", _p({"emblem": bid}), None, "none", pol,
                          name=bid.replace("_", " ").title()))
    for u in UI:
        specs.append(Spec(u, "ui", "ui_mark", _p({"what": u}), None, "none", name=u.replace("_", " ").title()))

    if missing:
        raise MissingIcon("no icon mapping for: " + ", ".join(missing)
                          + " (add them to tools/icons/catalog.py)")
    return specs

