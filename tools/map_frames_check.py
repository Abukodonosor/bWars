"""Frame and objective-site checks for tools/validate_maps.py (docs/MAPS.md, schema frames / objective_sites).

Frames are soft ground guides, visual only: the sim never reads them, so units walk across every
frame. These checks keep them drawable: points inside the map, enough points per type (a label
has one point and a name, a zone is a polygon of 3+ points, the rest are polylines of 2+), and
objective sites on free ground, outside colony rings and not under a blocking prop.
"""

from __future__ import annotations

import math

MIN_POINTS = {"rim": 2, "ridge": 2, "track": 2, "slope": 2, "zone": 3, "label": 1}


def frame_errors(doc: dict) -> list[str]:
    errors = []
    sx = doc["width"] * doc.get("cell_size", 2.0)
    sy = doc["height"] * doc.get("cell_size", 2.0)
    for i, f in enumerate(doc.get("frames", [])):
        where = f"$.frames[{i}]"
        need = MIN_POINTS[f["type"]]
        if len(f["points"]) < need:
            errors.append(f"{where}: a {f['type']} needs at least {need} point(s)")
        if f["type"] == "label" and not f.get("name"):
            errors.append(f"{where}: a label needs a name")
        if any(not (0 <= x <= sx and 0 <= y <= sy) for x, y in f["points"]):
            errors.append(f"{where}: a point is outside the map")
    sites = doc.get("expansion_sites", [])
    for i, o in enumerate(doc.get("objective_sites", [])):
        where = f"$.objective_sites[{i}]"
        for s in sites:
            if math.dist((s["x"], s["y"]), (o["x"], o["y"])) < s["radius"]:
                errors.append(f"{where}: inside the colony ring of site {s['id']}")
        for d in doc.get("doodads", []):
            r = d.get("radius", 0.8 * d.get("scale", 1.0))
            if d.get("blocking") and math.dist((d["x"], d["y"]), (o["x"], o["y"])) < r + 1.0:
                errors.append(f"{where}: under blocking doodad {d['id']}")
    return errors
