# Surround and isolate

Ring an enemy with your units and it cannot move. Code: `sim/encircle.gd`
(status), `sim/ring_contact.gd` (solid enemy contact), `sim/surround.gd`
(orders and ring assignment), `sim/ai/micro_surround.gd` (bot).
Check: `godot --headless --path client -s res://sim/tests/_surround_check.gd`.

## Physical rule
- Ground units of hostile players are solid walls for each other: the one that
  walked (or was shoved by its own side) into the contact takes the whole
  push-out, so no unit is pushed through or slid aside by the other team. Hold
  position, planted ring members and `can_be_pushed: false` never move; two
  still bodies split evenly. Friendly pushing (mass x state) and neutral
  creeps work as before.
- A stalled walker blocked by an enemy ring steers to the nearest open sector
  (no sliding along the ring), or stops (BLOCKED) when every sector is shut.
  The nav grid is shared by all players, so enemy bodies are not stamped into
  it; this local sector check is the escape planner.

## Encircled status
Every `interval_ticks` (staggered by id), for each ground unit with an enemy
body within `reach`: 12 sectors; a sector is blocked by an enemy ground body
(grown by half the unit's radius, so a gap wider than that radius stays open;
one body never covers more than half) or, once a body is near, by walls,
water, cliffs, footprints and the map edge. Walls alone never encircle.
- `encircled`: blocked share >= `threshold_percent` + `encircle_resist`
  (unit field, default 0; heroes and `boss` units default to
  `hero_resist_percent`, so 90%). One sector of hysteresis.
- While encircled: no walking (orders that move end cleanly; an out-of-reach
  attack target is dropped so it fights the ring; taunted units stay put), no
  tunnels unless it has the `burrow` or `tunneler` tag. It still attacks and
  casts. Carry lifts it out (carried units are hidden, so freed).
- `isolated` (tracked while encircled): no friendly unit within
  `isolation_radius`. Encircled and isolated takes `isolated_damage_percent`
  more damage.
- Never encircled: air, burrowed, hidden, tunnelling units.
- Counterplay: kill a ring member (the gap opens), burrow, carry, fly.

## Orders
`Command.surround(tick, player, ids, target, shift, hold_ring)`: SURROUND or
HOLD_RING. Members on one target share a ring: melee at contact, ranged at
attack range behind. `Surround.assign(center, units)` sorts by bearing and
rotates evenly spaced slots to the circular mean, recomputed each tick, so
the ring re-forms as units die and follows the target. HOLD_RING ends after
`hold_ring_seconds`. Shift queues like any order.

## Data (`data/rules/rules.json` "encircle")
| key | default | meaning |
|---|---|---|
| sectors | 12 | angular sectors |
| threshold_percent | 75 | coverage that encircles |
| hero_resist_percent | 15 | default resist for heroes/bosses |
| reach | 0.5 | edge gap within which bodies count |
| isolation_radius | 6 | no friend within: isolated |
| isolated_damage_percent | 15 | extra damage taken |
| interval_ticks | 5 | ticks between evaluations |
| bot_escape_percent | 50 | bot pulls a unit out above this |
| bot_min_melee | 4 | melee the bot needs to surround |
| hold_ring_seconds | 12 | Hold Ring duration |

## Client hooks
- `entity.encircled`, `entity.encircle_pct`, `entity.isolated`,
  `entity.encircle_mask`; events `unit_encircled {id, pct, isolated}`,
  `unit_freed {id}`.
- Hotkey table `"surround": [9, "U"]`; card button; `game_actions.surround()`
  rings the hovered enemy, else the nearest one; Ctrl+right-click an enemy
  (`orders.gd smart`).
- `scripts/encircle_rings.gd` (chained red ring and lock, added by
  `target_rings.gd`); tooltip line from `surround_orders.gd hint()`.

## Bot
Four or more nearby melee units ring an isolated worker away from its
buildings, a siege unit, a healer or a hero. A unit at 50% coverage or more
that is not yet locked walks back to its friends.

## Notes
State hashes change wherever hostile ground units touch (new contact rule)
and whenever a unit has a ring mask, so golden hashes need a refresh.
