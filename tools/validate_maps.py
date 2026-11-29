#!/usr/bin/env python3
"""Validate Bug Wars maps (maps/*.json) against schema/map.schema.json and the game data.

Usage:
    python3 tools/validate_maps.py [--maps DIR] [--data DIR] [--schema DIR]

Exit codes: 0 = all valid, 1 = validation errors, 2 = usage / setup error.

Reuses validate.py's schema subset and data loading, so maps and data are checked by the same
rules. On top of the schema it checks what JSON Schema cannot express: grid sizes, terrain
indices, map-unique object ids, tunnel pairing, creep camps and references into data/.
sim/map_data.gd enforces the same structural rules at load time.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import validate  # noqa: E402
from map_reach import reach_errors  # noqa: E402
from map_frames_check import frame_errors  # noqa: E402
from map_sites import site_errors  # noqa: E402

REPO_ROOT = validate.REPO_ROOT
B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
OBJECT_LISTS = ("resources", "buildings", "units", "creep_camps", "doodads", "regions", "expansion_sites", "objective_sites")
BASE_RESOURCES = {"food", "minerals"}
NEUTRAL = -1
# One client file per theme (client/scripts/map_theme/theme_<id>.gd); absent = meadow.
THEME_DIR = REPO_ROOT / "client" / "scripts" / "map_theme"


class DataIndex:
    """Ids from data/ that maps may reference."""

    def __init__(self, data_dir: Path):
        report = validate.Report()
        entities = validate.load_entities(data_dir, report)
        self.load_errors = report.errors
        self.ids: dict[str, dict[str, dict]] = {}
        for ent in entities:
            if isinstance(ent.id, str):
                self.ids.setdefault(ent.data_type, {})[ent.id] = ent.obj
        self.resources = set(BASE_RESOURCES)
        for faction in self.ids.get("faction", {}).values():
            self.resources.update(faction.get("resources", []))

    def has(self, data_type: str, entity_id) -> bool:
        return entity_id in self.ids.get(data_type, {})


def check_map(doc, schemas: validate.SchemaSet, data: DataIndex | None) -> list[str]:
    schema, base = schemas.for_type("map")
    errors = validate.validate_instance(doc, schema, schemas, base)
    if errors or not isinstance(doc, dict):
        # Structural checks assume a schema-valid shape.
        return errors
    # A map's day_night overrides data/rules field by field, so check it on top of those rules.
    rules = next(iter(data.ids.get("rules", {}).values()), {}) if data else {}
    clock = validate.day_night_errors(doc.get("day_night"), "day_night", rules.get("day_night"))
    return _check_grid(doc) + _check_objects(doc) + _check_starts(doc) + _check_theme(doc) + clock + site_errors(doc) + frame_errors(doc) \
        + (_check_refs(doc, data) if data else [])


def _check_starts(doc: dict) -> list[str]:
    """The lobby offers one slot per start location, so the count must match players."""
    n = len(doc.get("start_locations", []))
    if n != doc["players"]:
        return [f"$.start_locations: has {n} starts, but players is {doc['players']}"]
    return []


def _check_theme(doc: dict) -> list[str]:
    theme = doc.get("theme", "meadow")
    if not (THEME_DIR / f"theme_{theme}.gd").is_file():
        return [f"$.theme: no client theme {theme!r} (add client/scripts/map_theme/theme_{theme}.gd)"]
    return reach_errors(doc) if not _check_grid(doc) else []


def _check_grid(doc: dict) -> list[str]:
    errors = []
    w, h, n_types = doc["width"], doc["height"], len(doc["terrain_types"])
    if len(doc["terrain"]) != h:
        errors.append(f"$.terrain: has {len(doc['terrain'])} rows, expected height {h}")
    for y, row in enumerate(doc["terrain"]):
        if len(row) != w:
            errors.append(f"$.terrain[{y}]: has {len(row)} cells, expected width {w}")
        bad = sorted({c for c in row if B36.index(c) >= n_types})
        if bad:
            errors.append(f"$.terrain[{y}]: terrain index {bad} has no entry in terrain_types")
    if len(doc["heights"]) != h + 1:
        errors.append(f"$.heights: has {len(doc['heights'])} rows, expected height + 1 = {h + 1}")
    for y, row in enumerate(doc["heights"]):
        if len(row) != w + 1:
            errors.append(f"$.heights[{y}]: has {len(row)} values, expected width + 1 = {w + 1}")
    type_ids = [t["id"] for t in doc["terrain_types"]]
    for dup in sorted({t for t in type_ids if type_ids.count(t) > 1}):
        errors.append(f"$.terrain_types: duplicate id {dup!r}")
    return errors


def _check_objects(doc: dict) -> list[str]:
    errors = []
    size_x = doc["width"] * doc.get("cell_size", 2.0)
    size_y = doc["height"] * doc.get("cell_size", 2.0)
    players = doc["players"]
    seen: dict[int, str] = {}
    for list_name in OBJECT_LISTS:
        for i, obj in enumerate(doc.get(list_name, [])):
            where = f"$.{list_name}[{i}]"
            if obj["id"] in seen:
                errors.append(f"{where}: duplicate object id {obj['id']} (also in {seen[obj['id']]})")
            seen[obj["id"]] = list_name
            if not (0 <= obj["x"] <= size_x and 0 <= obj["y"] <= size_y):
                errors.append(f"{where}: position ({obj['x']}, {obj['y']}) is outside the map")
            if "owner" in obj and obj["owner"] >= players:
                errors.append(f"{where}: owner {obj['owner']} but the map has {players} player(s)")
    starts = [s["player"] for s in doc.get("start_locations", [])]
    for p in sorted(set(starts)):
        if starts.count(p) > 1:
            errors.append(f"$.start_locations: player {p} placed twice")
        if p >= players:
            errors.append(f"$.start_locations: player {p} but the map has {players} player(s)")
    for s in doc.get("start_locations", []):
        if not (0 <= s["x"] <= size_x and 0 <= s["y"] <= size_y):
            errors.append(f"$.start_locations: player {s['player']} is outside the map")

    camps = {c["id"]: c for c in doc.get("creep_camps", [])}
    for c in camps.values():
        if c.get("leash_radius", c["guard_radius"]) < c["guard_radius"]:
            errors.append(f"creep camp {c['id']}: leash_radius must be at least guard_radius")
    for i, unit in enumerate(doc.get("units", [])):
        if "camp" in unit:
            if unit["camp"] not in camps:
                errors.append(f"$.units[{i}]: camp {unit['camp']} does not exist")
            elif unit["owner"] != NEUTRAL:
                errors.append(f"$.units[{i}]: creeps in a camp must be neutral (owner -1)")
            else:
                camp = camps[unit["camp"]]
                # The AI's home spot must be inside its own guard ring, or it aggroes on its own camp area.
                if ((unit["x"] - camp["x"]) ** 2 + (unit["y"] - camp["y"]) ** 2) ** 0.5 > camp["guard_radius"]:
                    errors.append(f"$.units[{i}]: outside its camp's guard_radius ({camp['guard_radius']})")

    # Tunnel entrances (agreed with Agents A and C): buildings sharing a tunnel_id are one link.
    by_tunnel: dict[int, list[dict]] = {}
    for b in doc.get("buildings", []):
        if "tunnel_id" in b:
            by_tunnel.setdefault(b["tunnel_id"], []).append(b)
        elif "linked_to" in b:
            errors.append(f"$.buildings: entrance {b['id']} has linked_to but no tunnel_id")
    for tid, ends in sorted(by_tunnel.items()):
        if len(ends) != 2:
            errors.append(f"tunnel {tid}: needs exactly 2 entrances, has {len(ends)}")
            continue
        for a, b in (ends, ends[::-1]):
            if a.get("linked_to") != b["id"]:
                errors.append(f"tunnel {tid}: entrance {a['id']} must have linked_to {b['id']}")
    return errors


def _check_refs(doc: dict, data: DataIndex) -> list[str]:
    errors = []
    for i, unit in enumerate(doc.get("units", [])):
        if not data.has("unit", unit["unit"]):
            errors.append(f"$.units[{i}]: unknown unit id {unit['unit']!r}")
    for i, b in enumerate(doc.get("buildings", [])):
        building = data.ids.get("building", {}).get(b["building"])
        if building is None:
            errors.append(f"$.buildings[{i}]: unknown building id {b['building']!r}")
        elif "tunnel_id" in b and "tunnel" not in building:
            errors.append(f"$.buildings[{i}]: {b['building']!r} is not a tunnel entrance (no tunnel object)")
        elif "camp" in b and (b["owner"] != NEUTRAL or b["camp"] not in {c["id"] for c in doc.get("creep_camps", [])}):
            errors.append(f"$.buildings[{i}]: camp {b['camp']} must be an existing camp and the building neutral")
        elif "mercenary" in building and b["owner"] != NEUTRAL:
            errors.append(f"$.buildings[{i}]: mercenary camp {b['building']!r} must be neutral (owner -1)")
    for s in doc.get("start_locations", []):
        if "faction" in s and not data.has("faction", s["faction"]):
            errors.append(f"$.start_locations: unknown faction {s['faction']!r}")
    for i, r in enumerate(doc.get("resources", [])):
        if r["resource"] not in data.resources:
            errors.append(f"$.resources[{i}]: unknown resource {r['resource']!r}")
    errors += _check_ground(doc, data)
    return errors


def _check_ground(doc: dict, data: DataIndex) -> list[str]:
    """Ground objects on terrain ground units cannot cross (e.g. creeps in a river) would be stuck."""
    errors = []
    cs = doc.get("cell_size", 2.0)
    types = doc["terrain_types"]

    def walkable(x: float, y: float) -> tuple[bool, str]:
        cx = min(int(x / cs), doc["width"] - 1)
        cy = min(int(y / cs), doc["height"] - 1)
        t = types[B36.index(doc["terrain"][cy][cx])]
        return "ground" in t["pathing"], t["id"]

    for list_name in ("units", "buildings", "resources", "creep_camps", "start_locations", "expansion_sites",
                      "objective_sites"):
        for i, obj in enumerate(doc.get(list_name, [])):
            if list_name == "units" and data.ids.get("unit", {}).get(obj["unit"], {}).get("movement") == "air":
                continue
            ok, terrain = walkable(obj["x"], obj["y"])
            if not ok:
                errors.append(f"$.{list_name}[{i}]: on {terrain!r}, which ground units cannot cross")
    return errors


def validate_maps(maps_dir: Path, data_dir: Path | None, schema_dir: Path) -> validate.Report:
    report = validate.Report()
    schemas = validate.SchemaSet(schema_dir)
    data = DataIndex(data_dir) if data_dir else None
    for path in sorted(maps_dir.glob("*.json")):
        report.files += 1
        rel = path.relative_to(maps_dir)
        try:
            doc = json.loads(path.read_text(encoding="utf-8"))
        except (json.JSONDecodeError, UnicodeDecodeError) as exc:
            report.errors.append(f"{rel}: cannot parse: {exc}")
            continue
        report.entities += 1
        if isinstance(doc, dict) and doc.get("id") != path.stem:
            report.errors.append(f"{rel}: id {doc.get('id')!r} must equal the file name")
        report.errors += [f"{rel}: {e}" for e in check_map(doc, schemas, data)]
    return report


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--maps", type=Path, default=REPO_ROOT / "maps")
    parser.add_argument("--data", type=Path, default=REPO_ROOT / "data")
    parser.add_argument("--schema", type=Path, default=REPO_ROOT / "schema")
    args = parser.parse_args(argv)
    for label, path in (("maps", args.maps), ("data", args.data), ("schema", args.schema)):
        if not path.is_dir():
            print(f"error: {label} directory not found: {path}", file=sys.stderr)
            return 2
    try:
        report = validate_maps(args.maps, args.data, args.schema)
    except validate.SchemaError as exc:
        print(f"schema error: {exc}", file=sys.stderr)
        return 2
    for err in report.errors:
        print(f"error: {err}")
    status = "OK" if report.ok else f"FAILED with {len(report.errors)} error(s)"
    print(f"{status}: {report.entities} map(s)")
    return 0 if report.ok else 1


if __name__ == "__main__":
    sys.exit(main())
