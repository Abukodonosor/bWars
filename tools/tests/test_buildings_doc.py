"""docs/BUILDINGS.md must match data/buildings: the catalog is what Agent G models from, so a
building added, renamed or re-costed in data without the doc (or the reverse) fails here.
Run with `python3 -m unittest discover tools/tests`."""

from __future__ import annotations

import json
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
DOC = REPO / "docs" / "BUILDINGS.md"
DATA = REPO / "data"


def _catalog_rows() -> dict[str, dict[str, str]]:
    text = DOC.read_text(encoding="utf-8")
    body = text.split("<!-- catalog:start -->", 1)[1].split("<!-- catalog:end -->", 1)[0]
    lines = [ln.strip() for ln in body.strip().splitlines() if ln.strip().startswith("|")]
    header = [c.strip() for c in lines[0].strip("|").split("|")]
    rows = {}
    for ln in lines[2:]:
        cells = [c.strip() for c in ln.strip("|").split("|")]
        row = dict(zip(header, cells))
        rows[row["id"]] = row
    return rows


def _load(sub: str) -> dict[str, dict]:
    out = {}
    for p in sorted((DATA / sub).rglob("*.json")):
        d = json.loads(p.read_text(encoding="utf-8"))
        out[d["id"]] = d
    return out


def _species_marks() -> dict[str, list[str]]:
    marks: dict[str, list[str]] = {}
    for s in _load("factions/species").values():
        for action, sign in (("add", "+"), ("remove", "-")):
            for bid in s.get(action, {}).get("buildings", []):
                marks.setdefault(bid, []).append(sign + s["id"])
    return marks


def _expected(d: dict, mutations: dict, marks: dict) -> dict[str, str]:
    build = d.get("build")
    cost = d.get("cost")
    outputs = list(d["produces"]) + [
        f"{mutations[m]['from_unit']} > {mutations[m]['to_unit']}" for m in d["mutates"]
    ]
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


class BuildingsDocTest(unittest.TestCase):
    def setUp(self):
        self.rows = _catalog_rows()
        self.buildings = _load("buildings")
        self.mutations = _load("mutations")
        self.marks = _species_marks()

    def test_every_building_is_in_the_catalog_and_back(self):
        self.assertEqual(sorted(self.rows), sorted(self.buildings))

    def test_catalog_rows_match_data(self):
        for bid, d in self.buildings.items():
            with self.subTest(building=bid):
                row = {k: v for k, v in self.rows[bid].items() if k != "id"}
                self.assertEqual(row, _expected(d, self.mutations, self.marks))

    def test_every_building_has_a_role(self):
        for bid, d in self.buildings.items():
            self.assertIn("role", d, bid)

    def test_display_names_match(self):
        text = DOC.read_text(encoding="utf-8").split("<!-- catalog:end -->", 1)[1]
        for bid, d in self.buildings.items():
            self.assertIn(f"| {bid} | {d.get('name', bid)} |", text, f"{bid}: doc name != data name")

    def test_every_building_has_a_visual_brief(self):
        text = DOC.read_text(encoding="utf-8").split("<!-- catalog:end -->", 1)[1]
        for bid in self.buildings:
            self.assertIn(f"| {bid} |", text, f"{bid} has no purpose/visual row")


if __name__ == "__main__":
    unittest.main()
