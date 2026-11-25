# Spell and event VFX

Client-only visuals driven by sim events. The sim is never touched: `game.gd` passes `world.events` to
`VfxManager.on_events()` after each step, right after `combat_fx.gd`.

| file | role |
|---|---|
| `client/assets/vfx/vfx_table.json` | **All mappings**: palette, quality tiers, effect definitions, event → effect, ability → slots, projectile styles, generic fallback. |
| `client/assets/vfx/shaders/` | `ground_fx` (rings, auras, mist, web, dust decals), `billboard_fx` (glow, plus, star, slow chevron, web knot), `beam_fx` (light columns, strands). No textures. |
| `client/scripts/vfx/vfx_manager.gd` | Event routing, pools, caps, priority budget, culling, cast animation hook. |
| `client/scripts/vfx/vfx_effect.gd` / `vfx_trail.gd` | Base classes (lifecycle; travelling heads for missiles and projectiles). |
| `client/scripts/vfx/vfx_kit.gd` | Shared node builders (decal, billboard, beam, particles, light). |
| `client/scripts/vfx/vfx_table.gd`, `vfx_pool.gd`, `vfx_quality.gd` | Table lookups and validation, per-effect pool, quality setting. |
| `client/scripts/vfx/effects/*.gd` | One script per effect look. |
| `client/scripts/vfx/tests/run_vfx_tests.gd` | Headless tests. |

## Table format

- `effects.<id>`: `script` (file in `effects/`), `priority` 0..3, `cap` (max simultaneous of this id),
  `lifetime` (s), `fade_out`, plus script params (`arc`, `speed`, `linger`, `shape`, `rings`, `rise`, `small`,
  `zone`). Several ids can share a script with different params (e.g. `acid_trail`, `poison_trail` and
  `heal_glob` are all `trail_acid`).
- `abilities.<ability id>`: `color` (palette name), `cast_anim` (see below) and slots:

| slot | plays on | when |
|---|---|---|
| `cast` | caster, for the cast time | `cast_started` with `ticks > 0`; released by `ability_cast` or cancel |
| `release` | caster | `ability_cast` |
| `missile` | caster → target unit (or → point) | `ability_cast` |
| `hit` | target unit, delayed by the missile flight | `ability_cast` at a unit, or `ability_damage` when there is no missile |
| `area` | cast point, at the ability radius, delayed by the missile flight | `ability_cast` with `radius > 0`. Effects with `"zone": true` last the ability's effect duration. |
| `channel` | cast point | `channel_tick` |
| `aura` | ground circle at the aura radius, following the hero | rescanned every 10 ticks for learned auras |

- An ability without an entry uses `generic`: cast glow, a missile if it targets a unit, a ring if it has a
  radius (a heal pulse if it heals), an aura circle for auras; tinted heal green if it heals, poison purple if
  it has a damage over time, otherwise arcane lilac. The test fails if any ability in data cannot resolve.
- `events.<type>`: effect and colour for non-ability events. Buff visuals use the pseudo events `buff_stun`,
  `buff_root`, `buff_slow`, `buff_motes`; deaths of buildings use `died_building`.
- `projectiles`: trail and impact style for combat projectiles: `by_unit` (shooter type) first, then
  `by_damage_type`, then `generic`.

Add an effect: write `effects/<name>.gd` (extend `vfx_effect.gd` or `vfx_trail.gd`, build nodes in `_build`
only), add it to `effects`, reference it from a slot or event, run the tests.

## Events consumed

`cast_started`, `cast_cancelled`, `channel_interrupted`, `channel_finished`, `ability_cast`, `channel_tick`,
`ability_damage`, `buff_applied`, `buff_expired`, `healed`, `heal_spit`, `heal_pulse`, `heal_zone_started`
(healer branch), `projectile_spawned`, `projectile_impact`, `died`, `summoned`, `egg_laid`, `egg_hatched`,
`hero_level_up`, `hero_revived`, `hero_transformed`, `dashed`, `knocked_back`, `burrowed`, `unburrowed`.
Unknown events are ignored. When a caster emits `heal_spit` / `heal_pulse` in the same tick as its
`ability_cast`, the heal events own the missile and pulse (no double visuals).

**Sim quirk:** `world._event()` merges fields without overwriting, so the `"type"` field that
`buff_applied` / `buff_expired` try to send (the buff kind) is lost: `ev["type"]` is the event name. The
manager reads `buff_type` if present, else infers the kind from the ability (a `stat` means `stat_mod`;
otherwise the ability's stun / root / dot effects). Suggested sim fix: send the kind as `"buff_type"`.

## Colour language

| name | colour | used for |
|---|---|---|
| acid | `#9cff3a` green | spitter shots, Acid Arc, Formic Spray, acid splashes |
| poison | `#a64bff` purple | widow shots, Venom Fang, neurotoxin and silk venom DoTs, poison clouds |
| fire | `#ff7a1f` orange | fire spitter embers, Burning Venom |
| silk | `#f4f1e6` off-white | web strands, Web Snare, Cocoon, Great Web, roots |
| heal / heal_gold | `#b8f05a` / `#ffd95a` green-gold | heals, heal pulses and zones, sparkles, plus signs |
| regen | `#6fffc8` mint | hp regen buffs, regen cocoon |
| chitin | `#d9a25a` amber-bronze | charges, Shield Wall, armor buffs |
| royal / gold | `#ffcc3a` / `#ffd34a` | Queen's spells and aura, level-up column |
| pheromone | `#ffb347` | Pheromone Trail, attack-speed buffs |
| hunt | `#ff4a3a` | Hunting Call, damage buffs |
| shadow | `#7a5cff` | Ambush aura |
| earth | `#a8865a` | stomps, dust, burrowing |
| stun / slow | `#9fc4ff` / `#6fa8ff` | stun stars, slow chevron |
| ichor_* | per species | death puffs (ants yellow-green, red ants red, yellow ants amber, spiders teal) |

Buffs use the stat colour; debuffs and DoTs use the spell's colour and their motes sink instead of rise.

## Budget, quality and culling

- Pools: each effect id builds nodes on demand up to its `cap` and reuses them; a full pool restarts its
  oldest node. `_process` allocates nothing.
- Global budget: tier `max_active`. A new effect steals the oldest of the lowest-priority running effects
  with priority ≤ its own, otherwise it is dropped. Priorities: 0 cosmetic (dust, sparks), 1 normal,
  2 spell areas and crowd-control icons, 3 hero moments.
- Tiers (`quality` in the table; setting `[vfx] quality` = 0/1/2 in `user://settings.cfg`, default High):
  Low 0.35× particles, no lights, 48 effects, 60 m cull, skips priority 0; Medium 0.65×, no lights, 96, 85 m;
  High full, lights, 160, 120 m. `VfxManager.set_tier()` rebuilds the pools. No settings UI yet (input/UI
  owner).
- Culling: effects farther than the tier's cull distance from the camera are not started, and running ones
  hide while far. Priority 3 reaches 1.5× farther.

## Cast animation hook (for the models owner)

On `cast_started` the manager calls, only if the model implements it (`has_method` guard; flyer wrappers are
searched one level in, like `combat_fx.gd`'s `strike()`):

- `play_cast(kind: String)`: start a cast pose. `kind` comes from the ability's `cast_anim`:
  `spit`, `bite`, `roar`, `stomp`, `summon`, `burst`, `guard`, `charge`, `burrow`, or `cast` (generic).
  The cast lasts `cast_started.ticks` sim ticks (10 per second); the release is the `ability_cast` event.
- `stop_cast()`: on `cast_cancelled`, `channel_interrupted` and `channel_finished`.

The manager also emits `cast_animation(entity_id, kind)` for every cast, whether or not a model listens.

## Tests

```
godot --headless --path client -s res://scripts/vfx/tests/run_vfx_tests.gd
VFX_TEST_DATA=/path/to/other/data godot --headless --path client -s res://scripts/vfx/tests/run_vfx_tests.gd
```

The dummy renderer still parses shaders, so shader syntax errors fail the run. Visual quality can only be
judged in the real game.
