"""Tests for tools/icons/generate.py: the icon set is reproducible, covers every data id,
never repeats a silhouette, and the committed files match the generator.
Run with `python3 -m unittest discover tools/tests`."""

from __future__ import annotations

import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO / "tools" / "icons"))

import catalog  # noqa: E402
import generate  # noqa: E402
import style  # noqa: E402

DATA = REPO / "data"


def _data_ids() -> set[str]:
    ids = set()
    for sub in ("units", "buildings", "heroes", "abilities", "mutations"):
        for path in (DATA / sub).rglob("*.json"):
            obj = json.loads(path.read_text())
            for o in obj if isinstance(obj, list) else [obj]:
                ids.add(o["id"])
                ids.update(f["id"] for f in o.get("forms", []))
    return ids


class GeneratorTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.files, cls.manifest = generate.build_files(DATA)

    def test_same_output_twice(self) -> None:
        again, manifest = generate.build_files(DATA)
        self.assertEqual(self.files, again)
        self.assertEqual(self.manifest, manifest)

    def test_written_files_are_byte_identical_across_runs(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            out_a, out_b = Path(tmp, "a"), Path(tmp, "b")
            for out in (out_a, out_b):
                rc = generate.main(["--out", str(out), "--sheet", str(Path(tmp, "sheet.html"))])
                self.assertEqual(rc, 0)
            a = {p.relative_to(out_a): p.read_bytes() for p in out_a.rglob("*") if p.is_file()}
            b = {p.relative_to(out_b): p.read_bytes() for p in out_b.rglob("*") if p.is_file()}
            self.assertEqual(a, b)
            self.assertGreater(len(a), 400)

    def test_every_data_id_has_an_icon(self) -> None:
        missing = _data_ids() - set(self.manifest["icons"])
        self.assertFalse(missing, f"no icon for {sorted(missing)}")

    def test_no_two_icons_share_a_glyph(self) -> None:
        specs = catalog.build(DATA)
        sigs = [s.signature for s in specs]
        self.assertEqual(len(sigs), len(set(sigs)))

    def test_distinctness_check_rejects_a_duplicate(self) -> None:
        specs = catalog.build(DATA)
        dup = catalog.Spec("ant_clone", "units", specs[0].glyph, specs[0].params, specs[0].creature, "ants")
        with self.assertRaises(generate.DuplicateGlyph):
            generate.check_distinct(specs + [dup])

    def test_unmapped_data_id_gets_a_default_icon(self) -> None:
        # No hand-made entry: the data decides the look (defaults.py), normal state only.
        with tempfile.TemporaryDirectory() as tmp:
            shutil.copytree(DATA, Path(tmp, "data"))
            unit = json.loads((DATA / "units/ants/ant_worker.json").read_text())
            unit["id"] = "ant_brand_new"
            Path(tmp, "data/units/ants/ant_brand_new.json").write_text(json.dumps(unit))
            spec = {s.id: s for s in catalog.build(Path(tmp, "data"))}["ant_brand_new"]
            self.assertTrue(spec.default)
            self.assertEqual(spec.glyph, "marked")

    def test_reference_to_a_missing_unit_fails_loudly(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            shutil.copytree(DATA, Path(tmp, "data"))
            m = {"id": "mut_ghost", "from_unit": "ant_worker", "building": "ant_chitin_forge", "to_unit": "nope",
                 "cost": {"food": 1}, "time": 1}
            Path(tmp, "data/mutations/mut_ghost.json").write_text(json.dumps(m))
            with self.assertRaises(catalog.MissingIcon):
                catalog.build(Path(tmp, "data"))

    def test_files_are_svg_of_the_right_size(self) -> None:
        for rel, text in self.files.items():
            if rel == "manifest.json":
                continue
            size = generate.MINIMAP_SIZE if rel.startswith("minimap/") else style.SIZE
            self.assertTrue(text.startswith(f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}"'),
                            rel)
            self.assertNotIn("nan", text.lower().replace("nanosvg", ""), rel)

    def test_states_and_minimaps_are_listed(self) -> None:
        icons = self.manifest["icons"]
        for iid in ("ant_soldier", "ant_hive", "hero_queen_ant", "queen_formic_spray", "mut_ant_worker_to_soldier"):
            self.assertEqual(set(icons[iid]["states"]), {"hover", "pressed", "disabled", "locked"}, iid)
        for iid in ("ant_soldier", "spider_nest", "hero_matriarch_spider"):
            self.assertIn("minimap", icons[iid])
        self.assertEqual(icons["queen_formic_spray"]["school"], "acid")
        self.assertTrue(icons["stun"]["harmful"])

    def test_committed_icons_are_up_to_date(self) -> None:
        self.assertEqual(generate.main(["--check"]), 0,
                         "client/assets/icons is stale: run python3 tools/icons/generate.py")


if __name__ == "__main__":
    unittest.main()
