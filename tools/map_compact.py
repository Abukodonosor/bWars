"""Compact map specs (tools/expansion_specs.py, tools/biome_specs.py): faster, more dynamic maps.

Bases and expansions sit about 28% closer (every offset from the centre times `k`), the map shrinks
by a quarter, and plateaus shrink a little less than the offsets so mains keep room for a base and
the cliff ring still clears the natural. Ramp angles and widths, river and ridge widths and site
radii stay as they are: only distances shrink, so big units still fit every path.
"""

from __future__ import annotations

K = 0.72          # offsets from the centre
K_SIZE = 0.75     # map width and height
K_PLATEAU = 0.75  # plateau radius
K_POND = 0.85     # pond radius


def _even(v: float) -> int:
    return int(round(v / 2.0)) * 2


def compact(sp: dict) -> dict:
    k = sp.get("compact", K)
    p = lambda pt: (round(pt[0] * k, 2), round(pt[1] * k, 2))  # noqa: E731
    out = dict(sp)
    out["width"], out["height"] = _even(sp["width"] * K_SIZE), _even(sp["height"] * K_SIZE)
    out["sites"] = [(*p((dx, dy)), lid) for dx, dy, lid in sp["sites"]]
    out["plateaus"] = [(p(c), round(r * K_PLATEAU, 2), ramps) for c, r, ramps in sp.get("plateaus", [])]
    out["ponds"] = [(p(c), round(r * K_POND, 2)) for c, r in sp.get("ponds", [])]
    for key in ("ridges", "rivers", "bridges", "lanes", "burrows"):
        if key in sp:
            out[key] = [[p(pt) for pt in line] for line in sp[key]]
    return out
