"""Frames: soft, organic ground guides for the expansion and biome maps (schema `frames`, docs/MAPS.md).

Painted by client/scripts/terrain_frames and drawn as thin minimap lines. Visual only: the sim never
reads them, so units walk across every frame; only blocking props and blocked terrain stop them.
- rim, ridge: no longer written. Plateau rims and ridge bands read as a sci-fi high-ground look;
         big props wall the maps instead (tools/prop_walls.py)
- slope: a soft fallen-log (or root) guide through each base enclosure opening
- track: worn beetle tracks on the shortest big-unit walking route from each site to its two nearest
         sites and from each tunnel end to its site
- zone:  a moss, grass, sand or dry-earth patch round each base area, so you see where it ends
- label: region names for the minimap (mains, gold patches, the centre)
Slopes and zones are sampled symmetrically about their own axis, and each track is computed once
per orbit and stamped by the symmetry group, so the frames are exactly as symmetric as the map.
"""

from __future__ import annotations

import math

from expansion_field import RAMP_LEN
from expansion_sites import snap

SLOPES = {"desert": "roots", "canyon": "roots", "flats": "roots"}
TRACKS = {"desert": "sand", "canyon": "sand"}
ZONES = {"desert": ("dry", "sand"), "canyon": ("dry", "sand"), "flats": ("moss", "dry"), "grove": ("moss", "moss")}
CENTRE_NAME = {"meadow": "Old Stump", "swamp": "Old Stump", "grove": "Seed Crown", "flats": "Seed Crown",
               "desert": "The Ruins", "canyon": "The Ruins"}
COMPASS = ["East", "South-east", "South", "South-west", "West", "North-west", "North", "North-east"]
ORDER = {"zone": 0, "track": 1, "slope": 2, "rim": 3, "ridge": 4, "label": 5}


def _w(p, cs: float) -> list:
    return [round(p[0] * cs, 1), round(p[1] * cs, 1)]


def _ring(c, r: float, a0: float, n: int, wobble: float = 0.0) -> list:
    """n points round c, symmetric about the axis a0 (and its images under the group)."""
    return [(c[0] + r * (1 + wobble * math.cos(3 * t)) * math.cos(a0 + t), c[1] + r * (1 + wobble * math.cos(3 * t)) * math.sin(a0 + t))
            for t in (2 * math.pi * k / n for k in range(n))]


def _plateau_copies(g, sp) -> list:
    """[(centre, [(ramp angle rad, width)])] per distinct plateau copy, ramps merged where copies overlap."""
    c0 = (g.w / 2, g.h / 2)
    out: dict = {}
    for centre, r, ramps in sp.get("plateaus", []):
        c = snap(c0, *centre)
        for m in g.g:
            p = g.apply(m, *c)
            key = (round(p[0], 2), round(p[1], 2), r)
            out.setdefault(key, (p, r, set()))[2].update((round(math.radians(g.turn(m, a)) % (2 * math.pi), 4), wd)
                                                        for a, wd in ramps)
    return [(p, r, sorted(rs)) for p, r, rs in out.values()]


def _slopes(g, sp, theme: str, cs: float) -> list:
    """A soft log (or root) guide through each enclosure opening (the old ramps)."""
    frames = []
    for c, r, ramps in _plateau_copies(g, sp):
        for a, wd in ramps:
            p0 = (c[0] + (r - 1.5) * math.cos(a), c[1] + (r - 1.5) * math.sin(a))
            p1 = (c[0] + (r + RAMP_LEN + 1.5) * math.cos(a), c[1] + (r + RAMP_LEN + 1.5) * math.sin(a))
            frames.append({"type": "slope", "style": SLOPES.get(theme, "log"), "width": round(wd * cs, 1),
                           "points": [_w(p0, cs), _w(p1, cs)]})
    return frames


def _route(g, dist: dict, b) -> list:
    """Cells from b back to the BFS source, preferring straight steps."""
    cur = (int(b[0]), int(b[1]))
    if cur not in dist:
        return []
    out = [cur]
    while dist[cur] > 0:
        x, y = cur
        cur = next(n for n in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1), (x + 1, y + 1), (x - 1, y - 1),
                               (x + 1, y - 1), (x - 1, y + 1)) if dist.get(n) == dist[cur] - 1)
        out.append(cur)
    return [(x + 0.5, y + 0.5) for x, y in reversed(out)]


def _smooth(pts: list) -> list:
    pts = pts[::3] + ([pts[-1]] if (len(pts) - 1) % 3 else [])
    for _ in range(2):
        nxt = [pts[0]]
        for a, b in zip(pts, pts[1:]):
            nxt += [(0.75 * a[0] + 0.25 * b[0], 0.75 * a[1] + 0.25 * b[1]), (0.25 * a[0] + 0.75 * b[0], 0.25 * a[1] + 0.75 * b[1])]
        pts = nxt + [pts[-1]]
    return pts


def _tracks(g, sites: list, burrows: list, theme: str, cs: float) -> list:
    pts = [(s["x"], s["y"]) for s in sites]
    pairs = []
    for i, p in enumerate(pts):
        for j in sorted(range(len(pts)), key=lambda j: (math.dist(p, pts[j]), j))[1:3]:
            pairs.append((p, pts[j], sites[i]["radius"] / cs + 1, sites[j]["radius"] / cs + 1,
                          3.4 if {sites[i]["layout"], sites[j]["layout"]} & {"main", "natural"} else 2.6))
    for a, b in burrows:
        for e in (a, b):
            k = min(range(len(pts)), key=lambda j: math.dist(e, pts[j]))
            pairs.append((pts[k], e, sites[k]["radius"] / cs + 1, 1.5, 2.2))
    done, out, memo = set(), [], {}
    key = lambda a, b: tuple(sorted(((round(a[0], 1), round(a[1], 1)), (round(b[0], 1), round(b[1], 1)))))  # noqa: E731
    for a, b, ra, rb, wd in pairs:
        if key(a, b) in done:
            continue
        if a not in memo:
            memo[a] = g.distances(int(a[0]), int(a[1]), big=True)
        path = [p for p in _route(g, memo[a], b) if math.dist(p, a) > ra and math.dist(p, b) > rb]
        for m in g.g:
            ka = key(g.apply(m, *a), g.apply(m, *b))
            if ka in done:
                continue
            done.add(ka)
            if len(path) >= 4:
                out.append({"type": "track", "style": TRACKS.get(theme, "dry"), "width": wd,
                            "points": [_w(g.apply(m, *p), cs) for p in _smooth(path)]})
    return out


def _compass(c, p) -> str:
    a = math.degrees(math.atan2(p[1] - c[1], p[0] - c[0]))
    return COMPASS[int(round(a / 45.0)) % 8]


def build(g, sp: dict, sites: list, burrows: list, cs: float) -> tuple:
    """(frames, border decor doodads in cells)."""
    theme = sp.get("theme", "meadow")
    frames, decor = _slopes(g, sp, theme, cs), []
    c = (g.w / 2, g.h / 2)
    for s in sites:
        p = (s["x"], s["y"])
        a0 = math.atan2(c[1] - p[1], c[0] - p[0]) if math.dist(p, c) > 1e-6 else 0.0
        main = s["layout"] in ("main", "natural")
        style = ZONES.get(theme, ("moss", "grass"))[0 if main else 1]
        frames.append({"type": "zone", "style": style, "closed": True,
                       "points": [_w(q, cs) for q in _ring(p, s["clear"] * 1.15, a0, 20, 0.06)]})
    frames += _tracks(g, sites, burrows, theme, cs)
    for s in sites:
        p = (s["x"], s["y"])
        if s["layout"] == "main":
            frames.append({"type": "label", "name": f"{_compass(c, p)} Hollow", "points": [_w(p, cs)]})
        elif s["layout"] == "gold":
            name = "Golden Hoard" if math.dist(p, c) < 1 else f"{_compass(c, p)} Hoard"
            frames.append({"type": "label", "name": name, "points": [_w(p, cs)]})
    if not any(math.dist((s["x"], s["y"]), c) < 1 for s in sites):
        frames.append({"type": "label", "name": CENTRE_NAME.get(theme, "Old Stump"), "points": [_w(c, cs)]})
    frames.sort(key=lambda f: ORDER[f["type"]])
    return frames, decor
