# Sim performance

Goal (set by the user): under 5 ms per tick for 400 units moving and fighting, and 800 units
playable, at 28 ticks/s on Faster. Behaviour must stay exactly the same: every optimisation keeps
the state hashes below unchanged, unless a documented reason forces new expected hashes.

## Baseline (master 77f3cc2, before any perf-core change)

`bench_sim.gd -- units=400 ticks=300`, run once on 2026-11-26 while the machine was heavily
loaded by other agents (load average ~22 on 12 cores), so treat the numbers as an upper bound.
The CPU column is the process CPU time per tick.

| scene   | mean ms | p95 ms | max ms | cpu ms | alive at end | projectiles | casts |
|---------|--------:|-------:|-------:|-------:|-------------:|------------:|------:|
| move    |   36.03 |  61.43 |  94.69 |  27.17 |          400 |           0 |     0 |
| battle  |   79.28 | 156.84 | 265.54 |  56.07 |          338 |         736 |     0 |
| economy |   15.05 |  24.20 |  48.09 |  12.83 |          400 |           0 |     0 |
| idle    |    6.94 |  14.15 |  26.61 |   5.37 |          400 |           0 |     0 |
| war     |  429.89 | 738.58 |1040.03 | 295.17 |          324 |         482 |   145 |

`war` (shipped data: heroes, projectiles, abilities) is the outlier at about 10x `battle`.
Suspects from reading the code (still to be confirmed with the profiler hooks):
- `combat._splash` scans every entity for every splash hit.
- `abilities._autocast_target` (ally heals) scans every entity for every healer, every tick.
- `abilities._pulse_zones` scans every entity per zone pulse.
- per-event Dictionary allocation (`_event`) for every windup, hit and damage.

## Golden hashes (original behaviour)

Final state hash of each `sim/tests/golden.gd` case, from the unmodified master code
(the run stopped before the `full600` case and before writing `golden_hashes.json`):

| case        | ticks | final hash |
|-------------|------:|-----------:|
| determinism |   900 |  950621897 |
| move400     |   300 | 2228325792 |
| battle400   |   400 |  882419187 |
| economy200  |   300 | 2079484070 |
| war400      |   400 | 2950858594 |
| full300     |   500 | 2670278960 |
| full600     |   200 | not recorded |

Speed pass (2026-11-30, tools/scale_speed.py + sim/move_step.gd): `determinism` runs on test
fixtures and is unchanged by it (current master and after: 2261660653; the table above predates
later behaviour changes). `war400`, `full300` and `full600` use shipped data, so their hashes change
with the faster speeds by design; re-record them with the next allowed golden run.

## Tools

- `sim/tests/golden.gd`: per-checkpoint hashes against `sim/tests/golden_hashes.json`
  (`-- record` writes it; record on unmodified master first).
- `World.prof_on` / `World.prof`: per-system CPU microseconds (commands, projectiles, index,
  combat, movement, pathing, economy, buildings, abilities, separation, cleanup). Off in play;
  `step()` then runs the unprofiled path. Combat excludes the chasing it triggers, and movement
  excludes path planning.
- `sim/tests/stress_scenarios.gd`: `full(count)`, both shipped rosters with heroes, healers,
  splash and projectiles, attack-moving into each other.

## Status

Paused by user order on 2026-11-26: no tests, benchmarks, stress or golden runs on this
machine (they overload it). Only code and docs were written after that, with single-file
parse checks (`godot --headless --check-only`). Nothing below the baseline has been measured.
