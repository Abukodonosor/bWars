# Cancelling and demolishing

Code: `sim/cancellation.gd` (commands, demolition clock), `sim/cancel_rules.gd` (resolving the data).
Tests are in `sim/tests/test_cancellation.gd`, with a one-off check in `sim/tests/_cancel_check.gd`.

## Data

`cancel_rules` in each faction file (`data/factions/<race>.json`). A building file may override any
part of it:

```json
"cancel_rules": {
  "construction": {"refund_pct": 60, "worker_loss": 0.3},
  "upgrade": {"refund_pct": 90},
  "queue": {"refund_pct": 100},
  "demolish": {"refund_pct": 30, "time": 10}
}
```

| race | construction | worker loss | upgrade | queue | demolish |
|---|---|---|---|---|---|
| ants, bees | 75 % | none | 90 % | 100 % | 30 % over 10 s |
| spiders | 70 % | none | 90 % | 100 % | 30 % |
| termites | 50 % | none | 90 % | 90 % | 30 % |
| centipedes | 75 % | 25 % | 90 % | 100 % | 30 % |
| wasps | 60 % | 30 % | 90 % | 100 % | 30 % |
| parasites | 65 % | 40 % | 90 % | 90 % | 30 % |

Resolution order: defaults (75 / none / 90 / 100 / 30 over 10 s), then the race, then the building.
The old `build.cancel_refund` field is no longer read.

**Worker loss.** Builders can only die when the site was **more than 30 % built**; earlier, every
builder survives. Each builder holding a slot gets one roll on the World rng stream, in slot order, so
results are deterministic and part of the state hash.

## Commands

| command | what it does |
|---|---|
| `Command.cancel_build(tick, player, building_id)` | Unfinished site: construction refund, the crew goes idle (some may die by race). Base regrowing in place: upgrade refund, back to the previous level. Building being demolished: the demolition stops and what was already paid stays paid. |
| `Command.cancel_upgrade(tick, player, building_id)` | Research in progress, or a base regrowing in place: upgrade refund |
| `Command.cancel_queue_slot(tick, player, building_id, slot)` | One production slot (0 = the unit in training): queue refund, its supply freed at once |
| `Command.demolish(tick, player, building_id)` | Finished building with an empty queue: the demolish refund is paid out evenly over the demolition time (exact in total), then the building is removed. While demolishing, it cannot train. |

Refunds round down per resource. Mutations keep their own cancel (`Command.cancel_mutation`).
Demolishing your last main base starts the baseless timer (docs/WIN_CONDITIONS.md).

## Events

`construction_cancelled` {id, building, player, refund, workers_lost}, `upgrade_cancelled` {id,
building, to, player, refund} (also sends `construction_cancelled`), `research_cancelled` {id,
player, upgrade, refund}, `production_cancelled` {id, player, unit, slot, refund}, `demolish_started`
{id, building, player, seconds}, `demolish_cancelled`, `demolished` {id, building, player, refund}.
Rejections use the usual `rejected` event.
