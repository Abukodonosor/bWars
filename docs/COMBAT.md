# Combat: rules, data fields, and the client API

How insects fight in the sim (`sim/combat.gd`), what data drives it, and what the client
may read to drive animation, VFX and sound. The client never reads combat internals: everything
it needs is in `world.events` (per step), `world.projectiles()` and a few `Entity` fields.

## Data fields

`attack` (on units, and on heroes under `base_stats`). Times in seconds, distances in world units.

| field | default | meaning |
|---|---|---|
| `kind` | `ranged` if `range` > 1.5, else `melee` | Melee strikes when the windup ends; ranged launches a projectile then. |
| `dmg`, `range`, `cooldown` | required | `range` is edge to edge (both radii are added). `cooldown` runs from one attack *start* to the next, so DPS = dmg / cooldown even with a windup. |
| `windup` | 0 | Time from attack start (animation) to strike/launch. At most `cooldown`. |
| `projectile_speed` | required on ranged | World units per second. |
| `homing` | true | Ranged only. Homing follows the target and misses only if it dies or vanishes. `false` = ballistic: flies to where the target stood at launch and misses if it moved off that spot (further than its radius). |
| `splash_radius` | none | Every valid enemy whose body overlaps this circle around the impact point takes full damage. No friendly fire. Works on melee too (cleave around the target). |
| `min_range` | 0 | Ranged only. No shots at targets closer than this. Units do **not** back off by themselves. |
| `can_target_ground` / `can_target_air` | true / false | Which layers the attack can hit (splash too). Replaces the deprecated `targets` list. |
| `damage_type` | `bite` melee, `pierce` ranged | `pierce`, `chitin`, `acid`, `poison`, `bite`. |
| `bonus_vs` | none | Target tag -> percent, e.g. `{"ranged": 125}`. Several matching tags multiply. |

Buildings may carry the same `attack` block (towers, traps). A finished building with one fights in place
like a unit (acquires within its range, winds up, strikes or fires) and never moves; unfinished sites do
nothing. Units rank anything that can hit them back, towers included, as top targets. Building attacks
emit the same events, with the building's id as `attacker`; a projectile's `attacker_type` is then the
building type id.

`armor_type` on units (default `medium`), buildings (default `structure`) and hero `base_stats`
(intended `hero`): `light`, `medium`, `armored`, `hero`, `structure`.

`data/combat/damage_table.json` holds the percent for every damage type against every armor type.
Damage per hit = `dmg x table% x bonus% ...` (one integer division at the end), then armor points
reduce it (6% per point, diminishing; at least 1 unless the table says 0%).

`tools/validate.py` also checks: projectile fields only on ranged attacks, `projectile_speed` on every
ranged attack, `windup <= cooldown`, `min_range < range`, no `targets` together with `can_target_*`,
and exactly one damage table.

## Sim rules

- **Attack cycle.** In range, beyond `min_range` and off cooldown: the attack starts (cooldown restarts
  now). After `windup` ticks the unit strikes or launches. While winding up a unit does nothing else.
  Any new order cancels the windup and refunds the cooldown; so does the target becoming invalid.
- **Melee** lands if the target is still within `range` + 0.5 at the strike, otherwise it whiffs.
- **Projectiles** are spawned at the attacker's position, move `projectile_speed` per tick, and resolve
  on arrival. They update before units each tick, so a shot fired on tick T first moves on T+1.
  A homing shot that has not arrived after 10 s fizzles. A projectile still lands (and splashes) after
  its shooter dies.
- **Auto-acquire** (idle and attack-move): enemies in sight that the unit can hit and that are outside
  its `min_range`, ranked: units that can hurt it back, then other units, then buildings; then nearest,
  then lowest id. A unit busy with a lower-ranked target re-checks for threats every 10 ticks.
- **Air.** Ground melee never hits a flyer, whatever its data says. Ballistic shells and their splash never
  hit flyers. Enemy area ability effects reach flyers only when the ability's `target_filter` names
  `air`. Full rules: docs/AIR.md.
- **No automatic kiting.** Ranged units stop at max range and stay there.
- Everything is integer, fixed-point and iterated in id order; projectiles are in `state_hash()`.

## Client API

### Projectiles: `world.projectiles()`

Array of `sim/projectile.gd`, in id order (their own id sequence, separate from entity ids). Not in
`world.entities()`: they are not selectable or targetable and don't count for victory.

| field | type | notes |
|---|---|---|
| `id` | int | Stable while in flight. |
| `owner` | int | Player of the shooter. |
| `attacker_id`, `attacker_type` | int, String | Shooter entity id (may be dead) and unit type id. |
| `target_id` | int | |
| `position` | Vector2i | Fixed-point. |
| `velocity` | Vector2i | Fixed-point movement in the last tick (zero on the launch tick). Use for facing and interpolation. |
| `aim` | Vector2i | Where it is flying now. |
| `speed` | int | Fixed-point per tick. |
| `homing` | bool | |
| `target_air` | bool | Target was flying at launch: aim at flight height. |

Interpolate between ticks like units: keep the previous `position` per `id`.

### Entity fields

- `windup_timer` (ticks left, 0 = not winding up) and `windup_target`: e.g. to hold an attack pose.
- `attack_target`: what the unit is fighting.

### Events (`world.events`, cleared every step; every event also has `tick`)

| type | fields | when |
|---|---|---|
| `attack_windup` | `attacker`, `target`, `kind` (`"melee"`/`"ranged"`), `windup_ticks`, `damage_type` | An attack starts: play the attack animation, timed to `windup_ticks`. |
| `attack_cancelled` | `attacker`, `target` | A windup was interrupted (new order, or target died/vanished). |
| `attack_hit` | `attacker`, `target`, `hit` (bool), `pos` | A melee strike resolves; `hit` false = whiff. |
| `projectile_spawned` | `projectile`, `attacker`, `target`, `pos`, `aim`, `speed`, `homing`, `target_air`, `damage_type`, `attacker_type` | A ranged attack launches. The projectile is in `projectiles()` from this tick. |
| `projectile_impact` | `projectile`, `attacker`, `target`, `pos`, `hit` (bool), `expired` (bool) | A projectile resolves and is removed. `hit` false = missed; splash may still land. `expired` = fizzled mid-air. |
| `damaged` | `id`, `attacker`, `amount`, `damage_type`, `splash` (bool), `hp` | Any HP lost to an attack (primary or splash), after the table and armor. |
| `died` | `id`, `type_id`, `kind`, `owner`, `killer`, `pos` | An entity was killed. `killer` may be a dead shooter's id. |
| `attacked` | `attacker`, `target`, `damage`, `ranged` | **Deprecated**, kept for `client/scripts/combat_fx.gd`: fires with a melee strike and with a projectile launch (`damage` 0 there). Move to the events above. |

Order within a tick: projectile events (impacts) first, then unit events in entity-id order.
