# Termite Mound (Termites): faction design (Agent AN)

Faction id `termites`. A huge, patient, destructive colony that eats wood and everything else and raises
mud-and-saliva mound cathedrals. Castes, larvae and metamorphosis; every caste is bloodthirsty.

## Identity and playstyle

- **Slow tempo, fortress and swarm.** Tough buildings, cheap mud walls, a strong economy (Fungus Farms).
- **Siege.** Acid Sprayers and the Acid Cannon Mound melt buildings; the late push does not stop.
- **Bloodthirsty.** Most units carry `termite_bloodlust`: every landed hit stacks attack speed and drains
  HP back, and when a termite falls nearby allies get a short blood frenzy. Below half HP they go berserk.
- **Weak to fast raiders and fire.** Units are slow; mud and resin pools are flammable (fire damage
  bonus vs `flammable`), and larvae and pupae are soft.

## Economy (same resource ids, themed names)

`food` = **Wood Pulp**, `minerals` = **Clay**. The sim and maps are unchanged.

- **Termite Worker** (`termite_worker`): blind pale gatherer and builder, cheap, slow, tough for a worker.

## Larvae and metamorphosis

Larvae are bred in the **Nursery** from workers (mutation inputs). They fight at once (carnivorous,
bloodthirsty). In the **Cocoon Chamber** a larva spins a **pupa**: a stationary unit with HP, no attack and
a progress bar (`metamorphosis` in unit data, `sim/metamorphosis.gd`). When the time runs out the adult
emerges on the spot; killing the pupa kills the adult-to-be; cancel (Esc / cancel mutation) turns it back
into the larva with the pupa cost refunded. Guard pupae with soldiers.

| larva | role | pupa | adult |
|---|---|---|---|
| `termite_bloodworm` Bloodworm | drain swarm (bleed, lifesteal) | `termite_pupa_wasp` | `termite_parasitoid_wasp` (elite, air) |
| `termite_spine_caterpillar` Spine Caterpillar | venomous spines, poison | `termite_chrysalis` | `termite_dust_moth` (AoE healer, aura, blind) |
| `termite_maggot` Flesh Maggot (bloodworm + worker fed) | bruiser drain | `termite_pupa_beetle` | `termite_mound_beetle` (tank) |
| `termite_earthworm` Burrow Worm | burrowing ambusher | - | - |

## Roster (combat)

| id | name | role | building | from |
|---|---|---|---|---|
| `termite_soldier` | Soldier Termite | bruiser (big armoured head) | Soldier Gallery | worker |
| `termite_mud_mason` | Mud Mason | trap/fluid layer (mud and resin pools) | Soldier Gallery | worker |
| `termite_nasute` | Nasute | ranged, sticky acid slows | Acid Vault | worker |
| `termite_bombardier` | Bombardier Termite | kamikaze burst | Mutation Tower (T2) | nasute |
| `termite_alate` | Alate | air swarm | Nuptial Spire | worker |
| `termite_acid_sprayer` | Acid Sprayer | siege | Acid Cannon Mound | worker + nasute |
| `termite_nurse` | Saliva Nurse | single-target healer | Clay Chamber | worker |
| `termite_queens_guard` | Queen's Guard | capital colossus | Royal Cell (T3) | 2 soldiers + worker |
| larvae and adults above | | swarm, poison, burrow, elite, AoE heal, tank | | |

## Buildings (15)

| id | name | role (slot) | tier | crew |
|---|---|---|---|---|
| `termite_mound_cathedral` | Mound Cathedral | base | 1 | 3/6 |
| `termite_clay_chamber` | Clay Chamber | house | 1 | 1/2 |
| `termite_fungus_farm` | Fungus Farm | feeder | 1 | 1/2 |
| `termite_soldier_gallery` | Soldier Gallery | mutation (melee) | 1 | 2/3 |
| `termite_nursery` | Nursery | mutation (larvae) | 1 | 2/3 |
| `termite_acid_vault` | Acid Vault | mutation (ranged) | 1 | 2/3 |
| `termite_nuptial_spire` | Nuptial Spire | hero altar + alates | 1 | 2/3 |
| `termite_mutation_tower` | Mutation Tower | mutation tower | 1 | 2/3 |
| `termite_cocoon_chamber` | Cocoon Chamber | mutation (pupae) | 2 | 2/3 |
| `termite_upgrade_spire` | Clay Spire | upgrade tower (T2 gate) | 2 | 3/3 |
| `termite_saliva_crypt` | Saliva Crypt | healer (garrison) | 2 | 2/3 |
| `termite_acid_cannon_mound` | Acid Cannon Mound | siege | 2 | 2/3 |
| `termite_royal_cell` | Royal Cell | capital (T3) | 3 | 3/3 |
| `termite_mud_wall` | Mud Wall | defense (wall) | 1 | 1/2 |
| `termite_spine_tower` | Spine Tower | defense (tower) | 1 | 1/3 |

## Heroes

- `hero_termite_queen` Termite Queen (STR): egg layer, brood aura; forms at 5 and 10.
- `hero_mound_architect` Mound Architect (INT): builder and siege, mud walls, acid mortar.
- `hero_bloodworm_matriarch` Bloodworm Matriarch (AGI): larva lord, drain, summons larvae.

## Research

Clay Spire: carapace, mandibles, acid glands, bloodlust, mud masonry. Mutation Tower: tiers 2 and 3.

## Super form

`super_termites`: a fighter that visited every mutation building and holds all four elements ascends at the
Clay Spire into the **Termite King** (`termite_super_king`).

## Engine notes

- One engine addition: the pupa stage (`metamorphosis` on a unit, `sim/metamorphosis.gd`, cancel via the
  existing CANCEL_MUTATE command; the HUD shows a progress row and a Cancel Cocoon order, key C).
- Bloodlust is plain ability data: `termite_bloodlust` (on_attack: stacking attack speed + HP drain),
  `termite_blood_frenzy` (on_death: allies nearby frenzy), `termite_berserk` (below_hp_pct 50). There is no
  on_kill trigger yet, so "stacks on kill" is approximated by stacking on every landed hit.
- Fire weakness: termite units carry the `flammable` tag; nothing in the sim reads it yet (a fire
  `bonus_vs: {"flammable": ...}` on fire attackers would make it real).
- Models: `client/scripts/models/model_registry_termites.gd` (one spec table), `termite_props.gd` (pupae,
  pools). Icons: `tools/icons/catalog_termites.py`.
