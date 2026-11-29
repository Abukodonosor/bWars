# Parasite Brood (Parasites): faction design (Agent AU)

Faction id `parasites`. Tiny, many, cunning bloodsuckers that live **on** and **off** hosts: lice,
ticks, fleas, mosquitoes, leeches and bed bugs. Colours: dried-blood red, bile yellow-green,
pale grey-pink skin, dark chitin. Style differs, power does not (docs/CONCEPT.md).

## Identity and playstyle

- **Attach.** Latchers jump onto an enemy (or neutral) bug and ride it. Riders cannot be hit
  (attacks must target the host), drain blood (damage over time that heals the rider and turns a
  share into food), and slow or weaken the host. They drop off when the host dies, when a healer
  cleanses the host, or on any order from their owner (Stop / Move = detach).
- **Plague.** Lice and fleas carry plague: a stacking damage-over-time (cap 5 stacks) that jumps
  from the host to its nearby allies. Healers with a `cleanse` effect cure it.
- **Fleas jump** (long leaps over walls and units, hit and run). **Ticks swell**: each drained
  chunk gives a stacking damage and armour bonus that stays for a while after they drop off.
  **Lice swarm** (very cheap). **Mosquitoes fly and sting**. **Leeches** lay blood pools and
  flammable bile. **Bed bugs** ambush from burrows.
- **Weak to** splash and fire (tag `flammable`), cleansing, and armies that keep no bug alive to
  latch onto. Fragile one by one, slow economy early (no host, no extra food).

Economy: `food` = **Blood**, `minerals` = **Chitin Dust**. Start: Host Mound + 5 Lice Workers, 200/200.

## Units

| id | name | role | building | from |
|---|---|---|---|---|
| `parasite_louse` | Lice Worker | worker (gather, build) | Host Mound | - |
| `parasite_biting_louse` | Biting Louse | cheap swarm latcher, plague | Louse Warren | worker |
| `parasite_seed_tick` | Seed Tick | larva latcher, swells | Tick Nursery | worker |
| `parasite_tick_nymph` | Tick Nymph | stationary molt (metamorphosis) | Molting Cyst (T2) | seed tick |
| `parasite_armoured_tick` | Armoured Tick | **taunt tank** (adult) | nymph molt | nymph |
| `parasite_burst_tick` | Burst Tick | kamikaze blood burst | Tick Nursery (T2) | seed tick |
| `parasite_dart_flea` | Dart Flea | ranged darts, jump, plague | Flea Pit | worker |
| `parasite_bile_leech` | Bile Leech | **zone thrower**: blood pool (slow), bile slick (flammable) | Leech Bog (T2) | worker |
| `parasite_bloated_tick` | Bloated Tick | siege, lobs burning bile (**fire source**) | Bile Cyst (T2) | seed tick |
| `parasite_transfuser` | Transfuser | single-target **healer**, cleanse | Egg Clutch | worker |
| `parasite_plague_doctor` | Plague Doctor Flea | AoE healer, cleanse | Transfusion Sac (T2) | dart flea |
| `parasite_giant_mosquito` | Giant Mosquito | **flyer**: sting, Scent Lure | Mosquito Mire | worker |
| `parasite_bed_bug` | Bed Bug Stalker | elite ambusher, burrow, latch | Molting Cyst (T2) | biting louse |
| `parasite_behemoth_tick` | Behemoth Engorged Tick | capital | Engorgement Sac (T3) | 2 armoured ticks + worker |

Ground effects: `parasite_blood_puddle` (slow), `parasite_bile_slick` (slow, tag `flammable`).
Metamorphosis (larva, nymph, adult): Seed Tick -> Tick Nymph (`metamorphosis`, sim/metamorphosis.gd)
-> Armoured Tick.

## Combo kit (docs/COMBOS.md)

| Flyer (carry, lure) | Zone thrower | Fire source | Taunt tank | Healer |
|---|---|---|---|---|
| Giant Mosquito (2 small riders, Scent Lure 4 s) | Bile Leech (bile slick, blood pool) | Bloated Tick Burning Bile | Armoured Tick | Transfuser |

Combos: **Bile Bonfire** (bile slick + burning bile; counter: spread out, mud/slime douses it),
**Scent Drag** (lure through burning bile + tick taunt; counter: anti-air on the mosquito),
**Lice Drop** (mosquito drops 2 lice onto healers, they latch; counter: cleanse, splash).
Data: `data/combos/parasite_*.json`; the bile slick burns as `data/zones/burn_bile.json` (short, very hot);
Burning Bile `ignites`; the mosquito has `carry_load`/`carry_drop` (size medium: 2 small riders) and
Scent Lure is an `aggro_pull`. Small parasites carry the `small` size tag.

## Buildings (15): cysts on a host

Identity rule **host tissue**: the colony grows as cysts on one living host. Every building but the
Host Mound must sit within 6 of a `host_tissue` building (Host Mound, Blood Pool, Tissue Wall):
`placement: {near: [host_tissue], radius: 6}`. Tissue Walls and Blood Pools extend the host. Cysts are soft and `flammable`, cheap in chitin.

| id | name | slot | tier | crew | drawback |
|---|---|---|---|---|---|
| `parasite_host_mound` | Host Mound | base | 1 | 3/6 | flammable fur |
| `parasite_egg_clutch` | Egg Clutch | house | 1 | 1/2 | low HP |
| `parasite_blood_pool` | Blood Pool | feeder | 1 | 1/2 | flammable |
| `parasite_tick_nursery` | Tick Nursery | melee_tank | 1 | 2/3 | slow mutations |
| `parasite_louse_warren` | Louse Warren | skirmisher | 1 | 2/3 | low armour |
| `parasite_flea_pit` | Flea Pit | ranged | 1 | 2/3 | low HP |
| `parasite_leech_bog` | Leech Bog | trap_layer | 2 | 2/3 | flammable |
| `parasite_bile_cyst` | Bile Cyst | siege | 2 | 2/3 | flammable |
| `parasite_engorgement_sac` | Engorgement Sac | capital | 3 | 3/3 | huge, slow |
| `parasite_mosquito_mire` | Mosquito Mire | utility (altar + flyer) | 1 | 2/3 | low HP |
| `parasite_molting_cyst` | Molting Cyst | mutation_tower | 1 | 2/3 | soft |
| `parasite_gland_spire` | Gland Spire | upgrade_tower (T2 gate) | 2 | 3/3 | soft |
| `parasite_transfusion_sac` | Transfusion Sac | healer (garrison) | 2 | 2/3 | flammable |
| `parasite_tissue_wall` | Tissue Wall | defense (wall) | 1 | 1/2 | burns |
| `parasite_saliva_spitter` | Saliva Spitter | defense (tower, hits air) | 1 | 1/3 | short range |

## Heroes

Unique: `hero_tick_matriarch` Tick Matriarch (STR: latches, swells, lays seed ticks) and
`hero_flea_prince` Flea Prince (AGI: jumps, plague darts). Plus the shared hero pool (docs/HEROES.md).

## Research

Gland Spire: `parasite_upgrade_chitin`, `parasite_upgrade_proboscis`, `parasite_upgrade_blood_glands`,
`parasite_upgrade_plague`, `parasite_upgrade_jump_legs`. Molting Cyst: `parasite_mutation_tower_tiers`.

## Engine

- `sim/attach.gd`, effect `{"type": "attach", "dps": 6, "food_pct": 30, "slow": 0.8, "weaken": 0.9,
  "swell_every": 30, "plague_every": 0}`: rider hidden on the host, drain, food, slow/weaken buff,
  swell stacks, detach rules. Max 4 riders per host. Events `attach_started {id, host}`,
  `attach_ended {id, host, reason}`, `attach_swelled {id, stacks}`.
- `sim/effects/plague.gd`, effect `{"type": "plague", "dps": 2, "duration": 8, "max_stacks": 5,
  "jump": 3, "jump_every": 2}`: stacking DoT, jumps one stack to the nearest ally of the host
  that is not capped. Event `plague_spread {from, to, stacks}`. Effect `cleanse` cures it and pops
  riders off the target.
- Deterministic: integer math, id-sorted walks, both modules hash into the state hash.
- Numbers are first guesses; no balance matrix or tests were run.
