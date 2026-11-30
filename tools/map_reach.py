"""Ground reachability for tools/validate_maps.py: the walkable graph with every blocking footprint.

Walks terrain cells 4 ways over terrain with ground pathing, with the cells under blocking props
removed exactly as sim/terrain_grid.gd does (circles of "footprint", else "radius", else 0.8 x
scale). Map tunnels (burrow entrances) count as links, since a map may rely on them. Every start
must reach start 0, and so must every expansion site and objective spot (big props wall the maps,
so a wall that seals off a base is a map error).
"""

from __future__ import annotations

B36 = "0123456789abcdefghijklmnopqrstuvwxyz"


def circles(d: dict) -> list:
    """A blocking doodad's footprint as [(x, y, r)] in world units."""
    foot = d.get("footprint")
    if foot:
        return [(float(c[0]), float(c[1]), float(c[2])) for c in foot]
    return [(d["x"], d["y"], d.get("radius", 0.8 * d.get("scale", 1.0)))]


def walkable(doc: dict) -> list:
    w, h, cs = doc["width"], doc["height"], doc.get("cell_size", 2.0)
    ground = [["ground" in doc["terrain_types"][B36.index(c)]["pathing"] for c in row] for row in doc["terrain"]]
    for d in doc.get("doodads", []):
        if not d.get("blocking"):
            continue
        for cx, cy, cr in circles(d):
            r, px, py = cr / cs, cx / cs, cy / cs
            for y in range(max(0, int(py - r) - 1), min(h, int(py + r) + 2)):
                for x in range(max(0, int(px - r) - 1), min(w, int(px + r) + 2)):
                    if (x + 0.5 - px) ** 2 + (y + 0.5 - py) ** 2 <= r * r:
                        ground[y][x] = False
    return ground


def reach_errors(doc: dict) -> list[str]:
    w, h, cs = doc["width"], doc["height"], doc.get("cell_size", 2.0)
    ground = walkable(doc)

    def cell(o: dict) -> tuple[int, int]:
        return min(int(o["x"] / cs), w - 1), min(int(o["y"] / cs), h - 1)

    links: dict[tuple, list] = {}
    by_id = {b["id"]: b for b in doc.get("buildings", [])}
    for b in by_id.values():
        if b.get("linked_to") in by_id:
            links.setdefault(cell(b), []).append(cell(by_id[b["linked_to"]]))
    starts = doc.get("start_locations", [])
    if not starts:
        return []
    first = cell(starts[0])
    seen, todo = {first}, [first]
    while todo:
        x, y = todo.pop()
        for n in [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)] + links.get((x, y), []):
            if n not in seen and 0 <= n[0] < w and 0 <= n[1] < h and ground[n[1]][n[0]]:
                seen.add(n)
                todo.append(n)
    errors = [f"$.start_locations: player {s['player']} cannot walk to player {starts[0]['player']}"
              for s in starts[1:] if cell(s) not in seen]
    for key in ("expansion_sites", "objective_sites"):
        for o in doc.get(key, []):
            x, y = cell(o)
            if not any((a, b) in seen for a in (x - 1, x, x + 1) for b in (y - 1, y, y + 1)):
                errors.append(f"$.{key}: {o['id']} cannot be reached on foot from player {starts[0]['player']}")
    return errors
