"""Evolution tree rules in tools/validate.py and the doc generator. Run with
`python3 -m unittest discover tools/tests`."""

from __future__ import annotations

import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parent.parent
REPO = TOOLS_DIR.parent
sys.path.insert(0, str(TOOLS_DIR))

import gen_evolution_doc  # noqa: E402
import validate  # noqa: E402


class EvolutionRulesTest(unittest.TestCase):
    """Each test breaks one rule in a copy of the real data."""

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        self.data = self.tmp / "data"
        shutil.copytree(REPO / "data", self.data)

    def tearDown(self):
        shutil.rmtree(self.tmp)

    def load(self, rel: str):
        return json.loads((self.data / rel).read_text())

    def save(self, rel: str, obj) -> None:
        (self.data / rel).write_text(json.dumps(obj, indent=2))

    def errors(self) -> list[str]:
        return validate.validate_data(self.data, REPO / "schema").errors

    def assertError(self, fragment: str) -> None:
        errs = self.errors()
        self.assertTrue(any(fragment in e for e in errs), f"{fragment!r} not in {errs}")

    def test_real_data_is_valid(self):
        self.assertEqual(self.errors(), [])

    def test_cycle(self):
        self.save("mutations/mut_ant_major_to_soldier.json", {
            "id": "mut_ant_major_to_soldier", "from_unit": "ant_major", "building": "ant_chitin_forge",
            "to_unit": "ant_soldier", "cost": {"food": 1}, "time": 1})
        self.assertError("mutation cycle")

    def test_unreachable_source(self):
        m = self.load("mutations/mut_ant_soldier_to_major.json")
        m["from_unit"] = "ant_rhino_beetle"
        m["to_unit"] = "ant_major"
        self.save("mutations/mut_ant_soldier_to_major.json", m)
        self.save("mutations/mut_ant_worker_to_rhino_beetle.json", {
            "id": "mut_ant_worker_to_rhino_beetle", "from_unit": "ant_major", "building": "ant_beetle_pen",
            "to_unit": "ant_rhino_beetle", "cost": {"food": 1}, "time": 1})
        self.assertError("is not reachable from a worker")

    def test_orphan_unit(self):
        unit = self.load("units/ants/ant_major.json")
        unit["id"] = "ant_lonely"
        self.save("units/ants/ant_lonely.json", unit)
        self.assertError("unit ant_lonely is an orphan")

    def test_mutation_building_needs_a_trait(self):
        traits = [t for t in self.load("evolution/traits.json") if t["building"] != "ant_venom_nest"]
        self.save("evolution/traits.json", traits)
        self.assertError("mutation building ant_venom_nest grants no evolution trait")

    def test_trait_needs_description_and_icon(self):
        traits = self.load("evolution/traits.json")
        del traits[0]["icon"]
        self.save("evolution/traits.json", traits)
        self.assertError("missing required field 'icon'")

    def test_super_form_aspect_must_be_offered(self):
        aspects = self.load("evolution/aspects.json")
        for a in aspects:
            if a["id"] == "metal":
                a["buildings"] = [b for b in a["buildings"] if not b.startswith("spider_")]
        self.save("evolution/aspects.json", aspects)
        self.assertError("super form super_spiders needs aspect 'metal'")

    def test_super_unit_needs_the_tag(self):
        unit = self.load("units/ants/ant_super_beetle.json")
        unit["tags"].remove("super")
        self.save("units/ants/ant_super_beetle.json", unit)
        self.assertError("needs the 'super' tag")

    def test_element_matrix_is_square(self):
        m = self.load("evolution/element_matrix.json")
        del m["deals"]["fire"]["metal"]
        self.save("evolution/element_matrix.json", m)
        self.assertError("a square table")

    def test_combo_pair_is_unique(self):
        combos = self.load("evolution/combos.json")
        dup = dict(combos[0], id="combo_dup", name="Dup")
        self.save("evolution/combos.json", combos + [dup])
        self.assertError("already make combo")


class DocTest(unittest.TestCase):
    def test_doc_is_deterministic_and_current(self):
        a = gen_evolution_doc.render(REPO / "data", REPO / "schema")
        b = gen_evolution_doc.render(REPO / "data", REPO / "schema")
        self.assertEqual(a, b)
        doc = (REPO / "docs" / "EVOLUTION_TREES.md").read_text()
        self.assertEqual(gen_evolution_doc.generated_part(doc), gen_evolution_doc.generated_part(a),
                         "docs/EVOLUTION_TREES.md is stale: run python3 tools/gen_evolution_doc.py")


if __name__ == "__main__":
    unittest.main()
