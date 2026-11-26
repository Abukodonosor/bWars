# Game modes

A game mode is a data-driven ruleset: `data/modes/<id>.json`, checked against
`schema/mode.schema.json` and by `tools/validate.py` (rules a schema cannot
express: per-kind win condition fields, faction, species and unit references,
waves need the AI slot off). The start screen opens on the mode picker; the
picked mode, plus any Customize overrides, becomes the match's `Rules`.

The combat-simulator vision (docs/VISION.md) is the `combat_sim` mode, not a
separate game or mod: pick another card to play differently.

## Shipped modes

| id | What it is |
|---|---|
| `combat_sim` (default) | The vision: 4 workers and 150/100, a 400-point army and a hero from the first second, raid pressure high, fog and day/night (6 min cycle) on, evolution gated by combat XP, heroes to 10, Faster speed, income cap 1500. |
| `classic` | WC3/SC2 economy first: 8 workers, 500/300, raids low, no free hero, evolution not gated, loot on. |
| `skirmish_sandbox` | No pressure: 5000/5000, every mutation building at start, fog off, no day/night, raids off, AI passive. |
| `survival` | Solo or co-op: no enemy base; waves from the opponent's start every 45 s (+20% each); survive 15 minutes. |
| `arena_duel` | No economy and no buildings: a 1200-point army and a level 5 hero each; kill the enemy hero or wipe them out; 5-minute rounds (most kills wins at the limit). |
| `gauntlet` | A fixed 2000-point army and a level 3 hero against 10 escalating waves; survive 7:30. |

Mods can add modes (the example mod adds `ex_blitz`); see docs/MODDING.md.

## Mode file

```json
{
  "id": "my_mode", "name": "My Mode", "order": 60, "icon": "shield",
  "description": "Shown on the card and in F12.", "tooltip": "One line.",
  "rules": { "fog": "off", "raids": { "pressure": "brutal" } }
}
```

Every field of `rules` is optional; missing fields keep the defaults in
`sim/rules.gd` (`Rules.DEFAULTS`), which are exactly how the sim played before
modes existed. Icons: `crossed_mandibles`, `hive`, `flask`, `shield`, `swords`,
`skull`, `lightning` (anything else draws a plain glyph).

| Rule | Meaning | Read by |
|---|---|---|
| `economy.enabled` | false: gathering is rejected | `World._gather_error`, `Rules.gather_amount` |
| `economy.start_resources` / `start_workers` / `start_buildings` | replace the faction start block | `Rules.start_block` in `MapSetup.populate` |
| `economy.gather_rate_percent` | resource per worker trip | `World._update_gather` |
| `economy.income_cap` | most of each resource a player can hold | `World.add_resources` |
| `supply_cap` | hard supply ceiling | `World.max_supply` |
| `fog` | `normal`, `explored`, `off` | fog of war (integration point below) |
| `day_night.enabled` / `cycle_seconds` | clock on/off and cycle length (ratio kept) | day/night (integration point below) |
| `raids.pressure` | `off`, `low`, `normal`, `high`, `brutal` | raid director (integration point below) |
| `neutrals.density_percent` | 0 to 200% of the map's creeps | `MapSetup.populate` |
| `heroes.allowed` / `max_heroes` | hero limit | `Heroes.max_heroes` |
| `heroes.max_level` | level cap | `Heroes.level_cap` |
| `heroes.start_with_hero` / `start_level` | free hero at the start, levelled | `ModeSetup.spawn_extras` |
| `evolution.xp_gating` / `super_forms` / `elements` | evolution switches | evolution (integration point below) |
| `loot` | drops on/off | loot (integration point below) |
| `game_speed` | default speed of the match | start screen (`--speed`) |
| `win_conditions`, `time_limit_minutes` | see below | `sim/win_conditions.gd` |
| `factions.allowed` / `species` | sides offered | start screen |
| `maps.ids` / `min_players` / `max_players` | maps offered | start screen |
| `ai.enabled` / `difficulty` | AI on/off; difficulty for the AI | `game.gd`; difficulty is an integration point |
| `army.budget` / `army.units` | start army bought with points (food + minerals, mutation chain included) / fixed units | `ModeSetup.draft_army` |
| `waves.*` | scripted waves from the opponent's start | `sim/waves.gd` |
| `sandbox` | every mutation building at start | `game.gd` (as `--sandbox`) |

## Win conditions

Any listed condition ends the match. Elimination kinds knock a player out and
the last one standing wins; the others win outright.

| kind | Fields | Rule |
|---|---|---|
| `destroy_all_buildings` | | out once every building is gone (had one) |
| `destroy_main_base` | | out once the first drop-off building (the hive) dies |
| `kill_hero` | | out on the first death of one of your heroes |
| `eliminate_all` | | out once no units and no buildings are left |
| `survive` | `minutes` | everyone still standing wins at that time (co-op) |
| `kill_units` | `count` | first to kill that many units of other players |
| `hold_points` | `seconds`, `count`, `points [{x,y,radius}]` | hold `count` points alone for `seconds` in a row; no points = map centre |

`time_limit_minutes`: at the limit the standing player with the most kills
wins; equal kills is a draw. The waves owner is never knocked out and never
wins by surviving. `World.victory.result_for(player)` gives
"victory" / "defeat" / "draw"; `victory.winners` lists every winner.

## Determinism

`World.set_rules(rules)` is called once, right after `World.new` and before
anything spawns. The rules (canonical JSON), the mod set hash, the win state
and the wave state are part of `World.state_hash()`, so two runs with the same
seed, mode, mods and commands hash the same, and a peer with different rules
desyncs on the first tick. `rules.match_record()` is what a replay header or a
lobby must store (`Rules.from_record` rebuilds it).

## Launching a mode

`godot --path client -- --map=<map> --you=red_ants --ai=spiders --mode=survival`
`[--rules='{"fog":"off"}'] [--mods=example_mod]`. Without `--mode` the match uses
default Rules (the editor's Play from here keeps working unchanged).

## Integration points for other agents

These systems are not on master yet. `Rules` carries their switches with
defaults so the sim works without them; wire them like this when they merge:

- **Day/night (feat/day-night):** nothing to do. `World.set_rules` calls
  `configure_day_night(rules.day_night_settings(data.day_night))` when the
  World has that method. Map overrides of the clock should be applied before
  the rules (the mode wins), or merged into `base`.
- **Fog of war (feat/fog-of-war, `sim/vision.gd`):** expose the Vision object
  as `World.vision`; `set_rules` then calls `vision.configure(rules.fog_settings())`
  (`{"mode": "normal"|"explored"|"off"}`). Create `vision` in `World._init`,
  before `set_rules` runs.
- **Raids and pressure (neutrals / raid director):** read
  `world.rules.raids_enabled()` and `world.rules.pressure_level()` (0 off ..
  4 brutal) to scale raid size, interval and roaming threats. Mode waves
  (`sim/waves.gd`) are separate and only run in survival / gauntlet.
- **Neutral camps (feat/neutral-farming-bigmap):** creeps placed through
  `map.units` are already thinned by `neutrals.density_percent`; camps
  spawned by the neutral system should use `rules.neutral_copies(i)` in
  camp order.
- **Evolution (feat/evolution-tree, `sim/mutation_rules.gd`):** gate
  tier 2+ mutations on combat XP when `rules.evo_xp_gating`, refuse
  super forms when `not rules.evo_super_forms`, and treat element traits as
  absent when `not rules.evo_elements`.
- **Loot (feat/loot, `sim/loot.gd`):** drop nothing when `not rules.loot`.
- **AI (sim/ai or editor SkirmishAI):** take `rules.ai_difficulty`
  (`easy`, `normal`, `hard`, `brutal`) in the constructor; `game.gd` already
  skips the AI when `rules.ai_enabled` is false.
- **Demo / Sandbox (feat/demo-sandbox):** the World constructor gains a
  sandbox flag there; keep calling `set_rules` after construction. Its
  "Demo / Sandbox" and "Watch demo" buttons belong on the mode picker footer:
  `mode_select.add_footer_button(text, callable, tooltip)` in
  `start_menu.show_mode_select()`. The arena should use `Rules.new()` or the
  `skirmish_sandbox` mode. Its `_check_victory()` guard (`if not sandbox`)
  stays as is: the mode win logic lives inside `_check_victory`.
- **Replays / lockstep:** store `world.rules.match_record()` in the header;
  refuse to play when the local mod set hash (`Mods.load_active(...)["hash"]`)
  differs from `mods_hash`.
- **HUD (Agent I):** the only HUD-side hook is `help_panel.extra_pages`.
  `MatchMode.decorate_hud` adds a `ModeLabel` to `%TopBar/Row`; move it if the
  top bar layout changes. Waves can show `world.waves.seconds_to_next()`.
