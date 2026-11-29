#!/usr/bin/env python3
"""Generate the biome maps (desert, dunes, canyon, swamp, fungal grove, crystal flats).

Usage:
    python3 tools/gen_biome_map.py [--check] [--only ID]

Same layout approach and fairness checks as tools/gen_expansion_map.py (symmetric terrain and props,
3-cell-wide paths, equal site distances, the natural nearest); specs in tools/biome_specs.py, ground
layers in biome_ground.py, table-driven prop clusters in biome_props.py. Seeded, deterministic,
stdlib only. --check exits 1 if a file on disk is stale. Validate with tools/validate_maps.py.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import expansion_sites as sitemod  # noqa: E402
from biome_specs import MAPS  # noqa: E402
from gen_expansion_map import build  # noqa: E402
from gen_grand_meadow import load_presets, load_unit_radii  # noqa: E402
from map_json import dumps  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parent.parent


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--check", action="store_true", help="exit 1 if a map on disk is out of date")
    ap.add_argument("--only", help="generate one map id")
    args = ap.parse_args()
    layouts, presets, radii = sitemod.load_layouts(), load_presets(), load_unit_radii()
    stale = 0
    for sp in MAPS:
        if args.only and sp["id"] != args.only:
            continue
        doc = build(sp, layouts, presets, radii)
        text = dumps(doc)
        path = REPO_ROOT / "maps" / f"{sp['id']}.json"
        if args.check:
            if not path.exists() or path.read_text(encoding="utf-8") != text:
                print(f"stale: {path.relative_to(REPO_ROOT)}")
                stale += 1
            continue
        path.write_text(text, encoding="utf-8")
        dd = doc["doodads"]
        print(f"wrote {path.relative_to(REPO_ROOT)}: {sp['players']}p, {len(doc['expansion_sites'])} sites, "
              f"{len(dd)} props ({sum(1 for d in dd if d.get('blocking'))} blocking)")
    return 1 if stale else 0


if __name__ == "__main__":
    sys.exit(main())
