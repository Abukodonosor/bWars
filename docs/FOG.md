# Fog of war and vision

What each player can see, and what that changes. Sim: `sim/vision.gd` (rules and grids), with
hooks in `sim/world.gd` (API, step, `SET_FOG`), `sim/combat.gd` (acquisition),
`sim/abilities.gd` (unit targets) and `sim/terrain_grid.gd` (heights). Client:
`client/scripts/fog/` (mask, toggle, ghosts, vision ring), with small hooks in `game.gd`,
`entity_views.gd`, `selection.gd`, `ui/minimap.gd` and `ui/match_setup.gd`.

## Rules

- **Grid.** One vision cell per map cell (2 world units, so 2x2 nav cells). Each player has a
  ref-counted grid: every vision source adds +1 to the cells it sees. A cell is **visible** while
  its count is above zero, **explored** once it has ever been visible, and **unexplored** before
  that.
- **Sources.** Units see their `sight` radius. Day and night change it when the clock exists
  (`world.vision_range(e)`, docs/DAYNIGHT.md on feat/day-night). Without the clock, sight is
  fixed. Buildings see their `sight` (towers also see as far as they shoot). Units inside a
  tunnel or mutating in a building see nothing. Burrowed units still see.
- **High ground.** A map cell's level is its average corner height divided by
  `Vision.LEVEL_HEIGHT` (1 world unit), rounded down. A ground source sees cells at or below its
  own level, plus the 3x3 cells around it, so gentle slopes never blind a unit standing on them.
  It can't see up a cliff unless a flyer or a unit on the high ground is near. On a flat map
  heights don't matter.
- **Flyers** see every cell in range, and they are seen from any cell in range regardless of
  height. Only stealth hides them.
- **Stealth and burrow.** Burrowed units and units with a `stealth` buff (the abilities.gd
  effect) are hidden from enemies unless the cell is in vision **and** one of these is true:
  - a detector covers it (`detection` radius on units, heroes or finished buildings),
  - the unit carries a `reveal` buff (e.g. Great Web).

  Burrowed units stay untargetable while underground, as before.
- **Targeting.** Enemies a player can't see (`world.can_see`) can't be auto-acquired by units or
  towers. ATTACK commands and unit-target spells on them are rejected with "target is not
  visible". A unit whose ATTACK target slips into the fog switches to attack-move to the spot
  where it was last seen. A channel or cast on a target that vanishes stops. Neutral creeps play
  by the same rules (their own grid).
- **Allies** (same `world.teams` entry) share vision while `shared_vision` is on (default). Combat
  hostility doesn't use teams yet.
- **Ghosts.** When an enemy building leaves a player's sight, the sim remembers its last known
  state (`vision.ghosts(player)`). The ghost goes away when the building is seen again, or when
  its spot is seen and the building is gone.
- **Events** go into `world.events`. Each entity is checked once every `EVENT_INTERVAL` (10)
  ticks, a slice by id per tick:
  - `unit_spotted` (`player`, `id`, `owner`, `kind`, `type_id`, `x`, `y`, `first`: the first
    time this player ever saw it),
  - `unit_lost` (`player`, `id`, `owner`).

  `world.vision_events()` filters them.

## Settings and determinism

| field / call | meaning |
|---|---|
| `world.configure_fog({mode, allow_reveal, shared_vision, reveal_map})` | Match setup (and sandbox/editor). `mode`: `normal`, `explored` (the whole map starts explored: no black, units still need sight) or `off`. |
| `world.fog_enabled` | Shroud on/off. **A bare `World` has it off**, so sim tests and tools behave as before. The client turns it on from the match settings. |
| `world.reveal_map` | Everything visible. Stealth still needs detection. |
| `world.vision.allow_reveal` | Match setting "Allow map reveal": on for vs bot and sandbox, off for multiplayer (`--no-reveal`). |
| `Command.set_fog(tick, player, reveal)` | The in-game toggle and the sandbox debug command. `reveal` is `true`/`"reveal"` or `false`/`"normal"`. Rejected unless the match allows reveal. Emits `fog_changed`. |

The toggle is a command in the command stream, never a free client cheat, so replays and
lockstep stay in sync. The state hash includes the fog settings, every vision stamp (the grids
are a pure function of them) and the explored counts, because visibility changes targeting.

**Sandbox (feat/demo-sandbox, Agent T):** the sandbox panel's "Fog on/off" issues
`Command.set_fog(tick, 0, "reveal"/"normal")`. When the sandbox world is created, call
`world.configure_fog({"mode": "normal", "allow_reveal": true})` (in `game.gd`, `_setup_fog`
already allows reveal in every client match without `--no-reveal`).

## Sim API

| call | returns |
|---|---|
| `world.is_visible(player, pos)` | Ground at the fixed-point `pos` is in sight. |
| `world.visibility(player, cell)` | `Vision.UNEXPLORED`, `EXPLORED` or `VISIBLE` for a cell (`Vector2i`). |
| `world.can_see(player, entity)` | Visible and not hidden by stealth; own and vision-sharing allies' entities are always visible. |
| `world.vision_events()` | This tick's `unit_spotted` / `unit_lost`. |
| `world.vision.grid_bytes(player)` | One byte per cell, row-major, for the client mask. |
| `world.vision.ghosts(player)` | id -> `{type_id, owner, position, hp, constructing}`. |
| `world.vision.sight(e)` / `.detection(e)` | Fixed-point radii now. |
| `world.vision.set_teams([...])` | Team per player for shared vision. |
| `world.vision.set_grid(w, h, cell, levels, origin)` | Called by `TerrainGrid.apply` (maps) and by the client for the demo base. |

## Data

| field | where | default |
|---|---|---|
| `sight` | units, heroes (`base_stats`) | 8. Also the acquire range, as before. The shipped units now state it explicitly. |
| `circadian.day.vision` / `.night.vision` | units, heroes (feat/day-night) | `sight`. Dusk and dawn use the midpoint. |
| `sight` | buildings | 7, or 10 for role `base`. Shipped: bases 10, towers 9, tunnels 5, others 7. |
| `detection` | units, heroes, buildings | 0 (not a detector). Shipped: Spitter Mound 8, Web Trap 6. |

## Performance

Sources keep their stamp on the entity:
- A source that hasn't moved costs one comparison per tick.
- A move of up to 2 cells updates only the cells that changed: the circle edges and the
  always-seen 3x3. A test checks this against a full rebuild.
- Sight radii of unmoved sources are re-read every `RADIUS_INTERVAL` (10) ticks, staggered by
  id, so day/night changes land within half a second.

Benchmark: `godot --headless --path client -s res://sim/tests/bench_fog.gd [-- units=400]`. It
prints a calibration loop, `vision.update` ms per tick, and whole-tick time with fog off and on.
The only run so far was on a heavily loaded machine (load average about 20 on 12 cores, where a
bare 400-object loop took about 190 us instead of about 20 us). It measured 3 to 7 ms per tick
for 400 units, before the last two optimisations (stamp on the entity, sliced events). The
under-1-ms target is **not yet confirmed**. Re-run it on an idle machine.

## Client

- **Mask.** `fog_overlay.gdshader` is a full-screen pass. It rebuilds each pixel's world
  position from the depth buffer and samples the grid texture (R8: 0 / 128 / 255), so the fog
  follows terrain heights:
  - unexplored is black, explored is dark translucent grey, visible is clear;
  - edges are soft (linear filter plus a 5- or 9-tap blur);
  - new grids blend in over 0.25 s, with slow drifting wisps.

  Low quality uses a half-resolution texture, one tap and no animation (`FogMask.QUALITY`).
  The texture is rebuilt at most every 0.1 s, and only when `vision.version` or the reveal
  changed.
- **Hidden enemies.** `EntityViews.shows` hides fogged enemies. `bar_anchor` and
  `interpolated_position` return null for them, so health bars, picking and box selection skip
  them. The selection drops enemies that go into fog.
- **Ghosts.** Enemy buildings in fog show as translucent boxes on the ground, and as dim squares
  on the minimap.
- **Minimap.** Unexplored is black, explored is dimmed. Enemy units show only when visible.
- **Vision ring.** The selected own unit gets a thin ring at its current sight, easing to the
  new size when the phase changes (setting `vision_ring`).
- **Enemy spotted.** On the first sighting of an enemy player's unit or building: a notice (at
  most every 8 s) and a red minimap ping (at most every 1.5 s).

## The toggle

- **F7**, or the **eye button** on the minimap frame. The button goes into Agent I's
  `%MinimapButtons` column when the HUD has it, otherwise over the minimap's top-right corner.
- **vs bot and sandbox:** reveals or hides the map **at once**. The client shows it right away;
  the sim follows on the next tick through `Command.set_fog`. A notice says "Fog of war off" or
  "Fog of war on", and the eye is struck through while the map is revealed.
- **Official versus (`--no-reveal`):** only shows or hides the vision range ring. The tooltip
  says map reveal is off.
- **Start screen:** "Fog of war: Normal / Explored only / Off" (`--fog=normal|explored|off`).
  "Off" disables the eye.
- **Persistence:** `user://settings.cfg` `[fog]`: `mode`, `reveal`, `vision_ring`. A reveal left
  on is applied again at the next match's setup (when allowed).

Function keys: F1-F3 heroes, **F7 fog**, F8 idle workers, F9 collision overlay, F10 FPS, F12 help.

## Tests

- `sim/tests/test_fog.gd` covers stamping, explored memory, high ground, flyers, stealth and
  detectors, circadian sight (fake clock, plus the real one when present), shared vision,
  targeting rejection, toggles and the command, events and ghosts, neutral creeps, the hash,
  incremental equals full rebuild, grid origin, and a performance sanity bound.
- `client/tests/test_fog_client.gd` covers mask bytes, Low downsampling, minimap fog, settings,
  the instant toggle, versus ring-only, fog off, and the mask following the grid.

The sim suite passed when it was added. The client tests and the client hooks have only been
parse-checked (see the commit notes). The mask shader has not been seen on screen yet.
