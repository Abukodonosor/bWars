"""Combo kit checks for tools/validate.py (docs/COMBOS.md): burning zones, zone
blocks on units, and the combo guide (data/combos) whose every step must name a
real unit of the combo's race and, when given, one of that unit's abilities."""

from __future__ import annotations

COMBO_RACES = ("ants", "spiders", "termites", "centipedes", "wasps", "parasites")
MIN_COMBOS_PER_RACE = 3


def check_unit_zone(chk, ent) -> None:
    zone = ent.obj.get("zone")
    if not isinstance(zone, dict):
        return
    if "burn_zone" in zone:
        chk.ref(ent, "zone.burn_zone", "burn_zone", zone["burn_zone"])
    if zone.get("flammable") and "burn_zone" not in zone:
        chk.error(ent, "zone: a flammable zone needs a burn_zone")
    if "ground_effect" not in ent.obj.get("tags", []):
        chk.error(ent, "zone: only ground_effect units are zones")


def check_combo_guide(chk, ent) -> None:
    race = ent.obj["race"]
    chk.ref(ent, "race", "faction", race)
    for i, step in enumerate(ent.obj["steps"]):
        unit = chk.ref(ent, f"steps[{i}].unit", "unit", step["unit"])
        if unit is None:
            continue
        if unit.obj.get("faction") != race:
            chk.error(ent, f"steps[{i}].unit: {step['unit']!r} is not a {race} unit")
        ab = step.get("ability")
        if ab is None:
            continue
        if chk.ref(ent, f"steps[{i}].ability", "ability", ab) is None:
            continue
        if ab not in unit.obj.get("abilities", []):
            chk.error(ent, f"steps[{i}].ability: {step['unit']!r} does not have {ab!r}")
    for name in ("description", "result", "counter"):
        if not ent.obj[name].strip():
            chk.error(ent, f"{name}: needs player text")


def check_combo_counts(chk) -> None:
    """Each playable race in the pack has its combos. A pack with no combo guide
    at all (a mod, a test pack) is not held to the shipped game's count."""
    if not chk.index["combo_guide"]:
        return
    per_race: dict[str, int] = {r: 0 for r in COMBO_RACES if r in chk.index["faction"]}
    for ent in chk.index["combo_guide"].values():
        race = ent.obj.get("race")
        if race in per_race:
            per_race[race] += 1
    for race, n in per_race.items():
        if n < MIN_COMBOS_PER_RACE:
            chk.report.errors.append(f"data/combos: {race} has {n} combos, needs at least {MIN_COMBOS_PER_RACE}")
