#!/usr/bin/env python3
"""Print the neutral creep and camp tables (markdown) and the hero XP pacing they give.

Usage:
    python3 tools/neutral_report.py [--hero hero_queen_ant]

docs/NEUTRALS.md quotes this output; rerun it after retuning data/neutral/ and paste the tables.
XP follows sim/heroes.gd: a creep gives its xp field x creep_percent, then the level falloff
(level_falloff_percent per hero level above the creep, never under min_percent).
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DIFFS = ["easy", "medium", "hard", "boss"]


def load(sub: str) -> dict:
    out = {}
    for f in sorted((REPO_ROOT / "data").glob(sub)):
        d = json.loads(f.read_text(encoding="utf-8"))
        for o in d if isinstance(d, list) else [d]:
            out[o["id"]] = o
    return out


def dps(u: dict) -> float:
    a = u.get("attack", {})
    return a.get("dmg", 0) / a.get("cooldown", 1)


def level_of(table: list[int], xp: int) -> int:
    lvl = 1
    for need in table:
        if xp >= need:
            lvl += 1
    return lvl


def camp_xp(units: list[str], creeps: dict, xp_rules: dict, hero_level: int) -> int:
    total = 0
    for uid in units:
        u = creeps[uid]
        raw = u["xp"] * xp_rules["creep_percent"] // 100
        above = max(0, hero_level - u["level"])
        pct = max(min(xp_rules["min_percent"], 100), 100 - xp_rules["level_falloff_percent"] * above)
        total += raw * min(pct, 100) // 100
    return total


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--hero", default="hero_queen_ant")
    args = ap.parse_args(argv)
    creeps = {k: v for k, v in load("neutral/units/*.json").items()}
    presets = load("neutral/camp_presets/*.json")
    structs = {k: v for k, v in load("neutral/buildings/*.json").items() if "destructible" in v}
    hero = load("heroes/*.json")[args.hero]
    xp_rules = hero["xp"]
    table = xp_rules["table"]

    print("| creep | size | lvl | hp | armor | attack | dps | speed | radius | xp | bounty f/m | sleeps | drops |")
    print("|---|---|---|---|---|---|---|---|---|---|---|---|---|")
    for u in sorted(creeps.values(), key=lambda u: (u["level"], u["id"])):
        a, c = u["attack"], u["creep"]
        drops = ", ".join(f"{d['item']} {d['chance']}%" for d in c.get("drops", [])) or "-"
        abil = f" ({', '.join(u['abilities'])})" if u.get("abilities") else ""
        print(f"| {u['name']}{abil} | {c['size']} | {u['level']} | {u['hp']} | {u['armor']} {u.get('armor_type', 'medium')} "
              f"| {a['kind']} {a['dmg']}/{a['cooldown']}s r{a['range']} | {dps(u):.1f} | {u['speed']} | {u['radius']} "
              f"| {u['xp']} | {c['bounty'].get('food', 0)}/{c['bounty'].get('minerals', 0)} | {u.get('sleeps_at', '-')} | {drops} |")
    print()
    print("| structure | kind | hp | armor | blocks | spawns | xp | bounty f/m | drops | regrows |")
    print("|---|---|---|---|---|---|---|---|---|---|")
    for b in sorted(structs.values(), key=lambda b: ("spawner" in b["destructible"], not b["destructible"]["blocks_pathing"], b["id"])):
        d = b["destructible"]
        kind = "spawner" if "spawner" in d else ("obstacle" if d["blocks_pathing"] else "cache")
        sp = d.get("spawner")
        spawns = f"{sp['count']} {sp['unit']} / {sp['interval']}s, max {sp['max_alive']}" if sp else "-"
        drops = ", ".join(f"{x['item']} {x['chance']}%" for x in d.get("drops", [])) or "-"
        bounty = d.get("bounty", {})
        print(f"| {b['name']} | {kind} | {b['hp']} | {b['armor']} {b.get('armor_type', 'structure')} | {'yes' if d['blocks_pathing'] else 'no'} "
              f"| {spawns} | {d.get('xp', 0)} | {bounty.get('food', 0)}/{bounty.get('minerals', 0)} | {drops} | {d.get('respawn', 0) or '-'} |")
    print()
    print("| camp preset | difficulty | hero lvl | creeps | structures | creep levels | total hp | total dps | XP at rec. level | bounty f/m | respawn |")
    print("|---|---|---|---|---|---|---|---|---|---|---|")
    for p in sorted(presets.values(), key=lambda p: (DIFFS.index(p["difficulty"]), p["hero_level"], p["id"])):
        us = [creeps[u] for u in p["units"]]
        ss = [structs[b]["destructible"] for b in p.get("structures", [])]
        f = sum(u["creep"]["bounty"].get("food", 0) for u in us) + sum(d.get("bounty", {}).get("food", 0) for d in ss)
        m = sum(u["creep"]["bounty"].get("minerals", 0) for u in us) + sum(d.get("bounty", {}).get("minerals", 0) for d in ss)
        hp = sum(u["hp"] for u in us) + sum(structs[b]["hp"] for b in p.get("structures", []))
        print(f"| {p['name']} | {p['difficulty']} | {p['hero_level']} | {len(us)} | {', '.join(structs[b]['name'] for b in p.get('structures', [])) or '-'} "
              f"| {sum(u['level'] for u in us)} | {hp} | {sum(dps(u) for u in us):.0f} "
              f"| {camp_xp(p['units'], creeps, xp_rules, p['hero_level']) + sum(d.get('xp', 0) for d in ss)} | {f}/{m} | {p.get('respawn', 0) or '-'} |")
    print()
    # Pacing: a hero always clears the hardest preset recommended for its level (ties: first id).
    print(f"Pacing for {hero['id']} (XP table {table}, creep {xp_rules['creep_percent']}%, "
          f"falloff {xp_rules['level_falloff_percent']}%/lvl, min {xp_rules['min_percent']}%):")
    print()
    print("| level reached | camps cleared | total XP | last camp |")
    print("|---|---|---|---|")
    xp, lvl, n = 0, 1, 0
    by_level = sorted(presets.values(), key=lambda p: (p["hero_level"], DIFFS.index(p["difficulty"]), p["id"]))
    while lvl < 10 and n < 200:
        fit = [p for p in by_level if p["hero_level"] <= lvl] or by_level[:1]
        camp = fit[-1]
        xp += camp_xp(camp["units"], creeps, xp_rules, lvl) + sum(
            structs[b]["destructible"].get("xp", 0) for b in camp.get("structures", []))
        n += 1
        new = level_of(table, xp)
        if new > lvl:
            print(f"| {new} | {n} | {xp} | {camp['name']} |")
        lvl = new
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
