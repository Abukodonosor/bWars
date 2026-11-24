# Visuals: renderer, models, animation, combat FX

How the game looks and why, for whoever touches `client/scripts/models/`,
`client/scripts/graphics_quality.gd`, `combat_fx.gd` or `entity_views.gd`.
Screenshots: `docs/screenshots/visual_*.jpg` (before/after pairs and model sheets).
They predate the ellipsoid winding fix (`fix(models): turn inside-out
ellipsoids...`): heads, abdomens, eyes and eggs now show their outer, lit
top and the team paint on it, so the current game looks brighter on top than
those shots. Re-shoot them in a window when convenient.

## Renderer and quality presets

`client/scripts/graphics_quality.gd` is a node in `main.tscn` that configures the
WorldEnvironment and the sun. Quality is picked by, first hit wins:

1. env `BUGWARS_QUALITY=low|med|high`
2. `user://graphics.cfg` (`[graphics] quality=...`, written by `set_quality()`)
3. auto: integrated/software GPUs get `low`, others `high`

| | low (Intel iGPU) | med | high |
|---|---|---|---|
| shadow cascades / atlas | 2 / 2048 | 4 / 4096 | 4 / 8192, PCSS |
| SSAO / SSIL | off / off | on (half) / off | on / on |
| AA | FXAA | MSAA 2x | MSAA 4x |
| building lights | off | on | on |

The cascades are fitted to the ground band a steep RTS camera actually sees
(0.75x to 1.4x its zoom distance). They are refitted only when the zoom
changes by more than 4%; refitting every frame resizes the cascades and makes
shadows shimmer. Environment: sky ambient, ACES tonemap, glow, depth fog and a
cool unshadowed fill light. Flyers keep their soft blob shadow.

## Scaling to the hardware (presets, LOD, F10 overlay)

`client/scripts/render_settings.gd` holds the preset table and the decision
logic, all unit-tested headless (`client/tests/test_graphics.gd`,
`client/tests/render_lod_test.gd`). Choices are Auto, Low, Medium, High and
Ultra. Each preset sets shadow atlas and cascades, PCSS, SSAO/SSIL, glow,
MSAA/FXAA, render scale with FSR (Low 67%, Medium 85%), mesh LOD, unit LOD
distances, the animated-unit budget, unit shadow distance, particles and
building lights.

- **Auto:** starts from a GPU guess (Intel/integrated/software → low,
  discrete → high), then measures p90 frame time for ~3 s after things
  settle. It steps down below 50 fps and up above 95 fps, at most 3 steps,
  and remembers where it settled.
- **Persistence:** `user://settings.cfg` `[graphics] quality, overlay, auto_level`.
  `BUGWARS_QUALITY` overrides it.
- **Menu:** `scripts/graphics_options.gd` is a panel for the start/pause menu.
- **Unit LOD** (`entity_views.gd`, re-ranked every 4 frames):
  - On-screen units within the budget and `lod_full` metres animate fully,
    up to `lod_half` at half rate.
  - Farther units, or units over the budget, freeze and are drawn as a
    pre-posed statue, one MultiMesh per type and team.
  - Off-screen units stop processing. Unit shadows stop at `unit_shadows`.
  - Selection rings are one MultiMesh per colour.
- **F10 overlay:** FPS, frame ms, sim ms (timed between `views.snapshot()`
  and `combat_fx.on_events()`, which bracket each sim step), draw calls,
  triangles, units (animated/far), active quality.

Real frame rates can only be judged in a window: use the F10 overlay.

## Model files

One script per model, loaded lazily by `model_registry.gd` (API unchanged):

- `units/<id>.gd`: `SPEC` + `build(spec, team)`, using the shared anatomy in
  `insect_builder.gd` (ants, spiders) and `flyer_builder.gd` (bees)
- `buildings/<id>.gd`: `build(team, size)`, using `buildings/building_kit.gd`
- shared: `mesh_kit.gd` (geometry), `skin_builder.gd` (skinning),
  `chitin_materials.gd` + `assets/shaders/chitin.gdshader`

Nothing is preloaded. A model's script and kits load on its first build and
stay cached, so a match only loads the factions in it (a test checks that
building one ant loads only `units/ant_worker.gd`). Unit geometry is cached
per shape. Each unit is ONE skinned mesh (about 5 draw calls instead of about 60
parts), welded, with automatic LODs.

Units follow real anatomy at chunky RTS proportions:
- **Ants:** heart-shaped head with faceted compound eyes, elbowed antennae ending
  in a club, toothed mandibles, pronotum/propodeum profile, petiole scale,
  shingled gaster with setae, and five-segment tarsi with claws.
- **Spiders:** eight eyes, chelicerae with fangs, leg spines, and a hairy
  abdomen with a team folium.
- **Bees:** velvet hair, ocelli, a pollen basket, veined wings and a barbed stinger.

Team colour is painted onto armour plates in the mesh: vertex COLOR.g plus
`team_plate_mix`.

Buildings use each faction's materials: ants have soil, twigs and thatch,
spiders have stone and silk, bees have wax hexagons (`bee_hive` is a
placeholder id). Each role has its own silhouette, and mutation buildings glow
in the colour of what they produce. `Prop` (`prop_anim.gd`) handles
construction (`set_construction(p)`: scaffold below 0.3, then the body grows
while the scaffold fades) and damage (`set_damage(d)`: cracks, soot, embers,
sag, smoke). `entity_views.gd` drives both from sim state.

## Animation (client only, from sim state)

`insect_rig.gd` poses the skeleton procedurally:

- **Gait:** feet are planted in world space and swing to predicted landing
  spots, with two-bone leg IK. Ants use a tripod gait, spiders an alternating
  tetrapod. Feet do not slide (tested), and stopped units finish their step.
- **Body:** bobs with footfalls, leans into acceleration and banks into turns.
  Velocity and turn rate come from the model's own motion.
- **Turning:** `entity_views` turns units at a capped rate toward the sim's
  `facing`/`velocity` when the sim exposes them, else the movement direction,
  else the attack target.
- **API, callable by id through `combat_fx.play_*`:** `set_windup(amount, kind)`,
  `strike(kind)`, `hit(from_dir, strength)` (flinch + flash), `die()`
  (collapse, twitch, often ending on its back, then dissolve). The corpse
  stays until the animation ends.
- **Attack styles:** bite (ants), fang (spiders rear up), spray (gaster curled
  under), spit, sting.
- **Idle fidgets:** look, groom, antenna sweep, weight shift and abdomen raise,
  varied per unit.
- **Cost:** off-screen rigs skip posing, far rigs pose at half rate, and idle
  legs re-solve every 4th frame.

## Combat FX and sim events

`combat_fx.gd` handles both event dialects:

- current master: `attacked` (with `ranged`) and `died`. The wind-up is inferred
  from `attack_cooldown`, and ranged projectiles are flown client-side.
- the windup/projectile combat (`feat/ranged-melee-combat`): `attack_windup`,
  `attack_cancelled`, `attack_hit`, `projectile_spawned`, `projectile_impact`,
  `damaged` (splash) and `died` are already wired. Once these arrive, the
  inferred wind-ups switch off.

Effects: acid, fire and venom globs lob with trails; stingers fly flat; impacts
splash. Melee hits throw sparks, and ichor puffs leave capped ground splats
(yellow-green for insects, blue for spiders). Buildings shed dirt and smoke.

## Checking it

```sh
G=/home/energma-dev/tools/godot/Godot_v4.7.2-stable_linux.x86_64
$G --path client res://scenes/model_gallery.tscn                 # browse models
$G --path client -s res://tests/visual_shots.gd -- /tmp/shots    # game shots
BUGWARS_QUALITY=low $G --path client -s res://tests/visual_shots.gd -- /tmp/low
$G --path client -s res://tests/perf_probe.gd -- 80              # 160-unit brawl
$G --headless --path client -s res://scripts/models/tests/run_model_tests.gd
```

Gallery keys: arrow keys or N/P to browse, the list to pick, W walk, A/R
melee/ranged attack, H hit, K die, C construction stage, D damage, T team
colour.
