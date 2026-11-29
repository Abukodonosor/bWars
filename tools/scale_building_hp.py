#!/usr/bin/env python3
"""Pace pass on race building HP (user balance feedback: base fights drag on).

Target time for a squad of 8 average tier-2 units of the building's own race
to destroy it (their effective DPS on that building: damage table, bonus_vs,
then its armor, as sim/combat.gd computes a hit):
    walls and traps 12.5 s, towers and other defenses 35 s,
    production (economy, supply, mutation, upgrade, utility) 25 s,
    main base (role "base", every termite cathedral level too) 67.5 s.
new hp = target_seconds x squad_dps, clamped to 40..100 % of the old hp and
never below 150. Production buildings also get armor capped at 3 (defenses
and bases keep theirs). Unit hp is never touched.

Only the top-level "hp" / "armor" lines change, so file formatting stays the
same. One-shot: the factors are written to docs/BALANCE_NOTES.md between
markers and the script refuses to scale again while that section exists
(--force to rerun on purpose, --dry-run to only print).
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
NOTES = ROOT / "docs" / "BALANCE_NOTES.md"
START, END = "<!-- building-hp-pass:start -->", "<!-- building-hp-pass:end -->"

TARGETS = {"wall": 12.5, "defense": 35.0, "production": 25.0, "base": 67.5}
SQUAD = 8
MIN_FACTOR, MAX_FACTOR, MIN_HP = 0.4, 1.0, 150
PRODUCTION_ARMOR_CAP = 3
# Soldiers only: kamikaze and siege units are not the "normal group".
SKIP_TAGS = {"worker", "healer", "hero", "summoned", "pupa", "capital", "super", "support", "kamikaze", "siege"}


def _json(p: Path) -> dict:
    return json.loads(p.read_text(encoding="utf-8"))


def fighters(race: str) -> list[dict]:
    """The race's tier-2 fighters' attack blocks (squad members). A tier-2 pupa
    counts as the adult it hatches into (wasp hornets, termite moths)."""
    units = {u["id"]: u for u in (_json(p) for p in sorted((DATA / "units").glob(f"{race}/*.json")))}
    out = []
    for u in units.values():
        if u.get("tier") != 2:
            continue
        if "metamorphosis" in u:
            u = units.get(u["metamorphosis"]["into"], {})
        a = u.get("attack")
        if not a or a.get("dmg", 0) <= 0 or SKIP_TAGS & set(u.get("tags", [])):
            continue
        out.append(a)
    return out


def squad_dps(attacks: list[dict], armor_type: str, armor: int, table: dict) -> float:
    """8 x the mean effective DPS against one building, as sim/combat.gd damage_for
    computes a hit: damage table %, bonus_vs on the armor type, then armor points
    (x 100 / (100 + 6 x armor))."""
    if not attacks:
        return 0.0
    total = 0.0
    for a in attacks:
        pct = table.get(a.get("damage_type", "bite"), {}).get(armor_type, 100)
        bonus = a.get("bonus_vs", {}).get(armor_type, 100)
        hit = max(1.0, a["dmg"] * pct / 100 * bonus / 100 * 100 / (100 + 6 * max(armor, 0)))
        total += hit / max(a.get("cooldown", 1.0), 0.1)
    return SQUAD * total / len(attacks)


def kind(b: dict) -> str:
    tags = set(b.get("tags", []))
    if b.get("role") == "base":
        return "base"
    if b.get("role") == "defense":
        return "wall" if tags & {"wall", "trap"} else "defense"
    return "production"


def plan() -> list[dict]:
    table = _json(DATA / "combat" / "damage_table.json")["multipliers"]
    rows, cache = [], {}
    for p in sorted((DATA / "buildings").glob("*/*.json")):
        b = _json(p)
        race = b.get("faction", "")
        if race == "neutral" or "hp" not in b:
            continue
        if race not in cache:
            cache[race] = fighters(race)
        k = kind(b)
        armor = b.get("armor", 0)
        new_armor = min(armor, PRODUCTION_ARMOR_CAP) if k == "production" else armor
        sq = squad_dps(cache[race], b.get("armor_type", "structure"), new_armor, table)
        old = int(b["hp"])
        factor = min(MAX_FACTOR, max(MIN_FACTOR, TARGETS[k] * sq / old)) if sq > 0 else 1.0
        new = min(old, max(MIN_HP, int(round(old * factor / 10.0)) * 10))
        rows.append({"path": p, "id": b["id"], "race": race, "kind": k, "squad": sq, "old": old, "new": new,
                     "armor": armor, "new_armor": new_armor})
    return rows


def _set_key(text: str, key: str, value: int) -> str:
    out, n = re.subn(r'(?m)^(  "%s": )-?\d+(\.\d+)?' % key, r"\g<1>%d" % value, text, count=1)
    if n != 1:
        raise ValueError(f"no top-level {key}")
    return out


def notes(rows: list[dict]) -> str:
    lines = [START, "", "### Building HP pace pass (tools/scale_building_hp.py)", "",
             "Squad = 8 average tier-2 fighters of the race (effective DPS on the building). Targets: walls/traps 12.5 s, "
             "defenses 35 s, production 25 s, main base 67.5 s; factor clamped 40-100 %, hp >= 150; "
             "production armor capped at 3.", "",
             "| race | squad DPS (mean) | kind | mean factor | buildings |", "|---|---|---|---|---|"]
    groups: dict[tuple, list] = {}
    for r in rows:
        groups.setdefault((r["race"], r["kind"]), []).append(r)
    for (race, k), rs in sorted(groups.items()):
        f = sum(r["new"] / r["old"] for r in rs) / len(rs)
        dps = sum(r["squad"] for r in rs) / len(rs)
        lines.append(f"| {race} | {dps:.0f} | {k} | {f:.2f} | {len(rs)} |")
    lines += ["", "| building | hp old -> new | armor |", "|---|---|---|"]
    for r in rows:
        if r["new"] != r["old"] or r["new_armor"] != r["armor"]:
            arm = f"{r['armor']} -> {r['new_armor']}" if r["new_armor"] != r["armor"] else str(r["armor"])
            lines.append(f"| {r['id']} | {r['old']} -> {r['new']} | {arm} |")
    return "\n".join(lines + ["", END]) + "\n"


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--force", action="store_true")
    a = ap.parse_args(argv)
    doc = NOTES.read_text(encoding="utf-8")
    if START in doc and not (a.force or a.dry_run):
        print("already applied (section in docs/BALANCE_NOTES.md); --force to rerun", file=sys.stderr)
        return 1
    rows = plan()
    section = notes(rows)
    if a.dry_run:
        print(section)
        return 0
    for r in rows:
        text = r["path"].read_text(encoding="utf-8")
        new = _set_key(text, "hp", r["new"])
        if r["new_armor"] != r["armor"]:
            new = _set_key(new, "armor", r["new_armor"])
        if new != text:
            r["path"].write_text(new, encoding="utf-8")
    if START in doc:
        doc = doc[:doc.index(START)] + section + doc[doc.index(END) + len(END) + 1:]
    else:
        doc = doc.rstrip("\n") + "\n\n" + section
    NOTES.write_text(doc, encoding="utf-8")
    print(f"scaled {sum(r['new'] != r['old'] for r in rows)} of {len(rows)} buildings")
    return 0


if __name__ == "__main__":
    sys.exit(main())
