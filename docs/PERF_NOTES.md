# Cleanup and optimisation notes (feat/release, 2026-11-30)

Behaviour-neutral pass: the golden state hashes (`sim/tests/golden.gd`,
`sim/tests/golden_hashes.json`) are the contract. They were recorded on the
unmodified branch first (the file had never been committed), and every sim
change below keeps them identical.

How it was measured: the machine was heavily loaded by other agents (load
average 30-45 on 12 cores), so wall-clock numbers are inflated and noisy.
Treat them as ratios between runs made minutes apart, not as absolute costs.
The sim profile comes from a scratch script that mirrors `World.step()` with a
timer around each system and checks that its final state hash equals a plain
`step()` run (it always did). The in-tree `World.prof_on` profiler that
docs/PERF.md mentions does not exist on this branch.

## Sim

### Profile before (war400 = 400 units, shipped data, 120-200 ticks)

| system            | ms/tick | share |
|-------------------|--------:|------:|
| abilities         |     478 |   87% |
| - of which autocast |   490 |   85% |
| units + buildings |      36 |    7% |
| encircle          |      15 |    3% |
| collisions        |      13 |    2% |
| everything else   |      <5 |   <1% |

(Two runs; the autocast line is from the run with the finer breakdown.)

### Autocast ally target search (sim/abilities/ability_passives.gd)

Every healer with autocast on scanned every entity in the world every tick,
running the target filter (dictionary and array lookups) before the cheap
distance test: about 66 scans of ~450 entities per tick in war400.

Change: an exact bounding-box reject before the filter. `Fixed.dist` is an
integer floor square root, so `dist >= |dx|` and `>= |dy|`; an entity outside
the box `reach + radii` is outside reach, and the full checks then run
unchanged on the rest. Same candidates, same order, same tie-break.

| case    | before ms/tick | after ms/tick | autocast before | autocast after |
|---------|---------------:|--------------:|----------------:|---------------:|
| war400  |            573 |       85-114  |             490 |          43-60 |

Golden hashes: identical (all seven cases).

Tried and dropped: bucketing entities into a grid for the same search (rebuilt
after every cast so it stays exact). In big battles the armies are bunched, so
the nearby cells hold most units anyway; the gain was within noise for the
extra state, so the simple box test stays.

Not changed (already optimised, nothing obvious left): vision (incremental
stamping), collisions (packed arrays, sleeping units skipped), encircle
(staggered by id, spatial index), spatial index, pathfinder.

## Client

### Minimap selection rings (client/scripts/ui/minimap.gd)

The minimap redraws every frame and checked `selected.has(id)` (a linear
array search) for every unit: units x selection per frame. Now the selection
is copied into a set once per redraw. Microbenchmark, 600 units, 200 redraws:

| selected | Array.has us/redraw | set us/redraw |
|---------:|--------------------:|--------------:|
|       12 |                 486 |           161 |
|      100 |                 763 |           130 |
|      300 |                3460 |           714 |

Also reads the fog ghost dictionary once per redraw instead of twice per ghost.

Not changed: entity_views.gd (already uses sets, multimesh rings/discs and a
throttled LOD pass), fog_view.gd (texture updates only on change).

## File splits (300-line rule)

The non-test files over 300 lines (sim 19, client 18, editor 10) were split,
code moved verbatim. Almost all use inheritance chains (`extends "x_base.gd"`):
the original path stays the most-derived script, so scenes, preloads and
`Script.NAME` access are unchanged. Exceptions: `command.gd` keeps one-line
forwarders to `command/` helpers (its factories must build `command.gd`
itself), and `game_data.gd` re-exports its def classes as consts.

Cost: GDScript resolves a method by walking from the leaf script up the
chain, so deep layers cost a lookup per level (World is now 9 levels). The
hot per-unit code was kept near the leaf. war400, 80 ticks, three alternating
runs on the loaded machine: before the splits 73.6 / 157.0 / 212.8 ms/tick,
after 77.0 / 83.0 / 180.9. Best of three: 73.6 vs 77.0, within noise.
Same state hash in every run.

Overall, original branch vs now, same scenario, two alternating runs:
546 / 488 ms/tick before, 82 / 75 after (about 6.5x), hashes identical.

## Cleanup

- Dead code: 27 functions with no caller anywhere in the repo (by name, in
  .gd, .tscn, .json and .py), unused value constants, 40+ unused preloads.
  Name-dispatched model functions (attack_anims.gd and friends) and consts
  inherited by subclasses were kept.
- Debug print: the lobby's `print("lobby: races ...")`, which repeated its
  own lobby log line. The `[match]` report line and the demo tour notes are
  intentional console output and stay.
- No TODO/FIXME comments were found (data_repo.gd's TEXT_TODO is a
  placeholder string for new data, not a stale TODO).

### Flagged, not changed

- `client/scripts/map_theme/theme_apply.gd` `_bright_enough()` is never
  called, although commit 2c131e1 says theme_apply raises the ambient of any
  underground theme below 55% of day. Current themes measure 60-62%, so
  wiring it in would be a no-op today; it is a safety net that does not run.
  Left as is: wiring it is a behaviour change, not cleanup.
