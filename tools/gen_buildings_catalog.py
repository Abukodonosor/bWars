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
COLUMNS = ["id", "faction", "species", "role", "tier", "workers", "cost", "time", "requires", "produces / mutates"]

HEADER = """# Buildings: catalog (generated)

Generated from `data/buildings` by `python3 tools/gen_buildings_catalog.py`; do not edit by hand.
Rules and materials: [../BUILDINGS.md](../BUILDINGS.md). Briefs: the faction files in this folder.

`species` is blank for base faction content, `+x` if only species x has it, and `-x` if species x removes it.
Under *produces / mutates*, `a > b` means a worker or unit `a` mutates into `b` inside the building.
**Workers** are `build.workers_required`-`build.workers_max`; **time** is seconds with the required crew;
**cost** is food/minerals.
"""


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
    outputs = list(d["produces"]) + [f"{mutations[m]['from_unit']} > {mutations[m]['to_unit']}" for m in d["mutates"]]
    return [
        d["id"], d["faction"], " ".join(sorted(marks.get(d["id"], []))), d.get("role", ""),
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
    return HEADER + "\n" + "\n".join(lines) + "\n"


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
