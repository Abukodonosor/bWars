"""The committed grand_meadow.json must be exactly what its generator writes (run from repo root or anywhere)."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import gen_grand_meadow as gen  # noqa: E402
import validate  # noqa: E402
import validate_maps  # noqa: E402


class GrandMeadowTest(unittest.TestCase):
    def setUp(self):
        self.g = gen.Gen(gen.DEFAULT_SEED)
        self.doc = self.g.build()

    def test_committed_map_is_up_to_date(self):
        self.assertEqual(gen.DEFAULT_OUT.read_text(encoding="utf-8"), gen.dumps(self.doc),
                         "maps/grand_meadow.json is stale: run python3 tools/gen_grand_meadow.py")

    def test_generator_invariants(self):
        self.assertEqual(self.g.check(self.doc), [])

    def test_same_seed_same_bytes_other_seed_differs(self):
        self.assertEqual(gen.dumps(gen.Gen(gen.DEFAULT_SEED).build()), gen.dumps(self.doc))
        self.assertNotEqual(gen.dumps(gen.Gen(gen.DEFAULT_SEED + 1).build()), gen.dumps(self.doc))

    def test_four_times_twin_hollows(self):
        self.assertEqual(self.doc["width"] * self.doc["height"], 4 * 64 * 64)

    def test_valid_map(self):
        schemas = validate.SchemaSet(validate.REPO_ROOT / "schema")
        data = validate_maps.DataIndex(validate.REPO_ROOT / "data")
        self.assertEqual(validate_maps.check_map(self.doc, schemas, data), [])

    def test_camp_mix(self):
        diffs = [c["difficulty"] for c in self.doc["creep_camps"]]
        for d in ("easy", "medium", "hard", "boss"):
            self.assertGreaterEqual(diffs.count(d), 2, d)


if __name__ == "__main__":
    unittest.main()
