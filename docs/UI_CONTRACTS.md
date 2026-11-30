# Sim contracts the client codes against (Agent BD)

The client never edits `sim/`. Where a feature needs sim support that Agent BC
is building, the client uses the names below and checks for them first
(`client/scripts/sim_contract.gd`: `has_func`, `command`, `arg_count`; key /
property checks on events and Rules), so it runs the same before and after the
merge. If a name changes on the sim side, change it here and in the file noted.

## Match end (client/scripts/game/match_end.gd)

| Name | Shape | Client use |
|---|---|---|
| event `game_over` (exists) / `match_over` | `winners: Array[int]`, optional `reason: String`, optional `result: "error"` + `error: String` | final result screen; an error shows `MATCH ENDED: error: <reason>` |
| event `player_defeated` (exists) | `player`, optional `reason` | local player out while the match goes on: DEFEAT at once, allies play on |
| events `baseless_started`, `baseless_tick`, `baseless_cleared` | `player`, `seconds_left` (or `ticks_left`), optional `pos: Vector2i` | top-bar "No base: 4:12 left", warning, minimap ping |
| `Command.surrender(at_tick, by_player)` | builder | pause menu Surrender (without it: a local defeat, sim paused) |

## Orders (client/scripts/order_actions.gd)

| Name | Shape | Client use |
|---|---|---|
| `Command.attack(at_tick, by_player, ids, target, shift, force)` or `Command.force_attack(at_tick, by_player, ids, target, shift)` | builder | force attack on own / allied targets (A-click, Ctrl+A, Ctrl+right-click) |
| `Command.follow(at_tick, by_player, ids, target, shift)` and `Entity.Order.FOLLOW` (target in `target_id`) | builder, enum | F / Follow / double right-click; follow line reads the order (fallback: a move + client-side link) |
| `Command.cancel_train(at_tick, by_player, building_id, slot)` | builder; slot 0 = the unit in training | queue slot x / right-click, Backspace (last slot), card x |
| `Command.demolish(at_tick, by_player, building_id)` | builder | Demolish button with a confirm card |
| `BuildingDef.demolish_refund` (percent) | optional data field | refund shown on Demolish |
| `BuildingDef.consumes_builder` (bool) | optional data field | cancelling such a site asks first (the worker is lost) |
| production queue cap: `Rules.max_queue` (preferred) or `World.MAX_PRODUCTION` | int, 10 requested | queue row length, Ctrl+Shift+click fills to it |

Shift+click on a train button queues 5, Ctrl+Shift+click fills the queue;
the client sends one `Command.train` per unit, spread over the selected
buildings.

## Tuning

See docs/TUNING_UI.md (`tuning_preset`, `tuning`, `Rules.tuning_values()`,
optional live hooks `Command.debug_tuning` / `World.set_tuning`).
