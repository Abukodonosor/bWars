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

import catalog_food
import catalog_race_buildings
import catalog_combos
import catalog_parasites
import catalog_races
import catalog_termites
import defaults
from catalog_tables import BUFFS, BUILDINGS, ORDERS, RESOURCES, UI, UNIT_CREATURE, UNITS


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


# Race buildings (docs/building_identity.md): race backdrop + role prop.
BUILDINGS.update(catalog_race_buildings.BUILDINGS)
# Food drop-offs: the race's food in a low basin, like the models.
BUILDINGS.update(catalog_food.BUILDINGS)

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

