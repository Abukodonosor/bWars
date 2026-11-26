# Evolution trees

How a bug becomes something else, and why its path matters (Agent S, branch `feat/evolution-tree`).
The tables after "Trees per faction and species" are generated from `data/` by
`python3 tools/gen_evolution_doc.py`; edit the prose here, not the generated part.

## Rules

**Any unit evolves in a building.** A worker or a fighter walks into a mutation building, disappears
for the step's time and comes out evolved. Three kinds of step (`sim/mutation_rules.gd`):

| kind | from data | what happens |
|---|---|---|
| type mutation | `data/mutations/*.json` | `from_unit` becomes `to_unit` (worker -> Soldier, Soldier -> Major). Chains of any length, across buildings or in the same one (a rank ladder: `rank` 1, 2, 3). |
| infusion | synthesised per building with traits (`infuse_<building>`) | any fighter of the faction keeps its type and gains the building's traits and element. Workers only mutate by type; heroes evolve by level; super forms are finished. |
| ascension | synthesised per super form (`ascend_<id>`) | a unit that visited every mutation building of its faction/species and holds the required elements becomes the super form. |

Every step keeps: cost (paid at the door, so cancelling the walk is free), time, supply difference
(checked at the door), requirements (`requires` buildings, `requires_research`, `requires_hero_level`,
`time_of_day` day/night), combat experience (below), per-building `mutation_slots` (0 = unlimited) with a
first-come door queue, the HP ratio (`keep_hp_pct`, default true), and the evolution record. Cooldowns,
abilities and orders start fresh. Cancel inside refunds exactly what was paid and lets the old unit out.
Right-click picks the default step: the lowest-tier type mutation the unit can take now, else the
ascension it qualifies for, else the infusion. A group spreads over the player's buildings of that type,
nearest free slot first, and queues at the clicked one when all are full. A mixed selection evolves per type.

**Inputs and fusion**: a building can take a worker, a warrior (any fighter, a kind or a specific
unit) or both together; a fusion holds its units until every input is there and outputs one
stronger unit. Field format and rules: [docs/evolution/FUSION.md](evolution/FUSION.md).

**Traits** (`data/evolution/traits.json`): what each mutation building gives every unit that comes out of
it, for good. A revisit ranks a trait up only where `max_rank` allows (Chitin Plating I -> II); rank r of
an infusion costs r times the trait's cost and asks r times its experience. Mutation-specific extra traits:
`traits` on a mutation.

**Set bonuses** (`set_bonuses.json`): reached by distinct buildings visited, cumulative (Elite at 3,
Apex at 4). The form shows in the unit's name ("Elite Fire Soldier Ant").

**Super form** (`super_forms.json`): the end of the tree, one per faction (species may have their own).
Requires every mutation building of the faction/species (the centre panel shows "Super bug progress:
3/5 buildings") and all four elements, then an ascension at the Evolution Spire. Expensive, limited per
player (`cap`), a signature ability, and a variant by dominant element (`variants`: Magma Beetle when Fire
leads, Tide Widow when Water leads), else the default unit.

**Experience** (`experience` on a mutation, trait or super form; `consume_pct` on a mutation): a unit
must earn its next step in combat. Every player unit counts hits landed, kills, battles (a hit after 5 s
of quiet starts a new one), damage dealt and taken, healing done and time alive, from the sim's own
`damaged`, `died` and `healed` events (`sim/evo_experience.gd`). A step uses up `consume_pct` percent
(default 100) and the new unit carries the rest, so the next step needs fresh fighting. Locked reasons read
"Needs experience: Hits 6/10, Kills 1/2".

## Elements (aspects)

Every mutation building grants one element; a building that lists two is a **fork** and the player picks
on the Evolve page (one button per element). A first visit adds a point; the element with most points
(ties: the latest) is the unit's element: its name prefix, chip colour, material and VFX. Only the dominant
element's abilities are granted; the second element contributes its stats and, with the first, a
**hybrid** from `combos.json` (Steam, Lava, Mud, Molten, Rust, Iron Colossus) whose `takes` table softens
the counters (Steam takes neutral damage from Fire and Water).

The ring: **Water > Fire > Metal > Earth > Water**; opposites (Fire/Earth, Water/Metal) are neutral.
`element_matrix.json` holds the 4x4 percent table for basic attacks and the named hooks:

- `steam_burst` (Water hits Fire): the target's fire burns are cleansed at once, its Fire abilities lock for 3 s.
- `melt` (Fire hits Metal): -3 armor for 3 s.
- `shatter` (Metal hits Earth): VFX only, the edge is in the table.
- `dam` (Earth hits Water): -20% speed for 2 s.

Identity: Fire = burn dot, faster attacks; Water = chill (slow), healing mist aura, +HP, puts fire out;
Earth = +HP and size, rock shell (40% less damage over time), tremor stomp with knockback; Metal = +armor,
resists pierce, steel mandibles bonus vs armored, slower. Enemy elements are visible: a coloured diamond by
every evolved unit's health bar and an "Element: ..." line with the matchups in the hover card, so
scouting tells you which counter to evolve.

### Element balance

`sim/tests/test_element_balance.gd` duels Soldiers with two points of one element, 4v4, with the row side
starting at 100/85/70/55% HP, on both spawn sides (8 games per pair). Final matrix, accepted by the user
(row beats column, % of games won):

```
         fire water earth metal   overall
fire       -     0    25    75     33%
water     75     -     0     0     25%
earth      0    75     -     0     25%
metal      0    25    75     -     33%
```

Every counter wins 75% (it overcomes most handicaps, not all), no element is above 33% overall; the
rule in the test is counters 60-75% and overall <= 60%. Remaining tuning (not done, user stopped the
balance runs): the matrix is not symmetric in numbers (Fire -> Metal 155%, Water -> Fire 130%,
Metal -> Earth 110%, Earth -> Water 120%) because Metal's armour already does part of the work; hybrids
were measured only before the dominant-element rule and need a fresh pass; the duel uses Soldiers only
(ranged, capitals and day/night phases are untested); trait and set-bonus stats have no matrix of their own.

## Sim API (for the UI and other agents)

- `Command.mutate(tick, player, unit_or_ids, building_id, mutation_id := "", shift := false, aspect := "")`
  and `Command.cancel_mutation(tick, player, ids)`. Empty `mutation_id`: each unit's default step.
- Events: `mutation_queued {id, building, position}`, `mutation_started {id, mutation, building, to_unit,
  total}`, `mutation_progress {id, building, elapsed, total}` (once a second), `mutation_finished {old_id,
  new_id, mutation, building, unit, aspect}` (plus the legacy `mutated {from_id, to_id}`),
  `mutation_cancelled {id, refund}`, `mutation_lost`, `element_hook {hook, attacker, id, vfx}`. An infusion
  keeps the entity (old_id == new_id); a type step makes a new one: re-bind selection and control groups
  with `selection.replace_id(old_id, new_id)` (game.gd does this on `mutated`).
- Queries: `world.mutations_in(building)`, `world.mutation_queue(building)`, `world.mutation_progress(unit)`,
  `world.mutation_rules.default_for/resolve/order_error/cost_for/steps_at/state_for`,
  `world.evolution.display_name/progress/element_of/combo_of/bonus_of/experience_progress/experience_error/
  ready_steps/gain_preview/super_variant`, `world.set_species(player, id)`, `world.complete_research(player, id)`.
- `sim/evolution_tree.gd` (pure, from GameData): `roots(faction, species)`, `children(unit)`, `parents(unit)`,
  `path_cost(from, to)`, `available_mutations(unit, owned_buildings)`, `locked_reason(mutation_id, state)`,
  `layout(faction, species)` and the shared `rows_for(roots, edges)`, `infusions`, `gains_by_path`,
  `set_bonuses`, `combos`, `problems`.

## Client API (Agent I: centre panel, command card)

All in `client/scripts/ui/evolution_logic.gd`, static and headless-testable:

- `evolution_row(world, unit_id)`: `{name, element, element_name, color, combo, traits: [{id, name, icon,
  rank, rank_text}], aspects, visited, total, missing, form, next: [{id, title, rows, ready, why}], ready,
  mutating, progress_text}`; `rows` are `{stat, label, have, need, done}` for bars like "Hits 6/10".
  `row_text(world, unit, player)` is the one-line version the centre panel shows now.
- `options(world, player, ids, species)`: the Evolve page entries (per unit type), `commands(...)`,
  `smart_commands(...)` (right-click), `evolvers_at(...)`, `pick_targets(...)` (MUTATE_PICK glow),
  `ready_ids(...)` (gold marker), `scout_aspect(world, unit_id)` (enemy element chip),
  `tree_model(world, player, species, selection, focus_unit)`, `element_ring(data)`, `matchup_lines(...)`.
- Hooks already in: Evolve page (T) with fork buttons and Tree (T), T opens the tree when the card does
  not use it, a Tree button next to Help, the evolution row in the centre panel, the ready marker and
  element diamond in `health_bars.gd`, the element line in the hover card, F12 help entries.

## Engine needs (not built; nearest existing effect in brackets)

- Damage reflection for Metal (more armor instead).
- Fire trail and explosion on death (`on_death` passives arrive with feat/unit-roster; burn dot for now).
- Terrain-aware mobility for Water over water and mud (none).
- Cleanse as an ability effect (only the steam_burst hook cleanses).
- Ability silence (the hook puts the target's Fire abilities on cooldown instead).
- Model scale from `scale_pct` (exposed in `Bonus.stats.scale_pct`; the client does not scale models yet)
  and element materials/VFX on models (ids below).
- A research system (`requires_research` reads `world.complete_research`, which nothing calls yet).
- Veterancy beyond the experience record (hero XP is not carried: heroes cannot be mutation sources).

## Open items

- **Models (Agent G):** the four super-form units have no model scripts yet, so
  `res://scripts/models/tests/run_model_tests.gd` reports exactly those ids; the model test forbids
  scaled copies, so no placeholder was added.
- Tests written after the user stopped test runs (experience, rank ladder, client logic, rows_for) have
  not been run; see the commit messages.

<!-- evolution:generated:start -->

## Trees per faction and species (generated)

### Ants (`ants`)

```
row 0: Worker Ant [ant_worker]
row 1: Jelly Carrier [ant_jelly_carrier]   Nurse Ant [ant_nurse]   Rhino Beetle [ant_rhino_beetle]   Soldier Ant [ant_soldier]   Spitter [ant_spitter]
row 2: Major Ant [ant_major]

Soldier Ant --[Caste Chamber 60/120, 28 s]--> Major Ant
Worker Ant --[Caste Chamber 70/110, 24 s]--> Jelly Carrier
Worker Ant --[Fungus Garden 40/60, 18 s]--> Nurse Ant
Worker Ant --[Beetle Pen 200/350, 70 s]--> Rhino Beetle
Worker Ant --[Chitin Forge 40/50, 20 s]--> Soldier Ant
Worker Ant --[Venom Nest 40/70, 21 s]--> Spitter
```

```mermaid
graph TD
  ant_soldier[Soldier Ant] -->|Caste Chamber 60/120| ant_major[Major Ant]
  ant_worker[Worker Ant] -->|Caste Chamber 70/110| ant_jelly_carrier[Jelly Carrier]
  ant_worker[Worker Ant] -->|Fungus Garden 40/60| ant_nurse[Nurse Ant]
  ant_worker[Worker Ant] -->|Beetle Pen 200/350| ant_rhino_beetle[Rhino Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 40/50| ant_soldier[Soldier Ant]
  ant_worker[Worker Ant] -->|Venom Nest 40/70| ant_spitter[Spitter]
  any((every building)) -->|Evolution Spire 300/300| ant_super_beetle{{Super Beetle}}
```

Super bug progress counts **5 buildings**: Beetle Pen, Caste Chamber, Chitin Forge, Evolution Spire, Venom Nest.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Beetle Pen `ant_beetle_pen` | Horn Charge `trait_horn_charge` | Earth or Metal (fork) | 60/60, 16 |
| Caste Chamber `ant_caste_chamber` | Caste Bulk `trait_caste_bulk` (max 2) | Earth | 40/40, 12 |
| Chitin Forge `ant_chitin_forge` | Chitin Plating `trait_chitin_plating` (max 2) | Metal | 40/40, 12 |
| Evolution Spire `ant_upgrade_spire` | Spire Resonance `trait_spire_resonance` | Fire or Water (fork) | 50/70, 14 |
| Venom Nest `ant_venom_nest` | Venom Glands `trait_venom_glands` | Fire or Water (fork) | 40/40, 12 |

Set bonuses: **Elite** at 3 buildings (Visited 3 different mutation buildings: +30 HP and +2 damage.); **Apex** at 4 buildings (Visited 4 different mutation buildings: a further +60 HP, +1 armor and +10% attack speed.).

Super form **Elemental Apex** `super_ants`: ascend at Evolution Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Super Beetle `ant_super_beetle`; variants: Magma Beetle `ant_super_magma_beetle` when Fire dominates.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Ants / Red Ants (`ants`, `red_ants`)

```
row 0: Worker Ant [ant_worker]
row 1: Jelly Carrier [ant_jelly_carrier]   Nurse Ant [ant_nurse]   Rhino Beetle [ant_rhino_beetle]   Soldier Ant [ant_soldier]   Fire Spitter [red_fire_spitter]
row 2: Major Ant [ant_major]

Soldier Ant --[Caste Chamber 60/120, 28 s]--> Major Ant
Worker Ant --[Caste Chamber 70/110, 24 s]--> Jelly Carrier
Worker Ant --[Fungus Garden 40/60, 18 s]--> Nurse Ant
Worker Ant --[Beetle Pen 200/350, 70 s]--> Rhino Beetle
Worker Ant --[Chitin Forge 40/50, 20 s]--> Soldier Ant
Worker Ant --[Ember Nest 45/70, 21 s]--> Fire Spitter
```

```mermaid
graph TD
  ant_soldier[Soldier Ant] -->|Caste Chamber 60/120| ant_major[Major Ant]
  ant_worker[Worker Ant] -->|Caste Chamber 70/110| ant_jelly_carrier[Jelly Carrier]
  ant_worker[Worker Ant] -->|Fungus Garden 40/60| ant_nurse[Nurse Ant]
  ant_worker[Worker Ant] -->|Beetle Pen 200/350| ant_rhino_beetle[Rhino Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 40/50| ant_soldier[Soldier Ant]
  ant_worker[Worker Ant] -->|Ember Nest 45/70| red_fire_spitter[Fire Spitter]
  any((every building)) -->|Evolution Spire 300/300| ant_super_beetle{{Super Beetle}}
```

Super bug progress counts **5 buildings**: Beetle Pen, Caste Chamber, Chitin Forge, Evolution Spire, Ember Nest.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Beetle Pen `ant_beetle_pen` | Horn Charge `trait_horn_charge` | Earth or Metal (fork) | 60/60, 16 |
| Caste Chamber `ant_caste_chamber` | Caste Bulk `trait_caste_bulk` (max 2) | Earth | 40/40, 12 |
| Chitin Forge `ant_chitin_forge` | Chitin Plating `trait_chitin_plating` (max 2) | Metal | 40/40, 12 |
| Evolution Spire `ant_upgrade_spire` | Spire Resonance `trait_spire_resonance` | Fire or Water (fork) | 50/70, 14 |
| Ember Nest `red_ember_nest` | Ember Glands `trait_ember_glands` | Fire | 40/40, 12 |

Set bonuses: **Elite** at 3 buildings (Visited 3 different mutation buildings: +30 HP and +2 damage.); **Apex** at 4 buildings (Visited 4 different mutation buildings: a further +60 HP, +1 armor and +10% attack speed.).

Super form **Elemental Apex** `super_ants`: ascend at Evolution Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Super Beetle `ant_super_beetle`; variants: Magma Beetle `ant_super_magma_beetle` when Fire dominates.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Ants / Yellow Ants (`ants`, `yellow_ants`)

```
row 0: Worker Ant [ant_worker]
row 1: Jelly Carrier [ant_jelly_carrier]   Nurse Ant [ant_nurse]   Rhino Beetle [ant_rhino_beetle]   Soldier Ant [ant_soldier]   Spitter [ant_spitter]   Runner Ant [yellow_runner]

Worker Ant --[Fungus Garden 40/60, 18 s]--> Nurse Ant
Worker Ant --[Beetle Pen 200/350, 70 s]--> Rhino Beetle
Worker Ant --[Chitin Forge 40/50, 20 s]--> Soldier Ant
Worker Ant --[Venom Nest 40/70, 21 s]--> Spitter
Worker Ant --[Tunnel Network 70/110, 24 s]--> Jelly Carrier
Worker Ant --[Tunnel Network 50/60, 18 s]--> Runner Ant
```

```mermaid
graph TD
  ant_worker[Worker Ant] -->|Fungus Garden 40/60| ant_nurse[Nurse Ant]
  ant_worker[Worker Ant] -->|Beetle Pen 200/350| ant_rhino_beetle[Rhino Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 40/50| ant_soldier[Soldier Ant]
  ant_worker[Worker Ant] -->|Venom Nest 40/70| ant_spitter[Spitter]
  ant_worker[Worker Ant] -->|Tunnel Network 70/110| ant_jelly_carrier[Jelly Carrier]
  ant_worker[Worker Ant] -->|Tunnel Network 50/60| yellow_runner[Runner Ant]
  any((every building)) -->|Evolution Spire 300/300| ant_super_beetle{{Super Beetle}}
```

Super bug progress counts **5 buildings**: Beetle Pen, Chitin Forge, Evolution Spire, Venom Nest, Tunnel Network.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Beetle Pen `ant_beetle_pen` | Horn Charge `trait_horn_charge` | Earth or Metal (fork) | 60/60, 16 |
| Chitin Forge `ant_chitin_forge` | Chitin Plating `trait_chitin_plating` (max 2) | Metal | 40/40, 12 |
| Evolution Spire `ant_upgrade_spire` | Spire Resonance `trait_spire_resonance` | Fire or Water (fork) | 50/70, 14 |
| Venom Nest `ant_venom_nest` | Venom Glands `trait_venom_glands` | Fire or Water (fork) | 40/40, 12 |
| Tunnel Network `yellow_tunnel_network` | Tunnel Digger `trait_tunnel_digger` | Earth or Water (fork) | 40/40, 12 |

Set bonuses: **Elite** at 3 buildings (Visited 3 different mutation buildings: +30 HP and +2 damage.); **Apex** at 4 buildings (Visited 4 different mutation buildings: a further +60 HP, +1 armor and +10% attack speed.).

Super form **Elemental Apex** `super_ants`: ascend at Evolution Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Super Beetle `ant_super_beetle`; variants: Magma Beetle `ant_super_magma_beetle` when Fire dominates.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Spiders (`spiders`)

```
row 0: Spiderling [spider_spiderling]
row 1: Cocoon Tender [spider_cocoon_tender]   Giant Tarantula [spider_giant_tarantula]   Silk Healer [spider_silk_healer]   Trapdoor Spider [spider_trapdoor]   Silk Weaver [spider_weaver]   Widow [spider_widow]

Spiderling --[Evolution Spire 80/120, 26 s]--> Cocoon Tender
Spiderling --[Brood Throne 220/380, 75 s]--> Giant Tarantula
Spiderling --[Cocoon Larder 50/70, 20 s]--> Silk Healer
Spiderling --[Ambush Burrow 60/80, 24 s]--> Trapdoor Spider
Spiderling --[Silk Loom 50/70, 22 s]--> Silk Weaver
Spiderling --[Venom Den 80/140, 32 s]--> Widow
```

```mermaid
graph TD
  spider_spiderling[Spiderling] -->|Evolution Spire 80/120| spider_cocoon_tender[Cocoon Tender]
  spider_spiderling[Spiderling] -->|Brood Throne 220/380| spider_giant_tarantula[Giant Tarantula]
  spider_spiderling[Spiderling] -->|Cocoon Larder 50/70| spider_silk_healer[Silk Healer]
  spider_spiderling[Spiderling] -->|Ambush Burrow 60/80| spider_trapdoor[Trapdoor Spider]
  spider_spiderling[Spiderling] -->|Silk Loom 50/70| spider_weaver[Silk Weaver]
  spider_spiderling[Spiderling] -->|Venom Den 80/140| spider_widow[Widow]
  any((every building)) -->|Evolution Spire 300/300| spider_super_tarantula{{Super Tarantula}}
```

Super bug progress counts **5 buildings**: Ambush Burrow, Brood Throne, Silk Loom, Evolution Spire, Venom Den.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Ambush Burrow `spider_ambush_burrow` | Ambush Instinct `trait_ambush_instinct` | Earth | 40/40, 12 |
| Brood Throne `spider_brood_throne` | Brood Mass `trait_brood_mass` (max 2) | Earth or Fire (fork) | 60/60, 16 |
| Silk Loom `spider_silk_loom` | Web Spinner `trait_web_spinner` | Metal | 40/40, 12 |
| Evolution Spire `spider_upgrade_spire` | Spire Resonance `trait_spider_resonance` | Metal or Water (fork) | 50/70, 14 |
| Venom Den `spider_venom_den` | Venom Sacs `trait_venom_sacs` | Fire or Water (fork) | 40/40, 12 |

Set bonuses: **Elite** at 3 buildings (Visited 3 different mutation buildings: +30 HP and +2 damage.); **Apex** at 4 buildings (Visited 4 different mutation buildings: a further +60 HP, +1 armor and +10% attack speed.).

Super form **Elemental Apex** `super_spiders`: ascend at Evolution Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Super Tarantula `spider_super_tarantula`; variants: Tide Widow `spider_super_tide_widow` when Water dominates.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

## Element matrix (generated)

Percent of a basic attack's damage, attacker element (row) against target element (column):

| attacker \ target | Fire | Water | Earth | Metal |
|---|---|---|---|---|
| Fire | 100 | 70 | 100 | 155 |
| Water | 130 | 100 | 80 | 100 |
| Earth | 100 | 120 | 100 | 90 |
| Metal | 80 | 100 | 110 | 100 |

Element hooks:

- `steam_burst` (Water hits Fire): Water extinguishes Fire: the target's burns are put out at once and its fire abilities are locked for 3 s. VFX `vfx_steam_burst`.
- `melt` (Fire hits Metal): Fire melts Metal plating: -3 armor for 3 s. VFX `vfx_melt`.
- `shatter` (Metal hits Earth): Metal cuts into Earth's rock shell (cracking VFX; the +25% is in the table). VFX `vfx_shatter`.
- `dam` (Earth hits Water): Earth dams Water: -20% speed for 2 s. VFX `vfx_dam`.

| aspect | colour | icon | material | vfx | stats per point | abilities | resists |
|---|---|---|---|---|---|---|---|
| Fire `fire` | `#ff5a1f` | `element_fire` | `mat_fire_embers` | `vfx_fire_embers` | attack_speed_pct +12 | evo_fire_burn | - |
| Water `water` | `#1f6fff` | `element_water` | `mat_water_droplets` | `vfx_water_droplets` | hp +35 | evo_water_chill, evo_water_mist | - |
| Earth `earth` | `#c8962c` | `element_earth` | `mat_earth_rock` | `vfx_earth_dust` | hp +35, scale_pct +10 | evo_earth_tremor | dot 60% |
| Metal `metal` | `#9aa4ae` | `element_metal` | `mat_metal_steel` | `vfx_metal_glint` | armor +1, speed -0.15 | evo_metal_mandibles | pierce 80% |

| hybrid | aspects | colour | icon | vfx | takes | stats |
|---|---|---|---|---|---|---|
| Iron Colossus `combo_iron_colossus` | earth + metal | `#6d7680` | `combo_iron_colossus` | `vfx_iron_colossus` | Fire 100%, Metal 100% | - |
| Lava `combo_lava` | earth + fire | `#ff7a2a` | `combo_lava` | `vfx_lava` | Metal 100%, Water 100% | - |
| Molten `combo_molten` | fire + metal | `#ff9b3a` | `combo_molten` | `vfx_molten` | Fire 100%, Water 100% | - |
| Mud `combo_mud` | earth + water | `#7a5a32` | `combo_mud` | `vfx_mud` | Earth 100%, Metal 100% | - |
| Rust `combo_rust` | metal + water | `#a8552a` | `combo_rust` | `vfx_rust` | Earth 100%, Fire 100% | - |
| Steam `combo_steam` | fire + water | `#d8e4ee` | `combo_steam` | `vfx_steam` | Fire 100%, Water 100% | - |

## Ids for Agents G (models, materials), L (VFX) and O (icons) (generated)

- Super form units (G: one model each; O: unit icon): `ant_super_beetle`, `ant_super_magma_beetle`, `spider_super_tarantula`, `spider_super_tide_widow`.
- Element materials (G: a material per element on chitin/silk plates): `mat_earth_rock`, `mat_fire_embers`, `mat_metal_steel`, `mat_water_droplets`.
- Element and hybrid VFX (L): `vfx_earth_dust`, `vfx_fire_embers`, `vfx_metal_glint`, `vfx_water_droplets`, `vfx_iron_colossus`, `vfx_lava`, `vfx_molten`, `vfx_mud`, `vfx_rust`, `vfx_steam`; hook VFX: `vfx_steam_burst`, `vfx_melt`, `vfx_shatter`, `vfx_dam`.
- Icons (O): traits `trait_ambush_instinct`, `trait_brood_mass`, `trait_caste_bulk`, `trait_chitin_plating`, `trait_ember_glands`, `trait_horn_charge`, `trait_spider_resonance`, `trait_spire_resonance`, `trait_tunnel_digger`, `trait_venom_glands`, `trait_venom_sacs`, `trait_web_spinner`; elements `element_earth`, `element_fire`, `element_metal`, `element_water`; hybrids `combo_iron_colossus`, `combo_lava`, `combo_molten`, `combo_mud`, `combo_rust`, `combo_steam`; set bonuses `set_apex`, `set_elite`; super forms `super_ants`, `super_spiders`.
- New abilities (O: ability icon each): `ant_beetle_charge`, `ant_super_quake`, `evo_dam`, `evo_earth_tremor`, `evo_fire_burn`, `evo_melt`, `evo_metal_mandibles`, `evo_venom_bite`, `evo_water_chill`, `evo_water_mist`, `spider_super_web_storm`, `spider_tarantula_stomp`, `spider_web_shot`.
- Trait ids: `trait_ambush_instinct`, `trait_brood_mass`, `trait_caste_bulk`, `trait_chitin_plating`, `trait_ember_glands`, `trait_horn_charge`, `trait_spider_resonance`, `trait_spire_resonance`, `trait_tunnel_digger`, `trait_venom_glands`, `trait_venom_sacs`, `trait_web_spinner`.
- Aspect ids: `earth`, `fire`, `metal`, `water`; hybrid names: Iron Colossus `combo_iron_colossus`, Lava `combo_lava`, Molten `combo_molten`, Mud `combo_mud`, Rust `combo_rust`, Steam `combo_steam`.

<!-- evolution:generated:end -->
