"""Reads the client's data tables for the map generators (stdlib only).

client/scripts/props/prop_table.gd and client/scripts/map_theme/ground_layers.gd keep their tables
as strict JSON between "# BEGIN TABLE" and "# END TABLE", so the client and the generator share one
source of truth (prop ids, footprints, tags; ground layer colours and sim rules).
"""

from __future__ import annotations

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROPS = ROOT / "client" / "scripts" / "props" / "prop_table.gd"
LAYERS = ROOT / "client" / "scripts" / "map_theme" / "ground_layers.gd"


def _table(path: Path) -> dict:
    text = path.read_text(encoding="utf-8")
    body = text.split("# BEGIN TABLE", 1)[1].split("# END TABLE", 1)[0]
    body = re.sub(r"^\s*const \w+ := ", "", body.strip())
    return json.loads(body)


def props() -> dict:
    return _table(PROPS)


def layers() -> dict:
    return _table(LAYERS)


def terrain_types(ids: list[str], base: list[dict]) -> list[dict]:
    """base (the generator's own list, codes fixed) plus the named ground layers as map terrain types."""
    out = [dict(t) for t in base]
    have = {t["id"] for t in out}
    table = layers()
    for lid in ids:
        if lid in have:
            continue
        L = table[lid]
        out.append({"id": lid, "name": L["name"], "color": L["color"], "pathing": ["ground", "air"],
                    "speed": L["speed"], "buildable": L["buildable"], "diggable": L["diggable"]})
        have.add(lid)
    return out
