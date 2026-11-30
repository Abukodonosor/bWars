# Win conditions

Code: `sim/win_conditions.gd` (the rule), `sim/main_base.gd` (what a main base is, the rebuild gate),
`sim/ai/base_rebuild.gd` (the bot), tests in `sim/tests/test_win_conditions.gd`, and a one-off check
in `sim/tests/_win_check.gd`.

## Default: `base_loss_or_all_buildings`

A player is **defeated** when either of these happens:

- **(a) No main base for `baseless_seconds` (300 = 5 min of game time).** A main base is a race's T1
  or T2 hall, marked `"is_main_base": true` in data: ant_hive and ant_great_mound, spider_nest and
  spider_high_citadel, the termite cathedral levels, centipede_hollow and centipede_deep_hollow,
  wasp_paper_nest and wasp_paper_palace, parasite_host_mound and parasite_host_colony, bee_hive. It
  counts once finished. A base regrowing to its next level still counts; a new hall under
  construction does not. Expansion anchors (feeders) never count. The timer starts when the last main
  base dies, and it stops and resets once a new one is finished. It only runs for a player who has had
  a main base.
- **(b) Every building is gone, sites included.** Defeat is immediate.

Units alone never keep a player alive. When a player is defeated, their buildings are destroyed and
their units stay. A team loses when all its players are defeated; the last team standing wins.

Other selectable conditions (`win` in the rules block):

| `win` | rule |
|---|---|
| `base_loss_only` | (a) only. The old name `destroy_main_base` means the same. |
| `destroy_all_buildings` | (b) only (the old default) |
| `survive_n_minutes` | (b); every player still standing at `survive_minutes` wins. The old name `survive` means the same. |

Match options: `baseless_seconds` (0..3600, default 300), `allow_extra_main_bases` (default false).

## Rebuilding

Every race can rebuild its T1 hall with a normal build command. It uses the usual hall cost and build
time and needs 2 workers. While a player has a main base, or a hall site, a new T1 hall is refused
("you already have a main base") unless `allow_extra_main_bases` is on. Upgrades in place are not
affected. UI: hide or grey out the T1 hall button when
`MainBase.build_error(world, player, type_id)` is not empty.

Without a main base a race usually has no drop-off, so income stops. Keep the hall's cost in the bank.
The bot saves it (soft reserve) once its last main base is below 50 % HP, and rebuilds at its start
position as its top build priority. It never hides units. With the gate on, bots on maps without
expansion sites found colonies with their feeder instead of a second hall.

## Events

| event | fields |
|---|---|
| `baseless_started` | player, seconds_left |
| `baseless_tick` | player, seconds_left (each game second) |
| `baseless_cleared` | player |
| `player_defeated` | player, reason (`baseless` or `all_buildings_destroyed`) |
| `match_over` | winner (-1 = several or draw), winners, reason (also `time_up`) |
| `game_over` | winner, winners (kept for the existing client) |

HUD query: `world.victory.baseless_seconds_left(player)` (-1 = no timer).
