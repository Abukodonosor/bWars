# VFX and animation hooks

How the client turns sim state and events into motion and effects. Purely
visual: nothing here writes to the sim. Callers guard every hook with
`has_method`, so a model without one just ignores it.

## Unit hooks (`client/scripts/models/insect_rig.gd`)

| Hook | What it plays | Driven by |
|---|---|---|
| `play_attack(kind, phase)` | `"windup"` holds the wind-up, `"strike"` hits on the damage frame then recovers, `"cancel"` drops it. Motion comes from the unit's own animation (`SPEC.attack_anim`, one function each in `attack_anims.gd`) | `attack_windup`, `attack_hit`, `projectile_spawned`, `attack_cancelled` (also `set_windup`/`strike`) |
| `play_cast(ability, phase)` | `"start"`: rise and raise the forelegs while channelling. `"cast"`: release forward | `cast_started`, `ability_cast` |
| `hit(from_dir, strength)` | flinch away from the blow plus a short flash. Strength is scaled by the attacker's `attack_impact()` | `attack_hit`, `projectile_impact`, `damaged` (splash) |
| `die()` | jolt, collapse (often onto its back), leg twitches, then dissolve. Returns the seconds until the corpse can be freed | `died` |
| `play_work(kind)` | looping work gesture while standing still: `gather_minerals`, `gather_food`, `build`, `repair`, or one-shot `drop`. `""` stops it | sim state each frame (see below) and `deposited` |
| `set_cargo(kind, amount)` | a crystal shard (`minerals`) or a food bundle (`food`), sized by amount. Ants carry it in the mandibles, spiders and bees on the back. The walk gets heavier and the head drops | `carry_resource` / `carry_amount` |
| `set_lod(level)` | FULL, HALF rate, STATUE (frozen, instanced) or HIDDEN | `entity_views` LOD manager |

Work comes from sim state in `entity_views._sync_work`, and only changes are
applied. A unit gathering at a node in the HARVEST phase plays
`gather_minerals` or `gather_food`. A unit in a build slot at a site under
construction plays `build`. Faction style comes from `work_style`:
- ants chip with mandibles and front legs, chew, and pack soil;
- spiders cut and pull silk, wrap prey, and spin silk onto the site;
- bees knead wax.

Each worker starts at a random cycle phase, so a building crew never moves in
lockstep. `work_anims.gd` lists the particles per stroke (chips, juice, dust,
silk, resin).

There is no repair order in the sim yet, so `repair` is registered but
nothing drives it.

## Building hooks (`client/scripts/models/prop_anim.gd`)

| Hook | What it shows |
|---|---|
| `set_construction(p)` | below 0.3: faction scaffold and a low heap. Then the body grows as the scaffold fades. At 1: finished |
| `set_damage(d)` | cracks, soot and embers in the shader, a slight sag, smoke above 55% damage |
| `set_working(on)` | a slow pulse and glow while a unit trains or mutates inside |
| `die()` | shudder, sink and crumble |

## Effects by event (`client/scripts/combat_fx.gd`)

- **Projectiles:** acid, fire and venom globs (lobbed, trailed) and stingers
  (flat).
- **Impacts:** splashes, melee sparks, ichor puffs with ground splats
  (capped at 48), dirt off buildings, and death splatter.
- **`deposited`:** the worker hops and a "+N" floats over the drop-off.
- **`construction_progress`:** throttled dust from the site.
- **`mutated`:** the old form dissolves while the new one grows out of it
  (`transform_fx.gd`), and the unit bursts out with dust and sparks.
- **In-place `type_id` changes (hero forms):** the same transformation.

All helpers are callable by entity id: `play_windup`, `play_strike`,
`play_hit`, `spawn_projectile`, `play_deposit`, `play_build_dust`,
`play_mutation_exit`, `play_death_splash`.

Particle counts scale with the quality preset (`render_settings.particles`).

## Tests (headless)

- `scripts/models/tests/run_model_tests.gd`:
  - every unit has its own attack animation, with distinct poses;
  - every worker has gather, build, repair and drop gestures;
  - cargo shows and hides;
  - buildings have the stage, damage and working hooks.
- `tests/work_anim_test.gd`: real sim state drives gather, cargo, "+N", build
  and a working hive.
- `tests/render_lod_test.gd`: LOD, statues and the evolution swap.

## Known flaky test (parked)

`client/tests/real_input_test.gd`, the check "the house gets built and
raises supply", fails intermittently: about 2 of 3 runs on `9f1947b`, and
reportedly on master too. All other checks in that test pass. It runs
headless in real time with uncapped frames, so construction timing varies
between runs. The input code is not involved. Treat that one check as
non-blocking when it fails alone, and rerun once. It belongs to the test's
owner (client input); it is parked here, not fixed.

