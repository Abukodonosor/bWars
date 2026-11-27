# Integration log

The integrator (Agent AB) merges feature branches into master after a trial merge in
`.worktrees/integration`. Per-merge history lives in `docs/log/<date>.md` (newest:
[2026-11-26](log/2026-11-26.md)). Requirement status: [REQUIREMENTS_TRACKER.md](REQUIREMENTS_TRACKER.md).

## Stage 1 policy (user decision)

Master stays a simple classic RTS (reference tag classic-stable). Merge only fixes and what the
simple game needs; feature branches are parked in [ROADMAP.md](ROADMAP.md).

## Checks per merge

- Since 2026-11-26 (user order, rapid development): no test suites. Only `python3 tools/validate.py`,
  `tools/validate_maps.py`, Python syntax and `godot --headless --check-only` on touched scripts.
- A final QA pass runs the full suites later.

## Known flaky / non-blocking

- `editor/tests` `test_balance_matches_notes`: stale (expects the old Soldier stats). Pre-existing.
- `ui_flow_test`, `real_input_test` timing checks; `map_match_test` exit 134 at shutdown. Retry once.

## Waiting on owners

- feat/centipede-faction (Agent R), feat/beetle-faction (Agent AA): merge master, add text.

## Open issues for QA

- Hero duel matrix never run; demo tour hash changed (only intra-test mismatch fails).
- Sim: buff events lose the buff kind; self-cast `ability_cast` reports pos (0,0) (Agent L).
- New hero/unit ids need models (Agent G) and icons (Agent O).
- Queen/Matriarch item-slot unlocks do nothing since the loot pivot (design decision).
