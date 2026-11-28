"""Ground reachability for tools/validate_maps.py: every start must be able to walk to every other.

Walks terrain cells 4 ways over terrain with ground pathing. Map tunnels
(burrow entrances) count as links, since a map may rely on them.
"""

from __future__ import annotations

B36 = "0123456789abcdefghijklmnopqrstuvwxyz"


def reach_errors(doc: dict) -> list[str]:
    w, h, cs = doc["width"], doc["height"], doc.get("cell_size", 2.0)
    ground = [["ground" in doc["terrain_types"][B36.index(c)]["pathing"] for c in row] for row in doc["terrain"]]
    # Blocking doodads are blocked cells in the sim (sim/terrain_grid.gd): centres inside the footprint.
    for d in doc.get("doodads", []):
        if d.get("blocking"):
            r = d.get("radius", 0.8 * d.get("scale", 1.0)) / cs
            px, py = d["x"] / cs, d["y"] / cs
            for y in range(max(0, int(py - r) - 1), min(h, int(py + r) + 2)):
                for x in range(max(0, int(px - r) - 1), min(w, int(px + r) + 2)):
                    if (x + 0.5 - px) ** 2 + (y + 0.5 - py) ** 2 <= r * r:
                        ground[y][x] = False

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
    return [f"$.start_locations: player {s['player']} cannot walk to player {starts[0]['player']}"
            for s in starts[1:] if cell(s) not in seen]
