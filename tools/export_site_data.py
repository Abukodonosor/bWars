#!/usr/bin/env python3
"""Export the game's data/ into web-site/data/*.json for the website.

The site never hand-copies stats: this script reads the same JSON the game
loads, applies the ant species (red, yellow) the way the sim does, and writes
one small file per playable race plus an index. Tags follow
client/scripts/ui/card_tags.gd so the site and the command card agree.

usage: python3 tools/export_site_data.py
"""
import glob
import json
import os
import re
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "data")
OUT = os.path.join(ROOT, "web-site", "data")
ICONS = os.path.join(ROOT, "client", "assets", "icons")
RENDERS = os.path.join(ROOT, "web-site", "img", "models")
SITE_ICONS = os.path.join(ROOT, "web-site", "img", "icons")

# Stage 1 playable races (docs/ROADMAP.md); bees and beetles are parked.
RACES = [("red_ants", "ants", "red_ants"), ("yellow_ants", "ants", "yellow_ants"),
         ("spiders", "spiders", None), ("termites", "termites", None),
         ("centipedes", "centipedes", None), ("wasps", "wasps", None),
         ("parasites", "parasites", None)]
ROLE_TAGS = {"supply": "SUPL", "economy": "ECO", "mutation": "MUT", "base": "BASE",
             "defense": "DEF", "upgrade": "UPG", "utility": "UTL"}
CASTER_TAGS = ("caster", "healer", "support")


def load_dir(sub):
    out = {}
    for p in sorted(glob.glob(os.path.join(DATA, sub, "**", "*.json"), recursive=True)):
        with open(p, encoding="utf-8") as f:
            d = json.load(f)
        if isinstance(d, dict) and "id" in d:
            out[d["id"]] = d
    return out


def load(path):
    with open(os.path.join(DATA, path), encoding="utf-8") as f:
        return json.load(f)


def deep_merge(base, over):
    out = dict(base)
    for k, v in over.items():
        out[k] = deep_merge(out[k], v) if isinstance(v, dict) and isinstance(out.get(k), dict) else v
    return out


def unit_tag(u, heroes):
    tags = set(u.get("tags", []))
    if u["id"] in heroes:
        return "HERO"
    if "worker" in tags:
        return "WORK"
    if "air" in tags:
        return "FLY"
    if tags & {"siege", "artillery"}:
        return "SIEGE"
    if "tank" in tags:
        return "TANK"
    cls = u.get("combat_class")
    if cls == "magic" or (cls is None and tags & set(CASTER_TAGS)):
        return "CASTER"
    if cls == "ranged" or (cls is None and u.get("attack", {}).get("kind") == "ranged"):
        return "RANGE"
    return "MELEE"


def building_tag(b, heroes):
    tags = set(b.get("tags", []))
    if b.get("role") == "base" or b.get("base_tier", 0) > 0:
        return "BASE"
    if tags & {"altar", "tavern"} or any(u in heroes or u.startswith("hero_") for u in b.get("produces", [])):
        return "HERO"
    if b.get("role") in ROLE_TAGS:
        return ROLE_TAGS[b["role"]]
    return "ECO" if b.get("income") else ("SUPL" if b.get("supply", 0) > 0 else "UTL")


def fmt_cost(c):
    parts = [f"{v} {k}" for k, v in (c or {}).items() if v]
    return ", ".join(parts) or "free"


def fill(text, values):
    """Fill the tooltip placeholders the site can know; drop sentences it cannot."""
    text = text or ""
    for k, v in values.items():
        text = text.replace("{" + k + "}", str(v))
    sentences = re.split(r"(?<=[.!?])\s+", text)
    return " ".join(s for s in sentences if "{" not in s).strip()


def counters(tooltip):
    good = re.search(r"Good against ([^.]+)\.", tooltip or "")
    weak = re.search(r"Weak against ([^.]+)\.", tooltip or "")
    return (good.group(1) if good else ""), (weak.group(1) if weak else "")


def picture(race, kind, uid):
    """A Godot render when tools/render_models made one, else the game icon."""
    for ext in ("webp", "png"):
        if os.path.isfile(os.path.join(RENDERS, race, f"{uid}.{ext}")):
            return f"img/models/{race}/{uid}.{ext}"
    src = os.path.join(ICONS, kind, f"{uid}.svg")
    if os.path.isfile(src):
        dst = os.path.join(SITE_ICONS, kind, f"{uid}.svg")
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copyfile(src, dst)
        return f"img/icons/{kind}/{uid}.svg"
    return ""


def unit_entry(race, u, heroes, made_by):
    atk = u.get("attack", {})
    vals = {"damage": atk.get("dmg", 0), "armor": u.get("armor", 0), "hp": u.get("hp", 0),
            "range": atk.get("range", 0), "speed": u.get("speed", 0), "supply": u.get("supply", 0),
            "armor_type": u.get("armor_type", ""), "cost": fmt_cost(u.get("cost"))}
    tip = fill(u.get("tooltip"), vals)
    good, weak = counters(tip)
    return {"id": u["id"], "name": u.get("name", u["id"]), "tier": u.get("tier", 1),
            "tag": unit_tag(u, heroes), "hp": u.get("hp", 0), "armor": u.get("armor", 0),
            "armor_type": u.get("armor_type", ""), "speed": round(u.get("speed", 0), 2),
            "damage": atk.get("dmg", 0), "attack": atk.get("kind", ""), "range": atk.get("range", 0),
            "cooldown": atk.get("cooldown", 0), "damage_type": atk.get("damage_type", ""),
            "air": "air" in u.get("tags", []), "supply": u.get("supply", 0),
            "description": u.get("description", ""), "tooltip": tip, "good_vs": good, "weak_vs": weak,
            "made_by": made_by.get(u["id"], []), "img": picture(race, "units", u["id"])}


def hero_entry(race, h):
    s = h.get("base_stats", {})
    atk = s.get("attack", {})
    return {"id": h["id"], "name": h.get("name", h["id"]), "tag": "HERO", "primary": h.get("primary", ""),
            "hp": s.get("hp", 0), "armor": s.get("armor", 0), "speed": round(s.get("speed", 0), 2),
            "damage": atk.get("dmg", 0), "attack": atk.get("kind", ""), "range": atk.get("range", 0),
            "element": h.get("affinity", {}).get("element", ""), "cost": h.get("cost", {}),
            "description": h.get("description", ""), "img": picture(race, "heroes", h["id"])}


def build_keys(race_name):
    """Building name -> hotkey, read from the per-race table in docs/BUILD_SLOTS.md."""
    keys = {}
    with open(os.path.join(ROOT, "docs", "BUILD_SLOTS.md"), encoding="utf-8") as f:
        for line in f:
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if len(cells) > 3 and cells[0] == race_name:
                for c in cells[2:]:
                    m = re.match(r"(.+) \((\w)\)$", c)
                    if m:
                        keys[m.group(1)] = (cells[1], m.group(2))
    return keys


def export_race(race, faction_id, species_id, db):
    faction = load(f"factions/{faction_id}.json")
    species = load(f"factions/species/{species_id}.json") if species_id else {}
    add, rem, over = species.get("add", {}), species.get("remove", {}), species.get("override", {})
    # What a sibling species adds is theirs alone (red never gets the yellow tunnels).
    others = {}
    for _race, f_id, sp in RACES:
        if f_id == faction_id and sp and sp != species_id:
            for kind, ids in load(f"factions/species/{sp}.json").get("add", {}).items():
                others.setdefault(kind, set()).update(ids)

    def pick(kind, table):
        ids = {k for k, v in table.items() if v.get("faction") == faction_id} - others.get(kind, set())
        ids = (ids | set(add.get(kind, []))) - set(rem.get(kind, []))
        return {i: deep_merge(table[i], over.get(kind, {}).get(i, {})) for i in sorted(ids) if i in table}

    units, buildings = pick("units", db["units"]), pick("buildings", db["buildings"])
    muts = {k: v for k, v in db["mutations"].items()
            if v.get("building") in buildings and k not in rem.get("mutations", [])
            and k not in others.get("mutations", set())}
    muts.update({k: db["mutations"][k] for k in add.get("mutations", []) if k in db["mutations"]})
    heroes = {h: db["heroes"][h] for h in faction.get("heroes", []) if h in db["heroes"]}

    made_by, tree = {}, []
    for m in muts.values():
        b = buildings.get(m.get("building"), {})
        step = {"from": m.get("from_unit"), "to": m.get("to_unit"), "building": m.get("building"),
                "building_name": b.get("name", m.get("building")), "cost": m.get("cost", {}),
                "time": m.get("time", 0), "base_tier": m.get("requires_base_tier", 1)}
        if step["to"] in units and step["from"] in units:
            tree.append(step)
            made_by.setdefault(step["to"], []).append(step)
    for sf in db["super_forms"]:
        if sf.get("faction") == faction_id and sf.get("unit") in units:
            b = buildings.get(sf.get("building"), {})
            made_by.setdefault(sf["unit"], []).append(
                {"from": "*", "to": sf["unit"], "building": sf.get("building"),
                 "building_name": b.get("name", ""), "cost": sf.get("cost", {}), "time": sf.get("time", 0),
                 "note": sf.get("description", "")})

    worker = faction.get("worker")
    playable = {worker} | set(made_by)
    for b in buildings.values():
        playable |= {u for u in b.get("produces", []) if u in units}
    keys = build_keys(_short(faction))
    unit_names = {i: u.get("name", i) for i, u in units.items()}

    blist = []
    for b in buildings.values():
        page, key = keys.get(b.get("name", ""), ("", ""))
        blist.append({
            "id": b["id"], "name": b.get("name", b["id"]), "tag": building_tag(b, heroes),
            "tier": b.get("tier", 1), "hp": b.get("hp", 0), "armor": b.get("armor", 0),
            "cost": b.get("cost", {}), "page": page, "key": key,
            "base_tier": b.get("requires_base_tier", 1),
            "requires": [buildings.get(r, {}).get("name", r) for r in b.get("requires", [])],
            "mutates_into": sorted({unit_names.get(muts[m]["to_unit"], "") for m in b.get("mutates", [])
                                    if m in muts and muts[m].get("to_unit") in units}),
            "description": b.get("description", ""),
            "tooltip": fill(b.get("tooltip"), {"cost": fmt_cost(b.get("cost"))}),
            "img": picture(race, "buildings", b["id"])})

    combos = [{"name": c.get("name", c["id"]), "description": c.get("description", ""),
               "steps": [{"unit": unit_names.get(s.get("unit"), s.get("unit", "")), "role": s.get("role", "")}
                         for s in c.get("steps", [])],
               "result": c.get("result", ""), "counter": c.get("counter", "")}
              for c in db["combos"].values() if c.get("race") == faction_id]

    return {"id": race, "faction": faction_id,
            "name": species.get("name") or faction.get("name"),
            "description": species.get("description") or faction.get("description", ""),
            "color": species.get("color", ""), "worker": worker,
            "units": [unit_entry(race, units[i], heroes, made_by) for i in sorted(playable) if i in units],
            "heroes": [hero_entry(race, h) for h in heroes.values()],
            "buildings": sorted(blist, key=lambda b: (b["tier"], b["name"])),
            "tree": tree, "combos": combos}


def _short(faction):
    # BUILD_SLOTS.md names races by their short plural ("Centipedes"), not the long title.
    return faction["id"].capitalize()


def main():
    db = {k: load_dir(k) for k in ("units", "buildings", "mutations", "heroes", "combos")}
    db["super_forms"] = load("evolution/super_forms.json")
    os.makedirs(OUT, exist_ok=True)
    index = []
    for race, faction_id, species_id in RACES:
        r = export_race(race, faction_id, species_id, db)
        with open(os.path.join(OUT, f"{race}.json"), "w", encoding="utf-8") as f:
            json.dump(r, f, separators=(",", ":"), ensure_ascii=False)
        index.append({"id": race, "name": r["name"], "color": r["color"], "description": r["description"],
                      "units": len(r["units"]), "heroes": len(r["heroes"]), "buildings": len(r["buildings"])})
        print(f"{race:12} {len(r['units']):3} units {len(r['heroes']):2} heroes "
              f"{len(r['buildings']):2} buildings {len(r['tree']):3} mutations {len(r['combos'])} combos")
    with open(os.path.join(OUT, "index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, indent=1, ensure_ascii=False)


if __name__ == "__main__":
    main()
