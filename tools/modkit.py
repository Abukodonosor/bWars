"""Mod discovery, load order, data overlay merge and the mod set hash (docs/MODDING.md).

The rules here mirror sim/mods.gd exactly, so `tools/validate.py --mod mods/x` reports the same
merged data, conflicts and hash that the game computes when x is enabled:

- mods/<id>/mod.json describes a mod (schema/mod.schema.json); its data lives in data_path
  (default data/) and maps in maps_path (default data/maps). Only the base mod may point outside
  its own folder (it points at the repo's data/ and maps/).
- Load order: base first, then the enabled mods in the player's order, with every mod moved after
  the mods it requires (a stable topological sort). Missing requirements disable the mod.
- Merge: definitions are keyed by (folder type, id). A new id is added. An id that an earlier layer
  already defined is deep-merged over it (objects merge key by key, everything else is replaced)
  when the mod lists it in overrides as '<folder>/<id>'; otherwise it is a conflict and the mod's
  definition is ignored. Two mods overriding the same id is reported as a note (the later one wins).
- Hash: sha256 per file -> sha256 per mod over 'path<TAB>hash' lines -> sha256 over
  'id<TAB>version<TAB>content' lines in load order; the first 16 hex digits are the mod set hash.
"""

from __future__ import annotations

import copy
import hashlib
import json
from dataclasses import dataclass, field
from pathlib import Path

import validate

BASE_MOD = "base"
MANIFEST = "mod.json"


@dataclass
class Mod:
    id: str
    root: Path
    manifest: dict
    data_dir: Path
    maps_dir: Path

    @property
    def version(self) -> str:
        return str(self.manifest.get("version", "0.0.0"))


@dataclass
class MergeResult:
    entities: list  # list[validate.Entity], merged, in deterministic order
    errors: list[str] = field(default_factory=list)
    notes: list[str] = field(default_factory=list)
    order: list[str] = field(default_factory=list)
    maps: list[Path] = field(default_factory=list)


def _inside(child: Path, parent: Path) -> bool:
    try:
        child.resolve().relative_to(parent.resolve())
        return True
    except ValueError:
        return False


def read_mod(mod_dir: Path, schemas: validate.SchemaSet, errors: list[str]) -> Mod | None:
    path = mod_dir / MANIFEST
    try:
        manifest = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError, UnicodeDecodeError) as exc:
        errors.append(f"{path}: cannot read: {exc}")
        return None
    schema, base = schemas.for_type("mod")
    errs = validate.validate_instance(manifest, schema, schemas, base)
    if errs:
        errors += [f"{path}: {e}" for e in errs]
        return None
    if manifest["id"] != mod_dir.name:
        errors.append(f"{path}: id {manifest['id']!r} must equal the folder name {mod_dir.name!r}")
        return None
    data_dir = mod_dir / manifest.get("data_path", "data")
    maps_dir = mod_dir / manifest.get("maps_path", "data/maps")
    if manifest["id"] != BASE_MOD:
        for label, d in (("data_path", data_dir), ("maps_path", maps_dir)):
            if not _inside(d, mod_dir):
                errors.append(f"{path}: {label} must stay inside the mod folder")
                return None
    return Mod(manifest["id"], mod_dir, manifest, data_dir, maps_dir)


def discover(mods_dir: Path, schemas: validate.SchemaSet, errors: list[str]) -> dict[str, Mod]:
    mods: dict[str, Mod] = {}
    if not mods_dir.is_dir():
        return mods
    for d in sorted(p for p in mods_dir.iterdir() if p.is_dir() and not p.name.startswith(".")):
        if (d / MANIFEST).is_file():
            mod = read_mod(d, schemas, errors)
            if mod:
                mods[mod.id] = mod
    return mods


def load_order(enabled: list[str], mods: dict[str, Mod], errors: list[str]) -> list[str]:
    """base, then `enabled` in order, each mod after its requirements (stable)."""
    wanted = [m for m in dict.fromkeys(enabled) if m != BASE_MOD]
    active: list[str] = []
    for mid in wanted:
        if mid not in mods:
            errors.append(f"mod {mid!r}: not installed")
            continue
        missing = [r for r in mods[mid].manifest.get("requires", []) if r != BASE_MOD and r not in wanted]
        if missing:
            errors.append(f"mod {mid!r}: needs {', '.join(missing)} enabled; skipped")
            continue
        active.append(mid)
    # Drop mods whose requirements were dropped, until stable.
    changed = True
    while changed:
        changed = False
        for mid in list(active):
            req = [r for r in mods[mid].manifest.get("requires", []) if r != BASE_MOD]
            if any(r not in active for r in req):
                errors.append(f"mod {mid!r}: a required mod was skipped; skipped too")
                active.remove(mid)
                changed = True
    order: list[str] = [BASE_MOD] if BASE_MOD in mods else []
    placed = set(order)
    pending = list(active)
    while pending:
        for mid in pending:
            req = [r for r in mods[mid].manifest.get("requires", []) if r != BASE_MOD]
            if all(r in placed for r in req):
                order.append(mid)
                placed.add(mid)
                pending.remove(mid)
                break
        else:
            errors.append(f"mods {', '.join(pending)}: require each other in a cycle; skipped")
            break
    return order


def deep_merge(base, patch):
    if isinstance(base, dict) and isinstance(patch, dict):
        out = copy.deepcopy(base)
        for k, v in patch.items():
            out[k] = deep_merge(out[k], v) if k in out else copy.deepcopy(v)
        return out
    return copy.deepcopy(patch)


def _folder_of(ent: validate.Entity) -> str:
    for folder, data_type in validate.TYPE_DIRS.items():
        if data_type == ent.data_type:
            return folder
    return ent.data_type


def merge(order: list[str], mods: dict[str, Mod]) -> MergeResult:
    result = MergeResult(entities=[], order=list(order))
    table: dict[tuple[str, str], validate.Entity] = {}
    keys: list[tuple[str, str]] = []
    owner: dict[tuple[str, str], str] = {}
    overridden_by: dict[tuple[str, str], str] = {}
    for mid in order:
        mod = mods[mid]
        report = validate.Report()
        ents = validate.load_entities(mod.data_dir, report) if mod.data_dir.is_dir() else []
        result.errors += [f"[{mid}] {e}" for e in report.errors]
        declared = set(mod.manifest.get("overrides", []))
        used: set[str] = set()
        for ent in ents:
            ent.source = f"[{mid}] {ent.source}"
            if not isinstance(ent.id, str):
                result.entities.append(ent)  # schema validation reports it
                continue
            key = (ent.data_type, ent.id)
            label = f"{_folder_of(ent)}/{ent.id}"
            if key not in table:
                table[key] = ent
                keys.append(key)
                owner[key] = mid
                continue
            if owner[key] == mid:
                result.errors.append(f"{ent.source}: duplicate {ent.data_type} id {ent.id!r} in mod {mid!r}")
                continue
            if label not in declared:
                result.errors.append(
                    f"{ent.source}: conflict: {label} is already defined by {owner[key]!r}; "
                    f"list it in overrides to change it"
                )
                continue
            used.add(label)
            if key in overridden_by:
                result.notes.append(
                    f"{label}: overridden by both {overridden_by[key]!r} and {mid!r}; {mid!r} loads later and wins"
                )
            overridden_by[key] = mid
            merged = deep_merge(table[key].obj, ent.obj)
            table[key] = validate.Entity(ent.data_type, merged, f"{ent.source} (over {owner[key]})")
        for label in sorted(declared - used):
            result.notes.append(f"[{mid}] overrides lists {label}, but the mod does not define it")
        if mod.maps_dir.is_dir():
            result.maps += sorted(mod.maps_dir.glob("*.json"))
    result.entities += [table[k] for k in keys]
    return result


def _sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def content_hash(mod: Mod) -> str:
    files: dict[str, Path] = {}
    for prefix, d in (("data", mod.data_dir), ("maps", mod.maps_dir)):
        if not d.is_dir():
            continue
        for p in d.rglob("*.json"):
            if prefix == "maps" and _inside(p, mod.data_dir):
                continue  # already listed under data/
            if any(part.startswith(".") for part in p.relative_to(d).parts):
                continue
            files[f"{prefix}/{p.relative_to(d).as_posix()}"] = p
    lines = [f"{MANIFEST}\t{_sha((mod.root / MANIFEST).read_bytes())}\n"]
    lines += [f"{rel}\t{_sha(files[rel].read_bytes())}\n" for rel in sorted(files)]
    return _sha("".join(lines).encode("utf-8"))


def set_hash(order: list[str], mods: dict[str, Mod]) -> str:
    lines = "".join(f"{mid}\t{mods[mid].version}\t{content_hash(mods[mid])}\n" for mid in order)
    return _sha(lines.encode("utf-8"))[:16]


def validate_mod(mod_dir: Path, schema_dir: Path) -> tuple[validate.Report, list[str], str]:
    """Validates base + the mod (with its requirements, in load order) as one merged data set."""
    report = validate.Report()
    schemas = validate.SchemaSet(schema_dir)
    mods = discover(mod_dir.parent, schemas, report.errors)
    target = read_mod(mod_dir, schemas, report.errors) if mod_dir.name not in mods else mods[mod_dir.name]
    if target is None:
        return report, [], ""
    mods[target.id] = target
    wanted: list[str] = []

    def want(mid: str, chain: tuple[str, ...]) -> None:
        if mid in chain or mid not in mods:
            return
        for r in mods[mid].manifest.get("requires", []):
            want(r, chain + (mid,))
        if mid not in wanted:
            wanted.append(mid)

    want(target.id, ())
    order = load_order(wanted, mods, report.errors)
    merged = merge(order, mods)
    report.errors += merged.errors
    report.notes += merged.notes
    for ent in merged.entities:
        schema, base = schemas.for_type(ent.data_type)
        errs = validate.validate_instance(ent.obj, schema, schemas, base)
        if errs:
            ent.valid = False
            report.errors += [f"{ent.source}: {e}" for e in errs]
    report.entities = len(merged.entities)
    report.files = len(merged.entities)
    validate.CrossRefChecker(merged.entities, schemas, report).run()
    try:
        import validate_maps
    except ImportError:  # pragma: no cover
        validate_maps = None
    if validate_maps is not None and target.maps_dir.is_dir() and target.id != BASE_MOD:
        for path in sorted(target.maps_dir.glob("*.json")):
            try:
                doc = json.loads(path.read_text(encoding="utf-8"))
            except (json.JSONDecodeError, UnicodeDecodeError) as exc:
                report.errors.append(f"[{target.id}] maps/{path.name}: cannot parse: {exc}")
                continue
            if isinstance(doc, dict) and doc.get("id") != path.stem:
                report.errors.append(f"[{target.id}] maps/{path.name}: id must equal the file name")
            report.errors += [f"[{target.id}] maps/{path.name}: {e}" for e in validate_maps.check_map(doc, schemas, None)]
    return report, order, set_hash(order, mods)
