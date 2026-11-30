#!/usr/bin/env python3
"""Speed pass (user order: bugs move faster). Data only, deterministic.

    ground units, heroes   speed x1.30   (+ hero per_level speed, form speed_bonus)
    workers                speed x1.25
    flyers                 speed x1.20   (collision layer / movement / tag "air")
    acceleration, turn_rate  same factor as the unit's speed (where data sets them)
    projectile speeds      x1.15  (attack.projectile_speed, barrage effect speed)
    flat evolution speed   x1.30  (traits / aspects "stats.speed": a bonus to every unit)
    untouched              attack speeds (cooldowns), slows and haste percents,
                           code defaults (DEFAULT_ACCELERATION 20, DEFAULT_TURN_RATE 720,
                           DEFAULT_PROJECTILE_SPEED 12: already near instant / rarely used)

Species overrides (factions/*.json override.units) use the class of the unit they
override. Data files are the standard json layout (indent 2; every file round
trips through load + dump unchanged, checked before writing), so only the scaled
numbers change. One-shot like scale_damage.py: the factors and counts go to
docs/BALANCE_NOTES.md between markers and a second run refuses unless --force.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
NOTES = ROOT / "docs" / "BALANCE_NOTES.md"
START, END = "<!-- speed-pass:start -->", "<!-- speed-pass:end -->"
GROUND, HERO, WORKER, FLYER, PROJECTILE, EVOLUTION = 1.30, 1.30, 1.25, 1.20, 1.15, 1.30
MOVE_KEYS = ("speed", "acceleration", "turn_rate")


def _num(v, f: float):
    if isinstance(v, bool) or not isinstance(v, (int, float)) or v == 0:
        return v
    if isinstance(v, int) and abs(v) >= 100:
        return int(v * f + 0.5)  # turn rates (degrees/s) stay whole
    return round(v * f, 3)


def _set(block: dict, key: str, f: float, counts: dict, what: str) -> None:
    if key in block:
        new = _num(block[key], f)
        if new != block[key]:
            block[key] = new
            counts[what] += 1


def unit_factor(d: dict) -> float:
    tags = d.get("tags", []) if isinstance(d.get("tags"), list) else []
    coll = d.get("collision") if isinstance(d.get("collision"), dict) else {}
    if "worker" in tags:
        return WORKER
    if "air" in tags or coll.get("layer") == "air" or d.get("movement") == "air":
        return FLYER
    return GROUND


def _attack(block: dict, counts: dict) -> None:
    if isinstance(block.get("attack"), dict):
        _set(block["attack"], "projectile_speed", PROJECTILE, counts, "projectiles")


def _unit(d: dict, f: float, counts: dict) -> None:
    for k in MOVE_KEYS:
        _set(d, k, f, counts, "move")
    _attack(d, counts)


def _hero(d: dict, counts: dict) -> None:
    for k in ("acceleration", "turn_rate"):
        _set(d, k, HERO, counts, "move")
    if isinstance(d.get("base_stats"), dict):
        _set(d["base_stats"], "speed", HERO, counts, "move")
        _attack(d["base_stats"], counts)
    if isinstance(d.get("per_level"), dict):
        _set(d["per_level"], "speed", HERO, counts, "move")
    for form in d.get("forms", []) if isinstance(d.get("forms"), list) else []:
        if isinstance(form, dict):
            _set(form, "speed_bonus", HERO, counts, "move")
            _attack(form, counts)


def _effects(effects: list, counts: dict) -> None:
    for e in effects:
        if isinstance(e, dict) and e.get("type") == "barrage":
            _set(e, "speed", PROJECTILE, counts, "projectiles")


def _evolution(obj, counts: dict) -> None:
    items = obj.values() if isinstance(obj, dict) else obj if isinstance(obj, list) else []
    for it in items:
        if isinstance(it, dict):
            if isinstance(it.get("stats"), dict):
                _set(it["stats"], "speed", EVOLUTION, counts, "move")
            else:
                _evolution(it, counts)


def scale(obj, rel: str, counts: dict, classes: dict) -> None:
    parts = rel.split("/")
    top = parts[0]
    if top == "units" or (top == "neutral" and len(parts) > 1 and parts[1] == "units"):
        _unit(obj, unit_factor(obj), counts)
    elif top == "buildings":
        _attack(obj, counts)
    elif top == "heroes":
        _hero(obj, counts)
    elif top == "factions":
        units = obj.get("override", {}).get("units", {}) if isinstance(obj.get("override"), dict) else {}
        for uid, u in units.items():
            if isinstance(u, dict):
                _unit(u, classes.get(uid, GROUND), counts)
    elif top == "evolution":
        _evolution(obj, counts)
    if top in ("abilities", "neutral") and isinstance(obj, dict) and isinstance(obj.get("effects"), list):
        _effects(obj["effects"], counts)


def _files():
    out = []
    for p in sorted(DATA.rglob("*.json")):
        text = p.read_text(encoding="utf-8")
        obj = json.loads(text)
        if json.dumps(obj, indent=2, ensure_ascii=False) + "\n" != text:
            raise SystemExit(f"{p}: not in the standard layout; refusing to rewrite")
        out.append((p, obj))
    return out


def run(write: bool) -> dict:
    counts = {"move": 0, "projectiles": 0, "files": 0}
    files = _files()
    # Classes come from the unscaled unit files (species overrides inherit them).
    classes = {o["id"]: unit_factor(o) for p, o in files
               if isinstance(o, dict) and "id" in o and p.relative_to(DATA).parts[0] == "units"}
    for p, obj in files:
        before = dict(counts)
        scale(obj, p.relative_to(DATA).as_posix(), counts, classes)
        if counts != before:
            counts["files"] += 1
            if write:
                p.write_text(json.dumps(obj, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return counts


def notes(c: dict) -> str:
    return "\n".join([
        START, "", "### Speed pass (tools/scale_speed.py)", "",
        f"Bugs move faster. Movement speed: ground units and heroes x{GROUND} (hero per-level speed and form "
        f"speed bonuses too), workers x{WORKER}, flyers x{FLYER}; acceleration and turn rate scale with the "
        f"unit's speed factor where data sets them (the code defaults, 20 u/s² and 720 °/s, already reach top "
        f"speed in a few ticks and are unchanged). Projectile speeds x{PROJECTILE} (attack projectile_speed, "
        f"barrage effects). Flat evolution speed bonuses x{EVOLUTION}. Attack speeds, slows and haste percents "
        f"are unchanged. Changed: {c['move']} movement values and {c['projectiles']} projectile speeds in "
        f"{c['files']} files.", "",
        "Movement stays stable at the higher speeds (sim/move_step.gd): a ground step longer than 3/4 of the "
        "smallest unit collision radius in the data is split into sub-steps, each checked against footprints "
        "and terrain (no tunnelling through thin footprints); the build-slot arrival tolerance grows with the "
        "per-tick step; surround slots and the final leg still land exactly on the goal (no overshoot).",
        "", END]) + "\n"


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--force", action="store_true")
    a = ap.parse_args(argv)
    doc = NOTES.read_text(encoding="utf-8")
    if START in doc and not (a.force or a.dry_run):
        print("already applied (section in docs/BALANCE_NOTES.md); --force to rerun", file=sys.stderr)
        return 1
    c = run(not a.dry_run)
    if a.dry_run:
        print(notes(c))
        return 0
    if START in doc:
        doc = doc[:doc.index(START)] + notes(c) + doc[doc.index(END) + len(END) + 1:]
    else:
        doc = doc.rstrip("\n") + "\n\n" + notes(c)
    NOTES.write_text(doc, encoding="utf-8")
    print(f"scaled {c['move']} movement values and {c['projectiles']} projectile speeds in {c['files']} files")
    return 0


if __name__ == "__main__":
    sys.exit(main())
