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
        "start": {
            "resources": {"food": 200, "minerals": 150},
            "buildings": ["ant_hive"],
            "units": [{"id": "ant_worker", "count": 5}],
        },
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
            "collision": {"radius": 0.35, "mass": 1}, "gather": {"resources": ["food", "minerals"], "amount": 5, "time": 2.0},
        },
        {
            "id": "ant_soldier", "faction": "ants", "hp": 220, "armor": 2, "speed": 2.8,
            "attack": {"dmg": 14, "range": 0.5, "cooldown": 1.2, "targets": ["ground", "air"]},
            "tags": ["ground"], "cost": {"food": 25, "minerals": 75}, "build_time": 0,
            "collision": {"radius": 0.5, "mass": 2, "layer": "ground", "can_be_pushed": True, "blocks_pathing": False},
        },
    ],
    "units/neutral/stag_beetle.json": {
        "id": "stag_beetle", "faction": "neutral", "hp": 400, "armor": 3, "speed": 2,
        "cost": {}, "build_time": 0, "collision": {"radius": 1.2, "mass": 12},
    },
    "buildings/ant_hive.json": {
        "id": "ant_hive", "faction": "ants", "hp": 1500,
        "produces": ["ant_worker"], "mutates": [], "requires": [],
        "tags": ["dropoff"], "collision": {"footprint": [5, 5]},
    },
    "buildings/ant_royal_altar.json": {
        "id": "ant_royal_altar", "faction": "ants", "hp": 900,
        "produces": ["queen_ant"], "mutates": [], "requires": ["ant_hive"],
        "collision": {"footprint": [4, 4], "blocks_pathing": True},
    },
    "buildings/chitin_forge.json": {
        "id": "chitin_forge", "faction": "ants", "hp": 700, "cost": {"minerals": 150},
        "produces": [], "mutates": ["worker_to_soldier"], "requires": ["ant_hive"],
        "collision": {"footprint": [4, 4]},
    },
    "mutations/worker_to_soldier.json": {
        "id": "worker_to_soldier", "from_unit": "ant_worker", "building": "chitin_forge",
        "to_unit": "ant_soldier", "cost": {"minerals": 75}, "time": 20,
    },
    "abilities/queen.json": [
        {"id": "acid_spray", "kind": "target", "target": "unit", "target_filter": ["enemy"], "max_level": 4, "effects": [{"type": "damage", "amount": 75}], "cooldown": 8, "mana": 75},
        {"id": "brood_call", "kind": "target", "max_level": 4, "effects": [{"type": "summon", "unit": "ant_worker", "count": 2}], "cooldown": 30, "mana": 100},
        {"id": "hardened_shell", "kind": "passive", "trigger": "on_attack", "max_level": 4, "effects": [{"type": "stat_mod", "stat": "armor", "add": 2, "duration": 3}], "cooldown": 0, "mana": 0},
        {"id": "swarm_frenzy", "kind": "target", "ultimate": True, "max_level": 3, "effects": [{"type": "stat_mod", "stat": "attack_speed", "mul": 1.5, "duration": 10}], "cooldown": 120, "mana": 200},
        {"id": "royal_presence", "kind": "aura", "radius": 9, "effects": [{"type": "stat_mod", "stat": "attack_speed", "mul": 1.15}], "cooldown": 0, "mana": 0},
    ],
    "heroes/queen_ant.json": {
        "id": "queen_ant", "faction": "ants",
        "base_stats": {"hp": 650, "mana": 250, "armor": 3, "speed": 3, "attack": {"dmg": 24, "range": 1, "cooldown": 1.6}},
        "per_level": {"hp": 70, "mana": 25, "dmg": 3},
        "abilities": ["acid_spray", "brood_call", "hardened_shell", "swarm_frenzy"],
        "aura": "royal_presence",
        "collision": {"radius": 1.0, "mass": 10},
    },
    "maps/test_map.json": {"size": [64, 64]},
}

# Player-facing text the validator requires on units, buildings, abilities and
# heroes (tooltips and the glossary read it).
for _rel, _content in VALID_PACK.items():
    if validate._data_type_for(Path(_rel)) in validate.DESCRIBED_TYPES:
        for _obj in _content if isinstance(_content, list) else [_content]:
            _obj.setdefault("description", f"Test {_obj['id']}.")
            _obj.setdefault("tooltip", "Test tooltip.")
            # Effects that leave a buff or debuff explain it in the buff bar.
            for _eff in _obj.get("effects", []):
                if _eff["type"] in validate.STATUS_EFFECT_TYPES:
                    _eff.setdefault("description", "Test status.")
                    _eff.setdefault("tooltip", "Test status tooltip.")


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
        self.assertEqual(report.entities, 15)

    def test_maps_are_skipped_with_a_note(self):
        report = self.assertValid()
        self.assertTrue(any("maps/test_map.json" in n for n in report.notes))

    def test_toml_files_are_accepted(self):
        del self.pack["buildings/ant_hive.json"]
        self.pack["buildings/ant_hive.toml"] = (
            'id = "ant_hive"\nfaction = "ants"\nhp = 1500\n'
            'description = "The base."\ntooltip = "Protect it."\n'
            'produces = ["ant_worker"]\nmutates = []\nrequires = []\n'
            '[collision]\nfootprint = [5, 5]\n'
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

    def test_missing_description_is_reported(self):
        del self.unit("ant_worker")["description"]
        self.assertError("missing required field 'description'")

    def test_blank_tooltip_is_reported(self):
        self.ability(self.pack["abilities/queen.json"][0]["id"])["tooltip"] = "  "
        self.assertError("needs a non-empty 'tooltip'")

    def test_bad_id_format(self):
        self.unit("ant_worker")["tags"] = ["Ground Unit"]
        self.assertError("does not match")

    def test_unit_needs_collision(self):
        del self.unit("ant_worker")["collision"]
        self.assertError("missing required field 'collision'")

    def test_collision_radius_must_be_positive(self):
        self.unit("ant_worker")["collision"]["radius"] = 0
        self.assertError("collision.radius")

    def test_building_footprint_is_two_cells_counts(self):
        self.pack["buildings/ant_hive.json"]["collision"]["footprint"] = [5]
        self.assertError("footprint")

    def test_building_has_no_radius_any_more(self):
        self.pack["buildings/ant_hive.json"]["radius"] = 2.0
        self.assertError("unknown field 'radius'")

    def test_collision_layer_must_match_movement(self):
        self.unit("ant_soldier")["collision"]["layer"] = "air"
        self.assertError("does not match movement")

    def test_hero_needs_exactly_four_abilities(self):
        self.pack["heroes/queen_ant.json"]["abilities"].pop()
        self.assertError("needs at least 4 item(s)")

    def test_hero_regular_abilities_need_four_ranks(self):
        self.ability("acid_spray")["max_level"] = 3
        self.assertError("'acid_spray' needs max_level 4")

    def test_hero_ultimate_needs_three_ranks(self):
        self.ability("swarm_frenzy")["max_level"] = 4
        self.assertError("'swarm_frenzy' needs max_level 3")

    def test_hero_affinity_needs_its_level_one_passive(self):
        self.pack["heroes/queen_ant.json"]["affinity"] = {"element": "earth", "time": "diurnal"}
        self.assertError("needs a level 1 unlock of 'affinity_earth'")

    def test_mercenary_hero_is_neutral(self):
        self.pack["heroes/queen_ant.json"]["mercenary"] = True
        self.assertError("a tavern hero belongs to faction 'neutral'")

    def test_pending_faction_hero_accepts_missing_faction(self):
        self.pack["heroes/queen_ant.json"]["faction"] = "centipedes"
        self.pack["heroes/queen_ant.json"]["pending_faction"] = True
        self.pack["buildings/ant_royal_altar.json"]["produces"] = []
        self.assertValid()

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
        self.assertError("produces: unknown unit or hero id 'ant_drone'")

    def test_hero_missing_ability(self):
        self.pack["heroes/queen_ant.json"]["abilities"][3] = "meteor"
        self.assertError("abilities: unknown ability id 'meteor'")

    def test_hero_aura_must_be_aura_kind(self):
        self.pack["heroes/queen_ant.json"]["aura"] = "acid_spray"
        self.assertError("has kind 'target', expected 'aura'")

    def test_ability_unknown_effect_type(self):
        self.ability("acid_spray")["effects"][0]["type"] = "meteor"
        self.assertError("unknown effect type 'meteor'")

    def test_ability_stat_mod_stat(self):
        self.ability("royal_presence")["effects"][0]["stat"] = "luck"
        self.assertError("stat_mod stat 'luck' is not supported")

    def test_ability_summon_unknown_unit(self):
        self.ability("brood_call")["effects"][0]["unit"] = "ant_drone"
        self.assertError("effects[0].unit: unknown unit id 'ant_drone'")

    def test_autocast_needs_no_cast_time(self):
        self.ability("acid_spray")["autocast"] = True
        self.ability("acid_spray")["cast_time"] = 0.5
        self.assertError("autocast abilities must have no cast_time")

    def test_ability_hotkey_avoids_order_keys(self):
        self.ability("acid_spray")["hotkey"] = "E"
        self.assertValid()
        for key in "STDKL":
            self.ability("acid_spray")["hotkey"] = key
            self.assertError("is an order key")

    def test_hero_ultimate_last(self):
        abilities = self.pack["heroes/queen_ant.json"]["abilities"]
        abilities[0], abilities[3] = abilities[3], abilities[0]
        self.assertError("must be listed last")
        self.assertError("must be the ultimate")

    def test_hero_xp_and_revive(self):
        hero = self.pack["heroes/queen_ant.json"]
        hero["xp"] = {"table": [200, 500, 900, 1400, 2000, 2700, 3500, 4400, 5400], "radius": 12,
                      "level_falloff_percent": 10, "min_percent": 20}
        hero["revive"] = {"cost_percent": 40, "time": 20}
        self.assertValid()
        hero["xp"]["table"] = []
        self.assertError("xp.table")

    def test_hero_pending_faction_needs_depends_on(self):
        hero = self.pack["heroes/queen_ant.json"]
        hero["faction"] = "bees"
        hero["requires"] = ["bee_hive"]
        self.assertError("unknown faction id 'bees'")
        hero["depends_on"] = ["bees"]
        self.assertValid()

    def test_hero_requires_known_buildings(self):
        self.pack["heroes/queen_ant.json"]["requires"] = ["no_such_spire"]
        self.assertError("no_such_spire")

    def test_neutral_hero_needs_hire(self):
        hero = self.pack["heroes/queen_ant.json"]
        hero["faction"] = "neutral"
        self.assertError("needs a 'hire' block")
        hero["hire"] = {"source": "boss_camp"}
        self.assertError("needs 'boss_level'")
        hero["hire"] = {"source": "boss_camp", "boss_level": 6, "free_hire_on_kill": True}
        self.assertValid()

    def test_faction_hero_cannot_be_hired(self):
        self.pack["heroes/queen_ant.json"]["hire"] = {"source": "tavern"}
        self.assertError("only neutral heroes")

    def test_hero_xp_table_covers_max_level(self):
        hero = self.pack["heroes/queen_ant.json"]
        hero["max_level"] = 10
        hero["xp"] = {"table": [200, 500, 900]}
        self.assertError("needs 9 entries for max_level 10")
        hero["xp"]["table"] = [200, 500, 400, 1400, 2000, 2700, 3500, 4400, 5400]
        self.assertError("must strictly increase")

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


class SimFieldsTest(PackTestCase):
    def test_attack_targets_enum(self):
        self.unit("ant_soldier")["attack"]["targets"] = ["water"]
        self.assertError("'water' is not one of ['ground', 'air']")

    def test_supply_fields(self):
        self.unit("ant_soldier")["supply"] = 2
        self.pack["buildings/ant_hive.json"]["supply"] = 10
        self.assertValid()

    def test_hero_supply(self):
        self.pack["heroes/queen_ant.json"]["supply"] = 4
        self.assertValid()
        self.pack["heroes/queen_ant.json"]["supply"] = -1
        self.assertError("$.supply: -1 is less than minimum 0")

    def test_building_income(self):
        self.pack["buildings/ant_hive.json"]["income"] = {"food": 30, "nectar": 5}
        self.assertValid()
        self.pack["buildings/ant_hive.json"]["income"] = {"food": -30}
        self.assertError("$.income.food: -30 is less than minimum 0")

    def test_air_unit(self):
        self.unit("ant_soldier").update(movement="air", flight_height=3.0)
        self.unit("ant_soldier")["collision"]["layer"] = "air"
        self.assertValid()

    def test_movement_enum(self):
        self.unit("ant_soldier")["movement"] = "underground"
        self.assertError("'underground' is not one of ['ground', 'air']")

    def test_flight_height_needs_air_movement(self):
        self.unit("ant_soldier")["flight_height"] = 3.0
        self.assertError("flight_height: only allowed with movement 'air'")

    def test_tunnel_entrance(self):
        self.pack["buildings/ant_hive.json"]["tunnel"] = {"travel_time": 2, "capacity": 0}
        self.assertValid()

    def test_tunnel_needs_positive_travel_time(self):
        self.pack["buildings/ant_hive.json"]["tunnel"] = {"travel_time": 0, "capacity": 0}
        self.assertError("$.tunnel.travel_time: 0 must be greater than 0")

    def test_supply_cannot_be_negative(self):
        self.pack["buildings/ant_hive.json"]["supply"] = -10
        self.assertError("$.supply: -10 is less than minimum 0")

    def test_gather_needs_positive_amount(self):
        self.unit("ant_worker")["gather"]["amount"] = 0
        self.assertError("$.gather.amount: 0 is less than minimum 1")

    def test_altar_produces_unknown_hero(self):
        self.pack["buildings/ant_royal_altar.json"]["produces"] = ["king_ant"]
        self.assertError("produces: unknown unit or hero id 'king_ant'")

    def test_target_only_for_target_kind(self):
        self.ability("hardened_shell")["target"] = "self"
        self.assertError("target: only allowed for kind 'target', not 'passive'")

    def test_trigger_only_for_passive_kind(self):
        self.ability("acid_spray")["trigger"] = "on_attack"
        self.assertError("trigger: only allowed for kind 'passive', not 'target'")

    def test_start_unit_count_must_be_positive(self):
        self.pack["factions/ants/faction.json"]["start"]["units"][0]["count"] = 0
        self.assertError("$.start.units[0].count: 0 is less than minimum 1")

    def test_start_unknown_unit(self):
        self.pack["factions/ants/faction.json"]["start"]["units"][0]["id"] = "ant_drone"
        self.assertError("start.units: unknown unit id 'ant_drone'")


DAMAGE_TABLE = {
    "id": "damage_table",
    "multipliers": {
        t: {"light": 100, "medium": 100, "armored": 100, "hero": 100, "structure": 100, "fortified": 100}
        for t in ("pierce", "chitin", "acid", "poison", "bite")
    },
}


class CombatFieldsTest(PackTestCase):
    def spitter(self, **attack):
        unit = copy.deepcopy(self.unit("ant_soldier"))
        unit["id"] = "ant_spitter"
        unit["attack"] = {"kind": "ranged", "dmg": 10, "range": 4.5, "cooldown": 1.5, "projectile_speed": 9.0}
        unit["attack"].update(attack)
        self.pack["units/ants.json"].append(unit)
        return unit

    def test_full_ranged_attack_is_valid(self):
        self.spitter(windup=0.4, homing=False, splash_radius=1.0, min_range=1.0, can_target_air=True,
                     can_target_ground=True, damage_type="acid", bonus_vs={"armored": 150})
        self.unit("ant_soldier")["armor_type"] = "armored"
        self.pack["combat/damage_table.json"] = DAMAGE_TABLE
        self.assertValid()

    def test_ranged_needs_projectile_speed(self):
        del self.spitter()["attack"]["projectile_speed"]
        self.assertError("attack.projectile_speed: required for ranged attacks")

    def test_kind_omitted_is_inferred_from_range(self):
        # Legacy data: range 4.5 without kind is ranged, so it needs a projectile speed too.
        attack = self.spitter()["attack"]
        del attack["kind"], attack["projectile_speed"]
        self.assertError("attack.projectile_speed: required for ranged attacks")

    def test_projectile_fields_only_on_ranged(self):
        self.unit("ant_soldier")["attack"].update(homing=True, min_range=0.2)
        report = self.assertError("attack.homing: only allowed on ranged attacks")
        self.assertTrue(any("attack.min_range: only allowed on ranged" in e for e in report.errors))

    def test_kind_enum(self):
        self.unit("ant_soldier")["attack"]["kind"] = "magic"
        self.assertError("'magic' is not one of ['melee', 'ranged']")

    def test_windup_not_longer_than_cooldown(self):
        self.unit("ant_soldier")["attack"]["windup"] = 2.0
        self.assertError("attack.windup: must not exceed cooldown (1.2)")

    def test_min_range_below_range(self):
        self.spitter(min_range=4.5)
        self.assertError("attack.min_range: must be less than range (4.5)")

    def test_targets_and_can_target_do_not_mix(self):
        self.unit("ant_soldier")["attack"]["can_target_air"] = False
        self.assertError("attack.targets: deprecated, do not combine")

    def test_attack_must_hit_some_layer(self):
        self.spitter(can_target_air=False, can_target_ground=False)
        self.assertError("attack: can target neither air nor ground")

    def test_damage_and_armor_type_enums(self):
        self.spitter(damage_type="fire")
        self.unit("ant_worker")["armor_type"] = "paper"
        report = self.assertError("'fire' is not one of")
        self.assertTrue(any("'paper' is not one of" in e for e in report.errors))

    def test_bonus_vs_is_a_percent(self):
        self.spitter(bonus_vs={"armored": 1.5})
        self.assertError("$.attack.bonus_vs.armored: expected integer")

    def test_hero_attack_is_checked(self):
        self.pack["heroes/queen_ant.json"]["base_stats"]["attack"]["kind"] = "ranged"
        self.assertError("base_stats.attack.projectile_speed: required for ranged attacks")

    def test_damage_table_must_be_complete(self):
        table = copy.deepcopy(DAMAGE_TABLE)
        del table["multipliers"]["acid"]["structure"]
        self.pack["combat/damage_table.json"] = table
        self.assertError("$.multipliers.acid: missing required field 'structure'")

    def test_only_one_damage_table(self):
        self.pack["combat/damage_table.json"] = DAMAGE_TABLE
        self.pack["combat/other.json"] = dict(DAMAGE_TABLE, id="other_table")
        self.assertError("only one damage table is allowed")


class BuildBlockTest(PackTestCase):
    def forge(self):
        return self.pack["buildings/chitin_forge.json"]

    def test_build_block_is_valid(self):
        self.forge()["build"] = {"workers_required": 2, "workers_max": 4, "time": 40, "speedup": 35, "cancel_refund": 75}
        self.assertValid()

    def test_build_block_needs_required_and_time(self):
        self.forge()["build"] = {"workers_max": 2}
        report = self.assertError("$.build: missing required field 'workers_required'")
        self.assertTrue(any("missing required field 'time'" in e for e in report.errors))

    def test_workers_max_below_required(self):
        self.forge()["build"] = {"workers_required": 3, "workers_max": 2, "time": 40}
        self.assertError("build.workers_max: must be at least workers_required (3)")

    def test_build_time_and_build_block_do_not_mix(self):
        self.forge().update(build_time=40, build={"workers_required": 1, "time": 40})
        self.assertError("build_time: legacy field, do not combine with build.time")

    def test_building_attack_uses_attack_rules(self):
        self.forge()["attack"] = {"kind": "ranged", "dmg": 10, "range": 6, "cooldown": 1.5, "projectile_speed": 10}
        self.assertValid()
        del self.forge()["attack"]["projectile_speed"]
        self.assertError("attack.projectile_speed: required for ranged attacks")

    def test_refund_is_a_percentage(self):
        self.forge()["build"] = {"workers_required": 1, "time": 40, "cancel_refund": 150}
        self.assertError("$.build.cancel_refund: 150 is greater than maximum 100")


class DayNightTest(PackTestCase):
    def rules(self, **day_night):
        self.pack["rules/rules.json"] = {"id": "rules", "day_night": day_night}

    def test_rules_file_is_valid(self):
        self.rules(day_seconds=300, night_seconds=180, twilight_seconds=30, start_seconds=60, frozen=False)
        self.assertValid()

    def test_twilight_must_fit_in_both_halves(self):
        self.rules(night_seconds=20)
        self.assertError("day_night.twilight_seconds: must be shorter than night_seconds (20)")

    def test_start_must_be_inside_the_cycle(self):
        self.rules(day_seconds=100, night_seconds=50, start_seconds=150)
        self.assertError("day_night.start_seconds: must be inside the cycle")

    def test_only_one_rules_file(self):
        self.rules()
        self.pack["rules/more.json"] = {"id": "more_rules"}
        self.assertError("only one rules file is allowed")

    def test_circadian_block_and_tags(self):
        soldier = self.unit("ant_soldier")
        soldier["tags"].append("diurnal")
        soldier["circadian"] = {"day": {"damage_pct": 10, "speed_pct": 10, "vision": 8},
                                "night": {"damage_pct": -10, "speed_pct": -10, "vision": 5}}
        self.assertValid()

    def test_diurnal_unit_cannot_be_stronger_at_night(self):
        soldier = self.unit("ant_soldier")
        soldier["tags"].append("diurnal")
        soldier["circadian"] = {"day": {"damage_pct": -5}, "night": {"damage_pct": 10}}
        self.assertError("circadian: diurnal unit has a higher night damage_pct (10 > -5)")

    def test_not_both_diurnal_and_nocturnal(self):
        self.unit("ant_soldier")["tags"] += ["diurnal", "nocturnal"]
        self.assertError("tags: a unit cannot be both diurnal and nocturnal")

    def test_circadian_percent_bounds(self):
        self.unit("ant_soldier")["circadian"] = {"day": {"damage_pct": 80}}
        self.assertError("$.circadian.day.damage_pct: 80 is greater than maximum 50")

    def test_sleeps_at_enum(self):
        # Any unit may say when it sleeps as a creep: maps use faction units in camps.
        self.unit("ant_soldier")["sleeps_at"] = "night"
        self.pack["units/neutral/stag_beetle.json"]["sleeps_at"] = "day"
        self.assertValid()
        self.unit("ant_soldier")["sleeps_at"] = "noon"
        self.assertError("'noon' is not one of ['day', 'night']")

    def test_hero_circadian_is_checked(self):
        hero = self.pack["heroes/queen_ant.json"]
        hero["tags"] = ["nocturnal"]
        hero["circadian"] = {"day": {"damage_pct": 8}, "night": {"damage_pct": -8}}
        self.assertError("circadian: nocturnal unit has a higher day damage_pct (8 > -8)")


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

    def test_override_nested_partial_patch(self):
        # Overrides deep-merge, so attack.dmg alone must be enough.
        self.species()["override"]["units"]["ant_soldier"]["attack"] = {"dmg": 18}
        self.assertValid()

    def test_override_nested_value_still_checked(self):
        self.species()["override"]["units"]["ant_soldier"]["attack"] = {"dmg": -1}
        self.assertError("$.override.units.ant_soldier.attack.dmg: -1 is less than minimum 0")

    def test_add_entity_of_another_faction(self):
        self.species()["add"]["units"].append("stag_beetle")
        self.assertError("add.units: 'stag_beetle' belongs to faction 'neutral', not 'ants'")

    def test_bad_colour(self):
        self.species()["color"] = "red"
        self.assertError("$.color: 'red' does not match")


class LootTest(PackTestCase):
    """data/loot pickups and data/loot_tables: kinds, references, matchers, placeholders."""

    def setUp(self):
        super().setUp()
        self.pack["loot/meat.json"] = {
            "id": "loot_meat", "name": "Meat", "description": "Heals {amount} over {duration} s.",
            "tooltip": "+{food} food.", "icon": "icon_loot_meat", "icon_color": "#aa0000", "kind": "meat",
            "rarity": "common", "amount": 100, "duration": 4, "food": 5, "weight": 10,
        }
        self.pack["loot/vial.json"] = {
            "id": "loot_vial", "name": "Vial", "description": "Venom.", "tooltip": "Next {hits} hits.",
            "icon": "icon_loot_vial", "icon_color": "#00ff00", "kind": "poison", "rarity": "uncommon",
            "amount": 5, "duration": 20, "hits": 4, "weight": 5,
        }
        self.pack["loot_tables/tables.json"] = [
            {"id": "lt_soldier", "for": ["ant_soldier", "tag:melee"], "drops": [{"pickup": "loot_meat", "chance": 40}]},
            {"id": "lt_camp", "for": ["camp:hard"], "pool": {"rolls": 2, "pickups": [{"pickup": "loot_vial"}]}},
        ]

    def test_loot_passes(self):
        self.assertValid()

    def test_table_pickup_must_exist(self):
        self.pack["loot_tables/tables.json"][0]["drops"].append({"pickup": "loot_ghost", "chance": 5})
        self.assertError("unknown pickup id 'loot_ghost'")

    def test_table_unit_must_exist(self):
        self.pack["loot_tables/tables.json"][0]["for"].append("ghost_bug")
        self.assertError("for: unknown unit id 'ghost_bug'")

    def test_matcher_claimed_once(self):
        self.pack["loot_tables/tables.json"][1]["for"].append("tag:melee")
        self.assertError("already covered by loot table 'lt_soldier'")

    def test_poison_needs_hits(self):
        del self.pack["loot/vial.json"]["hits"]
        self.assertError("kind poison: needs 'hits'")

    def test_food_only_on_meat(self):
        self.pack["loot/vial.json"]["food"] = 3
        self.assertError("food: only meat")

    def test_every_pickup_needs_icon_and_description(self):
        del self.pack["loot/meat.json"]["icon"]
        self.assertError("missing required field 'icon'")

    def test_unknown_placeholder(self):
        self.pack["loot/meat.json"]["tooltip"] = "+{hits}"
        self.assertError("placeholder {hits}")

    def test_pickup_id_must_not_clash_with_an_ability(self):
        self.pack["loot/meat.json"]["id"] = "acid_spray"
        self.pack["loot_tables/tables.json"][0]["drops"][0]["pickup"] = "acid_spray"
        self.assertError("clashes with an ability id")


class PlayerTextTest(PackTestCase):
    """docs/TEXT_STYLE.md: plain ASCII, no hardcoded numbers, placeholders that resolve, HUD-sized."""

    def test_placeholders_that_resolve_are_valid(self):
        self.unit("ant_soldier")["tooltip"] = "Melee, {damage} damage every {cooldown}s, {hp} HP, costs {cost}."
        self.ability("acid_spray")["tooltip"] = "Deals {damage} damage."
        self.assertValid()

    def test_hardcoded_number(self):
        self.unit("ant_soldier")["tooltip"] = "Deals 14 damage."
        self.assertError("units/ants.json[1]: tooltip: hardcodes a number")

    def test_unknown_placeholder(self):
        self.unit("ant_soldier")["tooltip"] = "Heals {heal} HP."
        self.assertError("tooltip: placeholder {heal}: no such field")

    def test_unknown_modifier(self):
        self.unit("ant_soldier")["tooltip"] = "{damage|double}"
        self.assertError("unknown modifier")

    def test_stray_brace(self):
        self.unit("ant_soldier")["description"] = "Deals {Damage} damage."
        self.assertError("stray brace")

    def test_cyrillic_is_rejected(self):
        self.unit("ant_soldier")["description"] = "Soldier \u043c\u0440\u0430\u0432."
        self.assertError("Cyrillic character")

    def test_smart_punctuation_is_rejected(self):
        self.unit("ant_soldier")["tooltip"] = "Front line \u2014 cheap."
        self.assertError("non-ASCII character")

    def test_length_is_measured_after_filling(self):
        self.unit("ant_soldier")["description"] = "x" * 155 + "{cost}"  # 155 + "25 food, 75 minerals"
        self.assertError("characters once filled, at most 160")
        self.unit("ant_soldier")["description"] = "x" * 160
        self.assertValid()

    def test_every_rank_counts_toward_the_limit(self):
        self.ability("acid_spray")["effects"][0]["amount_per_level"] = 25
        self.ability("acid_spray")["tooltip"] = "x" * 312 + "{damage}"  # "75/100/125" is 10 characters
        self.assertError("characters once filled, at most 320")

    def test_mutation_needs_text(self):
        del self.pack["mutations/worker_to_soldier.json"]["tooltip"]
        self.assertError("mutations/worker_to_soldier.json: $: missing required field 'tooltip'")

    def test_status_effect_needs_text(self):
        del self.ability("hardened_shell")["effects"][0]["description"]
        self.assertError("abilities/queen.json[2]: effects[0].description: needs non-empty player text")

    def test_status_effect_text_falls_back_to_its_ability(self):
        self.ability("hardened_shell")["effects"][0]["description"] = "+{add} armor for {duration}s; cooldown {cooldown}s."
        self.assertValid()

    def test_instant_effects_need_no_text(self):
        self.assertEqual(self.ability("acid_spray")["effects"][0].get("description"), None)
        self.assertValid()

    def test_hero_form_needs_text_and_falls_back_to_the_hero(self):
        hero = self.pack["heroes/queen_ant.json"]
        hero["forms"] = [{"level": 5, "id": "winged_queen", "description": "At level {level}: range {range}."}]
        self.assertError("missing required field 'tooltip'")
        hero["forms"][0]["tooltip"] = "{damage} damage, {attributes.agi} Agility."
        self.assertError("forms[0].tooltip: placeholder {attributes.agi}: no such field")
        hero["forms"][0]["attributes"] = {"agi": 6}
        self.assertValid()

    def test_unlock_description_is_checked(self):
        self.pack["heroes/queen_ant.json"]["unlocks"] = [
            {"level": 4, "kind": "aura_radius", "radius_bonus": 2, "description": "Aura reaches 2 further."}]
        self.assertError("unlocks[0].description: hardcodes a number")
        self.pack["heroes/queen_ant.json"]["unlocks"][0]["description"] = "Aura reaches {radius_bonus} further."
        self.assertValid()


class GlossaryTest(PackTestCase):
    """data/glossary.json: one file in the data root holding every game term."""

    def add_glossary(self, *entries):
        self.pack["glossary.json"] = list(entries) or [
            {"id": "supply", "term": "Supply", "short": "How many units you can field.",
             "long": "Houses raise the cap. Ctrl+1 saves a group.", "see_also": ["worker"]},
            {"id": "worker", "term": "Worker", "short": "Gathers and builds.", "long": "Mutates into warriors."},
        ]

    def test_glossary_in_the_data_root_is_validated(self):
        self.add_glossary()
        report = self.assertValid()
        self.assertEqual(report.entities, 17)

    def test_glossary_needs_short_and_long(self):
        self.add_glossary({"id": "supply", "term": "Supply", "short": "Units you can field."})
        self.assertError("glossary.json[0]: $: missing required field 'long'")

    def test_glossary_see_also_must_exist(self):
        self.add_glossary({"id": "supply", "term": "Supply", "short": "Cap.", "long": "Houses.", "see_also": ["food"]})
        self.assertError("see_also: unknown glossary id 'food'")

    def test_glossary_has_no_placeholders(self):
        self.add_glossary({"id": "supply", "term": "Supply", "short": "Gives {supply}.", "long": "Houses."})
        self.assertError("placeholders need a data object")

    def test_glossary_text_is_plain_and_bounded(self):
        self.add_glossary({"id": "supply", "term": "Supply", "short": "x" * 161, "long": "Caf\u00e9."})
        self.assertError("short: 161 characters, at most 160")
        self.assertError("long: non-ASCII character")

    def test_other_root_files_are_still_rejected(self):
        self.pack["notes.json"] = {"id": "x"}
        self.assertError("notes.json: cannot tell the data type")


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
        self.assertIn("OK: 15 entities", out)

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
