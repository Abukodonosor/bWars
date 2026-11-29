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
| `desert` | sand and dry earth, dunes, hazy warm sun, drifting dust | desert_oasis (2), dune_sea (4) |
| `canyon` | red rock canyon: mesas, hoodoos, cracked and scorched floor, orange dust | canyon_run (2) |
| `swamp` | moss, mud and pools, green-grey haze, fireflies | swamp_basin (4) |
| `grove` | glowing fungal forest at dusk: blue and amber caps, spores, fireflies | mushroom_grove (2) |
| `flats` | cold gravel flats: crystal boulders, frosted rocks, sparkle | crystal_flats (8) |

Open-air themes (desert, canyon, swamp, grove, flats) keep the sun and the day/night cycle and tint
them (`theme_outdoor.gd`, `theme_tint.gd`): sun, ambient, fog and sky tint, prop wind, particles.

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

## Expansion maps, sites and ambient props

The game is about fast expansion: maps carry many base locations, and colonies are founded on them.

### Expansion sites

`expansion_sites` (schema `map.schema.json`): `{id, x, y, radius, layout, richness, player?}`. A site
is a free ring (`radius`, world units) for a colony building plus its own patch of nodes just outside it.
`layout` names an entry in `data/maps/site_layouts.json`, which sets the node counts and amounts:

| layout | minerals | food | where |
|---|---|---|---|
| main | 5 x 1080 | 4 x 1400 | start location (`player` = its slot) |
| natural | 4 x 1000 | 3 x 1200 | nearest expansion, below the main's ramp |
| standard | 4 x 800 | 2 x 1100 | further out |
| rich | 5 x 1200 | 3 x 1600 | far or contested, exposed |
| gold | 4 x 1800 | 2 x 2000 | guarded by a hard creep camp on the ring |

Few, rich mineral nodes (about 75% of the old per-site total) keep a patch readable; the crystal
model is drawn at 0.7 with a calm glow (`minerals_node.gd`). Food nodes get a decor prop (berry bush, sap bead, larva nest). Nodes deplete and shrink as they are
mined (`entity_views.gd`).

- **Colony rule** (`sim/expansion_sites.gd`, called from `World.placement_error`): on a map with sites,
  a race's colony anchor may only be built inside a site ring. The anchor is the economy drop-off that
  is not the town hall: `ant_feeder`, `bee_nectar_feeder`, `centipede_feeder`, `spider_feeder`,
  `termite_fungus_farm`, `wasp_nectar_cache` (120-130 minerals; a town hall costs 350-400). Town halls
  and every other building are not limited. Maps without sites keep free placement.
- **Shown** on the minimap and the lobby preview as small rings (mains gold), in the editor as rings,
  and as pulsing rings on the ground while an anchor is being placed (`client/scripts/site_rings.gd`).
  The lobby info line lists the site count. The bot expands to them (docs/BOT.md).
- **Checked** by `tools/validate_maps.py` (`tools/map_sites.py`): known layouts, one main per start on
  its start location, no overlapping sites, no blocking prop in a ring, and the same resource totals for
  every site of one layout (so the totals per player are symmetric).

### Generating the expansion maps

```
python3 tools/gen_expansion_map.py            # writes all six
python3 tools/gen_expansion_map.py --only expanse_duel
python3 tools/gen_expansion_map.py --check    # exit 1 if a map on disk is stale
```

| map | players | sites | symmetry | features |
|---|---|---|---|---|
| expanse_duel | 2 | 16 | half turn | high-ground mains, short ridges, central pond |
| expanse_quad | 4 | 24 | quarter turns | shared edge sites, guarded gold near the middle |
| expanse_grand | 8 | 32 | all eight | central plateau with four ramps |
| highland_ridges | 2 | 14 | half turn | ridges with gaps, high-ground mains and thirds |
| river_delta | 4 | 20 | quarter turns | four streams from a central pool, leaf bridges |
| mushroom_forest | 2 | 15 | half turn | dense giant mushrooms leave lanes; gold in the middle |

Specs live in `tools/expansion_specs.py` (sites in cells from the map centre, base 0's frame), terrain in
`expansion_field.py` (plateaus with cliff bands and ramps, ridges, rivers, bridges), sites in
`expansion_sites.py`, props in `expansion_props.py`. The generator reuses the symmetry groups of
`cave_carve.py` and asserts exact terrain and prop symmetry, 3-wide paths from every start to every
start and site, equal sorted site distances for every start, the natural as the nearest expansion, and
every node on free ground. Twin Hollows and Grand Meadow got sites on their existing base locations
(`tools/retro_sites.py`; `gen_grand_meadow.py` calls it).

### Compact maps, shortcuts, landmarks, objective spots

The maps look like our world, not a sci-fi one: an insect-scale meadow of roots, mud, moss, stones,
logs and fungi, with natural boundaries and no hard geometric lines. They are also built for fast games.

- **Compact** (`tools/map_compact.py`): every spec offset from the centre is scaled by 0.72 (0.75 on the
  two-plateau maps highland_ridges and canyon_run), the map by 0.75 and plateaus by 0.75. Ramp,
  path and river widths and site rings keep their size, so only distances shrink.
- **Shortcuts** (`tools/map_extras.py`, `reserve`): one tunnel pair (`neutral_burrow_entrance`) per base
  from beside the natural to a rich or standard site nearer the middle, so there is a second route past
  the main lane. Leaf bridges get fallen logs laid along both edges (`log_bridge`, decoration).
- **Landmarks** (`landmarks`): a centrepiece on free centre ground (giant stump, giant seed or a pebble
  ruin arch by theme; a ring of small fungi or stones round a central pond or site), a lookout rock
  beside each natural (blocking; decoration only, the sim has no neutral vision towers) and an
  ancient clay nest or ruin ring between the natural and the third (walkable). Props: `prop_landmarks.gd`.
- **Objective spots**: `objective_sites` (4 per generated map, 5 at most) reserve symmetric open spots
  between the bases for the later Mutagen Crystal (docs/NEXT_MAP_OBJECTIVE.md). Unused by the sim and
  never drawn; the validator keeps them on free ground, out of colony rings and away from blockers.
  The cave maps get them too (`gen_cave_map.py`, narrow-tunnel room).

### Frames: soft ground guides

`frames` (schema `map.schema.json`): `{type, style?, width?, closed?, name?, points}` in world units,
written by `tools/map_frames.py`, checked by `tools/map_frames_check.py`, painted by
`client/scripts/terrain_frames` and drawn as thin lines on the minimap (`editor/map/minimap_marks.gd`).

| type | look (style) | where |
|---|---|---|
| rim | ridge of roots, or stone on dry maps, with a light lip and low root humps or stones along it | round each plateau, open at its ramps |
| ridge | the same band | over each authored ridge line |
| slope | fallen-log (or root) slope with rungs | down each ramp |
| track | worn beetle track (dry earth or sand) with a darker rut | shortest big-unit walking route from each site to its two nearest sites, and from each tunnel end to its site |
| zone | moss, grass, sand or dry-earth patch, strongest at its edge | round each base area |
| label | region name (`North-west Hollow`, `Golden Hoard`, `Old Stump`) | mains, gold patches, centre; minimap text is not drawn yet |

- **Visual only**: the sim never reads frames, so units walk across every one. Only blocking props
  (big mushrooms, big rocks, cacti, the landmarks above) and blocked terrain (cliffs, water) stop them.
- **Rendering**: one unshadowed vertex-coloured mesh for all frames (one draw), edges fade to nothing and
  widths wobble with a smooth world noise. Low samples every 3 units, High every 1.4.
- **Symmetry**: rims, slopes and zones are sampled symmetrically about their own axis, and each track is
  computed once per orbit and stamped by the group, so frames are as fair as the map.

### Ambient props (we are bugs, so the world is giant)

Doodad kinds drawn by `client/scripts/props` (one file per family): stones (`boulder_round`,
`boulder_angular`, `stone_small`, `pebble`, `moss_patch`), mushrooms (`mushroom_giant`, `mushroom_glow`,
`mushroom_cluster`), plants (`grass_blade`, `clover_leaf`, `fern`, `flower_big`, `dandelion`, `vine`,
`root_arch`), litter (`twig_big`, `log_fallen`, `leaf_fallen`, `pebbles`, `dew_drop`, `petal`) and food
decor (`berry_bush`, `sap_bead`, `larva_nest`).

- **Blocking**: `"blocking": true` with a footprint `radius` (world units, default 0.8 x scale) makes
  every cell whose centre is inside it a blocked cell in the sim (`sim/terrain_grid.gd`), like a cliff.
  Big boulders, giant mushroom stems, glow mushrooms, root arches and fallen logs block; the rest is
  decoration. `map_reach.py` honours the same footprint.
- **Placement** (generator): clusters per family on one cell per symmetry orbit, never on water, cliffs
  or bridges, never in a site ring or node patch or within 18 units of a start, and no blocker within 4
  cells of a lane (each site to its two nearest sites and toward the centre, plus authored lanes).
- **Rendering** (`prop_field.gd`): one MultiMesh per kind and 128-unit chunk (chunks outside the view
  are culled), vertex colours, wind sway in `prop_sway.gdshader` on grass, leaves, flowers and petals.
  Decoration fades out beyond 150 units. Low keeps 35% of the decoration, no sway and no prop shadows;
  Medium 70%; High and Ultra all. Blocking props are always drawn. The editor draws one node per prop.
- **Minimap and preview**: blocking props are dark dots (`editor/map/minimap_marks.gd`).
- **Prop table** (`client/scripts/props/prop_table.gd`): every prop id -> family file, scale range,
  blocking footprint at scale 1, big / sway, biome tags. Strict JSON between the TABLE markers, so the
  generator reads the same table (`tools/prop_table.py`). New families: cacti (saguaro, barrel, prickly
  pear, bloom), rocks (mesa, hoodoo, slate slab, river pebbles, crystal / mossy boulders, stone egg),
  fungi (glowing blue and amber caps, fly agaric, parasol, bracket fungus, fairy ring, coral fungus),
  desert (bones, rock arch, dry bush), swamp (cattail, lily pad on water, reed, mangrove root), snow
  (frozen pebbles, icicles, snow-capped rock) and decals (cracks, scorch, gravel, grass tufts, clods
  near props). Big cacti, mesas, hoodoos, big boulders, big caps, arches and mangrove roots block.

## Ground layers

The terrain blends up to 12 ground layers per vertex like the colours (`editor/map/ground_splat.gd`),
picked by the map's terrain type ids from `client/scripts/map_theme/ground_layers.gd`: ground, dirt, mud,
moss, leaves, sand, rock, grass, dry_earth, cracked_earth (Voronoi plates with curling rims), gravel and
scorched. Each layer has a colour (also the minimap colour), roughness and detail patterns (cracks,
fissures, grass blades, gravel, sand ripples, scorch, leaf litter). Low skips the detail, Medium draws
cracks, grass and ripples only. Sim rules stay the terrain type's: the new layers are normal ground, mud
keeps its 0.6 speed multiplier. Old maps keep their types and get the matching detail.

## Biome maps

```
python3 tools/gen_biome_map.py [--only desert_oasis] [--check]
```

Same layout, symmetry and fairness checks as the expansion maps (it calls `gen_expansion_map.build`),
specs in `tools/biome_specs.py`. `biome_ground.py` paints the layers per theme: a base layer, symmetric
noise patches, a mud rim and grass near water, calm layers in site rings (grass near bases in swamp,
grove and flats; dry earth in deserts), cracked and dry earth in deserts and canyons, mud and moss in
swamps and groves, and low dune bands (3 height steps, under one vision level) on desert maps.
`biome_props.py` places table-driven cluster recipes per map with the expansion rules (lily pads on water
only). Maps: desert_oasis (2), dune_sea (4), canyon_run (2), swamp_basin (4), mushroom_grove (2),
crystal_flats (8).
