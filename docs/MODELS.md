# Models: second modeler (Agent AD, branch `feat/models-extra`)

Agent G owns the model system, orientation, animation (attack/work anims, `play_attack`) and the
catapult beetles. This branch adds models for the ids G is not covering, on the same layout:
one script per id (`client/scripts/models/units/<id>.gd` with SPEC + build, `buildings/<id>.gd`
with build), conventions from `model_factory.gd` (origin on the ground, facing -Z, 1 unit = 1 m,
`set_team_color`).

## How it plugs in

- `client/scripts/models/model_registry_extra.gd` holds this branch's ids (`UNIT_IDS`,
  `BUILDINGS` id -> size, `STATICS` for unit-data ids that are props: ground effects, obstacles).
  `model_registry.gd` loads it through a few one-line hooks (`Extra` const, `try_build`,
  `unit_spec`, `has_model`, `all_ids`); the main lists are untouched, so both modelers append
  without conflicts.
- New body plans (shared, cached per id like the existing anatomies):
  - `centipede_anatomy.gd`: segmented chain (centipede, millipede, velvet worm, severed chunk);
    legs ride their segment, metachronal gait, venom claws, ocelli, ultimate legs, tier plates.
  - `segment_rig.gd`: subclass of `insect_rig.gd`; the trunk curls into turns and waves in an
    S-curve, moving each leg hip with its segment before the base IK runs. Nothing in the base
    rig, attack or work animations is changed.
  - `larva_anatomy.gd`: soft C-shaped grubs with a symbiont (scarf or bulb).
  - `winged_anatomy.gd`: generic flying insect (lacewing, wasps, flies...), flies with the base rig.
  - `buildings/centipede_kit.gd`: chitin-ring arches with team bands, rot wood, fungus,
    mycelium, slime, husks, and the Swarm's rib scaffold.
- Tests: `client/scripts/models/tests/extra_model_tests.gd`, called from `run_model_tests.gd`:
  every extra id and every id listed from the feature branches builds (one script per id),
  bounds sanity, Head ahead of Body on -Z, mirrored legs, distinctness (near-identical bounds +
  vertex counts fail), cold/cached build time budgets, attack animation exists, flyers are air.

## Attack animations (for Agent G)

Extra units reuse existing ids from `attack_anims.gd` (no animation code touched); centipede
units should get their own animations when G has time (e.g. claw-pinch, coil, roll, mortar lob).

## Done

| faction / source branch | ids |
|---|---|
| Centipede Swarm (`feat/centipede-faction`) units | centipede_grub, centipede_redhead, centipede_venom_spitter, centipede_scutigera, centipede_lithobius, centipede_bloat_millipede, centipede_velvet_worm, centipede_armored_millipede, centipede_spore_mortar, centipede_brood_carrier, centipede_symbiote_medic, centipede_lacewing, centipede_leviathan, centipede_segmentling |
| Centipede hero (+ forms) | hero_centipede_warlord, hero_centipede_warlord_hybrid, hero_centipede_warlord_apex |
| Centipede ground effects (statics) | centipede_slime_pool, centipede_venom_pool, centipede_spore_mine |
| Centipede buildings | centipede_hollow, centipede_house, centipede_feeder, centipede_molting_pit, centipede_venom_cistern, centipede_altar, centipede_spore_pod, centipede_upgrade_spire, centipede_burrow_tunnel, centipede_slime_grotto, centipede_millipede_den, centipede_deep_nest |

## Still missing

See the list at the end of this file (updated per faction commit).
