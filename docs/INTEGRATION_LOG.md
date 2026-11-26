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

## Test policy (2026-11-26, user order)

The user ordered rapid development: no Godot suites or test runs by the integrator (they overload
the machine). From the game-text merge on, a merge needs only: `python3 tools/validate.py`,
python syntax checks, and `godot --headless --check-only` on GDScript files touched while
resolving conflicts. Tests were skipped by the user's order; a final QA pass comes at the end.
Rows marked "skipped" below were not suite-tested.

## Merges

| Date | Branch | Branch tip | Merge | validate | pytests | sim | client | editor | models | Notes |
|---|---|---|---|---|---|---|---|---|---|---|
| 2026-11-26 | feat/day-night (Agent J) | 18b5b60 | 882a8cf | 107 | 121 ok | 261/261 | 72/72 | 19/19 | ok | Clean merge. |
| 2026-11-26 | feat/loot (Agent P) | 478faa5 | cf9b435 | 138 | 130 ok | 277/277 | 72/72 | 19/19 | ok | Keep-both conflicts with day-night in sim/world.gd, sim/data_loader.gd, tools/validate.py (module hooks, state hash, type dirs). |
| 2026-11-26 | feat/game-text (Agent N) | cb43d02 | f495f84 | 199 | 165 ok | 277/277 | 82/82 | 28/29 | ok | Last suite run before the order. Keep-both in tools/validate.py (DESCRIBED_TYPES now includes mutation and pickup) and tools/tests/test_validate.py. Editor suite now compiles (Agent N fixed it) and exposes the pre-existing stale test_balance_matches_notes (expects old Soldier stats); not caused by this branch. |
| 2026-11-26 | feat/icons (Agent O) | a335160 | fe22dba | 199 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Keep-both in client/tests/run_tests.gd; --check-only clean. Owner had merged master (day-night) and added healer icons; loot pickups and glossary terms may still use stand-in icons. |
| 2026-11-26 | feat/fog-of-war (Agent U) | f8e7ffb | aba01f3 | 199 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order (owner: sim green incl. 20 fog tests before the order; client side parse-checked only). Hand-resolved vs day-night/loot: combat acquire = fog can_see then world.vision_range(u); Command enum PICKUP, SET_FOG; hero loader keeps circadian + detection; state_hash = day_night, loot, vision. --check-only clean on 5 sim files. |
| 2026-11-26 | feat/game-modes (Agent V) | b21acd3 | aae6b07 | 205 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order (owner: mode/mod sim suites and pytests green before the order; UI parse-checked only). Keep-both in game.gd (launch opts fog + mode), start_menu.gd, world.gd (day_night/loot/vision + rules/victory/waves), validate.py, both test lists. Follow-ups: example mod text fixed for the game-text validator; combat acquire does distance before fog. |
| 2026-11-26 | fix/night-acquire (Agent J) | 274dc74 | 99ce444 | 205 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Clean. Acquire scan and _engage pre-filter use world.vision_range(u), so night sight above base sight finds targets (found by Agent U). Owner parse-checked. |
| 2026-11-26 | feat/evolution-tree (Agent S) | f0f4e8d | 766765d (via integration/evolution-tree 11a8483) | 248 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Merged after Agent N added player text (11a8483, text only). Code conflicts resolved (Command enum adds CANCEL_MUTATE; validate.py index includes ROOT_FILES + EVOLUTION_FILES). validate.py fails on game-text rules for evolution abilities/units; Agent N writing text on the parked branch. |
| 2026-11-26 | feat/heroes-roster (Agent W) | a0bc1e4 | parked: integration/heroes-roster e62db7f | 278 errors | - | - | - | - | - | NOT merged. Code conflicts resolved (HIRE command, air heroes + circadian + detection in hero loader, rules-aware max_heroes). validate.py fails on game-text rules; Agent W writing text on the parked branch. |
| 2026-11-26 | feat/heroes-extra | 5ccc940 | parked: integration/heroes-extra | 532 errors | - | - | - | - | - | NOT merged. Only conflict: schema/hero.schema.json (keep both). validate.py fails on game-text rules (211 status effects without text, 63 hardcoded numbers, 42 forms without tooltip). Needs text. |
| 2026-11-26 | feat/spell-vfx (Agent L) | 0e5b15a | cc43d8b | 248 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Clean merge (owner merged master 43d1baf, took master's combat_fx.gd). Abilities newer than 43d1baf (evolution) use the generic fallback VFX. Known sim quirks reported by L: buff_applied loses buff kind (_event won't overwrite type); self-cast ability_cast reports pos (0,0). |
| 2026-11-26 | feat/perf-core (Agent Y) | c8ea909 | e116d1c | 248 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Clean. Per-system tick profiler (World.prof_on), golden-hash harness, stress scenario, docs/PERF.md. Work in progress; more perf commits expected. |
| 2026-11-26 | feat/models-extra | 0efc098 | 476a3a8 | 248 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Clean. Centipede swarm unit, hero-form and building models (data arrives with feat/centipede-faction). |
| 2026-11-26 | feat/unit-roster (Agent Q) | 435e51a | 2a5ef19 | 309 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Owner merged master 43d1baf and added text. Conflicts vs evolution-tree resolved: kept evolution's MutationDef/ExpReq/trait classes and its mutation_rules MUTATE path; folded roster's MutationDef.requires (building tier gate) into mutation_rules.order_error via world.mutation_missing. Open: Widow damage 31 balance fix unverified; new unit ids need Agent G model scripts. |
| 2026-11-26 | feat/heroes-roster (Agent W) | a0bc1e4 | ac83443 (via integration/heroes-roster f555340) | 413 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Merged after Agent W added player text (f555340). Command enum now ... SET_FOG, CANCEL_MUTATE, HIRE; docs keep both. Open: hero duel matrix never run; 27 hero model ids need Agent G; icons need Agent O. |
| 2026-11-26 | feat/visual-polish (Agent G) | 8c58f54 | fb34551 | 413 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Orientation fixes (facing in angle units, bank into turns, facing tests), exaggerated attacks landing on the hit event, catapult/archer ballistic arcs, siege catapult models, unit contact discs. entity_views.gd: disc and hover ring use root.visible (fog-aware) instead of not e.hidden. docs/VFX.md keeps both. |
| 2026-11-26 | fix/playable (Agent I) | 25bde97 | 8ee79e9 | 413 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Rally routes (SET_RALLY/CLEAR_RALLY), WC3 three-frame HUD with no inventory, instant build ghost. Kept master's mutation_rules path and added world._send_along_rally for mutated units there; game.gd keeps fog toggle key and card sub-page hotkeys. |
| 2026-11-26 | feat/heroes-extra | 5ccc940 | 62413b8 (via integration/heroes-extra 7762607) | 586 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Agent N wrote the player text (7762607, text only). validate.py hero check combines roster (mercenary, pending_faction, collision layer, affinity) and extra (hire block, depends_on, requires). |
| 2026-11-26 | feat/combat-bot (Agent X) | fc0cb46 | c743340 | 599 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Owner merged master 0488e5e and fitted difficulty/personality pickers into the mode-first start menu; bot created behind rules.ai_enabled, defaults to rules.ai_difficulty. Clean merge on current master; --check-only clean on game.gd, start_menu.gd, sim/ai. |
| 2026-11-26 | fix/qa-sweep (Agent AE) | 027feb1 | e0bcbc9 | 599 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Command envelope checks, command fuzz + full-match harness, test runners fail on suites that don't compile, docs/QA_REPORT.md. Resolved: real_input_test uses sim_until; editor templates take the QA build block + master's TEXT_TODO text; Command.describe keeps aspect. |
| 2026-11-26 | feat/combat-bot (Agent X) | c7aec2e | 63efcd8 | 599 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Follow-up: bot perception uses world.vision when shroud is on and ignores the human's reveal_map. Clean. |

## Housekeeping

- 2026-11-26: removed merged, clean worktrees bug-wars-agent-h (feat/sim-pace-perf), -j (feat/ranged-melee-combat), -j2 (feat/cooperative-building), -k (feat/healers; only generated .uid files). Branches kept. bug-wars-agent-g and -i stay (agents G and I still active).

## Waiting on owners (2026-11-26)

- feat/demo-sandbox: merged (4ed9f5a).
- feat/neutral-farming-bigmap: merged (906a989).
- feat/centipede-faction (Agent R), feat/beetle-faction (Agent AA): asked to merge master and add text.
- feat/air-bees: merged (38de43e).
| 2026-11-26 | feat/air-bees (Agent Z) | 38de43e | a9c0271 | 667 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Clean merge; owner merged master 0488e5e, added text, bee evolution traits and the Sky Hornet super form. Follow-up: gen_evolution_doc.py loads every data type (crashed on glossary/AI data); EVOLUTION_TREES.md regenerated. run_tests/balance_matrix unverified for air. |
| 2026-11-26 | feat/demo-sandbox (Agent T) | 4ed9f5a | 72dda7d | 667 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Owner merged master 075e028 and integrated: DEBUG command last, snapshots carry aspect and rally, sandbox buttons on the mode picker, Fog button = F7, tour forces --fog=off. validate_maps OK (2 maps incl. demo_arena). Demo tour end hash will differ from the old 2829975391; only a mismatch between the test's two runs is a failure. |
| 2026-11-26 | feat/neutral-farming-bigmap (Agent M) | 906a989 | 2ec681b | 829 | skipped | skipped | skipped | skipped | skipped | Tests skipped by user order. Owner merged master 0488e5e (loot drops, sleep from day-night, raid pressure from rules, neutral_copies, text). Resolved vs bees/sandbox: validate.py keeps bees' movement/hover/air checks then adds creep, raid rules and camp preset checks; state_hash neutral before the sandbox debug hash; PLAYING.md keeps both. validate_maps OK (3 maps incl. Grand Meadow 128x128). Neutral, structure and raid tests unrun. |
