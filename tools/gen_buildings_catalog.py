"""Writes docs/buildings/catalog.md, the building numbers table, from data/buildings so the doc
cannot drift from the data (tools/tests/test_buildings_doc.py checks it).
    python3 tools/gen_buildings_catalog.py [--check]
Purpose and visual briefs stay hand-written in docs/buildings/<faction>.md."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
DATA = REPO / "data"
OUT = REPO / "docs" / "buildings" / "catalog.md"
FACTION_ORDER = ["ants", "spiders", "bees", "neutral"]
# slot groups (schema/building.schema.json "slot"): the user's 14-18 per race rule.
CORE = ["base", "house", "feeder", "mutation_tower", "upgrade_tower", "healer"]
SOLDIER = ["melee_tank", "skirmisher", "ranged", "siege", "trap_layer", "flyer_special", "capital"]
ROSTERS = {"ants": ["", "red_ants", "yellow_ants"], "spiders": [""]}
COLUMNS = ["id", "faction", "species", "role", "slot", "tier", "workers", "cost", "time", "requires", "produces / mutates"]

HEADER = """# Buildings: catalog (generated)

Generated from `data/buildings` by `python3 tools/gen_buildings_catalog.py`; do not edit by hand.
Rules and materials: [../BUILDINGS.md](../BUILDINGS.md). Briefs: the faction files in this folder.

`species` is blank for base faction content, `+x` if only species x has it, and `-x` if species x removes it.
Under *produces / mutates*, `a > b` means a worker or unit `a` mutates into `b` inside the building.
**Workers** are `build.workers_required`-`build.workers_max`; **time** is seconds with the required crew;
**cost** is food/minerals.
"""


def _step(m: dict) -> str:
    """'from > to'; a fusion lists its inputs and outputs."""
    src = m.get("from_unit") or " + ".join(i["match"] for i in m.get("inputs", []))
    dst = m.get("to_unit") or " + ".join(o["unit"] for o in m.get("outputs", []))
    return f"{src} > {dst}"


def _made(m: dict) -> list[str]:
    """The units a mutation or fusion recipe makes."""
    return [m["to_unit"]] if "to_unit" in m else [o["unit"] for o in m.get("outputs", [])]


def _load(sub: str) -> dict[str, dict]:
    out = {}
    for p in sorted((DATA / sub).rglob("*.json")):
        d = json.loads(p.read_text(encoding="utf-8"))
        for obj in d if isinstance(d, list) else [d]:
            out[obj["id"]] = obj
    return out


def _species_marks() -> dict[str, list[str]]:
    marks: dict[str, list[str]] = {}
    for s in _load("factions/species").values():
        for action, sign in (("add", "+"), ("remove", "-")):
            for bid in s.get(action, {}).get("buildings", []):
                marks.setdefault(bid, []).append(sign + s["id"])
    return marks


def _num(v) -> str:
    return str(int(v)) if float(v).is_integer() else str(v)


def row(d: dict, mutations: dict, marks: dict) -> list[str]:
    build, cost = d.get("build"), d.get("cost")
    outputs = list(d["produces"]) + [_step(mutations[m]) for m in d["mutates"]]
    return [
        d["id"], d["faction"], " ".join(sorted(marks.get(d["id"], []))), d.get("role", ""), d.get("slot", "-"),
        str(d["tier"]) if "tier" in d else "-",
        f"{build['workers_required']}-{build.get('workers_max', build['workers_required'])}" if build else "-",
        f"{cost.get('food', 0)}/{cost.get('minerals', 0)}" if cost else "-",
        _num(build["time"]) if build else "-",
        ", ".join(d["requires"]) or "-",
        "; ".join(outputs) or "-",
    ]


def render() -> str:
    buildings, mutations, marks = _load("buildings"), _load("mutations"), _species_marks()
    order = {f: i for i, f in enumerate(FACTION_ORDER)}
    ids = sorted(buildings, key=lambda b: (order.get(buildings[b]["faction"], 99), str(buildings[b].get("tier", 9)), b))
    lines = ["<!-- catalog:start -->", "| " + " | ".join(COLUMNS) + " |", "|" + "---|" * len(COLUMNS)]
    for bid in ids:
        lines.append("| " + " | ".join(row(buildings[bid], mutations, marks)) + " |")
    lines.append("<!-- catalog:end -->")
    return HEADER + "\n" + "\n".join(lines) + "\n" + rosters(buildings, mutations, marks)


def _in_roster(bid: str, species: str, marks: dict) -> bool:
    m = marks.get(bid, [])
    if species and "-" + species in m:
        return False
    adds = [x for x in m if x.startswith("+")]
    return not adds or ("+" + species) in adds


def rosters(buildings: dict, mutations: dict, marks: dict) -> str:
    """Per race and species: how many core, soldier and defense/utility buildings, and what each
    soldier building makes."""
    units = {**_load("units"), **_load("heroes")}
    name = lambda uid: units.get(uid, {}).get("name", uid)  # noqa: E731
    out = ["", "## Roster per race", "",
           "| race | core (6) | soldier (5-7) | defense / utility (2-3) | total (14-18) |", "|---|---|---|---|---|"]
    soldiers = []
    for faction, species_list in ROSTERS.items():
        for sp in species_list:
            ids = [b for b, d in buildings.items() if d["faction"] == faction and _in_roster(b, sp, marks)]
            slots = [buildings[b].get("slot", "") for b in ids]
            core = sum(s in CORE for s in slots)
            sold = sum(s in SOLDIER for s in slots)
            out.append(f"| {sp or faction + ' (base)'} | {core} | {sold} | {len(ids) - core - sold} | {len(ids)} |")
            if not sp:
                for b in sorted(ids, key=lambda b: SOLDIER.index(buildings[b]["slot"]) if buildings[b].get("slot") in SOLDIER else 99):
                    d = buildings[b]
                    if d.get("slot") not in SOLDIER:
                        continue
                    made = [name(u) for u in d["produces"]] + [name(u) for m in d["mutates"] for u in _made(mutations[m])]
                    soldiers.append(f"| {faction} | {d.get('name', b)} (`{b}`) | {d['slot']} | {', '.join(made) or '-'} |")
    out += ["", "## Soldier buildings: what each makes", "", "| race | building | fighter class | makes |",
            "|---|---|---|---|"] + soldiers
    return "\n".join(out) + "\n"


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--check", action="store_true", help="exit 1 if the file is stale")
    args = ap.parse_args(argv)
    text = render()
    if args.check:
        same = OUT.exists() and OUT.read_text(encoding="utf-8") == text
        print("up to date" if same else f"{OUT} is stale; rerun without --check")
        return 0 if same else 1
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(text, encoding="utf-8")
    print(f"wrote {OUT.relative_to(REPO)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
