#!/usr/bin/env python3
"""Item balance report: what each item's stats are worth against what it costs.

Usage:
    python3 tools/item_report.py [--data DIR] [--check]

The stat budget (value of one point of each stat and the cost multiplier per rarity) is the
table in docs/ITEMS.md. An item's value is the sum of its stat values plus the value of what its
ability does (ABILITY_VALUE below, priced by hand); its expected price is value x the rarity
multiplier, rounded to 5. --check exits 1 when an item's real cost is more than TOLERANCE_PCT
off its expected price, or its level is outside its rarity's band.
Stdlib only, like tools/validate.py.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent

# Value of one unit of each stat (resources, food and minerals count the same).
STAT_VALUE = {
    "strength": 30, "agility": 30, "intelligence": 30,  # 25 HP / 0.3 armor / 15 mana each, plus regen
    "damage": 20,
    "armor": 45,
    "hp": 1.2,
    "mana": 1.0,
    "hp_regen": 60,      # per HP/s
    "mana_regen": 90,    # per mana/s
    "move_speed": 300,   # per world unit/s (0.5 = 150)
    "attack_speed": 8,   # per percent
    "vision": 12,
    "aura_radius": 40,
}
# Rarer items are more stat-efficient: price = value x multiplier. Level band = hero levels.
RARITY = {
    "common": {"multiplier": 100, "levels": (1, 2)},
    "uncommon": {"multiplier": 95, "levels": (1, 3)},
    "rare": {"multiplier": 90, "levels": (1, 5)},
    "epic": {"multiplier": 85, "levels": (5, 7)},
    "relic": {"multiplier": 80, "levels": (7, 10)},
}
# What the granted ability, use or revive is worth (hand-priced; see docs/ITEMS.md).
ABILITY_VALUE = {
    "item_honeydew_drop": 40, "item_blood_vial": 60, "item_nectar_draught": 100, "item_dew_bead": 60,
    "item_wind_seed": 50, "item_homing_pheromone": 90, "item_moth_dust": 90,
    "item_brawn_bark": 150, "item_swiftleaf_scroll": 150, "item_moonpetal_scroll": 150,
    "item_ancient_molt": 500, "item_royal_jelly": 500, "item_cicada_shell": 550,
    "item_acid_gland": 60, "item_venom_fang": 80, "item_scorpion_tail": 200,
    "item_chirp_whistle": 90, "item_firefly_lantern": 70, "item_pollen_charm": 200,
    "item_acid_orb": 320, "item_web_wand": 140, "item_heal_pulse_charm": 330, "item_storm_wing": 420,
    "item_ember_seed": 220, "item_hoarfrost_bead": 330, "item_mantis_totem": 420, "item_carapace_idol": 480,
    "item_thunderbug_jar": 600, "item_silk_spool": 100, "item_moonmoth_lamp": 380, "item_nettle_crown": 420,
}
TOLERANCE_PCT = 10


def stat_value(stats: dict) -> float:
    return sum(STAT_VALUE[k] * v for k, v in stats.items())


def price(value: float, rarity: str) -> int:
    return max(5, int(round(value * RARITY[rarity]["multiplier"] / 100 / 5)) * 5)


def load_items(data_dir: Path) -> list[dict]:
    items = []
    for path in sorted((data_dir / "items").glob("*.json")):
        obj = json.loads(path.read_text(encoding="utf-8"))
        items.extend(obj if isinstance(obj, list) else [obj])
    return items


def report(items: list[dict]) -> tuple[list[str], list[str]]:
    lines = [f"{'item':28} {'rarity':9} {'lvl':>3} {'value':>6} {'expect':>6} {'cost':>6} {'eff%':>5}"]
    problems = []
    for it in sorted(items, key=lambda i: (list(RARITY).index(i["rarity"]), i["id"])):
        value = stat_value(it.get("stats", {})) + ABILITY_VALUE.get(it["id"], 0)
        expect = price(value, it["rarity"])
        cost = sum(it["cost"].values())
        eff = round(100 * value / cost) if cost else 0
        lines.append(f"{it['id']:28} {it['rarity']:9} {it['level']:>3} {value:>6.0f} {expect:>6} {cost:>6} {eff:>5}")
        if abs(cost - expect) * 100 > expect * TOLERANCE_PCT:
            problems.append(f"{it['id']}: costs {cost}, budget says {expect}")
        lo, hi = RARITY[it["rarity"]]["levels"]
        if not lo <= it["level"] <= hi:
            problems.append(f"{it['id']}: level {it['level']} outside the {it['rarity']} band {lo}-{hi}")
    return lines, problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--data", type=Path, default=REPO_ROOT / "data")
    parser.add_argument("--check", action="store_true", help="exit 1 when an item is off budget")
    args = parser.parse_args(argv)
    lines, problems = report(load_items(args.data))
    print("\n".join(lines))
    for p in problems:
        print(f"off budget: {p}")
    return 1 if args.check and problems else 0


if __name__ == "__main__":
    sys.exit(main())
