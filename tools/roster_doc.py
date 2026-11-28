#!/usr/bin/env python3
"""Keeps the unit tables in docs/UNIT_ROSTER.md in step with data/.

    python3 tools/roster_doc.py          rewrite the numeric columns from data
    python3 tools/roster_doc.py --check  exit 1 when the doc and data disagree

Design columns (role, good against, bad against) are written by hand and kept;
every other column is derived from the unit, its mutation chain and its tier.
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOC = ROOT / "docs" / "UNIT_ROSTER.md"
DATA = ROOT / "data"
HEADER = ("| id | role | tier | building | source | cost | supply | time | hp | armor | attack | range | speed "
          "| abilities | good against | bad against |")
RULE = "|" + "---|" * 16
KEEP = {1: "role", 14: "good", 15: "bad"}


def load(kind: str) -> dict[str, dict]:
    out = {}
    for p in sorted((DATA / kind).rglob("*.json")):
        d = json.loads(p.read_text())
        out[d["id"]] = d
    return out


def num(v: float) -> str:
    return f"{v:g}"


class Roster:
    def __init__(self) -> None:
        self.units = load("units")
        self.muts = load("mutations")
        self.blds = load("buildings")

    def source(self, uid: str) -> tuple[dict | None, dict]:
        """The cheapest mutation producing `uid` and the unit's total cost."""
        u = self.units[uid]
        best, best_cost = None, dict(u.get("cost", {}))
        for mid in sorted(self.muts):
            m = self.muts[mid]
            # Fusions (inputs/outputs, no to_unit) are not in the roster tables.
            if m.get("to_unit") != uid or m.get("from_unit") not in self.units or m["from_unit"] == uid:
                continue
            _, base = self.source(m["from_unit"])
            c = {k: base.get(k, 0) + m["cost"].get(k, 0) + u.get("cost", {}).get(k, 0) for k in ("food", "minerals")}
            if best is None or sum(c.values()) < sum(best_cost.values()):
                best, best_cost = m, c
        return best, best_cost

    def row(self, uid: str, keep: dict[str, str]) -> str:
        u = self.units[uid]
        m, cost = self.source(uid)
        if m:
            building, src, time = m["building"], m["from_unit"], m["time"]
        else:
            building = next((b for b, d in sorted(self.blds.items()) if uid in d.get("produces", [])), "-")
            src, time = "-", u.get("build_time", 0)
        a = u.get("attack")
        if a:
            kind = a.get("kind", "melee")
            att = f"{kind} {a.get('damage_type', 'bite')} {num(a['dmg'])}/{num(a['cooldown'])}"
            for tag, mul in sorted(a.get("bonus_vs", {}).items()):
                att += f", x{num(mul / 100)} vs {tag}"
            if a.get("trajectory") in ("ballistic", "direct"):
                att += f", {a['trajectory']}"
            if a.get("splash_radius"):
                att += f", splash {num(a['splash_radius'])}"
                if a.get("splash_falloff", 100) < 100:
                    att += f" ({a['splash_falloff']}% at edge)"
            if "kamikaze" in u.get("tags", []):
                att += ", self-destructs"
            rng = f"{num(a['min_range'])}-{num(a['range'])}" if a.get("min_range") else num(a["range"])
        else:
            att, rng = "-", "-"
        cells = [uid, keep.get("role", ""), str(u.get("tier", 1)), building, src,
                 f"{cost.get('food', 0)}/{cost.get('minerals', 0)}", str(u.get("supply", 1)), num(time),
                 str(u["hp"]), f"{num(u['armor'])} ({u.get('armor_type', 'medium')})", att, rng, num(u["speed"]),
                 ", ".join(u.get("abilities", [])) or "-", keep.get("good", ""), keep.get("bad", "")]
        return "| " + " | ".join(cells) + " |"


def sections(text: str):
    for m in re.finditer(r"<!-- roster:(\w+):start -->\n(.*?)<!-- roster:\1:end -->", text, re.S):
        yield m


def render(text: str, roster: Roster) -> str:
    out, last = [], 0
    for m in sections(text):
        rows = []
        for line in m.group(2).splitlines():
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if len(cells) < 16 or cells[0] in ("id", "---") or set(cells[0]) <= {"-"}:
                continue
            if cells[0] not in roster.units:
                raise SystemExit(f"roster doc lists unknown unit {cells[0]!r}")
            rows.append(roster.row(cells[0], {v: cells[k] for k, v in KEEP.items()}))
        out.append(text[last:m.start(2)])
        out.append("\n".join([HEADER, RULE] + rows) + "\n")
        last = m.end(2)
    out.append(text[last:])
    return "".join(out)


def main() -> int:
    text = DOC.read_text()
    new = render(text, Roster())
    if "--check" in sys.argv:
        if new != text:
            print("docs/UNIT_ROSTER.md is out of date with data/: run python3 tools/roster_doc.py")
            return 1
        print("roster doc: ok")
        return 0
    DOC.write_text(new)
    return 0


if __name__ == "__main__":
    sys.exit(main())
