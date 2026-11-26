# Requirements tracker

Every user requirement discussed so far, mapped to the branch or commit that implements it.
Kept by the integrator (Agent AB); updated after each merge. Status: **merged** (on master),
**in branch** (done on a branch, not merged), **in progress** (owner still working), **not started**.

## Gaps (read first)

- **Not on master yet, branch ready or nearly:** catapult/archer ballistics (feat/unit-roster sim + feat/visual-polish client), shift rally
  routes and instant build ghost (fix/playable), orientation and attack-animation fixes
  (feat/visual-polish), demo sandbox.
- **Blocked on player text (game-text validator):** heroes-extra (Agent N asked).
- **Next up (owners should merge master):** bees, beetles, centipedes (unit-roster is now on master).
- **In progress:** combat bot, perf core, neutrals/bigger map.
- **Gaps with no owner:** none known. Loot pickups and glossary terms may still show stand-in
  icons until Agent O maps them. Hero item-slot unlocks (Queen L9, Matriarch L4/L9) do nothing
  since the loot pivot: needs a hero-design decision (no inventory).
- **Testing:** suites skipped by user order since the game-text merge; final QA pass pending.

## Tracker

| Requirement | Where | Status |
|---|---|---|
| Distinct models per unit and building | master (Agent G, one model per building 6f648de) | merged |
| Models walk straight (orientation/facing) | master 512c077 (sim facing); feat/visual-polish c336714, 1938806, 9f1947b, 58940bd, 574ac85 merged fb34551 | merged (untested) |
| Good attack animations | master 1a221ae; feat/visual-polish b1ae917 (exaggerated, land on hit event) merged fb34551 | merged (untested) |
| Catapult and archer ballistics | sim: feat/unit-roster 148f0e1, a107445 merged 2a5ef19; client arcs/models: feat/visual-polish 9e22145, d3adc89, 8c58f54 merged fb34551 | merged (untested) |
| WC3-style compact HUD (avatar, stats, spells, mutations, no inventory) | master 50a367d, 7f802c2; fix/playable 305397d (three frames, no inventory) | merged / in branch |
| Hotkeys A S B W, WASD not camera | master 1d6b091, 3774d8a | merged |
| Idle worker button | master 7ff9201 (F8) | merged |
| Edge scroll | master c33ed09 | merged |
| Shift-queued routes and building rally routes | master 457af38 (queued orders); fix/playable 54d24c9, 3830ebf, 56b57d7 | merged / in branch |
| Click puts the right mode | master 3774d8a (input-mode state machine) | merged |
| Build ghost on click | master 457af38, 231651c; fix/playable 25bde97 (shows at once) | merged / in branch |
| Tooltips and descriptions | master 652fb49, 27ac454..5596075; feat/game-text (placeholders, glossary, guide) | merged |
| Icons | feat/icons (Agent O) | merged |
| Group collision, 50% overlap limit | master ce20ec1 | merged |
| Cooperative building with 2-3 workers | master cd316b7, add7879 | merged |
| Healers single target and AoE; workers heal | master 7a4de27, 24a3395 (docs/HEALING.md) | merged |
| Heroes level 10, attributes, hybrid forms, unlocks | master (docs/HEROES.md) | merged |
| 3 heroes per faction | feat/heroes-roster (Agent W, 11 heroes, tavern mercenaries) merged ac83443; feat/heroes-extra (21 more) parked on integration/heroes-extra waiting for player text | merged (untested) / extra blocked on text |
| Evolution tree: traits, aspects, elements, XP gating, super forms | feat/evolution-tree (Agent S, docs/EVOLUTION_TREES.md) merged 766765d | merged (untested) |
| Day and night | feat/day-night (docs/DAYNIGHT.md) | merged |
| Fog of war with in-game toggle | feat/fog-of-war (Agent U, docs/FOG.md) merged aba01f3 | merged (untested) |
| Neutral creeps, raids, natural enemies | feat/neutral-farming-bigmap (Agent M) | in progress |
| Bigger map | feat/neutral-farming-bigmap | in progress |
| Bot that fights | feat/combat-bot (Agent X) | in progress |
| Game modes and mods (combat simulator) | feat/game-modes (Agent V, docs/MODES.md, docs/MODDING.md) merged aae6b07 | merged (untested) |
| Demo sandbox | feat/demo-sandbox (Agent T, docs/DEMO.md) | in branch |
| Faction: ants | master | merged |
| Faction: spiders | master | merged |
| Faction: centipedes | feat/centipede-faction (Agent R) | in progress |
| Faction: bees (air) | feat/air-bees (Agent Z) | in progress |
| Faction: beetles | feat/beetle-faction (Agent AA) | in progress |
| Unit roster (archers, siege, balance) | feat/unit-roster (Agent Q) merged 2a5ef19 | merged (untested) |
| Spell VFX | feat/spell-vfx (Agent L, docs/VFX.md) merged cc43d8b | merged (untested) |
| Loot as pickups (meat, poison, XP) | feat/loot (Agent P, docs/LOOT.md) | merged |
| Performance | master 199ecc4 and earlier; feat/perf-core (Agent Y) | merged (partial) / in progress |
