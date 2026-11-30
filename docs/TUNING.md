# Tuning layer

Named gameplay multipliers that sit on top of the shipped data. They are a **match setting**: every
peer and every replay must use the same values, and they go into the state hash. They never rewrite data
files. When the world is created, `World.set_rules` scales a **copy** of the loaded definitions
(`sim/tuning_apply.gd`). The loaded `GameData` is untouched, so other worlds that share it are safe.

Code: `sim/tuning.gd` (keys, presets, sanitising, resolving), `sim/tuning_apply.gd` (what each key
scales), `data/tuning.json` (defaults and presets), `schema/tuning.schema.json`, tests in
`sim/tests/test_tuning.gd`.

## Multipliers

All of them default to 1.0, and each is clamped to 0.1..10 and rounded to 0.001. The sim keeps them as
integer milli (1.0 = 1000) and scales with integer math, so tuned matches are deterministic.

| key | scales |
|---|---|
| `move_speed` | speed and acceleration of ground units and heroes, hero per-level speed |
| `worker_speed` | the same for workers (gatherers or tag `worker`) |
| `flyer_speed` | the same for air units and air heroes |
| `projectile_speed` | attack projectile speed, barrage effect speed |
| `unit_hp` | unit and hero max HP, hero HP per level |
| `building_hp` | building max HP |
| `unit_damage` | attack damage of non-hero units and buildings |
| `hero_damage` | hero (and hero form) attack damage, damage per level |
| `ability_damage` | damage and barrage amounts, dot, plague and attach dps |
| `healing` | heal amounts, hot and heal_zone hps |
| `attack_speed` | attack rate: cooldown and windup are divided by it (2.0 = twice as fast) |
| `build_time` | building build time |
| `mutation_time` | mutation, evolution step, trait and super form time |
| `training_time` | unit training time |
| `gather_rate` | gathering speed: gather time is divided by it (the amount per trip stays the same) |
| `resource_amounts` | resource node amounts, applied at spawn |
| `income` | passive building income |
| `supply_cap` | supply each building provides, and the `max_supply` ceiling |
| `hero_xp` | hero XP gain: the XP table thresholds are divided by it |
| `vision_range` | unit sight (day and night) and acquire range, building sight |
| `unit_scale_visual` | **client only**: render scale of unit models |
| `game_speed` | **client only**: multiplies the game-seconds-per-real-second ratio |

The sim never reads the two client-only keys. They are still match settings and part of the hash, so
every peer renders and paces the match the same way. The client reads them from `world.tuning`
(milli): `world.tuning["unit_scale_visual"] / 1000.0`. Applying them in the renderer and in the tick
accumulator is still client work. Until then they have no visible effect.

## Presets

| preset | multipliers |
|---|---|
| `classic` | none (the data as shipped) |
| `faster` | move, worker and flyer speed 1.3, build time 0.8 |
| `brutal` | unit, ability and hero damage 1.3, unit and building HP 0.8 |
| `epic` | unit and building HP 1.5, resource amounts 1.5 |

`data/tuning.json` holds `defaults` (applied to every match first) and `presets`. A preset in the file
replaces the built-in one with the same name, and new names become extra presets. Effective values are
built in this order: file defaults, then the preset, then the match's own overrides.

## Match setting fields (Rules)

The rules block (`sim/rules.gd`, `--rules` JSON, the lobby) gains two fields:

| field | type | default |
|---|---|---|
| `tuning_preset` | lowercase id (`classic`, `faster`, `brutal`, `epic` or a file preset) | `"classic"` |
| `tuning` | object of per-key overrides, for example `{"unit_hp": 1.2}` | `{}` |

Example: `--rules={"tuning_preset":"epic","tuning":{"gather_rate":1.2}}`.

When both fields are at their defaults, they stay out of the rules hash. Classic matches therefore hash
exactly as they did before this layer existed. Any other value is part of the hash.

Launch flag: `--tuning=path.json` applies on top of `--rules`. The file is either a plain multiplier
block (`{"unit_hp": 1.5}`) or `{"preset": "epic", "tuning": {...}}`. A missing file or bad JSON gives
Classic.

## API for the UI (Agent BD: Options > Tuning tab, lobby preset)

```gdscript
const Tuning = preload("res://sim/tuning.gd")
const DataLoader = preload("res://sim/data_loader.gd")
var file := Tuning.load_file(DataLoader.default_data_dir())  # cached
Tuning.KEYS                     # every key, in display order
Tuning.CLIENT_ONLY              # ["unit_scale_visual", "game_speed"]
Tuning.MIN_MULT, Tuning.MAX_MULT  # slider bounds (0.1, 10.0)
Tuning.preset_names(file)       # ["classic", "faster", "brutal", "epic", ...]
Tuning.preset(name, file)       # partial block for one preset
Tuning.resolve(name, overrides, file)  # every key: what the match will use
Tuning.sanitize(block)          # bounded copy (always run UI input through this)
# Into the match: a rules patch, the same as any other option.
rules.apply_overrides({"tuning_preset": name, "tuning": overrides})
rules.tuning_values(file)       # resolved values of a Rules
```

Show `resolve()` on the sliders. Store only what the player changed, as `tuning` overrides on top of
the chosen preset. `Rules.diff_from(Rules.new())` then reports exactly those changes.

## Baked passes versus tuning defaults

The speed pass (`tools/scale_speed.py`) and the damage pass (`tools/scale_damage.py`) stay **baked into
the data**, and every multiplier starts at 1.0. Moving them into tuning defaults is not safe. The passes
round per value and treat some cases specially (attacks under 10 gain at least +1, turn rates stay
whole, acceleration follows each unit's speed class). The tuning layer scales whole stat groups with
one factor, so it could not reproduce those numbers exactly. The balance tools, the editor and
tooltips also read the raw data files, and they would show values that no longer match the game.
