"""Tests for tools/validate_maps.py. Run with `python3 -m unittest discover -s tools/tests`."""

from __future__ import annotations

import contextlib
import copy
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(TOOLS_DIR))

import validate  # noqa: E402
import validate_maps  # noqa: E402

REPO = TOOLS_DIR.parent
SCHEMA_DIR = REPO / "schema"
DATA_DIR = REPO / "data"
MAPS_DIR = REPO / "maps"


def small_map() -> dict:
    """Smallest map that uses every object list, including a tunnel pair and a creep camp."""
    w = h = 10
    return {
        "format": 1, "id": "tiny", "name": "Tiny", "players": 2, "width": w, "height": h,
        "cell_size": 2.0, "height_scale": 0.1,
        "terrain_types": [
            {"id": "ground", "color": "#6b8a3a", "pathing": ["ground", "air"]},
            {"id": "water", "color": "#3f6f9a", "pathing": ["air"], "diggable": False},
        ],
        "terrain": ["0000000000"] * 3 + ["1111111111"] + ["0000000000"] * 6,
        "heights": [[0] * (w + 1) for _ in range(h + 1)],
        "start_locations": [{"player": 0, "x": 2.0, "y": 2.0}, {"player": 1, "x": 14.0, "y": 14.0, "faction": "ants"}],
        "resources": [{"id": 1, "resource": "food", "amount": 500, "x": 4.0, "y": 2.0}],
        "buildings": [
            {"id": 2, "building": "neutral_burrow_entrance", "owner": -1, "x": 2.0, "y": 12.0, "tunnel_id": 1, "linked_to": 3},
            {"id": 3, "building": "neutral_burrow_entrance", "owner": -1, "x": 12.0, "y": 2.0, "tunnel_id": 1, "linked_to": 2},
        ],
        "creep_camps": [{"id": 4, "x": 8.0, "y": 12.0, "guard_radius": 4.0, "level": 1}],
        "units": [{"id": 5, "unit": "ant_soldier", "owner": -1, "x": 8.0, "y": 12.0, "camp": 4}],
        "doodads": [{"id": 6, "doodad": "pebble", "x": 6.0, "y": 6.0, "blocking": True}],
        "regions": [{"id": 7, "name": "middle", "x": 4.0, "y": 4.0, "w": 8.0, "h": 8.0}],
        "triggers": [{"id": "hello", "event": {"type": "map_start"}, "actions": [{"type": "show_message", "text": "hi"}]}],
    }


class MapCheckTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.schemas = validate.SchemaSet(SCHEMA_DIR)
        cls.data = validate_maps.DataIndex(DATA_DIR)

    def errors(self, doc) -> list[str]:
        return validate_maps.check_map(doc, self.schemas, self.data)

    def assertError(self, doc, fragment: str):
        errs = self.errors(doc)
        self.assertTrue(any(fragment in e for e in errs), f"expected {fragment!r} in {errs}")

    def test_small_map_is_valid(self):
        self.assertEqual(self.errors(small_map()), [])

    def test_shipped_maps_are_valid(self):
        report = validate_maps.validate_maps(MAPS_DIR, DATA_DIR, SCHEMA_DIR)
        self.assertEqual(report.errors, [])
        self.assertGreaterEqual(report.entities, 1)

    def test_unpaired_tunnel(self):
        doc = small_map()
        doc["buildings"].pop()
        self.assertError(doc, "tunnel 1: needs exactly 2 entrances")

    def test_tunnel_link_must_be_mutual(self):
        doc = small_map()
        doc["buildings"][1]["linked_to"] = 1
        self.assertError(doc, "entrance 3 must have linked_to 2")

    def test_tunnel_needs_tunnel_building(self):
        doc = small_map()
        for b in doc["buildings"]:
            b["building"] = "ant_hive"
        self.assertError(doc, "is not a tunnel entrance")

    def test_unknown_unit_id(self):
        doc = small_map()
        doc["units"][0]["unit"] = "giant_squid"
        self.assertError(doc, "unknown unit id 'giant_squid'")

    def test_creep_must_be_neutral(self):
        doc = small_map()
        doc["units"][0]["owner"] = 0
        self.assertError(doc, "creeps in a camp must be neutral")

    def test_map_day_night_override(self):
        doc = small_map()
        doc["day_night"] = {"day_seconds": 120, "night_seconds": 120, "start_seconds": 150}
        self.assertEqual(self.errors(doc), [])
        doc["day_night"] = {"night_seconds": 25}
        self.assertError(doc, "day_night.twilight_seconds: must be shorter than night_seconds (25)")

    def test_ground_object_on_water(self):
        doc = small_map()
        doc["units"][0]["y"] = 7.0  # row 3 is water
        doc["creep_camps"][0]["y"] = 7.0
        self.assertError(doc, "$.units[0]: on 'water', which ground units cannot cross")

    def test_grid_size_mismatch(self):
        doc = small_map()
        doc["terrain"][2] = "000"
        doc["heights"].pop()
        self.assertError(doc, "$.terrain[2]: has 3 cells")
        self.assertError(doc, "$.heights: has 10 rows")

    def test_terrain_index_out_of_palette(self):
        doc = small_map()
        doc["terrain"][0] = "0000000005"
        self.assertError(doc, "terrain index ['5']")

    def test_duplicate_object_id(self):
        doc = small_map()
        doc["doodads"][0]["id"] = 1
        self.assertError(doc, "duplicate object id 1")

    def test_outside_map(self):
        doc = small_map()
        doc["resources"][0]["x"] = 99.0
        self.assertError(doc, "outside the map")

    def test_schema_errors_are_reported(self):
        doc = small_map()
        doc["terrain_types"][0]["pathing"] = ["swim"]
        doc["mystery"] = 1
        self.assertError(doc, "'swim' is not one of")
        self.assertError(doc, "unknown field 'mystery'")

    def test_cli_exit_codes(self):
        with tempfile.TemporaryDirectory() as tmp:
            good = Path(tmp, "tiny.json")
            good.write_text(json.dumps(small_map()))
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(validate_maps.main(["--maps", tmp]), 0)
            bad = copy.deepcopy(small_map())
            bad["units"][0]["unit"] = "giant_squid"
            good.write_text(json.dumps(bad))
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(validate_maps.main(["--maps", tmp]), 1)
                self.assertEqual(validate_maps.main(["--maps", str(Path(tmp, "nope"))]), 2)

    def test_file_name_must_match_id(self):
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "other.json").write_text(json.dumps(small_map()))
            report = validate_maps.validate_maps(Path(tmp), DATA_DIR, SCHEMA_DIR)
            self.assertTrue(any("must equal the file name" in e for e in report.errors))


if __name__ == "__main__":
    unittest.main()
