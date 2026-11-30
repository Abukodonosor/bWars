# Centipede Swarm (Centipedes): faction design (Agent AO)

Faction id `centipedes`. Reuses the ids, models and most data of the parked `feat/centipede-faction`
branch (Agent R), rebuilt on the 15-building roster rule (docs/BUILDINGS.md). Ids are stable; rename
the display `name` instead.

## Identity and playstyle

- **Segmented, venomous, fast.** Bites are `poison` and stack venom (`dot`, `stacks`). Weak early,
  strong late: every centipede regenerates (`hp_regen`), so a fight it does not lose it wins on the
  second engagement.
- **Segments.** `centipede_segments`: below 2/3 HP a centipede has shed segments and bites 15% weaker,
  below 1/3 another 15%. Regeneration regrows them and the full bite returns. Focus fire beats spread.
- **Wall-crawlers and burrowers.** The Stone Centipede burrows; the House Centipede flickers over
  obstacles (dash). Real cliff-crossing is an engine need (no ground layer for it yet).
- **Nocturnal** in flavour and tags only (`nocturnal`; the day-night bias in the sim reads the tag).
- **Odd workers.** The worker is the **Symbiote Grub**, a pale larva wrapped in a fungus-worm symbiont
  that rebuilds it into whatever the mutation building asks for. Symbiote Sap heals on energy.

Economy: `food` = **Rot Mulch**, `minerals` = **Chitin Grit**. Start: Hollow + 5 grubs, 200/200.

## Units (combat)

| id | name | role (mechanic) | building | from |
|---|---|---|---|---|
| `centipede_redhead` | Giant Redhead | bruiser, stacking venom | Molting Pit | grub |
| `centipede_scutigera` | House Centipede | fast skirmisher, Flicker dash (charger) | Molting Pit (T2) | grub |
| `centipede_lithobius` | Stone Centipede | burrowing ambusher | Mutation Tower (T2) | redhead |
| `centipede_venom_spitter` | Venom Spitter | ranged, anti-air, paralytic slow | Venom Cistern | grub |
| `centipede_spore_mortar` | Rot Mortar | siege catapult: oil globs leave a slowing, flammable oil slick | Mortar Warren (T2) | spitter |
| `centipede_velvet_worm` | Velvet Worm | trap/fluid layer: slime, venom pools, spore mines | Slime Grotto (T2) | grub |
| `centipede_bloat_millipede` | Bloat Millipede | kamikaze burst | Millipede Den | grub |
| `centipede_armored_millipede` | Armored Millipede | **taunt tank** (Cyanide Challenge), roll | Millipede Den (T2) | grub |
| `centipede_symbiote_medic` | Symbiote Medic | single-target healer | Symbiont Garden | grub |
| `centipede_lacewing` | Lacewing | AoE healer, air | Symbiont Bath (T2) | grub |
| `centipede_brood_carrier` | Brood Carrier | special: guards allies, buffer | Mutation Tower (T3) | grub |
| `centipede_leviathan` | Leviathan | capital, splits into Segmentlings on death | Leviathan Deep (T3) | grub |

Worker `centipede_grub`. Summons and ground effects: `centipede_segmentling`, `centipede_slime_puddle`,
`centipede_venom_puddle`, `centipede_spore_mine_trap`, `centipede_oil_slick`. Super form
`centipede_super_leviathan` (Evolution Spire).

## Buildings (15)

| id | name | slot | tier | crew |
|---|---|---|---|---|
| `centipede_hollow` | Hollow | base | 1 | 3/6 |
| `centipede_house` | Symbiont Garden | house (+food trickle) | 1 | 1/2 |
| `centipede_feeder` | Carrion Pit | feeder | 1 | 1/2 |
| `centipede_molting_pit` | Molting Pit | skirmisher | 1 | 2/4 |
| `centipede_millipede_den` | Millipede Den | melee_tank | 1 | 2/4 |
| `centipede_venom_cistern` | Venom Cistern | ranged | 1 | 2/4 |
| `centipede_slime_grotto` | Slime Grotto | trap_layer | 2 | 2/4 |
| `centipede_mortar_warren` | Mortar Warren | siege | 2 | 2/3 |
| `centipede_deep_nest` | Leviathan Deep | capital | 3 | 2/4 |
| `centipede_mutation_tower` | Molt Tower | mutation_tower | 1 | 2/3 |
| `centipede_upgrade_spire` | Evolution Spire | upgrade_tower (T2 gate) | 2 | 3/5 |
| `centipede_symbiont_bath` | Symbiont Bath | healer (garrison) | 2 | 2/3 |
| `centipede_altar` | Ancestor Coil | utility (hero altar) | 1 | 2/4 |
| `centipede_spore_pod` | Spore Pod | defense (tower, hits air) | 1 | 2/3 |
| `centipede_chitin_palisade` | Chitin Palisade | defense (wall) | 1 | 1/2 |

The parked Burrow Tunnel is dropped from the roster (its model stays for a later utility slot).

## Heroes

Unique: `hero_centipede_warlord` Centipede Warlord (STR, venom bites, coil crush) and
`hero_house_centipede_bladedancer` House Centipede Blade-dancer (AGI, flicker strikes, leg whirl).
Both level to 10 with hybrid forms at 5 and 10. Plus the **shared hero pool** (docs/HEROES.md).

## Research

Evolution Spire: `centipede_upgrade_chitin_rings` (armor), `centipede_upgrade_forcipules` (damage),
`centipede_upgrade_venom_glands` (ranged damage), `centipede_upgrade_regrowth` (HP regen),
`centipede_upgrade_many_legs` (speed). Molt Tower: `centipede_mutation_tower_tiers` (T2, T3).

## Engine notes

- Taunt (`sim/effects/taunt.gd`) on the Armored Millipede; see docs/WASPS.md "Engine".
- Oil can ignite: the slick carries the `flammable` tag; nothing reads it yet (ignition is a later
  engine piece, see feat/damage-effects `ignite.gd`).
