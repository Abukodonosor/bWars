#!/usr/bin/env python3
"""Damage pass (user balance order): fights a little faster, same balance.

    attack dmg      x1.15 (round to nearest; attacks under 10 gain at least 1)
                    units, heroes (base_stats.attack), neutral creeps, building
                    and tower attacks (once), species override blocks
    ability damage  x1.10 for damage dealt: "damage" and "barrage" amount (+ per
                    level), "dot" / "plague" / "attach" dps (+ per level),
                    attach plague_dps, burning zone dps and flare damage
    untouched       healing, hot, heal zones, shields, slows, durations, splash,
                    projectiles, evolution stat bonuses

The same factors for every race. Data files are the standard json layout
(indent 2, the editor's round trip checks it), so load + dump changes only the
scaled values. One-shot: the factors and counts go to docs/BALANCE_NOTES.md
between markers and a second run refuses unless --force; --dry-run prints.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
NOTES = ROOT / "docs" / "BALANCE_NOTES.md"
START, END = "<!-- damage-pass:start -->", "<!-- damage-pass:end -->"
ATTACK, ABILITY = 1.15, 1.10
DAMAGE_FIELDS = {"damage": ("amount", "amount_per_level"), "barrage": ("amount", "amount_per_level"),
                 "dot": ("dps", "dps_per_level"), "plague": ("dps", "dps_per_level"),
                 "attach": ("dps", "plague_dps")}


def _num(v, f: float, floor_plus: bool = False):
    if isinstance(v, bool) or not isinstance(v, (int, float)) or v <= 0:
        return v
    if isinstance(v, int):
        new = int(v * f + 0.5)
        return max(new, v + 1) if floor_plus and v < 10 else new
    return round(v * f, 2)


def _attack(block: dict, counts: dict) -> None:
    a = block.get("attack")
    if isinstance(a, dict) and "dmg" in a:
        new = _num(a["dmg"], ATTACK, True)
        if new != a["dmg"]:
            a["dmg"] = new
            counts["attacks"] += 1


def _effects(effects: list, counts: dict) -> None:
    for e in effects:
        for key in DAMAGE_FIELDS.get(e.get("type"), ()):
            if key in e:
                new = _num(e[key], ABILITY)
                if new != e[key]:
                    e[key] = new
                    counts["effects"] += 1


def scale(obj, rel: str, counts: dict) -> None:
    top = rel.split("/")[0]
    if top in ("units", "buildings", "neutral"):
        _attack(obj, counts)
    if top == "heroes" and isinstance(obj.get("base_stats"), dict):
        _attack(obj["base_stats"], counts)
    if top == "factions":
        for unit in obj.get("override", {}).get("units", {}).values():
            _attack(unit, counts)
    if top in ("abilities", "neutral") and isinstance(obj.get("effects"), list):
        _effects(obj["effects"], counts)
    if top == "zones":
        for key in ("dps", "flare_damage"):
            if key in obj:
                new = _num(obj[key], ABILITY)
                if new != obj[key]:
                    obj[key] = new
                    counts["effects"] += 1


def run(write: bool) -> dict:
    counts = {"attacks": 0, "effects": 0, "files": 0}
    for p in sorted(DATA.rglob("*.json")):
        text = p.read_text(encoding="utf-8")
        obj = json.loads(text)
        if not isinstance(obj, dict):
            continue
        before = dict(counts)
        scale(obj, str(p.relative_to(DATA)), counts)
        if counts != before:
            counts["files"] += 1
            if write:
                p.write_text(json.dumps(obj, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return counts


def notes(c: dict) -> str:
    return "\n".join([START, "", "### Damage pass (tools/scale_damage.py)", "",
                      f"Attack dmg x{ATTACK} (attacks under 10: at least +1) for units, heroes, creeps, towers and "
                      f"species overrides; damage-dealing ability and zone effects x{ABILITY} (damage, barrage, dot, "
                      "plague, attach, burning zones). Healing, shields, slows and durations unchanged. Same factors "
                      f"for every race. Changed: {c['attacks']} attacks, {c['effects']} effect values in {c['files']} files.",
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
    print(f"scaled {c['attacks']} attacks and {c['effects']} effect values in {c['files']} files")
    return 0


if __name__ == "__main__":
    sys.exit(main())
