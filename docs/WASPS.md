# Paper Wasps (Wasps): faction design (Agent AO)

Faction id `wasps`, a separate race from the parked bees. A ground and light-flying paper-wasp colony
that chews wood into grey paper comb towers. Colours: amber, black and bone chitin, paper-grey comb.

## Identity and playstyle

- **Hit and run.** Yellowjackets sting and dart away (a speed burst after each landed hit).
- **Sting and venom.** Most attacks are `pierce` stings with a short venom `dot`.
- **Paper walls.** Cheap, quick Paper Walls and paper-armoured Guards hold the line.
- **Parasitoid larvae.** Workers become grubs in the Royal Comb; a grub spins a pupa in a comb cell
  (the termite `metamorphosis` mechanic, `sim/metamorphosis.gd`) and the adult emerges on the spot.
- **Hornet elites.** Hornets (air chargers) and the Giant Hornet capital.
- **Weak to** area damage and fire (paper; tag `flammable`), and armoured tanks.

Economy: `food` = **Nectar**, `minerals` = **Wood Pulp**. Start: Paper Nest + 5 Drudges, 200/200.

## Larvae and metamorphosis

| larva | pupa (Royal Comb, T2) | adult |
|---|---|---|
| `wasp_larva` Parasitoid Grub (latches, drains) | `wasp_pupa_hornet` Hornet Pupa | `wasp_hornet` Hornet (elite air charger) |
| `wasp_larva` | `wasp_pupa_spider_hunter` Hunter Pupa | `wasp_spider_hunter` Tarantula Hawk (stealth ambusher) |

## Units (combat)

| id | name | role (mechanic) | building | from |
|---|---|---|---|---|
| `wasp_paper_guard` | Paper Guard | **taunt tank** (Alarm Buzz) | Guard Comb | worker |
| `wasp_yellowjacket` | Yellowjacket | hit-and-run raider, light flyer | Raider Comb | worker |
| `wasp_sting_lancer` | Sting Lancer | ranged venom darts | Sting Gallery | worker |
| `wasp_mud_dauber` | Mud Dauber | siege catapult: mud balls leave a slowing mud patch | Mud Kiln (T2) | worker |
| `wasp_potter` | Potter Wasp | trap layer: paper snares (root), venom pots | Potter Cell (T2) | worker |
| `wasp_martyr` | Sting Martyr | kamikaze dive | Mutation Tower (T2) | yellowjacket |
| `wasp_comb_nurse` | Comb Nurse | single-target healer | Paper Cell | worker |
| `wasp_nectar_tender` | Nectar Tender | AoE healer | Nectar Hall (T2) | worker |
| `wasp_hornet` | Hornet | elite air charger | Royal Comb (pupa) | larva |
| `wasp_spider_hunter` | Tarantula Hawk | ambusher, paralysing sting | Royal Comb (pupa) | larva |
| `wasp_giant_hornet` | Giant Hornet | capital | Hornet Throne (T3) | 2 hornets |

Worker `wasp_worker` (Paper Drudge). Ground effects: `wasp_paper_snare`, `wasp_venom_pot`,
`wasp_mud_patch`. Super form `wasp_super_empress` (Paper Spire).

## Buildings (15)

| id | name | slot | tier | crew |
|---|---|---|---|---|
| `wasp_paper_nest` | Paper Nest | base | 1 | 3/6 |
| `wasp_paper_cell` | Paper Cell | house | 1 | 1/2 |
| `wasp_nectar_cache` | Nectar Cache | feeder | 1 | 1/2 |
| `wasp_guard_comb` | Guard Comb | melee_tank | 1 | 2/3 |
| `wasp_raider_comb` | Raider Comb | skirmisher | 1 | 2/3 |
| `wasp_sting_gallery` | Sting Gallery | ranged | 1 | 2/3 |
| `wasp_potter_cell` | Potter Cell | trap_layer | 2 | 2/3 |
| `wasp_mud_kiln` | Mud Kiln | siege | 2 | 2/3 |
| `wasp_royal_comb` | Royal Comb | flyer_special (altar, larvae, pupae) | 1 | 2/3 |
| `wasp_mutation_tower` | Mutation Tower | mutation_tower | 1 | 2/3 |
| `wasp_paper_spire` | Paper Spire | upgrade_tower (T2 gate) | 2 | 3/5 |
| `wasp_nectar_hall` | Nectar Hall | healer (garrison) | 2 | 2/3 |
| `wasp_hornet_throne` | Hornet Throne | capital | 3 | 3/3 |
| `wasp_paper_wall` | Paper Wall | defense (wall) | 1 | 1/2 |
| `wasp_sting_turret` | Sting Turret | defense (tower, hits air) | 1 | 1/3 |

## Heroes

Unique: `hero_wasp_queen` Wasp Queen (INT: summons larvae, comb aura) and `hero_hornet_warlord`
Hornet Warlord (AGI, flying skirmisher; moved here from the parked bees). Levels to 10, hybrid forms
at 5 and 10. Plus the **shared hero pool** (docs/HEROES.md).

## Research

Paper Spire: `wasp_upgrade_paper_armor`, `wasp_upgrade_stingers`, `wasp_upgrade_venom`,
`wasp_upgrade_wings`, `wasp_upgrade_brood`. Mutation Tower: `wasp_mutation_tower_tiers`.

## Engine (shared by both races)

- **Taunt** (`sim/effects/taunt.gd`): ability effect `{"type": "taunt", "duration": 3, "flee": 3,
  "mul": 1.4}` with the ability's `radius`. Enemies in range (ranged too) must attack the taunter;
  player orders cannot override it. Unit data `taunt_resist` (percent of the duration ignored,
  heroes and `boss` units default 50). A stun on the taunter breaks it. After the taunt the taunter
  runs `mul` faster for `flee` seconds. Events `taunt_applied {id, source, ticks}` (client: red ring),
  `taunt_ended`. Givers: Armored Millipede, Paper Guard, plus Major Ant, Giant Tarantula and
  Queen's Guard (data only).
- **On-kill trigger**: passive `trigger: "on_kill"` fires on the killer (effects on `self`). Termite
  Bloodlust now stacks on kills instead of on every hit.
