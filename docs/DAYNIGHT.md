# Day and night

The world clock and what it changes. Code: `sim/day_night.gd` (clock and lookups), with hooks in
`sim/abilities.gd` (derived stats), `sim/combat.gd` (sight, waking creeps) and `sim/world.gd` (API and
phase changes). Numbers and rationale are in docs/BALANCE_NOTES.md ("Day and night").

## The clock

One cycle is day, dusk, night, then dawn. Time is an integer tick counter, so the clock is
deterministic and part of `state_hash()`.

```
0 (sunrise)          day - twilight      day          day + night - twilight     day + night
|------- day --------|------ dusk -------|---- night ---|---------- dawn -----------|
```

Default (`data/rules/rules.json`): a 300 s day including 30 s of dusk, and a 180 s night including
30 s of dawn, so an 8-minute cycle. A match starts 60 s after sunrise.

| setting | default | meaning |
|---|---|---|
| `enabled` | true | false: always day, no events, no modifiers. |
| `day_seconds` | 300 | Day including dusk. |
| `night_seconds` | 180 | Night including dawn. |
| `twilight_seconds` | 30 | Length of dusk and of dawn. Shorter than both halves. |
| `start_seconds` | 60 | Clock time at match start (0 = sunrise). |
| `frozen` | false | The clock never advances (e.g. an "eternal night" map). |

**Per map:** a map's optional `day_night` object overrides the rules file field by field
(`MapSetup.populate`). The editor can expose it as map settings. `MapData.day_night` survives
save/load. With no rules file (the sim test fixtures) the clock is off.

## What it changes

Units and heroes may carry `circadian {day: {...}, night: {...}}`:

| field | effect | applied through |
|---|---|---|
| `damage_pct` | attack damage % | `abilities.attack_damage` (adds to percent buffs) |
| `armor_pct` | armor points %, rounded to the nearest point | `abilities.armor` |
| `speed_pct` | move speed % | `abilities._derive` each tick for units with ability state; other units in one step at each phase change and on spawn |
| `regen_pct` | hp and mana regen % | `abilities._tick_state` |
| `vision` | sight radius (world units) in that phase | `world.vision_range()`, used for target acquisition |

- **Steps, not fades.** Day values apply by day and night values at night. Dusk and dawn use the
  midpoint (integer, truncated toward zero), so each cycle has three steps. That is deterministic and
  readable on the HUD.
- **Tags.** `diurnal` and `nocturnal` mark the bias. The validator holds the numbers to the tag: a
  diurnal unit can't be stronger at night. Ability `target_filter` may contain `diurnal` or
  `nocturnal` to affect only those bugs, e.g. a "sunburst" that only hurts nocturnal bugs.
- **Sleeping creeps.** `sleeps_at: "day" | "night"` on a unit takes effect only when the unit is a
  neutral creep (owner -1). In that phase the creep doesn't acquire targets. A hit (attack, projectile,
  splash or ability damage) wakes it and every sleeping creep of its camp within 6 world units. A creep
  that is still fighting when its sleep phase starts stays awake until the next phase. Ants sleep at
  night and spiders by day.
- **Fog of war** doesn't exist in the sim yet. `world.vision_range(e)` is the sight radius it (and the
  client's vision circles) should use.

## Sim API for the client

Read after `world.step()`, like every other sim state. The client never sets the clock during a
match. The editor and match setup use `configure_day_night()`.

| call / field | returns |
|---|---|
| `world.day_phase()` | `"day"`, `"dusk"`, `"night"` or `"dawn"` (`"day"` when the clock is off) |
| `world.day_progress()` | float 0..1 through the whole cycle, 0 = sunrise (display only, not sim state) |
| `world.day_night.phase_progress()` | float 0..1 through the current phase, e.g. to blend the sky across dusk |
| `world.day_night.ticks_to_next_phase()` | int ticks until the next change, -1 if stopped (HUD countdown) |
| `world.day_night.enabled` / `.frozen` | bool |
| `world.day_night.time`, `.day_ticks`, `.night_ticks`, `.twilight_ticks` | the clock in ticks (`Fixed.TICK_RATE` = 20 per second) |
| `world.vision_range(entity)` | fixed-point sight radius right now |
| `world.configure_day_night(settings)` | applies settings (seconds, as in rules) and re-derives stats. Match setup and editor only. |
| `world.day_night.to_dict()` / `.from_dict(d)` | save and load the clock exactly; call `world._on_phase_changed()` after loading into a live world |
| `entity.sleeping` | creep is asleep (show "Zzz") |

**Events** (`world.events`, each also has `tick`):

| type | fields | when |
|---|---|---|
| `dusk_begins` / `night_begins` / `dawn_begins` / `day_begins` | `phase`, `time` | The clock entered that phase. Emitted first in the step. |
| `creep_asleep` | `id` | A creep fell asleep at a phase change. |
| `creep_awake` | `id`, `woken_by` (when hit) | A creep woke: its phase ended, or it or a camp-mate was hit. |

**Suggested client hooks**
- **Agent G (sky and lighting).** Blend sun angle and colour with `day_progress()`, and use
  `phase_progress()` during dusk and dawn for the twilight gradient. Play a cue on `*_begins`. Draw
  sleeping creeps with an idle "Zzz" from `entity.sleeping`.
- **Agent I (HUD clock).** Show a sun or moon icon from `day_phase()` (sun for day, moon for night,
  half for dusk and dawn), a ring filled by `day_progress()`, and a tooltip with the time to the next
  phase from `ticks_to_next_phase()`. Flash a message on `night_begins` / `day_begins`.
