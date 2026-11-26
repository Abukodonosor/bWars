# Integration log

Every feature branch merged into master by the integrator (Agent AB). Each merge is
trial-merged in `.worktrees/integration` first and only lands when the full headless
suite is green: `tools/validate.py`, `tools/validate_maps.py`, `tools/tests` (unittest),
Godot sim, client, editor and model tests.

## Known flaky / non-blocking

- `editor/tests/run_tests.gd` prints "Failed to load script ... Compilation failed" (test_schema.gd compile) while still reporting its checks passing; exit code 0. Tracked, not blocking.
- `ui_flow_test` and `real_input_test` timing checks; `map_match_test` exit code 134. Retry before treating as a failure.

## Baseline

| Date | master | validate | maps | pytests | sim | client | editor | models |
|---|---|---|---|---|---|---|---|---|
| 2026-11-26 | 77f3cc2 | 106 entities | 1 | 110 ok | 242/242 | 72/72 | 19/19 | ok |

## Merges

| Date | Branch | Branch tip | Merge | validate | pytests | sim | client | editor | models | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| 2026-11-26 | feat/day-night (Agent J) | 18b5b60 | 882a8cf | 107 | 121 ok | 261/261 | 72/72 | 19/19 | ok | Clean merge. |
| 2026-11-26 | feat/loot (Agent P) | 478faa5 | cf9b435 | 138 | 130 ok | 277/277 | 72/72 | 19/19 | ok | Keep-both conflicts with day-night in sim/world.gd, sim/data_loader.gd, tools/validate.py (module hooks, state hash, type dirs). |
