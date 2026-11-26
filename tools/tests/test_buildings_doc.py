"""docs/buildings/<faction>.md must match data/buildings: the catalogs are what the model and icon
agents work from, so a building added, renamed or re-costed in data without its doc (or the reverse)
fails here. Factions without a catalog file (bees, for now) are skipped.
Run with `python3 -m unittest discover tools/tests`."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

TOOLS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS))

import building_catalog as bc  # noqa: E402

DOCS = TOOLS.parent / "docs" / "buildings"


def _catalog(text: str) -> dict[str, dict[str, str]]:
    body = text.split("<!-- catalog:start -->", 1)[1].split("<!-- catalog:end -->", 1)[0]
    lines = [ln.strip() for ln in body.strip().splitlines() if ln.strip().startswith("|")]
    header = [c.strip() for c in lines[0].strip("|").split("|")]
    rows = {}
    for ln in lines[2:]:
        row = dict(zip(header, (c.strip() for c in ln.strip("|").split("|"))))
        rows[row["id"]] = row
    return rows


class BuildingsDocTest(unittest.TestCase):
    def setUp(self):
        self.docs = {p.stem: p.read_text(encoding="utf-8") for p in sorted(DOCS.glob("*.md"))}
        self.rows: dict[str, dict[str, str]] = {}
        for text in self.docs.values():
            self.rows.update(_catalog(text))
        self.buildings = {k: d for k, d in bc.load("buildings").items() if d["faction"] in self.docs}
        self.mutations = bc.load("mutations")
        self.marks = bc.species_marks()

    def test_every_building_is_in_its_catalog_and_back(self):
        self.assertEqual(sorted(self.rows), sorted(self.buildings))

    def test_catalog_rows_match_data(self):
        for bid, d in self.buildings.items():
            with self.subTest(building=bid):
                row = {k: v for k, v in self.rows[bid].items() if k != "id"}
                self.assertEqual(row, bc.expected_row(d, self.mutations, self.marks))

    def test_every_building_has_a_role(self):
        for bid, d in self.buildings.items():
            self.assertIn("role", d, bid)

    def test_display_names_and_briefs(self):
        for bid, d in self.buildings.items():
            brief = self.docs[d["faction"]].split("<!-- catalog:end -->", 1)[1]
            self.assertIn(f"| {bid} | {d.get('name', bid)} |", brief, f"{bid}: no brief row, or doc name != data name")


if __name__ == "__main__":
    unittest.main()
