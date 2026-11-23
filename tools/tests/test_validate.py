"""Tests for tools/validate.py. Run with `python3 -m unittest discover tools/tests` (or pytest)."""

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

SCHEMA_DIR = TOOLS_DIR.parent / "schema"

# Smallest data pack that exercises every type and every cross-reference.
VALID_PACK = {
    "factions/ants/faction.json": {
        "id": "ants",
        "name": "Ants",
        "resources": ["food", "minerals"],
        "worker": "ant_worker",
        "start_units": ["ant_worker"],
        "start_buildings": ["ant_hive"],
        "heroes": ["queen_ant"],
    },
    "factions/ants/species/red_ants.json": {
        "id": "red_ants",
        "faction": "ants",
        "name": "Red Ants",
        "color": "#c0392b",
        "add": {"units": ["ant_soldier"]},
        "override": {"units": {"ant_soldier": {"hp": 260, "tags": ["fire"]}}},
    },
    "units/ants.json": [
        {
            "id": "ant_worker", "faction": "ants", "hp": 60, "armor": 0, "speed": 3.0,
            "attack": {"dmg": 4, "range": 0.5, "cooldown": 1.5},
            "tags": ["worker", "ground"], "cost": {"food": 50}, "build_time": 12,
        },
        {
            "id": "ant_soldier", "faction": "ants", "hp": 220, "armor": 2, "speed": 2.8,
            "attack": {"dmg": 14, "range": 0.5, "cooldown": 1.2},
            "tags": ["ground"], "cost": {"food": 25, "minerals": 75}, "build_time": 0,
        },
    ],
    "units/neutral/stag_beetle.json": {
        "id": "stag_beetle", "faction": "neutral", "hp": 400, "armor": 3, "speed": 2,
        "cost": {}, "build_time": 0,
    },
    "buildings/ant_hive.json": {
        "id": "ant_hive", "faction": "ants", "hp": 1500,
        "produces": ["ant_worker"], "mutates": [], "requires": [],
    },
    "buildings/chitin_forge.json": {
        "id": "chitin_forge", "faction": "ants", "hp": 700, "cost": {"minerals": 150},
        "produces": [], "mutates": ["worker_to_soldier"], "requires": ["ant_hive"],
    },
    "mutations/worker_to_soldier.json": {
        "id": "worker_to_soldier", "from_unit": "ant_worker", "building": "chitin_forge",
        "to_unit": "ant_soldier", "cost": {"minerals": 75}, "time": 20,
    },
    "abilities/queen.json": [
        {"id": "acid_spray", "kind": "target", "effects": [{"type": "damage", "amount": 75}], "cooldown": 8, "mana": 75},
        {"id": "brood_call", "kind": "target", "effects": [{"type": "summon", "unit": "ant_worker", "count": 2}], "cooldown": 30, "mana": 100},
        {"id": "hardened_shell", "kind": "passive", "effects": [{"type": "armor_bonus", "amount": 2}], "cooldown": 0, "mana": 0},
        {"id": "swarm_frenzy", "kind": "target", "ultimate": True, "effects": [{"type": "haste", "pct": 50}], "cooldown": 120, "mana": 200},
        {"id": "royal_presence", "kind": "aura", "radius": 9, "effects": [{"type": "attack_speed_pct", "amount": 15}], "cooldown": 0, "mana": 0},
    ],
    "heroes/queen_ant.json": {
        "id": "queen_ant", "faction": "ants",
        "base_stats": {"hp": 650, "mana": 250, "armor": 3, "speed": 3, "attack": {"dmg": 24, "range": 1, "cooldown": 1.6}},
        "per_level": {"hp": 70, "mana": 25, "dmg": 3},
        "abilities": ["acid_spray", "brood_call", "hardened_shell", "swarm_frenzy"],
        "aura": "royal_presence",
    },
    "maps/test_map.json": {"size": [64, 64]},
}


class PackTestCase(unittest.TestCase):
    """Builds a data pack in a temp dir; each test mutates a fresh copy of VALID_PACK."""

    def setUp(self):
        self.pack = copy.deepcopy(VALID_PACK)
        self._tmp = tempfile.TemporaryDirectory()
        self.data_dir = Path(self._tmp.name) / "data"

    def tearDown(self):
        self._tmp.cleanup()

    def write(self, pack=None):
        for rel, content in (pack or self.pack).items():
            path = self.data_dir / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content if isinstance(content, str) else json.dumps(content), encoding="utf-8")

    def run_validation(self) -> validate.Report:
        self.write()
        return validate.validate_data(self.data_dir, SCHEMA_DIR)

    def assertValid(self):
        report = self.run_validation()
        self.assertEqual(report.errors, [])
        return report

    def assertError(self, fragment: str):
        report = self.run_validation()
        self.assertTrue(
            any(fragment in e for e in report.errors),
            f"expected an error containing {fragment!r}, got {report.errors}",
        )
        return report

    def unit(self, uid):
        return next(u for u in self.pack["units/ants.json"] if u["id"] == uid)

    def ability(self, aid):
        return next(a for a in self.pack["abilities/queen.json"] if a["id"] == aid)


class SchemaFilesTest(unittest.TestCase):
    def test_every_type_has_a_schema(self):
        schemas = validate.SchemaSet(SCHEMA_DIR)
        for data_type in validate.TYPE_DIRS.values():
            schemas.for_type(data_type)  # raises if missing

    def test_unsupported_keyword_is_rejected(self):
        # Guards against a schema relying on a keyword the stdlib validator would silently ignore.
        with tempfile.TemporaryDirectory() as tmp:
            Path(tmp, "unit.schema.json").write_text(json.dumps({"$id": "unit.schema.json", "oneOf": []}))
            with self.assertRaises(validate.SchemaError):
                validate.SchemaSet(Path(tmp))

    def test_schemas_are_valid_draft_2020_12(self):
        try:
            import jsonschema
        except ImportError:
            self.skipTest("jsonschema not installed")
        for path in SCHEMA_DIR.glob("*.schema.json"):
            jsonschema.Draft202012Validator.check_schema(json.loads(path.read_text()))


class ValidPackTest(PackTestCase):
    def test_valid_pack_passes(self):
        report = self.assertValid()
        self.assertEqual(report.entities, 14)

    def test_maps_are_skipped_with_a_note(self):
        report = self.assertValid()
        self.assertTrue(any("maps/test_map.json" in n for n in report.notes))

    def test_toml_files_are_accepted(self):
        del self.pack["buildings/ant_hive.json"]
        self.pack["buildings/ant_hive.toml"] = (
            'id = "ant_hive"\nfaction = "ants"\nhp = 1500\n'
            'produces = ["ant_worker"]\nmutates = []\nrequires = []\n'
        )
        self.assertValid()


class SchemaViolationTest(PackTestCase):
    def test_negative_hp(self):
        self.unit("ant_worker")["hp"] = -5
        self.assertError("$.hp: -5 is less than minimum 1")

    def test_missing_required_field(self):
        del self.pack["mutations/worker_to_soldier.json"]["time"]
        self.assertError("missing required field 'time'")

    def test_unknown_field_is_a_typo_guard(self):
        self.unit("ant_worker")["armour"] = 1
        self.assertError("unknown field 'armour'")

    def test_boolean_is_not_a_number(self):
        self.unit("ant_worker")["speed"] = True
        self.assertError("$.speed: expected number, got boolean")

    def test_bad_id_format(self):
        self.unit("ant_worker")["tags"] = ["Ground Unit"]
        self.assertError("does not match")

    def test_hero_needs_exactly_four_abilities(self):
        self.pack["heroes/queen_ant.json"]["abilities"].pop()
        self.assertError("needs at least 4 item(s)")

    def test_ability_kind_enum(self):
        self.ability("acid_spray")["kind"] = "channel"
        self.assertError("'channel' is not one of")

    def test_negative_special_resource_cost(self):
        self.unit("ant_worker")["cost"]["nectar"] = -1
        self.assertError("$.cost.nectar: -1 is less than minimum 0")

    def test_unparseable_json(self):
        self.pack["units/broken.json"] = "{ not json"
        self.assertError("units/broken.json: cannot parse")

    def test_file_outside_known_dirs(self):
        self.pack["stuff/thing.json"] = {"id": "x"}
        self.assertError("cannot tell the data type")


class CrossReferenceTest(PackTestCase):
    def test_mutation_unknown_to_unit(self):
        self.pack["mutations/worker_to_soldier.json"]["to_unit"] = "ant_spitter"
        self.assertError("to_unit: unknown unit id 'ant_spitter'")

    def test_mutation_unknown_from_unit(self):
        self.pack["mutations/worker_to_soldier.json"]["from_unit"] = "bee_worker"
        self.assertError("from_unit: unknown unit id 'bee_worker'")

    def test_mutation_unknown_building(self):
        self.pack["mutations/worker_to_soldier.json"]["building"] = "venom_nest"
        self.assertError("building: unknown building id 'venom_nest'")

    def test_mutation_same_source_and_target(self):
        self.pack["mutations/worker_to_soldier.json"]["to_unit"] = "ant_worker"
        self.assertError("from_unit and to_unit are the same unit")

    def test_mutation_across_factions(self):
        self.unit("ant_soldier")["faction"] = "neutral"
        self.assertError("belong to different factions")

    def test_building_lists_mutation_of_another_building(self):
        self.pack["buildings/ant_hive.json"]["mutates"] = ["worker_to_soldier"]
        self.assertError("happens in building 'chitin_forge', not 'ant_hive'")

    def test_building_produces_unknown_unit(self):
        self.pack["buildings/ant_hive.json"]["produces"].append("ant_drone")
        self.assertError("produces: unknown unit id 'ant_drone'")

    def test_hero_missing_ability(self):
        self.pack["heroes/queen_ant.json"]["abilities"][3] = "meteor"
        self.assertError("abilities: unknown ability id 'meteor'")

    def test_hero_aura_must_be_aura_kind(self):
        self.pack["heroes/queen_ant.json"]["aura"] = "acid_spray"
        self.assertError("has kind 'target', expected 'aura'")

    def test_unknown_faction(self):
        self.unit("ant_worker")["faction"] = "termites"
        self.assertError("faction: unknown faction id 'termites'")

    def test_duplicate_id(self):
        self.pack["units/dupe.json"] = copy.deepcopy(self.unit("ant_worker"))
        self.assertError("duplicate unit id 'ant_worker'")

    def test_invalid_entity_does_not_cascade_into_unknown_id_errors(self):
        self.unit("ant_soldier")["hp"] = 0
        report = self.run_validation()
        self.assertEqual(len(report.errors), 1, report.errors)


class SpeciesOverlayTest(PackTestCase):
    def species(self):
        return self.pack["factions/ants/species/red_ants.json"]

    def test_add_unknown_unit(self):
        self.species()["add"]["units"].append("fire_ant")
        self.assertError("add.units: unknown unit id 'fire_ant'")

    def test_override_unknown_unit(self):
        self.species()["override"]["units"]["fire_ant"] = {"hp": 10}
        self.assertError("override.units.fire_ant: unknown unit id 'fire_ant'")

    def test_override_value_checked_against_entity_schema(self):
        self.species()["override"]["units"]["ant_soldier"]["hp"] = "lots"
        self.assertError("$.override.units.ant_soldier.hp: expected integer")

    def test_override_cannot_change_identity(self):
        self.species()["override"]["units"]["ant_soldier"]["faction"] = "spiders"
        self.assertError("unknown field 'faction'")

    def test_bad_colour(self):
        self.species()["color"] = "red"
        self.assertError("$.color: 'red' does not match")


class CliTest(PackTestCase):
    def run_cli(self, *args):
        out = io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
            code = validate.main(list(args))
        return code, out.getvalue()

    def test_valid_data_exits_zero(self):
        self.write()
        code, out = self.run_cli("--data", str(self.data_dir))
        self.assertEqual(code, 0, out)
        self.assertIn("OK: 14 entities", out)

    def test_failing_data_exits_one(self):
        self.pack["mutations/worker_to_soldier.json"]["to_unit"] = "ghost"
        self.pack["heroes/queen_ant.json"]["abilities"][0] = "missing_spell"
        self.write()
        code, out = self.run_cli("--data", str(self.data_dir))
        self.assertEqual(code, 1)
        self.assertIn("FAILED with 2 error(s)", out)
        self.assertIn("mutations/worker_to_soldier.json: to_unit: unknown unit id 'ghost'", out)

    def test_missing_data_dir_exits_two(self):
        code, out = self.run_cli("--data", str(self.data_dir / "nope"))
        self.assertEqual(code, 2)
        self.assertIn("data directory not found", out)


if __name__ == "__main__":
    unittest.main()
