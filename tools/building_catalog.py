#!/usr/bin/env python3
"""Building catalog rows from data/, for docs/buildings/<faction>.md.

Usage: python3 tools/building_catalog.py ants [spiders ...]
Prints the table that sits between <!-- catalog:start --> and <!-- catalog:end -->, so the doc is
pasted from data instead of typed by hand. tools/tests/test_buildings_doc.py uses expected_row() to
check the doc against data.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
DATA = REPO / "data"
HEADER = ["id", "faction", "species", "role", "tier", "workers", "cost", "time", "requires", "produces / mutates"]


def load(sub: str) -> dict[str, dict]:
    out = {}
    for p in sorted((DATA / sub).rglob("*.json")):
        d = json.loads(p.read_text(encoding="utf-8"))
        if isinstance(d, dict) and "id" in d:
            out[d["id"]] = d
    return out


def species_marks() -> dict[str, list[str]]:
    marks: dict[str, list[str]] = {}
    for s in load("factions/species").values():
        for action, sign in (("add", "+"), ("remove", "-")):
            for bid in s.get(action, {}).get("buildings", []):
                marks.setdefault(bid, []).append(sign + s["id"])
    return marks


def expected_row(d: dict, mutations: dict, marks: dict) -> dict[str, str]:
    """Catalog cells (without id) for one building."""
    build, cost = d.get("build"), d.get("cost")
    outputs = list(d["produces"]) + [f"{mutations[m]['from_unit']} > {mutations[m]['to_unit']}" for m in d["mutates"]]
    num = lambda v: str(int(v)) if float(v).is_integer() else str(v)  # noqa: E731
    return {
        "faction": d["faction"],
        "species": " ".join(sorted(marks.get(d["id"], []))),
        "role": d.get("role", ""),
        "tier": str(d["tier"]) if "tier" in d else "-",
        "workers": f"{build['workers_required']}-{build.get('workers_max', build['workers_required'])}" if build else "-",
        "cost": f"{cost.get('food', 0)}/{cost.get('minerals', 0)}" if cost else "-",
        "time": num(build["time"]) if build else "-",
        "requires": ", ".join(d["requires"]) or "-",
        "produces / mutates": "; ".join(outputs) or "-",
    }


def table(faction: str) -> str:
    buildings, mutations, marks = load("buildings"), load("mutations"), species_marks()
    rows = sorted((d for d in buildings.values() if d["faction"] == faction),
                  key=lambda d: (d.get("tier", 0), d["id"]))
    lines = ["| " + " | ".join(HEADER) + " |", "|" + "---|" * len(HEADER)]
    for d in rows:
        cells = expected_row(d, mutations, marks)
        lines.append("| " + " | ".join([d["id"]] + [cells[k] for k in HEADER[1:]]) + " |")
    return "\n".join(lines)


if __name__ == "__main__":
    for f in sys.argv[1:] or ["ants"]:
        print(table(f))
