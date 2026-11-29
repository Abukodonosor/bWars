# QA report (Agent AE, branch fix/qa-sweep)

Baseline run on master 77f3cc2 (headless, before the user's no-tests order). Everything after that
was written and reviewed by reading only; each changed GDScript file passed
`godot --headless --check-only`. **None of the fixes below has been run yet.**

## Bugs

| # | Bug | Status | Commit |
|---|---|---|---|
| 1 | editor/tests/test_schema.gd and test_data_edit.gd did not compile (`DataRepo.open` untyped, so `:=` cannot infer under Godot 4.7) | fixed (verified: editor suite 29/29 before the order) | a7b4191 |
| 2 | Hidden by #1: editor "Add" templates lacked the required `collision`/`build`; balance test hard-coded old Soldier stats | fixed (verified) | a7b4191 |
| 3 | Test runners exit 0 when a suite fails to compile (it loads as an empty script) | fixed (verified with a broken probe suite) | 5cb990c |
| 4 | map_match, menu_map_input, render_lod, work_anim pass then abort 134 ("corrupted size vs. prev_size") at exit. All are map mode; the map-mode test that frees its scene first and has no GDScript Logger exits clean | fix written, **unverified**: `Driver.shutdown()` frees the match and removes the logger before quit; game.gd clears the map lambda in `EntityViews.height_at` on EXIT_TREE | 29d6ca6 |
| 5 | real_input_test "house gets built" flaky: waits on wall-clock frames with time_scale, while the client caps sim work per frame | fix written, unverified: `RealInput.sim_until` steps the sim by ticks | 57f9c82 |
| 6 | Commands from player -1 control neutral creeps; `players[-1]` reads the last player's bank | fixed, unverified | 0d65dfa |
| 7 | Out-of-range command type crashes the tick in `Command.describe()`; `issue(null)` crashes | fixed, unverified | 0d65dfa |
| 8 | Duplicate unit ids give one unit several orders / crew slots; huge id lists flood one rejection per id | fixed, unverified (cap `MAX_COMMAND_UNITS` = 512) | 0d65dfa |
| 9 | Move / attack-move / patrol / point-cast targets never clamped to the map (int32 overflow risk); formation slots used the raw target | fixed, unverified | a2536d1 |
| 10 | Air units hit by dash/knockback skip the terrain step and can leave the map | fixed, unverified | a2536d1 |
| 12 | SET_RALLY (new on master) puts an untyped Dictionary `pos` into a Vector2i: a non-point raises mid-tick; off-map rally points are not clamped | fixed, unverified | 8944bdb |
| 11 | ui_flow_test and playthrough failing for cooperative building | not reproduced: both passed on master 77f3cc2 (75/75, all milestones) | — |

## New test tooling (written, not run)
- `sim/tests/test_command_fuzz.gd` (in run_tests): regressions for #6-#10 plus a seeded fuzz (seeds 11, 23, 37, 41, 59; 360 ticks) with invariants and a two-run hash check.
- `sim/tests/sim_invariants.gd`: per-tick checks (resources >= 0, 0 < hp <= max, supply not growing past cap, velocity, map bounds, dangling attack targets; findings for stuck units and long >50% overlaps).
- `sim/tests/sim_matches.gd` (opt-in, heavy): AI-vs-AI on every map x faction pair x seed, determinism, command-log replay, slow ticks, results as markdown. Plays the combat bot (sim/ai/bot.gd, merged on master) on both sides; `difficulty=` picks its level. The fuzz also covers SET_RALLY, CLEAR_RALLY and CANCEL_MUTATE. The sim has no save/load, so only replay is round-tripped.

## Branch conflict scan (git merge-tree against master 77f3cc2)
Clean: feat/beetle-faction, feat/evolution-tree. Conflicts:
- feat/air-bees: many data/abilities and units files, schema/hero.schema.json, sim/abilities.gd, sim/tests/balance_matrix.gd, test_balance.gd, tools/validate.py
- feat/centipede-faction: docs/BALANCE_NOTES.md, sim/abilities.gd, sim/tests/run_tests.gd
- feat/combat-bot: client/scripts/game.gd, client/scripts/ui/start_menu.gd, sim/tests/run_tests.gd, tools/validate.py
- feat/demo-sandbox: game.gd, start_menu.gd, sim/command.gd, sim/tests/run_tests.gd, sim/world.gd
- feat/heroes-extra, integration/heroes-extra: schema/hero.schema.json, tools/validate.py
- feat/neutral-farming-bigmap: game.gd, start_menu.gd, BALANCE_NOTES, building/unit schemas, data_loader, game_data, map_setup, run_tests, world.gd, validate.py
- fix/playable: game.gd, sim/command.gd, sim/world.gd
sim/tests/run_tests.gd (suite list) is the most common clash; this branch also touches it, command.gd and world.gd.
Sent to integrator Agent AB (relay session claude_bug-wars-22). Since then master merged fix/playable,
visual-polish, heroes-extra and combat-bot; fix/qa-sweep has master merged in (994cd86) and now merges into
master cleanly.

## Known user-reported bugs
- (a) Models walk askew: Agent G's fix is merged with `client/tests/orientation_test.gd`; no extra test added.
- (b) Clicking a building in the build menu showed no ghost: fixed on fix/playable (merged), with
  `client/tests/click_hotkey_equivalence_test.gd` (every card button vs its hotkey). Not re-run here.
- (c) Workers needed for cooperative building: ui_flow_test box-selects a crew, places a Chitin Forge,
  checks the crew goes to build and a lone worker waits; playthrough selects a crew of 2. Both passed on 77f3cc2.

## Client flows (headless driver coverage, by reading)
| Scenario | Covered by |
|---|---|
| Start screen to match | menu_map_input_test, real_input_test, playthrough |
| Box select | ui_flow_test, real_input_test, menu_map_input_test |
| Right-click move | ui_flow_test, real_input_test, target_rings_test |
| Attack-move (A) | ui_flow_test, real_input_test, input_mode_flow_test, hover_flow_test |
| Stop (S), hold (H) | ui_flow_test, real_input_test |
| Build (B) with 1-3 workers | ui_flow_test (crew + lone worker), real_input_test (1), playthrough (crew of 2) |
| Click vs hotkey on every card | click_hotkey_equivalence_test |
| Mutate | ui_flow_test, real_input_test, playthrough |
| Hero ability | ability_flow_test |
| Shift-queue | ui_flow_test, ability_flow_test |
| Control groups | ui_flow_test, real_input_test, ability_flow_test |
| Idle worker button | idle_workers_flow_test |
| Edge scrolling | real_input_test, menu_map_input_test |
| Minimap click | real_input_test, playthrough, resource_flow_test |
| Rally routes | rally_route_flow_test |
| Fog toggle | **gap**: only the logic suite test_fog_client.gd; no driven toggle flow yet |
Not headless-reproducible: real screen pixels and window/OS cursor grabbing (screenshots are skipped headless).

## Still to do
- Run everything: sim/client/editor suites, the 4 exit-134 tests, real_input_test, then sim_matches.gd; fix what they show.
- Add a driven fog-toggle flow test.
- Re-run the bug (b) and orientation regressions together with this branch.

## Stabilization hunt (static, vs liked build 7a4de27)
Read every player-facing merge since 7a4de27: game.gd input/key routing, HUD scene and `%` names,
command card and hotkey table, input modes, placement ghost, selection, minimap, fog hooks.
- No merge damage found: no duplicate handlers or double-connected signals; every `%Name` used by the
  HUD resolves; hotkey table intact; key order is sub-page letters > spells > card.
- Behaviour changes that look like breakage but are by design:
  - Fogged units can't be clicked, and enemies that walk into fog drop out of the selection (fog merge aba01f3).
  - Rally is now a sim route: Shift adds waypoints and Ctrl+click removes one. On the building card,
    A is attack-rally and C clears the route (rally merge in c743340 / combat-bot).
  - The build ghost shows faded while the cursor is on the HUD (fix/playable 8ee79e9).
- Needs a run to confirm (can't be judged statically): the fog default (normal) on the demo base, and
  the F7 / eye toggle.

## All units can attack (user rule)
- Six healers had no attack: they now get a weak melee attack (f90e867). Hazards and ground pools are effects and are exempt.
- Idle workers and healers only fight back, for 3 s, within a short leash; the unit flag `worker_flees`
  makes them run instead (a6d5e23, sim/defender.gd). Gathering workers keep gathering, as in WC3 and SC2.
- The Attack button and the A key were already driven by data, so all units show them now.

## Full validation 2026-11-27 (master merged)
Final runs: sim 506/0, editor 29/0, python 240 OK. Client: 110 passed, 4 failed; the failures were
`test_fog_client` (fixed after the run) and the 3 `test_menu_layout` tests, left to Agent AH's menu rewrite.
Real bugs fixed (one commit each):
- 0 s `time_alive` became a 1-tick experience requirement, a phantom row (data_loader).
- Events raised between ticks were dropped, so a hero killed outside a step was never marked dead (world).
- Hero rules were checked after cost and supply, so the wrong refusal showed (world).
- Statics with `blocks_pathing` false (caches) were still solid (world).
- Paths never replanned when a blocker was removed (pathfinder `opened`).
- The Fallen Log footprint left a gap beside the ford (data).
- The bot ranked healers below plain fighters (ai/micro_score).
- `fortified` armour had no colour (client).
- The editor rejected neutral and pending hero factions (record_check).
- A bad `to_unit` was reported twice (tools).
- The demo arena and bot plans were not in the editor's JSON layout.
- About 410 ids had no icon: the generator now derives rule-based defaults (754 icons).
Test-only fixes: fusion fixtures split out of the evolution fixtures; stale expectations after the
Classic and stage 1 default changes and the all-units-attack rule; tests now opt in to parked features (`H.with_rules`).
Docs: the building catalog is generated (`tools/gen_buildings_catalog.py`) and split into `docs/buildings/`.
Still over 300 lines (not split here): `tools/gen_grand_meadow.py` (585), `docs/UNIT_ROSTER.md` (430, generated).

## Stabilization 2026-11-29 (Agent AY, fix/stabilize)

Baseline master af893a3: sim 468/12 fail (1 suite did not compile), client 105/8, editor 26/3, python 37 fail + 20 errors.
After: sim 485/0, client 113/0, editor 29/0, python 213 OK, data checks OK.
One line per root-cause fix:

- test_air_layer: `_area_reaches` became an instance method (alliances); the test calls it on `w.abilities`.
- test_balance: Blood Queen melee reach 1.6 -> 1.5 (melee cap); Rhino Beetle hp 540 -> 580 (lost to 3 Trapdoors by 2% after the fog sight change).
- test_coop_build: crews are per-race since 609959a; the shipped-crew test checks shape (range, feeder helper, town hall biggest crew); split into test_building_crews / test_coop_build_hash.
- test_healing: Lice Worker had no worker heal (new `parasite_blood_mend`); Cocoon Tender regains its tier-2 gate (`spider_mutation_tower_tier_2`); wasp worker heal cost 15 -> 14 (39% -> 42% of the Comb Nurse); test reads research tier gates.
- test_match_rules: Classic now has fog "normal" (stage 1); override and hash tests flip fog to "off".
- test_roster: Snare Weaver / Spitting Sniper mutations are looked up at spider_mutation_tower (moved in 7cc8f51).
- test_defender: six centipede/parasite/wasp healers get the 3-damage healer bite; pupae (stationary cocoons, no attack by design) are exempt.
- test_neutral_structures: under real rules fog is on, so the cache attack is issued after one step (was rejected "target is not visible"); plant tests split to test_neutral_plants.
- test_graphics: palettes moved to faction_palettes.gd; yellow ant head darkened to bronze (lum 0.48 -> 0.25, it matched grass/dirt/rock).
- test_icons: new order glyphs for `surround` and `cancel_cocoon` (glyphs_orders.py), icon for parasite_blood_mend; catalog tables split to catalog_tables.py.
- test_match_options / test_fog_client: fog is always on (default "normal", not a match option); saved-values test uses raids.
- test_menu_layout: the null root was the runner, not the menus: client run_tests/run_one now run in `_initialize` (main loop set); all three screens fit.
- test_json_io: data/maps/site_layouts.json was hand-wrapped; rewritten in the shared layout.
- test_schema: editor record check treated fusion recipes (no from/to) as self-mutations and rejected shared-pool heroes (faction "any"); fixed in record_check.gd.
- test_map_io: gen_map.py and gen_cave_map.py used json indent=1; they now use map_json.dumps and the ten maps are regenerated (same content).
- python test_validate (30 tests): combo-count check ran on packs without combos; now skipped there, counted only for factions in the pack, parasites added.
- test_validate_ai: over-crew test uses workers_max + 1 (ant house now takes 6).
- test_buildings_doc: catalog regenerated; test and generator read fusion recipes (inputs/outputs); new docs/buildings/parasites.md brief; termite/centipede/wasp briefs now checked too.
- test_evolution_tree / test_roster_doc: pupa metamorphosis edges get cost {} and their time (generator crashed); EVOLUTION_TREES.md and UNIT_ROSTER.md regenerated.
- Research was data only (no sim system): mutations with requires_research and every upgrade line could never be
  done in play. sim/research.gd adds it (RESEARCH command, one line per building, stat_mod effects by tag, unlocks).
