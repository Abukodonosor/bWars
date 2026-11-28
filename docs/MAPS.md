# Maps: themes, underground generator, symmetry

## Themes

A map's `theme` field picks its look; the sim ignores it. Default `meadow` (open air, sun, sky, day/night).

| theme | look | maps |
|---|---|---|
| `cave` | wet stone, packed earth, rock-wall cliffs, cool haze, warm lamps, teal/amber crystals, dust drips | cave_duel (2), cave_quad (4) |
| `nest` | brown earth tunnels, resin and wax walls with honeycomb, eggs, fungus gardens, amber light | nest_colony (8) |
| `tree` | inside a hollow trunk: bark walls, growth rings in the floor, sap pools, knot-hole light shafts | tree_hollow (2) |
| `log` | rotting log: decay, mossy bark, mushrooms, beetle galleries, spores | rotten_log (4) |
| `anthill` | packed-soil dome, layered galleries (soil strata), pebbles, larvae | anthill_core (8) |
| `stone` | under a stone: flat damp cavern, pillars, roots, pill-bug tunnels | under_stone (2) |

- **Add a theme**: one file `client/scripts/map_theme/theme_<id>.gd` with `const DATA := {...}`. The keys
  and their defaults are listed in `themes.gd`. `tools/validate_maps.py` fails a map whose theme has no file.
- **Underground** themes (`theme_apply.gd`, run once at match start) switch off the sun and stop the
  day/night cycle driving the light. They set a flat ambient light, depth haze, a fog-of-war tint, a soft
  shadowless light from above, point lights at the bases, the centre and the crystal side caves, and
  particles near the camera. The terrain shader adds a procedural pattern (`theme_pattern.gd`). Seen from
  the RTS camera, the top of the wall mass is the ceiling, so wall patterns cover it too.
- **Cost**: no shadow-casting light is added, and the sun's shadow map goes away. The Low tier gets
  players + 1 point lights, no particles and no bloom.
- **Props** (doodads such as `stalactite`, `crystal_teal`, `egg_cluster`, `wax_comb`, `light_shaft`) are
  procedural meshes in `client/scripts/map_theme/props_*.gd`, shared with the editor.
- **Minimap**: wall terrain (`blocks_vision`) is drawn flat and dark, and the ground next to it gets a
  bright rim, so tunnels read clearly.

## Generating the underground maps

```
python3 tools/gen_cave_map.py            # writes all seven maps
python3 tools/gen_cave_map.py --only cave_duel
python3 tools/gen_cave_map.py --check    # exit 1 if a map on disk is stale
python3 tools/validate_maps.py
```

The generator is seeded, deterministic and uses only the standard library. Specs (size, seed, radii,
`min_path`) are in `MAPS` in `gen_cave_map.py`, layouts in `cave_layouts.py`, palettes and doodad sets in
`cave_themes.py`. Each layout carves chambers and tunnels out of solid wall:

- a home chamber per start, with 2 food and 2 mineral patches, and a winding main tunnel (with a chokepoint)
  to the central cavern
- ring tunnels to the neighbouring bases, and a side cave per base with 1 food, 1 mineral and a pool
- a dead end, a secret short tunnel (a `neutral_burrow_entrance` pair), mud, and a rich mineral patch per
  base in the middle

Layout hints by theme:
- cave: a chasm round the crystal island, crossed by narrow bridges
- nest: a queen chamber and a ring gallery
- tree: ring-shaped shaft rooms round living wood, straight branches, winding roots
- anthill: two ring galleries joined by staggered spokes
- stone: one open cavern with pillars
- log: one long corridor with side chambers and a rot hole bridged in the middle

Edges are roughened with symmetric noise plus one cellular-automaton pass. These only ever open walls, so
carved widths and links survive.

## Rules the generator checks

- **Symmetry**: 2 players use a half turn, 4 use quarter turns (`cave_quad`) or x/y mirrors (`rotten_log`),
  and 8 use all eight square symmetries. Every feature is authored for base 0 and stamped once per symmetry.
  The symmetries map cell centres onto cell centres exactly, so every base is the same base. Sizes must be
  even, and points snap to cell centres.
- **tunnel_width**: ground that no 3x3 block of ground covers is walled off, so nothing narrower than 3
  cells remains. Bases must link through 3x3 block centres (diagonal steps allowed), so big units fit.
- **Connectivity**: every start reaches every other start. Ground cut off from start 0 is walled off.
- **Fairness**: no two starts are closer than `min_path` steps. Each start sees the same sorted list of
  walking distances to all resource patches.

## Pathing and fog underground

- Walls are `pathing: ["air"]`: ground units path round them and flyers cross them, as over water.
  The sim pathfinder needs no changes, since walls are ordinary blocked cells.
- `blocks_vision` walls get a height level no ground unit stands on (`sim/vision.gd`, `WALL_LEVEL`).
  Ground units never see wall cells, except the 3x3 cells right around them.
- **Limit**: vision has no line-of-sight ray cast. A unit's sight circle still reaches tunnel cells behind a
  thin wall. Thick walls between tunnels keep this small. True line of sight would be
  a per-source shadow-cast in `Vision._apply`, which is a bigger change.
