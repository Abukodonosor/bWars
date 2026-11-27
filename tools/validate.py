#!/usr/bin/env python3
"""Validate every Bug Wars data file against its JSON Schema and check cross-references.

Usage:
    python3 tools/validate.py [--data DIR] [--schema DIR]
    python3 tools/validate.py --mod mods/<id> [--schema DIR]   (base + that mod, merged; tools/modkit.py)

Exit codes: 0 = all valid, 1 = validation errors, 2 = usage / setup error.

Stdlib only on purpose: CI and modders should not need a pip install to validate data.
That means we ship a small JSON Schema (draft 2020-12) subset validator. Schemas using a
keyword outside SUPPORTED_KEYWORDS are rejected at load time, so a schema can never
silently rely on a check that is not actually enforced.

Data layout: the data type of a file is taken from the nearest ancestor directory under
the data root whose name is in TYPE_DIRS (e.g. data/factions/ants/units/worker.json is a
unit, data/factions/ants/faction.json is a faction). A file holds one object or a JSON
array of objects of that type. .toml files are accepted too (one object per file).
"""

from __future__ import annotations

import argparse
import copy
import json
import re
import sys
import tomllib
from dataclasses import dataclass, field
from pathlib import Path

import text_format

REPO_ROOT = Path(__file__).resolve().parent.parent

# Directory name -> data type. The data type name is also the schema file stem.
TYPE_DIRS = {
    "units": "unit",
    "buildings": "building",
    "mutations": "mutation",
    "heroes": "hero",
    "abilities": "ability",
    "factions": "faction",
    "species": "species",
    "combat": "damage_table",
    "upgrades": "upgrade",
    "rules": "rules",
    "healing": "healing_rules",
    "loot": "pickup",
    "loot_tables": "loot_table",
    "modes": "mode",
    "camp_presets": "camp_preset",
    "raids": "raid_rules",
}
# Creep size class -> allowed collision radius (world units, inclusive), see docs/NEUTRALS.md.
CREEP_SIZE_RADIUS = {
    "tiny": (0.2, 0.35), "small": (0.35, 0.55), "medium": (0.55, 0.8), "large": (0.8, 1.2), "huge": (1.2, 2.0),
}
# Files directly in the data root -> data type.
ROOT_FILES = {"glossary.json": "glossary"}
# data/evolution/<stem>.json -> data type: one folder, one file per kind (docs/EVOLUTION_TREES.md).
EVOLUTION_DIR = "evolution"
EVOLUTION_FILES = {
    "traits": "trait",
    "aspects": "aspect",
    "combos": "combo",
    "set_bonuses": "set_bonus",
    "super_forms": "super_form",
    "element_matrix": "element_matrix",
}
# Bot data lives under data/ai/<dir>/ (docs/BOT.md). Matched only below data/ai so the
# generic folder names never claim game data elsewhere.
AI_TYPE_DIRS = {
    "personalities": "ai_personality",
    "difficulties": "ai_difficulty",
    "plans": "ai_plan",
}
# Roles the bot sorts units into (sim/ai/ai_data.gd role_of), so plan role names stay real.
AI_ROLES = {"melee", "ranged", "healer", "siege", "trap", "support", "anti_air", "kamikaze"}
# Directories we know about but do not validate yet (no schema in v0).
UNVALIDATED_DIRS = {"maps"}
# Plural key used by species overlays (add/remove/override) -> data type.
OVERLAY_SECTIONS = {
    "units": "unit",
    "buildings": "building",
    "mutations": "mutation",
    "heroes": "hero",
    "abilities": "ability",
}
# Types whose files must carry player-facing "description" and "tooltip" text.
DESCRIBED_TYPES = {"unit", "building", "ability", "hero", "mutation", "pickup"}
# Player text limits in characters, measured after placeholders are filled (every ability rank shown,
# the longest case), so the HUD tooltip never overflows. docs/TEXT_STYLE.md.
TEXT_LIMITS = {"description": 160, "tooltip": 320}
GLOSSARY_LIMITS = {"term": 40, "short": 160, "long": 900}
# Ability effects that leave a status (buff or debuff) on a unit; each explains itself in the buff bar.
STATUS_EFFECT_TYPES = {"stat_mod", "dot", "stun", "root", "ground_flyer", "burrow", "stealth", "reveal", "hot", "heal_zone"}
# Creeps and mercenaries belong to this faction; it has no faction file.
NEUTRAL_FACTION = "neutral"
# Ability effect types the sim runs (keep in sync with sim/data_loader.gd EFFECT_TYPES).
EFFECT_TYPES = {
    "damage", "heal", "dot", "stat_mod", "stun", "root", "summon", "spawn_eggs",
    "knockback", "dash", "burrow", "ground_flyer", "reveal", "stealth", "mana", "hot", "heal_zone", "barrage",
}
# Command-card keys that are not ability cells (Agent I's card, client/scripts/ui/hotkeys.gd):
# M move, S stop (X alias), H hold, A attack, P patrol, G gather, B build, T mutate, D burrow,
# K spell book, L learn; U and V were mutate and burrow before. Unit ability hotkeys must avoid them.
ORDER_HOTKEYS = set("MSXHAPGBTDKLUV")
# Passive triggers the sim fires: on a landed hit, and where the unit dies (kamikaze bursts).
PASSIVE_TRIGGERS = {"on_attack", "on_death"}
STAT_MOD_STATS = {"damage", "armor", "speed", "attack_speed", "hp_regen", "mana_regen"}
# Pickup fields that only poison uses, and the tooltip placeholders pickups may use.
POISON_ONLY_FIELDS = ("hits", "hit_duration", "max_hits")
PICKUP_PLACEHOLDERS = {"amount", "duration", "food", "hits", "hit_duration"}
# Win condition parameters (mode files): which kind uses which field, and which it needs.
WIN_CONDITION_FIELDS = ("minutes", "count", "seconds", "points")
WIN_CONDITION_FIELDS_BY_KIND = {
    "destroy_all_buildings": (),
    "destroy_main_base": (),
    "kill_hero": (),
    "eliminate_all": (),
    "survive": ("minutes",),
    "kill_units": ("count",),
    "hold_points": ("count", "seconds", "points"),
}
WIN_CONDITION_REQUIRED = {"survive": ("minutes",), "kill_units": ("count",), "hold_points": ("seconds",)}
# Attacks with no "kind" longer than this are ranged (matches the sim's legacy rule).
LEGACY_MELEE_MAX_RANGE = 1.5
# Sim defaults for the day/night clock (seconds), used to check partial blocks.
DAY_NIGHT_DEFAULTS = {"day_seconds": 300, "night_seconds": 180, "twilight_seconds": 30}
# Unit tags that state a day/night bias; circadian numbers must agree with them.
CIRCADIAN_TAGS = ("diurnal", "nocturnal")


def day_night_errors(block: dict | None, where: str, base: dict | None = None) -> list[str]:
    """Twilight must fit inside both halves; start must fall inside the cycle. `base` holds the
    values a partial block (a map override) falls back to before the sim defaults."""
    if not isinstance(block, dict):
        return []
    merged = {**DAY_NIGHT_DEFAULTS, **(base or {}), **block}
    errors = []
    tw = merged["twilight_seconds"]
    for half in ("day_seconds", "night_seconds"):
        if tw >= merged[half]:
            errors.append(f"{where}.twilight_seconds: must be shorter than {half} ({merged[half]})")
    if "start_seconds" in block and block["start_seconds"] >= merged["day_seconds"] + merged["night_seconds"]:
        errors.append(f"{where}.start_seconds: must be inside the cycle (< day_seconds + night_seconds)")
    return errors


# Attack fields that only make sense on a projectile.
RANGED_ONLY_ATTACK_FIELDS = ("projectile_speed", "homing", "min_range", "trajectory", "arc_height")

ANNOTATION_KEYWORDS = {"$schema", "$id", "$defs", "title", "description", "$comment"}
SUPPORTED_KEYWORDS = ANNOTATION_KEYWORDS | {
    "$ref", "type", "enum", "const",
    "properties", "required", "additionalProperties", "propertyNames",
    "minProperties", "maxProperties",
    "items", "minItems", "maxItems", "uniqueItems",
    "minimum", "maximum", "exclusiveMinimum", "exclusiveMaximum",
    "minLength", "maxLength", "pattern",
}


class SchemaError(Exception):
    """A schema file is broken or uses an unsupported keyword (a tooling bug, not a data bug)."""


# --------------------------------------------------------------------------- schema subset


class SchemaSet:
    """All schema documents in schema/, keyed by $id (which equals the file name)."""

    def __init__(self, schema_dir: Path):
        self.docs: dict[str, dict] = {}
        for path in sorted(schema_dir.glob("*.schema.json")):
            try:
                doc = json.loads(path.read_text(encoding="utf-8"))
            except json.JSONDecodeError as exc:
                raise SchemaError(f"{path}: invalid JSON: {exc}") from exc
            doc_id = doc.get("$id", path.name)
            if doc_id != path.name:
                raise SchemaError(f"{path}: $id {doc_id!r} must equal the file name")
            _check_keywords(doc, f"{path.name}#")
            self.docs[doc_id] = doc
        for doc_id, doc in self.docs.items():
            self._check_refs(doc, doc_id)

    def for_type(self, data_type: str) -> tuple[dict, str]:
        doc_id = f"{data_type}.schema.json"
        if doc_id not in self.docs:
            raise SchemaError(f"missing schema {doc_id}")
        return self.docs[doc_id], doc_id

    def resolve(self, ref: str, base: str) -> tuple[dict, str]:
        doc_part, _, pointer = ref.partition("#")
        doc_id = doc_part or base
        if doc_id not in self.docs:
            raise SchemaError(f"{base}: $ref to unknown schema {ref!r}")
        node = self.docs[doc_id]
        for token in filter(None, pointer.split("/")):
            token = token.replace("~1", "/").replace("~0", "~")
            if not isinstance(node, dict) or token not in node:
                raise SchemaError(f"{base}: unresolvable $ref {ref!r}")
            node = node[token]
        return node, doc_id

    def _check_refs(self, node, base: str) -> None:
        if isinstance(node, dict):
            if "$ref" in node:
                self.resolve(node["$ref"], base)
            for value in node.values():
                self._check_refs(value, base)
        elif isinstance(node, list):
            for value in node:
                self._check_refs(value, base)


def _check_keywords(schema, where: str) -> None:
    if isinstance(schema, bool):
        return
    if not isinstance(schema, dict):
        raise SchemaError(f"{where}: schema must be an object or boolean")
    unknown = set(schema) - SUPPORTED_KEYWORDS
    if unknown:
        raise SchemaError(f"{where}: unsupported schema keyword(s) {sorted(unknown)}")
    for key in ("properties", "$defs"):
        for name, sub in schema.get(key, {}).items():
            _check_keywords(sub, f"{where}/{key}/{name}")
    for key in ("additionalProperties", "propertyNames", "items"):
        if key in schema:
            _check_keywords(schema[key], f"{where}/{key}")


_TYPE_CHECKS = {
    "object": lambda v: isinstance(v, dict),
    "array": lambda v: isinstance(v, list),
    "string": lambda v: isinstance(v, str),
    "boolean": lambda v: isinstance(v, bool),
    "null": lambda v: v is None,
    # bool is a subclass of int in Python; JSON true is never a number.
    "integer": lambda v: isinstance(v, int) and not isinstance(v, bool),
    "number": lambda v: isinstance(v, (int, float)) and not isinstance(v, bool),
}


def _canonical(value) -> str:
    return json.dumps(value, sort_keys=True)


def validate_instance(
    value, schema, schemas: SchemaSet, base: str, path: str = "$", partial: bool = False
) -> list[str]:
    """Return human-readable errors for value against schema (empty list = valid).

    partial=True skips "required" at every depth: species overrides deep-merge, so a patch
    may set attack.dmg alone without restating the rest of attack.
    """
    if schema is True:
        return []
    if schema is False:
        return [f"{path}: not allowed here"]

    errors: list[str] = []
    if "$ref" in schema:
        target, target_base = schemas.resolve(schema["$ref"], base)
        errors += validate_instance(value, target, schemas, target_base, path, partial)

    if "type" in schema:
        types = schema["type"] if isinstance(schema["type"], list) else [schema["type"]]
        if not any(_TYPE_CHECKS[t](value) for t in types):
            # Further checks would only produce noise for a value of the wrong type.
            return errors + [f"{path}: expected {' or '.join(types)}, got {_json_type(value)}"]

    if "enum" in schema and value not in schema["enum"]:
        errors.append(f"{path}: {value!r} is not one of {schema['enum']}")
    if "const" in schema and value != schema["const"]:
        errors.append(f"{path}: must equal {schema['const']!r}")

    if _TYPE_CHECKS["number"](value):
        if "minimum" in schema and value < schema["minimum"]:
            errors.append(f"{path}: {value} is less than minimum {schema['minimum']}")
        if "maximum" in schema and value > schema["maximum"]:
            errors.append(f"{path}: {value} is greater than maximum {schema['maximum']}")
        if "exclusiveMinimum" in schema and value <= schema["exclusiveMinimum"]:
            errors.append(f"{path}: {value} must be greater than {schema['exclusiveMinimum']}")
        if "exclusiveMaximum" in schema and value >= schema["exclusiveMaximum"]:
            errors.append(f"{path}: {value} must be less than {schema['exclusiveMaximum']}")

    if isinstance(value, str):
        if "minLength" in schema and len(value) < schema["minLength"]:
            errors.append(f"{path}: string shorter than {schema['minLength']}")
        if "maxLength" in schema and len(value) > schema["maxLength"]:
            errors.append(f"{path}: string longer than {schema['maxLength']}")
        if "pattern" in schema and not re.search(schema["pattern"], value):
            errors.append(f"{path}: {value!r} does not match {schema['pattern']}")

    if isinstance(value, list):
        if "minItems" in schema and len(value) < schema["minItems"]:
            errors.append(f"{path}: needs at least {schema['minItems']} item(s), has {len(value)}")
        if "maxItems" in schema and len(value) > schema["maxItems"]:
            errors.append(f"{path}: allows at most {schema['maxItems']} item(s), has {len(value)}")
        if schema.get("uniqueItems"):
            seen: set[str] = set()
            for item in value:
                key = _canonical(item)
                if key in seen:
                    errors.append(f"{path}: duplicate item {item!r}")
                seen.add(key)
        if "items" in schema:
            for i, item in enumerate(value):
                errors += validate_instance(item, schema["items"], schemas, base, f"{path}[{i}]", partial)

    if isinstance(value, dict):
        for name in [] if partial else schema.get("required", []):
            if name not in value:
                errors.append(f"{path}: missing required field {name!r}")
        if "minProperties" in schema and len(value) < schema["minProperties"]:
            errors.append(f"{path}: needs at least {schema['minProperties']} field(s)")
        if "maxProperties" in schema and len(value) > schema["maxProperties"]:
            errors.append(f"{path}: allows at most {schema['maxProperties']} field(s)")
        props = schema.get("properties", {})
        for name, item in value.items():
            child = f"{path}.{name}"
            if "propertyNames" in schema:
                errors += [
                    f"{child}: invalid field name ({e.split(': ', 1)[1]})"
                    for e in validate_instance(name, schema["propertyNames"], schemas, base, child)
                ]
            if name in props:
                errors += validate_instance(item, props[name], schemas, base, child, partial)
            elif "additionalProperties" in schema:
                extra = schema["additionalProperties"]
                if extra is False:
                    errors.append(f"{path}: unknown field {name!r}")
                else:
                    errors += validate_instance(item, extra, schemas, base, child, partial)
    return errors


def _json_type(value) -> str:
    for name in ("null", "boolean", "integer", "number", "string", "array", "object"):
        if _TYPE_CHECKS[name](value):
            return name
    return type(value).__name__


# --------------------------------------------------------------------------- data loading


@dataclass
class Entity:
    data_type: str
    obj: dict
    source: str  # "relative/path.json" or "relative/path.json[3]"
    valid: bool = True

    @property
    def id(self):
        return self.obj.get("id")


@dataclass
class Report:
    errors: list[str] = field(default_factory=list)
    notes: list[str] = field(default_factory=list)
    files: int = 0
    entities: int = 0

    @property
    def ok(self) -> bool:
        return not self.errors


def _data_type_for(rel: Path) -> str | None:
    """Nearest ancestor dir in TYPE_DIRS wins; None means 'not validated'."""
    if len(rel.parts) >= 3 and rel.parts[0] == "ai":
        if rel.parts[1] in AI_TYPE_DIRS:
            return AI_TYPE_DIRS[rel.parts[1]]
        raise LookupError
    if len(rel.parts) == 1 and rel.name in ROOT_FILES:
        return ROOT_FILES[rel.name]
    for part in reversed(rel.parts[:-1]):
        if part == EVOLUTION_DIR:
            if rel.stem in EVOLUTION_FILES:
                return EVOLUTION_FILES[rel.stem]
            raise LookupError
        if part in TYPE_DIRS:
            return TYPE_DIRS[part]
        if part in UNVALIDATED_DIRS:
            return None
    raise LookupError


def _load_file(path: Path):
    if path.suffix == ".toml":
        with path.open("rb") as fh:
            return tomllib.load(fh)
    return json.loads(path.read_text(encoding="utf-8"))


def load_entities(data_dir: Path, report: Report) -> list[Entity]:
    entities: list[Entity] = []
    for path in sorted(p for p in data_dir.rglob("*") if p.suffix in (".json", ".toml") and p.is_file()):
        rel = path.relative_to(data_dir)
        try:
            data_type = _data_type_for(rel)
        except LookupError:
            report.errors.append(
                f"{rel}: cannot tell the data type; put it under one of {sorted(TYPE_DIRS)}"
            )
            continue
        if data_type is None:
            report.notes.append(f"{rel}: skipped (no schema for this directory yet)")
            continue
        report.files += 1
        try:
            content = _load_file(path)
        except (json.JSONDecodeError, tomllib.TOMLDecodeError, UnicodeDecodeError) as exc:
            report.errors.append(f"{rel}: cannot parse: {exc}")
            continue
        items = content if isinstance(content, list) else [content]
        for i, obj in enumerate(items):
            source = f"{rel}[{i}]" if isinstance(content, list) else str(rel)
            if not isinstance(obj, dict):
                report.errors.append(f"{source}: expected an object, got {_json_type(obj)}")
                continue
            entities.append(Entity(data_type, obj, source))
    return entities


# --------------------------------------------------------------------------- cross-references


class CrossRefChecker:
    def __init__(self, entities: list[Entity], schemas: SchemaSet, report: Report):
        self.schemas = schemas
        self.report = report
        # Index every entity with a usable id, even schema-invalid ones, so one bad file
        # does not cascade into "unknown id" errors everywhere that references it.
        self.index: dict[str, dict[str, Entity]] = {
            t: {} for t in [*TYPE_DIRS.values(), *ROOT_FILES.values(), *EVOLUTION_FILES.values(), *AI_TYPE_DIRS.values()]
        }
        for ent in entities:
            if not isinstance(ent.id, str):
                continue
            table = self.index[ent.data_type]
            if ent.id in table:
                self.error(ent, f"duplicate {ent.data_type} id {ent.id!r} (also in {table[ent.id].source})")
            else:
                table[ent.id] = ent
        self.entities = entities
        # Loot table matcher -> the table that claimed it (one table per unit, tag, camp...).
        self.loot_for: dict[str, Entity] = {}

    def error(self, ent: Entity, msg: str) -> None:
        self.report.errors.append(f"{ent.source}: {msg}")

    def ref(self, ent: Entity, field_name: str, target_type: str, target_id) -> Entity | None:
        target = self.index[target_type].get(target_id)
        if target is None:
            self.error(ent, f"{field_name}: unknown {target_type} id {target_id!r}")
        return target

    def refs(self, ent: Entity, field_name: str, target_type: str) -> None:
        for target_id in ent.obj.get(field_name, []):
            self.ref(ent, field_name, target_type, target_id)

    def described(self, ent: Entity) -> None:
        """Every player-facing entity explains itself: the HUD tooltips and the
        in-game glossary read these fields, so a missing one is a blank tooltip."""
        for name in ("description", "tooltip"):
            value = ent.obj.get(name)
            if not isinstance(value, str) or not value.strip():
                self.error(ent, f"{ent.data_type} {ent.id!r} needs a non-empty {name!r} (shown to players)")
        self.player_text(ent, ent.obj, "")
        if ent.data_type == "hero":
            for i, form in enumerate(ent.obj.get("forms", [])):
                self.player_text(ent, form, f"forms[{i}].", required=True, parent=ent.obj)
            for i, unlock in enumerate(ent.obj.get("unlocks", [])):
                self.player_text(ent, unlock, f"unlocks[{i}].", parent=ent.obj)
        if ent.data_type == "ability":
            for i, eff in enumerate(ent.obj["effects"]):
                if eff.get("type") in STATUS_EFFECT_TYPES:
                    self.player_text(ent, eff, f"effects[{i}].", required=True, parent=ent.obj)

    def player_text(self, ent: Entity, obj: dict, where: str, required: bool = False, parent: dict | None = None) -> None:
        """description/tooltip of obj: present when required, plain ASCII English, no hardcoded numbers,
        every placeholder resolves, and the filled text fits the HUD (docs/TEXT_STYLE.md)."""
        for name, limit in TEXT_LIMITS.items():
            value = obj.get(name)
            if value is None and not required:
                continue
            if not isinstance(value, str) or not value.strip():
                if where:  # top-level absence is reported by described()
                    self.error(ent, f"{where}{name}: needs non-empty player text (shown in the buff bar or hero card)")
                continue
            for problem in text_problems(value, obj, parent, limit):
                self.error(ent, f"{where}{name}: {problem}")

    def faction(self, ent: Entity, allow_neutral: bool = True) -> None:
        fid = ent.obj["faction"]
        if fid == NEUTRAL_FACTION and allow_neutral:
            return
        self.ref(ent, "faction", "faction", fid)

    def run(self) -> None:
        for ent in self.entities:
            # Schema-invalid objects may have wrong field types; their errors are already reported.
            if ent.valid:
                getattr(self, f"check_{ent.data_type}")(ent)
                if ent.data_type in DESCRIBED_TYPES:
                    self.described(ent)
        self.check_evolution_trees()
        rules = self.index["rules"]
        if len(rules) > 1:
            for ent in list(rules.values())[1:]:
                self.error(ent, "only one rules file is allowed")
        tables = self.index["damage_table"]
        if len(tables) > 1:
            for ent in list(tables.values())[1:]:
                self.error(ent, "only one damage table is allowed (the sim reads a single table)")

    def attack(self, ent: Entity, attack: dict | None, where: str) -> None:
        """Rules between attack fields that a schema subset without if/then cannot express."""
        if not isinstance(attack, dict):
            return
        kind = attack.get("kind") or ("ranged" if attack["range"] > LEGACY_MELEE_MAX_RANGE else "melee")
        if kind == "melee":
            for name in RANGED_ONLY_ATTACK_FIELDS:
                if name in attack:
                    self.error(ent, f"{where}.{name}: only allowed on ranged attacks")
        elif "projectile_speed" not in attack:
            self.error(ent, f"{where}.projectile_speed: required for ranged attacks")
        if attack.get("windup", 0) > attack["cooldown"]:
            self.error(ent, f"{where}.windup: must not exceed cooldown ({attack['cooldown']})")
        traj = attack.get("trajectory")
        if traj is not None and "homing" in attack and (traj == "homing") != attack["homing"]:
            self.error(ent, f"{where}.trajectory: {traj!r} contradicts homing: {attack['homing']}")
        if "arc_height" in attack and traj != "ballistic":
            self.error(ent, f"{where}.arc_height: only for trajectory 'ballistic'")
        if traj == "ballistic" and attack.get("can_target_air"):
            self.error(ent, f"{where}: a ballistic shell lands on the ground and cannot hit air")
        if "splash_falloff" in attack and "splash_radius" not in attack:
            self.error(ent, f"{where}.splash_falloff: needs splash_radius")
        if "min_range" in attack and attack["min_range"] >= attack["range"]:
            self.error(ent, f"{where}.min_range: must be less than range ({attack['range']})")
        if "targets" in attack and ("can_target_air" in attack or "can_target_ground" in attack):
            self.error(ent, f"{where}.targets: deprecated, do not combine with can_target_air/can_target_ground")
        if attack["dmg"] > 0 and attack.get("can_target_air") is False and attack.get("can_target_ground") is False:
            self.error(ent, f"{where}: can target neither air nor ground")

    def check_unit(self, ent: Entity) -> None:
        self.faction(ent)
        self.refs(ent, "abilities", "ability")
        self.attack(ent, ent.obj.get("attack"), "attack")
        self.circadian(ent, ent.obj.get("circadian"), ent.obj.get("tags", []))
        movement = ent.obj.get("movement", "ground")
        tags = ent.obj.get("tags", [])
        # Hover units fly low on the ground layer: the height is only drawn.
        if "flight_height" in ent.obj and movement != "air" and "hover" not in tags:
            self.error(ent, "flight_height: only allowed with movement 'air' or the 'hover' tag")
        if "hover" in tags and movement == "air":
            self.error(ent, "tags: 'hover' is a ground-layer low flyer, not movement 'air'")
        attack = ent.obj.get("attack")
        if movement != "air" and isinstance(attack, dict) and attack.get("can_target_air"):
            kind = attack.get("kind") or ("ranged" if attack["range"] > LEGACY_MELEE_MAX_RANGE else "melee")
            if kind == "melee":
                self.error(ent, "attack.can_target_air: ground melee cannot reach flyers")
        if movement == "air" and ent.obj["collision"].get("blocks_pathing"):
            self.error(ent, "collision.blocks_pathing: flying units block nothing")
        self.collision(ent, movement)
        neutral = ent.obj["faction"] == NEUTRAL_FACTION
        creep = ent.obj.get("creep")
        if creep is not None:
            if not neutral:
                self.error(ent, f"creep: only neutral units (faction {NEUTRAL_FACTION!r}) carry a creep block")
            lo, hi = CREEP_SIZE_RADIUS[creep["size"]]
            radius = ent.obj.get("collision", {}).get("radius", 0.5)
            if not lo <= radius <= hi:
                self.error(ent, f"radius: {radius} does not fit creep size {creep['size']!r} ({lo}..{hi})")
            if "death_ability" in creep:
                self.ref(ent, "creep.death_ability", "ability", creep["death_ability"])

    def check_raid_rules(self, ent: Entity) -> None:
        if len(self.index["raid_rules"]) > 1:
            self.error(ent, "only one raid rules file is allowed")
        o = ent.obj
        if o["interval_min"] > o["interval_max"]:
            self.error(ent, "interval_min: must not exceed interval_max")
        ids = set()
        for w in o["waves"]:
            if w["id"] in ids:
                self.error(ent, f"waves: duplicate id {w['id']!r}")
            ids.add(w["id"])
            for src in w["sources"]:
                b = self.ref(ent, f"waves.{w['id']}.sources", "building", src)
                if b and "raid_nest" not in b.obj.get("tags", []):
                    self.error(ent, f"waves.{w['id']}.sources: {src!r} is not tagged raid_nest")
            if not w["sources"] and w.get("spawn", "nest") == "nest":
                self.error(ent, f"waves.{w['id']}: a nest wave needs sources (or spawn edge / target)")
            for u in w["units"]:
                unit = self.ref(ent, f"waves.{w['id']}.units", "unit", u["unit"])
                if unit and unit.obj.get("faction") != NEUTRAL_FACTION:
                    self.error(ent, f"waves.{w['id']}.units: {u['unit']!r} is not neutral")

    def check_camp_preset(self, ent: Entity) -> None:
        for uid in ent.obj["units"]:
            unit = self.ref(ent, "units", "unit", uid)
            if unit and unit.obj.get("faction") != NEUTRAL_FACTION:
                self.error(ent, f"units: {uid!r} is not a neutral unit")
        for bid in ent.obj.get("structures", []):
            b = self.ref(ent, "structures", "building", bid)
            if b and "destructible" not in b.obj:
                self.error(ent, f"structures: {bid!r} has no destructible block")
        guard, leash = ent.obj.get("guard_radius"), ent.obj.get("leash_radius")
        if guard is not None and leash is not None and leash < guard:
            self.error(ent, "leash_radius: must be at least guard_radius")

    def collision(self, ent: Entity, movement: str) -> None:
        # The sim resolves overlaps per layer, so the layer must match how
        # the unit moves: flyers collide in the air, walkers on the ground.
        layer = ent.obj["collision"].get("layer", movement)
        if (layer == "air") != (movement == "air"):
            self.error(ent, f"collision.layer: {layer!r} does not match movement {movement!r}")

    def check_building(self, ent: Entity) -> None:
        self.faction(ent)
        self.refs(ent, "researches", "upgrade")
        for uid in ent.obj.get("researches", []):
            up = self.index["upgrade"].get(uid)
            if up and up.obj.get("researched_at") != ent.id:
                self.error(ent, f"researches: upgrade {uid!r} is researched at {up.obj.get('researched_at')!r}")
        if "aura" in ent.obj:
            aura = self.ref(ent, "aura", "ability", ent.obj["aura"])
            if aura and aura.obj.get("kind") != "aura":
                self.error(ent, f"aura: ability {aura.id!r} has kind {aura.obj.get('kind')!r}, expected 'aura'")
        dest = ent.obj.get("destructible")
        if dest is not None:
            if ent.obj["faction"] != NEUTRAL_FACTION:
                self.error(ent, "destructible: only neutral buildings can be destructible")
            if "invulnerable" in ent.obj.get("tags", []):
                self.error(ent, "destructible: cannot also be invulnerable")
            if "spawner" in dest:
                self.ref(ent, "destructible.spawner.unit", "unit", dest["spawner"]["unit"])
        merc = ent.obj.get("mercenary")
        if merc is not None:
            if ent.obj["faction"] != NEUTRAL_FACTION:
                self.error(ent, "mercenary: only neutral buildings can be mercenary camps")
            seen = set()
            for offer in merc["offers"]:
                self.ref(ent, "mercenary.offers.unit", "unit", offer["unit"])
                if offer["unit"] in seen:
                    self.error(ent, f"mercenary.offers: {offer['unit']!r} listed twice")
                seen.add(offer["unit"])
        self.attack(ent, ent.obj.get("attack"), "attack")
        build = ent.obj.get("build")
        if build is not None:
            if "build_time" in ent.obj:
                self.error(ent, "build_time: legacy field, do not combine with build.time")
            if build.get("workers_max", build["workers_required"]) < build["workers_required"]:
                self.error(ent, f"build.workers_max: must be at least workers_required ({build['workers_required']})")
        for pid in ent.obj["produces"]:
            # Altars train heroes; ids are unique per type, so check both tables.
            if pid not in self.index["unit"] and pid not in self.index["hero"]:
                self.error(ent, f"produces: unknown unit or hero id {pid!r}")
            hero = self.index["hero"].get(pid)
            if "tavern" in ent.obj and (hero is None or not hero.obj.get("mercenary")):
                self.error(ent, f"produces: a tavern only offers mercenary heroes, not {pid!r}")
        if "tavern" in ent.obj and ent.obj["faction"] != NEUTRAL_FACTION:
            self.error(ent, f"tavern: taverns are neutral (faction {NEUTRAL_FACTION!r})")
        self.refs(ent, "requires", "building")
        for mid in ent.obj["mutates"]:
            mutation = self.ref(ent, "mutates", "mutation", mid)
            if mutation and mutation.obj.get("building") != ent.id:
                self.error(
                    ent,
                    f"mutates: mutation {mid!r} happens in building "
                    f"{mutation.obj.get('building')!r}, not {ent.id!r}",
                )

    def check_mutation(self, ent: Entity) -> None:
        import mutation_inputs

        obj = ent.obj
        mutation_inputs.check(self, ent)
        bld = self.ref(ent, "building", "building", obj["building"])
        self.refs(ent, "requires", "building")
        if "from_unit" not in obj or "to_unit" not in obj:
            return
        src = self.ref(ent, "from_unit", "unit", obj["from_unit"])
        dst = self.ref(ent, "to_unit", "unit", obj["to_unit"])
        if obj["from_unit"] == obj["to_unit"]:
            self.error(ent, "from_unit and to_unit are the same unit")
        if src and bld and dst:
            factions = {e.obj.get("faction") for e in (src, bld, dst)}
            if len(factions) > 1:
                self.error(
                    ent,
                    "from_unit, building and to_unit belong to different factions "
                    f"({src.obj.get('faction')!r}, {bld.obj.get('faction')!r}, {dst.obj.get('faction')!r})",
                )

    def check_hero(self, ent: Entity) -> None:
        fid = ent.obj["faction"]
        hire = ent.obj.get("hire")
        # A hero for a faction still on another branch (pending_faction from the roster,
        # depends_on from the extra pool): its faction and building refs resolve after that
        # merge, so skip them now rather than block the design (docs/HEROES.md).
        pending = (ent.obj.get("pending_faction") or fid in ent.obj.get("depends_on", [])) \
            and fid not in self.index["faction"]
        if ent.obj.get("mercenary"):
            if fid != NEUTRAL_FACTION:
                self.error(ent, f"mercenary: a tavern hero belongs to faction {NEUTRAL_FACTION!r}")
        elif fid == NEUTRAL_FACTION:
            if hire is None:
                self.error(ent, "a neutral hero needs a 'hire' block (tavern or boss_camp)")
        elif not pending:
            self.faction(ent, allow_neutral=False)
        if hire is not None:
            if fid != NEUTRAL_FACTION:
                self.error(ent, "hire: only neutral heroes are hired at a tavern or won from a camp")
            if hire["source"] == "boss_camp" and "boss_level" not in hire:
                self.error(ent, "hire: a boss_camp hero needs 'boss_level'")
            if hire.get("boss_level", 1) > ent.obj.get("max_level", 10):
                self.error(ent, f"hire.boss_level {hire['boss_level']} is above max_level")
        if not pending:
            self.refs(ent, "requires", "building")
        self.collision(ent, ent.obj["collision"].get("layer", "ground"))
        affinity = ent.obj.get("affinity")
        if affinity is not None:
            passive = f"affinity_{affinity['element']}"
            granted = [u.get("ability") for u in ent.obj.get("unlocks", []) if u["level"] == 1]
            if passive not in granted:
                self.error(ent, f"affinity: element {affinity['element']!r} needs a level 1 unlock of {passive!r}")
        self.refs(ent, "abilities", "ability")
        self.attack(ent, ent.obj["base_stats"].get("attack"), "base_stats.attack")
        self.circadian(ent, ent.obj.get("circadian"), ent.obj.get("tags", []))
        aura = self.ref(ent, "aura", "ability", ent.obj["aura"])
        if aura and aura.obj.get("kind") != "aura":
            self.error(ent, f"aura: ability {aura.id!r} has kind {aura.obj.get('kind')!r}, expected 'aura'")
        xp = ent.obj.get("xp", {})
        table = xp.get("table")
        max_level = ent.obj.get("max_level", 10)
        if table is not None:
            if len(table) < max_level - 1:
                self.error(ent, f"xp.table: needs {max_level - 1} entries for max_level {max_level}, has {len(table)}")
            if any(b <= a for a, b in zip(table, table[1:])):
                self.error(ent, "xp.table: totals must strictly increase")
        seen_levels = set()
        for i, form in enumerate(ent.obj.get("forms", [])):
            if form["level"] > max_level:
                self.error(ent, f"forms[{i}]: level {form['level']} is above max_level {max_level}")
            if form["level"] in seen_levels:
                self.error(ent, f"forms[{i}]: two forms at level {form['level']}")
            seen_levels.add(form["level"])
            if form["id"] in self.index["unit"] or form["id"] in self.index["hero"]:
                self.error(ent, f"forms[{i}]: id {form['id']!r} clashes with a unit or hero id")
            for aid in form.get("abilities", []):
                self.ref(ent, f"forms[{i}].abilities", "ability", aid)
        needs = {"ability": ("ability",), "choice": ("options",), "aura_radius": ("radius_bonus",),
                 "mutation_speed": ("percent", "radius"), "item_slot": (), "revive": ()}
        for i, unlock in enumerate(ent.obj.get("unlocks", [])):
            where = f"unlocks[{i}]"
            if unlock["level"] > max_level:
                self.error(ent, f"{where}: level {unlock['level']} is above max_level {max_level}")
            for key in needs[unlock["kind"]]:
                if key not in unlock:
                    self.error(ent, f"{where}: kind {unlock['kind']!r} needs {key!r}")
            if unlock["kind"] == "choice" and len(unlock.get("options", [])) < 2:
                self.error(ent, f"{where}: a choice needs at least two options")
            if "ability" in unlock:
                self.ref(ent, f"{where}.ability", "ability", unlock["ability"])
            for aid in unlock.get("options", []):
                self.ref(ent, f"{where}.options", "ability", aid)
        # The bar and the learn rules assume 3 regular abilities and the ultimate last.
        for i, aid in enumerate(ent.obj["abilities"]):
            ab = self.index["ability"].get(aid)
            if ab is None:
                continue
            is_ult = bool(ab.obj.get("ultimate", False))
            # Hero ranks: regular abilities 1/3/5/7, the ultimate 6/8/10 (docs/HEROES.md).
            want = 3 if is_ult else 4
            if ab.obj.get("max_level", 1) != want:
                self.error(ent, f"abilities: {aid!r} needs max_level {want} ({'ultimate' if is_ult else 'regular'} hero ability)")
            if i == len(ent.obj["abilities"]) - 1 and not is_ult:
                self.error(ent, f"abilities: the last ability {aid!r} must be the ultimate (ultimate: true)")
            elif i < len(ent.obj["abilities"]) - 1 and is_ult:
                self.error(ent, f"abilities: ultimate {aid!r} must be listed last")

    def check_ability(self, ent: Entity) -> None:
        # These fields only mean something for one kind; elsewhere they signal a data mistake.
        kind = ent.obj["kind"]
        if "target" in ent.obj and kind != "target":
            self.error(ent, f"target: only allowed for kind 'target', not {kind!r}")
        if "trigger" in ent.obj and kind != "passive":
            self.error(ent, f"trigger: only allowed for kind 'passive', not {kind!r}")
        if kind == "passive" and ent.obj.get("trigger", "on_attack") not in PASSIVE_TRIGGERS:
            self.error(ent, f"trigger: {ent.obj['trigger']!r} is not one of {sorted(PASSIVE_TRIGGERS)}")
        if ent.obj.get("hotkey", "") in ORDER_HOTKEYS:
            self.error(ent, f"hotkey: {ent.obj['hotkey']!r} is an order key ({''.join(sorted(ORDER_HOTKEYS))})")
        if ent.obj.get("autocast") and ent.obj.get("cast_time", 0) > 0:
            self.error(ent, "autocast: autocast abilities must have no cast_time")
        for i, eff in enumerate(ent.obj["effects"]):
            etype = eff["type"]
            if etype not in EFFECT_TYPES:
                self.error(ent, f"effects[{i}]: unknown effect type {etype!r}")
            if etype == "stat_mod" and eff.get("stat") not in STAT_MOD_STATS:
                self.error(ent, f"effects[{i}]: stat_mod stat {eff.get('stat')!r} is not supported")
            if "below_hp_pct" in eff and (kind != "aura" or eff.get("affects") != "self"):
                self.error(ent, f"effects[{i}]: below_hp_pct only works on self effects of an aura")
            if etype in ("summon", "spawn_eggs"):
                self.ref(ent, f"effects[{i}].unit", "unit", eff.get("unit"))

    def circadian(self, ent: Entity, block: dict | None, tags: list) -> None:
        """A diurnal unit must not be stronger at night, and the reverse; one bias per unit."""
        if all(t in tags for t in CIRCADIAN_TAGS):
            self.error(ent, "tags: a unit cannot be both diurnal and nocturnal")
            return
        if not isinstance(block, dict):
            return
        day, night = block.get("day", {}), block.get("night", {})
        for stat in ("damage_pct", "armor_pct", "speed_pct", "regen_pct", "vision"):
            d, n = day.get(stat, 0), night.get(stat, 0)
            if stat == "vision" and (stat not in day or stat not in night):
                continue
            if "diurnal" in tags and n > d:
                self.error(ent, f"circadian: diurnal unit has a higher night {stat} ({n} > {d})")
            if "nocturnal" in tags and d > n:
                self.error(ent, f"circadian: nocturnal unit has a higher day {stat} ({d} > {n})")

    def check_rules(self, ent: Entity) -> None:
        for err in day_night_errors(ent.obj.get("day_night"), "day_night"):
            self.error(ent, err)

    def check_pickup(self, ent: Entity) -> None:
        obj = ent.obj
        kind = obj["kind"]
        if kind == "poison":
            for key in ("hits", "duration"):
                if key not in obj:
                    self.error(ent, f"kind poison: needs {key!r} (attacks charged, seconds the charge lasts)")
        else:
            for key in POISON_ONLY_FIELDS:
                if key in obj:
                    self.error(ent, f"{key}: only for kind 'poison'")
        if kind in ("resin", "spore") and obj.get("duration", 0) <= 0:
            self.error(ent, f"kind {kind}: a buff needs a duration")
        if "food" in obj and kind != "meat":
            self.error(ent, "food: only meat feeds the colony")
        if kind in ("xp", "nectar", "crystal") and ("duration" in obj or "stacks" in obj):
            self.error(ent, f"kind {kind}: instant, no duration or stacks")
        if "max_stacks" in obj and not obj.get("stacks"):
            self.error(ent, "max_stacks: only with stacks")
        if kind in ("xp", "crystal", "poison") and not float(obj["amount"]).is_integer():
            self.error(ent, f"amount: kind {kind} needs a whole number")
        if obj.get("max_hits", obj.get("hits", 0)) < obj.get("hits", 0):
            self.error(ent, "max_hits: must be at least hits")
        if ent.id in self.index["ability"]:
            self.error(ent, f"pickup id {ent.id!r} clashes with an ability id (the sim runs pickups as hidden abilities)")
        for name in re.findall(r"{([^{}]*)}", obj["tooltip"] + " " + obj["description"]):
            if name not in PICKUP_PLACEHOLDERS or (name != "amount" and name not in obj):
                self.error(ent, f"tooltip: placeholder {{{name}}} is not a field of this pickup")

    def check_loot_table(self, ent: Entity) -> None:
        obj = ent.obj
        for i, d in enumerate(obj.get("drops", [])):
            self.ref(ent, f"drops[{i}].pickup", "pickup", d["pickup"])
        for i, d in enumerate(obj.get("pool", {}).get("pickups", [])):
            self.ref(ent, f"pool.pickups[{i}].pickup", "pickup", d["pickup"])
        for matcher in obj["for"]:
            if ":" not in matcher and matcher not in self.index["unit"] and matcher not in self.index["hero"]:
                self.error(ent, f"for: unknown unit id {matcher!r} (use tag:, tier:, camp: or cache: for groups)")
            owner = self.loot_for.setdefault(matcher, ent)
            if owner is not ent:
                self.error(ent, f"for: {matcher!r} is already covered by loot table {owner.id!r}")

    def check_glossary(self, ent: Entity) -> None:
        for name, limit in GLOSSARY_LIMITS.items():
            value = ent.obj[name]
            for problem in plain_text_problems(value):
                self.error(ent, f"glossary {ent.id!r} {name}: {problem}")
            if len(value) > limit:
                self.error(ent, f"glossary {ent.id!r} {name}: {len(value)} characters, at most {limit}")
            if text_format.PLACEHOLDER.search(value):
                self.error(ent, f"glossary {ent.id!r} {name}: placeholders need a data object; glossary text has none")
        for other in ent.obj.get("see_also", []):
            self.ref(ent, "see_also", "glossary", other)

    def check_upgrade(self, ent: Entity) -> None:
        self.faction(ent, allow_neutral=False)
        bld = self.ref(ent, "researched_at", "building", ent.obj["researched_at"])
        if bld and ent.id not in bld.obj.get("researches", []):
            self.error(ent, f"researched_at: {bld.id!r} does not list this upgrade in researches")
        for i, level in enumerate(ent.obj["levels"]):
            for bid in level.get("requires", []):
                self.ref(ent, f"levels[{i}].requires", "building", bid)
            if not level.get("effects") and "unlocks" not in level:
                self.error(ent, f"levels[{i}]: needs effects, unlocks, or both")

    def check_damage_table(self, ent: Entity) -> None:
        pass  # Completeness (every damage type x armor type) is enforced by the schema.

    def check_healing_rules(self, ent: Entity) -> None:
        if len(self.index["healing_rules"]) > 1:
            self.error(ent, "only one healing rules file is allowed")

    def check_faction(self, ent: Entity) -> None:
        if ent.id == NEUTRAL_FACTION:
            self.error(ent, f"faction id {NEUTRAL_FACTION!r} is reserved for creeps")
        if "worker" in ent.obj:
            self.ref(ent, "worker", "unit", ent.obj["worker"])
        start = ent.obj.get("start", {})
        for bid in start.get("buildings", []):
            self.ref(ent, "start.buildings", "building", bid)
        for entry in start.get("units", []):
            self.ref(ent, "start.units", "unit", entry["id"])
        self.refs(ent, "heroes", "hero")

    def check_mode(self, ent: Entity) -> None:
        """Rules a schema subset cannot express: per-kind win condition fields and
        references to factions, species and units (docs/MODES.md)."""
        rules = ent.obj["rules"]
        factions = rules.get("factions", {})
        for fid in factions.get("allowed", []):
            self.ref(ent, "rules.factions.allowed", "faction", fid)
        for sid in factions.get("species", []):
            sp = self.ref(ent, "rules.factions.species", "species", sid)
            allowed = factions.get("allowed", [])
            if sp and allowed and sp.obj.get("faction") not in allowed:
                self.error(ent, f"rules.factions.species: {sid!r} belongs to a faction that is not allowed")
        for uid in rules.get("waves", {}).get("units", []):
            self.ref(ent, "rules.waves.units", "unit", uid)
        for entry in rules.get("army", {}).get("units", []):
            self.ref(ent, "rules.army.units", "unit", entry["id"])
        heroes = rules.get("heroes", {})
        if heroes.get("start_level", 1) > heroes.get("max_level", 10):
            self.error(ent, "rules.heroes.start_level: must not exceed max_level")
        maps = rules.get("maps", {})
        if maps.get("min_players", 1) > maps.get("max_players", 16):
            self.error(ent, "rules.maps.min_players: must not exceed max_players")
        economy = rules.get("economy", {})
        cap = economy.get("income_cap", 0)
        for res, amount in economy.get("start_resources", {}).items():
            if cap and amount > cap:
                self.error(ent, f"rules.economy.start_resources.{res}: above income_cap ({cap})")
        kinds = []
        for i, cond in enumerate(rules.get("win_conditions", [])):
            where = f"rules.win_conditions[{i}]"
            kind = cond["kind"]
            if kind in kinds:
                self.error(ent, f"{where}: {kind!r} listed twice")
            kinds.append(kind)
            for name in WIN_CONDITION_FIELDS:
                if name in cond and name not in WIN_CONDITION_FIELDS_BY_KIND[kind]:
                    self.error(ent, f"{where}.{name}: not used by {kind!r}")
            for name in WIN_CONDITION_REQUIRED.get(kind, ()):
                if name not in cond:
                    self.error(ent, f"{where}.{name}: required for {kind!r}")
            if kind == "hold_points" and cond.get("count", 1) > len(cond.get("points", [None])):
                self.error(ent, f"{where}.count: more than the number of points")
        if rules.get("waves", {}).get("enabled") and rules.get("ai", {}).get("enabled", True):
            self.error(ent, "rules.waves: waves are sent by the opponent slot, so set rules.ai.enabled to false")
        if not kinds and "win_conditions" in rules:
            self.error(ent, "rules.win_conditions: needs at least one condition")

    def check_species(self, ent: Entity) -> None:
        self.faction(ent, allow_neutral=False)
        for action in ("add", "remove"):
            for section, target_type in OVERLAY_SECTIONS.items():
                for target_id in ent.obj.get(action, {}).get(section, []):
                    target = self.ref(ent, f"{action}.{section}", target_type, target_id)
                    # Mutations carry no faction field; their faction is checked via their units.
                    tf = target.obj.get("faction") if target else None
                    if tf is not None and tf != ent.obj["faction"]:
                        self.error(
                            ent,
                            f"{action}.{section}: {target_id!r} belongs to faction {tf!r}, "
                            f"not {ent.obj['faction']!r}",
                        )
        for section, patches in ent.obj.get("override", {}).items():
            target_type = OVERLAY_SECTIONS[section]
            schema, base = self.schemas.for_type(target_type)
            patch_schema = _patch_schema(schema)
            for target_id, patch in patches.items():
                where = f"override.{section}.{target_id}"
                self.ref(ent, where, target_type, target_id)
                for err in validate_instance(
                    patch, patch_schema, self.schemas, base, f"$.{where}", partial=True
                ):
                    self.error(ent, err)


    # --- bot data (data/ai, docs/BOT.md) ---

    def check_ai_personality(self, ent: Entity) -> None:
        obj = ent.obj
        if obj["min_gatherers"] > obj["max_workers"]:
            self.error(ent, "min_gatherers must not exceed max_workers")
        if obj["workers_per_base"] > obj["max_workers"]:
            self.error(ent, "workers_per_base must not exceed max_workers")

    def check_ai_difficulty(self, ent: Entity) -> None:
        obj = ent.obj
        if obj["plays"] and obj["commands_per_tick"] <= 0:
            self.error(ent, "a difficulty that plays needs commands_per_tick > 0")
        if obj["reveal_map"] and obj["order"] < max(
            (e.obj.get("order", 0) for e in self.index["ai_difficulty"].values()), default=0
        ):
            self.error(ent, "reveal_map is a cheat reserved for the hardest difficulty")

    def check_ai_plan(self, ent: Entity) -> None:
        obj = ent.obj
        faction = obj["faction"]
        if not self.ref(ent, "faction", "faction", faction):
            return
        if "balanced" not in obj["personalities"]:
            self.error(ent, "personalities: needs a 'balanced' entry (the fallback for every other personality)")
        known = set(self.index["ai_personality"])
        heroes = [h for h in self.index["hero"].values() if h.obj.get("faction") == faction]
        hero_abilities = set()
        for h in heroes:
            hero_abilities.update(h.obj.get("abilities", []))
        for ab in obj.get("hero_skills", []):
            if ab not in hero_abilities:
                self.error(ent, f"hero_skills: {ab!r} is not an ability of a {faction} hero")
        for ab in obj.get("hero_choices", []):
            self.ref(ent, "hero_choices", "ability", ab)
        for pid, plan in obj["personalities"].items():
            where = f"personalities.{pid}"
            if known and pid not in known:
                self.error(ent, f"{where}: unknown personality {pid!r} (data/ai/personalities)")
            for i, step in enumerate(plan.get("build_order", [])):
                kinds = [k for k in ("build", "hero", "expand") if k in step]
                if len(kinds) != 1:
                    self.error(ent, f"{where}.build_order[{i}]: needs exactly one of build / hero / expand")
                    continue
                if "build" in step:
                    bld = self.ref(ent, f"{where}.build_order[{i}].build", "building", step["build"])
                    if bld and bld.obj.get("faction") != faction:
                        self.error(ent, f"{where}.build_order[{i}]: {step['build']!r} is not a {faction} building")
                    if bld and step.get("crew", 1) > bld.obj.get("build", {}).get("workers_max", 1):
                        self.error(ent, f"{where}.build_order[{i}].crew: more than {step['build']!r} has build slots")
                elif "count" in step or "crew" in step:
                    self.error(ent, f"{where}.build_order[{i}]: count / crew only apply to build steps")
            army = plan.get("army", {})
            if army and sum(army.values()) <= 0:
                self.error(ent, f"{where}.army: weights must not all be zero")
            for role, ids in plan.get("prefer", {}).items():
                for uid in ids:
                    unit = self.ref(ent, f"{where}.prefer.{role}", "unit", uid)
                    if unit and unit.obj.get("faction") != faction:
                        self.error(ent, f"{where}.prefer.{role}: {uid!r} is not a {faction} unit")
            for mid in plan.get("evolve", {}):
                mut = self.ref(ent, f"{where}.evolve", "mutation", mid)
                if mut:
                    src = self.index["unit"].get(mut.obj["from_unit"])
                    if src and "worker" in src.obj.get("tags", []):
                        self.error(ent, f"{where}.evolve: {mid!r} mutates a worker; evolve is for fighters")

    # --- evolution (data/evolution, docs/EVOLUTION_TREES.md) ---------------------------

    def check_trait(self, ent: Entity) -> None:
        bld = self.ref(ent, "building", "building", ent.obj["building"])
        if bld and bld.obj.get("role") not in ("mutation", "upgrade"):
            self.error(ent, f"building: {ent.obj['building']!r} is not a mutation or upgrade building")
        self.refs(ent, "abilities", "ability")

    def check_aspect(self, ent: Entity) -> None:
        self.refs(ent, "buildings", "building")
        self.refs(ent, "abilities", "ability")

    def check_combo(self, ent: Entity) -> None:
        self.refs(ent, "aspects", "aspect")
        self.refs(ent, "abilities", "ability")
        pair = sorted(ent.obj["aspects"])
        for other in self.index["combo"].values():
            if other is not ent and other.valid and sorted(other.obj["aspects"]) == pair and other.id < ent.id:
                self.error(ent, f"aspects: {pair} already make combo {other.id!r}")
        for key in ("takes", "deals"):
            for aid in ent.obj.get(key, {}):
                self.ref(ent, key, "aspect", aid)

    def check_set_bonus(self, ent: Entity) -> None:
        self.ref(ent, "faction", "faction", ent.obj["faction"])
        self.refs(ent, "species", "species")
        self.refs(ent, "abilities", "ability")

    def check_super_form(self, ent: Entity) -> None:
        obj = ent.obj
        self.ref(ent, "faction", "faction", obj["faction"])
        self.refs(ent, "species", "species")
        self.ref(ent, "building", "building", obj["building"])
        for aid in obj.get("requires", {}).get("aspects", []):
            self.ref(ent, "requires.aspects", "aspect", aid)
        for i, unit_id in enumerate([obj["unit"]] + [v["unit"] for v in obj.get("variants", [])]):
            unit = self.ref(ent, "unit" if i == 0 else f"variants[{i - 1}].unit", "unit", unit_id)
            if unit and "super" not in unit.obj.get("tags", []):
                self.error(ent, f"unit {unit_id!r} needs the 'super' tag")
            if unit and unit.obj.get("faction") != obj["faction"]:
                self.error(ent, f"unit {unit_id!r} is not of faction {obj['faction']!r}")
        for i, v in enumerate(obj.get("variants", [])):
            if "aspect" in v:
                self.ref(ent, f"variants[{i}].aspect", "aspect", v["aspect"])
            for bid in v.get("last_building", []):
                self.ref(ent, f"variants[{i}].last_building", "building", bid)

    def check_element_matrix(self, ent: Entity) -> None:
        deals = ent.obj["deals"]
        elements = sorted(deals)
        for att in elements:
            self.ref(ent, "deals", "aspect", att)
            if sorted(deals[att]) != elements:
                self.error(ent, f"deals.{att}: needs one entry per element {elements} (a square table)")
        for i, hook in enumerate(ent.obj.get("hooks", [])):
            for key in ("attacker", "target"):
                if hook[key] not in deals:
                    self.error(ent, f"hooks[{i}].{key}: {hook[key]!r} is not an element of the matrix")
            for key in ("cleanse", "lock"):
                for aid in hook.get(key, []):
                    self.ref(ent, f"hooks[{i}].{key}", "aspect", aid)
            if "apply_ability" in hook:
                self.ref(ent, f"hooks[{i}].apply_ability", "ability", hook["apply_ability"])
        if len(self.index["element_matrix"]) > 1:
            self.error(ent, "only one element matrix is allowed")

    def check_evolution_trees(self) -> None:
        """Tree rules per faction and species (tools/evolution_tree.py): no cycles, every
        unit reachable from a worker, no orphans, depth limit, every mutation building
        grants a trait, the super form reachable."""
        import evolution_tree

        data = evolution_tree.Data.from_index(self.index)
        problems: list[str] = []
        for tree in evolution_tree.faction_trees(data):
            for p in tree.problems():
                if p not in problems:
                    problems.append(p)
        for p in problems:
            self.report.errors.append(f"evolution tree: {p}")


def plain_text_problems(text: str) -> list[str]:
    """Player text is plain English: printable ASCII only (no Cyrillic, smart quotes or em dashes)."""
    for ch in text:
        if "\u0400" <= ch <= "\u04ff":
            return [f"Cyrillic character {ch!r}; player text is English"]
        if not (" " <= ch <= "~"):
            return [f"non-ASCII character {ch!r} (U+{ord(ch):04X}); use plain ASCII"]
    return []


def text_problems(text: str, obj: dict, parent: dict | None, limit: int) -> list[str]:
    """What is wrong with one description/tooltip of a data object (empty list = fine)."""
    problems = plain_text_problems(text)
    if re.search(r"\d", text_format.PLACEHOLDER.sub("", text)):
        problems.append("hardcodes a number; use a placeholder such as {damage} so the text follows the data")
    try:
        filled = text_format.render(text, obj, parent=parent)
    except text_format.Unresolved as exc:
        problems.append(f"placeholder {exc.args[0]}")
        return problems
    if "{" in filled or "}" in filled:
        problems.append("stray brace; placeholders look like {name} or {name|pct}")
    if len(filled) > limit:
        problems.append(f"{len(filled)} characters once filled, at most {limit}: {filled!r}")
    return problems


def _patch_schema(schema: dict) -> dict:
    """Entity schema for an override patch: identity fields locked (required is skipped by partial=True)."""
    partial = copy.deepcopy(schema)
    for locked in ("id", "faction"):
        partial.get("properties", {}).pop(locked, None)
    return partial


# --------------------------------------------------------------------------- entry points


def validate_data(data_dir: Path, schema_dir: Path) -> Report:
    """Validate a data tree. Raises SchemaError if the schemas themselves are broken."""
    report = Report()
    schemas = SchemaSet(schema_dir)
    entities = load_entities(data_dir, report)
    for ent in entities:
        schema, base = schemas.for_type(ent.data_type)
        errs = validate_instance(ent.obj, schema, schemas, base)
        if errs:
            ent.valid = False
            report.errors += [f"{ent.source}: {e}" for e in errs]
    report.entities = len(entities)
    CrossRefChecker(entities, schemas, report).run()
    return report


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--data", type=Path, default=REPO_ROOT / "data", help="data root (default: data/)")
    parser.add_argument("--schema", type=Path, default=REPO_ROOT / "schema", help="schema dir (default: schema/)")
    parser.add_argument("--mod", type=Path, help="validate this mod folder merged over base (and its requirements)")
    args = parser.parse_args(argv)
    if args.mod is not None:
        return _main_mod(args.mod, args.schema)

    for label, path in (("data", args.data), ("schema", args.schema)):
        if not path.is_dir():
            print(f"error: {label} directory not found: {path}", file=sys.stderr)
            return 2
    try:
        report = validate_data(args.data, args.schema)
    except SchemaError as exc:
        print(f"schema error: {exc}", file=sys.stderr)
        return 2

    for note in report.notes:
        print(f"note: {note}")
    for err in report.errors:
        print(f"error: {err}")
    status = "OK" if report.ok else f"FAILED with {len(report.errors)} error(s)"
    print(f"{status}: {report.entities} entities in {report.files} file(s)")
    return 0 if report.ok else 1


def _main_mod(mod_dir: Path, schema_dir: Path) -> int:
    import modkit  # noqa: PLC0415 (modkit imports this module)

    if not (mod_dir / modkit.MANIFEST).is_file() or not schema_dir.is_dir():
        print(f"error: no {modkit.MANIFEST} in {mod_dir} (or schema dir missing)", file=sys.stderr)
        return 2
    try:
        report, order, mod_hash = modkit.validate_mod(mod_dir.resolve(), schema_dir)
    except SchemaError as exc:
        print(f"schema error: {exc}", file=sys.stderr)
        return 2
    for note in report.notes:
        print(f"note: {note}")
    for err in report.errors:
        print(f"error: {err}")
    status = "OK" if report.ok else f"FAILED with {len(report.errors)} error(s)"
    print(f"{status}: load order {' > '.join(order)}; {report.entities} merged entities; mod set hash {mod_hash}")
    return 0 if report.ok else 1


if __name__ == "__main__":
    sys.exit(main())
