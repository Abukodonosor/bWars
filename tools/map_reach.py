"""Ground reachability for tools/validate_maps.py: every start must be able to walk to every other.

Walks terrain cells 4 ways over terrain with ground pathing. Map tunnels
(burrow entrances) count as links, since a map may rely on them.
"""

from __future__ import annotations

B36 = "0123456789abcdefghijklmnopqrstuvwxyz"


def reach_errors(doc: dict) -> list[str]:
    w, h, cs = doc["width"], doc["height"], doc.get("cell_size", 2.0)
    ground = [["ground" in doc["terrain_types"][B36.index(c)]["pathing"] for c in row] for row in doc["terrain"]]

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
