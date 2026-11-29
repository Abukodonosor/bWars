#!/usr/bin/env python3
"""Hero house roles: list heroes without a hero_role and propose one.

    python3 tools/hero_roles.py            list heroes missing a role, with the proposal
    python3 tools/hero_roles.py --apply    write the proposals (only hero_role and role_text)
    python3 tools/hero_roles.py --check    exit 1 if a hero lacks a role or a race's
                                           altar has no eco hero or only one role

Proposal, first match wins: eco (an aura or ability with gather / build stats,
or harvest and supply kits), builder (architects and masons), summoner (a
regular ability summons or lays eggs), support (two or more healing
abilities), tank (a taunt, or a Strength hero with an armor aura), assassin
(Agility with stealth, dash or burrow), caster (Intelligence), else fighter.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
ROLES = ("eco", "tank", "fighter", "assassin", "support", "caster", "summoner", "builder")
TEXT = {
    "eco": "Speeds the economy: gathering, building and new colonies.",
    "builder": "Raises and mends the colony's buildings and defences.",
    "summoner": "Fights with a brood: summons and eggs swell the army.",
    "support": "Keeps the army alive with heals and protective auras.",
    "tank": "Holds the front: draws fire and shields the line.",
    "assassin": "Strikes fast from hiding and picks off key targets.",
    "caster": "Turns fights with area spells and control.",
    "fighter": "Frontline damage that lifts the troops around it.",
}


def _json(p: Path) -> dict:
    return json.loads(p.read_text(encoding="utf-8"))


def _abilities() -> dict[str, dict]:
    return {d["id"]: d for d in (_json(p) for p in sorted((DATA / "abilities").glob("*.json")))}


def _types(a: dict | None) -> list[str]:
    return [e.get("type", "") for e in (a or {}).get("effects", [])]


def _stats(a: dict | None) -> list[str]:
    return [e.get("stat", "") for e in (a or {}).get("effects", []) if e.get("type") == "stat_mod"]


def propose(h: dict, ab: dict[str, dict]) -> str:
    own = [ab.get(x) for x in h.get("abilities", [])]
    aura = ab.get(h.get("aura", ""))
    words = " ".join([h["id"]] + h.get("abilities", []) + [h.get("aura", "")])
    primary = h.get("attributes", {}).get("primary", "")
    if any(s in ("gather", "build") for a in own + [aura] for s in _stats(a)) \
            or any(w in words for w in ("harvest", "supply", "provision", "quartermaster", "forager")):
        return "eco"
    if any(w in words for w in ("architect", "mason")):
        return "builder"
    if any(t in ("summon", "spawn_eggs") for a in own if a and not a.get("ultimate") for t in _types(a)):
        return "summoner"
    if sum(1 for a in own if any(t in ("heal", "hot", "heal_zone") for t in _types(a))) >= 2:
        return "support"
    if any("taunt" in _types(a) for a in own) or (primary == "str" and "armor" in _stats(aura)):
        return "tank"
    if primary == "agi" and any(t in ("stealth", "dash", "burrow") for a in own for t in _types(a)):
        return "assassin"
    return "caster" if primary == "int" else "fighter"


def _write_role(p: Path, role: str) -> None:
    d = _json(p)
    out = {}
    for k, v in d.items():
        out[k] = v
        if k == "tooltip":
            out["hero_role"] = role
            out["role_text"] = TEXT[role]
    if "hero_role" not in out:
        out["hero_role"], out["role_text"] = role, TEXT[role]
    p.write_text(json.dumps(out, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def altar_roles(heroes: dict[str, dict]) -> dict[str, list[str]]:
    out = {}
    for p in sorted((DATA / "buildings").glob("*/*.json")):
        b = _json(p)
        if "altar" in b.get("tags", []) and b.get("faction") != "neutral":
            out[b["faction"]] = [heroes[x].get("hero_role", "?") for x in b.get("produces", []) if x in heroes]
    return out


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--check", action="store_true")
    a = ap.parse_args(argv)
    ab = _abilities()
    paths = sorted((DATA / "heroes").glob("*.json"))
    missing = [(p, _json(p)) for p in paths if "hero_role" not in _json(p)]
    for p, h in missing:
        role = propose(h, ab)
        print(f"{h['id']:36s} {role:9s} {TEXT[role]}")
        if a.apply:
            _write_role(p, role)
    heroes = {h["id"]: h for h in (_json(p) for p in paths)}
    errors = [f"{h} has no hero_role" for h in heroes if "hero_role" not in heroes[h]]
    for race, roles in altar_roles(heroes).items():
        print(f"{race:11s} altar: {', '.join(roles)}")
        if "eco" not in roles:
            errors.append(f"{race}: no eco hero at the altar")
        if len(set(roles)) < 2:
            errors.append(f"{race}: every altar hero has the same role")
    if a.check and errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
