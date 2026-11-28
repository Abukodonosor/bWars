"""Validator rules for mutation inputs/outputs (fusion buildings), used by tools/validate.py.

Mirrors sim/mutation_inputs.gd: an input match is a unit id or a word (worker, fighter,
warrior, ranged, melee) or a unit tag; 1-3 units enter in all; outputs are unit ids.
"""

from __future__ import annotations

WORDS = {"worker", "fighter", "warrior", "ranged", "melee"}


def inputs_of(obj: dict) -> list[dict]:
    """The mutation's inputs, defaulting to one from_unit."""
    if obj.get("inputs"):
        return [{"match": i["match"], "count": i.get("count", 1)} for i in obj["inputs"]]
    return [{"match": obj["from_unit"], "count": 1}] if "from_unit" in obj else []


def outputs_of(obj: dict) -> list[dict]:
    if obj.get("outputs"):
        return [{"unit": o["unit"], "count": o.get("count", 1)} for o in obj["outputs"]]
    return [{"unit": obj["to_unit"], "count": 1}] if "to_unit" in obj else []


def matches(units: dict, unit_id: str, match: str) -> bool:
    u = units.get(unit_id, {})
    tags = set(u.get("tags", []))
    if "hero" in tags or "hero_form" in tags or not u:
        return False
    if match in units:
        return unit_id == match
    worker = "worker" in tags
    fighter = not worker and bool(u.get("attack"))
    ranged = fighter and u.get("attack", {}).get("kind") == "ranged"
    return {"worker": worker, "fighter": fighter, "warrior": fighter, "ranged": ranged,
            "melee": fighter and not ranged}.get(match, match in tags)


def source_units(units: dict, faction: str, obj: dict) -> list[str]:
    """Unit types of `faction` that can feed this mutation (tree edges start there)."""
    out = []
    for i in inputs_of(obj):
        out += [uid for uid, u in sorted(units.items())
                if u.get("faction") == faction and matches(units, uid, i["match"]) and uid not in out]
    return out


def primary_source(units: dict, worker: str, faction: str, obj: dict) -> str:
    """The one unit a tree edge starts from: from_unit, else the first unit-id input,
    else the faction worker for a worker input, else the first matching unit."""
    if obj.get("from_unit"):
        return obj["from_unit"]
    ins = inputs_of(obj)
    for i in ins:
        if i["match"] in units:
            return i["match"]
    if any(i["match"] == "worker" for i in ins) and worker:
        return worker
    srcs = source_units(units, faction, obj)
    return srcs[0] if srcs else ""


def normalized(units: dict, worker: str, faction: str, obj: dict) -> dict:
    """The mutation as a one-source, one-target edge (from_unit/to_unit filled in)."""
    out = dict(obj)
    out["from_unit"] = primary_source(units, worker, faction, obj)
    outs = outputs_of(obj)
    out["to_unit"] = outs[0]["unit"] if outs else ""
    return out


def needs_text(units: dict, obj: dict) -> str:
    """'Needs: 1 Worker + 1 Warrior' for a fusion, '' otherwise."""
    ins = inputs_of(obj)
    if sum(i["count"] for i in ins) < 2:
        return ""
    names = {"worker": "Worker", "fighter": "Warrior", "warrior": "Warrior", "ranged": "Ranged fighter",
             "melee": "Melee fighter"}
    parts = [f"{i['count']} {units[i['match']].get('name', i['match']) if i['match'] in units else names.get(i['match'], i['match'])}"
             for i in ins]
    return "Needs: " + " + ".join(parts)


def check(checker, ent) -> None:
    """Cross-field rules for one mutation entity (checker: validate.CrossRefChecker)."""
    obj = ent.obj
    ins, outs = inputs_of(obj), outputs_of(obj)
    if not ins:
        checker.error(ent, "needs from_unit or inputs")
    if not outs:
        checker.error(ent, "needs to_unit or outputs")
    total = sum(i["count"] for i in ins)
    if ins and not 1 <= total <= 3:
        checker.error(ent, f"inputs: {total} units enter; a mutation takes 1 to 3")
    units = {k: e.obj for k, e in checker.index["unit"].items()}
    for i in ins:
        if i["match"] not in units and i["match"] not in WORDS \
                and not any(i["match"] in u.get("tags", []) for u in units.values()):
            checker.error(ent, f"inputs: {i['match']!r} is no unit id, input word or unit tag")
    # Only explicit outputs: a plain to_unit is already checked as a ref, and
    # checking the derived output again reported the same mistake twice.
    for o in obj.get("outputs") or []:
        checker.ref(ent, "outputs", "unit", o["unit"])
    if "combine" in obj and total < 2:
        checker.error(ent, "combine: only for fusions (more than one input)")
