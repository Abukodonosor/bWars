#!/usr/bin/env python3
"""Player guide: what every building is for, per race, into docs/BUILDINGS.md.

Writes the section between the GUIDE markers of docs/BUILDINGS.md (the rest of
the file is the hand-written design catalog and stays as it is): for every
race (and the neutral map buildings) a table of name, id, tag, the one-line
purpose and the cost.

The purpose sentence mirrors client/scripts/ui/building_purpose.gd (the build
tooltip and the selection panel show the same text) and the tag mirrors
card_tags.gd; client/tests/test_building_purpose.gd fails if the two drift.

Usage: python3 tools/building_guide.py          write the section
       python3 tools/building_guide.py --check  exit 1 if it is out of date
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
DOC = ROOT / "docs" / "BUILDINGS.md"
BEGIN = "<!-- building_guide:begin (python3 tools/building_guide.py) -->"
END = "<!-- building_guide:end -->"
LIST = 3
ANY_UNIT = "*"
ROLE_TAGS = {"supply": "SUPL", "economy": "ECO", "mutation": "MUT", "base": "BASE", "defense": "DEF",
             "upgrade": "UPG", "utility": "UTL"}


def _load(*dirs: str) -> dict[str, dict]:
    out: dict[str, dict] = {}
    for d in dirs:
        for f in sorted((DATA / d).rglob("*.json")):
            v = json.loads(f.read_text())
            for item in v if isinstance(v, list) else [v]:
                if isinstance(item, dict) and "id" in item:
                    out[item["id"]] = item
    return out


def load() -> dict:
    return {"buildings": _load("buildings", "neutral/buildings"), "units": _load("units", "neutral/units"),
            "heroes": _load("heroes"), "mutations": _load("mutations"), "upgrades": _load("upgrades")}


def _list(names: list[str]) -> str:
    if not names:
        return ""
    if len(names) == 1:
        return names[0]
    if len(names) <= LIST:
        return ", ".join(names[:-1]) + " and " + names[-1]
    return ", ".join(names[:LIST]) + f" and {len(names) - LIST} more"


def _unit(d: dict, uid: str) -> str:
    u = d["units"].get(uid)
    if u is not None:
        return u.get("name", uid)
    return "any unit" if uid in (ANY_UNIT, "") else uid.replace("_", " ")


def _mutation(d: dict, m: dict) -> tuple[str, str]:
    inputs = m.get("inputs") or ([{"match": m["from_unit"], "count": 1}] if m.get("from_unit") else [])
    ins = []
    for i in inputs:
        n = int(i.get("count", 1))
        ins.append((f"{n} " if n > 1 else "") + _unit(d, str(i.get("match", ""))))
    if not ins:
        ins.append(_unit(d, m.get("from_unit", "")))
    to = m.get("to_unit") or ((m.get("outputs") or [{}])[0].get("unit", ""))
    return " + ".join(ins), _unit(d, to) if to else "a stronger form"


def _is_hero(d: dict, uid: str) -> bool:
    return uid in d["heroes"] or uid.startswith("hero_")


def clauses(d: dict, b: dict) -> list[str]:
    if b.get("purpose"):
        return [b["purpose"]]
    out: list[str] = []
    tags = b.get("tags", [])
    heroes = "altar" in tags or "tavern" in tags
    trains = []
    for u in b.get("produces", []):
        if _is_hero(d, u):
            heroes = True
        elif u in d["units"]:
            trains.append(d["units"][u]["name"])
    if heroes:
        out.append("summons and revives heroes")
    if trains:
        out.append("trains " + _list(trains))
    by_input: dict[str, list[str]] = {}
    for mid in sorted(k for k, m in d["mutations"].items() if m.get("building") == b["id"]):
        src, dst = _mutation(d, d["mutations"][mid])
        by_input.setdefault(src, []).append(dst)
    if by_input:
        out.append("mutates " + _list([f"{k} into {' or '.join(v)}" for k, v in by_input.items()]))
    lines = [str(u.get("name", uid)) for uid, u in sorted(d["upgrades"].items())
             if str(u.get("researched_at", "")) == b["id"]]
    if lines:
        out.append("researches " + _list(lines))
    if int(b.get("supply", 0)) > 0:
        out.append(f"+{int(b['supply'])} supply")
    if "dropoff" in tags:
        out.append("takes in food and minerals")
    inc = [f"{int(b['income'][r])} {r}" for r in ("food", "minerals") if int(b.get("income", {}).get(r, 0)) > 0]
    if inc:
        out.append(f"makes {' and '.join(inc)} per minute")
    if isinstance(b.get("attack"), dict):
        out.append("attacks enemies in range")
    if "wall" in tags:
        out.append("blocks enemy paths")
    if isinstance(b.get("tunnel"), dict):
        out.append("moves ground units through linked tunnels")
    return out


def sentence(d: dict, b: dict) -> str:
    unlocks = _list([o["name"] for oid, o in sorted(d["buildings"].items())
                     if o.get("faction") == b.get("faction") and b["id"] in o.get("requires", [])])
    text = ", ".join(clauses(d, b))
    if unlocks:
        text += ("; " if text else "") + "unlocks " + unlocks
    return text[0].upper() + text[1:] + "." if text else ""


def tag(d: dict, b: dict) -> str:
    tags = b.get("tags", [])
    if b.get("role") == "base" or int(b.get("base_tier", 0)) > 0:
        return "BASE"
    if "altar" in tags or "tavern" in tags or any(_is_hero(d, u) for u in b.get("produces", [])):
        return "HERO"
    if b.get("role") in ROLE_TAGS:
        return ROLE_TAGS[b["role"]]
    return "ECO" if b.get("income") else ("SUPL" if int(b.get("supply", 0)) > 0 else "UTL")


def _cost(b: dict) -> str:
    c = b.get("cost", {})
    parts = [f"{c[r]} {r}" for r in sorted(c) if c[r]]
    return ", ".join(parts) if parts else "free"


def section(d: dict) -> str:
    out = [BEGIN, "", "## What each building is for", "",
           "Generated from data; the same sentence is the build tooltip and the selection panel's line.",
           "Do not edit by hand: change data (or a building's `purpose`) and run the tool.", ""]
    by_faction: dict[str, list[dict]] = {}
    for b in d["buildings"].values():
        by_faction.setdefault(b.get("faction") or "neutral", []).append(b)
    for fac in sorted(by_faction):
        out += [f"### {fac.capitalize()}", "", "| Building | Id | Tag | What it does | Cost |", "|---|---|---|---|---|"]
        for b in sorted(by_faction[fac], key=lambda x: (x.get("name", ""), x["id"])):
            out.append(f"| {b.get('name', b['id'])} | `{b['id']}` | {tag(d, b)} | {sentence(d, b)} | {_cost(b)} |")
        out.append("")
    out.append(END)
    return "\n".join(out)


def render(doc: str, d: dict) -> str:
    new = section(d)
    if BEGIN in doc and END in doc:
        head = doc[:doc.index(BEGIN)]
        tail = doc[doc.index(END) + len(END):]
        return head + new + tail
    return doc.rstrip("\n") + "\n\n" + new + "\n"


def main() -> int:
    doc = DOC.read_text()
    out = render(doc, load())
    if "--check" in sys.argv:
        if out != doc:
            print("docs/BUILDINGS.md building guide is out of date: run python3 tools/building_guide.py")
            return 1
        print("building guide: up to date")
        return 0
    DOC.write_text(out)
    print(f"building guide: wrote {DOC.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
