# Bug Wars: Architecture (draft v0)

## Problem and "done"
WC3-style RTS with insect factions plus a map/data editor. Done for v0: one map, two factions,
workers gather food and minerals, a worker entering a building mutates into a new unit, one hero per
faction, a match can be won or lost, and the same data can be edited in the editor.

## Design pillars (what makes it new)
Take the best of WC3 TFT and StarCraft 2, and add our own twist.
From WC3 TFT: heroes with levels and items, neutral creep camps and mercenaries, small elite armies,
upkeep, day/night, strong map-editor culture (custom games and modding).
From SC2: smooth macro and fast pace, clean UI (control groups, queues, rally points, smart-cast),
good unit AI and pathing, replays and spectating, ladder-ready balance tooling.
Our own twist:
1. Mutation economy: the worker is the building block of the whole army. Every fighter was a worker
   once, so every worker you spend is a trade-off between economy and army.
2. Species within factions (ants by colour) change the tech tree, not just the skins.
3. The living map: food chains and terrain (leaves, water, tunnels, webs) change how units move and fight.
4. Editor-first: the campaign, the factions, and the custom maps are all made with the same editor we ship.

## Core principle
Everything is data. Units, buildings, mutations, heroes, abilities, and maps are data files.
Code only provides generic systems. A new faction should mean new data files and no new engine code.

## Engine split (3 layers)
1. sim-core (no rendering, no engine imports): fixed-tick, deterministic simulation.
   Entities, orders, pathfinding, combat, economy, mutation, fog of war.
   Deterministic means replays, tests, and lockstep multiplayer come cheaply.
2. client (Godot 4): rendering, camera, input, UI, audio, selection boxes, minimap.
   It sends commands to sim-core and reads state back. It never mutates game state itself.
3. data: definitions in JSON/TOML, validated against a schema at load time.

Commands flow one way: input -> Command -> sim tick -> state -> render.

## Gameplay model
- Main factions (each is a data pack): Ants, Spiders, Bees, Leeches.
  Ants: swarm and economy. Spiders: webs and ambush. Bees: air and hero auras. Leeches: drain, regen, water maps.
- Each faction has several species (colour variants) that share the faction tree but differ in units and mutations.
  Ants (draft): Red Ants (aggressive, fire), Yellow Ants (economy, speed), Black Ants (tanky, builders),
  Green Ants (poison, tree climbing), plus more later. Colour is also the team/visual identity.
  Species are data: a base faction file plus a species overlay that adds or overrides units and mutations.
- Insects and bugs only. No reptiles. Later candidates: Beetles, Termites, Scorpions.
- Neutral creeps and mercenary camps use the same unit data, as in WC3.
- Resources: Food, Minerals. A third (e.g. Nectar/Silk) can be a per-faction special.
- Worker gathers -> returns to the hive/nest -> economy.
- Mutation: rule = (source unit, building, cost, time) -> target unit.
  Example: Worker + Venom Nest -> Spitter. Worker + Chitin Forge -> Soldier.
  The building decides the path. Upgrades can unlock further mutation tiers.
- Heroes (pack leaders): Queen Ant, Royal Wasp, Matriarch Spider. One per army,
  with levels, 3 abilities + an ultimate, an aura for nearby units, and revive at the altar.
- Capital units (siege/"kapitalci"): Rhino Beetle, Hornet Carrier, Giant Tarantula.
  Expensive, slow to produce, gated by a tier-3 building.
- Tech tiers: T1 workers + basic, T2 mutations, T3 capitals + hero ultimates.

## Data schema (sketch)
unit:     id, faction, hp, armor, armor_type, speed, attack{kind,dmg,range,cooldown,windup,...}, tags[], cost, build_time,
          collision{radius, mass, layer, can_be_pushed, blocks_pathing}, [acceleration, turn_rate]
          (attack fields, damage table and the combat event API: docs/COMBAT.md)
building: id, faction, hp, produces[], mutates[], requires[], collision{footprint[w,h], blocks_pathing}
mutation: id, from_unit, building, to_unit, cost, time
hero:     id, faction, base_stats, per_level, abilities[4], aura
ability:  id, kind(target|aura|passive), effects[], cooldown, mana
pickup:   id, kind(meat|poison|xp|nectar|resin|spore|crystal), amount, duration, weight; loot tables (docs/LOOT.md)
pickup:   id, kind(meat|poison|xp|nectar|resin|spore|crystal), amount, duration, weight; loot tables (docs/LOOT.md)
          (spell visuals are client data in client/assets/vfx/vfx_table.json: docs/VFX.md)
map:      size, tiles, resource_nodes, start_locations, triggers[], doodads

## Movement and collision (sim)
- Ground paths: A* over a 1-world-unit grid (terrain + footprints), string-pulled,
  cached and shared between units heading to the same region; a per-tick work
  budget spreads big orders over a few ticks (`sim/pathfinder.gd`).
- Steering: acceleration, braking into the goal (exact stop on the point or at
  attack range), turn rate with slow-down while facing away, soft avoidance.
- Collision: every unit is solid within its layer (ground, air, burrowed).
  Overlaps are resolved every tick, split by mass x state (idle < moving < busy);
  buildings are solid rectangles; units exit buildings onto the nearest free
  spot; gathering workers pass through each other while walking but harvest
  from distinct slots (SC2 mineral line). Group moves keep a compact formation
  (magic box) and can keep pace with the slowest unit (`Command.keep_pace`).
- Read-only entity fields for the client: `velocity` (fixed-point units per
  tick), `facing` (1/4096 turns, 0 = +x, quarter turn = +y / client +z;
  `Fixed.angle_to_radians`), `path`/`path_index` (ground waypoints),
  `radius`, `half_extents` (buildings), `mass`, `layer`.
  F9 in the client draws the collision shapes.
- `sim/collision_def.gd` is the one reader of the collision data block
  (sim, editor and client all use it).
- Game speed (Slow/Normal/Fast/Faster, default Faster) only scales real time per tick; the sim keeps
  20 ticks per game second (`sim/game_speed.gd`, `client/scripts/settings.gd`, see BALANCE_NOTES).
  The client steps the sim from an accumulator with an 8 ms per-frame budget, so a heavy tick slows
  game time briefly instead of the frame rate.
- Performance: collisions run over packed arrays bucketed by one sort per tick; units that have not
  moved or been pushed sleep; target scans search nearest-first and skip owners out of reach.
- Fog of war: per-player ref-counted vision grids in `sim/vision.gd`; enemies in fog cannot be
  targeted. Rules, API, data fields and the F7 / eye toggle: docs/FOG.md.
- Benchmarks (headless): `godot --headless --path client -s res://sim/tests/bench_sim.gd -- units=400`
  (scenes move, battle, economy, idle; wall and CPU ms per tick) and `bench_movement.gd`.

## Game modes and mods
- A game mode is a data ruleset (data/modes/*.json, docs/MODES.md) turned into a `Rules` object
  (sim/rules.gd) installed by `World.set_rules` at creation and part of the state hash. Systems read
  their switches from `world.rules`; win conditions live in sim/win_conditions.gd. The start screen
  opens on the mode picker; Combat Sim (the vision) is the default.
- Mods (mods/<id>/mod.json, docs/MODDING.md) overlay data in a deterministic load order; the base
  game is the `base` mod. The mod set hash travels with the rules (replays, lockstep).

## Editor (3 tools, shared data model)
1. Map editor: terrain brush, place resource nodes, start spots, neutral creeps, triggers.
2. Data editor: tables and forms for units, buildings, mutations, heroes, abilities, with
   schema validation and a live balance preview (DPS, cost efficiency).
3. Mutation graph editor: node view (unit -> building -> unit) for the tech tree.
The editor uses the same loaders and schema as the game, so a saved map always loads in the game.
"Play from here" launches a test match straight from the editor.

## Repo layout
bug-wars/
  docs/            design and architecture
  data/            factions/, units/, buildings/, heroes/, maps/
  schema/          JSON schema for every data type
  sim/             sim-core and its tests
  client/          Godot project (render, input, UI)
  editor/          editor tools (Godot, same project or plugin)
  tools/           validators, balance scripts, CI helpers

## Quality rules
- sim-core has unit tests: mutation rules, combat math, pathing, and a replay test
  (same seed + commands = same final state hash).
- CI: schema validation of all data, tests, lint. No red builds merged.
- One concern per commit, conventional messages.

## Milestones
M0 sim-core skeleton + data loader + tests (no graphics)
M1 client: map, camera, select/move, worker gathers resources
M2 buildings + mutation (worker -> soldier in a building)
M3 combat + second faction + win/lose
M4 hero + abilities, then capital unit
M5 editor v1 (data editor first, map editor next, graph editor last)
M6 AI opponent, then multiplayer (lockstep)

## Decisions
- Client: Godot 4, 3D, Forward+ renderer. RTS camera is angled top-down (WC3 style).
- Look: stylized PBR (rich colour, strong silhouettes, good lighting and shadows) instead of
  realism. It reads better with hundreds of units, and it is feasible for a small team.
- Performance: GPU instancing (MultiMesh) for crowds, LODs, baked lighting where possible.
  Simulation stays separate from rendering, so heavy graphics never slow the game logic.
- sim-core: C# inside Godot, kept engine-free so it can move to Rust/Go later if needed.

## Art direction
Target: the look of WC3 Reforged. Chunky stylized models, exaggerated proportions, hand-painted PBR
textures, strong faction colours, dramatic lighting, readable at RTS distance.
- Heroes: big, detailed, with unique silhouettes, glowing abilities, and strong VFX (Paladin-style
  holy aura, Forsaken-style dark effects as reference for hero abilities).
- Factions get a clear visual identity: colour palette, building style, VFX tone.
- Original assets only. We copy the style and feel, not Blizzard's models, names or textures.

## Open decisions
- Art pipeline: buy/CC0 asset packs for prototype, then custom models (Blender).
- Realistic vs stylized final look (stylized is the default).
