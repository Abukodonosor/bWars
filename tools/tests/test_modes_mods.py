"""Tests for mode files (validate.py check_mode) and mods (tools/modkit.py, validate.py --mod)."""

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
sys.path.insert(0, str(Path(__file__).resolve().parent))

import modkit  # noqa: E402
import validate  # noqa: E402
from test_validate import VALID_PACK, PackTestCase  # noqa: E402

REPO = TOOLS_DIR.parent
SCHEMA_DIR = REPO / "schema"

MODE = {
    "id": "test_mode", "name": "Test", "description": "A test mode.", "tooltip": "Test.", "icon": "flask",
    "rules": {
        "economy": {"start_resources": {"food": 100}, "start_workers": 3, "gather_rate_percent": 150},
        "fog": "explored", "raids": {"pressure": "high"},
        "factions": {"allowed": ["ants"], "species": ["red_ants"]},
        "army": {"budget": 500, "units": [{"id": "ant_soldier", "count": 2}]},
        "win_conditions": [{"kind": "destroy_all_buildings"}, {"kind": "survive", "minutes": 10}],
    },
}


class ModeValidationTest(PackTestCase):
    def setUp(self):
        super().setUp()
        self.mode = copy.deepcopy(MODE)
        self.pack["modes/test_mode.json"] = self.mode

    def test_valid_mode_passes(self):
        self.assertValid()

    def test_unknown_rule_is_a_typo_guard(self):
        self.mode["rules"]["fogg"] = "off"
        self.assertError("fogg")

    def test_bad_enum(self):
        self.mode["rules"]["raids"]["pressure"] = "extreme"
        self.assertError("pressure")

    def test_unknown_faction(self):
        self.mode["rules"]["factions"]["allowed"] = ["bees"]
        self.assertError("unknown faction id 'bees'")

    def test_species_of_a_disallowed_faction(self):
        self.mode["rules"]["factions"]["allowed"] = ["ants"]
        self.pack["factions/spiders.json"] = {"id": "spiders", "name": "Spiders"}
        self.pack["species/black_widow.json"] = {"id": "black_widow", "faction": "spiders", "name": "Widows"}
        self.mode["rules"]["factions"]["species"] = ["black_widow"]
        self.assertError("faction that is not allowed")

    def test_unknown_army_unit(self):
        self.mode["rules"]["army"]["units"] = [{"id": "ghost"}]
        self.assertError("rules.army.units: unknown unit id 'ghost'")

    def test_survive_needs_minutes(self):
        self.mode["rules"]["win_conditions"] = [{"kind": "survive"}]
        self.assertError("minutes: required for 'survive'")

    def test_field_not_used_by_kind(self):
        self.mode["rules"]["win_conditions"] = [{"kind": "kill_hero", "minutes": 3}]
        self.assertError("not used by 'kill_hero'")

    def test_duplicate_kind(self):
        self.mode["rules"]["win_conditions"] = [{"kind": "kill_hero"}, {"kind": "kill_hero"}]
        self.assertError("listed twice")

    def test_hold_points_count_above_points(self):
        self.mode["rules"]["win_conditions"] = [
            {"kind": "hold_points", "seconds": 30, "count": 3, "points": [{"x": 1, "y": 1}]}]
        self.assertError("more than the number of points")

    def test_start_level_above_max(self):
        self.mode["rules"]["heroes"] = {"max_level": 5, "start_level": 6}
        self.assertError("start_level")

    def test_start_resources_above_cap(self):
        self.mode["rules"]["economy"]["income_cap"] = 50
        self.assertError("above income_cap")

    def test_waves_need_the_ai_off(self):
        self.mode["rules"]["waves"] = {"enabled": True}
        self.assertError("set rules.ai.enabled to false")

    def test_required_card_text(self):
        del self.mode["tooltip"]
        self.assertError("tooltip")


class ShippedModesTest(unittest.TestCase):
    def test_repo_modes_validate(self):
        report = validate.validate_data(REPO / "data", SCHEMA_DIR)
        self.assertEqual(report.errors, [])
        modes = {p.stem for p in (REPO / "data" / "modes").glob("*.json")}
        for mid in ("combat_sim", "classic", "skirmish_sandbox", "survival", "arena_duel", "gauntlet"):
            self.assertIn(mid, modes)


class ModTestCase(unittest.TestCase):
    """A mods/ folder in a temp dir with a tiny base (VALID_PACK) and helper writers."""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.root = Path(self._tmp.name)
        self.mods = self.root / "mods"
        self.write_mod("base", {"data_path": "../../data"}, {})
        for rel, content in VALID_PACK.items():
            self._write(self.root / "data" / rel, content)

    def tearDown(self):
        self._tmp.cleanup()

    def _write(self, path: Path, content) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(content), encoding="utf-8")

    def write_mod(self, mid: str, manifest: dict, files: dict) -> Path:
        m = {"id": mid, "name": mid, "version": "1.0.0", "author": "test", "description": "Test mod."}
        m.update(manifest)
        self._write(self.mods / mid / "mod.json", m)
        for rel, content in files.items():
            self._write(self.mods / mid / "data" / rel, content)
        return self.mods / mid

    def merged(self, enabled: list[str]):
        errors: list[str] = []
        schemas = validate.SchemaSet(SCHEMA_DIR)
        mods = modkit.discover(self.mods, schemas, errors)
        order = modkit.load_order(enabled, mods, errors)
        result = modkit.merge(order, mods)
        return result, errors, mods

    def unit(self, result, uid):
        return next(e.obj for e in result.entities if e.data_type == "unit" and e.id == uid)


class ModMergeTest(ModTestCase):
    def test_override_merges_over_base(self):
        self.write_mod("tough", {"overrides": ["units/ant_soldier"]}, {"units/s.json": {"id": "ant_soldier", "hp": 999}})
        result, errors, _ = self.merged(["tough"])
        self.assertEqual(errors + result.errors, [])
        soldier = self.unit(result, "ant_soldier")
        self.assertEqual(soldier["hp"], 999)
        self.assertEqual(soldier["armor"], 2, "fields the mod leaves out keep the base value")
        self.assertEqual(soldier["collision"]["radius"], 0.5)

    def test_undeclared_redefinition_is_a_conflict(self):
        self.write_mod("sneaky", {}, {"units/s.json": {"id": "ant_soldier", "hp": 1}})
        result, _, _ = self.merged(["sneaky"])
        self.assertTrue(any("conflict: units/ant_soldier" in e for e in result.errors), result.errors)
        self.assertEqual(self.unit(result, "ant_soldier")["hp"], 220, "base kept")

    def test_later_mod_wins_and_both_are_noted(self):
        self.write_mod("a", {"overrides": ["units/ant_soldier"]}, {"units/s.json": {"id": "ant_soldier", "hp": 300}})
        self.write_mod("b", {"overrides": ["units/ant_soldier"]}, {"units/s.json": {"id": "ant_soldier", "hp": 400}})
        result, _, _ = self.merged(["a", "b"])
        self.assertEqual(self.unit(result, "ant_soldier")["hp"], 400)
        self.assertTrue(any("overridden by both 'a' and 'b'" in n for n in result.notes), result.notes)
        result, _, _ = self.merged(["b", "a"])
        self.assertEqual(self.unit(result, "ant_soldier")["hp"], 300, "player order decides")

    def test_requires_moves_dependency_first(self):
        self.write_mod("lib", {}, {"units/x.json": {"id": "lib_unit"}})
        self.write_mod("app", {"requires": ["lib"]}, {})
        _, errors, mods = self.merged([])
        self.assertEqual(modkit.load_order(["app", "lib"], mods, errors), ["base", "lib", "app"])

    def test_missing_requirement_skips_the_mod(self):
        self.write_mod("app", {"requires": ["lib"]}, {})
        _, errors, mods = self.merged([])
        self.assertEqual(modkit.load_order(["app"], mods, errors), ["base"])
        self.assertTrue(any("needs lib" in e for e in errors), errors)

    def test_data_path_cannot_escape_the_mod(self):
        self.write_mod("evil", {"data_path": "../../data"}, {})
        errors: list[str] = []
        modkit.discover(self.mods, validate.SchemaSet(SCHEMA_DIR), errors)
        self.assertTrue(any("must stay inside the mod folder" in e for e in errors), errors)

    def test_folder_name_must_match_id(self):
        self._write(self.mods / "wrong" / "mod.json",
                    {"id": "other", "name": "x", "version": "1.0.0", "author": "a", "description": "d"})
        errors: list[str] = []
        modkit.discover(self.mods, validate.SchemaSet(SCHEMA_DIR), errors)
        self.assertTrue(any("must equal the folder name" in e for e in errors), errors)


class ModHashTest(ModTestCase):
    def test_hash_is_stable_and_tracks_content_version_and_order(self):
        self.write_mod("a", {}, {"units/a.json": {"id": "a_unit"}})
        self.write_mod("b", {}, {"units/b.json": {"id": "b_unit"}})
        _, _, mods = self.merged([])
        h = modkit.set_hash(["base", "a", "b"], mods)
        self.assertEqual(len(h), 16)
        self.assertEqual(h, modkit.set_hash(["base", "a", "b"], mods))
        self.assertNotEqual(h, modkit.set_hash(["base", "b", "a"], mods), "order is part of the set")
        self.assertNotEqual(h, modkit.set_hash(["base", "a"], mods))
        self._write(self.mods / "a" / "data" / "units" / "a.json", {"id": "a_unit", "hp": 2})
        self.assertNotEqual(h, modkit.set_hash(["base", "a", "b"], mods), "content is part of the hash")

    def test_known_value(self):
        # Pinned so sim/mods.gd (which must compute the same value) can be checked against it.
        self.assertEqual(modkit._sha(b"abc")[:16], "ba7816bf8f01cfea")


class ValidateModCliTest(unittest.TestCase):
    def run_cli(self, *argv):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(io.StringIO()):
            code = validate.main(list(argv))
        return code, out.getvalue()

    def test_example_mod_validates(self):
        code, out = self.run_cli("--mod", str(REPO / "mods" / "example_mod"))
        self.assertEqual(code, 0, out)
        self.assertIn("base > example_mod", out)
        self.assertIn("mod set hash", out)

    def test_base_mod_validates(self):
        code, out = self.run_cli("--mod", str(REPO / "mods" / "base"))
        self.assertEqual(code, 0, out)

    def test_broken_mod_fails(self):
        with tempfile.TemporaryDirectory() as tmp:
            mods = Path(tmp)
            (mods / "bad" / "data" / "units").mkdir(parents=True)
            (mods / "base").mkdir()
            (mods / "base" / "mod.json").write_text(json.dumps({
                "id": "base", "name": "b", "version": "1.0.0", "author": "a", "description": "d",
                "data_path": str(REPO / "data")}))
            (mods / "bad" / "mod.json").write_text(json.dumps(
                {"id": "bad", "name": "b", "version": "1.0.0", "author": "a", "description": "d"}))
            (mods / "bad" / "data" / "units" / "u.json").write_text(json.dumps({"id": "bad_unit", "hp": -1}))
            code, out = self.run_cli("--mod", str(mods / "bad"))
        self.assertEqual(code, 1)
        self.assertIn("[bad] units/u.json", out)


if __name__ == "__main__":
    unittest.main()
