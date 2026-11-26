# Heroes, abilities and micro: API

Owner: Agent K. Sim files: `sim/abilities.gd`, `sim/heroes.gd`, `sim/ability_state.gd`, `sim/micro_orders.gd`.
Client files: `client/scripts/ui/ability_bar.gd`, `client/scripts/ui/hero_panel.gd`,
`client/scripts/ability_input.gd`, `client/scripts/ability_orders.gd`. All numbers live in `data/`.

See `docs/HEROES.md` for levels, attributes, forms and unlocks.

## Data model
- **Hero** (`data/heroes/*.json`). The loader registers it twice: as a `UnitDef` tagged `hero` (stats from
  `base_stats`), so training, combat, selection and models need no special case, and as a `HeroDef`
  (`per_level` growth, `xp`, `revive`, `max_level`, `ultimate_level`, `ability_level_step`).
  `abilities` = 3 regular + the ultimate last; `aura` is innate and ranks up every `ability_level_step` levels.
  Heroes level 1 to 10 (`max_level`), one skill point per level (10 in total). Rank n of a regular ability
  needs hero level `1 + step*(n-1)` (1/3/5, 3 ranks each); ultimate rank n needs `ultimate_level + step*(n-1)`
  (6/8/10, 3 ranks). That is 12 ranks for 10 points, so every build skips two ranks: the choice is the point.
  XP: `xp.table` holds the total XP for each level 2..10 (WC3 curve 200, 500, 900 ... 5400; each step costs
  100 more). Kill XP is split between the killer's heroes in `xp.radius`; creeps give `creep_percent`; and
  `level_falloff_percent` removes that much per level the hero is above the victim (unit level = its `level`
  field, else tier), floored at `min_percent`, so a level 10 hero cannot farm small creeps.
- **Ability** (`data/abilities/*.json`). Cast types:

  | data | cast type |
  |---|---|
  | `kind: target`, `target: unit` | target_unit |
  | `kind: target`, `target: point` (+ `radius`) | target_ground / area |
  | `kind: target`, `target: self` (+ `radius`) | no_target (around the caster) |
  | `toggle: true` | toggle (flips at once, keeps the current order) |
  | `kind: aura` | passive aura for allies in `radius` |
  | `kind: passive`, `trigger: on_attack` | rides on the unit's hits (on units and buildings; enemy effects land on units only) |
  | `kind: passive`, `trigger: on_death` | fires where the unit fell, also when it killed itself (kamikaze bursts) |

  Fields: `mana`, `mana_per_level`, `cooldown`, `cooldown_per_level`, `cost` (resources), `range`, `radius`,
  `cast_time` (windup), `channel_time` + `channel_interval`, `autocast`, `max_level`.
- **Effects**: `damage` (spell damage, ignores armor), `heal`, `mana`, `dot` (`dps`), `stat_mod`
  (`stat`: damage, armor, speed, attack_speed, hp_regen, mana_regen; `mul` and/or `add`), `stun`, `root`,
  `hot` (heal over time, `hps`), `heal_zone` (an area that heals allies inside once a second for `duration`,
  `hps`), `summon` (`unit`, `count`, `duration` = life), `spawn_eggs` (`unit`, `count`, `delay` = hatch time,
  `duration` = life), `knockback` (`distance`), `dash`, `burrow`, `ground_flyer`, plus `reveal` and `stealth`
  (client-only until fog of war exists). Any numeric key may have a `<key>_per_level` companion. An effect may set
  `affects` (enemy/ally/self/any), `min_level`, `channel: true` (pulses during the channel), and `stacks` / `max_stacks`.
- **Stacking**: a buff's key is `<ability>#<effect index>`. The same key refreshes (a higher rank replaces a
  lower one) unless `stacks`. Different keys combine: percent deltas add up, flat values sum. Speed is floored at 10%
  and attack speed at 20%.
- Units: `mana`, `mana_regen`, `energy` (the pool refills only at rest), `hp_regen`, `xp` (bounty), `abilities`
  (known at rank 1). Factions: `max_heroes` (default 1).
- Roster hooks (Agent Q, docs/UNIT_ROSTER.md): units tagged `invulnerable` (summoned ground effects:
  pools, web traps) cannot be targeted or hit by enemy attacks or effects; a self effect of an aura may set
  `below_hp_pct` (applies only while the owner is below that percent of max HP, e.g. Last Stand); a self
  `damage` effect of 9999 on an on-attack passive is how kamikazes spend themselves. Mutations load `tier`
  and `requires` (building ids the player must own finished; the sim refuses the order otherwise) and the
  right-click mutation in a building is its lowest-tier one.
  (known at rank 1). Factions: `max_heroes` (default 1; 3 for ants and spiders) and `hero_tiers` (tier per hero slot, default [1, 2, 3]).
- Healing: every heal goes through `abilities.heal()`, which caps at max HP and applies the anti-sustain
  rules in `data/healing/healing_rules.json` (fatigue on repeated healing, a cut right after damage). A
  `structure` target filter lets heals repair own finished buildings. `autocast_threshold` (percent HP)
  limits autocast heals to wounded allies, heroes first then the most hurt; autocast never interrupts
  gathering, building or mutating. `hotkey` fixes a unit ability's key (heals: E single, R area).

## Commands (`sim/command.gd`)
| Command | Meaning |
|---|---|
| `Command.cast(tick, player, ids, ability, target_id = -1, pos = ZERO, shift = false)` | Cast order. Shift queues it; toggles flip immediately |
| `Command.learn(tick, player, hero_id, ability)` | Spend a skill point |
| `Command.autocast(tick, player, ids, ability, on)` | Switch autocast |
| `Command.revive(tick, player, altar_id, hero_type)` | Revive a dead hero (pays now) |
| `Command.hire(tick, player, tavern_id, hero_type)` | Hire a mercenary at a neutral tavern (instant, pays now; see docs/HEROES.md) |
| `Command.hold(tick, player, ids, shift)` | Hold position (Agent I) |
| `Command.patrol(tick, player, ids, pos, shift)` | Patrol; shift while patrolling adds a waypoint |

New orders: `Entity.Order.CAST`, `HOLD`, `PATROL`. A cast is an order, so any new order (move, stop) or a stun
during the windup cancels it with nothing spent. During a channel it interrupts.

## Queries (read-only, for client and tests)
`world.abilities`: `abilities_of(e)`, `level_of(e, ab)`, `mana(e)`, `max_mana(e)`, `max_hp(e)`,
`cooldown_left/total(e, ab)`, `autocast_on`, `toggled_on`, `buffs_of(e)`, `is_stunned`, `is_rooted`,
`cast_progress(e)`, `cast_error(e, ab, target)`, `ready_error(e, ab)`, `eggs` (pending clutches).
`world.heroes`: `record_of(e)`, `heroes_of(player)` (HeroRecord: level, xp, points, learned, dead, altar_id,
revive_left), `xp_to_next(r)`, `learn_error(e, ab)`, `required_level(r, ab)`, `aura_level(e)`,
`revive_cost(r)`, `revive_ticks(r)`, `train_error(player, unit)`, `hero_list(player)`, `hero_choices(building, player)`, `hire_error(player, tavern, hero)`. `world.max_hp(e)` is the current max HP.

## Events (`world.events`)
`cast_started {id, ability, target, pos, ticks}`, `ability_cast {id, player, ability, level, target, pos, radius}`,
`cast_cancelled`, `channel_tick`, `channel_finished`, `channel_interrupted`, `ability_damage {id, amount, ability, source}`,
`healed`, `buff_applied {id, ability, type, stat, ticks}`, `buff_expired`, `ability_toggled`, `autocast_changed`,
`heal_spit {source, target, amount, ability}` (single-target heal), `heal_pulse {source, pos, radius, amount,
ability}` (area heal burst and each heal-zone pulse), `heal_zone_started {source, pos, radius, ability, ticks}`,
`summoned`, `egg_laid {player, pos, unit, ticks}`, `egg_hatched {id, player, unit, pos}`, `expired`, `dashed`,
`knocked_back`, `ability_learned`, `hero_xp`, `hero_level_up {id, player, level, points}`, `hero_died`,
`hero_revive_started`, `hero_revive_cancelled`, `hero_revived {id, player, hero, level}`, `hero_hired {id, player, hero, tavern}`.

## World hooks (one line each, for merging with combat and movement)
`spawn_unit -> abilities.on_spawn`; `step -> abilities.tick()` before `_remove_dead`; `_update_unit` returns
early on `abilities.blocks_update(u)` (stun, or root while walking) before `combat.update_windup`;
`_armor` uses `abilities.armor`; `_clear_order -> abilities.on_cast_cleared` (next to `combat.cancel_windup`);
`_apply_train` checks `heroes.train_error`; `state_hash` includes both modules. In `sim/combat.gd`:
`fight` sets the cooldown through `abilities.attack_cooldown`, and `damage_for(ad, target, attacker)` adds
`abilities.attack_damage` (hero level, damage buffs) when the attacker is alive. On-attack passives ride on
`damaged` events that are not splash; a stun calls `combat.cancel_windup`.

Stutter-step with combat windups: any new order during the windup cancels the swing and refunds the cooldown
(`combat.cancel_windup`). Once the strike lands or the projectile is launched, moving is free and the cooldown
keeps running (see `test_micro.test_stutter_step_keeps_cooldown`).

## Controls
Order hotkeys (fixed by the user): A attack, S stop (X alias), M move, H hold, P patrol (shift adds
waypoints), G gather, B build, U mutate, V burrow. Hold is Agent I's `world._hold`; patrol is `sim/micro_orders.gd`. Q W E R (T) cast from the ability bar; Ctrl+key or the "+" button learns;
right-click a slot toggles autocast. Unit/point abilities arm targeting, which shows a range circle and an
AoE disc; Shift keeps the cursor armed and queues casts; Esc or right-click cancels. `--smartcast` casts at
the cursor on the hotkey. With a group selected, one ready caster (the closest) casts. Tab cycles subgroups,
with heroes first. Right-click an enemy with many units selected to focus fire. F1 / F2 / F3 select the first, second and third hero (twice
centres the camera). Click a fallen hero's portrait to revive at the altar. The camera pans
with arrows, screen edges and middle-mouse drag; W/A/S/D pan only while no units are selected
(`camera_rig.letter_keys_pan`), so with a hero selected Q W E R and A/S are always commands.
