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
row 1: Alate [ant_alate]   Bombardier Beetle [ant_bombardier_beetle]   Burster [ant_burster]   Catapult Beetle [ant_catapult_beetle]   Herald [ant_herald]   Jelly Carrier [ant_jelly_carrier]   Nurse Ant [ant_nurse]   Resin Layer [ant_resin_layer]   Rhino Beetle [ant_rhino_beetle]   Soldier Ant [ant_soldier]   Spitter [ant_spitter]   Thorn Archer [ant_thorn_archer]
row 2: Bullet Ant [ant_bullet_ant]   Major Ant [ant_major]   Thorn Marksman [ant_thorn_marksman]   Thorn Volleyer [ant_thorn_volleyer]

Soldier Ant --[Chitin Forge 45/75, 24 s]--> Bullet Ant   (needs Beetle Pen)
Soldier Ant --[Caste Chamber 70/140, 28 s]--> Major Ant
Thorn Archer --[Brood Spire 30/50, 22 s]--> Thorn Marksman   (needs Beetle Pen; research ant_mutation_tower_tier_2)
Thorn Archer --[Brood Spire 50/80, 22 s]--> Thorn Volleyer   (needs Beetle Pen; research ant_mutation_tower_tier_3)
Worker Ant --[Royal Altar 60/90, 22 s]--> Alate   (needs Resin Spire)
Worker Ant --[Beetle Pen 130/180, 32 s]--> Bombardier Beetle
Worker Ant --[Chitin Forge 35/45, 12 s]--> Burster   (needs Resin Spire)
Worker Ant --[Sapper Pit 90/140, 28 s]--> Catapult Beetle
Worker Ant --[Royal Altar 80/140, 24 s]--> Herald   (needs Beetle Pen)
Worker Ant --[Caste Chamber 30/50, 24 s]--> Jelly Carrier
Worker Ant --[Fungus Garden 40/60, 18 s]--> Nurse Ant
Worker Ant --[Brood Spire 40/60, 20 s]--> Resin Layer
Worker Ant --[Beetle Pen 270/440, 70 s]--> Rhino Beetle
Worker Ant --[Chitin Forge 40/50, 20 s]--> Soldier Ant
Worker Ant --[Venom Nest 40/70, 21 s]--> Spitter
Worker Ant --[Brood Spire 40/50, 18 s]--> Thorn Archer
```

```mermaid
graph TD
  ant_soldier[Soldier Ant] -->|Chitin Forge 45/75| ant_bullet_ant[Bullet Ant]
  ant_soldier[Soldier Ant] -->|Caste Chamber 70/140| ant_major[Major Ant]
  ant_thorn_archer[Thorn Archer] -->|Brood Spire 30/50| ant_thorn_marksman[Thorn Marksman]
  ant_thorn_archer[Thorn Archer] -->|Brood Spire 50/80| ant_thorn_volleyer[Thorn Volleyer]
  ant_worker[Worker Ant] -->|Royal Altar 60/90| ant_alate[Alate]
  ant_worker[Worker Ant] -->|Beetle Pen 130/180| ant_bombardier_beetle[Bombardier Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 35/45| ant_burster[Burster]
  ant_worker[Worker Ant] -->|Sapper Pit 90/140| ant_catapult_beetle[Catapult Beetle]
  ant_worker[Worker Ant] -->|Royal Altar 80/140| ant_herald[Herald]
  ant_worker[Worker Ant] -->|Caste Chamber 30/50| ant_jelly_carrier[Jelly Carrier]
  ant_worker[Worker Ant] -->|Fungus Garden 40/60| ant_nurse[Nurse Ant]
  ant_worker[Worker Ant] -->|Brood Spire 40/60| ant_resin_layer[Resin Layer]
  ant_worker[Worker Ant] -->|Beetle Pen 270/440| ant_rhino_beetle[Rhino Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 40/50| ant_soldier[Soldier Ant]
  ant_worker[Worker Ant] -->|Venom Nest 40/70| ant_spitter[Spitter]
  ant_worker[Worker Ant] -->|Brood Spire 40/50| ant_thorn_archer[Thorn Archer]
  any((every building)) -->|Resin Spire 300/300| ant_super_beetle{{Super Beetle}}
```

Super bug progress counts **7 buildings**: Beetle Pen, Caste Chamber, Chitin Forge, Brood Spire, Sapper Pit, Resin Spire, Venom Nest.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Beetle Pen `ant_beetle_pen` | Horn Charge `trait_horn_charge` | Earth or Metal (fork) | 60/60, 16 |
| Caste Chamber `ant_caste_chamber` | Caste Bulk `trait_caste_bulk` (max 2) | Earth | 40/40, 12 |
| Chitin Forge `ant_chitin_forge` | Chitin Plating `trait_chitin_plating` (max 2) | Metal | 40/40, 12 |
| Brood Spire `ant_mutation_tower` | Brood Tempering `trait_brood_tempering` (max 2) | - | 40/40, 12 |
| Sapper Pit `ant_siege_workshop` | Siege Bracing `trait_siege_bracing` (max 2) | - | 40/60, 14 |
| Resin Spire `ant_upgrade_spire` | Spire Resonance `trait_spire_resonance` | Fire or Water (fork) | 50/70, 14 |
| Venom Nest `ant_venom_nest` | Venom Glands `trait_venom_glands` | Fire or Water (fork) | 40/40, 12 |

Set bonuses: **Elite** at 3 buildings (Visited 3 different mutation buildings: +30 HP and +2 damage.); **Apex** at 4 buildings (Visited 4 different mutation buildings: a further +60 HP, +1 armor and +10% attack speed.).

Super form **Elemental Apex** `super_ants`: ascend at Resin Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Super Beetle `ant_super_beetle`; variants: Magma Beetle `ant_super_magma_beetle` when Fire dominates.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Ants / Red Ants (`ants`, `red_ants`)

```
row 0: Worker Ant [ant_worker]
row 1: Alate [ant_alate]   Bombardier Beetle [ant_bombardier_beetle]   Burster [ant_burster]   Catapult Beetle [ant_catapult_beetle]   Herald [ant_herald]   Jelly Carrier [ant_jelly_carrier]   Nurse Ant [ant_nurse]   Resin Layer [ant_resin_layer]   Rhino Beetle [ant_rhino_beetle]   Soldier Ant [ant_soldier]   Thorn Archer [ant_thorn_archer]   Fire Spitter [red_fire_spitter]
row 2: Bullet Ant [ant_bullet_ant]   Major Ant [ant_major]   Thorn Marksman [ant_thorn_marksman]   Thorn Volleyer [ant_thorn_volleyer]

Soldier Ant --[Chitin Forge 45/75, 24 s]--> Bullet Ant   (needs Beetle Pen)
Soldier Ant --[Caste Chamber 70/140, 28 s]--> Major Ant
Thorn Archer --[Brood Spire 30/50, 22 s]--> Thorn Marksman   (needs Beetle Pen; research ant_mutation_tower_tier_2)
Thorn Archer --[Brood Spire 50/80, 22 s]--> Thorn Volleyer   (needs Beetle Pen; research ant_mutation_tower_tier_3)
Worker Ant --[Royal Altar 60/90, 22 s]--> Alate   (needs Resin Spire)
Worker Ant --[Beetle Pen 130/180, 32 s]--> Bombardier Beetle
Worker Ant --[Chitin Forge 35/45, 12 s]--> Burster   (needs Resin Spire)
Worker Ant --[Sapper Pit 90/140, 28 s]--> Catapult Beetle
Worker Ant --[Royal Altar 80/140, 24 s]--> Herald   (needs Beetle Pen)
Worker Ant --[Caste Chamber 30/50, 24 s]--> Jelly Carrier
Worker Ant --[Fungus Garden 40/60, 18 s]--> Nurse Ant
Worker Ant --[Brood Spire 40/60, 20 s]--> Resin Layer
Worker Ant --[Beetle Pen 270/440, 70 s]--> Rhino Beetle
Worker Ant --[Chitin Forge 40/50, 20 s]--> Soldier Ant
Worker Ant --[Brood Spire 40/50, 18 s]--> Thorn Archer
Worker Ant --[Ember Nest 45/70, 21 s]--> Fire Spitter
```

```mermaid
graph TD
  ant_soldier[Soldier Ant] -->|Chitin Forge 45/75| ant_bullet_ant[Bullet Ant]
  ant_soldier[Soldier Ant] -->|Caste Chamber 70/140| ant_major[Major Ant]
  ant_thorn_archer[Thorn Archer] -->|Brood Spire 30/50| ant_thorn_marksman[Thorn Marksman]
  ant_thorn_archer[Thorn Archer] -->|Brood Spire 50/80| ant_thorn_volleyer[Thorn Volleyer]
  ant_worker[Worker Ant] -->|Royal Altar 60/90| ant_alate[Alate]
  ant_worker[Worker Ant] -->|Beetle Pen 130/180| ant_bombardier_beetle[Bombardier Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 35/45| ant_burster[Burster]
  ant_worker[Worker Ant] -->|Sapper Pit 90/140| ant_catapult_beetle[Catapult Beetle]
  ant_worker[Worker Ant] -->|Royal Altar 80/140| ant_herald[Herald]
  ant_worker[Worker Ant] -->|Caste Chamber 30/50| ant_jelly_carrier[Jelly Carrier]
  ant_worker[Worker Ant] -->|Fungus Garden 40/60| ant_nurse[Nurse Ant]
  ant_worker[Worker Ant] -->|Brood Spire 40/60| ant_resin_layer[Resin Layer]
  ant_worker[Worker Ant] -->|Beetle Pen 270/440| ant_rhino_beetle[Rhino Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 40/50| ant_soldier[Soldier Ant]
  ant_worker[Worker Ant] -->|Brood Spire 40/50| ant_thorn_archer[Thorn Archer]
  ant_worker[Worker Ant] -->|Ember Nest 45/70| red_fire_spitter[Fire Spitter]
  any((every building)) -->|Resin Spire 300/300| ant_super_beetle{{Super Beetle}}
```

Super bug progress counts **7 buildings**: Beetle Pen, Caste Chamber, Chitin Forge, Brood Spire, Sapper Pit, Resin Spire, Ember Nest.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Beetle Pen `ant_beetle_pen` | Horn Charge `trait_horn_charge` | Earth or Metal (fork) | 60/60, 16 |
| Caste Chamber `ant_caste_chamber` | Caste Bulk `trait_caste_bulk` (max 2) | Earth | 40/40, 12 |
| Chitin Forge `ant_chitin_forge` | Chitin Plating `trait_chitin_plating` (max 2) | Metal | 40/40, 12 |
| Brood Spire `ant_mutation_tower` | Brood Tempering `trait_brood_tempering` (max 2) | - | 40/40, 12 |
| Sapper Pit `ant_siege_workshop` | Siege Bracing `trait_siege_bracing` (max 2) | - | 40/60, 14 |
| Resin Spire `ant_upgrade_spire` | Spire Resonance `trait_spire_resonance` | Fire or Water (fork) | 50/70, 14 |
| Ember Nest `red_ember_nest` | Ember Glands `trait_ember_glands` | Fire | 40/40, 12 |

Set bonuses: **Elite** at 3 buildings (Visited 3 different mutation buildings: +30 HP and +2 damage.); **Apex** at 4 buildings (Visited 4 different mutation buildings: a further +60 HP, +1 armor and +10% attack speed.).

Super form **Elemental Apex** `super_ants`: ascend at Resin Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Super Beetle `ant_super_beetle`; variants: Magma Beetle `ant_super_magma_beetle` when Fire dominates.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Ants / Yellow Ants (`ants`, `yellow_ants`)

```
row 0: Worker Ant [ant_worker]
row 1: Alate [ant_alate]   Bombardier Beetle [ant_bombardier_beetle]   Burster [ant_burster]   Catapult Beetle [ant_catapult_beetle]   Herald [ant_herald]   Jelly Carrier [ant_jelly_carrier]   Nurse Ant [ant_nurse]   Resin Layer [ant_resin_layer]   Rhino Beetle [ant_rhino_beetle]   Soldier Ant [ant_soldier]   Spitter [ant_spitter]   Thorn Archer [ant_thorn_archer]   Runner Ant [yellow_runner]
row 2: Bullet Ant [ant_bullet_ant]   Thorn Marksman [ant_thorn_marksman]   Thorn Volleyer [ant_thorn_volleyer]

Soldier Ant --[Chitin Forge 45/75, 24 s]--> Bullet Ant   (needs Beetle Pen)
Thorn Archer --[Brood Spire 30/50, 22 s]--> Thorn Marksman   (needs Beetle Pen; research ant_mutation_tower_tier_2)
Thorn Archer --[Brood Spire 50/80, 22 s]--> Thorn Volleyer   (needs Beetle Pen; research ant_mutation_tower_tier_3)
Worker Ant --[Royal Altar 60/90, 22 s]--> Alate   (needs Resin Spire)
Worker Ant --[Beetle Pen 130/180, 32 s]--> Bombardier Beetle
Worker Ant --[Chitin Forge 35/45, 12 s]--> Burster   (needs Resin Spire)
Worker Ant --[Sapper Pit 90/140, 28 s]--> Catapult Beetle
Worker Ant --[Royal Altar 80/140, 24 s]--> Herald   (needs Beetle Pen)
Worker Ant --[Fungus Garden 40/60, 18 s]--> Nurse Ant
Worker Ant --[Brood Spire 40/60, 20 s]--> Resin Layer
Worker Ant --[Beetle Pen 270/440, 70 s]--> Rhino Beetle
Worker Ant --[Chitin Forge 40/50, 20 s]--> Soldier Ant
Worker Ant --[Venom Nest 40/70, 21 s]--> Spitter
Worker Ant --[Brood Spire 40/50, 18 s]--> Thorn Archer
Worker Ant --[Tunnel Network 30/50, 24 s]--> Jelly Carrier
Worker Ant --[Tunnel Network 50/60, 18 s]--> Runner Ant
```

```mermaid
graph TD
  ant_soldier[Soldier Ant] -->|Chitin Forge 45/75| ant_bullet_ant[Bullet Ant]
  ant_thorn_archer[Thorn Archer] -->|Brood Spire 30/50| ant_thorn_marksman[Thorn Marksman]
  ant_thorn_archer[Thorn Archer] -->|Brood Spire 50/80| ant_thorn_volleyer[Thorn Volleyer]
  ant_worker[Worker Ant] -->|Royal Altar 60/90| ant_alate[Alate]
  ant_worker[Worker Ant] -->|Beetle Pen 130/180| ant_bombardier_beetle[Bombardier Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 35/45| ant_burster[Burster]
  ant_worker[Worker Ant] -->|Sapper Pit 90/140| ant_catapult_beetle[Catapult Beetle]
  ant_worker[Worker Ant] -->|Royal Altar 80/140| ant_herald[Herald]
  ant_worker[Worker Ant] -->|Fungus Garden 40/60| ant_nurse[Nurse Ant]
  ant_worker[Worker Ant] -->|Brood Spire 40/60| ant_resin_layer[Resin Layer]
  ant_worker[Worker Ant] -->|Beetle Pen 270/440| ant_rhino_beetle[Rhino Beetle]
  ant_worker[Worker Ant] -->|Chitin Forge 40/50| ant_soldier[Soldier Ant]
  ant_worker[Worker Ant] -->|Venom Nest 40/70| ant_spitter[Spitter]
  ant_worker[Worker Ant] -->|Brood Spire 40/50| ant_thorn_archer[Thorn Archer]
  ant_worker[Worker Ant] -->|Tunnel Network 30/50| ant_jelly_carrier[Jelly Carrier]
  ant_worker[Worker Ant] -->|Tunnel Network 50/60| yellow_runner[Runner Ant]
  any((every building)) -->|Resin Spire 300/300| ant_super_beetle{{Super Beetle}}
```

Super bug progress counts **7 buildings**: Beetle Pen, Chitin Forge, Brood Spire, Sapper Pit, Resin Spire, Venom Nest, Tunnel Network.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Beetle Pen `ant_beetle_pen` | Horn Charge `trait_horn_charge` | Earth or Metal (fork) | 60/60, 16 |
| Chitin Forge `ant_chitin_forge` | Chitin Plating `trait_chitin_plating` (max 2) | Metal | 40/40, 12 |
| Brood Spire `ant_mutation_tower` | Brood Tempering `trait_brood_tempering` (max 2) | - | 40/40, 12 |
| Sapper Pit `ant_siege_workshop` | Siege Bracing `trait_siege_bracing` (max 2) | - | 40/60, 14 |
| Resin Spire `ant_upgrade_spire` | Spire Resonance `trait_spire_resonance` | Fire or Water (fork) | 50/70, 14 |
| Venom Nest `ant_venom_nest` | Venom Glands `trait_venom_glands` | Fire or Water (fork) | 40/40, 12 |
| Tunnel Network `yellow_tunnel_network` | Tunnel Digger `trait_tunnel_digger` | Earth or Water (fork) | 40/40, 12 |

Set bonuses: **Elite** at 3 buildings (Visited 3 different mutation buildings: +30 HP and +2 damage.); **Apex** at 4 buildings (Visited 4 different mutation buildings: a further +60 HP, +1 armor and +10% attack speed.).

Super form **Elemental Apex** `super_ants`: ascend at Resin Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Super Beetle `ant_super_beetle`; variants: Magma Beetle `ant_super_magma_beetle` when Fire dominates.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Hive of the Meadow (`bees`)

```
row 0: Worker Bee [bee_worker]
row 1: Banner Drone [bee_banner_drone]   Bumblebee [bee_bumblebee]   Guard Bee [bee_guard]   Honey Bomber [bee_honey_bomber]   Honey Dripper [bee_honey_dripper]   Pollen Drifter [bee_pollen_drifter]   Royal Jelly Nurse [bee_royal_nurse]   Sting Bomber [bee_sting_bomber]   Stinger Archer [bee_stinger_archer]   Wasp Raider [bee_wasp_raider]
row 2: Hornet [bee_hornet]

Wasp Raider --[Royal Jelly Lab 50/80, 24 s]--> Hornet
Worker Bee --[Royal Jelly Lab 70/130, 24 s]--> Banner Drone
Worker Bee --[Royal Jelly Lab 270/420, 70 s]--> Bumblebee
Worker Bee --[Wax Forge 40/50, 20 s]--> Guard Bee
Worker Bee --[Royal Jelly Lab 100/150, 30 s]--> Honey Bomber
Worker Bee --[Upgrade Spire 40/60, 20 s]--> Honey Dripper
Worker Bee --[Upgrade Spire 50/60, 24 s]--> Pollen Drifter
Worker Bee --[Honeycomb House 40/60, 18 s]--> Royal Jelly Nurse
Worker Bee --[Stinger Barracks 30/40, 12 s]--> Sting Bomber   (needs Upgrade Spire)
Worker Bee --[Wax Forge 45/65, 21 s]--> Stinger Archer
Worker Bee --[Stinger Barracks 50/60, 18 s]--> Wasp Raider
```

```mermaid
graph TD
  bee_wasp_raider[Wasp Raider] -->|Royal Jelly Lab 50/80| bee_hornet[Hornet]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 70/130| bee_banner_drone[Banner Drone]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 270/420| bee_bumblebee[Bumblebee]
  bee_worker[Worker Bee] -->|Wax Forge 40/50| bee_guard[Guard Bee]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 100/150| bee_honey_bomber[Honey Bomber]
  bee_worker[Worker Bee] -->|Upgrade Spire 40/60| bee_honey_dripper[Honey Dripper]
  bee_worker[Worker Bee] -->|Upgrade Spire 50/60| bee_pollen_drifter[Pollen Drifter]
  bee_worker[Worker Bee] -->|Honeycomb House 40/60| bee_royal_nurse[Royal Jelly Nurse]
  bee_worker[Worker Bee] -->|Stinger Barracks 30/40| bee_sting_bomber[Sting Bomber]
  bee_worker[Worker Bee] -->|Wax Forge 45/65| bee_stinger_archer[Stinger Archer]
  bee_worker[Worker Bee] -->|Stinger Barracks 50/60| bee_wasp_raider[Wasp Raider]
  any((every building)) -->|Upgrade Spire 300/300| bee_super_sky_hornet{{Sky Hornet}}
```

Super bug progress counts **4 buildings**: Royal Jelly Lab, Stinger Barracks, Upgrade Spire, Wax Forge.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Royal Jelly Lab `bee_royal_jelly_lab` | Royal Growth `trait_royal_growth` (max 2) | Metal | 40/40, 12 |
| Stinger Barracks `bee_stinger_barracks` | Barbed Stinger `trait_barbed_stinger` | Fire | 40/40, 12 |
| Upgrade Spire `bee_upgrade_spire` | Hive Resonance `trait_hive_resonance` | Water | 40/40, 12 |
| Wax Forge `bee_wax_forge` | Wax Armor `trait_wax_armor` (max 2) | Earth | 40/40, 12 |

Super form **Elemental Apex** `super_bees`: ascend at Upgrade Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Sky Hornet `bee_super_sky_hornet`.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Hive of the Meadow / Bumblebees (`bees`, `bumblebee_hive`)

```
row 0: Worker Bee [bee_worker]
row 1: Banner Drone [bee_banner_drone]   Bumblebee [bee_bumblebee]   Guard Bee [bee_guard]   Honey Bomber [bee_honey_bomber]   Honey Dripper [bee_honey_dripper]   Pollen Drifter [bee_pollen_drifter]   Royal Jelly Nurse [bee_royal_nurse]   Sting Bomber [bee_sting_bomber]   Stinger Archer [bee_stinger_archer]   Wasp Raider [bee_wasp_raider]
row 2: Hornet [bee_hornet]

Wasp Raider --[Royal Jelly Lab 50/80, 24 s]--> Hornet
Worker Bee --[Royal Jelly Lab 70/130, 24 s]--> Banner Drone
Worker Bee --[Royal Jelly Lab 270/420, 70 s]--> Bumblebee
Worker Bee --[Wax Forge 40/50, 20 s]--> Guard Bee
Worker Bee --[Royal Jelly Lab 100/150, 30 s]--> Honey Bomber
Worker Bee --[Upgrade Spire 40/60, 20 s]--> Honey Dripper
Worker Bee --[Upgrade Spire 50/60, 24 s]--> Pollen Drifter
Worker Bee --[Honeycomb House 40/60, 18 s]--> Royal Jelly Nurse
Worker Bee --[Stinger Barracks 30/40, 12 s]--> Sting Bomber   (needs Upgrade Spire)
Worker Bee --[Wax Forge 45/65, 21 s]--> Stinger Archer
Worker Bee --[Stinger Barracks 50/60, 18 s]--> Wasp Raider
```

```mermaid
graph TD
  bee_wasp_raider[Wasp Raider] -->|Royal Jelly Lab 50/80| bee_hornet[Hornet]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 70/130| bee_banner_drone[Banner Drone]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 270/420| bee_bumblebee[Bumblebee]
  bee_worker[Worker Bee] -->|Wax Forge 40/50| bee_guard[Guard Bee]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 100/150| bee_honey_bomber[Honey Bomber]
  bee_worker[Worker Bee] -->|Upgrade Spire 40/60| bee_honey_dripper[Honey Dripper]
  bee_worker[Worker Bee] -->|Upgrade Spire 50/60| bee_pollen_drifter[Pollen Drifter]
  bee_worker[Worker Bee] -->|Honeycomb House 40/60| bee_royal_nurse[Royal Jelly Nurse]
  bee_worker[Worker Bee] -->|Stinger Barracks 30/40| bee_sting_bomber[Sting Bomber]
  bee_worker[Worker Bee] -->|Wax Forge 45/65| bee_stinger_archer[Stinger Archer]
  bee_worker[Worker Bee] -->|Stinger Barracks 50/60| bee_wasp_raider[Wasp Raider]
  any((every building)) -->|Upgrade Spire 300/300| bee_super_sky_hornet{{Sky Hornet}}
```

Super bug progress counts **4 buildings**: Royal Jelly Lab, Stinger Barracks, Upgrade Spire, Wax Forge.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Royal Jelly Lab `bee_royal_jelly_lab` | Royal Growth `trait_royal_growth` (max 2) | Metal | 40/40, 12 |
| Stinger Barracks `bee_stinger_barracks` | Barbed Stinger `trait_barbed_stinger` | Fire | 40/40, 12 |
| Upgrade Spire `bee_upgrade_spire` | Hive Resonance `trait_hive_resonance` | Water | 40/40, 12 |
| Wax Forge `bee_wax_forge` | Wax Armor `trait_wax_armor` (max 2) | Earth | 40/40, 12 |

Super form **Elemental Apex** `super_bees`: ascend at Upgrade Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Sky Hornet `bee_super_sky_hornet`.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Hive of the Meadow / Honeybees (`bees`, `honeybee_hive`)

```
row 0: Worker Bee [bee_worker]
row 1: Banner Drone [bee_banner_drone]   Bumblebee [bee_bumblebee]   Guard Bee [bee_guard]   Honey Bomber [bee_honey_bomber]   Honey Dripper [bee_honey_dripper]   Pollen Drifter [bee_pollen_drifter]   Royal Jelly Nurse [bee_royal_nurse]   Sting Bomber [bee_sting_bomber]   Stinger Archer [bee_stinger_archer]   Wasp Raider [bee_wasp_raider]
row 2: Hornet [bee_hornet]

Wasp Raider --[Royal Jelly Lab 50/80, 24 s]--> Hornet
Worker Bee --[Royal Jelly Lab 70/130, 24 s]--> Banner Drone
Worker Bee --[Royal Jelly Lab 270/420, 70 s]--> Bumblebee
Worker Bee --[Wax Forge 40/50, 20 s]--> Guard Bee
Worker Bee --[Royal Jelly Lab 100/150, 30 s]--> Honey Bomber
Worker Bee --[Upgrade Spire 40/60, 20 s]--> Honey Dripper
Worker Bee --[Upgrade Spire 50/60, 24 s]--> Pollen Drifter
Worker Bee --[Honeycomb House 40/60, 18 s]--> Royal Jelly Nurse
Worker Bee --[Stinger Barracks 30/40, 12 s]--> Sting Bomber   (needs Upgrade Spire)
Worker Bee --[Wax Forge 45/65, 21 s]--> Stinger Archer
Worker Bee --[Stinger Barracks 50/60, 18 s]--> Wasp Raider
```

```mermaid
graph TD
  bee_wasp_raider[Wasp Raider] -->|Royal Jelly Lab 50/80| bee_hornet[Hornet]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 70/130| bee_banner_drone[Banner Drone]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 270/420| bee_bumblebee[Bumblebee]
  bee_worker[Worker Bee] -->|Wax Forge 40/50| bee_guard[Guard Bee]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 100/150| bee_honey_bomber[Honey Bomber]
  bee_worker[Worker Bee] -->|Upgrade Spire 40/60| bee_honey_dripper[Honey Dripper]
  bee_worker[Worker Bee] -->|Upgrade Spire 50/60| bee_pollen_drifter[Pollen Drifter]
  bee_worker[Worker Bee] -->|Honeycomb House 40/60| bee_royal_nurse[Royal Jelly Nurse]
  bee_worker[Worker Bee] -->|Stinger Barracks 30/40| bee_sting_bomber[Sting Bomber]
  bee_worker[Worker Bee] -->|Wax Forge 45/65| bee_stinger_archer[Stinger Archer]
  bee_worker[Worker Bee] -->|Stinger Barracks 50/60| bee_wasp_raider[Wasp Raider]
  any((every building)) -->|Upgrade Spire 300/300| bee_super_sky_hornet{{Sky Hornet}}
```

Super bug progress counts **4 buildings**: Royal Jelly Lab, Stinger Barracks, Upgrade Spire, Wax Forge.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Royal Jelly Lab `bee_royal_jelly_lab` | Royal Growth `trait_royal_growth` (max 2) | Metal | 40/40, 12 |
| Stinger Barracks `bee_stinger_barracks` | Barbed Stinger `trait_barbed_stinger` | Fire | 40/40, 12 |
| Upgrade Spire `bee_upgrade_spire` | Hive Resonance `trait_hive_resonance` | Water | 40/40, 12 |
| Wax Forge `bee_wax_forge` | Wax Armor `trait_wax_armor` (max 2) | Earth | 40/40, 12 |

Super form **Elemental Apex** `super_bees`: ascend at Upgrade Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Sky Hornet `bee_super_sky_hornet`.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Hive of the Meadow / Hornets (`bees`, `hornet_hive`)

```
row 0: Worker Bee [bee_worker]
row 1: Banner Drone [bee_banner_drone]   Bumblebee [bee_bumblebee]   Guard Bee [bee_guard]   Honey Bomber [bee_honey_bomber]   Honey Dripper [bee_honey_dripper]   Pollen Drifter [bee_pollen_drifter]   Royal Jelly Nurse [bee_royal_nurse]   Sting Bomber [bee_sting_bomber]   Stinger Archer [bee_stinger_archer]   Wasp Raider [bee_wasp_raider]
row 2: Hornet [bee_hornet]

Wasp Raider --[Royal Jelly Lab 50/80, 24 s]--> Hornet
Worker Bee --[Royal Jelly Lab 70/130, 24 s]--> Banner Drone
Worker Bee --[Royal Jelly Lab 270/420, 70 s]--> Bumblebee
Worker Bee --[Wax Forge 40/50, 20 s]--> Guard Bee
Worker Bee --[Royal Jelly Lab 100/150, 30 s]--> Honey Bomber
Worker Bee --[Upgrade Spire 40/60, 20 s]--> Honey Dripper
Worker Bee --[Upgrade Spire 50/60, 24 s]--> Pollen Drifter
Worker Bee --[Honeycomb House 40/60, 18 s]--> Royal Jelly Nurse
Worker Bee --[Stinger Barracks 30/40, 12 s]--> Sting Bomber   (needs Upgrade Spire)
Worker Bee --[Wax Forge 45/65, 21 s]--> Stinger Archer
Worker Bee --[Stinger Barracks 50/60, 18 s]--> Wasp Raider
```

```mermaid
graph TD
  bee_wasp_raider[Wasp Raider] -->|Royal Jelly Lab 50/80| bee_hornet[Hornet]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 70/130| bee_banner_drone[Banner Drone]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 270/420| bee_bumblebee[Bumblebee]
  bee_worker[Worker Bee] -->|Wax Forge 40/50| bee_guard[Guard Bee]
  bee_worker[Worker Bee] -->|Royal Jelly Lab 100/150| bee_honey_bomber[Honey Bomber]
  bee_worker[Worker Bee] -->|Upgrade Spire 40/60| bee_honey_dripper[Honey Dripper]
  bee_worker[Worker Bee] -->|Upgrade Spire 50/60| bee_pollen_drifter[Pollen Drifter]
  bee_worker[Worker Bee] -->|Honeycomb House 40/60| bee_royal_nurse[Royal Jelly Nurse]
  bee_worker[Worker Bee] -->|Stinger Barracks 30/40| bee_sting_bomber[Sting Bomber]
  bee_worker[Worker Bee] -->|Wax Forge 45/65| bee_stinger_archer[Stinger Archer]
  bee_worker[Worker Bee] -->|Stinger Barracks 50/60| bee_wasp_raider[Wasp Raider]
  any((every building)) -->|Upgrade Spire 300/300| bee_super_sky_hornet{{Sky Hornet}}
```

Super bug progress counts **4 buildings**: Royal Jelly Lab, Stinger Barracks, Upgrade Spire, Wax Forge.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Royal Jelly Lab `bee_royal_jelly_lab` | Royal Growth `trait_royal_growth` (max 2) | Metal | 40/40, 12 |
| Stinger Barracks `bee_stinger_barracks` | Barbed Stinger `trait_barbed_stinger` | Fire | 40/40, 12 |
| Upgrade Spire `bee_upgrade_spire` | Hive Resonance `trait_hive_resonance` | Water | 40/40, 12 |
| Wax Forge `bee_wax_forge` | Wax Armor `trait_wax_armor` (max 2) | Earth | 40/40, 12 |

Super form **Elemental Apex** `super_bees`: ascend at Upgrade Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Sky Hornet `bee_super_sky_hornet`.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Centipede Swarm (`centipedes`)

```
row 0: Symbiote Grub [centipede_grub]
row 1: Armored Millipede [centipede_armored_millipede]   Bloat Millipede [centipede_bloat_millipede]   Brood Carrier [centipede_brood_carrier]   Kite Centipede [centipede_glider]   Lacewing [centipede_lacewing]   Leviathan [centipede_leviathan]   Giant Redhead [centipede_redhead]   House Centipede [centipede_scutigera]   Symbiote Medic [centipede_symbiote_medic]   Velvet Worm [centipede_velvet_worm]   Venom Spitter [centipede_venom_spitter]
row 2: Stone Centipede [centipede_lithobius]   Rot Mortar [centipede_spore_mortar]

Symbiote Grub --[Millipede Den 135/210, 30 s]--> Armored Millipede   (needs Lantern Shaft)
Symbiote Grub --[Millipede Den 25/45, 12 s]--> Bloat Millipede
Symbiote Grub --[Molt Tower 65/110, 24 s]--> Brood Carrier   (needs Leviathan Deep; research centipede_mutation_tower_tier_3)
Symbiote Grub --[Molting Pit 20/45, 18 s]--> Kite Centipede
Symbiote Grub --[Symbiont Bath 20/45, 22 s]--> Lacewing   (needs Symbiont Bath)
Symbiote Grub --[Leviathan Deep 275/450, 72 s]--> Leviathan   (needs Leviathan Deep)
Symbiote Grub --[Molting Pit 45/50, 20 s]--> Giant Redhead
Symbiote Grub --[Molting Pit 55/60, 18 s]--> House Centipede   (needs Lantern Shaft)
Symbiote Grub --[Symbiont Garden 30/45, 18 s]--> Symbiote Medic
Symbiote Grub --[Slime Grotto 40/65, 20 s]--> Velvet Worm   (needs Lantern Shaft)
Symbiote Grub --[Venom Cistern 35/60, 21 s]--> Venom Spitter
Giant Redhead --[Molt Tower 45/70, 22 s]--> Stone Centipede   (needs Lantern Shaft; research centipede_mutation_tower_tier_2)
Venom Spitter --[Mortar Warren 70/110, 28 s]--> Rot Mortar   (needs Lantern Shaft)
```

```mermaid
graph TD
  centipede_grub[Symbiote Grub] -->|Millipede Den 135/210| centipede_armored_millipede[Armored Millipede]
  centipede_grub[Symbiote Grub] -->|Millipede Den 25/45| centipede_bloat_millipede[Bloat Millipede]
  centipede_grub[Symbiote Grub] -->|Molt Tower 65/110| centipede_brood_carrier[Brood Carrier]
  centipede_grub[Symbiote Grub] -->|Molting Pit 20/45| centipede_glider[Kite Centipede]
  centipede_grub[Symbiote Grub] -->|Symbiont Bath 20/45| centipede_lacewing[Lacewing]
  centipede_grub[Symbiote Grub] -->|Leviathan Deep 275/450| centipede_leviathan[Leviathan]
  centipede_grub[Symbiote Grub] -->|Molting Pit 45/50| centipede_redhead[Giant Redhead]
  centipede_grub[Symbiote Grub] -->|Molting Pit 55/60| centipede_scutigera[House Centipede]
  centipede_grub[Symbiote Grub] -->|Symbiont Garden 30/45| centipede_symbiote_medic[Symbiote Medic]
  centipede_grub[Symbiote Grub] -->|Slime Grotto 40/65| centipede_velvet_worm[Velvet Worm]
  centipede_grub[Symbiote Grub] -->|Venom Cistern 35/60| centipede_venom_spitter[Venom Spitter]
  centipede_redhead[Giant Redhead] -->|Molt Tower 45/70| centipede_lithobius[Stone Centipede]
  centipede_venom_spitter[Venom Spitter] -->|Mortar Warren 70/110| centipede_spore_mortar[Rot Mortar]
  any((every building)) -->|Lantern Shaft 300/300| centipede_super_leviathan{{Abyssal Leviathan}}
```

Super bug progress counts **8 buildings**: Leviathan Deep, Millipede Den, Molting Pit, Mortar Warren, Molt Tower, Slime Grotto, Lantern Shaft, Venom Cistern.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Leviathan Deep `centipede_deep_nest` | Leviathan Blood `trait_leviathan_blood` (max 2) | Earth | 40/40, 12 |
| Millipede Den `centipede_millipede_den` | Millipede Plates `trait_millipede_plates` (max 2) | Earth | 40/40, 12 |
| Molting Pit `centipede_molting_pit` | Shed Rings `trait_shed_rings` (max 2) | Metal | 40/40, 12 |
| Mortar Warren `centipede_mortar_warren` | Rot Oil `trait_rot_oil` (max 2) | Fire | 40/40, 12 |
| Molt Tower `centipede_mutation_tower` | Old Molts `trait_old_molts` (max 2) | Metal | 40/40, 12 |
| Slime Grotto `centipede_slime_grotto` | Slime Skin `trait_slime_skin` | Water | 40/40, 12 |
| Lantern Shaft `centipede_upgrade_spire` | Spiral Tuning `trait_spiral_tuning` | Water | 40/40, 12 |
| Venom Cistern `centipede_venom_cistern` | Cistern Venom `trait_cistern_venom` | Fire | 40/40, 12 |

Super form **Elemental Apex** `super_centipedes`: ascend at Lantern Shaft for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Abyssal Leviathan `centipede_super_leviathan`.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Parasite Brood (`parasites`)

```
row 0: Lice Worker [parasite_louse]
row 1: Bile Leech [parasite_bile_leech]   Biting Louse [parasite_biting_louse]   Dart Flea [parasite_dart_flea]   Giant Mosquito [parasite_giant_mosquito]   Seed Tick [parasite_seed_tick]   Transfuser [parasite_transfuser]
row 2: Bed Bug Stalker [parasite_bed_bug]   Plague Doctor Flea [parasite_plague_doctor]   Bloated Tick [parasite_bloated_tick]   Burst Tick [parasite_burst_tick]   Tick Nymph [parasite_tick_nymph]
row 3: Armoured Tick [parasite_armoured_tick]
row 4: Behemoth Engorged Tick [parasite_behemoth_tick]

Biting Louse --[Molting Cyst 60/90, 24 s]--> Bed Bug Stalker   (research parasite_mutation_tower_tier_2)
Dart Flea --[Transfusion Sac 30/50, 22 s]--> Plague Doctor Flea
Armoured Tick --[Engorgement Sac 150/300, 50 s]--> Behemoth Engorged Tick   (research parasite_mutation_tower_tier_3; needs: 2 armoured tick + 1 lice worker)
Lice Worker --[Leech Bog 40/65, 20 s]--> Bile Leech   (needs Gland Spire)
Lice Worker --[Louse Warren 20/25, 10 s]--> Biting Louse
Lice Worker --[Flea Pit 35/60, 20 s]--> Dart Flea
Lice Worker --[Mosquito Mire 50/80, 24 s]--> Giant Mosquito
Lice Worker --[Tick Nursery 40/50, 18 s]--> Seed Tick
Lice Worker --[Egg Clutch 30/45, 18 s]--> Transfuser
Seed Tick --[Bile Cyst 70/110, 28 s]--> Bloated Tick   (needs Gland Spire)
Seed Tick --[Tick Nursery 25/45, 12 s]--> Burst Tick   (needs Gland Spire)
Seed Tick --[Molting Cyst 70/110, 12 s]--> Tick Nymph   (research parasite_mutation_tower_tier_2)
Tick Nymph --[Molting Cyst 0/0, 24 s]--> Armoured Tick
```

```mermaid
graph TD
  parasite_biting_louse[Biting Louse] -->|Molting Cyst 60/90| parasite_bed_bug[Bed Bug Stalker]
  parasite_dart_flea[Dart Flea] -->|Transfusion Sac 30/50| parasite_plague_doctor[Plague Doctor Flea]
  parasite_armoured_tick[Armoured Tick] -->|Engorgement Sac 150/300| parasite_behemoth_tick[Behemoth Engorged Tick]
  parasite_louse[Lice Worker] -->|Leech Bog 40/65| parasite_bile_leech[Bile Leech]
  parasite_louse[Lice Worker] -->|Louse Warren 20/25| parasite_biting_louse[Biting Louse]
  parasite_louse[Lice Worker] -->|Flea Pit 35/60| parasite_dart_flea[Dart Flea]
  parasite_louse[Lice Worker] -->|Mosquito Mire 50/80| parasite_giant_mosquito[Giant Mosquito]
  parasite_louse[Lice Worker] -->|Tick Nursery 40/50| parasite_seed_tick[Seed Tick]
  parasite_louse[Lice Worker] -->|Egg Clutch 30/45| parasite_transfuser[Transfuser]
  parasite_seed_tick[Seed Tick] -->|Bile Cyst 70/110| parasite_bloated_tick[Bloated Tick]
  parasite_seed_tick[Seed Tick] -->|Tick Nursery 25/45| parasite_burst_tick[Burst Tick]
  parasite_seed_tick[Seed Tick] -->|Molting Cyst 70/110| parasite_tick_nymph[Tick Nymph]
  parasite_tick_nymph[Tick Nymph] -->|Molting Cyst 0/0| parasite_armoured_tick[Armoured Tick]
  any((every building)) -->|Gland Spire 300/300| parasite_super_blood_queen{{Blood Queen}}
```

Super bug progress counts **8 buildings**: Bile Cyst, Engorgement Sac, Flea Pit, Gland Spire, Leech Bog, Louse Warren, Molting Cyst, Tick Nursery.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Bile Cyst `parasite_bile_cyst` | Bile Gut `trait_bile_gut` (max 2) | Fire | 40/40, 12 |
| Engorgement Sac `parasite_engorgement_sac` | Engorged `trait_engorged` (max 2) | Earth | 40/40, 12 |
| Flea Pit `parasite_flea_pit` | Spring Pads `trait_spring_pads` (max 2) | Fire | 40/40, 12 |
| Gland Spire `parasite_gland_spire` | Gland Tuning `trait_gland_tuning` | Water | 40/40, 12 |
| Leech Bog `parasite_leech_bog` | Leech Slime `trait_leech_slime` | Water | 40/40, 12 |
| Louse Warren `parasite_louse_warren` | Louse Claws `trait_louse_claws` | Metal | 40/40, 12 |
| Molting Cyst `parasite_molting_cyst` | Shed Scutum `trait_shed_scutum` (max 2) | Metal | 40/40, 12 |
| Tick Nursery `parasite_tick_nursery` | Nursery Barbs `trait_nursery_barbs` | Earth | 40/40, 12 |

Super form **Elemental Apex** `super_parasites`: ascend at Gland Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Blood Queen `parasite_super_blood_queen`.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Spiders (`spiders`)

```
row 0: Spiderling [spider_spiderling]
row 1: Balloon Bomber [spider_balloon_bomber]   Ballooning Spider [spider_balloon_carrier]   Cocoon Tender [spider_cocoon_tender]   Giant Tarantula [spider_giant_tarantula]   Needle Spinner [spider_needle_spinner]   Orb Weaver [spider_orb_weaver]   Silk Healer [spider_silk_healer]   Silk Slinger [spider_silk_slinger]   Trapdoor Spider [spider_trapdoor]   Silk Weaver [spider_weaver]   Widow [spider_widow]   Wolf Spider [spider_wolf]
row 2: Needle Storm [spider_needle_storm]   Snare Weaver [spider_snare_weaver]   Spitting Spider [spider_spitting_sniper]

Needle Spinner --[Silk Crucible 40/60, 22 s]--> Needle Storm   (needs Brood Throne; research spider_mutation_tower_tier_3)
Spiderling --[Venom Den 15/35, 14 s]--> Balloon Bomber
Spiderling --[Silk Loom 20/40, 16 s]--> Ballooning Spider
Spiderling --[Silk Crucible 50/70, 26 s]--> Cocoon Tender   (research spider_mutation_tower_tier_2)
Spiderling --[Brood Throne 240/400, 75 s]--> Giant Tarantula
Spiderling --[Silk Loom 50/60, 20 s]--> Needle Spinner   (needs Silk Obelisk)
Spiderling --[Matriarch Shrine 50/80, 26 s]--> Orb Weaver   (needs Brood Throne)
Spiderling --[Egg Sac Cluster 40/50, 20 s]--> Silk Healer
Spiderling --[Siege Loom 130/190, 32 s]--> Silk Slinger
Spiderling --[Ambush Burrow 50/70, 24 s]--> Trapdoor Spider
Spiderling --[Silk Loom 40/50, 22 s]--> Silk Weaver
Spiderling --[Venom Den 80/140, 32 s]--> Widow
Spiderling --[Ambush Burrow 70/100, 22 s]--> Wolf Spider   (needs Silk Obelisk)
Silk Weaver --[Silk Crucible 20/50, 20 s]--> Snare Weaver   (needs Silk Obelisk; research spider_mutation_tower_tier_2)
Widow --[Silk Crucible 20/40, 26 s]--> Spitting Spider   (needs Brood Throne; research spider_mutation_tower_tier_3)
```

```mermaid
graph TD
  spider_needle_spinner[Needle Spinner] -->|Silk Crucible 40/60| spider_needle_storm[Needle Storm]
  spider_spiderling[Spiderling] -->|Venom Den 15/35| spider_balloon_bomber[Balloon Bomber]
  spider_spiderling[Spiderling] -->|Silk Loom 20/40| spider_balloon_carrier[Ballooning Spider]
  spider_spiderling[Spiderling] -->|Silk Crucible 50/70| spider_cocoon_tender[Cocoon Tender]
  spider_spiderling[Spiderling] -->|Brood Throne 240/400| spider_giant_tarantula[Giant Tarantula]
  spider_spiderling[Spiderling] -->|Silk Loom 50/60| spider_needle_spinner[Needle Spinner]
  spider_spiderling[Spiderling] -->|Matriarch Shrine 50/80| spider_orb_weaver[Orb Weaver]
  spider_spiderling[Spiderling] -->|Egg Sac Cluster 40/50| spider_silk_healer[Silk Healer]
  spider_spiderling[Spiderling] -->|Siege Loom 130/190| spider_silk_slinger[Silk Slinger]
  spider_spiderling[Spiderling] -->|Ambush Burrow 50/70| spider_trapdoor[Trapdoor Spider]
  spider_spiderling[Spiderling] -->|Silk Loom 40/50| spider_weaver[Silk Weaver]
  spider_spiderling[Spiderling] -->|Venom Den 80/140| spider_widow[Widow]
  spider_spiderling[Spiderling] -->|Ambush Burrow 70/100| spider_wolf[Wolf Spider]
  spider_weaver[Silk Weaver] -->|Silk Crucible 20/50| spider_snare_weaver[Snare Weaver]
  spider_widow[Widow] -->|Silk Crucible 20/40| spider_spitting_sniper[Spitting Spider]
  any((every building)) -->|Silk Obelisk 300/300| spider_super_tarantula{{Super Tarantula}}
```

Super bug progress counts **7 buildings**: Ambush Burrow, Brood Throne, Silk Crucible, Siege Loom, Silk Loom, Silk Obelisk, Venom Den.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Ambush Burrow `spider_ambush_burrow` | Ambush Instinct `trait_ambush_instinct` | Earth | 40/40, 12 |
| Brood Throne `spider_brood_throne` | Brood Mass `trait_brood_mass` (max 2) | Earth or Fire (fork) | 60/60, 16 |
| Silk Crucible `spider_mutation_tower` | Cocoon Hardening `trait_cocoon_hardening` (max 2) | - | 40/40, 12 |
| Siege Loom `spider_siege_loom` | Taut Silk `trait_taut_silk` (max 2) | - | 40/60, 14 |
| Silk Loom `spider_silk_loom` | Web Spinner `trait_web_spinner` | Metal | 40/40, 12 |
| Silk Obelisk `spider_upgrade_spire` | Spire Resonance `trait_spider_resonance` | Metal or Water (fork) | 50/70, 14 |
| Venom Den `spider_venom_den` | Venom Sacs `trait_venom_sacs` | Fire or Water (fork) | 40/40, 12 |

Set bonuses: **Elite** at 3 buildings (Visited 3 different mutation buildings: +30 HP and +2 damage.); **Apex** at 4 buildings (Visited 4 different mutation buildings: a further +60 HP, +1 armor and +10% attack speed.).

Super form **Elemental Apex** `super_spiders`: ascend at Silk Obelisk for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Super Tarantula `spider_super_tarantula`; variants: Tide Widow `spider_super_tide_widow` when Water dominates.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Termites (`termites`)

```
row 0: Termite Worker [termite_worker]
row 1: Acid Sprayer [termite_acid_sprayer]   Alate [termite_alate]   Bloodworm [termite_bloodworm]   Burrow Worm [termite_earthworm]   Mud Mason [termite_mud_mason]   Nasute [termite_nasute]   Saliva Nurse [termite_nurse]   Soldier Termite [termite_soldier]   Spine Caterpillar [termite_spine_caterpillar]
row 2: Flesh Maggot [termite_maggot]   Wasp Pupa [termite_pupa_wasp]   Bombardier Termite [termite_bombardier]   Queen's Guard [termite_queens_guard]   Moth Chrysalis [termite_chrysalis]
row 3: Beetle Pupa [termite_pupa_beetle]   Parasitoid Wasp [termite_parasitoid_wasp]   Dust Moth [termite_dust_moth]
row 4: Mound Beetle [termite_mound_beetle]

Bloodworm --[Nursery 30/60, 24 s]--> Flesh Maggot   (needs: 1 bloodworm + 1 termite worker)
Bloodworm --[Cocoon Chamber 75/100, 12 s]--> Wasp Pupa
Termite Worker --[Acid Cannon Mound 60/120, 32 s]--> Acid Sprayer   (needs: 1 termite worker + 1 nasute)
Soldier Termite --[Royal Cell 150/300, 50 s]--> Queen's Guard   (needs: 2 soldier termite + 1 termite worker)
Flesh Maggot --[Cocoon Chamber 90/140, 14 s]--> Beetle Pupa   (research termite_mutation_tower_tier_3)
Nasute --[Metamorph Kiln 30/60, 22 s]--> Bombardier Termite   (research termite_mutation_tower_tier_2)
Spine Caterpillar --[Cocoon Chamber 80/90, 12 s]--> Moth Chrysalis
Termite Worker --[Nuptial Spire 40/80, 26 s]--> Alate   (needs Saliva Spire)
Termite Worker --[Nursery 40/40, 18 s]--> Bloodworm
Termite Worker --[Metamorph Kiln 50/70, 26 s]--> Burrow Worm
Termite Worker --[Soldier Gallery 40/90, 26 s]--> Mud Mason
Termite Worker --[Acid Vault 50/90, 28 s]--> Nasute
Termite Worker --[Clay Chamber 40/60, 22 s]--> Saliva Nurse
Termite Worker --[Soldier Gallery 50/75, 26 s]--> Soldier Termite
Termite Worker --[Nursery 60/70, 24 s]--> Spine Caterpillar
Wasp Pupa --[Cocoon Chamber 0/0, 25 s]--> Parasitoid Wasp
Beetle Pupa --[Cocoon Chamber 0/0, 28 s]--> Mound Beetle
Moth Chrysalis --[Cocoon Chamber 0/0, 22 s]--> Dust Moth
```

```mermaid
graph TD
  termite_bloodworm[Bloodworm] -->|Nursery 30/60| termite_maggot[Flesh Maggot]
  termite_bloodworm[Bloodworm] -->|Cocoon Chamber 75/100| termite_pupa_wasp[Wasp Pupa]
  termite_worker[Termite Worker] -->|Acid Cannon Mound 60/120| termite_acid_sprayer[Acid Sprayer]
  termite_soldier[Soldier Termite] -->|Royal Cell 150/300| termite_queens_guard[Queen's Guard]
  termite_maggot[Flesh Maggot] -->|Cocoon Chamber 90/140| termite_pupa_beetle[Beetle Pupa]
  termite_nasute[Nasute] -->|Metamorph Kiln 30/60| termite_bombardier[Bombardier Termite]
  termite_spine_caterpillar[Spine Caterpillar] -->|Cocoon Chamber 80/90| termite_chrysalis[Moth Chrysalis]
  termite_worker[Termite Worker] -->|Nuptial Spire 40/80| termite_alate[Alate]
  termite_worker[Termite Worker] -->|Nursery 40/40| termite_bloodworm[Bloodworm]
  termite_worker[Termite Worker] -->|Metamorph Kiln 50/70| termite_earthworm[Burrow Worm]
  termite_worker[Termite Worker] -->|Soldier Gallery 40/90| termite_mud_mason[Mud Mason]
  termite_worker[Termite Worker] -->|Acid Vault 50/90| termite_nasute[Nasute]
  termite_worker[Termite Worker] -->|Clay Chamber 40/60| termite_nurse[Saliva Nurse]
  termite_worker[Termite Worker] -->|Soldier Gallery 50/75| termite_soldier[Soldier Termite]
  termite_worker[Termite Worker] -->|Nursery 60/70| termite_spine_caterpillar[Spine Caterpillar]
  termite_pupa_wasp[Wasp Pupa] -->|Cocoon Chamber 0/0| termite_parasitoid_wasp[Parasitoid Wasp]
  termite_pupa_beetle[Beetle Pupa] -->|Cocoon Chamber 0/0| termite_mound_beetle[Mound Beetle]
  termite_chrysalis[Moth Chrysalis] -->|Cocoon Chamber 0/0| termite_dust_moth[Dust Moth]
  any((every building)) -->|Saliva Spire 300/300| termite_super_king{{Termite King}}
```

Super bug progress counts **8 buildings**: Acid Cannon Mound, Acid Vault, Cocoon Chamber, Metamorph Kiln, Nursery, Royal Cell, Soldier Gallery, Saliva Spire.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Acid Cannon Mound `termite_acid_cannon_mound` | Cistern Bracing `trait_cistern_bracing` (max 2) | Fire | 40/60, 14 |
| Acid Vault `termite_acid_vault` | Acid Crop `trait_acid_crop` | Fire | 40/40, 12 |
| Cocoon Chamber `termite_cocoon_chamber` | Silk Molt `trait_silk_molt` (max 2) | Metal | 40/40, 12 |
| Metamorph Kiln `termite_mutation_tower` | Fungus Veins `trait_fungus_veins` (max 2) | Metal | 40/40, 12 |
| Nursery `termite_nursery` | Blood Feeding `trait_blood_feeding` | Water | 40/40, 12 |
| Royal Cell `termite_royal_cell` | Royal Bulk `trait_royal_bulk` (max 2) | Earth | 60/60, 16 |
| Soldier Gallery `termite_soldier_gallery` | Mud Plating `trait_mud_plating` (max 2) | Earth | 40/40, 12 |
| Saliva Spire `termite_upgrade_spire` | Clay Resonance `trait_clay_resonance` | Water | 50/70, 14 |

Super form **Elemental Apex** `super_termites`: ascend at Saliva Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Termite King `termite_super_king`.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

### Paper Wasps (`wasps`)

```
row 0: Paper Drudge [wasp_worker]
row 1: Comb Nurse [wasp_comb_nurse]   Parasitoid Grub [wasp_larva]   Mud Dauber [wasp_mud_dauber]   Nectar Tender [wasp_nectar_tender]   Paper Guard [wasp_paper_guard]   Potter Wasp [wasp_potter]   Sting Lancer [wasp_sting_lancer]   Yellowjacket [wasp_yellowjacket]
row 2: Hornet Pupa [wasp_pupa_hornet]   Hunter Pupa [wasp_pupa_spider_hunter]   Sting Martyr [wasp_martyr]
row 3: Hornet [wasp_hornet]   Tarantula Hawk [wasp_spider_hunter]
row 4: Giant Hornet [wasp_giant_hornet]

Hornet --[Hornet Throne 150/300, 50 s]--> Giant Hornet   (needs: 2 hornet)
Parasitoid Grub --[Hornet Loft 75/100, 12 s]--> Hornet Pupa   (needs Paper Spire)
Parasitoid Grub --[Metamorph Comb 70/110, 12 s]--> Hunter Pupa   (research wasp_mutation_tower_tier_3)
Paper Drudge --[Paper Cell 30/45, 18 s]--> Comb Nurse
Paper Drudge --[Royal Comb 40/40, 16 s]--> Parasitoid Grub
Paper Drudge --[Mud Kiln 70/110, 28 s]--> Mud Dauber   (needs Paper Spire)
Paper Drudge --[Nectar Hall 25/50, 22 s]--> Nectar Tender
Paper Drudge --[Guard Comb 45/55, 20 s]--> Paper Guard
Paper Drudge --[Mud Kiln 40/65, 20 s]--> Potter Wasp   (needs Paper Spire)
Paper Drudge --[Sting Gallery 35/60, 20 s]--> Sting Lancer
Paper Drudge --[Raider Comb 40/55, 18 s]--> Yellowjacket
Yellowjacket --[Metamorph Comb 30/60, 22 s]--> Sting Martyr   (research wasp_mutation_tower_tier_2)
Hornet Pupa --[Hornet Loft 0/0, 25 s]--> Hornet
Hunter Pupa --[Metamorph Comb 0/0, 25 s]--> Tarantula Hawk
```

```mermaid
graph TD
  wasp_hornet[Hornet] -->|Hornet Throne 150/300| wasp_giant_hornet[Giant Hornet]
  wasp_larva[Parasitoid Grub] -->|Hornet Loft 75/100| wasp_pupa_hornet[Hornet Pupa]
  wasp_larva[Parasitoid Grub] -->|Metamorph Comb 70/110| wasp_pupa_spider_hunter[Hunter Pupa]
  wasp_worker[Paper Drudge] -->|Paper Cell 30/45| wasp_comb_nurse[Comb Nurse]
  wasp_worker[Paper Drudge] -->|Royal Comb 40/40| wasp_larva[Parasitoid Grub]
  wasp_worker[Paper Drudge] -->|Mud Kiln 70/110| wasp_mud_dauber[Mud Dauber]
  wasp_worker[Paper Drudge] -->|Nectar Hall 25/50| wasp_nectar_tender[Nectar Tender]
  wasp_worker[Paper Drudge] -->|Guard Comb 45/55| wasp_paper_guard[Paper Guard]
  wasp_worker[Paper Drudge] -->|Mud Kiln 40/65| wasp_potter[Potter Wasp]
  wasp_worker[Paper Drudge] -->|Sting Gallery 35/60| wasp_sting_lancer[Sting Lancer]
  wasp_worker[Paper Drudge] -->|Raider Comb 40/55| wasp_yellowjacket[Yellowjacket]
  wasp_yellowjacket[Yellowjacket] -->|Metamorph Comb 30/60| wasp_martyr[Sting Martyr]
  wasp_pupa_hornet[Hornet Pupa] -->|Hornet Loft 0/0| wasp_hornet[Hornet]
  wasp_pupa_spider_hunter[Hunter Pupa] -->|Metamorph Comb 0/0| wasp_spider_hunter[Tarantula Hawk]
  any((every building)) -->|Paper Spire 300/300| wasp_super_empress{{Paper Empress}}
```

Super bug progress counts **8 buildings**: Guard Comb, Hornet Loft, Hornet Throne, Mud Kiln, Metamorph Comb, Paper Spire, Raider Comb, Sting Gallery.

| building | traits (rank) | aspect | infusion food/minerals, s |
|---|---|---|---|
| Guard Comb `wasp_guard_comb` | Guard Paper `trait_guard_paper` (max 2) | Earth | 40/40, 12 |
| Hornet Loft `wasp_hornet_loft` | Loft Wings `trait_loft_wings` (max 2) | - | 40/40, 12 |
| Hornet Throne `wasp_hornet_throne` | Throne Bulk `trait_throne_bulk` (max 2) | Earth | 40/40, 12 |
| Mud Kiln `wasp_mud_kiln` | Kiln Fired `trait_kiln_fired` (max 2), Potter Clay `trait_potter_clay` (max 2) | Fire or Water (fork) | 80/80, 12 |
| Metamorph Comb `wasp_mutation_tower` | Swollen Sac `trait_swollen_sac` | Metal | 40/40, 12 |
| Paper Spire `wasp_paper_spire` | Spire Memory `trait_spire_memory` | Water | 40/40, 12 |
| Raider Comb `wasp_raider_comb` | Raider Stripes `trait_raider_stripes` | Metal | 40/40, 12 |
| Sting Gallery `wasp_sting_gallery` | Barbed Venom `trait_barbed_venom` | Fire | 40/40, 12 |

Super form **Elemental Apex** `super_wasps`: ascend at Paper Spire for 300/300 in 40 s, limit 1 per player, after every building above and holding Fire, Water, Earth, Metal. Default Paper Empress `wasp_super_empress`.

Reachable hybrids: Iron Colossus (Earth + Metal), Lava (Earth + Fire), Molten (Fire + Metal), Mud (Earth + Water), Rust (Metal + Water), Steam (Fire + Water).

## Element matrix (generated)

Percent of a basic attack's damage, attacker element (row) against target element (column):

| attacker \ target | Fire | Water | Earth | Metal |
|---|---|---|---|---|
| Fire | 100 | 70 | 100 | 155 |
| Water | 115 | 100 | 80 | 100 |
| Earth | 100 | 120 | 100 | 90 |
| Metal | 80 | 100 | 120 | 100 |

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

- Super form units (G: one model each; O: unit icon): `ant_super_beetle`, `ant_super_magma_beetle`, `bee_super_sky_hornet`, `centipede_super_leviathan`, `parasite_super_blood_queen`, `spider_super_tarantula`, `spider_super_tide_widow`, `termite_super_king`, `wasp_super_empress`.
- Element materials (G: a material per element on chitin/silk plates): `mat_earth_rock`, `mat_fire_embers`, `mat_metal_steel`, `mat_water_droplets`.
- Element and hybrid VFX (L): `vfx_earth_dust`, `vfx_fire_embers`, `vfx_metal_glint`, `vfx_water_droplets`, `vfx_iron_colossus`, `vfx_lava`, `vfx_molten`, `vfx_mud`, `vfx_rust`, `vfx_steam`; hook VFX: `vfx_steam_burst`, `vfx_melt`, `vfx_shatter`, `vfx_dam`.
- Icons (O): traits `trait_acid_crop`, `trait_ambush_instinct`, `trait_barbed_stinger`, `trait_barbed_venom`, `trait_bile_gut`, `trait_blood_feeding`, `trait_brood_mass`, `trait_brood_tempering`, `trait_caste_bulk`, `trait_chitin_plating`, `trait_cistern_bracing`, `trait_cistern_venom`, `trait_clay_resonance`, `trait_cocoon_hardening`, `trait_ember_glands`, `trait_engorged`, `trait_fungus_veins`, `trait_gland_tuning`, `trait_guard_paper`, `trait_hive_resonance`, `trait_horn_charge`, `trait_kiln_fired`, `trait_leech_slime`, `trait_leviathan_blood`, `trait_barbed_stinger`, `trait_louse_claws`, `trait_millipede_plates`, `trait_mud_plating`, `trait_nursery_barbs`, `trait_old_molts`, `trait_potter_clay`, `trait_raider_stripes`, `trait_rot_oil`, `trait_royal_bulk`, `trait_royal_growth`, `trait_shed_rings`, `trait_shed_scutum`, `trait_siege_bracing`, `trait_silk_molt`, `trait_slime_skin`, `trait_spider_resonance`, `trait_spiral_tuning`, `trait_spire_memory`, `trait_spire_resonance`, `trait_spring_pads`, `trait_swollen_sac`, `trait_taut_silk`, `trait_throne_bulk`, `trait_tunnel_digger`, `trait_venom_glands`, `trait_venom_sacs`, `trait_wax_armor`, `trait_web_spinner`; elements `element_earth`, `element_fire`, `element_metal`, `element_water`; hybrids `combo_iron_colossus`, `combo_lava`, `combo_molten`, `combo_mud`, `combo_rust`, `combo_steam`; set bonuses `set_apex`, `set_elite`; super forms `super_ants`, `super_bees`, `super_centipedes`, `super_parasites`, `super_spiders`, `super_termites`, `super_wasps`.
- New abilities (O: ability icon each): `ant_beetle_charge`, `ant_super_quake`, `bee_stinger_burst`, `centipede_leviathan_venom`, `centipede_segments`, `centipede_super_venom_tide`, `evo_dam`, `evo_earth_tremor`, `evo_fire_burn`, `evo_melt`, `evo_metal_mandibles`, `evo_venom_bite`, `evo_water_chill`, `evo_water_mist`, `parasite_behemoth_bloodspray`, `parasite_tick_challenge`, `spider_super_web_storm`, `spider_tarantula_stomp`, `spider_web_shot`, `termite_berserk`, `termite_blood_drain`, `termite_bloodlust`, `termite_corrosive_jet`, `termite_guard_quake`, `wasp_alarm_buzz`, `wasp_giant_mandibles`, `wasp_hornet_frenzy`.
- Trait ids: `trait_acid_crop`, `trait_ambush_instinct`, `trait_barbed_stinger`, `trait_barbed_venom`, `trait_bile_gut`, `trait_blood_feeding`, `trait_brood_mass`, `trait_brood_tempering`, `trait_caste_bulk`, `trait_chitin_plating`, `trait_cistern_bracing`, `trait_cistern_venom`, `trait_clay_resonance`, `trait_cocoon_hardening`, `trait_ember_glands`, `trait_engorged`, `trait_fungus_veins`, `trait_gland_tuning`, `trait_guard_paper`, `trait_hive_resonance`, `trait_horn_charge`, `trait_kiln_fired`, `trait_leech_slime`, `trait_leviathan_blood`, `trait_loft_wings`, `trait_louse_claws`, `trait_millipede_plates`, `trait_mud_plating`, `trait_nursery_barbs`, `trait_old_molts`, `trait_potter_clay`, `trait_raider_stripes`, `trait_rot_oil`, `trait_royal_bulk`, `trait_royal_growth`, `trait_shed_rings`, `trait_shed_scutum`, `trait_siege_bracing`, `trait_silk_molt`, `trait_slime_skin`, `trait_spider_resonance`, `trait_spiral_tuning`, `trait_spire_memory`, `trait_spire_resonance`, `trait_spring_pads`, `trait_swollen_sac`, `trait_taut_silk`, `trait_throne_bulk`, `trait_tunnel_digger`, `trait_venom_glands`, `trait_venom_sacs`, `trait_wax_armor`, `trait_web_spinner`.
- Aspect ids: `earth`, `fire`, `metal`, `water`; hybrid names: Iron Colossus `combo_iron_colossus`, Lava `combo_lava`, Molten `combo_molten`, Mud `combo_mud`, Rust `combo_rust`, Steam `combo_steam`.

<!-- evolution:generated:end -->
