# Construction: rules, data fields, and the client API

How workers build in the sim (`sim/construction.gd`) and what the client may read and send. The
client never writes to entities: it sends commands and reads entity fields and `world.events`.

## Data: `build` on buildings

| field | default | meaning |
|---|---|---|
| `workers_required` | required | Workers that must be on site before construction progresses. |
| `workers_max` | `workers_required` | Most workers that can build at once (= build slots). |
| `time` | required | Seconds to build with exactly `workers_required` workers. |
| `speedup` | 0 | Percent the first extra worker adds. The k-th extra worker adds `speedup / k`. |
| `cancel_refund` | 75 | Percent of the cost returned on cancel. |

Old data with only `build_time` is a one-worker build. With neither field, workers can't build the building
(map structures). Speeds in percent of the base rate: `BuildingDef.build_rate_percent(workers)`.

## Rules

- **Placing.** `Command.build_group(tick, player, worker_ids, type, pos)` (or `Command.build` for one).
  Every worker walks to the spot. The first to arrive re-checks placement, pays and lays the foundation
  (`construction_started`), and the rest join that same site. Placement and footprint use the building
  `radius` (to be swapped for Agent H's collision footprint when that lands).
- **Slots.** A site has `workers_max` slots on its edge: front, back, sides, then diagonals
  (`Construction.slot_position`). A worker claims the first free slot, walks to it, and counts as building
  once it is there (or as close as it can get). A worker that finds every slot taken is rejected
  ("no room to build: site is full") and goes idle.
- **Rate.** Each tick the site adds `build_rate_percent(active)` work. HP grows from 10% with progress.
  Below `workers_required` it waits: no progress and no loss.
- **Leaving.** Any new order, stop, death or the site disappearing frees the worker's slot that tick.
  The site pauses if the crew drops below the minimum.
- **Joining late.** `Command.build_resume(tick, player, worker_id, site_id)` (right-click a site; the client
  already sends this) or `Command.join_build(tick, player, worker_ids, site_id)`.
- **Shift-queue.** All of the above accept `shift`. Queued builds and joins start when the worker's
  current order ends.
- **Cancel.** `Command.cancel_build(tick, player, site_id)` refunds `cancel_refund`% of the cost (rounded
  down per resource), sends the crew idle and removes the site. It is not a kill (no `died` event).
- **Done.** `construction_finished`, then the crew goes idle (or on to queued orders).

## Client API

### Site fields (`Entity`, kind BUILDING, `constructing == true`)

| field | meaning |
|---|---|
| `build_progress` / `build_total` | Work done / needed. Use the ratio for bars (not ticks). |
| `build_slots` | Worker id per slot, -1 = free. Size = `workers_max`. |
| `build_active` | Workers building right now. Show "active / required" from `data.buildings[type].workers_required`. |
| `build_rate` | Current rate in percent (0 while waiting). |
| `build_waiting` | True while below the required crew: show the waiting state. |

### Worker fields

`build_slot` (-1 = none) and `build_joined` (reached its slot and is building), e.g. to play a build
animation only while `build_joined`.

### Events (`world.events`; every event also has `tick`)

| type | fields | when |
|---|---|---|
| `construction_started` | `id`, `builder`, `building`, `player`, `workers_required`, `workers_max` | Foundation laid and paid. The site starts in the waiting state. |
| `construction_worker_joined` | `id`, `worker`, `slot` | A worker reached its slot and starts building. |
| `construction_worker_left` | `id`, `worker`, `reason` (`"reassigned"` / `"died"`) | A building worker left the site. |
| `construction_paused` | `id`, `active`, `required` | A running site dropped below the required crew. |
| `construction_resumed` | `id`, `active`, `rate` | The site (re)starts or its rate changes (crew grew or shrank above the minimum). |
| `construction_progress` | `id`, `progress`, `total`, `active`, `rate` | Once a second while building. |
| `construction_finished` | `id`, `building`, `player` | Complete. This is the "completed" event; the name is kept for existing client code. |
| `construction_cancelled` | `id`, `building`, `player`, `refund` | Cancelled by its owner; `refund` is `{resource: amount}`. |
| `rejected` | `reason`, `player`, ... | e.g. "no room to build: site is full", placement errors on arrival. |
