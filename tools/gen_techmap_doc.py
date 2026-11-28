#!/usr/bin/env python3
"""Generate docs/TECH_MAP_<race>.md: each race's tech map as a short text tree.

Usage:
    python3 tools/gen_techmap_doc.py [--data DIR] [--check]

Mirrors client/scripts/techmap/graph_model.gd on the raw JSON: worker ->
buildings -> mutation steps -> units -> capital and heroes, per species.
Deterministic (sorted ids, no timestamps). --check exits 1 when a doc is stale.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
RACES = {"ants": "TECH_MAP_ants.md", "spiders": "TECH_MAP_spiders.md", "termites": "TECH_MAP_termites.md",
         "centipedes": "TECH_MAP_centipedes.md", "wasps": "TECH_MAP_wasps.md"}
ROLE_ORDER = ["base", "economy", "supply", "mutation", "upgrade", "defense", "utility"]
PLANNED = ["Carapace Armor (+1 armor)", "Sharpened Mandibles (+10% damage)", "Swift Legs (+10% speed)"]


def read_dir(path: Path) -> dict[str, dict]:
    out = {}
    for f in sorted(path.rglob("*.json")):
        d = json.loads(f.read_text())
        if isinstance(d, dict) and "id" in d:
            out[d["id"]] = d
    return out


def cost(c: dict) -> str:
    parts = [f"{c[r]} {r}" for r in ("food", "minerals") if c.get(r, 0)]
    return " ".join(parts) or "free"


def workers(b: dict) -> str:
    n = b.get("build", {}).get("workers_required", 1)
    return f"{n} worker" + ("" if n == 1 else "s")


class Race:
    def __init__(self, data: Path, faction: str, species: dict | None):
        self.f = json.loads((data / "factions" / f"{faction}.json").read_text())
        self.units = read_dir(data / "units")
        self.heroes = read_dir(data / "heroes")
        add = (species or {}).get("add", {})
        rem = (species or {}).get("remove", {})
        self.removed = {i for v in rem.values() for i in v}
        self.added = {i for v in add.values() for i in v}
        self.species_only = set()
        for sp in read_dir(data / "factions" / "species").values():
            for v in sp.get("add", {}).values():
                self.species_only.update(v)
        self.buildings = {k: b for k, b in read_dir(data / "buildings").items()
                          if b.get("faction") == faction and self.ok(k)}
        self.overrides = (species or {}).get("override", {}).get("buildings", {})
        self.muts = {k: m for k, m in read_dir(data / "mutations").items()
                     if m.get("building") in self.buildings and self.ok(k) and self.ok(m.get("to_unit", ""))}

    def ok(self, cid: str) -> bool:
        if cid in self.removed:
            return False
        return cid not in self.species_only or cid in self.added

    def name(self, cid: str) -> str:
        for table in (self.buildings, self.units, self.heroes):
            if cid in table:
                return table[cid].get("name", cid)
        return cid

    def requires(self, bid: str) -> list[str]:
        return self.overrides.get(bid, {}).get("requires", self.buildings[bid].get("requires", []))

    def lines(self) -> list[str]:
        w = self.f["worker"]
        out = [f"- **{self.name(w)}** (worker) builds:"]
        bids = sorted(self.buildings, key=lambda b: (ROLE_ORDER.index(self.buildings[b].get("role", "utility"))
                                                     if self.buildings[b].get("role") in ROLE_ORDER else 99,
                                                     self.buildings[b].get("tier", 1), b))
        for bid in bids:
            b = self.buildings[bid]
            req = self.requires(bid)
            req_t = f", requires {', '.join(self.name(r) for r in req)}" if req else ""
            out.append(f"  - **{b['name']}** T{b.get('tier', 1)} {b.get('role', '')}: {cost(b.get('cost', {}))}, "
                       f"{b.get('build', {}).get('time', 0)}s, {workers(b)}{req_t}")
            for u in b.get("produces", []):
                if u in self.heroes:
                    out.append(f"    - hires hero **{self.heroes[u].get('name', u)}**")
                elif self.ok(u):
                    out.append(f"    - trains **{self.name(u)}**")
            for mid in sorted(m for m in self.muts if self.muts[m]["building"] == bid):
                out.append("    - " + self.step(self.muts[mid]))
            if b.get("role") == "upgrade":
                for p in PLANNED:
                    out.append(f"    - upgrade (planned): {p}")
        return out

    def step(self, m: dict) -> str:
        src = m.get("from_unit") or "+".join(f"{i.get('count', 1)} {i['match']}" for i in m.get("inputs", []))
        req = [r for r in m.get("requires", []) if r != m["building"]]
        req_t = f", requires {', '.join(self.name(r) for r in req)}" if req else ""
        dst = m.get("to_unit") or m["outputs"][0]["unit"]
        line = f"{self.name(src)} -> **{self.name(dst)}**: {cost(m.get('cost', {}))}, {m.get('time', 0)}s{req_t}"
        # A pupa (sim/metamorphosis.gd) then opens into its adult on its own.
        meta = self.units.get(dst, {}).get("metamorphosis")
        if meta:
            line += f"; the pupa opens after {meta['time']}s into **{self.name(meta['into'])}**"
        return line


def render(data: Path, faction: str) -> str:
    f = json.loads((data / "factions" / f"{faction}.json").read_text())
    species = [s for s in read_dir(data / "factions" / "species").values() if s.get("faction") == faction]
    out = [f"# Tech map: {f['name']}", "",
           "Generated by `tools/gen_techmap_doc.py` from data/ (do not edit by hand). In game: Shift+T or the Tech",
           "button; in the main menu: Race Tech Map. Format: cost, build or mutation time, requirements.", ""]
    for sp in sorted(species, key=lambda s: s["id"]) or [None]:
        if sp is not None:
            out += [f"## {sp['name']}", "", sp.get("description", ""), ""]
        out += Race(data, faction, sp).lines() + [""]
    return "\n".join(out).rstrip() + "\n"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", type=Path, default=REPO / "data")
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    stale = False
    for faction, fname in RACES.items():
        path = REPO / "docs" / fname
        text = render(args.data, faction)
        if args.check:
            stale |= not path.exists() or path.read_text() != text
        else:
            path.write_text(text)
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main())
